-- =====================================================================
-- LGIP v1.6.0 — keputusan Section Head pada dokumen Standar Alur Kerja dan Penamaan
--   1. Kode klasifikasi: LAC, TOP, MPL, ENG, PROJ, DBS
--   2. Permintaan lintas divisi lewat tautan, dirapikan Section Head menjadi Work Order
--   3. Lama pekerjaan lapangan diperkirakan Section Head; tenggat dan jadwal dihitung darinya
--   4. Titik kontrol di menu Database: ketelitian, pemasang, foto, riwayat
--   5. Notifikasi ke aplikasi setiap ada versi baru
-- Jalankan setelah 37_v150.sql. Aman dijalankan ulang.
-- =====================================================================

-- ---------- 1. kode klasifikasi ----------
do $$ declare r record; d text; k text[]; begin
  foreach k slice 1 in array array[['LAQ','LAC'],['MPS','MPL'],['CON','PROJ'],['SDB','DBS']] loop
    if exists (select 1 from ref_job_opsi where grup = 'klasifikasi' and kode = k[1]) and not exists (select 1 from ref_job_opsi where grup = 'klasifikasi' and kode = k[2]) then update ref_job_opsi set kode = k[2] where grup = 'klasifikasi' and kode = k[1]; end if;
    update assignments set klas = k[2] where klas = k[1];
  end loop;
  update ref_ba set kode = replace(replace(replace(kode, 'BA-LAQ-', 'BA-LAC-'), 'BA-MPS-', 'BA-MPL-'), 'BA-CON-', 'BA-PROJ-') where kode ~ '^BA-(LAQ|MPS|CON)-';
  for r in select oid from pg_proc where pronamespace = 'public'::regnamespace and prokind = 'f' and proname in ('job_opsi','perbarui_landbank') loop
    d := pg_get_functiondef(r.oid);
    foreach k slice 1 in array array[['LAQ','LAC'],['MPS','MPL'],['CON','PROJ'],['SDB','DBS']] loop d := replace(d, '''' || k[1] || '''', '''' || k[2] || ''''); end loop;
    execute d; end loop; end $$;

-- ---------- 2. permintaan lintas divisi ----------
create table if not exists wo_tautan (id int primary key default 1 check (id = 1), kunci text not null default encode(gen_random_bytes(12), 'hex'), aktif boolean not null default true, diubah_at timestamptz not null default now(), oleh uuid);
insert into wo_tautan (id) values (1) on conflict do nothing;
create sequence if not exists permintaan_seq;
create table if not exists wo_permintaan (id uuid primary key default gen_random_uuid(), nomor text unique not null, lacak text not null default encode(gen_random_bytes(6), 'hex'), divisi text not null, nama text not null, kontak text not null, judul text not null, uraian text not null, lokasi text not null, butuh_tgl date, tautan text,
  status text not null default 'baru' check (status in ('baru','perlu_info','jadi_wo','ditolak')), catatan text, work_order_id uuid references work_orders(id) on delete set null, sidik_asal text, at timestamptz not null default now(), diproses_oleh uuid, diproses_at timestamptz);
create index if not exists wo_permintaan_at on wo_permintaan (at desc);
alter table wo_tautan enable row level security; alter table wo_permintaan enable row level security;
revoke all on wo_tautan, wo_permintaan from anon, authenticated; revoke all on sequence permintaan_seq from anon, authenticated;
grant select on wo_permintaan to authenticated; drop policy if exists permintaan_read on wo_permintaan;
create policy permintaan_read on wo_permintaan for select to authenticated using ((select is_section_head()) or (select has_role('head_geodetic')));
create or replace function tautan_sah(p text) returns boolean language sql stable security definer set search_path = public as $$ select exists (select 1 from wo_tautan where aktif and kunci = p) $$;

-- dibuka tanpa akun: hanya daftar divisi
create or replace function permintaan_buka(p_kunci text) returns jsonb language sql stable security definer set search_path = public as $$
  select case when tautan_sah(p_kunci) then jsonb_build_object('ok', true, 'divisi', (select coalesce(jsonb_agg(name order by sort, name), '[]') from ref_division where active)) else jsonb_build_object('ok', false) end $$;
create or replace function kirim_permintaan(p_kunci text, p jsonb) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare r wo_permintaan%rowtype; b text; asal text; f text; begin
  if not tautan_sah(p_kunci) then raise exception 'Tautan ini sudah tidak berlaku. Minta tautan baru kepada tim survey.'; end if;
  if coalesce(p->>'situs', '') <> '' then return jsonb_build_object('nomor', 'REQ', 'lacak', ''); end if;
  foreach f in array array['divisi','nama','kontak','judul','uraian','lokasi'] loop if length(trim(coalesce(p->>f, ''))) < 2 then raise exception 'Isian % belum lengkap.', f; end if; end loop;
  if length(trim(p->>'judul')) < 5 then raise exception 'Judul terlalu pendek.'; end if;
  if (p->>'divisi') !~ '^[[:alnum:] &/().,-]{2,60}$' then raise exception 'Nama divisi tidak dikenali.'; end if;
  if nullif(p->>'tautan', '') is not null and ((p->>'tautan') !~* '^https://[^\s<>"]{4,}$' or length(p->>'tautan') > 490) then raise exception 'Tautan berkas harus diawali https://'; end if;
  if concat_ws(' ', p->>'judul', p->>'uraian', p->>'lokasi') ~ '(^|\D)\d{16}(\D|$)' then raise exception 'Hapus nomor KTP dari isian. Data pribadi tidak boleh dikirim lewat formulir ini.'; end if;
  begin b := current_setting('request.headers', true)::jsonb->>'x-forwarded-for'; exception when others then b := null; end;
  asal := md5(coalesce(split_part(b, ',', 1), '-') || current_date::text);
  if (select count(*) from wo_permintaan where at > now() - interval '1 hour') >= 40 or (b is not null and (select count(*) from wo_permintaan where at > now() - interval '1 hour' and sidik_asal = asal) >= 10) then raise exception 'Terlalu banyak permintaan dalam satu jam. Coba lagi nanti.'; end if;
  insert into wo_permintaan (nomor, divisi, nama, kontak, judul, uraian, lokasi, butuh_tgl, tautan, sidik_asal) values ('REQ-' || to_char(now() at time zone 'Asia/Jakarta', 'YYMMDD') || '-' || lpad((nextval('permintaan_seq') % 1000)::text, 3, '0'),
    trim(p->>'divisi'), left(trim(p->>'nama'), 80), left(trim(p->>'kontak'), 100), left(trim(p->>'judul'), 140), left(trim(p->>'uraian'), 2000), left(trim(p->>'lokasi'), 200), nullif(p->>'butuh_tgl', '')::date, nullif(left(trim(p->>'tautan'), 490), ''), asal) returning * into r;
  perform notify_users(array(select id from profiles where role in ('team_leader','admin') and active), 'permintaan', 'Permintaan baru ' || r.nomor, r.judul || ' · ' || r.divisi, null);
  return jsonb_build_object('nomor', r.nomor, 'lacak', r.lacak); end $$;
create or replace function cek_permintaan(p_nomor text, p_lacak text) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_build_object('ada', true, 'nomor', r.nomor, 'judul', r.judul, 'at', r.at, 'status', case when w.status = 'selesai' then 'selesai' when w.status in ('ditolak','dibatalkan') then 'ditolak' when w.status = 'diproses' then 'dikerjakan' else r.status end, 'catatan', coalesce(w.status_note, r.catatan), 'wo', w.code, 'tenggat', w.due_date,
    'progres', (select round(avg(least(j.progress_pct, 100))) from v_job_stage j join assignments a on a.id = j.id where a.work_order_id = w.id and a.status <> 'cancelled')) from wo_permintaan r left join work_orders w on w.id = r.work_order_id where r.nomor = upper(trim(p_nomor)) and r.lacak = p_lacak), jsonb_build_object('ada', false)) $$;

create or replace function tautan_permintaan(p_ganti boolean default false, p_aktif boolean default null) returns jsonb language plpgsql security definer set search_path = public, extensions as $$ begin
  if not is_section_head() then raise exception 'Tautan permintaan diatur Section Head.'; end if;
  if p_ganti then update wo_tautan set kunci = encode(gen_random_bytes(12), 'hex'), diubah_at = now(), oleh = auth.uid(); end if;
  if p_aktif is not null then update wo_tautan set aktif = p_aktif, diubah_at = now(), oleh = auth.uid(); end if;
  return (select jsonb_build_object('kunci', kunci, 'aktif', aktif, 'diubah_at', diubah_at) from wo_tautan); end $$;
create or replace function proses_permintaan(p_id uuid, p_aksi text, p jsonb default '{}') returns jsonb language plpgsql security definer set search_path = public as $$
declare r wo_permintaan%rowtype; w work_orders%rowtype; begin
  if not is_section_head() then raise exception 'Permintaan dirapikan Section Head.'; end if;
  select * into r from wo_permintaan where id = p_id for update; if not found then raise exception 'Permintaan tidak ditemukan.'; end if;
  if r.status = 'jadi_wo' and r.work_order_id is not null then raise exception 'Permintaan ini sudah menjadi Work Order.'; end if;
  if p_aksi = 'wo' then
    if nullif(p->>'location_id', '') is null then raise exception 'Pilih blok di wilayah kerja.'; end if;
    insert into work_orders (source, requesting_division, requester_name, requester_contact, reference_no, title, description, location_id, region_id, priority, requested_date, due_date)
      values ('divisi_lain', r.divisi, r.nama, r.kontak, r.nomor, coalesce(nullif(trim(p->>'judul'), ''), r.judul), concat_ws(E'\n', coalesce(nullif(trim(p->>'uraian'), ''), r.uraian), case when r.tautan is not null then 'Berkas: ' || r.tautan end), (p->>'location_id')::uuid, (select region_id from ref_location where id = (p->>'location_id')::uuid), coalesce(nullif(p->>'prioritas', '')::smallint, 2), (r.at at time zone 'Asia/Jakarta')::date, nullif(p->>'tenggat', '')::date) returning * into w;
    update wo_permintaan set status = 'jadi_wo', work_order_id = w.id, catatan = nullif(trim(p->>'catatan'), ''), diproses_oleh = auth.uid(), diproses_at = now() where id = p_id;
    return jsonb_build_object('wo', w.code, 'id', w.id);
  elsif p_aksi in ('perlu_info','ditolak') then
    if length(trim(coalesce(p->>'catatan', ''))) < 5 then raise exception 'Tulis catatannya.'; end if;
    update wo_permintaan set status = p_aksi, catatan = left(trim(p->>'catatan'), 500), diproses_oleh = auth.uid(), diproses_at = now() where id = p_id; return jsonb_build_object('status', p_aksi);
  end if; raise exception 'Tindakan tidak dikenal.'; end $$;

-- ---------- 3. lama pekerjaan dan jadwal ----------
alter table assignments add column if not exists durasi_hari int check (durasi_hari between 1 and 366), add column if not exists durasi_penuh boolean not null default false;
comment on column assignments.durasi_hari is 'Perkiraan lama pekerjaan oleh Section Head. Tenggat dihitung dari sini.'; comment on column assignments.durasi_penuh is 'true = Sabtu dan Minggu ikut dihitung';
create or replace function hari_kerja_ke(p_mulai date, p_hari int, p_penuh boolean default false) returns date language sql immutable as $$
  select case when p_penuh then p_mulai + p_hari - 1 else (select d from (select g::date as d, row_number() over (order by g) as n from generate_series(p_mulai, p_mulai + p_hari * 2 + 6, interval '1 day') g where extract(isodow from g) < 6) x where n = p_hari) end $$;
create or replace function job_durasi() returns trigger language plpgsql set search_path = public as $$ begin
  if new.durasi_hari is not null and (tg_op = 'INSERT' or (new.durasi_hari, new.durasi_penuh, new.work_date) is distinct from (old.durasi_hari, old.durasi_penuh, old.work_date)) then new.due_date := hari_kerja_ke(new.work_date, new.durasi_hari, new.durasi_penuh); end if; return new; end $$;
drop trigger if exists trg_00_durasi on assignments; create trigger trg_00_durasi before insert or update on assignments for each row execute function job_durasi();

-- ---------- 4. titik kontrol lengkap ----------
alter table titik_kontrol add column if not exists orde text, add column if not exists sd_h_cm numeric, add column if not exists sd_v_cm numeric, add column if not exists pemasang text, add column if not exists foto text[] not null default '{}';
do $$ declare d text; begin d := pg_get_functiondef('simpan_titik(jsonb)'::regprocedure);
  if position('titik_rinci(' in d) = 0 then d := replace(d, 'end loop;', 'perform titik_rinci(x, r); end loop;'); execute d; end if; end $$;
create or replace function titik_rinci(x jsonb, r smallint) returns void language sql security definer set search_path = public as $$
  update titik_kontrol set orde = nullif(left(trim(x->>'orde'), 40), ''), sd_h_cm = nullif(x->>'sd_h_cm', '')::numeric, sd_v_cm = nullif(x->>'sd_v_cm', '')::numeric, pemasang = nullif(left(trim(x->>'pemasang'), 80), '') where aktif and region_id = r and upper(nama) = upper(trim(x->>'nama')) and (x ? 'orde' or x ? 'sd_h_cm' or x ? 'pemasang') $$;
create or replace function foto_titik(p uuid, p_path text, p_hapus boolean default false) returns void language plpgsql security definer set search_path = public as $$ begin
  if not (is_section_head() or has_role('data_processor')) or p not in (select titik_terlihat()) then raise exception 'Foto titik diisi Section Head atau Data Processing wilayahnya.'; end if;
  if p_path !~ ('^titik/' || p || '/[A-Za-z0-9._-]+$') then raise exception 'Letak foto tidak sah.'; end if;
  update titik_kontrol set foto = case when p_hapus then array_remove(foto, p_path) when p_path = any(foto) then foto else foto || p_path end where id = p; end $$;
create or replace function riwayat_titik(p uuid) returns table (at timestamptz, oleh text, aksi text, lama jsonb, baru jsonb) language sql stable security definer set search_path = public as $$
  select l.at, f.full_name, l.action, l.old_data, l.new_data from audit_log l left join profiles f on f.id = l.actor where l.table_name = 'titik_kontrol' and coalesce(l.new_data, l.old_data)->>'id' = p::text and p in (select titik_terlihat()) and (is_section_head() or has_role('data_processor')) order by l.at desc limit 50 $$;

-- ---------- 5. notifikasi versi baru ----------
create or replace function versi_angka(p text) returns int language sql immutable as $$ select case when p ~ '^\d+\.\d+\.\d+$' then split_part(p, '.', 1)::int * 1000000 + split_part(p, '.', 2)::int * 1000 + split_part(p, '.', 3)::int else 0 end $$;
create or replace function kabar_versi(p text) returns int language plpgsql security definer set search_path = public as $$ declare u uuid[]; begin
  u := array(select f.id from profiles f left join versi_pakai v on v.user_id = f.id where f.active and f.role in ('surveyor','asisten_surveyor','data_processor','team_leader','admin') and versi_angka(coalesce(v.versi, '0.0.0')) < versi_angka(p));
  perform notify_users(u, 'versi', 'Versi ' || p || ' tersedia', 'Kirim dulu data yang menunggu, lalu unduh dan pasang di atas versi lama.', null); return coalesce(array_length(u, 1), 0); end $$;
create or replace function versi_berubah() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if new.key = 'versi' and versi_angka(new.value #>> '{}') > versi_angka(old.value #>> '{}') then perform kabar_versi(new.value #>> '{}'); end if; return new; end $$;
drop trigger if exists trg_versi_baru on app_setting; create trigger trg_versi_baru after update of value on app_setting for each row execute function versi_berubah();
create or replace function ingatkan_versi() returns int language plpgsql security definer set search_path = public as $$ begin
  if not is_section_head() then raise exception 'Pengingat versi dikirim Section Head.'; end if; return kabar_versi((select value #>> '{}' from app_setting where key = 'versi')); end $$;

do $$ declare f text; begin
  foreach f in array array['tautan_sah(text)','job_durasi()','titik_rinci(jsonb,smallint)','kabar_versi(text)','versi_berubah()'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['tautan_permintaan(boolean,boolean)','proses_permintaan(uuid,text,jsonb)','foto_titik(uuid,text,boolean)','riwayat_titik(uuid)','ingatkan_versi()'] loop execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop;
  foreach f in array array['permintaan_buka(text)','kirim_permintaan(text,jsonb)','cek_permintaan(text,text)'] loop execute 'revoke all on function ' || f || ' from public'; execute 'grant execute on function ' || f || ' to anon, authenticated'; end loop; end $$;
insert into app_setting (key, value) values ('versi', '"1.6.0"') on conflict (key) do update set value = excluded.value;
notify pgrst, 'reload schema';
