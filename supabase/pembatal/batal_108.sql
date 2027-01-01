-- Pembatal skrip 108: pilihan format dan batas hitung (area of interest) dilepas, fungsi kembali seperti skrip 107. Isi fungsi di bawah ini salinan keadaan skrip 107.
-- Yang sudah dicatat pengguna tidak dihapus: tabel area_hitung, kolom volume_oe.area_id, dan ref_pilihan hanya dibuang bila belum dipakai. Syarat cara terima dan status terbit dipasang lagi bila isinya masih cocok.
-- Portal v3.39.0 memerlukan skrip 108. Jalankan batal_109.sql lebih dulu, kembalikan Portal ke v3.38.1, baru jalankan berkas ini.
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 108) then raise exception 'Batalkan dulu skrip yang lebih baru dari 108.'; end if; end $$;
drop function if exists area_daftar(uuid), area_epsg(uuid), area_rinci(uuid,integer), area_ringkas(), area_simpan(jsonb), area_tarik(uuid,text), area_ubah(jsonb,integer,integer), pilihan_ada(text,text), pilihan_atur(jsonb), pilihan_daftar();
CREATE OR REPLACE FUNCTION public.berkas_cari(p jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare un boolean := is_section_head() or has_role('data_processor'); sm boolean := is_section_head() or my_role() in ('head_geodetic', 'executive', 'admin'); t text := lower(trim(coalesce(p->>'q', ''))); lw int := greatest(0, coalesce((p->>'lewati')::int, 0)); ka text[]; begin
  if coalesce(my_role()::text, '') not in ('data_processor', 'team_leader', 'head_geodetic', 'executive', 'admin') then raise exception 'Repository pusat belum dibuka untuk peran Anda.'; end if; ka := regexp_split_to_array(t, '\s+');
  return (with b as materialized (select k.*, coalesce(f.std_name, f.file_name) nama, f.file_name asli, f.format, f.size_bytes, f.bucket, f.storage_path, f.uploaded_at, f.uploaded_by, a.job_code, l.name blok, coalesce(kode_regional(l.id, l.region_id), '') reg from folder_kenal() k join survey_files f on f.id = k.id left join assignments a on a.id = f.assignment_id left join ref_location l on l.id = k.loc
        where (sm or k.loc in (select visible_locations()) or f.uploaded_by = auth.uid()) and (coalesce((p->>'lama')::boolean, false) or k.terkini)),
     c as materialized (select * from b where (coalesce(p->>'kawasan', '') = '' or b.kawasan = p->>'kawasan') and (coalesce(p->>'kelompok', '') = '' or b.kelompok = p->>'kelompok') and (coalesce(p->>'pekerjaan', '') = '' or b.pekerjaan = p->>'pekerjaan') and (coalesce(p->>'loc', '') = '' or b.loc = (p->>'loc')::uuid) and (coalesce(p->>'reg', '') = '' or b.reg = p->>'reg') and (t = '' or not exists (select 1 from unnest(ka) w where position(w in lower(concat_ws(' ', b.nama, b.asli, b.job_code, b.blok, b.rinci))) = 0))),
     d as materialized (select * from c where (coalesce(p->>'jenis', '') = '' and jenis <> 'LLN' or jenis = p->>'jenis') and (coalesce(p->>'unsur', '') = '' or unsur = p->>'unsur'))
   select jsonb_build_object('unduh', un, 'jumlah', (select count(*) from d), 'jenis', (select jsonb_agg(jsonb_build_object('kode', r.kode, 'nama', r.nama, 'ket', r.ket, 'n', (select count(*) from c where c.jenis = r.kode and (coalesce(p->>'unsur', '') = '' or c.unsur = p->>'unsur'))) order by r.urut) from ref_jenis_data r),
     'unsur', (select coalesce(jsonb_agg(jsonb_build_object('kode', e.kode, 'nama', e.nama, 'n', (select count(*) from c where c.unsur = e.kode and (coalesce(p->>'jenis', '') = '' and c.jenis <> 'LLN' or c.jenis = p->>'jenis'))) order by e.urut), '[]') from ref_design_element e where exists (select 1 from b where b.unsur = e.kode)),
     'blok', (select coalesce(jsonb_agg(distinct jsonb_build_object('id', loc, 'nama', blok)), '[]') from b where loc is not null),
     'baris', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', z.id, 'nama', z.nama, 'asli', nullif(z.asli, z.nama), 'jenis', z.jenis, 'rinci', z.rinci, 'unsur', z.unsur, 'blok', z.blok, 'job', z.job_code, 'versi', z.versi, 'lama', case when not z.terkini then true end, 'format', z.format, 'ukuran', z.size_bytes, 'pada', z.uploaded_at, 'oleh', (select full_name from profiles where profiles.id = z.uploaded_by),
      'terbit', coalesce(s.tgl_terbit, w.tgl_terbit), 'penerbit', coalesce(s.penerbit, w.penerbit), 'pengirim', coalesce(s.pengirim, w.pengirim), 'cara', coalesce(s.cara, w.cara), 'diterima', coalesce(s.diterima, w.diterima), 'kelompok', z.kelompok, 'pekerjaan', z.pekerjaan, 'kawasan', z.kawasan, 'loc', z.loc, 'status_terbit', s.status_terbit, 'revisi', s.revisi, 'siteplan', s.acuan_siteplan, 'topografi', s.acuan_topografi, 'diukur', g.survey_date, 'alat', g.alat, 'bucket', case when un then z.bucket end, 'path', case when un then z.storage_path end)) order by z.uploaded_at desc, z.nama), '[]') from (select * from d order by uploaded_at desc, nama limit 50 offset lw) z left join lateral (select a.* from design_file q join acuan_sumber a on a.version_id = q.version_id where q.file_id = z.id order by a.tgl_terbit desc limit 1) s on true left join berkas_kawasan w on w.file_id = z.id left join lateral (select f.survey_date, (select string_agg(concat_ws(' ', e.brand, e.model), ', ') from equipment e where e.id = f.equipment_id) alat from survey_files f where f.id = z.id and f.stage = 'raw' and z.jenis in ('UKR', 'STK')) g on true))); end $function$
;
CREATE OR REPLACE FUNCTION public.berkas_kenal()
 RETURNS TABLE(id uuid, jenis text, rinci text, unsur text, loc uuid, versi integer, terkini boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with ds as (select distinct on (q.file_id) q.file_id, q.peran, d.unsur, e.bidang, d.location_id, v.versi, v.status from design_file q join design_version v on v.id = q.version_id join engineering_design d on d.id = v.design_id join ref_design_element e on e.kode = d.unsur where q.file_id is not null order by q.file_id, v.versi desc),
   ly as (select distinct on (source_file_id) source_file_id, category from spatial_layers where source_file_id is not null order by source_file_id, created_at desc),
   ab as (select distinct on (r.file_id) r.file_id, j.location_id, r.revisi, r.status from asbuilt_revisi r join asbuilt_objek j on j.id = r.objek_id where r.file_id is not null order by r.file_id, r.revisi desc),
   vo as (select s.file_id, x.loc, x.p from (select topo_id s, location_id loc, 'EXI' p from volume_oe union select rencana_id, location_id, 'DSN' from volume_oe union select n.surface_id, o.location_id, 'UKR' from volume_opname n join volume_oe o on o.id = n.oe_id) x join surfaces s on s.id = x.s where s.file_id is not null),
   kw as (select file_id, location_id, pekerjaan, perihal, versi, aktif from berkas_kawasan),
   f as (select f.id, f.metadata m, f.format, f.stage::text stage, f.peran, f.assignment_id, a.objek, a.tipe, a.location_id, f.metadata->>'product' pr, case when f.std_name ~ '^\d\d' then substring(f.std_name from '^\d\d(?:\.\d)?') else kode_folder(f.stage::text, f.peran, f.format, f.file_name, f.metadata) end k, substring(f.std_name from '_v(\d+)\.?[^_]*$')::int v,
      case a.objek when 'IRD' then 'INR' when 'MC0' then 'GRD' when 'MCO' then 'GRD' when 'STM' then 'GRD' when 'BWP' then 'UNT' when 'PCG' then 'UNT' when 'SLF' then 'UNT' when 'KLM' then 'UNT' when 'PLT' then 'UNT' when 'SBP' then 'SPL' else (select e.kode from ref_design_element e where e.kode = a.objek) end us from survey_files f left join assignments a on a.id = f.assignment_id)
  select f.id, case when ds.file_id is not null then case ds.bidang when 'masterplan' then 'SPL' else 'DSN' end when ab.file_id is not null then 'ASB' when kw.file_id is not null then case kw.pekerjaan when 'VOL' then 'VOL' when 'ASB' then 'ASB' when 'STL' then 'BAC' else 'DOK' end when ly.category in ('masterplan', 'tata_guna', 'rencana') then 'SPL' when ly.category = 'batas' then 'BTS'
      when f.pr in ('qfield_package', 'aspect_raster', 'hillshade_raster', 'slope_raster') then 'LLN' when f.pr like 'volume%' or f.k = '03.2' and f.m->>'jenis' = 'Opname Volume' then 'VOL'
      when f.k = '00.1' then 'BTS' when f.k = '00.2' then case when f.objek = 'SBP' then 'SPL' else 'DSN' end when f.k = '00.3' then 'STK' when f.k = '00.4' then 'EXI' when f.k = '04.1' then 'BAC' when f.k = '04.2' then 'LAP' when f.k = '05' then 'DOK'
      when f.assignment_id is null then coalesce((select min(p) from vo where vo.file_id = f.id), case when f.stage = 'raw' and f.peran = 'ukur' and f.format <> 'ZIP' then 'UKR' else 'LLN' end) when f.tipe = 'SO' and f.k in ('01', '02') then 'STK' when f.objek = 'ASB' and f.k in ('02', '03.2') or f.m->>'jenis' = 'As Built Drawing' then 'ASB' when f.k = '01' then 'UKR' when f.k in ('03.1', '03.2') then 'GBR' else 'OLH' end,
    case when ds.file_id is not null then case ds.peran when 'surface' then 'Surface rencana' when 'pengesahan' then 'Pengesahan' when 'hasil' then case when exists (select 1 from titik_jaringan_berkas tj where tj.file_id = f.id) then 'Titik rencana' else 'Hasil pemeriksaan' end else 'Gambar rencana' end when kw.file_id is not null then kw.perihal when f.k = '00.3' then 'Titik rencana' when f.k = '00.2' then 'Gambar rencana' when f.tipe = 'SO' and f.k = '01' then 'Titik terpasang' when f.tipe = 'SO' and f.k = '02' then 'Hasil olah titik terpasang' when f.assignment_id is null then case when f.format = 'LANDXML' then 'Surface' end when f.k = '03.1' then 'Gambar lapangan' when f.k = '03.2' then coalesce(nullif(f.m->>'jenis', ''), 'Gambar hasil') end,
    coalesce(ds.unsur, f.us), coalesce(ds.location_id, ab.location_id, kw.location_id, f.location_id, (select vo.loc from vo where vo.file_id = f.id limit 1)), coalesce(ds.versi, ab.revisi, kw.versi, f.v), case when ds.file_id is not null then ds.status in ('berlaku', 'diajukan') when ab.file_id is not null then ab.status in ('berlaku', 'draf') when kw.file_id is not null then kw.aktif else true end
  from f left join ds on ds.file_id = f.id left join ab on ab.file_id = f.id left join kw on kw.file_id = f.id left join ly on ly.source_file_id = f.id $function$
;
CREATE OR REPLACE FUNCTION public.berkas_ukur_asli(f survey_files)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$ select f.peran = 'ukur' and f.metadata->>'product' is null $function$
;
CREATE OR REPLACE FUNCTION public.kawasan_simpan(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare l ref_location%rowtype; s jsonb := coalesce(p->'sumber', '{}'); t date := nullif(s->>'tgl_terbit', '')::date; h date := wib_today(); kr text[]; f uuid; n int := 0; b jsonb := '[]'; w text := p->>'pekerjaan'; g uuid := nullif(p->>'ganti', '')::uuid; lm berkas_kawasan%rowtype; nm text; k int; begin
  select * into l from ref_location where id = nullif(p->>'location_id', '')::uuid; if l.id is null or l.kind = 'umum' or not coalesce(kawasan_boleh(l.id), false) then raise exception 'Pilih blok di wilayah kerja Anda.'; end if; if coalesce(w, '') not in ('VOL', 'STL', 'UNT', 'ASB') then raise exception 'Pilih jenis pekerjaannya.'; end if;
  kr := array_remove(array[case when coalesce(jsonb_array_length(p->'berkas'), 0) = 0 then 'berkas' end, case when length(trim(coalesce(p->>'perihal', ''))) < 5 then 'isi dokumen' end, case when length(trim(coalesce(s->>'penerbit', ''))) < 2 then 'penerbit' end, case when t is null then 'tanggal terbit' end], null); if cardinality(kr) > 0 then raise exception 'Belum lengkap: %.', array_to_string(kr, ', '); end if;
  if t > h or nullif(s->>'diterima', '')::date > h then raise exception 'Tanggal terbit atau tanggal terima belum terjadi.'; end if; if jsonb_array_length(p->'berkas') > 20 then raise exception 'Paling banyak 20 berkas sekali simpan.'; end if;
  if g is not null then select * into lm from berkas_kawasan where file_id = g for update; if lm.file_id is null or lm.location_id <> l.id or lm.pekerjaan <> w then raise exception 'Dokumen yang diganti tidak ditemukan di folder ini.'; end if; if not lm.aktif then raise exception 'Dokumen yang diganti sudah tidak berlaku.'; end if; if jsonb_array_length(p->'berkas') <> 1 then raise exception 'Versi baru berisi satu berkas.'; end if; end if;
  perform pg_advisory_xact_lock(hashtext('kawasan' || l.id || w));
  for f in select distinct x::uuid from jsonb_array_elements_text(p->'berkas') x loop
    if not exists (select 1 from survey_files q where q.id = f and q.uploaded_by = auth.uid() and q.assignment_id is null and q.metadata ? 'kawasan' and q.project_id = l.project_id) then raise exception 'Berkas yang dikirim tidak dikenal. Unggah ulang.'; end if; if exists (select 1 from berkas_kawasan where file_id = f) then raise exception 'Berkas ini sudah tersimpan.'; end if;
    insert into berkas_kawasan (file_id, location_id, rak, pekerjaan, perihal, penerbit, pengirim, cara, tgl_terbit, diterima, no_dokumen, revisi, catatan, versi, menggantikan, dicatat_oleh) values (f, l.id, case w when 'VOL' then '13' else '14' end, w, left(trim(p->>'perihal'), 200), left(trim(s->>'penerbit'), 120), left(nullif(trim(s->>'pengirim'), ''), 120), nullif(s->>'cara', ''), t, coalesce(nullif(s->>'diterima', '')::date, h), left(nullif(trim(s->>'no_dokumen'), ''), 80), left(nullif(trim(s->>'revisi'), ''), 12), left(nullif(trim(s->>'catatan'), ''), 500), case when g is null then 1 else lm.versi + 1 end, g, auth.uid());
    -- nomor urut menurut tanggal terbitnya; versi baru memakai nomor dokumen yang diganti
    if g is not null then select substring(std_name from '-(\d{2})_v\d+') into nm from survey_files where id = g; end if; select count(*) into k from berkas_kawasan where location_id = l.id and pekerjaan = w and tgl_terbit = t and menggantikan is null;
    update survey_files set std_name = nama_acuan(l.id, case w when 'VOL' then '13' else '14' end, 'PRJ', w, '', to_char(case when g is null then t else lm.tgl_terbit end, 'YYMMDD') || '-' || coalesce(nm, lpad(k::text, 2, '0')), case when g is null then 1 else lm.versi + 1 end, file_name) where id = f returning std_name into nm; b := b || to_jsonb(nm); nm := null; n := n + 1; end loop;
  if g is not null then update berkas_kawasan set aktif = false where file_id = g; end if; return jsonb_build_object('jumlah', n, 'nama', b); end $function$
;
CREATE OR REPLACE FUNCTION public.oe_simpan(p jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare i uuid := nullif(p->>'id', '')::uuid; o volume_oe%rowtype; t surfaces%rowtype; r surfaces%rowtype; b geometry; v int; k text; x jsonb; begin
  if not (is_section_head() or has_role('data_processor')) then raise exception 'Owner Estimate disiapkan Data Processing atau Section Head.'; end if;
  select * into t from surfaces where id = (p->>'topo_id')::uuid; if not found or not can_see_project(t.project_id) then raise exception 'Permukaan topo asli tidak ditemukan di wilayah Anda.'; end if; select * into r from surfaces where id = (p->>'rencana_id')::uuid; if not found or r.project_id <> t.project_id then raise exception 'Permukaan rencana harus dari proyek yang sama.'; end if;
  if r.kind = 'EG' then raise exception 'Permukaan rencana berjenis tanah asli. Pilih permukaan rencana dari Engineering.'; end if; if t.kind = 'FG' then raise exception 'Topo asli tidak boleh permukaan rencana.'; end if;
  if t.crs_epsg is distinct from r.crs_epsg then raise exception 'Sistem koordinat topo asli dan rencana berbeda.'; end if; if t.datum_tinggi is distinct from r.datum_tinggi then raise exception 'Datum tinggi topo asli (%) dan rencana (%) berbeda.', coalesce(t.datum_tinggi, 'kosong'), coalesce(r.datum_tinggi, 'kosong'); end if;
  b := coalesce(volume_poligon(p->'batas', 'Batas pekerjaan'), (select boundary from projects where id = t.project_id)); if b is null then raise exception 'Batas pekerjaan belum ada.'; end if;
  if i is not null then select * into o from volume_oe where id = i and can_see_project(project_id) for update; if not found then raise exception 'Owner Estimate tidak ditemukan.'; end if; if o.status not in ('draf', 'dikembalikan') then raise exception 'Hanya draf yang bisa diubah.'; end if;
    update volume_oe set status = 'draf', nama = coalesce(p->>'nama', nama), topo_id = t.id, rencana_id = r.id, design_version_id = nullif(p->>'design_version_id', '')::uuid, batas = b, epsg = t.crs_epsg, datum_tinggi = t.datum_tinggi, aturan = (select jsonb_object_agg(kunci, nilai) from ref_volume_aturan) where id = i; delete from volume_basah where oe_id = i; delete from volume_oe_item where oe_id = i;
  else k := upper(coalesce(nullif(trim(p->>'kode'), ''), 'OE-' || to_char(wib_today(), 'YYMMDD') || '-' || upper(substr(gen_random_uuid()::text, 1, 4)))); if exists (select 1 from volume_oe where kode = k and project_id <> t.project_id) then raise exception 'Kode % sudah dipakai proyek lain.', k; end if; if exists (select 1 from volume_oe where kode = k and status in ('draf', 'diajukan')) then raise exception 'Masih ada versi % yang belum diputuskan.', k; end if; select coalesce(max(versi), 0) + 1 into v from volume_oe where kode = k;
    insert into volume_oe (kode, versi, project_id, location_id, nama, topo_id, rencana_id, design_version_id, batas, epsg, datum_tinggi, aturan, dibuat_oleh) values (k, v, t.project_id, nullif(p->>'location_id', '')::uuid, p->>'nama', t.id, r.id, nullif(p->>'design_version_id', '')::uuid, b, t.crs_epsg, t.datum_tinggi, (select jsonb_object_agg(kunci, nilai) from ref_volume_aturan), auth.uid()) returning id into i; end if;
  for x in select * from jsonb_array_elements(coalesce(p->'basah', '[]')) loop insert into volume_basah (oe_id, nama, sumber, dipastikan, geom) values (i, coalesce(x->>'nama', 'Area basah'), coalesce(x->>'sumber', 'ukur'), coalesce(x->>'sumber', 'ukur') = 'ukur' or coalesce((x->>'dipastikan')::boolean, false), volume_poligon(x->'geom', 'Area basah')); end loop;
  perform volume_antre(i, null); return i; end $function$
;
CREATE OR REPLACE FUNCTION public.sumber_simpan(p_versi uuid, p jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare t date := nullif(p->>'tgl_terbit', '')::date; kr text[]; h date := (now() at time zone 'Asia/Jakarta')::date; begin
  kr := array_remove(array[case when nullif(trim(p->>'penerbit'), '') is null then 'penerbit gambar' end, case when t is null then 'tanggal terbit' end, case when coalesce(p->>'status_terbit', '') not in ('konsep', 'tender', 'konstruksi', 'as_built', 'lainnya') then 'status terbit' end], null); if cardinality(kr) > 0 then raise exception 'Sumber gambar belum lengkap: %.', array_to_string(kr, ', '); end if;
  if t > h then raise exception 'Tanggal terbit gambar belum terjadi.'; end if; if nullif(p->>'acuan_siteplan', '')::date > h or nullif(p->>'acuan_topografi', '')::date > h then raise exception 'Tanggal siteplan atau topografi yang dipakai belum terjadi.'; end if; if nullif(p->>'diterima', '')::date > h then raise exception 'Tanggal terima belum terjadi.'; end if;
  if coalesce(nullif(p->>'cara', ''), 'email') not in ('email', 'whatsapp', 'drive', 'cetak', 'lainnya') then raise exception 'Cara terima tidak dikenal.'; end if;
  insert into acuan_sumber as a (version_id, penerbit, tgl_terbit, status_terbit, revisi, paket, acuan_siteplan, acuan_topografi, catatan, pengirim, cara, diterima, dicatat_oleh) values (p_versi, left(trim(p->>'penerbit'), 120), t, p->>'status_terbit', left(nullif(trim(p->>'revisi'), ''), 12), left(nullif(trim(p->>'paket'), ''), 200), nullif(p->>'acuan_siteplan', '')::date, nullif(p->>'acuan_topografi', '')::date, left(nullif(trim(p->>'catatan'), ''), 500),
      left(nullif(trim(p->>'pengirim'), ''), 120), nullif(p->>'cara', ''), nullif(p->>'diterima', '')::date, auth.uid())
    on conflict (version_id) do update set penerbit = excluded.penerbit, tgl_terbit = excluded.tgl_terbit, status_terbit = excluded.status_terbit, revisi = excluded.revisi, paket = excluded.paket, acuan_siteplan = excluded.acuan_siteplan, acuan_topografi = excluded.acuan_topografi, catatan = excluded.catatan,
      pengirim = coalesce(excluded.pengirim, a.pengirim), cara = coalesce(excluded.cara, a.cara), diterima = coalesce(excluded.diterima, a.diterima), dicatat_oleh = excluded.dicatat_oleh, dicatat_pada = now();
  perform acuan_namai(p_versi); end $function$
;
CREATE OR REPLACE FUNCTION public.volume_data(p uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare h jsonb; begin
  if coalesce(my_role()::text, '') not in ('data_processor', 'team_leader', 'head_geodetic', 'executive', 'admin') or not exists (select 1 from volume_oe where id = p and can_see_project(project_id)) then raise exception 'Owner Estimate tidak ditemukan.'; end if;
  select jsonb_build_object('oe', to_jsonb(e) - '{batas,ringkas}'::text[] || jsonb_build_object('batas', st_asgeojson(e.batas)::jsonb, 'proyek', (select code || ' ' || name from projects where id = e.project_id), 'ringkas', e.ringkas, 'datum_sintetis', volume_datum_sintetis(p)),
    'basah', (select coalesce(jsonb_agg(jsonb_build_object('nama', b.nama, 'sumber', b.sumber, 'dipastikan', b.dipastikan, 'luas_m2', st_area(st_transform(b.geom, e.epsg)), 'geom', st_asgeojson(b.geom)::jsonb, 'geom_m', st_asgeojson(st_transform(b.geom, e.epsg), 2)::jsonb)), '[]') from volume_basah b where b.oe_id = p), 'item', (select coalesce(jsonb_agg(jsonb_build_object('item', r.kode, 'nama', r.nama, 'satuan', r.satuan, 'oe', i.volume) order by r.urut), '[]') from volume_oe_item i join ref_item_volume r on r.kode = i.item where i.oe_id = p),
    'opname', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'urut', o.urut, 'tgl_ukur', o.tgl_ukur, 'status', o.status, 'cakupan_pct', o.cakupan_pct, 'no_berita_acara', o.no_berita_acara, 'ringkas', o.ringkas, 'item', (select jsonb_agg(jsonb_build_object('item', i.item, 'sah', i.sah, 'lewat', i.lewat, 'luas_m2', i.luas_m2, 'klaim', i.klaim, 'disepakati', i.disepakati, 'alasan', i.alasan, 'batas', volume_batas_beda(o.id, i.item), 'periode', coalesce(i.disepakati, i.sah) - coalesce((select coalesce(z.disepakati, z.sah) from volume_opname_item z join volume_opname q on q.id = z.opname_id where q.oe_id = p and q.urut = o.urut - 1 and z.item = i.item), 0), 'sisa', v.volume - coalesce(i.disepakati, i.sah)) order by r.urut) from volume_opname_item i join ref_item_volume r on r.kode = i.item join volume_oe_item v on v.oe_id = p and v.item = i.item where i.opname_id = o.id)) order by o.urut), '[]') from volume_opname o where o.oe_id = p)) into h from volume_oe e where e.id = p; return h; end $function$
;
drop policy if exists chat_insert on chat_messages; create policy chat_insert on chat_messages for insert to authenticated with check (((user_id = auth.uid()) AND chat_boleh(pic_id)));
drop policy if exists ho_insert on data_handovers; create policy ho_insert on data_handovers for insert to public with check (((from_user = auth.uid()) AND can_see_assignment(assignment_id) AND (has_role(VARIADIC ARRAY['surveyor'::app_role, 'team_leader'::app_role, 'admin'::app_role]) OR (has_role(VARIADIC ARRAY['asisten_surveyor'::app_role]) AND (assignment_id IN ( SELECT a.id
   FROM assignments a
  WHERE (a.assigned_to = auth.uid())))))));
drop policy if exists dpd_insert on dp_daily_reports; create policy dpd_insert on dp_daily_reports for insert to authenticated with check (((user_id = auth.uid()) AND has_role(VARIADIC ARRAY['data_processor'::app_role])));
drop policy if exists checkins_insert on field_checkins; create policy checkins_insert on field_checkins for insert to authenticated with check (((user_id = auth.uid()) AND (my_role() IS NOT NULL) AND ((assignment_id IS NULL) OR can_see_assignment(assignment_id))));
drop policy if exists photos_insert on field_photos; create policy photos_insert on field_photos for insert to authenticated with check ((EXISTS ( SELECT 1
   FROM field_reports r
  WHERE ((r.id = field_photos.report_id) AND (r.user_id = auth.uid())))));
drop policy if exists reports_insert on field_reports; create policy reports_insert on field_reports for insert to authenticated with check (((user_id = auth.uid()) AND can_see_assignment(assignment_id)));
drop policy if exists notifications_write on notifications; create policy notifications_write on notifications for update to authenticated using ((user_id = auth.uid())) with check ((user_id = auth.uid()));
drop policy if exists pr_insert on processing_reports; create policy pr_insert on processing_reports for insert to authenticated with check (((submitted_by = auth.uid()) AND has_role(VARIADIC ARRAY['data_processor'::app_role, 'team_leader'::app_role, 'admin'::app_role]) AND can_see_project(project_id)));
drop policy if exists profiles_self_update on profiles; create policy profiles_self_update on profiles for update to authenticated using (((id = auth.uid()) OR has_role(VARIADIC ARRAY['admin'::app_role, 'team_leader'::app_role]))) with check (((id = auth.uid()) OR has_role(VARIADIC ARRAY['admin'::app_role, 'team_leader'::app_role])));
drop policy if exists files_insert on survey_files; create policy files_insert on survey_files for insert to public with check ((can_see_project(project_id) AND (my_role() <> 'executive'::app_role) AND ((stage = 'raw'::data_stage) OR can_process()) AND ((NOT is_field_role()) OR (handover_id IN ( SELECT h.id
   FROM data_handovers h
  WHERE (h.from_user = auth.uid()))))));
drop policy if exists files_insert_studio on survey_files; create policy files_insert_studio on survey_files for insert to authenticated with check (((stage = 'processed'::data_stage) AND (bucket = 'processed'::text) AND (peran = 'ukur'::text) AND (uploaded_by = auth.uid()) AND studio_saya((assignment_id)::text)));
do $$ begin
  if not exists (select 1 from area_hitung) and not exists (select 1 from volume_oe where area_id is not null) then alter table volume_oe drop column area_id; drop table area_hitung; end if;
  if not exists (select 1 from acuan_sumber where status_terbit not in ('konsep', 'tender', 'konstruksi', 'as_built', 'lainnya')) then alter table acuan_sumber drop constraint if exists acuan_sumber_status_terbit_check; alter table acuan_sumber add constraint acuan_sumber_status_terbit_check CHECK ((status_terbit = ANY (ARRAY['konsep'::text, 'tender'::text, 'konstruksi'::text, 'as_built'::text, 'lainnya'::text]))); end if;
  if not exists (select 1 from berkas_kawasan where cara not in ('email', 'whatsapp', 'drive', 'cetak', 'lainnya')) then alter table berkas_kawasan drop constraint if exists berkas_kawasan_cara_check; alter table berkas_kawasan add constraint berkas_kawasan_cara_check CHECK ((cara = ANY (ARRAY['email'::text, 'whatsapp'::text, 'drive'::text, 'cetak'::text, 'lainnya'::text]))); end if;
  if not exists (select 1 from ref_pilihan where not bawaan or diubah_oleh is not null) then drop table ref_pilihan; end if; end $$;
delete from skema_migrasi where nomor = 108;
notify pgrst, 'reload schema';
commit;
