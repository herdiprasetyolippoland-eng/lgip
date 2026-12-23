-- =====================================================================
-- LGIP v0.8.1 — chat per job dan per tim
-- Jalankan setelah 22_v080.sql. Aman dijalankan ulang.
-- =====================================================================
create table if not exists chat_messages (id uuid primary key default gen_random_uuid(), assignment_id uuid references assignments(id) on delete cascade, region_id smallint references regions(id), user_id uuid not null default auth.uid() references profiles(id),
  body text not null check (length(btrim(body)) between 1 and 2000), created_at timestamptz not null default clock_timestamp(), check (num_nonnulls(assignment_id, region_id) = 1));
create index if not exists chat_job_idx on chat_messages (assignment_id, created_at desc); create index if not exists chat_tim_idx on chat_messages (region_id, created_at desc) where region_id is not null;
create table if not exists chat_reads (user_id uuid not null default auth.uid() references profiles(id) on delete cascade, ruang text not null, read_at timestamptz not null default clock_timestamp(), primary key (user_id, ruang));

-- ruang tim: anggota tim itu dan Section Head; ruang job: yang boleh melihat job itu
create or replace function chat_boleh(p_job uuid, p_tim smallint) returns boolean language sql stable security definer set search_path = public as $$
  select my_role() in ('team_leader','admin','data_processor','surveyor','asisten_surveyor') and case when p_job is not null then can_see_assignment(p_job) else my_role() in ('team_leader','admin') or p_tim = (select region_id from profiles where id = auth.uid()) end $$;
alter table chat_messages enable row level security; alter table chat_reads enable row level security;
revoke all on chat_messages, chat_reads from anon, authenticated; grant select, insert on chat_messages to authenticated;
drop policy if exists chat_read on chat_messages; create policy chat_read on chat_messages for select to authenticated using (chat_boleh(assignment_id, region_id));
drop policy if exists chat_insert on chat_messages; create policy chat_insert on chat_messages for insert to authenticated with check (user_id = auth.uid() and chat_boleh(assignment_id, region_id));
create or replace function chat_cap() returns trigger language plpgsql set search_path = public as $$ begin new.created_at := clock_timestamp(); new.body := btrim(new.body); return new; end $$;
drop trigger if exists trg_chat_cap on chat_messages; create trigger trg_chat_cap before insert on chat_messages for each row execute function chat_cap();

create or replace function chat_ruang() returns jsonb language sql stable security definer set search_path = public as $$
  with r as (select 'tim:' || g.id as ruang, null::uuid as job, g.id as tim, 'Tim ' || g.name as nama, null::text as kode, true as aktif from regions g where chat_boleh(null, g.id)
      union all select 'job:' || a.id, a.id, null, a.title, a.job_code, a.status in ('planned','in_progress','returned','submitted') from assignments a where a.job_approval <> 'rejected' and a.status <> 'cancelled' and chat_boleh(a.id, null)),
    m as (select r.*, x.body, x.at, x.dari, (select count(*) from chat_messages c where (c.assignment_id = r.job or c.region_id = r.tim) and c.user_id <> auth.uid() and c.created_at > coalesce((select read_at from chat_reads b where b.user_id = auth.uid() and b.ruang = r.ruang), '-infinity')) as baru
      from r left join lateral (select c.body, c.created_at as at, p.full_name as dari from chat_messages c join profiles p on p.id = c.user_id where c.assignment_id = r.job or c.region_id = r.tim order by c.created_at desc limit 1) x on true)
  select coalesce(jsonb_agg(to_jsonb(m) order by (m.job is null) desc, m.at desc nulls last, m.kode), '[]') from m where m.aktif or m.at is not null $$;
create or replace function chat_isi(p_job uuid, p_tim smallint default null) returns jsonb language plpgsql stable security definer set search_path = public as $$ begin
  if not chat_boleh(p_job, p_tim) then raise exception 'Chat ini di luar job atau tim Anda.'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(z) order by z.at), '[]') from (select c.id, c.body, c.created_at as at, c.user_id as dari_id, p.full_name as dari, p.role::text as peran from chat_messages c join profiles p on p.id = c.user_id
    where case when p_job is not null then c.assignment_id = p_job else c.region_id = p_tim end order by c.created_at desc limit 200) z); end $$;
create or replace function chat_dibaca(p_ruang text) returns void language plpgsql security definer set search_path = public as $$ begin
  insert into chat_reads (user_id, ruang, read_at) values (auth.uid(), p_ruang, clock_timestamp()) on conflict (user_id, ruang) do update set read_at = excluded.read_at;
  update notifications set read_at = now() where user_id = auth.uid() and read_at is null and kind = 'chat' and (assignment_id::text = split_part(p_ruang, ':', 2) or p_ruang like 'tim:%' and assignment_id is null); end $$;

-- pemberitahuan: satu per ruang sampai dibaca, supaya tidak membanjiri HP
create or replace function chat_notify() returns trigger language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; u uuid[]; t text; b text; begin
  select full_name || ': ' || left(new.body, 140) into b from profiles where id = new.user_id;
  if new.assignment_id is not null then select * into a from assignments where id = new.assignment_id; t := 'Chat ' || a.job_code; u := a.team_member_ids || a.assigned_to || location_processor(a.id);
  else t := 'Chat Tim ' || (select name from regions where id = new.region_id); u := array(select id from profiles where region_id = new.region_id and active and role in ('data_processor','surveyor','asisten_surveyor')); end if;
  u := u || array(select id from profiles where role in ('team_leader','admin') and active); u := array(select distinct x from unnest(u) x where x is not null and x <> new.user_id);
  update notifications set body = b where user_id = any(u) and kind = 'chat' and title = t and read_at is null;
  u := array(select x from unnest(u) x where not exists (select 1 from notifications n where n.user_id = x and n.kind = 'chat' and n.title = t and n.read_at is null));
  if cardinality(u) > 0 then perform notify_users(u, 'chat', t, b, new.assignment_id); end if; return new; end $$;
drop trigger if exists trg_chat_notify on chat_messages; create trigger trg_chat_notify after insert on chat_messages for each row execute function chat_notify();

do $$ declare f text; begin
  foreach f in array array['chat_boleh(uuid,smallint)','chat_ruang()','chat_isi(uuid,smallint)','chat_dibaca(text)'] loop execute 'revoke execute on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop;
  foreach f in array array['chat_notify()','chat_cap()'] loop execute 'revoke execute on function ' || f || ' from public, anon, authenticated'; end loop;
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then begin alter publication supabase_realtime add table chat_messages; exception when duplicate_object then null; end; end if; end $$;
notify pgrst, 'reload schema';
