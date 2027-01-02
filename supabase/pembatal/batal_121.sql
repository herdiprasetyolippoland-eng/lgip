-- Pembatal skrip 121: dashboard pimpinan dihapus beserta angka bulanan dan target yang sudah ditetapkan.
-- Berhenti bila sudah ada target yang ditetapkan. Bila memang mau dibatalkan, jalankan: set lgip.batal_indikator = 'ya'; sebelum skrip ini pada sesi yang sama.
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 121) then raise exception 'Batalkan dulu skrip yang lebih baru dari 121.'; end if;
  if coalesce(current_setting('lgip.batal_indikator', true), '') <> 'ya' and exists (select 1 from ref_indikator where status = 'ditetapkan') then raise exception 'Sudah ada target yang ditetapkan. Lihat petunjuk di awal skrip ini.'; end if;
  if exists (select 1 from pg_extension where extname = 'pg_cron') then perform cron.unschedule(jobid) from cron.job where jobname = 'lgip_indikator'; end if; end $$;
drop function if exists dashboard_pimpinan(date), indikator_atur(jsonb), indikator_hitung(date), indikator_nilai(date,smallint), indikator_target(numeric[],date), indikator_warna(ref_indikator,numeric,integer,date);
drop table if exists indikator_bulan, ref_indikator;
delete from skema_migrasi where nomor = 121;
notify pgrst, 'reload schema';
commit;
