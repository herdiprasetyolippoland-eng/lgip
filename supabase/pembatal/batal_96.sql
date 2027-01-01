-- Pembatal skrip 96: menghapus modul serah terima lahan dan as-built beserta isinya. Tabel dan fungsi lama tidak tersentuh.
begin;
delete from processing_jobs where kind = 'serah_lahan';
drop function if exists petak_simpan(jsonb), petak_nonaktif(uuid), serah_mulai(jsonb), serah_putus(jsonb), asbuilt_objek_simpan(jsonb), asbuilt_tutup(uuid, text), asbuilt_ukur(jsonb), asbuilt_putus(uuid, boolean, text, text), serah_data(uuid), serah_unit(uuid), petak_periksa(uuid[], boolean, text), akun_final(uuid, text, text, text), volume_boundary(uuid), asbuilt_banding(text, jsonb, jsonb), asbuilt_titik(jsonb, text, int), serah_u(text, uuid), serah_datum_sintetis(uuid), serah_blok(uuid), serah_kantor();
drop trigger if exists trg_akhir on volume_opname;
drop table if exists volume_akhir, volume_petak, volume_oe_petak, asbuilt_revisi, asbuilt_objek, serah_petak, serah_ukur, petak_lahan, ref_serah_aturan;
drop function if exists serah_kunci(), petak_pic(uuid);
delete from ref_param_olah where jenis = 'serah_lahan'; delete from ref_jenis_olah where jenis = 'serah_lahan';
alter table processing_jobs drop constraint if exists processing_jobs_kind_check; alter table processing_jobs add constraint processing_jobs_kind_check check (kind = any (array['ingest', 'transform', 'terrain', 'surface_compare', 'civil3d_export', 'civil3d_import', 'layer_import', 'qfield_package', 'qfield_import', 'uav', 'saring_lahan', 'baca_gambar', 'volume_tanah']));
delete from skema_migrasi where nomor = 96;
notify pgrst, 'reload schema';
commit;
