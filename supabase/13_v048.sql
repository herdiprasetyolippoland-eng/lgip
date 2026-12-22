-- =====================================================================
-- LGIP v0.4.8 — SATU ALUR: SECTION HEAD → SURVEYOR → DATA PROCESSING → DATABASE
-- Klasifikasi job, kode job, lokasi baku, nama berkas baku, syarat kelengkapan, papan giliran,
-- dan lima perbaikan hasil uji coba 22 Des 2026. Jalankan setelah 12_v046.sql. Aman dijalankan ulang.
-- =====================================================================

-- ---------------------------------------------------------------------
-- A. Klasifikasi job
-- ---------------------------------------------------------------------
create table if not exists ref_job_type (
  key text primary key, short text not null unique check (short ~ '^[A-Z]{3}$'), name text not null,
  category text not null check (category in ('lapangan','studio')), sow_code text references ref_sow(code),
  needs_data boolean not null default true,          -- wajib kirim data & laporan olah sebelum disetujui selesai
  default_days int not null default 1 check (default_days between 0 and 60),
  data_required text, output text, sort int not null default 0, active boolean not null default true);
insert into ref_job_type (key, short, name, category, sow_code, needs_data, default_days, data_required, output, sort) values
  ('topografi','TOP','Topografi / detail situasi','lapangan','05',true,3,'CSV PNEZD + BM yang diikat','Titik tervalidasi, surface, kontur, peta situasi',10),
  ('bm_kontrol','BMK','Titik kontrol / BM','lapangan','05',true,2,'Data statik/RTK, foto BM','Koordinat BM di database, deskripsi BM',20),
  ('drone','UAV','Foto udara / drone','lapangan','05',true,3,'Folder foto (ZIP), GCP CSV','Orthophoto, DSM/DTM',30),
  ('utilitas','UTL','Inventarisasi utilitas / aset','lapangan','05',true,2,'CSV PNEZD berkode, foto aset','Layer utilitas',40),
  ('reduksi_data','RDU','Reduksi / rapikan data ukur (dikerjakan surveyor)','lapangan','05',true,2,'CSV / DWG hasil rapikan','Data siap diperiksa Data Processing',50),
  ('batas','BTS','Batas lahan / patok','lapangan','06',true,2,'CSV patok, foto tiap patok','Poligon batas, register patok, luas',60),
  ('verifikasi','VRF','Verifikasi siteplan / area sellable','lapangan','06',true,2,'CSV titik cek + DWG acuan','Tabel selisih rencana vs lapangan',70),
  ('stake_out','STK','Stake out','lapangan','11',true,1,'CSV titik rencana & hasil SO','Berita acara stake out, tabel deviasi',80),
  ('bouwplank','BPL','Bouwplank / leveling bangunan','lapangan','11',true,1,'CSV titik & elevasi bouwplank, foto','Berita acara bouwplank',90),
  ('as_built','ASB','As-built','lapangan','11',true,2,'CSV PNEZD, foto','Gambar as-built, selisih terhadap rencana',100),
  ('volume','VOL','Volume / opname','lapangan','14',true,2,'CSV permukaan ukur, acuan EG','Laporan volume galian / timbunan',110),
  ('lainnya','LLP','Lainnya (lapangan)','lapangan','05',false,1,'Foto / catatan','Laporan harian',190),
  ('olah_data','OLD','Pengolahan data survey','studio','05',false,2,'Berkas mentah','Data hasil olah + QA/QC',210),
  ('drafting','GBR','Gambar / drafting CAD','studio','10',false,2,'Titik hasil olah','DWG / DXF',220),
  ('peta_layout','PTA','Peta & layout cetak','studio','10',false,2,'Layer / DWG','PDF peta',230),
  ('analisis','ANS','Analisis spasial / volume','studio','08',false,3,'Layer, surface','Laporan analisis, layer',240),
  ('laporan','LAP','Laporan / berita acara','studio','05',false,1,'Hasil olah','PDF / DOCX',250),
  ('update_database','DBS','Pemutakhiran database / register','studio','02',false,1,'Data sumber','Register terbarui',260),
  ('studio_lainnya','LLS','Lainnya (studio)','studio','05',false,1,null,null,290)
on conflict (key) do nothing;
update ref_sow set job_types = '{topografi,bm_kontrol,drone,utilitas,reduksi_data,olah_data,laporan}' where code = '05' and not ('utilitas' = any(job_types));
update ref_sow set job_types = '{batas,verifikasi}' where code = '06' and not ('verifikasi' = any(job_types));
update ref_sow set job_types = '{stake_out,bouwplank,as_built}' where code = '11' and not ('bouwplank' = any(job_types));
update ref_sow set job_types = '{update_database}' where code = '02' and job_types = '{}';

-- ---------------------------------------------------------------------
-- B. Lokasi baku
-- ---------------------------------------------------------------------
create table if not exists ref_location (
  id uuid primary key default gen_random_uuid(), region_id smallint not null references regions(id), code text not null check (code ~ '^[A-Z0-9]{2,8}$'),
  name text not null, project_id uuid references projects(id) on delete set null, lat double precision, lon double precision,
  status text not null default 'usulan' check (status in ('usulan','baku')), created_by uuid references profiles(id) default auth.uid(), created_at timestamptz not null default now(),
  unique (region_id, code));
create unique index if not exists ref_location_name_idx on ref_location (region_id, lower(name));

create or replace function location_get(p_region smallint, p_name text) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_name text := trim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g')); v_id uuid; w text[]; b text; c text; n int := 1;
begin
  if v_name = '' or p_region is null then return null; end if;
  select id into v_id from ref_location where region_id = p_region and lower(name) = lower(v_name);
  if v_id is not null then return v_id; end if;
  w := regexp_split_to_array(trim(regexp_replace(upper(v_name), '[^A-Z0-9]+', ' ', 'g')), ' ');
  if array_length(w, 1) >= 3 then select string_agg(left(x, 1), '' order by o) into b from unnest(w[1:6]) with ordinality t(x, o);
  elsif array_length(w, 1) = 2 then b := left(w[1], 3) || left(w[2], 2);
  else b := left(w[1], 5); end if;
  if length(coalesce(b, '')) < 2 then b := 'LOK'; end if;
  c := b;
  while exists (select 1 from ref_location where region_id = p_region and code = c) loop n := n + 1; c := left(b, 6) || n; end loop;
  insert into ref_location (region_id, code, name) values (p_region, c, v_name)
  on conflict do nothing returning id into v_id;
  return coalesce(v_id, (select id from ref_location where region_id = p_region and lower(name) = lower(v_name)));
end $$;

-- ---------------------------------------------------------------------
-- C. Kode job & nama job
--    Kode : <TIM>-<JENIS>-<TTBB>-<urut>, mis. KWC-STK-2612-003 (dibuat server, tidak pernah berubah)
--    Nama : <Jenis> · <Lokasi> · <Objek>
-- ---------------------------------------------------------------------
alter table assignments add column if not exists job_code text;
alter table assignments add column if not exists location_id uuid references ref_location(id) on delete set null;
alter table assignments add column if not exists object_name text;
create unique index if not exists assignments_job_code_idx on assignments (job_code);
create table if not exists job_counter (region_id smallint not null, ym text not null, last_no int not null, primary key (region_id, ym));

create or replace function job_standard() returns trigger language plpgsql security definer set search_path = public as $$
declare v_reg smallint; v_rc text; v_ym text; v_no int; t ref_job_type%rowtype; v_loc text;
begin
  v_reg := (select region_id from projects where id = new.project_id);
  if new.location_id is null and nullif(trim(new.location_text), '') is not null and v_reg is not null then
    new.location_id := location_get(v_reg, new.location_text);
  end if;
  select name into v_loc from ref_location where id = new.location_id;
  if new.location_id is not null then new.location_text := v_loc; end if;
  select * into t from ref_job_type where key = new.job_type;
  if nullif(trim(new.object_name), '') is not null then
    new.object_name := trim(new.object_name);
    new.title := concat_ws(' · ', split_part(coalesce(t.name, 'Job'), ' / ', 1), v_loc, new.object_name);
  end if;
  if tg_op = 'UPDATE' and old.job_code is not null then new.job_code := old.job_code; return new; end if;
  select code into v_rc from regions where id = v_reg;
  v_ym := to_char(coalesce(new.work_date, region_today(v_reg)), 'YYMM');
  insert into job_counter as j (region_id, ym, last_no) values (coalesce(v_reg, 0), v_ym, 1)
  on conflict (region_id, ym) do update set last_no = j.last_no + 1 returning last_no into v_no;
  new.job_code := concat_ws('-', coalesce(v_rc, 'LGIP'), coalesce(t.short, case when new.category = 'studio' then 'LLS' else 'LLP' end), v_ym, lpad(v_no::text, 3, '0'));
  return new;
end $$;
drop trigger if exists trg_zz_job_standard on assignments;

-- pemutakhiran data uji coba (sebelum kode dibuat): jenis yang belum tepat, lokasi, tenggat bawaan
do $$ begin
  if exists (select 1 from assignments where job_code is null) then
    set local lgip.bypass_guard = 'on';
    update assignments set job_type = 'reduksi_data' where job_code is null and job_type = 'lainnya' and (title ilike '%processing data%' or title ilike '%penggabungan data%');
    update assignments set job_type = 'bouwplank' where job_code is null and job_type = 'stake_out' and (title ilike '%boplank%' or title ilike '%bouwplank%');
    update assignments a set due_date = a.work_date + t.default_days from ref_job_type t
     where a.job_code is null and t.key = a.job_type and a.origin = 'surveyor' and a.due_date = a.work_date and a.status in ('planned','in_progress','returned');
  end if;
end $$;
create trigger trg_zz_job_standard before insert or update of job_type, location_id, location_text, object_name, project_id, job_code on assignments
  for each row execute function job_standard();
do $$ declare r record; begin
  for r in select id from assignments where job_code is null order by created_at loop update assignments set job_code = null where id = r.id; end loop;
end $$;

-- usulan job: + objek & lokasi baku; tenggat bawaan mengikuti jenis job
drop function if exists propose_job(uuid,uuid,text,text,text,date,date,uuid[],int,uuid,text,text);
create or replace function propose_job(p_id uuid, p_project uuid, p_title text, p_description text default null,
  p_job_type text default null, p_work_date date default null, p_due_date date default null, p_team uuid[] default '{}', p_target_points int default null,
  p_work_order uuid default null, p_reason text default null, p_location text default null, p_object text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_wd date := coalesce(p_work_date, region_today(my_region())); v_days int; v_due date := p_due_date; v_obj text := nullif(trim(p_object), '');
begin
  if my_role() not in ('surveyor','asisten_surveyor','data_processor') then
    raise exception 'Job usulan dibuat oleh PIC Surveyor / Asisten (lapangan) atau Data Processing (studio). Section Head membuat job langsung di Portal.'; end if;
  if my_role() = 'data_processor' and p_job_type is not null and not studio_job_type(p_job_type) then
    raise exception 'Data Processing mengusulkan job studio (olah data, gambar, laporan, pemutakhiran database).'; end if;
  if exists (select 1 from assignments where id = p_id) then return p_id; end if;   -- kiriman ulang dari HP
  if not can_see_region(project_region(p_project)) and not on_project_team(p_project) then raise exception 'Proyek di luar regional Anda.'; end if;
  if v_obj is null and coalesce(trim(p_title), '') = '' then raise exception 'Objek / judul job wajib diisi.'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Alasan / dasar pekerjaan wajib diisi (mis. permintaan lisan dari siapa).'; end if;
  if p_work_order is not null and not exists (select 1 from work_orders where id = p_work_order and status in ('baru','diproses')) then raise exception 'Work Order tidak aktif.'; end if;
  select default_days into v_days from ref_job_type where key = p_job_type;
  -- aplikasi lama selalu mengirim tenggat = tanggal kerja → pakai lama kerja bawaan
  if v_due is null or (v_obj is null and v_due <= v_wd) then v_due := v_wd + coalesce(v_days, 1); end if;
  insert into assignments (id, client_id, project_id, title, description, job_type, assigned_to, team_member_ids, assigned_by, work_date, due_date, target_points,
                           work_order_id, origin, job_approval, proposal_note, status, accepted_at, accepted_by, location_text, object_name)
  values (p_id, p_id, p_project, coalesce(nullif(trim(p_title), ''), v_obj), p_description, p_job_type, auth.uid(),
          array(select distinct x from unnest(coalesce(p_team, '{}')) x where x <> auth.uid()), auth.uid(), v_wd, greatest(v_due, v_wd), p_target_points,
          p_work_order, 'surveyor', 'pending', trim(p_reason), 'planned', now(), auth.uid(), nullif(trim(p_location), ''), v_obj);
  return p_id;
end $$;

-- ---------------------------------------------------------------------
-- D. Nama berkas baku: <KODE JOB>_<TANGGAL>_<RAW|OLAH|VALID|FINAL|DOK>_vNN.<ext> (nama asli tetap disimpan)
-- ---------------------------------------------------------------------
alter table survey_files add column if not exists std_name text;
create or replace function is_doc_file(p_name text) returns boolean language sql immutable as $$
  select coalesce(p_name, '') ~* '\.(jpe?g|png|heic|webp|gif|mp4|mov|3gp)$' $$;
create or replace function file_std_name() returns trigger language plpgsql security definer set search_path = public as $$
declare v_code text; v_kind text; v_n int; v_base text;
begin
  if new.std_name is not null and tg_op = 'INSERT' then new.std_name := null; end if;
  if new.assignment_id is null and new.parent_file_id is not null then new.assignment_id := (select assignment_id from survey_files where id = new.parent_file_id); end if;
  select job_code into v_code from assignments where id = new.assignment_id;
  if v_code is null then return new; end if;
  v_kind := case when is_doc_file(new.file_name) then 'DOK' else case new.stage when 'raw' then 'RAW' when 'processed' then 'OLAH' when 'validated' then 'VALID' else 'FINAL' end end;
  v_base := concat_ws('_', v_code, to_char(coalesce(new.survey_date, (now() at time zone 'Asia/Jakarta')::date), 'YYYYMMDD'), v_kind);
  perform pg_advisory_xact_lock(hashtext(v_code));
  select count(*) + 1 into v_n from survey_files where assignment_id = new.assignment_id and id <> new.id and std_name like v_code || '\_%\_' || v_kind || '\_v%';
  new.std_name := v_base || '_v' || lpad(v_n::text, 2, '0') || coalesce(lower(substring(new.file_name from '\.[A-Za-z0-9]{1,8}$')), '');
  return new;
end $$;
drop trigger if exists trg_zz_file_std_name on survey_files;
create trigger trg_zz_file_std_name before insert or update of stage, assignment_id on survey_files for each row execute function file_std_name();
do $$ declare r record; begin
  set local lgip.bypass_guard = 'on';
  for r in select id from survey_files where std_name is null and assignment_id is not null order by uploaded_at loop update survey_files set assignment_id = assignment_id where id = r.id; end loop;
end $$;

-- ---------------------------------------------------------------------
-- E. Syarat kelengkapan (perbaikan 1)
-- ---------------------------------------------------------------------
-- laporan harian hanya mencatat progres; job selesai hanya lewat "Ajukan job selesai" oleh PIC
create or replace function on_field_report() returns trigger language plpgsql security definer set search_path = public as $$
begin
  update assignments set progress_pct = greatest(progress_pct, coalesce(new.progress_pct, progress_pct)),
         status = case when status = 'planned' then 'in_progress' else status end
   where id = new.assignment_id and status not in ('approved','cancelled');
  return new;
end $$;

create or replace function job_has_data(p_assignment uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from survey_files f join data_handovers h on h.id = f.handover_id
                  where h.assignment_id = p_assignment and h.status <> 'dikembalikan' and f.stage = 'raw' and not is_doc_file(f.file_name)) $$;

create or replace function submit_job(p_assignment uuid, p_note text default null) returns void
language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; v_need boolean;
begin
  select * into a from assignments where id = p_assignment for update;
  if not found then raise exception 'Job tidak ditemukan.'; end if;
  if not (a.assigned_to = auth.uid() or is_section_head()) then raise exception 'Hanya PIC job yang mengajukan job selesai.'; end if;
  if a.status = 'submitted' then return; end if;                       -- kiriman ulang dari HP
  if a.status not in ('planned','in_progress','returned') then raise exception 'Job berstatus % tidak dapat diajukan.', a.status; end if;
  if a.job_approval = 'rejected' then raise exception 'Job usulan ini ditolak Section Head.'; end if;
  if a.job_approval = 'pending' then raise exception 'Usulan job belum disetujui Section Head.'; end if;
  if a.category = 'studio' then
    if not exists (select 1 from dp_daily_reports d where p_assignment = any(d.assignment_ids)) then
      raise exception 'Belum ada laporan harian Data Processing yang menyebut job studio ini.'; end if;
  else
    if not exists (select 1 from field_reports where assignment_id = p_assignment) then raise exception 'Belum ada laporan harian untuk job ini.'; end if;
    select coalesce((select needs_data from ref_job_type where key = a.job_type), true) into v_need;
    if v_need and not job_has_data(p_assignment) and coalesce(trim(p_note), '') = '' then
      raise exception 'Data ukur belum dikirim ke Data Processing (foto saja belum cukup). Kirim berkas data dulu, atau tulis alasan job tanpa data.'; end if;
  end if;
  update assignments set status = 'submitted', submitted_at = now(), submit_note = nullif(trim(p_note), ''), updated_at = now() where id = p_assignment;
end $$;

create or replace function job_finish_guard() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'approved' and old.status is distinct from 'approved' and new.category = 'lapangan'
     and coalesce((select needs_data from ref_job_type where key = new.job_type), true) then
    if job_has_data(new.id) then
      if not exists (select 1 from processing_reports where assignment_id = new.id and status = 'approved') then
        raise exception 'Data job % belum selesai diolah. Setujui dulu laporan olah data dari Data Processing.', new.job_code; end if;
    elsif coalesce(trim(new.submit_note), '') = '' then
      raise exception 'Job % belum punya data ukur. Kembalikan ke PIC, atau minta PIC mengajukan selesai dengan alasan tanpa data.', new.job_code; end if;
  end if;
  return new;
end $$;
drop trigger if exists trg_job_finish_guard on assignments;
create trigger trg_job_finish_guard before update of status on assignments for each row execute function job_finish_guard();

create or replace function preport_complete() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if coalesce(array_length(new.file_ids, 1), 0) = 0 and coalesce(trim(new.issues), '') = '' then
    raise exception 'Lampirkan berkas hasil olah, atau jelaskan di Kendala mengapa belum ada berkas hasil.'; end if;
  return new;
end $$;
drop trigger if exists trg_preport_complete on processing_reports;
create trigger trg_preport_complete before insert on processing_reports for each row execute function preport_complete();

-- ---------------------------------------------------------------------
-- F. Check-in ganda (perbaikan 3)
-- ---------------------------------------------------------------------
create or replace function checkin_dedup() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from field_checkins c where c.user_id = new.user_id and c.kind = new.kind and c.assignment_id is not distinct from new.assignment_id
               and c.client_id is distinct from new.client_id and abs(extract(epoch from (c.at - new.at))) < 60) then return null; end if;
  return new;
end $$;
drop trigger if exists trg_checkin_dedup on field_checkins;
create trigger trg_checkin_dedup before insert on field_checkins for each row execute function checkin_dedup();

-- ---------------------------------------------------------------------
-- G. Paket QField (perbaikan 2): area dari lokasi job / check-in bila proyek belum punya batas
-- ---------------------------------------------------------------------
create or replace function qfield_center(p_assignment uuid) returns geometry language sql stable security definer set search_path = public as $$
  select coalesce(
    (select st_setsrid(st_makepoint(l.lon, l.lat), 4326) from assignments a join ref_location l on l.id = a.location_id where a.id = p_assignment and l.lat is not null and l.lon is not null),
    (select st_centroid(st_collect(st_force2d(geom))) from field_checkins where assignment_id = p_assignment and geom is not null and coalesce(accuracy_m, 0) <= 150)) $$;
create or replace function request_qfield_package(p_assignment uuid) returns uuid language plpgsql security definer set search_path = public as $$
declare a assignments; v_id uuid;
begin
  select * into a from assignments where id = p_assignment;
  if a.id is null or not can_see_assignment(p_assignment) then raise exception 'Penugasan tidak ditemukan'; end if;
  select id into v_id from processing_jobs where kind = 'qfield_package' and params->>'assignment_id' = p_assignment::text and status in ('queued','running') limit 1;
  if v_id is not null then return v_id; end if;
  if a.area is null and qfield_center(p_assignment) is null and not exists (select 1 from projects where id = a.project_id and boundary is not null)
     and not exists (select 1 from survey_points where project_id = a.project_id and code in ('BM','CP')) then
    raise exception 'Area peta belum diketahui. Check-in dengan GPS di lokasi dulu, lalu minta paket lagi.'; end if;
  insert into processing_jobs (project_id, kind, params, requested_by) values (a.project_id, 'qfield_package', jsonb_build_object('assignment_id', a.id), auth.uid()) returning id into v_id;
  return v_id;
end $$;

-- ---------------------------------------------------------------------
-- H. Kamus kode lapangan (perbaikan 5)
-- ---------------------------------------------------------------------
insert into survey_code_dictionary (code, description, feature_class, geom_type, cad_layer) values
  ('PJU','Tiang lampu jalan (PJU)','utilitas','point','V-UTIL-PJU'), ('FO','Fiber optik','utilitas','point','V-UTIL-FO'),
  ('SWG','Saluran (arti perlu konfirmasi Section Head)','drainase','line','V-DRNG-SWG'), ('PHB','PHB (arti perlu konfirmasi Section Head)','lainnya','point','V-MISC-PHB'),
  ('BASE','Lapis pondasi agregat (base A)','jalan','point','V-ROAD-BASE'), ('GATE','Gerbang','bangunan','point','V-BLDG-GATE'), ('PLANK','Papan nama / plang','lainnya','point','V-MISC-SIGN')
on conflict (code) do nothing;
create table if not exists survey_code_alias (alias text primary key check (alias = upper(alias)), code text not null references survey_code_dictionary(code) on update cascade on delete cascade);
insert into survey_code_alias (alias, code) values ('JL','JLN'), ('JALAN','JLN'), ('BG','BGN'), ('BANGUNAN','BGN'), ('POHON','PHN'), ('PAGAR','PGR'), ('PATOK','PTK') on conflict (alias) do nothing;

-- ---------------------------------------------------------------------
-- I. Papan job: satu daftar untuk semua peran, menunjukkan giliran siapa & langkah berikutnya
-- ---------------------------------------------------------------------
create or replace function job_facts(p_assignment uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select case when can_see_assignment(p_assignment) then jsonb_build_object(
    'checkin', (select min(at) from field_checkins where assignment_id = p_assignment and kind = 'check_in'),
    'laporan', (select count(*) from field_reports where assignment_id = p_assignment),
    'laporan_at', (select max(created_at) from field_reports where assignment_id = p_assignment),
    'kiriman', (select count(*) from data_handovers where assignment_id = p_assignment),
    'ada_data', job_has_data(p_assignment),
    'ho_status', (select status from data_handovers where assignment_id = p_assignment order by case status when 'dikirim' then 0 when 'diterima' then 1 when 'dikembalikan' then 2 else 3 end, sent_at desc limit 1),
    'ho_dikirim', (select min(sent_at) from data_handovers where assignment_id = p_assignment and status = 'dikirim'),
    'ho_diterima', (select min(h.received_at) from data_handovers h where h.assignment_id = p_assignment and h.status = 'diterima'
                      and exists (select 1 from survey_files f where f.handover_id = h.id and not is_doc_file(f.file_name))),
    'ho_kembali', (select max(h.returned_at) from data_handovers h where h.assignment_id = p_assignment and h.status = 'dikembalikan'
                     and not exists (select 1 from data_handovers n where n.assignment_id = p_assignment and n.id <> h.id and n.sent_at >= h.returned_at)),
    'dp', (select p.full_name from data_handovers h join profiles p on p.id = h.to_user where h.assignment_id = p_assignment order by h.sent_at desc limit 1),
    'mentah', (select count(*) from survey_files where assignment_id = p_assignment and stage = 'raw' and not is_doc_file(file_name)),
    'olahan', (select count(*) from survey_files where assignment_id = p_assignment and stage <> 'raw'),
    'tervalidasi', (select count(*) from survey_files where assignment_id = p_assignment and stage in ('validated','approved')),
    'titik', (select count(*) from survey_points s join survey_files f on f.id = s.file_id where f.assignment_id = p_assignment and f.stage = 'raw'),
    'qa', (select q.result::text from qaqc_runs q join survey_files f on f.id = q.file_id where f.assignment_id = p_assignment order by q.run_at desc limit 1),
    'olah_status', (select status::text from processing_reports where assignment_id = p_assignment order by submitted_at desc limit 1),
    'olah_at', (select coalesce(reviewed_at, submitted_at) from processing_reports where assignment_id = p_assignment order by submitted_at desc limit 1),
    'harian_dp', (select count(*) from dp_daily_reports where p_assignment = any(assignment_ids))) end
$$;
drop view if exists v_job_board;
create view v_job_board with (security_invoker = true) as
with b as (
  select a.*, j.stage_code, j.stage_name, j.progress_pct as stage_pct, job_facts(a.id) as f, coalesce(t.needs_data, true) as needs_data, t.name as type_name, t.short as type_short
  from assignments a join v_job_stage j on j.id = a.id left join ref_job_type t on t.key = a.job_type),
s as (select b.*, case
    when status = 'cancelled' or job_approval = 'rejected' then 'batal'
    when status = 'approved' then 'selesai'
    when job_approval = 'pending' then 'sh_usulan'
    when on_hold then 'pic_hold'
    when status = 'submitted' then 'sh_selesai'
    when accepted_at is null then case when category = 'studio' then 'dp_terima_job' else 'pic_terima' end
    when category = 'studio' then case when (f->>'harian_dp')::int > 0 then 'dp_ajukan' else 'dp_kerja' end
    when f->>'ho_dikirim' is not null then 'dp_terima'
    when f->>'ho_kembali' is not null then 'pic_ulang'
    when f->>'olah_status' = 'submitted' then 'sh_olah'
    when f->>'olah_status' = 'returned' then 'dp_perbaiki'
    when f->>'ho_diterima' is not null then 'dp_olah'
    when (f->>'laporan')::int = 0 then 'pic_ukur'
    when needs_data and not (f->>'ada_data')::boolean then 'pic_kirim'
    else 'pic_ajukan' end as step from b)
select s.id, s.job_code, s.title, s.object_name, s.job_type, s.type_name, s.type_short, s.category, s.sow_code, s.needs_data, rg.code as region_code, p.code as project_code, s.project_id,
  l.code as location_code, coalesce(l.name, s.location_text) as location_name, l.status as location_status, w.code as wo_code, s.work_order_id, s.assigned_to, pf.full_name as pic_name,
  s.team_member_ids, s.priority, s.work_date, s.due_date, s.status, s.job_approval, s.on_hold, s.hold_reason, s.proposal_note, s.submit_note, s.stage_code, s.stage_name, s.stage_pct, s.progress_pct as pic_pct,
  s.created_at, s.accepted_at, s.submitted_at, s.f as facts, s.step,
  case split_part(s.step, '_', 1) when 'sh' then 'Section Head' when 'dp' then 'Data Processing' when 'pic' then 'Surveyor' else 'Selesai' end as giliran,
  case split_part(s.step, '_', 1) when 'sh' then 'Section Head' when 'dp' then case when s.category = 'studio' then pf.full_name else coalesce(s.f->>'dp', 'Data Processing') end when 'pic' then pf.full_name end as giliran_nama,
  case s.step when 'sh_usulan' then 'Setujui atau tolak usulan job' when 'sh_selesai' then 'Periksa & setujui penyelesaian job' when 'sh_olah' then 'Tinjau laporan hasil olah'
    when 'pic_hold' then 'Ditahan — lanjutkan bila kendala selesai' when 'pic_terima' then 'Terima job' when 'pic_ukur' then 'Check-in, ukur, isi laporan harian' when 'pic_kirim' then 'Kirim berkas data ukur'
    when 'pic_ulang' then 'Kirim ulang data yang dikembalikan' when 'pic_ajukan' then 'Ajukan job selesai' when 'dp_terima_job' then 'Terima job studio' when 'dp_kerja' then 'Kerjakan & isi laporan harian'
    when 'dp_ajukan' then 'Ajukan job studio selesai' when 'dp_terima' then 'Terima atau kembalikan data' when 'dp_olah' then 'Olah data, QA/QC, kirim laporan hasil' when 'dp_perbaiki' then 'Perbaiki hasil olah'
    when 'selesai' then 'Selesai' else 'Dibatalkan' end as langkah,
  coalesce(case s.step when 'sh_usulan' then s.created_at when 'sh_selesai' then s.submitted_at when 'pic_hold' then s.hold_at when 'dp_terima' then (s.f->>'ho_dikirim')::timestamptz when 'pic_ulang' then (s.f->>'ho_kembali')::timestamptz
    when 'sh_olah' then (s.f->>'olah_at')::timestamptz when 'dp_perbaiki' then (s.f->>'olah_at')::timestamptz when 'dp_olah' then (s.f->>'ho_diterima')::timestamptz when 'pic_kirim' then (s.f->>'laporan_at')::timestamptz
    when 'pic_ajukan' then coalesce((s.f->>'olah_at')::timestamptz, (s.f->>'laporan_at')::timestamptz) else s.accepted_at end, s.created_at) as sejak,
  (s.due_date < region_today(p.region_id) and s.step not in ('selesai','batal','sh_selesai','pic_hold')) as terlambat
from s join projects p on p.id = s.project_id left join regions rg on rg.id = p.region_id left join ref_location l on l.id = s.location_id
left join work_orders w on w.id = s.work_order_id left join profiles pf on pf.id = s.assigned_to;

-- ---------------------------------------------------------------------
-- J. Hak akses
-- ---------------------------------------------------------------------
do $$ declare t text; r record; f text; begin
  foreach t in array array['ref_job_type','ref_location','survey_code_alias','job_counter'] loop
    execute format('alter table %I enable row level security', t);
    for r in select policyname from pg_policies where schemaname = 'public' and tablename = t loop execute format('drop policy %I on %I', r.policyname, t); end loop;
    execute format('revoke all on %I from anon, authenticated', t);
    if t <> 'job_counter' then
      execute format('grant select, insert, update, delete on %I to authenticated', t);
      execute format('create policy %I on %I for select to authenticated using (my_role() is not null)', t || '_read', t);
      execute format('drop trigger if exists trg_audit on %I', t);
      execute format('create trigger trg_audit after insert or update or delete on %I for each row execute function audit_trigger()', t);
    end if;
  end loop;
  create policy ref_job_type_write on ref_job_type for all to authenticated using (is_section_head()) with check (is_section_head());
  create policy survey_code_alias_write on survey_code_alias for all to authenticated using (has_role('data_processor','team_leader','admin')) with check (has_role('data_processor','team_leader','admin'));
  create policy ref_location_write on ref_location for all to authenticated using (is_section_head() or (has_role('data_processor') and region_id = my_region()))
    with check (is_section_head() or (has_role('data_processor') and region_id = my_region()));
  revoke all on v_job_board from anon; grant select on v_job_board to authenticated;
  foreach f in array array['location_get(smallint,text)','job_standard()','file_std_name()','job_has_data(uuid)','job_finish_guard()','preport_complete()','checkin_dedup()','qfield_center(uuid)'] loop
    execute 'revoke execute on function ' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['propose_job(uuid,uuid,text,text,text,date,date,uuid[],int,uuid,text,text,text)','submit_job(uuid,text)','request_qfield_package(uuid)','job_facts(uuid)','is_doc_file(text)'] loop
    execute 'revoke execute on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop;
end $$;
