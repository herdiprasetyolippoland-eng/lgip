-- Pembatal skrip 103: pembacaan dan pengiriman titik rencana jaringan dihapus. Titik yang sudah masuk ke job tetap di job itu.
begin;
drop trigger if exists trg_zzy_titik_jaringan on assignments; drop trigger if exists trg_zz_titik_jaringan on design_version;
drop function if exists jaringan_simpan(jsonb), jaringan_versi_picu(), jaringan_sebar(uuid), jaringan_job_picu(), jaringan_untuk(assignments), jaringan_pasang(uuid, uuid), jaringan_data(uuid), jaringan_baca(uuid), jaringan_versi(uuid);
drop table if exists titik_jaringan_berkas, titik_jaringan;
update ref_jenis_olah set aktif = false where jenis = 'baca_titik';
delete from skema_migrasi where nomor = 103;
notify pgrst, 'reload schema';
commit;
