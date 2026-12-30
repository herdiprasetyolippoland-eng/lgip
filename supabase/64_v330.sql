-- =====================================================================
-- LGIP v3.3.0 — Perbaikan dari uji terima 30 Desember 2026: bukti sebelum laporan
--   1. report_gate() : laporan pengolahan ditolak bila data ukur mentah job itu belum diperiksa QA/QC server.
--      Sebelumnya gerbang hanya menolak versi olah yang GAGAL QA/QC; data mentah yang tidak pernah
--      dibaca dan diperiksa lolos tanpa pemeriksaan (temuan uji: job sampai tahap terbit tanpa QA/QC).
--      Berlaku untuk berkas tabel titik (CSV, TXT, PNT, XLS, XLSX) berperan "ukur" dari kiriman yang
--      tidak dikembalikan. Berkas yang dilepas Section Head dengan alasan tetap lolos.
--   2. dp_jam_wajar() : jam kerja di laporan harian Data Processing paling banyak 16 jam sehari.
--      Baris lama tidak diubah dan tidak diperiksa ulang kecuali jam kerjanya diganti.
-- Tidak ada tabel atau kolom baru. Aman dijalankan ulang.
-- =====================================================================
create or replace function report_gate() returns trigger language plpgsql security definer set search_path = public as $$
declare n text; m text; begin
  if auth.uid() is null or current_setting('lgip.bypass_guard', true) = 'on' then return new; end if;
  select string_agg(coalesce(f.std_name, f.file_name), ', ') into n from survey_files f where f.id = any(new.file_ids) and f.peran = 'ukur' and f.stage <> 'raw' and exists (select 1 from survey_points s where s.file_id = f.id) and not qa_ok(f.id);
  if n is not null then raise exception 'Belum lolos QA/QC: %. Perbaiki lalu periksa ulang, atau minta Section Head melepas dengan alasan.', n; end if;
  if new.assignment_id is not null then
    select string_agg(r.file_name, ', ') into m from survey_files r
     where r.assignment_id = new.assignment_id and r.stage = 'raw' and r.peran = 'ukur' and r.format in ('CSV','TXT','PNT','XLS','XLSX')
       and r.qa_release_at is null
       and (r.handover_id is null or exists (select 1 from data_handovers h where h.id = r.handover_id and h.status <> 'dikembalikan'))
       and not exists (select 1 from survey_files c where c.parent_file_id = r.id and qa_ok(c.id));
    if m is not null then raise exception 'Data ukur belum diperiksa QA/QC server: %. Buka Ruang Olah, jalankan langkah QA/QC pada berkas itu, lalu laporkan hasilnya. Section Head dapat melepas berkas dengan alasan.', m; end if;
  end if;
  return new; end $$;
revoke all on function report_gate() from public, anon, authenticated;
comment on function report_gate() is 'Menolak laporan pengolahan bila versi olah gagal QA/QC, atau bila data ukur mentah job itu belum diperiksa QA/QC server (v3.3.0)';

create or replace function dp_jam_wajar() returns trigger language plpgsql set search_path = public as $$ begin
  if new.work_hours is not null and new.work_hours > 16 and (tg_op = 'INSERT' or new.work_hours is distinct from old.work_hours) then
    raise exception 'Jam kerja sehari paling banyak 16 jam. Yang diisi: % jam.', new.work_hours; end if;
  return new; end $$;
revoke all on function dp_jam_wajar() from public, anon, authenticated;
drop trigger if exists trg_jam_wajar on dp_daily_reports;
create trigger trg_jam_wajar before insert or update of work_hours on dp_daily_reports for each row execute function dp_jam_wajar();
comment on function dp_jam_wajar() is 'Laporan harian Data Processing: jam kerja paling banyak 16 jam sehari (v3.3.0)';

select catat_migrasi(64, '64_v330.sql', null, 'Perbaikan uji terima: laporan pengolahan ditolak bila data ukur mentah belum diperiksa QA/QC server; jam kerja laporan harian paling banyak 16 jam');
notify pgrst, 'reload schema';
