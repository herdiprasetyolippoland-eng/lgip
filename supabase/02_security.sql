-- =====================================================================
-- LGIP 02_security.sql — Row Level Security, wewenang approval, storage
-- Jalankan setelah 01_schema.sql
-- =====================================================================

-- region proyek (security definer agar policy tidak berputar)
create or replace function project_region(p uuid) returns smallint
language sql stable security definer set search_path = public as $$
  select region_id from projects where id = p
$$;

create or replace function user_region(u uuid) returns smallint
language sql stable security definer set search_path = public as $$
  select region_id from profiles where id = u
$$;

create or replace function is_field_role() returns boolean
language sql stable as $$ select has_role('surveyor','asisten_surveyor') $$;

create or replace function is_manager() returns boolean
language sql stable as $$ select has_role('team_leader','head_geodetic','admin') $$;

create or replace function can_process() returns boolean
language sql stable as $$ select has_role('data_processor','team_leader','admin') $$;

-- Penugasan yang boleh dilihat petugas lapangan: miliknya sendiri / ia anggota tim
create or replace function can_see_assignment(a uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from assignments s
     where s.id = a
       and can_see_region(project_region(s.project_id))
       and (not is_field_role() or s.assigned_to = auth.uid() or auth.uid() = any(s.team_member_ids)))
$$;

-- ---------------------------------------------------------------------
-- Aktifkan RLS di semua tabel
-- ---------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['regions','profiles','projects','project_members','milestones','equipment',
    'assignments','field_checkins','field_reports','field_photos','survey_code_dictionary','survey_files',
    'processing_runs','survey_points','qaqc_rules','qaqc_runs','qaqc_issues','deliverables','approvals',
    'alert_rules','alerts','alert_actions','audit_log']
  loop
    execute format('alter table %I enable row level security', t);
  end loop;
end $$;

-- Hapus policy lama agar skrip bisa dijalankan ulang
do $$
declare r record;
begin
  for r in select policyname, tablename from pg_policies where schemaname = 'public'
             and tablename in ('regions','profiles','projects','project_members','milestones','equipment',
    'assignments','field_checkins','field_reports','field_photos','survey_code_dictionary','survey_files',
    'processing_runs','survey_points','qaqc_rules','qaqc_runs','qaqc_issues','deliverables','approvals',
    'alert_rules','alerts','alert_actions','audit_log') loop
    execute format('drop policy if exists %I on %I', r.policyname, r.tablename);
  end loop;
end $$;

-- ---------- Master ----------
create policy regions_read on regions for select to authenticated using (true);
create policy regions_write on regions for all to authenticated using (has_role('admin')) with check (has_role('admin'));

create policy dict_read on survey_code_dictionary for select to authenticated using (true);
create policy dict_write on survey_code_dictionary for all to authenticated
  using (has_role('admin','team_leader','data_processor')) with check (has_role('admin','team_leader','data_processor'));

create policy qrules_read on qaqc_rules for select to authenticated using (true);
create policy qrules_write on qaqc_rules for all to authenticated using (has_role('admin','team_leader')) with check (has_role('admin','team_leader'));

create policy arules_read on alert_rules for select to authenticated using (true);
create policy arules_write on alert_rules for all to authenticated using (has_role('admin','team_leader')) with check (has_role('admin','team_leader'));

-- ---------- Profiles ----------
create policy profiles_read on profiles for select to authenticated
  using (id = auth.uid() or my_role() is not null);
create policy profiles_self_update on profiles for update to authenticated
  using (id = auth.uid() or has_role('admin','team_leader'))
  with check (id = auth.uid() or has_role('admin','team_leader'));

-- Pengguna biasa tidak boleh menaikkan peran / mengaktifkan diri sendiri
create or replace function guard_profile() returns trigger
language plpgsql as $$
begin
  if current_setting('lgip.bypass_guard', true) = 'on' then return new; end if;
  if not coalesce(has_role('admin','team_leader'), false) and auth.uid() is not null then
    if new.role is distinct from old.role or new.active is distinct from old.active
       or new.region_id is distinct from old.region_id then
      raise exception 'Hanya admin / Section Head yang dapat mengubah peran, regional, atau status aktif.';
    end if;
  end if;
  -- Section Head tidak boleh membuat admin
  if has_role('team_leader') and new.role = 'admin' and old.role <> 'admin' then
    raise exception 'Hanya admin yang dapat memberi peran admin.';
  end if;
  return new;
end $$;
drop trigger if exists trg_guard_profile on profiles;
create trigger trg_guard_profile before update on profiles for each row execute function guard_profile();

-- ---------- Proyek ----------
create policy projects_read on projects for select to authenticated using (can_see_region(region_id));
create policy projects_insert on projects for insert to authenticated with check (is_manager());
create policy projects_update on projects for update to authenticated using (is_manager()) with check (is_manager());

create policy members_read on project_members for select to authenticated using (can_see_region(project_region(project_id)));
create policy members_write on project_members for all to authenticated using (is_manager()) with check (is_manager());

create policy milestones_read on milestones for select to authenticated using (can_see_region(project_region(project_id)));
create policy milestones_write on milestones for all to authenticated using (is_manager()) with check (is_manager());

-- ---------- Peralatan ----------
create policy equipment_read on equipment for select to authenticated using (can_see_region(region_id));
create policy equipment_write on equipment for all to authenticated
  using (has_role('admin','team_leader') or (has_role('data_processor') and region_id = my_region()))
  with check (has_role('admin','team_leader') or (has_role('data_processor') and region_id = my_region()));

-- ---------- Penugasan ----------
create policy assignments_read on assignments for select to authenticated using (can_see_assignment(id));
create policy assignments_insert on assignments for insert to authenticated with check (is_manager());
create policy assignments_update on assignments for update to authenticated using (is_manager()) with check (is_manager());

-- ---------- Lapangan ----------
create policy checkins_insert on field_checkins for insert to authenticated
  with check (user_id = auth.uid() and my_role() is not null
              and (assignment_id is null or can_see_assignment(assignment_id)));
create policy checkins_read on field_checkins for select to authenticated
  using (user_id = auth.uid() or is_all_region()
         or (has_role('data_processor') and user_region(user_id) = my_region()));

create policy reports_insert on field_reports for insert to authenticated
  with check (user_id = auth.uid() and can_see_assignment(assignment_id));
create policy reports_read on field_reports for select to authenticated
  using (user_id = auth.uid() or is_all_region()
         or (has_role('data_processor') and user_region(user_id) = my_region()));
-- Review dilakukan lewat fungsi decide(); tidak ada update langsung.

create policy photos_insert on field_photos for insert to authenticated
  with check (exists (select 1 from field_reports r where r.id = report_id and r.user_id = auth.uid()));
create policy photos_read on field_photos for select to authenticated
  using (exists (select 1 from field_reports r where r.id = report_id));  -- mengikuti RLS laporan

-- ---------- Repositori & pengolahan ----------
create policy files_read on survey_files for select to authenticated using (can_see_region(project_region(project_id)));
create policy files_insert on survey_files for insert to authenticated
  with check (can_see_region(project_region(project_id)) and my_role() not in ('executive')
              and (stage = 'raw' or can_process()));
create policy files_update on survey_files for update to authenticated
  using (can_process() and can_see_region(project_region(project_id)))
  with check (can_process());

create policy runs_read on processing_runs for select to authenticated using (can_see_region(project_region(project_id)));
create policy runs_write on processing_runs for all to authenticated
  using (can_process() and can_see_region(project_region(project_id)))
  with check (can_process() and can_see_region(project_region(project_id)));

create policy points_read on survey_points for select to authenticated using (can_see_region(project_region(project_id)));
create policy points_insert on survey_points for insert to authenticated
  with check (can_see_region(project_region(project_id))
              and (can_process() or (stage = 'raw' and my_role() is not null and my_role() <> 'executive')));
create policy points_update on survey_points for update to authenticated using (can_process()) with check (can_process());
create policy points_delete on survey_points for delete to authenticated using (can_process());

create policy qruns_read on qaqc_runs for select to authenticated using (can_see_region(project_region(project_id)));
create policy qissues_read on qaqc_issues for select to authenticated
  using (exists (select 1 from qaqc_runs q where q.id = run_id));
create policy qissues_update on qaqc_issues for update to authenticated using (can_process()) with check (can_process());

-- ---------- Deliverable & approval ----------
create policy deliv_read on deliverables for select to authenticated using (can_see_region(project_region(project_id)));
create policy deliv_insert on deliverables for insert to authenticated
  with check (has_role('data_processor','team_leader','head_geodetic','admin') and status in ('draft','submitted'));
create policy deliv_update on deliverables for update to authenticated
  using (has_role('data_processor','team_leader','head_geodetic','admin'))
  with check (status <> 'approved' or has_role('head_geodetic','admin'));

create policy approvals_read on approvals for select to authenticated using (my_role() is not null);

-- ---------- Alert ----------
create policy alerts_read on alerts for select to authenticated
  using (is_all_region() or responsible_id = auth.uid() or (region_id is not null and region_id = my_region()));
create policy alert_actions_read on alert_actions for select to authenticated
  using (exists (select 1 from alerts a where a.id = alert_id));

-- ---------- Audit ----------
create policy audit_read on audit_log for select to authenticated using (has_role('team_leader','head_geodetic','admin'));

-- =====================================================================
-- FUNGSI ALUR KERJA (RPC)  — dipanggil dari aplikasi: supabase.rpc(...)
-- =====================================================================

-- Matriks wewenang persetujuan
--   field_report  : team_leader, admin
--   assignment    : team_leader, admin
--   survey_file   : processed->validated  team_leader ; validated->approved head_geodetic
--   qaqc_run      : team_leader, admin
--   deliverable   : head_geodetic, admin  (team_leader boleh "returned")
create or replace function decide(p_entity text, p_id uuid, p_decision text, p_note text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_role app_role := my_role();
  v_id uuid;
  v_stage data_stage;
begin
  if v_role is null then raise exception 'Akun belum aktif.'; end if;
  if p_decision not in ('approved','returned') then raise exception 'Keputusan harus approved / returned'; end if;
  if p_decision = 'returned' and coalesce(trim(p_note),'') = '' then
    raise exception 'Alasan pengembalian wajib diisi.';
  end if;

  if p_entity = 'field_report' then
    if v_role not in ('team_leader','admin') then raise exception 'Wewenang review laporan: Section Head.'; end if;
    update field_reports set status = p_decision::review_status, reviewed_by = auth.uid(),
           reviewed_at = now(), review_note = p_note where id = p_id;

  elsif p_entity = 'assignment' then
    if v_role not in ('team_leader','admin') then raise exception 'Wewenang penugasan: Section Head.'; end if;
    update assignments set status = case when p_decision = 'approved' then 'approved' else 'returned' end::assignment_status,
           progress_pct = case when p_decision = 'approved' then 100 else progress_pct end
     where id = p_id;

  elsif p_entity = 'survey_file' then
    select stage into v_stage from survey_files where id = p_id;
    if v_stage = 'raw' then raise exception 'Berkas RAW tidak dinaikkan tahapnya. Buat berkas processed terlebih dahulu.'; end if;
    if p_decision = 'approved' then
      if exists (select 1 from survey_files where id = p_id and metadata ? 'product') then
        -- Produk turunan (DTM, kontur, LandXML, hasil Civil 3D): sumber titiknya harus sudah tervalidasi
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
      if v_stage = 'processed' and v_role in ('team_leader','admin') then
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
    if v_role not in ('team_leader','admin') then raise exception 'Wewenang QA/QC: Section Head.'; end if;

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

-- Tindakan atas alert
create or replace function alert_act(p_alert uuid, p_action text, p_note text default null)
returns void
language plpgsql security definer set search_path = public as $$
declare a alerts;
begin
  select * into a from alerts where id = p_alert;
  if a.id is null then raise exception 'Alert tidak ditemukan'; end if;
  if not (is_all_region() or a.responsible_id = auth.uid() or a.region_id = my_region()) then
    raise exception 'Tidak berwenang atas alert ini';
  end if;
  if my_role() = 'executive' and p_action <> 'comment' then
    raise exception 'Executive hanya dapat memberi komentar.';
  end if;

  if p_action = 'acknowledge' then
    update alerts set status = 'acknowledged', acknowledged_by = auth.uid(), acknowledged_at = now() where id = p_alert;
  elsif p_action = 'escalate' then
    update alerts set status = 'escalated', escalation_level = escalation_level + 1, escalated_at = now(),
           escalated_to = (select r.escalation_path[least(a.escalation_level + 1, array_length(r.escalation_path,1))]
                             from alert_rules r where r.code = a.rule_code)
     where id = p_alert;
  elsif p_action = 'resolve' then
    if coalesce(trim(p_note),'') = '' then raise exception 'Catatan penyelesaian wajib diisi.'; end if;
    update alerts set status = 'resolved', resolved_at = now(), resolution_note = p_note where id = p_alert;
  elsif p_action = 'reopen' then
    update alerts set status = 'open', resolved_at = null where id = p_alert;
  elsif p_action <> 'comment' then
    raise exception 'Aksi tidak dikenal';
  end if;
  insert into alert_actions (alert_id, action, note) values (p_alert, p_action, p_note);
end $$;

-- Pengaturan pengguna oleh admin / Section Head
create or replace function set_user_access(p_user uuid, p_role app_role, p_region smallint, p_active boolean)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if not has_role('admin','team_leader') then raise exception 'Hanya admin / Section Head.'; end if;
  if p_role = 'admin' and not has_role('admin') then raise exception 'Hanya admin yang dapat memberi peran admin.'; end if;
  update profiles set role = p_role, region_id = p_region, active = p_active where id = p_user;
end $$;

-- Bootstrap: pengguna PERTAMA yang menjalankan ini menjadi admin (hanya bila belum ada admin)
create or replace function claim_first_admin() returns text
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from profiles where role = 'admin' and active) then
    return 'Sudah ada admin. Minta admin mengaktifkan akun Anda.';
  end if;
  perform set_config('lgip.bypass_guard', 'on', true);
  update profiles set role = 'admin', active = true where id = auth.uid();
  perform set_config('lgip.bypass_guard', 'off', true);
  return 'Akun Anda sekarang admin.';
end $$;

revoke execute on function claim_first_admin() from anon;
revoke execute on function decide(text,uuid,text,text) from anon;
revoke execute on function alert_act(uuid,text,text) from anon;
revoke execute on function set_user_access(uuid,app_role,smallint,boolean) from anon;

-- =====================================================================
-- STORAGE (bucket privat)
--   raw-survey   : berkas ukur mentah — tidak bisa ditimpa / dihapus
--   field-photos : foto lapangan     — tidak bisa ditimpa / dihapus
--   processed    : hasil olah data
--   deliverables : produk akhir (DTM, LandXML, DWG, laporan)
-- Pola path: <project_id>/<...>
-- =====================================================================
insert into storage.buckets (id, name, public) values
  ('raw-survey','raw-survey', false),
  ('field-photos','field-photos', false),
  ('processed','processed', false),
  ('deliverables','deliverables', false)
on conflict (id) do nothing;

drop policy if exists lgip_obj_read on storage.objects;
drop policy if exists lgip_obj_insert on storage.objects;
drop policy if exists lgip_obj_update on storage.objects;
drop policy if exists lgip_obj_delete on storage.objects;

create policy lgip_obj_read on storage.objects for select to authenticated
  using (bucket_id in ('raw-survey','field-photos','processed','deliverables') and public.my_role() is not null);

create policy lgip_obj_insert on storage.objects for insert to authenticated
  with check (
    public.my_role() is not null and public.my_role() <> 'executive' and (
      bucket_id in ('raw-survey','field-photos')
      or (bucket_id in ('processed','deliverables') and public.has_role('data_processor','team_leader','head_geodetic','admin'))));

-- update/delete hanya untuk berkas olahan; raw & foto TIDAK pernah ditimpa
create policy lgip_obj_update on storage.objects for update to authenticated
  using (bucket_id in ('processed','deliverables') and public.has_role('data_processor','team_leader','admin'));
create policy lgip_obj_delete on storage.objects for delete to authenticated
  using (bucket_id in ('processed','deliverables') and public.has_role('team_leader','admin'));
