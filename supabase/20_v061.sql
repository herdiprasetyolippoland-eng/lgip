-- =====================================================================
-- LGIP v0.6.1 — TOLERANSI, KODE TAMBAHAN, DAN PENGETATAN HAK AKSES
--   A. Toleransi stake out, bouwplank, as-built, verifikasi: horizontal 1 cm, vertikal 2 cm
--   B. Kode titik FO, PLANK, PP                C. PIC & asisten: data teknis hanya job sendiri
--   D. Ubah data hanya di wilayah kerja        E. Berkas (storage)      F. Fungsi
-- Jalankan setelah 19_v060.sql. Aman dijalankan ulang.
-- =====================================================================

-- A. Toleransi (hanya mengisi yang masih kosong; ubah di Portal › Referensi Kerja) ----
update ref_job_type set tol_h_cm = 1, tol_v_cm = 2 where key in ('stake_out','bouwplank','as_built','verifikasi') and tol_h_cm is null and tol_v_cm is null;

-- B. Kode tambahan di luar MPD-SVY-STD-01, ditetapkan Section Head ------------------
insert into survey_code_dictionary (code, description, feature_class, geom_type, cad_layer, surface, attrs, example, sort, standard, active)
select v.c, v.d, n.feature_class, v.g, v.l, v.s, v.a, v.e, n.sort, 'Tambahan LGIP', true
from (values ('fo','Fiber optik (jalur kabel / penanda)','line','V-UTIL-FO','none','kd=kedalaman','fo1 b kd=0.8','kbt'),
             ('plank','Baliho / papan reklame','point','V-SITE-SIGN','none','jns=; ket=','plank ket=gerbang utama','pos'),
             ('pp','Parkir paralel (tepi)','line','V-ROAD-PARK','breakline','lbr=lebar (m)','pp1 b lbr=2.5','prk')) v(c, d, g, l, s, a, e, dekat)
join survey_code_dictionary n on n.code = v.dekat on conflict (code) do nothing;
insert into survey_code_alias (alias, code, attrs) values ('FIBER OPTIK','fo','{}'), ('FIBER OPTIC','fo','{}'), ('BALIHO','plank','{}'), ('PLANG','plank','{}'), ('PARKIR PARALEL','pp','{}') on conflict do nothing;

-- C. PIC & asisten: berkas, QA/QC, surface, antrean, produk, peringatan hanya dari job sendiri ----
create or replace function my_job(a uuid) returns boolean language sql stable security definer set search_path = public as $$ select not is_field_role() or (a is not null and can_see_assignment(a)) $$;
create or replace function field_files() returns setof uuid language sql stable security definer set search_path = public as $$
  select f.id from survey_files f where f.uploaded_by = auth.uid() or f.assignment_id in (select a.id from assignments a where a.assigned_to = auth.uid() or auth.uid() = any(a.team_member_ids)) $$;
do $$ declare r record; begin
  for r in select * from (values ('qaqc_runs','qruns_read'),('processing_jobs','jobs_read'),('processing_runs','runs_read'),('surfaces','surfaces_read'),('surface_comparisons','cmp_read'),('deliverables','deliv_read'),('qfield_packages','qpk_read')) v(t, p) loop
    execute format('drop policy if exists %I on %I', r.p, r.t);
    execute format('create policy %I on %I for select using (project_id in (select visible_projects()) and my_job(assignment_id))', r.p, r.t); end loop; end $$;
drop policy if exists files_read on survey_files;
create policy files_read on survey_files for select using (project_id in (select visible_projects()) and (not (select is_field_role()) or uploaded_by = auth.uid() or my_job(assignment_id)));
drop policy if exists points_read on survey_points;
create policy points_read on survey_points for select using (project_id in (select visible_projects()) and (not (select is_field_role()) or file_id in (select field_files())));
drop policy if exists qim_read on qfield_imports;
create policy qim_read on qfield_imports for select using (project_id in (select visible_projects()) and (not (select is_field_role()) or file_id in (select field_files())));
drop policy if exists analysis_read on analysis_runs;
create policy analysis_read on analysis_runs for select using (run_by = auth.uid() or (project_id is null and not is_scoped()) or (project_id in (select visible_projects()) and my_job(assignment_id)));
do $$ declare q text; begin select pg_get_expr(polqual, polrelid) into q from pg_policy where polname = 'alerts_read' and polrelid = 'alerts'::regclass;
  if q not like '%is_field_role%' then execute 'drop policy alerts_read on alerts';
    execute 'create policy alerts_read on alerts for select using (case when is_field_role() then responsible_id = auth.uid() or (entity_type = ''assignment'' and can_see_assignment(entity_id)) else ' || q || ' end)'; end if; end $$;
drop policy if exists wo_read on work_orders;
create policy wo_read on work_orders for select using (case when is_field_role() then false when is_scoped() then project_id in (select visible_projects()) or (project_id is null and region_id = my_region()) else can_see_region(region_id) end
  or exists (select 1 from assignments a where a.work_order_id = work_orders.id and can_see_assignment(a.id)));

-- akun nonaktif: semua tabel tertutup, termasuk data kirimannya sendiri (profil tetap terbaca untuk pesan "akun belum aktif")
do $$ declare t text; begin for t in select relname from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' and relrowsecurity and relname <> 'profiles' loop
  execute format('drop policy if exists akun_aktif on %I', t);
  execute format('create policy akun_aktif on %I as restrictive for all to authenticated using ((select my_role()) is not null) with check ((select my_role()) is not null)', t); end loop; end $$;

-- D. Ubah data hanya di wilayah kerja sendiri --------------------------------------
drop policy if exists points_insert on survey_points;
create policy points_insert on survey_points for insert with check (can_process() and project_id in (select visible_projects()));
drop policy if exists points_update on survey_points;
create policy points_update on survey_points for update using (can_process() and project_id in (select visible_projects())) with check (can_process() and project_id in (select visible_projects()));
drop policy if exists points_delete on survey_points;
create policy points_delete on survey_points for delete using (can_process() and project_id in (select visible_projects()));
drop policy if exists surfaces_update on surfaces;
create policy surfaces_update on surfaces for update using (can_process() and project_id in (select visible_projects())) with check (can_process() and project_id in (select visible_projects()));
drop policy if exists qissues_update on qaqc_issues;
create policy qissues_update on qaqc_issues for update using (can_process() and run_id in (select id from qaqc_runs)) with check (can_process() and run_id in (select id from qaqc_runs));
drop policy if exists deliv_update on deliverables;
create policy deliv_update on deliverables for update using (has_role('data_processor','team_leader','head_geodetic','admin') and project_id in (select visible_projects()))
  with check (project_id in (select visible_projects()) and (status <> 'approved' or has_role('head_geodetic','admin')));
drop policy if exists layers_write on spatial_layers;
create policy layers_write on spatial_layers for update using (has_role('data_processor','team_leader','head_geodetic','admin') and layer_visible(id))
  with check (has_role('team_leader','head_geodetic','admin') or (has_role('data_processor') and (project_id in (select visible_projects()) or (project_id is null and region_id = my_region()))));
-- kiriman: PIC atau surveyor job itu; asisten hanya bila menjadi PIC. Berkas hanya pada kiriman sendiri.
drop policy if exists ho_insert on data_handovers;
create policy ho_insert on data_handovers for insert with check (from_user = auth.uid() and can_see_assignment(assignment_id) and (has_role('surveyor','team_leader','admin')
  or (has_role('asisten_surveyor') and assignment_id in (select a.id from assignments a where a.assigned_to = auth.uid()))));
drop policy if exists files_insert on survey_files;
create policy files_insert on survey_files for insert with check (can_see_project(project_id) and my_role() <> 'executive' and (stage = 'raw' or can_process())
  and (not is_field_role() or handover_id in (select h.id from data_handovers h where h.from_user = auth.uid())));

-- E. Berkas: folder proyek di luar wilayah tertutup; PIC & asisten hanya berkas job sendiri ----
create or replace function storage_project(p_name text) returns uuid language sql immutable as $$ select case when split_part(p_name, '/', 1) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then split_part(p_name, '/', 1)::uuid end $$;
create or replace function storage_foreign(p_name text) returns boolean language sql stable security definer set search_path = public as $$
  select case when exists (select 1 from survey_files f where f.storage_path = p_name and f.uploaded_by = auth.uid()) or exists (select 1 from data_handovers h where p_name = any(h.photo_paths) and h.from_user = auth.uid()) then false else
      exists (select 1 from survey_files f where f.storage_path = p_name and (f.project_id not in (select visible_projects()) or not my_job(f.assignment_id)))
      or exists (select 1 from field_photos x join field_reports r on r.id = x.report_id where x.storage_path = p_name and r.user_id <> auth.uid() and not can_see_assignment(r.assignment_id))
      or exists (select 1 from data_handovers h where p_name = any(h.photo_paths) and (h.project_id not in (select visible_projects()) or not my_job(h.assignment_id)))
      or exists (select 1 from equipment_calibrations c join equipment e on e.id = c.equipment_id where c.certificate_path = p_name and not can_see_region(e.region_id))
      or (storage_project(p_name) is not null and (is_field_role() or storage_project(p_name) not in (select visible_projects()))
          and not exists (select 1 from survey_files f where f.storage_path = p_name) and not exists (select 1 from field_photos x where x.storage_path = p_name) and not exists (select 1 from data_handovers h where p_name = any(h.photo_paths))) end $$;
do $$ begin
  -- pemilik selalu bisa membaca unggahannya: berkas baru belum tercatat di job saat diunggah dari HP
  drop policy if exists lgip_obj_read on storage.objects;
  create policy lgip_obj_read on storage.objects for select to authenticated using (bucket_id in ('raw-survey','field-photos','processed','deliverables','reference') and my_role() is not null
    and (not is_scoped() or owner = auth.uid() or not storage_foreign(name)));
  drop policy if exists lgip_obj_insert on storage.objects;
  create policy lgip_obj_insert on storage.objects for insert to authenticated with check (my_role() is not null and my_role() <> 'executive' and (
    (bucket_id in ('raw-survey','field-photos') and (not has_role('data_processor') or storage_project(name) in (select visible_projects())))
    or (bucket_id in ('processed','deliverables') and has_role('data_processor','team_leader','head_geodetic','admin') and (not has_role('data_processor') or storage_project(name) in (select visible_projects())))));
  drop policy if exists lgip_obj_update on storage.objects;
  create policy lgip_obj_update on storage.objects for update to authenticated using (bucket_id in ('processed','deliverables') and (has_role('team_leader','admin') or (has_role('data_processor') and not storage_foreign(name))));
end $$;

-- F. Fungsi --------------------------------------------------------------------------
create or replace function on_leave(u uuid, d date) returns boolean language sql stable security definer set search_path = public as $$
  select case when auth.uid() is null or not is_scoped() or u = auth.uid() then exists (select 1 from leaves l where l.profile_id = u and d between l.start_date and l.end_date) else false end $$;
do $$ declare s text; begin
  s := pg_get_functiondef('cancel_job(uuid)'::regprocedure); if s not like '%visible_projects%' then
    execute replace(s, 'if not can_process() then raise exception ''Tidak berwenang''; end if;', 'if not can_process() or not exists (select 1 from processing_jobs where id = p_job and project_id in (select visible_projects())) then raise exception ''Tidak berwenang''; end if;'); end if;
  s := pg_get_functiondef('project_coverage(uuid,numeric)'::regprocedure); if s not like '%can_see_project%' then
    execute replace(s, 'where id = p_project and boundary is not null', 'where id = p_project and boundary is not null and (auth.uid() is null or can_see_project(p_project))'); end if; end $$;
do $$ declare f text; begin foreach f in array array['my_job(uuid)','field_files()','storage_project(text)'] loop
  execute 'revoke execute on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop; end $$;
notify pgrst, 'reload schema';
