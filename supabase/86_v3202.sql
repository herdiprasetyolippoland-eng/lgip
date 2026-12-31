-- =====================================================================
-- LGIP v3.20.2 — antrean "Berkas hasil olah" yang tidak pernah bisa disetujui.
--   Sebab: syarat "sumber tervalidasi" menuntut tahap validated, padahal berkas RAW tanpa titik ukur (foto udara, LandXML, awan titik) memang tidak pernah naik tahap,
--   dan produk yang bersumber dari produk lain ikut tertahan. Job yang ditutup menyetujui berkasnya sendiri, jadi macetnya terlihat pada hasil yang diolah setelah job ditutup.
--   Aturan QA/QC untuk data titik tidak dilonggarkan. Aman dijalankan ulang.
-- =====================================================================
begin;
-- p_job diisi: sumber yang sendirinya siap disetujui pada job itu ikut dihitung, karena disetujui bersamaan dan lebih dulu
create or replace function sumber_sah(p uuid, p_job uuid default null, p_dalam int default 0) returns boolean language plpgsql stable security definer set search_path to 'public' as $$
declare f survey_files%rowtype; begin
  select * into f from survey_files where id = p; if f.id is null or p_dalam > 5 then return false; end if;
  if f.stage in ('validated', 'approved') then return true; end if;
  if f.stage = 'raw' then return f.validasi is distinct from 'ditahan' and not exists (select 1 from survey_points s where s.file_id = p) and upper(coalesce(f.format, '')) not in ('CSV', 'TXT', 'PNT', 'XLS', 'XLSX'); end if;
  if p_job is null or f.assignment_id is distinct from p_job then return false; end if;
  if f.metadata ? 'product' then return not exists (select 1 from sumber_berkas(p) q where not sumber_sah(q, p_job, p_dalam + 1)); end if;
  return coalesce((select result from qaqc_runs where file_id = p order by run_at desc limit 1), 'none') not in ('fail', 'none'); end $$;
create or replace function sumber_berkas(p uuid) returns setof uuid language sql stable security definer set search_path to 'public' as $$
  select distinct u from survey_files f cross join lateral unnest(coalesce((select array_agg(z::uuid) from jsonb_array_elements_text(case jsonb_typeof(f.metadata->'source_file_ids') when 'array' then f.metadata->'source_file_ids' else '[]' end) z), array[f.parent_file_id])) u where f.id = p and u is not null $$;
-- hasil uji titik cek foto udara yang dicatat worker saat mengolah
create or replace function uji_foto(p uuid) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(s.stats #> '{uav,uji}', '{}') from survey_files f join surfaces s on s.id::text = f.metadata->>'surface_id' where f.id = p and s.stats ? 'uav' $$;

do $$ declare d text; n text; begin
  d := pg_get_functiondef('cek_satu(text, uuid)'::regprocedure);
  if d !~ 'sumber_sah' then
    n := regexp_replace(d, 'c := jsonb_build_array\(_cek\(''Data sumbernya sudah tervalidasi''[^\n]*\n', $a$c := jsonb_build_array(_cek('Data sumbernya sudah tervalidasi', not exists (select 1 from sumber_berkas(p_id) q where not sumber_sah(q, j)), (select string_agg(coalesce(w.std_name, w.file_name), ', ') from sumber_berkas(p_id) q join survey_files w on w.id = q where not sumber_sah(q, j)))); i := uji_foto(p_id);
      if i is not null then c := c || _cek('Foto udara sudah diuji titik cek', coalesce((i->>'jumlah')::int, 0) > 0, 'belum ada titik cek; ukur lalu olah ulang'); end if;
$a$);
    if n = d then raise exception 'Fungsi cek_satu berbeda dari yang diperkirakan (1)'; end if; d := n;
    n := replace(d, $a$case b.stage when 'processed' then 'validated' else 'approved' end));$a$, $a$case when b.stage = 'processed' and (select status from assignments where id = j) is distinct from 'approved' then 'validated' else 'approved' end), _baris('Ketelitian titik cek', case when (i->>'jumlah')::int > 0 then 'RMSE tinggi ' || round((i->>'rmse_m')::numeric, 3) || ' m dari ' || (i->>'jumlah') || ' titik' end));$a$);
    if n = d then raise exception 'Fungsi cek_satu berbeda dari yang diperkirakan (2)'; end if; execute n; end if;

  d := pg_get_functiondef('decide(text, uuid, text, text)'::regprocedure);
  if d !~ 'sumber_sah' then
    n := regexp_replace(d, 'if exists \(select 1 from survey_files s\s+where s\.id = any\(coalesce\(\(select array_agg\(x::uuid\) from survey_files f,.*?and s\.stage not in \(''validated'',''approved''\)\) then', 'if exists (select 1 from sumber_berkas(p_id) q where not sumber_sah(q)) then');
    if n = d then raise exception 'Fungsi decide berbeda dari yang diperkirakan (1)'; end if; d := n;
    -- hasil olah tambahan pada job yang sudah ditutup disetujui sekali, sama seperti saat job ditutup
    n := regexp_replace(d, '(update survey_files set stage = )''validated''( where id = p_id;\s+update survey_points set stage = )''validated''( where file_id = p_id;)', E'if exists (select 1 from survey_files f join assignments a on a.id = f.assignment_id where f.id = p_id and a.status = ''approved'') then v_stage := ''approved''; else v_stage := ''validated''; end if;\n\\1v_stage::data_stage\\2v_stage::data_stage\\3');
    if n = d then raise exception 'Fungsi decide berbeda dari yang diperkirakan (2)'; end if; execute n; end if;

  d := pg_get_functiondef('setujui_banyak(jsonb)'::regprocedure);
  if d !~ 'z\.waktu' then
    n := replace(replace(d, 'false) turunan from jsonb_array_elements(p) q) z order by turunan, t, id loop', 'false) turunan, (select uploaded_at from survey_files where id = (q->>''id'')::uuid) waktu from jsonb_array_elements(p) q) z order by turunan, z.waktu nulls first, t, id loop'), 'supaya produk turunannya ikut', 'lalu menurut waktu dibuat, supaya produk turunannya ikut');
    if n = d or n !~ 'z\.waktu' then raise exception 'Fungsi setujui_banyak berbeda dari yang diperkirakan'; end if; execute n; end if; end $$;

revoke all on function sumber_sah(uuid, uuid, int), sumber_berkas(uuid), uji_foto(uuid) from public, anon, authenticated;
select catat_migrasi(86, '86_v3202.sql', null, 'Antrean berkas hasil olah: sumber tanpa titik ukur dan produk berantai bisa disetujui');
notify pgrst, 'reload schema';
commit;
