-- =====================================================================
-- LGIP v0.6.0 — RUANG OLAH: SEMUA HASIL TERIKAT KE JOB
--   A. ID instrumen & lisensi KWC → LKC        B. Hasil olah terikat ke job
--   C. Gerbang QA/QC                           D. Langkah kerja per klasifikasi job
--   E. Hasil otomatis per klasifikasi          F. Batas proyek dari KML / DXF / SHP
--   G. SOW per peran (Android & Portal)
-- Jalankan setelah 18_v052.sql. Aman dijalankan ulang.
-- =====================================================================

-- A. ID instrumen ------------------------------------------------------
do $$ begin perform set_config('lgip.bypass_guard', 'on', true);
update equipment set code = 'INS-LKC' || substr(code, 8) where code like 'INS-KWC-%';
update software_licenses set code = 'SFT-LKC' || substr(code, 8) where code like 'SFT-KWC-%';
update alerts set title = replace(replace(title, 'INS-KWC-', 'INS-LKC-'), 'SFT-KWC-', 'SFT-LKC-'), detail = replace(replace(detail, 'INS-KWC-', 'INS-LKC-'), 'SFT-KWC-', 'SFT-LKC-'), recommendation = replace(replace(recommendation, 'INS-KWC-', 'INS-LKC-'), 'SFT-KWC-', 'SFT-LKC-')
  where concat_ws(' ', title, detail, recommendation) ~ '(INS|SFT)-KWC-';
update change_requests set label = replace(replace(label, 'INS-KWC-', 'INS-LKC-'), 'SFT-KWC-', 'SFT-LKC-') where label ~ '(INS|SFT)-KWC-';
perform set_config('lgip.bypass_guard', 'off', true); end $$;

-- B. Hasil terikat ke job ---------------------------------------------
alter table survey_files add column if not exists peran text not null default 'ukur';
do $$ begin alter table survey_files add constraint survey_files_peran_ck check (peran in ('ukur','rencana')); exception when duplicate_object then null; end $$;
alter table survey_files add column if not exists qa_release_by uuid references profiles(id);
alter table survey_files add column if not exists qa_release_at timestamptz;
alter table survey_files add column if not exists qa_release_note text;
do $$ declare t text; begin foreach t in array array['processing_jobs','processing_runs','qaqc_runs','surfaces','surface_comparisons','analysis_runs','deliverables'] loop
  execute format('alter table %I add column if not exists assignment_id uuid references assignments(id) on delete set null', t);
  execute format('create index if not exists %I on %I (assignment_id)', t || '_assignment_idx', t); end loop; end $$;
create index if not exists survey_files_assignment_idx on survey_files (assignment_id);

create or replace function file_job(p uuid[]) returns uuid language sql stable security definer set search_path = public as $$
  select coalesce(f.assignment_id, o.assignment_id) from survey_files f left join survey_files o on o.id = f.parent_file_id where f.id = any(p) and coalesce(f.assignment_id, o.assignment_id) is not null order by array_position(p, f.id) limit 1 $$;
create or replace function bind_job() returns trigger language plpgsql security definer set search_path = public as $$
declare a uuid; p uuid; begin
  if new.assignment_id is null then
    case tg_table_name
      when 'survey_files' then a := coalesce((select assignment_id from survey_files where id = new.parent_file_id), (select assignment_id from processing_jobs where id = case when new.metadata->>'job_id' ~ '^[0-9a-f-]{36}$' then (new.metadata->>'job_id')::uuid end));
      when 'qaqc_runs' then a := file_job(array[new.file_id]);
      when 'processing_runs' then a := file_job(array[new.input_file_id]);
      when 'processing_jobs' then a := coalesce(nullif(new.params->>'assignment_id', '')::uuid, file_job(new.input_file_ids),
        (select assignment_id from surfaces where id = nullif(new.params->>'compare_surface_id', '')::uuid), (select assignment_id from surfaces where id = nullif(coalesce(new.params->>'surface_id', new.params->>'base_surface_id'), '')::uuid));
      when 'surfaces' then a := coalesce((select assignment_id from processing_jobs where id = new.job_id), file_job(new.source_file_ids), file_job(array[new.file_id]));
      when 'surface_comparisons' then a := coalesce((select assignment_id from processing_jobs where id = new.job_id), (select assignment_id from surfaces where id = new.compare_surface_id), (select assignment_id from surfaces where id = new.base_surface_id));
      when 'deliverables' then a := file_job(array[new.file_id]);
      else a := null; end case;
    new.assignment_id := a;
  elsif tg_op = 'INSERT' and auth.uid() is not null then
    select project_id into p from assignments where id = new.assignment_id;
    if p is distinct from new.project_id then new.project_id := p; end if;   -- HP bisa membawa proyek lama: ikut proyek job
  end if;
  -- kiriman HP: sistem koordinat mengikuti proyek, alat mengikuti check-in job (bila hanya satu)
  if tg_table_name = 'survey_files' then if new.stage = 'raw' and new.assignment_id is not null then
    if new.crs_horizontal is null or new.crs_vertical is null then select coalesce(new.crs_horizontal, crs_horizontal), coalesce(new.crs_vertical, crs_vertical) into new.crs_horizontal, new.crs_vertical from projects where id = new.project_id; end if;
    if new.equipment_id is null then new.equipment_id := (select (array_agg(distinct x))[1] from field_checkins c, unnest(c.equipment_ids) x where c.assignment_id = new.assignment_id and c.kind = 'check_in' having count(distinct x) = 1); end if; end if; end if;
  return new; end $$;
do $$ declare t text; begin foreach t in array array['survey_files','processing_jobs','processing_runs','qaqc_runs','surfaces','surface_comparisons','deliverables','analysis_runs'] loop
  execute format('drop trigger if exists trg_a_bind_job on %I', t); execute format('create trigger trg_a_bind_job before insert on %I for each row execute function bind_job()', t); end loop; end $$;
-- hasil lama
do $$ begin
  perform set_config('lgip.pindah_proyek', 'on', true);
  update survey_files f set assignment_id = o.assignment_id from survey_files o where o.id = f.parent_file_id and f.assignment_id is null and o.assignment_id is not null;
  update survey_files f set assignment_id = q.assignment_id from qfield_packages q where q.file_id = f.id and f.assignment_id is null and q.assignment_id is not null;
  update qaqc_runs set assignment_id = file_job(array[file_id]) where assignment_id is null;
  update processing_runs set assignment_id = file_job(array[input_file_id]) where assignment_id is null;
  update processing_jobs set assignment_id = coalesce(nullif(params->>'assignment_id', '')::uuid, file_job(input_file_ids)) where assignment_id is null;
  update surfaces set assignment_id = file_job(source_file_ids) where assignment_id is null;
  update survey_files f set crs_horizontal = coalesce(f.crs_horizontal, p.crs_horizontal), crs_vertical = coalesce(f.crs_vertical, p.crs_vertical) from projects p where p.id = f.project_id and f.stage = 'raw' and f.assignment_id is not null and (f.crs_horizontal is null or f.crs_vertical is null);
  perform set_config('lgip.pindah_proyek', 'off', true); end $$;
-- job pindah blok → semua hasilnya ikut
do $$ declare s text := pg_get_functiondef('job_move_project()'::regprocedure); begin if s not like '%surface_comparisons%' then
  execute replace(s, 'perform set_config(''lgip.pindah_proyek'', ''off'', true);', 'update surfaces set project_id = new.project_id where assignment_id = new.id; update surface_comparisons set project_id = new.project_id where assignment_id = new.id;
    update deliverables set project_id = new.project_id where assignment_id = new.id; update analysis_runs set project_id = new.project_id where assignment_id = new.id; update processing_runs set project_id = new.project_id where assignment_id = new.id;
    perform set_config(''lgip.pindah_proyek'', ''off'', true);'); end if; end $$;
-- nama baku produk menyebut jenisnya
do $$ declare s text := pg_get_functiondef('file_std_name()'::regprocedure); begin if s not like '%RENCANA%' then
  execute replace(s, 'v_kind := case when is_doc_file(new.file_name) then ''DOK''', 'v_kind := case when new.metadata ? ''product'' then upper(regexp_replace(new.metadata->>''product'', ''[^A-Za-z0-9]'', '''', ''g'')) when is_doc_file(new.file_name) then ''DOK'' when new.peran = ''rencana'' then ''RENCANA'''); end if; end $$;
drop trigger if exists trg_zz_file_std_name on survey_files;
create trigger trg_zz_file_std_name before insert or update of stage, assignment_id, peran on survey_files for each row execute function file_std_name();

-- SOW yang berlaku (rincian di bagian G)
create or replace function role_sow(p text) returns text[] language sql immutable as $$ select case p when 'surveyor' then array['02','05','06','11','14'] when 'asisten_surveyor' then array['02','05','06','11','14'] when 'data_processor' then array['02','05','06','08','09','10','11','14'] else '{}'::text[] end $$;
create or replace function eff_sow(p_person uuid) returns text[] language sql stable security definer set search_path = public as $$ select case when cardinality(sow_codes) = 0 then role_sow(position::text) when position::text = 'data_processor' and not '02' = any(sow_codes) then array['02'] || sow_codes else sow_codes end from personnel where id = p_person $$;
create or replace function my_sow() returns text[] language sql stable security definer set search_path = public as $$ select coalesce(eff_sow(my_personnel()), role_sow(my_role()::text)) $$;

-- C. Gerbang QA/QC -----------------------------------------------------
create or replace function file_qa(p uuid) returns text language sql stable security definer set search_path = public as $$ select result::text from qaqc_runs where file_id = p order by run_at desc, id limit 1 $$;
create or replace function qa_ok(p uuid) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select f.stage <> 'raw' and (f.stage in ('validated','approved') or f.qa_release_at is not null or coalesce(file_qa(f.id) in ('pass','conditional'), false)) from survey_files f where f.id = p), false) $$;
do $$ declare d text; begin select pg_get_constraintdef(oid) into d from pg_constraint where conname = 'approvals_entity_type_check';
  if d is not null and d not like '%qaqc_release%' then alter table approvals drop constraint approvals_entity_type_check; execute 'alter table approvals add constraint approvals_entity_type_check ' || replace(d, '''qaqc_run''', '''qaqc_run''::text, ''qaqc_release'''); end if; end $$;
create or replace function qa_release(p_file uuid, p_note text) returns void language plpgsql security definer set search_path = public as $$ begin
  if not is_section_head() then raise exception 'Pelepasan QA/QC: wewenang Section Head.'; end if;
  if length(trim(coalesce(p_note, ''))) < 10 then raise exception 'Tulis alasan pelepasan yang jelas (minimal 10 huruf).'; end if;
  if file_qa(p_file) is distinct from 'fail' then raise exception 'Hanya berkas yang gagal QA/QC yang bisa dilepas dengan alasan.'; end if;
  update survey_files set qa_release_by = auth.uid(), qa_release_at = now(), qa_release_note = trim(p_note) where id = p_file;
  insert into approvals (entity_type, entity_id, decision, note, decided_role) values ('qaqc_release', p_file, 'approved', trim(p_note), my_role()); end $$;
create or replace function set_file_role(p_file uuid, p_peran text) returns void language plpgsql security definer set search_path = public as $$ declare f survey_files%rowtype; begin
  select * into f from survey_files where id = p_file; if not found or not can_process() or not can_see_project(f.project_id) then raise exception 'Berkas tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  if p_peran not in ('ukur','rencana') then raise exception 'Peran berkas: ukur atau rencana.'; end if;
  update survey_files set peran = p_peran where id = p_file or parent_file_id = p_file; end $$;

create or replace function processing_gate() returns trigger language plpgsql security definer set search_path = public as $$
declare f record; v_sow text; begin
  if auth.uid() is null or current_setting('lgip.bypass_guard', true) = 'on' then return new; end if;
  if new.kind in ('terrain','surface_compare','civil3d_export','civil3d_import') and new.assignment_id is null then raise exception 'Buka job-nya di Ruang Olah dulu. Semua hasil harus terikat ke job.'; end if;
  if new.kind = 'terrain' then
    for f in select id, coalesce(std_name, file_name) n, stage, peran from survey_files where id = any(new.input_file_ids) loop
      if f.stage = 'raw' then raise exception 'Berkas % masih data mentah. Jalankan Olah & QA/QC dulu.', f.n; end if;
      if f.peran = 'rencana' then raise exception 'Berkas % adalah titik rencana, bukan hasil ukur.', f.n; end if;
      if not qa_ok(f.id) then raise exception 'Berkas % belum lolos QA/QC. Perbaiki temuan, lalu periksa ulang.', f.n; end if; end loop; end if;
  if has_role('data_processor') and new.assignment_id is not null then
    select sow_code into v_sow from assignments where id = new.assignment_id and category = 'studio';   -- kiriman lapangan selalu boleh diolah
    if v_sow is not null and not v_sow = any(my_sow()) then raise exception 'SOW % belum ditetapkan untuk Anda. Hubungi Section Head.', v_sow; end if; end if;
  return new; end $$;
create or replace function report_gate() returns trigger language plpgsql security definer set search_path = public as $$
declare n text; begin
  if auth.uid() is null or current_setting('lgip.bypass_guard', true) = 'on' then return new; end if;
  select string_agg(coalesce(f.std_name, f.file_name), ', ') into n from survey_files f where f.id = any(new.file_ids) and f.peran = 'ukur' and f.stage <> 'raw' and exists (select 1 from survey_points s where s.file_id = f.id) and not qa_ok(f.id);
  if n is not null then raise exception 'Belum lolos QA/QC: %. Perbaiki lalu periksa ulang, atau minta Section Head melepas dengan alasan.', n; end if;
  return new; end $$;
create or replace function deliverable_gate() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if auth.uid() is null or current_setting('lgip.bypass_guard', true) = 'on' then return new; end if;
  if tg_op = 'INSERT' and new.assignment_id is null then raise exception 'Pilih job. Produk serahan harus terikat ke job.'; end if;
  if new.status = 'submitted' and (tg_op = 'INSERT' or old.status is distinct from 'submitted') and new.file_id is not null and exists (select 1 from survey_points where file_id = new.file_id) and not qa_ok(new.file_id) then raise exception 'Data sumber produk ini belum lolos QA/QC.'; end if;
  return new; end $$;
drop trigger if exists trg_b_gate on processing_jobs; create trigger trg_b_gate before insert on processing_jobs for each row execute function processing_gate();
drop trigger if exists trg_q_gate on processing_reports; create trigger trg_q_gate before insert on processing_reports for each row execute function report_gate();
drop trigger if exists trg_b_gate on deliverables; create trigger trg_b_gate before insert or update of status on deliverables for each row execute function deliverable_gate();
-- job disetujui selesai → data yang lolos menjadi data final
create or replace function job_finalize() returns trigger language plpgsql security definer set search_path = public as $$ declare ids uuid[]; begin
  if new.status = 'approved' and old.status is distinct from 'approved' then
    select array_agg(id) into ids from survey_files f where assignment_id = new.id and stage in ('processed','validated') and peran = 'ukur' and (qa_ok(id) or not exists (select 1 from survey_points s where s.file_id = f.id));
    update survey_files set stage = 'approved' where id = any(ids); update survey_points set stage = 'approved' where file_id = any(ids); end if;
  return new; end $$;
drop trigger if exists trg_job_finalize on assignments; create trigger trg_job_finalize after update of status on assignments for each row execute function job_finalize();

-- D. Langkah kerja per klasifikasi ------------------------------------
alter table ref_job_type add column if not exists steps text[];
alter table ref_job_type add column if not exists steps_opt text[] not null default '{}';
alter table ref_job_type add column if not exists tol_h_cm numeric;
alter table ref_job_type add column if not exists tol_v_cm numeric;
update ref_job_type t set steps = v.s::text[], steps_opt = v.o::text[] from (values
  ('topografi','{siapkan,masuk,qaqc,terrain,produk,tutup}','{analisis}'), ('bm_kontrol','{masuk,qaqc,analisis,tutup}','{}'), ('drone','{siapkan,masuk,produk,tutup}','{qaqc,terrain}'), ('utilitas','{masuk,qaqc,analisis,produk,tutup}','{}'),
  ('reduksi_data','{masuk,qaqc,tutup}','{terrain}'), ('batas','{masuk,qaqc,analisis,produk,tutup}','{}'), ('verifikasi','{masuk,qaqc,analisis,tutup}','{produk}'), ('stake_out','{masuk,qaqc,analisis,tutup}','{produk}'),
  ('bouwplank','{masuk,qaqc,analisis,tutup}','{produk}'), ('as_built','{masuk,qaqc,analisis,produk,tutup}','{terrain}'), ('volume','{siapkan,masuk,qaqc,terrain,analisis,tutup}','{produk}'), ('lainnya','{tutup}','{masuk,produk}'),
  ('olah_data','{masuk,qaqc,tutup}','{siapkan,terrain,analisis,produk}'), ('drafting','{produk,tutup}','{masuk}'), ('peta_layout','{produk,tutup}','{masuk}'), ('analisis','{analisis,tutup}','{masuk,qaqc,terrain,produk}'), ('laporan','{produk,tutup}','{masuk}'),
  ('update_database','{tutup}','{produk}'), ('studio_lainnya','{tutup}','{masuk,produk}')) v(k, s, o) where t.key = v.k and t.steps is null;
update ref_job_type set steps = case when category = 'lapangan' then '{masuk,qaqc,tutup}' else '{produk,tutup}' end::text[] where steps is null;

create or replace function job_steps(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare a assignments%rowtype; t ref_job_type%rowtype; pr projects%rowtype; k text; s text; i text; o jsonb := '[]'; lock boolean := false; opt boolean; selesai boolean;
  n_raw int; n_pt int; h_new int; h_in int; n_ok int; n_bad int; n_un int; n_sf int; n_cmp int; n_an int; n_prod int; run_t int; run_c int; fail_t text; r_st text; begin
  select * into a from assignments where id = p; select * into t from ref_job_type where key = a.job_type; select * into pr from projects where id = a.project_id; selesai := a.status = 'approved';
  select count(*) filter (where stage = 'raw' and not is_doc_file(file_name)), count(*) filter (where stage = 'raw' and peran = 'ukur' and format in ('CSV','TXT','XLS','XLSX','LAS','LAZ')) into n_raw, n_pt from survey_files f where assignment_id = p and not (metadata ? 'product')
    and not exists (select 1 from data_handovers h where h.id = f.handover_id and h.status = 'dikembalikan');
  select count(*) filter (where status = 'dikirim'), count(*) filter (where status <> 'dikirim' and status <> 'dikembalikan') into h_new, h_in from data_handovers where assignment_id = p;
  select count(*) filter (where qa_ok(x.id)), count(*) filter (where not qa_ok(x.id) and file_qa(x.id) = 'fail'), count(*) filter (where not qa_ok(x.id) and file_qa(x.id) is null) into n_ok, n_bad, n_un from job_point_files(p) x;
  select count(*) into n_sf from surfaces where assignment_id = p; select count(*) into n_cmp from surface_comparisons where assignment_id = p; select count(*) into n_an from analysis_runs where assignment_id = p;
  select count(*) into n_prod from survey_files where assignment_id = p and stage <> 'raw' and peran = 'ukur' and metadata->>'product' is distinct from 'qfield_package' and not exists (select 1 from survey_points s where s.file_id = survey_files.id);
  n_prod := n_prod + (select count(*) from deliverables where assignment_id = p and file_id is null);
  select count(*) filter (where kind in ('terrain','civil3d_import') and status in ('queued','running')), count(*) filter (where kind = 'surface_compare' and status in ('queued','running')) into run_t, run_c from processing_jobs where assignment_id = p;
  select message into fail_t from processing_jobs where assignment_id = p and kind = 'terrain' and status = 'failed' and requested_at > now() - interval '7 days' order by requested_at desc limit 1;
  select status::text into r_st from processing_reports where assignment_id = p order by submitted_at desc limit 1;
  foreach k in array array['siapkan','masuk','qaqc','terrain','analisis','produk','tutup'] loop
    if not (k = any(t.steps) or k = any(t.steps_opt)) then continue; end if; opt := not k = any(t.steps); s := 'perlu'; i := null;
    if k = 'siapkan' then if pr.boundary is not null then s := 'selesai'; i := 'Batas proyek ' || replace(round((st_area(pr.boundary::geography) / 1e4)::numeric, 2)::text, '.', ',') || ' ha'; else i := 'Batas proyek belum ada'; end if;
    elsif k = 'masuk' then if h_new > 0 then i := h_new || ' kiriman menunggu diterima'; elsif n_raw > 0 or h_in > 0 then s := 'selesai'; i := n_raw || ' berkas diterima'; else i := case when a.category = 'lapangan' then 'Menunggu kiriman surveyor' else 'Unggah berkas bahan' end; end if;
    elsif k = 'qaqc' then if n_ok > 0 and n_bad + n_un = 0 then s := 'selesai'; i := n_ok || ' berkas lolos'; elsif n_bad > 0 then s := 'gagal'; i := n_bad || ' berkas gagal QA/QC'; elsif n_un > 0 then i := n_un || ' berkas belum diperiksa';
      elsif n_raw > 0 and n_pt = 0 then s := 'lewati'; i := 'Tidak ada berkas titik'; else i := 'Titik belum diolah'; end if;
    elsif k = 'terrain' then if n_sf > 0 then s := 'selesai'; i := n_sf || ' surface'; elsif run_t > 0 then s := 'jalan'; i := 'Sedang diproses server'; elsif fail_t is not null then s := 'gagal'; i := left(fail_t, 120); else i := 'Surface belum dibuat'; end if;
    elsif k = 'analisis' then if a.job_type = 'volume' then if n_cmp > 0 then s := 'selesai'; i := n_cmp || ' hitungan volume'; elsif run_c > 0 then s := 'jalan'; i := 'Sedang dihitung server'; else i := 'Volume belum dihitung'; end if;
      elsif a.job_type in ('stake_out','bouwplank','verifikasi','as_built') then if exists (select 1 from survey_files f where assignment_id = p and peran = 'rencana' and exists (select 1 from survey_points q where q.file_id = f.id)) and n_ok > 0 then s := 'selesai'; i := 'Tabel selisih siap'; else i := case when n_ok = 0 then 'Menunggu data lolos QA/QC' else 'Titik rencana belum ada' end; end if;
      elsif a.job_type in ('batas','utilitas','bm_kontrol') then if n_ok > 0 then s := 'selesai'; i := 'Hasil hitung siap'; else i := 'Menunggu data lolos QA/QC'; end if;
      elsif n_cmp + n_an > 0 then s := 'selesai'; i := (n_cmp + n_an) || ' analisis'; else i := 'Belum ada analisis'; end if;
    elsif k = 'produk' then if n_prod > 0 then s := 'selesai'; i := n_prod || ' berkas produk'; else i := 'Belum ada berkas produk'; end if;
    else if selesai then s := 'selesai'; i := 'Job ditutup'; elsif a.status = 'submitted' then i := 'Menunggu Section Head menutup job'; elsif r_st = 'submitted' then i := 'Laporan menunggu Section Head'; elsif r_st = 'approved' then i := 'Hasil disetujui, tinggal ditutup';
      elsif r_st = 'returned' then s := 'gagal'; i := 'Laporan dikembalikan'; else i := case when a.category = 'studio' then 'Kerjakan, lalu ajukan selesai' else 'Laporan hasil belum dikirim' end; end if; end if;
    if k in ('terrain','analisis') and s = 'perlu' and a.category = 'lapangan' and n_raw > 0 and n_pt = 0 and n_ok + n_bad + n_un = 0 then s := 'lewati'; i := 'Tidak ada berkas titik'; end if;
    if selesai and s in ('perlu','gagal','jalan') then s := 'lewati'; i := 'Tidak diisi saat job ditutup'; end if;
    if s = 'perlu' and opt then s := 'opsional'; end if;
    if s = 'perlu' and lock then s := 'kunci'; end if;
    if not opt and k <> 'siapkan' and s in ('perlu','gagal','jalan') then lock := true; end if;
    o := o || jsonb_build_object('k', k, 's', s, 'info', i, 'wajib', not opt); end loop;
  return o; end $$;

-- berkas titik terbaru (hasil olah) milik job
create or replace function job_point_files(p uuid) returns setof survey_files language sql stable security definer set search_path = public as $$
  select distinct on (coalesce(f.parent_file_id, f.id)) f.* from survey_files f where f.assignment_id = p and f.stage <> 'raw' and f.peran = 'ukur' and not (f.metadata ? 'product') and exists (select 1 from survey_points s where s.file_id = f.id)
    and not exists (select 1 from data_handovers h join survey_files r on r.handover_id = h.id where r.id = f.parent_file_id and h.status = 'dikembalikan') order by coalesce(f.parent_file_id, f.id), f.uploaded_at desc $$;

create or replace function job_rooms() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'code', a.job_code, 'title', a.title, 'type', a.job_type, 'type_name', t.name, 'short', t.short, 'category', a.category, 'sow', a.sow_code, 'region', r.code, 'region_id', r.id, 'project_id', a.project_id, 'pic', pf.full_name, 'due', a.due_date, 'status', a.status, 'hold', a.on_hold,
      'sow_ok', not has_role('data_processor') or a.category = 'lapangan' or a.sow_code is null or a.sow_code = any(my_sow()), 'steps', job_steps(a.id)) order by (a.status = 'approved'), a.due_date, a.job_code), '[]')
  from assignments a join projects p on p.id = a.project_id join regions r on r.id = p.region_id left join ref_job_type t on t.key = a.job_type left join profiles pf on pf.id = a.assigned_to
  where a.status <> 'cancelled' and a.job_approval = 'approved' and (a.status <> 'approved' or a.updated_at > now() - interval '60 days') and can_see_assignment(a.id) $$;

-- E. Hasil otomatis per klasifikasi -----------------------------------
create or replace function pt_key(p text) returns text language sql immutable as $$ select regexp_replace(regexp_replace(upper(coalesce(p, '')), '[^A-Z0-9]', '', 'g'), '^(SO|STK|R)(?=[A-Z]*[0-9])', '') $$;
create or replace function dist2d(a float8, b float8) returns float8 language sql immutable as $$ select sqrt(a * a + b * b) $$;
create or replace function job_result(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare a assignments%rowtype; t ref_job_type%rowtype; ids uuid[]; v_ren uuid[]; o jsonb; d jsonb; e int; g geometry; th numeric; tv numeric; begin
  if auth.uid() is not null and not can_see_assignment(p) then raise exception 'Job tidak ditemukan.'; end if;
  select * into a from assignments where id = p; select * into t from ref_job_type where key = a.job_type;
  select utm_epsg, coalesce(nullif(spec->>'toleransi_h_cm', '')::numeric, t.tol_h_cm), coalesce(nullif(spec->>'toleransi_v_cm', '')::numeric, t.tol_v_cm) into e, th, tv from projects where id = a.project_id;
  select array_agg(id) into ids from job_point_files(p) f where qa_ok(f.id);
  select array_agg(distinct f.id) into v_ren from survey_files f where f.assignment_id = p and f.peran = 'rencana' and f.stage = 'raw' and exists (select 1 from survey_points s where s.file_id = f.id);
  o := jsonb_build_object('jenis', a.job_type, 'siap', ids is not null, 'tol_h_cm', th, 'tol_v_cm', tv, 'epsg', e);
  if ids is not null then
    select o || jsonb_build_object('titik', count(*), 'z_min', min(elevation), 'z_max', max(elevation), 'z_rata', round(avg(elevation)::numeric, 3), 'e', jsonb_build_array(min(easting), max(easting)), 'n', jsonb_build_array(min(northing), max(northing))) into o from survey_points where file_id = any(ids);
    o := o || jsonb_build_object('kode', (select jsonb_agg(jsonb_build_object('kode', c, 'arti', dsc, 'kategori', fc, 'jumlah', n) order by n desc, c) from (select code_base(s.code) c, max(k.description) dsc, max(k.feature_class) fc, count(*) n from survey_points s left join survey_code_dictionary k on k.code = code_base(s.code) where s.file_id = any(ids) group by 1) z)); end if;
  if a.job_type in ('stake_out','bouwplank','verifikasi','as_built') then
    if v_ren is null then o := o || '{"rencana":0}'; elsif ids is not null then
      with r as (select distinct on (pt_key(point_no)) id, point_no no, pt_key(point_no) k, easting x, northing y, elevation z from survey_points where file_id = any(v_ren) and easting is not null and northing is not null order by pt_key(point_no), id),
        u as (select id, point_no no, pt_key(point_no) k, easting x, northing y, elevation z from survey_points where file_id = any(ids) and easting is not null and northing is not null and coalesce(code_base(code), '') not in ('bm','bmc','tbm','cp','gcp')),
        m1 as (select distinct on (r.id) r.id rid, u.id uid, 'nomor' cara from r join u on u.k = r.k and r.k <> '' where dist2d(u.x - r.x, u.y - r.y) <= 5 order by r.id, u.id desc),
        m2 as (select distinct on (r.id) r.id rid, u.id uid, 'terdekat' cara from r join u on abs(u.x - r.x) <= 1 and abs(u.y - r.y) <= 1 and dist2d(u.x - r.x, u.y - r.y) <= 1 where r.id not in (select rid from m1) and u.id not in (select uid from m1) order by r.id, dist2d(u.x - r.x, u.y - r.y)),
        m as (select * from m1 union all select * from m2),
        z as (select r.no, u.no ukur, m.cara, r.x rx, r.y ry, r.z rz, u.x ux, u.y uy, u.z uz, round(((u.x - r.x) * 100)::numeric, 1) de, round(((u.y - r.y) * 100)::numeric, 1) dn, round((dist2d(u.x - r.x, u.y - r.y) * 100)::numeric, 1) dh, case when r.z is not null and r.z <> 0 and u.z is not null then round(((u.z - r.z) * 100)::numeric, 1) end dz from r left join m on m.rid = r.id left join u on u.id = m.uid),
        y as (select *, case when dh is null then null when th is null and tv is null then null else (th is null or dh <= th) and (tv is null or dz is null or abs(dz) <= tv) end ok from z)
      select jsonb_build_object('rencana', count(*), 'terukur', count(dh), 'belum', count(*) - count(dh), 'dh_rata', round(avg(dh), 1), 'dh_maks', max(dh), 'dh_rms', round(sqrt(avg(dh * dh)), 1), 'dz_rata', round(avg(dz), 1), 'dz_maks', max(abs(dz)), 'dz_rms', round(sqrt(avg(dz * dz)), 1), 'lolos', count(*) filter (where ok), 'luar', count(*) filter (where ok = false),
        'baris', jsonb_agg(jsonb_build_object('no', no, 'ukur', ukur, 'cara', cara, 'rx', rx, 'ry', ry, 'rz', rz, 'ux', ux, 'uy', uy, 'uz', uz, 'de', de, 'dn', dn, 'dh', dh, 'dz', dz, 'ok', ok) order by length(no), no)) into d from y; o := o || d; end if;
  elsif a.job_type = 'batas' and ids is not null then
    with q as (select id, point_no no, easting x, northing y, elevation z, coalesce(code_base(code), '') k from survey_points where file_id = any(ids) and easting is not null and northing is not null),
      b as (select *, row_number() over (order by coalesce(substring(no from '\d+')::numeric, 0), no, id) i from q where k in ('pbe','pbn','pbr','bt','pbk') or not exists (select 1 from q where k in ('pbe','pbn','pbr','bt','pbk')) and k not in ('bm','bmc','tbm','cp','gcp')),
      l as (select *, count(*) over () n, coalesce(lead(x) over (order by i), first_value(x) over (order by i)) x2, coalesce(lead(y) over (order by i), first_value(y) over (order by i)) y2, coalesce(lead(no) over (order by i), first_value(no) over (order by i)) no2 from b)
    select jsonb_build_object('patok', max(n), 'keliling_m', round(sum(dist2d(x2 - x, y2 - y))::numeric, 2), 'luas_m2', case when max(n) >= 3 then round(abs(sum(x * y2 - x2 * y) / 2)::numeric, 2) end,
      'baris', jsonb_agg(jsonb_build_object('no', no, 'kode', k, 'x', x, 'y', y, 'z', z, 'ke', no2, 'jarak', round(dist2d(x2 - x, y2 - y)::numeric, 3), 'azimut', round(((degrees(atan2(x2 - x, y2 - y)) + 360)::numeric % 360), 4)) order by i)) into d from l;
    select case when count(*) >= 3 then st_makepolygon(st_addpoint(st_makeline(st_makepoint((b->>'x')::float8, (b->>'y')::float8) order by i), st_makepoint((d->'baris'->0->>'x')::float8, (d->'baris'->0->>'y')::float8))) end into g from jsonb_array_elements(d->'baris') with ordinality z(b, i);
    o := o || d || jsonb_build_object('sah', coalesce(st_isvalid(g), false), 'luas_proyek_m2', (select round(st_area(st_transform(boundary, e))::numeric, 2) from projects where id = a.project_id and boundary is not null));
  elsif a.job_type = 'bm_kontrol' and ids is not null then
    o := o || jsonb_build_object('baris', (select jsonb_agg(jsonb_build_object('no', point_no, 'kode', code, 'x', easting, 'y', northing, 'z', elevation, 'ket', description) order by point_no) from survey_points where file_id = any(ids) and (code_base(code) in ('bm','bmc','tbm','cp','gcp') or not exists (select 1 from survey_points where file_id = any(ids) and code_base(code) in ('bm','bmc','tbm','cp','gcp'))))); end if;
  return o || jsonb_build_object('surface', (select jsonb_agg(jsonb_build_object('id', id, 'nama', name, 'jenis', kind, 'luas_m2', area_2d_m2, 'z_min', z_min, 'z_max', z_max, 'z_rata', z_mean, 'titik', n_points, 'segitiga', n_triangles, 'lereng', stats->'lereng_rata_pct', 'kelas_lereng', stats->'kelas_lereng', 'anomali', stats->'anomali'->'jumlah', 'at', created_at) order by created_at desc) from surfaces where assignment_id = p),
    'volume', (select jsonb_agg(jsonb_build_object('id', id, 'nama', name, 'galian', cut_m3, 'timbunan', fill_m3, 'netto', net_m3, 'luas_galian', cut_area_m2, 'luas_timbunan', fill_area_m2, 'sel', cell_size, 'batas', boundary_source, 'at', created_at) order by created_at desc) from surface_comparisons where assignment_id = p)); end $$;

create or replace function job_summary(p uuid) returns text language plpgsql stable security definer set search_path = public as $$
declare r jsonb := job_result(p); v jsonb; s text; begin
  if not (r->>'siap')::boolean then return null; end if;
  s := (r->>'titik') || ' titik lolos QA/QC' || case when r->>'z_min' is not null then format(', elevasi %s s/d %s m', round((r->>'z_min')::numeric, 2), round((r->>'z_max')::numeric, 2)) else '' end || '.';
  if coalesce((r->>'terukur')::int, 0) > 0 then s := s || format(E'\n%s dari %s titik rencana terukur. Selisih horizontal rata-rata %s cm, maksimum %s cm%s.', r->>'terukur', r->>'rencana', r->>'dh_rata', r->>'dh_maks', case when r->>'dz_maks' is not null then format('; vertikal maksimum %s cm', r->>'dz_maks') else '' end)
    || case when r->>'tol_h_cm' is not null or r->>'tol_v_cm' is not null then format(' %s titik masuk toleransi, %s di luar.', r->>'lolos', r->>'luar') else '' end; end if;
  if r->>'jenis' = 'batas' and r->>'luas_m2' is not null then s := s || format(E'\n%s patok, keliling %s m, luas %s m2.%s', r->>'patok', r->>'keliling_m', r->>'luas_m2', case when not (r->>'sah')::boolean then ' Urutan patok perlu diperiksa.' else '' end); end if;
  v := r->'surface'->0; if v is not null and v <> 'null' then s := s || format(E'\nSurface %s: luas %s ha, elevasi %s s/d %s m.', v->>'nama', round((v->>'luas_m2')::numeric / 1e4, 3), round((v->>'z_min')::numeric, 2), round((v->>'z_max')::numeric, 2)); end if;
  v := r->'volume'->0; if v is not null and v <> 'null' then s := s || format(E'\nVolume %s: galian %s m3, timbunan %s m3, netto %s m3.', v->>'nama', round((v->>'galian')::numeric, 1), round((v->>'timbunan')::numeric, 1), round((v->>'netto')::numeric, 1)); end if;
  return regexp_replace(s, '(\d)\.(\d)', '\1,\2', 'g'); end $$;

create or replace function job_room(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$ begin
  if not can_see_assignment(p) then raise exception 'Job tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  return (select jsonb_build_object('id', a.id, 'code', a.job_code, 'title', a.title, 'object', a.object_name, 'type', a.job_type, 'type_name', t.name, 'category', a.category, 'sow', a.sow_code, 'sow_ok', not has_role('data_processor') or a.category = 'lapangan' or a.sow_code is null or a.sow_code = any(my_sow()), 'status', a.status, 'desc', a.description, 'work_date', a.work_date, 'due', a.due_date, 'target_ha', a.target_area_ha, 'target_titik', a.target_points,
      'minta', t.data_required, 'hasil', t.output, 'pic', (select full_name from profiles where id = a.assigned_to), 'pic_id', a.assigned_to, 'tim', (select jsonb_agg(full_name) from profiles where id = any(a.team_member_ids)), 'wo', (select code || ' — ' || title from work_orders where id = a.work_order_id), 'lokasi', l.name,
      'proyek', jsonb_build_object('id', p.id, 'code', p.code, 'name', p.name, 'epsg', p.utm_epsg, 'crs', p.crs_horizontal, 'datum', p.crs_vertical, 'spec', p.spec, 'batas', case when p.boundary is not null then st_asgeojson(p.boundary, 7)::jsonb end, 'luas_ha', round((st_area(p.boundary::geography) / 1e4)::numeric, 3), 'tim', r.code, 'tim_nama', r.name),
      'steps', job_steps(a.id), 'ringkasan', job_summary(a.id),
      'kiriman', (select jsonb_agg(jsonb_build_object('id', h.id, 'status', h.status, 'kind', h.kind, 'dari', (select full_name from profiles where id = h.from_user), 'ke', (select full_name from profiles where id = h.to_user), 'at', h.sent_at, 'note', h.note, 'kembali', h.returned_note, 'foto', coalesce(array_length(h.photo_paths, 1), 0)) order by h.sent_at desc) from data_handovers h where h.assignment_id = a.id),
      'berkas', (select jsonb_agg(jsonb_build_object('id', f.id, 'nama', coalesce(f.std_name, f.file_name), 'asli', f.file_name, 'format', f.format, 'stage', f.stage, 'peran', f.peran, 'bucket', f.bucket, 'path', f.storage_path, 'produk', f.metadata->>'product', 'induk', f.parent_file_id, 'handover', f.handover_id, 'at', f.uploaded_at, 'dok', is_doc_file(f.file_name), 'alat', (select code from equipment where id = f.equipment_id), 'tgl', f.survey_date,
          'titik', (select count(*) from survey_points s where s.file_id = f.id), 'qa', file_qa(f.id), 'qa_run', q.id, 'skor', q.score, 'kritis', q.n_critical, 'peringatan', q.n_warning, 'qa_at', q.run_at, 'ok', qa_ok(f.id), 'lepas', f.qa_release_note) order by f.uploaded_at) from survey_files f left join lateral (select * from qaqc_runs q where q.file_id = f.id order by run_at desc limit 1) q on true where f.assignment_id = a.id),
      'antrean', (select jsonb_agg(jsonb_build_object('id', j.id, 'kind', j.kind, 'status', j.status, 'progress', j.progress, 'message', j.message, 'at', j.requested_at) order by j.requested_at desc) from processing_jobs j where j.assignment_id = a.id),
      'analisis', (select jsonb_agg(jsonb_build_object('id', x.id, 'kind', x.kind, 'at', x.run_at, 'result', x.result) order by x.run_at desc) from analysis_runs x where x.assignment_id = a.id),
      'produk', (select jsonb_agg(jsonb_build_object('id', d.id, 'kind', d.kind, 'title', d.title, 'status', d.status, 'c3d', d.civil3d_status, 'due', d.due_date, 'file_id', d.file_id) order by d.created_at desc) from deliverables d where d.assignment_id = a.id),
      'laporan', (select jsonb_agg(jsonb_build_object('id', z.id, 'status', z.status, 'summary', z.summary, 'issues', z.issues, 'oleh', (select full_name from profiles where id = z.submitted_by), 'at', z.submitted_at, 'tinjau', (select full_name from profiles where id = z.reviewed_by), 'tinjau_at', z.reviewed_at, 'note', z.review_note) order by z.submitted_at desc) from processing_reports z where z.assignment_id = a.id),
      'harian', (select count(*) from field_reports where assignment_id = a.id), 'alat', (select jsonb_agg(distinct jsonb_build_object('code', e.code, 'nama', concat_ws(' ', e.brand_model), 'kalibrasi', equipment_cal_status(e.id))) from equipment e where e.id in (select equipment_id from survey_files where assignment_id = a.id union select unnest(equipment_ids) from field_checkins where assignment_id = a.id)),
      'tutup', (select jsonb_build_object('oleh', pf.full_name, 'at', x.decided_at) from approvals x join profiles pf on pf.id = x.decided_by where x.entity_id = a.id and x.entity_type = 'assignment' and x.decision = 'approved' order by x.decided_at desc limit 1))
    from assignments a join projects p on p.id = a.project_id join regions r on r.id = p.region_id left join ref_job_type t on t.key = a.job_type left join ref_location l on l.id = a.location_id where a.id = job_room.p); end $$;
create or replace function job_points(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$ begin if not can_see_assignment(p) then return null; end if;
  return (select jsonb_agg(jsonb_build_array(round(lat::numeric, 7), round(lon::numeric, 7), point_no, code, elevation, r)) from (select s.lat, s.lon, s.point_no, s.code, s.elevation, f.peran r from survey_files f join survey_points s on s.file_id = f.id
    where s.lat is not null and (f.id in (select id from job_point_files(p)) or f.assignment_id = p and f.peran = 'rencana' and f.stage = 'raw') order by f.peran, s.id limit 3000) z); end $$;
create or replace function bind_analysis(p_run uuid, p_assignment uuid) returns void language plpgsql security definer set search_path = public as $$ begin
  update analysis_runs x set assignment_id = p_assignment from assignments a where x.id = p_run and x.run_by = auth.uid() and a.id = p_assignment and a.project_id = x.project_id and can_see_assignment(a.id);
  if not found then raise exception 'Analisis dan job tidak cocok.'; end if; end $$;

-- F. Batas proyek ------------------------------------------------------
create or replace function geo_poly(p jsonb, p_epsg int) returns geometry language plpgsql immutable set search_path = public as $$ declare g geometry; begin
  g := st_setsrid(st_force2d(st_geomfromgeojson(p::text)), p_epsg); if p_epsg <> 4326 then g := st_transform(g, 4326); end if;
  g := st_multi(st_collectionextract(st_makevalid(g), 3)); if g is null or st_isempty(g) then raise exception 'Berkas tidak berisi poligon tertutup.'; end if;
  if st_xmin(g) < 94 or st_xmax(g) > 142 or st_ymin(g) < -12 or st_ymax(g) > 7 then raise exception 'Koordinat di luar Indonesia. Periksa pilihan sistem koordinat (EPSG).'; end if; return g; end $$;
create or replace function boundary_preview(p_geojson jsonb, p_epsg int) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('geojson', st_asgeojson(g, 7)::jsonb, 'luas_ha', round((st_area(g::geography) / 1e4)::numeric, 3)) from geo_poly(p_geojson, p_epsg) g where my_role() is not null $$;
create or replace function set_boundary(p_location uuid, p_project uuid, p_geojson jsonb, p_epsg int, p_source text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare v uuid := p_project; g geometry; had boolean; begin
  if not (is_section_head() or has_role('data_processor')) then raise exception 'Batas proyek diisi Section Head atau Data Processing.'; end if;
  if p_location is not null then if has_role('data_processor') and not p_location in (select visible_locations()) then raise exception 'Blok di luar wilayah kerja Anda.'; end if; v := location_project(p_location); end if;
  if v is null or not can_see_project(v) then raise exception 'Proyek tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  select boundary is not null into had from projects where id = v; if had and not is_section_head() then raise exception 'Batas proyek sudah ada. Penggantian batas hanya oleh Section Head.'; end if;
  g := geo_poly(p_geojson, p_epsg); if st_area(g::geography) < 10 then raise exception 'Luas poligon kurang dari 10 m2. Periksa berkas atau sistem koordinatnya.'; end if;
  update projects set boundary = g, spec = coalesce(spec, '{}') || jsonb_build_object('sumber_batas', p_source), updated_at = now() where id = v;
  update ref_location set lat = st_y(st_pointonsurface(g)), lon = st_x(st_pointonsurface(g)) where project_id = v and kind <> 'umum' and lat is null;
  return jsonb_build_object('project_id', v, 'luas_ha', round((st_area(g::geography) / 1e4)::numeric, 3), 'mengganti', had); end $$;

-- G. SOW per peran -----------------------------------------------------
-- bawaan mengikuti RACI Lingkup Kerja; SOW per personel di Wilayah Kerja menggantikan bawaan ini
do $$ declare s text := pg_get_functiondef('my_scope()'::regprocedure); begin if s not like '%my_sow%' then
  execute replace(s, 'coalesce((select to_jsonb(sow_codes) from personnel where id = d.p), ''[]'')', 'to_jsonb(my_sow())'); end if; end $$;
do $$ begin perform set_config('lgip.bypass_guard', 'on', true); update assignments a set sow_code = t.sow_code from ref_job_type t where t.key = a.job_type and t.sow_code is distinct from a.sow_code and not exists (select 1 from work_orders w where w.id = a.work_order_id and w.sow_code = a.sow_code); perform set_config('lgip.bypass_guard', 'off', true); end $$;
create or replace function job_sow_guard() returns trigger language plpgsql security definer set search_path = public as $$ declare n text; begin
  if new.sow_code is null or tg_op = 'UPDATE' and new.job_type is distinct from old.job_type and new.sow_code is not distinct from old.sow_code then new.sow_code := coalesce((select sow_code from ref_job_type where key = new.job_type), new.sow_code); end if;
  if new.sow_code is null or new.assigned_to is null or auth.uid() is null or current_setting('lgip.bypass_guard', true) = 'on' then return new; end if;
  if tg_op = 'INSERT' or (new.assigned_to, new.sow_code) is distinct from (old.assigned_to, old.sow_code) then
    select full_name into n from personnel where profile_id = new.assigned_to and position::text in ('surveyor','asisten_surveyor','data_processor') and not new.sow_code = any(eff_sow(id)) limit 1;
    if n is not null then raise exception 'SOW % belum ditetapkan untuk %. Ubah di menu Wilayah Kerja, atau pilih orang lain.', new.sow_code, n; end if; end if;
  return new; end $$;
drop trigger if exists trg_zy_job_sow on assignments; create trigger trg_zy_job_sow before insert or update of job_type, assigned_to on assignments for each row execute function job_sow_guard();

do $$ declare f text; begin
  foreach f in array array['file_job(uuid[])','bind_job()','processing_gate()','report_gate()','deliverable_gate()','job_finalize()','job_sow_guard()','job_steps(uuid)','job_point_files(uuid)','eff_sow(uuid)','job_summary(uuid)','geo_poly(jsonb,integer)'] loop execute 'revoke execute on function ' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['file_qa(uuid)','qa_ok(uuid)','qa_release(uuid,text)','set_file_role(uuid,text)','job_rooms()','job_room(uuid)','job_result(uuid)','job_points(uuid)','bind_analysis(uuid,uuid)','boundary_preview(jsonb,integer)','set_boundary(uuid,uuid,jsonb,integer,text)','role_sow(text)','my_sow()','pt_key(text)','dist2d(double precision,double precision)'] loop
    execute 'revoke execute on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop; end $$;
notify pgrst, 'reload schema';
