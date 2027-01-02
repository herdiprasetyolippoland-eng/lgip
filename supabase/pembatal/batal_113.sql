-- Pembatal skrip 113: langkah Banding kembali belum otomatis. Isi fungsi di bawah ini salinan keadaan skrip 112.
-- Hasil banding yang sudah tersimpan (banding_hasil) hanya dibuang bila belum berisi. Portal dan worker v3.43.0 tetap berjalan tanpa skrip ini.
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 113) then raise exception 'Batalkan dulu skrip yang lebih baru dari 113.'; end if; end $$;
drop trigger if exists trg_zz_banding on toleransi_ba; drop trigger if exists trg_zzzzzz_banding_sah on processing_reports;
update rantai set dari = 'permukaan' where dari = 'banding'; alter table rantai drop constraint if exists rantai_dari_check; alter table rantai add constraint rantai_dari_check CHECK ((dari = ANY (ARRAY['baca'::text, 'qaqc'::text, 'permukaan'::text])));
update rantai_langkah set status = 'nanti', pesan = 'Belum otomatis. Hasil hitung di halaman ini tetap dipakai' where jenis = 'banding' and status in ('tunggu', 'jalan');
CREATE OR REPLACE FUNCTION public.rantai_daftar()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', r.assignment_id, 'rev', r.revisi, 'st', r.status, 'lk', (select jsonb_object_agg(z.jenis, z.status) from rantai_langkah z where z.rantai_id = r.id), 'di', r.langkah, 'sebab', r.sebab, 'saran', r.saran, 'bs', r.bersyarat, 'at', coalesce(r.selesai, r.mulai, r.dibuat_pada), 'tiba', (select max(b.uploaded_at) from rantai_berkas(r.assignment_id) b), 'pesan', (select string_agg(z.pesan, '. ' order by z.urut) from rantai_langkah z where z.rantai_id = r.id and z.jenis in ('qaqc', 'permukaan') and z.status in ('selesai', 'bersyarat')))), '[]')
  from rantai r join assignments a on a.id = r.assignment_id where r.status not in ('diganti', 'batal') and a.status not in ('approved', 'cancelled') and a.id in (select visible_jobs()) $function$
;
CREATE OR REPLACE FUNCTION public.rantai_hitung(p_rantai uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare r rantai%rowtype; g rantai_langkah%rowtype; n text; st text; kd text; ps text; u uuid[]; begin
  select * into r from rantai where id = p_rantai for update; if not found or r.status not in ('antre', 'jalan', 'berhenti', 'siap') then return r.status; end if; st := r.status;
  select * into g from rantai_langkah where rantai_id = p_rantai and status = 'gagal' order by urut limit 1; select jenis into n from rantai_langkah where rantai_id = p_rantai and status in ('tunggu', 'jalan') order by urut limit 1;
  if g.jenis is not null then update rantai set status = 'berhenti', langkah = g.jenis, sebab = g.pesan, saran = g.saran, selesai = now() where id = p_rantai returning * into r;
  elsif n is null then update rantai set status = 'siap', langkah = null, sebab = null, saran = null, selesai = now() where id = p_rantai returning * into r; else update rantai set status = 'jalan', langkah = n, sebab = null, saran = null, selesai = null where id = p_rantai returning * into r; end if;
  update rantai set bersyarat = exists (select 1 from rantai_langkah where rantai_id = p_rantai and status = 'bersyarat') where id = p_rantai returning * into r;
  if r.status <> st and r.status in ('siap', 'berhenti') then select job_code into kd from assignments where id = r.assignment_id; u := dp_wilayah(r.assignment_id); if cardinality(u) = 0 then u := array(select id from profiles where active and role in ('team_leader', 'admin')); end if;
    select string_agg(pesan, '. ' order by urut) into ps from rantai_langkah where rantai_id = p_rantai and jenis in ('qaqc', 'permukaan') and status in ('selesai', 'bersyarat');
    perform notify_users(u, case r.status when 'siap' then 'jalur_siap' else 'jalur_henti' end, case r.status when 'siap' then 'Siap ditinjau ' else 'Berhenti di ' || rantai_nama(r.langkah) || ' ' end || kd, left(case r.status when 'siap' then concat_ws('. ', rantai_judul(r.assignment_id), ps) else concat_ws(' ', r.sebab, r.saran) end, 480), r.assignment_id); end if;
  return r.status; end $function$
;
CREATE OR REPLACE FUNCTION public.rantai_mulai(p_job uuid, p_pemicu text, p_dari text DEFAULT 'baca'::text, p_params jsonb DEFAULT '{}'::jsonb, p_jeda boolean DEFAULT NULL::boolean)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a assignments%rowtype; l rantai%rowtype; i uuid := gen_random_uuid(); k uuid; atr record; jd boolean; lama text := coalesce(current_setting('lgip.system', true), ''); begin
  perform pg_advisory_xact_lock(hashtext('rantai:' || p_job)); select * into a from assignments where id = p_job;
  if not found or a.category <> 'lapangan' or a.status in ('approved', 'cancelled') or a.job_approval <> 'approved' then return null; end if; select * into atr from rantai_aturan(p_job);
  if not atr.aktif and p_pemicu <> 'ulang' then return null; end if;
  if not exists (select 1 from rantai_berkas(p_job)) then update processing_jobs set status = 'cancelled', finished_at = now(), message = 'Data ukurnya dikembalikan atau dipindah' where status = 'queued' and id in (select job_id from rantai where assignment_id = p_job and status = 'antre');
    update rantai set status = 'batal', sebab = 'Tidak ada data ukur yang bisa diolah', selesai = now() where assignment_id = p_job and status in ('antre', 'jalan', 'berhenti', 'siap', 'jeda'); return null; end if;
  select * into l from rantai where assignment_id = p_job order by revisi desc limit 1; jd := coalesce(p_jeda, l.status = 'jeda', false);
  if l.status = 'antre' and l.dari = 'baca' and p_pemicu not in ('ulang', 'lanjut') then return l.id; end if;   -- jalur yang masih antre membaca semua berkas saat mulai
  update processing_jobs set status = 'cancelled', finished_at = now(), message = 'Digantikan jalur yang lebih baru' where status = 'queued' and id in (select job_id from rantai where assignment_id = p_job union select z.job_id from rantai_langkah z join rantai r on r.id = z.rantai_id where r.assignment_id = p_job);
  update rantai set status = 'diganti', selesai = coalesce(selesai, now()) where assignment_id = p_job and status in ('antre', 'jalan', 'berhenti', 'siap', 'jeda');
  insert into rantai (id, assignment_id, revisi, pemicu, dari, status, params, oleh) values (i, p_job, coalesce(l.revisi, 0) + 1, p_pemicu, case when l.id is null then 'baca' else p_dari end, case when jd then 'jeda' else 'antre' end, coalesce(p_params, '{}'), case when p_pemicu in ('ulang', 'lanjut') then auth.uid() end);
  insert into rantai_langkah (rantai_id, jenis, urut, status, pesan, rincian, sidik, hasil_id, mulai, selesai)
    select i, x.k, x.u, case when l.id is not null and x.u < y.u then case when z.status in ('selesai', 'bersyarat', 'lewati') then z.status else 'lewati' end when x.k = 'permukaan' and not atr.permukaan then 'lewati' when x.k = 'banding' then 'nanti' else 'tunggu' end,
      case when l.id is not null and x.u < y.u then case when z.status in ('selesai', 'bersyarat', 'lewati') then z.pesan else 'Dilanjutkan dengan alasan: ' || coalesce(p_params->>'alasan', '-') end when x.k = 'permukaan' and not atr.permukaan then 'Tidak diperlukan untuk pekerjaan ini' when x.k = 'banding' then 'Belum otomatis. Hasil hitung di halaman ini tetap dipakai' end,
      case when l.id is not null and x.u < y.u then coalesce(z.rincian, '{}') else '{}' end, case when l.id is not null and x.u < y.u then z.sidik end, case when l.id is not null and x.u < y.u then coalesce(z.hasil_id, '{}') else '{}' end, case when x.u < y.u then z.mulai end, case when x.u < y.u then z.selesai end
    from (values ('baca', 1), ('qaqc', 2), ('permukaan', 3), ('banding', 4)) x(k, u) cross join (select case p_dari when 'qaqc' then 2 when 'permukaan' then 3 else 1 end u) y left join rantai_langkah z on z.rantai_id = l.id and z.jenis = x.k;
  if jd then return i; end if; perform set_config('lgip.system', 'on', true);
  insert into processing_jobs (project_id, kind, params, requested_by, assignment_id) values (a.project_id, 'rantai_olah', jsonb_build_object('rantai_id', i), null, p_job) returning id into k; perform set_config('lgip.system', lama, true);
  update rantai set job_id = k where id = i; return i; end $function$
;
CREATE OR REPLACE FUNCTION public.rantai_rinci(p_job uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare r rantai%rowtype; at record; begin if not can_see_assignment(p_job) then raise exception 'Job tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  select * into r from rantai where assignment_id = p_job order by revisi desc limit 1; select * into at from rantai_aturan(p_job);
  return jsonb_build_object('aturan', jsonb_build_object('permukaan', at.permukaan, 'acuan', at.acuan, 'aktif', at.aktif), 'boleh', (is_section_head() or has_role('data_processor')) and hak('olah_data'), 'berkas', (select jsonb_build_object('n', count(*), 'tiba', max(uploaded_at), 'hp', count(*) filter (where handover_id is not null)) from rantai_berkas(p_job)),
    'jalur', case when r.id is not null and r.status <> 'batal' then jsonb_build_object('id', r.id, 'rev', r.revisi, 'st', r.status, 'pemicu', r.pemicu, 'di', r.langkah, 'sebab', r.sebab, 'saran', r.saran, 'bs', r.bersyarat, 'oleh', (select full_name from profiles where id = r.oleh), 'dibuat', r.dibuat_pada, 'mulai', r.mulai, 'selesai', r.selesai, 'params', r.params) end,
    'langkah', (select coalesce(jsonb_agg(jsonb_build_object('k', z.jenis, 's', z.status, 'pesan', z.pesan, 'saran', z.saran, 'rincian', z.rincian, 'hasil', to_jsonb(z.hasil_id), 'mulai', z.mulai, 'selesai', z.selesai) order by z.urut), '[]') from rantai_langkah z where z.rantai_id = r.id),
    'riwayat', (select coalesce(jsonb_agg(jsonb_build_object('rev', q.revisi, 'st', q.status, 'pemicu', q.pemicu, 'at', q.dibuat_pada, 'sebab', q.sebab, 'di', q.langkah, 'oleh', (select full_name from profiles where id = q.oleh)) order by q.revisi desc), '[]') from rantai q where q.assignment_id = p_job)); end $function$
;
CREATE OR REPLACE FUNCTION public.rantai_ulang(p_job uuid, p_dari text DEFAULT 'baca'::text, p_params jsonb DEFAULT '{}'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare l rantai%rowtype; i uuid; v jsonb; g text; begin perform wajib_hak('olah_data');
  if not can_see_assignment(p_job) or not (is_section_head() or has_role('data_processor')) then raise exception 'Jalur otomatis diatur Data Processing di wilayah kerjanya atau Section Head.'; end if; if p_dari not in ('baca', 'qaqc', 'permukaan') then raise exception 'Langkah tidak dikenal.'; end if;
  if exists (select 1 from assignments where id = p_job and status in ('approved', 'cancelled')) then raise exception 'Job ini sudah ditutup.'; end if; if exists (select 1 from assignments where id = p_job and category <> 'lapangan') then raise exception 'Jalur otomatis hanya untuk job lapangan.'; end if;
  if not exists (select 1 from rantai_berkas(p_job)) then raise exception 'Belum ada data ukur CSV, TXT, atau Excel di job ini.'; end if; select * into l from rantai where assignment_id = p_job order by revisi desc limit 1;
  if p_dari = 'permukaan' and not (select permukaan from rantai_aturan(p_job)) then raise exception 'Pekerjaan ini tidak memakai permukaan. Ubah aturannya di Data induk, Aturan jalur otomatis.'; end if;
  select string_agg(coalesce(f.std_name, f.file_name), ', ') into g from rantai_berkas(p_job) f where p_dari = 'permukaan' and not exists (select 1 from survey_files k where k.parent_file_id = f.id and qa_ok(k.id)); if g is not null then raise exception 'Belum lolos QA/QC: %. Ulangi dari QA/QC, atau minta Section Head melepasnya dengan alasan.', g; end if;
  if p_dari = 'qaqc' and exists (select 1 from rantai_langkah where rantai_id = l.id and jenis = 'baca' and status = 'gagal') and length(trim(coalesce(p_params->>'alasan', ''))) < 5 then raise exception 'Tulis alasan mengapa temuan pembacaan boleh dilewati.'; end if;
  if p_params ? 'terrain' then if p_params - 'terrain' - 'alasan' <> '{}' then raise exception 'Pengaturan tidak dikenal.'; end if; v := param_periksa('terrain', p_params->'terrain'); if not (v->>'sah')::boolean then raise exception '%', param_pesan(v->'masalah'); end if; end if;
  i := rantai_mulai(p_job, 'ulang', p_dari, p_params, false); if i is null then raise exception 'Jalur otomatis tidak bisa dijalankan untuk job ini.'; end if; return i; end $function$
;
drop function if exists banding_hitung(uuid,uuid,uuid), banding_jenis(uuid), banding_ringkas(jsonb,boolean), banding_sahkan(), banding_simpan(uuid,uuid,jsonb), banding_toleransi(), pasangan_acuan(uuid,jsonb);
do $$ begin if not exists (select 1 from banding_hasil) then drop table banding_hasil; drop function banding_jaga(); end if; end $$;
alter table ref_rantai drop column if exists banding;
delete from skema_migrasi where nomor = 113;
notify pgrst, 'reload schema';
commit;
