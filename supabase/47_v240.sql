-- LGIP v2.4.0: hitungan berkas sesuai penyimpanan, prioritas job P1 sampai P4. Aman dijalankan ulang.
-- ---------- 1. prioritas menurut klasifikasi ----------
-- Keputusan Section Head 26 Desember 2026. Tenggat tetap yang utama; prioritas mengurutkan job yang tenggatnya sama
create or replace function prioritas_klas(p text) returns smallint language sql immutable set search_path = public as $$
  select (case p when 'LAC' then 1 when 'MPL' then 1 when 'TOP' then 2 when 'DBS' then 2 when 'ENG' then 3 when 'PROJ' then 4 end)::smallint $$;
alter table assignments add column if not exists prio smallint generated always as (prioritas_klas(klas)) stored;
comment on column assignments.prio is 'P1 sampai P4, dihitung dari klasifikasi. Kolom priority lama tidak lagi dipakai untuk job.';
do $$ declare d text := rtrim(trim(pg_get_viewdef('v_job_board'::regclass)), ';'); a text := 'WHERE (z.id = s.id)) AS opsi'; begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'v_job_board' and column_name = 'prio') then
    if position(a in d) = 0 then raise exception 'Tampilan v_job_board berbeda dari versi yang diharapkan.'; end if;
    execute 'create or replace view v_job_board with (security_invoker = on) as ' || replace(d, a, a || ', prioritas_klas((select z.klas from assignments z where z.id = s.id)) as prio'); end if; end $$;
do $$ declare s text := pg_get_functiondef('job_rooms()'::regprocedure); begin if position('a.prio' in s) = 0 then
  if position('a.due_date, a.job_code)' in s) = 0 or position('''due'', a.due_date' in s) = 0 then raise exception 'Fungsi job_rooms berbeda dari versi yang diharapkan.'; end if;
  execute replace(replace(s, 'a.due_date, a.job_code)', 'a.due_date, a.prio nulls last, a.job_code)'), '''due'', a.due_date', '''due'', a.due_date, ''prio'', a.prio'); end if; end $$;

-- urutan pengerjaan di antara job PIC yang sama dengan tenggat yang sama. Aturan yang sama ada di field/www/v240.js (sebaya24)
create or replace function urutan_tenggat(p_id uuid) returns text language sql stable security definer set search_path = public as $$
  with j as (select * from assignments where id = p_id), k as (select a.id, row_number() over (order by a.prio nulls last, a.work_date, a.created_at, a.id) as ke, count(*) over () as n from assignments a, j
    where a.assigned_to = j.assigned_to and a.due_date = j.due_date and a.status in ('planned','in_progress','returned') and a.job_approval = 'approved' and not a.on_hold and a.kerja #>> array[case when a.category = 'studio' then 'studio' else 'lapangan' end, 'selesai'] is null)
  select format('kerjakan ke-%s dari %s job bertenggat sama', ke, n) from k where id = p_id and n > 1 $$;
do $$ declare s text := pg_get_functiondef('job_notify()'::regprocedure); a text := 'to_char(new.due_date, ''DD-MM-YYYY'')'; begin if position('urutan_tenggat' in s) = 0 then
  if position(a in s) = 0 then raise exception 'Fungsi job_notify berbeda dari versi yang diharapkan.'; end if;
  execute replace(s, a, a || ' || coalesce('' · prioritas P'' || new.prio, '''') || coalesce('' · '' || urutan_tenggat(new.id), '''')'); end if; end $$;

-- ---------- 2. isi penyimpanan berkas yang sebenarnya ----------
insert into app_setting (key, value) values ('batas_mb', '{"db":500,"berkas":1000}') on conflict (key) do nothing;
create or replace function isi_penyimpanan() returns jsonb language sql stable security definer set search_path = public as $$
  with o as (select bucket_id b, name n, coalesce((to_jsonb(x) #>> '{metadata,size}')::bigint, 0) u from storage.objects x where name not like '%.emptyFolderPlaceholder'),
  j as (select u, case when b = 'field-photos' then 'foto' when b = 'raw-survey' then 'mentah' when b = 'deliverables' then 'serahan' when b = 'reference' and n like 'geoid/%' then 'geoid' when b = 'reference' and n like 'titik/%' then 'foto_titik' when b = 'reference' and n like 'kalibrasi/%' then 'kalibrasi' when b = 'reference' then 'acuan'
    when split_part(n, '/', 2) = 'input' then 'data_kerja' when split_part(n, '/', 2) = 'lama' then 'data_lama' else 'olahan' end k from o)
  select jsonb_build_object('n', (select count(*) from j), 'bita', (select coalesce(sum(u), 0) from j), 'jenis', (select coalesce(jsonb_agg(jsonb_build_object('k', k, 'n', n, 'bita', s) order by s desc, k), '[]') from (select k, count(*) n, sum(u) s from j group by k) q)) $$;
do $$ declare s text := pg_get_functiondef('kesehatan_sistem()'::regprocedure); a text := '''berkas'', (select count(*) from survey_files), ''berkas_mb'', (select round(coalesce(sum(size_bytes), 0) / 1048576.0, 1) from survey_files where storage_path not like ''db://%'')'; begin if position('isi_penyimpanan' in s) = 0 then
  if position(a in s) = 0 then raise exception 'Fungsi kesehatan_sistem berbeda dari versi yang diharapkan.'; end if;
  execute replace(s, a, '''simpan'', isi_penyimpanan(), ''batas'', (select value from app_setting where key = ''batas_mb''), ''berkas'', (select count(*) from storage.objects), ''berkas_mb'', (select round((isi_penyimpanan()->>''bita'')::numeric / 1048576, 1))'); end if; end $$;
-- satu pemberitahuan saat naik melewati 70% dan satu lagi saat melewati 90%; turun lalu naik lagi berarti diberi tahu lagi
create or replace function cek_kapasitas() returns void language plpgsql security definer set search_path = public as $$
declare b jsonb := (select value from app_setting where key = 'batas_mb'); lama jsonb := coalesce((select value from app_setting where key = 'kapasitas_level'), '{}'); baru jsonb := '{}'; r record; t int; begin
  for r in select 'db' k, 'Database' l, pg_database_size(current_database()) / 1048576.0 mb union all select 'berkas', 'Penyimpanan berkas', (isi_penyimpanan()->>'bita')::numeric / 1048576 loop
    t := case when r.mb >= 0.9 * (b->>r.k)::numeric then 90 when r.mb >= 0.7 * (b->>r.k)::numeric then 70 else 0 end; baru := baru || jsonb_build_object(r.k, t);
    if t > coalesce((lama->>r.k)::int, 0) then perform notify_users(array(select id from profiles where active and role in ('team_leader','admin')), 'kapasitas', format('%s terpakai %s%%', r.l, round(100 * r.mb / (b->>r.k)::numeric)), format('%s MB dari %s MB. Rinciannya di Portal, Kesehatan sistem.', round(r.mb), b->>r.k), null); end if; end loop;
  if baru is distinct from lama then insert into app_setting (key, value) values ('kapasitas_level', baru) on conflict (key) do update set value = excluded.value, updated_at = now(); end if; end $$;
do $$ begin if exists (select 1 from pg_extension where extname = 'pg_cron') then perform cron.unschedule(jobid) from cron.job where jobname = 'lgip_kapasitas'; perform cron.schedule('lgip_kapasitas', '20 1 * * *', 'select public.cek_kapasitas();'); end if; end $$;

do $$ declare f text; begin foreach f in array array['urutan_tenggat(uuid)','isi_penyimpanan()','cek_kapasitas()'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop; end $$;
grant execute on function prioritas_klas(text) to authenticated;
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then grant execute on function prioritas_klas(text) to service_role; end if; end $$;
notify pgrst, 'reload schema';
-- ---------- 3. versi: jalankan setelah APK build 39 terbit ----------
insert into app_setting (key, value) values ('versi_android', '{"versi":"2.4.0","url":"https://github.com/herdiprasetyolippoland-eng/lgip/releases/download/field-build-39/LGIP-Field-39.apk","aktif":true}') on conflict (key) do update set value = app_setting.value || (excluded.value - 'aktif'), updated_at = now();
insert into app_setting (key, value) values ('versi', '"2.4.0"') on conflict (key) do update set value = excluded.value, updated_at = now();
