-- =====================================================================
-- LGIP v3.12.0 — layer acuan (KMZ, LandXML, GeoTIFF, PNG/JPG), foto udara, saringan lahan, gorong-gorong, ringkasan dan tumpang tindih blok. Jalankan setelah 74.
--   Butuh worker 2.6.0. Aman dijalankan ulang. Tidak ada data yang dihapus.
-- =====================================================================
alter table processing_jobs drop constraint if exists processing_jobs_kind_check;
alter table processing_jobs add constraint processing_jobs_kind_check check (kind in ('ingest', 'transform', 'terrain', 'surface_compare', 'civil3d_export', 'civil3d_import', 'layer_import', 'qfield_package', 'qfield_import', 'uav', 'saring_lahan'));
insert into ref_jenis_olah (jenis, nama, urut) values ('uav', 'Foto udara', 10), ('saring_lahan', 'Saringan lahan', 11) on conflict (jenis) do nothing;
insert into ref_param_olah (jenis, nama, jenis_nilai, satuan, wajib, bawaan, minimum, maksimum, pilihan, uraian, urut) values
  ('layer_import', 'raster', 'ya_tidak', null, false, null, null, null, null, 'ZIP berisi gambar dan berkas dunianya, bukan SHP', 111),
  ('layer_import', 'maks_piksel', 'bulat', 'piksel', false, '4096', 512, 8192, null, 'Sisi terpanjang gambar yang ditampilkan di peta', 112),
  ('terrain', 'gorong', 'daftar', null, false, null, null, null, null, 'Gorong-gorong: daftar [E hulu, N hulu, E hilir, N hilir]', 113),
  ('uav', 'name', 'teks', null, false, null, null, null, null, 'Nama surface DSM', 121),
  ('uav', 'titik_cek', 'teks', null, false, null, null, null, null, 'Titik cek independen: nomor, E, N, Z, dan bila ada dE, dN', 122),
  ('uav', 'gsd_cm', 'bilangan', 'cm', false, null, 0.1, 100, null, 'Ukuran piksel di tanah menurut laporan pengolahan foto', 123),
  ('uav', 'orthofoto', 'teks', null, false, null, null, null, null, 'Nama layer orthofoto yang berpasangan', 124),
  ('uav', 'cell', 'bilangan', 'm', false, null, 0.05, 20, null, 'Jarak titik surface; kosong berarti dihitung dari luas', 125),
  ('uav', 'boundary', 'pilihan_objek', null, false, '"project"', null, null, '["project", "none", "hull"]', 'Batas pemotongan DSM', 126),
  ('uav', 'boundary_buffer', 'bilangan', 'm', false, '0', 0, 500, null, 'Pelebaran batas untuk data perimeter', 127),
  ('uav', 'contour_minor', 'bilangan', 'm', false, '0.5', 0.05, 50, null, 'Interval kontur minor', 128),
  ('uav', 'contour_major', 'bilangan', 'm', false, '2.5', 0.1, 250, null, 'Interval kontur mayor', 129),
  ('saring_lahan', 'surface_id', 'pengenal', null, true, null, null, null, null, 'Surface sumber lereng dan elevasi', 141),
  ('saring_lahan', 'name', 'teks', null, false, null, null, null, null, 'Nama saringan', 142),
  ('saring_lahan', 'kriteria', 'daftar', null, true, null, null, null, null, 'Kriteria berbobot: nama, jenis (lereng, elevasi, jarak), bobot, batas nilai, layer_id', 143),
  ('saring_lahan', 'larangan', 'daftar', null, false, null, null, null, null, 'Daerah yang dikeluarkan: layer dan jarak, lereng terbesar, atau genangan', 144),
  ('saring_lahan', 'cell', 'bilangan', 'm', false, '2', 0.5, 50, null, 'Ukuran sel hitungan', 145),
  ('saring_lahan', 'boundary', 'pilihan_objek', null, false, '"project"', null, null, '["project", "none", "hull"]', 'Area yang dinilai', 146)
on conflict (jenis, nama) do nothing;
alter table spatial_layers add column if not exists raster jsonb;
alter table spatial_layers drop constraint if exists spatial_layers_category_check;
alter table spatial_layers add constraint spatial_layers_category_check check (category in ('masterplan', 'landbank', 'batas_legal', 'batas_ukur', 'tata_guna', 'jalan', 'utilitas', 'sungai_sempadan', 'breakline', 'rencana', 'lainnya', 'orthofoto', 'citra'));
comment on column spatial_layers.raster is 'Layer gambar: wadah, alamat, batas [[S,W],[N,E]], EPSG dan resolusi asli. Kosong berarti layer vektor';

-- foto udara dan saringan harus terikat ke job, sama seperti terrain
do $$ declare d text := pg_get_functiondef('processing_gate()'::regprocedure); begin if d !~ '''uav''' then
  d := replace(d, '''civil3d_export'',''civil3d_import'') and new.assignment_id is null', '''civil3d_export'',''civil3d_import'',''uav'') and new.assignment_id is null'); if d !~ '''uav''' then raise exception 'processing_gate tidak dikenali; skrip dihentikan'; end if; execute d; end if; end $$;

-- gorong-gorong disimpan pada surface
create or replace function surface_gorong(p_surface uuid, p_garis jsonb) returns int language plpgsql security definer set search_path = public as $$ declare s surfaces%rowtype; begin
  if not can_process() then raise exception 'Gorong-gorong disimpan oleh Data Processing atau Section Head.'; end if;
  select * into s from surfaces where id = p_surface and project_id in (select visible_projects()) for update; if not found then raise exception 'Surface tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  if jsonb_typeof(p_garis) is distinct from 'array' or jsonb_array_length(p_garis) > 200 or exists (select 1 from jsonb_array_elements(p_garis) g where jsonb_typeof(g) <> 'array' or jsonb_array_length(g) <> 4 or exists (select 1 from jsonb_array_elements(g) v where jsonb_typeof(v) <> 'number')) then raise exception 'Setiap gorong-gorong berisi E dan N hulu, lalu E dan N hilir.'; end if;
  update surfaces set stats = coalesce(stats, '{}') || jsonb_build_object('gorong', p_garis) where id = p_surface; return jsonb_array_length(p_garis); end $$;

-- ringkasan satu blok dan tumpang tindih batas
create or replace function blok_ringkas(p_loc uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$ declare l ref_location%rowtype; begin
  if my_role() is null or is_scoped() and not boleh_blok(p_loc) then raise exception 'Blok ini di luar wilayah kerja Anda.'; end if; select * into l from ref_location where id = p_loc; if not found then raise exception 'Blok tidak ditemukan.'; end if;
  return jsonb_build_object('id_lokasi', l.id_lokasi, 'nama', l.name, 'klasifikasi', l.klas,
    'batas', (select jsonb_build_object('kelas', b.kelas, 'versi', b.versi, 'luas_m2', b.luas_m2, 'keliling_m', b.keliling_m, 'metode', b.metode, 'tanggal', b.tanggal_ukur) from blok_batas b where b.location_id = l.id and b.status = 'berlaku' limit 1),
    'job', (select jsonb_build_object('jumlah', count(*), 'selesai', count(*) filter (where status = 'approved'), 'berjalan', count(*) filter (where status not in ('approved', 'cancelled')), 'terakhir', max(work_date)) from assignments where location_id = l.id),
    'surface', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'nama', s.name, 'jenis', s.kind, 'luas_m2', s.area_2d_m2, 'z_min', s.z_min, 'z_max', s.z_max, 'at', s.created_at, 'lereng', s.stats->'lereng_rata_pct', 'le90', (select u.le90_m from uji_surface u where u.surface_id = s.id order by u.at desc limit 1)) order by s.created_at desc), '[]') from (select * from surfaces where project_id = l.project_id order by created_at desc limit 5) s),
    'saringan', (select jsonb_build_object('id', a.id, 'at', a.run_at, 'nama', a.result->'nama', 'luas_m2', a.result->'luas_m2', 'efektif_m2', a.result->'luas_efektif_m2', 'persen', a.result->'persen_efektif') from analysis_runs a where a.project_id = l.project_id and a.kind = 'saring_lahan' order by a.run_at desc limit 1),
    'tumpang', (select coalesce(jsonb_agg(t order by t.luas_m2 desc), '[]') from (select o.name nama, o.id_lokasi, b2.kelas, round(st_area(st_intersection(b1.geom, b2.geom)::geography)::numeric, 1) luas_m2 from blok_batas b1 join blok_batas b2 on b2.status = 'berlaku' and b2.location_id <> b1.location_id and st_intersects(b1.geom, b2.geom) join ref_location o on o.id = b2.location_id where b1.location_id = l.id and b1.status = 'berlaku') t where t.luas_m2 > 1)); end $$;
create or replace function blok_tumpang(p_min numeric default 1) returns table (a uuid, nama_a text, kelas_a text, b uuid, nama_b text, kelas_b text, luas_m2 numeric, persen_a numeric) language sql stable security definer set search_path = public as $$
  select * from (select x.location_id, la.name, x.kelas, y.location_id, lb.name, y.kelas, round(st_area(st_intersection(x.geom, y.geom)::geography)::numeric, 1) l, round((100 * st_area(st_intersection(x.geom, y.geom)::geography) / nullif(st_area(x.geom::geography), 0))::numeric, 2)
    from blok_batas x join blok_batas y on x.location_id < y.location_id and x.status = 'berlaku' and y.status = 'berlaku' and st_intersects(x.geom, y.geom) join ref_location la on la.id = x.location_id join ref_location lb on lb.id = y.location_id
    where (select my_role()) is not null and (not (select is_scoped()) or x.location_id in (select visible_locations()) and y.location_id in (select visible_locations()))) q where l > p_min order by l desc $$;

-- pemeriksaan integritas: report_id pada serah data menunjuk ke laporan pengolahan
do $$ declare d text := pg_get_functiondef('integritas_periksa()'::regprocedure); begin if d ~ '''data_handovers'', ''report_id'', ''field_reports''' then execute replace(d, '''data_handovers'', ''report_id'', ''field_reports''', '''data_handovers'', ''report_id'', ''processing_reports'''); end if; end $$;

-- run_qaqc ditulis utuh supaya teksnya sama di repo, staging, dan produksi
CREATE OR REPLACE FUNCTION public.run_qaqc(p_file uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  f survey_files;
  pr projects;
  v_run uuid;
  n int;
  r record;
  p jsonb;
  v_pen_pt numeric; v_pen_file numeric; v_score numeric;
  v_crit_pt int; v_crit_file int; v_warn int; v_info int; v_result text;
begin
  if current_setting('lgip.system', true) is distinct from 'on' and not can_process() then
    raise exception 'Hanya Data Processing / Section Head.'; end if;
  select * into f from survey_files where id = p_file;
  if f.id is null then raise exception 'Berkas tidak ditemukan'; end if;
  select * into pr from projects where id = f.project_id;
  if current_setting('lgip.system', true) is distinct from 'on' and not can_see_project(pr.id) then
    raise exception 'Di luar regional Anda'; end if;

  select count(*) into n from survey_points where file_id = f.id;
  insert into qaqc_runs (project_id, file_id, total_points, result) values (f.project_id, f.id, n, 'fail')
  returning id into v_run;

  -- titik dalam sistem proyeksi asli (meter) untuk uji jarak
  drop table if exists _q;
  create temp table _q on commit drop as
    select id, point_no, easting, northing, elevation, code, description, geom, line_no, ctrl, attrs,
           case when easting is not null and northing is not null
                then st_setsrid(st_makepoint(easting, northing), pr.utm_epsg) end as g
    from survey_points where file_id = f.id and coalesce(code, '') not in ('xx','ab-xx');
  create index on _q using gist (g);
  analyze _q;

  for r in select * from qaqc_rules where active loop
    p := r.params;
    if r.code = 'Q01_MISSING_COORD' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, id, r.code, r.severity, format('Titik %s tanpa koordinat E/N', coalesce(point_no,'?')), r.recommendation
      from _q where g is null;

    elsif r.code = 'Q02_DUP_POINTNO' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, id, r.code, r.severity, format('Nomor titik %s muncul %s kali', point_no, c), r.recommendation
      from (select id, point_no, count(*) over (partition by point_no) c from _q where point_no is not null) x
      where c > 1;

    elsif r.code = 'Q03_DUP_COORD' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, b.id, r.code, r.severity,
             format('Titik %s berjarak %s m dari titik %s', b.point_no, round(st_distance(a.g,b.g)::numeric,3), a.point_no),
             r.recommendation
      from _q a join _q b on a.id < b.id and st_dwithin(a.g, b.g, coalesce((p->>'tol_m')::numeric, 0.02));

    elsif r.code = 'Q04_INVALID_ELEV' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, id, r.code, r.severity,
             format('Titik %s elevasi %s', coalesce(point_no,'?'), coalesce(elevation::text,'kosong')), r.recommendation
      from _q
      where elevation is null or elevation = 0
         or elevation < coalesce((p->>'min')::numeric, -50) or elevation > coalesce((p->>'max')::numeric, 3500);

    elsif r.code = 'Q05_ELEV_OUTLIER' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, q.id, r.code, r.severity,
             format('Titik %s Z=%s, median tetangga %s (selisih %s m, %s tetangga)',
                    q.point_no, round(q.elevation::numeric,3), round(nb.med::numeric,3),
                    round(abs(q.elevation - nb.med)::numeric,3), nb.cnt),
             r.recommendation
      from _q q
      cross join lateral (
        select count(*) cnt,
               percentile_cont(0.5) within group (order by o.elevation) med
        from _q o
        where o.id <> q.id and o.g is not null and o.elevation is not null and o.elevation <> 0
          and st_dwithin(o.g, q.g, coalesce((p->>'radius_m')::numeric, 30))
      ) nb
      cross join lateral (
        select percentile_cont(0.5) within group (order by abs(o.elevation - nb.med)) mad
        from _q o
        where o.id <> q.id and o.g is not null and o.elevation is not null and o.elevation <> 0
          and st_dwithin(o.g, q.g, coalesce((p->>'radius_m')::numeric, 30))
      ) m
      where q.g is not null and q.elevation is not null and q.elevation <> 0
        and nb.cnt >= coalesce((p->>'min_neighbors')::int, 4)
        and abs(q.elevation - nb.med) > greatest(coalesce((p->>'k')::numeric, 4) * 1.4826 * coalesce(m.mad, 0),
                                                 coalesce((p->>'min_abs_m')::numeric, 1.0));

    elsif r.code = 'Q06_UNKNOWN_CODE' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, q.id, r.code, r.severity, format('Titik %s kode "%s" tidak ada di standar MPD-SVY-STD-01', q.point_no, coalesce(q.description, q.code, '')), r.recommendation
      from _q q left join survey_code_dictionary d on d.code = code_base(q.code) and d.active
      where d.code is null;

    elsif r.code = 'Q07_MISSING_DESC' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, id, r.code, r.severity, format('Titik %s tanpa deskripsi', coalesce(point_no,'?')), r.recommendation
      from _q where coalesce(trim(description),'') = '';

    elsif r.code = 'Q08_OUTSIDE_BOUNDARY' and exists (select 1 from batas_kerja(pr.id)) then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, id, r.code, r.severity, format('Titik %s di luar %s + %s m', point_no, k.sumber, coalesce(p->>'buffer_m','200')), r.recommendation
      from _q cross join batas_kerja(pr.id) k where g is not null and not st_dwithin(st_transform(k.geom, pr.utm_epsg), g, coalesce((p->>'buffer_m')::numeric, 200));

    elsif r.code = 'Q09_MISSING_CRS' then
      if coalesce(trim(f.crs_horizontal),'') = '' or coalesce(trim(f.crs_vertical),'') = '' then
        insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
        values (v_run, r.code, r.severity, 'CRS horizontal / vertikal berkas belum diisi', r.recommendation);
      elsif f.epsg is null or f.datum_tinggi is null then
        insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
        values (v_run, r.code, r.severity, concat_ws('. ', case when f.epsg is null then 'CRS ' || f.crs_horizontal || ' tidak ada di data induk' end, case when f.datum_tinggi is null then 'Datum tinggi ' || f.crs_vertical || ' tidak ada di data induk' end), 'Pilih CRS dan datum dari daftar, atau minta Section Head menambahkannya di Data induk.');
      end if;

    elsif r.code = 'Q10_MISSING_META' then
      if coalesce(trim(f.instrument),'') = '' or coalesce(trim(f.column_order),'') = '' then
        insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
        values (v_run, r.code, r.severity, 'Instrumen / urutan kolom belum diisi', r.recommendation);
      end if;

    elsif r.code = 'Q12_INSTRUMENT_CAL' then
      -- instrumen harus laik pakai (kalibrasi berlaku) pada tanggal ukur
      if f.equipment_id is not null and not equipment_usable(f.equipment_id, coalesce(f.survey_date, f.uploaded_at::date)) then
        insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
        values (v_run, r.code, r.severity,
                format('Instrumen %s tidak laik pada %s (%s)', (select code from equipment where id = f.equipment_id),
                       coalesce(f.survey_date, f.uploaded_at::date), equipment_cal_status(f.equipment_id, coalesce(f.survey_date, f.uploaded_at::date))),
                r.recommendation);
      end if;

    elsif r.code = 'Q13_INSTRUMENT_UNSET' then
      if f.equipment_id is null and f.metadata->>'product' is null then
        insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
        values (v_run, r.code, r.severity, 'Instrumen ukur belum dipilih dari register', r.recommendation);
      end if;

    elsif r.code = 'Q14_LINE_CONTROL' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, min(q.id), r.code, r.severity, format('%s%s: %s titik, %s', q.code, coalesce(q.line_no::text, ''), count(*),
               case when not bool_or(coalesce(q.ctrl, '') ~ '\mb\M' or coalesce(q.ctrl, '') ~ '\mc\M') then 'tanpa kontrol b (mulai)' else 'tidak diakhiri e atau c' end), r.recommendation
      from _q q join survey_code_dictionary d on d.code = code_base(q.code) and d.geom_type <> 'point'
      group by q.code, q.line_no having count(*) > 1 and (not bool_or(coalesce(q.ctrl, '') ~ '\m(b|c)\M') or not bool_or(coalesce(q.ctrl, '') ~ '\m(e|c)\M'));

    elsif r.code = 'Q15_ATTR_MISSING' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, q.id, r.code, r.severity, format('Titik %s kode %s tanpa nm=', q.point_no, q.code), r.recommendation
      from _q q join survey_code_dictionary d on d.code = code_base(q.code) and d.attrs like 'nm=%' where not coalesce(q.attrs, '{}') ? 'nm';

    elsif r.code = 'Q16_WRONG_ZONE' then
      insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
      select v_run, r.code, r.severity, format('Data ukur jatuh %s km dari blok %s. Zona proyek %s%s', coalesce(d.j->>'km', 'lebih dari 1.000'), l.name, crs_label(pr.utm_epsg), coalesce('. Kemungkinan ' || nullif(d.j->>'sebab', ''), '')), r.recommendation
      from ref_location l cross join lateral (select duga_crs(percentile_cont(.5) within group (order by easting), percentile_cont(.5) within group (order by northing), pr.utm_epsg, coalesce(st_y(st_centroid(pr.boundary)), l.lat), coalesce(st_x(st_centroid(pr.boundary)), l.lon), coalesce((p->>'km')::float8, 25)) j from _q where easting is not null) d
      where l.project_id = pr.id and l.kind <> 'umum' and l.lat is not null and not (d.j->>'ok')::boolean limit 1;
    elsif r.code = 'Q17_BM_DIFF' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, x.id, r.code, case when x.dh > (p->>'h_kritis')::numeric or abs(x.dv) > (p->>'v_kritis')::numeric then 'critical' else 'warning' end::severity, format('Titik kontrol %s berbeda %s cm horizontal%s dari nilai terdaftar', x.nama, x.dh, coalesce(' dan ' || x.dv || ' cm vertikal', '')), r.recommendation
      from (select q.id, t.nama, round((st_distance(st_makepoint(q.easting, q.northing), st_setsrid(st_transform(st_setsrid(st_makepoint(t.e, t.n), t.epsg), pr.utm_epsg), 0)) * 100)::numeric, 1) dh, case when t.z is not null and q.elevation is not null then round(((q.elevation - t.z) * 100)::numeric, 1) end dv
        from _q q join titik_kontrol t on t.aktif and t.region_id = pr.region_id and pt_key(t.nama) = pt_key(q.point_no) and pt_key(q.point_no) <> '' where q.easting is not null and code_base(q.code) in ('bm','bmc','tbm','cp','gcp','chk')) x where x.dh > (p->>'h_cm')::numeric or abs(x.dv) > (p->>'v_cm')::numeric;
    elsif r.code = 'Q11_BM_MISSING' then
      if n > 0 and not exists (select 1 from _q where code_base(code) in ('bm','bmc','tbm','cp','gcp')) then
        insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
        values (v_run, r.code, r.severity, 'Tidak ada titik BM/CP dalam berkas', r.recommendation);
      end if;
    end if;
  end loop;

  select coalesce(sum(qr.weight) filter (where i.point_id is not null), 0),
         coalesce(sum(qr.weight) filter (where i.point_id is null), 0),
         count(*) filter (where i.severity = 'critical' and i.point_id is not null),
         count(*) filter (where i.severity = 'critical' and i.point_id is null),
         count(*) filter (where i.severity = 'warning'),
         count(*) filter (where i.severity = 'info')
    into v_pen_pt, v_pen_file, v_crit_pt, v_crit_file, v_warn, v_info
  from qaqc_issues i join qaqc_rules qr on qr.code = i.rule_code
  where i.run_id = v_run;

  v_score := greatest(0, round(100 - case when n > 0 then 100 * v_pen_pt / (3.0 * n) else 100 end - v_pen_file * 2, 1));
  v_result := case
                when n = 0 or v_crit_file > 0 or v_crit_pt > 0.01 * n or v_score < 70 then 'fail'
                when v_score < 90 or v_warn > 0 then 'conditional'
                else 'pass' end;

  update qaqc_runs set
    score = v_score, result = v_result,
    n_critical = v_crit_pt + v_crit_file, n_warning = v_warn, n_info = v_info,
    summary = (select coalesce(jsonb_object_agg(rule_code, c), '{}'::jsonb)
                 from (select rule_code, count(*) c from qaqc_issues where run_id = v_run group by rule_code) z)
  where id = v_run;

  insert into processing_runs (project_id, input_file_id, kind, params, status, finished_at, log)
  values (f.project_id, f.id, 'qaqc', jsonb_build_object('qaqc_run', v_run), 'done', now(),
          format('Skor %s — %s (kritis %s, warning %s, info %s)', v_score, upper(v_result), v_crit_pt + v_crit_file, v_warn, v_info));
  return v_run;
end $function$

;

revoke all on function surface_gorong(uuid, jsonb), blok_ringkas(uuid), blok_tumpang(numeric) from public, anon, authenticated;
grant execute on function surface_gorong(uuid, jsonb), blok_ringkas(uuid), blok_tumpang(numeric) to authenticated;
select catat_migrasi(75, '75_v3120.sql', null, 'Layer acuan raster, KMZ, LandXML; foto udara; saringan lahan; gorong-gorong; ringkasan dan tumpang tindih blok');
notify pgrst, 'reload schema';
