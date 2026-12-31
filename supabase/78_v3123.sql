-- LGIP v3.12.3 — jam kerja yang tidak diisi memakai jam baku (8 jam, aturan v3.3.1). Sebelumnya least(null, 24) menghasilkan 24 jam, lalu ditolak aturan paling banyak 8 jam,
-- sehingga Data Prosesor tidak bisa menutup pekerjaan tanpa mengisi jam. Tidak mengubah data. Aman dijalankan ulang.
begin;
do $$ declare d text := pg_get_functiondef('susun_laporan'::regproc); b text; begin
  if d ~ 'case when sum\(x\.jam\) is not null' then return; end if;
  b := regexp_replace(d, 'least\(\s*sum\(x\.jam\)\s*,\s*24\s*\)', 'case when sum(x.jam) is not null then least(sum(x.jam), 24) end'); if b = d then raise exception 'susun_laporan berbeda dari yang diharapkan; tidak ada yang diubah.'; end if; execute b; end $$;
select catat_migrasi(78, '78_v3123.sql', null, 'Jam kerja kosong tidak lagi dihitung 24 jam');
commit;
