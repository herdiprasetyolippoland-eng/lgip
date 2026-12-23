-- =====================================================================
-- LGIP v0.8.2 — nama berkas menurut kriteria data, chat PIC dengan Data Processing dan Section Head, percepatan akses, kesehatan sistem
-- Jalankan setelah 23_v081.sql. Aman dijalankan ulang.
-- =====================================================================

-- 1. NAMA BERKAS. Kiriman PIC: 0.0_KODEJOB (RAW), 0.1_KODEJOB (gambar), 0.3_KODEJOB (berita acara); berkas berikutnya pada kriteria yang sama -02, -03, dst.
create or replace function file_std_name() returns trigger language plpgsql security definer set search_path = public as $$
declare v_code text; v_kind text; v_n int; v_base text; v_ext text; begin
  if tg_op = 'INSERT' then new.std_name := null; end if;
  if new.assignment_id is null and new.parent_file_id is not null then new.assignment_id := (select assignment_id from survey_files where id = new.parent_file_id); end if;
  select job_code into v_code from assignments where id = new.assignment_id; if v_code is null then return new; end if;
  v_ext := coalesce(lower(substring(new.file_name from '\.[A-Za-z0-9]{1,8}$')), ''); perform pg_advisory_xact_lock(hashtext(v_code));
  if new.stage = 'raw' and not coalesce(new.metadata ? 'product', false) then
    v_base := case bagian_berkas(new.peran, new.format, new.file_name) when 'gambar' then '0.1_' || v_code when 'berita_acara' then '0.3_' || v_code when 'foto' then 'FOTO_' || v_code else '0.0_' || v_code || case when new.peran = 'rencana' then '_RENCANA' else '' end end;
    if new.std_name ~ ('^' || regexp_replace(v_base, '([.\\+*?()\[\]{}|^$])', '\\\1', 'g') || '(-\d{2,})?(\.[a-z0-9]+)?$') then return new; end if;   -- kriteria tidak berubah: nomor tetap
    select coalesce(max(coalesce(substring(substr(std_name, length(v_base) + 1) from '^-(\d{2,})(?:\.|$)')::int, 1)), 0) + 1 into v_n from survey_files
      where assignment_id = new.assignment_id and id <> new.id and left(std_name, length(v_base)) = v_base and substr(std_name, length(v_base) + 1) ~ '^(-\d{2,})?(\.[a-z0-9]+)?$';
    new.std_name := v_base || case when v_n > 1 then '-' || lpad(v_n::text, greatest(2, length(v_n::text)), '0') else '' end || v_ext; return new; end if;
  v_kind := case when new.metadata ? 'product' then upper(regexp_replace(new.metadata->>'product', '[^A-Za-z0-9]', '', 'g')) when new.peran = 'gambar' then 'GAMBAR' when new.peran = 'berita_acara' then 'BA' when is_doc_file(new.file_name) then 'DOK' when new.peran = 'rencana' then 'RENCANA' else case new.stage when 'raw' then 'RAW' when 'processed' then 'OLAH' when 'validated' then 'VALID' else 'FINAL' end end;
  v_base := concat_ws('_', v_code, to_char(coalesce(new.survey_date, (now() at time zone 'Asia/Jakarta')::date), 'YYYYMMDD'), v_kind);
  select count(*) + 1 into v_n from survey_files where assignment_id = new.assignment_id and id <> new.id and std_name like v_code || '\_%\_' || v_kind || '\_v%';
  new.std_name := v_base || '_v' || lpad(v_n::text, 2, '0') || v_ext; return new; end $$;
do $$ declare r record; begin   -- berkas mentah yang masih memakai pola lama
  for r in select id from survey_files where stage = 'raw' and assignment_id is not null and not coalesce(metadata ? 'product', false) and coalesce(std_name, '') !~ '^(0\.[013]|FOTO)_' order by uploaded_at, id loop update survey_files set std_name = null, assignment_id = assignment_id where id = r.id; end loop; end $$;
-- kode job berubah: nama berkas ikut
create or replace function file_rename_job() returns trigger language plpgsql security definer set search_path = public as $$ begin
  update survey_files set std_name = replace(std_name, old.job_code, new.job_code) where assignment_id = new.id and position(old.job_code in std_name) > 0; return null; end $$;
drop trigger if exists trg_file_rename_job on assignments; create trigger trg_file_rename_job after update on assignments for each row when (old.job_code is distinct from new.job_code) execute function file_rename_job();
revoke execute on function file_std_name(), file_rename_job() from public, anon, authenticated;
-- daftar kiriman, antrean putusan dan mutu berkas memakai nama itu
do $$ declare v text; s text; o text; begin
  foreach v in array array['v_handovers','v_review_queue','v_quality_files'] loop s := pg_get_viewdef(v::regclass, true); o := s;
    if s like '%std_name%' then continue; end if;
    s := replace(s, $a$'file_name', f.file_name,$a$, $a$'file_name', COALESCE(f.std_name, f.file_name), 'asli', f.file_name,$a$); s := replace(s, '((f.file_name || ', '((COALESCE(f.std_name, f.file_name) || '); s := regexp_replace(s, E'\n    f\\.file_name,', E'\n    COALESCE(f.std_name, f.file_name) AS file_name,');
    if s = o then raise exception 'Tampilan % berbeda dari versi yang diharapkan.', v; end if; execute format('create or replace view %I with (security_invoker = true) as %s', v, s); end loop; end $$;

-- 2. CHAT. Satu ruang tetap per PIC Surveyor: PIC itu, Data Processing wilayahnya, dan Section Head. Tidak ada ruang antar-PIC.
drop policy if exists chat_read on chat_messages; drop policy if exists chat_insert on chat_messages;
alter table chat_messages add column if not exists pic_id uuid references profiles(id) on delete cascade;
do $$ declare c text; begin for c in select conname from pg_constraint where conrelid = 'chat_messages'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%num_nonnulls%' loop execute format('alter table chat_messages drop constraint %I', c); end loop; end $$;
delete from chat_messages where pic_id is null; alter table chat_messages alter column pic_id set not null; delete from chat_reads where ruang !~ '^pic:';
create index if not exists chat_pic_idx on chat_messages (pic_id, created_at desc); alter table notifications add column if not exists ruang text;
drop function if exists chat_boleh(uuid, smallint); drop function if exists chat_isi(uuid, smallint);
create or replace function chat_dp_pic(p_dp uuid, p_pic uuid) returns boolean language sql stable security definer set search_path = public as $$   -- satu tim, atau satu blok wilayah kerja
  select exists (select 1 from profiles d, profiles s where d.id = p_dp and s.id = p_pic and d.region_id = s.region_id) or exists (select 1 from location_scope a join personnel pa on pa.id = a.personnel_id join location_scope b on b.location_id = a.location_id join personnel pb on pb.id = b.personnel_id where a.duty = 'dp' and b.duty = 'pic' and pa.profile_id = p_dp and pb.profile_id = p_pic) $$;
create or replace function chat_boleh(p_pic uuid) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(exists (select 1 from profiles where id = p_pic and role = 'surveyor') and case my_role()::text when 'surveyor' then p_pic = auth.uid() when 'data_processor' then chat_dp_pic(auth.uid(), p_pic) when 'team_leader' then true when 'admin' then true else false end, false) $$;
create policy chat_read on chat_messages for select to authenticated using (chat_boleh(pic_id));
create policy chat_insert on chat_messages for insert to authenticated with check (user_id = auth.uid() and chat_boleh(pic_id));
create or replace function chat_cap() returns trigger language plpgsql security definer set search_path = public as $$ begin new.created_at := clock_timestamp(); new.body := btrim(new.body); new.region_id := null;
  if new.assignment_id is not null and not exists (select 1 from assignments a where a.id = new.assignment_id and (a.assigned_to = new.pic_id or new.pic_id = any(a.team_member_ids))) then new.assignment_id := null; end if; return new; end $$;
create or replace function chat_anggota(p_pic uuid) returns uuid[] language sql stable security definer set search_path = public as $$ select array(select id from profiles p where p.active and (p.id = p_pic or p.role in ('team_leader','admin') or p.role = 'data_processor' and chat_dp_pic(p.id, p_pic))) $$;
create or replace function chat_ruang() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('ruang', 'pic:' || p.id, 'pic', p.id, 'nama', p.full_name, 'tim', g.name, 'anggota', (select string_agg(x.full_name, ', ' order by x.role::text, x.full_name) from profiles x where x.id = any(chat_anggota(p.id)) and x.id not in (p.id, auth.uid())),
      'body', m.body, 'at', m.at, 'dari', m.dari, 'baru', (select count(*) from chat_messages c where c.pic_id = p.id and c.user_id <> auth.uid() and c.created_at > coalesce(b.read_at, '-infinity'))) order by m.at desc nulls last, p.full_name), '[]')
  from profiles p left join regions g on g.id = p.region_id left join chat_reads b on b.user_id = auth.uid() and b.ruang = 'pic:' || p.id
    left join lateral (select c.body, c.created_at as at, y.full_name as dari from chat_messages c join profiles y on y.id = c.user_id where c.pic_id = p.id order by c.created_at desc limit 1) m on true
  where p.role = 'surveyor' and (p.active or m.at is not null) and chat_boleh(p.id) $$;
create or replace function chat_isi(p_pic uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$ begin
  if not chat_boleh(p_pic) then raise exception 'Chat ini hanya untuk PIC Surveyor yang bersangkutan, Data Processing wilayahnya, dan Section Head.'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(z) order by z.at), '[]') from (select c.id, c.body, c.created_at as at, c.user_id as dari_id, p.full_name as dari, p.role::text as peran, c.assignment_id as job, a.job_code as kode from chat_messages c join profiles p on p.id = c.user_id left join assignments a on a.id = c.assignment_id where c.pic_id = p_pic order by c.created_at desc limit 200) z); end $$;
create or replace function chat_dibaca(p_ruang text) returns void language plpgsql security definer set search_path = public as $$ begin
  insert into chat_reads (user_id, ruang, read_at) values (auth.uid(), p_ruang, clock_timestamp()) on conflict (user_id, ruang) do update set read_at = excluded.read_at;
  update notifications set read_at = now() where user_id = auth.uid() and read_at is null and kind = 'chat' and ruang = p_ruang; end $$;
create or replace function chat_notify() returns trigger language plpgsql security definer set search_path = public as $$ declare u uuid; b text; r text := 'pic:' || new.pic_id; n text; begin
  select full_name || ': ' || coalesce('[' || (select job_code from assignments where id = new.assignment_id) || '] ', '') || left(new.body, 140) into b from profiles where id = new.user_id; select full_name into n from profiles where id = new.pic_id;
  foreach u in array chat_anggota(new.pic_id) loop if u = new.user_id then continue; end if;
    update notifications set body = b, created_at = now() where user_id = u and kind = 'chat' and ruang = r and read_at is null;
    if not found then insert into notifications (user_id, kind, title, body, ruang) values (u, 'chat', case when u = new.pic_id then 'Chat Data Processing dan Section Head' else 'Chat ' || n end, b, r); end if; end loop; return new; end $$;

-- 3. PERCEPATAN. Hak lihat dihitung sekali per permintaan, bukan sekali per baris. Isi hak akses tidak berubah.
create index if not exists assignments_project_idx on assignments (project_id); create index if not exists assignments_team_idx on assignments using gin (team_member_ids); create index if not exists assignments_status_due_idx on assignments (status, due_date); create index if not exists assignments_updated_idx on assignments (status, updated_at desc);
create index if not exists ref_location_project_idx on ref_location (project_id); create index if not exists handovers_project_idx on data_handovers (project_id, to_user); create index if not exists handovers_sent_idx on data_handovers (sent_at desc); create index if not exists files_uploaded_idx on survey_files (uploaded_at desc); create index if not exists files_parent_idx on survey_files (parent_file_id) where parent_file_id is not null;
create index if not exists reports_created_idx on field_reports (created_at desc); create index if not exists qaqc_project_idx on qaqc_runs (project_id, file_id, run_at desc); create index if not exists photos_report_idx on field_photos (report_id); create index if not exists notifications_as_idx on notifications (assignment_id); create index if not exists alerts_project_idx on alerts (project_id, status); create index if not exists dpdaily_as_idx on dp_daily_reports using gin (assignment_ids);
create or replace function dp_sees_project(x uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from ref_location l join location_scope s on s.location_id = l.id and s.duty = 'dp' where l.project_id = x and s.personnel_id = my_personnel()) or exists (select 1 from ref_location l where l.project_id = x and l.kind = 'umum' and l.region_id = my_region())
    or exists (select 1 from assignments a where a.project_id = x and (a.assigned_to = auth.uid() or auth.uid() = any(a.team_member_ids))) or exists (select 1 from data_handovers h where h.project_id = x and h.to_user = auth.uid())
    or exists (select 1 from projects p where p.id = x and p.region_id = my_region()) and not exists (select 1 from ref_location l where l.project_id = x) $$;
create or replace function dp_sees_job(a uuid) returns boolean language sql stable security definer set search_path = public as $$ select coalesce((select dp_sees_project(s.project_id) from assignments s where s.id = a), false) $$;
create or replace function visible_jobs() returns setof uuid language plpgsql stable security definer set search_path = public as $$ declare r text := my_role()::text; u uuid := auth.uid(); begin   -- isinya sama dengan can_see_assignment()
  if r = 'data_processor' then return query select a.id from assignments a where a.assigned_to = u or a.team_member_ids @> array[u] or a.project_id in (select dp_projects());
  elsif r is null or r in ('surveyor','asisten_surveyor') then return query select a.id from assignments a where a.assigned_to = u or a.team_member_ids @> array[u];
  else return query select a.id from assignments a where a.assigned_to = u or a.team_member_ids @> array[u] or exists (select 1 from projects p where p.id = a.project_id and can_see_region(p.region_id)); end if; end $$;
create or replace function visible_people() returns setof uuid language sql stable security definer set search_path = public as $$
  with j as materialized (select a.id, a.assigned_to, a.team_member_ids from assignments a where a.id in (select visible_jobs()))
  select id from profiles where region_id = my_region() or region_id is null or role in ('team_leader','admin','head_geodetic','executive')
  union select assigned_to from j where assigned_to is not null union select unnest(team_member_ids) from j
  union select h.from_user from data_handovers h where h.to_user = auth.uid() or h.assignment_id in (select id from j)
  union select h.to_user from data_handovers h where h.from_user = auth.uid() or h.assignment_id in (select id from j)
  union select p.profile_id from location_scope s join personnel p on p.id = s.personnel_id where p.profile_id is not null
    and s.location_id in (select location_id from location_scope where personnel_id = my_personnel()) $$;
create or replace function visible_locations() returns setof uuid language sql stable security definer set search_path = public as $$
  select l.id from ref_location l where l.region_id = my_region() and (my_role() <> 'data_processor' or l.kind = 'umum' or not scope_defined(my_personnel()))
  union select location_id from location_scope where personnel_id = my_personnel()
  union select a.location_id from assignments a where a.location_id is not null and a.id in (select visible_jobs()) $$;
revoke execute on function visible_jobs(), dp_sees_project(uuid), chat_dp_pic(uuid,uuid), chat_anggota(uuid) from public, anon, authenticated; grant execute on function visible_jobs() to authenticated;
do $$ declare p record; q text; begin
  for p in select * from pg_policies where schemaname = 'public' and cmd in ('SELECT','ALL') and qual is not null and tablename <> 'chat_messages' loop q := p.qual;
    q := regexp_replace(q, '(?<![a-z_])(can_see_assignment|dp_sees_job)\(([a-z_.]+)\)', '(\2 IN (SELECT visible_jobs()))', 'g'); q := regexp_replace(q, '(?<![a-z_])my_job\(([a-z_.]+)\)', '((NOT (SELECT is_field_role())) OR (\1 IN (SELECT visible_jobs())))', 'g');
    q := regexp_replace(q, '(?<!SELECT )(?<![a-z_.])(is_all_region|is_field_role|is_scoped|is_section_head|my_role|my_region|my_personnel|auth\.uid)\(\)', '(SELECT \1())', 'g'); q := regexp_replace(q, '(?<!SELECT )(?<![a-z_.])has_role\(VARIADIC ARRAY\[([^]]*)\]\)', '(SELECT has_role(VARIADIC ARRAY[\1]))', 'g');
    if q <> p.qual then execute format('alter policy %I on public.%I using (%s)', p.policyname, p.tablename, q); end if; end loop; end $$;

-- jumlah titik per berkas dicatat saat titik masuk, tidak dihitung ulang setiap layar dibuka
create table if not exists titik_berkas (file_id uuid primary key references survey_files(id) on delete cascade, n bigint not null default 0); alter table titik_berkas enable row level security; revoke all on titik_berkas from anon, authenticated;
create or replace function titik_hitung() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if tg_op = 'INSERT' then insert into titik_berkas (file_id, n) select file_id, count(*) from baris where file_id is not null group by 1 order by 1 on conflict (file_id) do update set n = titik_berkas.n + excluded.n;
  else update titik_berkas t set n = greatest(0, t.n - x.c) from (select file_id, count(*) c from baris group by 1) x where x.file_id = t.file_id; end if; return null; end $$;
revoke execute on function titik_hitung() from public, anon, authenticated;
drop trigger if exists trg_titik_tambah on survey_points; create trigger trg_titik_tambah after insert on survey_points referencing new table as baris for each statement execute function titik_hitung();
drop trigger if exists trg_titik_hapus on survey_points; create trigger trg_titik_hapus after delete on survey_points referencing old table as baris for each statement execute function titik_hitung();
insert into titik_berkas (file_id, n) select file_id, count(*) from survey_points where file_id is not null group by 1 on conflict (file_id) do update set n = excluded.n;
create or replace function titik_proyek(p uuid) returns bigint language sql stable security definer set search_path = public as $$ select coalesce(sum(t.n), 0)::bigint from survey_files f join titik_berkas t on t.file_id = f.id where f.project_id = p and f.stage = 'raw' and p in (select visible_projects()) $$;
revoke execute on function titik_proyek(uuid) from public, anon; grant execute on function titik_proyek(uuid) to authenticated;
do $$ declare s text := pg_get_viewdef('v_project_health'::regclass, true); t text; begin if s not like '%titik_proyek%' then t := regexp_replace(s, '\( SELECT count\(\*\) AS count\s+FROM survey_points sp\s+WHERE sp\.project_id = p\.id AND sp\.stage = ''raw''::data_stage\) AS raw_points', 'titik_proyek(p.id) AS raw_points'); if t = s then raise exception 'v_project_health berbeda dari versi yang diharapkan.'; end if; execute 'create or replace view v_project_health with (security_invoker = true) as ' || t; end if; end $$;

-- fakta job: tiap hal dibaca sekali
create or replace function job_facts(p_assignment uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare b jsonb; ada boolean; o jsonb; begin
  if not can_see_assignment(p_assignment) then return null; end if; b := job_bagian(p_assignment); ada := job_has_data(p_assignment);
  select jsonb_build_object('checkin', (select min(at) from field_checkins where assignment_id = p_assignment and kind = 'check_in'), 'laporan', r.n, 'laporan_at', r.at, 'kiriman', h.n,
    'ada_data', ada and not exists (select 1 from jsonb_array_elements(b) x where (x->>'wajib')::boolean and x->>'st' in ('belum','perbaiki')), 'bagian', b, 'punya_raw', ada,
    'ho_status', h.st, 'ho_dikirim', h.kirim, 'ho_diterima', h.terima,
    'ho_kembali', (select max(y.returned_at) from data_handovers y where y.assignment_id = p_assignment and y.status = 'dikembalikan' and not exists (select 1 from data_handovers n where n.assignment_id = p_assignment and n.id <> y.id and n.sent_at >= y.returned_at)),
    'dp', h.dp, 'mentah', f.mentah, 'olahan', f.olahan, 'tervalidasi', f.valid, 'titik', f.titik,
    'qa', (select q.result::text from survey_files z join qaqc_runs q on q.file_id = z.id where z.assignment_id = p_assignment order by q.run_at desc limit 1), 'olah_status', pr.st, 'olah_at', pr.at,
    'harian_dp', (select count(*) from dp_daily_reports where assignment_ids @> array[p_assignment])) into o
  from (select count(*) n, max(created_at) at from field_reports where assignment_id = p_assignment) r,
    (select count(*) n, (array_agg(d.status order by case d.status when 'dikirim' then 0 when 'diterima' then 1 when 'dikembalikan' then 2 else 3 end, d.sent_at desc))[1] st, min(d.sent_at) filter (where d.status = 'dikirim') kirim, (array_agg((select full_name from profiles p where p.id = d.to_user) order by d.sent_at desc) filter (where d.to_user is not null))[1] dp,
       min(d.received_at) filter (where d.status = 'diterima' and exists (select 1 from survey_files z where z.handover_id = d.id and bagian_berkas(z.peran, z.format, z.file_name) in ('raw','gambar'))) terima from data_handovers d where d.assignment_id = p_assignment) h,
    (select count(*) filter (where z.stage = 'raw' and bagian_berkas(z.peran, z.format, z.file_name) = 'raw') mentah, count(*) filter (where z.stage <> 'raw') olahan, count(*) filter (where z.stage in ('validated','approved')) valid, coalesce(sum(t.n) filter (where z.stage = 'raw'), 0) titik from survey_files z left join titik_berkas t on t.file_id = z.id where z.assignment_id = p_assignment) f
    left join (select status::text st, coalesce(reviewed_at, submitted_at) at from processing_reports where assignment_id = p_assignment order by submitted_at desc limit 1) pr on true;
  return o; end $$;
-- ruang data: job selesai dibatasi 40 terbaru (60 hari), sisanya tetap ada di Papan Job
do $$ declare s text := pg_get_functiondef('job_rooms()'::regprocedure); t text; begin if s like '%visible_jobs%' then return; end if;
  t := replace(s, $a$(a.status <> 'approved' or a.updated_at > now() - interval '60 days') and can_see_assignment(a.id)$a$, $a$a.id in (select visible_jobs()) and (a.status <> 'approved' or a.id in (select z.id from assignments z where z.status = 'approved' and z.updated_at > now() - interval '60 days' and z.id in (select visible_jobs()) order by z.updated_at desc limit 40))$a$);
  if t = s then raise exception 'Fungsi job_rooms berbeda dari versi yang diharapkan.'; end if; execute t; end $$;

-- 4. KESEHATAN SISTEM untuk Section Head
create or replace function kesehatan_sistem() returns jsonb language plpgsql stable security definer set search_path = public as $$ declare c jsonb := null; begin
  if not is_section_head() then raise exception 'Hanya Section Head yang bisa melihat kesehatan sistem.'; end if;
  begin execute $q$select jsonb_build_object('at', max(start_time), 'gagal', count(*) filter (where status = 'failed')) from cron.job_run_details where start_time > now() - interval '1 day'$q$ into c; exception when others then c := null; end;
  return jsonb_build_object('sekarang', now(), 'worker', (select value #>> '{}' from app_setting where key = 'worker_terakhir'), 'cadangan', (select value #>> '{}' from app_setting where key = 'cadangan_terakhir'), 'jadwal', c,
    'antre', (select count(*) from processing_jobs where status = 'queued'), 'antre_sejak', (select min(requested_at) from processing_jobs where status = 'queued'), 'jalan', (select count(*) from processing_jobs where status = 'running'), 'gagal7', (select count(*) from processing_jobs where status = 'failed' and requested_at > now() - interval '7 days'),
    'tunggu_menit', (select round(avg(extract(epoch from finished_at - requested_at) / 60)::numeric, 1) from processing_jobs where status = 'done' and requested_at > now() - interval '30 days'),
    'db_mb', round(pg_database_size(current_database()) / 1048576.0, 1), 'berkas', (select count(*) from survey_files), 'berkas_mb', (select round(coalesce(sum(size_bytes), 0) / 1048576.0, 1) from survey_files where storage_path not like 'db://%'), 'titik', (select coalesce(sum(n), 0) from titik_berkas),
    'job_aktif', (select count(*) from assignments where status in ('planned','in_progress','returned','submitted')), 'tanpa_dp', (select count(*) from ref_location l where l.active and l.status = 'baku' and not exists (select 1 from location_scope s where s.location_id = l.id and s.duty = 'dp')), 'tanpa_pic', (select count(*) from ref_location l where l.active and l.status = 'baku' and not exists (select 1 from location_scope s where s.location_id = l.id and s.duty = 'pic')),
    'proyek_tanpa_batas', (select count(*) from projects p where p.boundary is null and exists (select 1 from assignments a where a.project_id = p.id and a.status in ('planned','in_progress','returned','submitted'))),
    'tim', (select coalesce(jsonb_agg(jsonb_build_object('nama', p.full_name, 'peran', p.role, 'at', greatest((select max(k.at) from field_checkins k where k.user_id = p.id), (select max(r.created_at) from field_reports r where r.user_id = p.id), (select max(d.created_at) from dp_daily_reports d where d.user_id = p.id), (select max(h.received_at) from data_handovers h where h.received_by = p.id), (select max(z.submitted_at) from processing_reports z where z.submitted_by = p.id), (select max(c.created_at) from chat_messages c where c.user_id = p.id))) order by p.full_name), '[]') from profiles p where p.active and p.role in ('surveyor','data_processor'))); end $$;
do $$ declare f text; begin foreach f in array array['chat_boleh(uuid)','chat_ruang()','chat_isi(uuid)','chat_dibaca(text)','kesehatan_sistem()'] loop execute 'revoke execute on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop;
  foreach f in array array['chat_notify()','chat_cap()'] loop execute 'revoke execute on function ' || f || ' from public, anon, authenticated'; end loop; end $$;
notify pgrst, 'reload schema';
