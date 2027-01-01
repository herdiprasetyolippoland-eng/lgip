-- Pembatal skrip 98: menghapus Repository pusat. Tabel sumbernya tidak tersentuh.
begin;
drop function if exists katalog_wajib_atur(text, text[]), katalog_blok(uuid, boolean), katalog_daftar(), katalog_isi(uuid[]), katalog_boleh(uuid);
drop table if exists ref_rak_wajib;
delete from skema_migrasi where nomor = 98;
notify pgrst, 'reload schema';
commit;
