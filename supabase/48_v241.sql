-- LGIP v2.4.1: pengaman "admin pertama". Jalankan setelah 47_v240.sql. Aman dijalankan ulang; tidak mengubah data.
-- ---------- 1. admin pertama hanya untuk pemasangan baru ----------
-- Sebelumnya: selama tidak ada akun berperan 'admin', akun mana pun yang sudah masuk (termasuk akun baru
-- yang belum diaktifkan) bisa memanggil claim_first_admin() dan menjadi admin. Sejak v0.8.3 Section Head
-- bertindak sebagai administrator, sehingga keadaan "tanpa admin" bisa terjadi di server yang sudah dipakai.
-- Sekarang: hanya berlaku bila belum ada admin MAUPUN Section Head, yaitu pada pemasangan baru.
create or replace function claim_first_admin() returns text language plpgsql security definer set search_path = public as $$
begin
  perform pg_advisory_xact_lock(724301);
  if auth.uid() is null then raise exception 'Belum masuk.'; end if;
  if exists (select 1 from profiles where role in ('admin', 'team_leader')) then
    return 'Sudah ada admin atau Section Head. Minta Section Head mengaktifkan akun Anda.';
  end if;
  perform set_config('lgip.bypass_guard', 'on', true);
  update profiles set role = 'admin', active = true where id = auth.uid();
  perform set_config('lgip.bypass_guard', 'off', true);
  return 'Akun Anda sekarang admin.';
end $$;
revoke all on function claim_first_admin() from public, anon;
grant execute on function claim_first_admin() to authenticated;
comment on function claim_first_admin() is 'Hanya untuk pemasangan baru: berlaku selama belum ada admin maupun Section Head (v2.4.1).';

-- ---------- 2. periksa sekali setelah menjalankan skrip ini ----------
-- Hasil yang diharapkan: 0 baris. Bila ada baris, akun itu menjadi admin dan perlu ditinjau Section Head.
--   select p.full_name, p.email, p.role, p.active, p.updated_at from profiles p where p.role = 'admin';

-- ---------- 3. versi: jalankan SETELAH APK v2.4.1 terbit, ganti NN dengan nomor build di halaman Releases ----------
-- insert into app_setting (key, value) values ('versi_android', '{"versi":"2.4.1","url":"https://github.com/herdiprasetyolippoland-eng/lgip/releases/download/field-build-NN/LGIP-Field-NN.apk","aktif":true}') on conflict (key) do update set value = app_setting.value || (excluded.value - 'aktif'), updated_at = now();
-- insert into app_setting (key, value) values ('versi', '"2.4.1"') on conflict (key) do update set value = excluded.value, updated_at = now();
