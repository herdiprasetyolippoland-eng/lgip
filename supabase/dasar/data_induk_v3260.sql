set session_replication_role = replica;
--
-- PostgreSQL database dump
--


-- Dumped from database version 16.16 (Ubuntu 16.16-0ubuntu0.24.04.1)
-- Dumped by pg_dump version 16.16 (Ubuntu 16.16-0ubuntu0.24.04.1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Data for Name: app_setting; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.app_setting VALUES ('usulan_job', 'false', '2026-12-31 14:13:21.582471+00');
INSERT INTO public.app_setting VALUES ('bagian_mulai', '"2026-12-31 14:13:21.894287+00"', '2026-12-31 14:13:21.894287+00');
INSERT INTO public.app_setting VALUES ('izin_koordinat', '{"ya": false}', '2026-12-31 14:13:22.832195+00');
INSERT INTO public.app_setting VALUES ('tukar_akhir_pekan', 'true', '2026-12-31 14:13:23.360148+00');
INSERT INTO public.app_setting VALUES ('libur_v230', 'true', '2026-12-31 14:13:23.360148+00');
INSERT INTO public.app_setting VALUES ('batas_mb', '{"db": 500, "berkas": 1000}', '2026-12-31 14:13:23.428412+00');
INSERT INTO public.app_setting VALUES ('versi_android', '{"url": "https://github.com/herdiprasetyolippoland-eng/lgip/releases/download/field-build-39/LGIP-Field-39.apk", "aktif": true, "versi": "2.4.0"}', '2026-12-31 14:13:23.434432+00');
INSERT INTO public.app_setting VALUES ('versi', '"2.4.0"', '2026-12-31 14:13:23.435118+00');
INSERT INTO public.app_setting VALUES ('job_wajib_wo', 'true', '2026-12-31 14:13:23.711802+00');
INSERT INTO public.app_setting VALUES ('param_mode', '"peringatan"', '2026-12-31 14:13:24.044339+00');
INSERT INTO public.app_setting VALUES ('validasi_mode', '"catat"', '2026-12-31 14:13:24.084839+00');
INSERT INTO public.app_setting VALUES ('jam_kerja', '{"jam": 8, "mulai": "08:30", "selesai": "17:30", "istirahat_mulai": "12:00", "istirahat_selesai": "13:00"}', '2026-12-31 14:13:24.230961+00');
INSERT INTO public.app_setting VALUES ('retensi_mode', '"hitung"', '2026-12-31 14:13:24.334932+00');
INSERT INTO public.app_setting VALUES ('pengingat_selesai', '{"aktif": true, "setelah_kirim_menit": 60}', '2026-12-31 14:13:25.132119+00');
INSERT INTO public.app_setting VALUES ('peringatan_mulai', '"2027-01-04"', '2026-12-31 14:13:25.617642+00');
INSERT INTO public.app_setting VALUES ('peringatan_galat', '[]', '2026-12-31 14:13:25.617642+00');


--
-- Data for Name: qaqc_rules; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.qaqc_rules VALUES ('Q01_MISSING_COORD', 'Koordinat E/N kosong', 'critical', 3, '{}', 'Cek ulang file mentah / catatan lapangan; titik tanpa koordinat tidak bisa dipakai.', true);
INSERT INTO public.qaqc_rules VALUES ('Q02_DUP_POINTNO', 'Nomor titik ganda', 'warning', 1, '{}', 'Beri akhiran nomor (mis. 101A) atau hapus pada tahap processed bila memang ukuran ulang.', true);
INSERT INTO public.qaqc_rules VALUES ('Q03_DUP_COORD', 'Koordinat ganda (jarak < toleransi)', 'warning', 1, '{"tol_m": 0.02}', 'Periksa apakah titik terukur dua kali; pertahankan satu pada tahap processed.', true);
INSERT INTO public.qaqc_rules VALUES ('Q04_INVALID_ELEV', 'Elevasi kosong / nol / di luar rentang', 'critical', 3, '{"max": 3500, "min": -50}', 'Periksa tinggi antena / tinggi alat dan koreksi geoid.', true);
INSERT INTO public.qaqc_rules VALUES ('Q05_ELEV_OUTLIER', 'Elevasi pencilan (spike) terhadap tetangga', 'warning', 2, '{"k": 4, "radius_m": 30, "min_abs_m": 1.0, "min_neighbors": 4}', 'Bandingkan dengan titik sekitar; kemungkinan salah tinggi target/pole.', true);
INSERT INTO public.qaqc_rules VALUES ('Q07_MISSING_DESC', 'Deskripsi kosong', 'info', 0.3, '{}', 'Lengkapi deskripsi titik.', true);
INSERT INTO public.qaqc_rules VALUES ('Q08_OUTSIDE_BOUNDARY', 'Titik di luar batas proyek (+buffer)', 'warning', 1, '{"buffer_m": 200}', 'Pastikan zona UTM / urutan kolom (PNEZD vs PENZD) benar.', true);
INSERT INTO public.qaqc_rules VALUES ('Q09_MISSING_CRS', 'CRS berkas belum diisi', 'critical', 5, '{}', 'Isi CRS horizontal & vertikal pada metadata berkas.', true);
INSERT INTO public.qaqc_rules VALUES ('Q10_MISSING_META', 'Metadata alat / urutan kolom kosong', 'info', 1, '{}', 'Lengkapi instrumen dan urutan kolom.', true);
INSERT INTO public.qaqc_rules VALUES ('Q11_BM_MISSING', 'Tidak ada titik kontrol (BM/CP) dalam berkas', 'warning', 2, '{}', 'Sertakan pengikatan ke BM/CP agar hasil dapat diverifikasi.', true);
INSERT INTO public.qaqc_rules VALUES ('Q12_INSTRUMENT_CAL', 'Instrumen tidak laik (kalibrasi/kondisi) pada tanggal ukur', 'critical', 5, '{}', 'Data dari instrumen tanpa kalibrasi berlaku tidak dapat divalidasi: kalibrasi ulang lalu ukur ulang, atau lampirkan pembuktian ikatan ke BM.', true);
INSERT INTO public.qaqc_rules VALUES ('Q13_INSTRUMENT_UNSET', 'Instrumen ukur tidak dipilih dari register', 'info', 0.5, '{}', 'Pilih instrumen dari register saat mengunggah agar status kalibrasinya dapat diperiksa.', true);
INSERT INTO public.qaqc_rules VALUES ('Q14_LINE_CONTROL', 'Garis/poligon tanpa kontrol mulai atau akhir', 'info', 0.3, '{}', 'Tambahkan b (mulai) dan e (akhir), atau c (tutup), agar garis dapat disambung dan menjadi breakline.', true);
INSERT INTO public.qaqc_rules VALUES ('Q15_ATTR_MISSING', 'Atribut nama (nm=) kosong', 'info', 0.2, '{}', 'Isi nm= untuk BM, titik kontrol, dan titik unit/kavling.', true);
INSERT INTO public.qaqc_rules VALUES ('Q06_UNKNOWN_CODE', 'Kode survey tidak ada di kamus', 'warning', 1, '{}', 'Kode di luar MPD-SVY-STD-01 ditolak. Perbaiki kode, atau ajukan kode baru untuk disetujui Section Head.', true);
INSERT INTO public.qaqc_rules VALUES ('Q16_WRONG_ZONE', 'Koordinat tidak berada di blok pekerjaan (zona atau urutan kolom)', 'critical', 5, '{"km": 25}', 'Periksa zona UTM dan urutan kolom E, N di alat atau perangkat lunak pengukur, lalu kirim ulang.', true);
INSERT INTO public.qaqc_rules VALUES ('Q17_BM_DIFF', 'Titik kontrol berbeda dari nilai terdaftar', 'warning', 3, '{"h_cm": 1, "v_cm": 2, "h_kritis": 5, "v_kritis": 10}', 'Periksa pengikatan ke titik kontrol, tinggi antena atau prisma, dan sistem koordinat alat.', true);
INSERT INTO public.qaqc_rules VALUES ('Q18_SINTETIS', 'Bersandar pada data sintetis (sertifikat alat atau titik kontrol)', 'warning', 0.5, '{}', 'Hasil bersyarat. Ganti sertifikat atau nilai titik kontrol dengan data asli, lalu jalankan QA/QC lagi.', true);


--
-- Data for Name: ref_ba; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_ba VALUES ('TPO', 'ukur', 'BA-TOP-01', 'Pelaksanaan Pengukuran Topografi', 'Pengukuran Topografi');
INSERT INTO public.ref_ba VALUES ('MC0', 'ukur', 'BA-ENG-01', 'Topografi Update dan Mutual Check 0', 'Topografi Update dan Mutual Check 0');
INSERT INTO public.ref_ba VALUES ('IEX', 'ukur', 'BA-ENG-02', 'Update Infrastruktur Eksisting', 'Update Infrastruktur Eksisting');
INSERT INTO public.ref_ba VALUES ('UTL', 'ukur', 'BA-ENG-02', 'Update Infrastruktur Eksisting', 'Update Infrastruktur Eksisting');
INSERT INTO public.ref_ba VALUES ('IRD', 'ukur', 'BA-ENG-02', 'Update Infrastruktur Eksisting', 'Update Infrastruktur Eksisting');
INSERT INTO public.ref_ba VALUES ('*', 'ukur', 'BA-SVY-01', 'Pekerjaan Lapangan', 'Lainnya');
INSERT INTO public.ref_ba VALUES ('LBD', 'ukur', 'BA-LAC-01', 'Pelaksanaan Pengukuran', 'Validasi Landbank bersama LAC');
INSERT INTO public.ref_ba VALUES ('LBD', 'stakeout', 'BA-LAC-02', 'Stakeout Batas', 'Stake Out');
INSERT INTO public.ref_ba VALUES ('RKL', 'ukur', 'BA-LAC-03', 'Rekonsiliasi Data Pertanahan', 'Rekonsiliasi Data Pertanahan');
INSERT INTO public.ref_ba VALUES ('SBP', 'ukur', 'BA-MPL-01', 'Verifikasi Rencana Site Plan', 'Verifikasi Lapangan');
INSERT INTO public.ref_ba VALUES ('MCO', 'ukur', 'BA-PROJ-01', 'Opnam Grading Cut & Fill', 'Joint Opname Grading');
INSERT INTO public.ref_ba VALUES ('STR', 'ukur', 'BA-PROJ-02', 'Serah Terima Lahan (Residential / Microcell)', 'Serah Terima Lahan Residensial / Microcell');
INSERT INTO public.ref_ba VALUES ('STM', 'ukur', 'BA-PROJ-03', 'Serah Terima Lahan (Macro Grading)', 'Serah Terima Lahan Macro Grading');
INSERT INTO public.ref_ba VALUES ('BWP', 'stakeout', 'BA-PROJ-04', 'Bouwplank Unit', 'Bouwplank Unit');
INSERT INTO public.ref_ba VALUES ('BWP', 'ukur', 'BA-PROJ-04', 'Bouwplank Unit', 'Bouwplank Unit');
INSERT INTO public.ref_ba VALUES ('ASB', 'ukur', 'BA-PROJ-05', 'Pengukuran As Built', 'Pengukuran As Built');
INSERT INTO public.ref_ba VALUES ('*', 'stakeout', 'BA-PROJ-06', 'Stake Out', 'Stake Out');
INSERT INTO public.ref_ba VALUES ('STM', 'stakeout', 'BA-PROJ-03', 'Serah Terima Lahan (Macro Grading)', 'Serah Terima Lahan Macro Grading');
INSERT INTO public.ref_ba VALUES ('STR', 'stakeout', 'BA-PROJ-02', 'Serah Terima Lahan (Residential / Microcell)', 'Serah Terima Lahan Residensial / Microcell');


--
-- Data for Name: ref_batas_validasi; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_batas_validasi VALUES ('baris_lewat_persen', 'Baris dilewati paling banyak', 1, '%', 'Bila baris yang tidak terbaca melebihi angka ini, temuan menjadi berat', 1);
INSERT INTO public.ref_batas_validasi VALUES ('jarak_blok_km', 'Jarak pusat data ke blok paling jauh', 25, 'km', 'Bila pusat data lebih jauh dari angka ini, temuan menjadi berat. Sama dengan aturan QA/QC Q16', 2);
INSERT INTO public.ref_batas_validasi VALUES ('contoh_baris', 'Contoh nomor baris per sebab', 20, 'baris', 'Banyaknya nomor baris yang dicatat di laporan untuk tiap sebab', 3);
INSERT INTO public.ref_batas_validasi VALUES ('jarak_proyek_km', 'Posisi jauh, proyek berbatas', 0.5, 'km', 'Peringatan bila posisi petugas lebih jauh dari ini di luar batas proyek. Hanya peringatan; pengukuran perimeter memang di luar batas', 11);
INSERT INTO public.ref_batas_validasi VALUES ('jarak_blok_titik_km', 'Posisi jauh, blok bertitik', 5, 'km', 'Dipakai bila proyek belum punya batas dan blok hanya punya titik koordinat', 12);
INSERT INTO public.ref_batas_validasi VALUES ('jarak_kawasan_km', 'Posisi jauh, kawasan', 15, 'km', 'Dipakai bila blok belum punya titik; jarak dihitung ke pusat kawasan', 13);
INSERT INTO public.ref_batas_validasi VALUES ('perimeter_kali', 'Lebar perimeter, kali beda tinggi', 3, 'kali', 'Data topografi harus melewati batas lahan sejauh sekian kali beda tinggi antara batas dan lahan di dalamnya, untuk desain grading, dinding perimeter, dinding penahan, dan saluran perimeter', 21);
INSERT INTO public.ref_batas_validasi VALUES ('perimeter_min_m', 'Lebar perimeter paling kecil', 5, 'm', 'Berlaku di sisi yang hampir datar, supaya saluran dan pagar perimeter tetap punya data', 22);
INSERT INTO public.ref_batas_validasi VALUES ('perimeter_dalam_m', 'Lajur dalam untuk beda tinggi', 50, 'm', 'Elevasi lahan di dalam dibaca sampai sejauh ini dari batas; yang dipakai beda tinggi terbesar', 23);


--
-- Data for Name: ref_crs; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_crs VALUES (32753, 'SRGI2013 / UTM 53S', 'UTM', '53S', 'SRGI2013', 9493, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (32652, 'SRGI2013 / UTM 52N', 'UTM', '52N', 'SRGI2013', 9482, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (32651, 'SRGI2013 / UTM 51N', 'UTM', '51N', 'SRGI2013', 9481, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (32649, 'SRGI2013 / UTM 49N', 'UTM', '49N', 'SRGI2013', 9479, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (32748, 'SRGI2013 / UTM 48S', 'UTM', '48S', 'SRGI2013', 9488, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (32650, 'SRGI2013 / UTM 50N', 'UTM', '50N', 'SRGI2013', 9480, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (32749, 'SRGI2013 / UTM 49S', 'UTM', '49S', 'SRGI2013', 9489, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (32751, 'SRGI2013 / UTM 51S', 'UTM', '51S', 'SRGI2013', 9491, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (32646, 'SRGI2013 / UTM 46N', 'UTM', '46N', 'SRGI2013', 9476, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (32750, 'SRGI2013 / UTM 50S', 'UTM', '50S', 'SRGI2013', 9490, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (32647, 'SRGI2013 / UTM 47N', 'UTM', '47N', 'SRGI2013', 9477, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (32752, 'SRGI2013 / UTM 52S', 'UTM', '52S', 'SRGI2013', 9492, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (32754, 'SRGI2013 / UTM 54S', 'UTM', '54S', 'SRGI2013', 9494, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (32648, 'SRGI2013 / UTM 48N', 'UTM', '48N', 'SRGI2013', 9478, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (32747, 'SRGI2013 / UTM 47S', 'UTM', '47S', 'SRGI2013', 9487, 2012.0, true, NULL);
INSERT INTO public.ref_crs VALUES (23830, 'DGN95 / TM-3 46.2', 'TM-3', '46.2', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23831, 'DGN95 / TM-3 47.1', 'TM-3', '47.1', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23832, 'DGN95 / TM-3 47.2', 'TM-3', '47.2', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23833, 'DGN95 / TM-3 48.1', 'TM-3', '48.1', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23834, 'DGN95 / TM-3 48.2', 'TM-3', '48.2', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23835, 'DGN95 / TM-3 49.1', 'TM-3', '49.1', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23836, 'DGN95 / TM-3 49.2', 'TM-3', '49.2', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23837, 'DGN95 / TM-3 50.1', 'TM-3', '50.1', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23838, 'DGN95 / TM-3 50.2', 'TM-3', '50.2', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23839, 'DGN95 / TM-3 51.1', 'TM-3', '51.1', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23840, 'DGN95 / TM-3 51.2', 'TM-3', '51.2', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23841, 'DGN95 / TM-3 52.1', 'TM-3', '52.1', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23842, 'DGN95 / TM-3 52.2', 'TM-3', '52.2', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23843, 'DGN95 / TM-3 53.1', 'TM-3', '53.1', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23844, 'DGN95 / TM-3 53.2', 'TM-3', '53.2', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (23845, 'DGN95 / TM-3 54.1', 'TM-3', '54.1', 'DGN95', NULL, NULL, true, 'Zona kadastral BPN');
INSERT INTO public.ref_crs VALUES (4326, 'WGS 84 geografis', 'geografis', NULL, 'WGS84', NULL, NULL, true, 'Lintang dan bujur, dipakai KML, KMZ, dan GeoJSON');


--
-- Data for Name: ref_datum_tinggi; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_datum_tinggi VALUES ('INAGEOID2020_V1', 'INAGeoid2020 v1', 'INAGeoid2020 v1', 'ortometrik', true, 'Bawaan LGIP');
INSERT INTO public.ref_datum_tinggi VALUES ('ELIPSOID', 'Tinggi elipsoid', NULL, 'elipsoid', true, 'Belum dikurangi undulasi geoid; tidak untuk desain');
INSERT INTO public.ref_datum_tinggi VALUES ('EGM2008', 'EGM2008', 'EGM2008', 'ortometrik', true, 'Geoid global; pakai hanya bila data asal memang memakainya');
INSERT INTO public.ref_datum_tinggi VALUES ('LOKAL', 'Datum lokal', NULL, 'lokal', true, 'Mengikuti BM proyek; tulis BM acuannya di catatan');
INSERT INTO public.ref_datum_tinggi VALUES ('INAGEOID2020_V2', 'INAGeoid2020 v2', 'INAGeoid2020 v2', 'ortometrik', true, NULL);


--
-- Data for Name: ref_design_element; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_design_element VALUES ('GRD', 'Grading', 'engineering', true, 10, true);
INSERT INTO public.ref_design_element VALUES ('JLN', 'Jalan', 'engineering', false, 20, false);
INSERT INTO public.ref_design_element VALUES ('DRN', 'Drainase', 'engineering', false, 30, false);
INSERT INTO public.ref_design_element VALUES ('PRM', 'Perimeter', 'engineering', false, 40, false);
INSERT INTO public.ref_design_element VALUES ('UTL', 'Utilitas', 'engineering', false, 50, false);
INSERT INTO public.ref_design_element VALUES ('BPN', 'Blockplan', 'masterplan', false, 60, false);
INSERT INTO public.ref_design_element VALUES ('UNT', 'Titik konstruksi unit', 'engineering', false, 15, true);


--
-- Data for Name: ref_design_param; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_design_param VALUES ('GRD.ELEV', 'GRD', 'Elevasi platform', 'm', 'bilangan', false, NULL, NULL, 10, true);
INSERT INTO public.ref_design_param VALUES ('GRD.LAHAN', 'GRD', 'Kemiringan lahan', '%', 'bilangan', false, NULL, NULL, 20, true);
INSERT INTO public.ref_design_param VALUES ('GRD.GALI', 'GRD', 'Kemiringan lereng galian', 'H:1V', 'bilangan', false, NULL, NULL, 30, true);
INSERT INTO public.ref_design_param VALUES ('GRD.TIMBUN', 'GRD', 'Kemiringan lereng timbunan', 'H:1V', 'bilangan', false, NULL, NULL, 40, true);
INSERT INTO public.ref_design_param VALUES ('GRD.KUPAS', 'GRD', 'Tebal kupasan', 'm', 'bilangan', false, NULL, NULL, 50, true);
INSERT INTO public.ref_design_param VALUES ('JLN.KELAS', 'JLN', 'Kelas jalan', NULL, 'teks', false, NULL, NULL, 10, true);
INSERT INTO public.ref_design_param VALUES ('JLN.LEBAR', 'JLN', 'Lebar perkerasan', 'm', 'bilangan', false, NULL, NULL, 20, true);
INSERT INTO public.ref_design_param VALUES ('JLN.RUMIJA', 'JLN', 'Lebar ruang milik jalan', 'm', 'bilangan', false, NULL, NULL, 30, true);
INSERT INTO public.ref_design_param VALUES ('JLN.PANJANG', 'JLN', 'Kemiringan memanjang terbesar', '%', 'bilangan', false, NULL, NULL, 40, true);
INSERT INTO public.ref_design_param VALUES ('JLN.LINTANG', 'JLN', 'Kemiringan melintang', '%', 'bilangan', false, NULL, NULL, 50, true);
INSERT INTO public.ref_design_param VALUES ('JLN.LAJU', 'JLN', 'Kecepatan rencana', 'km/jam', 'bilangan', false, NULL, NULL, 60, true);
INSERT INTO public.ref_design_param VALUES ('DRN.JENIS', 'DRN', 'Jenis saluran', NULL, 'teks', false, NULL, NULL, 10, true);
INSERT INTO public.ref_design_param VALUES ('DRN.LEBAR', 'DRN', 'Lebar saluran', 'm', 'bilangan', false, NULL, NULL, 20, true);
INSERT INTO public.ref_design_param VALUES ('DRN.TINGGI', 'DRN', 'Tinggi saluran', 'm', 'bilangan', false, NULL, NULL, 30, true);
INSERT INTO public.ref_design_param VALUES ('DRN.DASAR', 'DRN', 'Kemiringan dasar', '%', 'bilangan', false, NULL, NULL, 40, true);
INSERT INTO public.ref_design_param VALUES ('DRN.ULANG', 'DRN', 'Kala ulang', 'tahun', 'bilangan', false, NULL, NULL, 50, true);
INSERT INTO public.ref_design_param VALUES ('PRM.JENIS', 'PRM', 'Jenis dinding', NULL, 'teks', false, NULL, NULL, 10, true);
INSERT INTO public.ref_design_param VALUES ('PRM.TINGGI', 'PRM', 'Tinggi dinding', 'm', 'bilangan', false, NULL, NULL, 20, true);
INSERT INTO public.ref_design_param VALUES ('PRM.PUNCAK', 'PRM', 'Elevasi puncak', 'm', 'bilangan', false, NULL, NULL, 30, true);
INSERT INTO public.ref_design_param VALUES ('PRM.PANJANG', 'PRM', 'Panjang', 'm', 'bilangan', false, NULL, NULL, 40, true);
INSERT INTO public.ref_design_param VALUES ('UTL.JENIS', 'UTL', 'Jenis jaringan', NULL, 'teks', false, NULL, NULL, 10, true);
INSERT INTO public.ref_design_param VALUES ('UTL.DIAMETER', 'UTL', 'Diameter', 'mm', 'bilangan', false, NULL, NULL, 20, true);
INSERT INTO public.ref_design_param VALUES ('UTL.DALAM', 'UTL', 'Kedalaman', 'm', 'bilangan', false, NULL, NULL, 30, true);
INSERT INTO public.ref_design_param VALUES ('BPN.KAVLING', 'BPN', 'Jumlah kavling', 'unit', 'bilangan', false, NULL, NULL, 10, true);
INSERT INTO public.ref_design_param VALUES ('BPN.EFEKTIF', 'BPN', 'Luas efektif', 'm2', 'bilangan', false, NULL, NULL, 20, true);
INSERT INTO public.ref_design_param VALUES ('BPN.JALAN', 'BPN', 'Luas jalan', 'm2', 'bilangan', false, NULL, NULL, 30, true);
INSERT INTO public.ref_design_param VALUES ('BPN.HIJAU', 'BPN', 'Luas ruang hijau', 'm2', 'bilangan', false, NULL, NULL, 40, true);


--
-- Data for Name: ref_division; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_division VALUES ('Masterplanning', 1, true);
INSERT INTO public.ref_division VALUES ('LAC', 2, true);
INSERT INTO public.ref_division VALUES ('TMD', 3, true);
INSERT INTO public.ref_division VALUES ('Legal', 4, true);
INSERT INTO public.ref_division VALUES ('PSAS', 5, true);
INSERT INTO public.ref_division VALUES ('Product Architect', 6, true);
INSERT INTO public.ref_division VALUES ('Project Construction', 7, true);
INSERT INTO public.ref_division VALUES ('Customer Service', 8, true);
INSERT INTO public.ref_division VALUES ('Sales & Marketing', 9, true);
INSERT INTO public.ref_division VALUES ('Quantity Surveyor', 10, true);
INSERT INTO public.ref_division VALUES ('Survey & Pemetaan (internal)', 11, true);
INSERT INTO public.ref_division VALUES ('Civil Engineering', 12, true);


--
-- Data for Name: ref_galat; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_galat VALUES ('PARAMETER', 'data', 'Parameter pekerjaan tidak sah', 'Perbaiki nilai yang disebut, lalu kirim ulang pekerjaannya.', true);
INSERT INTO public.ref_galat VALUES ('BERKAS', 'data', 'Berkas masukan tidak ditemukan atau tidak terbaca', 'Periksa berkas di Repositori; unggah ulang bila rusak.', true);
INSERT INTO public.ref_galat VALUES ('DATA', 'data', 'Data tidak memenuhi syarat pengolahan', 'Ikuti pesan yang tampil, perbaiki datanya, lalu kirim ulang.', true);
INSERT INTO public.ref_galat VALUES ('UKURAN', 'data', 'Data terlalu besar untuk mesin olah', 'Perkecil data (penjarangan atau batas area), atau hubungi Section Head.', true);
INSERT INTO public.ref_galat VALUES ('PENYIMPANAN', 'sementara', 'Penyimpanan berkas tidak terjangkau', 'Diulang otomatis. Bila tetap gagal, periksa halaman Kesehatan sistem, lalu Ulangi.', true);
INSERT INTO public.ref_galat VALUES ('DATABASE', 'sementara', 'Sambungan database terputus', 'Diulang otomatis. Bila tetap gagal, periksa halaman Kesehatan sistem, lalu Ulangi.', true);
INSERT INTO public.ref_galat VALUES ('JARINGAN', 'sementara', 'Jaringan terputus atau melewati batas waktu', 'Diulang otomatis. Bila tetap gagal, Ulangi beberapa saat lagi.', true);
INSERT INTO public.ref_galat VALUES ('LEWAT_WAKTU', 'sementara', 'Pekerjaan berjalan melewati batas waktunya', 'Diulang otomatis. Bila berulang, data mungkin terlalu besar; perkecil atau hubungi Section Head.', true);
INSERT INTO public.ref_galat VALUES ('TAK_TERDUGA', 'program', 'Terjadi kesalahan yang belum dikenali', 'Kirim rincian teknis ke pengembang; jangan diulang sebelum diperiksa.', true);


--
-- Data for Name: ref_hak; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_hak VALUES ('job', 'Mulai dan selesaikan job', 'Menekan Job Mulai, memperbarui status, dan Job Selesai.', '{surveyor}', '{"surveyor": true}', 10);
INSERT INTO public.ref_hak VALUES ('kegiatan', 'Mencatat kegiatan', 'Kegiatan harian yang menyusun laporan harian.', '{surveyor,asisten_surveyor,data_processor}', '{"surveyor": true, "data_processor": true, "asisten_surveyor": true}', 20);
INSERT INTO public.ref_hak VALUES ('kirim_data', 'Mengirim data ukur', 'Mengirim RAW, gambar, berita acara dan foto ke Data Processing.', '{surveyor,asisten_surveyor}', '{"surveyor": true, "asisten_surveyor": true}', 30);
INSERT INTO public.ref_hak VALUES ('instruksi', 'Memberi instruksi ke asisten', 'Membuat instruksi kerja untuk Asisten Surveyor.', '{surveyor}', '{"surveyor": true}', 40);
INSERT INTO public.ref_hak VALUES ('berita_acara', 'Menerbitkan berita acara', 'Berita acara dengan kode QR dari BA Generator.', '{surveyor,asisten_surveyor,data_processor}', '{"surveyor": true, "data_processor": true, "asisten_surveyor": true}', 50);
INSERT INTO public.ref_hak VALUES ('usul_job', 'Mengajukan job baru', 'Usulan job di wilayahnya. Job terbit setelah disetujui Section Head.', '{data_processor}', '{"data_processor": false}', 60);
INSERT INTO public.ref_hak VALUES ('data_kerja', 'Menyiapkan data kerja', 'Mengunggah batas, gambar dan titik rencana untuk job.', '{data_processor}', '{"data_processor": true}', 70);
INSERT INTO public.ref_hak VALUES ('terima_data', 'Menerima dan menyetujui data', 'Menerima, mengembalikan, dan menyetujui kiriman PIC.', '{data_processor}', '{"data_processor": true}', 80);
INSERT INTO public.ref_hak VALUES ('olah_data', 'Mengolah dan melaporkan', 'Menjalankan olah server dan mengirim laporan hasil olah.', '{data_processor}', '{"data_processor": true}', 90);
INSERT INTO public.ref_hak VALUES ('publikasi', 'Publikasi ke Repository', 'Memublikasikan job yang sudah disetujui.', '{data_processor}', '{"data_processor": true}', 100);
INSERT INTO public.ref_hak VALUES ('data_lama', 'Memasukkan data lama', 'Memeriksa data sebelum LGIP dan menyimpannya di Repository.', '{data_processor}', '{"data_processor": true}', 110);
INSERT INTO public.ref_hak VALUES ('titik_kontrol', 'Mengubah titik kontrol', 'Menambah dan mengubah BM, CP dan CK di server.', '{data_processor}', '{"data_processor": true}', 120);
INSERT INTO public.ref_hak VALUES ('alat', 'Mencatat pemakaian alat', 'Alat keluar, kembali, status dan kalibrasi.', '{data_processor}', '{"data_processor": true}', 130);
INSERT INTO public.ref_hak VALUES ('ekspor', 'Mengekspor koordinat', 'Unduhan CSV dan DXF berisi koordinat.', '{surveyor,data_processor}', '{"surveyor": true, "data_processor": true}', 140);


--
-- Data for Name: ref_jenis_olah; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_jenis_olah VALUES ('ingest', 'Baca titik dan QA/QC', 60, 1, true);
INSERT INTO public.ref_jenis_olah VALUES ('layer_import', 'Impor layer', 60, 2, true);
INSERT INTO public.ref_jenis_olah VALUES ('transform', 'Transformasi koordinat', 60, 3, true);
INSERT INTO public.ref_jenis_olah VALUES ('terrain', 'Terrain', 60, 4, true);
INSERT INTO public.ref_jenis_olah VALUES ('surface_compare', 'Banding permukaan', 60, 5, true);
INSERT INTO public.ref_jenis_olah VALUES ('civil3d_export', 'Ekspor Civil 3D', 60, 6, true);
INSERT INTO public.ref_jenis_olah VALUES ('civil3d_import', 'Impor Civil 3D', 60, 7, true);
INSERT INTO public.ref_jenis_olah VALUES ('qfield_package', 'Paket QField', 60, 8, true);
INSERT INTO public.ref_jenis_olah VALUES ('qfield_import', 'Impor QField', 60, 9, true);
INSERT INTO public.ref_jenis_olah VALUES ('uav', 'Foto udara', 60, 10, true);
INSERT INTO public.ref_jenis_olah VALUES ('saring_lahan', 'Saringan lahan', 60, 11, true);
INSERT INTO public.ref_jenis_olah VALUES ('baca_gambar', 'Baca gambar unit', 60, 21, true);


--
-- Data for Name: ref_sow; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_sow VALUES ('01', 'Man Power Plan', 'A. Sumber daya', 'Register personel', 'Bulanan', 'A/R', 'S', 'I', 'I', '{}', true);
INSERT INTO public.ref_sow VALUES ('03', 'Mapping tim surveyor & data processing 3 regional', 'A. Sumber daya', 'Register personel', 'Bulanan', 'A/R', 'S', 'I', 'I', '{}', true);
INSERT INTO public.ref_sow VALUES ('04', 'Analisa & review jobdesc, improvement skill teknikal & administrasi', 'A. Sumber daya', 'Matriks kompetensi', 'Triwulan', 'A/R', 'C', 'C', 'C', '{}', true);
INSERT INTO public.ref_sow VALUES ('07', 'Tender, kontrak kerja / SPK konsultan survey topografi', 'D. Kontrak & kuantitas', 'Register kontrak', 'Per kejadian', 'A/R', 'S', 'C', 'I', '{}', true);
INSERT INTO public.ref_sow VALUES ('08', 'Analisa spasial data survey & pemetaan landbank', 'C. Analitik & perencanaan', 'Job analisa', 'Mingguan', 'A', 'R', 'C', 'I', '{analisis}', true);
INSERT INTO public.ref_sow VALUES ('09', 'Analisa konseptual makro infrastruktur (screening, site research)', 'C. Analitik & perencanaan', 'Job analisa', 'Mingguan', 'A/R', 'R', 'C', 'I', '{}', true);
INSERT INTO public.ref_sow VALUES ('10', 'Dashboard GIS as-built & draft perencanaan', 'C. Analitik & perencanaan', 'Katalog layer spasial', 'Per rilis', 'A', 'R', 'S', 'I', '{drafting,peta_layout}', true);
INSERT INTO public.ref_sow VALUES ('12', 'Koordinasi internal lintas divisi', 'E. Koordinasi & kinerja', 'Log permintaan (request)', 'Harian', 'A/R', 'S', 'S', 'I', '{}', true);
INSERT INTO public.ref_sow VALUES ('13', 'Review & reporting KPI tim ke HRBP dan Head of Masterplanning', 'E. Koordinasi & kinerja', 'KPI & laporan', 'Bulanan', 'A/R', 'S', 'I', 'I', '{}', true);
INSERT INTO public.ref_sow VALUES ('14', 'Koordinasi QS: volume Owner Estimate & opname (grading, land clearing, dll.)', 'D. Kontrak & kuantitas', 'Register volume', 'Per kejadian', 'A', 'R', 'R', 'S', '{volume}', true);
INSERT INTO public.ref_sow VALUES ('05', 'Survey & pemetaan terestris (persiapan, akuisisi, reporting)', 'B. Operasi survey', 'Job survey', 'Harian-mingguan', 'A', 'R', 'R', 'S', '{topografi,bm_kontrol,drone,utilitas,reduksi_data,olah_data,laporan}', true);
INSERT INTO public.ref_sow VALUES ('06', 'Survey & pemetaan kadastral (pembebasan lahan, batas landbank)', 'B. Operasi survey', 'Job survey', 'Harian-mingguan', 'A', 'R', 'R', 'S', '{batas,verifikasi}', true);
INSERT INTO public.ref_sow VALUES ('11', 'Serah terima lahan & validasi konstruksi (bouwplank s/d as-built, infrastruktur)', 'B. Operasi survey', 'Validasi konstruksi', 'Harian-mingguan', 'A', 'S', 'R', 'S', '{stake_out,bouwplank,as_built}', true);
INSERT INTO public.ref_sow VALUES ('02', 'Inventarisasi instrumentasi survey', 'A. Sumber daya', 'Register instrumen & kalibrasi', 'Bulanan', 'A', 'R', 'S', 'S', '{update_database}', true);


--
-- Data for Name: ref_job_type; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_job_type VALUES ('bouwplank', 'BPL', 'Bouwplank / leveling bangunan', 'lapangan', '11', true, 1, 'CSV titik & elevasi bouwplank, foto', 'Berita acara bouwplank', 90, true, 'titik', '{masuk,qaqc,analisis,tutup}', '{produk}', 1, 2, NULL);
INSERT INTO public.ref_job_type VALUES ('as_built', 'ASB', 'As-built', 'lapangan', '11', true, 2, 'CSV PNEZD, foto', 'Gambar as-built, selisih terhadap rencana', 100, true, 'titik', '{masuk,qaqc,analisis,produk,tutup}', '{terrain}', 1, 2, NULL);
INSERT INTO public.ref_job_type VALUES ('stake_out', 'STK', 'Stake out', 'lapangan', '11', true, 1, 'CSV hasil stake out, foto patok, berita acara', 'Berita acara stake out, tabel deviasi', 80, true, 'titik', '{masuk,qaqc,analisis,tutup}', '{produk}', 1, 2, NULL);
INSERT INTO public.ref_job_type VALUES ('verifikasi', 'VRF', 'Verifikasi siteplan / area sellable', 'lapangan', '06', true, 2, 'CSV titik cek, foto, berita acara', 'Tabel selisih rencana vs lapangan', 70, true, 'titik', '{masuk,qaqc,analisis,tutup}', '{produk}', 1, 2, NULL);
INSERT INTO public.ref_job_type VALUES ('topografi', 'TOP', 'Topografi / detail situasi', 'lapangan', '05', true, 3, 'CSV PNEZD + BM yang diikat', 'Titik tervalidasi, surface, kontur, peta situasi', 10, true, 'ha', '{siapkan,masuk,qaqc,terrain,produk,tutup}', '{analisis}', NULL, NULL, 10);
INSERT INTO public.ref_job_type VALUES ('bm_kontrol', 'BMK', 'Titik kontrol / BM', 'lapangan', '05', true, 2, 'Data statik/RTK, foto BM', 'Koordinat BM di database, deskripsi BM', 20, true, 'titik', '{masuk,qaqc,analisis,tutup}', '{}', NULL, NULL, NULL);
INSERT INTO public.ref_job_type VALUES ('drone', 'UAV', 'Foto udara / drone', 'lapangan', '05', true, 3, 'Folder foto (ZIP), GCP CSV', 'Orthophoto, DSM/DTM', 30, true, 'ha', '{siapkan,masuk,produk,tutup}', '{qaqc,terrain}', NULL, NULL, NULL);
INSERT INTO public.ref_job_type VALUES ('utilitas', 'UTL', 'Inventarisasi utilitas / aset', 'lapangan', '05', true, 2, 'CSV PNEZD berkode, foto aset', 'Layer utilitas', 40, true, 'titik', '{masuk,qaqc,analisis,produk,tutup}', '{}', NULL, NULL, NULL);
INSERT INTO public.ref_job_type VALUES ('reduksi_data', 'RDU', 'Reduksi / rapikan data ukur (dikerjakan surveyor)', 'lapangan', '05', true, 2, 'CSV / DWG hasil rapikan', 'Data siap diperiksa Data Processing', 50, true, 'titik', '{masuk,qaqc,tutup}', '{terrain}', NULL, NULL, NULL);
INSERT INTO public.ref_job_type VALUES ('batas', 'BTS', 'Batas lahan / patok', 'lapangan', '06', true, 2, 'CSV patok, foto tiap patok', 'Poligon batas, register patok, luas', 60, true, 'titik', '{masuk,qaqc,analisis,produk,tutup}', '{}', NULL, NULL, NULL);
INSERT INTO public.ref_job_type VALUES ('volume', 'VOL', 'Volume / opname', 'lapangan', '14', true, 2, 'CSV permukaan ukur, acuan EG', 'Laporan volume galian / timbunan', 110, true, 'ha', '{siapkan,masuk,qaqc,terrain,analisis,tutup}', '{produk}', NULL, NULL, NULL);
INSERT INTO public.ref_job_type VALUES ('lainnya', 'LLP', 'Lainnya (lapangan)', 'lapangan', '05', false, 1, 'Foto / catatan', 'Laporan harian', 190, true, NULL, '{tutup}', '{masuk,produk}', NULL, NULL, NULL);
INSERT INTO public.ref_job_type VALUES ('olah_data', 'OLD', 'Pengolahan data survey', 'studio', '05', false, 2, 'Berkas mentah', 'Data hasil olah + QA/QC', 210, true, NULL, '{masuk,qaqc,tutup}', '{siapkan,terrain,analisis,produk}', NULL, NULL, NULL);
INSERT INTO public.ref_job_type VALUES ('drafting', 'GBR', 'Gambar / drafting CAD', 'studio', '10', false, 2, 'Titik hasil olah', 'DWG / DXF', 220, true, NULL, '{produk,tutup}', '{masuk}', NULL, NULL, NULL);
INSERT INTO public.ref_job_type VALUES ('studio_lainnya', 'LLS', 'Lainnya (studio)', 'studio', '05', false, 1, NULL, NULL, 290, true, NULL, '{tutup}', '{masuk,produk}', NULL, NULL, NULL);
INSERT INTO public.ref_job_type VALUES ('peta_layout', 'PTA', 'Peta & layout cetak', 'studio', '10', false, 2, 'Layer / DWG', 'PDF peta', 230, true, NULL, '{produk,tutup}', '{masuk}', NULL, NULL, NULL);
INSERT INTO public.ref_job_type VALUES ('analisis', 'ANS', 'Analisis spasial / volume', 'studio', '08', false, 3, 'Layer, surface', 'Laporan analisis, layer', 240, true, NULL, '{analisis,tutup}', '{masuk,qaqc,terrain,produk}', NULL, NULL, NULL);
INSERT INTO public.ref_job_type VALUES ('laporan', 'LAP', 'Laporan / berita acara', 'studio', '05', false, 1, 'Hasil olah', 'PDF / DOCX', 250, true, NULL, '{produk,tutup}', '{masuk}', NULL, NULL, NULL);
INSERT INTO public.ref_job_type VALUES ('update_database', 'DBS', 'Pemutakhiran database / register', 'studio', '02', false, 1, 'Data sumber', 'Register terbarui', 260, true, NULL, '{tutup}', '{produk}', NULL, NULL, NULL);


--
-- Data for Name: ref_job_bagian; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_job_bagian VALUES ('verifikasi', 'foto', 'opsional', 'Kondisi titik cek');
INSERT INTO public.ref_job_bagian VALUES ('verifikasi', 'berita_acara', 'wajib', 'Berita acara verifikasi');
INSERT INTO public.ref_job_bagian VALUES ('verifikasi', 'gambar', 'opsional', 'DWG acuan bertanda');
INSERT INTO public.ref_job_bagian VALUES ('verifikasi', 'raw', 'wajib', 'Titik cek');
INSERT INTO public.ref_job_bagian VALUES ('stake_out', 'foto', 'wajib', 'Patok terpasang');
INSERT INTO public.ref_job_bagian VALUES ('stake_out', 'berita_acara', 'wajib', 'Berita acara stake out');
INSERT INTO public.ref_job_bagian VALUES ('stake_out', 'gambar', 'opsional', 'Denah titik');
INSERT INTO public.ref_job_bagian VALUES ('bouwplank', 'foto', 'wajib', 'Bouwplank tiap unit');
INSERT INTO public.ref_job_bagian VALUES ('bouwplank', 'berita_acara', 'wajib', 'Berita acara bouwplank unit');
INSERT INTO public.ref_job_bagian VALUES ('bouwplank', 'gambar', 'opsional', 'Denah unit');
INSERT INTO public.ref_job_bagian VALUES ('bouwplank', 'raw', 'wajib', 'Titik dan elevasi bouwplank');
INSERT INTO public.ref_job_bagian VALUES ('as_built', 'foto', 'wajib', 'Kondisi terbangun');
INSERT INTO public.ref_job_bagian VALUES ('as_built', 'raw', 'wajib', 'Titik as-built');
INSERT INTO public.ref_job_bagian VALUES ('topografi', 'foto', 'wajib', 'BM, alat berdiri, kondisi lahan');
INSERT INTO public.ref_job_bagian VALUES ('topografi', 'raw', 'wajib', 'Titik ukur PNEZD dan BM yang diikat');
INSERT INTO public.ref_job_bagian VALUES ('bm_kontrol', 'foto', 'wajib', 'Foto BM dekat dan jauh');
INSERT INTO public.ref_job_bagian VALUES ('bm_kontrol', 'gambar', 'tidak', NULL);
INSERT INTO public.ref_job_bagian VALUES ('bm_kontrol', 'raw', 'wajib', 'Data statik atau RTK');
INSERT INTO public.ref_job_bagian VALUES ('drone', 'foto', 'opsional', 'Titik GCP dan lokasi terbang');
INSERT INTO public.ref_job_bagian VALUES ('utilitas', 'foto', 'wajib', 'Foto tiap aset');
INSERT INTO public.ref_job_bagian VALUES ('utilitas', 'gambar', 'opsional', 'DWG jaringan');
INSERT INTO public.ref_job_bagian VALUES ('utilitas', 'raw', 'wajib', 'Titik ukur berkode');
INSERT INTO public.ref_job_bagian VALUES ('reduksi_data', 'foto', 'tidak', NULL);
INSERT INTO public.ref_job_bagian VALUES ('reduksi_data', 'berita_acara', 'tidak', NULL);
INSERT INTO public.ref_job_bagian VALUES ('reduksi_data', 'gambar', 'opsional', 'DWG hasil rapikan');
INSERT INTO public.ref_job_bagian VALUES ('reduksi_data', 'raw', 'wajib', 'Hasil rapikan');
INSERT INTO public.ref_job_bagian VALUES ('batas', 'foto', 'wajib', 'Foto tiap patok');
INSERT INTO public.ref_job_bagian VALUES ('batas', 'berita_acara', 'wajib', 'Validasi Landbank bersama LAC');
INSERT INTO public.ref_job_bagian VALUES ('batas', 'raw', 'wajib', 'Titik patok');
INSERT INTO public.ref_job_bagian VALUES ('volume', 'foto', 'wajib', 'Kondisi galian atau timbunan');
INSERT INTO public.ref_job_bagian VALUES ('volume', 'berita_acara', 'wajib', 'Joint Opname Grading');
INSERT INTO public.ref_job_bagian VALUES ('volume', 'raw', 'wajib', 'Titik permukaan terukur');
INSERT INTO public.ref_job_bagian VALUES ('lainnya', 'foto', 'opsional', NULL);
INSERT INTO public.ref_job_bagian VALUES ('lainnya', 'gambar', 'opsional', NULL);
INSERT INTO public.ref_job_bagian VALUES ('lainnya', 'raw', 'opsional', NULL);
INSERT INTO public.ref_job_bagian VALUES ('drone', 'gambar', 'opsional', 'Garis batas area terbang (DWG, DXF atau SHP)');
INSERT INTO public.ref_job_bagian VALUES ('drone', 'raw', 'wajib', 'Titik GCP (CSV). Folder foto drone diserahkan langsung ke Data Processing');
INSERT INTO public.ref_job_bagian VALUES ('batas', 'gambar', 'opsional', 'DWG, DXF atau SHP batas');
INSERT INTO public.ref_job_bagian VALUES ('volume', 'gambar', 'opsional', 'Surface EG/FG (DWG)');
INSERT INTO public.ref_job_bagian VALUES ('as_built', 'berita_acara', 'wajib', 'Berita acara pekerjaan');
INSERT INTO public.ref_job_bagian VALUES ('topografi', 'berita_acara', 'wajib', 'Berita acara pekerjaan');
INSERT INTO public.ref_job_bagian VALUES ('bm_kontrol', 'berita_acara', 'wajib', 'Deskripsi BM');
INSERT INTO public.ref_job_bagian VALUES ('drone', 'berita_acara', 'wajib', 'Berita acara pekerjaan');
INSERT INTO public.ref_job_bagian VALUES ('utilitas', 'berita_acara', 'wajib', 'Berita acara pekerjaan');
INSERT INTO public.ref_job_bagian VALUES ('lainnya', 'berita_acara', 'wajib', 'Berita acara pekerjaan');
INSERT INTO public.ref_job_bagian VALUES ('topografi', 'gambar', 'opsional', 'Sketsa atau gambar lapangan bila ada. Kontur dan peta dibuat Data Processing');
INSERT INTO public.ref_job_bagian VALUES ('as_built', 'gambar', 'opsional', 'Gambar as-built bila sudah ada. Peta dibuat Data Processing');
INSERT INTO public.ref_job_bagian VALUES ('stake_out', 'raw', 'wajib', 'Hasil stake out');


--
-- Data for Name: ref_job_opsi; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_job_opsi VALUES ('c1a4d9ac-e421-4e29-8992-f0fd4ffc5806', 'type', 'SM', 'Survey Measurement', 1, true, 'ukur', NULL, NULL, NULL, NULL, '2026-12-31 14:13:22.536349+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('f2205c13-5b2a-4647-a4e8-1eb09e2bbec5', 'type', 'SO', 'Stakeout Measurement', 2, true, 'stakeout', NULL, NULL, NULL, NULL, '2026-12-31 14:13:22.536349+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('eef984cd-8de5-4d8e-8ca5-44a5c04b00ce', 'object', 'LBD', 'Land Boundary', 1, true, NULL, 'batas', 'stake_out', NULL, NULL, '2026-12-31 14:13:22.536349+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('cf25cd98-076f-4e50-99ca-bfdd14bbd8c3', 'object', 'SBP', 'Siteplan / Sellable Boundary Plan', 2, true, NULL, 'verifikasi', 'stake_out', NULL, NULL, '2026-12-31 14:13:22.536349+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('73cec622-db82-45e5-ae76-341e000f4099', 'object', 'MC0', 'MC(0)', 3, true, NULL, 'topografi', 'stake_out', NULL, NULL, '2026-12-31 14:13:22.536349+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('ca9ec27e-6bcb-4c09-ab1c-de2201aa5710', 'object', 'MCO', 'MC (Opname)', 4, true, NULL, 'volume', 'stake_out', NULL, NULL, '2026-12-31 14:13:22.536349+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('fefcf89e-4faf-424a-a271-324f4aed09c0', 'object', 'ASB', 'As Built', 5, true, NULL, 'as_built', 'stake_out', NULL, NULL, '2026-12-31 14:13:22.536349+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('0c516d9d-ed2b-4723-aea0-d8559760a3fa', 'object', 'BWP', 'Bouwplank', 6, true, NULL, 'bouwplank', 'bouwplank', NULL, NULL, '2026-12-31 14:13:22.536349+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('924e2d83-239e-4e0f-9ff8-4f9776a35d09', 'object', 'UTL', 'Utilitas', 7, true, NULL, 'utilitas', 'stake_out', NULL, NULL, '2026-12-31 14:13:22.536349+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('907da126-d2c4-4ab0-b3d8-d52ecc71f324', 'object', 'IRD', 'Internal Road', 8, true, NULL, 'topografi', 'stake_out', NULL, NULL, '2026-12-31 14:13:22.536349+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('ece7040b-f0b5-4427-ad69-d5b786d5508b', 'object', 'RKL', 'Rekonsiliasi Landbank', 9, true, NULL, 'batas', 'stake_out', NULL, NULL, '2026-12-31 14:13:22.6439+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('904fd19f-6087-4d0f-9061-ced77a94bb80', 'object', 'TPO', 'Topografi Original', 10, true, NULL, 'topografi', 'stake_out', NULL, NULL, '2026-12-31 14:13:22.6439+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('ca63fcd5-afe0-429a-9066-188d49acfaf5', 'object', 'IEX', 'Infrastruktur Existing', 11, true, NULL, 'utilitas', 'stake_out', NULL, NULL, '2026-12-31 14:13:22.6439+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('25107fc0-b1cb-4adb-a2bf-7c63e8c25519', 'object', 'STR', 'Serah Terima Lahan Residensial / Microcell', 12, true, NULL, 'as_built', 'stake_out', NULL, NULL, '2026-12-31 14:13:22.6439+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('e5d49d12-c157-4091-8b92-b5eca7507544', 'object', 'STM', 'Serah Terima Lahan Macro Grading', 13, true, NULL, 'volume', 'stake_out', NULL, NULL, '2026-12-31 14:13:22.6439+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('f71719ea-95fa-43dc-a853-6c40f193f216', 'klasifikasi', 'TOP', 'Topographic Survey', 2, true, NULL, NULL, NULL, NULL, NULL, '2026-12-31 14:13:22.536349+00', 2);
INSERT INTO public.ref_job_opsi VALUES ('a4c9dac2-d826-4e9e-8d36-6276773ae3ae', 'klasifikasi', 'ENG', 'Engineering & Infrastructure', 4, true, NULL, NULL, NULL, NULL, NULL, '2026-12-31 14:13:22.536349+00', 3);
INSERT INTO public.ref_job_opsi VALUES ('a0a496c3-5bd0-49d0-9ba1-38aaf784e76e', 'klasifikasi', 'LAC', 'Land Acquisition / Landbank', 1, true, NULL, NULL, NULL, NULL, NULL, '2026-12-31 14:13:22.536349+00', 1);
INSERT INTO public.ref_job_opsi VALUES ('6d0a0989-88a8-4243-98d6-92005cccdeb9', 'klasifikasi', 'MPL', 'Masterplanning Support', 3, true, NULL, NULL, NULL, NULL, NULL, '2026-12-31 14:13:22.536349+00', 1);
INSERT INTO public.ref_job_opsi VALUES ('fa01b91c-c9d4-464b-b5a4-42ac154a055f', 'klasifikasi', 'PROJ', 'Construction Monitoring', 5, true, NULL, NULL, NULL, NULL, NULL, '2026-12-31 14:13:22.536349+00', 4);
INSERT INTO public.ref_job_opsi VALUES ('d8fea732-75b1-4543-84f7-9389be6e80a7', 'klasifikasi', 'DBS', 'Survey Database', 6, true, NULL, NULL, NULL, NULL, NULL, '2026-12-31 14:13:22.536349+00', 2);
INSERT INTO public.ref_job_opsi VALUES ('bf04859a-0fc4-47d2-9f4c-32f671bd4baa', 'klasifikasi', 'ORIG', 'Topography Original', 2, true, NULL, NULL, NULL, 'Area yang belum punya data lapangan atau pemutakhiran topografi; dasar untuk masterplanning dan engineering sesudahnya. Bukan untuk MC(0) atau opname pada fase konstruksi.', NULL, '2026-12-31 14:13:24.447971+00', 2);
INSERT INTO public.ref_job_opsi VALUES ('0d75a976-f11e-4cf9-a051-41229030a813', 'object', 'PCG', 'Titik Pancang', 14, true, NULL, 'as_built', 'stake_out', NULL, NULL, '2026-12-31 14:13:25.39285+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('ff13be76-d8d9-4883-adfe-9b48bbea10fc', 'object', 'SLF', 'Pile Cap dan Sloof', 15, true, NULL, 'as_built', 'stake_out', NULL, NULL, '2026-12-31 14:13:25.39285+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('5d0b4b97-a631-4c8b-be49-9a0e93422444', 'object', 'KLM', 'Kolom dan Dinding', 16, true, NULL, 'as_built', 'stake_out', NULL, NULL, '2026-12-31 14:13:25.39285+00', NULL);
INSERT INTO public.ref_job_opsi VALUES ('c51f3fdc-7d65-436a-88e6-95f3cd84fff3', 'object', 'PLT', 'Peil Lantai', 17, true, NULL, 'as_built', 'stake_out', NULL, NULL, '2026-12-31 14:13:25.39285+00', NULL);


--
-- Data for Name: ref_job_status; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_job_status VALUES ('00', 'Request', 'Permintaan masuk, belum dijadwalkan', 'Admin data / pemohon', 0);
INSERT INTO public.ref_job_status VALUES ('10', 'Terjadwal', 'Baseline jadwal dan PIC disetujui', 'Section Head', 0);
INSERT INTO public.ref_job_status VALUES ('20', 'Persiapan', 'Data awal, izin akses, alat, rencana ukur', 'PIC (SVY)', 0.1);
INSERT INTO public.ref_job_status VALUES ('30', 'Akuisisi', 'Pengukuran lapangan berjalan', 'PIC (SVY)', 0.45);
INSERT INTO public.ref_job_status VALUES ('40', 'Pengolahan', 'Data processing dan drafting', 'DP', 0.7);
INSERT INTO public.ref_job_status VALUES ('50', 'QA/QC', 'Pemeriksaan teknis', 'DP lalu SH', 0.8);
INSERT INTO public.ref_job_status VALUES ('60', 'Approval', 'Menunggu persetujuan atasan/pemohon', 'Section Head', 0.95);
INSERT INTO public.ref_job_status VALUES ('70', 'Selesai', 'Deliverable disetujui dan diserahkan', 'Section Head', 1);
INSERT INTO public.ref_job_status VALUES ('80', 'Closed', 'Dipublikasi ke portal, arsip lengkap', 'Admin data (DP)', 1);
INSERT INTO public.ref_job_status VALUES ('90', 'Hold', 'Tertunda, wajib isi alasan di log isu', 'PIC', NULL);
INSERT INTO public.ref_job_status VALUES ('99', 'Batal', 'Dibatalkan, wajib isi alasan', 'Section Head', NULL);


--
-- Data for Name: ref_job_syarat; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_job_syarat VALUES ('*', 'ukur', 'input', 'gambar', 'Gambar rencana', false, NULL, 2, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('*', 'ukur', 'input', 'titik', 'Titik rencana', false, NULL, 3, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('*', 'ukur', 'input', 'existing', 'Data existing', false, NULL, 4, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('*', 'ukur', 'input', 'spesifikasi', 'Spesifikasi', false, NULL, 5, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('*', 'stakeout', 'input', 'gambar', 'Gambar rencana', false, NULL, 2, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('*', 'stakeout', 'input', 'existing', 'Data existing', false, NULL, 4, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('*', 'stakeout', 'input', 'spesifikasi', 'Spesifikasi', false, NULL, 5, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('MC0', 'ukur', 'input', 'existing', 'Data existing', false, 'Topografi original', 4, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('*', 'ukur', 'hasil', 'peta', 'Peta hasil', true, 'DWG, DXF atau PDF', 1, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('LBD', 'ukur', 'hasil', 'peta', 'Peta situasi batas', true, 'DWG atau PDF', 1, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('LBD', 'stakeout', 'hasil', 'peta', 'Peta as-built batas', true, 'DWG atau PDF', 1, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('RKL', 'ukur', 'hasil', 'peta', 'Peta rekonsiliasi', true, 'DWG atau PDF', 1, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('TPO', 'ukur', 'hasil', 'peta', 'Peta topografi', true, 'DWG atau PDF', 1, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('SBP', 'ukur', 'hasil', 'peta', 'Peta overlay site plan', true, 'DWG atau PDF', 1, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('IEX', 'ukur', 'hasil', 'data', 'Data jalan, drainase dan utilitas', true, 'CSV atau SHP', 1, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('IEX', 'ukur', 'hasil', 'peta', 'Peta kondisi existing', true, 'DWG atau PDF', 2, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('STR', 'ukur', 'hasil', 'peta', 'Peta situasi aktual', true, 'DWG atau PDF', 1, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('ASB', 'ukur', 'hasil', 'peta', 'Peta as-built', true, 'DWG atau PDF', 1, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('UTL', 'ukur', 'hasil', 'peta', 'Peta utilitas', true, 'DWG atau PDF', 1, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('UTL', 'ukur', 'hasil', 'data', 'Data utilitas', true, 'CSV atau SHP', 2, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('*', 'ukur', 'input', 'batas', 'Batas area', false, 'Boundary atau area of interest', 1, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('*', 'stakeout', 'input', 'batas', 'Batas area', false, 'Boundary atau area of interest', 1, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('*', 'stakeout', 'hasil', 'data', 'Daftar koordinat terpasang', true, 'Dari titik ukur yang lolos QA/QC', 1, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('LBD', 'ukur', 'input', 'batas', 'Batas area', false, 'Delineasi lahan dari LAC', 1, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('LBD', 'ukur', 'input', 'existing', 'Data existing', false, 'Sertifikat, peta bidang atau peta lama', 4, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('RKL', 'ukur', 'input', 'batas', 'Batas area', false, 'Batas landbank dari database', 1, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('RKL', 'ukur', 'input', 'titik', 'Titik rencana', false, 'Koordinat patok menurut data landbank', 3, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('RKL', 'ukur', 'input', 'existing', 'Data existing', false, 'Data landbank dan hasil ukur sebelumnya', 4, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('TPO', 'ukur', 'input', 'spesifikasi', 'Spesifikasi', false, 'Interval kontur dan skala', 5, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('SBP', 'ukur', 'input', 'gambar', 'Gambar rencana', false, 'Site plan yang diverifikasi', 2, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('SBP', 'ukur', 'input', 'spesifikasi', 'Spesifikasi', false, 'Area prioritas verifikasi', 5, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('IEX', 'ukur', 'input', 'existing', 'Data existing', false, 'Peta infrastruktur terakhir', 4, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('IEX', 'ukur', 'input', 'spesifikasi', 'Spesifikasi', false, 'Daftar yang diperbarui', 5, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('MCO', 'ukur', 'input', 'gambar', 'Gambar rencana', false, 'Grading plan', 2, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('MCO', 'ukur', 'input', 'existing', 'Data existing', false, 'Surface acuan: MC(0) atau opname sebelumnya', 4, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('STR', 'ukur', 'input', 'gambar', 'Gambar rencana', false, 'Site plan kavling', 2, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('STR', 'ukur', 'input', 'titik', 'Titik rencana', false, 'Koordinat batas kavling', 3, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('STM', 'ukur', 'input', 'gambar', 'Gambar rencana', false, 'Grading plan', 2, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('STM', 'ukur', 'input', 'existing', 'Data existing', false, 'Surface desain (LandXML atau DWG)', 4, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('ASB', 'ukur', 'input', 'gambar', 'Gambar rencana', false, 'Gambar kerja', 2, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('BWP', 'ukur', 'input', 'gambar', 'Gambar rencana', false, 'Denah unit', 2, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('BWP', 'stakeout', 'input', 'gambar', 'Gambar rencana', false, 'Denah unit', 2, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('IRD', 'ukur', 'input', 'spesifikasi', 'Spesifikasi', false, 'Interval potongan melintang dan lebar koridor', 5, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('IRD', 'ukur', 'hasil', 'peta', 'Peta situasi jalan', true, 'DXF, DWG atau PDF', 1, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('IRD', 'ukur', 'hasil', 'data', 'Centerline dan potongan terukur', true, 'CSV atau LandXML', 2, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('IRD', 'stakeout', 'input', 'titik', 'Titik rencana centerline', true, 'Centerline yang disetujui: CSV P,N,E,Z,D per interval stasiun', 3, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('IRD', 'stakeout', 'input', 'gambar', 'Gambar rencana', false, 'DXF atau PDF', 2, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('IRD', 'stakeout', 'hasil', 'selisih', 'Selisih rencana terhadap terpasang', true, 'Titik rencana dipasangkan dengan titik terpasang menurut nomor', 2, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('UTL', 'ukur', 'input', 'spesifikasi', 'Spesifikasi', false, 'Daftar jenis utilitas yang diukur', 5, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('UTL', 'ukur', 'input', 'existing', 'Data existing', false, 'Peta utilitas terakhir bila ada', 4, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('STR', 'stakeout', 'input', 'titik', 'Titik rencana batas area kerja', true, 'CSV P,N,E,Z,D yang disetujui', 3, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('STR', 'stakeout', 'hasil', 'selisih', 'Selisih rencana terhadap terpasang', true, 'Titik rencana dipasangkan dengan titik terpasang menurut nomor', 2, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('STR', 'stakeout', 'hasil', 'peta', 'Peta serah terima', true, 'DXF, DWG atau PDF', 3, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('STR', 'stakeout', 'hasil', 'ba', 'Berita acara serah terima bertanda tangan penerima', true, 'PDF bertanda tangan', 4, false, 'lapangan');
INSERT INTO public.ref_job_syarat VALUES ('STR', 'stakeout', 'hasil', 'kontrol', 'Daftar titik kontrol yang diserahkan', true, 'BM dan CP yang dipakai kontraktor', 5, false, 'pilih');
INSERT INTO public.ref_job_syarat VALUES ('STM', 'stakeout', 'input', 'titik', 'Titik rencana batas area kerja', true, 'CSV P,N,E,Z,D yang disetujui', 3, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('RKL', 'ukur', 'hasil', 'dispute', 'Selisih luas terhadap landbank', true, 'Dihitung LGIP', 2, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('RKL', 'ukur', 'hasil', 'landbank', 'Data landbank terkini', true, 'Perbarui dari poligon hasil ukur, atau unggah CSV/SHP', 3, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('TPO', 'ukur', 'hasil', 'kontur', 'Kontur', true, 'Dari surface atau gambar Topography', 2, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('TPO', 'ukur', 'hasil', 'dtm', 'DTM', true, 'Surface server atau LandXML', 3, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('SBP', 'ukur', 'hasil', 'dispute', 'Luas area dispute', true, 'Dihitung LGIP', 2, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('MC0', 'ukur', 'hasil', 'kontur', 'Kontur', true, 'Dari surface atau gambar Topography', 1, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('MC0', 'ukur', 'hasil', 'dtm', 'DTM', true, 'Surface server atau LandXML', 2, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('MC0', 'ukur', 'hasil', 'isu', 'Analisis isu lapangan', true, 'Tanggapan untuk tiap isu dari PIC', 3, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('STM', 'stakeout', 'hasil', 'selisih', 'Selisih rencana terhadap terpasang', true, 'Titik rencana dipasangkan dengan titik terpasang menurut nomor', 2, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('STM', 'stakeout', 'hasil', 'peta', 'Peta serah terima', true, 'DXF, DWG atau PDF', 3, false, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('STM', 'stakeout', 'hasil', 'ba', 'Berita acara serah terima bertanda tangan penerima', true, 'PDF bertanda tangan', 4, false, 'lapangan');
INSERT INTO public.ref_job_syarat VALUES ('STM', 'stakeout', 'hasil', 'kontrol', 'Daftar titik kontrol yang diserahkan', true, 'BM dan CP yang dipakai kontraktor', 5, false, 'pilih');
INSERT INTO public.ref_job_syarat VALUES ('*', 'stakeout', 'hasil', 'selisih', 'Selisih rencana terhadap terpasang', true, 'Titik rencana dipasangkan dengan titik terpasang menurut nomor', 2, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('LBD', 'stakeout', 'hasil', 'selisih', 'Selisih rencana terhadap terpasang', true, 'Titik rencana dipasangkan dengan titik terpasang menurut nomor', 3, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('LBD', 'stakeout', 'input', 'titik', 'Titik rencana patok batas', true, 'CSV P,N,E,Z,D yang disetujui', 3, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('LBD', 'ukur', 'hasil', 'batas_draf', 'Usulan batas blok (draf)', false, 'Poligon patok terukur, kelas B, disahkan di Batas blok', 3, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('BWP', 'stakeout', 'hasil', 'selisih', 'Selisih rencana terhadap terpasang', false, 'Dihitung bila titik rencana ada', 2, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('BWP', 'stakeout', 'input', 'titik', 'Titik rencana', false, 'Koordinat yang disetujui (CSV P,N,E,Z,D)', 3, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('TPO', 'ukur', 'input', 'batas', 'Batas area', false, 'KML, SHP, DXF, atau batas proyek yang berlaku', 1, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('*', 'stakeout', 'input', 'titik', 'Titik rencana', true, 'Koordinat yang disetujui (CSV P,N,E,Z,D)', 3, true, 'unggah');
INSERT INTO public.ref_job_syarat VALUES ('BWP', 'stakeout', 'hasil', 'data', 'Daftar titik dan elevasi bouwplank', true, 'Dari titik ukur yang lolos QA/QC', 1, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('BWP', 'ukur', 'hasil', 'data', 'Daftar titik dan elevasi bouwplank', true, 'Dari titik ukur yang lolos QA/QC', 1, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('IRD', 'stakeout', 'hasil', 'data', 'Daftar koordinat patok centerline terpasang', true, 'Dari titik ukur yang lolos QA/QC', 1, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('LBD', 'stakeout', 'hasil', 'data', 'Daftar koordinat terpasang', true, 'Dari titik ukur yang lolos QA/QC', 2, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('LBD', 'ukur', 'hasil', 'data', 'Daftar koordinat patok', true, 'Dari titik berkode patok (pbe, pbn, pbr, pbk, bt); unggah CSV hanya bila tidak ada', 2, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('STM', 'stakeout', 'hasil', 'data', 'Daftar koordinat terpasang', true, 'Dari titik ukur yang lolos QA/QC', 1, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('STR', 'stakeout', 'hasil', 'data', 'Daftar koordinat terpasang', true, 'Dari titik ukur yang lolos QA/QC', 1, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('MCO', 'ukur', 'hasil', 'kontur', 'Peta kontur dan elevasi', true, 'Dari surface atau gambar Topography', 1, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('MCO', 'ukur', 'hasil', 'volume', 'Volume cut & fill', true, 'Hitungan surface atau gambar Opname Volume', 2, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('STM', 'ukur', 'hasil', 'kontur', 'Peta kontur aktual', true, 'Dari surface atau gambar Topography', 1, false, 'hitung');
INSERT INTO public.ref_job_syarat VALUES ('STM', 'ukur', 'hasil', 'volume', 'Selisih terhadap surface desain', true, 'Bandingkan surface aktual dan desain', 2, false, 'hitung');


--
-- Data for Name: ref_kelas_batas; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_kelas_batas VALUES ('A', 'Terukur dan disahkan', 'Sudut batas diukur GNSS atau total station terikat titik kontrol, dan ada berita acara penetapan batas', 0.05, 1, true);
INSERT INTO public.ref_kelas_batas VALUES ('B', 'Terukur', 'Sudut batas diukur GNSS atau total station terikat titik kontrol, belum ada berita acara batas', 0.10, 2, true);
INSERT INTO public.ref_kelas_batas VALUES ('C', 'Dari foto udara', 'Digitasi di atas orthofoto hasil ukur sendiri', 0.50, 3, true);
INSERT INTO public.ref_kelas_batas VALUES ('D', 'Indikatif', 'Digitasi dari peta, gambar rencana, sertipikat, atau BHUMI; belum diukur di lapangan', 5.00, 4, true);
INSERT INTO public.ref_kelas_batas VALUES ('S', 'Sintetis', 'Data contoh buatan untuk menguji alur; bukan hasil ukur dan tidak boleh dipakai untuk keputusan', NULL, 9, true);


--
-- Data for Name: ref_klas_blok; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_klas_blok VALUES ('EX-01', 'Existing Cluster', 'Existing Area', 1, true);
INSERT INTO public.ref_klas_blok VALUES ('EX-02', 'Cluster Infill / Remaining Lots', 'Existing Area', 2, true);
INSERT INTO public.ref_klas_blok VALUES ('EX-03', 'Cluster Expansion Area', 'Existing Area', 3, true);
INSERT INTO public.ref_klas_blok VALUES ('EX-04', 'Existing Estate Facility', 'Existing Area', 4, true);
INSERT INTO public.ref_klas_blok VALUES ('LB-01', 'Undeveloped Landbank', 'Landbank Area', 5, true);
INSERT INTO public.ref_klas_blok VALUES ('LB-02', 'Landbank Reserved', 'Landbank Area', 6, true);
INSERT INTO public.ref_klas_blok VALUES ('LB-03', 'Landbank Under Planning', 'Landbank Area', 7, true);
INSERT INTO public.ref_klas_blok VALUES ('LB-04', 'Landbank Expansion Reserve', 'Landbank Area', 8, true);
INSERT INTO public.ref_klas_blok VALUES ('FD-01', 'Planned Residential', 'Future Development Area', 9, true);
INSERT INTO public.ref_klas_blok VALUES ('FD-02', 'Planned Commercial', 'Future Development Area', 10, true);
INSERT INTO public.ref_klas_blok VALUES ('FD-03', 'Planned Mixed Use', 'Future Development Area', 11, true);
INSERT INTO public.ref_klas_blok VALUES ('FD-04', 'Planned Facility', 'Future Development Area', 12, true);
INSERT INTO public.ref_klas_blok VALUES ('FD-05', 'Planned Infrastructure', 'Future Development Area', 13, true);
INSERT INTO public.ref_klas_blok VALUES ('AD', 'Active Development Project', 'Active Development Project', 14, true);


--
-- Data for Name: ref_libur; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_libur VALUES ('2026-12-25', 'Hari Raya Natal', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-01-01', 'Tahun Baru 2027', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-01-05', 'Isra Mikraj 1448 H', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-02-06', 'Tahun Baru Imlek 2578', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-03-08', 'Hari Suci Nyepi', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-03-10', 'Idulfitri 1448 H', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-03-11', 'Idulfitri 1448 H, hari kedua', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-03-26', 'Wafat Yesus Kristus', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-03-28', 'Paskah', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-05-01', 'Hari Buruh Internasional', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-05-06', 'Kenaikan Yesus Kristus', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-05-17', 'Iduladha 1448 H', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-05-20', 'Hari Raya Waisak 2571', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-06-01', 'Hari Lahir Pancasila', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-06-06', 'Tahun Baru Islam 1449 H', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-08-15', 'Maulid Nabi Muhammad SAW', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-08-17', 'Hari Kemerdekaan', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-12-25', 'Hari Raya Natal', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-12-26', 'Isra Mikraj 1449 H', 'nasional', true, NULL, '2026-12-31 14:13:23.222739+00');
INSERT INTO public.ref_libur VALUES ('2027-02-05', 'Cuti bersama Imlek', 'cuti_bersama', true, NULL, '2026-12-31 14:13:23.360148+00');
INSERT INTO public.ref_libur VALUES ('2027-03-09', 'Cuti bersama Idulfitri', 'cuti_bersama', true, NULL, '2026-12-31 14:13:23.360148+00');
INSERT INTO public.ref_libur VALUES ('2027-03-12', 'Cuti bersama Idulfitri', 'cuti_bersama', true, NULL, '2026-12-31 14:13:23.360148+00');
INSERT INTO public.ref_libur VALUES ('2027-03-15', 'Cuti bersama Idulfitri', 'cuti_bersama', true, NULL, '2026-12-31 14:13:23.360148+00');
INSERT INTO public.ref_libur VALUES ('2027-03-25', 'Cuti bersama Wafat Yesus Kristus', 'cuti_bersama', true, NULL, '2026-12-31 14:13:23.360148+00');
INSERT INTO public.ref_libur VALUES ('2027-05-18', 'Cuti bersama Iduladha', 'cuti_bersama', true, NULL, '2026-12-31 14:13:23.360148+00');
INSERT INTO public.ref_libur VALUES ('2027-05-19', 'Cuti bersama Waisak', 'cuti_bersama', true, NULL, '2026-12-31 14:13:23.360148+00');
INSERT INTO public.ref_libur VALUES ('2027-12-24', 'Cuti bersama Natal', 'cuti_bersama', true, NULL, '2026-12-31 14:13:23.360148+00');


--
-- Data for Name: ref_param_olah; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_param_olah VALUES ('ingest', 'source_epsg', 'bulat', 'kode EPSG', false, NULL, NULL, NULL, NULL, 'Sistem koordinat berkas masukan bila berbeda dari proyek', 1, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('ingest', 'has_header', 'ya_tidak', NULL, false, 'true', NULL, NULL, NULL, 'Baris pertama berkas adalah judul kolom', 2, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('ingest', 'ground_only', 'ya_tidak', NULL, false, 'true', NULL, NULL, NULL, 'LAS/LAZ: hanya titik berkelas tanah', 3, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('ingest', 'thin_cell', 'bilangan', 'm', false, '2.0', 0.1, 50, NULL, 'LAS/LAZ: ukuran sel penjarangan titik', 4, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('ingest', 'max_points', 'bulat', 'titik', false, '300000', 1000, 2000000, NULL, 'LAS/LAZ: jumlah titik paling banyak yang diambil', 5, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('layer_import', 'name', 'teks', NULL, false, NULL, NULL, NULL, NULL, 'Nama layer hasil impor', 6, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('layer_import', 'category', 'teks', NULL, false, '"lainnya"', NULL, NULL, NULL, 'Kategori layer', 7, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('layer_import', 'source_epsg', 'bulat', 'kode EPSG', false, NULL, NULL, NULL, NULL, 'Sistem koordinat berkas', 8, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('layer_import', 'name_field', 'teks', NULL, false, NULL, NULL, NULL, NULL, 'Kolom atribut yang dipakai sebagai nama fitur', 9, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('layer_import', 'category_field', 'teks', NULL, false, NULL, NULL, NULL, NULL, 'Kolom atribut yang dipakai sebagai kategori fitur', 10, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('transform', 'source_epsg', 'bulat', 'kode EPSG', false, NULL, NULL, NULL, NULL, 'Sistem koordinat asal', 11, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('transform', 'geoid', 'objek', NULL, false, NULL, NULL, NULL, NULL, 'Model geoid dan arah koreksi tinggi', 12, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('transform', 'vertical_datum_out', 'teks', NULL, false, NULL, NULL, NULL, NULL, 'Nama datum tinggi hasil', 13, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'name', 'teks', NULL, false, NULL, NULL, NULL, NULL, 'Nama permukaan', 14, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'kind', 'pilihan', NULL, false, '"EG"', NULL, NULL, '["EG", "FG", "DSM", "LIDAR", "IMPORT"]', 'Jenis permukaan', 15, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'sop', 'ya_tidak', NULL, false, 'true', NULL, NULL, NULL, 'Hanya titik yang masuk permukaan menurut standar kode MPD-SVY-STD-01', 16, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'exclude_codes', 'daftar', NULL, false, NULL, NULL, NULL, NULL, 'Kode titik yang dikeluarkan dari permukaan', 17, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'boundary', 'pilihan_objek', NULL, false, '"project"', NULL, NULL, '["project", "none", "hull"]', 'Batas permukaan', 18, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'max_edge', 'bilangan', 'm', false, NULL, 1, 1000, NULL, 'Panjang sisi segitiga paling besar', 20, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'include_points', 'ya_tidak', NULL, false, 'true', NULL, NULL, NULL, 'Titik ikut disimpan bersama permukaan', 21, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'breakline_layer_id', 'pengenal', NULL, false, NULL, NULL, NULL, NULL, 'Layer breakline yang dipakai', 22, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'breakline_file_ids', 'daftar', NULL, false, NULL, NULL, NULL, NULL, 'Berkas breakline yang dipakai', 23, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'cell', 'bilangan', 'm', false, NULL, 0.1, 50, NULL, 'Ukuran sel grid DTM', 24, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'contour_minor', 'bilangan', 'm', false, '0.5', 0.05, 10, NULL, 'Interval kontur minor', 25, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'contour_major', 'bilangan', 'm', false, '2.5', 0.25, 50, NULL, 'Interval kontur mayor', 26, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'tpi_radius', 'bilangan', 'm', false, '25', 5, 500, NULL, 'Jari-jari analisa bentuk lahan', 27, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'suitability.s1_max_slope', 'bilangan', '%', false, '8', 0, 100, NULL, 'Batas lereng kelas kesesuaian 1', 28, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'suitability.s2_max_slope', 'bilangan', '%', false, '15', 0, 100, NULL, 'Batas lereng kelas kesesuaian 2', 29, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'suitability.s3_max_slope', 'bilangan', '%', false, '25', 0, 100, NULL, 'Batas lereng kelas kesesuaian 3', 30, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'suitability.flood_elevation', 'bilangan', 'm', false, NULL, NULL, NULL, NULL, 'Elevasi banjir acuan', 31, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'anomaly_k', 'bilangan', NULL, false, '4', 2, 10, NULL, 'Pengali simpangan untuk mendeteksi titik janggal', 32, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'steep_pct', 'bilangan', '%', false, '100', 10, 1000, NULL, 'Lereng segitiga yang ditandai curam', 34, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'dxf_max_faces', 'bulat', 'segitiga', false, '60000', 1000, 500000, NULL, 'Jumlah segitiga paling banyak di DXF', 35, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('surface_compare', 'base_surface_id', 'pengenal', NULL, true, NULL, NULL, NULL, NULL, 'Permukaan dasar', 36, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('surface_compare', 'compare_surface_id', 'pengenal', NULL, false, NULL, NULL, NULL, NULL, 'Permukaan pembanding', 37, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('surface_compare', 'design_elevation', 'bilangan', 'm', false, NULL, NULL, NULL, NULL, 'Elevasi rencana datar sebagai pembanding', 38, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('surface_compare', 'boundary', 'pilihan_objek', NULL, false, '"project"', NULL, NULL, '["project", "none", "hull"]', 'Batas hitungan', 39, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('surface_compare', 'cell', 'bilangan', 'm', false, '0.5', 0.1, 10, NULL, 'Ukuran sel hitungan volume', 40, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('surface_compare', 'change_threshold', 'bilangan', 'm', false, '0.1', 0.01, 5, NULL, 'Beda tinggi terkecil yang dihitung sebagai perubahan', 41, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('surface_compare', 'name', 'teks', NULL, false, NULL, NULL, NULL, NULL, 'Nama hasil banding', 42, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_export', 'surface_id', 'pengenal', NULL, true, NULL, NULL, NULL, NULL, 'Permukaan yang diekspor', 43, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_export', 'point_file_ids', 'daftar', NULL, false, NULL, NULL, NULL, NULL, 'Berkas titik yang ikut diekspor', 44, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_export', 'create_deliverable', 'ya_tidak', NULL, false, 'true', NULL, NULL, NULL, 'Buat catatan produk untuk kiriman ke Civil 3D', 45, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_export', 'title', 'teks', NULL, false, NULL, NULL, NULL, NULL, 'Judul produk', 46, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_export', 'due_date', 'tanggal', NULL, false, NULL, NULL, NULL, NULL, 'Tenggat desain', 47, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_import', 'surface_name', 'teks', NULL, false, NULL, NULL, NULL, NULL, 'Nama surface di dalam berkas LandXML', 48, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_import', 'kind', 'pilihan', NULL, false, '"FG"', NULL, NULL, '["EG", "FG", "DSM", "LIDAR", "IMPORT"]', 'Jenis permukaan hasil impor', 49, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_import', 'name', 'teks', NULL, false, NULL, NULL, NULL, NULL, 'Nama permukaan', 50, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_import', 'boundary', 'pilihan_objek', NULL, false, '"project"', NULL, NULL, '["project", "none", "hull"]', 'Batas pemeriksaan', 51, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_import', 'boundary_tolerance', 'bilangan', 'm', false, '5', 0, 100, NULL, 'Kelonggaran di luar batas saat memeriksa posisi', 52, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_import', 'base_surface_id', 'pengenal', NULL, false, NULL, NULL, NULL, NULL, 'Permukaan EG pembanding', 53, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_import', 'max_dz', 'bilangan', 'm', false, '15', 0.5, 100, NULL, 'Beda tinggi terbesar terhadap EG sebelum ditandai PERIKSA', 54, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'boundary_buffer', 'bilangan', 'm', false, '0', 0, 500, NULL, 'Pelebaran batas; dipakai supaya data perimeter di luar batas lahan ikut masuk surface', 19, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_import', 'deliverable_id', 'pengenal', NULL, false, NULL, NULL, NULL, NULL, 'Produk kiriman yang dijawab impor ini', 55, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_import', 'compute_volume', 'ya_tidak', NULL, false, 'true', NULL, NULL, NULL, 'Hitung volume terhadap EG', 56, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_import', 'cell', 'bilangan', 'm', false, '0.5', 0.1, 10, NULL, 'Ukuran sel hitungan volume', 57, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('qfield_package', 'assignment_id', 'pengenal', NULL, false, NULL, NULL, NULL, NULL, 'Job yang dibuatkan paket QField', 58, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('qfield_import', 'package_id', 'pengenal', NULL, false, NULL, NULL, NULL, NULL, 'Paket QField asal data', 59, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('*', 'assignment_id', 'pengenal', NULL, false, NULL, NULL, NULL, NULL, 'Job yang menjadi pemilik hasil; diisi Portal dan aplikasi lapangan', 0, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'anomaly_min_abs', 'bilangan', 'm', false, '0.3', 0.05, 10, NULL, 'Beda tinggi terkecil yang dianggap janggal', 33, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'tanpa_janggal_dari', 'pengenal', NULL, false, NULL, NULL, NULL, NULL, 'Surface yang titik janggalnya tidak dipakai saat membangun ulang', 35, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'tepi_sisi_maks', 'bilangan', 'm', false, NULL, 1, 1000, NULL, 'Segitiga di tepi surface dengan sisi lebih panjang dari ini dibuang, dikupas dari luar; bagian tengah tidak berlubang', 20, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'tepi_sudut_maks', 'bilangan', 'derajat', false, NULL, 91, 179, NULL, 'Segitiga di tepi surface yang sudut di depan tepinya melebihi ini dibuang', 20, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('layer_import', 'raster', 'ya_tidak', NULL, false, NULL, NULL, NULL, NULL, 'ZIP berisi gambar dan berkas dunianya, bukan SHP', 111, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('layer_import', 'maks_piksel', 'bulat', 'piksel', false, '4096', 512, 8192, NULL, 'Sisi terpanjang gambar yang ditampilkan di peta', 112, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('terrain', 'gorong', 'daftar', NULL, false, NULL, NULL, NULL, NULL, 'Gorong-gorong: daftar [E hulu, N hulu, E hilir, N hilir]', 113, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('uav', 'name', 'teks', NULL, false, NULL, NULL, NULL, NULL, 'Nama surface DSM', 121, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('uav', 'titik_cek', 'teks', NULL, false, NULL, NULL, NULL, NULL, 'Titik cek independen: nomor, E, N, Z, dan bila ada dE, dN', 122, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('uav', 'gsd_cm', 'bilangan', 'cm', false, NULL, 0.1, 100, NULL, 'Ukuran piksel di tanah menurut laporan pengolahan foto', 123, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('uav', 'orthofoto', 'teks', NULL, false, NULL, NULL, NULL, NULL, 'Nama layer orthofoto yang berpasangan', 124, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('uav', 'cell', 'bilangan', 'm', false, NULL, 0.05, 20, NULL, 'Jarak titik surface; kosong berarti dihitung dari luas', 125, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('uav', 'boundary', 'pilihan_objek', NULL, false, '"project"', NULL, NULL, '["project", "none", "hull"]', 'Batas pemotongan DSM', 126, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('uav', 'boundary_buffer', 'bilangan', 'm', false, '0', 0, 500, NULL, 'Pelebaran batas untuk data perimeter', 127, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('uav', 'contour_minor', 'bilangan', 'm', false, '0.5', 0.05, 50, NULL, 'Interval kontur minor', 128, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('uav', 'contour_major', 'bilangan', 'm', false, '2.5', 0.1, 250, NULL, 'Interval kontur mayor', 129, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('saring_lahan', 'surface_id', 'pengenal', NULL, true, NULL, NULL, NULL, NULL, 'Surface sumber lereng dan elevasi', 141, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('saring_lahan', 'name', 'teks', NULL, false, NULL, NULL, NULL, NULL, 'Nama saringan', 142, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('saring_lahan', 'kriteria', 'daftar', NULL, true, NULL, NULL, NULL, NULL, 'Kriteria berbobot: nama, jenis (lereng, elevasi, jarak), bobot, batas nilai, layer_id', 143, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('saring_lahan', 'larangan', 'daftar', NULL, false, NULL, NULL, NULL, NULL, 'Daerah yang dikeluarkan: layer dan jarak, lereng terbesar, atau genangan', 144, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('saring_lahan', 'cell', 'bilangan', 'm', false, '2', 0.5, 50, NULL, 'Ukuran sel hitungan', 145, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('saring_lahan', 'boundary', 'pilihan_objek', NULL, false, '"project"', NULL, NULL, '["project", "none", "hull"]', 'Area yang dinilai', 146, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('civil3d_import', 'datum', 'teks', NULL, false, NULL, NULL, NULL, NULL, 'Datum tinggi yang diisikan pengirim desain; dicocokkan dengan berkas', 98, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('*', 'desain', 'pengenal', NULL, false, NULL, NULL, NULL, NULL, 'Versi desain yang diperiksa atau dibandingkan; diisi sistem', 99, true, DEFAULT);
INSERT INTO public.ref_param_olah VALUES ('baca_gambar', 'gambar', 'pengenal', NULL, true, NULL, NULL, NULL, NULL, 'Desain tempat gambar ini dibaca; diisi sistem', 1, true, DEFAULT);


--
-- Data for Name: ref_produk; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_produk VALUES ('surface', 'Surface', 10, 'Model permukaan di LGIP; dibedakan menurut jenisnya (EG, FG, DSM)');
INSERT INTO public.ref_produk VALUES ('data', 'Data titik', 20, 'Titik hasil olah yang lolos QA/QC');
INSERT INTO public.ref_produk VALUES ('peta', 'Peta dan gambar', 30, 'Gambar hasil; dibedakan menurut jenis gambarnya');
INSERT INTO public.ref_produk VALUES ('kontur', 'Kontur', 40, 'Peta kontur');
INSERT INTO public.ref_produk VALUES ('dtm', 'DTM', 45, 'Berkas model permukaan, misalnya LandXML');
INSERT INTO public.ref_produk VALUES ('volume', 'Volume', 50, 'Galian dan timbunan dari dua surface atau berkas opname');
INSERT INTO public.ref_produk VALUES ('lainnya', 'Hasil lain', 90, 'Luaran khusus, misalnya selisih luas atau data landbank');


--
-- Data for Name: regions; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.regions VALUES (2, 'CKR', 'Lippo Cikarang', 'Bekasi, Karawang, Purwakarta', 32748, 'Asia/Jakarta');
INSERT INTO public.regions VALUES (3, 'GMTD', 'GMTD Makassar', 'Makassar', 32750, 'Asia/Makassar');
INSERT INTO public.regions VALUES (1, 'LKC', 'Lippo Karawaci', 'Greater Jakarta, Jawa, luar Jawa (termasuk Pekanbaru)', 32748, 'Asia/Jakarta');


--
-- Data for Name: ref_regional; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_regional VALUES ('LKR', 'Lippo Karawaci', 1, 1, true);
INSERT INTO public.ref_regional VALUES ('LCK', 'Lippo Cikarang', 2, 2, true);
INSERT INTO public.ref_regional VALUES ('GMT', 'GMTD', 3, 3, true);
INSERT INTO public.ref_regional VALUES ('GJK', 'Greater Jakarta', 4, 1, true);
INSERT INTO public.ref_regional VALUES ('RWS', 'Regional West', 5, 1, true);
INSERT INTO public.ref_regional VALUES ('RES', 'Regional East', 6, 1, true);
INSERT INTO public.ref_regional VALUES ('SPR', 'Special Project', 7, 1, true);
INSERT INTO public.ref_regional VALUES ('SDH', 'San Diego Hills', 8, 2, true);


--
-- Data for Name: ref_retensi; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_retensi VALUES ('kabar', 'Kabar yang sudah dibaca', 90, 'hapus', false, NULL, 'Dihitung dari waktu dibaca. Kabar yang belum dibaca tidak pernah dihapus.', true, 1);
INSERT INTO public.ref_retensi VALUES ('posisi', 'Posisi petugas di lapangan', 365, 'kosongkan', false, NULL, 'Koordinat, ketelitian, dan nama perangkat dikosongkan. Waktu kirim posisi tetap ada untuk riwayat dan KPI.', true, 2);
INSERT INTO public.ref_retensi VALUES ('audit', 'Catatan audit', 730, 'hapus', true, NULL, 'Hanya sampai tanggal yang sudah diarsipkan di luar database.', true, 3);
INSERT INTO public.ref_retensi VALUES ('olah', 'Catatan pekerjaan server', 180, 'kosongkan', false, NULL, 'Isi log dikosongkan. Jenis pekerjaan, status, dan hasilnya tetap ada.', true, 4);
INSERT INTO public.ref_retensi VALUES ('jadwal', 'Catatan pekerjaan terjadwal', 180, 'hapus', false, NULL, 'Riwayat jalan jadwal harian dan mingguan di server.', true, 5);


--
-- Data for Name: ref_role; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_role VALUES ('SH', 'team_leader', 'Section Head - Senior Surveyor', 'Perencanaan, approval, koordinasi lintas divisi, kontrak/SPK, KPI', 'Approval job, kunci periode, master data');
INSERT INTO public.ref_role VALUES ('DP', 'data_processor', 'Database & Data Processing', 'Olah data ukur, QA/QC tahap 1, drafting & as-built, analisa spasial, layer GIS, admin data tim, pemegang alat', 'Registrasi job, deliverable, review QA, layer, register alat & kalibrasi');
INSERT INTO public.ref_role VALUES ('SVY', 'surveyor', 'Surveyor', 'PIC job lapangan: persiapan, pengukuran, stake out, validasi konstruksi, volume opname', 'Status & tahap job, isu, log harian');
INSERT INTO public.ref_role VALUES ('AST', 'asisten_surveyor', 'Asisten Surveyor', 'Pelaksana lapangan bersama surveyor: pemasangan alat, rambu/prisma, patok, foto dokumentasi', 'Log harian');


--
-- Data for Name: ref_tahap; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_tahap VALUES ('tahan', 90, 'Ditahan', 'PIC Surveyor', '{pic_hold}', '90', true, NULL);
INSERT INTO public.ref_tahap VALUES ('batal', 99, 'Dibatalkan', 'Section Head', '{batal}', '99', true, NULL);
INSERT INTO public.ref_tahap VALUES ('usul', 1, 'Usulan job', 'Section Head', '{sh_usulan}', '00', true, 0);
INSERT INTO public.ref_tahap VALUES ('terima', 2, 'Menunggu diterima PIC', 'PIC Surveyor', '{pic_terima}', '10', true, 0);
INSERT INTO public.ref_tahap VALUES ('siap', 3, 'Siap ukur', 'PIC Surveyor', '{}', '20', true, 10);
INSERT INTO public.ref_tahap VALUES ('ukur', 4, 'Sedang ukur', 'PIC Surveyor', '{pic_ukur}', '30', true, 25);
INSERT INTO public.ref_tahap VALUES ('kirim', 5, 'Menunggu kiriman data', 'PIC Surveyor', '{pic_kirim,pic_ulang}', '30', true, 45);
INSERT INTO public.ref_tahap VALUES ('masuk', 6, 'Data diterima dan diperiksa', 'Data Processing', '{dp_terima,dp_cek}', '40', true, 60);
INSERT INTO public.ref_tahap VALUES ('olah', 7, 'Olah data dan QA/QC', 'Data Processing', '{dp_olah,dp_perbaiki,dp_kerja}', '50', true, 75);
INSERT INTO public.ref_tahap VALUES ('tinjau', 8, 'Tinjauan hasil', 'Section Head', '{sh_olah,dp_ajukan}', '60', true, 85);
INSERT INTO public.ref_tahap VALUES ('tutup', 9, 'Persetujuan selesai', 'PIC, lalu Section Head', '{pic_ajukan,sh_selesai}', '60', true, 95);
INSERT INTO public.ref_tahap VALUES ('terbit', 10, 'Publikasi ke Repository', 'Data Processing', '{dp_publish}', '70', true, 100);
INSERT INTO public.ref_tahap VALUES ('selesai', 11, 'Selesai dan terarsip', 'Sistem', '{selesai}', '80', true, 100);


--
-- Data for Name: ref_tahap_unit; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ref_tahap_unit VALUES ('LHN', 1, 'Grading dan serah terima lahan', 'STR', 'semua', 'G', 'elevasi dan tepi pad');
INSERT INTO public.ref_tahap_unit VALUES ('PCG', 2, 'Titik pancang', 'PCG', 'hasil', 'P', 'posisi dan elevasi potong setelah dipancang');
INSERT INTO public.ref_tahap_unit VALUES ('BWP', 3, 'Bouwplank', 'BWP', 'semua', 'B', 'posisi as, jarak antar-as, peil');
INSERT INTO public.ref_tahap_unit VALUES ('SLF', 4, 'Pile cap dan sloof', 'SLF', 'semua', 'S', 'posisi as dan elevasi atas');
INSERT INTO public.ref_tahap_unit VALUES ('KLM', 5, 'Kolom dan dinding', 'KLM', 'semua', 'K', 'posisi as dan ketegakan');
INSERT INTO public.ref_tahap_unit VALUES ('PLT', 6, 'Peil lantai', 'PLT', 'semua', 'L', 'elevasi lantai');
INSERT INTO public.ref_tahap_unit VALUES ('ASB', 7, 'As-built unit', 'ASB', 'semua', 'A', 'sudut bangunan');


--
-- Data for Name: skema_migrasi; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.skema_migrasi VALUES (1, '01_schema.sql', '56019c2eb811ac567e526161b41b0e0a015cea0e1e4ac37b122d088497118f36', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (2, '02_security.sql', '995faa51036fac0c29af0d7b907f3a0b5a7770330bca8af51e3503898bce0944', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (3, '03_engine.sql', '7dd2361d04f1202c563f3526646945c968155bf6bb77bef963511482cfc511aa', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (4, '04_stage34.sql', 'bb48a8521de7a117fac5ff93eef22d4e2f68fa1db24a0d5e54fde3bbc0a2e1ea', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (5, '05_v030.sql', 'dac3a0cfc74a9ad7f52983b2411efe451b7008e0cc89d6694453b44a9cdbbedd', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (7, '07_v040.sql', '9187426c949eb285d8eeaa7436928263392bf9c8946177a465e7b54d331bd3a4', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (8, '08_v041.sql', '95943da8fe3e002d79d27e09bc935b18372be3a85decc8fa4f9f70bb03035689', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (9, '09_v043.sql', '2079bcb252aa6fbd76b8af50d2d219292a0f90c59868f65c53a2d6ff5de20daa', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (10, '10_v045.sql', '0eabef2ac204efca98d28a1edcc189bc062107884ed3417fa92f8b372d17f825', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (12, '12_v046.sql', '7c6defadfcbb6a86adc5e671223c6848bdf41d003b3fd5b5cb997783f3d877c0', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (13, '13_v048.sql', 'c0a774aefa630f87e2b476ca29df04d7789b9021a93f46613515822e31ccfc53', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (14, '14_v048_cepat.sql', 'b9c3ec6bb5c4e0fb299b1d3b5d5ac7c7a494057da9492a8ec1603f63b1adf8f0', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (15, '15_v049.sql', 'a1d4bacc654e9fa780e2e36d0c414377361b17cb1a35e2cb4e3714dadccb1128', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (16, '16_v050.sql', '97807adede91524ab53b0bdbd0dff6dc9387abae5dce15b1bd9b6c52a60abf50', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (17, '17_v051.sql', 'fce98b8953e766b40837610268a29c568f36c32adbdb4d34e9a67c5e4532ef35', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (18, '18_v052.sql', 'bab2892be5f307ef5fcc6e8c99200fa8682695f46045a13c0edf6ca87ee1382f', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (19, '19_v060.sql', '587f95aa272b3ceb830342e4533cd1a854e8fa0996055077d5d509f79c6ac9d1', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (20, '20_v061.sql', 'ba332ec3595f0dc2f5a8b654075d52a0bbfe6de5a2b4af689bf2ed7d52b042c1', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (21, '21_v062.sql', 'dc0eef51417dec1b8e197fc4e74ad30f29351c186c8b2f2480e72d563f0943ec', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (22, '22_v080.sql', '4e0e5bc53d3aa28975a2e19653b93972cc30e0ce19144f8d30f752c787c41f40', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (23, '23_v081.sql', 'd584942a9658dd18c98a9dac428d155ed5b75a4dbaccea00446f4a2b3582e94e', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (24, '24_v082.sql', 'a6082b8bc3ef7fad435ffe5db1161f7a3785dcfe749efa53fb43ac7ac3c93e8a', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (25, '25_v083.sql', '66d671aeb5698d29b9dcc02c6ccf9f06dcae08c2facbe06fb414862e6d16b5e4', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (26, '26_v084.sql', '76ee48edda73c066f6b62482e3b0f94f123cd12fda9f026cf4915f4b6753bb90', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (27, '27_v090.sql', '797a2c60c8e8257f0c8ec3daa44839a1895a14dc747799191c0d37780ed603df', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (28, '28_v091.sql', '30cc69f09ba7c7955292c0fbf08c7ecef7f6103ea031dd5cb7566bc459807581', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (29, '29_uji.sql', '8b0c0d3f13376299b918c68989f7b33101fefea4c6e81cb80b83ed1783296d30', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (30, '30_v100.sql', '2c6e1e68638c7c801c91365e8b1c3de91e6ca3a238f89f5712ec3a6b8ed37f3c', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (31, '31_v110.sql', 'b73bb9d24844732b13dd7e3143ecc9744ce50c0861ad27cc7fdd6f329b7d9954', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (32, '32_v120.sql', '9391c11a6b8866f24e89ccc0e96910e3b576ed2e19776607f8ccf51496b85e2b', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (33, '33_v121.sql', '3ed816d55c9dcef2804873bfcaa0d78880462ece444d8535ca2bf15eee7f2b71', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (34, '34_v130.sql', '5c92938448f185e11370e6346b2581a7493488941d413f44fd1e9639271faadd', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (35, '35_v131.sql', '5757f5f4213ee62b6bd7de7080c6eb4a877cfbc725cfe283ab9fa935394e4e78', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (36, '36_v140.sql', '538bd364cf2b0c930d1d7dd68063bbd0a969650a865bdb2632772b0e6caa05a1', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (37, '37_v150.sql', 'ed64545098068b3feb4564b7e0bf69abab276dde8e10626913c2f9f6bd36620b', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (38, '38_v160.sql', 'ae13ca7f8dee63ad9f007404504cd07dcb7cb6da64410cd811f15fd79a9fe60a', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (39, '39_v170.sql', 'f96b5f2a43bdcd57ec378175a836327c2930f949b0b8fbaad44814f67d602eaf', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (40, '40_v180.sql', '90a7ab285ea6b8efc29fc651a4bf4d576db969e16b7f00d70f12f8ffe97fdedf', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (41, '41_v190.sql', '8344ffb805ab3806b9a81d5ff9db543a821d37c220e3833c6bd4fbd068262c54', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (42, '42_v200.sql', '40be53c11f706028bfa477ed7b45ed8055574fefc912061429bc4549c3fb7abd', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (43, '43_v210.sql', 'd3aac16f5920b3fc1d24f00faa2bbe89b408b859736b3394f7b1b042192a99ac', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (44, '44_v220.sql', '8b5634ffdee27de0b8a00da3a291a346e215f90d8f4b17297d96e70a04d9cac4', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (45, '45_v220_akses.sql', '8ae4f0a30c2c9a1ffc0b45e40eb5c938654b5c040bec8d62859a7aa6e4085ef7', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (46, '46_v230.sql', '19ef7b8d2cdf1f7da4a889e932a00a9b7732ebbfe08e7b13fe4bd11721d58e30', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (47, '47_v240.sql', 'b5b418d7b31a06f6d3c72e62cfb9040fe0a1c3b8972303eff95665582686659a', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (48, '48_v241.sql', 'fadca6775916aaaeb9f64f4474bf3edbe982bcdfc922397cce844459b48028cb', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (49, '49_v260.sql', '012d3b5aaae0f0964f5a9e4c38a60f125e6b5b490127d3be83c7354d2e7389c7', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (50, '50_v270.sql', 'f847936dc847184e0a4d8dc55da9f6f9c90eb90ad7fb4bdd435d32bd94b35983', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (51, '51_v271.sql', 'e2b26cf02cd40760b10ceef5ebecffe8dd2ca2782ff741f26991a598619246b4', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (52, '52_v272.sql', 'ee8f6ea2c7a033f2d7a97af19ffbbed7f541705e8d6dc4afd8b050b893a536b0', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (54, '54_v281.sql', '314614c744a72c0ae3ba791ea01c58736caaa8871a9b66c4dd994e1525c50cfa', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (55, '55_v282.sql', '03195d391eaa3e116919c0ca300c3ca0979aae940c67da0a4897cd60082edf6f', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (56, '56_v283.sql', 'b80ffadd528ac501637a44827cf84cd7c8f38213aa92fa90a01f1105c6ee689f', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (57, '57_v284.sql', 'e1afd4aac3f3143121d67a951ab7aeed461c81daefee2f23061a7666f02b0b88', NULL, NULL, 'dijalankan sebelum buku migrasi ada');
INSERT INTO public.skema_migrasi VALUES (58, '58_v290.sql', NULL, '2026-12-31 14:13:23.894859+00', 'postgres', 'fondasi skema: buku migrasi, tahap baku, peristiwa job, indeks, kamus data');
INSERT INTO public.skema_migrasi VALUES (59, '59_v291.sql', NULL, '2026-12-31 14:13:23.939477+00', 'postgres', 'wilayah kerja Regional, Kawasan, Blok dan klasifikasi blok');
INSERT INTO public.skema_migrasi VALUES (60, '60_v292.sql', NULL, '2026-12-31 14:13:23.990476+00', 'postgres', 'batas poligon blok berkelas, pemeriksaan otomatis, pengesahan, data sintetis');
INSERT INTO public.skema_migrasi VALUES (61, '61_v300.sql', NULL, '2026-12-31 14:13:24.053019+00', 'postgres', 'Tahap 1 worker: parameter sah, golongan galat, batas ulang, tinjauan Section Head, notifikasi olah');
INSERT INTO public.skema_migrasi VALUES (62, '62_v310.sql', NULL, '2026-12-31 14:13:24.092627+00', 'postgres', 'Tahap 1 paket 1.5: validasi baca berkas, gerbang sebelum QA/QC, pelepasan oleh Section Head');
INSERT INTO public.skema_migrasi VALUES (63, '63_v320.sql', NULL, '2026-12-31 14:13:24.163981+00', 'postgres', 'Satu sumber tahap job, fase 1: persen per tahap, tahap siap ukur, pemicu peristiwa dilengkapi, penyelaras harian, kolom tahap di v_job_stage dan v_job_board');
INSERT INTO public.skema_migrasi VALUES (64, '64_v330.sql', NULL, '2026-12-31 14:13:24.201626+00', 'postgres', 'Perbaikan uji terima: laporan pengolahan ditolak bila data ukur mentah belum diperiksa QA/QC server; jam kerja laporan harian paling banyak 16 jam');
INSERT INTO public.skema_migrasi VALUES (65, '65_v331.sql', NULL, '2026-12-31 14:13:24.238479+00', 'postgres', 'Laporan harian Data Processing sebagai catatan harian saja: jam kerja baku 8 jam, lembur tidak dihitung, angka hasil job tidak lagi dibawa laporan harian');
INSERT INTO public.skema_migrasi VALUES (66, '66_v340.sql', NULL, '2026-12-31 14:13:24.296737+00', 'postgres', 'Satu sumber tahap job, fase 2 sampai 4: kolom tahap lama diturunkan dari ref_tahap, job_base_stage dan job_pct dihapus');
INSERT INTO public.skema_migrasi VALUES (67, '67_v340.sql', NULL, '2026-12-31 14:13:24.339029+00', 'postgres', 'Aturan retensi catatan: ref_retensi, retensi_jalankan mingguan, mode awal hanya menghitung');
INSERT INTO public.skema_migrasi VALUES (68, '68_v341.sql', NULL, '2026-12-31 14:13:24.371141+00', 'postgres', 'Versi olah mempertahankan urutan ukur titik, supaya breakline tersambung benar');
INSERT INTO public.skema_migrasi VALUES (69, '69_v350.sql', NULL, '2026-12-31 14:13:24.415693+00', 'postgres', 'Paket 2.1: syarat data per jenis pekerjaan, kode patok, selisih stakeout, titik rencana wajib');
INSERT INTO public.skema_migrasi VALUES (70, '70_v360.sql', NULL, '2026-12-31 14:13:24.469582+00', 'postgres', 'Paket 2.2 langkah 1 dan 2: prioritas di Data induk, kolom hitungan job dijaga, pemeriksaan kolom');
INSERT INTO public.skema_migrasi VALUES (71, '71_v380.sql', NULL, '2026-12-31 14:13:24.51662+00', 'postgres', 'Alat terrain untuk Data Prosesor: tepi surface, uji titik cek, catatan ukur ulang');
INSERT INTO public.skema_migrasi VALUES (72, '72_v390.sql', NULL, '2026-12-31 14:13:24.58809+00', 'postgres', 'Paket 2.3: alat pada posisi dan berkas, jarak posisi, titik resmi KPI, aturan perimeter');
INSERT INTO public.skema_migrasi VALUES (73, '73_v3100.sql', NULL, '2026-12-31 14:13:24.687602+00', 'postgres', 'Paket 2.6a dan 2.5a: integritas, satu pemulihan pekerjaan, hak fungsi, indeks spasial, data induk CRS dan datum, batas kerja');
INSERT INTO public.skema_migrasi VALUES (74, '74_v3110.sql', NULL, '2026-12-31 14:13:24.724489+00', 'postgres', 'Paket 2.4 kode regional job dan proyek baru; bekal perimeter dan jarak untuk APK build 51');
INSERT INTO public.skema_migrasi VALUES (75, '75_v3120.sql', NULL, '2026-12-31 14:13:24.768566+00', 'postgres', 'Layer acuan raster, KMZ, LandXML; foto udara; saringan lahan; gorong-gorong; ringkasan dan tumpang tindih blok');
INSERT INTO public.skema_migrasi VALUES (76, '76_v3121.sql', NULL, '2026-12-31 14:13:24.800075+00', 'postgres', 'Pemicu langsung worker dengan izin Actions saja; kunci di Vault');
INSERT INTO public.skema_migrasi VALUES (77, '77_v3122.sql', NULL, '2026-12-31 14:13:24.839147+00', 'postgres', 'Paket 2.2 langkah 3: kolom lama job dihapus');
INSERT INTO public.skema_migrasi VALUES (78, '78_v3123.sql', NULL, '2026-12-31 14:13:24.901747+00', 'postgres', 'Jam kerja kosong tidak lagi dihitung 24 jam');
INSERT INTO public.skema_migrasi VALUES (79, '79_v3130.sql', NULL, '2026-12-31 14:13:24.938717+00', 'postgres', 'Paket 3.2: dataset pengukuran dan versi produk');
INSERT INTO public.skema_migrasi VALUES (80, '80_v3140.sql', NULL, '2026-12-31 14:13:25.014311+00', 'postgres', 'Nama berkas RAW dan PROCC; kode unik P01; berkas, titik, dan luas dihitung dari data');
INSERT INTO public.skema_migrasi VALUES (81, '81_v3150.sql', NULL, '2026-12-31 14:13:25.073382+00', 'postgres', 'Laporan harian otomatis dari Job Mulai sampai Job Selesai');
INSERT INTO public.skema_migrasi VALUES (82, '82_v3160.sql', NULL, '2026-12-31 14:13:25.132119+00', 'postgres', 'Pengingat Job Selesai yang belum ditekan');
INSERT INTO public.skema_migrasi VALUES (83, '83_v3170.sql', NULL, '2026-12-31 14:13:25.171203+00', 'postgres', 'Daftar periksa persetujuan Section Head');
INSERT INTO public.skema_migrasi VALUES (84, '84_v3180.sql', NULL, '2026-12-31 14:13:25.207142+00', 'postgres', 'APK baru langsung meminta pembaruan ke HP tim');
INSERT INTO public.skema_migrasi VALUES (85, '85_v3200.sql', NULL, '2026-12-31 14:13:25.245533+00', 'postgres', 'Paket 4.1: desain acuan dan versinya, grading');
INSERT INTO public.skema_migrasi VALUES (86, '86_v3202.sql', NULL, '2026-12-31 14:13:25.353229+00', 'postgres', 'Antrean berkas hasil olah: sumber tanpa titik ukur dan produk berantai bisa disetujui');
INSERT INTO public.skema_migrasi VALUES (87, '87_v3210.sql', NULL, '2026-12-31 14:13:25.39285+00', 'postgres', 'Paket 6.1: unit, titik rencana, toleransi, kesesuaian, dan ketidaksesuaian');
INSERT INTO public.skema_migrasi VALUES (88, '88_v3220.sql', NULL, '2026-12-31 14:13:25.481705+00', 'postgres', 'Paket 6.1 langkah 3: ringkasan unit untuk HP, ketelitian antar-titik');
INSERT INTO public.skema_migrasi VALUES (89, '89_v3221.sql', NULL, '2026-12-31 14:13:25.528581+00', 'postgres', 'Toleransi ditetapkan Section Head sebelum pengesahan Engineering');
INSERT INTO public.skema_migrasi VALUES (90, '90_v3230.sql', NULL, '2026-12-31 14:13:25.567434+00', 'postgres', 'Kecepatan: riwayat tahap, Prakiraan, lokasi blok; perbaikan bagian_cek, ingatkan_selesai, desain_ajukan');
INSERT INTO public.skema_migrasi VALUES (91, '91_v3240.sql', NULL, '2026-12-31 14:13:25.617642+00', 'postgres', 'Folder Repository, kesehatan server, peringatan dan eskalasi');
INSERT INTO public.skema_migrasi VALUES (92, '92_v3250.sql', NULL, '2026-12-31 14:13:25.669832+00', 'postgres', 'Awalan nama berkas mengikuti nomor folder Repository');
INSERT INTO public.skema_migrasi VALUES (93, '93_v3260.sql', NULL, '2026-12-31 14:13:25.712394+00', 'postgres', 'Nilai sintetis bertanda; hasil yang bersandar padanya bersyarat');


--
-- Data for Name: survey_code_dictionary; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.survey_code_dictionary VALUES ('bm', 'Benchmark (BM) tugu beton permanen', 'Kontrol & referensi', 'point', 'V-SM07-BM-V-PT-EXST', true, 'none', 'nm=ID BM', 'bm nm=BM-PS-01', 1, 'MPD-SVY-STD-01', NULL, 'V-CTRL-BM', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('bmc', 'Cek BM awal/akhir hari (uji titik kontrol)', 'Kontrol & referensi', 'point', 'V-SM07-CHK-PT-EXST', true, 'none', 'nm=ID BM', 'bmc nm=BM-PS-01', 2, 'MPD-SVY-STD-01', NULL, 'V-CTRL-CHK', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('tbm', 'Temporary BM (paku/cat pada struktur)', 'Kontrol & referensi', 'point', 'V-SM07-TBM-PT-EXST', true, 'none', 'nm=ID', 'tbm nm=TBM-03', 3, 'MPD-SVY-STD-01', NULL, 'V-CTRL-TBM', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('cp', 'Titik kontrol / poligon sementara', 'Kontrol & referensi', 'point', 'V-SM07-CP-H-PT-EXST', true, 'none', 'nm=ID', 'cp nm=CP-12', 4, 'MPD-SVY-STD-01', NULL, 'V-CTRL-CP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('base', 'Posisi base GNSS RTK', 'Kontrol & referensi', 'point', 'V-SM07-GNSS-BASE-PT-EXST', true, 'none', 'ha=tinggi antena (m)', 'base ha=1.802', 5, 'MPD-SVY-STD-01', NULL, 'V-CTRL-BASE', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('gcp', 'Ground control point LiDAR (dipakai olah)', 'Kontrol & referensi', 'point', 'V-SM03-GCP-PT-EXST', true, 'none', 'nm=ID', 'gcp nm=GCP-07', 6, 'MPD-SVY-STD-01', NULL, 'V-CTRL-GCP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('chk', 'Checkpoint independen LiDAR (tidak dipakai olah)', 'Kontrol & referensi', 'point', 'V-SM03-CHK-PT-EXST', true, 'none', 'nm=ID', 'chk nm=CP-21', 7, 'MPD-SVY-STD-01', NULL, 'V-CTRL-CHKP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('tko', 'Titik take-off / landing drone', 'Kontrol & referensi', 'point', 'V-SM03-TKO-PT-EXST', true, 'none', NULL, 'tko', 8, 'MPD-SVY-STD-01', NULL, 'V-CTRL-TKO', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('rep', 'Titik ukur ulang (repeat) untuk QA', 'Kontrol & referensi', 'point', 'V-SM02-QA-REP-PT-TEMP', true, 'none', 'ref=no. titik asal', 'rep ref=1045', 9, 'MPD-SVY-STD-01', NULL, 'V-QA-REP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('x', 'Detail topo / ground (spot tanah asli)', 'Topografi tanah', 'point', 'V-SM02-PNT-TOPO-PT-EXST', true, 'spot', NULL, 'x', 17, 'MPD-SVY-STD-01', 'V-SM05-LEVEL-AB-PT-AB', 'V-TOPO-SPOT', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('xv', 'Spot di bawah vegetasi rapat (akurasi rendah)', 'Topografi tanah', 'point', 'V-SM02-PNT-TOPO-VEG-PT-EXST', true, 'spot', NULL, 'xv', 18, 'MPD-SVY-STD-01', NULL, 'V-TOPO-SPOT-VEG', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('xh', 'Titik tertinggi (puncak bukit/gundukan)', 'Topografi tanah', 'point', 'V-SM02-SPOT-HIGH-PT-EXST', true, 'spot', NULL, 'xh', 19, 'MPD-SVY-STD-01', NULL, 'V-TOPO-HIGH', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('xl', 'Titik terendah (lembah/cekungan)', 'Topografi tanah', 'point', 'V-SM02-SPOT-LOW-PT-EXST', true, 'spot', NULL, 'xl', 20, 'MPD-SVY-STD-01', NULL, 'V-TOPO-LOW', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('bl', 'Breakline umum (perubahan lereng)', 'Topografi tanah', 'line', 'V-SM02-BRK-GEN-LN-EXST', true, 'breakline', NULL, 'bl1 b', 21, 'MPD-SVY-STD-01', 'V-SM05-BRK-GEN-LN-AB', 'V-TOPO-BRKL', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('tba', 'Tebing / talud atas', 'Topografi tanah', 'line', 'V-SM02-BRK-TOP-LN-EXST', true, 'breakline', NULL, 'tba2', 22, 'MPD-SVY-STD-01', 'V-SM05-BRK-TOP-LN-AB', 'V-TOPO-SLP-TOP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('tbb', 'Tebing / talud bawah (kaki)', 'Topografi tanah', 'line', 'V-SM02-BRK-TOE-LN-EXST', true, 'breakline', NULL, 'tbb2', 23, 'MPD-SVY-STD-01', 'V-SM05-BRK-TOE-LN-AB', 'V-TOPO-SLP-TOE', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('tma', 'Timbunan atas', 'Topografi tanah', 'line', 'V-SM02-BRK-FILL-TOP-LN-EXST', true, 'breakline', NULL, 'tma1', 24, 'MPD-SVY-STD-01', 'V-SM05-BRK-FILL-TOP-LN-AB', 'V-TOPO-FILL-TOP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('tmb', 'Timbunan bawah (kaki)', 'Topografi tanah', 'line', 'V-SM02-BRK-FILL-TOE-LN-EXST', true, 'breakline', NULL, 'tmb1', 25, 'MPD-SVY-STD-01', 'V-SM05-BRK-FILL-TOE-LN-AB', 'V-TOPO-FILL-TOE', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('gla', 'Galian atas', 'Topografi tanah', 'line', 'V-SM02-BRK-CUT-TOP-LN-EXST', true, 'breakline', NULL, 'gla1', 26, 'MPD-SVY-STD-01', 'V-SM05-BRK-CUT-TOP-LN-AB', 'V-TOPO-CUT-TOP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('glb', 'Galian bawah (dasar)', 'Topografi tanah', 'line', 'V-SM02-BRK-CUT-BOT-LN-EXST', true, 'breakline', NULL, 'glb1', 27, 'MPD-SVY-STD-01', 'V-SM05-BRK-CUT-BOT-LN-AB', 'V-TOPO-CUT-BOT', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('pmt', 'Pematang sawah', 'Topografi tanah', 'line', 'V-SM02-BRK-DIKE-LN-EXST', true, 'breakline', NULL, 'pmt3', 28, 'MPD-SVY-STD-01', NULL, 'V-TOPO-DIKE', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('stp', 'Stockpile / tumpukan material (batas kaki)', 'Topografi tanah', 'polygon', 'V-SM02-STOCK-PG-EXST', true, 'breakline', 'jns=material', 'stp1 c jns=tanah', 29, 'MPD-SVY-STD-01', NULL, 'V-TOPO-STOCK', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('lbg', 'Lubang / bekas galian (tepi)', 'Topografi tanah', 'polygon', 'V-SM02-PIT-PG-EXST', true, 'breakline', NULL, 'lbg1 c', 30, 'MPD-SVY-STD-01', NULL, 'V-TOPO-PIT', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('jl', 'As jalan (centerline)', 'Jalan & perkerasan', 'line', 'V-SM02-ROAD-CNTR-LN-EXST', true, 'breakline', 'lbr=lebar (m); jns=aspal/beton/paving', 'jl1 b lbr=7 jns=aspal', 31, 'MPD-SVY-STD-01', 'V-SM05-ROAD-CNTR-LN-AB', 'V-ROAD-CNTR', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('tj', 'Tepi perkerasan jalan', 'Jalan & perkerasan', 'line', 'V-SM02-BRK-ROAD-LN-EXST', true, 'breakline', 'jns=', 'tj1', 32, 'MPD-SVY-STD-01', 'V-SM05-ROAD-AB-LN-AB', 'V-ROAD-EDGE', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('bhj', 'Bahu jalan (tepi luar)', 'Jalan & perkerasan', 'line', 'V-SM02-ROAD-SHLD-LN-EXST', true, 'breakline', NULL, 'bhj1', 33, 'MPD-SVY-STD-01', 'V-SM05-ROAD-SHLD-LN-AB', 'V-ROAD-SHLD', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('kba', 'Kerb / kanstin atas', 'Jalan & perkerasan', 'line', 'V-SM02-ROAD-CURB-TOP-LN-EXST', true, 'breakline', NULL, 'kba1', 34, 'MPD-SVY-STD-01', 'V-SM05-ROAD-CURB-TOP-LN-AB', 'V-ROAD-CURB-TOP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('kbb', 'Kerb / kanstin bawah (gutter, flowline)', 'Jalan & perkerasan', 'line', 'V-SM02-ROAD-CURB-FL-LN-EXST', true, 'breakline', NULL, 'kbb1', 35, 'MPD-SVY-STD-01', 'V-SM05-ROAD-CURB-FL-LN-AB', 'V-ROAD-CURB-FL', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('pbe', 'Patok batas eksisting (ditemukan)', 'Kadastral', 'point', 'V-SM01-MONU-PT-EXST', true, 'none', 'jns=beton/pipa/kayu; nib=', 'pbe jns=beton nib=12345', 10, 'MPD-SVY-STD-01', NULL, 'V-CAD-PAT-EX', 'patok');
INSERT INTO public.survey_code_dictionary VALUES ('pbn', 'Patok batas baru dipasang', 'Kadastral', 'point', 'V-SM01-MONU-NEW-PT-EXST', true, 'none', 'jns=; nib=', 'pbn jns=pipa', 11, 'MPD-SVY-STD-01', NULL, 'V-CAD-PAT-NEW', 'patok');
INSERT INTO public.survey_code_dictionary VALUES ('pbr', 'Posisi rekonstruksi patok hilang', 'Kadastral', 'point', 'V-SM01-MONU-REC-PT-EXST', true, 'none', 'ref=sumber koordinat', 'pbr ref=SU-221', 12, 'MPD-SVY-STD-01', NULL, 'V-CAD-PAT-REC', 'patok');
INSERT INTO public.survey_code_dictionary VALUES ('pbs', 'Titik batas sengketa (belum disepakati)', 'Kadastral', 'point', 'V-SM01-BNDY-DISPUTE-PT-TEMP', true, 'none', 'ket=pihak', 'pbs ket=sempadan-utara', 13, 'MPD-SVY-STD-01', NULL, 'V-CAD-DISP', 'sengketa');
INSERT INTO public.survey_code_dictionary VALUES ('bt', 'Batas bidang tanpa patok (pagar/tembok/pematang)', 'Kadastral', 'line', 'V-SM01-BNDY-SURV-LN-EXST', true, 'none', 'jns=', 'bt1 b jns=tembok', 14, 'MPD-SVY-STD-01', NULL, 'V-CAD-BDY', 'patok');
INSERT INTO public.survey_code_dictionary VALUES ('bds', 'Patok/tugu batas desa', 'Kadastral', 'point', 'V-SM01-MONU-ADM-PT-EXST', true, 'none', 'nm=desa', 'bds nm=Legok', 15, 'MPD-SVY-STD-01', NULL, 'V-CAD-ADM', 'desa');
INSERT INTO public.survey_code_dictionary VALUES ('pbk', 'Patok BPN / tugu titik dasar teknik', 'Kadastral', 'point', 'V-SM01-MONU-TDT-PT-EXST', true, 'none', 'nm=no. TDT', 'pbk nm=TDT-3601', 16, 'MPD-SVY-STD-01', NULL, 'V-CAD-TDT', 'patok');
INSERT INTO public.survey_code_dictionary VALUES ('md', 'Median jalan (tepi)', 'Jalan & perkerasan', 'line', 'V-SM02-ROAD-MEDN-LN-EXST', true, 'breakline', NULL, 'md1', 36, 'MPD-SVY-STD-01', 'V-SM05-ROAD-MEDN-LN-AB', 'V-ROAD-MEDN', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('tr', 'Trotoar (tepi luar)', 'Jalan & perkerasan', 'line', 'V-SM02-ROAD-WALK-LN-EXST', true, 'breakline', NULL, 'tr1', 37, 'MPD-SVY-STD-01', 'V-SM05-ROAD-WALK-LN-AB', 'V-ROAD-WALK', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('jt', 'Jalan tanah / setapak (as)', 'Jalan & perkerasan', 'line', 'V-SM02-ROAD-TRAIL-LN-EXST', true, 'breakline', 'lbr=', 'jt1 lbr=2', 38, 'MPD-SVY-STD-01', 'V-SM05-ROAD-TRAIL-LN-AB', 'V-ROAD-TRAIL', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('prk', 'Batas area parkir / perkerasan lain', 'Jalan & perkerasan', 'polygon', 'V-SM02-ROAD-PAVE-PG-EXST', true, 'breakline', 'jns=', 'prk1 c', 39, 'MPD-SVY-STD-01', 'V-SM05-ROAD-PAVE-PG-AB', 'V-ROAD-PAVE', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('pd', 'Polisi tidur / speed bump', 'Jalan & perkerasan', 'line', 'V-SM02-ROAD-BUMP-LN-EXST', true, 'breakline', NULL, 'pd1', 40, 'MPD-SVY-STD-01', 'V-SM05-ROAD-BUMP-LN-AB', 'V-ROAD-BUMP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('mrk', 'Marka jalan', 'Jalan & perkerasan', 'line', 'V-SM02-ROAD-MARK-LN-EXST', true, 'none', 'jns=', 'mrk1', 41, 'MPD-SVY-STD-01', 'V-SM05-ROAD-MARK-LN-AB', 'V-ROAD-MARK', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('rb', 'Rambu lalu lintas', 'Jalan & perkerasan', 'point', 'V-SM06-SIGN-PT-EXST', true, 'none', 'jns=', 'rb jns=stop', 42, 'MPD-SVY-STD-01', 'V-SM05-SIGN-PT-AB', 'V-ROAD-SIGN', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('jbt', 'Jembatan (tepi lantai)', 'Jalan & perkerasan', 'line', 'V-SM02-ROAD-BRDG-LN-EXST', true, 'breakline', NULL, 'jbt1', 43, 'MPD-SVY-STD-01', 'V-SM05-ROAD-BRDG-LN-AB', 'V-ROAD-BRDG', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('jbk', 'Kepala / abutmen jembatan', 'Jalan & perkerasan', 'point', 'V-SM02-ROAD-ABUT-PT-EXST', true, 'none', NULL, 'jbk', 44, 'MPD-SVY-STD-01', 'V-SM05-ROAD-ABUT-PT-AB', 'V-ROAD-ABUT', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('rel', 'As rel kereta', 'Jalan & perkerasan', 'line', 'V-SM02-ROAD-RAIL-LN-EXST', true, 'breakline', NULL, 'rel1', 45, 'MPD-SVY-STD-01', 'V-SM05-ROAD-RAIL-LN-AB', 'V-ROAD-RAIL', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('pp', 'Parkir paralel (tepi)', 'Jalan & perkerasan', 'line', 'V-SM02-ROAD-PARK-LN-EXST', true, 'breakline', 'lbr=lebar (m)', 'pp1 b lbr=2.5', 39, 'Tambahan LGIP', 'V-SM05-ROAD-PARK-LN-AB', 'V-ROAD-PARK', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('sa', 'Saluran atas (bibir/tepi atas)', 'Drainase & air', 'line', 'V-SM02-BRK-DRAIN-TOP-LN-EXST', true, 'breakline', 'lbr=', 'sa1 b', 46, 'MPD-SVY-STD-01', 'V-SM05-DRAIN-AB-LN-AB', 'V-DRN-TOP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('sb', 'Saluran bawah (dasar/invert)', 'Drainase & air', 'line', 'V-SM02-BRK-DRAIN-INV-LN-EXST', true, 'breakline', NULL, 'sb1 b', 47, 'MPD-SVY-STD-01', 'V-SM05-BRK-DRAIN-INV-LN-AB', 'V-DRN-INV', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('st', 'Saluran tertutup / U-ditch bertutup (as)', 'Drainase & air', 'line', 'V-SM06-DRAIN-COVR-LN-EXST', true, 'none', 'lbr=; kd=', 'st1', 48, 'MPD-SVY-STD-01', 'V-SM05-DRAIN-COVR-LN-AB', 'V-DRN-COVR', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('grg', 'Gorong-gorong (ujung, di invert)', 'Drainase & air', 'point', 'V-SM06-DRAIN-CULV-PT-EXST', true, 'none', 'd=diameter; jns=', 'grg d=0.80 jns=beton', 49, 'MPD-SVY-STD-01', 'V-SM05-DRAIN-CULV-PT-AB', 'V-DRN-CULV', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('bx', 'Box culvert (ujung, di invert)', 'Drainase & air', 'point', 'V-SM06-DRAIN-BOX-PT-EXST', true, 'none', 'lbr=; tg=tinggi', 'bx lbr=1.5 tg=1.2', 50, 'MPD-SVY-STD-01', 'V-SM05-DRAIN-BOX-PT-AB', 'V-DRN-BOX', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('mh', 'Manhole drainase (tutup)', 'Drainase & air', 'point', 'V-SM06-MH-PT-EXST', true, 'none', 'inv=; kd=', 'mh kd=1.65', 51, 'MPD-SVY-STD-01', 'V-SM05-MH-PT-AB', 'V-DRN-MH', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('inl', 'Inlet / street inlet', 'Drainase & air', 'point', 'V-SM06-DRAIN-INLT-PT-EXST', true, 'none', NULL, 'inl', 52, 'MPD-SVY-STD-01', 'V-SM05-DRAIN-INLT-PT-AB', 'V-DRN-INLT', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('out', 'Outfall', 'Drainase & air', 'point', 'V-SM06-DRAIN-OUTF-PT-EXST', true, 'none', NULL, 'out', 53, 'MPD-SVY-STD-01', 'V-SM05-DRAIN-OUTF-PT-AB', 'V-DRN-OUTF', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('srp', 'Sumur resapan', 'Drainase & air', 'point', 'V-SM06-DRAIN-INFL-PT-EXST', true, 'none', 'd=', 'srp d=1.0', 54, 'MPD-SVY-STD-01', 'V-SM05-DRAIN-INFL-PT-AB', 'V-DRN-INFL', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('pa', 'Pintu air / bangunan bagi', 'Drainase & air', 'point', 'V-SM06-HYD-GATE-PT-EXST', true, 'none', NULL, 'pa', 55, 'MPD-SVY-STD-01', 'V-SM05-HYD-GATE-PT-AB', 'V-HYD-GATE', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('sga', 'Sungai: tebing atas', 'Drainase & air', 'line', 'V-SM02-BRK-RIV-TOP-LN-EXST', true, 'breakline', NULL, 'sga1', 56, 'MPD-SVY-STD-01', 'V-SM05-BRK-RIV-TOP-LN-AB', 'V-HYD-RIV-TOP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('sgb', 'Sungai: dasar / thalweg', 'Drainase & air', 'line', 'V-SM02-BRK-RIV-BED-LN-EXST', true, 'breakline', NULL, 'sgb1', 57, 'MPD-SVY-STD-01', 'V-SM05-BRK-RIV-BED-LN-AB', 'V-HYD-RIV-BED', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('ma', 'Muka air saat pengukuran', 'Drainase & air', 'point', 'V-SM02-HYD-WL-PT-EXST', true, 'none', 'tgl/jam', 'ma ket=0930', 58, 'MPD-SVY-STD-01', 'V-SM05-HYD-WL-PT-AB', 'V-HYD-WL', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('mab', 'Bekas / tanda muka air banjir', 'Drainase & air', 'point', 'V-SM02-HYD-FLOOD-PT-EXST', true, 'none', 'sumber=', 'mab sumber=warga', 59, 'MPD-SVY-STD-01', 'V-SM05-HYD-FLOOD-PT-AB', 'V-HYD-FLOOD', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('kla', 'Kolam / danau: tepi atas', 'Drainase & air', 'line', 'V-SM02-WATER-EDGE-LN-EXST', true, 'breakline', NULL, 'kla1', 60, 'MPD-SVY-STD-01', 'V-SM05-WATER-EDGE-LN-AB', 'V-HYD-POND-TOP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('klb', 'Kolam / danau: dasar', 'Drainase & air', 'line', 'V-SM02-BRK-POND-BED-LN-EXST', true, 'breakline', NULL, 'klb1', 61, 'MPD-SVY-STD-01', 'V-SM05-BRK-POND-BED-LN-AB', 'V-HYD-POND-BED', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('tga', 'Tanggul atas', 'Drainase & air', 'line', 'V-SM02-BRK-LEVEE-TOP-LN-EXST', true, 'breakline', NULL, 'tga1', 62, 'MPD-SVY-STD-01', 'V-SM05-BRK-LEVEE-TOP-LN-AB', 'V-HYD-LEVEE-TOP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('tgb', 'Tanggul bawah (kaki)', 'Drainase & air', 'line', 'V-SM02-BRK-LEVEE-TOE-LN-EXST', true, 'breakline', NULL, 'tgb1', 63, 'MPD-SVY-STD-01', 'V-SM05-BRK-LEVEE-TOE-LN-AB', 'V-HYD-LEVEE-TOE', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('rwa', 'Batas rawa / genangan', 'Drainase & air', 'polygon', 'V-SM02-SWAMP-PG-EXST', true, 'none', NULL, 'rwa1 c', 64, 'MPD-SVY-STD-01', 'V-SM05-SWAMP-PG-AB', 'V-HYD-SWMP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('bg', 'Bangunan permanen (sudut)', 'Bangunan & struktur', 'polygon', 'V-SM02-BLDG-PG-EXST', true, 'none', 'lt=jumlah lantai; fn=fungsi', 'bg1 c lt=2 fn=rumah', 65, 'MPD-SVY-STD-01', 'V-SM05-BLDG-AB-PG-AB', 'V-BLDG', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('bgs', 'Bangunan semi / non permanen', 'Bangunan & struktur', 'polygon', 'V-SM02-BLDG-TEMP-PG-EXST', true, 'none', 'fn=', 'bgs1 c', 66, 'MPD-SVY-STD-01', 'V-SM05-BLDG-TEMP-PG-AB', 'V-BLDG-TEMP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('bgr', 'Reruntuhan / pondasi bekas', 'Bangunan & struktur', 'polygon', 'V-SM02-BLDG-RUIN-PG-EXST', true, 'none', NULL, 'bgr1 c', 67, 'MPD-SVY-STD-01', 'V-SM05-BLDG-RUIN-PG-AB', 'V-BLDG-RUIN', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('pg', 'Pagar', 'Bangunan & struktur', 'line', 'V-SM02-FENCE-LN-EXST', true, 'none', 'jns=BRC/bata/kawat', 'pg1 jns=bata', 68, 'MPD-SVY-STD-01', 'V-SM05-FENCE-LN-AB', 'V-STRC-FENC', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('pw', 'Perimeter wall (tepi luar)', 'Bangunan & struktur', 'line', 'V-SM06-FENCE-LN-EXST', true, 'breakline', 'tg=tinggi', 'pw1 tg=2.5', 69, 'MPD-SVY-STD-01', 'V-SM05-PWALL-LN-AB', 'V-STRC-PWALL', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('dpa', 'Dinding penahan tanah: atas', 'Bangunan & struktur', 'line', 'V-SM02-BRK-RW-TOP-LN-EXST', true, 'breakline', 'jns=batu kali/L-shape/secant', 'dpa1 jns=batukali', 70, 'MPD-SVY-STD-01', 'V-SM05-BRK-RW-TOP-LN-AB', 'V-STRC-RW-TOP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('dpb', 'Dinding penahan tanah: bawah (kaki)', 'Bangunan & struktur', 'line', 'V-SM02-BRK-RW-TOE-LN-EXST', true, 'breakline', NULL, 'dpb1', 71, 'MPD-SVY-STD-01', 'V-SM05-BRK-RW-TOE-LN-AB', 'V-STRC-RW-TOE', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('tgg', 'Tangga', 'Bangunan & struktur', 'line', 'V-SM02-STRC-STAIR-LN-EXST', true, 'breakline', NULL, 'tgg1', 72, 'MPD-SVY-STD-01', 'V-SM05-STRC-STAIR-LN-AB', 'V-STRC-STAIR', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('gpr', 'Gapura / gerbang', 'Bangunan & struktur', 'point', 'V-SM06-GATE-PT-EXST', true, 'none', NULL, 'gpr', 73, 'MPD-SVY-STD-01', 'V-SM05-GATE-PT-AB', 'V-STRC-GATE', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('tug', 'Tugu / monumen', 'Bangunan & struktur', 'point', 'V-SM06-TUGU-PT-EXST', true, 'none', NULL, 'tug', 74, 'MPD-SVY-STD-01', 'V-SM05-TUGU-PT-AB', 'V-STRC-MONU', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('pos', 'Pos jaga', 'Bangunan & struktur', 'polygon', 'V-SM06-BLDG-POST-PG-EXST', true, 'none', NULL, 'pos1 c', 75, 'MPD-SVY-STD-01', 'V-SM05-BLDG-POST-PG-AB', 'V-BLDG-POST', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('lap', 'Lapangan olahraga (batas)', 'Bangunan & struktur', 'polygon', 'V-SM02-SITE-FIELD-PG-EXST', true, 'breakline', 'jns=', 'lap1 c', 76, 'MPD-SVY-STD-01', 'V-SM05-SITE-FIELD-PG-AB', 'V-SITE-FIELD', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('mkm', 'Makam / kuburan (batas area)', 'Bangunan & struktur', 'polygon', 'V-SM02-SITE-GRAVE-PG-EXST', true, 'none', 'jml=', 'mkm1 c', 77, 'MPD-SVY-STD-01', 'V-SM05-SITE-GRAVE-PG-AB', 'V-SITE-GRAVE', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('plank', 'Baliho / papan reklame', 'Bangunan & struktur', 'point', 'V-SM06-BILLBOARD-PT-EXST', true, 'none', 'jns=; ket=', 'plank ket=gerbang utama', 75, 'Tambahan LGIP', 'V-SM05-BILLBOARD-PT-AB', 'V-SITE-SIGN', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('tl', 'Tiang listrik (TM/TR)', 'Utilitas', 'point', 'V-SM06-ELP-PT-EXST', true, 'none', 'jns=TM/TR; no=', 'tl jns=TM no=12', 78, 'MPD-SVY-STD-01', 'V-SM05-ELP-PT-AB', 'V-UTIL-POLE-E', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('tt', 'Tiang telepon / fiber optik', 'Utilitas', 'point', 'V-SM06-POLE-TEL-PT-EXST', true, 'none', NULL, 'tt', 79, 'MPD-SVY-STD-01', 'V-SM05-POLE-TEL-PT-AB', 'V-UTIL-POLE-T', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('lpj', 'Lampu jalan / PJU', 'Utilitas', 'point', 'V-SM06-PJU-PT-EXST', true, 'none', NULL, 'lpj', 80, 'MPD-SVY-STD-01', 'V-SM05-PJU-PT-AB', 'V-UTIL-LGHT', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('trf', 'Trafo / gardu distribusi', 'Utilitas', 'point', 'V-SM06-TRAFO-PT-EXST', true, 'none', 'kva=', 'trf kva=200', 81, 'MPD-SVY-STD-01', 'V-SM05-TRAFO-PT-AB', 'V-UTIL-TRAF', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('pnl', 'Panel listrik', 'Utilitas', 'point', 'V-SM06-PANEL-PT-EXST', true, 'none', NULL, 'pnl', 82, 'MPD-SVY-STD-01', 'V-SM05-PANEL-PT-AB', 'V-UTIL-PNL', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('sut', 'Tower SUTT / SUTET (as kaki)', 'Utilitas', 'point', 'V-SM06-TOWER-HV-PT-EXST', true, 'none', 'no=; kv=', 'sut no=T45 kv=150', 83, 'MPD-SVY-STD-01', 'V-SM05-TOWER-HV-PT-AB', 'V-UTIL-TWR', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('kbu', 'Jalur kabel udara (as)', 'Utilitas', 'line', 'V-SM06-CABLE-OH-LN-EXST', true, 'none', 'kv=', 'kbu1', 84, 'MPD-SVY-STD-01', 'V-SM05-CABLE-OH-LN-AB', 'V-UTIL-CBL-OH', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('kbt', 'Jalur kabel tanam (as / penanda)', 'Utilitas', 'line', 'V-SM06-CABLE-UG-LN-EXST', true, 'none', 'kd=kedalaman', 'kbt1 kd=0.8', 85, 'MPD-SVY-STD-01', 'V-SM05-CABLE-UG-LN-AB', 'V-UTIL-CBL-UG', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('hhf', 'Handhole fiber optik / telekom', 'Utilitas', 'point', 'V-SM06-HH-PT-EXST', true, 'none', NULL, 'hhf', 86, 'MPD-SVY-STD-01', 'V-SM05-HH-PT-AB', 'V-UTIL-HH', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('bts', 'Tower BTS', 'Utilitas', 'point', 'V-SM06-BTS-PT-EXST', true, 'none', NULL, 'bts', 87, 'MPD-SVY-STD-01', 'V-SM05-BTS-PT-AB', 'V-UTIL-BTS', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('pda', 'Pipa air bersih (as / penanda)', 'Utilitas', 'line', 'V-SM06-PIPE-WTR-LN-EXST', true, 'none', 'd=; kd=', 'pda1 d=0.15', 88, 'MPD-SVY-STD-01', 'V-SM05-PIPE-WTR-LN-AB', 'V-UTIL-WTR', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('vla', 'Valve air', 'Utilitas', 'point', 'V-SM06-VALVE-PT-EXST', true, 'none', NULL, 'vla', 89, 'MPD-SVY-STD-01', 'V-SM05-VALVE-PT-AB', 'V-UTIL-WTR-VLV', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('mta', 'Meter air', 'Utilitas', 'point', 'V-SM06-WTR-MTR-PT-EXST', true, 'none', NULL, 'mta', 90, 'MPD-SVY-STD-01', 'V-SM05-WTR-MTR-PT-AB', 'V-UTIL-WTR-MTR', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('hdr', 'Hidran', 'Utilitas', 'point', 'V-SM06-HYDRANT-PT-EXST', true, 'none', NULL, 'hdr', 91, 'MPD-SVY-STD-01', 'V-SM05-HYDRANT-PT-AB', 'V-UTIL-HYDR', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('pgs', 'Pipa gas (as / penanda)', 'Utilitas', 'line', 'V-SM06-PIPE-GAS-LN-EXST', true, 'none', 'd=', 'pgs1', 92, 'MPD-SVY-STD-01', 'V-SM05-PIPE-GAS-LN-AB', 'V-UTIL-GAS', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('vlg', 'Valve gas', 'Utilitas', 'point', 'V-SM06-VALVE-GAS-PT-EXST', true, 'none', NULL, 'vlg', 93, 'MPD-SVY-STD-01', 'V-SM05-VALVE-GAS-PT-AB', 'V-UTIL-GAS-VLV', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('msw', 'Manhole sewer', 'Utilitas', 'point', 'V-SM06-MH-SWR-PT-EXST', true, 'none', 'inv=; kd=', 'msw kd=2.10', 94, 'MPD-SVY-STD-01', 'V-SM05-MH-SWR-PT-AB', 'V-UTIL-SWR-MH', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('psw', 'Pipa sewer (as)', 'Utilitas', 'line', 'V-SM06-PIPE-SWR-LN-EXST', true, 'none', 'd=; inv=', 'psw1 d=0.25', 95, 'MPD-SVY-STD-01', 'V-SM05-PIPE-SWR-LN-AB', 'V-UTIL-SWR', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('ipl', 'IPAL / STP (batas)', 'Utilitas', 'polygon', 'V-SM06-STP-PG-EXST', true, 'none', NULL, 'ipl1 c', 96, 'MPD-SVY-STD-01', 'V-SM05-STP-PG-AB', 'V-UTIL-STP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('cctv', 'Kamera CCTV', 'Utilitas', 'point', 'V-SM06-CCTV-PT-EXST', true, 'none', NULL, 'cctv', 97, 'MPD-SVY-STD-01', 'V-SM05-CCTV-PT-AB', 'V-UTIL-CCTV', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('fo', 'Fiber optik (jalur kabel / penanda)', 'Utilitas', 'line', 'V-SM06-FIBER-LN-EXST', true, 'none', 'kd=kedalaman', 'fo1 b kd=0.8', 85, 'Tambahan LGIP', 'V-SM05-FIBER-LN-AB', 'V-UTIL-FO', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('phn', 'Pohon (batang)', 'Vegetasi & tutupan lahan', 'point', 'V-SM02-TREE-PT-EXST', true, 'none', 'd=diameter batang; t=tinggi; jns=', 'phn d=0.35 t=12 jns=mangga', 98, 'MPD-SVY-STD-01', 'V-SM05-TREE-PT-AB', 'V-VEG-TREE', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('phb', 'Pohon besar / dilindungi (d ≥ 0,5 m)', 'Vegetasi & tutupan lahan', 'point', 'V-SM02-TREE-L-PT-EXST', true, 'none', 'd=; t=; jns=', 'phb d=0.80 jns=beringin', 99, 'MPD-SVY-STD-01', 'V-SM05-TREE-L-PT-AB', 'V-VEG-TREE-L', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('rpn', 'Rumpun bambu / pisang (batas)', 'Vegetasi & tutupan lahan', 'polygon', 'V-SM02-VEG-CLMP-PG-EXST', true, 'none', 'jns=', 'rpn1 c jns=bambu', 100, 'MPD-SVY-STD-01', NULL, 'V-VEG-CLMP', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('smk', 'Batas semak / belukar', 'Vegetasi & tutupan lahan', 'polygon', 'V-SM02-VEG-SHRB-PG-EXST', true, 'none', NULL, 'smk1 c', 101, 'MPD-SVY-STD-01', NULL, 'V-VEG-SHRB', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('kbn', 'Batas kebun / perkebunan', 'Vegetasi & tutupan lahan', 'polygon', 'V-SM02-VEG-ORCH-PG-EXST', true, 'none', 'jns=', 'kbn1 c jns=sawit', 102, 'MPD-SVY-STD-01', NULL, 'V-VEG-ORCH', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('htn', 'Batas hutan / vegetasi rapat', 'Vegetasi & tutupan lahan', 'polygon', 'V-SM02-VEG-FRST-PG-EXST', true, 'none', NULL, 'htn1 c', 103, 'MPD-SVY-STD-01', NULL, 'V-VEG-FRST', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('swh', 'Batas sawah', 'Vegetasi & tutupan lahan', 'polygon', 'V-SM02-LC-PADDY-PG-EXST', true, 'none', NULL, 'swh1 c', 104, 'MPD-SVY-STD-01', NULL, 'V-LC-PADDY', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('rmp', 'Batas rumput / taman', 'Vegetasi & tutupan lahan', 'polygon', 'V-SM02-LC-LAWN-PG-EXST', true, 'none', NULL, 'rmp1 c', 105, 'MPD-SVY-STD-01', 'V-SM05-LC-LAWN-PG-AB', 'V-LC-LAWN', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('lht', 'Lahan terbuka / tanah kosong (batas)', 'Vegetasi & tutupan lahan', 'polygon', 'V-SM02-LC-OPEN-PG-EXST', true, 'none', NULL, 'lht1 c', 106, 'MPD-SVY-STD-01', NULL, 'V-LC-OPEN', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('bwi', 'Bouwplank infrastruktur (as/offset)', 'Konstruksi & validasi', 'point', 'V-SM04-BWP-INF-PT-EXST', true, 'none', 'ref=STA / elemen DED', 'bwi ref=STA0+250', 107, 'MPD-SVY-STD-01', NULL, 'V-CONS-BWP-INF', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('bwu', 'Bouwplank unit (as kolom/dinding)', 'Konstruksi & validasi', 'point', 'V-SM04-BWP-UNIT-PT-EXST', true, 'none', 'nm=blok-no unit', 'bwu nm=C5-12', 108, 'MPD-SVY-STD-01', NULL, 'V-CONS-BWP-UNIT', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('pl', 'Peil ±0,00 lantai rencana (cek)', 'Konstruksi & validasi', 'point', 'V-SM04-PEIL-PT-EXST', true, 'none', 'nm=unit', 'pl nm=C5-12', 109, 'MPD-SVY-STD-01', NULL, 'V-CONS-PEIL', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('gsb', 'Garis sempadan bangunan (titik cek)', 'Konstruksi & validasi', 'point', 'V-SM04-GSB-PT-EXST', true, 'none', 'nm=unit', 'gsb nm=C5-12', 110, 'MPD-SVY-STD-01', NULL, 'V-CONS-GSB', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('kv', 'Sudut kavling', 'Konstruksi & validasi', 'point', 'V-SM04-LOT-PT-EXST', true, 'none', 'nm=blok-no', 'kv nm=C5-12', 111, 'MPD-SVY-STD-01', NULL, 'V-CONS-LOT', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('stk', 'Titik stake-out umum', 'Konstruksi & validasi', 'point', 'V-SM04-STK-CHECK-PT-EXST', true, 'none', 'ref=titik desain', 'stk ref=D-104', 112, 'MPD-SVY-STD-01', NULL, 'V-CONS-STK', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('fgl', 'Finish grade level (grading)', 'Konstruksi & validasi', 'point', 'V-SM05-LEVEL-AB-PT-AB', true, 'spot', NULL, 'fgl', 113, 'MPD-SVY-STD-01', NULL, 'V-CONS-FGL', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('sgr', 'Subgrade / lapis pondasi', 'Konstruksi & validasi', 'point', 'V-SM05-SUBG-PT-AB', true, 'spot', 'lps=lapis', 'sgr lps=LPA', 114, 'MPD-SVY-STD-01', NULL, 'V-CONS-SUBG', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('inv', 'Invert pipa / saluran (titik cek)', 'Konstruksi & validasi', 'point', 'V-SM05-INV-PT-AB', true, 'none', 'ref=segmen', 'inv ref=S12-S13', 115, 'MPD-SVY-STD-01', NULL, 'V-CONS-INV', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('kdk', 'Kedalaman kabel / pipa (titik cek)', 'Konstruksi & validasi', 'point', 'V-SM05-DEPTH-PT-AB', true, 'none', 'kd=', 'kdk kd=0.85', 116, 'MPD-SVY-STD-01', NULL, 'V-CONS-DEPTH', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('twl', 'Top wall / bekisting sebelum cor (cek)', 'Konstruksi & validasi', 'point', 'V-SM05-TOPW-PT-AB', true, 'none', 'ref=segmen dinding', 'twl ref=PW-07', 117, 'MPD-SVY-STD-01', NULL, 'V-CONS-TOPW', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('ft', 'Titik foto dokumentasi', 'QA & khusus', 'point', 'V-SM02-QA-PHOTO-PT-TEMP', true, 'none', 'no=no. foto', 'ft no=IMG_0231', 118, 'MPD-SVY-STD-01', NULL, 'V-QA-PHOTO', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('obs', 'Lokasi obstruksi sinyal (tidak dapat FIX)', 'QA & khusus', 'point', 'V-SM02-QA-OBST-PT-TEMP', true, 'none', 'ket=', 'obs ket=tajuk rapat', 119, 'MPD-SVY-STD-01', NULL, 'V-QA-OBST', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('xx', 'Titik salah / dibatalkan (diabaikan saat olah)', 'QA & khusus', 'point', 'V-SM02-QA-VOID-PT-TEMP', true, 'none', 'ket=alasan', 'xx ket=pole miring', 120, 'MPD-SVY-STD-01', NULL, 'V-QA-VOID', NULL);
INSERT INTO public.survey_code_dictionary VALUES ('nt', 'Catatan lapangan pada posisi', 'QA & khusus', 'point', 'V-SM02-QA-NOTE-PT-TEMP', true, 'none', 'ket=', 'nt ket=akses ditutup', 121, 'MPD-SVY-STD-01', NULL, 'V-QA-NOTE', NULL);


--
-- Name: regions_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.regions_id_seq', 3, true);


--
-- PostgreSQL database dump complete
--


set session_replication_role = origin;
