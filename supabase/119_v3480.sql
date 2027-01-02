-- =====================================================================
-- LINTANG v3.48.0 — Repository sebagai induk data, langkah 1 (disetujui Section Head 2 Januari 2027)
--   1. Berita acara dari pihak lain yang hanya terikat blok bisa disahkan (perbaikan v3.47.0).
--   2. Sembilan tabel penting mencatat riwayat perubahan.
--   3. Unit terikat ke petak kavling, as-built terikat ke versi gambar. Sistem mengusulkan, Data Processing memastikan. Yang acuannya berganti ditandai.
--   4. Repository pusat menampilkan data LINTANG dan data lama (sebelum LINTANG), hasil banding sah, titik kontrol, dan data landbank tingkat kawasan.
--      Data lama ditandai dan tidak dihitung sebagai data berlaku, jadi kelengkapan rak tidak berubah karenanya.
--   Aman dijalankan ulang.
-- =====================================================================
begin;
create function pg_temp.tambal(p_fungsi text, p text[]) returns void language plpgsql as $f$ declare d text := pg_get_functiondef(p_fungsi::regprocedure); i int; begin
  for i in 1 .. cardinality(p) by 2 loop if position(p[i + 1] in d) > 0 then continue; end if; if position(p[i] in d) = 0 then raise exception '% berbeda dari yang diperkirakan: %', p_fungsi, left(p[i], 90); end if; d := replace(d, p[i], p[i + 1]); end loop; execute d; end $f$;

-- ---------- 1. pengesahan tanpa job ----------
select pg_temp.tambal('ba_sahkan(text,boolean,text)', array[$a$coalesce(b.assignment_id, b.sumber_id), 'approved'$a$, $b$coalesce(b.assignment_id, b.sumber_id, b.location_id), 'approved'$b$]);

-- ---------- 2. riwayat perubahan ----------
do $$ declare t text; begin foreach t in array array['blok_batas', 'produk_versi', 'volume_opname_item', 'landbank_lembar', 'dataset_ukur', 'design_file', 'serah_ukur', 'data_lama', 'wo_permintaan'] loop
  if not exists (select 1 from pg_trigger where tgrelid = t::regclass and tgname = 'trg_audit') then execute format('create trigger trg_audit after insert or update or delete on %I for each row execute function audit_trigger()', t); end if; end loop; end $$;

-- ---------- 3. kaitan ----------
alter table unit_bangunan add column if not exists petak_id uuid references petak_lahan(id) on delete set null;
alter table asbuilt_objek add column if not exists design_version_id uuid references design_version(id) on delete set null;
comment on column unit_bangunan.petak_id is 'Petak kavling tempat unit berdiri, dipastikan Data Processing (v3.48.0)'; comment on column asbuilt_objek.design_version_id is 'Versi gambar yang menjadi acuan as-built (v3.48.0)';
create index if not exists ix_unit_bangunan_petak on unit_bangunan (petak_id); create index if not exists ix_asbuilt_objek_versi on asbuilt_objek (design_version_id);

-- petak yang paling banyak ditempati satu unit, beserta persennya; di bawah 90% perlu dilihat orang
create or replace function kaitan_petak(p_loc uuid, g geometry) returns table(id uuid, kode text, persen int) language sql stable security definer set search_path = public, extensions as $f$
  select t.id, t.kode, round((100 * st_area(st_intersection(t.geom, g)) / nullif(st_area(g), 0))::numeric)::int from petak_lahan t where t.location_id = p_loc and t.status = 'aktif' and t.jenis = 'kavling' and g is not null and t.geom && g and st_intersects(t.geom, g) order by 3 desc nulls last, 2 limit 1 $f$;
-- versi gambar berlaku yang nomor dokumen atau kode desainnya sama dengan nomor yang diketik; lebih dari satu dianggap tidak jelas
create or replace function kaitan_gambar(p_loc uuid, p_no text) returns uuid language sql stable security definer set search_path = public as $f$
  select case when count(*) = 1 then (array_agg(v.id))[1] end from design_version v join engineering_design d on d.id = v.design_id where d.location_id = p_loc and v.status = 'berlaku' and upper(regexp_replace(p_no, '\s', '', 'g')) in (upper(regexp_replace(coalesce(v.no_dokumen, ''), '\s', '', 'g')), upper(d.kode)) and trim(coalesce(p_no, '')) <> '' $f$;

create or replace function kaitan_daftar(p_loc uuid default null) returns jsonb language plpgsql stable security definer set search_path = public as $f$ declare l ref_location%rowtype; begin
  if coalesce(my_role()::text, '') not in ('data_processor', 'team_leader', 'head_geodetic', 'executive', 'admin') then raise exception 'Halaman ini belum dibuka untuk peran Anda.'; end if;
  if p_loc is null then return (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'nama', x.name, 'n', q.n, 'perlu', q.p) order by x.name), '[]') from (select loc, count(*) n, count(*) filter (where perlu) p from (
      select b.location_id loc, b.petak_id is null or t.status <> 'aktif' perlu from unit_bangunan b left join petak_lahan t on t.id = b.petak_id where b.status <> 'nonaktif' and b.project_id in (select visible_projects())
      union all select o.location_id, o.design_version_id is null or v.status in ('diganti', 'ditarik') from asbuilt_objek o left join design_version v on v.id = o.design_version_id where o.status <> 'nonaktif' and o.project_id in (select visible_projects())) z group by 1) q join ref_location x on x.id = q.loc); end if;
  select * into l from ref_location where id = p_loc; if l.id is null or not coalesce(can_see_project(l.project_id), false) then raise exception 'Blok tidak ditemukan di wilayah Anda.'; end if;
  return jsonb_build_object('id', l.id, 'nama', l.name, 'ubah', is_section_head() or has_role('data_processor'),
    'petak', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'kode', kode) order by length(kode), kode), '[]') from petak_lahan where location_id = p_loc and status = 'aktif' and jenis = 'kavling'),
    'gambar', (select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'nama', d.nama, 'versi', v.versi, 'no', v.no_dokumen) order by d.nama), '[]') from design_version v join engineering_design d on d.id = v.design_id where d.location_id = p_loc and v.status = 'berlaku'),
    'unit', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'kode', b.kode, 'petak_id', b.petak_id, 'petak', t.kode, 'ganti', b.petak_id is not null and t.status <> 'aktif', 'usul', u.id, 'usul_kode', u.kode, 'persen', u.persen) order by length(b.kode), b.kode), '[]') from unit_bangunan b left join petak_lahan t on t.id = b.petak_id left join lateral kaitan_petak(p_loc, b.geom) u on true where b.location_id = p_loc and b.status <> 'nonaktif'),
    'asbuilt', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'kode', o.kode, 'nama', o.nama, 'gambar', o.gambar, 'versi_id', o.design_version_id, 'desain', d.nama, 'versi', v.versi, 'ganti', coalesce(v.status in ('diganti', 'ditarik'), false), 'usul', kaitan_gambar(p_loc, o.gambar),
        'pengganti', (select w.id from design_version w where w.design_id = v.design_id and w.status = 'berlaku' limit 1)) order by o.kode), '[]') from asbuilt_objek o left join design_version v on v.id = o.design_version_id left join engineering_design d on d.id = v.design_id where o.location_id = p_loc and o.status <> 'nonaktif')); end $f$;

create or replace function kaitan_simpan(p jsonb) returns int language plpgsql security definer set search_path = public as $f$ declare l uuid := nullif(p->>'lokasi', '')::uuid; x jsonb; n int := 0; begin
  perform serah_kantor(); perform serah_blok(l);
  for x in select * from jsonb_array_elements(coalesce(p->'unit', '[]')) loop
    if not exists (select 1 from petak_lahan where id = (x->>'petak')::uuid and location_id = l and status = 'aktif' and jenis = 'kavling') then raise exception 'Petak kavling tidak ditemukan di blok ini.'; end if;
    update unit_bangunan set petak_id = (x->>'petak')::uuid where id = (x->>'id')::uuid and location_id = l and status <> 'nonaktif'; if not found then raise exception 'Unit tidak ditemukan di blok ini.'; end if; n := n + 1; end loop;
  for x in select * from jsonb_array_elements(coalesce(p->'asbuilt', '[]')) loop
    if not exists (select 1 from design_version v join engineering_design d on d.id = v.design_id where v.id = (x->>'versi')::uuid and d.location_id = l and v.status = 'berlaku') then raise exception 'Versi gambar yang berlaku tidak ditemukan di blok ini.'; end if;
    update asbuilt_objek set design_version_id = (x->>'versi')::uuid where id = (x->>'id')::uuid and location_id = l and status <> 'nonaktif'; if not found then raise exception 'Objek as-built tidak ditemukan di blok ini.'; end if; n := n + 1; end loop;
  if n = 0 then raise exception 'Belum ada kaitan yang dipilih.'; end if; return n; end $f$;
comment on function kaitan_daftar(uuid) is 'Kaitan unit ke petak dan as-built ke versi gambar, dengan usulan sistem (v3.48.0)'; comment on function kaitan_simpan(jsonb) is 'Memastikan kaitan unit dan as-built (v3.48.0)';

-- wajib terikat: berlaku bila petak atau gambarnya memang sudah ada di LINTANG
select pg_temp.tambal('kesesuaian_sahkan(uuid,text)', array[$a$if h->'unit' = '[]' then raise exception 'Belum ada titik terukur yang lolos QA/QC.'; end if;$a$, $b$if h->'unit' = '[]' then raise exception 'Belum ada titik terukur yang lolos QA/QC.'; end if;
  if exists (select 1 from petak_lahan where location_id = a.location_id and status = 'aktif' and jenis = 'kavling') then select string_agg(b.kode, ', ' order by b.kode) into nm from unit_bangunan b left join petak_lahan t on t.id = b.petak_id where b.id in (select (q->>'unit_id')::uuid from jsonb_array_elements(h->'unit') q) and (t.id is null or t.status <> 'aktif'); if nm is not null then raise exception 'Unit % belum terikat ke petak yang aktif. Pastikan dulu di Konstruksi, Kaitan data.', left(nm, 120); end if; end if;$b$]);
select pg_temp.tambal('asbuilt_objek_simpan(jsonb)', array[$a$pt uuid := nullif(p->>'petak_id', '')::uuid; begin$a$, $b$pt uuid := nullif(p->>'petak_id', '')::uuid; dv uuid := nullif(p->>'design_version_id', '')::uuid; begin$b$,
  $a$  r := asbuilt_titik(p->'rencana', 'Garis atau titik rencana'$a$, $b$  if dv is not null and dv is distinct from o.design_version_id and not exists (select 1 from design_version v join engineering_design d on d.id = v.design_id where v.id = dv and d.location_id = l and v.status = 'berlaku') then raise exception 'Versi gambar yang berlaku tidak ditemukan di blok ini.'; end if; dv := coalesce(dv, o.design_version_id, kaitan_gambar(l, p->>'gambar'));
  if i is null and dv is null and exists (select 1 from design_version v join engineering_design d on d.id = v.design_id join ref_design_element e on e.kode = d.unsur where d.location_id = l and v.status = 'berlaku' and e.bidang = 'engineering' and d.unsur <> 'UNT') then raise exception 'Pilih versi gambar yang menjadi acuannya.'; end if;
  r := asbuilt_titik(p->'rencana', 'Garis atau titik rencana'$b$,
  $a$(location_id, project_id, petak_id, kode,$a$, $b$(location_id, project_id, petak_id, design_version_id, kode,$b$, $a$values (l, j, pt, k,$a$, $b$values (l, j, pt, dv, k,$b$, $a$set petak_id = pt, kode = k$a$, $b$set petak_id = pt, design_version_id = dv, kode = k$b$]);

-- ---------- 4. Repository pusat ----------
do $$ declare d text := pg_get_functiondef('katalog_isi(uuid[])'::regprocedure); begin
  if position('''data_lama''' in d) = 0 then
    d := regexp_replace(d, '\s*\$function\$\s*$', $b$
  union all select b.loc, case when x.jenis = 'batas_blok' then 'landbank' when x.jenis = 'petak_siteplan' then 'masterplan' when x.jenis = 'topo_perubahan' then 'survey' else 'konstruksi' end, 'banding:' || x.assignment_id || ':' || x.jenis, 'Hasil banding, ' || case x.jenis when 'titik_rencana' then 'titik rencana' when 'petak_elevasi' then 'elevasi petak' when 'batas_blok' then 'batas blok' when 'petak_siteplan' then 'petak siteplan' when 'unit' then 'unit rumah' when 'jaringan' then 'jaringan' when 'topo_perubahan' then 'perubahan topografi' when 'rencana_grading' then 'rencana grading' when 'serah' then 'serah terima' else x.jenis end, concat_ws(', ', x.terukur || ' dari ' || x.jumlah || ' terukur', case when x.di_luar > 0 then x.di_luar || ' di luar batas' end), 'Job ' || a.job_code || coalesce(', acuan ' || x.acuan_nama || coalesce(' versi ' || x.acuan_versi, ''), ''), (select full_name from profiles where id = x.disahkan_oleh), x.versi, case x.status when 'sah' then 'berlaku' else 'lama' end, coalesce(x.disahkan_pada, x.dibuat_pada), null, null, 'banding_hasil', a.id
    from b join assignments a on a.location_id = b.loc join banding_hasil x on x.assignment_id = a.id and (x.status = 'sah' or x.status = 'lama' and x.disahkan_pada is not null)
  union all select b.loc, 'survey', 'titik:' || x.id, 'Titik kontrol ' || x.nama, concat_ws(', ', x.jenis, 'orde ' || nullif(x.orde, ''), 'kondisi ' || nullif(x.kondisi, '')), concat_ws(', ', x.metode, x.pemasang), (select full_name from profiles where id = x.oleh), null, case when x.aktif then 'berlaku' else 'lama' end, coalesce(x.tgl_ukur::timestamptz, x.at), x.ket, null, 'titik_kontrol', x.id
    from b join titik_kontrol x on x.location_id = b.loc
  union all select b.loc, case x.klas when 'LAC' then 'landbank' when 'MPL' then 'masterplan' when 'ENG' then 'engineering' when 'PROJ' then 'konstruksi' else 'survey' end, 'lama:' || x.id, x.judul, concat_ws(', ', x.kode, 'diukur ' || to_char(x.tgl_ukur, 'DD-MM-YYYY')), coalesce(nullif(x.sumber, ''), 'Arsip sebelum LINTANG'), coalesce(x.pelaksana, (select full_name from profiles where id = x.oleh)), null, 'arsip', x.tgl_ukur::timestamptz, x.catatan, (select array_agg(f.id order by f.nama) from data_lama_berkas f where f.data_id = x.id), 'data_lama', x.id
    from b join data_lama x on x.location_id = b.loc and x.ditarik_at is null
  union all select b.loc, 'landbank', 'wilayah:' || coalesce(z.area_code, z.regional_kode) || ':' || z.jenis, landbank_nama(z.jenis) || case z.cakupan when 'kawasan' then ', satu kawasan' else ', satu regional' end, concat_ws(', ', z.jumlah || ' objek', 'kelas ' || z.kelas), z.penerbit, (select full_name from profiles where id = coalesce(z.diputus_oleh, z.dibuat_oleh)), z.versi, case z.status when 'berlaku' then 'berlaku' when 'draf' then 'tunggu' else 'lama' end, coalesce(z.diputus_pada, z.dibuat_pada), z.catatan, case when z.file_id is not null then array[z.file_id] end, 'landbank_wilayah', z.id
    from b join ref_location l on l.id = b.loc left join ref_area r on r.code = l.area_code join landbank_data z on z.status <> 'ditolak' and (z.cakupan = 'kawasan' and z.area_code = l.area_code or z.cakupan = 'regional' and z.regional_kode = r.regional_kode) $function$
$b$);
    d := replace(d, $a$r.no_gambar, case when r.file_id is not null$a$, $b$concat_ws('. ', r.no_gambar, (select 'Gambar acuannya sudah ' || v.status || ', perlu diperiksa' from design_version v where v.id = j.design_version_id and v.status in ('diganti', 'ditarik'))), case when r.file_id is not null$b$);
    execute d; d := pg_get_functiondef('katalog_isi(uuid[])'::regprocedure); if position('''landbank_wilayah''' in d) = 0 or position('Gambar acuannya sudah' in d) = 0 then raise exception 'katalog_isi berbeda dari yang diperkirakan.'; end if; end if; end $$;
-- kelengkapan rak tetap dihitung dari sumber yang sama seperti sebelumnya
select pg_temp.tambal('katalog_daftar()', array[$a$where sumber <> 'ba_terbit' group by 1, 2)$a$, $b$where sumber not in ('ba_terbit', 'banding_hasil', 'titik_kontrol', 'data_lama', 'landbank_wilayah') group by 1, 2)$b$,
  $a$'luas_m2', (select luas_m2$a$, $b$'arsip', (select count(*) from data_lama x where x.location_id = l.id and x.ditarik_at is null), 'luas_m2', (select luas_m2$b$]);
select pg_temp.tambal('katalog_blok(uuid,boolean)', array[$a$from survey_files f where f.id = any (q.berkas)), '[]')$a$, $b$from survey_files f where f.id = any (q.berkas) and q.sumber <> 'data_lama'), (select jsonb_agg(jsonb_build_object('nama', f.nama, 'format', f.format, 'ukuran', f.ukuran, 'bucket', f.bucket, 'path', f.path) order by f.nama) from data_lama_berkas f where q.sumber = 'data_lama' and f.data_id = q.id), '[]')$b$]);

do $$ begin
  revoke all on function kaitan_petak(uuid, geometry) from public, anon, authenticated; revoke all on function kaitan_gambar(uuid, text) from public, anon, authenticated;
  revoke all on function kaitan_daftar(uuid) from public, anon; grant execute on function kaitan_daftar(uuid) to authenticated; revoke all on function kaitan_simpan(jsonb) from public, anon; grant execute on function kaitan_simpan(jsonb) to authenticated; end $$;
select catat_migrasi(119, '119_v3480.sql', null, 'Repository sebagai induk data: riwayat sembilan tabel, kaitan unit dan as-built, data lama, banding, titik kontrol, dan data kawasan di Repository pusat');
notify pgrst, 'reload schema';
commit;
