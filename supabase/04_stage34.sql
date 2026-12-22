-- =====================================================================
-- LGIP 04_stage34.sql — Tahap 3 & 4 (v0.2.0)
--   Modul 04 Data Processing Engine (antrean pekerjaan + worker Python)
--   Modul 06 Terrain Intelligence (surface TIN, DTM, kontur, slope, aspect,
--            hillshade, klasifikasi, anomali, kesesuaian lahan, 3D)
--   Modul 07 Geospatial Analysis (luas/keliling, perbandingan batas,
--            overlay tata guna, buffer, intersection, cakupan, perubahan)
--   Modul 08 Engineering Integration (paket Civil 3D keluar & masuk)
--   Modul 09 Masterplan Monitoring (survey vs masterplan)
-- Jalankan SETELAH 01, 02, 03 (versi 0.2.0). Aman dijalankan ulang.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. Penyesuaian tabel lama
-- ---------------------------------------------------------------------
alter table survey_files drop constraint if exists survey_files_format_check;
alter table survey_files add constraint survey_files_format_check check (format in
  ('CSV','XLS','XLSX','TXT','SHP','GEOJSON','GPKG','GEOTIFF','LAS','LAZ','DXF','DWG','LANDXML','KML','PDF','ZIP','PNG','JSON','LAINNYA'));

insert into storage.buckets (id, name, public) values ('reference','reference', false)
on conflict (id) do nothing;   -- grid geoid INAGeoid2020, template, dsb.

drop policy if exists lgip_ref_insert on storage.objects;
create policy lgip_ref_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'reference' and public.has_role('data_processor','team_leader','admin'));
drop policy if exists lgip_obj_read on storage.objects;
create policy lgip_obj_read on storage.objects for select to authenticated
  using (bucket_id in ('raw-survey','field-photos','processed','deliverables','reference') and public.my_role() is not null);

-- ---------------------------------------------------------------------
-- 1. MODULE 04 — ANTREAN PEKERJAAN PENGOLAHAN
-- ---------------------------------------------------------------------
create table if not exists processing_jobs (
  id             uuid primary key default gen_random_uuid(),
  project_id     uuid not null references projects(id) on delete cascade,
  kind           text not null check (kind in ('ingest','transform','terrain','surface_compare',
                                               'civil3d_export','civil3d_import','layer_import')),
  input_file_ids uuid[] not null default '{}',
  params         jsonb not null default '{}'::jsonb,
  status         text not null default 'queued' check (status in ('queued','running','done','failed','cancelled')),
  progress       smallint not null default 0,
  message        text,
  log            text,
  result         jsonb,
  output_file_ids uuid[] not null default '{}',
  requested_by   uuid references profiles(id) default auth.uid(),
  requested_at   timestamptz not null default now(),
  started_at     timestamptz,
  finished_at    timestamptz,
  worker         text,
  attempts       smallint not null default 0
);
create index if not exists jobs_status_idx on processing_jobs (status, requested_at);
create index if not exists jobs_project_idx on processing_jobs (project_id, requested_at desc);

-- ---------------------------------------------------------------------
-- 2. MODULE 06 — TERRAIN
-- ---------------------------------------------------------------------
create table if not exists surfaces (
  id            uuid primary key default gen_random_uuid(),
  project_id    uuid not null references projects(id) on delete cascade,
  name          text not null,
  kind          text not null default 'EG' check (kind in ('EG','FG','DSM','LIDAR','IMPORT')),
  source_file_ids uuid[] not null default '{}',     -- titik / berkas sumber
  file_id       uuid references survey_files(id),    -- LandXML surface (kunci approval)
  job_id        uuid references processing_jobs(id) on delete set null,
  stage         data_stage not null default 'processed',
  method        text,                                -- 'TIN (Delaunay terbatas + breakline)', 'raster', 'LandXML Civil 3D'
  crs_epsg      int,
  n_points      int,
  n_triangles   int,
  n_breaklines  int,
  cell_size     numeric,
  z_min numeric, z_max numeric, z_mean numeric, z_std numeric,
  area_2d_m2    numeric,
  area_3d_m2    numeric,
  extent        geometry(MultiPolygon, 4326),
  stats         jsonb not null default '{}'::jsonb,  -- persentil, hipsometri, kelas lereng/aspek, kesesuaian, anomali
  products      jsonb not null default '{}'::jsonb,  -- {key:{bucket,path,file_id,bounds}}
  params        jsonb not null default '{}'::jsonb,
  created_by    uuid references profiles(id),
  created_at    timestamptz not null default now()
);
create index if not exists surfaces_project_idx on surfaces (project_id, created_at desc);

create table if not exists contours (
  id          bigserial primary key,
  surface_id  uuid not null references surfaces(id) on delete cascade,
  elevation   numeric not null,
  is_major    boolean not null default false,
  geom        geometry(MultiLineString, 4326) not null
);
create index if not exists contours_surface_idx on contours (surface_id);
create index if not exists contours_gix on contours using gist (geom);

create table if not exists terrain_anomalies (
  id          bigserial primary key,
  surface_id  uuid not null references surfaces(id) on delete cascade,
  kind        text not null,        -- spike_vertex, steep_triangle, long_edge, sliver
  severity    severity not null default 'warning',
  point_no    text,
  z           numeric,
  value       numeric,
  message     text,
  geom        geometry(Point, 4326),
  lat         double precision generated always as (st_y(geom)) stored,
  lon         double precision generated always as (st_x(geom)) stored
);
alter table terrain_anomalies add column if not exists lat double precision generated always as (st_y(geom)) stored;
alter table terrain_anomalies add column if not exists lon double precision generated always as (st_x(geom)) stored;
create index if not exists anomalies_surface_idx on terrain_anomalies (surface_id);

create table if not exists surface_comparisons (
  id               uuid primary key default gen_random_uuid(),
  project_id       uuid not null references projects(id) on delete cascade,
  name             text not null,
  base_surface_id  uuid references surfaces(id) on delete cascade,
  compare_surface_id uuid references surfaces(id) on delete cascade,
  design_elevation numeric,                 -- bila dibandingkan dengan elevasi rencana datar
  boundary_source  text,
  cell_size        numeric,
  cut_m3 numeric, fill_m3 numeric, net_m3 numeric,
  cut_area_m2 numeric, fill_area_m2 numeric, area_m2 numeric,
  stats            jsonb not null default '{}'::jsonb,
  products         jsonb not null default '{}'::jsonb,
  job_id           uuid references processing_jobs(id) on delete set null,
  created_at       timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 3. MODULE 07/09 — LAYER SPASIAL REFERENSI & ANALISIS
-- ---------------------------------------------------------------------
create table if not exists spatial_layers (
  id            uuid primary key default gen_random_uuid(),
  project_id    uuid references projects(id) on delete cascade,  -- null = layer global regional
  region_id     smallint references regions(id),
  name          text not null,
  category      text not null default 'lainnya' check (category in
                  ('masterplan','landbank','batas_legal','batas_ukur','tata_guna','jalan','utilitas','sungai_sempadan',
                   'breakline','rencana','lainnya')),
  source_file_id uuid references survey_files(id),
  source_crs    text,
  feature_count int not null default 0,
  attr_fields   text[] not null default '{}',
  style         jsonb not null default '{}'::jsonb,
  stage         data_stage not null default 'processed',
  created_by    uuid references profiles(id) default auth.uid(),
  created_at    timestamptz not null default now()
);

create table if not exists spatial_features (
  id        bigserial primary key,
  layer_id  uuid not null references spatial_layers(id) on delete cascade,
  name      text,
  category  text,
  attrs     jsonb not null default '{}'::jsonb,
  geom      geometry not null check (st_srid(geom) = 4326)
);
create index if not exists features_layer_idx on spatial_features (layer_id);
create index if not exists features_gix on spatial_features using gist (geom);

create table if not exists analysis_runs (
  id          uuid primary key default gen_random_uuid(),
  project_id  uuid references projects(id) on delete cascade,
  kind        text not null,
  params      jsonb not null default '{}'::jsonb,
  result      jsonb not null default '{}'::jsonb,
  result_geojson jsonb,
  run_by      uuid references profiles(id) default auth.uid(),
  run_at      timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 4. RLS
-- ---------------------------------------------------------------------
create or replace function layer_visible(l uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from spatial_layers s where s.id = l
                 and (case when s.project_id is not null then can_see_region(project_region(s.project_id))
                           when s.region_id is not null then can_see_region(s.region_id)
                           else my_role() is not null end))
$$;
create or replace function surface_project(s uuid) returns uuid
language sql stable security definer set search_path = public as $$ select project_id from surfaces where id = s $$;

do $$
declare t text; r record;
begin
  foreach t in array array['processing_jobs','surfaces','contours','terrain_anomalies','surface_comparisons',
                           'spatial_layers','spatial_features','analysis_runs'] loop
    execute format('alter table %I enable row level security', t);
    for r in select policyname from pg_policies where schemaname='public' and tablename=t loop
      execute format('drop policy if exists %I on %I', r.policyname, t);
    end loop;
  end loop;
end $$;

create policy jobs_read on processing_jobs for select to authenticated using (can_see_region(project_region(project_id)));
-- job dibuat lewat enqueue_job(); tidak ada insert/update langsung

create policy surfaces_read on surfaces for select to authenticated using (can_see_region(project_region(project_id)));
create policy surfaces_update on surfaces for update to authenticated using (can_process()) with check (can_process());
create policy contours_read on contours for select to authenticated using (can_see_region(project_region(surface_project(surface_id))));
create policy anomalies_read on terrain_anomalies for select to authenticated using (can_see_region(project_region(surface_project(surface_id))));
create policy cmp_read on surface_comparisons for select to authenticated using (can_see_region(project_region(project_id)));

create policy layers_read on spatial_layers for select to authenticated using (layer_visible(id));
create policy layers_write on spatial_layers for update to authenticated
  using (has_role('data_processor','team_leader','head_geodetic','admin')) with check (has_role('data_processor','team_leader','head_geodetic','admin'));
create policy layers_delete on spatial_layers for delete to authenticated using (has_role('team_leader','admin'));
create policy features_read on spatial_features for select to authenticated using (layer_visible(layer_id));

create policy analysis_read on analysis_runs for select to authenticated
  using (project_id is null or can_see_region(project_region(project_id)));
create policy analysis_insert on analysis_runs for insert to authenticated
  with check (my_role() is not null and (project_id is null or can_see_region(project_region(project_id))));

-- ---------------------------------------------------------------------
-- 5. RPC ANTREAN
-- ---------------------------------------------------------------------
create or replace function enqueue_job(p_project uuid, p_kind text, p_inputs uuid[] default '{}', p_params jsonb default '{}'::jsonb)
returns uuid
language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_bad int;
begin
  if not can_see_region(project_region(p_project)) then raise exception 'Proyek di luar regional Anda'; end if;
  if p_kind = 'layer_import' then
    if not has_role('data_processor','team_leader','head_geodetic','admin') then raise exception 'Tidak berwenang'; end if;
  elsif not can_process() then
    raise exception 'Pengolahan data hanya untuk Data Processing / Section Head';
  end if;
  select count(*) into v_bad from unnest(p_inputs) i
   where not exists (select 1 from survey_files f where f.id = i and f.project_id = p_project);
  if v_bad > 0 then raise exception 'Berkas masukan tidak ditemukan pada proyek ini'; end if;
  if p_kind in ('ingest','transform','terrain','civil3d_import','layer_import') and coalesce(array_length(p_inputs,1),0) = 0 then
    raise exception 'Pilih minimal satu berkas masukan';
  end if;
  insert into processing_jobs (project_id, kind, input_file_ids, params)
  values (p_project, p_kind, p_inputs, coalesce(p_params,'{}'::jsonb)) returning id into v_id;
  return v_id;
end $$;

create or replace function cancel_job(p_job uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not can_process() then raise exception 'Tidak berwenang'; end if;
  update processing_jobs set status = 'cancelled', finished_at = now(), message = 'Dibatalkan oleh ' || coalesce((select full_name from profiles where id = auth.uid()),'pengguna')
   where id = p_job and status = 'queued';
  if not found then raise exception 'Hanya pekerjaan berstatus antre yang dapat dibatalkan'; end if;
end $$;

create or replace function retry_job(p_job uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare j processing_jobs;
begin
  select * into j from processing_jobs where id = p_job;
  if j.status not in ('failed','cancelled') then raise exception 'Hanya pekerjaan gagal/batal yang dapat diulang'; end if;
  return enqueue_job(j.project_id, j.kind, j.input_file_ids, j.params);
end $$;

-- dipakai worker (koneksi database langsung), bukan aplikasi
create or replace function claim_job(p_worker text, p_job uuid default null) returns setof processing_jobs
language sql as $$
  update processing_jobs set status = 'running', started_at = now(), worker = p_worker,
         attempts = attempts + 1, progress = 1, message = 'Diproses worker'
   where id = (select id from processing_jobs
                where status = 'queued' and (p_job is null or id = p_job)
                order by requested_at for update skip locked limit 1)
  returning *
$$;

revoke execute on function enqueue_job(uuid,text,uuid[],jsonb) from anon;
revoke execute on function cancel_job(uuid) from anon;
revoke execute on function retry_job(uuid) from anon;
revoke execute on function claim_job(text,uuid) from anon, authenticated;

-- ---------------------------------------------------------------------
-- 6. PEMICU WORKER (GitHub Actions) — langsung saat job dibuat
--    Isi sekali lewat SQL Editor:
--      insert into lgip_private.settings values
--        ('github_repo','namaakun/lgip'), ('github_token','github_pat_...')
--      on conflict (key) do update set value = excluded.value;
--    Tanpa pengaturan ini worker tetap berjalan terjadwal (tiap 10 menit).
-- ---------------------------------------------------------------------
create schema if not exists lgip_private;
revoke all on schema lgip_private from public;
do $$ begin
  execute 'revoke all on schema lgip_private from anon, authenticated';
exception when others then null; end $$;
create table if not exists lgip_private.settings (key text primary key, value text not null);

create or replace function dispatch_job() returns trigger
language plpgsql security definer set search_path = public, lgip_private as $$
declare v_repo text; v_tok text;
begin
  if to_regnamespace('net') is null then return new; end if;
  select value into v_repo from lgip_private.settings where key = 'github_repo';
  select value into v_tok  from lgip_private.settings where key = 'github_token';
  if v_repo is null or v_tok is null then return new; end if;
  perform net.http_post(
    url := 'https://api.github.com/repos/' || v_repo || '/dispatches',
    body := jsonb_build_object('event_type','lgip-job','client_payload', jsonb_build_object('job_id', new.id)),
    headers := jsonb_build_object('Authorization','Bearer ' || v_tok, 'Accept','application/vnd.github+json',
                                  'User-Agent','lgip-supabase', 'Content-Type','application/json'));
  return new;
exception when others then
  raise warning 'Pemicu worker gagal: %', sqlerrm;
  return new;
end $$;
drop trigger if exists trg_dispatch_job on processing_jobs;
create trigger trg_dispatch_job after insert on processing_jobs for each row execute function dispatch_job();

-- Tahap surface mengikuti tahap berkas LandXML-nya (approval tetap lewat decide())
create or replace function sync_surface_stage() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.stage is distinct from old.stage then
    update surfaces set stage = new.stage where file_id = new.id;
    update spatial_layers set stage = new.stage where source_file_id = new.id and new.stage <> 'raw';
  end if;
  return new;
end $$;
drop trigger if exists trg_sync_surface_stage on survey_files;
create trigger trg_sync_surface_stage after update of stage on survey_files for each row execute function sync_surface_stage();

do $$
declare t text;
begin
  foreach t in array array['processing_jobs','surfaces','spatial_layers','surface_comparisons'] loop
    execute format('drop trigger if exists trg_audit on %I', t);
    execute format('create trigger trg_audit after insert or update or delete on %I for each row execute function audit_trigger()', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------
-- 7. MODULE 07 — ANALISIS SPASIAL (PostGIS, hasil tersimpan di analysis_runs)
--    Semua luas dihitung di zona UTM proyek (meter), sama dengan CAD.
-- ---------------------------------------------------------------------
create or replace function _utm(p_project uuid) returns int
language sql stable as $$ select coalesce((select utm_epsg from projects where id = p_project), 32748) $$;

create or replace function _save_run(p_project uuid, p_kind text, p_params jsonb, p_result jsonb, p_geo jsonb)
returns jsonb language plpgsql as $$
declare v_id uuid;
begin
  insert into analysis_runs (project_id, kind, params, result, result_geojson)
  values (p_project, p_kind, p_params, p_result, p_geo) returning id into v_id;
  return p_result || jsonb_build_object('run_id', v_id);
end $$;

-- a. Luas & keliling geometri yang digambar / diunggah
create or replace function sa_measure(p_project uuid, p_geojson jsonb) returns jsonb
language plpgsql security invoker set search_path = public as $$
declare g geometry; u geometry; e int := _utm(p_project); r jsonb;
begin
  g := st_setsrid(st_geomfromgeojson(coalesce(p_geojson->'geometry', p_geojson)::text), 4326);
  u := st_transform(g, e);
  r := jsonb_build_object(
    'tipe', geometrytype(g),
    'luas_m2', round(st_area(u)::numeric, 3), 'luas_ha', round((st_area(u)/10000)::numeric, 4),
    'keliling_m', round(st_perimeter(u)::numeric, 3), 'panjang_m', round(st_length(u)::numeric, 3),
    'luas_geodesik_m2', round(st_area(g::geography)::numeric, 3),
    'centroid', jsonb_build_object('lon', st_x(st_centroid(g)), 'lat', st_y(st_centroid(g)),
                                   'E', round(st_x(st_centroid(u))::numeric,3), 'N', round(st_y(st_centroid(u))::numeric,3)),
    'epsg', e);
  return _save_run(p_project, 'measure', jsonb_build_object('geojson', p_geojson), r, st_asgeojson(g)::jsonb);
end $$;

-- b. Perbandingan batas: hasil ukur (fitur / batas proyek) vs referensi (sertifikat, LAC, masterplan)
create or replace function sa_boundary_compare(p_project uuid, p_ref_feature bigint, p_survey_feature bigint default null)
returns jsonb language plpgsql security invoker set search_path = public as $$
declare e int := _utm(p_project); a geometry; b geometry; i geometry; r jsonb; gj jsonb;
begin
  if p_survey_feature is null then
    select st_transform(boundary, e) into a from projects where id = p_project;
  else
    select st_transform(geom, e) into a from spatial_features where id = p_survey_feature;
  end if;
  select st_transform(geom, e) into b from spatial_features where id = p_ref_feature;
  if a is null or b is null then raise exception 'Geometri ukur / referensi tidak ditemukan'; end if;
  a := st_makevalid(a); b := st_makevalid(b); i := st_intersection(a, b);
  r := jsonb_build_object(
    'luas_ukur_m2', round(st_area(a)::numeric,2), 'luas_referensi_m2', round(st_area(b)::numeric,2),
    'selisih_luas_m2', round((st_area(a) - st_area(b))::numeric,2),
    'selisih_luas_pct', round((100 * (st_area(a) - st_area(b)) / nullif(st_area(b),0))::numeric,3),
    'luas_irisan_m2', round(st_area(i)::numeric,2),
    'hanya_ukur_m2', round(st_area(st_difference(a,b))::numeric,2),
    'hanya_referensi_m2', round(st_area(st_difference(b,a))::numeric,2),
    'iou_pct', round((100 * st_area(i) / nullif(st_area(st_union(a,b)),0))::numeric,2),
    'deviasi_maks_m', round(st_hausdorffdistance(st_boundary(a), st_boundary(b))::numeric,3),
    'keliling_ukur_m', round(st_perimeter(a)::numeric,2), 'keliling_referensi_m', round(st_perimeter(b)::numeric,2));
  gj := jsonb_build_object('type','FeatureCollection','features', jsonb_build_array(
    jsonb_build_object('type','Feature','properties',jsonb_build_object('kelas','hanya_ukur'),'geometry',st_asgeojson(st_transform(st_difference(a,b),4326),7)::jsonb),
    jsonb_build_object('type','Feature','properties',jsonb_build_object('kelas','hanya_referensi'),'geometry',st_asgeojson(st_transform(st_difference(b,a),4326),7)::jsonb),
    jsonb_build_object('type','Feature','properties',jsonb_build_object('kelas','irisan'),'geometry',st_asgeojson(st_transform(i,4326),7)::jsonb)));
  return _save_run(p_project, 'boundary_compare',
                   jsonb_build_object('ref_feature',p_ref_feature,'survey_feature',p_survey_feature), r, gj);
end $$;

-- c. Overlay tata guna / masterplan di dalam batas proyek (luas per kategori)
create or replace function sa_landuse(p_project uuid, p_layer uuid, p_attr text default null)
returns jsonb language plpgsql security invoker set search_path = public as $$
declare e int := _utm(p_project); bnd geometry; r jsonb; gj jsonb; tot numeric;
begin
  select st_makevalid(st_transform(boundary, e)) into bnd from projects where id = p_project;
  if bnd is null then raise exception 'Proyek belum punya batas'; end if;
  tot := st_area(bnd);
  with x as (
    select coalesce(case when p_attr is null then f.category else f.attrs->>p_attr end, f.name, '(tanpa kelas)') kelas,
           st_intersection(st_makevalid(st_transform(f.geom, e)), bnd) g
    from spatial_features f
    where f.layer_id = p_layer and st_intersects(f.geom, st_transform(bnd, 4326))
      and geometrytype(f.geom) in ('POLYGON','MULTIPOLYGON')
  ), s as (
    select kelas, sum(st_area(g)) luas, st_union(g) g from x group by kelas
  )
  select jsonb_build_object('luas_batas_m2', round(tot,2),
           'kelas', coalesce(jsonb_agg(jsonb_build_object('kelas', kelas, 'luas_m2', round(luas::numeric,2),
                                     'luas_ha', round((luas/10000)::numeric,4), 'persen', round((100*luas/nullif(tot,0))::numeric,2))
                              order by luas desc), '[]'::jsonb),
           'luas_tercakup_m2', round(coalesce(sum(luas),0)::numeric,2),
           'luas_tak_terklasifikasi_m2', round((tot - coalesce(sum(luas),0))::numeric,2)),
         jsonb_build_object('type','FeatureCollection','features', coalesce(jsonb_agg(jsonb_build_object('type','Feature',
           'properties', jsonb_build_object('kelas',kelas,'luas_m2',round(luas::numeric,2)),
           'geometry', st_asgeojson(st_transform(g,4326),7)::jsonb)), '[]'::jsonb))
    into r, gj from s;
  return _save_run(p_project, 'landuse', jsonb_build_object('layer',p_layer,'attr',p_attr), r, gj);
end $$;

-- d. Buffer (sempadan sungai, SUTET, jalan) dan luas terdampak di dalam batas proyek
create or replace function sa_buffer(p_project uuid, p_layer uuid, p_distance numeric)
returns jsonb language plpgsql security invoker set search_path = public as $$
declare e int := _utm(p_project); bnd geometry; buf geometry; hit geometry; r jsonb; n int;
begin
  select st_makevalid(st_transform(boundary, e)) into bnd from projects where id = p_project;
  select st_union(st_buffer(st_transform(f.geom, e), p_distance)), count(*) into buf, n
    from spatial_features f where f.layer_id = p_layer
     and (bnd is null or st_dwithin(st_transform(f.geom, e), bnd, p_distance));
  if buf is null then raise exception 'Tidak ada fitur layer di sekitar proyek'; end if;
  hit := case when bnd is not null then st_intersection(buf, bnd) end;
  r := jsonb_build_object('jarak_m', p_distance, 'jumlah_fitur', n,
         'luas_buffer_m2', round(st_area(buf)::numeric,2),
         'luas_terdampak_dalam_batas_m2', round(coalesce(st_area(hit),0)::numeric,2),
         'persen_batas_terdampak', round((100*coalesce(st_area(hit),0)/nullif(st_area(bnd),0))::numeric,2),
         'luas_bersih_m2', round((coalesce(st_area(bnd),0) - coalesce(st_area(hit),0))::numeric,2));
  return _save_run(p_project, 'buffer', jsonb_build_object('layer',p_layer,'distance',p_distance), r,
    jsonb_build_object('type','FeatureCollection','features', jsonb_build_array(
      jsonb_build_object('type','Feature','properties',jsonb_build_object('kelas','buffer'),'geometry',st_asgeojson(st_transform(buf,4326),7)::jsonb),
      jsonb_build_object('type','Feature','properties',jsonb_build_object('kelas','terdampak'),'geometry',st_asgeojson(st_transform(coalesce(hit,'POLYGON EMPTY'::geometry),4326),7)::jsonb))));
end $$;

-- e. Irisan dua layer (mis. landbank × rencana jalan)
create or replace function sa_intersect(p_project uuid, p_layer_a uuid, p_layer_b uuid)
returns jsonb language plpgsql security invoker set search_path = public as $$
declare e int := _utm(p_project); r jsonb; gj jsonb;
begin
  with x as (
    select a.id ida, b.id idb, coalesce(a.name, a.category) na, coalesce(b.name, b.category) nb,
           st_intersection(st_makevalid(st_transform(a.geom,e)), st_makevalid(st_transform(b.geom,e))) g
    from spatial_features a join spatial_features b on st_intersects(a.geom, b.geom)
    where a.layer_id = p_layer_a and b.layer_id = p_layer_b
  ), y as (select * from x where not st_isempty(g) limit 2000)
  select jsonb_build_object('jumlah_irisan', count(*), 'luas_irisan_m2', round(coalesce(sum(st_area(g)),0)::numeric,2),
           'panjang_irisan_m', round(coalesce(sum(st_length(g)),0)::numeric,2),
           'pasangan', coalesce(jsonb_agg(jsonb_build_object('a',na,'b',nb,'luas_m2',round(st_area(g)::numeric,2),'panjang_m',round(st_length(g)::numeric,2))
                                 order by st_area(g) desc) filter (where true), '[]'::jsonb)),
         jsonb_build_object('type','FeatureCollection','features', coalesce(jsonb_agg(jsonb_build_object('type','Feature',
           'properties', jsonb_build_object('a',na,'b',nb,'luas_m2',round(st_area(g)::numeric,2)),
           'geometry', st_asgeojson(st_transform(g,4326),7)::jsonb)), '[]'::jsonb))
    into r, gj from y;
  return _save_run(p_project, 'intersect', jsonb_build_object('layer_a',p_layer_a,'layer_b',p_layer_b), r, gj);
end $$;

-- f. MODULE 09 — Masterplan vs survey: kelengkapan & ketidaksesuaian per fitur
create or replace function sa_masterplan(p_project uuid, p_layer uuid, p_status_attr text default null, p_min_density numeric default 20)
returns jsonb language plpgsql security invoker set search_path = public as $$
declare e int := _utm(p_project); bnd geometry; r jsonb; gj jsonb;
begin
  select st_makevalid(st_transform(boundary, e)) into bnd from projects where id = p_project;
  with f as (
    select sf.id, coalesce(sf.name, sf.category, sf.id::text) nama, sf.category,
           case when p_status_attr is not null then sf.attrs->>p_status_attr end status,
           st_makevalid(st_transform(sf.geom, e)) g, sf.geom g4
    from spatial_features sf where sf.layer_id = p_layer
      and geometrytype(sf.geom) in ('POLYGON','MULTIPOLYGON')
      and (bnd is null or st_intersects(sf.geom, st_transform(bnd,4326)))
  ), m as (
    select f.*, st_area(g) luas,
           case when bnd is null then null else 100*st_area(st_intersection(g,bnd))/nullif(st_area(g),0) end pct_dalam,
           (select count(*) from survey_points p where p.project_id = p_project and p.stage <> 'raw' and st_intersects(p.geom, f.g4)) n_titik
    from f
  ), k as (
    select m.*, n_titik / nullif(luas/10000,0) kepadatan,
           case when n_titik = 0 then 'belum disurvey'
                when n_titik / nullif(luas/10000,0) < p_min_density then 'kepadatan titik kurang'
                when pct_dalam < 99 then 'melewati batas proyek'
                else 'sesuai' end temuan
    from m
  )
  select jsonb_build_object(
           'jumlah_fitur', count(*),
           'luas_masterplan_m2', round(coalesce(sum(luas),0)::numeric,2),
           'fitur_tersurvey', count(*) filter (where n_titik > 0),
           'kelengkapan_pct', round((100.0 * count(*) filter (where temuan = 'sesuai') / nullif(count(*),0))::numeric,1),
           'ringkasan_temuan', (select jsonb_object_agg(temuan, c) from (select temuan, count(*) c from k group by temuan) z),
           'ringkasan_status', (select jsonb_object_agg(coalesce(status,'-'), c) from (select status, count(*) c from k group by status) z),
           'fitur', coalesce(jsonb_agg(jsonb_build_object('id',id,'nama',nama,'kategori',category,'status',status,
                     'luas_m2',round(luas::numeric,2),'pct_dalam_batas',round(pct_dalam::numeric,2),'titik',n_titik,
                     'kepadatan_per_ha',round(kepadatan::numeric,1),'temuan',temuan) order by temuan desc, luas desc), '[]'::jsonb)),
         jsonb_build_object('type','FeatureCollection','features', coalesce(jsonb_agg(jsonb_build_object('type','Feature',
           'properties', jsonb_build_object('nama',nama,'temuan',temuan,'titik',n_titik,'status',status),
           'geometry', st_asgeojson(g4,7)::jsonb)), '[]'::jsonb))
    into r, gj from k;
  return _save_run(p_project, 'masterplan', jsonb_build_object('layer',p_layer,'status_attr',p_status_attr,'min_density',p_min_density), r, gj);
end $$;

-- g. Layer sebagai GeoJSON untuk peta (dibatasi)
create or replace function layer_geojson(p_layer uuid, p_limit int default 5000) returns jsonb
language sql stable security invoker set search_path = public as $$
  select jsonb_build_object('type','FeatureCollection','features', coalesce(jsonb_agg(jsonb_build_object('type','Feature','id',id,
           'properties', attrs || jsonb_build_object('_id',id,'_name',name,'_category',category),
           'geometry', st_asgeojson(st_force2d(geom),7)::jsonb)), '[]'::jsonb))
  from (select * from spatial_features where layer_id = p_layer order by id limit p_limit) f
$$;

create or replace function surface_contours_geojson(p_surface uuid, p_major_only boolean default false) returns jsonb
language sql stable security invoker set search_path = public as $$
  select jsonb_build_object('type','FeatureCollection','features', coalesce(jsonb_agg(jsonb_build_object('type','Feature',
           'properties', jsonb_build_object('z', elevation, 'major', is_major),
           'geometry', st_asgeojson(geom,7)::jsonb)), '[]'::jsonb))
  from contours where surface_id = p_surface and (not p_major_only or is_major)
$$;

do $$
declare f text;
begin
  foreach f in array array['sa_measure(uuid,jsonb)','sa_boundary_compare(uuid,bigint,bigint)','sa_landuse(uuid,uuid,text)',
    'sa_buffer(uuid,uuid,numeric)','sa_intersect(uuid,uuid,uuid)','sa_masterplan(uuid,uuid,text,numeric)',
    'layer_geojson(uuid,int)','surface_contours_geojson(uuid,boolean)'] loop
    execute 'revoke execute on function ' || f || ' from anon';
  end loop;
end $$;

-- ---------------------------------------------------------------------
-- 8. ALERT TAMBAHAN (dipanggil generate_alerts)
-- ---------------------------------------------------------------------
insert into alert_rules (code, name, severity, escalate_after_hours, escalation_path, params) values
  ('A10_JOB_FAILED',      'Pekerjaan pengolahan gagal',                    'warning', 24, '{team_leader,head_geodetic}', '{"days":7}'),
  ('A11_TERRAIN_ANOMALY', 'Surface dengan banyak anomali belum ditinjau',  'warning', 48, '{team_leader}',               '{"min_anomalies":10}')
on conflict (code) do nothing;

create or replace function generate_alerts_ext() returns void
language plpgsql security definer set search_path = public as $$
declare r record; prm jsonb;
begin
  select params into prm from alert_rules where code = 'A10_JOB_FAILED';
  for r in select j.*, p.region_id, p.code pcode from processing_jobs j join projects p on p.id = j.project_id
            where j.status = 'failed' and j.finished_at > now() - make_interval(days => coalesce((prm->>'days')::int, 7))
              and not exists (select 1 from processing_jobs k where k.project_id = j.project_id and k.kind = j.kind
                               and k.input_file_ids = j.input_file_ids and k.requested_at > j.requested_at
                               and k.status in ('queued','running','done')) loop
    perform upsert_alert('A10_JOB_FAILED', 'A10:'||r.id, 'processing_job', r.id, r.project_id, r.region_id, r.requested_by,
      format('[%s] Pengolahan %s gagal', r.pcode, r.kind), left(coalesce(r.message,''), 300),
      'Baca log pekerjaan di Portal › Antrean Pemrosesan; perbaiki parameter / data lalu ulangi.');
  end loop;

  select params into prm from alert_rules where code = 'A11_TERRAIN_ANOMALY';
  for r in select s.id, s.name, s.project_id, p.region_id, p.code pcode, s.created_by,
                  (select count(*) from terrain_anomalies a where a.surface_id = s.id) n
             from surfaces s join projects p on p.id = s.project_id
            where s.stage = 'processed' loop
    if r.n >= coalesce((prm->>'min_anomalies')::int, 10) then
      perform upsert_alert('A11_TERRAIN_ANOMALY', 'A11:'||r.id, 'surface', r.id, r.project_id, r.region_id, r.created_by,
        format('[%s] Surface %s: %s anomali', r.pcode, r.name, r.n), null,
        'Tinjau titik spike / segitiga curam di Terrain Intelligence; perbaiki data lalu bangun ulang surface.');
    end if;
  end loop;
end $$;
revoke execute on function generate_alerts_ext() from anon, authenticated;

-- ---------------------------------------------------------------------
-- 9. COMMAND CENTER — Engineering Progress diperluas (kolom lama tetap)
-- ---------------------------------------------------------------------
drop view if exists v_engineering_progress;
create view v_engineering_progress with (security_invoker = true) as
select p.id project_id, p.code, p.name, p.region_id,
       count(distinct d.id) deliverables_total,
       count(distinct d.id) filter (where d.status = 'approved') deliverables_approved,
       coalesce(bool_or(d.kind = 'DTM' and d.status = 'approved'), false)
         or exists (select 1 from surfaces s where s.project_id = p.id and s.kind = 'EG' and s.stage in ('validated','approved')) dtm_ready,
       count(distinct d.id) filter (where d.civil3d_status in ('sent_to_civil3d','design_in_progress')) civil3d_in_progress,
       count(distinct d.id) filter (where d.civil3d_status = 'validated') civil3d_validated,
       (select count(*) from survey_files f where f.project_id = p.id and f.stage = 'approved') approved_datasets,
       (select count(*) from surfaces s where s.project_id = p.id) surfaces_total,
       (select count(*) from surfaces s where s.project_id = p.id and s.stage in ('validated','approved')) surfaces_validated,
       (select count(*) from processing_jobs j where j.project_id = p.id and j.status in ('queued','running')) jobs_active,
       (select count(*) from processing_jobs j where j.project_id = p.id and j.status = 'failed'
           and j.finished_at > now() - interval '7 days') jobs_failed_7d,
       (select max(c.created_at) from surface_comparisons c where c.project_id = p.id) last_volume_at
from projects p left join deliverables d on d.project_id = p.id
group by p.id;

-- Realtime: status pekerjaan langsung terlihat di Portal
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin execute 'alter publication supabase_realtime add table processing_jobs'; exception when duplicate_object then null; end;
  end if;
end $$;
