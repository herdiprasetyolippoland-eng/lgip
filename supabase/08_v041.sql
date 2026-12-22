-- =====================================================================
-- LGIP 08_v041.sql — v0.4.1  (Tahap A review ekosistem + permintaan Section Head)
--   A. Job selesai diajukan PIC (siklus job tertutup) → approval Section Head
--   B. Tim & Instrumen: perubahan peran/regional anggota tercatat; personel ikut akun;
--      pemindahan alat antar tim/pemegang oleh Section Head (berita acara digital)
--   C. "Mulai baru" dari lapangan: alat yang belum terdaftar dicatat di laporan / check-in
--   D. Default tanggal untuk instalasi lama
-- Perubahan lain v0.4.1 langsung di sumbernya (01, 02, 03, 07): tanggal per regional
-- (region_today), KPI tertutup untuk Data Processing (kpi_visible), satu jalur unggah
-- data lapangan, rekomendasi alat dari Register, istilah Section Head.
-- Jalankan SETELAH 01–07. Aman dijalankan ulang.
-- =====================================================================

-- ---------------------------------------------------------------------
-- A. PIC MENGAJUKAN JOB SELESAI
-- ---------------------------------------------------------------------
create or replace function submit_job(p_assignment uuid, p_note text default null) returns void
language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype;
begin
  select * into a from assignments where id = p_assignment for update;
  if not found then raise exception 'Job tidak ditemukan.'; end if;
  if not (a.assigned_to = auth.uid() or (is_section_head())) then
    raise exception 'Hanya PIC job yang mengajukan job selesai.';
  end if;
  if a.status = 'submitted' then return; end if;                       -- kiriman ulang dari HP
  if a.status not in ('planned','in_progress','returned') then raise exception 'Job berstatus % tidak dapat diajukan.', a.status; end if;
  if a.job_approval = 'rejected' then raise exception 'Job usulan ini ditolak Section Head.'; end if;
  if a.category = 'studio' then
    -- job studio: bukti kerja = laporan harian Data Processing yang menyebut job ini
    if not exists (select 1 from dp_daily_reports d where p_assignment = any(d.assignment_ids)) then
      raise exception 'Belum ada laporan harian Data Processing yang menyebut job studio ini.';
    end if;
  else
    if not exists (select 1 from field_reports where assignment_id = p_assignment) then
      raise exception 'Belum ada laporan harian untuk job ini.';
    end if;
    if not exists (select 1 from data_handovers where assignment_id = p_assignment and status <> 'dikembalikan')
       and coalesce(trim(p_note), '') = '' then
      raise exception 'Belum ada serah terima data ke Data Processing. Kirim data dulu, atau tulis alasan job tanpa data.';
    end if;
  end if;
  update assignments set status = 'submitted', submitted_at = now(), submit_note = nullif(trim(p_note), ''), updated_at = now()
   where id = p_assignment;
end $$;

-- ---------------------------------------------------------------------
-- B1. RIWAYAT PERUBAHAN TIM (peran, regional, aktif) + personel mengikuti akun
-- ---------------------------------------------------------------------
create table if not exists team_changes (
  id          bigserial primary key,
  profile_id  uuid not null references profiles(id) on delete cascade,
  old_role    app_role, new_role app_role,
  old_region  smallint references regions(id), new_region smallint references regions(id),
  old_active  boolean, new_active boolean,
  changed_by  uuid references profiles(id) default auth.uid(),
  changed_at  timestamptz not null default now()
);
create index if not exists team_changes_idx on team_changes (profile_id, changed_at desc);

create or replace function track_team_change() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.role is distinct from old.role or new.region_id is distinct from old.region_id or new.active is distinct from old.active then
    insert into team_changes (profile_id, old_role, new_role, old_region, new_region, old_active, new_active, changed_by)
    values (new.id, old.role, new.role, old.region_id, new.region_id, old.active, new.active, auth.uid());
    -- satu sumber: data personel (register) mengikuti akun
    update personnel set region_id = new.region_id, position = new.role::text, active = new.active
     where profile_id = new.id;
  end if;
  return new;
end $$;
drop trigger if exists trg_track_team_change on profiles;
create trigger trg_track_team_change after update on profiles for each row execute function track_team_change();

-- Saat personel baru terhubung ke akun, jabatannya diambil dari peran akun
create or replace function personnel_from_profile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.profile_id is not null then
    select p.region_id, p.role::text into new.region_id, new.position from profiles p where p.id = new.profile_id and p.active;
  end if;
  return new;
end $$;
drop trigger if exists trg_personnel_from_profile on personnel;
create trigger trg_personnel_from_profile before insert or update of profile_id on personnel for each row execute function personnel_from_profile();

-- ---------------------------------------------------------------------
-- B2. PEMINDAHAN INSTRUMEN (antar tim / pemegang) oleh Section Head
-- ---------------------------------------------------------------------
create table if not exists equipment_transfers (
  id            bigserial primary key,
  equipment_id  uuid not null references equipment(id) on delete cascade,
  from_region   smallint references regions(id), to_region smallint references regions(id),
  from_holder   uuid references personnel(id),  to_holder uuid references personnel(id),
  note          text not null,
  moved_by      uuid references profiles(id) default auth.uid(),
  moved_at      timestamptz not null default now()
);
create index if not exists eq_transfers_idx on equipment_transfers (equipment_id, moved_at desc);

create or replace function transfer_equipment(p_ids uuid[], p_region smallint, p_holder uuid, p_note text) returns int
language plpgsql security definer set search_path = public as $$
declare e record; n int := 0;
begin
  if not is_section_head() then raise exception 'Pemindahan instrumen: wewenang Section Head.'; end if;
  if coalesce(trim(p_note), '') = '' then raise exception 'Keterangan pemindahan wajib diisi (mis. no. berita acara).'; end if;
  if p_region is null then raise exception 'Pilih tim tujuan.'; end if;
  for e in select id, region_id, holder_personnel_id from equipment where id = any(p_ids) for update loop
    if e.region_id is distinct from p_region or e.holder_personnel_id is distinct from p_holder then
      update equipment set region_id = p_region, holder_personnel_id = p_holder, updated_at = now() where id = e.id;
      insert into equipment_transfers (equipment_id, from_region, to_region, from_holder, to_holder, note)
      values (e.id, e.region_id, p_region, e.holder_personnel_id, p_holder, trim(p_note));
      n := n + 1;
    end if;
  end loop;
  if n = 0 then raise exception 'Tidak ada alat yang berpindah.'; end if;
  return n;
end $$;

-- ---------------------------------------------------------------------
-- C. ALAT BELUM TERDAFTAR (pilihan "Mulai baru" di Android)
-- ---------------------------------------------------------------------
alter table field_reports  add column if not exists equipment_other text;
alter table field_checkins add column if not exists equipment_other text;

-- ditandai sebagai temuan alat agar terlihat Section Head & Data Processing
create or replace function flag_report_equipment_other() returns trigger language plpgsql as $$
begin
  if coalesce(trim(new.equipment_other), '') <> '' then
    new.equipment_issues := coalesce(new.equipment_issues, '{}') || ('Alat belum terdaftar di Register: ' || trim(new.equipment_other));
  end if;
  return new;
end $$;
drop trigger if exists trg_zflag_report_equipment_other on field_reports;
-- nama berawalan "trg_z" agar berjalan SETELAH trg_flag_report_equipment (urutan abjad)
create trigger trg_zflag_report_equipment_other before insert or update of equipment_other, equipment_ids on field_reports
  for each row execute function flag_report_equipment_other();

-- ---------------------------------------------------------------------
-- D. DEFAULT TANGGAL (instalasi lama)
-- ---------------------------------------------------------------------
alter table assignments   alter column work_date   set default (now() at time zone 'Asia/Jakarta')::date;
alter table field_reports alter column report_date set default (now() at time zone 'Asia/Jakarta')::date;

-- ---------------------------------------------------------------------
-- RLS, AUDIT, HAK EKSEKUSI
-- ---------------------------------------------------------------------
do $$
declare t text; r record;
begin
  foreach t in array array['team_changes','equipment_transfers'] loop
    execute format('alter table %I enable row level security', t);
    for r in select policyname from pg_policies where schemaname='public' and tablename=t loop
      execute format('drop policy if exists %I on %I', r.policyname, t);
    end loop;
  end loop;
end $$;
create policy tc_read on team_changes for select to authenticated using (has_role('team_leader','head_geodetic','admin') or profile_id = auth.uid());
create policy et_read on equipment_transfers for select to authenticated
  using (exists (select 1 from equipment e where e.id = equipment_id));

do $$
declare f text;
begin
  foreach f in array array['submit_job(uuid,text)','transfer_equipment(uuid[],smallint,uuid,text)','region_today(smallint)','kpi_visible(uuid)','on_leave(uuid,date)'] loop
    if to_regprocedure(f) is not null then
      execute 'revoke execute on function ' || f || ' from public, anon';
      execute 'grant execute on function ' || f || ' to authenticated';
    end if;
  end loop;
end $$;
