-- Membatalkan skrip 87 (paket 6.1). Berhenti bila sudah ada hasil yang disahkan, supaya berita acara tidak hilang tanpa sengaja.
-- Desain Titik konstruksi unit dan job yang sudah dibuat tetap ada; hanya titik rencana, unit, dan penilaiannya yang dilepas.
begin;
do $$ begin if exists (select 1 from kesesuaian_unit) then raise exception 'Sudah ada hasil kesesuaian yang disahkan. Cadangkan dulu, lalu kosongkan kesesuaian_unit bila memang ingin dibatalkan.'; end if; end $$;
drop trigger if exists trg_zz_titik on design_version; drop trigger if exists trg_zzy_titik_unit on assignments;
CREATE OR REPLACE FUNCTION public.pasangan_rencana(p uuid)
 RETURNS TABLE(no text, ukur text, cara text, rx double precision, ry double precision, rz double precision, ux double precision, uy double precision, uz double precision, de numeric, dn numeric, dh numeric, dz numeric, ok boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with t as (select coalesce(nullif(s.spec->>'toleransi_h_cm', '')::numeric, j.tol_h_cm) th, coalesce(nullif(s.spec->>'toleransi_v_cm', '')::numeric, j.tol_v_cm) tv from assignments a join projects s on s.id = a.project_id left join ref_job_type j on j.key = a.job_type where a.id = p),
    r as (select distinct on (pt_key(s.point_no)) s.id, s.point_no no, pt_key(s.point_no) k, s.easting x, s.northing y, s.elevation z from survey_points s join survey_files f on f.id = s.file_id
      where f.assignment_id = p and f.peran = 'rencana' and f.stage = 'raw' and s.easting is not null and s.northing is not null order by pt_key(s.point_no), s.id),
    u as (select s.id, s.point_no no, pt_key(s.point_no) k, s.easting x, s.northing y, s.elevation z from survey_points s where s.file_id in (select f.id from job_point_files(p) f where qa_ok(f.id)) and s.easting is not null and s.northing is not null and coalesce(code_base(s.code), '') not in ('bm','bmc','tbm','cp','gcp')),
    m1 as (select distinct on (r.id) r.id rid, u.id uid, 'nomor'::text cara from r join u on u.k = r.k and r.k <> '' where dist2d(u.x - r.x, u.y - r.y) <= 5 order by r.id, u.id desc),
    m2 as (select distinct on (r.id) r.id rid, u.id uid, 'terdekat'::text cara from r join u on abs(u.x - r.x) <= 1 and abs(u.y - r.y) <= 1 and dist2d(u.x - r.x, u.y - r.y) <= 1 where r.id not in (select rid from m1) and u.id not in (select uid from m1) order by r.id, dist2d(u.x - r.x, u.y - r.y)),
    m as (select * from m1 union all select * from m2),
    z as (select r.no, u.no ukur, m.cara, r.x rx, r.y ry, r.z rz, u.x ux, u.y uy, u.z uz, round(((u.x - r.x) * 100)::numeric, 1) de, round(((u.y - r.y) * 100)::numeric, 1) dn, round((dist2d(u.x - r.x, u.y - r.y) * 100)::numeric, 1) dh,
      case when r.z is not null and r.z <> 0 and u.z is not null then round(((u.z - r.z) * 100)::numeric, 1) end dz from r left join m on m.rid = r.id left join u on u.id = m.uid)
  select z.*, case when z.dh is null then null when t.th is null and t.tv is null then null else (t.th is null or z.dh <= t.th) and (t.tv is null or z.dz is null or abs(z.dz) <= t.tv) end from z, t $function$
;
CREATE OR REPLACE FUNCTION public.job_result(p uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a assignments%rowtype; t ref_job_type%rowtype; ids uuid[]; v_ren uuid[]; o jsonb; d jsonb; e int; g geometry; th numeric; tv numeric; begin
  if auth.uid() is not null and not can_see_assignment(p) then raise exception 'Job tidak ditemukan.'; end if;
  select * into a from assignments where id = p; select * into t from ref_job_type where key = a.job_type;
  select utm_epsg, coalesce(nullif(spec->>'toleransi_h_cm', '')::numeric, t.tol_h_cm), coalesce(nullif(spec->>'toleransi_v_cm', '')::numeric, t.tol_v_cm) into e, th, tv from projects where id = a.project_id;
  select array_agg(id) into ids from job_point_files(p) f where qa_ok(f.id);
  select array_agg(distinct f.id) into v_ren from survey_files f where f.assignment_id = p and f.peran = 'rencana' and f.stage = 'raw' and exists (select 1 from survey_points s where s.file_id = f.id);
  o := jsonb_build_object('jenis', a.job_type, 'siap', ids is not null, 'tol_h_cm', th, 'tol_v_cm', tv, 'epsg', e);
  if ids is not null then
    select o || jsonb_build_object('titik', count(*), 'z_min', min(elevation), 'z_max', max(elevation), 'z_rata', round(avg(elevation)::numeric, 3), 'e', jsonb_build_array(min(easting), max(easting)), 'n', jsonb_build_array(min(northing), max(northing))) into o from survey_points where file_id = any(ids);
    o := o || jsonb_build_object('kode', (select jsonb_agg(jsonb_build_object('kode', c, 'arti', dsc, 'kategori', fc, 'jumlah', n) order by n desc, c) from (select code_base(s.code) c, max(k.description) dsc, max(k.feature_class) fc, count(*) n from survey_points s left join survey_code_dictionary k on k.code = code_base(s.code) where s.file_id = any(ids) group by 1) z)); end if;
  if a.job_type in ('stake_out','bouwplank','verifikasi','as_built') then
    if v_ren is null then o := o || '{"rencana":0}'; elsif ids is not null then
      select jsonb_build_object('rencana', count(*), 'terukur', count(dh), 'belum', count(*) - count(dh), 'dh_rata', round(avg(dh), 1), 'dh_maks', max(dh), 'dh_rms', round(sqrt(avg(dh * dh)), 1), 'dz_rata', round(avg(dz), 1), 'dz_maks', max(abs(dz)), 'dz_rms', round(sqrt(avg(dz * dz)), 1), 'lolos', count(*) filter (where ok), 'luar', count(*) filter (where ok = false),
        'baris', jsonb_agg(jsonb_build_object('no', no, 'ukur', ukur, 'cara', cara, 'rx', rx, 'ry', ry, 'rz', rz, 'ux', ux, 'uy', uy, 'uz', uz, 'de', de, 'dn', dn, 'dh', dh, 'dz', dz, 'ok', ok) order by length(no), no)) into d from pasangan_rencana(p); o := o || d; end if;
  elsif a.job_type = 'batas' and ids is not null then
    with q as (select id, point_no no, easting x, northing y, elevation z, coalesce(code_base(code), '') k from survey_points where file_id = any(ids) and easting is not null and northing is not null),
      b as (select *, row_number() over (order by coalesce(substring(no from '\d+')::numeric, 0), no, id) i from q where k in (select code from survey_code_dictionary where batas = 'patok')),
      l as (select *, count(*) over () n, coalesce(lead(x) over (order by i), first_value(x) over (order by i)) x2, coalesce(lead(y) over (order by i), first_value(y) over (order by i)) y2, coalesce(lead(no) over (order by i), first_value(no) over (order by i)) no2 from b)
    select jsonb_build_object('patok', max(n), 'keliling_m', round(sum(dist2d(x2 - x, y2 - y))::numeric, 2), 'luas_m2', case when max(n) >= 3 then round(abs(sum(x * y2 - x2 * y) / 2)::numeric, 2) end,
      'baris', jsonb_agg(jsonb_build_object('no', no, 'kode', k, 'x', x, 'y', y, 'z', z, 'ke', no2, 'jarak', round(dist2d(x2 - x, y2 - y)::numeric, 3), 'azimut', round(((degrees(atan2(x2 - x, y2 - y)) + 360)::numeric % 360), 4)) order by i)) into d from l;
    if d->'baris' = 'null' then d := '{"patok":0}'; end if;      -- tidak ada titik berkode patok: tidak ada register dan luas
    select case when count(*) >= 3 then st_makepolygon(st_addpoint(st_makeline(st_makepoint((b->>'x')::float8, (b->>'y')::float8) order by i), st_makepoint((d->'baris'->0->>'x')::float8, (d->'baris'->0->>'y')::float8))) end into g from jsonb_array_elements(coalesce(d->'baris', '[]')) with ordinality z(b, i);
    o := o || d || jsonb_build_object('lain', (select jsonb_agg(jsonb_build_object('no', s.point_no, 'kode', k.code, 'peran', k.batas, 'x', s.easting, 'y', s.northing, 'z', s.elevation) order by k.batas, s.id) from survey_points s join survey_code_dictionary k on k.code = code_base(s.code) and k.batas in ('sengketa','desa') where s.file_id = any(ids) and s.easting is not null), 'sah', coalesce(st_isvalid(g), false), 'luas_proyek_m2', (select round(st_area(st_transform(boundary, e))::numeric, 2) from projects where id = a.project_id and boundary is not null));
  elsif a.job_type = 'bm_kontrol' and ids is not null then
    o := o || jsonb_build_object('baris', (select jsonb_agg(jsonb_build_object('no', point_no, 'kode', code, 'x', easting, 'y', northing, 'z', elevation, 'ket', description) order by point_no) from survey_points where file_id = any(ids) and (code_base(code) in ('bm','bmc','tbm','cp','gcp') or not exists (select 1 from survey_points where file_id = any(ids) and code_base(code) in ('bm','bmc','tbm','cp','gcp'))))); end if;
  return o || jsonb_build_object('surface', (select jsonb_agg(jsonb_build_object('id', id, 'nama', name, 'jenis', kind, 'luas_m2', area_2d_m2, 'z_min', z_min, 'z_max', z_max, 'z_rata', z_mean, 'titik', n_points, 'segitiga', n_triangles, 'lereng', stats->'lereng_rata_pct', 'kelas_lereng', stats->'kelas_lereng', 'anomali', stats->'anomali'->'jumlah', 'at', created_at) order by created_at desc) from surfaces where assignment_id = p),
    'volume', (select jsonb_agg(jsonb_build_object('id', id, 'nama', name, 'galian', cut_m3, 'timbunan', fill_m3, 'netto', net_m3, 'luas_galian', cut_area_m2, 'luas_timbunan', fill_area_m2, 'sel', cell_size, 'batas', boundary_source, 'at', created_at) order by created_at desc) from surface_comparisons where assignment_id = p)); end $function$
;
drop table if exists ketidaksesuaian, kesesuaian_unit, titik_desain, unit_bangunan, toleransi_konstruksi, ketelitian_alat, ref_tahap_unit cascade;
drop function if exists gambar_baca(uuid, uuid), titik_ajukan(jsonb), titik_berlaku(), titik_unit_pasang(), nilai_batas(numeric, numeric, numeric, numeric), titik_kunci(text), kesesuaian_hitung(uuid), kesesuaian_job(uuid), kesesuaian_sahkan(uuid, text), nc_putus(jsonb), toleransi_simpan(jsonb), ketelitian_simpan(jsonb), papan_unit(uuid), kesesuaian_rinci(uuid), tol_job(uuid);
delete from ref_param_olah where jenis = 'baca_gambar'; update ref_jenis_olah set aktif = false where jenis = 'baca_gambar'; update ref_design_element set aktif = false where kode = 'UNT'; update ref_job_opsi set active = false where grup = 'object' and kode in ('PCG', 'SLF', 'KLM', 'PLT');
delete from skema_migrasi where nomor = 87; notify pgrst, 'reload schema';
commit;
