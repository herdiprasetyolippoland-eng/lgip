-- =====================================================================
-- LIPPOLAND GEOSPATIAL INTELLIGENCE PLATFORM (LGIP)
-- 01_schema.sql  —  Skema inti (Supabase / PostgreSQL 15+ / PostGIS 3)
-- Versi 0.3.0  (fondasi Tahap 1–2 + kolom integrasi register instrumen & QField)
--
-- Prinsip:
--   * Satu database untuk 3 aplikasi: Portal, Command Center, Field App
--   * Data mentah (raw) TIDAK PERNAH ditimpa / dihapus
--   * Tahap data: raw -> processed -> validated -> approved
--   * Semua perubahan tercatat di audit_log
--   * Koordinat asli (E, N, Z) disimpan apa adanya; kolom geom (EPSG:4326)
--     hanya untuk tampilan peta web.
-- Jalankan di Supabase: SQL Editor -> New query -> tempel -> Run
-- =====================================================================

-- Proyek Supabase baru punya event trigger ensure_rls yang otomatis menyalakan RLS pada tabel baru di skema public.
-- Trigger itu menggagalkan pemasangan PostGIS ("must be owner of table spatial_ref_sys"), jadi dimatikan sebentar.
-- LGIP butuh PostGIS di skema public, karena fungsi-fungsinya memakai search_path = public.
do $$ declare ada boolean := exists (select 1 from pg_event_trigger where evtname = 'ensure_rls' and evtenabled <> 'D'); begin
  if exists (select 1 from pg_extension where extname = 'postgis') then return; end if;
  if ada then execute 'alter event trigger ensure_rls disable'; end if;
  create extension if not exists postgis with schema public;
  if ada then execute 'alter event trigger ensure_rls enable'; end if; end $$;
create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------
-- 1. ENUM
-- ---------------------------------------------------------------------
do $$ begin
  create type app_role as enum (
    'surveyor',          -- Surveyor lapangan
    'asisten_surveyor',  -- Asisten surveyor
    'data_processor',    -- Survey Database & Data Processing
    'team_leader',       -- Section Head (Senior Land Surveyor)
    'head_geodetic',     -- Head of Geodetic Engineering / Masterplanning
    'executive',         -- Executive Management (lihat saja)
    'admin');            -- Administrator sistem
exception when duplicate_object then null; end $$;

do $$ begin
  create type data_stage as enum ('raw','processed','validated','approved');
exception when duplicate_object then null; end $$;

do $$ begin
  create type project_status as enum ('draft','active','on_hold','completed','cancelled');
exception when duplicate_object then null; end $$;

do $$ begin
  create type assignment_status as enum ('planned','in_progress','submitted','returned','approved','cancelled');
exception when duplicate_object then null; end $$;

do $$ begin
  create type review_status as enum ('submitted','returned','approved');
exception when duplicate_object then null; end $$;

do $$ begin
  create type alert_status as enum ('open','acknowledged','escalated','resolved');
exception when duplicate_object then null; end $$;

do $$ begin
  create type severity as enum ('info','warning','critical');
exception when duplicate_object then null; end $$;

-- ---------------------------------------------------------------------
-- 2. MASTER: REGIONAL, PENGGUNA
-- ---------------------------------------------------------------------
create table if not exists regions (
  id          smallserial primary key,
  code        text unique not null,
  name        text not null,
  coverage    text,
  utm_epsg    int not null default 32748      -- zona UTM tampilan default
);

-- Kode tim mengikuti Register Instrumen (KWC / CKR / GMTD). Instalasi v0.1–v0.2 (LK / LC) diganti otomatis.
update regions set code = 'KWC' where code = 'LK' and not exists (select 1 from regions where code in ('KWC','LKC'));
update regions set code = 'CKR' where code = 'LC' and not exists (select 1 from regions where code = 'CKR');
insert into regions (code, name, coverage, utm_epsg) select * from (values
  ('KWC', 'Lippo Karawaci', 'Greater Jakarta, Jawa, luar Jawa (termasuk Pekanbaru)', 32748),
  ('CKR', 'Lippo Cikarang', 'Bekasi, Karawang, Purwakarta', 32748),
  ('GMTD','GMTD Makassar',  'Makassar', 32750)) v(c, n, k, e)
  where not (v.c = 'KWC' and exists (select 1 from regions where code = 'LKC'))   -- v0.5.2: KWC menjadi LKC
on conflict (code) do nothing;

-- Zona waktu kerja per regional (v0.4.1): KWC & CKR = WIB, GMTD Makassar = WITA.
-- Semua "tanggal hari ini" di LGIP dihitung lewat region_today(regional), bukan tanggal server (UTC).
alter table regions add column if not exists timezone text not null default 'Asia/Jakarta';
update regions set timezone = 'Asia/Makassar' where code = 'GMTD' and timezone = 'Asia/Jakarta';
create or replace function region_today(r smallint default null) returns date
language sql stable security definer set search_path = public as $$
  select (now() at time zone coalesce((select timezone from regions where id = r), 'Asia/Jakarta'))::date
$$;

create table if not exists profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  full_name   text not null default '',
  email       text,
  role        app_role not null default 'surveyor',
  region_id   smallint references regions(id),
  employee_no text,
  phone       text,
  active      boolean not null default false,   -- diaktifkan oleh admin / Section Head
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- Profil dibuat otomatis saat user diundang / mendaftar
create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, full_name, email)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email,'@',1)), new.email)
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function handle_new_user();

-- ---------------------------------------------------------------------
-- 3. FUNGSI BANTU PERAN (dipakai RLS)
-- ---------------------------------------------------------------------
create or replace function my_role() returns app_role
language sql stable security definer set search_path = public as $$
  select role from profiles where id = auth.uid() and active
$$;

create or replace function my_region() returns smallint
language sql stable security definer set search_path = public as $$
  select region_id from profiles where id = auth.uid()
$$;

-- Peran yang melihat seluruh regional
create or replace function is_all_region() returns boolean
language sql stable as $$
  select coalesce(my_role() in ('team_leader','head_geodetic','executive','admin'), false)
$$;

create or replace function has_role(variadic roles app_role[]) returns boolean
language sql stable as $$
  select coalesce(my_role() = any(roles), false)
$$;

create or replace function can_see_region(r smallint) returns boolean
language sql stable as $$
  select is_all_region() or (my_role() is not null and r = my_region())
$$;

-- ---------------------------------------------------------------------
-- 4. MODULE 01 — SURVEY PROJECT MANAGEMENT
-- ---------------------------------------------------------------------
create table if not exists projects (
  id              uuid primary key default gen_random_uuid(),
  code            text unique not null,               -- mis. KWC-2026-001
  name            text not null,
  region_id       smallint not null references regions(id),
  landbank_code   text,                               -- kode landbank perusahaan
  objective       text,
  scope           text,
  survey_type     text,                               -- topografi, batas, stake out, as-built, drone...
  crs_horizontal  text not null default 'SRGI2013 / UTM 48S',
  crs_vertical    text not null default 'INAGeoid2020 v1',
  utm_epsg        int  not null default 32748,        -- untuk transformasi tampilan
  spec            jsonb not null default '{}'::jsonb, -- spesifikasi teknis: interval titik, toleransi, skala
  boundary        geometry(MultiPolygon, 4326),
  planned_area_ha numeric generated always as (round((st_area(boundary::geography)/10000)::numeric, 3)) stored,
  start_date      date,
  due_date        date,
  status          project_status not null default 'draft',
  leader_id       uuid references profiles(id),
  created_by      uuid references profiles(id) default auth.uid(),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create index if not exists projects_boundary_gix on projects using gist (boundary);

create table if not exists project_members (
  project_id     uuid references projects(id) on delete cascade,
  user_id        uuid references profiles(id) on delete cascade,
  responsibility text,
  primary key (project_id, user_id)
);

create table if not exists milestones (
  id          uuid primary key default gen_random_uuid(),
  project_id  uuid not null references projects(id) on delete cascade,
  name        text not null,
  due_date    date not null,
  done_at     timestamptz,
  sort_order  int default 0
);

-- ---------------------------------------------------------------------
-- 5. PERALATAN
-- ---------------------------------------------------------------------
create table if not exists equipment (
  id           uuid primary key default gen_random_uuid(),
  code         text unique not null,              -- mis. INS-KWC-GNSS-01 (format Register Instrumen)
  kind         text not null check (kind in ('GNSS','TOTAL_STATION','WATERPASS','DRONE','LIDAR','LAINNYA')),
  brand_model  text,                              -- Stonex S850, Sokkia CX-105, Mavic Air 2
  serial_no    text,
  region_id    smallint references regions(id),
  holder_id    uuid references profiles(id),      -- dipegang data processing regional
  status       text not null default 'available' check (status in ('available','in_use','maintenance','broken','retired')),
  calibration_due date,
  notes        text
);

-- ---------------------------------------------------------------------
-- 6. MODULE 02 — FIELD SURVEY OPERATIONS
-- ---------------------------------------------------------------------
create table if not exists assignments (
  id            uuid primary key default gen_random_uuid(),
  project_id    uuid not null references projects(id) on delete cascade,
  title         text not null,
  description   text,
  assigned_to   uuid not null references profiles(id),
  team_member_ids uuid[] not null default '{}',     -- asisten / anggota tim lain
  assigned_by   uuid references profiles(id) default auth.uid(),
  work_date     date not null default (now() at time zone 'Asia/Jakarta')::date,
  due_date      date not null,
  area          geometry(MultiPolygon, 4326),
  target_points int,
  target_area_ha numeric,
  priority      smallint not null default 2 check (priority between 1 and 3), -- 1 tinggi
  status        assignment_status not null default 'planned',
  progress_pct  numeric not null default 0 check (progress_pct between 0 and 100),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index if not exists assignments_to_idx on assignments (assigned_to, status);

create table if not exists field_checkins (
  id            uuid primary key default gen_random_uuid(),
  client_id     uuid unique,                       -- id dari HP, mencegah duplikat saat sinkron
  assignment_id uuid references assignments(id) on delete set null,
  user_id       uuid not null references profiles(id) default auth.uid(),
  kind          text not null check (kind in ('check_in','check_out','position')),
  at            timestamptz not null default now(),
  geom          geometry(Point, 4326),
  lat           double precision generated always as (st_y(geom)) stored,
  lon           double precision generated always as (st_x(geom)) stored,
  accuracy_m    numeric,
  device_info   text,
  synced_at     timestamptz not null default now()
);
create index if not exists checkins_user_at_idx on field_checkins (user_id, at desc);
alter table field_checkins add column if not exists equipment_ids uuid[] not null default '{}';

create table if not exists field_reports (
  id              uuid primary key default gen_random_uuid(),
  client_id       uuid unique,
  assignment_id   uuid not null references assignments(id) on delete cascade,
  user_id         uuid not null references profiles(id) default auth.uid(),
  report_date     date not null default (now() at time zone 'Asia/Jakarta')::date,
  activities      text not null,
  points_collected int not null default 0 check (points_collected >= 0),
  area_ha         numeric not null default 0 check (area_ha >= 0),
  equipment_ids   uuid[] not null default '{}',
  progress_pct    numeric check (progress_pct between 0 and 100),
  obstacle_category text check (obstacle_category in ('cuaca','akses','alat','sinyal_gnss','warga_lahan','keamanan','lainnya')),
  obstacles       text,
  weather         text,
  geom            geometry(Point, 4326),
  lat             double precision generated always as (st_y(geom)) stored,
  lon             double precision generated always as (st_x(geom)) stored,
  accuracy_m      numeric,
  status          review_status not null default 'submitted',
  reviewed_by     uuid references profiles(id),
  reviewed_at     timestamptz,
  review_note     text,
  created_at      timestamptz not null default now()
);
create index if not exists reports_date_idx on field_reports (report_date, user_id);

create table if not exists field_photos (
  id           uuid primary key default gen_random_uuid(),
  client_id    uuid unique,
  report_id    uuid not null references field_reports(id) on delete cascade,
  storage_path text not null,                     -- bucket field-photos
  caption      text,
  taken_at     timestamptz,
  geom         geometry(Point, 4326),
  sha256       text,
  created_at   timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 7. MODULE 03 — SURVEY DATA REPOSITORY
-- ---------------------------------------------------------------------
create table if not exists survey_code_dictionary (
  code          text primary key,                  -- kode lapangan, mis. BM, PT, JLN, SAL
  description   text not null,
  feature_class text,                              -- kontrol, topografi, bangunan, utilitas, vegetasi...
  geom_type     text check (geom_type in ('point','line','polygon')),
  cad_layer     text,
  active        boolean not null default true
);

insert into survey_code_dictionary (code, description, feature_class, geom_type, cad_layer) values
  ('BM',  'Benchmark',              'kontrol',   'point',   'V-CTRL-BM'),
  ('CP',  'Control point / GCP',    'kontrol',   'point',   'V-CTRL-CP'),
  ('PT',  'Titik detail tanah',     'topografi', 'point',   'V-TOPO-PT'),
  ('PTK', 'Patok batas',            'batas',     'point',   'V-BNDY-PTK'),
  ('JLN', 'Tepi jalan',             'jalan',     'line',    'V-ROAD-EDGE'),
  ('AS',  'As jalan',               'jalan',     'line',    'V-ROAD-CL'),
  ('SAL', 'Saluran',                'drainase',  'line',    'V-DRNG'),
  ('BGN', 'Bangunan',               'bangunan',  'polygon', 'V-BLDG'),
  ('PHN', 'Pohon',                  'vegetasi',  'point',   'V-VEG-TREE'),
  ('PGR', 'Pagar',                  'batas',     'line',    'V-FENC'),
  ('TL',  'Tiang listrik / PJU',    'utilitas',  'point',   'V-UTIL-POLE')
on conflict (code) do nothing;

create table if not exists survey_files (
  id            uuid primary key default gen_random_uuid(),
  project_id    uuid not null references projects(id) on delete cascade,
  assignment_id uuid references assignments(id) on delete set null,
  file_name     text not null,
  format        text not null check (format in ('CSV','XLS','XLSX','TXT','SHP','GEOJSON','GEOTIFF','LAS','LAZ','DXF','DWG','LANDXML','KML','PDF','LAINNYA')),
  bucket        text not null default 'raw-survey',
  storage_path  text not null,
  size_bytes    bigint,
  sha256        text,
  stage         data_stage not null default 'raw',
  version       int not null default 1,
  parent_file_id uuid references survey_files(id),   -- versi sebelumnya / sumber
  crs_horizontal text,
  crs_vertical   text,
  instrument     text,                             -- alat yang dipakai
  column_order   text,                             -- PNEZD / PENZD
  metadata      jsonb not null default '{}'::jsonb,
  lineage       jsonb not null default '[]'::jsonb, -- riwayat proses
  uploaded_by   uuid references profiles(id) default auth.uid(),
  uploaded_at   timestamptz not null default now()
);
create index if not exists files_project_idx on survey_files (project_id, stage);
-- v0.3.0: jejak instrumen per berkas ukur (untuk cek kalibrasi pada tanggal ukur)
alter table survey_files add column if not exists equipment_id uuid references equipment(id);
alter table survey_files add column if not exists survey_date date;

create table if not exists processing_runs (
  id            uuid primary key default gen_random_uuid(),
  project_id    uuid not null references projects(id) on delete cascade,
  input_file_id uuid references survey_files(id),
  kind          text not null,      -- import, code_correction, transform, geoid, dedup, qaqc, dtm, contour, civil3d_export
  params        jsonb not null default '{}'::jsonb,
  output_stage  data_stage,
  status        text not null default 'running' check (status in ('queued','running','done','failed')),
  log           text,
  run_by        uuid references profiles(id) default auth.uid(),
  started_at    timestamptz not null default now(),
  finished_at   timestamptz
);

create table if not exists survey_points (
  id            bigserial primary key,
  project_id    uuid not null references projects(id) on delete cascade,
  file_id       uuid not null references survey_files(id) on delete cascade,
  stage         data_stage not null default 'raw',
  point_no      text,
  easting       double precision,
  northing      double precision,
  elevation     double precision,
  code          text,
  description   text,
  source_point_id bigint references survey_points(id),  -- lineage ke titik raw
  run_id        uuid references processing_runs(id),
  geom          geometry(Point, 4326),                 -- untuk tampilan saja
  lat           double precision generated always as (st_y(geom)) stored,
  lon           double precision generated always as (st_x(geom)) stored,
  created_at    timestamptz not null default now()
);
create index if not exists points_file_idx on survey_points (file_id, stage);
-- v0.3.0: id eksternal (uuid fitur QField) agar impor ulang tidak menggandakan titik
alter table survey_points add column if not exists ext_id text;
create index if not exists points_ext_idx on survey_points (project_id, ext_id) where ext_id is not null;
create index if not exists points_geom_gix on survey_points using gist (geom);

-- isi geom tampilan otomatis dari E,N + EPSG proyek
create or replace function survey_points_set_geom() returns trigger
language plpgsql as $$
declare v_epsg int;
begin
  if new.easting is not null and new.northing is not null then
    select utm_epsg into v_epsg from projects where id = new.project_id;
    new.geom := st_transform(st_setsrid(st_makepoint(new.easting, new.northing), coalesce(v_epsg, 32748)), 4326);
  else
    new.geom := null;
  end if;
  return new;
end $$;
drop trigger if exists trg_points_geom on survey_points;
create trigger trg_points_geom before insert or update of easting, northing on survey_points
  for each row execute function survey_points_set_geom();

-- ---------------------------------------------------------------------
-- 8. PERLINDUNGAN DATA MENTAH (Data Governance)
-- ---------------------------------------------------------------------
create or replace function protect_raw() returns trigger
language plpgsql as $$
begin
  if (tg_op = 'DELETE' and old.stage = 'raw') then
    raise exception 'Data RAW tidak boleh dihapus (tabel %, id %)', tg_table_name, old.id;
  end if;
  if (tg_op = 'UPDATE' and old.stage = 'raw') then
    if tg_table_name = 'survey_files' then
      -- hanya metadata pelengkap yang boleh dilengkapi, bukan isi/berkas
      if new.storage_path is distinct from old.storage_path
         or new.sha256 is distinct from old.sha256
         or new.stage is distinct from old.stage then
        raise exception 'Berkas RAW tidak boleh ditimpa. Buat versi baru (parent_file_id).';
      end if;
    else
      raise exception 'Titik RAW tidak boleh diubah. Buat titik tahap processed yang merujuk source_point_id.';
    end if;
  end if;
  return coalesce(new, old);
end $$;

drop trigger if exists trg_protect_raw_files on survey_files;
create trigger trg_protect_raw_files before update or delete on survey_files
  for each row execute function protect_raw();
drop trigger if exists trg_protect_raw_points on survey_points;
create trigger trg_protect_raw_points before update or delete on survey_points
  for each row execute function protect_raw();

-- ---------------------------------------------------------------------
-- 9. MODULE 05 — QA/QC
-- ---------------------------------------------------------------------
create table if not exists qaqc_rules (
  code        text primary key,
  name        text not null,
  severity    severity not null,
  weight      numeric not null default 1,      -- bobot pengurang skor
  params      jsonb not null default '{}'::jsonb,
  recommendation text,
  active      boolean not null default true
);

insert into qaqc_rules (code, name, severity, weight, params, recommendation) values
  ('Q01_MISSING_COORD', 'Koordinat E/N kosong',                  'critical', 3, '{}', 'Cek ulang file mentah / catatan lapangan; titik tanpa koordinat tidak bisa dipakai.'),
  ('Q02_DUP_POINTNO',   'Nomor titik ganda',                     'warning',  1, '{}', 'Beri akhiran nomor (mis. 101A) atau hapus pada tahap processed bila memang ukuran ulang.'),
  ('Q03_DUP_COORD',     'Koordinat ganda (jarak < toleransi)',   'warning',  1, '{"tol_m":0.02}', 'Periksa apakah titik terukur dua kali; pertahankan satu pada tahap processed.'),
  ('Q04_INVALID_ELEV',  'Elevasi kosong / nol / di luar rentang','critical', 3, '{"min":-50,"max":3500}', 'Periksa tinggi antena / tinggi alat dan koreksi geoid.'),
  ('Q05_ELEV_OUTLIER',  'Elevasi pencilan (spike) terhadap tetangga', 'warning', 2, '{"radius_m":30,"k":4,"min_abs_m":1.0,"min_neighbors":4}', 'Bandingkan dengan titik sekitar; kemungkinan salah tinggi target/pole.'),
  ('Q06_UNKNOWN_CODE',  'Kode survey tidak ada di kamus',        'warning',  1, '{}', 'Koreksi kode sesuai Survey Code Dictionary.'),
  ('Q07_MISSING_DESC',  'Deskripsi kosong',                      'info',     0.3, '{}', 'Lengkapi deskripsi titik.'),
  ('Q08_OUTSIDE_BOUNDARY','Titik di luar batas proyek (+buffer)', 'warning', 1, '{"buffer_m":200}', 'Pastikan zona UTM / urutan kolom (PNEZD vs PENZD) benar.'),
  ('Q09_MISSING_CRS',   'CRS berkas belum diisi',                'critical', 5, '{}', 'Isi CRS horizontal & vertikal pada metadata berkas.'),
  ('Q10_MISSING_META',  'Metadata alat / urutan kolom kosong',   'info',     1, '{}', 'Lengkapi instrumen dan urutan kolom.'),
  ('Q11_BM_MISSING',    'Tidak ada titik kontrol (BM/CP) dalam berkas', 'warning', 2, '{}', 'Sertakan pengikatan ke BM/CP agar hasil dapat diverifikasi.')
on conflict (code) do nothing;

create table if not exists qaqc_runs (
  id           uuid primary key default gen_random_uuid(),
  project_id   uuid not null references projects(id) on delete cascade,
  file_id      uuid not null references survey_files(id) on delete cascade,
  run_by       uuid references profiles(id) default auth.uid(),
  run_at       timestamptz not null default now(),
  total_points int not null default 0,
  n_critical   int not null default 0,
  n_warning    int not null default 0,
  n_info       int not null default 0,
  score        numeric not null default 0,       -- 0..100
  result       text not null check (result in ('pass','conditional','fail')),
  summary      jsonb not null default '{}'::jsonb
);

create table if not exists qaqc_issues (
  id          bigserial primary key,
  run_id      uuid not null references qaqc_runs(id) on delete cascade,
  point_id    bigint references survey_points(id) on delete cascade,
  rule_code   text not null references qaqc_rules(code),
  severity    severity not null,
  message     text not null,
  recommendation text,
  resolved    boolean not null default false
);
create index if not exists qaqc_issues_run_idx on qaqc_issues (run_id);

-- ---------------------------------------------------------------------
-- 10. MODULE 08/11 — DELIVERABLE & APPROVAL
-- ---------------------------------------------------------------------
create table if not exists deliverables (
  id           uuid primary key default gen_random_uuid(),
  project_id   uuid not null references projects(id) on delete cascade,
  kind         text not null check (kind in ('DTM','DSM','KONTUR','LANDXML','DWG','DXF','POINT_ENGINEERING','LAPORAN_TEKNIS','PETA','LAINNYA')),
  title        text not null,
  file_id      uuid references survey_files(id),
  stage        data_stage not null default 'processed',
  civil3d_status text not null default 'not_started' check (civil3d_status in ('not_started','sent_to_civil3d','design_in_progress','returned','validated')),
  due_date     date,
  status       text not null default 'draft' check (status in ('draft','submitted','returned','approved')),
  submitted_at timestamptz,
  approved_by  uuid references profiles(id),
  approved_at  timestamptz,
  created_by   uuid references profiles(id) default auth.uid(),
  created_at   timestamptz not null default now()
);

create table if not exists approvals (
  id           uuid primary key default gen_random_uuid(),
  entity_type  text not null check (entity_type in ('field_report','survey_file','qaqc_run','deliverable','assignment')),
  entity_id    uuid not null,
  decision     text not null check (decision in ('approved','returned')),
  note         text,
  decided_by   uuid not null references profiles(id) default auth.uid(),
  decided_role app_role,
  decided_at   timestamptz not null default now()
);
create index if not exists approvals_entity_idx on approvals (entity_type, entity_id);

-- ---------------------------------------------------------------------
-- 11. ALERT & EXCEPTION MANAGEMENT
-- ---------------------------------------------------------------------
create table if not exists alert_rules (
  code                 text primary key,
  name                 text not null,
  severity             severity not null,
  escalate_after_hours numeric not null default 24,
  escalation_path      app_role[] not null default '{team_leader,head_geodetic}',
  params               jsonb not null default '{}'::jsonb,
  active               boolean not null default true
);

insert into alert_rules (code, name, severity, escalate_after_hours, escalation_path, params) values
  ('A01_ASSIGN_OVERDUE',  'Penugasan melewati tenggat',                 'warning',  24, '{team_leader,head_geodetic}', '{}'),
  ('A02_NO_DAILY_REPORT', 'Penugasan berjalan tanpa laporan harian',    'warning',  12, '{team_leader,head_geodetic}', '{"cutoff_hour_wib":18}'),
  ('A03_NO_CHECKOUT',     'Check-in tanpa check-out > 12 jam',          'info',     12, '{team_leader}',               '{"hours":12}'),
  ('A04_QAQC_FAIL',       'Hasil QA/QC gagal',                          'critical',  8, '{team_leader,head_geodetic}', '{}'),
  ('A05_REVIEW_PENDING',  'Laporan/berkas menunggu review terlalu lama','warning',  24, '{team_leader,head_geodetic}', '{"days":2}'),
  ('A06_DELIV_UNAPPROVED','Deliverable belum disetujui mendekati tenggat','warning', 24, '{head_geodetic,executive}',  '{"days_before_due":3}'),
  ('A07_PROJECT_RISK',    'Proyek berisiko terlambat (progres < waktu berjalan)', 'critical', 48, '{head_geodetic,executive}', '{"gap_pct":20}'),
  ('A08_CALIBRATION_DUE', 'Kalibrasi alat jatuh tempo',                 'warning',  72, '{team_leader}',               '{"days_before":14}'),
  ('A09_COVERAGE_GAP',    'Cakupan titik survey belum lengkap di batas proyek', 'info', 72, '{team_leader}',           '{"cell_m":50,"min_cover_pct":80}')
on conflict (code) do nothing;

create table if not exists alerts (
  id              uuid primary key default gen_random_uuid(),
  rule_code       text not null references alert_rules(code),
  severity        severity not null,
  dedup_key       text not null,                    -- satu alert aktif per kondisi
  entity_type     text,
  entity_id       uuid,
  project_id      uuid references projects(id) on delete cascade,
  region_id       smallint references regions(id),
  responsible_id  uuid references profiles(id),     -- orang yang harus bertindak
  title           text not null,
  detail          text,
  recommendation  text,
  status          alert_status not null default 'open',
  escalation_level smallint not null default 0,
  escalated_to    app_role,
  escalated_at    timestamptz,
  created_at      timestamptz not null default now(),
  last_seen_at    timestamptz not null default now(),
  acknowledged_by uuid references profiles(id),
  acknowledged_at timestamptz,
  resolved_at     timestamptz,
  resolution_note text
);
create unique index if not exists alerts_active_dedup on alerts (dedup_key) where status <> 'resolved';
create index if not exists alerts_status_idx on alerts (status, severity);

create table if not exists alert_actions (
  id         bigserial primary key,
  alert_id   uuid not null references alerts(id) on delete cascade,
  actor      uuid references profiles(id) default auth.uid(),
  action     text not null check (action in ('acknowledge','comment','escalate','resolve','reopen','auto_escalate','auto_resolve')),
  note       text,
  at         timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 12. AUDIT TRAIL
-- ---------------------------------------------------------------------
create table if not exists audit_log (
  id         bigserial primary key,
  at         timestamptz not null default now(),
  actor      uuid default auth.uid(),
  table_name text not null,
  row_id     text,
  action     text not null,
  old_data   jsonb,
  new_data   jsonb
);
create index if not exists audit_table_row_idx on audit_log (table_name, row_id);

create or replace function audit_trigger() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_row jsonb;
begin
  v_row := to_jsonb(coalesce(new, old));
  insert into audit_log (table_name, row_id, action, old_data, new_data)
  values (tg_table_name, v_row->>'id', tg_op,
          case when tg_op in ('UPDATE','DELETE') then to_jsonb(old) - 'geom' - 'boundary' - 'area' end,
          case when tg_op in ('INSERT','UPDATE') then to_jsonb(new) - 'geom' - 'boundary' - 'area' end);
  return coalesce(new, old);
end $$;

create or replace function touch_updated_at() returns trigger
language plpgsql as $$ begin new.updated_at := now(); return new; end $$;

do $$
declare t text;
begin
  foreach t in array array['profiles','projects','project_members','milestones','equipment','assignments',
                           'field_reports','survey_files','processing_runs','qaqc_runs','deliverables',
                           'approvals','alerts']
  loop
    execute format('drop trigger if exists trg_audit on %I', t);
    execute format('create trigger trg_audit after insert or update or delete on %I for each row execute function audit_trigger()', t);
  end loop;
  foreach t in array array['profiles','projects','assignments']
  loop
    execute format('drop trigger if exists trg_touch on %I', t);
    execute format('create trigger trg_touch before update on %I for each row execute function touch_updated_at()', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------
-- 13. ATURAN ALUR KERJA
-- ---------------------------------------------------------------------
-- Laporan lapangan otomatis menaikkan progres & status penugasan
create or replace function on_field_report() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update assignments
     set progress_pct = greatest(progress_pct, coalesce(new.progress_pct, progress_pct)),
         status = case when status = 'planned' then 'in_progress'
                       when coalesce(new.progress_pct,0) >= 100 and status = 'in_progress' then 'submitted'
                       else status end
   where id = new.assignment_id;
  return new;
end $$;
drop trigger if exists trg_on_field_report on field_reports;
create trigger trg_on_field_report after insert on field_reports
  for each row execute function on_field_report();

-- Check-in otomatis memulai penugasan
create or replace function on_checkin() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'check_in' and new.assignment_id is not null then
    update assignments set status = 'in_progress' where id = new.assignment_id and status = 'planned';
  end if;
  return new;
end $$;
drop trigger if exists trg_on_checkin on field_checkins;
create trigger trg_on_checkin after insert on field_checkins
  for each row execute function on_checkin();
