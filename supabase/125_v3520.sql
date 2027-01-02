-- LINTANG skrip 125 (v3.52.0, APK 65): ringkasan satu blok untuk aplikasi HP, dan foto kemajuan ruas dari PIC.
--   1. hp_blok(): tanpa isian = daftar blok milik pengguna; dengan blok = batas, petak, ruas, as-built, dan untuk kantor isi Repository. Ringkas supaya bisa disimpan di HP tanpa sinyal.
--   2. ruas_catat(): menerima foto yang diunggah PIC ke tempat foto lapangan. Catatan yang dikirim ulang tidak menjadi dua.
--   Tidak ada tabel baru dan tidak ada data yang berubah.
begin;
create function pg_temp.tambal(p_fungsi text, p text[]) returns void language plpgsql as $f$ declare d text := pg_get_functiondef(p_fungsi::regprocedure); i int; begin
  for i in 1 .. cardinality(p) by 2 loop if position(p[i + 1] in d) > 0 then continue; end if; if position(p[i] in d) = 0 then raise exception '% berbeda dari yang diperkirakan: %', p_fungsi, left(p[i], 90); end if; d := replace(d, p[i], p[i + 1]); end loop; execute d; end $f$;

create or replace function hp_blok(p_loc uuid default null) returns jsonb language plpgsql stable security definer set search_path = public as $f$ declare l ref_location%rowtype; kt boolean; begin
  if my_role() is null then raise exception 'Akun belum aktif.'; end if;
  if p_loc is null then return (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'nama', x.name, 'kode', coalesce(x.id_lokasi, x.code), 'kawasan', a.name, 'tim', r.name, 'lat', x.lat, 'lon', x.lon, 'luas_m2', (select b.luas_m2 from blok_batas b where b.location_id = x.id and b.status = 'berlaku' limit 1), 'ruas', (select count(*) from ruas z where z.location_id = x.id and z.status = 'aktif'),
      'tunggu', (select count(*) from ruas_maju g join ruas z on z.id = g.ruas_id where z.location_id = x.id and z.status = 'aktif' and g.status = 'diajukan'), 'job', (select count(*) from assignments j where j.location_id = x.id and j.assigned_to = auth.uid() and j.job_approval = 'approved' and j.status::text in ('planned', 'in_progress', 'returned', 'submitted'))) order by coalesce(a.sort, 99), x.name), '[]')
    from ref_location x left join ref_area a on a.code = x.area_code left join regions r on r.id = x.region_id where x.kind <> 'umum' and x.status = 'baku' and x.active and x.project_id in (select visible_projects()) and (not is_scoped() or x.id in (select visible_locations()))); end if;
  perform bangun_lihat(p_loc); if is_scoped() and p_loc not in (select visible_locations()) then raise exception 'Blok ini di luar wilayah kerja Anda.'; end if; select * into l from ref_location where id = p_loc; kt := coalesce(katalog_boleh(p_loc), false);
  return jsonb_build_object('id', l.id, 'nama', l.name, 'kode', coalesce(l.id_lokasi, l.code), 'project_id', l.project_id, 'lat', l.lat, 'lon', l.lon, 'klas', (select nama from ref_klas_blok where kode = l.klas), 'kawasan', (select name from ref_area where code = l.area_code), 'pada', now(), 'kantor', kt,
    'batas', (select jsonb_build_object('luas_m2', b.luas_m2, 'kelas', b.kelas, 'versi', b.versi, 'metode', b.metode, 'tanggal', b.tanggal_ukur) from blok_batas b where b.location_id = l.id and b.status = 'berlaku' limit 1),
    'petak', (select coalesce(jsonb_object_agg(jenis, jsonb_build_object('n', n, 'm2', m2, 'ok', ok)), '{}') from (select p.jenis, count(*) n, sum(p.luas_m2) m2, count(*) filter (where exists (select 1 from serah_petak s where s.petak_id = p.id and s.status = 'diterima')) ok from petak_lahan p where p.location_id = l.id and p.status = 'aktif' group by 1) q),
    'ruas', ruas_daftar(l.id) - '{petak,gambar,asbuilt}'::text[],
    'asbuilt', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'kode', o.kode, 'nama', o.nama, 'jenis', o.jenis, 'panjang_m', o.panjang_m, 'tol_h_mm', o.tol_h_mm, 'tol_v_mm', o.tol_v_mm, 'gambar', (select d.nama || ' v' || v.versi from design_version v join engineering_design d on d.id = v.design_id where v.id = o.design_version_id), 'ganti', exists (select 1 from design_version v where v.id = o.design_version_id and v.status in ('diganti', 'ditarik')),
        'rev', (select jsonb_build_object('revisi', r.revisi, 'tanggal', r.tgl_ukur, 'n', r.n, 'dh', r.dh_maks_mm, 'dv', r.dv_ekstrem_mm, 'cakupan', r.cakupan_pct, 'hasil', r.hasil, 'status', r.status, 'no', r.no_gambar) from asbuilt_revisi r where r.objek_id = o.id and r.status <> 'diganti' order by (r.status = 'berlaku') desc, r.revisi desc limit 1)) order by o.jenis, o.kode), '[]') from asbuilt_objek o where o.location_id = l.id and o.status = 'aktif'),
    'konstruksi', case when kt then konstruksi_ringkas(l.id) #> '{blok,0}' end,
    'wajib', case when kt then (select coalesce(jsonb_agg(w.rak), '[]') from ref_rak_wajib w join ref_klas_blok k on k.kelompok = w.kelompok where k.kode = l.klas) end,
    'rak', case when kt then (with i as materialized (select distinct on (kunci) rak, kunci, nama, ket, versi, pada from katalog_isi(array[l.id]) where status = 'berlaku' order by kunci, pada desc nulls last) select coalesce(jsonb_object_agg(rak, jsonb_build_object('n', n, 'isi', isi)), '{}') from (select rak, count(*) n, (jsonb_path_query_array(jsonb_agg(jsonb_build_object('nama', nama, 'ket', ket, 'versi', versi, 'pada', pada) order by pada desc nulls last), '$[0 to 7]')) isi from i group by 1) q) end); end $f$;
comment on function hp_blok(uuid) is 'Ringkasan blok untuk aplikasi HP: daftar blok pengguna, atau isi satu blok (v3.52.0)';

-- foto dari PIC disimpan di tempat foto lapangan; barisnya dibuat di sini karena PIC tidak menulis berkas olahan
create or replace function ruas_foto(p_id uuid, p_path text, p_project uuid) returns uuid language plpgsql security definer set search_path = public as $f$ begin
  if p_path is distinct from p_project || '/ruas/' || p_id || '.jpg' then raise exception 'Alamat foto tidak sesuai.'; end if; if exists (select 1 from survey_files where id = p_id) then return p_id; end if;
  if not exists (select 1 from storage.objects where bucket_id = 'field-photos' and name = p_path and (owner = auth.uid() or owner_id = auth.uid()::text)) then raise exception 'Fotonya belum terunggah. Kirim ulang.'; end if;
  insert into survey_files (id, project_id, file_name, format, bucket, storage_path, stage, survey_date, uploaded_by, metadata) values (p_id, p_project, 'Foto ruas ' || to_char(wib_today(), 'YYYY-MM-DD') || '.jpg', 'LAINNYA', 'field-photos', p_path, 'processed', wib_today(), auth.uid(), '{"source": "hasil_olah", "kategori": "dokumentasi", "ruas": "ya"}'); return p_id; end $f$;
comment on function ruas_foto(uuid, text, uuid) is 'Mencatat foto kemajuan ruas dari HP, dipakai ruas_catat (v3.52.0)';
revoke all on function ruas_foto(uuid, text, uuid) from public, anon, authenticated;
select pg_temp.tambal('ruas_catat(jsonb)', array[$a$if f is not null and not exists$a$, $b$if f is null and nullif(p->>'foto', '') is not null then f := ruas_foto(i, p->>'foto', r.project_id); end if; if f is not null and not exists$b$]);
revoke all on function hp_blok(uuid) from public, anon; grant execute on function hp_blok(uuid) to authenticated;
select catat_migrasi(125, '125_v3520.sql', null, 'Ringkasan blok untuk aplikasi HP dan foto kemajuan ruas dari PIC');
notify pgrst, 'reload schema';
commit;
