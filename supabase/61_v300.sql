-- =====================================================================
-- LGIP v3.0.0 — Tahap 1 Worker Python: parameter sah, golongan galat, batas ulang, notifikasi
--   1. ref_jenis_olah  : nama dan batas waktu jalan tiap jenis pekerjaan olah
--      ref_param_olah  : daftar parameter sah per jenis (jenis nilai, satuan, batas, bawaan)
--      ref_galat       : kode galat, golongan, pesan dan saran untuk pengguna
--   2. olah_galat      : catatan galat, satu baris per kegagalan
--   3. processing_jobs : + golongan_galat, ulang_setelah, tinjau, tinjau_oleh, tinjau_pada,
--                        tinjau_catatan, param_masalah (semua boleh kosong; status tidak diubah)
--   4. param_periksa() : memeriksa parameter; enqueue_job memakainya (mode peringatan atau tolak)
--      olah_gagal()    : dipanggil worker; menggolongkan, mengantre ulang (jeda 2 lalu 4 menit,
--                        paling banyak 3 percobaan) atau memarkir untuk Section Head
--      olah_tinjau()   : Section Head mengulang atau menutup pekerjaan yang diparkir
--      olah_rekap()    : rekap untuk halaman Kesehatan sistem
--      olah_lewat_waktu(): menghentikan pekerjaan yang berjalan melewati batas waktunya
--   5. Pemicu olah_kabar: satu notifikasi saat pekerjaan selesai atau gagal
-- Nama dan masukan enqueue_job, claim_job, retry_job tidak berubah. Aman dijalankan ulang.
-- =====================================================================

create table if not exists ref_jenis_olah (jenis text primary key, nama text not null, batas_menit int not null default 60 check (batas_menit between 1 and 600), urut int not null default 99, aktif boolean not null default true);
insert into ref_jenis_olah (jenis, nama, urut) values ('ingest', 'Baca titik dan QA/QC', 1), ('layer_import', 'Impor layer', 2), ('transform', 'Transformasi koordinat', 3), ('terrain', 'Terrain', 4), ('surface_compare', 'Banding permukaan', 5),
  ('civil3d_export', 'Ekspor Civil 3D', 6), ('civil3d_import', 'Impor Civil 3D', 7), ('qfield_package', 'Paket QField', 8), ('qfield_import', 'Impor QField', 9) on conflict (jenis) do nothing;

create table if not exists ref_param_olah (jenis text not null, nama text not null,
  jenis_nilai text not null check (jenis_nilai in ('teks', 'bilangan', 'bulat', 'ya_tidak', 'pilihan', 'pilihan_objek', 'daftar', 'objek', 'pengenal', 'tanggal')),
  satuan text, wajib boolean not null default false, bawaan jsonb, minimum numeric, maksimum numeric, pilihan jsonb, uraian text, urut int not null default 99, aktif boolean not null default true,
  primary key (jenis, nama), check (minimum is null or maksimum is null or minimum <= maksimum));
insert into ref_param_olah (jenis, nama, jenis_nilai, satuan, wajib, bawaan, minimum, maksimum, pilihan, uraian, urut) values
  ('ingest', 'source_epsg', 'bulat', 'kode EPSG', false, null::jsonb, null, null, null::jsonb, 'Sistem koordinat berkas masukan bila berbeda dari proyek', 1),
  ('ingest', 'has_header', 'ya_tidak', null, false, 'true'::jsonb, null, null, null::jsonb, 'Baris pertama berkas adalah judul kolom', 2),
  ('ingest', 'ground_only', 'ya_tidak', null, false, 'true'::jsonb, null, null, null::jsonb, 'LAS/LAZ: hanya titik berkelas tanah', 3),
  ('ingest', 'thin_cell', 'bilangan', 'm', false, '2.0'::jsonb, 0.1, 50, null::jsonb, 'LAS/LAZ: ukuran sel penjarangan titik', 4),
  ('ingest', 'max_points', 'bulat', 'titik', false, '300000'::jsonb, 1000, 2000000, null::jsonb, 'LAS/LAZ: jumlah titik paling banyak yang diambil', 5),
  ('layer_import', 'name', 'teks', null, false, null::jsonb, null, null, null::jsonb, 'Nama layer hasil impor', 6),
  ('layer_import', 'category', 'teks', null, false, '"lainnya"'::jsonb, null, null, null::jsonb, 'Kategori layer', 7),
  ('layer_import', 'source_epsg', 'bulat', 'kode EPSG', false, null::jsonb, null, null, null::jsonb, 'Sistem koordinat berkas', 8),
  ('layer_import', 'name_field', 'teks', null, false, null::jsonb, null, null, null::jsonb, 'Kolom atribut yang dipakai sebagai nama fitur', 9),
  ('layer_import', 'category_field', 'teks', null, false, null::jsonb, null, null, null::jsonb, 'Kolom atribut yang dipakai sebagai kategori fitur', 10),
  ('transform', 'source_epsg', 'bulat', 'kode EPSG', false, null::jsonb, null, null, null::jsonb, 'Sistem koordinat asal', 11),
  ('transform', 'geoid', 'objek', null, false, null::jsonb, null, null, null::jsonb, 'Model geoid dan arah koreksi tinggi', 12),
  ('transform', 'vertical_datum_out', 'teks', null, false, null::jsonb, null, null, null::jsonb, 'Nama datum tinggi hasil', 13),
  ('terrain', 'name', 'teks', null, false, null::jsonb, null, null, null::jsonb, 'Nama permukaan', 14),
  ('terrain', 'kind', 'pilihan', null, false, '"EG"'::jsonb, null, null, '["EG", "FG", "DSM", "LIDAR", "IMPORT"]'::jsonb, 'Jenis permukaan', 15),
  ('terrain', 'sop', 'ya_tidak', null, false, 'true'::jsonb, null, null, null::jsonb, 'Hanya titik yang masuk permukaan menurut standar kode MPD-SVY-STD-01', 16),
  ('terrain', 'exclude_codes', 'daftar', null, false, null::jsonb, null, null, null::jsonb, 'Kode titik yang dikeluarkan dari permukaan', 17),
  ('terrain', 'boundary', 'pilihan_objek', null, false, '"project"'::jsonb, null, null, '["project", "none", "hull"]'::jsonb, 'Batas permukaan', 18),
  ('terrain', 'boundary_buffer', 'bilangan', 'm', false, '0'::jsonb, 0, 100, null::jsonb, 'Pelebaran batas', 19),
  ('terrain', 'max_edge', 'bilangan', 'm', false, null::jsonb, 1, 1000, null::jsonb, 'Panjang sisi segitiga paling besar', 20),
  ('terrain', 'include_points', 'ya_tidak', null, false, 'true'::jsonb, null, null, null::jsonb, 'Titik ikut disimpan bersama permukaan', 21),
  ('terrain', 'breakline_layer_id', 'pengenal', null, false, null::jsonb, null, null, null::jsonb, 'Layer breakline yang dipakai', 22),
  ('terrain', 'breakline_file_ids', 'daftar', null, false, null::jsonb, null, null, null::jsonb, 'Berkas breakline yang dipakai', 23),
  ('terrain', 'cell', 'bilangan', 'm', false, null::jsonb, 0.1, 50, null::jsonb, 'Ukuran sel grid DTM', 24),
  ('terrain', 'contour_minor', 'bilangan', 'm', false, '0.5'::jsonb, 0.05, 10, null::jsonb, 'Interval kontur minor', 25),
  ('terrain', 'contour_major', 'bilangan', 'm', false, '2.5'::jsonb, 0.25, 50, null::jsonb, 'Interval kontur mayor', 26),
  ('terrain', 'tpi_radius', 'bilangan', 'm', false, '25'::jsonb, 5, 500, null::jsonb, 'Jari-jari analisa bentuk lahan', 27),
  ('terrain', 'suitability.s1_max_slope', 'bilangan', '%', false, '8'::jsonb, 0, 100, null::jsonb, 'Batas lereng kelas kesesuaian 1', 28),
  ('terrain', 'suitability.s2_max_slope', 'bilangan', '%', false, '15'::jsonb, 0, 100, null::jsonb, 'Batas lereng kelas kesesuaian 2', 29),
  ('terrain', 'suitability.s3_max_slope', 'bilangan', '%', false, '25'::jsonb, 0, 100, null::jsonb, 'Batas lereng kelas kesesuaian 3', 30),
  ('terrain', 'suitability.flood_elevation', 'bilangan', 'm', false, null::jsonb, null, null, null::jsonb, 'Elevasi banjir acuan', 31),
  ('terrain', 'anomaly_k', 'bilangan', null, false, '4'::jsonb, 2, 10, null::jsonb, 'Pengali simpangan untuk mendeteksi titik janggal', 32),
  ('terrain', 'anomaly_min_abs', 'bilangan', 'm', false, '1.0'::jsonb, 0.05, 10, null::jsonb, 'Beda tinggi terkecil yang dianggap janggal', 33),
  ('terrain', 'steep_pct', 'bilangan', '%', false, '100'::jsonb, 10, 1000, null::jsonb, 'Lereng segitiga yang ditandai curam', 34),
  ('terrain', 'dxf_max_faces', 'bulat', 'segitiga', false, '60000'::jsonb, 1000, 500000, null::jsonb, 'Jumlah segitiga paling banyak di DXF', 35),
  ('surface_compare', 'base_surface_id', 'pengenal', null, true, null::jsonb, null, null, null::jsonb, 'Permukaan dasar', 36),
  ('surface_compare', 'compare_surface_id', 'pengenal', null, false, null::jsonb, null, null, null::jsonb, 'Permukaan pembanding', 37),
  ('surface_compare', 'design_elevation', 'bilangan', 'm', false, null::jsonb, null, null, null::jsonb, 'Elevasi rencana datar sebagai pembanding', 38),
  ('surface_compare', 'boundary', 'pilihan_objek', null, false, '"project"'::jsonb, null, null, '["project", "none", "hull"]'::jsonb, 'Batas hitungan', 39),
  ('surface_compare', 'cell', 'bilangan', 'm', false, '0.5'::jsonb, 0.1, 10, null::jsonb, 'Ukuran sel hitungan volume', 40),
  ('surface_compare', 'change_threshold', 'bilangan', 'm', false, '0.1'::jsonb, 0.01, 5, null::jsonb, 'Beda tinggi terkecil yang dihitung sebagai perubahan', 41),
  ('surface_compare', 'name', 'teks', null, false, null::jsonb, null, null, null::jsonb, 'Nama hasil banding', 42),
  ('civil3d_export', 'surface_id', 'pengenal', null, true, null::jsonb, null, null, null::jsonb, 'Permukaan yang diekspor', 43),
  ('civil3d_export', 'point_file_ids', 'daftar', null, false, null::jsonb, null, null, null::jsonb, 'Berkas titik yang ikut diekspor', 44),
  ('civil3d_export', 'create_deliverable', 'ya_tidak', null, false, 'true'::jsonb, null, null, null::jsonb, 'Buat catatan produk untuk kiriman ke Civil 3D', 45),
  ('civil3d_export', 'title', 'teks', null, false, null::jsonb, null, null, null::jsonb, 'Judul produk', 46),
  ('civil3d_export', 'due_date', 'tanggal', null, false, null::jsonb, null, null, null::jsonb, 'Tenggat desain', 47),
  ('civil3d_import', 'surface_name', 'teks', null, false, null::jsonb, null, null, null::jsonb, 'Nama surface di dalam berkas LandXML', 48),
  ('civil3d_import', 'kind', 'pilihan', null, false, '"FG"'::jsonb, null, null, '["EG", "FG", "DSM", "LIDAR", "IMPORT"]'::jsonb, 'Jenis permukaan hasil impor', 49),
  ('civil3d_import', 'name', 'teks', null, false, null::jsonb, null, null, null::jsonb, 'Nama permukaan', 50),
  ('civil3d_import', 'boundary', 'pilihan_objek', null, false, '"project"'::jsonb, null, null, '["project", "none", "hull"]'::jsonb, 'Batas pemeriksaan', 51),
  ('civil3d_import', 'boundary_tolerance', 'bilangan', 'm', false, '5'::jsonb, 0, 100, null::jsonb, 'Kelonggaran di luar batas saat memeriksa posisi', 52),
  ('civil3d_import', 'base_surface_id', 'pengenal', null, false, null::jsonb, null, null, null::jsonb, 'Permukaan EG pembanding', 53),
  ('civil3d_import', 'max_dz', 'bilangan', 'm', false, '15'::jsonb, 0.5, 100, null::jsonb, 'Beda tinggi terbesar terhadap EG sebelum ditandai PERIKSA', 54),
  ('civil3d_import', 'deliverable_id', 'pengenal', null, false, null::jsonb, null, null, null::jsonb, 'Produk kiriman yang dijawab impor ini', 55),
  ('civil3d_import', 'compute_volume', 'ya_tidak', null, false, 'true'::jsonb, null, null, null::jsonb, 'Hitung volume terhadap EG', 56),
  ('civil3d_import', 'cell', 'bilangan', 'm', false, '0.5'::jsonb, 0.1, 10, null::jsonb, 'Ukuran sel hitungan volume', 57),
  ('qfield_package', 'assignment_id', 'pengenal', null, false, null::jsonb, null, null, null::jsonb, 'Job yang dibuatkan paket QField', 58),
  ('qfield_import', 'package_id', 'pengenal', null, false, null::jsonb, null, null, null::jsonb, 'Paket QField asal data', 59),
  ('*', 'assignment_id', 'pengenal', null, false, null::jsonb, null, null, null::jsonb, 'Job yang menjadi pemilik hasil; diisi Portal dan aplikasi lapangan', 0)
on conflict (jenis, nama) do nothing;
alter table ref_param_olah add column if not exists kunci text generated always as (jenis || ':' || nama) stored;      -- kunci tunggal untuk penyunting Data induk
create unique index if not exists ux_ref_param_olah_kunci on ref_param_olah (kunci);

create table if not exists ref_galat (kode text primary key, golongan text not null check (golongan in ('data', 'sementara', 'program')), pesan text not null, saran text, aktif boolean not null default true);
insert into ref_galat (kode, golongan, pesan, saran) values
  ('PARAMETER', 'data', 'Parameter pekerjaan tidak sah', 'Perbaiki nilai yang disebut, lalu kirim ulang pekerjaannya.'),
  ('BERKAS', 'data', 'Berkas masukan tidak ditemukan atau tidak terbaca', 'Periksa berkas di Repositori; unggah ulang bila rusak.'),
  ('DATA', 'data', 'Data tidak memenuhi syarat pengolahan', 'Ikuti pesan yang tampil, perbaiki datanya, lalu kirim ulang.'),
  ('UKURAN', 'data', 'Data terlalu besar untuk mesin olah', 'Perkecil data (penjarangan atau batas area), atau hubungi Section Head.'),
  ('PENYIMPANAN', 'sementara', 'Penyimpanan berkas tidak terjangkau', 'Diulang otomatis. Bila tetap gagal, periksa halaman Kesehatan sistem, lalu Ulangi.'),
  ('DATABASE', 'sementara', 'Sambungan database terputus', 'Diulang otomatis. Bila tetap gagal, periksa halaman Kesehatan sistem, lalu Ulangi.'),
  ('JARINGAN', 'sementara', 'Jaringan terputus atau melewati batas waktu', 'Diulang otomatis. Bila tetap gagal, Ulangi beberapa saat lagi.'),
  ('LEWAT_WAKTU', 'sementara', 'Pekerjaan berjalan melewati batas waktunya', 'Diulang otomatis. Bila berulang, data mungkin terlalu besar; perkecil atau hubungi Section Head.'),
  ('TAK_TERDUGA', 'program', 'Terjadi kesalahan yang belum dikenali', 'Kirim rincian teknis ke pengembang; jangan diulang sebelum diperiksa.')
on conflict (kode) do nothing;

create table if not exists olah_galat (id uuid primary key default gen_random_uuid(), job_id uuid references processing_jobs(id) on delete set null, project_id uuid references projects(id) on delete cascade,
  jenis text not null, golongan text not null check (golongan in ('data', 'sementara', 'program')), kode text not null, pesan text, rincian text, percobaan int,
  worker text, versi_worker text, sidik_kode text, terjadi_pada timestamptz not null default now());
create index if not exists ix_olah_galat_job_id on olah_galat (job_id);
create index if not exists ix_olah_galat_project_id on olah_galat (project_id);
create index if not exists ix_olah_galat_terjadi on olah_galat (terjadi_pada desc);

alter table processing_jobs add column if not exists golongan_galat text check (golongan_galat in ('data', 'sementara', 'program'));
alter table processing_jobs add column if not exists ulang_setelah timestamptz;
alter table processing_jobs add column if not exists tinjau text check (tinjau in ('perlu', 'ditutup'));
alter table processing_jobs add column if not exists tinjau_oleh uuid references profiles(id);
alter table processing_jobs add column if not exists tinjau_pada timestamptz;
alter table processing_jobs add column if not exists tinjau_catatan text;
alter table processing_jobs add column if not exists param_masalah jsonb;
create index if not exists ix_processing_jobs_tinjau on processing_jobs (tinjau) where tinjau = 'perlu';
create index if not exists ix_processing_jobs_tinjau_oleh on processing_jobs (tinjau_oleh);

do $$ declare t text; begin
  foreach t in array array['ref_jenis_olah', 'ref_param_olah', 'ref_galat'] loop
    execute format('alter table %I enable row level security', t);
    execute format('drop policy if exists %I on %I', t || '_baca', t); execute format('create policy %I on %I for select using ((select my_role()) is not null)', t || '_baca', t);
    execute format('drop policy if exists %I on %I', t || '_tulis', t); execute format('create policy %I on %I for all using ((select is_section_head())) with check ((select is_section_head()))', t || '_tulis', t);
    execute format('revoke all on %I from anon', t);
  end loop; end $$;
alter table olah_galat enable row level security;
drop policy if exists olah_galat_baca on olah_galat;
create policy olah_galat_baca on olah_galat for select using ((select is_section_head()) or ((select has_role('data_processor', 'head_geodetic')) and project_id in (select visible_projects())));
revoke all on olah_galat from anon, authenticated;
grant select (id, job_id, project_id, jenis, golongan, kode, pesan, percobaan, worker, versi_worker, sidik_kode, terjadi_pada) on olah_galat to authenticated;   -- rincian teknis hanya lewat olah_rincian()

insert into app_setting (key, value) values ('param_mode', '"peringatan"'::jsonb) on conflict (key) do nothing;

-- ---------------------------------------------------------------------
-- Pemeriksaan parameter
-- ---------------------------------------------------------------------
create or replace function param_periksa(p_jenis text, p_params jsonb) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare p jsonb := coalesce(p_params, '{}'::jsonb); m jsonb := '[]'; d record; k text; v jsonb; t text; n numeric; lengkap jsonb; a numeric; b numeric; c numeric;
  tambah constant text := 'select $1 || jsonb_build_object(''nama'', $2, ''pesan'', $3)';
begin
  if (select my_role()) is null and current_user not in ('postgres', 'supabase_admin', 'service_role') then raise exception 'Tidak berhak'; end if;
  if not exists (select 1 from ref_jenis_olah where jenis = p_jenis) then return jsonb_build_object('sah', false, 'masalah', jsonb_build_array(jsonb_build_object('nama', 'jenis', 'pesan', format('jenis pekerjaan %s tidak dikenal', p_jenis))), 'lengkap', p); end if;
  if jsonb_typeof(p) <> 'object' then return jsonb_build_object('sah', false, 'masalah', jsonb_build_array(jsonb_build_object('nama', 'params', 'pesan', 'parameter harus berupa objek')), 'lengkap', '{}'::jsonb); end if;
  -- nama yang tidak dikenal
  for k in select jsonb_object_keys(p) loop
    if not exists (select 1 from ref_param_olah r where r.aktif and r.jenis in (p_jenis, '*') and (r.nama = k or r.nama like k || '.%')) then execute tambah into m using m, k, 'tidak dikenal untuk jenis pekerjaan ini'; end if;
  end loop;
  -- tiap parameter yang terdaftar (nama bertitik = bagian dari objek)
  for d in select * from ref_param_olah r where r.aktif and r.jenis in (p_jenis, '*') order by r.urut loop
    v := p #> string_to_array(d.nama, '.'); t := jsonb_typeof(v);
    if v is null or t = 'null' then
      if d.wajib then execute tambah into m using m, d.nama, 'wajib diisi'; end if; continue; end if;
    if d.jenis_nilai in ('bilangan', 'bulat') then
      if t <> 'number' then execute tambah into m using m, d.nama, 'harus berupa angka'; continue; end if;
      n := (v #>> '{}')::numeric;
      if d.jenis_nilai = 'bulat' and n <> trunc(n) then execute tambah into m using m, d.nama, 'harus bilangan bulat'; end if;
      if d.minimum is not null and n < d.minimum then execute tambah into m using m, d.nama, format('= %s di bawah batas %s%s', n, d.minimum, coalesce(' ' || d.satuan, '')); end if;
      if d.maksimum is not null and n > d.maksimum then execute tambah into m using m, d.nama, format('= %s di atas batas %s%s', n, d.maksimum, coalesce(' ' || d.satuan, '')); end if;
    elsif d.jenis_nilai = 'ya_tidak' then if t <> 'boolean' then execute tambah into m using m, d.nama, 'harus ya atau tidak'; end if;
    elsif d.jenis_nilai = 'teks' then if t <> 'string' then execute tambah into m using m, d.nama, 'harus berupa teks'; end if;
    elsif d.jenis_nilai = 'pilihan' then if t <> 'string' or not coalesce(d.pilihan, '[]'::jsonb) @> v then execute tambah into m using m, d.nama, format('= %s bukan salah satu pilihan %s', v, coalesce(d.pilihan, '[]'::jsonb)); end if;
    elsif d.jenis_nilai = 'pilihan_objek' then if not (t = 'object' or (t = 'string' and coalesce(d.pilihan, '[]'::jsonb) @> v)) then execute tambah into m using m, d.nama, format('= %s bukan salah satu pilihan %s', v, coalesce(d.pilihan, '[]'::jsonb)); end if;
    elsif d.jenis_nilai = 'daftar' then if t <> 'array' then execute tambah into m using m, d.nama, 'harus berupa daftar'; end if;
    elsif d.jenis_nilai = 'objek' then if t <> 'object' then execute tambah into m using m, d.nama, 'harus berupa objek'; end if;
    elsif d.jenis_nilai = 'pengenal' then if t not in ('string', 'number') then execute tambah into m using m, d.nama, 'harus berupa pengenal'; end if;
    elsif d.jenis_nilai = 'tanggal' then begin perform (v #>> '{}')::date; exception when others then execute tambah into m using m, d.nama, 'harus berupa tanggal'; end;
    end if;
  end loop;
  -- aturan silang
  if p_jenis = 'surface_compare' and coalesce(jsonb_typeof(p -> 'compare_surface_id'), 'null') = 'null' and coalesce(jsonb_typeof(p -> 'design_elevation'), 'null') = 'null' then
    execute tambah into m using m, 'compare_surface_id', 'isi permukaan pembanding atau elevasi rencana'; end if;
  if p_jenis = 'terrain' then
    begin a := coalesce((p ->> 'contour_minor')::numeric, (select (bawaan #>> '{}')::numeric from ref_param_olah where jenis = 'terrain' and nama = 'contour_minor'));
          b := coalesce((p ->> 'contour_major')::numeric, (select (bawaan #>> '{}')::numeric from ref_param_olah where jenis = 'terrain' and nama = 'contour_major'));
          if a is not null and b is not null and b <= a then execute tambah into m using m, 'contour_major', format('= %s harus lebih besar dari kontur minor %s', b, a); end if;
          a := (p #>> '{suitability,s1_max_slope}')::numeric; b := (p #>> '{suitability,s2_max_slope}')::numeric; c := (p #>> '{suitability,s3_max_slope}')::numeric;
          if (a is not null and b is not null and a >= b) or (b is not null and c is not null and b >= c) then execute tambah into m using m, 'suitability', 'batas lereng harus naik: s1 < s2 < s3'; end if;
    exception when others then null; end;       -- nilai bukan angka sudah dilaporkan di atas
  end if;
  select p || coalesce(jsonb_object_agg(r.nama, r.bawaan), '{}'::jsonb) into lengkap from ref_param_olah r
   where r.aktif and r.jenis = p_jenis and r.bawaan is not null and position('.' in r.nama) = 0 and not (p ? r.nama);
  return jsonb_build_object('sah', jsonb_array_length(m) = 0, 'masalah', m, 'lengkap', coalesce(lengkap, p), 'mode', coalesce((select value #>> '{}' from app_setting where key = 'param_mode'), 'peringatan'));
end $$;
revoke all on function param_periksa(text, jsonb) from public, anon; grant execute on function param_periksa(text, jsonb) to authenticated, service_role;

create or replace function param_pesan(p_masalah jsonb) returns text language sql immutable set search_path = public as $$
  select 'Parameter tidak sah: ' || string_agg((x ->> 'nama') || ' ' || (x ->> 'pesan'), '; ') from jsonb_array_elements(p_masalah) x $$;
revoke all on function param_pesan(jsonb) from public, anon;

-- enqueue_job: nama dan masukan tetap; ditambah pemeriksaan parameter
create or replace function enqueue_job(p_project uuid, p_kind text, p_inputs uuid[] default '{}', p_params jsonb default '{}'::jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_bad int; v jsonb;
begin
  if not can_see_project(p_project) then raise exception 'Proyek di luar regional Anda'; end if;
  if p_kind = 'layer_import' then
    if not has_role('data_processor','team_leader','head_geodetic','admin') then raise exception 'Tidak berwenang'; end if;
  elsif not can_process() then
    raise exception 'Pengolahan data hanya untuk Data Processing / Section Head';
  end if;
  select count(*) into v_bad from unnest(p_inputs) i
   where not exists (select 1 from survey_files f where f.id = i and f.project_id = p_project);
  if v_bad > 0 then raise exception 'Berkas masukan tidak ditemukan pada proyek ini'; end if;
  if p_kind in ('ingest','transform','terrain','civil3d_import','layer_import') and coalesce(array_length(p_inputs,1),0) = 0 then
    raise exception 'Pilih minimal satu berkas masukan';
  end if;
  v := param_periksa(p_kind, coalesce(p_params, '{}'::jsonb));
  if not (v ->> 'sah')::boolean and v ->> 'mode' = 'tolak' then raise exception '%', param_pesan(v -> 'masalah'); end if;
  insert into processing_jobs (project_id, kind, input_file_ids, params, param_masalah)
  values (p_project, p_kind, p_inputs, coalesce(p_params,'{}'::jsonb), case when not (v ->> 'sah')::boolean then v -> 'masalah' end) returning id into v_id;
  return v_id;
end $$;

-- claim_job: nama dan masukan tetap; menghormati waktu tunggu ulang
create or replace function claim_job(p_worker text, p_job uuid default null) returns setof processing_jobs language sql set search_path = public as $$
  update processing_jobs set status = 'running', started_at = now(), worker = p_worker,
         attempts = attempts + 1, progress = 1, message = 'Diproses worker'
   where id = (select id from processing_jobs
                where status = 'queued' and (p_job is null or id = p_job) and (ulang_setelah is null or ulang_setelah <= now())
                order by requested_at for update skip locked limit 1)
  returning *
$$;

-- ---------------------------------------------------------------------
-- Kegagalan: catat, golongkan, antre ulang atau parkir
-- ---------------------------------------------------------------------
create or replace function olah_gagal(p_job uuid, p_golongan text, p_kode text, p_pesan text, p_rincian text default null, p_worker text default null, p_versi text default null, p_sidik text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare j processing_jobs; g text := p_golongan; w timestamptz;
begin
  select * into j from processing_jobs where id = p_job for update; if not found then raise exception 'Pekerjaan tidak ditemukan'; end if;
  if g not in ('data', 'sementara', 'program') then g := 'program'; end if;
  insert into olah_galat (job_id, project_id, jenis, golongan, kode, pesan, rincian, percobaan, worker, versi_worker, sidik_kode)
  values (j.id, j.project_id, j.kind, g, coalesce(nullif(p_kode, ''), 'TAK_TERDUGA'), left(p_pesan, 1000), p_rincian, j.attempts, coalesce(p_worker, j.worker), p_versi, p_sidik);
  if g = 'sementara' and j.attempts < 3 then
    w := now() + make_interval(mins => 2 * greatest(j.attempts, 1));
    update processing_jobs set status = 'queued', progress = 0, golongan_galat = g, ulang_setelah = w,
           message = format('Gangguan sementara (percobaan %s dari 3). Diulang otomatis setelah %s menit.', j.attempts, 2 * greatest(j.attempts, 1)) where id = j.id;
    return jsonb_build_object('tindakan', 'antre_ulang', 'ulang_setelah', w, 'percobaan', j.attempts);
  end if;
  update processing_jobs set golongan_galat = g, tinjau = case when g in ('sementara', 'program') then 'perlu' end, ulang_setelah = null where id = j.id;
  update processing_jobs set status = 'failed', finished_at = now(), message = left(coalesce(p_pesan, 'Gagal'), 500) where id = j.id;
  return jsonb_build_object('tindakan', case when g = 'data' then 'gagal' else 'parkir' end, 'percobaan', j.attempts);
end $$;
revoke all on function olah_gagal(uuid, text, text, text, text, text, text, text) from public, anon, authenticated; grant execute on function olah_gagal(uuid, text, text, text, text, text, text, text) to service_role;

create or replace function olah_lewat_waktu() returns int language plpgsql security definer set search_path = public as $$
declare j record; n int := 0;
begin
  for j in select p.id, coalesce(r.batas_menit, 60) batas from processing_jobs p left join ref_jenis_olah r on r.jenis = p.kind
            where p.status = 'running' and p.started_at < now() - make_interval(mins => coalesce(r.batas_menit, 60)) loop
    perform olah_gagal(j.id, 'sementara', 'LEWAT_WAKTU', format('Berjalan melewati batas waktu %s menit', j.batas));
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function olah_lewat_waktu() from public, anon, authenticated; grant execute on function olah_lewat_waktu() to service_role;
do $$ begin if exists (select 1 from pg_extension where extname = 'pg_cron') then
  perform cron.unschedule(jobid) from cron.job where jobname = 'lgip_olah_waktu';
  perform cron.schedule('lgip_olah_waktu', '*/5 * * * *', 'select public.olah_lewat_waktu();'); end if; end $$;

-- Section Head: mengulang atau menutup pekerjaan yang diparkir
create or replace function olah_tinjau(p_job uuid, p_aksi text, p_catatan text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare j processing_jobs; v_baru uuid;
begin
  if not coalesce((select is_section_head()), false) then raise exception 'Hanya Section Head yang meninjau pekerjaan olah'; end if;
  select * into j from processing_jobs where id = p_job for update; if not found then raise exception 'Pekerjaan tidak ditemukan'; end if;
  if j.tinjau is distinct from 'perlu' then raise exception 'Pekerjaan ini tidak sedang menunggu tinjauan'; end if;
  if p_aksi = 'ulang' then
    v_baru := retry_job(p_job);
    update processing_jobs set tinjau = 'ditutup', tinjau_oleh = auth.uid(), tinjau_pada = now(), tinjau_catatan = coalesce(nullif(btrim(p_catatan), '') || ' ', '') || 'Diulang sebagai pekerjaan baru.' where id = p_job;
  elsif p_aksi = 'tutup' then
    if coalesce(btrim(p_catatan), '') = '' then raise exception 'Catatan wajib diisi saat menutup'; end if;
    update processing_jobs set tinjau = 'ditutup', tinjau_oleh = auth.uid(), tinjau_pada = now(), tinjau_catatan = btrim(p_catatan) where id = p_job;
  else raise exception 'Aksi tidak dikenal: %', p_aksi; end if;
  return jsonb_build_object('tinjau', 'ditutup', 'pekerjaan_baru', v_baru);
end $$;
revoke all on function olah_tinjau(uuid, text, text) from public, anon; grant execute on function olah_tinjau(uuid, text, text) to authenticated;

create or replace function olah_rincian(p_galat uuid) returns text language sql stable security definer set search_path = public as $$
  select case when (select is_section_head()) then (select rincian from olah_galat where id = p_galat) end $$;
revoke all on function olah_rincian(uuid) from public, anon; grant execute on function olah_rincian(uuid) to authenticated;

create or replace function olah_rekap(p_hari int default 30) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare sejak timestamptz := now() - make_interval(days => greatest(coalesce(p_hari, 30), 1)); sh boolean := coalesce((select is_section_head()), false);
begin
  if not (sh or coalesce((select has_role('data_processor', 'head_geodetic')), false)) then raise exception 'Tidak berhak'; end if;
  return jsonb_build_object('hari', greatest(coalesce(p_hari, 30), 1),
    'per_jenis', (select coalesce(jsonb_agg(x order by x.urut), '[]'::jsonb) from (
       select r.urut, r.jenis, r.nama,
         (select count(*) from processing_jobs p where p.kind = r.jenis and p.status = 'done' and p.finished_at >= sejak and (sh or p.project_id in (select visible_projects()))) selesai,
         (select count(*) from processing_jobs p where p.kind = r.jenis and p.status = 'failed' and p.finished_at >= sejak and p.golongan_galat = 'data' and (sh or p.project_id in (select visible_projects()))) data,
         (select count(*) from olah_galat g where g.jenis = r.jenis and g.golongan = 'sementara' and g.terjadi_pada >= sejak and (sh or g.project_id in (select visible_projects()))) sementara,
         (select count(*) from processing_jobs p where p.kind = r.jenis and p.status = 'failed' and p.finished_at >= sejak and p.golongan_galat = 'program' and (sh or p.project_id in (select visible_projects()))) program,
         (select count(*) from processing_jobs p where p.kind = r.jenis and p.status = 'failed' and p.finished_at >= sejak and p.golongan_galat is null and (sh or p.project_id in (select visible_projects()))) lain
       from ref_jenis_olah r where r.aktif) x),
    'tersering', (select coalesce(jsonb_agg(y), '[]'::jsonb) from (select g.kode, max(coalesce(f.pesan, g.kode)) pesan, count(*) n from olah_galat g left join ref_galat f on f.kode = g.kode
       where g.terjadi_pada >= sejak and (sh or g.project_id in (select visible_projects())) group by g.kode order by count(*) desc limit 5) y),
    'perlu_ditinjau', (select count(*) from processing_jobs p where p.tinjau = 'perlu' and (sh or p.project_id in (select visible_projects()))));
end $$;
revoke all on function olah_rekap(int) from public, anon; grant execute on function olah_rekap(int) to authenticated;

-- ---------------------------------------------------------------------
-- Notifikasi: satu kali saat pekerjaan mencapai keadaan akhir
-- ---------------------------------------------------------------------
create or replace function olah_kabar() returns trigger language plpgsql security definer set search_path = public as $$
declare v_nama text; v_job text; v_pic uuid; v_sh uuid[]; v_saran text; v_judul text;
begin
  if new.status = old.status or new.status not in ('done', 'failed') then return new; end if;
  select nama into v_nama from ref_jenis_olah where jenis = new.kind; v_nama := coalesce(v_nama, new.kind);
  if new.assignment_id is not null then select job_code, assigned_to into v_job, v_pic from assignments where id = new.assignment_id; end if;
  v_judul := v_nama || case new.status when 'done' then ' selesai' else case when new.tinjau = 'perlu' then ' gagal dan perlu ditinjau' else ' gagal' end end || coalesce(' untuk job ' || v_job, '');
  if new.status = 'done' then
    if new.requested_by is not null and not (new.kind = 'ingest' and new.requested_by is not distinct from v_pic) then    -- PIC sudah dikabari lewat hasil QA/QC
      perform notify_users(array[new.requested_by], 'olah_selesai', v_judul, left(coalesce(new.message, 'Selesai'), 300), new.assignment_id); end if;
  else
    select f.saran into v_saran from olah_galat g join ref_galat f on f.kode = g.kode where g.job_id = new.id order by g.terjadi_pada desc limit 1;
    select array_agg(id) into v_sh from profiles where active and role in ('team_leader', 'admin');
    perform notify_users(array_remove(coalesce(v_sh, '{}') || new.requested_by, null), 'olah_gagal', v_judul, left(coalesce(new.message, 'Gagal'), 300) || coalesce(' Saran: ' || v_saran, ''), new.assignment_id);
  end if;
  return new;
exception when others then raise warning 'Notifikasi olah gagal dikirim: %', sqlerrm; return new;
end $$;
revoke all on function olah_kabar() from public, anon, authenticated;
drop trigger if exists trg_zz_olah_kabar on processing_jobs;
create trigger trg_zz_olah_kabar after update of status on processing_jobs for each row execute function olah_kabar();

comment on table ref_jenis_olah is 'Data induk jenis pekerjaan olah dan batas waktu jalannya (v3.0.0)';
comment on table ref_param_olah is 'Data induk parameter sah tiap jenis pekerjaan olah (v3.0.0); jenis * berlaku untuk semua';
comment on table ref_galat is 'Data induk kode galat pengolahan: golongan, pesan, dan saran untuk pengguna (v3.0.0)';
comment on table olah_galat is 'Catatan galat pengolahan, satu baris per kegagalan (v3.0.0); kolom rincian hanya untuk Section Head';
comment on column processing_jobs.golongan_galat is 'Golongan galat terakhir: data, sementara, atau program';
comment on column processing_jobs.ulang_setelah is 'Waktu paling cepat pekerjaan boleh diambil lagi setelah galat sementara';
comment on column processing_jobs.tinjau is 'perlu = menunggu keputusan Section Head; ditutup = sudah diputuskan';
comment on column processing_jobs.param_masalah is 'Masalah parameter yang dicatat saat dikirim dalam mode peringatan';
select catat_migrasi(61, '61_v300.sql', null, 'Tahap 1 worker: parameter sah, golongan galat, batas ulang, tinjauan Section Head, notifikasi olah');
notify pgrst, 'reload schema';
