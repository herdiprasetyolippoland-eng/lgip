-- =====================================================================
-- LGIP v3.3.1 — Laporan harian Data Processing sebagai catatan harian saja
--   Keputusan Section Head 30 Desember 2026:
--   - jam kerja 8 jam sehari, 08.30 sampai 17.30, istirahat 12.00 sampai 13.00;
--   - laporan harian ditinjau sebagai laporan harian saja; hasil kerja sebuah job dihitung saat job selesai.
--   1. app_setting jam_kerja : jam kerja baku (dipakai Portal untuk nilai awal dan penanda).
--   2. dp_harian_murni()     : laporan harian tidak membawa angka hasil job (titik dan berkas selalu 0);
--                              jam kerja yang kosong diisi jam baku.
--   3. dp_jam_wajar()        : lembur tidak dihitung, jam paling banyak jam baku; hari_kerja_berikut() untuk hari lanjutan.
-- Angka lama pada baris yang sudah ada tidak diubah kecuali baris itu disunting.
-- Tidak ada tabel atau kolom baru. Aman dijalankan ulang.
-- =====================================================================
insert into app_setting (key, value) values ('jam_kerja', '{"mulai":"08:30","selesai":"17:30","istirahat_mulai":"12:00","istirahat_selesai":"13:00","jam":8}'::jsonb) on conflict (key) do nothing;

create or replace function dp_harian_murni() returns trigger language plpgsql security definer set search_path = public as $$ begin
  new.points_processed := 0; new.files_processed := 0;
  if new.work_hours is null then new.work_hours := coalesce((select (value->>'jam')::numeric from app_setting where key = 'jam_kerja'), 8); end if;
  return new; end $$;
revoke all on function dp_harian_murni() from public, anon, authenticated;
drop trigger if exists trg_harian_murni on dp_daily_reports;
create trigger trg_harian_murni before insert or update on dp_daily_reports for each row execute function dp_harian_murni();
comment on function dp_harian_murni() is 'Laporan harian Data Processing hanya catatan harian: angka titik dan berkas selalu 0, jam kosong diisi jam baku (v3.3.1)';

-- 3. Lembur tidak dihitung: jam kerja laporan harian paling banyak jam baku (8). Pekerjaan sesudah 17.30
--    dilanjutkan pada hari kerja berikutnya, melewati akhir pekan, hari libur, dan cuti orang itu.
create or replace function dp_jam_wajar() returns trigger language plpgsql security definer set search_path = public as $$
declare j numeric := coalesce((select (value->>'jam')::numeric from app_setting where key = 'jam_kerja'), 8); begin
  if new.work_hours is not null and new.work_hours > j and (tg_op = 'INSERT' or new.work_hours is distinct from old.work_hours) then
    raise exception 'Jam kerja sehari paling banyak % jam (08.30 sampai 17.30, istirahat 12.00 sampai 13.00). Yang diisi: % jam. Pekerjaan sesudah 17.30 tidak dihitung; lanjutkan pada hari kerja berikutnya.', j, new.work_hours; end if;
  return new; end $$;
revoke all on function dp_jam_wajar() from public, anon, authenticated;
comment on function dp_jam_wajar() is 'Laporan harian Data Processing: jam kerja paling banyak jam baku; lembur tidak dihitung (v3.3.1)';

create or replace function hari_kerja_berikut(p_user uuid, p_tgl date) returns date language plpgsql stable security definer set search_path = public as $$
declare d date := p_tgl; n int := 0; begin
  if auth.uid() is not null and p_user is distinct from auth.uid() and not is_section_head() then raise exception 'Hanya untuk diri sendiri atau Section Head'; end if;
  loop d := d + 1; n := n + 1; exit when n > 120 or (hari_libur(d) is null and not on_leave(p_user, d)); end loop;
  return d; end $$;
revoke all on function hari_kerja_berikut(uuid, date) from public, anon;
grant execute on function hari_kerja_berikut(uuid, date) to authenticated;
comment on function hari_kerja_berikut(uuid, date) is 'Hari kerja berikutnya untuk seseorang, melewati akhir pekan, hari libur, dan cutinya (v3.3.1)';

select catat_migrasi(65, '65_v331.sql', null, 'Laporan harian Data Processing sebagai catatan harian saja: jam kerja baku 8 jam, lembur tidak dihitung, angka hasil job tidak lagi dibawa laporan harian');
notify pgrst, 'reload schema';
