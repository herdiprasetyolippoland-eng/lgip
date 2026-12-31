-- =====================================================================
-- LINTANG v0.9.2 — Wilayah Uji: tempat mencoba seluruh alur dengan akun uji, terpisah dari data tim. Jalankan setelah 28. Aman dijalankan ulang.
--   Akun uji dibuat Section Head di Portal (Pengguna); skrip ini tidak membuat akun.
--   kosongkan_uji() hanya menghapus data di Wilayah Uji.
-- =====================================================================
insert into regions (id, code, name, coverage, utm_epsg, timezone) select (select max(id) + 1 from regions), 'UJI', 'Wilayah Uji', 'Uji coba alur LINTANG, bukan data kerja', 32748, 'Asia/Jakarta' where not exists (select 1 from regions where code = 'UJI');
insert into ref_area (code, name, region_id, sort, lat, lon) select 'UJI', 'Wilayah Uji', id, 90, -6.2290, 106.6098 from regions where code = 'UJI' on conflict (code) do nothing;
insert into ref_location (region_id, code, name, status, area_code, kind, sort, active, lat, lon, titik_sumber, titik_at)
  select r.id, v.c, v.n, 'baku', 'UJI', 'proyek', v.s, true, v.la, v.lo, 'peta', now() from regions r, (values ('UJIDEKAT', 'Blok Uji Karawaci', 1, -6.2290, 106.6098), ('UJIJAUH', 'Blok Uji Cikarang', 2, -6.3389, 107.1519)) v(c, n, s, la, lo) where r.code = 'UJI' and not exists (select 1 from ref_location l where l.region_id = r.id and l.code = v.c);
insert into projects (code, name, region_id, status, utm_epsg, crs_horizontal, start_date) select 'UJI-LINTAS', 'Lintas blok Wilayah Uji', id, 'active', utm_epsg, crs_label(utm_epsg), wib_today() from regions where code = 'UJI' on conflict (code) do nothing;
insert into ref_location (region_id, code, name, status, kind, sort, active, project_id) select r.id, 'ALL', 'Lintas Divisi', 'baku', 'umum', 999, true, p.id from regions r join projects p on p.code = 'UJI-LINTAS' where r.code = 'UJI' and not exists (select 1 from ref_location l where l.region_id = r.id and l.kind = 'umum');
insert into personnel (code, full_name, region_id, position, specialization, work_area) select v.c, v.n, r.id, v.p, 'Akun uji coba', 'Wilayah Uji' from regions r, (values ('P91', 'Uji PIC Surveyor', 'surveyor'), ('P92', 'Uji Data Processing', 'data_processor'), ('P93', 'Uji Asisten Surveyor', 'asisten_surveyor')) v(c, n, p) where r.code = 'UJI' and not exists (select 1 from personnel x where x.code = v.c);
insert into location_scope (location_id, personnel_id, duty) select l.id, p.id, case p.code when 'P91' then 'pic' when 'P92' then 'dp' else 'asisten' end from ref_location l join regions r on r.id = l.region_id and r.code = 'UJI' join personnel p on p.code in ('P91','P92','P93') where l.kind <> 'umum' on conflict (location_id, personnel_id) do nothing;
insert into equipment (code, kind, brand_model, brand, model, serial_no, region_id, status, condition, calibration_required, notes, holder_personnel_id) select v.c, v.k, v.m, 'Uji', v.m, v.c, r.id, 'available', 'baik', false, 'Alat contoh untuk uji coba', (select id from personnel where code = 'P92') from regions r, (values ('INS-UJI-GNSS-01', 'GNSS', 'GNSS Uji'), ('INS-UJI-TS-01', 'TOTAL_STATION', 'Total Station Uji')) v(c, k, m) where r.code = 'UJI' and not exists (select 1 from equipment e where e.code = v.c);

-- data RAW tetap tidak bisa dihapus, kecuali milik Wilayah Uji lewat kosongkan_uji()
create or replace function protect_raw() returns trigger language plpgsql set search_path = public as $$ begin
  if tg_op = 'DELETE' and old.stage = 'raw' and not (current_setting('lgip.kosongkan_uji', true) is not distinct from 'on' and exists (select 1 from projects p join regions r on r.id = p.region_id where p.id = old.project_id and r.code = 'UJI')) then
    raise exception 'Data RAW tidak boleh dihapus (tabel %, id %)', tg_table_name, old.id; end if;
  if tg_op = 'UPDATE' and old.stage = 'raw' and current_setting('lgip.pindah_proyek', true) is distinct from 'on' then
    if tg_table_name = 'survey_files' then
      if new.storage_path is distinct from old.storage_path or new.sha256 is distinct from old.sha256 or new.stage is distinct from old.stage then raise exception 'Berkas RAW tidak boleh ditimpa. Buat versi baru (parent_file_id).'; end if;
    elsif not (current_setting('lgip.kosongkan_uji', true) is not distinct from 'on') then raise exception 'Titik RAW tidak boleh diubah. Buat titik tahap processed yang merujuk source_point_id.'; end if; end if;
  return coalesce(new, old); end $$;

create or replace function kosongkan_uji() returns jsonb language plpgsql security definer set search_path = public as $$
declare rg int := (select id from regions where code = 'UJI'); U uuid[]; P uuid[]; J uuid[]; F uuid[]; b jsonb; n int; begin
  if not is_section_head() then raise exception 'Data uji dikosongkan oleh Section Head.'; end if; if rg is null then raise exception 'Wilayah Uji belum ada.'; end if;
  U := array(select id from profiles where region_id = rg); P := array(select id from projects where region_id = rg); J := array(select id from assignments where project_id = any(P)); F := array(select id from survey_files where project_id = any(P)); n := cardinality(J);
  b := (select coalesce(jsonb_agg(x), '[]') from (select jsonb_build_object('bucket', bucket, 'path', storage_path) x from survey_files where id = any(F) and storage_path not like 'db://%' union all select jsonb_build_object('bucket', 'field-photos', 'path', h.storage_path) from field_photos h join field_reports r on r.id = h.report_id where r.assignment_id = any(J)) z);
  perform set_config('lgip.kosongkan_uji', 'on', true); perform set_config('lgip.bypass_guard', 'on', true);
  delete from arsip_job where assignment_id = any(J); delete from aktivitas where assignment_id = any(J) or user_id = any(U); delete from notifications where assignment_id = any(J) or user_id = any(U); delete from chat_messages where region_id = rg;
  delete from alerts where region_id = rg or project_id = any(P) or responsible_id = any(U); delete from approvals where entity_id = any(J) or entity_id in (select id from processing_reports where project_id = any(P)) or entity_id in (select id from field_reports where assignment_id = any(J)) or entity_id = any(F);
  delete from equipment_usage where assignment_id = any(J) or equipment_id in (select id from equipment where region_id = rg); delete from field_checkins where assignment_id = any(J) or user_id = any(U); delete from field_reports where assignment_id = any(J) or user_id = any(U); delete from dp_daily_reports where user_id = any(U);
  delete from processing_reports where project_id = any(P); delete from surface_comparisons where project_id = any(P); delete from analysis_runs where project_id = any(P); delete from deliverables where project_id = any(P); delete from processing_jobs where project_id = any(P); delete from processing_runs where project_id = any(P);
  delete from qfield_imports where project_id = any(P); delete from qfield_packages where project_id = any(P); delete from surfaces where project_id = any(P); delete from spatial_layers where project_id = any(P); delete from qaqc_runs where project_id = any(P);
  delete from survey_points where project_id = any(P); update survey_files set parent_file_id = null where project_id = any(P) and parent_file_id is not null; delete from survey_files where project_id = any(P); delete from data_handovers where project_id = any(P); delete from assignments where id = any(J); delete from work_orders where region_id = rg; delete from change_requests where region_id = rg;
  update equipment set status = 'available' where region_id = rg and status = 'in_use';
  perform set_config('lgip.kosongkan_uji', 'off', true); perform set_config('lgip.bypass_guard', 'off', true);
  return jsonb_build_object('job', n, 'berkas', b); end $$;
revoke all on function kosongkan_uji() from public, anon; grant execute on function kosongkan_uji() to authenticated;
-- berkas uji di penyimpanan boleh dihapus Section Head: hanya folder proyek Wilayah Uji atau foto milik akun uji
create or replace function berkas_uji(p text) returns boolean language sql stable security definer set search_path = public as $$
  select is_section_head() and (split_part(p, '/', 1) in (select x.id::text from projects x join regions r on r.id = x.region_id where r.code = 'UJI') or split_part(p, '/', 1) in (select x.id::text from profiles x join regions r on r.id = x.region_id where r.code = 'UJI')) $$;
revoke all on function berkas_uji(text) from public, anon; grant execute on function berkas_uji(text) to authenticated;
do $$ begin if to_regclass('storage.objects') is null then return; end if; drop policy if exists lgip_obj_delete_uji on storage.objects; create policy lgip_obj_delete_uji on storage.objects for delete to authenticated using (bucket_id in ('raw-survey','processed','deliverables','field-photos') and berkas_uji(name)); end $$;
