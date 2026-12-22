-- =====================================================================
-- LGIP 05_v030.sql — v0.3.0
--   A. Personel (kode P01…; terhubung ke akun bila ada)
--   B. Register Instrumen: alat ukur + riwayat kalibrasi + lisensi software
--      (status kalibrasi & "boleh dipakai" DIHITUNG, tidak disimpan)
--   C. Integrasi: Field App, QA/QC (Q12–Q13), alert A12, Command Center
--   D. Jalur QField–GeoPackage (paket keluar & impor balik otomatis)
-- Jalankan SETELAH 01–04. Aman dijalankan ulang.
-- =====================================================================

-- ---------------------------------------------------------------------
-- A. PERSONEL
-- ---------------------------------------------------------------------
create table if not exists personnel (
  id          uuid primary key default gen_random_uuid(),
  code        text unique not null check (code ~ '^P[0-9]{2,3}$'),   -- P01, P09, …
  full_name   text not null,
  region_id   smallint references regions(id),
  position    text,                    -- surveyor, asisten_surveyor, data_processor, team_leader, …
  email       text unique,
  profile_id  uuid unique references profiles(id) on delete set null,
  active      boolean not null default true,
  created_at  timestamptz not null default now()
);

-- Akun yang mendaftar dengan email personel otomatis terhubung
create or replace function link_personnel() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update personnel set profile_id = new.id
   where profile_id is null and email is not null and lower(email) = lower(new.email);
  return new;
end $$;
drop trigger if exists trg_link_personnel on profiles;
create trigger trg_link_personnel after insert or update of email on profiles for each row execute function link_personnel();

-- ---------------------------------------------------------------------
-- B1. REGISTER ALAT UKUR (memperluas tabel equipment)
-- ---------------------------------------------------------------------
alter table equipment add column if not exists brand text;
alter table equipment add column if not exists model text;
alter table equipment add column if not exists holder_personnel_id uuid references personnel(id);
alter table equipment add column if not exists condition text;
alter table equipment add column if not exists ownership text not null default 'milik_sendiri';
alter table equipment add column if not exists calibration_required boolean not null default true;
alter table equipment add column if not exists calibration_interval_months smallint not null default 12;
alter table equipment add column if not exists serial_verified boolean not null default false;
alter table equipment add column if not exists data_source text;
alter table equipment add column if not exists updated_at timestamptz not null default now();

alter table equipment drop constraint if exists equipment_status_check;
alter table equipment add constraint equipment_status_check
  check (status in ('available','in_use','maintenance','broken','procurement','retired'));
alter table equipment drop constraint if exists equipment_condition_check;
alter table equipment add constraint equipment_condition_check
  check (condition is null or condition in ('baik','perlu_servis','rusak'));
alter table equipment drop constraint if exists equipment_ownership_check;
alter table equipment add constraint equipment_ownership_check
  check (ownership in ('milik_sendiri','dalam_pengadaan','sewa','vendor'));
-- nomor seri unik bila sudah terverifikasi
create unique index if not exists equipment_serial_uq on equipment (serial_no) where serial_verified and serial_no is not null;

create table if not exists equipment_calibrations (
  id              uuid primary key default gen_random_uuid(),
  equipment_id    uuid not null references equipment(id) on delete cascade,
  calibrated_on   date not null,
  valid_until     date not null,
  institution     text,
  certificate_no  text,
  file_id         uuid references survey_files(id),     -- sertifikat (PDF) di repositori
  notes           text,
  created_by      uuid references profiles(id) default auth.uid(),
  created_at      timestamptz not null default now(),
  check (valid_until > calibrated_on)
);
create index if not exists calib_equipment_idx on equipment_calibrations (equipment_id, valid_until desc);
alter table equipment_calibrations add column if not exists certificate_path text;   -- bucket reference: kalibrasi/<kode>/<berkas>

-- valid_until otomatis = tanggal kalibrasi + interval alat (bila tidak diisi)
create or replace function calib_defaults() returns trigger
language plpgsql as $$
begin
  if new.valid_until is null then
    new.valid_until := new.calibrated_on
      + make_interval(months => coalesce((select calibration_interval_months from equipment where id = new.equipment_id), 12));
  end if;
  return new;
end $$;
drop trigger if exists trg_calib_defaults on equipment_calibrations;
create trigger trg_calib_defaults before insert or update on equipment_calibrations for each row execute function calib_defaults();

-- equipment.calibration_due selalu = masa berlaku kalibrasi terakhir (dipakai alert A08 & decision support)
create or replace function sync_calibration_due() returns trigger
language plpgsql security definer set search_path = public as $$
declare e uuid := coalesce(new.equipment_id, old.equipment_id);
begin
  update equipment set calibration_due = (select max(valid_until) from equipment_calibrations where equipment_id = e),
                       updated_at = now()
   where id = e;
  return coalesce(new, old);
end $$;
drop trigger if exists trg_sync_cal_due on equipment_calibrations;
create trigger trg_sync_cal_due after insert or update or delete on equipment_calibrations for each row execute function sync_calibration_due();

-- Tanggal acuan WIB
create or replace function wib_today() returns date language sql stable as $$ select (now() at time zone 'Asia/Jakarta')::date $$;

-- Status kalibrasi dihitung pada tanggal tertentu (sama dengan kolom "Status Kalibrasi" register)
create or replace function equipment_cal_status(p_equipment uuid, p_on date default null) returns text
language sql stable security definer set search_path = public as $$
  select case
           when not e.calibration_required then 'Tidak wajib'
           when c.valid_until is null then 'Belum ada data'
           when c.valid_until < coalesce(p_on, wib_today()) then 'Kedaluwarsa'
           when c.valid_until - coalesce(p_on, wib_today()) <= 30 then 'Jatuh tempo 30 hari'
           else 'Berlaku' end
  from equipment e
  left join lateral (select max(valid_until) valid_until from equipment_calibrations k
                      where k.equipment_id = e.id and k.calibrated_on <= coalesce(p_on, wib_today())) c on true
  where e.id = p_equipment
$$;

-- "Boleh dipakai": tersedia, kondisi baik, dan kalibrasi berlaku / tidak wajib pada tanggal itu
create or replace function equipment_usable(p_equipment uuid, p_on date default null) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(e.status in ('available','in_use') and e.condition = 'baik'
                  and equipment_cal_status(e.id, p_on) in ('Berlaku','Jatuh tempo 30 hari','Tidak wajib'), false)
  from equipment e where e.id = p_equipment
$$;

-- ---------------------------------------------------------------------
-- B2. LISENSI SOFTWARE (dipisah dari alat ukur: tidak dikalibrasi)
-- ---------------------------------------------------------------------
create table if not exists software_licenses (
  id                 uuid primary key default gen_random_uuid(),
  code               text unique not null,                 -- SFT-KWC-CAD-01
  product            text not null,                        -- Civil 3D
  region_id          smallint references regions(id),      -- tim pemakai
  holder_personnel_id uuid references personnel(id),
  status             text not null default 'available' check (status in ('available','procurement','expired','retired')),
  ownership          text not null default 'milik_sendiri' check (ownership in ('milik_sendiri','dalam_pengadaan','sewa','vendor')),
  license_type       text,                                 -- subscription / perpetual / network
  license_key_ref    text,                                 -- RUJUKAN saja (mis. no. kontrak); kunci lisensi tidak disimpan
  expires_on         date,
  data_source        text,
  notes              text,
  created_at         timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- B3. VIEW REGISTER (format sama dengan dokumen Register Instrumen)
-- ---------------------------------------------------------------------
drop view if exists v_equipment_summary;
drop view if exists v_asset_register;
drop view if exists v_equipment_register;
create view v_equipment_register with (security_invoker = true) as
select e.id, e.code as id_instrumen, rg.code as tim, e.region_id,
       case e.kind when 'GNSS' then 'Receiver GNSS' when 'TOTAL_STATION' then 'Total station' when 'WATERPASS' then 'Waterpass'
                   when 'DRONE' then 'Drone' when 'LIDAR' then 'LiDAR' else 'Lainnya' end as jenis,
       e.kind, e.brand as merk, e.model as tipe, e.serial_no as nomor_seri, e.serial_verified,
       p.code as pemegang_id, p.full_name as nama_pemegang,
       case e.condition when 'baik' then 'Baik' when 'perlu_servis' then 'Perlu servis' when 'rusak' then 'Rusak' end as kondisi,
       case e.status when 'available' then 'Tersedia' when 'in_use' then 'Dipakai' when 'maintenance' then 'Servis'
                     when 'broken' then 'Rusak' when 'procurement' then 'Belum tersedia' else 'Tidak aktif' end as status_pakai,
       e.status,
       case e.ownership when 'milik_sendiri' then 'Milik sendiri' when 'dalam_pengadaan' then 'Dalam pengadaan' when 'sewa' then 'Sewa' else 'Vendor / konsultan' end as kepemilikan,
       e.calibration_required as wajib_kalibrasi,
       (select max(calibrated_on) from equipment_calibrations k where k.equipment_id = e.id) as kalibrasi_terakhir,
       (select max(valid_until) from equipment_calibrations k where k.equipment_id = e.id) as berlaku_sd,
       equipment_cal_status(e.id) as status_kalibrasi,
       equipment_usable(e.id) as boleh_dipakai,
       e.data_source as sumber_data,
       -- penggunaan hari ini dari Field App (check-in membawa daftar alat)
       (select string_agg(distinct pf.full_name, ', ') from field_checkins c join profiles pf on pf.id = c.user_id
         where e.id = any(c.equipment_ids) and c.kind = 'check_in' and (c.at at time zone 'Asia/Jakarta')::date = wib_today()) as dipakai_hari_ini,
       array_remove(array[
         case when e.serial_no is null then 'nomor seri kosong' end,
         case when e.serial_no is not null and not e.serial_verified then 'nomor seri belum terverifikasi / sintetis' end,
         case when e.condition is null then 'kondisi belum diisi' end,
         case when e.status = 'procurement' and e.condition is not null then 'kondisi diisi padahal alat belum tersedia' end,
         case when e.holder_personnel_id is null then 'pemegang belum ditetapkan' end,
         case when rg.code is not null and e.code !~ ('-' || rg.code || '-') then 'kode tim pada ID tidak sama dengan kolom Tim' end,
         case when e.calibration_required and not exists (select 1 from equipment_calibrations k where k.equipment_id = e.id)
              and e.status <> 'procurement' then 'riwayat kalibrasi kosong' end
       ], null) as temuan_data
from equipment e
left join regions rg on rg.id = e.region_id
left join personnel p on p.id = e.holder_personnel_id
where e.status <> 'retired';

drop view if exists v_software_register;
create view v_software_register with (security_invoker = true) as
select s.id, s.code as id_lisensi, rg.code as tim, s.region_id, s.product as produk,
       p.code as pemegang_id, p.full_name as nama_pemegang,
       case s.status when 'available' then 'Tersedia' when 'procurement' then 'Belum tersedia' when 'expired' then 'Kedaluwarsa' else 'Tidak aktif' end as status_pakai,
       case s.ownership when 'milik_sendiri' then 'Milik sendiri' when 'dalam_pengadaan' then 'Dalam pengadaan' when 'sewa' then 'Sewa' else 'Vendor / konsultan' end as kepemilikan,
       s.license_type, s.expires_on, s.data_source as sumber_data,
       array_remove(array[
         case when rg.code is not null and s.code !~ ('-' || rg.code || '-') then 'kode tim pada ID (' || split_part(s.code,'-',2) || ') tidak sama dengan kolom Tim (' || rg.code || ')' end,
         case when s.holder_personnel_id is null then 'pemegang belum ditetapkan' end,
         case when s.expires_on is not null and s.expires_on < wib_today() then 'lisensi kedaluwarsa' end
       ], null) as temuan_data
from software_licenses s
left join regions rg on rg.id = s.region_id
left join personnel p on p.id = s.holder_personnel_id;

-- Gabungan untuk ekspor (urutan & kolom seperti dokumen register)
create view v_asset_register with (security_invoker = true) as
select id_instrumen as id_aset, tim, jenis, merk, tipe, nomor_seri, pemegang_id, nama_pemegang, kondisi, status_pakai, kepemilikan,
       case when wajib_kalibrasi then 'Ya' else 'Tidak' end wajib_kalibrasi, kalibrasi_terakhir, berlaku_sd, status_kalibrasi,
       case when boleh_dipakai then 'Ya' else 'Tidak' end boleh_dipakai, sumber_data, 1 as urut
from v_equipment_register
union all
select id_lisensi, tim, produk, null, null, null, pemegang_id, nama_pemegang, null, status_pakai, kepemilikan,
       'Tidak', null, null, null, case when status_pakai = 'Tersedia' then 'Ya' else 'Tidak' end, sumber_data, 2
from v_software_register;

-- Ringkasan per tim untuk Command Center
create view v_equipment_summary with (security_invoker = true) as
select tim, region_id, count(*) total,
       count(*) filter (where boleh_dipakai) boleh_dipakai,
       count(*) filter (where status_kalibrasi = 'Jatuh tempo 30 hari') jatuh_tempo,
       count(*) filter (where status_kalibrasi = 'Kedaluwarsa') kedaluwarsa,
       count(*) filter (where status = 'procurement') pengadaan,
       count(*) filter (where dipakai_hari_ini is not null) dipakai_hari_ini,
       count(*) filter (where cardinality(temuan_data) > 0) dengan_temuan
from v_equipment_register group by tim, region_id;

-- ---------------------------------------------------------------------
-- C1. INTEGRASI FIELD APP: alat tidak laik ditandai (sinkron offline tidak pernah ditolak)
-- ---------------------------------------------------------------------
alter table field_reports add column if not exists equipment_issues text[] not null default '{}';

create or replace function flag_report_equipment() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.equipment_issues := coalesce((
    select array_agg(e.code || ': ' || equipment_cal_status(e.id, new.report_date)
                     || case when e.condition is distinct from 'baik' then ', kondisi ' || coalesce(e.condition,'?') else '' end)
      from equipment e where e.id = any(new.equipment_ids) and not equipment_usable(e.id, new.report_date)), '{}');
  return new;
end $$;
drop trigger if exists trg_flag_report_equipment on field_reports;
create trigger trg_flag_report_equipment before insert or update of equipment_ids, report_date on field_reports
  for each row execute function flag_report_equipment();

-- ---------------------------------------------------------------------
-- C2. QA/QC: instrumen ukur
-- ---------------------------------------------------------------------
insert into qaqc_rules (code, name, severity, weight, params, recommendation) values
  ('Q12_INSTRUMENT_CAL',   'Instrumen tidak laik (kalibrasi/kondisi) pada tanggal ukur', 'critical', 5, '{}',
   'Data dari instrumen tanpa kalibrasi berlaku tidak dapat divalidasi: kalibrasi ulang lalu ukur ulang, atau lampirkan pembuktian ikatan ke BM.'),
  ('Q13_INSTRUMENT_UNSET', 'Instrumen ukur tidak dipilih dari register',               'info',     0.5, '{}',
   'Pilih instrumen dari register saat mengunggah agar status kalibrasinya dapat diperiksa.')
on conflict (code) do nothing;

-- ---------------------------------------------------------------------
-- C3. ALERT A12 — alat tidak laik dipakai di lapangan
-- ---------------------------------------------------------------------
insert into alert_rules (code, name, severity, escalate_after_hours, escalation_path, params) values
  ('A12_EQUIP_UNUSABLE_USED', 'Instrumen tidak laik dipakai di lapangan', 'critical', 8, '{team_leader,head_geodetic}', '{"days":14}')
on conflict (code) do nothing;

create or replace function generate_alerts_ext_v030() returns void
language plpgsql security definer set search_path = public as $$
declare r record; prm jsonb;
begin
  select params into prm from alert_rules where code = 'A12_EQUIP_UNUSABLE_USED';
  for r in select fr.id, fr.report_date, fr.equipment_issues, fr.user_id, a.project_id, p.region_id, p.code pcode, pf.full_name
             from field_reports fr join assignments a on a.id = fr.assignment_id join projects p on p.id = a.project_id
             join profiles pf on pf.id = fr.user_id
            where cardinality(fr.equipment_issues) > 0
              and fr.report_date > wib_today() - coalesce((prm->>'days')::int, 14) loop
    perform upsert_alert('A12_EQUIP_UNUSABLE_USED', 'A12:' || r.id, 'field_report', r.id, r.project_id, r.region_id, r.user_id,
      format('[%s] %s memakai instrumen tidak laik (%s)', r.pcode, r.full_name, to_char(r.report_date, 'DD Mon')),
      array_to_string(r.equipment_issues, '; '),
      'Hentikan pemakaian alat, tandai data hari itu untuk verifikasi ulang, jadwalkan kalibrasi.');
  end loop;
end $$;
revoke execute on function generate_alerts_ext_v030() from anon, authenticated;

-- ---------------------------------------------------------------------
-- D. JALUR QFIELD–GEOPACKAGE
--    Portal: job qfield_package → ZIP (proyek QGIS + GeoPackage) → Field App mengunduh
--    QField: ukur offline → "Kirim folder terkompresi" → Field App / Portal mengunggah
--    Database: unggahan bertanda source=qfield otomatis menjadi job qfield_import
-- ---------------------------------------------------------------------
alter table processing_jobs drop constraint if exists processing_jobs_kind_check;
alter table processing_jobs add constraint processing_jobs_kind_check check (kind in
  ('ingest','transform','terrain','surface_compare','civil3d_export','civil3d_import','layer_import','qfield_package','qfield_import'));

create table if not exists qfield_packages (
  id             uuid primary key,                       -- = package_id di dalam GeoPackage
  project_id     uuid not null references projects(id) on delete cascade,
  assignment_id  uuid references assignments(id) on delete set null,
  file_id        uuid references survey_files(id) on delete set null,   -- ZIP paket
  epsg           int not null,
  layers         jsonb not null default '{}'::jsonb,
  created_by     uuid references profiles(id),
  created_at     timestamptz not null default now()
);
create table if not exists qfield_imports (
  id             uuid primary key default gen_random_uuid(),
  package_id     uuid references qfield_packages(id) on delete set null,
  project_id     uuid not null references projects(id) on delete cascade,
  file_id        uuid not null references survey_files(id) on delete cascade,
  job_id         uuid references processing_jobs(id) on delete set null,
  points_new     int not null default 0,
  points_skipped int not null default 0,
  lines          int not null default 0,
  polygons       int not null default 0,
  photos         int not null default 0,
  layer_id       uuid references spatial_layers(id) on delete set null,
  created_at     timestamptz not null default now()
);

create or replace function auto_qfield_import() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.stage = 'raw' and new.metadata->>'source' = 'qfield' and new.format in ('GPKG','ZIP') then
    insert into processing_jobs (project_id, kind, input_file_ids, params, requested_by)
    values (new.project_id, 'qfield_import', array[new.id],
            jsonb_build_object('auto', true, 'package_id', new.metadata->>'package_id'), new.uploaded_by);
  end if;
  return new;
end $$;
drop trigger if exists trg_auto_qfield_import on survey_files;
create trigger trg_auto_qfield_import after insert on survey_files for each row execute function auto_qfield_import();

-- Surveyor boleh meminta paket QField untuk penugasannya sendiri
create or replace function request_qfield_package(p_assignment uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare a assignments; v_id uuid;
begin
  select * into a from assignments where id = p_assignment;
  if a.id is null or not can_see_assignment(p_assignment) then raise exception 'Penugasan tidak ditemukan'; end if;
  insert into processing_jobs (project_id, kind, params, requested_by)
  values (a.project_id, 'qfield_package', jsonb_build_object('assignment_id', a.id), auth.uid())
  returning id into v_id;
  return v_id;
end $$;
revoke execute on function request_qfield_package(uuid) from anon;

-- ---------------------------------------------------------------------
-- E. RLS & AUDIT
-- ---------------------------------------------------------------------
do $$
declare t text; r record;
begin
  foreach t in array array['personnel','equipment_calibrations','software_licenses','qfield_packages','qfield_imports'] loop
    execute format('alter table %I enable row level security', t);
    for r in select policyname from pg_policies where schemaname='public' and tablename=t loop
      execute format('drop policy if exists %I on %I', r.policyname, t);
    end loop;
    execute format('drop trigger if exists trg_audit on %I', t);
    execute format('create trigger trg_audit after insert or update or delete on %I for each row execute function audit_trigger()', t);
  end loop;
end $$;

create policy personnel_read on personnel for select to authenticated using (my_role() is not null);
create policy personnel_write on personnel for all to authenticated using (has_role('team_leader','admin')) with check (has_role('team_leader','admin'));

create policy calib_read on equipment_calibrations for select to authenticated
  using (exists (select 1 from equipment e where e.id = equipment_id));
create policy calib_write on equipment_calibrations for all to authenticated
  using (has_role('team_leader','admin') or (has_role('data_processor') and exists (select 1 from equipment e where e.id = equipment_id and e.region_id = my_region())))
  with check (has_role('team_leader','admin') or (has_role('data_processor') and exists (select 1 from equipment e where e.id = equipment_id and e.region_id = my_region())));

create policy software_read on software_licenses for select to authenticated using (can_see_region(region_id) or region_id is null);
create policy software_write on software_licenses for all to authenticated using (has_role('team_leader','admin')) with check (has_role('team_leader','admin'));

create policy qpk_read on qfield_packages for select to authenticated using (can_see_region(project_region(project_id)));
create policy qim_read on qfield_imports for select to authenticated using (can_see_region(project_region(project_id)));

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin execute 'alter publication supabase_realtime add table qfield_imports'; exception when duplicate_object then null; end;
  end if;
end $$;

-- ---------------------------------------------------------------------
-- F. PENGERASAN HAK EKSEKUSI FUNGSI
--    PostgreSQL memberi EXECUTE ke PUBLIC secara bawaan; "revoke from anon, authenticated"
--    saja tidak cukup. Fungsi internal hanya untuk pemilik database (worker, pg_cron, fungsi lain).
-- ---------------------------------------------------------------------
do $$
declare f text;
begin
  foreach f in array array[
    'claim_job(text,uuid)','generate_alerts()','escalate_alerts()','generate_alerts_ext()','generate_alerts_ext_v030()',
    'upsert_alert(text,text,text,uuid,uuid,smallint,uuid,text,text,text)','run_qaqc_system(uuid)'] loop
    if to_regprocedure(f) is not null then
      execute 'revoke execute on function ' || f || ' from public, anon, authenticated';
    end if;
  end loop;
  foreach f in array array[
    'decide(text,uuid,text,text)','alert_act(uuid,text,text)','set_user_access(uuid,app_role,smallint,boolean)','claim_first_admin()',
    'run_qaqc(uuid)','create_processed_version(uuid,jsonb)','run_monitoring_now()','enqueue_job(uuid,text,uuid[],jsonb)',
    'cancel_job(uuid)','retry_job(uuid)','request_qfield_package(uuid)','cc_recommendations()','cc_executive_summary()',
    'project_coverage(uuid,numeric)','sa_measure(uuid,jsonb)','sa_boundary_compare(uuid,bigint,bigint)','sa_landuse(uuid,uuid,text)',
    'sa_buffer(uuid,uuid,numeric)','sa_intersect(uuid,uuid,uuid)','sa_masterplan(uuid,uuid,text,numeric)','layer_geojson(uuid,int)',
    'surface_contours_geojson(uuid,boolean)','equipment_cal_status(uuid,date)','equipment_usable(uuid,date)'] loop
    if to_regprocedure(f) is not null then
      execute 'revoke execute on function ' || f || ' from public, anon';
      execute 'grant execute on function ' || f || ' to authenticated';
    end if;
  end loop;
end $$;
