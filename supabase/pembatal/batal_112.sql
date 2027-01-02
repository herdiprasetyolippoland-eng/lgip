-- Pembatal skrip 112: titik ganda kembali hanya ditandai. Isi fungsi di bawah ini salinan keadaan skrip 111.
-- Hasil olah yang sudah dibuat tetap ada. Pilihan titik (titik_ganda_pilih) hanya dibuang bila belum berisi. Portal dan worker v3.42.1 tetap berjalan tanpa skrip ini.
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 112) then raise exception 'Batalkan dulu skrip yang lebih baru dari 112.'; end if; end $$;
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
if current_setting('lgip.system', true) is distinct from 'on' and not can_process() then raise exception 'Hanya Data Processing / Section Head.'; end if;
select * into f from survey_files where id = p_raw_file;
if f.id is null then raise exception 'Berkas tidak ditemukan'; end if;
if current_setting('lgip.system', true) is distinct from 'on' and not can_see_project(f.project_id) then raise exception 'Di luar regional Anda'; end if;

insert into processing_runs (project_id, input_file_id, kind, params, output_stage, status)
values (f.project_id, f.id, 'code_correction+dedup+z_offset', p_opts, 'processed', 'running')
returning id into v_run;

insert into survey_files (project_id, assignment_id, file_name, format, bucket, storage_path, stage, version,
parent_file_id, crs_horizontal, crs_vertical, instrument, equipment_id, survey_date, column_order, metadata, lineage)
values (f.project_id, f.assignment_id, regexp_replace(f.file_name, '(\.[^.]+)?$', '_processed\1'), f.format,
'processed', 'db://survey_points/' || v_run, 'processed',
coalesce((select max(version) from survey_files where parent_file_id = f.id), 1) + 1,
f.id, f.crs_horizontal, f.crs_vertical, f.instrument, f.equipment_id, f.survey_date, f.column_order, f.metadata - 'qa_hp',
f.lineage || jsonb_build_array(jsonb_build_object('run_id', v_run, 'at', now(), 'by', coalesce(auth.uid()::text, 'sistem'),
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
end $function$
;
drop function if exists rantai_kabar_ganda(uuid,integer,integer), titik_ganda(uuid), titik_ganda_atur(uuid,jsonb), titik_ganda_daftar(uuid), titik_ganda_ringkas(uuid);
do $$ begin if not exists (select 1 from titik_ganda_pilih) then drop table titik_ganda_pilih; end if; end $$;
delete from skema_migrasi where nomor = 112;
notify pgrst, 'reload schema';
commit;
