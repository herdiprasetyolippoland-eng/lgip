-- =====================================================================
-- LGIP v0.8.3 — kode 0.2 berita acara dan 0.3 dokumentasi lapangan, chat Section Head dengan semua anggota, Section Head sebagai administrator
-- Jalankan setelah 24_v082.sql. Aman dijalankan ulang.
-- =====================================================================

-- 1. NAMA BERKAS: 0.0 RAW, 0.1 gambar, 0.2 berita acara, 0.3 dokumentasi lapangan; berkas berikutnya -02, -03, dst.
alter table data_handovers add column if not exists photo_names text[] not null default '{}'; alter table field_photos add column if not exists std_name text;
create or replace function nomor_nama(p_base text, p_name text) returns int language sql immutable set search_path = public as $$   -- 0 bila bukan kelompok nama ini
  select case when left(p_name, length(p_base)) = p_base and substr(p_name, length(p_base) + 1) ~ '^(-\d{2,})?(\.[a-z0-9]+)?$' then coalesce(substring(substr(p_name, length(p_base) + 1) from '^-(\d{2,})(?:\.|$)')::int, 1) else 0 end $$;
create or replace function rangkai_nama(p_base text, n int, p_file text) returns text language sql immutable set search_path = public as $$
  select p_base || case when n > 1 then '-' || lpad(n::text, greatest(2, length(n::text)), '0') else '' end || coalesce(lower(substring(p_file from '\.[A-Za-z0-9]{1,8}$')), '') $$;
create or replace function nomor_akhir(p_job uuid, p_base text, p_kecuali uuid default null) returns int language sql stable security definer set search_path = public as $$   -- berkas dan foto memakai satu urutan
  select greatest(coalesce((select max(nomor_nama(p_base, std_name)) from survey_files where assignment_id = p_job and id is distinct from p_kecuali), 0), coalesce((select max(nomor_nama(p_base, x)) from data_handovers h, unnest(h.photo_names) x where h.assignment_id = p_job and h.id is distinct from p_kecuali), 0),
    coalesce((select max(nomor_nama(p_base, f.std_name)) from field_photos f join field_reports r on r.id = f.report_id where r.assignment_id = p_job and f.id is distinct from p_kecuali), 0)) $$;
create or replace function file_std_name() returns trigger language plpgsql security definer set search_path = public as $$
declare v_code text; v_kind text; v_n int; v_base text; v_ext text; begin
  if tg_op = 'INSERT' then new.std_name := null; end if;
  if new.assignment_id is null and new.parent_file_id is not null then new.assignment_id := (select assignment_id from survey_files where id = new.parent_file_id); end if;
  select job_code into v_code from assignments where id = new.assignment_id; if v_code is null then return new; end if;
  v_ext := coalesce(lower(substring(new.file_name from '\.[A-Za-z0-9]{1,8}$')), ''); perform pg_advisory_xact_lock(hashtext(v_code));
  if new.stage = 'raw' and not coalesce(new.metadata ? 'product', false) then
    v_base := case bagian_berkas(new.peran, new.format, new.file_name) when 'gambar' then '0.1_' || v_code when 'berita_acara' then '0.2_' || v_code when 'foto' then '0.3_' || v_code else '0.0_' || v_code || case when new.peran = 'rencana' then '_RENCANA' else '' end end;
    if nomor_nama(v_base, new.std_name) > 0 then return new; end if;   -- kriteria tidak berubah: nomor tetap
    new.std_name := rangkai_nama(v_base, nomor_akhir(new.assignment_id, v_base, new.id) + 1, new.file_name); return new; end if;
  v_kind := case when new.metadata ? 'product' then upper(regexp_replace(new.metadata->>'product', '[^A-Za-z0-9]', '', 'g')) when new.peran = 'gambar' then 'GAMBAR' when new.peran = 'berita_acara' then 'BA' when is_doc_file(new.file_name) then 'DOK' when new.peran = 'rencana' then 'RENCANA' else case new.stage when 'raw' then 'RAW' when 'processed' then 'OLAH' when 'validated' then 'VALID' else 'FINAL' end end;
  v_base := concat_ws('_', v_code, to_char(coalesce(new.survey_date, (now() at time zone 'Asia/Jakarta')::date), 'YYYYMMDD'), v_kind);
  select count(*) + 1 into v_n from survey_files where assignment_id = new.assignment_id and id <> new.id and std_name like v_code || '\_%\_' || v_kind || '\_v%';
  new.std_name := v_base || '_v' || lpad(v_n::text, 2, '0') || v_ext; return new; end $$;
create or replace function foto_kiriman_nama() returns trigger language plpgsql security definer set search_path = public as $$ declare b text; n int; i int; o text[] := '{}'; k int; begin
  select '0.3_' || job_code into b from assignments where id = new.assignment_id; if b is null then return new; end if; perform pg_advisory_xact_lock(hashtext(substr(b, 5))); n := nomor_akhir(new.assignment_id, b, new.id);
  if tg_op = 'UPDATE' then n := greatest(n, coalesce((select max(nomor_nama(b, x)) from unnest(old.photo_names) x), 0)); end if;
  for i in 1..coalesce(cardinality(new.photo_paths), 0) loop k := case when tg_op = 'UPDATE' then array_position(old.photo_paths, new.photo_paths[i]) end;
    if k is not null and old.photo_names[k] is not null then o := o || old.photo_names[k]; else n := n + 1; o := o || rangkai_nama(b, n, new.photo_paths[i]); end if; end loop; new.photo_names := o; return new; end $$;
drop trigger if exists trg_zz_foto_nama on data_handovers; create trigger trg_zz_foto_nama before insert or update of photo_paths on data_handovers for each row execute function foto_kiriman_nama();
create or replace function foto_laporan_nama() returns trigger language plpgsql security definer set search_path = public as $$ declare b text; j uuid; begin
  select '0.3_' || a.job_code, a.id into b, j from field_reports r join assignments a on a.id = r.assignment_id where r.id = new.report_id; if b is null then return new; end if; perform pg_advisory_xact_lock(hashtext(substr(b, 5))); new.std_name := rangkai_nama(b, nomor_akhir(j, b, new.id) + 1, new.storage_path); return new; end $$;
drop trigger if exists trg_zz_foto_nama on field_photos; create trigger trg_zz_foto_nama before insert on field_photos for each row execute function foto_laporan_nama();
create or replace function file_rename_job() returns trigger language plpgsql security definer set search_path = public as $$ begin
  update survey_files set std_name = replace(std_name, old.job_code, new.job_code) where assignment_id = new.id and position(old.job_code in std_name) > 0;
  update data_handovers set photo_names = array(select replace(x, old.job_code, new.job_code) from unnest(photo_names) with ordinality u(x, i) order by i) where assignment_id = new.id and cardinality(photo_names) > 0;
  update field_photos f set std_name = replace(f.std_name, old.job_code, new.job_code) from field_reports r where r.id = f.report_id and r.assignment_id = new.id; return null; end $$;
do $$ declare r record; begin   -- yang sudah tersimpan sebelum versi ini; berita acara dulu supaya 0.3 lama tidak dihitung sebagai foto
  for r in select id from survey_files where stage = 'raw' and assignment_id is not null and not coalesce(metadata ? 'product', false) and (std_name ~ '^0\.3_' and bagian_berkas(peran, format, file_name) = 'berita_acara' or std_name ~ '^FOTO_') order by (bagian_berkas(peran, format, file_name) = 'berita_acara') desc, uploaded_at, id loop update survey_files set assignment_id = assignment_id where id = r.id; end loop;
  for r in select id from data_handovers where cardinality(photo_paths) > 0 and cardinality(photo_names) = 0 order by sent_at loop update data_handovers set photo_paths = photo_paths where id = r.id; end loop;
  for r in select f.id, f.storage_path p, a.id j, '0.3_' || a.job_code b from field_photos f join field_reports q on q.id = f.report_id join assignments a on a.id = q.assignment_id where f.std_name is null order by q.created_at, f.id loop update field_photos set std_name = rangkai_nama(r.b, nomor_akhir(r.j, r.b, r.id) + 1, r.p) where id = r.id; end loop; end $$;
create or replace function foto_job(p uuid) returns jsonb language sql stable security definer set search_path = public as $$   -- seluruh foto satu job dengan nama bakunya
  select case when can_see_assignment(p) then (select coalesce(jsonb_agg(to_jsonb(z) order by z.at, z.nama), '[]') from (
    select h.photo_paths[i] as path, h.photo_names[i] as nama, 'Kiriman data' as sumber, h.sent_at as at from data_handovers h, generate_subscripts(h.photo_paths, 1) i where h.assignment_id = p and h.status <> 'dikembalikan'
    union all select f.storage_path, f.std_name, 'Laporan harian', r.created_at from field_photos f join field_reports r on r.id = f.report_id where r.assignment_id = p) z) end $$;
revoke execute on function foto_job(uuid) from public, anon; grant execute on function foto_job(uuid) to authenticated; revoke execute on function nomor_akhir(uuid,text,uuid), foto_kiriman_nama(), foto_laporan_nama(), file_std_name(), file_rename_job() from public, anon, authenticated;

-- 2. CHAT. Section Head dengan setiap anggota tim: PIC (bersama Data Processing wilayahnya), Data Processing, dan Asisten Surveyor. Antar-PIC dan antar-anggota lain tetap tertutup.
create or replace function chat_boleh(p_pic uuid) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select case when t.role not in ('surveyor','data_processor','asisten_surveyor') or my_role() is null then false when is_section_head() or p_pic = auth.uid() then true when my_role() = 'data_processor' and t.role = 'surveyor' then chat_dp_pic(auth.uid(), p_pic) else false end from profiles t where t.id = p_pic), false) $$;
create or replace function chat_anggota(p_pic uuid) returns uuid[] language sql stable security definer set search_path = public as $$
  select array(select p.id from profiles p, profiles t where t.id = p_pic and p.active and (p.id = p_pic or p.role in ('team_leader','admin') or t.role = 'surveyor' and p.role = 'data_processor' and chat_dp_pic(p.id, p_pic))) $$;
create or replace function chat_cap() returns trigger language plpgsql security definer set search_path = public as $$ begin new.created_at := clock_timestamp(); new.body := btrim(new.body); new.region_id := null;
  if new.assignment_id is not null and not exists (select 1 from assignments a where a.id = new.assignment_id and (a.assigned_to = new.pic_id or new.pic_id = any(a.team_member_ids) or location_processor(a.id) = new.pic_id)) then new.assignment_id := null; end if; return new; end $$;
create or replace function chat_ruang() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('ruang', 'pic:' || p.id, 'pic', p.id, 'nama', p.full_name, 'peran', p.role, 'tim', g.name, 'anggota', (select string_agg(x.full_name, ', ' order by x.role::text, x.full_name) from profiles x where x.id = any(chat_anggota(p.id)) and x.id not in (p.id, auth.uid())),
      'body', m.body, 'at', m.at, 'dari', m.dari, 'baru', (select count(*) from chat_messages c where c.pic_id = p.id and c.user_id <> auth.uid() and c.created_at > coalesce(b.read_at, '-infinity'))) order by m.at desc nulls last, p.role, p.full_name), '[]')
  from profiles p left join regions g on g.id = p.region_id left join chat_reads b on b.user_id = auth.uid() and b.ruang = 'pic:' || p.id
    left join lateral (select c.body, c.created_at as at, y.full_name as dari from chat_messages c join profiles y on y.id = c.user_id where c.pic_id = p.id order by c.created_at desc limit 1) m on true
  where p.role in ('surveyor','data_processor','asisten_surveyor') and (p.active or m.at is not null) and chat_boleh(p.id) $$;
create or replace function chat_notify() returns trigger language plpgsql security definer set search_path = public as $$ declare u uuid; b text; r text := 'pic:' || new.pic_id; n text; pr app_role; begin
  select full_name || ': ' || coalesce('[' || (select job_code from assignments where id = new.assignment_id) || '] ', '') || left(new.body, 140) into b from profiles where id = new.user_id; select full_name, role into n, pr from profiles where id = new.pic_id;
  foreach u in array chat_anggota(new.pic_id) loop if u = new.user_id then continue; end if;
    update notifications set body = b, created_at = now() where user_id = u and kind = 'chat' and ruang = r and read_at is null;
    if not found then insert into notifications (user_id, kind, title, body, ruang) values (u, 'chat', case when u <> new.pic_id then 'Chat ' || n when pr = 'surveyor' then 'Chat Data Processing dan Section Head' else 'Chat Section Head' end, b, r); end if; end loop; return new; end $$;
do $$ declare s text := pg_get_functiondef('chat_isi(uuid)'::regprocedure); begin execute replace(s, 'Chat ini hanya untuk PIC Surveyor yang bersangkutan, Data Processing wilayahnya, dan Section Head.', 'Chat ini hanya untuk anggota yang bersangkutan dan Section Head. Data Processing ikut di ruang PIC wilayahnya.'); end $$;

-- 3. SECTION HEAD = ADMINISTRATOR Portal, dasbor dan Command Center
create or replace function has_role(variadic roles app_role[]) returns boolean language sql stable set search_path = public as $$ select coalesce(my_role() = any(roles) or my_role() = 'team_leader' and 'admin' = any(roles), false) $$;
do $$ declare s text := pg_get_functiondef((select oid from pg_proc where proname = 'decide' and pronamespace = 'public'::regnamespace)); t text; begin if s like '%''team_leader'',''head_geodetic'',''admin'') then%update survey_files set stage = ''approved''%' then return; end if;
  t := replace(replace(s, $a$v_role <> 'admin'$a$, $a$v_role not in ('admin','team_leader')$a$), $a$('head_geodetic','admin')$a$, $a$('team_leader','head_geodetic','admin')$a$); execute t; end $$;
-- akun administrator utama tetap hanya bisa diubah oleh administrator utama, supaya tidak ada yang terkunci dari sistem
do $$ declare f text; s text; begin foreach f in array array['guard_profile','set_user_access'] loop select pg_get_functiondef(oid) into s from pg_proc where proname = f and pronamespace = 'public'::regnamespace; execute replace(replace(s, $a$coalesce(has_role('admin'), false)$a$, $a$coalesce(my_role() = 'admin', false)$a$), $a$not has_role('admin') then$a$, $a$my_role() is distinct from 'admin' then$a$); end loop; end $$;
revoke execute on function nomor_nama(text,text), rangkai_nama(text,int,text) from public, anon, authenticated;
notify pgrst, 'reload schema';
