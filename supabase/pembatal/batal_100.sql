-- Pembatal skrip 100: menghapus pencarian berkas dan penamaan acuan. Nama standar yang sudah tercatat dibiarkan; nama asli tidak pernah berubah.
-- Kode unsur dan objek job yang sudah dipakai tetap ada dan tetap aktif; yang belum dipakai dihapus.
begin;
drop trigger if exists trg_z_namai on design_file;
drop function if exists berkas_cari(jsonb), berkas_kenal(), acuan_namai_picu(), acuan_namai(uuid), nama_acuan(uuid, text, text, text, text, text, int, text), lembar_gambar(text);
drop table if exists ref_jenis_data;
update ref_job_opsi set active = true where grup = 'object' and kode = 'IRD';
delete from ref_job_opsi o where o.grup = 'object' and o.kode in ('INR', 'DRN', 'SWG', 'WS', 'ELC', 'PJU', 'TEL', 'LP', 'CCTV', 'PRM', 'RTW') and not exists (select 1 from assignments a where a.objek = o.kode);
delete from skema_migrasi where nomor = 100;
notify pgrst, 'reload schema';
commit;
