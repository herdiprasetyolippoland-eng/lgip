-- =====================================================================
-- LGIP v1.1.0 — jalankan setelah 30_v100.sql. Aman dijalankan ulang.
--   1. Status instrumen: Tersedia, Digunakan, Rusak, Dalam perbaikan, Proses kalibrasi.
--   2. Alat yang dipilih PIC untuk satu job terkunci: PIC lain tidak bisa memilihnya sampai dikembalikan, diganti, atau job ditutup.
--   3. Section Head bisa mengubah semua data induk dari Portal, setiap perubahan tercatat di Jejak audit.
-- =====================================================================
create or replace function ganti_fungsi(f text, dari text[], ke text[]) returns void language plpgsql as $$ declare s text; i int; begin
  select pg_get_functiondef(oid) into s from pg_proc where proname = f and pronamespace = 'public'::regnamespace; s := regexp_replace(s, '\n[ \t]+', E'\n', 'g');   -- inden tiap baris diabaikan
  for i in 1..array_length(dari, 1) loop dari[i] := regexp_replace(dari[i], '\n[ \t]+', E'\n', 'g'); ke[i] := regexp_replace(ke[i], '\n[ \t]+', E'\n', 'g'); if position(ke[i] in s) > 0 then continue; end if; if position(dari[i] in s) = 0 then raise exception 'Fungsi % berbeda dari versi yang diharapkan (bagian %).', f, i; end if; s := replace(s, dari[i], ke[i]); end loop; execute s; end $$;
create or replace function ganti_view(v text, dari text[], ke text[]) returns void language plpgsql as $$ declare s text; i int; o text[]; begin
  s := regexp_replace(pg_get_viewdef(v::regclass, true), '\s+', ' ', 'g'); select reloptions into o from pg_class where oid = v::regclass;
  for i in 1..array_length(dari, 1) loop if position(ke[i] in s) > 0 then continue; end if; if position(dari[i] in s) = 0 then raise exception 'Tampilan % berbeda dari versi yang diharapkan (bagian %).', v, i; end if; s := replace(s, dari[i], ke[i]); end loop;
  execute 'create or replace view ' || quote_ident(v) || case when o is null then '' else ' with (' || array_to_string(o, ', ') || ')' end || ' as ' || s; end $$;

-- ---------- 1. status instrumen ----------
alter table equipment drop constraint if exists equipment_status_check;
alter table equipment add constraint equipment_status_check check (status in ('available','in_use','maintenance','broken','calibration','procurement','retired'));
alter table equipment add column if not exists status_note text, add column if not exists status_until date, add column if not exists status_at timestamptz;
create unique index if not exists equipment_usage_satu on equipment_usage (equipment_id) where in_at is null;   -- satu alat, satu pemakai

create or replace function status_alat_teks(s text) returns text language sql immutable set search_path = public as $$
  select case s when 'available' then 'Tersedia' when 'in_use' then 'Digunakan' when 'maintenance' then 'Dalam perbaikan' when 'broken' then 'Rusak' when 'calibration' then 'Proses kalibrasi' when 'procurement' then 'Belum tersedia' else 'Tidak aktif' end $$;

-- status, kondisi dan catatan pemakaian selalu sejalan, dari pintu mana pun diubah
create or replace function equipment_status_guard() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if new.condition is distinct from old.condition and new.status is not distinct from old.status and new.status in ('available','in_use') then
    if new.condition = 'rusak' then new.status := 'broken'; elsif new.condition = 'perlu_servis' then new.status := 'maintenance'; end if; end if;
  if new.status is not distinct from old.status then return new; end if;
  if new.status = 'in_use' then
    if not exists (select 1 from equipment_usage where equipment_id = new.id and in_at is null) then raise exception 'Status Digunakan terisi sendiri saat alat dipilih PIC atau dicatat keluar.'; end if;
  else
    update equipment_usage set in_at = greatest(now(), out_at), in_by = auth.uid(), in_condition = case new.status when 'broken' then 'rusak' when 'maintenance' then 'perlu_servis' else 'baik' end, in_note = coalesce(new.status_note, 'Status diubah menjadi ' || status_alat_teks(new.status)) where equipment_id = new.id and in_at is null;
  end if;
  new.status_at := now(); if new.status in ('available','in_use') then new.status_note := null; new.status_until := null; end if;
  if new.status = 'broken' then new.condition := 'rusak'; elsif new.status = 'maintenance' then new.condition := 'perlu_servis'; elsif new.status in ('available','in_use') then new.condition := 'baik'; end if;
  return new; end $$;
drop trigger if exists trg_equipment_status on equipment;
create trigger trg_equipment_status before update of status, condition on equipment for each row execute function equipment_status_guard();

create or replace function set_status_alat(p_equipment uuid, p_status text, p_note text default null, p_until date default null) returns void language plpgsql security definer set search_path = public as $$
declare e equipment%rowtype; n text := nullif(trim(p_note), ''); lama text; begin
  if not can_manage_equipment(p_equipment) then raise exception 'Instrumen ini bukan tanggung jawab Anda.'; end if;
  if p_status not in ('available','maintenance','broken','calibration') then raise exception 'Status tidak dikenal.'; end if;
  if p_status in ('maintenance','broken') and n is null then raise exception 'Jelaskan kerusakan / keluhan alat.'; end if;
  if p_status = 'calibration' and n is null then raise exception 'Isi lembaga atau laboratorium kalibrasinya.'; end if;
  select * into e from equipment where id = p_equipment for update; lama := e.status;
  if e.status in ('procurement','retired') and not is_section_head() then raise exception 'Alat ini belum tersedia atau tidak aktif. Ubah lewat Section Head.'; end if;
  if e.status = 'in_use' then update equipment_usage set in_at = greatest(now(), out_at), in_by = auth.uid(), in_condition = case p_status when 'broken' then 'rusak' when 'maintenance' then 'perlu_servis' else 'baik' end, in_note = n where equipment_id = p_equipment and in_at is null; end if;
  update equipment set status = p_status, status_note = n, status_until = p_until, updated_at = now() where id = p_equipment;
  if p_status <> lama and p_status <> 'available' then
    perform notify_users(array(select id from profiles where active and id <> auth.uid() and (role in ('team_leader','admin') or role = 'data_processor' and region_id = e.region_id)), 'alat_status', e.code || ': ' || status_alat_teks(p_status), concat_ws('. ', e.brand_model, n, 'Perkiraan selesai ' || to_char(p_until, 'DD-MM-YYYY')), null); end if; end $$;
create or replace function equipment_in(p_equipment uuid, p_condition text default 'baik', p_note text default null) returns void language plpgsql security definer set search_path = public as $$ begin   -- dipakai aplikasi versi lama
  if p_condition not in ('baik','perlu_servis','rusak') then raise exception 'Kondisi tidak dikenal.'; end if;
  perform set_status_alat(p_equipment, case p_condition when 'baik' then 'available' when 'perlu_servis' then 'maintenance' else 'broken' end, p_note, null); end $$;

-- sertifikat baru dicatat: alat yang sedang dikalibrasi kembali tersedia
create or replace function kalibrasi_selesai() returns trigger language plpgsql security definer set search_path = public as $$ begin
  update equipment set status = 'available' where id = new.equipment_id and status = 'calibration' and new.valid_until >= wib_today() and new.calibrated_on >= (coalesce(status_at, now()) - interval '60 days')::date; return null; end $$;
drop trigger if exists trg_z_kalibrasi_selesai on equipment_calibrations;
create trigger trg_z_kalibrasi_selesai after insert on equipment_calibrations for each row execute function kalibrasi_selesai();

-- ---------- 2. alat terkunci pada satu job ----------
create or replace function pemakai_alat(p uuid) returns table (nama text, profil uuid, job uuid, kode text, sejak timestamptz) language sql stable security definer set search_path = public as $$
  select q.full_name, q.profile_id, u.assignment_id, a.job_code, u.out_at from equipment_usage u join equipment e on e.id = u.equipment_id join personnel q on q.id = u.personnel_id left join assignments a on a.id = u.assignment_id where u.equipment_id = p and u.in_at is null and can_see_region(e.region_id) limit 1 $$;

-- ditolak bila alat dipakai PIC lain pada job lain, atau statusnya bukan Tersedia
create or replace function kunci_alat(p_alat uuid[], p_job uuid, p_user uuid) returns void language plpgsql security definer set search_path = public as $$
declare e record; x record; begin
  for e in select id, code, status, status_note from equipment where id = any(p_alat) order by id for update loop
    if e.status not in ('available','in_use') then raise exception 'Alat % tidak bisa dipilih: %. Pilih alat lain.', e.code, status_alat_teks(e.status) || coalesce(' (' || e.status_note || ')', ''); end if;
    select q.full_name, a.job_code into x from equipment_usage u join personnel q on q.id = u.personnel_id left join assignments a on a.id = u.assignment_id where u.equipment_id = e.id and u.in_at is null and q.profile_id is distinct from p_user and u.assignment_id is distinct from p_job;
    if found then raise exception 'Alat % sedang digunakan %. Pilih alat lain.', e.code, x.full_name || coalesce(' untuk job ' || x.job_code, ''); end if; end loop; end $$;

create or replace function lepas_alat(p_alat uuid[], p_job uuid, p_kondisi text, p_note text, p_at timestamptz) returns uuid[] language plpgsql security definer set search_path = public as $$
declare d uuid[]; k text := case when p_kondisi in ('perlu_servis','rusak') then p_kondisi else 'baik' end; begin
  with z as (update equipment_usage set in_at = greatest(p_at, out_at), in_by = auth.uid(), in_condition = k, in_note = p_note where assignment_id = p_job and in_at is null and (p_alat is null or equipment_id = any(p_alat)) returning equipment_id) select array_agg(equipment_id) into d from z;
  update equipment set status = case k when 'baik' then 'available' when 'perlu_servis' then 'maintenance' else 'broken' end, status_note = case when k <> 'baik' then p_note end where id = any(d) and status = 'in_use'; return coalesce(d, '{}'); end $$;

create or replace function pakai_alat(p_alat uuid[], p_lama uuid[], p_job uuid, p_user uuid, p_at timestamptz, p_kondisi text, p_note text) returns text language plpgsql security definer set search_path = public as $$
declare me uuid; begin
  select id into me from personnel where profile_id = p_user order by active desc limit 1;
  perform lepas_alat(array(select unnest(p_lama) except select unnest(p_alat)), p_job, p_kondisi, p_note, p_at);
  if me is null then return 'Akun petugas belum terhubung ke data personel, alat belum terkunci'; end if;
  update equipment_usage set in_at = greatest(p_at, out_at), in_by = p_user, in_condition = 'baik', in_note = 'Diteruskan ke PIC baru job yang sama' where equipment_id = any(p_alat) and in_at is null and personnel_id <> me;
  update equipment_usage set assignment_id = p_job where equipment_id = any(p_alat) and in_at is null;
  insert into equipment_usage (equipment_id, personnel_id, assignment_id, out_at, out_by, out_note) select e.id, me, p_job, p_at, p_user, 'Dipilih PIC untuk job' from equipment e where e.id = any(p_alat) and not exists (select 1 from equipment_usage x where x.equipment_id = e.id and x.in_at is null);
  update equipment set status = 'in_use' where id = any(p_alat) and status = 'available'; return null; end $$;

select ganti_fungsi('catat_aktivitas', array[
  $a$me uuid; pakai text; begin$a$,
  $a$else 'Mulai pengukuran' end); ganti := t = 'lapangan' and (al <> al0 or al_lain is distinct from k->>'alat_lain');$a$,
  $a$if j <> 'kegiatan' then
s := s || jsonb_strip_nulls$a$,
  $a$if ganti then select id into me from personnel where profile_id = u limit 1;
if me is not null then insert into equipment_usage (equipment_id, personnel_id, assignment_id, out_at, out_by, out_note) select e.id, me, v_job, v_at, u, 'Otomatis dari Job Mulai' from equipment e where e.id = any(al) and not exists (select 1 from equipment_usage x where x.equipment_id = e.id and x.in_at is null);
update equipment_usage set assignment_id = v_job where equipment_id = any(al) and personnel_id = me and in_at is null; update equipment set status = 'in_use' where id = any(al) and status = 'available'; end if;
select string_agg(e.code || ' masih tercatat pada ' || q.full_name, '; ') into pakai from equipment_usage x join equipment e on e.id = x.equipment_id join personnel q on q.id = x.personnel_id where x.equipment_id = any(al) and x.in_at is null and x.personnel_id is distinct from me;$a$,
  $a$if j = 'selesai' and t = 'lapangan' then perform$a$,
  $a$'Alat siap dikembalikan: ' ||$a$],
array[
  $a$pakai text; kb text := nullif(p->>'alat_kondisi', ''); kn text := nullif(trim(p->>'alat_catatan'), ''); kembali uuid[]; begin$a$,
  $a$else 'Mulai pengukuran' end); ganti := t = 'lapangan' and (cardinality(al) > 0 or al_lain is not null);$a$,
  $a$if kb in ('perlu_servis','rusak') and kn is null then raise exception 'Jelaskan kerusakan / keluhan alat.'; end if; if ganti then perform kunci_alat(al, v_job, u); end if;
if j <> 'kegiatan' then
s := s || jsonb_strip_nulls$a$,
  $a$if ganti then pakai := pakai_alat(al, al0, v_job, u, v_at, kb, coalesce(kn, 'Diganti alat lain'));$a$,
  $a$if j = 'selesai' and t = 'lapangan' and kb in ('baik','perlu_servis','rusak') then kembali := lepas_alat(null, v_job, kb, coalesce(kn, 'Dikembalikan PIC saat Job Selesai'), v_at); end if;
if j = 'selesai' and t = 'lapangan' then perform$a$,
  $a$case when kb = 'baik' then 'Alat dikembalikan, kondisi baik: ' when kb = 'perlu_servis' then 'Alat dikembalikan, PERLU PERBAIKAN (' || kn || '): ' when kb = 'rusak' then 'Alat dikembalikan, RUSAK (' || kn || '): ' else 'Alat masih dibawa petugas: ' end ||$a$]);

-- PIC mengembalikan alat setelah Job Selesai (atau meminjam tanpa job)
create or replace function kembalikan_alat(p_equipment uuid, p_kondisi text default 'baik', p_note text default null) returns void language plpgsql security definer set search_path = public as $$
declare x record; n text := nullif(trim(p_note), ''); begin
  if p_kondisi not in ('baik','perlu_servis','rusak') then raise exception 'Kondisi tidak dikenal.'; end if; if p_kondisi <> 'baik' and n is null then raise exception 'Jelaskan kerusakan / keluhan alat.'; end if;
  select u.id, u.assignment_id, q.profile_id, q.full_name, e.code, e.region_id, a.job_code, a.kerja, a.status into x from equipment_usage u join equipment e on e.id = u.equipment_id join personnel q on q.id = u.personnel_id left join assignments a on a.id = u.assignment_id where u.equipment_id = p_equipment and u.in_at is null for update of u, e;
  if not found then raise exception 'Alat ini tidak sedang digunakan.'; end if;
  if x.profile_id is distinct from auth.uid() and not can_manage_equipment(p_equipment) then raise exception 'Alat ini sedang digunakan %.', x.full_name; end if;
  if x.kerja #>> '{lapangan,mulai}' is not null and x.kerja #>> '{lapangan,selesai}' is null and x.status in ('planned','in_progress','returned') and x.profile_id = auth.uid() then raise exception 'Pengukuran job % belum selesai. Tekan Job Selesai atau Ganti alat.', x.job_code; end if;
  update equipment_usage set in_at = now(), in_by = auth.uid(), in_condition = p_kondisi, in_note = n where id = x.id;
  update equipment set status = case p_kondisi when 'baik' then 'available' when 'perlu_servis' then 'maintenance' else 'broken' end, status_note = case when p_kondisi <> 'baik' then n end where id = p_equipment;
  perform notify_users(array(select id from profiles where active and id <> auth.uid() and (role = 'data_processor' and region_id = x.region_id or p_kondisi <> 'baik' and role in ('team_leader','admin'))), 'alat_status', 'Alat kembali ' || x.code, concat_ws('. ', x.full_name, case p_kondisi when 'baik' then 'Kondisi baik' when 'perlu_servis' then 'Perlu perbaikan' else 'Rusak' end, n), x.assignment_id); end $$;

-- job ditutup atau dibatalkan: alatnya bebas lagi
create or replace function alat_job_tutup() returns trigger language plpgsql security definer set search_path = public as $$ begin
  perform lepas_alat(null, new.id, 'baik', case new.status when 'cancelled' then 'Otomatis: job dibatalkan' else 'Otomatis: job ditutup' end, now()); return null; end $$;
drop trigger if exists trg_zz_alat_tutup on assignments;
create trigger trg_zz_alat_tutup after update of status on assignments for each row when (new.status in ('approved','cancelled') and old.status is distinct from new.status) execute function alat_job_tutup();

-- register menampilkan status baru dan pemakainya
do $$ begin if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'v_equipment_register' and column_name = 'dipakai_oleh') then
  perform ganti_view('v_equipment_register', array[
    $a$WHEN 'in_use'::text THEN 'Dipakai'::text WHEN 'maintenance'::text THEN 'Servis'::text$a$,
    $a$( SELECT string_agg(DISTINCT pf.full_name, ', '::text) AS string_agg FROM field_checkins c JOIN profiles pf ON pf.id = c.user_id WHERE (e.id = ANY (c.equipment_ids)) AND c.kind = 'check_in'::text AND (c.at AT TIME ZONE 'Asia/Jakarta'::text)::date = wib_today()) AS dipakai_hari_ini$a$,
    $a$NULL::text) AS temuan_data FROM equipment e$a$,
    $a$LEFT JOIN personnel p ON p.id = e.holder_personnel_id$a$],
  array[
    $a$WHEN 'in_use'::text THEN 'Digunakan'::text WHEN 'maintenance'::text THEN 'Dalam perbaikan'::text WHEN 'calibration'::text THEN 'Proses kalibrasi'::text$a$,
    $a$pk.nama AS dipakai_hari_ini$a$,
    $a$NULL::text) AS temuan_data, pk.nama AS dipakai_oleh, pk.profil AS dipakai_profil, pk.job AS dipakai_job, pk.kode AS dipakai_kode, pk.sejak AS dipakai_sejak, e.status_note AS catatan_status, e.status_until AS perkiraan_selesai, e.status_at, (e.status = 'available' AND equipment_usable(e.id)) AS bisa_dipilih FROM equipment e$a$,
    $a$LEFT JOIN personnel p ON p.id = e.holder_personnel_id LEFT JOIN LATERAL pemakai_alat(e.id) pk ON true$a$]); end if; end $$;
create or replace view v_equipment_summary with (security_invoker = true) as
select tim, region_id, count(*) as total, count(*) filter (where boleh_dipakai) as boleh_dipakai, count(*) filter (where status_kalibrasi = 'Jatuh tempo 30 hari') as jatuh_tempo, count(*) filter (where status_kalibrasi = 'Kedaluwarsa') as kedaluwarsa,
  count(*) filter (where status = 'procurement') as pengadaan, count(*) filter (where dipakai_hari_ini is not null) as dipakai_hari_ini, count(*) filter (where cardinality(temuan_data) > 0) as dengan_temuan,
  count(*) filter (where status = 'available') as tersedia, count(*) filter (where status = 'in_use') as digunakan, count(*) filter (where status = 'broken') as rusak, count(*) filter (where status = 'maintenance') as perbaikan, count(*) filter (where status = 'calibration') as proses_kalibrasi
from v_equipment_register group by tim, region_id;

-- ---------- 3. data induk diubah Section Head dari Portal ----------
drop policy if exists ref_area_write on ref_area; create policy ref_area_write on ref_area for all to authenticated using ((select is_section_head())) with check (is_section_head()); grant insert, update, delete on ref_area to authenticated;
drop policy if exists regions_write on regions; create policy regions_write on regions for all to authenticated using ((select is_section_head())) with check (is_section_head());
select ganti_fungsi('audit_trigger', array[$a$coalesce(v_row->>'id', v_row->>'key')$a$], array[$a$coalesce(v_row->>'id', v_row->>'key', v_row->>'code', v_row->>'alias', v_row->>'name', concat_ws(':', v_row->>'job_type', v_row->>'bagian'))$a$]);
do $$ declare t text; begin foreach t in array array['survey_code_dictionary','ref_division','ref_job_bagian','ref_area','regions','alert_rules','qaqc_rules','app_setting'] loop
  if not exists (select 1 from pg_trigger where tgrelid = t::regclass and tgname = 'trg_audit') then execute format('create trigger trg_audit after insert or update or delete on %I for each row execute function audit_trigger()', t); end if; end loop; end $$;

do $$ declare f text; begin
  foreach f in array array['equipment_status_guard()','kalibrasi_selesai()','alat_job_tutup()','kunci_alat(uuid[],uuid,uuid)','lepas_alat(uuid[],uuid,text,text,timestamptz)','pakai_alat(uuid[],uuid[],uuid,uuid,timestamptz,text,text)'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['status_alat_teks(text)','pemakai_alat(uuid)','set_status_alat(uuid,text,text,date)','equipment_in(uuid,text,text)','kembalikan_alat(uuid,text,text)'] loop execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop;
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'equipment') then alter publication supabase_realtime add table equipment; end if; end $$;
drop function ganti_fungsi(text, text[], text[]); drop function ganti_view(text, text[], text[]);
insert into app_setting (key, value) values ('versi', '"1.1.0"') on conflict (key) do update set value = excluded.value, updated_at = now();
notify pgrst, 'reload schema';
