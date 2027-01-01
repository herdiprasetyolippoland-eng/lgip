-- Pembatal skrip 95: menghapus modul Owner Estimate dan opname beserta isinya. Tabel dan fungsi lama tidak tersentuh.
-- Bila skrip 96 sudah terpasang, jalankan batal_96.sql lebih dulu.
begin;
delete from processing_jobs where kind = 'volume_tanah';
drop function if exists oe_simpan(jsonb), oe_ajukan(uuid), oe_putuskan(uuid, boolean, text, text, text), opname_simpan(jsonb), opname_klaim(uuid, text, numeric, numeric, text), opname_sepakati(uuid, text), volume_data(uuid), volume_datum_sintetis(uuid), volume_batas_beda(uuid, text), volume_antre(uuid, uuid);
drop table if exists volume_opname_item, volume_opname, volume_oe_item, volume_basah, volume_oe, ref_item_volume, ref_volume_aturan;
drop function if exists volume_kunci(), volume_poligon(jsonb, text);
delete from ref_param_olah where jenis = 'volume_tanah'; delete from ref_jenis_olah where jenis = 'volume_tanah';
alter table processing_jobs drop constraint if exists processing_jobs_kind_check; alter table processing_jobs add constraint processing_jobs_kind_check check (kind = any (array['ingest', 'transform', 'terrain', 'surface_compare', 'civil3d_export', 'civil3d_import', 'layer_import', 'qfield_package', 'qfield_import', 'uav', 'saring_lahan', 'baca_gambar']));
delete from skema_migrasi where nomor = 95;
notify pgrst, 'reload schema';
commit;
