-- Pembatal skrip 105: Grading kembali wajib surface pada setiap versi, dan berkas titik rencana kembali berlabel hasil pemeriksaan.
-- Versi gambar saja yang sudah diterima dibiarkan apa adanya.
begin;
do $$ declare d text := pg_get_functiondef('desain_ajukan(jsonb)'::regprocedure); begin
  d := replace(d, $a$if e.perlu_surface and sf is null then if not exists (select 1 from design_file q join survey_files g on g.id = q.file_id where q.version_id = v.id and q.peran = 'lampiran' and g.format = 'DXF') then kr := array_append(kr, 'surface rencana (LandXML atau DXF 3DFACE), atau gambar DXF untuk titik rencana');
    elsif exists (select 1 from design_version w join design_file q on q.version_id = w.id and q.peran = 'surface' where w.design_id = d.id and w.status = 'berlaku') then raise exception 'Versi yang berlaku membawa surface rencana. Sertakan surface pada versi ini, atau buka desain tersendiri untuk gambar titik rencana dengan mengisi Bagian.'; end if; end if;
  if e.perlu_surface and sf is not null and s.id is null then kr := array_append(kr, 'tanah asli acuan'); end if;$a$,
    $a$if e.perlu_surface and sf is null then kr := array_append(kr, 'surface rencana (LandXML atau DXF 3DFACE)'); end if; if e.perlu_surface and s.id is null then kr := array_append(kr, 'tanah asli acuan'); end if;$a$);
  d := replace(d, $a$elsif ajukan and (not e.perlu_surface or sf is null and exists (select 1 from design_file q join survey_files g on g.id = q.file_id where q.version_id = v.id and q.peran = 'lampiran' and g.format = 'DXF')) and$a$, $a$elsif ajukan and not e.perlu_surface and$a$); execute d;
  execute replace(pg_get_functiondef('cek_satu(text,uuid)'::regprocedure), $a$or (i->>'acuan_produk_id' is null and (i->>'periksa' = 'tanpa_surface' or not coalesce((i->>'perlu')::boolean, false)))$a$, $a$or (i->>'acuan_produk_id' is null and not coalesce((i->>'perlu')::boolean, false))$a$);
  execute replace(pg_get_functiondef('berkas_kenal()'::regprocedure), $a$when 'hasil' then case when exists (select 1 from titik_jaringan_berkas tj where tj.file_id = f.id) then 'Titik rencana' else 'Hasil pemeriksaan' end$a$, $a$when 'hasil' then 'Hasil pemeriksaan'$a$);
  execute replace(pg_get_functiondef('acuan_namai(uuid)'::regprocedure), $a$when 'hasil' then case when exists (select 1 from titik_jaringan_berkas tj where tj.file_id = q.file_id) then 'TTK' else 'HSL' end$a$, $a$when 'hasil' then 'HSL'$a$); end $$;
select acuan_namai(version_id) from titik_jaringan_berkas;
delete from skema_migrasi where nomor = 105;
notify pgrst, 'reload schema';
commit;
