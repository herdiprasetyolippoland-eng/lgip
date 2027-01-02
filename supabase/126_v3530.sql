-- LINTANG skrip 126 (v3.53.0): percepatan dari uji beban data setahun (2.115 job, 552 ribu titik ukur). Hasilnya sama, hanya cara mencarinya yang berubah.
--   1. job_has_data(): memakai indeks berkas per job dan per kiriman. Sebelumnya semua berkas mentah dibaca untuk tiap job.
--   2. visible_projects(), visible_jobs(), dp_projects(), dan field_projects(): peran dan wilayah pengguna dibaca sekali, bukan sekali tiap project.
--   3. Perkiraan jumlah baris beberapa fungsi, supaya titik ukur dicari lewat indeks.
--   4. kpi_tampil(): bulan lalu dihitung tersendiri. prakiraan(): job tidak diperiksa ulang satu per satu karena hanya untuk Section Head.
--   Tidak ada tabel, kolom, atau data yang berubah.
begin;
create function pg_temp.tambal(p_fungsi text, p text[]) returns void language plpgsql as $f$ declare d text := pg_get_functiondef(p_fungsi::regprocedure); i int; begin
  for i in 1 .. cardinality(p) by 2 loop if position(p[i + 1] in d) > 0 then continue; end if; if position(p[i] in d) = 0 then raise exception '% berbeda dari yang diperkirakan: %', p_fungsi, left(p[i], 90); end if; d := replace(d, p[i], p[i + 1]); end loop; execute d; end $f$;

create or replace function job_has_data(p_assignment uuid) returns boolean language sql stable security definer set search_path = public as $f$
  select exists (select 1 from assignments a cross join lateral (
      select f.* from data_handovers h join survey_files f on f.handover_id = h.id where h.assignment_id = a.id and h.status is distinct from 'dikembalikan'
      union all select f.* from survey_files f left join data_handovers h on h.id = f.handover_id where f.assignment_id = a.id and h.assignment_id is null and h.status is distinct from 'dikembalikan') f
    where a.id = p_assignment and not (f.metadata ? 'product') and f.stage = 'raw' and (bagian_berkas(f.peran, f.format, f.file_name) = 'raw' or a.job_type = 'reduksi_data' and not is_doc_file(f.file_name))) $f$;
create or replace function visible_projects() returns setof uuid language sql stable security definer set search_path = public as $f$
  select dp_projects() where my_role() = 'data_processor'
  union all select field_projects() where my_role() in ('surveyor','asisten_surveyor')
  union all select id from projects where not (select is_scoped()) and ((select is_all_region()) or (select my_role()) is not null and region_id = (select my_region())) $f$;
select pg_temp.tambal('visible_jobs()', array[$a$where p.id = a.project_id and can_see_region(p.region_id))$a$, $b$where p.id = a.project_id and ((select is_all_region()) or p.region_id = (select my_region())))$b$]);
select pg_temp.tambal('dp_projects()', array[$a$where assigned_to = auth.uid() or auth.uid() = any(team_member_ids)$a$, $b$where assigned_to = (select auth.uid()) or team_member_ids @> array[(select auth.uid())]$b$]);
select pg_temp.tambal('field_projects()', array[$a$where assigned_to = auth.uid() or auth.uid() = any(team_member_ids)$a$, $b$where assigned_to = (select auth.uid()) or team_member_ids @> array[(select auth.uid())]$b$]);
alter function sumber_berkas(uuid) rows 3; alter function job_point_files(uuid) rows 5; alter function realisasi_harian(uuid) rows 10; alter function ruas_persen(uuid) rows 4; alter function syarat_job(assignments, text) rows 6;
alter function konstruksi_ringkas(uuid) set plan_cache_mode = force_custom_plan;
select pg_temp.tambal('kpi_tampil(date)', array[$a$  select coalesce(jsonb_agg(to_jsonb(k) || jsonb_build_object('lalu', l.skor$a$, $b$  with l as materialized (select user_id, skor from v_kpi_person_month where bulan = (b - interval '1 month')::date and user_id = any(siapa))
  select coalesce(jsonb_agg(to_jsonb(k) || jsonb_build_object('lalu', l.skor$b$, $a$left join v_kpi_person_month l on l.user_id = k.user_id and l.bulan = (b - interval '1 month')::date left join$a$, $b$left join l on l.user_id = k.user_id left join$b$]);
select pg_temp.tambal('prakiraan()', array[$a$ and can_see_assignment(a.id) order by$a$, $b$ order by$b$]);
comment on function job_has_data(uuid) is 'Job sudah punya data ukur yang diterima atau menunggu diterima; dipercepat v3.53.0';
select catat_migrasi(126, '126_v3530.sql', null, 'Percepatan dari uji beban data setahun');
notify pgrst, 'reload schema';
commit;
