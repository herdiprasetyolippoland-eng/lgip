-- Pembatal skrip 124: neraca luas, dampak gambar, kajian, dan paket data dihapus. Tidak ada data yang hilang.
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 124) then raise exception 'Batalkan dulu skrip yang lebih baru dari 124.'; end if; end $$;
drop trigger if exists trg_zzzzz_gambar_ganti on design_version;
drop function if exists dampak_gambar(uuid), gambar_ganti(), gambar_terdampak(uuid,uuid), kajian_blok(uuid), neraca_luas(uuid), paket_blok(uuid,boolean);
drop index if exists ix_survey_files_versi;
delete from skema_migrasi where nomor = 124;
notify pgrst, 'reload schema';
commit;
