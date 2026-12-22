-- =====================================================================
-- LGIP v0.5.2 — WILAYAH KERJA DI ANDROID, TIM KWC → LKC, KODE JOB BARU
--   A. Data yang terbaca di Android mengikuti wilayah kerja (PIC Surveyor, asisten, Data Processing)
--   B. Kode tim KWC menjadi LKC (tim, proyek, alert, notifikasi). ID instrumen (INS-KWC-…) tidak diubah.
--   C. Kode job: <WILAYAH>-<PROYEK>-<KLASIFIKASI>-<OBJEK>-<TTBBHH>-<urut>; kode lama tersimpan di job_code_lama
-- Jalankan setelah 17_v051.sql. Aman dijalankan ulang.
-- =====================================================================

-- A. Akses lapangan ----------------------------------------------------
-- Tim lapangan: proyek timnya, blok lintas tim yang ditetapkan Section Head kepadanya, dan proyek dari job yang ditugaskan
create or replace function field_projects() returns setof uuid language sql stable security definer set search_path = public as $$
  select id from projects where region_id = my_region()
  union select l.project_id from ref_location l join location_scope s on s.location_id = l.id where s.personnel_id = my_personnel() and l.project_id is not null
  union select project_id from assignments where assigned_to = auth.uid() or auth.uid() = any(team_member_ids) $$;
create or replace function is_scoped() returns boolean language sql stable security definer set search_path = public as $$ select coalesce(my_role() in ('surveyor','asisten_surveyor','data_processor'), false) $$;
create or replace function visible_projects() returns setof uuid language sql stable security definer set search_path = public as $$
  select dp_projects() where my_role() = 'data_processor'
  union all select field_projects() where my_role() in ('surveyor','asisten_surveyor')
  union all select id from projects where not is_scoped() and can_see_region(region_id) $$;
create or replace function can_see_project(p uuid) returns boolean language sql stable security definer set search_path = public as $$ select p in (select visible_projects()) $$;

-- blok yang tampil: milik timnya, yang ditetapkan kepadanya, dan lokasi job yang terlihat olehnya
create or replace function visible_locations() returns setof uuid language sql stable security definer set search_path = public as $$
  select l.id from ref_location l where l.region_id = my_region() and (my_role() <> 'data_processor' or l.kind = 'umum' or not scope_defined(my_personnel()))
  union select location_id from location_scope where personnel_id = my_personnel()
  union select a.location_id from assignments a where a.location_id is not null and can_see_assignment(a.id) $$;
-- orang yang tampil: timnya, pimpinan, rekan pada job yang terlihat, serta pemegang blok yang terlihat
create or replace function visible_people() returns setof uuid language sql stable security definer set search_path = public as $$
  with j as (select * from assignments a where can_see_assignment(a.id))
  select id from profiles where region_id = my_region() or region_id is null or role in ('team_leader','admin','head_geodetic','executive')
  union select assigned_to from j where assigned_to is not null union select unnest(team_member_ids) from j
  union select h.from_user from data_handovers h where h.to_user = auth.uid() or h.assignment_id in (select id from j)
  union select h.to_user from data_handovers h where h.from_user = auth.uid() or h.assignment_id in (select id from j)
  union select p.profile_id from location_scope s join personnel p on p.id = s.personnel_id where p.profile_id is not null
    and s.location_id in (select location_id from location_scope where personnel_id = my_personnel()) $$;

do $$ begin
  drop policy if exists projects_read on projects; create policy projects_read on projects for select to authenticated using (id in (select visible_projects()));
  drop policy if exists files_read on survey_files; create policy files_read on survey_files for select to authenticated using (project_id in (select visible_projects()));
  drop policy if exists analysis_read on analysis_runs; create policy analysis_read on analysis_runs for select to authenticated using (run_by = auth.uid() or (project_id is null and not is_scoped()) or project_id in (select visible_projects()));
  drop policy if exists ref_location_read on ref_location; create policy ref_location_read on ref_location for select to authenticated using (my_role() is not null and (not is_scoped() or id in (select visible_locations())));
  drop policy if exists ref_area_read on ref_area; create policy ref_area_read on ref_area for select to authenticated using (my_role() is not null and (not is_scoped() or code in (select area_code from ref_location)));
  drop policy if exists location_scope_read on location_scope; create policy location_scope_read on location_scope for select to authenticated using (my_role() is not null and (not is_scoped()
    or personnel_id = my_personnel() or case when has_role('data_processor') then location_id in (select dp_blocks()) else location_id in (select visible_locations()) end));
  drop policy if exists profiles_read on profiles; create policy profiles_read on profiles for select to authenticated using (id = auth.uid() or (my_role() is not null and (not is_scoped() or id in (select visible_people()))));
  drop policy if exists personnel_read on personnel; create policy personnel_read on personnel for select to authenticated using (my_role() is not null and (not is_scoped() or region_id is null or region_id = my_region() or position = 'team_leader'
    or profile_id = auth.uid() or profile_id in (select visible_people())));
  drop policy if exists wo_read on work_orders; create policy wo_read on work_orders for select to authenticated using (case when is_scoped() then project_id in (select visible_projects()) or (project_id is null and region_id = my_region()) else can_see_region(region_id) end
    or exists (select 1 from assignments a where a.work_order_id = work_orders.id and can_see_assignment(a.id)));
  drop policy if exists alerts_read on alerts;
  create policy alerts_read on alerts for select to authenticated using (is_all_region() or responsible_id = auth.uid() or case when has_role('data_processor')
    then rule_code in ('A04_QAQC_FAIL','A08_CALIBRATION_DUE','A09_COVERAGE_GAP','A10_JOB_FAILED','A11_TERRAIN_ANOMALY','A12_EQUIP_UNUSABLE_USED','A14_HANDOVER_WAITING','A15_PROCESSING_OVERDUE') and case when project_id is null then region_id = my_region() else project_id in (select visible_projects()) end
    else case when project_id is null then region_id = my_region() else project_id in (select visible_projects()) end end);
  drop policy if exists approvals_read on approvals; create policy approvals_read on approvals for select to authenticated using (my_role() is not null and (not is_scoped() or decided_by = auth.uid() or entity_id in (select id from assignments)
    or entity_id in (select id from processing_reports) or entity_id in (select id from field_reports) or entity_id in (select id from survey_files) or entity_id in (select id from dp_daily_reports) or entity_id in (select id from change_requests) or entity_id in (select id from deliverables)));
end $$;

create or replace function storage_foreign(p_name text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from survey_files f where f.storage_path = p_name and f.project_id not in (select visible_projects()))
      or exists (select 1 from field_photos x join field_reports r on r.id = x.report_id where x.storage_path = p_name and r.user_id <> auth.uid() and not can_see_assignment(r.assignment_id))
      or exists (select 1 from data_handovers h where p_name = any(h.photo_paths) and h.from_user <> auth.uid() and h.project_id not in (select visible_projects())) $$;
drop policy if exists lgip_obj_read on storage.objects;
create policy lgip_obj_read on storage.objects for select to authenticated using (bucket_id in ('raw-survey','field-photos','processed','deliverables','reference') and public.my_role() is not null
  and (not public.is_scoped() or not public.storage_foreign(name)));

-- usulan job: blok baku di luar wilayahnya ditolak, juga selama pembagian blok belum diisi
do $$ declare s text := pg_get_functiondef('job_scope_guard()'::regprocedure); begin if s not like '%visible_locations%' then
  execute replace(s, 'if l.status = ''baku'' and scope_defined(p) and not exists (select 1 from location_scope where location_id = l.id and personnel_id = p) then',
    'if l.status = ''baku'' and (case when scope_defined(p) then not exists (select 1 from location_scope where location_id = l.id and personnel_id = p) else l.id not in (select visible_locations()) end) then'); end if; end $$;
do $$ declare f text; begin foreach f in array array['field_projects()','is_scoped()','visible_projects()','can_see_project(uuid)','visible_locations()','visible_people()','storage_foreign(text)'] loop
  execute 'revoke execute on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop; end $$;

-- B. KWC → LKC ---------------------------------------------------------
do $$ begin
  if exists (select 1 from regions where code = 'KWC') then
    perform set_config('lgip.bypass_guard', 'on', true);
    -- kawasan Lippo Karawaci Central semula berkode LKC; diganti agar tidak sama dengan kode tim
    if exists (select 1 from ref_area where code = 'LKC') then
      insert into ref_area (code, name, region_id, sort) select 'LKCT', name, region_id, sort from ref_area where code = 'LKC' on conflict do nothing;
      update ref_location set area_code = 'LKCT' where area_code = 'LKC'; delete from ref_area where code = 'LKC'; end if;
    update regions set code = 'LKC' where code = 'KWC';
    update projects set code = 'LKC' || substr(code, 4) where code like 'KWC-%';
    update ref_location set name = 'Lintas blok LKC' where code = 'LINTAS' and name = 'Lintas blok KWC';
    perform set_config('lgip.bypass_guard', 'off', true);
  end if; end $$;

-- C. Kode job ----------------------------------------------------------
alter table assignments add column if not exists job_code_lama text;
create index if not exists assignments_job_code_lama_idx on assignments (job_code_lama);
-- objek → maksimum 12 huruf/angka: "KAV K6-11" → KAVK611, "Batas lahan Summarecon" → BATASLAHAN
create or replace function job_object_code(p text) returns text language plpgsql immutable set search_path = public as $$
declare w text; o text := ''; f text := regexp_replace(regexp_replace(regexp_replace(upper(coalesce(p, '')), '\mKAVLING\M', 'KAV', 'g'), '\mBLOK\M', 'BLK', 'g'), '[^A-Z0-9]+', ' ', 'g'); begin
  if length(replace(f, ' ', '')) between 1 and 12 then return replace(f, ' ', ''); end if;
  foreach w in array regexp_split_to_array(trim(f), '\s+') loop if w !~ '[0-9]' then w := left(w, 5); end if; exit when o <> '' and length(o || w) > 12; o := o || left(w, 12); end loop;
  return coalesce(nullif(o, ''), 'UMUM'); end $$;
create or replace function job_make_code(a assignments, p_old text default null) returns text language plpgsql security definer set search_path = public as $$
declare v_reg smallint; v_rc text; v_loc text; v_t text; v_d text; v_no int; begin
  select p.region_id, r.code into v_reg, v_rc from projects p join regions r on r.id = p.region_id where p.id = a.project_id;
  select code into v_loc from ref_location where id = a.location_id; select short into v_t from ref_job_type where key = a.job_type;
  v_d := to_char(coalesce(a.work_date, region_today(v_reg)), 'YYMMDD');
  if p_old like coalesce(v_rc, 'LGIP') || '-%-' || v_d || '-%' then v_no := substring(p_old from '\d+$')::int;   -- wilayah & tanggal sama: nomor urut tetap
  else insert into job_counter as j (region_id, ym, last_no) values (coalesce(v_reg, 0), v_d, 1) on conflict (region_id, ym) do update set last_no = j.last_no + 1 returning last_no into v_no; end if;
  return concat_ws('-', coalesce(v_rc, 'LGIP'), coalesce(v_loc, 'LINTAS'), coalesce(v_t, case when a.category = 'studio' then 'LLS' else 'LLP' end), job_object_code(a.object_name), v_d, lpad(v_no::text, greatest(2, length(v_no::text)), '0'));
end $$;
create or replace function job_standard() returns trigger language plpgsql security definer set search_path = public as $$
declare v_reg smallint; t ref_job_type%rowtype; v_loc text; begin
  v_reg := (select region_id from projects where id = new.project_id);
  if new.location_id is null and nullif(trim(new.location_text), '') is not null and v_reg is not null then new.location_id := location_get(v_reg, new.location_text); end if;
  select name into v_loc from ref_location where id = new.location_id;
  if new.location_id is not null then new.location_text := v_loc; end if;
  select * into t from ref_job_type where key = new.job_type;
  if nullif(trim(new.object_name), '') is not null then
    new.object_name := trim(new.object_name); new.title := concat_ws(' · ', split_part(coalesce(t.name, 'Job'), ' / ', 1), v_loc, new.object_name); end if;
  if tg_op = 'UPDATE' and old.job_code is not null then
    new.job_code := old.job_code;
    -- kode mengikuti isian selama job belum diterima; setelah diterima kode tidak berubah lagi
    if old.accepted_at is null and old.status = 'planned' and (new.project_id, new.location_id, new.job_type, new.object_name, new.work_date) is distinct from (old.project_id, old.location_id, old.job_type, old.object_name, old.work_date)
      and not exists (select 1 from survey_files where assignment_id = new.id) then new.job_code := job_make_code(new, old.job_code); end if;
    return new; end if;
  new.job_code := job_make_code(new); return new; end $$;
drop trigger if exists trg_zz_job_standard on assignments;
create trigger trg_zz_job_standard before insert or update of job_type, location_id, location_text, object_name, project_id, job_code, work_date on assignments for each row execute function job_standard();
revoke execute on function job_make_code(assignments, text) from public, anon, authenticated;
revoke execute on function job_object_code(text) from public, anon; grant execute on function job_object_code(text) to authenticated;

-- kode lama → kode baru; nama baku berkas, alert dan notifikasi ikut
do $$ declare a assignments; v text; m record; begin
  perform set_config('lgip.bypass_guard', 'on', true); perform set_config('lgip.pindah_proyek', 'on', true);
  alter table assignments disable trigger user;
  for a in select * from assignments where job_code ~ '^[A-Z]+-[A-Z]{3}-\d{4}-\d{3,}$' order by created_at, job_code loop
    v := job_make_code(a); update assignments set job_code_lama = a.job_code, job_code = v where id = a.id;
    update survey_files set std_name = v || substr(std_name, length(a.job_code) + 1) where assignment_id = a.id and std_name like a.job_code || '\_%';
    update notifications set title = replace(title, a.job_code, v), body = replace(body, a.job_code, v) where assignment_id = a.id;
    update alerts set title = replace(title, a.job_code, v), detail = replace(detail, a.job_code, v), recommendation = replace(recommendation, a.job_code, v) where concat(title, detail, recommendation) like '%' || a.job_code || '%';
  end loop;
  alter table assignments enable trigger user;
  update alerts set title = regexp_replace(title, '(?<!INS-|SFT-)KWC-', 'LKC-', 'g'), detail = regexp_replace(detail, '(?<!INS-|SFT-)KWC-', 'LKC-', 'g'), recommendation = regexp_replace(recommendation, '(?<!INS-|SFT-)KWC-', 'LKC-', 'g')
    where concat_ws(' ', title, detail, recommendation) ~ '(?<!INS-|SFT-)KWC-';
  perform set_config('lgip.bypass_guard', 'off', true); perform set_config('lgip.pindah_proyek', 'off', true);
end $$;
notify pgrst, 'reload schema';
