-- =====================================================================
-- LINTANG v3.35.0 — titik rencana jalan, grading, dan dinding penahan (modul Engineering, langkah 2).
--   Internal road: spot elevation centerline (finish dan subgrade) dan laporan stasiun. Grading: spot elevation sudut blok kavling.
--   Dinding perimeter: sudut garis boundary, acuan STA alignment, elevasi typical section. Objek job Grading (GRD) dibuka untuk stakeout. Aman dijalankan ulang.
-- =====================================================================
begin;
alter table titik_jaringan drop constraint if exists titik_jaringan_cara_check; alter table titik_jaringan add constraint titik_jaringan_cara_check check (cara in ('label', 'ujung', 'simbol', 'stasiun', 'elevasi', 'batas'));
insert into ref_job_opsi (grup, kode, nama, sort, active, aturan_ukur, aturan_stakeout) select 'object', 'GRD', 'Grading', 7, true, aturan_ukur, aturan_stakeout from ref_job_opsi where grup = 'object' and kode = 'STM' on conflict do nothing;
insert into ref_job_syarat (objek, sifat, arah, k, nama, wajib, ket, sort, ingat, cara) select 'GRD', sifat, arah, k, nama, wajib, ket, sort, ingat, cara from ref_job_syarat where objek = 'STM' and sifat = 'ukur' on conflict do nothing;
update ref_job_opsi set nama = 'Internal Road (kode lama)' where grup = 'object' and kode = 'IRD' and nama = 'Internal Road'; update ref_job_opsi set nama = 'Internal Road' where grup = 'object' and kode = 'INR'; update ref_design_element set nama = 'Internal Road' where kode = 'INR';
do $$ declare d text := pg_get_functiondef('jaringan_versi(uuid)'::regprocedure); n text; begin if d !~ '''GRD''' then n := replace(d, 'not in (''INR''', 'not in (''GRD'', ''INR'''); if n = d then raise exception 'jaringan_versi berbeda dari yang diperkirakan'; end if; execute n; end if; end $$;
select catat_migrasi(104, '104_v3350.sql', null, 'Titik rencana jalan, grading, dan dinding penahan');
notify pgrst, 'reload schema';
commit;
