-- =====================================================================
-- LGIP 07_v040.sql — v0.4.0  ALUR KERJA BERBASIS PERAN
--   Peran (enum app_role tetap, label disesuaikan organisasi):
--     team_leader       = SECTION HEAD (Senior Land Surveyor) — pusat integrasi antar tim
--     data_processor    = DATA PROCESSING (per regional)
--     surveyor          = PIC SURVEYOR
--     asisten_surveyor  = ASISTEN SURVEYOR
--     head_geodetic / executive / admin = pimpinan & administrator
--
--   A. Work Order (dari Masterplanning / divisi lain) → Job (penugasan)
--   B. Job baru usulan Surveyor (bila daily job belum diberikan) → approval Section Head
--   C. Penerimaan Work Order oleh PIC, rotasi tim oleh Section Head
--   D. Serah terima data lapangan & dokumentasi: PIC → Data Processing
--   E. Laporan hasil olah data (Data Processing → Section Head)
--   F. Laporan harian Data Processing
--   G. Perubahan data Portal oleh Data Processing → approval Section Head
--   H. Antrean review, decide() diperluas
--   I. KPI per kegiatan & per personel (target dapat diatur)
--   J. Alert A13–A18
--   K. RLS, audit, realtime, hak eksekusi
-- Jalankan SETELAH 01–06. Aman dijalankan ulang.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. FUNGSI BANTU
-- ---------------------------------------------------------------------
-- Petugas lapangan yang tercatat di salah satu job proyek (termasuk hasil rotasi lintas regional)
create or replace function on_project_team(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from assignments s where s.project_id = p
                   and (s.assigned_to = auth.uid() or auth.uid() = any(s.team_member_ids)))
$$;

create or replace function can_see_project(p uuid) returns boolean
language sql stable as $$ select can_see_region(project_region(p)) or on_project_team(p) $$;

-- Petugas lapangan: hanya job miliknya / ia anggota tim (boleh lintas regional setelah rotasi).
-- Peran lain: sesuai regional (Section Head & pimpinan: semua regional).
create or replace function can_see_assignment(a uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from assignments s
     where s.id = a
       and (s.assigned_to = auth.uid() or auth.uid() = any(s.team_member_ids)
            or (not is_field_role() and can_see_region(project_region(s.project_id)))))
$$;

create or replace function is_section_head() returns boolean
language sql stable as $$ select has_role('team_leader','admin') $$;

-- Data Processing penerima default untuk sebuah regional
create or replace function region_processor(r smallint) returns uuid
language sql stable security definer set search_path = public as $$
  select id from profiles where active and role = 'data_processor' and region_id = r order by full_name limit 1
$$;

-- ---------------------------------------------------------------------
-- 0b. CUTI & KETIDAKHADIRAN (v0.4.2) — diisi Section Head di Portal.
--     Dipakai KPI (hari cuti tidak dihitung), alert (tidak dianggap lalai) dan penugasan.
-- ---------------------------------------------------------------------
create table if not exists leaves (
  id          uuid primary key default gen_random_uuid(),
  profile_id  uuid not null references profiles(id) on delete cascade,
  start_date  date not null,
  end_date    date not null,
  kind        text not null default 'cuti' check (kind in ('cuti','sakit','izin','pelatihan','dinas_luar')),
  note        text,
  created_by  uuid references profiles(id) default auth.uid(),
  created_at  timestamptz not null default now(),
  check (end_date >= start_date)
);
create index if not exists leaves_idx on leaves (profile_id, start_date, end_date);

create or replace function on_leave(u uuid, d date) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from leaves l where l.profile_id = u and d between l.start_date and l.end_date)
$$;

-- ---------------------------------------------------------------------
-- A. WORK ORDER
-- ---------------------------------------------------------------------
create sequence if not exists work_order_seq;
create table if not exists work_orders (
  id                  uuid primary key default gen_random_uuid(),
  code                text unique,                         -- WO-2026-0001 (otomatis)
  source              text not null default 'masterplanning'
                        check (source in ('masterplanning','divisi_lain','internal')),
  requesting_division text,                                -- mis. Land Acquisition, Estate, Project Engineering
  requester_name      text,
  requester_contact   text,
  reference_no        text,                                -- nomor memo / email / surat
  title               text not null,
  description         text,
  job_type            text,
  region_id           smallint not null references regions(id),
  project_id          uuid references projects(id) on delete set null,
  location_text       text,
  area                geometry(MultiPolygon, 4326),
  priority            smallint not null default 2 check (priority between 1 and 3),
  requested_date      date not null default (now() at time zone 'Asia/Jakarta')::date,
  due_date            date,
  status              text not null default 'baru' check (status in ('baru','diproses','selesai','ditolak','dibatalkan')),
  status_note         text,
  attachment_paths    text[] not null default '{}',
  created_by          uuid references profiles(id) default auth.uid(),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  closed_at           timestamptz
);
create index if not exists wo_status_idx on work_orders (status, region_id);

create or replace function wo_defaults() returns trigger language plpgsql as $$
begin
  if tg_op = 'INSERT' and new.code is null then
    new.code := 'WO-' || to_char(now() at time zone 'Asia/Jakarta', 'YYYY') || '-' || lpad(nextval('work_order_seq')::text, 4, '0');
  end if;
  if new.status in ('selesai','ditolak','dibatalkan') and new.closed_at is null then new.closed_at := now(); end if;
  if new.status in ('baru','diproses') then new.closed_at := null; end if;
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists trg_wo_defaults on work_orders;
create trigger trg_wo_defaults before insert or update on work_orders for each row execute function wo_defaults();

-- ---------------------------------------------------------------------
-- B/C. JOB (PENUGASAN) — perluasan
-- ---------------------------------------------------------------------
alter table assignments add column if not exists work_order_id uuid references work_orders(id) on delete set null;
alter table assignments add column if not exists job_type text;
alter table assignments add column if not exists origin text not null default 'section_head';
alter table assignments add column if not exists job_approval text not null default 'approved';
alter table assignments add column if not exists proposal_note text;
alter table assignments add column if not exists job_decided_by uuid references profiles(id);
alter table assignments add column if not exists job_decided_at timestamptz;
alter table assignments add column if not exists accepted_at timestamptz;
alter table assignments add column if not exists accepted_by uuid references profiles(id);
alter table assignments add column if not exists client_id uuid;
-- Kategori job (v0.4.2): 'lapangan' = PIC Surveyor & Asisten · 'studio' = Data Processing (olah data, gambar, laporan, update database)
alter table assignments add column if not exists category text;
alter table work_orders add column if not exists category text;
alter table assignments add column if not exists location_text text;
alter table assignments add column if not exists submitted_at timestamptz;     -- PIC mengajukan job selesai (v0.4.1)
alter table assignments add column if not exists submit_note text;       -- lokasi baru yang belum punya proyek (usulan dari lapangan)
do $$ begin
  alter table assignments add constraint assignments_origin_chk check (origin in ('section_head','surveyor'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table assignments add constraint assignments_job_approval_chk check (job_approval in ('pending','approved','rejected'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table assignments add constraint assignments_category_chk check (category in ('lapangan','studio'));
exception when duplicate_object then null; end $$;

create or replace function studio_job_type(t text) returns boolean language sql immutable as $$
  select t in ('olah_data','drafting','laporan','update_database','peta_layout','analisis','studio_lainnya')
$$;

-- kategori diturunkan dari jenis job / peran PIC, lalu dicocokkan dengan peran PIC & anggota
create or replace function job_category_check() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_role app_role;
begin
  select role into v_role from profiles where id = new.assigned_to;
  if new.category is null then
    -- jenis job menentukan kategori; bila jenis kosong, peran PIC yang menentukan
    new.category := case when new.job_type is not null then (case when studio_job_type(new.job_type) then 'studio' else 'lapangan' end)
                         when v_role = 'data_processor' then 'studio' else 'lapangan' end;
  end if;
  if current_setting('lgip.backfill', true) = 'on' then return new; end if;   -- pemberian kategori untuk data lama
  if new.category = 'studio' and v_role not in ('data_processor','team_leader','admin') then
    raise exception 'Job studio dikerjakan Data Processing — pilih PIC Data Processing.';
  end if;
  if new.category = 'lapangan' and v_role = 'data_processor' then
    raise exception 'Job lapangan dikerjakan PIC Surveyor / Asisten — Data Processing menerima job studio.';
  end if;
  if exists (select 1 from profiles p where p.id = any(new.team_member_ids)
               and (case when new.category = 'studio' then p.role <> 'data_processor' else p.role not in ('surveyor','asisten_surveyor') end)) then
    raise exception 'Anggota tim harus sesuai kategori job (lapangan: surveyor/asisten; studio: Data Processing).';
  end if;
  return new;
end $$;
drop trigger if exists trg_job_category on assignments;
create trigger trg_job_category before insert or update of category, assigned_to, team_member_ids, job_type on assignments
  for each row execute function job_category_check();
-- job lama (sebelum v0.4.2) diberi kategori menurut peran PIC-nya (selalu konsisten dengan aturan di atas)
select set_config('lgip.backfill', 'on', false);
update assignments a set category = case when (select role from profiles where id = a.assigned_to) = 'data_processor' then 'studio' else 'lapangan' end
 where a.category is null;
select set_config('lgip.backfill', 'off', false);

create unique index if not exists assignments_client_uidx on assignments (client_id) where client_id is not null;
create index if not exists assignments_wo_idx on assignments (work_order_id);

-- Work Order otomatis "diproses" saat job pertama dibuat darinya
create or replace function wo_on_job() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.work_order_id is not null then
    update work_orders set status = 'diproses' where id = new.work_order_id and status = 'baru';
  end if;
  return new;
end $$;
drop trigger if exists trg_wo_on_job on assignments;
create trigger trg_wo_on_job after insert or update of work_order_id on assignments for each row execute function wo_on_job();

-- Job baru usulan PIC Surveyor / Asisten (bila daily job belum diberikan Section Head).
-- id dibuat di HP agar laporan harian offline bisa langsung merujuk job ini.
drop function if exists propose_job(uuid,uuid,text,text,text,date,date,uuid[],integer,uuid,text);
create or replace function propose_job(p_id uuid, p_project uuid, p_title text, p_description text default null,
                                       p_job_type text default null, p_work_date date default null, p_due_date date default null,
                                       p_team uuid[] default '{}', p_target_points int default null,
                                       p_work_order uuid default null, p_reason text default null, p_location text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_wd date := coalesce(p_work_date, region_today(my_region()));
begin
  if my_role() not in ('surveyor','asisten_surveyor','data_processor') then
    raise exception 'Job usulan dibuat oleh PIC Surveyor / Asisten (lapangan) atau Data Processing (studio). Section Head membuat job langsung di Portal.';
  end if;
  if my_role() = 'data_processor' and p_job_type is not null and not studio_job_type(p_job_type) then
    raise exception 'Data Processing mengusulkan job studio (olah data, gambar, laporan, update database).';
  end if;
  if exists (select 1 from assignments where id = p_id) then return p_id; end if;   -- kiriman ulang dari HP
  if not can_see_region(project_region(p_project)) and not on_project_team(p_project) then
    raise exception 'Proyek di luar regional Anda.';
  end if;
  if coalesce(trim(p_title), '') = '' then raise exception 'Judul job wajib diisi.'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Alasan / dasar pekerjaan wajib diisi (mis. permintaan lisan dari siapa).'; end if;
  if p_work_order is not null and not exists (select 1 from work_orders where id = p_work_order and status in ('baru','diproses')) then
    raise exception 'Work Order tidak aktif.';
  end if;
  insert into assignments (id, client_id, project_id, title, description, job_type, assigned_to, team_member_ids, assigned_by,
                           work_date, due_date, target_points, work_order_id, origin, job_approval, proposal_note, status,
                           accepted_at, accepted_by, location_text)
  values (p_id, p_id, p_project, trim(p_title), p_description, p_job_type, auth.uid(),
          array(select distinct x from unnest(coalesce(p_team, '{}')) x where x <> auth.uid()), auth.uid(),
          v_wd, greatest(coalesce(p_due_date, v_wd), v_wd), p_target_points, p_work_order, 'surveyor', 'pending',
          trim(p_reason), 'planned', now(), auth.uid(), nullif(trim(p_location), ''));
  return p_id;
end $$;

-- PIC / anggota tim menyatakan menerima Work Order / job
create or replace function accept_job(p_assignment uuid) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare v timestamptz;
begin
  if not exists (select 1 from assignments where id = p_assignment
                   and (assigned_to = auth.uid() or auth.uid() = any(team_member_ids))) then
    raise exception 'Job ini bukan milik Anda.';
  end if;
  update assignments set accepted_at = coalesce(accepted_at, now()), accepted_by = coalesce(accepted_by, auth.uid())
   where id = p_assignment returning accepted_at into v;
  return v;
end $$;

-- Rotasi tim oleh Section Head (riwayat tersimpan)
create table if not exists assignment_rotations (
  id            bigserial primary key,
  assignment_id uuid not null references assignments(id) on delete cascade,
  old_pic       uuid references profiles(id),
  new_pic       uuid references profiles(id),
  old_team      uuid[] not null default '{}',
  new_team      uuid[] not null default '{}',
  reason        text not null,
  rotated_by    uuid references profiles(id) default auth.uid(),
  rotated_at    timestamptz not null default now()
);
create index if not exists rotations_as_idx on assignment_rotations (assignment_id, rotated_at desc);

create or replace function rotate_assignment(p_assignment uuid, p_new_pic uuid, p_team uuid[], p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; v_team uuid[];
begin
  if not is_section_head() then raise exception 'Rotasi tim: wewenang Section Head.'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Alasan rotasi wajib diisi.'; end if;
  select * into a from assignments where id = p_assignment for update;
  if not found then raise exception 'Job tidak ditemukan.'; end if;
  if a.status in ('approved','cancelled') then raise exception 'Job sudah selesai / dibatalkan.'; end if;
  if not exists (select 1 from profiles where id = p_new_pic and active
                   and role = any(case when a.category = 'studio' then array['data_processor']::app_role[] else array['surveyor','asisten_surveyor']::app_role[] end)) then
    raise exception 'PIC baru harus % yang aktif.', case when a.category = 'studio' then 'Data Processing' else 'Surveyor / Asisten' end;
  end if;
  v_team := array(select distinct x from unnest(coalesce(p_team, '{}')) x
                   where x <> p_new_pic and exists (select 1 from profiles where id = x and active));
  if a.assigned_to = p_new_pic and a.team_member_ids @> v_team and v_team @> a.team_member_ids then
    raise exception 'Susunan tim tidak berubah.';
  end if;
  update assignments set assigned_to = p_new_pic, team_member_ids = v_team, accepted_at = null, accepted_by = null,
         updated_at = now() where id = p_assignment;
  insert into assignment_rotations (assignment_id, old_pic, new_pic, old_team, new_team, reason)
  values (p_assignment, a.assigned_to, p_new_pic, a.team_member_ids, v_team, trim(p_reason));
end $$;

-- ---------------------------------------------------------------------
-- D. SERAH TERIMA DATA LAPANGAN & DOKUMENTASI (PIC → Data Processing)
-- ---------------------------------------------------------------------
create table if not exists data_handovers (
  id            uuid primary key default gen_random_uuid(),
  client_id     uuid unique,
  assignment_id uuid not null references assignments(id) on delete cascade,
  project_id    uuid references projects(id) on delete cascade,
  from_user     uuid not null references profiles(id) default auth.uid(),
  to_user       uuid references profiles(id),
  kind          text not null default 'data_lapangan' check (kind in ('data_lapangan','qfield','dokumentasi','revisi')),
  survey_date   date not null default (now() at time zone 'Asia/Jakarta')::date,
  note          text,
  points_count  int check (points_count is null or points_count >= 0),
  photo_paths   text[] not null default '{}',          -- bucket field-photos
  status        text not null default 'dikirim' check (status in ('dikirim','diterima','dikembalikan','dilaporkan','selesai')),
  sent_at       timestamptz not null default now(),
  received_at   timestamptz,
  received_by   uuid references profiles(id),
  returned_note text,
  returned_at   timestamptz,
  report_id     uuid,
  created_at    timestamptz not null default now()
);
create index if not exists handovers_to_idx on data_handovers (to_user, status);
create index if not exists handovers_as_idx on data_handovers (assignment_id);
alter table survey_files add column if not exists handover_id uuid references data_handovers(id) on delete set null;

create or replace function handover_defaults() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  select project_id into new.project_id from assignments where id = new.assignment_id;
  if new.to_user is null then new.to_user := region_processor(project_region(new.project_id)); end if;
  new.status := 'dikirim'; new.sent_at := now(); new.received_at := null; new.received_by := null; new.report_id := null;
  return new;
end $$;
drop trigger if exists trg_handover_defaults on data_handovers;
create trigger trg_handover_defaults before insert on data_handovers for each row execute function handover_defaults();

create or replace function handover_receive(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare h data_handovers%rowtype;
begin
  select * into h from data_handovers where id = p_id for update;
  if not found then raise exception 'Serah terima tidak ditemukan.'; end if;
  if not (has_role('data_processor') and (h.to_user = auth.uid() or project_region(h.project_id) = my_region()))
     and not is_section_head() then
    raise exception 'Penerimaan data: wewenang Data Processing regional.';
  end if;
  if h.status <> 'dikirim' then raise exception 'Status sudah %.', h.status; end if;
  update data_handovers set status = 'diterima', received_at = now(), received_by = auth.uid(),
         to_user = case when has_role('data_processor') then auth.uid() else to_user end
   where id = p_id;
end $$;

create or replace function handover_return(p_id uuid, p_note text) returns void
language plpgsql security definer set search_path = public as $$
declare h data_handovers%rowtype;
begin
  select * into h from data_handovers where id = p_id for update;
  if not found then raise exception 'Serah terima tidak ditemukan.'; end if;
  if not (has_role('data_processor') and (h.to_user = auth.uid() or project_region(h.project_id) = my_region()))
     and not is_section_head() then
    raise exception 'Pengembalian data: wewenang Data Processing regional.';
  end if;
  if coalesce(trim(p_note), '') = '' then raise exception 'Sebutkan data / dokumentasi yang kurang.'; end if;
  if h.status not in ('dikirim','diterima') then raise exception 'Status sudah %.', h.status; end if;
  update data_handovers set status = 'dikembalikan', returned_note = trim(p_note), returned_at = now(),
         received_at = coalesce(received_at, now()), received_by = coalesce(received_by, auth.uid())
   where id = p_id;
end $$;

-- ---------------------------------------------------------------------
-- E. LAPORAN HASIL OLAH DATA (Data Processing → Section Head)
-- ---------------------------------------------------------------------
create table if not exists processing_reports (
  id               uuid primary key default gen_random_uuid(),
  client_id        uuid unique,
  project_id       uuid not null references projects(id) on delete cascade,
  assignment_id    uuid references assignments(id) on delete set null,
  handover_ids     uuid[] not null default '{}',
  file_ids         uuid[] not null default '{}',          -- berkas processed / produk turunan
  summary          text not null,
  points_processed int not null default 0 check (points_processed >= 0),
  area_ha          numeric,
  qaqc_result      text,                                 -- otomatis: hasil QA/QC terburuk dari file_ids
  issues           text,
  submitted_by     uuid not null references profiles(id) default auth.uid(),
  submitted_at     timestamptz not null default now(),
  status           review_status not null default 'submitted',
  reviewed_by      uuid references profiles(id),
  reviewed_at      timestamptz,
  review_note      text
);
create index if not exists preports_status_idx on processing_reports (status, submitted_at);

create or replace function preport_before() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.status := 'submitted'; new.reviewed_by := null; new.reviewed_at := null; new.review_note := null; new.submitted_at := now();
  if new.assignment_id is null and array_length(new.handover_ids, 1) > 0 then
    select assignment_id into new.assignment_id from data_handovers where id = new.handover_ids[1];
  end if;
  select case when bool_or(q.result = 'fail') then 'fail'
              when bool_or(q.result = 'conditional') then 'conditional'
              when count(q.result) > 0 then 'pass' end
    into new.qaqc_result
    from (select distinct on (file_id) file_id, result from qaqc_runs
           where file_id = any(new.file_ids) order by file_id, run_at desc) q;
  return new;
end $$;
drop trigger if exists trg_preport_before on processing_reports;
create trigger trg_preport_before before insert on processing_reports for each row execute function preport_before();

create or replace function preport_after() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update data_handovers set status = 'dilaporkan', report_id = new.id,
         received_at = coalesce(received_at, now()), received_by = coalesce(received_by, new.submitted_by)
   where id = any(new.handover_ids) and status in ('dikirim','diterima');
  return new;
end $$;
drop trigger if exists trg_preport_after on processing_reports;
create trigger trg_preport_after after insert on processing_reports for each row execute function preport_after();

-- ---------------------------------------------------------------------
-- F. LAPORAN HARIAN DATA PROCESSING
-- ---------------------------------------------------------------------
create table if not exists dp_daily_reports (
  id               uuid primary key default gen_random_uuid(),
  client_id        uuid unique,
  user_id          uuid not null references profiles(id) default auth.uid(),
  report_date      date not null default (now() at time zone 'Asia/Jakarta')::date,
  activities       text not null,
  assignment_ids   uuid[] not null default '{}',     -- kegiatan (job) yang dikerjakan → KPI per kegiatan
  handover_ids     uuid[] not null default '{}',
  files_processed  int not null default 0 check (files_processed >= 0),
  points_processed int not null default 0 check (points_processed >= 0),
  products         text,
  obstacles        text,
  work_hours       numeric check (work_hours is null or work_hours between 0 and 24),
  status           review_status not null default 'submitted',
  reviewed_by      uuid references profiles(id),
  reviewed_at      timestamptz,
  review_note      text,
  created_at       timestamptz not null default now()
);
create index if not exists dpdaily_idx on dp_daily_reports (user_id, report_date);

-- ---------------------------------------------------------------------
-- G. PERUBAHAN DATA PORTAL OLEH DATA PROCESSING → APPROVAL SECTION HEAD
--    Instrumen, kalibrasi, lisensi, personel, kamus kode. Data Processing tidak lagi
--    menulis langsung ke tabel-tabel ini; semua lewat pengajuan.
-- ---------------------------------------------------------------------
create table if not exists change_requests (
  id            uuid primary key default gen_random_uuid(),
  target_table  text not null check (target_table in ('equipment','equipment_calibrations','software_licenses','personnel','survey_code_dictionary')),
  target_key    text,                                  -- id / kode baris; kosong untuk data baru
  action        text not null check (action in ('insert','update')),
  payload       jsonb not null,
  before        jsonb,
  reason        text not null,
  label         text,                                  -- ringkasan mudah dibaca, mis. "INS-KWC-GNSS-01"
  region_id     smallint references regions(id),
  status        text not null default 'pending' check (status in ('pending','approved','rejected')),
  requested_by  uuid not null references profiles(id) default auth.uid(),
  requested_at  timestamptz not null default now(),
  decided_by    uuid references profiles(id),
  decided_at    timestamptz,
  decision_note text,
  applied_key   text
);
create index if not exists cr_status_idx on change_requests (status, requested_at);

create or replace function cr_key_col(t text) returns text language sql immutable as $$
  select case t when 'survey_code_dictionary' then 'code' else 'id' end
$$;

-- kolom yang boleh diubah lewat pengajuan
create or replace function cr_columns(t text) returns text[]
language sql stable as $$
  select coalesce(array_agg(column_name::text), '{}') from information_schema.columns
   where table_schema = 'public' and table_name = t and is_generated = 'NEVER'
     and column_name not in ('id','created_at','updated_at','created_by','profile_id')
$$;

create or replace function request_change(p_table text, p_key text, p_action text, p_payload jsonb, p_reason text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_before jsonb; v_payload jsonb := '{}'; k text; v_region smallint; v_id uuid; v_label text; v_dup boolean; v_norm jsonb;
begin
  if my_role() not in ('data_processor','team_leader','admin') then raise exception 'Tidak berwenang mengajukan perubahan data.'; end if;
  if p_table not in ('equipment','equipment_calibrations','software_licenses','personnel','survey_code_dictionary') then
    raise exception 'Tabel % tidak dikelola lewat pengajuan.', p_table;
  end if;
  if p_action not in ('insert','update') then raise exception 'Aksi harus insert / update.'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Alasan perubahan wajib diisi.'; end if;
  if p_action = 'update' then
    execute format('select to_jsonb(t) from %I t where t.%I::text = $1', p_table, cr_key_col(p_table)) into v_before using p_key;
    if v_before is null then raise exception 'Data yang akan diubah tidak ditemukan.'; end if;
  end if;
  -- nilai dari formulir (teks) dinormalkan ke tipe kolom agar "12" = 12 dan tanggal seragam
  -- kolom yang tidak boleh diubah (id, created_at, …) dibuang sebelum dinormalkan
  select coalesce(jsonb_object_agg(e.key, e.value), '{}') into v_norm from jsonb_each(p_payload) e
   where e.key = any(cr_columns(p_table)) or (p_table = 'survey_code_dictionary' and e.key = 'code' and p_action = 'insert');
  p_payload := v_norm;
  execute format('select to_jsonb(jsonb_populate_record(null::%I, $1))', p_table) into v_norm using p_payload;
  for k in select jsonb_object_keys(p_payload) loop
    if k = any(cr_columns(p_table)) or (p_table = 'survey_code_dictionary' and k = 'code' and p_action = 'insert') then
      if v_before is null or (v_before -> k) is distinct from (v_norm -> k) then
        v_payload := v_payload || jsonb_build_object(k, v_norm -> k);
      end if;
    end if;
  end loop;
  if v_payload = '{}'::jsonb then raise exception 'Tidak ada perubahan.'; end if;
  if p_action = 'insert' and v_payload ? 'code' then
    execute format('select exists (select 1 from %I where code = $1)', p_table) into v_dup using v_payload ->> 'code';
    v_dup := v_dup or exists (select 1 from change_requests where target_table = p_table and action = 'insert'
                                and status = 'pending' and payload ->> 'code' = v_payload ->> 'code');
    if v_dup then raise exception 'Kode % sudah ada — ajukan sebagai perubahan data yang ada.', v_payload ->> 'code'; end if;
  end if;
  v_region := coalesce((v_payload ->> 'region_id')::smallint, (v_before ->> 'region_id')::smallint,
                       (select region_id from equipment where id::text = coalesce(v_payload ->> 'equipment_id', v_before ->> 'equipment_id')));
  if has_role('data_processor') and v_region is not null and v_region <> my_region() then
    raise exception 'Data Processing hanya mengajukan perubahan untuk regionalnya.';
  end if;
  v_label := coalesce(v_payload ->> 'code', v_before ->> 'code',
                      (select code from equipment where id::text = coalesce(v_payload ->> 'equipment_id', v_before ->> 'equipment_id')), p_key);
  insert into change_requests (target_table, target_key, action, payload, before, reason, label, region_id)
  values (p_table, case when p_action = 'update' then p_key end, p_action, v_payload, v_before, trim(p_reason), v_label, v_region)
  returning id into v_id;
  return v_id;
end $$;

-- diterapkan oleh decide() saat Section Head menyetujui (fungsi internal)
create or replace function apply_change(p_id uuid) returns text
language plpgsql security definer set search_path = public as $$
declare c change_requests%rowtype; cols text[]; v_key text;
begin
  select * into c from change_requests where id = p_id for update;
  if c.status <> 'pending' then raise exception 'Pengajuan sudah diputuskan.'; end if;
  select array_agg(k) into cols from jsonb_object_keys(c.payload) k;
  if c.action = 'insert' then
    execute format('insert into %I (%s) select %s from jsonb_populate_record(null::%I, $1) returning %I::text',
                   c.target_table, (select string_agg(quote_ident(x), ',') from unnest(cols) x),
                   (select string_agg(quote_ident(x), ',') from unnest(cols) x), c.target_table, cr_key_col(c.target_table))
      into v_key using c.payload;
  else
    execute format('update %I t set %s from jsonb_populate_record(null::%I, $1) r where t.%I::text = $2 returning t.%I::text',
                   c.target_table, (select string_agg(format('%I = r.%I', x, x), ', ') from unnest(cols) x),
                   c.target_table, cr_key_col(c.target_table), cr_key_col(c.target_table))
      into v_key using c.payload, c.target_key;
    if v_key is null then raise exception 'Data tujuan sudah tidak ada.'; end if;
  end if;
  update change_requests set applied_key = v_key where id = p_id;
  return v_key;
end $$;

-- ---------------------------------------------------------------------
-- H. APPROVAL — entitas baru & decide() diperluas
-- ---------------------------------------------------------------------
alter table approvals drop constraint if exists approvals_entity_type_check;
alter table approvals add constraint approvals_entity_type_check check (entity_type in
  ('field_report','survey_file','qaqc_run','deliverable','assignment',
   'job_proposal','processing_report','dp_daily_report','change_request'));

-- Matriks wewenang persetujuan (v0.4.0)
--   field_report, assignment, job_proposal, processing_report, dp_daily_report, change_request : Section Head (team_leader), admin
--   survey_file : processed→validated Section Head ; validated→approved Head Geodetic
--   deliverable : Head Geodetic (Section Head boleh "returned")
create or replace function decide(p_entity text, p_id uuid, p_decision text, p_note text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_role app_role := my_role();
  v_id uuid;
  v_stage data_stage;
  v_sh boolean := v_role in ('team_leader','admin');
begin
  if v_role is null then raise exception 'Akun belum aktif.'; end if;
  if p_decision not in ('approved','returned') then raise exception 'Keputusan harus approved / returned'; end if;
  if p_decision = 'returned' and coalesce(trim(p_note),'') = '' then
    raise exception 'Alasan pengembalian wajib diisi.';
  end if;

  if p_entity = 'field_report' then
    if not v_sh then raise exception 'Review laporan harian lapangan: wewenang Section Head.'; end if;
    update field_reports set status = p_decision::review_status, reviewed_by = auth.uid(),
           reviewed_at = now(), review_note = p_note where id = p_id;

  elsif p_entity = 'assignment' then
    if not v_sh then raise exception 'Penyelesaian job: wewenang Section Head.'; end if;
    update assignments set status = case when p_decision = 'approved' then 'approved' else 'returned' end::assignment_status,
           progress_pct = case when p_decision = 'approved' then 100 else progress_pct end
     where id = p_id;

  elsif p_entity = 'job_proposal' then
    if not v_sh then raise exception 'Approval job baru dari surveyor: wewenang Section Head.'; end if;
    update assignments set job_approval = case when p_decision = 'approved' then 'approved' else 'rejected' end,
           status = case when p_decision = 'approved' then status else 'cancelled'::assignment_status end,
           job_decided_by = auth.uid(), job_decided_at = now()
     where id = p_id and job_approval = 'pending';
    if not found then raise exception 'Job usulan tidak ditemukan / sudah diputuskan.'; end if;

  elsif p_entity = 'processing_report' then
    if not v_sh then raise exception 'Review laporan olah data: wewenang Section Head.'; end if;
    update processing_reports set status = p_decision::review_status, reviewed_by = auth.uid(), reviewed_at = now(), review_note = p_note
     where id = p_id and status = 'submitted';
    if not found then raise exception 'Laporan olah tidak ditemukan / sudah diputuskan.'; end if;
    update data_handovers set status = case when p_decision = 'approved' then 'selesai' else 'diterima' end
     where report_id = p_id and status = 'dilaporkan';

  elsif p_entity = 'dp_daily_report' then
    if not v_sh then raise exception 'Review laporan harian Data Processing: wewenang Section Head.'; end if;
    update dp_daily_reports set status = p_decision::review_status, reviewed_by = auth.uid(), reviewed_at = now(), review_note = p_note
     where id = p_id;

  elsif p_entity = 'change_request' then
    if not v_sh then raise exception 'Approval perubahan data: wewenang Section Head.'; end if;
    if exists (select 1 from change_requests where id = p_id and requested_by = auth.uid() and v_role <> 'admin') then
      raise exception 'Pengajuan sendiri tidak dapat disetujui sendiri.';
    end if;
    if p_decision = 'approved' then perform apply_change(p_id); end if;
    update change_requests set status = case when p_decision = 'approved' then 'approved' else 'rejected' end,
           decided_by = auth.uid(), decided_at = now(), decision_note = p_note
     where id = p_id and status = 'pending';
    if not found then raise exception 'Pengajuan tidak ditemukan / sudah diputuskan.'; end if;

  elsif p_entity = 'survey_file' then
    select stage into v_stage from survey_files where id = p_id;
    if v_stage = 'raw' then raise exception 'Berkas RAW tidak dinaikkan tahapnya. Buat berkas processed terlebih dahulu.'; end if;
    if p_decision = 'approved' then
      if exists (select 1 from survey_files where id = p_id and metadata ? 'product') then
        if exists (select 1 from survey_files s
                    where s.id = any(coalesce((select array_agg(x::uuid) from survey_files f,
                                                 jsonb_array_elements_text(f.metadata->'source_file_ids') x where f.id = p_id),
                                              array[(select parent_file_id from survey_files where id = p_id)]))
                      and s.stage not in ('validated','approved')) then
          raise exception 'Produk turunan hanya dapat divalidasi bila semua data sumbernya sudah VALIDATED.';
        end if;
      elsif coalesce((select result from qaqc_runs where file_id = p_id order by run_at desc limit 1), 'none') in ('fail','none') then
        raise exception 'Berkas belum lolos QA/QC (hasil terakhir gagal / belum dijalankan).';
      end if;
      if v_stage = 'processed' and v_sh then
        update survey_files set stage = 'validated' where id = p_id;
        update survey_points set stage = 'validated' where file_id = p_id;
      elsif v_stage = 'validated' and v_role in ('head_geodetic','admin') then
        update survey_files set stage = 'approved' where id = p_id;
        update survey_points set stage = 'approved' where file_id = p_id;
      else
        raise exception 'Tahap % membutuhkan wewenang lain (processed→validated: Section Head; validated→approved: Head Geodetic).', v_stage;
      end if;
    end if;

  elsif p_entity = 'qaqc_run' then
    if not v_sh then raise exception 'Wewenang QA/QC: Section Head.'; end if;

  elsif p_entity = 'deliverable' then
    if p_decision = 'approved' and v_role not in ('head_geodetic','admin') then
      raise exception 'Persetujuan deliverable: Head of Geodetic Engineering.';
    end if;
    if p_decision = 'returned' and v_role not in ('team_leader','head_geodetic','admin') then
      raise exception 'Tidak berwenang.';
    end if;
    update deliverables set status = p_decision,
           approved_by = case when p_decision='approved' then auth.uid() end,
           approved_at = case when p_decision='approved' then now() end,
           stage = case when p_decision='approved' then 'approved'::data_stage else stage end
     where id = p_id;
  else
    raise exception 'Entitas tidak dikenal: %', p_entity;
  end if;

  insert into approvals (entity_type, entity_id, decision, note, decided_role)
  values (p_entity, p_id, p_decision, p_note, v_role) returning id into v_id;
  return v_id;
end $$;

create or replace view v_review_queue with (security_invoker = true) as
select 'field_report' entity_type, fr.id entity_id, p.code project_code, p.region_id,
       pf.full_name || ' — ' || a.title as title, fr.created_at submitted_at, 'team_leader'::app_role as approver
  from field_reports fr join assignments a on a.id = fr.assignment_id join projects p on p.id = a.project_id
  join profiles pf on pf.id = fr.user_id where fr.status = 'submitted'
union all
select 'assignment', a.id, p.code, p.region_id, a.title, a.updated_at, 'team_leader'
  from assignments a join projects p on p.id = a.project_id where a.status = 'submitted'
union all
select 'job_proposal', a.id, p.code, p.region_id, pf.full_name || ' — ' || a.title, a.created_at, 'team_leader'
  from assignments a join projects p on p.id = a.project_id join profiles pf on pf.id = a.assigned_to
 where a.job_approval = 'pending'
union all
select 'processing_report', r.id, p.code, p.region_id, pf.full_name || ' — ' || left(r.summary, 80), r.submitted_at, 'team_leader'
  from processing_reports r join projects p on p.id = r.project_id join profiles pf on pf.id = r.submitted_by
 where r.status = 'submitted'
union all
select 'dp_daily_report', d.id, null, pf.region_id, pf.full_name || ' — laporan harian ' || to_char(d.report_date, 'DD Mon'), d.created_at, 'team_leader'
  from dp_daily_reports d join profiles pf on pf.id = d.user_id where d.status = 'submitted'
union all
select 'change_request', c.id, null, c.region_id,
       pf.full_name || ' — ' || c.action || ' ' || c.target_table || coalesce(' ' || c.label, ''), c.requested_at, 'team_leader'
  from change_requests c join profiles pf on pf.id = c.requested_by where c.status = 'pending'
union all
select 'survey_file', f.id, p.code, p.region_id, f.file_name || ' (' || f.stage || ')', f.uploaded_at,
       case f.stage when 'processed' then 'team_leader'::app_role else 'head_geodetic'::app_role end
  from survey_files f join projects p on p.id = f.project_id where f.stage in ('processed','validated')
union all
select 'deliverable', d.id, p.code, p.region_id, d.kind || ' — ' || d.title, d.submitted_at, 'head_geodetic'
  from deliverables d join projects p on p.id = d.project_id where d.status = 'submitted';

-- ---------------------------------------------------------------------
-- WORK ORDER & ALUR KERJA (tampilan)
-- ---------------------------------------------------------------------
drop view if exists v_work_orders;
create view v_work_orders with (security_invoker = true) as
select w.*, rg.code region_code, p.code project_code,
       count(a.id) filter (where a.status <> 'cancelled')                         jobs,
       count(a.id) filter (where a.status in ('planned','in_progress','returned','submitted')) jobs_open,
       count(a.id) filter (where a.status = 'approved')                           jobs_done,
       round(avg(a.progress_pct) filter (where a.status <> 'cancelled'), 0)       progress_pct,
       max(a.due_date) filter (where a.status <> 'cancelled')                     last_job_due,
       string_agg(distinct pf.full_name, ', ') filter (where a.status <> 'cancelled') pic_names,
       (w.status = 'diproses' and count(a.id) filter (where a.status = 'approved') > 0
        and count(a.id) filter (where a.status in ('planned','in_progress','returned','submitted')) = 0) siap_ditutup
from work_orders w
left join regions rg on rg.id = w.region_id
left join projects p on p.id = w.project_id
left join assignments a on a.work_order_id = w.id
left join profiles pf on pf.id = a.assigned_to
group by w.id, rg.code, p.code;

create or replace view v_handovers with (security_invoker = true) as
select h.*, p.code project_code, p.region_id, a.title assignment_title,
       pf.full_name from_name, pt.full_name to_name,
       (select count(*) from survey_files f where f.handover_id = h.id) files,
       (select coalesce(json_agg(json_build_object('id', f.id, 'file_name', f.file_name, 'format', f.format, 'stage', f.stage,
                                                    'bucket', f.bucket, 'storage_path', f.storage_path) order by f.file_name), '[]'::json)
          from survey_files f where f.handover_id = h.id) file_list,
       round(extract(epoch from (coalesce(h.received_at, now()) - h.sent_at)) / 3600, 1) wait_hours
from data_handovers h
join projects p on p.id = h.project_id
join assignments a on a.id = h.assignment_id
join profiles pf on pf.id = h.from_user
left join profiles pt on pt.id = h.to_user;

-- Saluran alur kerja per regional (Command Center)
drop view if exists v_workflow_pipeline;
create view v_workflow_pipeline with (security_invoker = true) as
select rg.id region_id, rg.code region_code,
  (select count(*) from work_orders w where w.region_id = rg.id and w.status = 'baru')                                    wo_baru,
  (select count(*) from work_orders w where w.region_id = rg.id and w.status = 'diproses')                                wo_diproses,
  (select count(*) from assignments a join projects p on p.id = a.project_id where p.region_id = rg.id and a.job_approval = 'pending') job_usulan,
  (select count(*) from assignments a join projects p on p.id = a.project_id where p.region_id = rg.id
      and a.status in ('planned','in_progress','returned') and a.job_approval <> 'rejected' and a.category = 'lapangan')  job_aktif,
  (select count(*) from assignments a join projects p on p.id = a.project_id where p.region_id = rg.id
      and a.status in ('planned','in_progress','returned') and a.job_approval <> 'rejected' and a.category = 'studio')    job_studio_aktif,
  (select count(*) from assignments a join projects p on p.id = a.project_id where p.region_id = rg.id
      and a.status in ('planned','in_progress','returned') and a.accepted_at is null and a.origin = 'section_head')       job_belum_diterima,
  (select count(*) from field_reports fr join assignments a on a.id = fr.assignment_id join projects p on p.id = a.project_id
      where p.region_id = rg.id and fr.status = 'submitted')                                                               lapangan_review,
  (select count(*) from data_handovers h join projects p on p.id = h.project_id where p.region_id = rg.id and h.status = 'dikirim')  st_menunggu,
  (select count(*) from data_handovers h join projects p on p.id = h.project_id where p.region_id = rg.id and h.status = 'diterima') st_diolah,
  (select count(*) from processing_reports r join projects p on p.id = r.project_id where p.region_id = rg.id and r.status = 'submitted') olah_review,
  (select count(*) from survey_files f join projects p on p.id = f.project_id where p.region_id = rg.id and f.stage = 'processed') validasi_menunggu,
  (select count(*) from dp_daily_reports d join profiles pf on pf.id = d.user_id where pf.region_id = rg.id and d.status = 'submitted') harian_dp_review,
  (select count(*) from change_requests c where c.region_id = rg.id and c.status = 'pending')                               perubahan_menunggu
from regions rg;

-- ---------------------------------------------------------------------
-- I. KPI — per kegiatan (job) & per personel per bulan. Target dapat diubah Section Head.
-- ---------------------------------------------------------------------
create table if not exists kpi_targets (
  key     text primary key,
  label   text not null,
  target  numeric not null,
  unit    text not null,
  applies text not null check (applies in ('lapangan','data_processing','section_head'))
);
insert into kpi_targets (key, label, target, unit, applies) values
  ('lap_kepatuhan',      'Laporan harian di setiap hari kerja lapangan', 100, '%',   'lapangan'),
  ('lap_ok_pertama',     'Laporan harian disetujui tanpa revisi',         90, '%',   'lapangan'),
  ('lap_serah_terima',   'Data & dokumentasi diserahkan ≤ H+1',          100, '%',   'lapangan'),
  ('lap_job_tepat',      'Job selesai sebelum tenggat',                   90, '%',   'lapangan'),
  ('lap_terima_wo_jam',  'Work Order diterima PIC',                        4, 'jam', 'lapangan'),
  ('dp_kepatuhan',       'Laporan harian Data Processing (hari kerja)',  100, '%',   'data_processing'),
  ('dp_respon_jam',      'Data lapangan diterima Data Processing',         4, 'jam', 'data_processing'),
  ('dp_olah_hari',       'Data diolah & dilaporkan ke Section Head',       2, 'hari','data_processing'),
  ('dp_ok_pertama',      'Laporan olah disetujui tanpa revisi',           90, '%',   'data_processing'),
  ('dp_qaqc_lulus',      'Hasil olah lulus QA/QC',                        90, '%',   'data_processing'),
  ('dp_job_tepat',       'Job studio selesai sebelum tenggat',            90, '%',   'data_processing'),
  ('dp_terima_wo_jam',   'Work Order studio diterima',                     4, 'jam', 'data_processing'),
  ('sh_respon_jam',      'Waktu respon approval Section Head',            24, 'jam', 'section_head')
on conflict (key) do nothing;

create or replace function kpi_t(k text) returns numeric language sql stable as $$ select target from kpi_targets where key = k $$;
-- nilai capaian 0–100: makin besar makin baik (pct) / makin kecil makin baik (lag)
create or replace function kpi_pct(actual numeric, target numeric) returns numeric language sql immutable as $$
  select case when actual is null then null else least(100, round(100 * actual / nullif(target, 0), 1)) end $$;
create or replace function kpi_lag(actual numeric, target numeric) returns numeric language sql immutable as $$
  select case when actual is null then null when actual <= target then 100 else round(100 * target / actual, 1) end $$;

-- KPI per kegiatan (job)
drop view if exists v_kpi_activity cascade;
create view v_kpi_activity with (security_invoker = true) as
select a.id assignment_id, a.title, a.job_type, a.category, a.origin, a.job_approval, a.status, a.work_date, a.due_date,
       a.target_points, a.progress_pct, p.code project_code, p.region_id, w.code wo_code, w.source wo_source,
       w.requesting_division, pf.full_name pic_name, a.assigned_to, a.team_member_ids,
       round(extract(epoch from (a.accepted_at - a.created_at)) / 3600, 1)                      terima_wo_jam,
       r.reports, r.report_days, r.points_reported, r.reports_returned, r.reports_approved, r.last_report_date,
       case when a.target_points > 0 then round(100.0 * r.points_reported / a.target_points, 1) end realisasi_titik_pct,
       h.handovers, h.first_handover_at, h.avg_receive_hours,
       pr.reports_olah, pr.points_processed, pr.last_olah_at, pr.olah_approved_at, pr.qaqc_result,
       dd.dp_report_days,
       case when a.status in ('submitted','approved') then coalesce(a.submitted_at::date, r.last_report_date, a.due_date) <= a.due_date
            when a.status in ('planned','in_progress','returned') and a.due_date < region_today(p.region_id) then false end tepat_waktu,
       case when a.status in ('planned','in_progress','returned') and a.due_date < region_today(p.region_id) then 'Terlambat'
            when a.status = 'submitted' then 'Diajukan selesai'
            when a.status = 'approved' then 'Selesai'
            when pr.olah_approved_at is not null then 'Hasil olah disetujui'
            when pr.reports_olah > 0 then 'Laporan olah di Section Head'
            when h.handovers > 0 then 'Di Data Processing'
            when a.category = 'studio' and dd.dp_report_days > 0 then 'Dikerjakan di studio'
            when r.reports > 0 then 'Pekerjaan lapangan'
            when a.accepted_at is not null then 'Diterima PIC'
            else 'Belum diterima' end tahap
from assignments a
join projects p on p.id = a.project_id
left join work_orders w on w.id = a.work_order_id
left join profiles pf on pf.id = a.assigned_to
left join lateral (select count(*) reports, count(distinct fr.report_date) report_days, coalesce(sum(fr.points_collected),0) points_reported,
                          count(*) filter (where fr.status = 'returned') reports_returned,
                          count(*) filter (where fr.status = 'approved') reports_approved, max(fr.report_date) last_report_date
                     from field_reports fr where fr.assignment_id = a.id) r on true
left join lateral (select count(*) handovers, min(dh.sent_at) first_handover_at,
                          round(avg(extract(epoch from (dh.received_at - dh.sent_at)) / 3600)::numeric, 1) avg_receive_hours
                     from data_handovers dh where dh.assignment_id = a.id) h on true
left join lateral (select count(*) reports_olah, coalesce(sum(x.points_processed),0) points_processed, max(x.submitted_at) last_olah_at,
                          max(x.reviewed_at) filter (where x.status = 'approved') olah_approved_at,
                          (array_agg(x.qaqc_result order by x.submitted_at desc))[1] qaqc_result
                     from processing_reports x where x.assignment_id = a.id) pr on true
left join lateral (select count(distinct d.report_date) dp_report_days from dp_daily_reports d where a.id = any(d.assignment_ids)) dd on true
where a.status <> 'cancelled'
  -- KPI hanya untuk penilai (Section Head, Head, Executive, admin)
  and my_role() in ('team_leader','head_geodetic','executive','admin');

-- KPI per personel per bulan
drop view if exists v_kpi_person_month cascade;
create view v_kpi_person_month with (security_invoker = true) as
with m as (
  select distinct date_trunc('month', d)::date bulan from (
    select report_date d from field_reports union select report_date from dp_daily_reports
    union select (at at time zone 'Asia/Jakarta')::date from field_checkins union select wib_today()) x
), u as (
  select pf.id user_id, pf.full_name, pf.role, pf.region_id, m.bulan, (pf.created_at at time zone 'Asia/Jakarta')::date sejak,
         least((m.bulan + interval '1 month' - interval '1 day')::date, region_today(pf.region_id)) akhir
    from profiles pf cross join m
   where pf.active and pf.role in ('surveyor','asisten_surveyor','data_processor') and kpi_visible(pf.id)
), lap as (
  select u.user_id, u.bulan,
    (select count(distinct (c.at at time zone 'Asia/Jakarta')::date) from field_checkins c
      where c.user_id = u.user_id and c.kind = 'check_in' and (c.at at time zone 'Asia/Jakarta')::date between u.bulan and u.akhir) hari_hadir,
    (select count(distinct fr.report_date) from field_reports fr where fr.user_id = u.user_id and fr.report_date between u.bulan and u.akhir) hari_lapor,
    (select count(*) filter (where fr.status = 'approved') from field_reports fr where fr.user_id = u.user_id and fr.report_date between u.bulan and u.akhir) lap_ok,
    (select count(*) filter (where fr.status in ('approved','returned')) from field_reports fr where fr.user_id = u.user_id and fr.report_date between u.bulan and u.akhir) lap_reviewed,
    (select coalesce(sum(fr.points_collected),0) from field_reports fr where fr.user_id = u.user_id and fr.report_date between u.bulan and u.akhir) titik,
    (select count(*) from field_reports fr where fr.user_id = u.user_id and fr.points_collected > 0 and fr.report_date between u.bulan and u.akhir
        and fr.report_date < u.akhir) hari_data,
    (select count(*) from field_reports fr where fr.user_id = u.user_id and fr.points_collected > 0 and fr.report_date between u.bulan and u.akhir
        and fr.report_date < u.akhir
        and exists (select 1 from data_handovers h join assignments a on a.id = h.assignment_id
                     where h.assignment_id = fr.assignment_id
                       and (h.from_user = u.user_id or a.assigned_to = u.user_id or u.user_id = any(a.team_member_ids))
                       and (h.sent_at at time zone 'Asia/Jakarta')::date between fr.report_date and fr.report_date + 1)) hari_data_tepat,
    (select count(*) from assignments a where a.assigned_to = u.user_id and a.due_date between u.bulan and u.akhir and a.status <> 'cancelled'
        and (a.due_date < u.akhir or a.status in ('submitted','approved'))) job_jatuh_tempo,
    (select count(*) from assignments a where a.assigned_to = u.user_id and a.due_date between u.bulan and u.akhir and a.status in ('submitted','approved')
        and coalesce(a.submitted_at::date, (select max(fr.report_date) from field_reports fr where fr.assignment_id = a.id), a.due_date) <= a.due_date) job_tepat,
    (select round(avg(extract(epoch from (a.accepted_at - a.created_at)) / 3600)::numeric, 1) from assignments a
      where a.assigned_to = u.user_id and a.origin = 'section_head' and a.accepted_at is not null
        and (a.accepted_at at time zone 'Asia/Jakarta')::date between u.bulan and u.akhir) terima_wo_jam
  from u where u.role in ('surveyor','asisten_surveyor')
), dp as (
  select u.user_id, u.bulan,
    -- hari kerja Senin–Jumat sejak awal bulan (atau sejak akun dibuat) s.d. kemarin; hari ini dihitung bila sudah melapor
    (select count(*) from generate_series(greatest(u.bulan, u.sejak), u.akhir, interval '1 day') g
      where extract(isodow from g) < 6 and not on_leave(u.user_id, g::date)
        and (g::date < region_today(u.region_id) or exists (select 1 from dp_daily_reports d where d.user_id = u.user_id and d.report_date = g::date))) hari_kerja,
    (select count(distinct d.report_date) from dp_daily_reports d where d.user_id = u.user_id and d.report_date between u.bulan and u.akhir) hari_lapor,
    (select coalesce(sum(d.points_processed),0) from dp_daily_reports d where d.user_id = u.user_id and d.report_date between u.bulan and u.akhir) titik_olah,
    (select round(avg(extract(epoch from (h.received_at - h.sent_at)) / 3600)::numeric, 1) from data_handovers h
      where h.received_by = u.user_id and (h.received_at at time zone 'Asia/Jakarta')::date between u.bulan and u.akhir) respon_jam,
    (select round(avg(extract(epoch from (r.submitted_at - h.received_at)) / 86400)::numeric, 2)
       from processing_reports r join data_handovers h on h.id = any(r.handover_ids)
      where r.submitted_by = u.user_id and (r.submitted_at at time zone 'Asia/Jakarta')::date between u.bulan and u.akhir) olah_hari,
    (select count(*) filter (where r.status = 'approved') from processing_reports r
      where r.submitted_by = u.user_id and (r.submitted_at at time zone 'Asia/Jakarta')::date between u.bulan and u.akhir) olah_ok,
    (select count(*) filter (where r.status in ('approved','returned')) from processing_reports r
      where r.submitted_by = u.user_id and (r.submitted_at at time zone 'Asia/Jakarta')::date between u.bulan and u.akhir) olah_reviewed,
    (select count(*) filter (where r.qaqc_result in ('pass','conditional')) from processing_reports r
      where r.submitted_by = u.user_id and (r.submitted_at at time zone 'Asia/Jakarta')::date between u.bulan and u.akhir) qa_lulus,
    (select count(r.qaqc_result) from processing_reports r
      where r.submitted_by = u.user_id and (r.submitted_at at time zone 'Asia/Jakarta')::date between u.bulan and u.akhir) qa_n,
    (select count(*) from assignments a where a.assigned_to = u.user_id and a.category = 'studio' and a.due_date between u.bulan and u.akhir
        and a.status <> 'cancelled' and (a.due_date < u.akhir or a.status in ('submitted','approved'))) job_jatuh_tempo,
    (select count(*) from assignments a where a.assigned_to = u.user_id and a.category = 'studio' and a.due_date between u.bulan and u.akhir
        and a.status in ('submitted','approved') and coalesce(a.submitted_at::date, a.due_date) <= a.due_date) job_tepat,
    (select round(avg(extract(epoch from (a.accepted_at - a.created_at)) / 3600)::numeric, 1) from assignments a
      where a.assigned_to = u.user_id and a.category = 'studio' and a.origin = 'section_head' and a.accepted_at is not null
        and (a.accepted_at at time zone 'Asia/Jakarta')::date between u.bulan and u.akhir) terima_wo_jam
  from u where u.role = 'data_processor'
)
select u.user_id, u.full_name, u.role, u.region_id, u.bulan,
  -- lapangan
  l.hari_hadir, l.hari_lapor lap_hari_lapor, l.titik,
  case when l.user_id is null then null when greatest(l.hari_hadir, l.hari_lapor) = 0 then null
       else round(100.0 * l.hari_lapor / greatest(l.hari_hadir, l.hari_lapor), 1) end lap_kepatuhan_pct,
  case when l.lap_reviewed > 0 then round(100.0 * l.lap_ok / l.lap_reviewed, 1) end lap_ok_pertama_pct,
  case when l.hari_data > 0 then round(100.0 * l.hari_data_tepat / l.hari_data, 1) end lap_serah_terima_pct,
  case when l.job_jatuh_tempo > 0 then round(100.0 * l.job_tepat / l.job_jatuh_tempo, 1) end lap_job_tepat_pct,
  l.terima_wo_jam,
  -- data processing
  d.hari_kerja, d.hari_lapor dp_hari_lapor, d.titik_olah,
  case when d.hari_kerja > 0 then least(100, round(100.0 * d.hari_lapor / d.hari_kerja, 1)) end dp_kepatuhan_pct,
  d.respon_jam dp_respon_jam, d.olah_hari dp_olah_hari,
  case when d.olah_reviewed > 0 then round(100.0 * d.olah_ok / d.olah_reviewed, 1) end dp_ok_pertama_pct,
  case when d.qa_n > 0 then round(100.0 * d.qa_lulus / d.qa_n, 1) end dp_qaqc_lulus_pct,
  case when d.job_jatuh_tempo > 0 then round(100.0 * d.job_tepat / d.job_jatuh_tempo, 1) end dp_job_tepat_pct, d.terima_wo_jam dp_terima_wo_jam,
  -- skor gabungan = rata-rata capaian komponen yang ada datanya (0–100)
  (select round(avg(v), 1) from unnest(case when u.role = 'data_processor' then array[
      kpi_pct(case when d.hari_kerja > 0 then least(100, 100.0 * d.hari_lapor / d.hari_kerja) end, kpi_t('dp_kepatuhan')),
      kpi_lag(d.respon_jam, kpi_t('dp_respon_jam')),
      kpi_lag(d.olah_hari, kpi_t('dp_olah_hari')),
      kpi_pct(case when d.olah_reviewed > 0 then 100.0 * d.olah_ok / d.olah_reviewed end, kpi_t('dp_ok_pertama')),
      kpi_pct(case when d.qa_n > 0 then 100.0 * d.qa_lulus / d.qa_n end, kpi_t('dp_qaqc_lulus')),
      kpi_pct(case when d.job_jatuh_tempo > 0 then 100.0 * d.job_tepat / d.job_jatuh_tempo end, kpi_t('dp_job_tepat')),
      kpi_lag(d.terima_wo_jam, kpi_t('dp_terima_wo_jam'))]
    else array[
      kpi_pct(case when greatest(l.hari_hadir, l.hari_lapor) > 0 then 100.0 * l.hari_lapor / greatest(l.hari_hadir, l.hari_lapor) end, kpi_t('lap_kepatuhan')),
      kpi_pct(case when l.lap_reviewed > 0 then 100.0 * l.lap_ok / l.lap_reviewed end, kpi_t('lap_ok_pertama')),
      kpi_pct(case when l.hari_data > 0 then 100.0 * l.hari_data_tepat / l.hari_data end, kpi_t('lap_serah_terima')),
      kpi_pct(case when l.job_jatuh_tempo > 0 then 100.0 * l.job_tepat / l.job_jatuh_tempo end, kpi_t('lap_job_tepat')),
      kpi_lag(l.terima_wo_jam, kpi_t('lap_terima_wo_jam'))] end) v) skor
from u
left join lap l on l.user_id = u.user_id and l.bulan = u.bulan
left join dp  d on d.user_id = u.user_id and d.bulan = u.bulan;

-- Waktu respon approval (KPI Section Head)
create or replace view v_approval_latency with (security_invoker = true) as
select 'field_report' entity_type, fr.created_at submitted_at, fr.reviewed_at decided_at, fr.reviewed_by decided_by,
       (select region_id from projects p join assignments a on a.project_id = p.id where a.id = fr.assignment_id) region_id
  from field_reports fr where fr.reviewed_at is not null
union all
select 'job_proposal', a.created_at, a.job_decided_at, a.job_decided_by, (select region_id from projects where id = a.project_id)
  from assignments a where a.job_decided_at is not null and a.origin = 'surveyor'
union all
select 'processing_report', r.submitted_at, r.reviewed_at, r.reviewed_by, (select region_id from projects where id = r.project_id)
  from processing_reports r where r.reviewed_at is not null
union all
select 'dp_daily_report', d.created_at, d.reviewed_at, d.reviewed_by, (select region_id from profiles where id = d.user_id)
  from dp_daily_reports d where d.reviewed_at is not null
union all
select 'change_request', c.requested_at, c.decided_at, c.decided_by, c.region_id from change_requests c where c.decided_at is not null;
-- (v_approval_latency dibaca hanya lewat v_kpi_section_head yang tergerbang di bawah)

create or replace view v_kpi_section_head with (security_invoker = true) as
select date_trunc('month', decided_at at time zone 'Asia/Jakarta')::date bulan, entity_type,
       count(*) keputusan, round(avg(extract(epoch from (decided_at - submitted_at)) / 3600)::numeric, 1) rata_jam,
       round(100.0 * count(*) filter (where decided_at - submitted_at <= make_interval(hours => kpi_t('sh_respon_jam')::int)) / count(*), 1) tepat_pct
  from v_approval_latency where my_role() in ('team_leader','head_geodetic','executive','admin') group by 1, 2;

-- ---------------------------------------------------------------------
-- J. ALERT A13–A18 (dipindai bersama generate_alerts setiap 15 menit)
-- ---------------------------------------------------------------------
insert into alert_rules (code, name, severity, escalate_after_hours, escalation_path, params) values
  ('A13_JOB_PROPOSAL_PENDING', 'Job usulan surveyor belum diputuskan Section Head', 'warning', 24, '{team_leader,head_geodetic}', '{"hours":24}'),
  ('A14_HANDOVER_WAITING',     'Data lapangan belum diterima Data Processing',      'warning',  8, '{team_leader,head_geodetic}', '{"hours":4}'),
  ('A15_PROCESSING_OVERDUE',   'Data diterima belum dilaporkan hasil olahnya',      'warning', 24, '{team_leader,head_geodetic}', '{"days":2}'),
  ('A16_DP_DAILY_MISSING',     'Data Processing tidak membuat laporan harian',      'info',    24, '{team_leader}',               '{}'),
  ('A17_CHANGE_PENDING',       'Pengajuan perubahan data menunggu approval',        'info',    24, '{team_leader,head_geodetic}', '{"hours":24}'),
  ('A18_WO_NO_JOB',            'Work Order belum dibuatkan job',                    'warning', 24, '{team_leader,head_geodetic}', '{"days":1}'),
  ('A19_JOB_NOT_ACCEPTED',     'Job dari Section Head belum diterima PIC',          'info',    12, '{team_leader}',               '{"hours":8}')
on conflict (code) do nothing;

create or replace function generate_alerts_ext_v040() returns void
language plpgsql security definer set search_path = public as $$
declare r record; sh uuid;
begin
  select id into sh from profiles where active and role = 'team_leader' order by created_at limit 1;

  for r in select a.id, a.title, a.created_at, a.project_id, p.region_id, p.code, pf.full_name from assignments a
             join projects p on p.id = a.project_id join profiles pf on pf.id = a.assigned_to
            where a.job_approval = 'pending'
              and a.created_at < now() - make_interval(hours => coalesce((select (params->>'hours')::int from alert_rules where code='A13_JOB_PROPOSAL_PENDING'),24)) loop
    perform upsert_alert('A13_JOB_PROPOSAL_PENDING', 'A13:' || r.id, 'assignment', r.id, r.project_id, r.region_id, sh,
      format('[%s] Job usulan %s belum diputuskan', r.code, r.full_name), r.title,
      'Section Head: setujui atau tolak di Review & Approval agar KPI kegiatan tercatat.');
  end loop;

  for r in select h.id, h.sent_at, h.project_id, p.region_id, p.code, h.to_user, pf.full_name from data_handovers h
             join projects p on p.id = h.project_id join profiles pf on pf.id = h.from_user
            where h.status = 'dikirim'
              and h.sent_at < now() - make_interval(hours => coalesce((select (params->>'hours')::int from alert_rules where code='A14_HANDOVER_WAITING'),4)) loop
    perform upsert_alert('A14_HANDOVER_WAITING', 'A14:' || r.id, 'data_handover', r.id, r.project_id, r.region_id, coalesce(r.to_user, sh),
      format('[%s] Data dari %s belum diterima Data Processing', r.code, r.full_name),
      'Dikirim ' || to_char(r.sent_at at time zone 'Asia/Jakarta', 'DD Mon HH24:MI'),
      'Data Processing: periksa kelengkapan lalu tekan Terima atau Kembalikan.');
  end loop;

  for r in select h.id, h.received_at, h.project_id, p.region_id, p.code, h.received_by from data_handovers h
             join projects p on p.id = h.project_id
            where h.status = 'diterima'
              and h.received_at < now() - make_interval(days => coalesce((select (params->>'days')::int from alert_rules where code='A15_PROCESSING_OVERDUE'),2)) loop
    perform upsert_alert('A15_PROCESSING_OVERDUE', 'A15:' || r.id, 'data_handover', r.id, r.project_id, r.region_id, coalesce(r.received_by, sh),
      format('[%s] Data diterima sejak %s belum dilaporkan', r.code, to_char(r.received_at at time zone 'Asia/Jakarta', 'DD Mon')),
      null, 'Selesaikan pengolahan dan kirim Laporan Olah Data ke Section Head, atau catat kendala di laporan harian.');
  end loop;

  -- hari kerja kemarin (Senin–Jumat) tanpa laporan harian Data Processing
  for r in select pf.id, pf.full_name, pf.region_id, region_today(pf.region_id) - 1 kemarin from profiles pf
            where pf.active and pf.role = 'data_processor'
              and extract(isodow from region_today(pf.region_id) - 1) < 6
              and not on_leave(pf.id, region_today(pf.region_id) - 1)
              and (pf.created_at at time zone 'Asia/Jakarta')::date < region_today(pf.region_id) - 1
              and not exists (select 1 from dp_daily_reports d where d.user_id = pf.id and d.report_date = region_today(pf.region_id) - 1) loop
    perform upsert_alert('A16_DP_DAILY_MISSING', 'A16:' || r.id || ':' || r.kemarin, 'profile', r.id, null, r.region_id, r.id,
      format('%s belum membuat laporan harian %s', r.full_name, to_char(r.kemarin, 'DD Mon')), null,
      'Isi laporan harian di Field App / Portal (kepatuhan laporan).');
  end loop;

  for r in select c.id, c.label, c.target_table, c.region_id, pf.full_name from change_requests c join profiles pf on pf.id = c.requested_by
            where c.status = 'pending'
              and c.requested_at < now() - make_interval(hours => coalesce((select (params->>'hours')::int from alert_rules where code='A17_CHANGE_PENDING'),24)) loop
    perform upsert_alert('A17_CHANGE_PENDING', 'A17:' || r.id, 'change_request', r.id, null, r.region_id, sh,
      format('Perubahan %s %s dari %s menunggu approval', r.target_table, coalesce(r.label, ''), r.full_name), null,
      'Section Head: periksa sebelum/sesudah lalu setujui atau tolak.');
  end loop;

  for r in select w.id, w.code, w.title, w.region_id, w.project_id from work_orders w
            where w.status = 'baru'
              and w.created_at < now() - make_interval(days => coalesce((select (params->>'days')::int from alert_rules where code='A18_WO_NO_JOB'),1)) loop
    perform upsert_alert('A18_WO_NO_JOB', 'A18:' || r.id, 'work_order', r.id, r.project_id, r.region_id, sh,
      format('%s belum dibuatkan job', r.code), r.title, 'Buat job dari Work Order dan tetapkan PIC, atau tolak dengan alasan.');
  end loop;

  for r in select a.id, a.title, a.project_id, p.region_id, p.code, a.assigned_to, pf.full_name from assignments a
             join projects p on p.id = a.project_id join profiles pf on pf.id = a.assigned_to
            where a.origin = 'section_head' and a.accepted_at is null and a.status = 'planned'
              and a.created_at < now() - make_interval(hours => coalesce((select (params->>'hours')::int from alert_rules where code='A19_JOB_NOT_ACCEPTED'),8)) loop
    perform upsert_alert('A19_JOB_NOT_ACCEPTED', 'A19:' || r.id, 'assignment', r.id, r.project_id, r.region_id, r.assigned_to,
      format('[%s] %s belum menerima job', r.code, r.full_name), r.title, 'PIC: buka Field App › Tugas › Terima job.');
  end loop;
end $$;

-- ---------------------------------------------------------------------
-- PROYEK RUTIN PER REGIONAL (wadah job tanpa Work Order / usulan surveyor)
-- ---------------------------------------------------------------------
insert into projects (code, name, region_id, objective, survey_type, utm_epsg, crs_horizontal, status, created_by)
select r.code || '-RUTIN', 'Pekerjaan rutin & job tanpa Work Order — ' || r.name, r.id,
       'Wadah job harian yang belum memiliki proyek / Work Order', 'rutin', r.utm_epsg,
       'SRGI2013 / UTM ' || (r.utm_epsg - 32700) || 'S', 'active', null
  from regions r
on conflict (code) do nothing;

-- ---------------------------------------------------------------------
-- K. RLS, AUDIT, REALTIME, HAK EKSEKUSI
-- ---------------------------------------------------------------------
do $$
declare t text; r record;
begin
  foreach t in array array['work_orders','assignment_rotations','data_handovers','processing_reports','dp_daily_reports',
                           'change_requests','kpi_targets','leaves'] loop
    execute format('alter table %I enable row level security', t);
    for r in select policyname from pg_policies where schemaname='public' and tablename=t loop
      execute format('drop policy if exists %I on %I', r.policyname, t);
    end loop;
    execute format('drop trigger if exists trg_audit on %I', t);
    execute format('create trigger trg_audit after insert or update or delete on %I for each row execute function audit_trigger()', t);
  end loop;
end $$;

-- Work Order: semua akun aktif melihat WO regionalnya; Section Head & Head membuat / mengubah
create policy wo_read on work_orders for select to authenticated
  using (can_see_region(region_id) or exists (select 1 from assignments a where a.work_order_id = work_orders.id and can_see_assignment(a.id)));
create policy wo_write on work_orders for all to authenticated
  using (has_role('team_leader','head_geodetic','admin')) with check (has_role('team_leader','head_geodetic','admin'));

create policy rot_read on assignment_rotations for select to authenticated using (can_see_assignment(assignment_id));

create policy ho_read on data_handovers for select to authenticated
  using (from_user = auth.uid() or to_user = auth.uid() or is_all_region()
         or (has_role('data_processor') and project_region(project_id) = my_region())
         or can_see_assignment(assignment_id) and is_field_role());
create policy ho_insert on data_handovers for insert to authenticated
  with check (from_user = auth.uid() and my_role() in ('surveyor','asisten_surveyor','team_leader','admin')
              and can_see_assignment(assignment_id));

create policy pr_read on processing_reports for select to authenticated
  using (submitted_by = auth.uid() or is_all_region()
         or (has_role('data_processor') and project_region(project_id) = my_region())
         or (is_field_role() and assignment_id is not null and can_see_assignment(assignment_id)));
create policy pr_insert on processing_reports for insert to authenticated
  with check (submitted_by = auth.uid() and has_role('data_processor','team_leader','admin') and can_see_project(project_id));

create policy dpd_read on dp_daily_reports for select to authenticated
  using (user_id = auth.uid() or is_all_region() or (has_role('data_processor') and user_region(user_id) = my_region()));
create policy dpd_insert on dp_daily_reports for insert to authenticated
  with check (user_id = auth.uid() and has_role('data_processor'));

create policy cr_read on change_requests for select to authenticated
  using (requested_by = auth.uid() or has_role('team_leader','head_geodetic','admin')
         or (has_role('data_processor') and region_id = my_region()));
-- tidak ada insert/update langsung: request_change() & decide()

create policy kpit_read on kpi_targets for select to authenticated using (my_role() in ('team_leader','head_geodetic','executive','admin'));
-- Cuti: Section Head mencatat; pimpinan melihat; pegawai melihat cutinya sendiri
create policy leaves_read on leaves for select to authenticated using (has_role('team_leader','head_geodetic','admin') or profile_id = auth.uid());
create policy leaves_write on leaves for all to authenticated using (is_section_head()) with check (is_section_head());
create policy kpit_write on kpi_targets for all to authenticated using (is_section_head()) with check (is_section_head());

-- Petugas hasil rotasi lintas regional tetap bisa melihat proyek & berkas jobnya
drop policy if exists projects_read on projects;
create policy projects_read on projects for select to authenticated using (can_see_region(region_id) or on_project_team(id));
drop policy if exists files_read on survey_files;
create policy files_read on survey_files for select to authenticated using (can_see_project(project_id));
drop policy if exists files_insert on survey_files;
create policy files_insert on survey_files for insert to authenticated
  with check (can_see_project(project_id) and my_role() not in ('executive') and (stage = 'raw' or can_process())
              -- satu jalur masuk data lapangan: PIC/asisten mengunggah hanya sebagai bagian serah terima
              and (not is_field_role() or handover_id is not null));
drop policy if exists qpk_read on qfield_packages;
create policy qpk_read on qfield_packages for select to authenticated using (can_see_project(project_id));

-- Data Processing tidak lagi menulis langsung ke data induk — lewat request_change()
drop policy if exists equipment_write on equipment;
create policy equipment_write on equipment for all to authenticated using (is_section_head()) with check (is_section_head());
drop policy if exists calib_write on equipment_calibrations;
create policy calib_write on equipment_calibrations for all to authenticated using (is_section_head()) with check (is_section_head());
drop policy if exists dict_write on survey_code_dictionary;
create policy dict_write on survey_code_dictionary for all to authenticated using (is_section_head()) with check (is_section_head());

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin execute 'alter publication supabase_realtime add table data_handovers'; exception when duplicate_object then null; end;
    begin execute 'alter publication supabase_realtime add table work_orders'; exception when duplicate_object then null; end;
    begin execute 'alter publication supabase_realtime add table change_requests'; exception when duplicate_object then null; end;
  end if;
end $$;

do $$
declare f text;
begin
  foreach f in array array['generate_alerts_ext_v040()','apply_change(uuid)'] loop
    if to_regprocedure(f) is not null then
      execute 'revoke execute on function ' || f || ' from public, anon, authenticated';
    end if;
  end loop;
  foreach f in array array['decide(text,uuid,text,text)','propose_job(uuid,uuid,text,text,text,date,date,uuid[],integer,uuid,text,text)',
    'accept_job(uuid)','rotate_assignment(uuid,uuid,uuid[],text)','handover_receive(uuid)','handover_return(uuid,text)',
    'request_change(text,text,text,jsonb,text)'] loop
    if to_regprocedure(f) is not null then
      execute 'revoke execute on function ' || f || ' from public, anon';
      execute 'grant execute on function ' || f || ' to authenticated';
    end if;
  end loop;
end $$;
