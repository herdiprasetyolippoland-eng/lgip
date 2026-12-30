-- =====================================================================
-- LGIP v3.4.1 — Urutan titik di versi olah sama dengan urutan ukur
--   create_processed_version() menulis titik menurut urutan pengelompokan nomor titik sebagai teks
--   (1, 10, 100, 2, ...). Garis breakline (jl, tj, sa, sb, tba, ...) disambung menurut urutan titik, sehingga
--   breakline di surface melompat. Ditemukan uji terrain 30 Desember 2026. Satu perubahan: order by s.id.
-- Versi olah yang sudah ada tidak diubah; buat ulang bila memuat kode garis. Aman dijalankan ulang.
-- =====================================================================
CREATE OR REPLACE FUNCTION public.create_processed_version(p_raw_file uuid, p_opts jsonb DEFAULT '{}'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
f survey_files;
v_new uuid;
v_run uuid;
v_in int; v_out int;
v_map jsonb := coalesce(p_opts->'code_map', '{}'::jsonb);
v_up boolean := coalesce((p_opts->>'uppercase_code')::boolean, true);
v_dedup boolean := coalesce((p_opts->>'drop_exact_duplicates')::boolean, true);
v_dropnull boolean := coalesce((p_opts->>'drop_missing_coord')::boolean, false);
v_dz double precision := coalesce((p_opts->>'z_offset')::double precision, 0);
begin
if not can_process() then raise exception 'Hanya Data Processing / Section Head.'; end if;
select * into f from survey_files where id = p_raw_file;
if f.id is null then raise exception 'Berkas tidak ditemukan'; end if;
if not can_see_project(f.project_id) then raise exception 'Di luar regional Anda'; end if;

insert into processing_runs (project_id, input_file_id, kind, params, output_stage, status)
values (f.project_id, f.id, 'code_correction+dedup+z_offset', p_opts, 'processed', 'running')
returning id into v_run;

insert into survey_files (project_id, assignment_id, file_name, format, bucket, storage_path, stage, version,
parent_file_id, crs_horizontal, crs_vertical, instrument, equipment_id, survey_date, column_order, metadata, lineage)
values (f.project_id, f.assignment_id, regexp_replace(f.file_name, '(\.[^.]+)?$', '_processed\1'), f.format,
'processed', 'db://survey_points/' || v_run, 'processed',
coalesce((select max(version) from survey_files where parent_file_id = f.id), 1) + 1,
f.id, f.crs_horizontal, f.crs_vertical, f.instrument, f.equipment_id, f.survey_date, f.column_order, f.metadata - 'qa_hp',
f.lineage || jsonb_build_array(jsonb_build_object('run_id', v_run, 'at', now(), 'by', auth.uid(),
'step', 'processed', 'params', p_opts)))
returning id into v_new;

select count(*) into v_in from survey_points where file_id = f.id;

insert into survey_points (project_id, file_id, stage, point_no, easting, northing, elevation, code, description,
source_point_id, run_id, line_no, ctrl, attrs)
select f.project_id, v_new, 'processed', s.point_no, s.easting, s.northing,
case when s.elevation is null then null else s.elevation + v_dz end,
s.code2, s.description, s.id, v_run, s.line_no, s.ctrl, s.attrs
from (
select p.*,
coalesce(v_map->>upper(trim(p.code)),
lower(trim(p.code))) as code2,
row_number() over (partition by p.point_no, p.easting, p.northing, p.elevation, p.code order by p.id) as rn
from survey_points p where p.file_id = f.id
) s
where (not v_dedup or s.rn = 1)
and (not v_dropnull or (s.easting is not null and s.northing is not null))
order by s.id;   -- garis disambung menurut urutan titik, jadi urutan ukur harus dipertahankan (v3.4.1)

get diagnostics v_out = row_count;
update processing_runs set status = 'done', finished_at = now(),
log = format('Titik masuk %s, keluar %s, dibuang %s', v_in, v_out, v_in - v_out)
where id = v_run;
return v_new;
end $function$;
-- Parameter terrain: ambang titik janggal 0,3 m (sebelumnya 1,0 m; penilai baru tidak lagi menuduh dinding dan lereng),
-- dan pilihan membangun ulang tanpa titik yang ditandai janggal di surface sebelumnya.
update ref_param_olah set bawaan = '0.3'::jsonb where jenis = 'terrain' and nama = 'anomaly_min_abs' and bawaan = '1.0'::jsonb;
insert into ref_param_olah (jenis, nama, jenis_nilai, satuan, wajib, bawaan, minimum, maksimum, pilihan, uraian, urut)
values ('terrain', 'tanpa_janggal_dari', 'pengenal', null, false, null, null, null, null, 'Surface yang titik janggalnya tidak dipakai saat membangun ulang', 35)
on conflict (jenis, nama) do nothing;

select catat_migrasi(68, '68_v341.sql', null, 'Versi olah mempertahankan urutan ukur titik, supaya breakline tersambung benar');
notify pgrst, 'reload schema';
