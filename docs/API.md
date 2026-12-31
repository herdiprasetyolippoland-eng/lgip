# API LINTANG

Disusun otomatis oleh `migrasi/daftar_api.py` dari database dengan skrip sampai 93. Jangan disunting tangan.

- **Alamat:** `<SUPABASE_URL>/rest/v1`. Tabel: `GET|POST|PATCH|DELETE /<nama>`. Fungsi: `POST /rpc/<nama>` dengan isi JSON.
- **Kepala permintaan:** `apikey` (kunci anon) dan `Authorization: Bearer <token pengguna>`. Token didapat dari `<SUPABASE_URL>/auth/v1/token?grant_type=password`.
- **Hak:** daftar ini hanya menunjukkan apa yang boleh dipanggil. Baris yang terlihat dan perubahan yang diterima tetap ditentukan peran dan wilayah kerja pengguna.
- **Galat:** `P0001` pesan aturan LINTANG dalam bahasa Indonesia, `42501` tidak berhak, `22P02` format isian salah, HTTP 401 token tidak sah.
- **Versi:** belum ada nomor versi API. Nama dan masukan fungsi yang sudah dipakai aplikasi tidak diubah; perubahan dibuat sebagai fungsi baru.

## Fungsi (253)

| Fungsi | Masukan | Hasil | Sifat | Dipakai | Keterangan |
|---|---|---|---|---|---|
| `_save_run` | p_project uuid, p_kind text, p_params jsonb, p_result jsonb, p_geo jsonb | jsonb | ubah | server |  |
| `_utm` | p_project uuid | integer | baca | server |  |
| `accept_job` | p_assignment uuid | timestamp with time zone | ubah | Portal, HP |  |
| `ajukan_job` | p_id uuid, p jsonb, p_alasan text | text | ubah | Portal, HP |  |
| `alat_job` | p_job uuid | jsonb | baca | Portal, HP |  |
| `alert_act` | p_alert uuid, p_action text, p_note text | void | ubah | Portal, HP |  |
| `asal_usul` | p uuid | jsonb | baca | Portal |  |
| `atur_bawaan_hak` | p_peran text, p_kode text, p_izin boolean | void | ubah | Portal |  |
| `atur_hak` | p_user uuid, p_kode text, p_izin boolean | void | ubah | Portal, HP |  |
| `atur_izin_job` | p_user uuid, p_izin boolean | void | ubah | Portal |  |
| `atur_kunci_versi` | p_aktif boolean | jsonb | ubah | Portal |  |
| `atur_rilis` | p_aksi text | jsonb | ubah | Portal |  |
| `aturan_blok` | p_blok uuid | jsonb | baca | HP |  |
| `aturan_qa` | – | jsonb | baca | HP |  |
| `bagian_berkas` | p_peran text, p_format text, p_name text | text | baca | server |  |
| `bagian_cek` | p_job uuid, p_bagian text, p_ok boolean, p_note text | void | ubah | Portal, HP |  |
| `banding_area` | p uuid, p_geojson jsonb, p_epsg integer | jsonb | ubah | Portal |  |
| `batal_job` | p_job uuid, p_alasan text | void | ubah | Portal |  |
| `batas_geojson` | p_draf boolean | jsonb | baca | Portal |  |
| `batas_masuk` | p jsonb | jsonb | ubah | Portal |  |
| `batas_sahkan` | p_id uuid, p_setuju boolean, p_alasan text | jsonb | ubah | Portal |  |
| `batas_serah` | d date | date | baca | server |  |
| `berkas_alat_ubah` | p_file uuid, p_alat uuid[] | integer | ubah | Portal |  |
| `bind_analysis` | p_run uuid, p_assignment uuid | void | ubah | Portal |  |
| `blok_lokasi` | – | jsonb | baca | Portal |  |
| `blok_ringkas` | p_loc uuid | jsonb | baca | Portal |  |
| `blok_tumpang` | p_min numeric | TABLE(a uuid, nama_a text, kelas_a text, b uuid, nama_b text, kelas_b text, luas_m2 numeri | baca | Portal |  |
| `boleh_ajukan_job` | – | boolean | baca | Portal, HP |  |
| `boundary_preview` | p_geojson jsonb, p_epsg integer | jsonb | baca | Portal |  |
| `can_process` | – | boolean | baca | server |  |
| `can_see_assignment` | a uuid | boolean | baca | server |  |
| `can_see_project` | p uuid | boolean | baca | server |  |
| `can_see_region` | r smallint | boolean | baca | server |  |
| `cancel_job` | p_job uuid | void | ubah | Portal |  |
| `cari_input` | p uuid | jsonb | baca | Portal |  |
| `catat_aktivitas` | p jsonb | jsonb | ubah | Portal, HP |  |
| `catat_ba` | p jsonb | text | ubah | HP |  |
| `catat_cek` | p jsonb | boolean | ubah | HP |  |
| `catat_ekspor` | p jsonb | void | ubah | Portal, HP |  |
| `catat_isu` | p jsonb | uuid | ubah | HP |  |
| `catat_pdp` | p jsonb | void | ubah | Portal, HP |  |
| `catat_versi` | p_versi text, p_perangkat text | void | ubah | HP |  |
| `catatan_terrain_kirim` | p_surface uuid, p_job uuid | integer | ubah | Portal |  |
| `catatan_terrain_simpan` | p jsonb | uuid | ubah | Portal |  |
| `catatan_terrain_tutup` | p_id uuid, p_batal boolean, p_hasil text | text | ubah | Portal, HP |  |
| `cc_executive_summary` | – | text | baca | Portal |  |
| `cc_recommendations` | – | TABLE(priority integer, category text, subject text, finding text, recommendation text) | baca | Portal, HP |  |
| `cek_alat` | p_kode text | jsonb | baca | HP |  |
| `cek_ba` | p_kode text | jsonb | baca | Portal, HP |  |
| `cek_permintaan` | p_nomor text, p_lacak text | jsonb | baca, tanpa login | Portal |  |
| `cek_setuju` | – | jsonb | baca | Portal, HP |  |
| `chat_boleh` | p_pic uuid | boolean | baca | server |  |
| `chat_dibaca` | p_ruang text | void | ubah | Portal, HP |  |
| `chat_isi` | p_pic uuid | jsonb | baca | Portal, HP |  |
| `chat_ruang` | – | jsonb | baca | Portal, HP |  |
| `claim_first_admin` | – | text | ubah | Portal | Hanya untuk pemasangan baru: berlaku selama belum ada admin maupun Section Head (v2.4.1). |
| `code_base` | p text | text | baca | server |  |
| `create_processed_version` | p_raw_file uuid, p_opts jsonb | uuid | ubah | Portal, HP |  |
| `daftar_hak` | – | jsonb | baca | Portal, HP |  |
| `daftar_usulan` | – | jsonb | baca | Portal, HP |  |
| `data_kerja` | p uuid | jsonb | baca | Portal, HP |  |
| `decide` | p_entity text, p_id uuid, p_decision text, p_note text | uuid | ubah | Portal, HP |  |
| `desain_ajukan` | p jsonb | jsonb | ubah | Portal |  |
| `desain_banding` | a uuid, b uuid | uuid | ubah | Portal |  |
| `desain_batal` | p uuid | void | ubah | Portal |  |
| `desain_buka` | p jsonb | uuid | ubah | Portal |  |
| `desain_daftar` | – | jsonb | baca | Portal |  |
| `desain_param_atur` | p jsonb | void | ubah | Portal |  |
| `desain_rinci` | p uuid | jsonb | baca | Portal |  |
| `desain_tarik` | p uuid, p_alasan text | void | ubah | Portal |  |
| `dp_blocks` | – | SETOF uuid | baca | server |  |
| `dp_sees_user` | u uuid | boolean | baca | server |  |
| `eg_acuan_pilih` | p jsonb | void | ubah | Portal |  |
| `enqueue_job` | p_project uuid, p_kind text, p_inputs uuid[], p_params jsonb | uuid | ubah | Portal, HP |  |
| `equipment_cal_status` | p_equipment uuid, p_on date | text | baca | server |  |
| `equipment_out` | p_equipment uuid, p_personnel uuid, p_assignment uuid, p_note text | void | ubah | Portal, HP |  |
| `equipment_usable` | p_equipment uuid, p_on date | boolean | baca | server |  |
| `field_files` | – | SETOF uuid | baca | server |  |
| `foto_job` | p uuid | jsonb | baca | Portal, HP |  |
| `foto_titik` | p uuid, p_path text, p_hapus boolean | void | ubah | Portal |  |
| `gambar_baca` | p_design uuid, p_file uuid | uuid | ubah | Portal |  |
| `hak` | p_kode text | boolean | baca | server |  |
| `hak_saya` | – | jsonb | baca | Portal, HP |  |
| `handover_receive` | p_id uuid | void | ubah | Portal, HP |  |
| `handover_return` | p_id uuid, p_note text | void | ubah | Portal, HP |  |
| `hapus_job` | p_job uuid, p_alasan text | void | ubah | Portal |  |
| `hari_kerja_berikut` | p_user uuid, p_tgl date | date | baca | Portal | Hari kerja berikutnya untuk seseorang, melewati akhir pekan, hari libur, dan cutinya (v3.3.1) |
| `hari_kerja_ke` | p_mulai date, p_hari integer, p_penuh boolean | date | baca | server |  |
| `hari_libur` | d date | text | baca | server |  |
| `harian_otomatis` | p_tgl date | jsonb | baca | Portal |  |
| `has_role` | VARIADIC roles app_role[] | boolean | baca | server |  |
| `hasil_job` | p uuid | jsonb | baca | Portal, HP |  |
| `hold_job` | p_assignment uuid, p_hold boolean, p_reason text | void | ubah | Portal, HP |  |
| `import_scope` | p_blok jsonb, p_sow jsonb | jsonb | ubah | Portal |  |
| `ingatkan_versi` | – | integer | ubah | Portal, HP |  |
| `input_lepas` | p_id uuid | void | ubah | Portal |  |
| `input_tambah` | p jsonb | uuid | ubah | Portal |  |
| `input_tautkan` | p uuid, p_file uuid, p_jenis text | uuid | ubah | Portal |  |
| `integritas_periksa` | – | jsonb | ubah | Portal |  |
| `is_all_region` | – | boolean | baca | server |  |
| `is_doc_file` | p_name text | boolean | baca | server |  |
| `is_field_role` | – | boolean | baca | server |  |
| `is_manager` | – | boolean | baca | server |  |
| `is_scoped` | – | boolean | baca | server |  |
| `is_section_head` | – | boolean | baca | server |  |
| `izin_koordinat` | – | boolean | baca | Portal |  |
| `jaga_versi` | – | void | baca, tanpa login | server |  |
| `jam_tanpa_libur` | a timestamp with time zone, b timestamp with time zone | numeric | baca | server |  |
| `jawab_instruksi` | p jsonb | text | ubah | Portal, HP |  |
| `job_aktif` | – | jsonb | baca | Portal, HP |  |
| `job_bagian` | p uuid | jsonb | baca | Portal, HP |  |
| `job_facts` | p_assignment uuid | jsonb | baca | server |  |
| `job_info` | p uuid | jsonb | baca | Portal |  |
| `job_kolom_periksa` | – | jsonb | baca | Portal |  |
| `job_kolom_samakan` | – | jsonb | ubah | Portal |  |
| `job_object_code` | p text | text | baca | server |  |
| `job_points` | p uuid | jsonb | baca | Portal, HP |  |
| `job_result` | p uuid | jsonb | baca | Portal, HP |  |
| `job_room` | p uuid | jsonb | baca | Portal, HP |  |
| `job_rooms` | – | jsonb | baca | Portal, HP |  |
| `job_ukuran` | p uuid | jsonb | baca | HP |  |
| `kamus_data` | – | jsonb | baca | Portal |  |
| `kegiatan_hari` | p_tgl date, p_user uuid | jsonb | baca | HP |  |
| `kembalikan_alat` | p_equipment uuid, p_kondisi text, p_note text | void | ubah | HP |  |
| `kendali_buka` | p_kunci text | jsonb | ubah, tanpa login | Portal |  |
| `kesehatan_sistem` | – | jsonb | baca | Portal |  |
| `kesesuaian_job` | p uuid | jsonb | baca | Portal |  |
| `kesesuaian_rinci` | p uuid | jsonb | baca | Portal |  |
| `kesesuaian_sahkan` | p uuid, p_catatan text | jsonb | ubah | Portal |  |
| `ketelitian_simpan` | p jsonb | void | ubah | Portal |  |
| `kirim_instruksi` | p jsonb | uuid | ubah | Portal, HP |  |
| `kirim_permintaan` | p_kunci text, p jsonb | jsonb | ubah, tanpa login | Portal |  |
| `km_crs` | e double precision, n double precision, p_epsg integer, p_lat double precision, p_lon double precision | double precision | baca | server |  |
| `kontrol_qa` | p_hari integer | jsonb | baca | Portal, HP |  |
| `kontrol_serah` | p uuid, p_ids uuid[] | jsonb | ubah | Portal |  |
| `kpi_asisten` | p_bulan date | jsonb | baca | Portal |  |
| `kpi_ast` | p_user uuid, p_bulan date, k text | numeric | baca | server |  |
| `kpi_lag` | actual numeric, target numeric | numeric | baca | server |  |
| `kpi_pct` | actual numeric, target numeric | numeric | baca | server |  |
| `kpi_role_ok` | – | boolean | baca | server |  |
| `kpi_sh` | p_bulan date | jsonb | baca | Portal, HP |  |
| `kpi_t` | k text | numeric | baca | server |  |
| `kpi_tampil` | p_bulan date | jsonb | baca | HP |  |
| `kpi_visible` | u uuid | boolean | baca | server |  |
| `laporan_bulanan` | p_bulan date | jsonb | baca | Portal |  |
| `layer_geojson` | p_layer uuid, p_limit integer | jsonb | baca | Portal |  |
| `layer_visible` | l uuid | boolean | baca | server |  |
| `lihat_lama` | p uuid | boolean | baca | server |  |
| `location_new` | p_region smallint, p_name text | uuid | ubah | Portal, HP |  |
| `merge_location` | p_from uuid, p_to uuid | integer | ubah | Portal |  |
| `my_personnel` | – | uuid | baca | server |  |
| `my_region` | – | smallint | baca | server |  |
| `my_role` | – | app_role | baca | server |  |
| `my_scope` | – | jsonb | baca | Portal, HP |  |
| `nc_putus` | p jsonb | void | ubah | Portal |  |
| `nonaktif_titik` | p uuid | void | ubah | Portal |  |
| `olah_rekap` | p_hari integer | jsonb | baca | Portal |  |
| `olah_rincian` | p_galat uuid | text | baca | Portal |  |
| `olah_tinjau` | p_job uuid, p_aksi text, p_catatan text | jsonb | ubah | Portal |  |
| `on_leave` | u uuid, d date | boolean | baca | server |  |
| `opsi_baru` | p_grup text, p_nama text, p_kode text, p_sifat text, p_prioritas integer | text | ubah | Portal, HP |  |
| `opsi_nama` | g text, k text | text | baca | server |  |
| `papan_unit` | p_loc uuid | jsonb | baca | Portal |  |
| `param_periksa` | p_jenis text, p_params jsonb | jsonb | baca | server |  |
| `parse_point_code` | p_text text | TABLE(code text, line_no integer, ctrl text, attrs jsonb, known boolean) | baca | Portal |  |
| `patok_usul_batas` | p uuid, p_metode text | jsonb | ubah | Portal |  |
| `pemakai_alat` | p uuid | TABLE(nama text, profil uuid, job uuid, kode text, sejak timestamp with time zone) | baca | server |  |
| `perbarui_landbank` | p uuid | jsonb | ubah | Portal |  |
| `perkiraan` | s jsonb, p_due date | jsonb | baca | Portal, HP |  |
| `permintaan_buka` | p_kunci text | jsonb | baca, tanpa login | Portal |  |
| `prakiraan` | – | jsonb | baca | Portal |  |
| `prioritas_klas` | p text | smallint | baca, tanpa login | server |  |
| `produk_tarik` | p uuid, p_alasan text | jsonb | ubah | Portal |  |
| `project_coverage` | p_project uuid, p_cell_m numeric | TABLE(cells_total integer, cells_covered integer, cover_pct numeric) | baca | Portal |  |
| `propose_job` | p_id uuid, p_project uuid, p_title text, p_description text, p_job_type text, p_work_date date, p_due_date date, p_team uuid[], p_target_points integer, p_work_order uuid, p_reason text, p_location text, p_object text, p_opsi jsonb | uuid | ubah | Portal, HP |  |
| `proses_permintaan` | p_id uuid, p_aksi text, p jsonb | jsonb | ubah | Portal, HP |  |
| `publikasikan` | p uuid | void | ubah | Portal, HP |  |
| `pulih_job` | p_job uuid | void | ubah | Portal |  |
| `putus_usulan` | p_id uuid, p_setuju boolean, p_catatan text, p jsonb | text | ubah | Portal |  |
| `qa_release` | p_file uuid, p_note text | void | ubah | Portal, HP |  |
| `realisasi_job` | p uuid | jsonb | baca | Portal |  |
| `region_today` | r smallint | date | baca | server |  |
| `rekap_data` | – | jsonb | baca | Portal |  |
| `repository_berkas` | p uuid | jsonb | baca | Portal |  |
| `repository_daftar` | p_ids uuid[], p_folder text | jsonb | baca | Portal |  |
| `request_change` | p_table text, p_key text, p_action text, p_payload jsonb, p_reason text | uuid | ubah | Portal |  |
| `request_qfield_package` | p_assignment uuid | uuid | ubah | Portal, HP |  |
| `retensi_lihat` | – | jsonb | baca | Portal |  |
| `retry_job` | p_job uuid | uuid | ubah | Portal |  |
| `riwayat_tahap` | p_job uuid | jsonb | baca | Portal |  |
| `riwayat_titik` | p uuid | TABLE(at timestamp with time zone, oleh text, aksi text, lama jsonb, baru jsonb) | baca | Portal |  |
| `role_sow` | p text | text[] | baca | server |  |
| `rotate_assignment` | p_assignment uuid, p_new_pic uuid, p_team uuid[], p_reason text | void | ubah | Portal, HP |  |
| `run_monitoring_now` | – | jsonb | ubah | Portal |  |
| `run_qaqc` | p_file uuid | uuid | ubah | Portal, HP |  |
| `sa_boundary_compare` | p_project uuid, p_ref_feature bigint, p_survey_feature bigint | jsonb | ubah | Portal |  |
| `sa_buffer` | p_project uuid, p_layer uuid, p_distance numeric | jsonb | ubah | Portal |  |
| `sa_intersect` | p_project uuid, p_layer_a uuid, p_layer_b uuid | jsonb | ubah | Portal |  |
| `sa_landuse` | p_project uuid, p_layer uuid, p_attr text | jsonb | ubah | Portal |  |
| `sa_masterplan` | p_project uuid, p_layer uuid, p_status_attr text, p_min_density numeric | jsonb | ubah | Portal |  |
| `sa_measure` | p_project uuid, p_geojson jsonb | jsonb | ubah | Portal |  |
| `seri_rapi` | p text | text | baca | server |  |
| `set_alert_rule` | p_code text, p_active boolean, p_batas numeric | void | ubah | Portal |  |
| `set_boundary` | p_location uuid, p_project uuid, p_geojson jsonb, p_epsg integer, p_source text | jsonb | ubah | Portal |  |
| `set_crs` | p uuid, p_epsg integer, p_alasan text | integer | ubah | Portal |  |
| `set_file_role` | p_file uuid, p_peran text | void | ubah | Portal |  |
| `set_izin_koordinat` | p_ya boolean, p_ket text | void | ubah | Portal |  |
| `set_scope` | p_location uuid, p_duty text, p_people uuid[] | void | ubah | Portal, HP |  |
| `set_spek` | p uuid, p_spek jsonb | void | ubah | Portal |  |
| `set_status_alat` | p_equipment uuid, p_status text, p_note text, p_until date | void | ubah | Portal, HP |  |
| `set_titik` | p jsonb, p_sumber text | jsonb | ubah | Portal |  |
| `set_user_access` | p_user uuid, p_role app_role, p_region smallint, p_active boolean | void | ubah | Portal, HP |  |
| `setujui_banyak` | p jsonb | jsonb | ubah | Portal, HP |  |
| `setujui_data` | p_job uuid, p_hasil text, p_note text | void | ubah | Portal, HP |  |
| `siap_data_lama` | p_blok uuid, p_sidik text[] | jsonb | ubah | HP |  |
| `simpan_cek_lokal` | p jsonb | uuid | ubah | Portal |  |
| `simpan_data_lama` | p jsonb | jsonb | ubah | HP |  |
| `simpan_titik` | p jsonb | jsonb | ubah | Portal |  |
| `status_versi` | – | jsonb | baca | Portal, HP |  |
| `storage_foreign` | p_name text | boolean | baca | server |  |
| `storage_project` | p_name text | uuid | baca | server |  |
| `studio_saya` | p text | boolean | baca | server |  |
| `submit_job` | p_assignment uuid, p_note text | void | ubah | Portal, HP |  |
| `surface_contours_geojson` | p_surface uuid, p_major_only boolean | jsonb | baca | Portal |  |
| `surface_gorong` | p_surface uuid, p_garis jsonb | integer | ubah | Portal |  |
| `tanggapi_isu` | p uuid, p_teks text | void | ubah | Portal, HP |  |
| `tanya` | p_kode text, p jsonb | jsonb | baca | Portal |  |
| `tarik_ba` | p_kode text, p_alasan text | void | ubah | Portal |  |
| `tarik_data_lama` | p_id uuid, p_alasan text | void | ubah | Portal |  |
| `tarik_usulan` | p_id uuid | void | ubah | Portal, HP |  |
| `tautan_bagikan` | – | jsonb | baca | Portal, HP |  |
| `tautan_kendali` | p_ganti boolean, p_aktif boolean | jsonb | ubah | Portal |  |
| `tautan_permintaan` | p_ganti boolean, p_aktif boolean | jsonb | ubah | Portal, HP |  |
| `titik_ajukan` | p jsonb | jsonb | ubah | Portal |  |
| `titik_asli` | p uuid | void | ubah | Portal |  |
| `titik_proyek` | p uuid | bigint | baca | server |  |
| `titik_terkini` | – | jsonb | baca | Portal |  |
| `titik_terlihat` | – | SETOF uuid | baca | server |  |
| `toleransi_simpan` | p jsonb | uuid | ubah | Portal |  |
| `toleransi_tetapkan` | p_tahap text | integer | ubah | Portal |  |
| `transfer_equipment` | p_ids uuid[], p_region smallint, p_holder uuid, p_note text | integer | ubah | Portal |  |
| `tugas_data_kerja` | – | jsonb | baca | Portal, HP |  |
| `uji_surface_simpan` | p jsonb | uuid | ubah | Portal |  |
| `unit_hp` | p uuid | jsonb | baca | HP |  |
| `validasi_lepas` | p_file uuid, p_catatan text | jsonb | ubah | Portal |  |
| `versi_android` | – | jsonb | baca, tanpa login | Portal, HP |  |
| `versi_angka` | p text | integer | baca, tanpa login | server |  |
| `visible_jobs` | – | SETOF uuid | baca | server |  |
| `visible_locations` | – | SETOF uuid | baca | server |  |
| `visible_people` | – | SETOF uuid | baca | server |  |
| `visible_projects` | – | SETOF uuid | baca | server |  |
| `wib_today` | – | date | baca | server |  |
| `wo_can_create` | – | boolean | baca | Portal, HP |  |

## Tabel dan tampilan (153)

| Nama | Jenis | Hak lewat API | Keterangan |
|---|---|---|---|
| `aktivitas` | tabel | select | Catatan kegiatan harian petugas (mulai, status, selesai, kegiatan di luar job); bahan laporan harian |
| `alert_actions` | tabel | select, insert, update, delete | Tindak lanjut atas peringatan: siapa menangani, kapan, catatan |
| `alert_rules` | tabel | select, insert, update, delete | Aturan pembuat peringatan otomatis beserta ambang dan tingkat keparahannya |
| `alerts` | tabel | select, insert, update, delete | Peringatan yang sedang atau pernah aktif (kalibrasi lewat, job terlambat, dan lain-lain) |
| `analysis_runs` | tabel | select, insert, update, delete | Riwayat analisis spasial yang dijalankan dari Portal |
| `app_setting` | tabel | select, insert, update | Pengaturan aplikasi berbentuk kunci dan nilai (versi Android, sakelar aturan, detak worker) |
| `approvals` | tabel | select, insert, update, delete | Antrean dan keputusan persetujuan Section Head |
| `arsip_job` | tabel | select | Arsip job yang sudah selesai dan diterbitkan ke Repository |
| `assignment_rotations` | tabel | select, insert, update, delete | Riwayat pergantian PIC atau anggota tim pada sebuah job |
| `assignments` | tabel | select, insert, update, delete | Job: satu pekerjaan survey atau studio dari terbit sampai selesai; tabel inti alur kerja |
| `audit_log` | tabel | select, insert, update, delete | Jejak audit: setiap perubahan data penting, nilai lama dan baru, pelaku, waktu |
| `ba_terbit` | tabel | select | Berita acara yang sudah diterbitkan beserta nomor dan pihaknya |
| `blok_batas` | tabel | select | Batas blok sebagai poligon berversi (v2.9.2); satu blok satu batas berstatus berlaku |
| `blok_batas_titik` | tabel | select | Sudut batas (patok) tiap versi batas, dengan koordinat asal dan lintang bujur |
| `catatan_terrain` | tabel | select | Titik atau area di surface yang perlu diukur ulang atau diperiksa; ditandai Data Processing, dikirim ke PIC job lapangan (v3.8.0) |
| `cek_lokal` | tabel | select | Hasil pemeriksaan QA/QC awal yang dijalankan di HP sebelum data dikirim |
| `change_requests` | tabel | select, insert, update, delete | Permintaan perubahan atas data atau job yang butuh keputusan |
| `chat_messages` | tabel | select, insert | Pesan percakapan per job antara PIC, Data Processing dan Section Head |
| `contours` | tabel | select, insert, update, delete | Garis kontur hasil olah worker, per surface |
| `data_handovers` | tabel | select, insert, update, delete | Kiriman data dari PIC ke Data Processing: dikirim, diterima, dikembalikan |
| `data_lama` | tabel | select | Daftar pekerjaan lama (sebelum LINTANG) yang datanya dimasukkan untuk QA/QC |
| `data_lama_berkas` | tabel | select | Berkas milik pekerjaan lama |
| `dataset_berkas` | tabel | select | Berkas mentah dan olahan yang membentuk dataset, berikut revisi kirimannya |
| `dataset_ukur` | tabel | select | Satu dataset per job lapangan: asal data, sistem koordinat, datum, jumlah titik, dan nilai QA/QC; diisi sistem (v3.13.0) |
| `deliverables` | tabel | select, insert, update, delete | Produk akhir yang diterbitkan ke Repository (peta, DXF, LandXML, laporan) |
| `design_comparison` | tabel | select | Banding dua versi desain: beda parameter, dan beda permukaan bila keduanya punya surface |
| `design_file` | tabel | select | Berkas satu versi desain: surface dan lampiran dari pengirim, hasil dari worker; nama dan sidik tetap ada bila berkasnya kelak dihapus menurut retensi |
| `design_parameter` | tabel | select | Nilai parameter satu versi desain; satuannya mengikuti ref_design_param |
| `design_version` | tabel | select | Versi desain. Isinya terkunci setelah diajukan; paling banyak satu yang berlaku dan satu yang terbuka per desain (v3.20.0) |
| `dp_daily_reports` | tabel | select, insert, update, delete | Laporan harian Data Processing |
| `eg_acuan` | tabel | select | Tanah asli yang dipakai sebagai acuan desain di satu blok bila ada beberapa yang berlaku dan bertumpang tindih (v3.20.1) |
| `ekspor_koordinat` | tabel | select | Catatan setiap ekspor koordinat: siapa, kapan, data apa |
| `engineering_design` | tabel | select | Satu desain = satu unsur pada satu bagian blok; versinya di design_version (v3.20.0) |
| `equipment` | tabel | select, insert, update, delete | Register instrumen survey: ID, jenis, merk, tipe, nomor seri, tim, status |
| `equipment_calibrations` | tabel | select, insert, update, delete | Riwayat kalibrasi instrumen dan masa berlakunya |
| `equipment_transfers` | tabel | select, insert, update, delete | Mutasi instrumen antar tim |
| `equipment_usage` | tabel | select | Pemakaian instrumen: keluar, kembali, pemakai, job |
| `field_checkins` | tabel | select, insert, update, delete | Kiriman lokasi petugas dari lapangan |
| `field_photos` | tabel | select, insert, update, delete | Foto dokumentasi lapangan |
| `field_reports` | tabel | select, insert, update, delete | Laporan lapangan per job |
| `hak_akses` | tabel | select | Pengecualian hak akses per orang (menambah atau mencabut hak bawaan peran) |
| `instruksi` | tabel | select | Instruksi PIC kepada asisten dan status pelaksanaannya |
| `integritas_jalan` | tabel | select | Hasil pemeriksaan pengenal yang menunjuk baris yang sudah tidak ada |
| `izin_job` | tabel | select | Izin khusus per job (mis. mulai sebelum data kerja lengkap) |
| `job_bagian_cek` | tabel | select | Daftar periksa kelengkapan bagian kiriman data per job |
| `job_input` | tabel | select | Data kerja yang disiapkan untuk job sebelum pengukuran (batas, titik rencana, acuan) |
| `job_isu` | tabel | select | Isu atau kendala yang dicatat pada job |
| `job_peristiwa` | tabel | select | Peristiwa job: setiap perpindahan tahap, kapan dan oleh siapa (v2.9.0) |
| `job_titik` | tabel | select | Titik resmi per job yang disetujui, milik PIC job, dihitung dari versi akhir berkas ukur; dasar angka titik di KPI (v3.9.0) |
| `kerja_libur` | tabel | select | Izin bekerja pada hari libur atau akhir pekan |
| `kesesuaian_unit` | tabel | select | Hasil kesesuaian yang dibekukan saat disahkan: versi desain, toleransi, alat, dan rincian titik saat itu |
| `ketelitian_alat` | tabel | select | Ketidakpastian ukur (tingkat kepercayaan 95%) per jenis alat |
| `ketidaksesuaian` | tabel | select | Titik di luar toleransi dan keputusan Engineering atasnya |
| `kode_lama` | tabel | select | Padanan kode lama ke kode baru (blok, job) |
| `kpi_targets` | tabel | select, insert, update, delete | Target KPI per peran dan periode |
| `leaves` | tabel | select, insert, update, delete | Cuti, izin dan sakit anggota tim |
| `location_scope` | tabel | select | Pembagian blok ke PIC dan Data Processing (wilayah kerja) |
| `milestones` | tabel | select, insert, update, delete | Tonggak jadwal proyek |
| `notifications` | tabel | select | Notifikasi untuk pengguna |
| `pdp_lewat` | tabel | select | Catatan pengecualian aturan perlindungan data pribadi yang disetujui |
| `personnel` | tabel | select, insert, update, delete | Data personel tim (nama, jabatan, tim, tautan ke akun) |
| `personnel_hr` | tabel | select, insert, update, delete | Data kepegawaian yang dibatasi (hanya Section Head) |
| `processing_jobs` | tabel | select, insert, update, delete | Antrean pekerjaan worker Python beserta parameter, status dan pesan galat. Sumber resmi status pekerjaan olah |
| `processing_reports` | tabel | select, insert, update, delete | Laporan hasil olah Data Processing yang diajukan untuk ditinjau |
| `processing_runs` | tabel | select, insert, update, delete | Asal-usul hasil olah: satu baris per versi berkas yang lahir dari olahan, berisi masukan, parameter, dan log. Bukan sumber status; status dibaca dari processing_jobs |
| `produk_isi` | tabel | select | Isi satu versi produk: berkas, surface, atau perbandingan volume; nama dan sidik tetap ada bila berkasnya kelak dihapus menurut retensi |
| `produk_versi` | tabel | select | Versi produk per blok, jenis, rincian, object, dan bagian. Hanya satu yang berlaku; yang lama ditandai diganti (v3.13.0) |
| `profiles` | tabel | select, insert, update, delete | Akun pengguna: nama, peran, tim, aktif atau tidak |
| `project_members` | tabel | select, insert, update, delete | Anggota proyek |
| `projects` | tabel | select, insert, update, delete | Proyek: wadah job per blok; menyimpan batas dan sistem koordinat |
| `qaqc_issues` | tabel | select, insert, update, delete | Temuan QA/QC per titik atau berkas |
| `qaqc_rules` | tabel | select, insert, update, delete | Aturan QA/QC dan toleransinya |
| `qaqc_runs` | tabel | select, insert, update, delete | Riwayat pemeriksaan QA/QC dan ringkasan hasilnya |
| `qfield_imports` | tabel | select, insert, update, delete | Data lapangan QField yang diimpor |
| `qfield_packages` | tabel | select, insert, update, delete | Paket proyek QField yang dibuat worker |
| `ref_area` | tabel | select, insert, update, delete | Data induk kawasan: satu kawasan berada di bawah satu regional |
| `ref_ba` | tabel | select, insert, update, delete | Data induk templat berita acara per object dan sifat pekerjaan |
| `ref_batas_validasi` | tabel | select, insert, update, delete | Data induk angka batas validasi baca berkas (v3.1.0) |
| `ref_crs` | tabel | select, insert, update | Sistem koordinat horizontal yang diterima LINTANG. epsg: kode hitung yang dipakai PostGIS; epsg_resmi: kode SRGI2013 yang setara |
| `ref_datum_tinggi` | tabel | select, insert, update | Datum tinggi yang diterima LINTANG beserta model geoidnya |
| `ref_design_element` | tabel | select | Unsur desain yang dikenal LINTANG: grading, jalan, drainase, perimeter, utilitas, blockplan (v3.20.0) |
| `ref_design_param` | tabel | select | Parameter desain per unsur; batas dan sifat wajibnya ditetapkan Engineering lewat Section Head (v3.20.0) |
| `ref_division` | tabel | select, insert, update | Data induk divisi peminta pekerjaan |
| `ref_galat` | tabel | select, insert, update, delete | Data induk kode galat pengolahan: golongan, pesan, dan saran untuk pengguna (v3.0.0) |
| `ref_hak` | tabel | select | Data induk hak akses dan bawaan tiap peran |
| `ref_jenis_olah` | tabel | select, insert, update, delete | Data induk jenis pekerjaan olah dan batas waktu jalannya (v3.0.0) |
| `ref_job_bagian` | tabel | select, insert, update, delete | Data induk bagian kiriman data yang wajib per jenis job |
| `ref_job_opsi` | tabel | select, insert, update, delete | Data induk pilihan Klasifikasi, Type dan Object job |
| `ref_job_status` | tabel | select, insert, update, delete | Daftar kode status lama; hanya dirujuk ref_tahap.status_kode. Nama dan persen tahap ada di ref_tahap (v3.4.0) |
| `ref_job_syarat` | tabel | select, insert, update, delete | Data induk syarat data kerja per object dan sifat pekerjaan |
| `ref_job_type` | tabel | select, insert, update, delete | Data induk aturan olah per jenis job: toleransi, target, keluaran |
| `ref_kelas_batas` | tabel | select, insert, update, delete | Data induk kelas mutu batas blok (v2.9.2); angka ketelitian adalah acuan dan bisa diubah |
| `ref_klas_blok` | tabel | select, insert, update, delete | Data induk klasifikasi blok (v2.9.1): Existing, Landbank, Future Development, Active Development |
| `ref_libur` | tabel | select, insert, update, delete | Kalender hari libur |
| `ref_location` | tabel | select, insert, update, delete | Data induk blok atau lokasi kerja: kode, nama, kawasan, titik dan batas |
| `ref_param_olah` | tabel | select, insert, update, delete | Data induk parameter sah tiap jenis pekerjaan olah (v3.0.0); jenis * berlaku untuk semua |
| `ref_produk` | tabel | select | Jenis produk survey yang diberi versi (v3.13.0) |
| `ref_regional` | tabel | select, insert, update, delete | Data induk regional (v2.9.1): tingkat teratas wilayah kerja |
| `ref_retensi` | tabel | select, insert, update, delete | Masa simpan tiap jenis catatan. Berkas ukur, foto, dan hasil tidak pernah dihapus otomatis (v3.4.0) |
| `ref_role` | tabel | select, insert, update, delete | Data induk peran tim dan tanggung jawabnya |
| `ref_sow` | tabel | select, insert, update, delete | Data induk lingkup kerja (SOW) dan pembagian tanggung jawab |
| `ref_tahap` | tabel | select, insert, update, delete | Data induk tahap baku alur kerja job (v2.9.0) |
| `ref_tahap_unit` | tabel | select | Tujuh tahap pekerjaan unit |
| `regions` | tabel | select, insert, update, delete | Tim atau wilayah (LKC, CKR, GMTD) beserta zona UTM dan zona waktu |
| `retensi_jalan` | tabel | select, insert, update, delete | Hasil tiap jalan retensi: berapa yang lewat masa simpan dan berapa yang diproses (v3.4.0) |
| `sesi_kerja` | tabel | select | Rentang Job Mulai sampai Job Selesai tiap tahap; dasar laporan harian otomatis dan jam kerja (v3.15.0) |
| `skema_migrasi` | tabel | select | Buku migrasi: daftar skrip database yang sudah dijalankan (v2.9.0) |
| `software_licenses` | tabel | select, insert, update, delete | Register lisensi perangkat lunak |
| `spatial_features` | tabel | select, insert, update, delete | Fitur spasial (titik, garis, bidang) milik sebuah layer |
| `spatial_layers` | tabel | select, insert, update, delete | Layer peta yang diimpor atau dibuat di Portal |
| `surface_comparisons` | tabel | select, insert, update, delete | Hasil perbandingan dua surface: volume cut dan fill |
| `surfaces` | tabel | select, insert, update, delete | Surface (TIN) hasil olah: statistik, berkas DEM, LandXML |
| `survey_code_alias` | tabel | select, insert, update, delete | Kode titik yang setara (ejaan lain) dengan kode baku |
| `survey_code_dictionary` | tabel | select, insert, update, delete | Kamus kode titik ukur dan layer CAD-nya (Standar Drawing v1.1) |
| `survey_files` | tabel | select, insert, update, delete | Berkas ukur dan berkas pendukung yang diunggah, per job |
| `survey_points` | tabel | select, insert, update, delete | Titik ukur hasil ingest: koordinat, tinggi, kode, tahap (raw atau hasil olah) |
| `team_changes` | tabel | select, insert, update, delete | Riwayat perubahan peran atau tim anggota |
| `terrain_anomalies` | tabel | select, insert, update, delete | Titik tinggi yang menyimpang, ditandai saat olah terrain |
| `titik_cek` | tabel | select | Hasil pengecekan titik kontrol di lapangan |
| `titik_desain` | tabel | select | Titik rencana per unit dan tahap, milik satu versi desain; terkunci setelah diajukan |
| `titik_kontrol` | tabel | select | Titik kontrol: BM, control point, check point beserta koordinat dan kondisinya |
| `toleransi_konstruksi` | tabel | select | Toleransi per tahap dan fase. Berstatus usulan sampai disahkan Engineering |
| `uji_surface` | tabel | select | Uji ketelitian vertikal surface dengan titik cek yang tidak ikut membentuk surface: RMSEz, LE90, dan kelas menurut interval kontur (v3.8.0) |
| `unit_bangunan` | tabel | select | Daftar unit per blok; kodenya dibaca dari gambar Engineering (v3.21.0) |
| `usulan_job` | tabel | select | Usulan job dari Data Processing yang menunggu keputusan Section Head |
| `v_approval_latency` | tampilan | select, insert, update, delete |  |
| `v_asset_register` | tampilan | select, insert, update, delete |  |
| `v_cc_overview` | tampilan | select, insert, update, delete |  |
| `v_engineering_progress` | tampilan | select, insert, update, delete |  |
| `v_equipment_register` | tampilan | select, insert, update, delete |  |
| `v_equipment_summary` | tampilan | select, insert, update, delete |  |
| `v_equipment_usage` | tampilan | select, insert, update, delete |  |
| `v_field_status` | tampilan | select, insert, update, delete |  |
| `v_handovers` | tampilan | select, insert, update, delete |  |
| `v_instruksi` | tampilan | select, insert, update, delete |  |
| `v_job_board` | tampilan | select, insert, update, delete |  |
| `v_job_stage` | tampilan | select, insert, update, delete | Tahap job dari satu sumber (job_peristiwa dan ref_tahap). stage_code, stage_name, progress_pct dipertahankan untuk HP dengan APK lama (v3.4.0) |
| `v_kpi_activity` | tampilan | select, insert, update, delete |  |
| `v_kpi_person_month` | tampilan | select, insert, update, delete |  |
| `v_kpi_section_head` | tampilan | select, insert, update, delete |  |
| `v_productivity_30d` | tampilan | select, insert, update, delete |  |
| `v_produk` | tampilan | select | Daftar versi produk berikut nama blok, object, dataset asal, dan jobnya |
| `v_project_health` | tampilan | select, insert, update, delete |  |
| `v_quality_files` | tampilan | select, insert, update, delete |  |
| `v_review_queue` | tampilan | select, insert, update, delete |  |
| `v_software_register` | tampilan | select, insert, update, delete |  |
| `v_sow_summary` | tampilan | select, insert, update, delete |  |
| `v_team_productivity_30d` | tampilan | select, insert, update, delete |  |
| `v_work_orders` | tampilan | select, insert, update, delete |  |
| `v_workflow_pipeline` | tampilan | select, insert, update, delete |  |
| `versi_pakai` | tabel | select | Versi aplikasi yang terakhir dipakai tiap pengguna |
| `wo_permintaan` | tabel | select | Permintaan pekerjaan dari divisi lain lewat tautan, sebelum menjadi Work Order |
| `work_orders` | tabel | select, insert, update, delete | Work Order: permintaan pekerjaan yang sudah diterima Section Head; induk dari job |
