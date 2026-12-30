-- =====================================================================
-- LGIP v3.5.0 — Fase 2 paket 2.1: syarat data per jenis pekerjaan
--   1. survey_code_dictionary.batas : kode mana yang menjadi patok batas (pbe, pbn, pbr, pbk, bt), titik sengketa (pbs),
--                                     dan batas desa (bds). Hanya patok yang membentuk garis dan luas.
--   2. ref_job_syarat.cara          : dari mana sebuah butir datang: unggah, hitung (LGIP), lapangan (berita acara), pilih
--   3. ref_job_syarat               : 23 butir yang disetujui Section Head 30 Desember 2026
--   4. pasangan_rencana()           : satu hitungan selisih titik rencana terhadap terpasang; dipakai job_result dan daftar_hasil
--   5. daftar_hasil()               : daftar patok, selisih, titik kontrol, dan berita acara dikenali menurut caranya; titik olahan dan
--                                     berkas turunan surface tidak lagi dihitung sebagai "Peta" atau "Data"
--   6. catat_aktivitas()            : butir data kerja yang wajib (titik rencana untuk stakeout) harus ada sebelum Job Mulai yang pertama
--   7. kontrol_serah(), patok_usul_batas() : titik kontrol yang diserahkan; usulan draf batas blok kelas B dari patok
-- Aman dijalankan ulang.
-- =====================================================================

alter table survey_code_dictionary add column if not exists batas text;
alter table survey_code_dictionary drop constraint if exists survey_code_dictionary_batas_check;
alter table survey_code_dictionary add constraint survey_code_dictionary_batas_check check (batas in ('patok', 'sengketa', 'desa'));
comment on column survey_code_dictionary.batas is 'Peran kode pada batas lahan: patok membentuk garis dan luas; sengketa dan desa hanya ditampilkan (v3.5.0)';
update survey_code_dictionary set batas = case when code in ('pbe', 'pbn', 'pbr', 'pbk', 'bt') then 'patok' when code = 'pbs' then 'sengketa' when code = 'bds' then 'desa' end where code in ('pbe', 'pbn', 'pbr', 'pbk', 'bt', 'pbs', 'bds') and batas is null;

alter table ref_job_syarat add column if not exists cara text not null default 'unggah';
alter table ref_job_syarat drop constraint if exists ref_job_syarat_cara_check;
alter table ref_job_syarat add constraint ref_job_syarat_cara_check check (cara in ('unggah', 'hitung', 'lapangan', 'pilih'));
comment on column ref_job_syarat.cara is 'Asal butir: unggah = berkas dari Data Processing; hitung = dihitung LGIP; lapangan = berita acara dari surveyor; pilih = dipilih dari data LGIP (v3.5.0)';
comment on column ref_job_syarat.wajib is 'Keluaran: harus ada atau diberi alasan di laporan. Data kerja: harus ada sebelum Job Mulai yang pertama (v3.5.0)';

insert into ref_job_syarat (objek, sifat, arah, k, nama, wajib, ket, sort, ingat, cara) values
  ('IRD', 'ukur', 'input', 'spesifikasi', 'Spesifikasi', false, 'Interval potongan melintang dan lebar koridor', 5, true, 'unggah'),
  ('IRD', 'ukur', 'hasil', 'peta', 'Peta situasi jalan', true, 'DXF, DWG atau PDF', 1, false, 'unggah'),
  ('IRD', 'ukur', 'hasil', 'data', 'Centerline dan potongan terukur', true, 'CSV atau LandXML', 2, false, 'unggah'),
  ('IRD', 'stakeout', 'input', 'titik', 'Titik rencana centerline', true, 'Centerline yang disetujui: CSV P,N,E,Z,D per interval stasiun', 3, true, 'unggah'),
  ('IRD', 'stakeout', 'input', 'gambar', 'Gambar rencana', false, 'DXF atau PDF', 2, true, 'unggah'),
  ('IRD', 'stakeout', 'hasil', 'data', 'Daftar koordinat patok centerline terpasang', true, 'Dari titik ukur yang lolos QA/QC', 1, false, 'hitung'),
  ('IRD', 'stakeout', 'hasil', 'selisih', 'Selisih rencana terhadap terpasang', true, 'Titik rencana dipasangkan dengan titik terpasang menurut nomor', 2, false, 'hitung'),
  ('UTL', 'ukur', 'input', 'spesifikasi', 'Spesifikasi', false, 'Daftar jenis utilitas yang diukur', 5, true, 'unggah'),
  ('UTL', 'ukur', 'input', 'existing', 'Data existing', false, 'Peta utilitas terakhir bila ada', 4, false, 'unggah'),
  ('STR', 'stakeout', 'input', 'titik', 'Titik rencana batas area kerja', true, 'CSV P,N,E,Z,D yang disetujui', 3, true, 'unggah'),
  ('STR', 'stakeout', 'hasil', 'data', 'Daftar koordinat terpasang', true, 'Dari titik ukur yang lolos QA/QC', 1, false, 'hitung'),
  ('STR', 'stakeout', 'hasil', 'selisih', 'Selisih rencana terhadap terpasang', true, 'Titik rencana dipasangkan dengan titik terpasang menurut nomor', 2, false, 'hitung'),
  ('STR', 'stakeout', 'hasil', 'peta', 'Peta serah terima', true, 'DXF, DWG atau PDF', 3, false, 'unggah'),
  ('STR', 'stakeout', 'hasil', 'ba', 'Berita acara serah terima bertanda tangan penerima', true, 'PDF bertanda tangan', 4, false, 'lapangan'),
  ('STR', 'stakeout', 'hasil', 'kontrol', 'Daftar titik kontrol yang diserahkan', true, 'BM dan CP yang dipakai kontraktor', 5, false, 'pilih'),
  ('STM', 'stakeout', 'input', 'titik', 'Titik rencana batas area kerja', true, 'CSV P,N,E,Z,D yang disetujui', 3, true, 'unggah'),
  ('STM', 'stakeout', 'hasil', 'data', 'Daftar koordinat terpasang', true, 'Dari titik ukur yang lolos QA/QC', 1, false, 'hitung'),
  ('STM', 'stakeout', 'hasil', 'selisih', 'Selisih rencana terhadap terpasang', true, 'Titik rencana dipasangkan dengan titik terpasang menurut nomor', 2, false, 'hitung'),
  ('STM', 'stakeout', 'hasil', 'peta', 'Peta serah terima', true, 'DXF, DWG atau PDF', 3, false, 'unggah'),
  ('STM', 'stakeout', 'hasil', 'ba', 'Berita acara serah terima bertanda tangan penerima', true, 'PDF bertanda tangan', 4, false, 'lapangan'),
  ('STM', 'stakeout', 'hasil', 'kontrol', 'Daftar titik kontrol yang diserahkan', true, 'BM dan CP yang dipakai kontraktor', 5, false, 'pilih'),
  ('*', 'stakeout', 'hasil', 'selisih', 'Selisih rencana terhadap terpasang', true, 'Titik rencana dipasangkan dengan titik terpasang menurut nomor', 2, false, 'hitung'),
  ('LBD', 'stakeout', 'hasil', 'selisih', 'Selisih rencana terhadap terpasang', true, 'Titik rencana dipasangkan dengan titik terpasang menurut nomor', 3, false, 'hitung'),
  ('LBD', 'stakeout', 'input', 'titik', 'Titik rencana patok batas', true, 'CSV P,N,E,Z,D yang disetujui', 3, true, 'unggah'),
  ('LBD', 'ukur', 'hasil', 'batas_draf', 'Usulan batas blok (draf)', false, 'Poligon patok terukur, kelas B, disahkan di Batas blok', 3, false, 'hitung'),
  ('BWP', 'stakeout', 'hasil', 'selisih', 'Selisih rencana terhadap terpasang', false, 'Dihitung bila titik rencana ada', 2, false, 'hitung'),
  ('BWP', 'stakeout', 'input', 'titik', 'Titik rencana', false, 'Koordinat yang disetujui (CSV P,N,E,Z,D)', 3, true, 'unggah'),
  ('TPO', 'ukur', 'input', 'batas', 'Batas area', false, 'KML, SHP, DXF, atau batas proyek yang berlaku', 1, true, 'unggah')
on conflict (objek, sifat, arah, k) do update set nama = excluded.nama, wajib = excluded.wajib, ket = excluded.ket, sort = excluded.sort, ingat = excluded.ingat, cara = excluded.cara;
update ref_job_syarat set wajib = true, ingat = true where objek = '*' and sifat = 'stakeout' and arah = 'input' and k = 'titik';
update ref_job_syarat set cara = 'hitung', ket = case when objek = 'LBD' and sifat = 'ukur' then 'Dari titik berkode patok (pbe, pbn, pbr, pbk, bt); unggah CSV hanya bila tidak ada' else 'Dari titik ukur yang lolos QA/QC' end
  where arah = 'hasil' and k = 'data' and (sifat = 'stakeout' or objek in ('LBD', 'BWP'));
update ref_job_syarat set cara = 'hitung' where arah = 'hasil' and k in ('kontur', 'dtm', 'volume', 'dispute', 'landbank', 'isu');

-- serah terima lewat stakeout memakai templat berita acara serah terima, bukan templat Stake Out umum
insert into ref_ba (objek, sifat, kode, nama, templat) select objek, 'stakeout', kode, nama, templat from ref_ba where sifat = 'ukur' and objek in ('STR', 'STM') on conflict (objek, sifat) do nothing;

create or replace function pasangan_rencana(p uuid) returns table (no text, ukur text, cara text, rx float8, ry float8, rz float8, ux float8, uy float8, uz float8, de numeric, dn numeric, dh numeric, dz numeric, ok boolean)
language sql stable security definer set search_path = public as $$
  with t as (select coalesce(nullif(s.spec->>'toleransi_h_cm', '')::numeric, j.tol_h_cm) th, coalesce(nullif(s.spec->>'toleransi_v_cm', '')::numeric, j.tol_v_cm) tv from assignments a join projects s on s.id = a.project_id left join ref_job_type j on j.key = a.job_type where a.id = p),
    r as (select distinct on (pt_key(s.point_no)) s.id, s.point_no no, pt_key(s.point_no) k, s.easting x, s.northing y, s.elevation z from survey_points s join survey_files f on f.id = s.file_id
      where f.assignment_id = p and f.peran = 'rencana' and f.stage = 'raw' and s.easting is not null and s.northing is not null order by pt_key(s.point_no), s.id),
    u as (select s.id, s.point_no no, pt_key(s.point_no) k, s.easting x, s.northing y, s.elevation z from survey_points s where s.file_id in (select f.id from job_point_files(p) f where qa_ok(f.id)) and s.easting is not null and s.northing is not null and coalesce(code_base(s.code), '') not in ('bm','bmc','tbm','cp','gcp')),
    m1 as (select distinct on (r.id) r.id rid, u.id uid, 'nomor'::text cara from r join u on u.k = r.k and r.k <> '' where dist2d(u.x - r.x, u.y - r.y) <= 5 order by r.id, u.id desc),
    m2 as (select distinct on (r.id) r.id rid, u.id uid, 'terdekat'::text cara from r join u on abs(u.x - r.x) <= 1 and abs(u.y - r.y) <= 1 and dist2d(u.x - r.x, u.y - r.y) <= 1 where r.id not in (select rid from m1) and u.id not in (select uid from m1) order by r.id, dist2d(u.x - r.x, u.y - r.y)),
    m as (select * from m1 union all select * from m2),
    z as (select r.no, u.no ukur, m.cara, r.x rx, r.y ry, r.z rz, u.x ux, u.y uy, u.z uz, round(((u.x - r.x) * 100)::numeric, 1) de, round(((u.y - r.y) * 100)::numeric, 1) dn, round((dist2d(u.x - r.x, u.y - r.y) * 100)::numeric, 1) dh,
      case when r.z is not null and r.z <> 0 and u.z is not null then round(((u.z - r.z) * 100)::numeric, 1) end dz from r left join m on m.rid = r.id left join u on u.id = m.uid)
  select z.*, case when z.dh is null then null when t.th is null and t.tv is null then null else (t.th is null or z.dh <= t.th) and (t.tv is null or z.dz is null or abs(z.dz) <= t.tv) end from z, t $$;
revoke all on function pasangan_rencana(uuid) from public, anon, authenticated;
comment on function pasangan_rencana(uuid) is 'Titik rencana dipasangkan dengan titik terpasang: nomor sama dalam 5 m, sisanya titik terdekat dalam 1 m (v3.5.0)';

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
    'volume', (select jsonb_agg(jsonb_build_object('id', id, 'nama', name, 'galian', cut_m3, 'timbunan', fill_m3, 'netto', net_m3, 'luas_galian', cut_area_m2, 'luas_timbunan', fill_area_m2, 'sel', cell_size, 'batas', boundary_source, 'at', created_at) order by created_at desc) from surface_comparisons where assignment_id = p)); end $function$;

CREATE OR REPLACE FUNCTION public.poligon_ukur(p uuid)
 RETURNS geometry
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare ids uuid[]; e int; g geometry; begin
  select p2.utm_epsg into e from assignments a join projects p2 on p2.id = a.project_id where a.id = p; select array_agg(id) into ids from job_point_files(p) f where qa_ok(f.id);
  with q as (select id, point_no no, easting x, northing y, coalesce(code_base(code), '') k from survey_points where file_id = any(ids) and easting is not null and northing is not null),
    b as (select x, y, row_number() over (order by coalesce(substring(no from '\d+')::numeric, 0), no, id) i from q where k in (select code from survey_code_dictionary where batas = 'patok'))
  select case when count(*) >= 3 then st_makepolygon(st_addpoint(st_makeline(st_makepoint(x, y) order by i), (array_agg(st_makepoint(x, y) order by i))[1])) end into g from b;
  if g is null then return null; end if; g := st_setsrid(g, e); if not st_isvalid(g) then return null; end if; return st_multi(st_transform(g, 4326)); end $function$;

CREATE OR REPLACE FUNCTION public.banding_area(p uuid, p_geojson jsonb DEFAULT NULL::jsonb, p_epsg integer DEFAULT 4326)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a assignments%rowtype; r geometry; u geometry; e int; ru geometry; uu geometry; kr geometry; lb geometry; o jsonb; begin
  select * into a from assignments where id = p; if not found or not can_see_assignment(p) or not (is_section_head() or has_role('data_processor')) then raise exception 'Hitungan ini untuk Data Processing dan Section Head.'; end if;
  select st_union(geom) into r from job_input where assignment_id = p and jenis = 'batas' and aktif and geom is not null; if r is null then select boundary into r from projects where id = a.project_id; end if; if r is null then raise exception 'Batas acuan belum ada. Unggah Batas area di Data kerja (KML, SHP atau DXF).'; end if;
  u := case when p_geojson is not null then geo_poly(p_geojson, p_epsg) else poligon_ukur(p) end; if u is null then raise exception 'Poligon hasil ukur belum terbentuk. Pastikan titik batas berkode patok (pbe, pbn, pbr, pbk, bt), lolos QA/QC, dan bernomor urut keliling, atau unggah poligonnya (KML, SHP, DXF).'; end if;
  select utm_epsg into e from projects where id = a.project_id; ru := st_makevalid(st_transform(r, e)); uu := st_makevalid(st_transform(u, e)); kr := st_collectionextract(st_difference(ru, uu), 3); lb := st_collectionextract(st_difference(uu, ru), 3);
  o := jsonb_build_object('luas_acuan_m2', round(st_area(ru)::numeric, 2), 'luas_ukur_m2', round(st_area(uu)::numeric, 2), 'irisan_m2', round(st_area(st_intersection(ru, uu))::numeric, 2), 'kurang_m2', round(st_area(kr)::numeric, 2), 'lebih_m2', round(st_area(lb)::numeric, 2), 'dispute_m2', round((st_area(kr) + st_area(lb))::numeric, 2), 'sumber', case when p_geojson is null then 'titik ukur' else 'berkas poligon' end);
  insert into analysis_runs (project_id, assignment_id, kind, params, result, result_geojson, run_by) values (a.project_id, p, 'area_dispute', '{}', o, jsonb_build_object('type', 'FeatureCollection', 'features', (select coalesce(jsonb_agg(jsonb_build_object('type', 'Feature', 'properties', jsonb_build_object('k', x.k), 'geometry', st_asgeojson(st_transform(x.g, 4326), 7)::jsonb)), '[]') from (values ('acuan', ru), ('ukur', uu), ('kurang', kr), ('lebih', lb)) x(k, g) where not st_isempty(x.g))), auth.uid());
  return o; end $function$;

CREATE OR REPLACE FUNCTION public.perbarui_landbank(p uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a assignments%rowtype; g geometry; l uuid; rg smallint; nm text; n int; begin
  select * into a from assignments where id = p; if not found or not can_see_assignment(p) or not (is_section_head() or has_role('data_processor')) then raise exception 'Data landbank diperbarui Data Processing atau Section Head.'; end if; if a.klas <> 'LAC' then raise exception 'Hanya untuk job Land Acquisition / Landbank.'; end if;
  select st_multi(st_collectionextract(st_union(st_setsrid(st_geomfromgeojson(x->>'geometry'), 4326)), 3)) into g from (select result_geojson from analysis_runs where assignment_id = p and kind = 'area_dispute' order by run_at desc limit 1) z, jsonb_array_elements(z.result_geojson->'features') x where x #>> '{properties,k}' = 'ukur';
  g := coalesce(g, poligon_ukur(p)); if g is null then raise exception 'Poligon hasil ukur belum terbentuk. Hitung selisih luas dulu, atau pastikan titik batas berkode patok (pbe, pbn, pbr, pbk, bt), lolos QA/QC, dan bernomor urut keliling.'; end if;
  select region_id into rg from projects where id = a.project_id; nm := coalesce((select name from ref_location where id = a.location_id), a.location_text, 'Tanpa blok'); perform pg_advisory_xact_lock(hashtext('landbank' || rg));
  select id into l from spatial_layers where region_id = rg and category = 'landbank' and style->>'sumber' = 'job' limit 1;
  if l is null then insert into spatial_layers (region_id, name, category, attr_fields, style, stage, created_by) values (rg, 'Landbank hasil ukur ' || (select name from regions where id = rg), 'landbank', array['blok','kode_job','luas_m2','tanggal'], '{"sumber":"job"}', 'processed', auth.uid()) returning id into l; end if;
  delete from spatial_features where layer_id = l and (attrs->>'job' = p::text or attrs->>'lokasi' = a.location_id::text and coalesce(attrs->>'bagian', '') = coalesce(a.bagian, ''));
  insert into spatial_features (layer_id, name, category, geom, attrs) values (l, nm, 'landbank', g, jsonb_build_object('blok', nm, 'bagian', a.bagian, 'lokasi', a.location_id, 'job', p, 'kode_job', a.job_code, 'luas_m2', round(st_area(g::geography)::numeric, 2), 'tanggal', to_char(now(), 'YYYY-MM-DD')));
  select count(*) into n from spatial_features where layer_id = l; update spatial_layers set feature_count = n where id = l; update assignments set kerja = coalesce(kerja, '{}') || jsonb_build_object('landbank', jsonb_build_object('at', now(), 'oleh', (select full_name from profiles where id = auth.uid()), 'layer', l)) where id = p;
  return jsonb_build_object('layer', l, 'luas_m2', round(st_area(g::geography)::numeric, 2), 'bidang', n); end $function$;

CREATE OR REPLACE FUNCTION public.daftar_hasil(p uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a assignments%rowtype; r record; o jsonb := '[]'; ada boolean; i text; v record; F jsonb; sf int; ids uuid[]; begin
  select * into a from assignments where id = p; if not found or a.category <> 'lapangan' then return o; end if;
  select coalesce(jsonb_agg(jsonb_build_object('l', metadata->>'luaran', 'k', kategori_berkas(stage::text, peran, format, file_name, metadata), 'j', metadata->>'jenis', 'f', format, 'n', coalesce(std_name, file_name), 't', metadata ? 'product' or parent_file_id is not null or exists (select 1 from survey_points s where s.file_id = survey_files.id))), '[]') into F from survey_files where assignment_id = p and stage <> 'raw' and peran = 'ukur' and metadata->>'product' is distinct from 'qfield_package' and metadata->>'product' is distinct from 'laporan';
  select count(*) into sf from surfaces where assignment_id = p; select array_agg(q.id) into ids from job_point_files(p) q where qa_ok(q.id);
  for r in select * from syarat_job(a, 'hasil') order by sort loop i := null;
    select string_agg(x->>'n', ', ') into i from jsonb_array_elements(F) x where x->>'l' = r.k or x->>'l' is null and case r.k when 'peta' then x->>'k' = 'gambar' and not (x->>'t')::boolean and coalesce(x->>'j', '') not in ('Cross Section','Long Section') when 'data' then x->>'k' = 'data' and not (x->>'t')::boolean when 'kontur' then x->>'j' = 'Topography' when 'dtm' then x->>'f' = 'LANDXML' when 'volume' then x->>'j' = 'Opname Volume' else false end; ada := i is not null;
    if r.k = 'data' and r.cara = 'hitung' then
      select count(*) filter (where a.job_type <> 'batas' and coalesce(code_base(s.code), '') not in ('bm','bmc','tbm','cp','gcp') or k.batas = 'patok') as n into v from survey_points s left join survey_code_dictionary k on k.code = code_base(s.code) where s.file_id = any(ids) and s.easting is not null;
      if v.n >= (case when a.job_type = 'batas' then 3 else 1 end) then ada := true; i := v.n || case when a.job_type = 'batas' then ' patok dari titik ukur' else ' titik dari data ukur' end;
      elsif not ada and a.job_type = 'batas' and ids is not null then i := 'Baru ' || v.n || ' titik berkode patok (pbe, pbn, pbr, pbk, bt)'; end if; end if;
    if r.k = 'selisih' then select count(*) as n, count(dh) as u, count(*) filter (where ok = false) as x, max(dh) as m into v from pasangan_rencana(p); ada := v.n > 0 and v.u = v.n;
      i := case when v.n = 0 then 'Titik rencana belum ada' else v.u || ' dari ' || v.n || ' titik terpasang' || coalesce(', selisih terbesar ' || replace(v.m::text, '.', ',') || ' cm', '') || case when v.x > 0 then ', ' || v.x || ' di luar toleransi' else '' end end; end if;
    if r.k = 'ba' then select count(*) as n into v from survey_files where assignment_id = p and kategori_berkas(stage::text, peran, format, file_name, metadata) = 'berita_acara'; if v.n > 0 then ada := true; i := v.n || ' berkas dari surveyor'; end if; end if;
    if r.k = 'kontrol' then select count(*) as n, string_agg(nama, ', ' order by nama) as s into v from titik_kontrol where id::text in (select jsonb_array_elements_text(coalesce(a.kerja #> '{kontrol,ids}', '[]'))); ada := v.n > 0; i := case when ada then v.n || ' titik: ' || v.s end; end if;
    if r.k = 'batas_draf' then select status, versi, luas_m2 into v from blok_batas where job_id = p order by dibuat_pada desc limit 1; if found then ada := true; i := case v.status when 'draf' then 'Draf' when 'berlaku' then 'Disahkan' when 'ditolak' then 'Ditolak' else 'Diganti' end || ', ' || replace(round((v.luas_m2 / 1e4)::numeric, 3)::text, '.', ',') || ' ha'; end if; end if;
    if r.k in ('kontur','dtm') and sf > 0 then ada := true; i := sf || ' surface di LGIP'; end if;
    if r.k = 'volume' then select cut_m3, fill_m3 into v from surface_comparisons where assignment_id = p order by created_at desc limit 1; if found then ada := true; i := 'Galian ' || round(v.cut_m3) || ' m³, timbunan ' || round(v.fill_m3) || ' m³'; end if; end if;
    if r.k = 'dispute' then select result->>'dispute_m2' as m into v from analysis_runs where assignment_id = p and kind = 'area_dispute' order by run_at desc limit 1; if found then ada := true; i := 'Selisih ' || replace(v.m, '.', ',') || ' m²'; end if; end if;
    if r.k = 'landbank' and a.kerja ? 'landbank' then ada := true; i := 'Data landbank diperbarui ' || coalesce(a.kerja #>> '{landbank,oleh}', ''); end if;
    if r.k = 'isu' then select count(*) as n, count(*) filter (where tanggapan is null) as b into v from job_isu where assignment_id = p; ada := v.b = 0; i := case when v.n = 0 then 'Tidak ada isu dari PIC' when v.b = 0 then v.n || ' isu sudah ditanggapi' else v.b || ' isu belum ditanggapi' end; end if;
    o := o || jsonb_build_object('k', r.k, 'nama', r.nama, 'wajib', r.wajib, 'ket', r.ket, 'cara', r.cara, 'ada', ada, 'isi', i); end loop; return o; end $function$;

CREATE OR REPLACE FUNCTION public.catat_aktivitas(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_id uuid := (p->>'id')::uuid; u uuid := auth.uid(); v_role text := my_role()::text; a assignments%rowtype; v_job uuid := nullif(p->>'assignment_id', '')::uuid; j text := coalesce(p->>'jenis', 'kegiatan'); t text; ke text := nullif(trim(p->>'kegiatan'), '');
v_at timestamptz := least(coalesce(nullif(p->>'at', '')::timestamptz, now()), now()); z text; tgl date; al uuid[]; al_lain text := nullif(trim(p->>'alat_lain'), ''); al0 uuid[]; k jsonb; s jsonb; pct numeric := nullif(p->>'progres', '')::numeric; est date := nullif(p->>'estimasi', '')::date; pic boolean; nm text; rep uuid; ganti boolean := false; pakai text; kb text := nullif(p->>'alat_kondisi', ''); kn text := nullif(trim(p->>'alat_catatan'), ''); kembali uuid[]; begin
if v_role is null then raise exception 'Akun belum aktif.'; end if; if v_id is null then raise exception 'Nomor catatan kosong.'; end if;
if exists (select 1 from aktivitas where id = v_id) then return (select jsonb_build_object('report_id', report_id, 'tahap', tahap) from aktivitas where id = v_id and user_id = u); end if;   -- kiriman ulang dari HP
if v_at < now() - interval '30 days' then raise exception 'Catatan lebih dari 30 hari tidak bisa dikirim lagi.'; end if;
z := coalesce((select timezone from regions where id = my_region()), 'Asia/Jakarta'); tgl := coalesce(nullif(p->>'tanggal', '')::date, (v_at at time zone z)::date); if tgl > (now() at time zone z)::date then raise exception 'Tanggal laporan belum tiba.'; end if;
al := array(select distinct x::uuid from jsonb_array_elements_text(coalesce(nullif(p->'alat', 'null'), '[]')) x); select full_name into nm from profiles where id = u;
if v_job is null then t := 'lain'; if j <> 'kegiatan' then raise exception 'Pilih job untuk mencatat mulai, status atau selesai.'; end if; if ke is null then raise exception 'Isi kegiatan yang dikerjakan.'; end if;
else
select * into a from assignments where id = v_job for update; if not found or not can_see_assignment(v_job) then raise exception 'Job tidak ditemukan atau bukan tugas Anda.'; end if;
t := case when a.category = 'studio' then 'studio' when v_role = 'data_processor' or is_section_head() and a.assigned_to <> u then 'olah' else 'lapangan' end;
pic := case when t = 'olah' then v_role = 'data_processor' or is_section_head() else a.assigned_to = u end;
if j <> 'kegiatan' then
if not pic then raise exception 'Status job dicatat oleh PIC job.'; end if;
if a.status in ('approved','cancelled') then raise exception 'Job % sudah ditutup.', a.job_code; end if; if a.job_approval <> 'approved' then raise exception 'Job ini belum disetujui Section Head.'; end if; if a.on_hold then raise exception 'Job sedang ditahan. Lanjutkan dulu job ini.'; end if; end if;
k := coalesce(a.kerja, '{}'); s := k->t; al0 := array(select x::uuid from jsonb_array_elements_text(coalesce(k->'alat', '[]')) x);
if j = 'mulai' then
if t = 'olah' and k #>> '{setuju,at}' is null then raise exception 'Periksa dan setujui dulu data dari PIC Surveyor.'; end if;
if t = 'lapangan' and a.job_type is distinct from 'reduksi_data' and cardinality(al) = 0 and al_lain is null then raise exception 'Pilih alat yang dipakai untuk job ini.'; end if;
if t = 'lapangan' and s->>'mulai' is null and exists (select 1 from jsonb_array_elements(daftar_input(v_job)) x where (x->>'wajib')::boolean and not (x->>'ada')::boolean) then
raise exception '% belum ada, jadi job ini belum bisa dimulai. Minta Data Processing atau Section Head melengkapinya di Data kerja.', (select string_agg(x->>'nama', ', ') from jsonb_array_elements(daftar_input(v_job)) x where (x->>'wajib')::boolean and not (x->>'ada')::boolean); end if;
if s->>'mulai' is not null and s->>'selesai' is null then ke := coalesce(ke, 'Job dilanjutkan'); else s := jsonb_build_object('mulai', v_at, 'pct', case when s is null then 0 else coalesce((s->>'pct')::numeric, 0) end, 'mulai_awal', coalesce(s->>'mulai_awal', s->>'mulai', v_at::text)); end if;
ke := coalesce(ke, case t when 'olah' then 'Mulai mengolah data' when 'studio' then 'Mulai job studio' else 'Mulai pengukuran' end); ganti := t = 'lapangan' and (cardinality(al) > 0 or al_lain is not null);
elsif j in ('status','selesai') then
if s->>'mulai' is null then raise exception 'Catat Job Mulai dulu.'; end if; if j = 'status' and s->>'selesai' is not null then raise exception 'Tahap ini sudah selesai. Tekan Job Mulai bila ada pekerjaan ulang.'; end if; if ke is null then raise exception 'Isi kegiatan yang dikerjakan.'; end if;
if j = 'selesai' then if s->>'selesai' is not null then return jsonb_build_object('tahap', t); end if; pct := 100; s := s || jsonb_build_object('selesai', v_at); end if;
ganti := t = 'lapangan' and (cardinality(al) > 0 or al_lain is not null) and (al <> al0 or al_lain is distinct from k->>'alat_lain');
elsif ke is null then raise exception 'Isi kegiatan yang dikerjakan.'; end if;
if kb in ('perlu_servis','rusak') and kn is null then raise exception 'Jelaskan kerusakan / keluhan alat.'; end if; if ganti then perform kunci_alat(al, v_job, u); end if;
if j <> 'kegiatan' then
s := s || jsonb_strip_nulls(jsonb_build_object('oleh', nm, 'oleh_id', u, 'at', v_at, 'catatan', left(ke, 200), 'pct', pct, 'est', est)); k := k || jsonb_build_object(t, s);
if ganti then k := (k - 'alat_lain') || jsonb_build_object('alat', to_jsonb(al), 'alat_oleh', nm, 'alat_at', v_at) || jsonb_strip_nulls(jsonb_build_object('alat_lain', al_lain)); end if;
if j = 'mulai' and t = 'lapangan' and cardinality(input_kurang(v_job)) > 0 then k := k || jsonb_build_object('data_kerja', jsonb_build_object('kurang', to_jsonb(input_kurang(v_job)), 'alasan', coalesce(nullif(trim(p->>'alasan_data'), ''), k #>> '{data_kerja,alasan}'), 'at', v_at));
perform notify_users(dp_wilayah(v_job) || array(select id from profiles where role in ('team_leader','admin') and active), 'data_kerja', 'Job dimulai, data kerja belum ada ' || a.job_code, 'Belum ada: ' || array_to_string(input_kurang(v_job), ', ') || '. Kirim bila tersedia' || coalesce('. Alasan: ' || nullif(trim(p->>'alasan_data'), ''), ''), v_job); end if;
update assignments set kerja = k, accepted_at = case when t = 'olah' then accepted_at else coalesce(accepted_at, v_at) end, accepted_by = case when t = 'olah' then accepted_by else coalesce(accepted_by, u) end,
status = case when t <> 'olah' and status in ('planned','returned') then 'in_progress' else status end, progress_pct = case when t = 'olah' or pct is null then progress_pct else greatest(progress_pct, pct) end, updated_at = now() where id = v_job; end if;
end if;
insert into aktivitas (id, user_id, assignment_id, tahap, jenis, tanggal, at, kegiatan, progres, estimasi, titik, luas, berkas, jam, produk, cuaca, kendala_kategori, kendala, alat, alat_lain, lat, lon, akurasi)
values (v_id, u, v_job, t, j, tgl, v_at, ke, pct, est, coalesce(nullif(p->>'titik', '')::int, 0), coalesce(nullif(p->>'luas', '')::numeric, 0), coalesce(nullif(p->>'berkas', '')::int, 0), nullif(p->>'jam', '')::numeric, nullif(trim(p->>'produk'), ''), nullif(p->>'cuaca', ''), nullif(p->>'kendala_kategori', ''), nullif(trim(p->>'kendala'), ''), case when ganti then al else '{}' end, case when ganti then al_lain end, nullif(p->>'lat', '')::float8, nullif(p->>'lon', '')::float8, nullif(p->>'akurasi', '')::numeric);
rep := susun_laporan(u, tgl, v_job); if rep is not null then update aktivitas set report_id = rep where user_id = u and tanggal = tgl and assignment_id = v_job; end if;
-- alat keluar tercatat sendiri; Data Processing tinggal mencatat saat alat kembali
if ganti then pakai := pakai_alat(al, al0, v_job, u, v_at, kb, coalesce(kn, 'Diganti alat lain'));
perform notify_users(dp_wilayah(v_job) || array(select id from profiles where role in ('team_leader','admin') and active), 'alat_dipakai', case when cardinality(al0) > 0 and j <> 'mulai' then 'Alat diganti ' else 'Job mulai, alat dipakai ' end || a.job_code, nm || ' memakai ' || coalesce(alat_teks(al, al_lain), '-') || coalesce('. Catatan: ' || pakai, ''), v_job);
elsif j = 'mulai' and t = 'olah' then perform notify_users(array(select id from profiles where role in ('team_leader','admin') and active) || a.assigned_to, 'olah_mulai', 'Data mulai diolah ' || a.job_code, nm || coalesce(' · perkiraan selesai ' || to_char(est, 'DD-MM-YYYY'), ''), v_job);
elsif j = 'mulai' then perform notify_users(array(select id from profiles where role in ('team_leader','admin') and active), 'job_mulai', 'Job mulai ' || a.job_code, nm || ' · ' || a.title, v_job); end if;
if j = 'selesai' and t = 'lapangan' and kb in ('baik','perlu_servis','rusak') then kembali := lepas_alat(null, v_job, kb, coalesce(kn, 'Dikembalikan PIC saat Job Selesai'), v_at); end if;
if j = 'selesai' and t = 'lapangan' then perform notify_users(dp_wilayah(v_job) || array(select id from profiles where role in ('team_leader','admin') and active), 'ukur_selesai', 'Pengukuran selesai ' || a.job_code, concat_ws('. ', ke, case when kb = 'baik' then 'Alat dikembalikan, kondisi baik: ' when kb = 'perlu_servis' then 'Alat dikembalikan, PERLU PERBAIKAN (' || kn || '): ' when kb = 'rusak' then 'Alat dikembalikan, RUSAK (' || kn || '): ' else 'Alat masih dibawa petugas: ' end || alat_teks(array(select x::uuid from jsonb_array_elements_text(coalesce(k->'alat', '[]')) x), k->>'alat_lain')), v_job); end if;
return jsonb_build_object('report_id', rep, 'tahap', t); end $function$;

CREATE OR REPLACE FUNCTION public.siapkan_input()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare a assignments%rowtype; z uuid; f survey_files%rowtype; n int := 0; k text[]; tk boolean; begin
if new.category <> 'lapangan' or new.job_approval <> 'approved' then return new; end if; if tg_op = 'UPDATE' and old.job_approval = 'approved' and new.lanjutan_dari is not distinct from old.lanjutan_dari then return new; end if;
select * into a from assignments where id = new.id; z := coalesce(a.lanjutan_dari, (select id from assignments q where q.location_id = a.location_id and q.status = 'approved' and q.id <> a.id and exists (select 1 from hasil_final(q.id)) order by q.updated_at desc limit 1));
tk := exists (select 1 from syarat_job(a, 'input') x where x.k = 'titik' and x.ingat);
if z is not null then for f in select * from hasil_final(z) order by (exists (select 1 from survey_points s where s.file_id = hasil_final.id)) desc, uploaded_at desc limit 6 loop
perform pasang_input(a, f, 'existing', 'otomatis');
if a.lanjutan_dari is not null and tk and n = 0 and exists (select 1 from survey_points where file_id = f.id) and not exists (select 1 from job_input where assignment_id = a.id and jenis = 'titik' and aktif) then perform pasang_input(a, f, 'titik', 'otomatis'); n := 1; end if; end loop; end if;
k := input_kurang(a.id); if cardinality(k) > 0 and (tg_op = 'INSERT' or old.job_approval is distinct from 'approved') then perform notify_users(dp_wilayah(a.id), 'data_kerja', 'Siapkan data kerja ' || a.job_code, 'Belum ada: ' || array_to_string(k, ', ') || case when exists (select 1 from jsonb_array_elements(daftar_input(a.id)) x where (x->>'wajib')::boolean and not (x->>'ada')::boolean) then '. Titik rencana harus ada sebelum job dimulai.' else '. Kirim bila tersedia, job tetap bisa berjalan tanpa data ini.' end, a.id); end if; return new; end $function$;

CREATE OR REPLACE FUNCTION public.set_spek(p uuid, p_spek jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare a assignments%rowtype; begin a := boleh_input(p);
  update assignments set spek = (select coalesce(jsonb_object_agg(key, trim(value)), '{}') from jsonb_each_text(coalesce(p_spek, '{}')) where key in ('interval_kontur','skala','prioritas','interval_potongan','lebar_koridor','jenis_utilitas') and nullif(trim(value), '') is not null), updated_at = now() where id = p; perform kabari_input(p, 'Spesifikasi diperbarui'); end $function$;

create or replace function kontrol_serah(p uuid, p_ids uuid[]) returns jsonb language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; n int; begin
  select * into a from assignments where id = p for update; if not found or not can_see_assignment(p) or not (is_section_head() or has_role('data_processor') or a.assigned_to = auth.uid()) then raise exception 'Titik kontrol dipilih PIC job, Data Processing, atau Section Head.'; end if;
  if a.status in ('approved', 'cancelled') then raise exception 'Job ini sudah ditutup.'; end if;
  select count(*) into n from titik_kontrol where id = any(p_ids) and aktif; if n <> cardinality(array(select distinct unnest(p_ids))) then raise exception 'Ada titik kontrol yang tidak ditemukan atau sudah tidak aktif.'; end if;
  update assignments set kerja = case when n = 0 then coalesce(kerja, '{}') - 'kontrol' else coalesce(kerja, '{}') || jsonb_build_object('kontrol', jsonb_build_object('ids', to_jsonb(array(select distinct unnest(p_ids))), 'at', now(), 'oleh', (select full_name from profiles where id = auth.uid()))) end, updated_at = now() where id = p;
  return jsonb_build_object('jumlah', n); end $$;

create or replace function patok_usul_batas(p uuid, p_metode text default 'gnss_rtk') returns jsonb language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; h jsonb; l ref_location%rowtype; d date; begin
  select * into a from assignments where id = p; if not found or not can_see_assignment(p) or not (is_section_head() or has_role('data_processor')) then raise exception 'Usulan batas dibuat Data Processing atau Section Head.'; end if;
  if p_metode not in ('gnss_rtk', 'gnss_statik', 'total_station') then raise exception 'Pilih cara ukur: GNSS RTK, GNSS statik, atau total station.'; end if;
  select * into l from ref_location where id = a.location_id; if not found then raise exception 'Job ini belum terikat ke blok.'; end if;
  if exists (select 1 from blok_batas where job_id = p and status = 'draf') then raise exception 'Usulan dari job ini sudah ada. Sahkan atau tolak dulu di Batas blok.'; end if;
  h := job_result(p); if coalesce((h->>'patok')::int, 0) < 3 then raise exception 'Butuh minimal 3 titik berkode patok (pbe, pbn, pbr, pbk, bt) yang lolos QA/QC.'; end if;
  if not (h->>'sah')::boolean then raise exception 'Garis batas berpotongan. Periksa urutan nomor patok dulu.'; end if;
  select max(survey_date) into d from job_point_files(p) f where qa_ok(f.id);
  return batas_masuk(jsonb_build_object('blok', coalesce(l.id_lokasi, l.code), 'kelas', 'B', 'epsg', (h->>'epsg')::int, 'metode', p_metode, 'tanggal_ukur', coalesce(d, a.work_date), 'job', a.job_code, 'berkas', 'Patok job ' || a.job_code, 'catatan', 'Diusulkan LGIP dari titik berkode patok',
    'titik', (select jsonb_agg(jsonb_build_object('no', o, 'nama', b->>'no', 'x', b->'x', 'y', b->'y', 'z', b->'z') order by o) from jsonb_array_elements(h->'baris') with ordinality q(b, o)))); end $$;
revoke all on function kontrol_serah(uuid, uuid[]), patok_usul_batas(uuid, text) from public, anon;
grant execute on function kontrol_serah(uuid, uuid[]), patok_usul_batas(uuid, text) to authenticated;

select catat_migrasi(69, '69_v350.sql', null, 'Paket 2.1: syarat data per jenis pekerjaan, kode patok, selisih stakeout, titik rencana wajib');
notify pgrst, 'reload schema';
