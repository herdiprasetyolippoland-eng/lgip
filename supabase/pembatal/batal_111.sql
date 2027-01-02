-- Pembatal skrip 111: jalur otomatis dan penolakan banding berdatum beda dilepas, fungsi kembali seperti skrip 110. Isi fungsi di bawah ini salinan keadaan skrip 110.
-- Berkas olahan, hasil QA/QC, dan permukaan yang sudah dibuat jalur otomatis tetap ada, karena bentuknya sama dengan yang dibuat manual.
-- Catatan jalurnya (rantai, rantai_langkah) dan aturan yang sudah diubah tidak dihapus bila berisi; tanpa pemicunya, catatan itu hanya riwayat.
-- Portal dan worker v3.42.0 tetap berjalan tanpa skrip ini: Ruang job kembali ke tampilan lama.
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 111) then raise exception 'Batalkan dulu skrip yang lebih baru dari 111.'; end if; end $$;
update processing_jobs set status = 'cancelled', finished_at = now(), message = 'Jalur otomatis dilepas' where kind = 'rantai_olah' and status = 'queued';
drop trigger if exists trg_c_banding_cocok on processing_jobs; drop trigger if exists trg_c_banding_cocok on surface_comparisons; drop trigger if exists trg_zzzzzzz_rantai_tiba on survey_files; drop trigger if exists trg_zzzzzzz_rantai_ubah on survey_files;
drop trigger if exists trg_zzzzzzz_rantai on data_handovers; drop trigger if exists trg_zzzzzzz_rantai on qaqc_runs; drop trigger if exists trg_zzzzzzz_rantai on processing_jobs;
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
end $function$
;
CREATE OR REPLACE FUNCTION public.jaga_hak()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare k text := tg_argv[0]; r text := my_role()::text; begin
  if auth.uid() is null or r is null or r in ('team_leader','admin') then return new; end if;
  if tg_table_name = 'aktivitas' then if new.user_id <> auth.uid() then return new; end if; k := case when new.jenis = 'kegiatan' then 'kegiatan' when new.tahap = 'olah' then 'olah_data' when new.tahap = 'lapangan' then 'job' end; if k is null then return new; end if; end if;
  -- alat keluar otomatis saat PIC menekan Job Mulai bukan pencatatan alat
  if tg_table_name = 'equipment_usage' and r <> 'data_processor' then return new; end if;
  perform wajib_hak(k); return new; end $function$
;
CREATE OR REPLACE FUNCTION public.titik_hitung()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ begin
  if tg_op = 'INSERT' then insert into titik_berkas (file_id, n) select file_id, count(*) from baris where file_id is not null group by 1 order by 1 on conflict (file_id) do update set n = titik_berkas.n + excluded.n;
  else update titik_berkas t set n = greatest(0, t.n - x.c) from (select file_id, count(*) c from baris group by 1) x where x.file_id = t.file_id; end if; return null; end $function$
;

drop function if exists banding_cocok(), permukaan_beda(uuid,uuid), permukaan_ringkas(jsonb), rantai_ambil(uuid,uuid), rantai_berkas_tiba(), rantai_catat(uuid,text,text,text,jsonb), rantai_daftar(), rantai_hitung(uuid), rantai_jeda(uuid,boolean), rantai_judul(uuid), rantai_kerja_selesai(), rantai_kiriman_kembali(), rantai_mulai(uuid,text,text,jsonb,boolean), rantai_nama(text), rantai_qaqc_manual(), rantai_rinci(uuid), rantai_ulang(uuid,text,jsonb);
drop function if exists rantai_aturan(uuid), rantai_berkas(uuid);
delete from ref_param_olah where jenis = 'rantai_olah';
do $$ begin
  if not exists (select 1 from processing_jobs where kind = 'rantai_olah') then delete from ref_jenis_olah where jenis = 'rantai_olah'; alter table processing_jobs drop constraint processing_jobs_kind_check; alter table processing_jobs add constraint processing_jobs_kind_check CHECK ((kind = ANY (ARRAY['ingest'::text, 'transform'::text, 'terrain'::text, 'surface_compare'::text, 'civil3d_export'::text, 'civil3d_import'::text, 'layer_import'::text, 'qfield_package'::text, 'qfield_import'::text, 'uav'::text, 'saring_lahan'::text, 'baca_gambar'::text, 'volume_tanah'::text, 'serah_lahan'::text, 'baca_siteplan'::text, 'baca_titik'::text, 'parameter_lahan'::text]))); end if;
  if not exists (select 1 from rantai) then drop table rantai_langkah; drop table rantai; drop table ref_rantai; end if; end $$;
delete from skema_migrasi where nomor = 111;
notify pgrst, 'reload schema';
commit;
