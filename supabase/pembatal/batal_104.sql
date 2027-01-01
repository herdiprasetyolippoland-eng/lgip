-- Pembatal skrip 104: objek Grading ditutup bila belum dipakai, dan unsur grading tidak lagi dibaca titiknya. Titik yang sudah tersimpan dibiarkan.
begin;
do $$ begin execute replace(pg_get_functiondef('jaringan_versi(uuid)'::regprocedure), 'not in (''GRD'', ', 'not in ('); end $$;
update ref_job_opsi set nama = 'Jalan internal' where grup = 'object' and kode = 'INR'; update ref_job_opsi set nama = 'Internal Road' where grup = 'object' and kode = 'IRD'; update ref_design_element set nama = 'Jalan internal' where kode = 'INR';
delete from ref_job_syarat where objek = 'GRD' and not exists (select 1 from assignments where objek = 'GRD'); delete from ref_job_opsi where grup = 'object' and kode = 'GRD' and not exists (select 1 from assignments where objek = 'GRD');
delete from skema_migrasi where nomor = 104;
notify pgrst, 'reload schema';
commit;
