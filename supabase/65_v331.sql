-- =====================================================================
-- LGIP v3.3.1 — Laporan harian Data Processing sebagai catatan harian saja
--   Keputusan Section Head 30 Desember 2026:
--   - jam kerja 8 jam sehari, 08.30 sampai 17.30, istirahat 12.00 sampai 13.00;
--   - laporan harian ditinjau sebagai laporan harian saja; hasil kerja sebuah job dihitung saat job selesai.
--   1. app_setting jam_kerja : jam kerja baku (dipakai Portal untuk nilai awal dan penanda).
--   2. dp_harian_murni()     : laporan harian tidak membawa angka hasil job (titik dan berkas selalu 0);
--                              jam kerja yang kosong diisi jam baku.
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

select catat_migrasi(65, '65_v331.sql', null, 'Laporan harian Data Processing sebagai catatan harian saja: jam kerja baku 8 jam, angka hasil job tidak lagi dibawa laporan harian');
notify pgrst, 'reload schema';
