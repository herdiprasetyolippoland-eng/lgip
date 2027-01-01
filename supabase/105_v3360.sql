-- =====================================================================
-- LINTANG v3.36.0 — versi Grading berisi gambar saja untuk titik rencana (ketetapan Section Head 1 Januari 2027).
--   1. Unsur yang wajib surface (Grading) boleh diajukan tanpa surface bila membawa gambar DXF. Versi seperti itu hanya dipakai untuk titik rencana.
--      Volume dan serah terima lahan tetap memakai surface rencana dari LandXML; aturan keduanya tidak berubah.
--   2. Versi gambar saja tidak boleh menggantikan versi berlaku yang membawa surface, dan wajib mencatat penerbit, tanggal terbit, dan status terbit.
--   3. Berkas titik rencana dikenali sebagai Titik rencana di Repository dan bernama lembar TTK.
--   Aman dijalankan ulang.
-- =====================================================================
begin;
do $$ declare d text := pg_get_functiondef('desain_ajukan(jsonb)'::regprocedure); n text; begin if d ~ 'gambar DXF untuk titik rencana' then return; end if;
  n := replace(d, $a$if e.perlu_surface and sf is null then kr := array_append(kr, 'surface rencana (LandXML atau DXF 3DFACE)'); end if; if e.perlu_surface and s.id is null then kr := array_append(kr, 'tanah asli acuan'); end if;$a$,
    $a$if e.perlu_surface and sf is null then if not exists (select 1 from design_file q join survey_files g on g.id = q.file_id where q.version_id = v.id and q.peran = 'lampiran' and g.format = 'DXF') then kr := array_append(kr, 'surface rencana (LandXML atau DXF 3DFACE), atau gambar DXF untuk titik rencana');
    elsif exists (select 1 from design_version w join design_file q on q.version_id = w.id and q.peran = 'surface' where w.design_id = d.id and w.status = 'berlaku') then raise exception 'Versi yang berlaku membawa surface rencana. Sertakan surface pada versi ini, atau buka desain tersendiri untuk gambar titik rencana dengan mengisi Bagian.'; end if; end if;
  if e.perlu_surface and sf is not null and s.id is null then kr := array_append(kr, 'tanah asli acuan'); end if;$a$);
  if n = d then raise exception 'desain_ajukan berbeda dari yang diperkirakan (kelengkapan)'; end if; d := n;
  n := replace(d, $a$elsif ajukan and not e.perlu_surface and$a$, $a$elsif ajukan and (not e.perlu_surface or sf is null and exists (select 1 from design_file q join survey_files g on g.id = q.file_id where q.version_id = v.id and q.peran = 'lampiran' and g.format = 'DXF')) and$a$);
  if n = d then raise exception 'desain_ajukan berbeda dari yang diperkirakan (sumber)'; end if; execute n; end $$;
do $$ declare d text := pg_get_functiondef('cek_satu(text,uuid)'::regprocedure); n text; begin if d ~ $a$i->>'periksa' = 'tanpa_surface' or not coalesce$a$ then return; end if;
  n := replace(d, $a$or (i->>'acuan_produk_id' is null and not coalesce((i->>'perlu')::boolean, false))$a$, $a$or (i->>'acuan_produk_id' is null and (i->>'periksa' = 'tanpa_surface' or not coalesce((i->>'perlu')::boolean, false)))$a$);
  if n = d then raise exception 'cek_satu berbeda dari yang diperkirakan'; end if; execute n; end $$;
do $$ declare d text := pg_get_functiondef('berkas_kenal()'::regprocedure); n text; begin if d ~ 'tj.file_id = f.id' then return; end if;
  n := replace(d, $a$when 'hasil' then 'Hasil pemeriksaan'$a$, $a$when 'hasil' then case when exists (select 1 from titik_jaringan_berkas tj where tj.file_id = f.id) then 'Titik rencana' else 'Hasil pemeriksaan' end$a$);
  if n = d then raise exception 'berkas_kenal berbeda dari yang diperkirakan'; end if; execute n; end $$;
do $$ declare d text := pg_get_functiondef('acuan_namai(uuid)'::regprocedure); n text; begin if d ~ 'tj.file_id = q.file_id' then return; end if;
  n := replace(d, $a$when 'hasil' then 'HSL'$a$, $a$when 'hasil' then case when exists (select 1 from titik_jaringan_berkas tj where tj.file_id = q.file_id) then 'TTK' else 'HSL' end$a$);
  if n = d then raise exception 'acuan_namai berbeda dari yang diperkirakan'; end if; execute n; end $$;
select acuan_namai(version_id) from titik_jaringan_berkas;
select catat_migrasi(105, '105_v3360.sql', null, 'Versi Grading berisi gambar saja untuk titik rencana');
notify pgrst, 'reload schema';
commit;
