-- Pembatal skrip 123: modul konstruksi dan estate dihapus beserta isinya. Berhenti bila sudah ada catatan kemajuan atau aset; untuk tetap membatalkan jalankan dulu: set lgip.batal_bangun = 'ya';
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 123) then raise exception 'Batalkan dulu skrip yang lebih baru dari 123.'; end if;
  if coalesce(current_setting('lgip.batal_bangun', true), '') <> 'ya' and (exists (select 1 from ruas_maju) or exists (select 1 from aset)) then raise exception 'Sudah ada catatan kemajuan atau aset. Lihat petunjuk di awal skrip ini.'; end if; end $$;
drop view v_rantai_data;
create view v_rantai_data with (security_invoker = true) as  SELECT 'wo'::text AS dari,
    assignments.work_order_id AS dari_id,
    'job'::text AS ke,
    assignments.id AS ke_id
   FROM assignments
  WHERE (assignments.work_order_id IS NOT NULL)
UNION ALL
 SELECT 'job'::text AS dari,
    survey_files.assignment_id AS dari_id,
    'berkas'::text AS ke,
    survey_files.id AS ke_id
   FROM survey_files
  WHERE ((survey_files.assignment_id IS NOT NULL) AND ((survey_files.stage)::text = 'raw'::text))
UNION ALL
 SELECT 'berkas'::text AS dari,
    survey_files.parent_file_id AS dari_id,
    'berkas'::text AS ke,
    survey_files.id AS ke_id
   FROM survey_files
  WHERE (survey_files.parent_file_id IS NOT NULL)
UNION ALL
 SELECT 'berkas'::text AS dari,
    f.f AS dari_id,
    'permukaan'::text AS ke,
    s.id AS ke_id
   FROM (surfaces s
     CROSS JOIN LATERAL unnest(s.source_file_ids) f(f))
UNION ALL
 SELECT 'job'::text AS dari,
    surfaces.assignment_id AS dari_id,
    'permukaan'::text AS ke,
    surfaces.id AS ke_id
   FROM surfaces
  WHERE ((surfaces.assignment_id IS NOT NULL) AND (cardinality(surfaces.source_file_ids) = 0))
UNION ALL
 SELECT 'desain'::text AS dari,
    design_version.id AS dari_id,
    'permukaan'::text AS ke,
    design_version.surface_id AS ke_id
   FROM design_version
  WHERE (design_version.surface_id IS NOT NULL)
UNION ALL
 SELECT 'berkas'::text AS dari,
    design_file.file_id AS dari_id,
    'desain'::text AS ke,
    design_file.version_id AS ke_id
   FROM design_file
  WHERE (design_file.file_id IS NOT NULL)
UNION ALL
 SELECT 'permukaan'::text AS dari,
    volume_oe.topo_id AS dari_id,
    'oe'::text AS ke,
    volume_oe.id AS ke_id
   FROM volume_oe
UNION ALL
 SELECT 'permukaan'::text AS dari,
    volume_oe.rencana_id AS dari_id,
    'oe'::text AS ke,
    volume_oe.id AS ke_id
   FROM volume_oe
UNION ALL
 SELECT 'desain'::text AS dari,
    volume_oe.design_version_id AS dari_id,
    'oe'::text AS ke,
    volume_oe.id AS ke_id
   FROM volume_oe
  WHERE (volume_oe.design_version_id IS NOT NULL)
UNION ALL
 SELECT 'oe'::text AS dari,
    volume_opname.oe_id AS dari_id,
    'opname'::text AS ke,
    volume_opname.id AS ke_id
   FROM volume_opname
UNION ALL
 SELECT 'permukaan'::text AS dari,
    volume_opname.surface_id AS dari_id,
    'opname'::text AS ke,
    volume_opname.id AS ke_id
   FROM volume_opname
UNION ALL
 SELECT 'opname'::text AS dari,
    volume_akhir.opname_id AS dari_id,
    'akhir'::text AS ke,
    volume_akhir.oe_id AS ke_id
   FROM volume_akhir
UNION ALL
 SELECT 'permukaan'::text AS dari,
    serah_ukur.rencana_id AS dari_id,
    'serah'::text AS ke,
    serah_ukur.id AS ke_id
   FROM serah_ukur
UNION ALL
 SELECT 'permukaan'::text AS dari,
    serah_ukur.surface_id AS dari_id,
    'serah'::text AS ke,
    serah_ukur.id AS ke_id
   FROM serah_ukur
UNION ALL
 SELECT
        CASE ba_terbit.sumber
            WHEN 'opname'::text THEN 'opname'::text
            ELSE 'serah'::text
        END AS dari,
    ba_terbit.sumber_id AS dari_id,
    'ba'::text AS ke,
    (md5(ba_terbit.kode))::uuid AS ke_id
   FROM ba_terbit
  WHERE ((ba_terbit.sumber = ANY (ARRAY['opname'::text, 'serah'::text])) AND (ba_terbit.sumber_id IS NOT NULL))
UNION ALL
 SELECT 'job'::text AS dari,
    ba_terbit.assignment_id AS dari_id,
    'ba'::text AS ke,
    (md5(ba_terbit.kode))::uuid AS ke_id
   FROM ba_terbit
  WHERE (ba_terbit.assignment_id IS NOT NULL)
UNION ALL
 SELECT 'desain'::text AS dari,
    petak_lahan.sumber_versi AS dari_id,
    'petak'::text AS ke,
    petak_lahan.id AS ke_id
   FROM petak_lahan
  WHERE (petak_lahan.sumber_versi IS NOT NULL)
UNION ALL
 SELECT 'petak'::text AS dari,
    unit_bangunan.petak_id AS dari_id,
    'unit'::text AS ke,
    unit_bangunan.id AS ke_id
   FROM unit_bangunan
  WHERE (unit_bangunan.petak_id IS NOT NULL)
UNION ALL
 SELECT DISTINCT 'desain'::text AS dari,
    titik_desain.version_id AS dari_id,
    'unit'::text AS ke,
    titik_desain.unit_id AS ke_id
   FROM titik_desain
  WHERE (titik_desain.unit_id IS NOT NULL)
UNION ALL
 SELECT 'job'::text AS dari,
    kesesuaian_unit.assignment_id AS dari_id,
    'unit'::text AS ke,
    kesesuaian_unit.unit_id AS ke_id
   FROM kesesuaian_unit
  WHERE kesesuaian_unit.terbaru
UNION ALL
 SELECT 'desain'::text AS dari,
    asbuilt_objek.design_version_id AS dari_id,
    'asbuilt'::text AS ke,
    asbuilt_objek.id AS ke_id
   FROM asbuilt_objek
  WHERE (asbuilt_objek.design_version_id IS NOT NULL)
UNION ALL
 SELECT DISTINCT 'job'::text AS dari,
    asbuilt_revisi.assignment_id AS dari_id,
    'asbuilt'::text AS ke,
    asbuilt_revisi.objek_id AS ke_id
   FROM asbuilt_revisi
  WHERE ((asbuilt_revisi.assignment_id IS NOT NULL) AND (asbuilt_revisi.status <> 'dikembalikan'::text))
UNION ALL
 SELECT 'job'::text AS dari,
    produk_versi.assignment_id AS dari_id,
    'produk'::text AS ke,
    produk_versi.id AS ke_id
   FROM produk_versi
UNION ALL
 SELECT 'job'::text AS dari,
    banding_hasil.assignment_id AS dari_id,
    'banding'::text AS ke,
    banding_hasil.id AS ke_id
   FROM banding_hasil
  WHERE (banding_hasil.status = 'sah'::text)
UNION ALL
 SELECT 'batas'::text AS dari,
    landbank_lembar.batas_id AS dari_id,
    'lembar'::text AS ke,
    landbank_lembar.id AS ke_id
   FROM landbank_lembar
UNION ALL
 SELECT 'permukaan'::text AS dari,
    landbank_lembar.surface_id AS dari_id,
    'lembar'::text AS ke,
    landbank_lembar.id AS ke_id
   FROM landbank_lembar
  WHERE (landbank_lembar.surface_id IS NOT NULL);
revoke all on v_rantai_data from public, anon, authenticated; comment on view v_rantai_data is 'Semua kaitan asal dan pemakaian antar-data, dipakai fungsi telusur (v3.48.1)';
CREATE OR REPLACE FUNCTION public.indikator_nilai(b date, r smallint)
 RETURNS TABLE(kode text, nilai numeric, n integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare a timestamptz := b::timestamp at time zone 'Asia/Jakarta'; z timestamptz := (b + interval '1 month')::timestamp at time zone 'Asia/Jakarta'; akhir date := least((b + interval '1 month' - interval '1 day')::date, wib_today()); rg smallint[] := array(select id from regions where code <> 'UJI' and (r is null or id = r)); ids uuid[]; begin
  return query with j as (select x.id, x.due_date, coalesce((x.kerja #>> '{publik,at}')::timestamptz, case when x.status = 'approved' then x.updated_at end) tutup from assignments x join projects p on p.id = x.project_id where p.region_id = any (rg) and x.job_approval = 'approved' and x.status <> 'cancelled')
    select 'tepat', round(100.0 * count(*) filter (where (tutup at time zone 'Asia/Jakarta')::date <= due_date) / nullif(count(*), 0), 1), count(*)::int from j where tutup >= a and tutup < z;
  return query with l as (select distinct on (x.assignment_id) d.decision s, d.decided_at from approvals d join processing_reports x on x.id = d.entity_id join projects p on p.id = x.project_id where d.entity_type = 'processing_report' and p.region_id = any (rg) and x.assignment_id is not null order by x.assignment_id, d.decided_at)
    select 'setuju1', round(100.0 * count(*) filter (where s = 'approved') / nullif(count(*), 0), 1), count(*)::int from l where decided_at >= a and decided_at < z;
  return query with q as (select distinct on (x.file_id) x.result::text s, x.run_at from qaqc_runs x join survey_files f on f.id = x.file_id and f.stage::text = 'raw' join projects p on p.id = x.project_id where p.region_id = any (rg) order by x.file_id, x.run_at)
    select 'qaqc1', round(100.0 * count(*) filter (where s in ('pass', 'conditional')) / nullif(count(*), 0), 1), count(*)::int from q where run_at >= a and run_at < z;
  return query with w as (select coalesce((select min(m.at) from wo_permintaan m where m.work_order_id = o.id), o.created_at) masuk, (select min(x.created_at) from assignments x where x.work_order_id = o.id) jawab from work_orders o where o.region_id = any (rg))
    select 'jawab', round((percentile_cont(.5) within group (order by jam_tanpa_libur(masuk, jawab)))::numeric / 24, 1), count(*)::int from w where jawab >= a and jawab < z;
  return query select 'putus', round((percentile_cont(.5) within group (order by jam_tanpa_libur(l.submitted_at, l.decided_at)))::numeric, 1), count(*)::int from v_approval_latency l where l.region_id = any (rg) and l.decided_at >= a and l.decided_at < z;
  return query select 'kalibrasi', round(100.0 * count(*) filter (where e.berlaku_sd >= wib_today()) / nullif(count(*), 0), 1), count(*)::int from v_equipment_register e join regions g on g.code = e.tim where g.id = any (rg) and e.wajib_kalibrasi;
  ids := array(select l.id from ref_location l join ref_klas_blok k on k.kode = l.klas where l.region_id = any (rg) and l.kind <> 'umum' and l.status = 'baku' and l.active and exists (select 1 from ref_rak_wajib w where w.kelompok = k.kelompok));
  return query with i as materialized (select distinct loc, rak from katalog_isi(ids) where status = 'berlaku' and sumber not in ('ba_terbit', 'banding_hasil', 'titik_kontrol', 'data_lama', 'landbank_wilayah')), c as (select l.id, not exists (select 1 from ref_rak_wajib w join ref_klas_blok k on k.kode = l.klas and k.kelompok = w.kelompok where not exists (select 1 from i where i.loc = l.id and i.rak = w.rak)) ok from ref_location l where l.id = any (ids))
    select 'lengkap', round(100.0 * count(*) filter (where ok) / nullif(count(*), 0), 1), count(*)::int from c;
  return query with hk as (select g::date d from generate_series(b, akhir, interval '1 day') g where hari_libur(g::date) is null), o as (select f.id, (select count(*) from hk where not exists (select 1 from leaves v where v.profile_id = f.id and hk.d between v.start_date and v.end_date)) sedia from profiles f where f.active and f.role::text in ('surveyor', 'asisten_surveyor', 'data_processor') and f.region_id = any (rg)),
    t as (select x.assigned_to, coalesce(x.durasi_hari, y.default_days, 2)::numeric lama, x.work_date m, greatest(coalesce(x.due_date, x.work_date), x.work_date) s from assignments x left join ref_job_type y on y.key = x.job_type where x.assigned_to in (select id from o) and x.status <> 'cancelled' and x.job_approval = 'approved' and x.work_date <= akhir and greatest(coalesce(x.due_date, x.work_date), x.work_date) >= b),
    u as (select t.lama * (select count(*) from hk where hk.d between t.m and t.s) / greatest((select count(*) from generate_series(t.m, t.s, interval '1 day') g where hari_libur(g::date) is null), 1) hari from t)
    select 'beban', case when (select count(*) from hk) >= 5 then round(100.0 * coalesce((select sum(hari) from u), 0) / nullif(sum(sedia), 0), 1) end, count(*)::int from o; end $function$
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
    'blok', (with i as materialized (select loc, rak, count(distinct kunci) filter (where status = 'berlaku') n, count(*) filter (where status = 'tunggu') t, count(*) filter (where status = 'layer') y from katalog_isi(ids) where sumber not in ('ba_terbit', 'banding_hasil', 'titik_kontrol', 'data_lama', 'landbank_wilayah') group by 1, 2)
      select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'nama', l.name, 'kode', l.id_lokasi, 'regional', coalesce(a.name, 'Lainnya'), 'klas', k.nama, 'kelompok', k.kelompok, 'arsip', (select count(*) from data_lama x where x.location_id = l.id and x.ditarik_at is null), 'luas_m2', (select luas_m2 from blok_batas where location_id = l.id and status = 'berlaku' limit 1), 'rak', (select coalesce(jsonb_object_agg(i.rak, jsonb_build_array(i.n, i.t, i.y)), '{}') from i where i.loc = l.id)) order by coalesce(a.sort, 99), l.name), '[]')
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
  union all select b.loc, 'masterplan', 'layer:' || y.category || ':' || lower(trim(y.name)), y.name, case y.category when 'tata_guna' then 'Tata guna lahan' when 'rencana' then 'Gambar rencana' else 'Masterplan' end || ', ' || coalesce(y.feature_count, 0) || ' objek', 'Layer acuan', (select full_name from profiles where id = y.created_by), y.versi, case y.status when 'berlaku' then 'layer' else 'lama' end, y.created_at, null, case when y.source_file_id is not null then array[y.source_file_id] end, 'spatial_layers', y.id
    from b join spatial_layers y on y.project_id = b.pj and y.category in ('masterplan', 'tata_guna', 'rencana')
  union all select b.loc, 'konstruksi', 'oe:' || o.kode, 'Owner Estimate ' || o.kode, o.nama, 'Topo asli dan rencana grading', coalesce(o.penyetuju_qs, (select full_name from profiles where id = o.dibuat_oleh)), o.versi, case o.status when 'disetujui' then 'berlaku' when 'diajukan' then 'tunggu' else 'lama' end, coalesce(o.diputus_pada, o.diajukan_pada, o.dibuat_pada), o.no_dokumen, case when o.dokumen_id is not null then array[o.dokumen_id] end, 'volume_oe', o.id
    from b join volume_oe o on (o.location_id = b.loc or o.location_id is null and o.project_id = b.pj) and o.status in ('disetujui', 'diajukan', 'diganti')
  union all select b.loc, 'konstruksi', 'opname:' || o.id, 'Opname ' || coalesce(o.nama, o.kode), 'Diukur ' || to_char(n.tgl_ukur, 'DD-MM-YYYY'), 'Owner Estimate ' || o.kode || ' versi ' || o.versi, (select full_name from profiles where id = coalesce(n.disepakati_oleh, n.dibuat_oleh)), n.urut, case when n.status = 'draf' then 'tunggu' when n.urut = (select max(urut) from volume_opname where oe_id = o.id and status = 'disepakati') then 'berlaku' else 'lama' end, coalesce(n.disepakati_pada, n.dibuat_pada), n.no_berita_acara, (select ba_berkas(x) from ba_terbit x where x.kode = n.ba_kode), 'volume_opname', n.id
    from b join volume_oe o on (o.location_id = b.loc or o.location_id is null and o.project_id = b.pj) join volume_opname n on n.oe_id = o.id
  union all select b.loc, 'konstruksi', 'akhir:' || o.id, 'Akun final ' || coalesce(o.nama, o.kode), null, 'Owner Estimate ' || o.kode || ' versi ' || o.versi, h.penyetuju_qs, 1, 'berlaku', h.pada, h.no_dokumen, case when h.dokumen_id is not null then array[h.dokumen_id] end, 'volume_akhir', o.id
    from b join volume_oe o on (o.location_id = b.loc or o.location_id is null and o.project_id = b.pj) join volume_akhir h on h.oe_id = o.id
  union all select b.loc, 'konstruksi', 'lahan', 'Serah terima lahan', q.n || ' dari ' || q.t || ' boundary diterima', 'Hasil ukur lahan', 'Section Head', null, 'berlaku', q.at, null, (select array_agg(distinct f.id) from serah_petak z join petak_lahan t on t.id = z.petak_id join ba_terbit x on x.kode = z.ba_kode cross join lateral unnest(ba_berkas(x)) f(id) where t.location_id = b.loc and z.status = 'diterima'), 'serah_petak', null
    from b cross join lateral (select count(*) filter (where z.id is not null) n, count(distinct p.id) t, max(z.diputus_pada) at from petak_lahan p left join serah_petak z on z.petak_id = p.id and z.status = 'diterima' where p.location_id = b.loc and p.status = 'aktif') q where q.n > 0
  union all select b.loc, 'konstruksi', 'unit:' || q.tahap, 'Unit rumah, ' || lower(t.nama), q.n || ' unit disahkan dari ' || q.tot, 'Papan unit', 'Section Head', null, 'berlaku', q.at, null, null, 'kesesuaian_unit', null
    from b cross join lateral (select k.tahap, count(distinct k.unit_id) n, max(k.disahkan_pada) at, (select count(*) from unit_bangunan w where w.location_id = b.loc and w.status = 'aktif') tot from kesesuaian_unit k join unit_bangunan u on u.id = k.unit_id where u.location_id = b.loc and u.status = 'aktif' and k.terbaru and k.disahkan_pada is not null and k.hasil = 'sesuai' group by k.tahap) q join ref_tahap_unit t on t.kode = q.tahap
  union all select b.loc, 'konstruksi', 'asbuilt:' || j.id, 'As-built ' || j.nama, initcap(j.jenis) || coalesce(', selisih posisi ' || round(r.dh_maks_mm) || ' mm', ''), 'Terhadap gambar ' || coalesce(j.gambar, '-'), (select full_name from profiles where id = coalesce(r.diputus_oleh, r.dibuat_oleh)), r.revisi, case r.status when 'berlaku' then 'berlaku' when 'draf' then 'tunggu' else 'lama' end, coalesce(r.diputus_pada, r.dibuat_pada), concat_ws('. ', r.no_gambar, (select 'Gambar acuannya sudah ' || v.status || ', perlu diperiksa' from design_version v where v.id = j.design_version_id and v.status in ('diganti', 'ditarik'))), case when r.file_id is not null then array[r.file_id] end, 'asbuilt_revisi', r.id
    from b join asbuilt_objek j on j.location_id = b.loc and j.status <> 'nonaktif' join asbuilt_revisi r on r.objek_id = j.id and r.status <> 'dikembalikan'
  union all select b.loc, case when x.ref_kode like 'BA-LAC-%' then 'landbank' when x.ref_kode like 'BA-MPL-%' then 'masterplan' when x.ref_kode like 'BA-PROJ-%' or x.ref_kode = 'BA-ENG-01' then 'konstruksi' else 'survey' end, 'ba:' || x.kode, x.jenis, concat_ws(', ', x.nomor, x.penerbit), case x.macam when 'luar' then 'Dokumen pihak lain' when 'lapangan' then 'BA Generator di HP' else coalesce('Job ' || (select job_code from assignments where id = x.assignment_id), x.pekerjaan) end, (select full_name from profiles where id = coalesce(x.disahkan_oleh, x.oleh)), x.versi, case x.keadaan when 'berlaku' then 'berlaku' when 'digantikan' then 'lama' else 'tunggu' end, coalesce(x.disahkan_pada, x.at), x.catatan, ba_berkas(x), 'ba_terbit', null::uuid
    from b join ba_terbit x on x.location_id = b.loc and x.keadaan <> 'ditarik'
  union all select b.loc, case when x.jenis = 'batas_blok' then 'landbank' when x.jenis = 'petak_siteplan' then 'masterplan' when x.jenis = 'topo_perubahan' then 'survey' else 'konstruksi' end, 'banding:' || x.assignment_id || ':' || x.jenis, 'Hasil banding, ' || case x.jenis when 'titik_rencana' then 'titik rencana' when 'petak_elevasi' then 'elevasi petak' when 'batas_blok' then 'batas blok' when 'petak_siteplan' then 'petak siteplan' when 'unit' then 'unit rumah' when 'jaringan' then 'jaringan' when 'topo_perubahan' then 'perubahan topografi' when 'rencana_grading' then 'rencana grading' when 'serah' then 'serah terima' else x.jenis end, concat_ws(', ', x.terukur || ' dari ' || x.jumlah || ' terukur', case when x.di_luar > 0 then x.di_luar || ' di luar batas' end), 'Job ' || a.job_code || coalesce(', acuan ' || x.acuan_nama || coalesce(' versi ' || x.acuan_versi, ''), ''), (select full_name from profiles where id = x.disahkan_oleh), x.versi, case x.status when 'sah' then 'berlaku' else 'lama' end, coalesce(x.disahkan_pada, x.dibuat_pada), null, null, 'banding_hasil', a.id
    from b join assignments a on a.location_id = b.loc join banding_hasil x on x.assignment_id = a.id and (x.status = 'sah' or x.status = 'lama' and x.disahkan_pada is not null)
  union all select b.loc, 'survey', 'titik:' || x.id, 'Titik kontrol ' || x.nama, concat_ws(', ', x.jenis, 'orde ' || nullif(x.orde, ''), 'kondisi ' || nullif(x.kondisi, '')), concat_ws(', ', x.metode, x.pemasang), (select full_name from profiles where id = x.oleh), null, case when x.aktif then 'berlaku' else 'lama' end, coalesce(x.tgl_ukur::timestamptz, x.at), x.ket, null, 'titik_kontrol', x.id
    from b join titik_kontrol x on x.location_id = b.loc
  union all select b.loc, case x.klas when 'LAC' then 'landbank' when 'MPL' then 'masterplan' when 'ENG' then 'engineering' when 'PROJ' then 'konstruksi' else 'survey' end, 'lama:' || x.id, x.judul, concat_ws(', ', x.kode, 'diukur ' || to_char(x.tgl_ukur, 'DD-MM-YYYY')), coalesce(nullif(x.sumber, ''), 'Arsip sebelum LINTANG'), coalesce(x.pelaksana, (select full_name from profiles where id = x.oleh)), null, 'arsip', x.tgl_ukur::timestamptz, x.catatan, (select array_agg(f.id order by f.nama) from data_lama_berkas f where f.data_id = x.id), 'data_lama', x.id
    from b join data_lama x on x.location_id = b.loc and x.ditarik_at is null
  union all select b.loc, 'landbank', 'wilayah:' || coalesce(z.area_code, z.regional_kode) || ':' || z.jenis, landbank_nama(z.jenis) || case z.cakupan when 'kawasan' then ', satu kawasan' else ', satu regional' end, concat_ws(', ', z.jumlah || ' objek', 'kelas ' || z.kelas), z.penerbit, (select full_name from profiles where id = coalesce(z.diputus_oleh, z.dibuat_oleh)), z.versi, case z.status when 'berlaku' then 'berlaku' when 'draf' then 'tunggu' else 'lama' end, coalesce(z.diputus_pada, z.dibuat_pada), z.catatan, case when z.file_id is not null then array[z.file_id] end, 'landbank_wilayah', z.id
    from b join ref_location l on l.id = b.loc left join ref_area r on r.code = l.area_code join landbank_data z on z.status <> 'ditolak' and (z.cakupan = 'kawasan' and z.area_code = l.area_code or z.cakupan = 'regional' and z.regional_kode = r.regional_kode) $function$
;
CREATE OR REPLACE FUNCTION public.simpul_rinci(p_jenis text, p_id uuid)
 RETURNS TABLE(nama text, ket text, status text, loc uuid, pada timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ begin
  return query select * from (
    select w.code || ' ' || w.title, 'Work Order dari ' || coalesce(w.requesting_division, '-'), w.status::text, w.location_id, w.created_at from work_orders w where p_jenis = 'wo' and w.id = p_id
    union all select coalesce(a.job_code, a.title), a.title, a.status::text, a.location_id, a.created_at from assignments a where p_jenis = 'job' and a.id = p_id
    union all select coalesce(f.std_name, f.file_name), case when f.stage::text = 'raw' then 'Berkas mentah' else 'Berkas olahan' end || coalesce(', ' || nullif((select count(*) from survey_points t where t.file_id = f.id), 0) || ' titik', ''), f.stage::text, (select location_id from assignments where id = f.assignment_id), f.uploaded_at from survey_files f where p_jenis = 'berkas' and f.id = p_id
    union all select s.name, 'Permukaan ' || s.kind || coalesce(', ' || round((s.area_2d_m2 / 10000)::numeric, 2) || ' ha', ''), s.stage::text, (select location_id from assignments where id = s.assignment_id), s.created_at from surfaces s where p_jenis = 'permukaan' and s.id = p_id
    union all select d.nama || ' v' || v.versi, 'Desain dari ' || d.divisi || coalesce(', ' || v.no_dokumen, ''), v.status, d.location_id, v.dibuat_pada from design_version v join engineering_design d on d.id = v.design_id where p_jenis = 'desain' and v.id = p_id
    union all select 'Owner Estimate ' || o.kode || ' v' || o.versi, o.nama, o.status, o.location_id, o.dibuat_pada from volume_oe o where p_jenis = 'oe' and o.id = p_id
    union all select 'Opname ' || n.urut || ', ' || o.kode, 'Diukur ' || to_char(n.tgl_ukur, 'DD-MM-YYYY'), n.status, o.location_id, n.dibuat_pada from volume_opname n join volume_oe o on o.id = n.oe_id where p_jenis = 'opname' and n.id = p_id
    union all select 'Akun final ' || o.kode, 'QS ' || h.penyetuju_qs || ', ' || h.no_dokumen, 'berlaku', o.location_id, h.pada from volume_akhir h join volume_oe o on o.id = h.oe_id where p_jenis = 'akhir' and h.oe_id = p_id
    union all select 'Penilaian lahan ' || to_char(u.tgl_ukur, 'DD-MM-YYYY'), cardinality(u.petak) || ' boundary', null, u.location_id, u.dibuat_pada from serah_ukur u where p_jenis = 'serah' and u.id = p_id
    union all select coalesce(b.nomor, b.jenis), b.jenis, b.keadaan, b.location_id, b.at from ba_terbit b where p_jenis = 'ba' and md5(b.kode)::uuid = p_id
    union all select 'Petak ' || t.kode, initcap(t.jenis) || ', ' || round(t.luas_m2) || ' m2', t.status, t.location_id, t.dibuat_pada from petak_lahan t where p_jenis = 'petak' and t.id = p_id
    union all select 'Unit ' || b.kode, coalesce('Tipe ' || b.tipe, 'Unit rumah'), b.status, b.location_id, b.dibuat_pada from unit_bangunan b where p_jenis = 'unit' and b.id = p_id
    union all select 'As-built ' || o.nama, 'Gambar ' || coalesce(o.gambar, '-'), o.status, o.location_id, o.dibuat_pada from asbuilt_objek o where p_jenis = 'asbuilt' and o.id = p_id
    union all select r.nama || coalesce(' ' || nullif(v.rinci, ''), '') || ' v' || v.versi, 'Hasil yang disetujui', v.status, v.location_id, v.berlaku_pada from produk_versi v join ref_produk r on r.kode = v.jenis where p_jenis = 'produk' and v.id = p_id
    union all select 'Hasil banding ' || replace(h.jenis, '_', ' ') || ' v' || h.versi, h.terukur || ' dari ' || h.jumlah || ' terukur', h.status, (select location_id from assignments where id = h.assignment_id), h.dibuat_pada from banding_hasil h where p_jenis = 'banding' and h.id = p_id
    union all select 'Batas blok v' || x.versi, 'Kelas ' || x.kelas, x.status, x.location_id, x.dibuat_pada from blok_batas x where p_jenis = 'batas' and x.id = p_id
    union all select 'Lembar parameter v' || z.versi, 'Landbank', z.status, z.location_id, z.dihitung_pada from landbank_lembar z where p_jenis = 'lembar' and z.id = p_id) q; end $function$
;
drop function if exists aset_daftar(uuid), aset_halangan(aset), aset_susun(uuid), aset_ubah(jsonb), bangun_kantor(uuid), bangun_lihat(uuid), estate_putus(uuid,boolean,text,text), estate_simpan(jsonb), konstruksi_ringkas(uuid), ruas_catat(jsonb), ruas_daftar(uuid), ruas_kelompok(text), ruas_nonaktif(uuid), ruas_persen(uuid), ruas_putus(uuid[],boolean,text), ruas_simpan(jsonb), ruas_total(uuid), tahap_ruas_atur(jsonb);
drop table if exists serah_estate_aset, serah_estate, aset, ruas_maju, ruas, ref_tahap_ruas;
delete from skema_migrasi where nomor = 123;
notify pgrst, 'reload schema';
commit;
