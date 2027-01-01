-- Pembatal skrip 101: menghapus catatan sumber dan menutup unsur yang belum dipakai. Nama berkas yang sudah tercatat dibiarkan; nama asli tidak pernah berubah.
-- Jalankan ulang skrip 100 sesudahnya untuk mengembalikan acuan_namai dan berkas_cari versi 3.31.0.
begin;
do $$ declare d text := pg_get_functiondef('desain_ajukan(jsonb)'::regprocedure); begin execute regexp_replace(d, '  if jsonb_typeof\(p->''sumber''\)[^\n]*\n', ''); end $$;
drop function if exists acuan_sumber_isi(uuid, jsonb), acuan_sumber_baca(uuid), sumber_simpan(uuid, jsonb), acuan_namai(uuid), berkas_cari(jsonb);
drop table if exists acuan_sumber;
update ref_design_element e set aktif = false where kode in ('INR', 'DRN', 'SWG', 'WS', 'ELC', 'PJU', 'TEL', 'LP', 'CCTV', 'PRM', 'DPT', 'SPL') and not exists (select 1 from engineering_design d where d.unsur = e.kode);
update ref_job_opsi set kode = 'RTW' where grup = 'object' and kode = 'DPT' and not exists (select 1 from assignments where objek = 'DPT') and not exists (select 1 from ref_job_opsi where grup = 'object' and kode = 'RTW');
update ref_job_syarat set objek = 'RTW' where objek = 'DPT' and exists (select 1 from ref_job_opsi where grup = 'object' and kode = 'RTW' and active); update ref_ba set objek = 'RTW' where objek = 'DPT' and exists (select 1 from ref_job_opsi where grup = 'object' and kode = 'RTW' and active);
delete from skema_migrasi where nomor = 101;
notify pgrst, 'reload schema';
commit;
