-- Pembatal skrip 109: lembar parameter landbank dilepas, fungsi kembali seperti skrip 108. Isi fungsi di bawah ini salinan keadaan skrip 108.
-- Batas blok dan seluruh riwayatnya tidak disentuh. Lembar parameter dihitung dari batas itu, jadi tabelnya boleh dibuang dan bisa dihitung ulang.
-- Portal v3.40.0 memerlukan skrip 109. Kembalikan dulu Portal ke v3.39.0 (atau v3.38.1 beserta batal_108.sql), baru jalankan berkas ini.
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 109) then raise exception 'Batalkan dulu skrip yang lebih baru dari 109.'; end if; end $$;
drop trigger if exists trg_landbank on blok_batas;
drop function if exists angka_id(numeric,integer), landbank_aturan_atur(jsonb), landbank_daftar(), landbank_hitung(uuid,uuid), landbank_keadaan(landbank_lembar), landbank_otomatis(), landbank_rinci(uuid,integer), landbank_ulang(uuid,uuid);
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
  union all select b.loc, case e.bidang when 'masterplan' then 'masterplan' else 'engineering' end, 'desain:' || d.id, d.nama, e.nama || ', ' || case v.tahap when 'siap_bangun' then 'siap bangun' else v.tahap end || coalesce(', ' || v.no_dokumen, ''), 'Diterima dari ' || d.divisi, coalesce(v.pengesah, d.divisi), v.versi, case v.status when 'berlaku' then 'berlaku' when 'diajukan' then 'tunggu' else 'lama' end, coalesce(v.berlaku_pada, v.diajukan_pada, v.dibuat_pada), case when v.status = 'ditarik' then 'Ditarik: ' || coalesce(v.alasan, '') else v.catatan end,
    (select array_agg(f.file_id) from design_file f where f.version_id = v.id and f.file_id is not null), 'design_version', v.id
    from b join engineering_design d on d.location_id = b.loc join ref_design_element e on e.kode = d.unsur join design_version v on v.design_id = d.id and v.status in ('berlaku', 'diajukan', 'diganti', 'ditarik')
  union all select b.loc, 'masterplan', 'layer:' || y.id, y.name, case y.category when 'tata_guna' then 'Tata guna lahan' when 'rencana' then 'Gambar rencana' else 'Masterplan' end || ', ' || coalesce(y.feature_count, 0) || ' objek', 'Layer acuan', (select full_name from profiles where id = y.created_by), null, 'layer', y.created_at, null, case when y.source_file_id is not null then array[y.source_file_id] end, 'spatial_layers', y.id
    from b join spatial_layers y on y.project_id = b.pj and y.category in ('masterplan', 'tata_guna', 'rencana')
  union all select b.loc, 'konstruksi', 'oe:' || o.kode, 'Owner Estimate ' || o.kode, o.nama, 'Topo asli dan rencana grading', coalesce(o.penyetuju_qs, (select full_name from profiles where id = o.dibuat_oleh)), o.versi, case o.status when 'disetujui' then 'berlaku' when 'diajukan' then 'tunggu' else 'lama' end, coalesce(o.diputus_pada, o.diajukan_pada, o.dibuat_pada), o.no_dokumen, null, 'volume_oe', o.id
    from b join volume_oe o on (o.location_id = b.loc or o.location_id is null and o.project_id = b.pj) and o.status in ('disetujui', 'diajukan', 'diganti')
  union all select b.loc, 'konstruksi', 'opname:' || o.id, 'Opname ' || coalesce(o.nama, o.kode), 'Diukur ' || to_char(n.tgl_ukur, 'DD-MM-YYYY'), 'Owner Estimate ' || o.kode || ' versi ' || o.versi, (select full_name from profiles where id = coalesce(n.disepakati_oleh, n.dibuat_oleh)), n.urut, case when n.status = 'draf' then 'tunggu' when n.urut = (select max(urut) from volume_opname where oe_id = o.id and status = 'disepakati') then 'berlaku' else 'lama' end, coalesce(n.disepakati_pada, n.dibuat_pada), n.no_berita_acara, null, 'volume_opname', n.id
    from b join volume_oe o on (o.location_id = b.loc or o.location_id is null and o.project_id = b.pj) join volume_opname n on n.oe_id = o.id
  union all select b.loc, 'konstruksi', 'akhir:' || o.id, 'Akun final ' || coalesce(o.nama, o.kode), null, 'Owner Estimate ' || o.kode || ' versi ' || o.versi, h.penyetuju_qs, 1, 'berlaku', h.pada, h.no_dokumen, null, 'volume_akhir', o.id
    from b join volume_oe o on (o.location_id = b.loc or o.location_id is null and o.project_id = b.pj) join volume_akhir h on h.oe_id = o.id
  union all select b.loc, 'konstruksi', 'lahan', 'Serah terima lahan', q.n || ' dari ' || q.t || ' boundary diterima', 'Hasil ukur lahan', 'Section Head', null, 'berlaku', q.at, null, null, 'serah_petak', null
    from b cross join lateral (select count(*) filter (where z.id is not null) n, count(distinct p.id) t, max(z.diputus_pada) at from petak_lahan p left join serah_petak z on z.petak_id = p.id and z.status = 'diterima' where p.location_id = b.loc and p.status = 'aktif') q where q.n > 0
  union all select b.loc, 'konstruksi', 'unit:' || q.tahap, 'Unit rumah, ' || lower(t.nama), q.n || ' unit disahkan dari ' || q.tot, 'Papan unit', 'Section Head', null, 'berlaku', q.at, null, null, 'kesesuaian_unit', null
    from b cross join lateral (select k.tahap, count(distinct k.unit_id) n, max(k.disahkan_pada) at, (select count(*) from unit_bangunan w where w.location_id = b.loc and w.status = 'aktif') tot from kesesuaian_unit k join unit_bangunan u on u.id = k.unit_id where u.location_id = b.loc and u.status = 'aktif' and k.terbaru and k.disahkan_pada is not null and k.hasil = 'sesuai' group by k.tahap) q join ref_tahap_unit t on t.kode = q.tahap
  union all select b.loc, 'konstruksi', 'asbuilt:' || j.id, 'As-built ' || j.nama, initcap(j.jenis) || coalesce(', selisih posisi ' || round(r.dh_maks_mm) || ' mm', ''), 'Terhadap gambar ' || coalesce(j.gambar, '-'), (select full_name from profiles where id = coalesce(r.diputus_oleh, r.dibuat_oleh)), r.revisi, case r.status when 'berlaku' then 'berlaku' when 'draf' then 'tunggu' else 'lama' end, coalesce(r.diputus_pada, r.dibuat_pada), r.no_gambar, case when r.file_id is not null then array[r.file_id] end, 'asbuilt_revisi', r.id
    from b join asbuilt_objek j on j.location_id = b.loc and j.status <> 'nonaktif' join asbuilt_revisi r on r.objek_id = j.id and r.status <> 'dikembalikan' $function$
;

drop table if exists landbank_lembar; drop table if exists ref_landbank_aturan;
do $$ begin
  if not exists (select 1 from processing_jobs where kind = 'parameter_lahan') then alter table processing_jobs drop constraint if exists processing_jobs_kind_check; alter table processing_jobs add constraint processing_jobs_kind_check CHECK ((kind = ANY (ARRAY['ingest'::text, 'transform'::text, 'terrain'::text, 'surface_compare'::text, 'civil3d_export'::text, 'civil3d_import'::text, 'layer_import'::text, 'qfield_package'::text, 'qfield_import'::text, 'uav'::text, 'saring_lahan'::text, 'baca_gambar'::text, 'volume_tanah'::text, 'serah_lahan'::text, 'baca_siteplan'::text, 'baca_titik'::text])));
    delete from ref_param_olah where jenis = 'parameter_lahan'; delete from ref_jenis_olah where jenis = 'parameter_lahan';
  else update ref_jenis_olah set aktif = false where jenis = 'parameter_lahan'; end if; end $$;
delete from skema_migrasi where nomor = 109;
notify pgrst, 'reload schema';
commit;
