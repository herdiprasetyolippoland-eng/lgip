-- =====================================================================
-- LGIP v3.18.0 — APK baru langsung meminta pembaruan ke HP tim (permintaan Section Head 31 Desember 2026)
--   Setelah APK terbit dan lolos pemeriksaan, alur GitHub memanggil rilis_apk(). Seketika itu tim diberi tahu dan aplikasinya menawarkan pembaruan.
--   Aplikasi lama baru terkunci mulai hari kerja berikutnya, supaya PIC yang sedang mengukur tidak terhenti di tengah pekerjaan.
--   Section Head bisa mewajibkan saat itu juga, atau menahan versi yang bermasalah. Kunci lama tetap berlaku untuk versi yang lebih tua.
--   Setelan 'versi' yang selama ini tertinggal di 2.4.1 ikut diperbarui, sehingga pengingat harian kembali bekerja.
--   Luas dari sebaran titik tidak lagi macet pada server dengan pustaka spasial lama. Butuh skrip 83. Aman dijalankan ulang.
-- =====================================================================
begin;
-- versi yang berlaku saat ini. baru, url_baru, dan wajib hanya ada selama masa tunggu
create or replace function versi_android() returns jsonb language sql stable security definer set search_path = public as $$
  select case when value ? 'baru' and now() >= (value->>'wajib')::timestamptz then (value - 'baru' - 'url_baru' - 'wajib') || jsonb_build_object('versi', value->>'baru', 'url', value->>'url_baru') else value end from app_setting where key = 'versi_android' $$;
create or replace function versi_target() returns text language sql stable security definer set search_path = public as $$ select coalesce(v->>'baru', v->>'versi') from (select versi_android() v) x $$;

create or replace function rilis_apk(p_versi text, p_url text, p_langsung boolean default false) returns jsonb language plpgsql security definer set search_path = public as $$
declare v jsonb := versi_android(); w timestamptz; d date := (now() at time zone 'Asia/Jakarta')::date; begin
  if p_versi !~ '^\d+\.\d+\.\d+$' or p_url !~ '^https://github\.com/[^ ]+\.apk$' then raise exception 'Nomor versi atau tautan APK tidak sah.'; end if;
  if versi_angka(p_versi) <= versi_angka(coalesce(v->>'baru', v->>'versi')) then return v || jsonb_build_object('hasil', 'dilewati'); end if;
  -- aplikasi sebelum 3.18 belum mengenal masa tunggu, jadi peralihan pertama langsung diwajibkan
  if p_langsung or versi_angka(v->>'versi') < versi_angka('3.18.0') then v := (v - 'baru' - 'url_baru' - 'wajib') || jsonb_build_object('versi', p_versi, 'url', p_url);
  else d := d + 1; while hari_libur(d) is not null loop d := d + 1; end loop; w := d::timestamp at time zone 'Asia/Jakarta'; v := v || jsonb_build_object('baru', p_versi, 'url_baru', p_url, 'wajib', w); end if;
  update app_setting set value = v, updated_at = now() where key = 'versi_android';
  insert into app_setting (key, value) values ('versi', to_jsonb(p_versi)) on conflict (key) do update set value = excluded.value, updated_at = now(); return v || jsonb_build_object('hasil', 'diumumkan'); end $$;

create or replace function atur_rilis(p_aksi text) returns jsonb language plpgsql security definer set search_path = public as $$
declare v jsonb; begin
  if not is_section_head() then raise exception 'Versi aplikasi tim diatur Section Head.'; end if; select value into v from app_setting where key = 'versi_android' for update; if not v ? 'baru' then raise exception 'Tidak ada versi baru yang sedang ditawarkan.'; end if;
  if p_aksi = 'wajibkan' then v := v || jsonb_build_object('wajib', now()); perform notify_users(array(select f.id from profiles f left join versi_pakai k on k.user_id = f.id where f.active and versi_angka(coalesce(k.versi, '0.0.0')) < versi_angka(v->>'baru')), 'versi', 'LGIP ' || (v->>'baru') || ' wajib dipasang sekarang', 'Aplikasi Android terkunci sampai diperbarui. Data yang belum terkirim tetap aman di HP.', null);
  elsif p_aksi = 'tahan' then delete from notifications where kind = 'versi' and read_at is null; update app_setting set value = v->'versi', updated_at = now() where key = 'versi'; v := v - 'baru' - 'url_baru' - 'wajib';
  else raise exception 'Pilih wajibkan atau tahan.'; end if;
  update app_setting set value = v, updated_at = now() where key = 'versi_android'; return versi_android(); end $$;

create or replace function kabar_versi(p text) returns int language plpgsql security definer set search_path = public as $$ declare u uuid[]; v jsonb := versi_android(); begin
  u := array(select f.id from profiles f left join versi_pakai k on k.user_id = f.id where f.active and f.role in ('surveyor','asisten_surveyor','data_processor','team_leader','admin') and versi_angka(coalesce(k.versi, '0.0.0')) < versi_angka(p));
  delete from notifications where kind = 'versi' and read_at is null and user_id = any(u);
  perform notify_users(u, 'versi', 'Perbarui LGIP ke versi ' || p, case when v->>'baru' = p then 'Perbarui selagi ada sinyal. Mulai ' || to_char((v->>'wajib')::timestamptz at time zone 'Asia/Jakarta', 'DD/MM/YYYY') || ' aplikasi lama terkunci. Data yang belum terkirim tetap aman di HP.'
    else 'Aplikasi Android terkunci sampai diperbarui. Ketuk untuk mengunduh. Data yang belum terkirim tetap aman di HP.' end, null); return coalesce(array_length(u, 1), 0); end $$;
create or replace function ingat_versi_harian() returns void language plpgsql security definer set search_path = public as $$ begin if hari_libur((now() at time zone 'Asia/Jakarta')::date) is null then perform kabar_versi(versi_target()); end if; end $$;
do $$ declare r record; d text; n text; begin
  for r in select * from (values ('status_versi()'), ('catat_versi(text,text)')) x(f) loop d := pg_get_functiondef(r.f::regprocedure); if d ~ 'versi_target' then continue; end if;
    n := regexp_replace(d, 'select\s+value->>''versi''\s+into\s+b\s+from\s+app_setting\s+where\s+key\s*=\s*''versi_android''', 'b := versi_target()'); if n = d then raise exception 'Fungsi % berbeda dari yang diperkirakan', r.f; end if; execute n; end loop;
  d := pg_get_functiondef('jaga_versi()'::regprocedure); if d !~ 'm\s*:=\s*versi_android' then n := regexp_replace(d, 'select\s+value\s+into\s+m\s+from\s+app_setting\s+where\s+key\s*=\s*''versi_android''', 'm := versi_android()'); if n = d then raise exception 'Fungsi jaga_versi berbeda dari yang diperkirakan'; end if; execute n; end if; end $$;
-- bentuk cekung pada GEOS di bawah 3.11 dihitung sangat lambat (ribuan titik bisa bermenit-menit); server seperti itu memakai bentuk cembung
create or replace function geos_baru() returns boolean language sql stable set search_path = public as $$ select split_part(g, '.', 1)::int * 100 + split_part(g, '.', 2)::int >= 311 from substring(postgis_geos_version() from '^\d+\.\d+') g $$;
do $$ declare d text := pg_get_functiondef('luas_titik(geometry,uuid)'::regprocedure); n text; begin if d ~ 'geos_baru' then return; end if; n := regexp_replace(d, 'if\s+st_npoints\(p_g\)\s*>=\s*12\s+then', 'if st_npoints(p_g) >= 12 and geos_baru() then'); if n = d then raise exception 'Fungsi luas_titik berbeda dari yang diperkirakan'; end if; execute n; end $$;
revoke all on function geos_baru() from public, anon, authenticated;
revoke all on function rilis_apk(text, text, boolean), atur_rilis(text), versi_target(), kabar_versi(text), ingat_versi_harian() from public, anon, authenticated; grant execute on function atur_rilis(text) to authenticated;
select catat_migrasi(84, '84_v3180.sql', null, 'APK baru langsung meminta pembaruan ke HP tim');
notify pgrst, 'reload schema';
commit;
