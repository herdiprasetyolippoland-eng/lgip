-- Pembatal skrip 114: banding permukaan kembali belum otomatis. Isi fungsi di bawah ini salinan keadaan skrip 113.
-- Hasil banding permukaan yang sudah tersimpan tetap ada dan dibiarkan; berkas yang tidak dipakai kembali dipakai. Portal dan worker v3.44.0 tetap berjalan tanpa skrip ini.
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 114) then raise exception 'Batalkan dulu skrip yang lebih baru dari 114.'; end if; end $$;
drop trigger if exists trg_zzz_banding_tinjau on design_version; drop trigger if exists trg_zzz_banding_tinjau on blok_batas; drop trigger if exists trg_zzz_banding_tinjau on volume_oe; drop trigger if exists trg_banding_rapikan on rantai_langkah; drop index if exists ix_banding_hasil_acuan;
update rantai_langkah set status = 'nanti', pesan = 'Belum otomatis. Hasil hitung di halaman ini tetap dipakai' where jenis = 'banding' and status in ('tunggu', 'jalan');
update ref_rantai set banding = '{}' where banding && array['topo_perubahan', 'rencana_grading', 'opname', 'serah'];
CREATE OR REPLACE FUNCTION public.bagian_berkas(p_peran text, p_format text, p_name text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_peran in ('gambar','berita_acara') then p_peran when p_peran in ('rencana','rencana_lama') then 'rencana' when is_doc_file(p_name) then 'foto' when p_format in ('DWG','DXF','LANDXML','SHP') then 'gambar' when p_format in ('PDF','DOC','DOCX') then 'berita_acara' else 'raw' end $function$
;
CREATE OR REPLACE FUNCTION public.banding_toleransi()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare r rantai%rowtype; h jsonb; begin if not new.aktif then return null; end if; select * into r from rantai where assignment_id = new.assignment_id and status = 'siap' order by revisi desc limit 1;
  if r.id is null or not exists (select 1 from banding_hasil where assignment_id = new.assignment_id and status = 'draf') then return null; end if; h := banding_hitung(new.assignment_id, r.id, (r.params->>'acuan')::uuid); if h->>'status' = 'selesai' then update rantai_langkah set pesan = h->>'pesan', hasil_id = array(select x::uuid from jsonb_array_elements_text(h->'hasil') x) where rantai_id = r.id and jenis = 'banding'; end if; return null;
exception when others then raise warning 'Banding job % tidak dinilai ulang: %', new.assignment_id, sqlerrm; return null; end $function$
;
CREATE OR REPLACE FUNCTION public.data_tertahan(p uuid)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(coalesce(f.std_name, f.file_name) order by f.uploaded_at), '{}') from survey_files f left join data_handovers h on h.id = f.handover_id
  where f.assignment_id = p and f.stage = 'raw' and f.metadata #>> '{qa_hp,hasil}' = 'fail' and f.qa_release_at is null and coalesce(h.status, '') <> 'dikembalikan'
    and not exists (select 1 from survey_files k where k.parent_file_id = f.id and qa_ok(k.id))
    and not exists (select 1 from survey_files b join data_handovers i on i.id = b.handover_id where b.assignment_id = p and b.stage = 'raw' and b.metadata ? 'qa_hp' and b.metadata #>> '{qa_hp,hasil}' <> 'fail' and i.status <> 'dikembalikan' and i.sent_at > h.sent_at) $function$
;
CREATE OR REPLACE FUNCTION public.rantai_daftar()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', r.assignment_id, 'rev', r.revisi, 'st', r.status, 'lk', (select jsonb_object_agg(z.jenis, z.status) from rantai_langkah z where z.rantai_id = r.id), 'di', r.langkah, 'sebab', r.sebab, 'saran', r.saran, 'bs', r.bersyarat, 'at', coalesce(r.selesai, r.mulai, r.dibuat_pada), 'tiba', (select max(b.uploaded_at) from rantai_berkas(r.assignment_id) b), 'pesan', (select string_agg(z.pesan, '. ' order by z.urut) from rantai_langkah z where z.rantai_id = r.id and z.jenis in ('qaqc', 'permukaan', 'banding') and z.status in ('selesai', 'bersyarat')))), '[]')
  from rantai r join assignments a on a.id = r.assignment_id where r.status not in ('diganti', 'batal') and a.status not in ('approved', 'cancelled') and a.id in (select visible_jobs()) $function$
;
CREATE OR REPLACE FUNCTION public.rantai_kerja_selesai()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare z record; begin
  if new.status not in ('running', 'done', 'failed', 'cancelled') or new.assignment_id is null then return null; end if;
  if new.kind = 'rantai_olah' then if new.status in ('failed', 'cancelled') then select r.id, coalesce((select x.jenis from rantai_langkah x where x.rantai_id = r.id and x.status in ('jalan', 'tunggu') order by x.urut limit 1), 'baca') j into z from rantai r where r.job_id = new.id and r.status in ('antre', 'jalan');
      if found then perform rantai_catat(z.id, z.j, 'gagal', case new.status when 'failed' then 'Mesin olah gagal: ' || coalesce(new.message, '-') else 'Dibatalkan di Antrean pemrosesan' end, jsonb_build_object('saran', 'Tekan Ulangi. Bila terulang, lihat Kesehatan sistem.')); end if; end if; return null; end if;
  select r.id, r.status, r.langkah, r.revisi, l.job_id into z from rantai r join rantai_langkah l on l.rantai_id = r.id and l.jenis = 'permukaan' where r.assignment_id = new.assignment_id and r.status in ('antre', 'jalan', 'berhenti') order by r.revisi desc limit 1; if not found then return null; end if;
  if z.job_id is distinct from new.id then if new.status = 'done' and z.status = 'berhenti' and z.langkah = 'permukaan' and new.result ? 'surface_id' then perform rantai_catat(z.id, 'permukaan', 'selesai', 'Dibuat manual. ' || coalesce(new.message, ''), jsonb_build_object('hasil', jsonb_build_array(new.result->>'surface_id'), 'job_id', new.id)); end if; return null; end if;
  if new.status = 'running' then perform rantai_catat(z.id, 'permukaan', 'jalan', 'Sedang dibuat'); elsif new.status = 'done' then perform rantai_catat(z.id, 'permukaan', 'selesai', permukaan_ringkas(new.result), jsonb_build_object('hasil', case when new.result ? 'surface_id' then jsonb_build_array(new.result->>'surface_id') else '[]'::jsonb end, 'rincian', new.result - 'ringkasan'));
  else perform rantai_catat(z.id, 'permukaan', 'gagal', case new.status when 'failed' then coalesce(new.message, 'Permukaan gagal dibuat') else 'Dibatalkan di Antrean pemrosesan' end, jsonb_build_object('saran', coalesce((select f.saran from olah_galat g join ref_galat f on f.kode = g.kode where g.job_id = new.id order by g.terjadi_pada desc limit 1), 'Periksa titik tanah dan batasnya, lalu ulangi dari Permukaan.'))); end if; return null;
exception when others then raise warning 'Jalur otomatis tidak diperbarui dari pekerjaan %: %', new.id, sqlerrm; return null; end $function$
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
    'banding', (select coalesce(jsonb_agg(to_jsonb(b) - 'sidik' - 'rantai_id' - 'assignment_id' || jsonb_build_object('pengesah', (select full_name from profiles where id = b.disahkan_oleh), 'acuan_usang', case when b.jenis = 'batas_blok' then (select x.status <> 'berlaku' from blok_batas x where x.id = b.acuan_id) else (select x.status <> 'berlaku' from design_version x where x.id = b.acuan_id) end) order by array_position(array['titik_rencana', 'jaringan', 'unit', 'petak_elevasi', 'batas_blok', 'petak_siteplan'], b.jenis)), '[]') from (select distinct on (jenis) * from banding_hasil where assignment_id = p_job order by jenis, versi desc) b),
    'riwayat', (select coalesce(jsonb_agg(jsonb_build_object('rev', q.revisi, 'st', q.status, 'pemicu', q.pemicu, 'at', q.dibuat_pada, 'sebab', q.sebab, 'di', q.langkah, 'oleh', (select full_name from profiles where id = q.oleh)) order by q.revisi desc), '[]') from rantai q where q.assignment_id = p_job)); end $function$
;
CREATE OR REPLACE FUNCTION public.rantai_ulang(p_job uuid, p_dari text DEFAULT 'baca'::text, p_params jsonb DEFAULT '{}'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare l rantai%rowtype; i uuid; v jsonb; g text; begin perform wajib_hak('olah_data');
  if not can_see_assignment(p_job) or not (is_section_head() or has_role('data_processor')) then raise exception 'Jalur otomatis diatur Data Processing di wilayah kerjanya atau Section Head.'; end if; if p_dari not in ('baca', 'qaqc', 'permukaan', 'banding') then raise exception 'Langkah tidak dikenal.'; end if;
  if exists (select 1 from assignments where id = p_job and status in ('approved', 'cancelled')) then raise exception 'Job ini sudah ditutup.'; end if; if exists (select 1 from assignments where id = p_job and category <> 'lapangan') then raise exception 'Jalur otomatis hanya untuk job lapangan.'; end if;
  if not exists (select 1 from rantai_berkas(p_job)) then raise exception 'Belum ada data ukur CSV, TXT, atau Excel di job ini.'; end if; select * into l from rantai where assignment_id = p_job order by revisi desc limit 1;
  if p_dari = 'permukaan' and not (select permukaan from rantai_aturan(p_job)) then raise exception 'Pekerjaan ini tidak memakai permukaan. Ubah aturannya di Data induk, Aturan jalur otomatis.'; end if;
  select string_agg(coalesce(f.std_name, f.file_name), ', ') into g from rantai_berkas(p_job) f where p_dari in ('permukaan', 'banding') and not exists (select 1 from survey_files k where k.parent_file_id = f.id and qa_ok(k.id)); if g is not null then raise exception 'Belum lolos QA/QC: %. Ulangi dari QA/QC, atau minta Section Head melepasnya dengan alasan.', g; end if;
  if p_dari = 'qaqc' and exists (select 1 from rantai_langkah where rantai_id = l.id and jenis = 'baca' and status = 'gagal') and length(trim(coalesce(p_params->>'alasan', ''))) < 5 then raise exception 'Tulis alasan mengapa temuan pembacaan boleh dilewati.'; end if;
  if p_dari = 'banding' and cardinality(banding_jenis(p_job)) = 0 then raise exception 'Banding otomatis belum ada untuk pekerjaan ini.'; end if; if p_params - 'terrain' - 'alasan' - 'acuan' <> '{}' then raise exception 'Pengaturan tidak dikenal.'; end if;
  if p_params ? 'acuan' and not exists (select 1 from design_version x join engineering_design d on d.id = x.design_id join assignments a on a.location_id = d.location_id where a.id = p_job and x.id::text = p_params->>'acuan' and x.status = 'berlaku') then raise exception 'Acuan yang dipilih tidak berlaku di blok ini.'; end if;
  if p_params ? 'terrain' then v := param_periksa('terrain', p_params->'terrain'); if not (v->>'sah')::boolean then raise exception '%', param_pesan(v->'masalah'); end if; end if;
  i := rantai_mulai(p_job, 'ulang', p_dari, p_params, false); if i is null then raise exception 'Jalur otomatis tidak bisa dijalankan untuk job ini.'; end if; return i; end $function$
;
CREATE OR REPLACE FUNCTION public.titik_ganda_ringkas(p_file uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with g as (select * from titik_ganda(p_file)) select jsonb_build_object('ada', count(*), 'buang', count(*) filter (where not pakai), 'beda', (select count(*) from (select 1 from g group by grup having max(z) - min(z) > 0.05 and bool_or(not pakai)) x), 'sidik', coalesce(md5(string_agg(id::text, ',' order by id) filter (where not pakai)), '-')) from g $function$
;
update survey_files set peran = 'ukur' where peran = 'diabaikan';
alter table survey_files drop constraint if exists survey_files_peran_check; alter table survey_files add constraint survey_files_peran_check CHECK ((peran = ANY (ARRAY['ukur'::text, 'rencana'::text, 'rencana_lama'::text, 'gambar'::text, 'berita_acara'::text, 'desain'::text])));
drop function if exists banding_acuan_ganti(), banding_bahan(uuid,uuid,uuid), banding_rapikan(), banding_usang(banding_hasil), berkas_pakai(uuid,boolean,text), rantai_lanjut_banding(uuid);
do $$ begin alter table banding_hasil drop constraint if exists banding_hasil_jenis_check; alter table banding_hasil add constraint banding_hasil_jenis_check CHECK ((jenis = ANY (ARRAY['titik_rencana'::text, 'petak_elevasi'::text, 'batas_blok'::text, 'petak_siteplan'::text, 'unit'::text, 'jaringan'::text]))) not valid; if not exists (select 1 from banding_hasil where jenis in ('topo_perubahan', 'rencana_grading', 'opname', 'serah')) then alter table banding_hasil validate constraint banding_hasil_jenis_check; end if; end $$;
comment on column ref_rantai.banding is 'Jenis banding otomatis: titik_rencana, petak_elevasi, batas_blok, petak_siteplan, unit, jaringan (v3.43.0). Kosong berarti belum otomatis'; comment on column banding_hasil.acuan_id is 'design_version atau blok_batas yang dipakai';
delete from skema_migrasi where nomor = 114;
notify pgrst, 'reload schema';
commit;
