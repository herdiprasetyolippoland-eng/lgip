-- =====================================================================
-- LINTANG v3.30.1 — pimpinan (Head dan Executive) melihat tanpa mengunduh, di seluruh LINTANG (keputusan Section Head 1 Januari 2027).
--   Yang tetap terbuka: foto lapangan dan gambar pratinjau yang tampil di layar. Peran lain tidak berubah. Aman dijalankan ulang.
-- =====================================================================
begin;
create or replace function berkas_pimpinan(p_bucket text, p_nama text) returns boolean language sql stable security definer set search_path = public as $$ select coalesce(my_role() not in ('head_geodetic', 'executive'), true) or p_bucket = 'field-photos' or p_bucket in ('processed', 'reference') and p_nama ~* '(\.(png|jpe?g|webp)|/grid3d\.json)$' $$;
revoke all on function berkas_pimpinan(text, text) from public, anon; grant execute on function berkas_pimpinan(text, text) to authenticated;
drop policy if exists lgip_obj_read on storage.objects;
create policy lgip_obj_read on storage.objects for select to authenticated using (bucket_id in ('raw-survey', 'field-photos', 'processed', 'deliverables', 'reference') and my_role() is not null and (not is_scoped() or owner = auth.uid() or not storage_foreign(name)) and berkas_pimpinan(bucket_id, name));
-- ekspor yang dibuat di peramban (CSV, DXF, GeoJSON) selalu dicatat lebih dulu; pimpinan berhenti di sini
do $$ declare d text := pg_get_functiondef('catat_ekspor(jsonb)'::regprocedure); n text; begin if d !~ 'Unduhan hanya untuk' then
  n := replace(d, 'if my_role() is null then raise exception ''Akun tidak aktif.''; end if;', 'if my_role() is null then raise exception ''Akun tidak aktif.''; end if; if my_role() in (''head_geodetic'', ''executive'') then raise exception ''Hak akses: Unduhan hanya untuk Data Processing dan Section Head.''; end if;'); if n = d then raise exception 'catat_ekspor berbeda dari yang diperkirakan'; end if; execute n; end if; end $$;
select catat_migrasi(99, '99_v3301.sql', null, 'Head dan Executive melihat tanpa mengunduh');
notify pgrst, 'reload schema';
commit;
