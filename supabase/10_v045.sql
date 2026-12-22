-- =====================================================================
-- LGIP v0.4.5 — REFERENSI KERJA (14 scope of work, status 00–99, peran),
-- ATRIBUT PERSONEL & KALIBRASI. Jalankan setelah 09_v043.sql. Aman dijalankan ulang.
-- =====================================================================

-- ---------------------------------------------------------------------
-- A. Referensi
-- ---------------------------------------------------------------------
create table if not exists ref_sow (
  code text primary key check (code ~ '^[0-9]{2}$'), name text not null, domain text not null, module text, frequency text,
  raci_sh text, raci_dp text, raci_svy text, raci_ast text,       -- A accountable, R responsible, S support, C consulted, I informed
  job_types text[] not null default '{}',                         -- jenis job yang otomatis masuk SOW ini
  active boolean not null default true
);
insert into ref_sow (code, name, domain, module, frequency, raci_sh, raci_dp, raci_svy, raci_ast, job_types) values
  ('01', 'Man Power Plan', 'A. Sumber daya', 'Register personel', 'Bulanan', 'A/R', 'S', 'I', 'I', '{}'),
  ('02', 'Inventarisasi instrumentasi survey', 'A. Sumber daya', 'Register instrumen & kalibrasi', 'Bulanan', 'A', 'R', 'S', 'S', '{}'),
  ('03', 'Mapping tim surveyor & data processing 3 regional', 'A. Sumber daya', 'Register personel', 'Bulanan', 'A/R', 'S', 'I', 'I', '{}'),
  ('04', 'Analisa & review jobdesc, improvement skill teknikal & administrasi', 'A. Sumber daya', 'Matriks kompetensi', 'Triwulan', 'A/R', 'C', 'C', 'C', '{}'),
  ('05', 'Survey & pemetaan terestris (persiapan, akuisisi, reporting)', 'B. Operasi survey', 'Job survey', 'Harian-mingguan', 'A', 'R', 'R', 'S', '{topografi,bm_kontrol,drone,olah_data,laporan}'),
  ('06', 'Survey & pemetaan kadastral (pembebasan lahan, batas landbank)', 'B. Operasi survey', 'Job survey', 'Harian-mingguan', 'A', 'R', 'R', 'S', '{batas}'),
  ('07', 'Tender, kontrak kerja / SPK konsultan survey topografi', 'D. Kontrak & kuantitas', 'Register kontrak', 'Per kejadian', 'A/R', 'S', 'C', 'I', '{}'),
  ('08', 'Analisa spasial data survey & pemetaan landbank', 'C. Analitik & perencanaan', 'Job analisa', 'Mingguan', 'A', 'R', 'C', 'I', '{analisis}'),
  ('09', 'Analisa konseptual makro infrastruktur (screening, site research)', 'C. Analitik & perencanaan', 'Job analisa', 'Mingguan', 'A/R', 'R', 'C', 'I', '{}'),
  ('10', 'Dashboard GIS as-built & draft perencanaan', 'C. Analitik & perencanaan', 'Katalog layer spasial', 'Per rilis', 'A', 'R', 'S', 'I', '{drafting,peta_layout}'),
  ('11', 'Serah terima lahan & validasi konstruksi (bouwplank s/d as-built, infrastruktur)', 'B. Operasi survey', 'Validasi konstruksi', 'Harian-mingguan', 'A', 'S', 'R', 'S', '{stake_out,as_built}'),
  ('12', 'Koordinasi internal lintas divisi', 'E. Koordinasi & kinerja', 'Log permintaan (request)', 'Harian', 'A/R', 'S', 'S', 'I', '{}'),
  ('13', 'Review & reporting KPI tim ke HRBP dan Head of Masterplanning', 'E. Koordinasi & kinerja', 'KPI & laporan', 'Bulanan', 'A/R', 'S', 'I', 'I', '{}'),
  ('14', 'Koordinasi QS: volume Owner Estimate & opname (grading, land clearing, dll.)', 'D. Kontrak & kuantitas', 'Register volume', 'Per kejadian', 'A', 'R', 'R', 'S', '{volume}')
on conflict (code) do nothing;
create table if not exists ref_job_status (code text primary key, name text not null, meaning text, changed_by text, progress numeric check (progress between 0 and 1));
insert into ref_job_status (code, name, meaning, changed_by, progress) values
  ('00', 'Request', 'Permintaan masuk, belum dijadwalkan', 'Admin data / pemohon', 0),
  ('10', 'Terjadwal', 'Baseline jadwal dan PIC disetujui', 'Section Head', 0),
  ('20', 'Persiapan', 'Data awal, izin akses, alat, rencana ukur', 'PIC (SVY)', 0.1),
  ('30', 'Akuisisi', 'Pengukuran lapangan berjalan', 'PIC (SVY)', 0.45),
  ('40', 'Pengolahan', 'Data processing dan drafting', 'DP', 0.7),
  ('50', 'QA/QC', 'Pemeriksaan teknis', 'DP lalu SH', 0.8),
  ('60', 'Approval', 'Menunggu persetujuan atasan/pemohon', 'Section Head', 0.95),
  ('70', 'Selesai', 'Deliverable disetujui dan diserahkan', 'Section Head', 1),
  ('80', 'Closed', 'Dipublikasi ke portal, arsip lengkap', 'Admin data (DP)', 1),
  ('90', 'Hold', 'Tertunda, wajib isi alasan di log isu', 'PIC', null),
  ('99', 'Batal', 'Dibatalkan, wajib isi alasan', 'Section Head', null)
on conflict (code) do nothing;
create table if not exists ref_role (code text primary key, app_role app_role not null, name text not null, responsibility text, portal_input text);
insert into ref_role (code, app_role, name, responsibility, portal_input) values
  ('SH', 'team_leader', 'Section Head - Senior Surveyor', 'Perencanaan, approval, koordinasi lintas divisi, kontrak/SPK, KPI', 'Approval job, kunci periode, master data'),
  ('DP', 'data_processor', 'Database & Data Processing', 'Olah data ukur, QA/QC tahap 1, drafting & as-built, analisa spasial, layer GIS, admin data tim, pemegang alat', 'Registrasi job, deliverable, review QA, layer, register alat & kalibrasi'),
  ('SVY', 'surveyor', 'Surveyor', 'PIC job lapangan: persiapan, pengukuran, stake out, validasi konstruksi, volume opname', 'Status & tahap job, isu, log harian'),
  ('AST', 'asisten_surveyor', 'Asisten Surveyor', 'Pelaksana lapangan bersama surveyor: pemasangan alat, rambu/prisma, patok, foto dokumentasi', 'Log harian')
on conflict (code) do nothing;

-- ---------------------------------------------------------------------
-- B. Personel & kalibrasi
-- ---------------------------------------------------------------------
alter table personnel add column if not exists specialization text;
alter table personnel add column if not exists work_area text;
alter table personnel add column if not exists entity text;                 -- LK, LC, GMTD, OS (outsource)
alter table personnel add column if not exists supervisor_id uuid references personnel(id) on delete set null;
create table if not exists personnel_hr (                                   -- NIK: hanya Section Head / Head / admin
  personnel_id uuid primary key references personnel(id) on delete cascade, employee_no text, updated_at timestamptz not null default now());
alter table equipment_calibrations add column if not exists standard_ref text;
alter table equipment_calibrations add column if not exists data_source text;

create or replace view v_equipment_register with (security_invoker = true) as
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
              and e.status <> 'procurement' then 'riwayat kalibrasi kosong' end,
         case when e.calibration_required and (select k.data_source from equipment_calibrations k where k.equipment_id = e.id order by k.valid_until desc limit 1) ilike '%sintetis%'
              then 'sertifikat kalibrasi belum aktual' end
       ], null) as temuan_data
from equipment e
left join regions rg on rg.id = e.region_id
left join personnel p on p.id = e.holder_personnel_id
where e.status <> 'retired';

-- ---------------------------------------------------------------------
-- C. SOW pada Work Order & job; Hold
-- ---------------------------------------------------------------------
alter table work_orders add column if not exists sow_code text references ref_sow(code);
alter table assignments add column if not exists sow_code text references ref_sow(code);
alter table assignments add column if not exists on_hold boolean not null default false;
alter table assignments add column if not exists hold_reason text;
alter table assignments add column if not exists hold_at timestamptz;
alter table assignments add column if not exists hold_by uuid references profiles(id);
create index if not exists assignments_sow_idx on assignments (sow_code);

create or replace function sow_default() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.sow_code is null and tg_table_name = 'assignments' then
    new.sow_code := (select sow_code from work_orders where id = (to_jsonb(new)->>'work_order_id')::uuid);
  end if;
  if new.sow_code is null and new.job_type is not null then
    new.sow_code := (select code from ref_sow where active and new.job_type = any(job_types) order by code limit 1);
  end if;
  return new;
end $$;
drop trigger if exists trg_sow_default on work_orders;
create trigger trg_sow_default before insert or update of job_type, sow_code on work_orders for each row execute function sow_default();
drop trigger if exists trg_sow_default on assignments;
create trigger trg_sow_default before insert or update of job_type, sow_code, work_order_id on assignments for each row execute function sow_default();
update work_orders set job_type = job_type where sow_code is null and job_type is not null;
update assignments set sow_code = null where sow_code is null and job_type is not null;

create or replace function hold_job(p_assignment uuid, p_hold boolean, p_reason text default null) returns void
language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype;
begin
  select * into a from assignments where id = p_assignment for update;
  if not found then raise exception 'Job tidak ditemukan.'; end if;
  if not (is_section_head() or (my_role() is not null and a.assigned_to = auth.uid())) then raise exception 'Hold / lanjut job: PIC job atau Section Head.'; end if;
  if a.status in ('submitted','approved','cancelled') then raise exception 'Job sudah diajukan selesai, disetujui, atau dibatalkan.'; end if;
  if p_hold and coalesce(trim(p_reason), '') = '' then raise exception 'Alasan Hold wajib diisi.'; end if;
  if p_hold = a.on_hold then return; end if;                               -- kiriman ulang dari HP
  update assignments set on_hold = p_hold, hold_reason = case when p_hold then trim(p_reason) end,
         hold_at = case when p_hold then now() end, hold_by = case when p_hold then auth.uid() end, updated_at = now() where id = p_assignment;
  if p_hold then
    update alerts set status = 'resolved', resolved_at = now(), resolution_note = 'Job ditahan (Hold): ' || trim(p_reason)
     where entity_type = 'assignment' and entity_id = p_assignment and status <> 'resolved' and rule_code in ('A01_ASSIGN_OVERDUE','A02_NO_DAILY_REPORT','A19_JOB_NOT_ACCEPTED');
  end if;
end $$;
create or replace function hold_release() returns trigger language plpgsql set search_path = public as $$
begin
  if new.on_hold and new.status in ('submitted','approved','cancelled') then new.on_hold := false; new.hold_reason := null; new.hold_at := null; new.hold_by := null; end if;
  return new;
end $$;
drop trigger if exists trg_hold_release on assignments;
create trigger trg_hold_release before update of status on assignments for each row execute function hold_release();

-- job yang ditahan tidak memicu alert keterlambatan / laporan harian
create or replace function upsert_alert(p_rule text, p_key text, p_entity_type text, p_entity uuid,
  p_project uuid, p_region smallint, p_resp uuid, p_title text, p_detail text, p_reco text)
returns void language plpgsql security definer set search_path = public as $$
declare v_sev severity;
begin
  select severity into v_sev from alert_rules where code = p_rule and active;
  if v_sev is null then return; end if;
  if p_rule in ('A01_ASSIGN_OVERDUE','A02_NO_DAILY_REPORT','A19_JOB_NOT_ACCEPTED') and exists (select 1 from assignments where id = p_entity and on_hold) then return; end if;
  insert into alerts (rule_code, severity, dedup_key, entity_type, entity_id, project_id, region_id,
                      responsible_id, title, detail, recommendation)
  values (p_rule, v_sev, p_key, p_entity_type, p_entity, p_project, p_region, p_resp, p_title, p_detail, p_reco)
  on conflict (dedup_key) where status <> 'resolved'
  do update set last_seen_at = now(), detail = excluded.detail, title = excluded.title,
                responsible_id = coalesce(excluded.responsible_id, alerts.responsible_id);
end $$;

-- ---------------------------------------------------------------------
-- D. Tahap job sesuai referensi status 00–99 & progres kumulatif
-- ---------------------------------------------------------------------
-- dihitung lewat fungsi agar tahap sama untuk semua peran (RLS laporan berbeda per peran)
create or replace function job_base_stage(p_assignment uuid) returns text language sql stable security definer set search_path = public as $$
  select case
      when a.status = 'approved' then case when w.status = 'selesai' then '80' else '70' end
      when a.status = 'submitted' then '60'
      when exists (select 1 from processing_reports r where r.assignment_id = a.id and r.status in ('submitted','approved')) then '50'
      when exists (select 1 from data_handovers h where h.assignment_id = a.id and h.status in ('diterima','dilaporkan','selesai')) then '40'
      when a.category = 'studio' and exists (select 1 from dp_daily_reports d where a.id = any(d.assignment_ids)) then '40'
      when a.category = 'lapangan' and (a.status in ('in_progress','returned') or exists (select 1 from field_reports f where f.assignment_id = a.id)) then '30'
      when a.job_approval = 'pending' then '00'
      when a.accepted_at is not null then '20'
      else '10' end
  from assignments a left join work_orders w on w.id = a.work_order_id where a.id = p_assignment
$$;
create or replace view v_job_stage with (security_invoker = true) as
select b.id, b.project_id, b.work_order_id, b.sow_code, b.category, b.assigned_to, b.status, b.due_date, b.on_hold, b.hold_reason,
       s.code as stage_code, s.name as stage_name, round(100 * bs.progress, 0) as progress_pct
from (select a.*, job_base_stage(a.id) as base from assignments a) b
join ref_job_status bs on bs.code = b.base
join ref_job_status s on s.code = case when b.status = 'cancelled' or b.job_approval = 'rejected' then '99' when b.on_hold then '90' else b.base end;

create or replace view v_project_health with (security_invoker = true) as
select p.id, p.code, p.name, p.region_id, rg.name region_name, p.status, p.leader_id,
       p.start_date, p.due_date, p.planned_area_ha,
       coalesce((select round(avg(js.progress_pct), 1) from v_job_stage js where js.project_id = p.id and js.stage_code <> '99'), 0) as progress_pct,
       case when p.start_date is not null and p.due_date is not null and p.due_date > p.start_date
            then least(100, greatest(0, round(100.0 * (region_today(p.region_id) - p.start_date) / (p.due_date - p.start_date), 1))) end as elapsed_pct,
       count(a.id) filter (where a.status <> 'cancelled') as assignments_total,
       count(a.id) filter (where a.status = 'approved') as assignments_done,
       count(a.id) filter (where a.status in ('planned','in_progress','returned') and a.due_date < region_today(p.region_id)) as overdue_assignments,
       (select count(*) from alerts al where al.project_id = p.id and al.status <> 'resolved' and al.severity = 'critical') as open_critical_alerts,
       (select count(*) from alerts al where al.project_id = p.id and al.status <> 'resolved') as open_alerts,
       (select round(avg(score),1) from (select distinct on (q.file_id) q.score from qaqc_runs q
                                          where q.project_id = p.id order by q.file_id, q.run_at desc) s) as quality_index,
       (select count(*) from survey_points sp where sp.project_id = p.id and sp.stage = 'raw') as raw_points,
       st_asgeojson(p.boundary, 7)::jsonb as boundary_geojson
from projects p
join regions rg on rg.id = p.region_id
left join assignments a on a.project_id = p.id
group by p.id, rg.name;

drop view if exists v_work_orders;
create view v_work_orders with (security_invoker = true) as
select w.*, rg.code region_code, p.code project_code,
       count(a.id) filter (where a.status <> 'cancelled')                         jobs,
       count(a.id) filter (where a.status in ('planned','in_progress','returned','submitted')) jobs_open,
       count(a.id) filter (where a.status = 'approved')                           jobs_done,
       round(avg(js.progress_pct) filter (where js.stage_code <> '99'), 0)        progress_pct,
       max(a.due_date) filter (where a.status <> 'cancelled')                     last_job_due,
       string_agg(distinct pf.full_name, ', ') filter (where a.status <> 'cancelled') pic_names,
       (w.status = 'diproses' and count(a.id) filter (where a.status = 'approved') > 0
        and count(a.id) filter (where a.status in ('planned','in_progress','returned','submitted')) = 0) siap_ditutup,
       sw.name sow_name
from work_orders w
left join ref_sow sw on sw.code = w.sow_code
left join regions rg on rg.id = w.region_id
left join projects p on p.id = w.project_id
left join assignments a on a.work_order_id = w.id
left join v_job_stage js on js.id = a.id
left join profiles pf on pf.id = a.assigned_to
group by w.id, rg.code, p.code, sw.name;

create or replace view v_sow_summary with (security_invoker = true) as
select s.code, s.name, s.domain, s.module, s.frequency, s.raci_sh, s.raci_dp, s.raci_svy, s.raci_ast,
  (select count(*) from work_orders w where w.sow_code = s.code and w.status in ('baru','diproses')) wo_aktif,
  count(j.id) filter (where j.stage_code < '70') job_aktif,
  count(j.id) filter (where j.stage_code in ('70','80')) job_selesai,
  count(j.id) filter (where j.stage_code = '90') job_hold,
  count(j.id) filter (where j.stage_code < '60' and j.due_date < region_today()) job_terlambat,
  round(avg(j.progress_pct) filter (where j.stage_code < '70' or j.stage_code = '90'), 0) progres_aktif
from ref_sow s left join v_job_stage j on j.sow_code = s.code where s.active group by s.code;

-- ---------------------------------------------------------------------
-- E. Hak akses
-- ---------------------------------------------------------------------
do $$ declare t text; r record; f text; begin
  foreach t in array array['ref_sow','ref_job_status','ref_role','personnel_hr'] loop
    execute format('alter table %I enable row level security', t);
    for r in select policyname from pg_policies where schemaname = 'public' and tablename = t loop execute format('drop policy %I on %I', r.policyname, t); end loop;
    execute format('revoke all on %I from anon', t);
    execute format('grant select, insert, update, delete on %I to authenticated', t);
    execute format('drop trigger if exists trg_audit on %I', t);
    if t <> 'personnel_hr' then
      execute format('create trigger trg_audit after insert or update or delete on %I for each row execute function audit_trigger()', t);
      execute format('create policy %I on %I for select to authenticated using (my_role() is not null)', t || '_read', t);
    end if;
    execute format('create policy %I on %I for all to authenticated using (is_section_head()) with check (is_section_head())', t || '_write', t);
  end loop;
  create policy personnel_hr_read on personnel_hr for select to authenticated using (has_role('team_leader','head_geodetic','admin'));
  foreach t in array array['v_job_stage','v_sow_summary','v_work_orders'] loop
    execute format('revoke all on %I from anon', t); execute format('grant select on %I to authenticated', t);
  end loop;
  foreach f in array array['sow_default()','hold_release()','upsert_alert(text,text,text,uuid,uuid,smallint,uuid,text,text,text)'] loop
    execute 'revoke execute on function ' || f || ' from public, anon, authenticated';
  end loop;
  revoke execute on function hold_job(uuid,boolean,text) from public, anon;
  grant execute on function hold_job(uuid,boolean,text) to authenticated;
  revoke execute on function job_base_stage(uuid) from public, anon;
  grant execute on function job_base_stage(uuid) to authenticated;
  if exists (select 1 from pg_roles where rolname = 'service_role') then grant execute on function job_base_stage(uuid) to service_role; end if;
end $$;
