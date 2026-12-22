-- =====================================================================
-- LGIP v0.5.1 — DATA PROCESSING HANYA MELIHAT WILAYAH KERJANYA
--   Proyek yang terlihat oleh Data Processing: blok yang ia pegang, wadah lintas blok timnya, dan job/kiriman yang ditujukan kepadanya.
--   Section Head & pimpinan tidak berubah. PIC Surveyor & asisten tidak berubah (hanya memakai aplikasi Android).
-- Jalankan setelah 16_v050.sql. Aman dijalankan ulang.
-- =====================================================================
create or replace function dp_projects() returns setof uuid language sql stable security definer set search_path = public as $$
  with me as (select my_personnel() p, my_region() r)
  select l.project_id from ref_location l join location_scope s on s.location_id = l.id and s.duty = 'dp' join me on s.personnel_id = me.p where l.project_id is not null
  union select l.project_id from ref_location l join me on l.region_id = me.r where l.kind = 'umum' and l.project_id is not null
  union select project_id from assignments where assigned_to = auth.uid() or auth.uid() = any(team_member_ids)
  union select project_id from data_handovers where to_user = auth.uid()
  union select x.id from projects x join me on x.region_id = me.r   -- proyek lama timnya yang tidak punya blok
    where not exists (select 1 from ref_location l where l.project_id = x.id) $$;
create or replace function visible_projects() returns setof uuid language sql stable security definer set search_path = public as $$
  select dp_projects() where my_role() = 'data_processor'
  union all select id from projects where my_role() is distinct from 'data_processor' and can_see_region(region_id) $$;
create or replace function can_see_project(p uuid) returns boolean language sql stable security definer set search_path = public as $$
  select case when my_role() = 'data_processor' then p in (select dp_projects()) else can_see_region(project_region(p)) or on_project_team(p) end $$;

create or replace function dp_blocks() returns setof uuid language sql stable security definer set search_path = public as $$ select location_id from location_scope where personnel_id = my_personnel() and duty = 'dp' $$;
create or replace function dp_sees_job(a uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from assignments s where s.id = a and s.project_id in (select dp_projects())) $$;
create or replace function can_see_assignment(a uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from assignments s where s.id = a and (s.assigned_to = auth.uid() or auth.uid() = any(s.team_member_ids)
    or (my_role() = 'data_processor' and dp_sees_job(a)) or (not is_field_role() and my_role() <> 'data_processor' and can_see_region(project_region(s.project_id))))) $$;
create or replace function layer_visible(l uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from spatial_layers s where s.id = l and (case when s.project_id is not null then s.project_id in (select visible_projects()) when s.region_id is not null then can_see_region(s.region_id) else my_role() is not null end)) $$;
create or replace function dp_sees_user(u uuid) returns boolean language sql stable security definer set search_path = public as $$   -- check-in tanpa job: hanya anggota timnya
  select user_region(u) = my_region() $$;

do $$ declare r record; f text; begin
  drop policy if exists projects_read on projects;
  create policy projects_read on projects for select to authenticated using (case when has_role('data_processor') then id in (select dp_projects()) else can_see_region(region_id) end or on_project_team(id));
  for r in select * from (values ('milestones','milestones_read'),('project_members','members_read'),('processing_jobs','jobs_read'),('processing_runs','runs_read'),('qaqc_runs','qruns_read'),('qfield_imports','qim_read'),
      ('surfaces','surfaces_read'),('surface_comparisons','cmp_read'),('survey_points','points_read'),('deliverables','deliv_read')) v(t, p) loop
    execute format('drop policy if exists %I on %I', r.p, r.t); execute format('create policy %I on %I for select to authenticated using (project_id in (select visible_projects()))', r.p, r.t); end loop;
  drop policy if exists analysis_read on analysis_runs; create policy analysis_read on analysis_runs for select to authenticated using (run_by = auth.uid() or (project_id is null and not has_role('data_processor')) or project_id in (select visible_projects()));
  drop policy if exists files_read on survey_files; create policy files_read on survey_files for select to authenticated using (project_id in (select visible_projects()) or (not has_role('data_processor') and on_project_team(project_id)));
  drop policy if exists runs_write on processing_runs; create policy runs_write on processing_runs for all to authenticated using (can_process() and project_id in (select visible_projects())) with check (can_process() and project_id in (select visible_projects()));
  drop policy if exists files_update on survey_files; create policy files_update on survey_files for update to authenticated using (can_process() and project_id in (select visible_projects())) with check (can_process() and project_id in (select visible_projects()));
  drop policy if exists points_insert on survey_points; create policy points_insert on survey_points for insert to authenticated with check (can_see_project(project_id) and (can_process() or (stage = 'raw' and my_role() is not null and my_role() <> 'executive')));
  drop policy if exists deliv_insert on deliverables; create policy deliv_insert on deliverables for insert to authenticated with check (has_role('data_processor','team_leader','head_geodetic','admin') and status in ('draft','submitted') and can_see_project(project_id));
  drop policy if exists analysis_insert on analysis_runs; create policy analysis_insert on analysis_runs for insert to authenticated with check (my_role() is not null and (project_id is null or can_see_project(project_id)));

  drop policy if exists ho_read on data_handovers; create policy ho_read on data_handovers for select to authenticated using (from_user = auth.uid() or to_user = auth.uid() or is_all_region()
    or (has_role('data_processor') and project_id in (select visible_projects())) or (is_field_role() and can_see_assignment(assignment_id)));
  drop policy if exists pr_read on processing_reports; create policy pr_read on processing_reports for select to authenticated using (submitted_by = auth.uid() or is_all_region()
    or (has_role('data_processor') and project_id in (select visible_projects())) or (is_field_role() and assignment_id is not null and can_see_assignment(assignment_id)));
  drop policy if exists reports_read on field_reports; create policy reports_read on field_reports for select to authenticated using (user_id = auth.uid() or is_all_region() or (has_role('data_processor') and dp_sees_job(assignment_id)));
  drop policy if exists checkins_read on field_checkins; create policy checkins_read on field_checkins for select to authenticated using (user_id = auth.uid() or is_all_region()
    or (has_role('data_processor') and case when assignment_id is null then dp_sees_user(user_id) else dp_sees_job(assignment_id) end));
  drop policy if exists dpd_read on dp_daily_reports; create policy dpd_read on dp_daily_reports for select to authenticated using (user_id = auth.uid() or is_all_region());
  drop policy if exists cr_read on change_requests; create policy cr_read on change_requests for select to authenticated using (requested_by = auth.uid() or has_role('team_leader','head_geodetic','admin'));
  drop policy if exists wo_read on work_orders; create policy wo_read on work_orders for select to authenticated using (case when has_role('data_processor') then project_id in (select visible_projects()) else can_see_region(region_id) end
    or exists (select 1 from assignments a where a.work_order_id = work_orders.id and can_see_assignment(a.id)));
  drop policy if exists approvals_read on approvals; create policy approvals_read on approvals for select to authenticated using (my_role() is not null and (not has_role('data_processor') or decided_by = auth.uid() or entity_id in (select id from assignments)
    or entity_id in (select id from processing_reports) or entity_id in (select id from field_reports) or entity_id in (select id from survey_files) or entity_id in (select id from dp_daily_reports) or entity_id in (select id from change_requests) or entity_id in (select id from deliverables)));
  drop policy if exists location_scope_read on location_scope; create policy location_scope_read on location_scope for select to authenticated using (my_role() is not null and (not has_role('data_processor')
    or location_id in (select dp_blocks())));
  drop policy if exists alerts_read on alerts;
  create policy alerts_read on alerts for select to authenticated using (is_all_region() or responsible_id = auth.uid() or case when has_role('data_processor')
    then rule_code in ('A04_QAQC_FAIL','A08_CALIBRATION_DUE','A09_COVERAGE_GAP','A10_JOB_FAILED','A11_TERRAIN_ANOMALY','A12_EQUIP_UNUSABLE_USED','A14_HANDOVER_WAITING','A15_PROCESSING_OVERDUE') and case when project_id is null then region_id = my_region() else project_id in (select visible_projects()) end
    else region_id is not null and region_id = my_region() end);
  -- RPC yang memeriksa regional kini memeriksa proyek
  for r in select p.oid, pg_get_functiondef(p.oid) d from pg_proc p where pronamespace = 'public'::regnamespace and proname in ('create_processed_version','enqueue_job','handover_receive','handover_return','propose_job','run_qaqc','alert_act') loop
    f := replace(replace(replace(replace(r.d, 'can_see_region(project_region(f.project_id))', 'can_see_project(f.project_id)'), 'can_see_region(project_region(p_project))', 'can_see_project(p_project)'),
      'project_region(h.project_id) = my_region()', 'can_see_project(h.project_id)'), 'not can_see_region(pr.region_id)', 'not can_see_project(pr.id)');
    if r.d not like '%dp_projects%' then f := replace(f, 'or a.region_id = my_region())', 'or case when my_role() = ''data_processor'' and a.project_id is not null then a.project_id in (select dp_projects()) else a.region_id = my_region() end)'); end if;
    if f <> r.d then execute f; end if; end loop;
end $$;

-- Berkas di Storage: Data Processing tidak bisa membuka berkas milik wilayah lain
create or replace function storage_foreign(p_name text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from survey_files f where f.storage_path = p_name and f.project_id not in (select dp_projects()))
      or exists (select 1 from field_photos x join field_reports r on r.id = x.report_id where x.storage_path = p_name and not dp_sees_job(r.assignment_id))
      or exists (select 1 from data_handovers h where p_name = any(h.photo_paths) and h.project_id not in (select dp_projects())) $$;
create index if not exists survey_files_path_idx on survey_files (storage_path);
create index if not exists field_photos_path_idx on field_photos (storage_path);
create index if not exists handovers_photos_idx on data_handovers using gin (photo_paths);
drop policy if exists lgip_obj_read on storage.objects;
create policy lgip_obj_read on storage.objects for select to authenticated using (bucket_id in ('raw-survey','field-photos','processed','deliverables','reference') and public.my_role() is not null
  and (not public.has_role('data_processor') or not public.storage_foreign(name)));
do $$ declare f text; begin
  foreach f in array array['dp_projects()','dp_blocks()','visible_projects()','can_see_project(uuid)','can_see_assignment(uuid)','dp_sees_job(uuid)','dp_sees_user(uuid)','layer_visible(uuid)','storage_foreign(text)'] loop
    execute 'revoke execute on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop; end $$;
