-- =====================================================================
-- LGIP v0.4.3 — PENGUATAN SETELAH PEMASANGAN (jalankan setelah 08_v041.sql)
-- Aman dijalankan ulang.
-- =====================================================================

-- ---------------------------------------------------------------------
-- A. Tabel sistem koordinat PostGIS: hanya baca untuk aplikasi
--    (milik supabase_admin, RLS tidak bisa diaktifkan → dijaga trigger)
-- ---------------------------------------------------------------------
create or replace function guard_srs() returns trigger language plpgsql set search_path = public as $$
begin
  if current_user in ('anon','authenticated') then
    raise exception 'spatial_ref_sys hanya dapat dibaca.' using errcode = '42501';
  end if;
  return null;
end $$;
do $$ begin
  if not exists (select 1 from pg_trigger where tgname = 'trg_guard_srs' and tgrelid = 'public.spatial_ref_sys'::regclass) then
    create trigger trg_guard_srs before insert or update or delete on public.spatial_ref_sys
      for each statement execute function guard_srs();
  end if;
end $$;

-- ---------------------------------------------------------------------
-- B. Admin: tidak bisa diturunkan Section Head, admin terakhir dilindungi,
--    dan "admin pertama" hanya sekali
-- ---------------------------------------------------------------------
create or replace function guard_profile() returns trigger
language plpgsql set search_path = public as $$
declare v_access boolean := new.role is distinct from old.role or new.active is distinct from old.active
                         or new.region_id is distinct from old.region_id;
begin
  if current_setting('lgip.bypass_guard', true) = 'on' or auth.uid() is null then return new; end if;
  if v_access and not coalesce(has_role('admin','team_leader'), false) then
    raise exception 'Hanya admin / Section Head yang dapat mengubah peran, regional, atau status aktif.';
  end if;
  if new.email is distinct from old.email and not coalesce(has_role('admin','team_leader'), false) then
    raise exception 'Email akun diubah oleh admin / Section Head.';
  end if;
  if new.role = 'admin' and old.role <> 'admin' and not coalesce(has_role('admin'), false) then
    raise exception 'Hanya admin yang dapat memberi peran admin.';
  end if;
  if old.role = 'admin' and v_access and not coalesce(has_role('admin'), false) then
    raise exception 'Akun admin hanya dapat diubah oleh admin.';
  end if;
  if old.role = 'admin' and old.active and (new.role <> 'admin' or not new.active)
     and not exists (select 1 from profiles where role = 'admin' and active and id <> old.id) then
    raise exception 'Ini satu-satunya admin aktif. Tetapkan admin lain terlebih dahulu.';
  end if;
  return new;
end $$;

create or replace function claim_first_admin() returns text
language plpgsql security definer set search_path = public as $$
begin
  perform pg_advisory_xact_lock(724301);
  if auth.uid() is null then raise exception 'Belum masuk.'; end if;
  if exists (select 1 from profiles where role = 'admin') then
    return 'Sudah ada admin. Minta admin mengaktifkan akun Anda.';
  end if;
  perform set_config('lgip.bypass_guard', 'on', true);
  update profiles set role = 'admin', active = true where id = auth.uid();
  perform set_config('lgip.bypass_guard', 'off', true);
  return 'Akun Anda sekarang admin.';
end $$;

-- ---------------------------------------------------------------------
-- C. Personel ↔ akun ↔ pemegang alat selalu selaras
-- ---------------------------------------------------------------------
create or replace function personnel_autolink() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.profile_id is null and coalesce(trim(new.email), '') <> '' then
    select p.id into new.profile_id from profiles p
     where lower(p.email) = lower(trim(new.email))
       and not exists (select 1 from personnel x where x.profile_id = p.id and x.id <> new.id) limit 1;
  end if;
  if new.profile_id is not null then
    select coalesce(p.region_id, new.region_id),
           case when p.role = 'admin' then coalesce(new.position, 'team_leader') else p.role::text end
      into new.region_id, new.position from profiles p where p.id = new.profile_id and p.active;
    if not found then
      -- akun belum aktif: tim & jabatan di register dibiarkan
      select x.region_id, x.position into new.region_id, new.position from personnel x where x.id = new.id;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists trg_personnel_from_profile on personnel;
drop trigger if exists trg_personnel_autolink on personnel;
create trigger trg_personnel_autolink before insert or update of email, profile_id on personnel
  for each row execute function personnel_autolink();

create or replace function track_team_change() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.role is distinct from old.role or new.region_id is distinct from old.region_id or new.active is distinct from old.active then
    insert into team_changes (profile_id, old_role, new_role, old_region, new_region, old_active, new_active, changed_by)
    values (new.id, old.role, new.role, old.region_id, new.region_id, old.active, new.active, auth.uid());
    update personnel set region_id = coalesce(new.region_id, region_id), active = new.active,
           position = case when new.role = 'admin' then coalesce(position, 'team_leader') else new.role::text end
     where profile_id = new.id;
  end if;
  return new;
end $$;

-- equipment.holder_id (akun) mengikuti holder_personnel_id (register) → alert kalibrasi punya PIC
create or replace function equipment_holder_sync() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.holder_id := (select profile_id from personnel where id = new.holder_personnel_id);
  return new;
end $$;
drop trigger if exists trg_equipment_holder on equipment;
create trigger trg_equipment_holder before insert or update of holder_personnel_id on equipment
  for each row execute function equipment_holder_sync();
create or replace function personnel_holder_sync() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.profile_id is distinct from old.profile_id then
    update equipment set holder_id = new.profile_id where holder_personnel_id = new.id;
  end if;
  return null;
end $$;
drop trigger if exists trg_personnel_holder on personnel;
create trigger trg_personnel_holder after update on personnel for each row execute function personnel_holder_sync();
update equipment e set holder_id = p.profile_id from personnel p
 where p.id = e.holder_personnel_id and e.holder_id is distinct from p.profile_id;

-- alert yang sudah terbuka ikut memperoleh judul & PIC terbaru
create or replace function upsert_alert(p_rule text, p_key text, p_entity_type text, p_entity uuid,
  p_project uuid, p_region smallint, p_resp uuid, p_title text, p_detail text, p_reco text)
returns void language plpgsql security definer set search_path = public as $$
declare v_sev severity;
begin
  select severity into v_sev from alert_rules where code = p_rule and active;
  if v_sev is null then return; end if;
  insert into alerts (rule_code, severity, dedup_key, entity_type, entity_id, project_id, region_id,
                      responsible_id, title, detail, recommendation)
  values (p_rule, v_sev, p_key, p_entity_type, p_entity, p_project, p_region, p_resp, p_title, p_detail, p_reco)
  on conflict (dedup_key) where status <> 'resolved'
  do update set last_seen_at = now(), detail = excluded.detail, title = excluded.title,
                responsible_id = coalesce(excluded.responsible_id, alerts.responsible_id);
end $$;

-- ---------------------------------------------------------------------
-- D. Audit: abaikan perubahan yang hanya "denyut" (pemindaian alert tiap
--    15 menit, progres worker) agar database tidak penuh
-- ---------------------------------------------------------------------
create or replace function audit_trigger() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_row jsonb; v_old jsonb; v_new jsonb; v_noise text[] := array['last_seen_at','updated_at'];
begin
  if tg_op in ('UPDATE','DELETE') then v_old := to_jsonb(old) - array['geom','boundary','area','extent']; end if;
  if tg_op in ('INSERT','UPDATE') then v_new := to_jsonb(new) - array['geom','boundary','area','extent']; end if;
  if tg_table_name = 'processing_jobs' then v_noise := v_noise || array['progress','message','log']; end if;
  if tg_op = 'UPDATE' and (v_old - v_noise) = (v_new - v_noise)
     and (to_jsonb(old) - v_noise) = (to_jsonb(new) - v_noise) then
    return new;
  end if;
  v_row := coalesce(v_new, v_old);
  insert into audit_log (table_name, row_id, action, old_data, new_data)
  values (tg_table_name, coalesce(v_row->>'id', v_row->>'key'), tg_op, v_old, v_new);
  return coalesce(new, old);
end $$;

-- ---------------------------------------------------------------------
-- E. Pemeliharaan otomatis (ikut pemindaian 15 menit)
-- ---------------------------------------------------------------------
create or replace function generate_alerts_ext_v043() returns void
language plpgsql security definer set search_path = public as $$
begin
  -- worker terputus di tengah jalan: batas kerja worker 60 menit
  update processing_jobs set
     status      = case when attempts >= 3 then 'failed' else 'queued' end,
     finished_at = case when attempts >= 3 then now() end,
     progress    = 0,
     message     = case when attempts >= 3 then 'Worker terputus 3 kali — periksa ukuran data / log' else 'Worker terputus — diantrekan ulang otomatis' end
   where status = 'running' and started_at < now() - interval '90 minutes';
  if to_regclass('cron.job_run_details') is not null then
    begin execute 'delete from cron.job_run_details where end_time < now() - interval ''14 days''';
    exception when others then null; end;
  end if;
end $$;

-- ---------------------------------------------------------------------
-- F. Ringkasan eksekutif: proyek wadah "-RUTIN" bukan proyek
-- ---------------------------------------------------------------------
create or replace view v_cc_overview with (security_invoker = true) as
select
  (select count(*) from projects where status = 'active' and code not like '%-RUTIN') as active_projects,
  (select count(*) from projects where status = 'completed' and code not like '%-RUTIN') as completed_projects,
  (select count(*) from assignments where status in ('planned','in_progress','submitted','returned')) as ongoing_assignments,
  (select count(*) from assignments a join projects pj on pj.id = a.project_id where a.status in ('planned','in_progress','returned') and a.due_date < region_today(pj.region_id)) as delayed_assignments,
  (select round(avg(progress_pct),1) from v_project_health where status = 'active' and code not like '%-RUTIN') as overall_progress_pct,
  (select round(avg(score),1) from (select distinct on (file_id) score from qaqc_runs
      where run_at > now() - interval '90 days' order by file_id, run_at desc) s) as data_quality_index,
  (select count(*) from alerts where status <> 'resolved' and severity = 'critical') as alerts_critical,
  (select count(*) from alerts where status <> 'resolved' and severity = 'warning') as alerts_warning,
  (select count(*) from alerts where status = 'escalated') as alerts_escalated,
  (select count(*) from field_reports where report_date = (now() at time zone 'Asia/Jakarta')::date) as reports_today,
  (select count(distinct user_id) from field_checkins where kind = 'check_in' and at > now() - interval '14 hours'
      and not exists (select 1 from field_checkins o where o.user_id = field_checkins.user_id and o.kind='check_out' and o.at > field_checkins.at)) as surveyors_in_field,
  now() as generated_at;

-- ---------------------------------------------------------------------
-- G. RLS cepat untuk tabel besar: hak akses dihitung per proyek, bukan per titik
-- ---------------------------------------------------------------------
drop policy if exists points_read on survey_points;
create policy points_read on survey_points for select to authenticated
  using (project_id in (select p.id from projects p where can_see_region(p.region_id)));
drop policy if exists contours_read on contours;
create policy contours_read on contours for select to authenticated using (surface_id in (select s.id from surfaces s));
drop policy if exists anomalies_read on terrain_anomalies;
create policy anomalies_read on terrain_anomalies for select to authenticated using (surface_id in (select s.id from surfaces s));
drop policy if exists features_read on spatial_features;
create policy features_read on spatial_features for select to authenticated using (layer_id in (select l.id from spatial_layers l));

-- ---------------------------------------------------------------------
-- H. Hak akses minimum
-- ---------------------------------------------------------------------
do $$
declare r record; v_auth boolean;
begin
  -- tanpa login: tidak ada akses tabel sama sekali (sebelumnya hanya ditahan RLS)
  for r in select c.oid::regclass as t, c.relkind from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'public' and c.relkind in ('r','v','m','p') and pg_get_userbyid(c.relowner) = current_user loop
    execute format('revoke all on %s from anon', r.t);
    execute format('revoke truncate, references, trigger on %s from authenticated', r.t);
  end loop;
  for r in select p.oid, p.oid::regprocedure as f, p.prorettype = 'trigger'::regtype as is_trg, p.proconfig from pg_proc p
             join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.prokind = 'f' and pg_get_userbyid(p.proowner) = current_user
              and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e') loop
    v_auth := has_function_privilege('authenticated', r.oid, 'execute') and not r.is_trg;
    execute format('revoke execute on function %s from public, anon, authenticated', r.f);
    if v_auth then execute format('grant execute on function %s to authenticated', r.f); end if;
    if r.proconfig is null then execute format('alter function %s set search_path = public', r.f); end if;
  end loop;
end $$;
do $$ declare f text; begin
  foreach f in array array['generate_alerts_ext_v043()','upsert_alert(text,text,text,uuid,uuid,smallint,uuid,text,text,text)'] loop
    execute 'revoke execute on function ' || f || ' from public, anon, authenticated';
  end loop;
end $$;
alter default privileges in schema public revoke all on tables from anon;
alter default privileges in schema public revoke all on sequences from anon;
alter default privileges in schema public revoke execute on functions from anon;
