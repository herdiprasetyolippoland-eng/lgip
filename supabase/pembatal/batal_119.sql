-- Pembatal skrip 119: kembali ke keadaan skrip 118. Kaitan unit ke petak dan as-built ke versi gambar hilang, karena itu skrip ini berhenti bila sudah ada yang terisi.
-- Bila memang mau dibatalkan, jalankan: set lgip.batal_kaitan = 'ya'; sebelum skrip ini pada sesi yang sama. Riwayat perubahan yang sudah tercatat tidak dihapus.
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 119) then raise exception 'Batalkan dulu skrip yang lebih baru dari 119.'; end if;
  if coalesce(current_setting('lgip.batal_kaitan', true), '') <> 'ya' and (exists (select 1 from unit_bangunan where petak_id is not null) or exists (select 1 from asbuilt_objek where design_version_id is not null)) then raise exception 'Sudah ada kaitan yang dipastikan. Lihat petunjuk di awal skrip ini.'; end if; end $$;
drop trigger if exists trg_audit on blok_batas;
drop trigger if exists trg_audit on produk_versi;
drop trigger if exists trg_audit on volume_opname_item;
drop trigger if exists trg_audit on landbank_lembar;
drop trigger if exists trg_audit on dataset_ukur;
drop trigger if exists trg_audit on design_file;
drop trigger if exists trg_audit on serah_ukur;
drop trigger if exists trg_audit on data_lama;
drop trigger if exists trg_audit on wo_permintaan;
CREATE OR REPLACE FUNCTION public.asbuilt_objek_simpan(p jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$ declare i uuid := nullif(p->>'id', '')::uuid; l uuid := nullif(p->>'location_id', '')::uuid; j uuid; o asbuilt_objek%rowtype; r jsonb; ep int; g geometry; k text; pt uuid := nullif(p->>'petak_id', '')::uuid; begin
  perform serah_kantor(); if i is not null then select * into o from asbuilt_objek where id = i and can_see_project(project_id) for update; if not found then raise exception 'Objek tidak ditemukan.'; end if; l := o.location_id; end if; j := serah_blok(l); select coalesce((p->>'epsg')::int, utm_epsg) into ep from projects where id = j; if ep is null then raise exception 'Sistem koordinat proyek belum diisi.'; end if; if pt is not null and not exists (select 1 from petak_lahan where id = pt and location_id = l and status = 'aktif') then raise exception 'Boundary objek tidak ditemukan di blok ini.'; end if;
  k := upper(trim(coalesce(p->>'kode', ''))); if k !~ '^[A-Z0-9][A-Z0-9./-]{0,29}$' then raise exception 'Kode objek tidak sah. Pakai huruf, angka, titik, garis miring, atau garis hubung.'; end if; if coalesce(trim(p->>'nama'), '') = '' then raise exception 'Nama objek wajib diisi.'; end if; if coalesce(trim(p->>'gambar'), '') = '' then raise exception 'Nomor gambar acuan wajib diisi.'; end if; if coalesce(nullif(p->>'tol_h_mm', ''), nullif(p->>'tol_v_mm', '')) is not null and length(trim(coalesce(p->>'tol_sumber', ''))) < 5 then raise exception 'Tulis nomor berita acara dan wakil Project yang menyepakati batas selisihnya.'; end if; if nullif(p->>'tol_v_mm', '') is not null and nullif(p->>'tol_h_mm', '') is null then raise exception 'Isi juga batas selisih posisi.'; end if; if nullif(p->>'tol_h_mm', '')::numeric <= 0 then raise exception 'Batas selisih harus lebih besar dari nol.'; end if;
  r := asbuilt_titik(p->'rencana', 'Garis atau titik rencana', case when p->>'bentuk' = 'garis' then 2 else 1 end); if nullif(p->>'tol_v_mm', '') is not null and exists (select 1 from jsonb_array_elements(r) x where coalesce(jsonb_typeof(x->3), 'null') = 'null') then raise exception 'Batas elevasi memerlukan elevasi di semua titik rencana.'; end if;
  select st_transform(st_setsrid(case when p->>'bentuk' = 'garis' then st_makeline(q order by u) else st_collect(q order by u) end, ep), 4326) into g from (select u, st_makepoint((x->>1)::float8, (x->>2)::float8) q from jsonb_array_elements(r) with ordinality t(x, u)) z; if p->>'bentuk' = 'garis' and st_length(g::geography) < 0.1 then raise exception 'Garis rencana terlalu pendek.'; end if;
  if i is null then insert into asbuilt_objek (location_id, project_id, petak_id, kode, nama, jenis, bentuk, epsg, rencana, geom, panjang_m, gambar, tol_h_mm, tol_v_mm, tol_sumber, tutup_pada, dibuat_oleh) values (l, j, pt, k, trim(p->>'nama'), p->>'jenis', p->>'bentuk', ep, r, g, case when p->>'bentuk' = 'garis' then st_length(st_transform(g, ep)) end, trim(p->>'gambar'), nullif(p->>'tol_h_mm', '')::numeric, nullif(p->>'tol_v_mm', '')::numeric, trim(p->>'tol_sumber'), nullif(p->>'tutup_pada', '')::date, auth.uid()) returning id into i;
  else update asbuilt_objek set petak_id = pt, kode = k, nama = trim(p->>'nama'), jenis = p->>'jenis', bentuk = p->>'bentuk', epsg = ep, rencana = r, geom = g, panjang_m = case when p->>'bentuk' = 'garis' then st_length(st_transform(g, ep)) end, gambar = trim(p->>'gambar'), tol_h_mm = nullif(p->>'tol_h_mm', '')::numeric, tol_v_mm = nullif(p->>'tol_v_mm', '')::numeric, tol_sumber = trim(p->>'tol_sumber'), tutup_pada = nullif(p->>'tutup_pada', '')::date where id = i; end if; return i;
  exception when unique_violation then raise exception 'Kode % sudah dipakai di blok ini.', k; when check_violation then raise exception 'Jenis atau bentuk objek tidak dikenal.'; end $function$
;
CREATE OR REPLACE FUNCTION public.ba_sahkan(p_kode text, p_ya boolean, p_alasan text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare b ba_terbit%rowtype; begin
  if not coalesce(is_section_head(), false) then raise exception 'Berita acara hasil disahkan Section Head.'; end if; if not p_ya then perform ba_buka(p_kode, p_alasan); return; end if; b := ba_ambil(p_kode, array['siap']); if ba_beda(b) then raise exception 'Hasilnya berubah sejak berita acara ini dikunci. Susun versi baru dulu.'; end if;
  update ba_terbit set keadaan = 'digantikan' where sumber = b.sumber and sumber_id = b.sumber_id and macam = 'hasil' and ref_kode = b.ref_kode and keadaan = 'berlaku' and (b.sumber <> 'serah' or ba_petak(ba_terbit) && ba_petak(b)); update ba_terbit set keadaan = 'berlaku', disahkan_oleh = auth.uid(), disahkan_pada = now() where kode = p_kode;
  insert into approvals (entity_type, entity_id, decision, note, decided_role) values ('ba', coalesce(b.assignment_id, b.sumber_id), 'approved', b.nomor, my_role()); perform notify_users(ba_penerima(b) || array(select assigned_to from assignments where id = b.assignment_id), 'ba_sah', 'Berlaku ' || b.nomor, 'Berita acaranya sudah disahkan dan bisa diunduh.', b.assignment_id); end $function$
;
CREATE OR REPLACE FUNCTION public.katalog_blok(p uuid, p_lama boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare l ref_location%rowtype; un boolean := is_section_head() or has_role('data_processor'); begin
  if not katalog_boleh(p) then raise exception 'Blok ini di luar wilayah kerja Anda.'; end if; select * into l from ref_location where id = p;
  return jsonb_build_object('id', l.id, 'nama', l.name, 'kode', l.id_lokasi, 'project_id', l.project_id, 'unduh', un,
    'batas', (select st_asgeojson(geom, 9)::jsonb from blok_batas where location_id = p and status = 'berlaku' limit 1),
    'petak', (select coalesce(jsonb_agg(jsonb_build_object('kode', kode, 'jenis', jenis, 'geom', st_asgeojson(geom, 7)::jsonb) order by kode), '[]') from petak_lahan where location_id = p and status = 'aktif'),
    'asbuilt', (select coalesce(jsonb_agg(jsonb_build_object('kunci', 'asbuilt:' || id, 'geom', st_asgeojson(geom, 7)::jsonb)), '[]') from asbuilt_objek where location_id = p and status <> 'nonaktif' and geom is not null),
    'lama', (select coalesce(jsonb_object_agg(rak, n), '{}') from (select rak, count(*) n from katalog_isi(array[p]) where status = 'lama' group by 1) z),
    'isi', (select coalesce(jsonb_agg(to_jsonb(q) - '{loc,berkas,akhir}'::text[] || jsonb_build_object('berkas', case when un then coalesce((select jsonb_agg(jsonb_build_object('nama', coalesce(f.std_name, f.file_name), 'format', f.format, 'ukuran', f.size_bytes, 'bucket', f.bucket, 'path', f.storage_path)) from survey_files f where f.id = any (q.berkas)), '[]') else to_jsonb(coalesce(cardinality(q.berkas), 0)) end) order by q.rak, q.akhir desc nulls last, q.kunci, q.versi desc nulls last), '[]') from (select z.*, max(z.pada) over (partition by z.kunci) akhir from katalog_isi(array[p]) z) q where p_lama or q.status <> 'lama')); end $function$
;
CREATE OR REPLACE FUNCTION public.katalog_daftar()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare ids uuid[]; begin
  if coalesce(my_role()::text, '') not in ('data_processor', 'team_leader', 'head_geodetic', 'executive', 'admin') then raise exception 'Repository pusat belum dibuka untuk peran Anda.'; end if;
  ids := array(select l.id from ref_location l where l.kind <> 'umum' and l.status = 'baku' and l.active and (my_role() <> 'data_processor' or is_section_head() or l.id in (select visible_locations())));
  return jsonb_build_object('atur', is_section_head(), 'wajib', (select coalesce(jsonb_object_agg(kelompok, r), '{}') from (select kelompok, jsonb_agg(rak) r from ref_rak_wajib group by 1) w),
    'blok', (with i as materialized (select loc, rak, count(distinct kunci) filter (where status = 'berlaku') n, count(*) filter (where status = 'tunggu') t, count(*) filter (where status = 'layer') y from katalog_isi(ids) where sumber <> 'ba_terbit' group by 1, 2)
      select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'nama', l.name, 'kode', l.id_lokasi, 'regional', coalesce(a.name, 'Lainnya'), 'klas', k.nama, 'kelompok', k.kelompok, 'luas_m2', (select luas_m2 from blok_batas where location_id = l.id and status = 'berlaku' limit 1), 'rak', (select coalesce(jsonb_object_agg(i.rak, jsonb_build_array(i.n, i.t, i.y)), '{}') from i where i.loc = l.id)) order by coalesce(a.sort, 99), l.name), '[]')
      from ref_location l left join ref_area a on a.code = l.area_code left join ref_klas_blok k on k.kode = l.klas where l.id = any (ids))); end $function$
;
CREATE OR REPLACE FUNCTION public.katalog_isi(p_ids uuid[])
 RETURNS TABLE(loc uuid, rak text, kunci text, nama text, ket text, asal text, pj text, versi integer, status text, pada timestamp with time zone, catatan text, berkas uuid[], sumber text, id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with b as (select l.id loc, l.project_id pj from ref_location l where l.id = any (p_ids))
  select b.loc, case when v.jenis = 'volume' then 'konstruksi' else 'survey' end, 'produk:' || concat_ws('/', v.jenis, v.rinci, v.objek, v.bagian), r.nama || coalesce(' ' || nullif(v.rinci, ''), '') || coalesce(', ' || nullif((select o.nama from ref_job_opsi o where o.grup = 'object' and o.kode = v.objek limit 1), ''), ''),
    nullif(v.bagian, ''), 'Job ' || a.job_code || coalesce(', dataset revisi ' || d.revisi, ''), (select full_name from profiles where id = v.oleh), v.versi, case v.status when 'berlaku' then 'berlaku' else 'lama' end, v.berlaku_pada, case when v.status = 'ditarik' then 'Ditarik: ' || coalesce(v.ditarik_alasan, '') end,
    (select array_agg(distinct coalesce(i.file_id, s.file_id)) filter (where coalesce(i.file_id, s.file_id) is not null) from produk_isi i left join surfaces s on s.id = i.surface_id where i.produk_id = v.id), 'produk_versi', v.id
    from b join produk_versi v on v.location_id = b.loc or v.location_id is null and v.project_id = b.pj join ref_produk r on r.kode = v.jenis join assignments a on a.id = v.assignment_id left join dataset_ukur d on d.id = v.dataset_id
  union all select b.loc, 'landbank', 'batas', 'Batas blok', replace(round(x.luas_m2 / 10000, 2)::text, '.', ',') || ' ha, kelas ' || x.kelas, coalesce(nullif(x.berkas, ''), 'Isian batas'), (select full_name from profiles where id = coalesce(x.disahkan_oleh, x.dibuat_oleh)), x.versi, case x.status when 'berlaku' then 'berlaku' when 'draf' then 'tunggu' else 'lama' end, coalesce(x.disahkan_pada, x.dibuat_pada), x.catatan, null, 'blok_batas', x.id
    from b join blok_batas x on x.location_id = b.loc and x.status <> 'ditolak'
  union all select b.loc, 'landbank', 'lembar', 'Lembar parameter', concat_ws(', ', replace(round((z.ukuran->>'luas_m2')::numeric / 10000, 2)::text, '.', ',') || ' ha', case when z.medan is not null then 'lereng rata-rata ' || replace(round((z.medan->'lereng'->>'rata')::numeric, 1)::text, '.', ',') || '%' else 'tanpa data topo' end), 'Batas blok versi ' || z.versi, (select full_name from profiles where id = z.dihitung_oleh), z.versi, case z.status when 'berlaku' then 'berlaku' else 'lama' end, z.dihitung_pada, null, null, 'landbank_lembar', z.id
    from b join landbank_lembar z on z.location_id = b.loc
  union all select b.loc, 'landbank', 'data:' || z.jenis, landbank_nama(z.jenis), concat_ws(', ', z.jumlah || ' objek', case when z.luas_m2 is not null then replace(round(z.luas_m2 / 10000, 2)::text, '.', ',') || ' ha' when z.panjang_m is not null then angka_id(z.panjang_m, 0) || ' m' end, 'kelas ' || z.kelas), z.penerbit, (select full_name from profiles where id = coalesce(z.diputus_oleh, z.dibuat_oleh)), z.versi, case z.status when 'berlaku' then 'berlaku' when 'draf' then 'tunggu' else 'lama' end, coalesce(z.diputus_pada, z.dibuat_pada), case when z.status = 'ditarik' then 'Ditarik: ' || coalesce(z.alasan, '') else z.catatan end, case when z.file_id is not null then array[z.file_id] end, 'landbank_data', z.id
    from b join landbank_data z on z.location_id = b.loc and z.status <> 'ditolak'
  union all select b.loc, case e.bidang when 'masterplan' then 'masterplan' else 'engineering' end, 'desain:' || d.id, d.nama, e.nama || ', ' || case v.tahap when 'siap_bangun' then 'siap bangun' else v.tahap end || coalesce(', ' || v.no_dokumen, ''), 'Diterima dari ' || d.divisi, coalesce(v.pengesah, d.divisi), v.versi, case v.status when 'berlaku' then 'berlaku' when 'diajukan' then 'tunggu' else 'lama' end, coalesce(v.berlaku_pada, v.diajukan_pada, v.dibuat_pada), case when v.status = 'ditarik' then 'Ditarik: ' || coalesce(v.alasan, '') else v.catatan end,
    (select array_agg(f.file_id) from design_file f where f.version_id = v.id and f.file_id is not null), 'design_version', v.id
    from b join engineering_design d on d.location_id = b.loc join ref_design_element e on e.kode = d.unsur join design_version v on v.design_id = d.id and v.status in ('berlaku', 'diajukan', 'diganti', 'ditarik')
  union all select b.loc, 'masterplan', 'layer:' || y.id, y.name, case y.category when 'tata_guna' then 'Tata guna lahan' when 'rencana' then 'Gambar rencana' else 'Masterplan' end || ', ' || coalesce(y.feature_count, 0) || ' objek', 'Layer acuan', (select full_name from profiles where id = y.created_by), null, 'layer', y.created_at, null, case when y.source_file_id is not null then array[y.source_file_id] end, 'spatial_layers', y.id
    from b join spatial_layers y on y.project_id = b.pj and y.category in ('masterplan', 'tata_guna', 'rencana')
  union all select b.loc, 'konstruksi', 'oe:' || o.kode, 'Owner Estimate ' || o.kode, o.nama, 'Topo asli dan rencana grading', coalesce(o.penyetuju_qs, (select full_name from profiles where id = o.dibuat_oleh)), o.versi, case o.status when 'disetujui' then 'berlaku' when 'diajukan' then 'tunggu' else 'lama' end, coalesce(o.diputus_pada, o.diajukan_pada, o.dibuat_pada), o.no_dokumen, null, 'volume_oe', o.id
    from b join volume_oe o on (o.location_id = b.loc or o.location_id is null and o.project_id = b.pj) and o.status in ('disetujui', 'diajukan', 'diganti')
  union all select b.loc, 'konstruksi', 'opname:' || o.id, 'Opname ' || coalesce(o.nama, o.kode), 'Diukur ' || to_char(n.tgl_ukur, 'DD-MM-YYYY'), 'Owner Estimate ' || o.kode || ' versi ' || o.versi, (select full_name from profiles where id = coalesce(n.disepakati_oleh, n.dibuat_oleh)), n.urut, case when n.status = 'draf' then 'tunggu' when n.urut = (select max(urut) from volume_opname where oe_id = o.id and status = 'disepakati') then 'berlaku' else 'lama' end, coalesce(n.disepakati_pada, n.dibuat_pada), n.no_berita_acara, (select ba_berkas(x) from ba_terbit x where x.kode = n.ba_kode), 'volume_opname', n.id
    from b join volume_oe o on (o.location_id = b.loc or o.location_id is null and o.project_id = b.pj) join volume_opname n on n.oe_id = o.id
  union all select b.loc, 'konstruksi', 'akhir:' || o.id, 'Akun final ' || coalesce(o.nama, o.kode), null, 'Owner Estimate ' || o.kode || ' versi ' || o.versi, h.penyetuju_qs, 1, 'berlaku', h.pada, h.no_dokumen, null, 'volume_akhir', o.id
    from b join volume_oe o on (o.location_id = b.loc or o.location_id is null and o.project_id = b.pj) join volume_akhir h on h.oe_id = o.id
  union all select b.loc, 'konstruksi', 'lahan', 'Serah terima lahan', q.n || ' dari ' || q.t || ' boundary diterima', 'Hasil ukur lahan', 'Section Head', null, 'berlaku', q.at, null, (select array_agg(distinct f.id) from serah_petak z join petak_lahan t on t.id = z.petak_id join ba_terbit x on x.kode = z.ba_kode cross join lateral unnest(ba_berkas(x)) f(id) where t.location_id = b.loc and z.status = 'diterima'), 'serah_petak', null
    from b cross join lateral (select count(*) filter (where z.id is not null) n, count(distinct p.id) t, max(z.diputus_pada) at from petak_lahan p left join serah_petak z on z.petak_id = p.id and z.status = 'diterima' where p.location_id = b.loc and p.status = 'aktif') q where q.n > 0
  union all select b.loc, 'konstruksi', 'unit:' || q.tahap, 'Unit rumah, ' || lower(t.nama), q.n || ' unit disahkan dari ' || q.tot, 'Papan unit', 'Section Head', null, 'berlaku', q.at, null, null, 'kesesuaian_unit', null
    from b cross join lateral (select k.tahap, count(distinct k.unit_id) n, max(k.disahkan_pada) at, (select count(*) from unit_bangunan w where w.location_id = b.loc and w.status = 'aktif') tot from kesesuaian_unit k join unit_bangunan u on u.id = k.unit_id where u.location_id = b.loc and u.status = 'aktif' and k.terbaru and k.disahkan_pada is not null and k.hasil = 'sesuai' group by k.tahap) q join ref_tahap_unit t on t.kode = q.tahap
  union all select b.loc, 'konstruksi', 'asbuilt:' || j.id, 'As-built ' || j.nama, initcap(j.jenis) || coalesce(', selisih posisi ' || round(r.dh_maks_mm) || ' mm', ''), 'Terhadap gambar ' || coalesce(j.gambar, '-'), (select full_name from profiles where id = coalesce(r.diputus_oleh, r.dibuat_oleh)), r.revisi, case r.status when 'berlaku' then 'berlaku' when 'draf' then 'tunggu' else 'lama' end, coalesce(r.diputus_pada, r.dibuat_pada), r.no_gambar, case when r.file_id is not null then array[r.file_id] end, 'asbuilt_revisi', r.id
    from b join asbuilt_objek j on j.location_id = b.loc and j.status <> 'nonaktif' join asbuilt_revisi r on r.objek_id = j.id and r.status <> 'dikembalikan'
  union all select b.loc, case when x.ref_kode like 'BA-LAC-%' then 'landbank' when x.ref_kode like 'BA-MPL-%' then 'masterplan' when x.ref_kode like 'BA-PROJ-%' or x.ref_kode = 'BA-ENG-01' then 'konstruksi' else 'survey' end, 'ba:' || x.kode, x.jenis, concat_ws(', ', x.nomor, x.penerbit), case x.macam when 'luar' then 'Dokumen pihak lain' when 'lapangan' then 'BA Generator di HP' else coalesce('Job ' || (select job_code from assignments where id = x.assignment_id), x.pekerjaan) end, (select full_name from profiles where id = coalesce(x.disahkan_oleh, x.oleh)), x.versi, case x.keadaan when 'berlaku' then 'berlaku' when 'digantikan' then 'lama' else 'tunggu' end, coalesce(x.disahkan_pada, x.at), x.catatan, ba_berkas(x), 'ba_terbit', null::uuid
    from b join ba_terbit x on x.location_id = b.loc and x.keadaan <> 'ditarik' $function$
;
CREATE OR REPLACE FUNCTION public.kesesuaian_sahkan(p uuid, p_catatan text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare a assignments%rowtype; h jsonb; u jsonb; k uuid; n int := 0; nc int := 0; tt text[]; aw text; nm text; begin
  if not coalesce(is_section_head(), false) then raise exception 'Mengesahkan kesesuaian adalah wewenang Section Head.'; end if; select * into a from assignments where id = p for update; if not found then raise exception 'Job tidak ditemukan.'; end if; h := kesesuaian_hitung(p); if h is null then raise exception 'Job ini tidak terhubung ke titik rencana unit.'; end if; if h->'unit' = '[]' then raise exception 'Belum ada titik terukur yang lolos QA/QC.'; end if;
  perform pg_advisory_xact_lock(hashtext('nc' || a.location_id)); aw := 'NC-' || (select code from ref_location where id = a.location_id) || '-';
  for u in select * from jsonb_array_elements(h->'unit') loop
    if exists (select 1 from kesesuaian_unit where unit_id = (u->>'unit_id')::uuid and tahap = h->>'tahap' and fase = h->>'fase' and terbaru and assignment_id = p and rincian = u and toleransi->>'id' is not distinct from h #>> '{toleransi,id}') then continue; end if;
    update kesesuaian_unit set terbaru = false where unit_id = (u->>'unit_id')::uuid and tahap = h->>'tahap' and fase = h->>'fase' and terbaru;
    insert into kesesuaian_unit (unit_id, tahap, fase, assignment_id, version_id, revisi, hasil, sementara, alasan, toleransi, alat, rincian, titik, luar, belum, catatan, disahkan_oleh) values ((u->>'unit_id')::uuid, h->>'tahap', h->>'fase', p, (h->>'version_id')::uuid, (select coalesce(max(revisi), 0) + 1 from kesesuaian_unit where unit_id = (u->>'unit_id')::uuid and tahap = h->>'tahap' and fase = h->>'fase'), u->>'hasil', (h->>'sementara')::boolean, h->'alasan', h->'toleransi', h->'alat', u, (u->>'titik')::int, (u->>'luar')::int, (u->>'belum')::int, nullif(trim(p_catatan), ''), auth.uid()) returning id into k; n := n + 1;
    if u->>'hasil' <> 'belum' then update ketidaksesuaian x set status = 'ditutup', ditutup_pada = now(), ditutup_karena = case u->>'hasil' when 'sesuai' then 'Pengukuran ulang ' || a.job_code || ' sesuai' else 'Diganti hasil ukur ' || a.job_code end from kesesuaian_unit y where y.id = x.kesesuaian_id and x.unit_id = (u->>'unit_id')::uuid and x.tahap = h->>'tahap' and y.fase = h->>'fase' and x.status <> 'ditutup'; end if;
    if u->>'hasil' = 'tidak' then select array_agg(distinct z) into tt from (select q->>'no' z from jsonb_array_elements(u->'baris') q where q->>'hasil' = 'tidak' union select (q->>'a') || ' ke ' || (q->>'b') from jsonb_array_elements(coalesce(nullif(u->'tambahan', 'null'), '[]')) q where q->>'hasil' = 'tidak') y;
      select string_agg(s, '; ') into nm from (select (q->>'no') || ': posisi ' || coalesce(round((q->>'dh')::numeric)::text, '-') || ' mm' || coalesce(', elevasi ' || round((q->>'dz')::numeric) || ' mm', '') s from jsonb_array_elements(u->'baris') q where q->>'hasil' = 'tidak' union all select (q->>'jenis') || ' ' || (q->>'a') || ' ke ' || (q->>'b') || ': ' || (q->>'d') || ' mm' from jsonb_array_elements(coalesce(nullif(u->'tambahan', 'null'), '[]')) q where q->>'hasil' = 'tidak' limit 12) y;
      insert into ketidaksesuaian (kode, kesesuaian_id, unit_id, tahap, titik, uraian) values (aw || lpad((select coalesce(max(substr(kode, length(aw) + 1)::int), 0) + 1 from ketidaksesuaian where left(kode, length(aw)) = aw)::text, 4, '0'), k, (u->>'unit_id')::uuid, h->>'tahap', tt, coalesce(nm, 'Di luar toleransi')); nc := nc + 1; end if; end loop;
  return jsonb_build_object('unit', n, 'ketidaksesuaian', nc); end $function$
;
drop function if exists kaitan_daftar(uuid), kaitan_gambar(uuid,text), kaitan_petak(uuid,geometry), kaitan_simpan(jsonb);
drop index if exists ix_unit_bangunan_petak; drop index if exists ix_asbuilt_objek_versi; alter table unit_bangunan drop column if exists petak_id; alter table asbuilt_objek drop column if exists design_version_id;
delete from skema_migrasi where nomor = 119;
notify pgrst, 'reload schema';
commit;
