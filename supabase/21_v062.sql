-- LGIP v0.6.2 — Section Head bisa menerbitkan job lagi.
-- Sebab: setelah menyimpan, aplikasi meminta kode job. Aturan baca mencari job itu lewat fungsi yang belum
-- bisa melihat baris yang baru disimpan, sehingga penyimpanan dibatalkan dengan pesan "tidak berwenang".
-- Jalankan setelah 20_v061.sql. Aman dijalankan ulang.
drop policy if exists assignments_read on assignments;
create policy assignments_read on assignments for select to authenticated using (is_section_head() or can_see_assignment(id));
