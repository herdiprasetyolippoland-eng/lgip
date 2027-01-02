-- Pembatal skrip 115: kembali ke keadaan skrip 114. Data ukur yang diunggah langsung di Portal tidak bisa disetujui lagi; persetujuan dan hasil banding yang sudah tersimpan tidak berubah.
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 115) then raise exception 'Batalkan dulu skrip yang lebih baru dari 115.'; end if; end $$;
drop trigger if exists trg_zz_batal_setuju on survey_files; drop trigger if exists trg_z_data_sah on processing_reports; drop trigger if exists trg_zzzz_banding_susul on design_version; drop trigger if exists trg_zzzz_banding_susul on blok_batas; drop trigger if exists trg_zzzz_banding_susul on volume_oe;
drop trigger if exists trg_zzzzzzzz_banding_susul on assignments; drop trigger if exists trg_zzzz_banding_susul on job_input; drop trigger if exists trg_zzzz_banding_susul_i on petak_lahan; drop trigger if exists trg_zzzz_banding_susul_u on petak_lahan;
CREATE OR REPLACE FUNCTION public.banding_bahan(p_job uuid, p_surface uuid, p_acuan uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a assignments%rowtype; s surfaces%rowtype; jn text[] := banding_jenis(p_job); v record; n int; pl jsonb; k jsonb := '[]'; ks text[] := '{}'; b text; al text; kt uuid; uv numeric; tl record; begin
  select * into a from assignments where id = p_job; select * into s from surfaces where id = p_surface; if s.id is null then return jsonb_build_object('kerja', k, 'kosong', jsonb_build_array('Permukaan hasil ukur belum ada')); end if;
  if 'topo_perubahan' = any(jn) then
    select x.id, x.name nama, x.created_at into v from surfaces x join assignments q on q.id = x.assignment_id where q.location_id = a.location_id and q.id <> a.id and q.status = 'approved' and q.objek in ('TPO', 'MC0') and x.kind = 'EG' and x.created_at < s.created_at and (x.extent is null or s.extent is null or st_intersects(x.extent, s.extent)) order by q.updated_at desc, x.created_at desc limit 1;
    if v.id is null then ks := ks || 'Belum ada topo terdahulu yang disetujui di blok ini'::text; else b := nullif(permukaan_beda(v.id, s.id), ''); if b is not null then return jsonb_build_object('gagal', jsonb_build_object('pesan', b, 'saran', 'Konfirmasi datum tinggi topo terdahulu, lalu ulangi dari Banding.')); end if;
      k := k || jsonb_build_object('jenis', 'topo_perubahan', 'dasar', v.id, 'acuan_id', v.id, 'acuan_nama', v.nama); end if; end if;
  if jn && array['rencana_grading', 'serah'] then
    select count(*), jsonb_agg(jsonb_build_object('id', x.id, 'nama', d.kode || ' ' || d.nama || ' versi ' || x.versi) order by d.kode) into n, pl from engineering_design d join design_version x on x.design_id = d.id and x.status = 'berlaku' where d.location_id = a.location_id and d.unsur = 'GRD' and x.surface_id is not null and (x.id = p_acuan or not exists (select 1 from design_version z where z.id = p_acuan and z.status = 'berlaku'));
    if n > 1 then return jsonb_build_object('gagal', jsonb_build_object('pesan', n || ' rencana grading berlaku di blok ini.', 'saran', 'Pilih rencana yang menjadi acuan job ini.', 'pilihan', pl)); end if;
    if n = 0 then ks := ks || 'Permukaan rencana grading yang berlaku belum ada di blok ini'::text; else
      select x.id, d.kode || ' ' || d.nama nama, x.versi, x.surface_id into v from design_version x join engineering_design d on d.id = x.design_id where x.id = (pl->0->>'id')::uuid; b := nullif(permukaan_beda(v.surface_id, s.id), ''); if b is not null then return jsonb_build_object('gagal', jsonb_build_object('pesan', b, 'saran', 'Konfirmasi datum tinggi gambar ke Engineering, lalu ulangi dari Banding.')); end if;
      if 'rencana_grading' = any(jn) then k := k || jsonb_build_object('jenis', 'rencana_grading', 'rencana', v.surface_id, 'acuan_id', v.id, 'acuan_nama', v.nama, 'acuan_versi', v.versi); end if;
      if 'serah' = any(jn) then if not exists (select 1 from petak_lahan where location_id = a.location_id and status = 'aktif') then ks := ks || 'Petak siteplan belum ada di blok ini'::text; else
        select string_agg(distinct e.kind, ',') into al from job_point_files(p_job) f cross join lateral unnest(coalesce(nullif(f.equipment_ids, '{}'), array[f.equipment_id])) i join equipment e on e.id = i; select x::uuid into kt from jsonb_array_elements_text(coalesce(a.kerja #> '{kontrol,ids}', '[]')) x limit 1; select max(u.v) into uv from regexp_split_to_table(coalesce(al, ''), ',') z cross join lateral serah_u(z, kt) u;
        select naik_mm, turun_mm, no_ba into tl from toleransi_ba where assignment_id = p_job and aktif limit 1;
        k := k || jsonb_build_object('jenis', 'serah', 'rencana', v.surface_id, 'acuan_id', v.id, 'acuan_nama', v.nama, 'acuan_versi', v.versi, 'naik', tl.naik_mm, 'turun', coalesce(tl.turun_mm, tl.naik_mm), 'u', uv, 'aturan', (select jsonb_object_agg(kunci, nilai) from ref_serah_aturan), 'petak', (select jsonb_agg(jsonb_build_object('id', id, 'kode', kode) order by length(kode), kode) from petak_lahan where location_id = a.location_id and status = 'aktif')); end if; end if; end if; end if;
  if 'opname' = any(jn) then
    select count(*), jsonb_agg(jsonb_build_object('id', o.id, 'nama', o.kode || ' versi ' || o.versi || ', ' || o.nama) order by o.kode) into n, pl from volume_oe o where o.project_id = a.project_id and o.status = 'disetujui' and (o.location_id is null or o.location_id = a.location_id) and (s.extent is null or st_intersects(o.batas, s.extent)) and (o.id = p_acuan or not exists (select 1 from volume_oe z where z.id = p_acuan and z.status = 'disetujui'));
    if n > 1 then return jsonb_build_object('gagal', jsonb_build_object('pesan', n || ' Owner Estimate yang disetujui mencakup area ini.', 'saran', 'Pilih Owner Estimate yang menjadi acuan opname ini.', 'pilihan', pl)); end if;
    if n = 0 then ks := ks || 'Owner Estimate yang disetujui belum ada untuk area ini'::text; else select o.* into v from volume_oe o where o.id = (pl->0->>'id')::uuid; b := nullif(permukaan_beda(v.topo_id, s.id), ''); if b is not null then return jsonb_build_object('gagal', jsonb_build_object('pesan', b, 'saran', 'Samakan datum tinggi data ukur dengan Owner Estimate, lalu ulangi.')); end if;
      k := k || jsonb_build_object('jenis', 'opname', 'acuan_id', v.id, 'acuan_nama', v.kode || ' ' || v.nama, 'acuan_versi', v.versi, 'urut', (select count(*) + 1 from volume_opname where oe_id = v.id)); end if; end if;
  return jsonb_build_object('kerja', k, 'kosong', to_jsonb(ks)); end $function$
;
CREATE OR REPLACE FUNCTION public.job_has_data(p_assignment uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from survey_files f join data_handovers h on h.id = f.handover_id join assignments a on a.id = h.assignment_id
    where h.assignment_id = p_assignment and h.status <> 'dikembalikan' and f.stage = 'raw' and (bagian_berkas(f.peran, f.format, f.file_name) = 'raw' or a.job_type = 'reduksi_data' and not is_doc_file(f.file_name))) $function$
;
CREATE OR REPLACE FUNCTION public.setujui_data(p_job uuid, p_hasil text DEFAULT 'lolos'::text, p_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a assignments%rowtype; n text := nullif(trim(p_note), ''); k jsonb; nm text; kr text[]; g boolean; begin perform wajib_hak('terima_data');
select * into a from assignments where id = p_job for update; if not found or not can_see_assignment(p_job) or not (is_section_head() or has_role('data_processor')) then raise exception 'Persetujuan data lapangan: wewenang Data Processing di wilayah kerjanya.'; end if;
if a.category <> 'lapangan' then raise exception 'Job studio tidak memakai kiriman lapangan.'; end if; if a.status in ('approved','cancelled') then raise exception 'Job sudah ditutup.'; end if; if p_hasil not in ('lolos','bersyarat') then raise exception 'Pilih hasil pemeriksaan QA/QC.'; end if;
if not exists (select 1 from data_handovers where assignment_id = p_job and status <> 'dikembalikan') then raise exception 'Belum ada kiriman data dari PIC Surveyor.'; end if; if p_hasil = 'bersyarat' and (n is null or length(n) < 5) then raise exception 'Tulis catatan pemeriksaannya.'; end if;
update data_handovers set status = 'diterima', received_at = now(), received_by = auth.uid() where assignment_id = p_job and status = 'dikirim';
if cardinality(data_tertahan(p_job)) > 0 then raise exception 'Data belum lolos QA/QC: %. Minta PIC mengirim perbaikan, olah sampai lolos, atau minta Section Head melepasnya dengan alasan.', array_to_string(data_tertahan(p_job), ', '); end if; kr := job_kurang(p_job); g := exists (select 1 from jsonb_array_elements(coalesce(job_bagian(p_job), '[]')) x where x->>'st' = 'gagal');
if (cardinality(kr) > 0 or g) and (n is null or length(n) < 5) then raise exception '%. Minta PIC melengkapi, atau tulis catatan mengapa tetap disetujui.', case when cardinality(kr) > 0 then 'Belum lengkap: ' || array_to_string(kr, ', ') else 'Data ukur belum lolos QA/QC' end; end if;
insert into job_bagian_cek (assignment_id, bagian, hasil, note, by_user) select p_job, x->>'k', 'sesuai', n, auth.uid() from jsonb_array_elements(coalesce(job_bagian(p_job), '[]')) x where x->>'st' = 'diterima';
select full_name into nm from profiles where id = auth.uid(); k := coalesce(a.kerja, '{}'); k := k || jsonb_build_object('setuju', jsonb_strip_nulls(jsonb_build_object('at', now(), 'oleh', nm, 'oleh_id', auth.uid(), 'hasil', p_hasil, 'catatan', n)));
if k #>> '{lapangan,selesai}' is null then k := k || jsonb_build_object('lapangan', coalesce(k->'lapangan', jsonb_build_object('mulai', coalesce(a.accepted_at, now()))) || jsonb_build_object('selesai', now(), 'pct', 100)); end if;
update assignments set kerja = k, submitted_at = coalesce(submitted_at, now()), progress_pct = 100, status = case when status in ('planned','returned') then 'in_progress' else status end, updated_at = now() where id = p_job;
perform notify_users(array[a.assigned_to], 'data_ok', 'Job selesai, data disetujui ' || a.job_code, nm || case p_hasil when 'lolos' then ': lolos QA/QC' else ': lolos dengan catatan. ' || n end, p_job);
perform kabar_asisten(p_job, 'data_ok', 'Job lapangan selesai, data disetujui', nm); perform notify_users(array(select id from profiles where role in ('team_leader','admin') and active), 'data_ok', 'Data lapangan disetujui ' || a.job_code, nm || ' melanjutkan pengolahan data.', p_job); end $function$
;
drop function if exists banding_acuan_ada(), banding_petak_ada(), banding_susul(uuid,uuid,text[],uuid,boolean), berkas_batal_setuju(), laporan_data_sah();
delete from skema_migrasi where nomor = 115;
notify pgrst, 'reload schema';
commit;
