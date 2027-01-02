-- Pembatal skrip 122: prakiraan beban dan laporan triwulan dihapus. Tidak ada data yang hilang, karena keduanya hanya membaca.
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 122) then raise exception 'Batalkan dulu skrip yang lebih baru dari 122.'; end if; end $$;
drop function if exists prakiraan_beban(int), laporan_triwulan(date);
delete from skema_migrasi where nomor = 122;
notify pgrst, 'reload schema';
commit;
