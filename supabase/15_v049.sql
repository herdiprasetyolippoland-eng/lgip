-- =====================================================================
-- LGIP v0.4.9 — WILAYAH KERJA, AKSES PER PERAN, PEMAKAIAN INSTRUMEN
--   A. Kawasan & blok kerja (75 blok)      B. Pembagian blok & SOW per personel
--   C. Job, data & pilihan mengikuti wilayah  D. Pemakaian & status instrumen
--   E. Data Processing tidak membaca kinerja & otorisasi  F. Hak akses
-- Jalankan setelah 14_v048_cepat.sql. Aman dijalankan ulang.
-- =====================================================================
-- A. Kawasan & blok ----------------------------------------------------
create table if not exists ref_area (code text primary key, name text not null, region_id smallint not null references regions(id), sort int not null);
insert into ref_area (code, name, region_id, sort) select v.c, v.n, r.id, v.s from (values
  ('LKC','Lippo Karawaci Central','KWC',1), ('LKW','Lippo Karawaci West','KWC',2), ('LKN','Lippo Karawaci North','KWC',3), ('LVS','LV South','KWC',4),
  ('LUAR','Proyek Luar Kota','KWC',5), ('GMTD','GMTD Makassar','GMTD',6), ('LCK','Lippo Cikarang','CKR',7), ('HWB','HWB, Sentul & Puncak','KWC',8)) v(c, n, t, s)
  join regions r on r.code = v.t on conflict (code) do nothing;
alter table ref_location add column if not exists area_code text references ref_area(code);
alter table ref_location add column if not exists kind text not null default 'proyek';
alter table ref_location add column if not exists sort int not null default 999;
alter table ref_location add column if not exists active boolean not null default true;
do $$ begin alter table ref_location add constraint ref_location_kind_ck check (kind in ('proyek','landbank','macroinfra','tmd','komersial')); exception when duplicate_object then null; end $$;
insert into ref_location (region_id, code, name, area_code, kind, sort, status, created_by)
select r.id, v.code, v.name, v.area, v.kind, v.ord, 'baku', null from (select row_number() over () as ord, x.* from (values
  ('LKC','BELMONT','Belmont Homes','proyek','KWC'), ('LKC','BTLPALM','Bentley Palm Court','proyek','KWC'), ('LKC','CSUITES','Cendana Suites Diponegoro','proyek','KWC'),
  ('LKC','URBANX','Urbanx','proyek','KWC'), ('LKC','TMELOK','Taman Elok','proyek','KWC'), ('LKC','TMSILOAM','Toko Mama Siloam','proyek','KWC'),
  ('LKC','LBLKC','Landbank blok LK Central','landbank','KWC'), ('LKC','MILKC','MacroInfra LK Central','macroinfra','KWC'), ('LKC','TMDLKC','TMD LK Central','tmd','KWC'),
  ('LKW','CESSENCE','Cendana Essence','proyek','KWC'), ('LKW','LBLKW','Landbank blok LK West','landbank','KWC'), ('LKW','MILKW','MacroInfra LK West','macroinfra','KWC'), ('LKW','TMDLKW','TMD LK West','tmd','KWC'),
  ('LKN','BTLCONDO','Bentley Condominium','proyek','KWC'), ('LKN','METROPLS','Metropolis','proyek','KWC'), ('LKN','TMISLAM','Toko Mama Islamic','proyek','KWC'),
  ('LKN','LBLKN','Landbank blok LK North','landbank','KWC'), ('LKN','MILKN','MacroInfra LK North','macroinfra','KWC'), ('LKN','TMDLKN','TMD LK North','tmd','KWC'),
  ('LVS','CITPARK','Citizen Park','proyek','KWC'), ('LVS','CCREST','Cendana Crest','proyek','KWC'), ('LVS','CPRIVE','Cendana Prive','proyek','KWC'), ('LVS','CITHILLS','Citizen Hills','proyek','KWC'),
  ('LVS','ZPVN','Zenparkview North','proyek','KWC'), ('LVS','ZPV','Zenparkview','proyek','KWC'), ('LVS','HILLDALE','Hillsdale','proyek','KWC'), ('LVS','HILLSIDE','Hillside','proyek','KWC'),
  ('LVS','XYZCOVE','XYZ Cove','proyek','KWC'), ('LVS','XYZCT','XYZ Charm, Trail & Charm','proyek','KWC'), ('LVS','XYZFLO','XYZ Flo','proyek','KWC'), ('LVS','CRESTWD','Crestwood','proyek','KWC'),
  ('LVS','LBLVS','Landbank blok LV South','landbank','KWC'), ('LVS','ROW305','Macroinfra ROW 30.5 PS','macroinfra','KWC'), ('LVS','ROW25','Macroinfra ROW 25 PS','macroinfra','KWC'),
  ('LVS','ROW18','Macroinfra ROW 18 PS','macroinfra','KWC'), ('LVS','ROW10','Macroinfra ROW 10 PS','macroinfra','KWC'), ('LVS','COMLVS','Commercial Area LV South','komersial','KWC'), ('LVS','TMDLVS','TMD LV South','tmd','KWC'),
  ('LUAR','LABERSA','Labersa Pekanbaru','proyek','KWC'), ('LUAR','TNS','The Northridge Semarang Marina','proyek','KWC'), ('LUAR','HVMANADO','Holland Village Manado','proyek','KWC'),
  ('LUAR','BOTANICA','Botanica Manado','proyek','KWC'), ('LUAR','TMINAHSA','Taman Minahasa','proyek','KWC'), ('LUAR','TERNATE','Ternate','proyek','KWC'), ('LUAR','LAMPUNG','Lampung','proyek','KWC'),
  ('LUAR','SENTANI','Sentani','proyek','KWC'), ('LUAR','TJBURUNG','Tj. Burung','proyek','KWC'), ('LUAR','SIDOARJO','Sidoardjo','proyek','KWC'),
  ('GMTD','XYZGMTD','XYZ GMTD','proyek','GMTD'), ('GMTD','LBGMTD','Landbank blok GMTD','landbank','GMTD'), ('GMTD','MIGMTD','MacroInfra GMTD','macroinfra','GMTD'), ('GMTD','TMDGMTD','TMD GMTD','tmd','GMTD'),
  ('LCK','CENDANA','Cendana Cikarang','proyek','CKR'), ('LCK','CBD','CBD','proyek','CKR'), ('LCK','CASALAGO','Casa De Lago','proyek','CKR'), ('LCK','OAZE','Oaze','proyek','CKR'), ('LCK','XYZLCK','XYZ Cikarang','proyek','CKR'),
  ('LCK','ERABARU','Era Baru','proyek','CKR'), ('LCK','LUXURY','Luxury','proyek','CKR'), ('LCK','HIVEMTR','Hive Mataram','proyek','CKR'), ('LCK','HIVEMJP','Hive Majapahit','proyek','CKR'),
  ('LCK','HIVEMHT','Hive MH Thamrin','proyek','CKR'), ('LCK','HIVELCC','Hive LCC','proyek','CKR'), ('LCK','FLPPCP','FLPP Central Park','proyek','CKR'), ('LCK','TRIVIUM','Apt Trivium Thamrin','proyek','CKR'),
  ('LCK','LBLCK','Landbank blok LCK','landbank','CKR'), ('LCK','MILCK','MacroInfra LCK','macroinfra','CKR'), ('LCK','TMDLCK','TMD LCK','tmd','CKR'),
  ('HWB','HWBPWK','HWB Purwakarta','proyek','CKR'), ('HWB','HWBSRG','HWB Serang','proyek','KWC'), ('HWB','SDHILLS','San Diego Hills Sentul','proyek','KWC'), ('HWB','HWBRPN','HWB Rumpin','proyek','KWC'),
  ('HWB','SICC','Sentul SICC','proyek','KWC'), ('HWB','PUNCAK','Puncak Resort','proyek','KWC'), ('HWB','RINDUALM','Rindu Alam','proyek','KWC')) x(area, code, name, kind, team)) v
  join regions r on r.code = v.team on conflict do nothing;

-- B. Pembagian blok & SOW per personel ---------------------------------
create table if not exists location_scope (id uuid primary key default gen_random_uuid(), location_id uuid not null references ref_location(id) on delete cascade,
  personnel_id uuid not null references personnel(id) on delete cascade, duty text not null check (duty in ('pic','dp','asisten')),
  assigned_by uuid references profiles(id) default auth.uid(), assigned_at timestamptz not null default now(), unique (location_id, personnel_id));
create index if not exists location_scope_p_idx on location_scope (personnel_id);
alter table personnel add column if not exists sow_codes text[] not null default '{}';

create or replace function my_personnel() returns uuid language sql stable security definer set search_path = public as $$ select id from personnel where profile_id = auth.uid() limit 1 $$;
create or replace function scope_defined(p uuid) returns boolean language sql stable security definer set search_path = public as $$ select exists (select 1 from location_scope where personnel_id = p) $$;
-- blok & SOW yang tampil untuk akun yang masuk
create or replace function my_scope() returns jsonb language sql stable security definer set search_path = public as $$
  with me as (select my_personnel() p, my_region() r, my_role() rl), d as (select *, (rl in ('surveyor','asisten_surveyor','data_processor')) lap, scope_defined(p) dibagi from me)
  select jsonb_build_object('dibagi', d.dibagi or not d.lap, 'sow', case when d.lap then coalesce((select to_jsonb(sow_codes) from personnel where id = d.p), '[]') else '[]' end,
    'blok', coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'code', l.code, 'name', l.name, 'kind', l.kind, 'area', a.name, 'region_id', l.region_id, 'tugas', s.duty,
        'pic', (select string_agg(q.full_name, ', ') from location_scope z join personnel q on q.id = z.personnel_id where z.location_id = l.id and z.duty = 'pic'),
        'dp', (select string_agg(q.full_name, ', ') from location_scope z join personnel q on q.id = z.personnel_id where z.location_id = l.id and z.duty = 'dp')) order by a.sort, l.sort)
      from ref_location l join ref_area a on a.code = l.area_code left join location_scope s on s.location_id = l.id and s.personnel_id = d.p
      where l.active and l.status = 'baku' and (not d.lap or s.id is not null or (not d.dibagi and l.region_id = d.r))), '[]'))
  from d where d.rl is not null $$;

create or replace function set_scope(p_location uuid, p_duty text, p_people uuid[]) returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_section_head() then raise exception 'Pembagian wilayah kerja hanya oleh Section Head.'; end if;
  if exists (select 1 from personnel where id = any(coalesce(p_people, '{}')) and position is distinct from case p_duty when 'pic' then 'surveyor' when 'dp' then 'data_processor' else 'asisten_surveyor' end) then
    raise exception 'Peran personel tidak sesuai (PIC = Surveyor, Data = Data Processing, Asisten = Asisten Surveyor).'; end if;
  delete from location_scope where location_id = p_location and duty = p_duty and not (personnel_id = any(coalesce(p_people, '{}')));
  insert into location_scope (location_id, personnel_id, duty) select p_location, x, p_duty from unnest(coalesce(p_people, '{}')) x on conflict (location_id, personnel_id) do nothing;
end $$;
-- impor template Excel: [{kode, pic, dp, asisten:[]}] dan [{nama, sow:[]}] — semua atau tidak sama sekali
create or replace function import_scope(p_blok jsonb, p_sow jsonb default '[]') returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb; l uuid; n int := 0; m int := 0; k text; d text; ids uuid[]; nm text; pid uuid;
begin
  if not is_section_head() then raise exception 'Pembagian wilayah kerja hanya oleh Section Head.'; end if;
  for r in select * from jsonb_array_elements(p_blok) loop
    k := upper(trim(r->>'kode')); select id into l from ref_location where code = k and status = 'baku' order by area_code is null limit 1;
    if l is null then raise exception 'Kode blok % tidak dikenal.', k; end if;
    foreach d in array array['pic','dp','asisten'] loop
      ids := '{}';
      for nm in select trim(x) from jsonb_array_elements_text(coalesce(r->d, '[]')) x where trim(x) <> '' loop
        select id into pid from personnel where lower(full_name) = lower(nm) and active;
        if pid is null then raise exception 'Blok %: nama "%" tidak ada di daftar personel.', k, nm; end if; ids := ids || pid; end loop;
      perform set_scope(l, d, ids);
    end loop; n := n + 1;
  end loop;
  for r in select * from jsonb_array_elements(coalesce(p_sow, '[]')) loop
    update personnel set sow_codes = array(select x from jsonb_array_elements_text(r->'sow') x join ref_sow s on s.code = x order by x) where lower(full_name) = lower(trim(r->>'nama'));
    if not found then raise exception 'SOW: nama "%" tidak ada di daftar personel.', r->>'nama'; end if; m := m + 1;
  end loop;
  return jsonb_build_object('blok', n, 'personel', m);
end $$;
-- lokasi usulan yang ternyata blok baku → digabung
create or replace function merge_location(p_from uuid, p_to uuid) returns int language plpgsql security definer set search_path = public as $$
declare n int; begin
  if not is_section_head() then raise exception 'Hanya Section Head.'; end if;
  if p_from = p_to or not exists (select 1 from ref_location where id = p_to and status = 'baku') or not exists (select 1 from ref_location where id = p_from and status = 'usulan') then raise exception 'Gabungkan lokasi usulan ke blok baku.'; end if;
  update assignments set location_id = p_to where location_id = p_from; get diagnostics n = row_count;
  delete from ref_location where id = p_from; return n; end $$;

-- C. Job & data mengikuti wilayah --------------------------------------
do $$ declare s text := pg_get_functiondef('location_get(smallint,text)'::regprocedure); begin   -- blok dari kawasan lain yang ditugaskan tetap dikenali
  if s not like '%location_scope%' then
    execute replace(s, 'if v_id is not null then return v_id; end if;', 'if v_id is null then select l.id into v_id from ref_location l join location_scope s on s.location_id = l.id where s.personnel_id = my_personnel() and lower(l.name) = lower(v_name) limit 1; end if;
  if v_id is not null then return v_id; end if;'); end if; end $$;
create or replace function job_scope_guard() returns trigger language plpgsql security definer set search_path = public as $$
declare p uuid := my_personnel(); v_sow text[]; l ref_location%rowtype;
begin
  if new.origin <> 'surveyor' or p is null or my_role() not in ('surveyor','asisten_surveyor','data_processor') then return new; end if;
  select sow_codes into v_sow from personnel where id = p;
  if cardinality(v_sow) > 0 and new.sow_code is not null and not (new.sow_code = any(v_sow)) then raise exception 'SOW % belum ditetapkan untuk Anda. Hubungi Section Head.', new.sow_code; end if;
  select * into l from ref_location where id = new.location_id;
  if l.status = 'baku' and scope_defined(p) and not exists (select 1 from location_scope where location_id = l.id and personnel_id = p) then
    raise exception 'Blok % di luar wilayah kerja Anda. Hubungi Section Head.', l.name; end if;
  return new;
end $$;
drop trigger if exists trg_zzz_job_scope on assignments;
create trigger trg_zzz_job_scope before insert on assignments for each row execute function job_scope_guard();
-- data dikirim ke Data Processing yang memegang blok tersebut
create or replace function location_processor(p_assignment uuid) returns uuid language sql stable security definer set search_path = public as $$
  select pf.id from assignments a join location_scope s on s.location_id = a.location_id and s.duty = 'dp' join personnel p on p.id = s.personnel_id join profiles pf on pf.id = p.profile_id and pf.active
  where a.id = p_assignment order by s.assigned_at limit 1 $$;
create or replace function handover_defaults() returns trigger language plpgsql security definer set search_path = public as $$
begin
  select project_id into new.project_id from assignments where id = new.assignment_id;
  if new.to_user is null then new.to_user := coalesce(location_processor(new.assignment_id), region_processor(project_region(new.project_id))); end if;
  new.status := 'dikirim'; new.sent_at := now(); new.received_at := null; new.received_by := null; new.report_id := null;
  return new;
end $$;
alter table dp_daily_reports add column if not exists work_order_ids uuid[] not null default '{}';

-- D. Pemakaian & status instrumen --------------------------------------
create table if not exists equipment_usage (id uuid primary key default gen_random_uuid(), equipment_id uuid not null references equipment(id) on delete cascade,
  personnel_id uuid not null references personnel(id), assignment_id uuid references assignments(id) on delete set null, out_at timestamptz not null default now(), out_by uuid references profiles(id) default auth.uid(),
  out_note text, in_at timestamptz, in_by uuid references profiles(id), in_condition text, in_note text);
create unique index if not exists equipment_usage_open_idx on equipment_usage (equipment_id) where in_at is null;
create or replace function can_manage_equipment(p uuid) returns boolean language sql stable security definer set search_path = public as $$
  select is_section_head() or (has_role('data_processor') and exists (select 1 from equipment where id = p and region_id = my_region())) $$;
create or replace function equipment_out(p_equipment uuid, p_personnel uuid, p_assignment uuid default null, p_note text default null) returns void language plpgsql security definer set search_path = public as $$
declare v text; begin
  if not can_manage_equipment(p_equipment) then raise exception 'Instrumen ini bukan tanggung jawab Anda.'; end if;
  perform 1 from equipment where id = p_equipment for update;
  select p.full_name into v from equipment_usage u join personnel p on p.id = u.personnel_id where u.equipment_id = p_equipment and u.in_at is null;
  if v is not null then raise exception 'Alat masih dipakai %. Catat pengembaliannya dulu.', v; end if;
  if not equipment_usable(p_equipment) then raise exception 'Alat tidak laik pakai (kondisi, status, atau kalibrasi).'; end if;
  insert into equipment_usage (equipment_id, personnel_id, assignment_id, out_note) values (p_equipment, p_personnel, p_assignment, nullif(trim(p_note), ''));
  update equipment set status = 'in_use' where id = p_equipment;
end $$;
create or replace function equipment_in(p_equipment uuid, p_condition text default 'baik', p_note text default null) returns void language plpgsql security definer set search_path = public as $$
begin
  if not can_manage_equipment(p_equipment) then raise exception 'Instrumen ini bukan tanggung jawab Anda.'; end if;
  if p_condition not in ('baik','perlu_servis','rusak') then raise exception 'Kondisi tidak dikenal.'; end if;
  if p_condition <> 'baik' and coalesce(trim(p_note), '') = '' then raise exception 'Jelaskan kerusakan / keluhan alat.'; end if;
  update equipment_usage set in_at = now(), in_by = auth.uid(), in_condition = p_condition, in_note = nullif(trim(p_note), '') where equipment_id = p_equipment and in_at is null;
  update equipment set status = case p_condition when 'baik' then 'available' when 'perlu_servis' then 'maintenance' else 'broken' end, condition = p_condition where id = p_equipment;
end $$;
create or replace view v_equipment_usage with (security_invoker = true) as
  select u.*, e.code, e.region_id, p.full_name as pemakai, a.job_code, a.title as job_title, round((extract(epoch from coalesce(u.in_at, now()) - u.out_at) / 3600)::numeric, 1) as jam
  from equipment_usage u join equipment e on e.id = u.equipment_id join personnel p on p.id = u.personnel_id left join assignments a on a.id = u.assignment_id;

-- E. Kinerja & otorisasi tertutup untuk pelaksana ----------------------
create or replace function kpi_role_ok() returns boolean language sql stable set search_path = public as $$ select auth.uid() is null or coalesce(my_role() in ('team_leader','head_geodetic','executive','admin'), false) $$;
do $$ declare v text; s text; begin
  foreach v in array array['v_productivity_30d','v_team_productivity_30d','v_approval_latency','v_kpi_person_month','v_kpi_section_head','v_kpi_activity'] loop
    if to_regclass(v) is null then continue; end if; s := rtrim(trim(pg_get_viewdef(v::regclass)), ';');
    if s not like '%kpi_role_ok%' then execute format('create or replace view %I with (security_invoker = true) as select * from (%s) q where kpi_role_ok()', v, s); end if;
  end loop; end $$;
do $$ begin
  drop policy if exists alerts_read on alerts;
  create policy alerts_read on alerts for select to authenticated using (is_all_region() or responsible_id = auth.uid()
    or (region_id is not null and region_id = my_region() and (not has_role('data_processor') or rule_code in ('A04_QAQC_FAIL','A08_CALIBRATION_DUE','A09_COVERAGE_GAP','A10_JOB_FAILED','A11_TERRAIN_ANOMALY','A12_EQUIP_UNUSABLE_USED','A14_HANDOVER_WAITING','A15_PROCESSING_OVERDUE'))));
end $$;

-- F. Hak akses & pembaruan langsung ------------------------------------
do $$ declare t text; f text; begin
  foreach t in array array['ref_area','location_scope','equipment_usage'] loop
    execute format('alter table %I enable row level security', t); execute format('revoke all on %I from anon, authenticated', t); execute format('grant select on %I to authenticated', t);
    execute format('drop policy if exists %I on %I', t || '_read', t);
  end loop;
  create policy ref_area_read on ref_area for select to authenticated using (my_role() is not null);
  create policy location_scope_read on location_scope for select to authenticated using (my_role() is not null);
  create policy equipment_usage_read on equipment_usage for select to authenticated using (exists (select 1 from equipment e where e.id = equipment_id and can_see_region(e.region_id)));
  drop policy if exists ref_location_write on ref_location;
  create policy ref_location_write on ref_location for all to authenticated using (is_section_head()) with check (is_section_head());
  foreach t in array array['location_scope','equipment_usage'] loop
    execute format('drop trigger if exists trg_audit on %I', t); execute format('create trigger trg_audit after insert or update or delete on %I for each row execute function audit_trigger()', t);
    if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then begin execute format('alter publication supabase_realtime add table %I', t); exception when duplicate_object then null; end; end if;
  end loop;
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then foreach t in array array['assignments','data_handovers','processing_jobs','personnel','processing_reports'] loop
    begin execute format('alter publication supabase_realtime add table %I', t); exception when duplicate_object then null; end; end loop; end if;
  revoke all on v_equipment_usage from anon; grant select on v_equipment_usage to authenticated;
  foreach f in array array['job_scope_guard()','location_processor(uuid)','scope_defined(uuid)'] loop execute 'revoke execute on function ' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['my_personnel()','my_scope()','set_scope(uuid,text,uuid[])','import_scope(jsonb,jsonb)','merge_location(uuid,uuid)','can_manage_equipment(uuid)','equipment_out(uuid,uuid,uuid,text)','equipment_in(uuid,text,text)','kpi_role_ok()'] loop
    execute 'revoke execute on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop;
end $$;
