-- Pembatal skrip 102: pembacaan siteplan dihapus. Boundary yang sudah tersimpan tidak dihapus, hanya catatan asal versinya.
begin;
drop function if exists siteplan_terap(uuid, jsonb, uuid[]), siteplan_banding(uuid, jsonb), siteplan_hasil(uuid), siteplan_baca(uuid, jsonb), siteplan_versi(uuid), petak_kunci(uuid);
alter table petak_lahan drop column if exists sumber_versi;
update ref_jenis_olah set aktif = false where jenis = 'baca_siteplan';
delete from skema_migrasi where nomor = 102;
notify pgrst, 'reload schema';
commit;
