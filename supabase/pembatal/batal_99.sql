-- Pembatal skrip 99: pimpinan bisa mengunduh lagi seperti v3.30.0.
begin;
drop policy if exists lgip_obj_read on storage.objects;
create policy lgip_obj_read on storage.objects for select to authenticated using (bucket_id in ('raw-survey', 'field-photos', 'processed', 'deliverables', 'reference') and my_role() is not null and (not is_scoped() or owner = auth.uid() or not storage_foreign(name)));
drop function if exists berkas_pimpinan(text, text);
do $$ declare d text := pg_get_functiondef('catat_ekspor(jsonb)'::regprocedure); begin execute replace(d, ' if my_role() in (''head_geodetic'', ''executive'') then raise exception ''Hak akses: Unduhan hanya untuk Data Processing dan Section Head.''; end if;', ''); end $$;
delete from skema_migrasi where nomor = 99;
notify pgrst, 'reload schema';
commit;
