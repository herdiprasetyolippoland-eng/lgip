# LINTANG — Lippoland Integrated Analytics & Geospatial

Alamat repo, nama paket Android, kunci tanda tangan, dan nama variabel tetap memakai `lgip`, karena mengubahnya memutus pembaruan aplikasi dan tautan lama.

Satu ekosistem, satu database, tiga aplikasi untuk Tim Geodetic Engineering PT Lippoland:

| Aplikasi | Fungsi | Pengguna utama | Bentuk |
|---|---|---|---|
| **Geospatial Portal** | Operasional & pengelolaan data, pengolahan, terrain, analisis spasial, Civil 3D | Data Processing, Section Head, Head | Web |
| **Geospatial Command Center** | Monitoring, alert & eskalasi, decision support | Section Head, Head, Executive | Web (satu aplikasi dengan Portal) |
| **Geospatial Field Application** | Aktivitas surveyor di lapangan, bisa offline | Surveyor, Asisten Surveyor | Android APK + PWA |

Semua pustaka yang dipakai **berlisensi terbuka dan gratis**: Supabase (PostgreSQL + PostGIS), Python (NumPy, SciPy, CDT, Rasterio, GDAL, pyproj, Shapely, GeoPandas, ezdxf, laspy), Leaflet, MapLibre, three.js, Capacitor. Daftar lengkap, lisensi dan kewajibannya ada di [`PIHAK_KETIGA.md`](PIHAK_KETIGA.md). Layanan gratis yang dipakai selama uji coba (Supabase Free, GitHub Pages dan Actions, tile peta) punya ketentuan sendiri; batas dan usulannya ada di [`docs/USULAN_UJICOBA_v2.4.1.md`](docs/USULAN_UJICOBA_v2.4.1.md).

**Baru di Portal 27 Desember 2026 (tanpa APK baru, versi tetap 2.4.1):** tema Korporat menjadi bawaan Portal dan Command Center: biru korporat di atas latar terang, huruf Roboto, sapaan berkarakter peran dan kisi pintasan di Beranda, server diperiksa di halaman masuk; relief kontur 3D dan warna status tetap. Tema Putih dan Militer tetap bisa dipilih di menu akun. Berkas: `web/v250.js`, `web/v130.js`.

**Fondasi skema (v2.9.0).** `supabase/58_v290.sql` menambah: buku migrasi `skema_migrasi` (54 skrip lama berikut sidiknya, dan tiap skrip baru), fungsi `skema_sidik()` untuk mencocokkan produksi dengan repo, 12 tahap baku `ref_tahap`, tabel peristiwa job `job_peristiwa` (setiap perpindahan tahap; berjalan di samping sistem lama dan tidak pernah menggagalkan pekerjaan), 135 indeks kunci asing, dan kamus data sebagai komentar database (95 tabel, 519 dari 1.115 kolom). Portal: halaman *Kamus data*, *Riwayat tahap* di detail job, dan Data induk mencakup semua tabel `ref_`. Struktur lengkap dalam satu berkas: `supabase/dasar/skema_dasar_v3120.sql`. Skrip disusun oleh `alat/buat_290.py` (tidak ada di repo).

**Wilayah kerja Regional, Kawasan, Blok (v2.9.1).** `supabase/59_v291.sql` menambah `ref_regional` (8 regional, kode tiga huruf) dan `ref_klas_blok` (14 klasifikasi: Existing, Landbank, Future Development, Active Development), menjadikan `ref_area` sebagai Kawasan di bawah regional (23 kawasan, kode tiga huruf), dan mengisi `ref_location.id_lokasi` = `REGIONAL-KAWASAN-BLOK` lewat pemicu. Kode blok tidak berubah sehingga kode job tetap; klasifikasi adalah atribut terpisah yang diubah Section Head di Portal (halaman Wilayah kerja atau Data induk). Tidak ada blok atau proyek yang dihapus; kawasan lama tersimpan di `area_lama`. Skrip aman dijalankan ulang dan tidak menimpa klasifikasi yang sudah diubah tangan.

**Batas poligon blok berkelas (v2.9.2).** `supabase/60_v292.sql` menambah `ref_kelas_batas` (A terukur dan disahkan, B terukur, C dari foto udara, D indikatif, S sintetis), `blok_batas` (poligon WGS84 berversi; satu blok satu batas berlaku; luas, keliling, jumlah sudut dihitung sendiri) dan `blok_batas_titik` (sudut batas dengan koordinat asal). Data masuk lewat `batas_masuk(jsonb)` dari daftar sudut (EPSG apa pun yang dikenal PostGIS) atau GeoJSON, selalu sebagai draf; `batas_periksa()` mencatat temuan (tumpang tindih, titik pusat di luar batas, perubahan luas); `batas_sahkan()` hanya untuk Section Head. Portal: Rencana, tab *Batas blok* (peta, daftar, formulir masukan, templat CSV, unduh GeoJSON). `batas_sintetis_buat()` dan `batas_sintetis_hapus()` membuat dan membuang data contoh kelas S; hanya bisa dijalankan admin database. Batas proyek lama (`projects.boundary`) tidak diubah.

**Tahap 1 Worker Python (v3.0.0).** `supabase/61_v300.sql` menambah data induk `ref_jenis_olah` (batas waktu jalan), `ref_param_olah` (60 parameter sah untuk sembilan jenis pekerjaan) dan `ref_galat` (kode, golongan, pesan, saran); tabel `olah_galat` (satu baris per kegagalan; kolom rincian hanya untuk Section Head); tujuh kolom baru di `processing_jobs` yang semuanya boleh kosong. `enqueue_job`, `claim_job`, dan `retry_job` tetap bernama dan bermasukan sama. `param_periksa()` memeriksa parameter; sakelar `app_setting.param_mode` bernilai `peringatan` (bawaan: pekerjaan tetap jalan, masalah dicatat) atau `tolak`. Worker 2.1.0 menggolongkan galat menjadi data (tidak diulang), sementara (diulang setelah 2 lalu 4 menit, paling banyak 3 percobaan), dan program (diparkir), lewat `olah_gagal()`; pekerjaan yang berjalan melewati batas waktunya ditangani `olah_lewat_waktu()`. Section Head meninjau pekerjaan yang diparkir dengan `olah_tinjau()`. Pemicu `olah_kabar` mengirim satu notifikasi saat pekerjaan selesai (ke peminta) atau gagal (ke peminta dan Section Head), juga untuk worker versi lama. Worker 2.1.0 tetap berjalan pada database yang belum memasang skrip ini. Portal: batas di formulir pekerjaan, golongan galat dan daftar *Perlu ditinjau* di Antrean Pemrosesan, rekap di Kesehatan sistem, tiga bagian baru di Data induk. Sembilan modul olah tidak diubah.

**Ketahanan (v3.53.0).** Skrip `supabase/126_v3530.sql`, layar `web/v3530.js`, hasil ukur di `web/uji_sistem.json`. Uji beban memakai data buatan setahun (`worker/tests/alat/setahun.py`, lalu `uji_beban.py`): papan job turun dari sekitar 3 detik menjadi kurang dari 0,2 detik karena `job_has_data()` memakai indeks dan peran pengguna dibaca sekali. Hasil semua fungsi baca dicocokkan sebelum dan sesudah. Uji pulih penuh ada di `worker/tests/alat/uji_pulih.sh`. Cadangan harian hanya membawa skema `public` dan `lgip_private`; sisanya (aturan tempat berkas, siaran langsung, jadwal otomatis, trigger akun) dikembalikan `supabase/pulih_pelengkap.sql`, disusun ulang dengan `buat_pelengkap.py` setiap ada skrip baru yang mengubahnya. Langkahnya di `migrasi/PULIH.md`. Tujuh halaman lama yang tidak lagi ada di menu dihapus dari kode. DWG disimpan sebagai arsip; isinya dibaca dari DXF atau LandXML.

**Blok dan kinerja di HP (v3.52.0, APK 65).** Skrip `supabase/125_v3520.sql`, layar `field/www/v3520.js`. `hp_blok()` memberi daftar blok dan isi satu blok dalam satu panggilan; isi terakhir disimpan di HP. Kemajuan ruas yang dicatat tanpa sinyal masuk antrean `ruas`: fotonya diunggah ke `field-photos`, lalu `ruas_catat()` mendaftarkan berkasnya. Kiriman ulang dengan kode yang sama tidak menjadi dua.

**Perencanaan dan paket data (v3.51.0).** Skrip `supabase/124_v3510.sql`, layar `web/v3510.js`. Banding antar-blok dihitung di Portal dari lembar parameter (`skor3510`), dengan bobot yang bisa diubah. `gambar_terdampak()` mencari job, ruas, as-built, dan Owner Estimate yang masih memakai versi lama. `paket_blok()` memberi daftar berkas berlaku, lalu Portal menyusun ZIP beserta sidik tiap berkas.

**Konstruksi dan estate (v3.50.0).** Skrip `supabase/123_v3500.sql`, layar `web/v3500.js`. Kemajuan ruas dicatat sebagai rentang meter per tahap (`ruas_maju`) dan digabung dengan `range_agg`, jadi rentang yang tumpang tindih tidak dihitung dua kali. `aset_susun()` membuat aset dari as-built berlaku dan ruas selesai. Serah terima ke Estate memerlukan berita acara yang berlaku. `konstruksi_ringkas()` merangkum semua modul per blok.

**Beban kerja dan laporan triwulan (v3.49.1).** Skrip `supabase/122_v3491.sql`, layar `web/v3491.js`. `prakiraan_beban()` membagi lama pekerjaan tiap job menurut hari kerjanya; nama orang hanya dikirim ke Section Head. `laporan_triwulan()` menjumlahkan tiga laporan bulanan, jadi angkanya selalu sama.

**Dashboard pimpinan (v3.49.0).** Skrip `supabase/121_v3490.sql`, layar `web/v3490.js`. `indikator_nilai()` menghitung delapan indikator per tim; definisinya mengikuti laporan bulanan dan KPI Section Head. `indikator_hitung()` berjalan tiap malam dan mengunci bulan lalu pada tanggal 6. Batas warna ada di `ref_indikator`, ditetapkan Section Head lewat `indikator_atur()`.

**Asal dan pemakaian data (v3.48.1).** Skrip `supabase/120_v3481.sql`, layar `web/v3481.js`. `telusur(jenis, id)` membaca `v_rantai_data` dua arah; jenis data baru cukup menambah satu baris di view itu dan satu di `simpul_rinci()`. Layer acuan berversi lewat `trg_layer_versi`. `oe_dokumen()` melampirkan persetujuan QS. Capaian tiap ranah dihitung dari daftar butir di `web/capaian.json`, diperbarui pada setiap rilis.

**Repository sebagai induk data (v3.48.0).** Skrip `supabase/119_v3480.sql`, layar `web/v3480.js`. Repository pusat menampilkan data LINTANG dan data lama (`data_lama`, status `arsip`, tidak dihitung dalam kelengkapan rak), hasil banding sah, titik kontrol, dan data landbank tingkat kawasan. `kaitan_daftar()` dan `kaitan_simpan()` mengikat unit ke petak kavling dan as-built ke versi gambar; unit di blok yang punya petak tidak bisa disahkan sebelum terikat. Sembilan tabel tambahan mencatat riwayat lewat `trg_audit`.

**Berita acara pihak lain dan Repository pusat (v3.47.0).** Skrip `supabase/118_v3470.sql`, layar `web/v3470.js`. `ba_luar()` mendaftarkan dokumen pihak lain dengan nomor aslinya; Section Head mengesahkannya sebelum dihitung. `ba_terbit.location_id` diisi sendiri dari job, Owner Estimate, atau serah terima, sehingga berita acara beserta pindaiannya tampil di Repository pusat (`katalog_isi`). Opname dan serah terima di Repository membawa berkas berita acaranya. Rak wajib tidak dihitung terisi hanya karena berita acara. `ba_daftar` bisa disaring per bulan dengan aturan yang sama seperti laporan bulanan.

**Aplikasi HP disamakan dengan Portal (v3.46.1, APK 64).** Layar `field/www/v3461.js`. Berita acara di HP: daftar menurut keadaannya, rincian, tanda tangan di layar, kunci, lembar kertas dari kamera (beberapa foto digabung menjadi satu PDF, kode QR dibaca), pengesahan, kesepakatan opname, dan penerimaan lahan. Setujui memuat jenis berita acara. Hasil olah otomatis (`rantai_rinci`) tampil di tahap job dan Detail job. Angka, tabel, dan PDF berita acara dipakai bersama lewat `field/www/ba_hasil.js`. Tanpa skrip database baru.

**Berita acara terpadu, langkah 2 (v3.46.0).** Skrip `supabase/117_v3460.sql`, layar `web/v3460.js`. BA opname (`ba_susun_opname`), serah terima lahan (`ba_susun_serah`, satu BA bisa memuat beberapa boundary), dan MC 0 memakai daftar yang sama dengan `ba_terbit.sumber` = opname, serah, atau job. Lembarnya ditandatangani di kertas; `ba_pindaian` menerima pindaian hanya bila kodenya sama. Kode QR dibaca di peramban (`web/vendor/jsqr.js`, Apache 2.0) dari JPG, PNG, atau gambar JPEG di dalam PDF, dan bisa diketik bila tidak terbaca. `opname_sepakati` dan `serah_putus` hanya menerima BA yang berlaku, isinya belum berubah, dan memang milik opname atau hasil nilai itu (`ba_cari`). Volume terkunci selama BA-nya dikunci. Syarat "Berita acara" di `daftar_hasil` dihitung dari keadaan BA. Pancang, sloof, kolom, dan pelat mendapat BA-PROJ-05.

**Berita acara terpadu, langkah 1 (v3.45.0).** Skrip `supabase/116_v3450.sql`, layar `web/v3450.js`. `ba_terbit` menjadi satu daftar untuk berita acara lapangan (dari HP lewat `catat_ba`) dan berita acara hasil. Saat laporan disetujui, `ba_susun_dalam()` menyusun BA hasil dari `banding_hasil` yang sah menurut `ref_ba` (kolom `hasil`, `pihak`, `cara`). Data Processing mengunci isinya (`ba_kunci`), para pihak menandatangani di layar (`ba_ttd`), lalu Section Head mengesahkan (`ba_sahkan`). Isi yang dikunci dibekukan di `ba_terbit.isi`; PDF disusun dari isi itu. Hasil yang berubah menjadi versi baru, lembar yang berlaku tidak diubah. Jenis bertanda tangan di kertas menyusul di v3.46. PIC surveyor tanpa akses Portal membuka BA hasil job-nya lewat tombol "Tanda tangan berita acara" sesudah masuk di peramban (`#berita-acara`). Pengesahan BA hasil hanya di Portal; APK 63 belum menampilkannya.

**Perbaikan uji produksi (v3.44.1).** Skrip `supabase/115_v3441.sql`. Data ukur yang diunggah langsung di Portal bisa disetujui tanpa kiriman HP. Persetujuan data gugur bila berkas ukurnya berubah sesudah itu, dan laporan yang terlanjur dikirim harus dikembalikan dulu. `banding_susul()` menjalankan banding begitu acuannya tersedia, hanya untuk job yang belum punya hasil. Topo terdahulu dipilih menurut tanggal ukur.

**Banding permukaan otomatis (v3.44.0).** Skrip `supabase/114_v3440.sql`, layar `web/v3440.js`. Setelah permukaan selesai, `rantai_lanjut_banding()` memanggil mesin olah sekali lagi untuk jalur yang sama. `banding_bahan()` memilih acuannya dan `banding_permukaan()` di `rantai.py` menghitung memakai mesin yang sama dengan hasil resmi: topografi terhadap topo terdahulu yang disetujui dan rencana grading yang berlaku, opname terhadap Owner Estimate yang disetujui, dan serah terima lahan di tiap petak. Semuanya pratinjau; tabel opname dan serah terima resmi tidak disentuh. Hasil ukur yang menutup kurang dari 95% acuannya ditandai belum lengkap. Bila acuannya berganti versi, job yang belum ditutup ditandai perlu ditinjau dan hasilnya tidak diubah. `berkas_pakai()` mengeluarkan berkas ukur yang salah dari hitungan dengan alasan (peran `diabaikan`); berkas mentahnya tetap tersimpan.

**Banding titik otomatis (v3.43.0).** Skrip `supabase/113_v3430.sql`, layar `web/v3430.js`. Setelah QA/QC, `banding_hitung()` membandingkan data ukur dengan acuan yang berlaku menurut `ref_rantai.banding`: titik rencana, elevasi spot pada petak, batas blok, petak siteplan, titik konstruksi unit, atau titik rencana jaringan. Hasilnya tersimpan di `banding_hasil` beserta versi acuannya: hitungan yang sama tidak digandakan, toleransi yang menyusul dinilai ulang sendiri, dan hasil menjadi sah saat laporan disetujui. Lebih dari satu desain yang berlaku menghentikan jalur sampai acuannya dipilih. Objek yang memakai permukaan menyusul di v3.44.

**Titik ganda (v3.42.1).** Skrip `supabase/112_v3421.sql`, layar `web/v3421.js`. Titik berkode sama yang berjarak paling jauh 2 cm (batas Q03) disatukan di versi olah: yang diukur lebih dulu dipakai, Data Processing dan Section Head dikabari, lalu bisa memilih titik lain atau memakai semuanya (`titik_ganda_pilih`). Titik mentah, titik kontrol, kode garis, dan titik yang nomornya ada di titik rencana tidak dihapus. Bila tingginya berbeda lebih dari 5 cm, hasilnya bersyarat.

**Jalur otomatis dari data tiba sampai permukaan (v3.42.0).** Skrip `supabase/111_v3420.sql`, modul worker `rantai.py`, layar `web/v3420.js`. Begitu berkas ukur (CSV, TXT, PNT, Excel) masuk ke job lapangan, pemicu database membuat satu baris `rantai` dan satu pekerjaan `rantai_olah`. Mesin olah membaca titiknya, memeriksa koma desimal, zona, dan datum tinggi, membuat versi olah, menjalankan QA/QC, lalu mengantrekan pekerjaan `terrain` biasa bila objeknya memerlukan permukaan (`ref_rantai`, diatur Section Head di Data induk). QA/QC gagal menghentikan jalur beserta sebab dan sarannya di `rantai_langkah`; QA/QC bersyarat lanjut dengan tanda bersyarat. Kiriman baru menggantikan jalur yang belum selesai, versi olah dan permukaan yang masukannya sama dipakai lagi, dan semua hasilnya belum disahkan sampai datanya disetujui dan laporannya diterima. Banding dua permukaan yang datum tinggi atau sistem koordinatnya berbeda ditolak. Ruang job memakai satu deret langkah; job studio tidak berubah. Tidak ada perubahan di `field/`.

**Landbank bersusun dan panel inputnya (v3.41.0).** Skrip `supabase/110_v3410.sql`, layar `web/v3410.js`, pembaca berkas `web/spasial.js`. Susunannya Regional, Kawasan, Blok, lalu tujuh jenis isi: batas, bidang, jalan akses, sungai dan sempadan, tata guna lahan, topo, dan lembar parameter. Batas dan bidang milik satu blok; jalan, sungai, dan tata guna boleh milik satu blok, satu kawasan, atau satu regional, dan dipakai semua blok di dalamnya. Berkas dibaca di peramban: SHP (ZIP atau berkas lepas), GeoPackage, GeoJSON, KML, KMZ, DXF, LandXML, GPX, serta daftar sudut CSV, TXT, atau Excel. Koordinatnya diubah ke WGS84 dan diperiksa PostGIS (`landbank_periksa`), lalu disimpan sebagai versi (`landbank_simpan`, tabel `landbank_data` dan `landbank_objek`; batas tetap di `blok_batas`) dan diputuskan Section Head lewat Persetujuan atau APK 63. Datum lama (ID74, Batavia) ditolak. Satu berkas boleh memuat banyak blok: objeknya dicocokkan dari nama atau kode blok, lalu dari letaknya. Yang disimpan hanya bentuk, kode, nama objek, dan kelasnya; bila berkas memuat kolom yang bisa berisi data pribadi (pemilik, NIK, nomor sertifikat, alamat, harga), yang masuk ke server adalah salinan GeoJSON tanpa kolom itu. Data yang berlaku langsung dipakai lembar parameter lewat tampilan `landbank_acuan`. Unduhan SHP, GeoJSON, KML, DXF, dan CSV tercatat. Tanpa APK baru. Pembatalan: `supabase/pembatal/batal_110.sql`.

**Landbank dan susunan baru aplikasi HP (v3.40.0).** Skrip `supabase/109_v3400.sql`, layar `web/v3400.js`, hitungan `worker/lgip_worker/lahan.py`, dan `field/www/v3400.js` (APK 63). Lembar parameter terbit sendiri saat batas blok disahkan, satu per versi batas: luas, keliling, ukuran, jarak ke jalan, sungai, dan titik kontrol, tumpang tindih dengan blok lain, siteplan, dan layer acuan, lalu elevasi, lereng, genangan, dan luas bersih dari topo asli terbaik yang menutup blok itu. Isinya hanya batas dan parameter geospasial, tanpa status hukum, pemilik, harga, atau proses pembebasan. Lereng dihitung pada kisi yang ukurannya tertulis di lembar; genangan adalah cekungan permukaan, bukan banjir rencana. Angka batasnya (sempadan, lereng layak, ambang genangan) diatur Section Head di `ref_landbank_aturan` dan masih usulan sampai ditetapkan. Di HP, tab bawah disamakan untuk semua peran dengan satu tombol tengah; PIC bekerja dari Lanjutkan yang memuat tujuh tahap job; Setujui memuat 17 jenis keputusan yang sama dengan Portal; toleransi dicatat langsung dari BA Generator (`toleransi_ba_simpan`), juga tanpa sinyal. Pustaka pembuat APK diganti ke versi tanpa temuan keamanan; penyesuaiannya di `field/tools/sesuaikan.cjs`. Pembatal: `supabase/pembatal/batal_109.sql`.

**Area hitung, pilihan unggah, dan susunan Repository pusat (v3.39.0).** Skrip `supabase/108_v3390.sql`, layar `web/v3390.js`. Hasil tinjauan Section Head atas v3.38. (1) Repository pusat bersusun Regional, Kawasan, Blok, rak, isi, sama dengan Lahan. (2) Format berkas, cara terima, status terbit, dan unsur gambar diatur Section Head lewat Atur pilihan (`ref_pilihan`, `ref_design_element`); format yang bisa menjalankan program selalu ditolak. (3) Owner Estimate memakai area hitung (`area_hitung`): dibaca dari DXF, LandXML, KML, KMZ, SHP dalam ZIP, GeoJSON, atau CSV, bernomor AOI, berversi, dan bersidik delapan huruf dari bentuknya, jadi QS, kontraktor, dan tim survey bisa memastikan batasnya sama persis. Bisa diunduh lagi dalam lima format. (4) Batas yang digambar atau diimpor tidak lagi dibulatkan enam angka desimal (sekitar 0,1 m). Pembatal: `supabase/pembatal/batal_108.sql`.

**Tampilan jendela sempit (v3.38.1).** Kepala halaman dan jalur tujuh tahap dirapikan untuk lebar 920 sampai 1440 px, dan menu aktif langsung ditandai begitu diklik. Hanya Portal, tanpa skrip database dan tanpa APK baru.

**Navigasi baru, sistem folder, dan checklist persetujuan (v3.38.0).** Skrip `supabase/107_v3380.sql`, layar `web/v3380.js` (menu), `web/v3381.js` (folder, lahan, desain, bilah unggah), dan `web/v3382.js` (persetujuan). Disetujui Section Head 1 Januari 2027. Susunan menu ditulis di satu daftar, `NAV3380`: 12 menu dalam kelompok Pantau, Pekerjaan, Kawasan, dan Pendukung, paling banyak enam tab per menu; alamat lama tetap berlaku dan menu lama bisa dipakai lagi dari Akun. Folder Repository dihitung `folder_kenal()` menurut Regional, Kawasan, Blok, kelompok data, dan jenis pekerjaan; berkasnya tidak dipindah. Lahan memakai susunan yang sama sampai petak dan unit. Desain dikirim lewat satu bilah (lokasi, detail, berkas, sumber data) dan dipajang menurut lokasi, waktu terbit, lalu detail. Dokumen konstruksi dari luar tim survey tersimpan di `berkas_kawasan` dengan bilah yang sama; data ukur tetap terikat job. Persetujuan memuat 17 jenis keputusan dengan kolom checklist: butir yang diperiksa sistem dan butir `ref_ceklis` yang dicentang Section Head. Manajemen membuka Portal seperti Head, hanya lihat, unduhan tertutup. Uji dijalankan dengan urutan huruf en_US, sama dengan GitHub dan Supabase. Alur GitHub selain pembuat APK memakai action Node 24. Uji: `test_v3380.py`. Pembatal: `batal_107.sql`. Tanpa APK baru.

**Toleransi dari Berita Acara Lapangan (v3.37.0).** Skrip `supabase/106_v3370.sql`, layar `web/v3370.js`. Ketetapan Section Head 1 Januari 2027: surveyor melaporkan data aktual, toleransi ditentukan Project dan dibunyikan di berita acara tiap pekerjaan, Engineering hanya menerbitkan gambar acuan. Tabel `toleransi_ba` menyimpan kesepakatan per job beserta riwayatnya; `tol_job()`, penilaian unit, dan as-built hanya memakai tabel itu. Sebelum kesepakatan dicatat, yang tampil selisih apa adanya. Toleransi per tahap (`toleransi_konstruksi`) tersisa sebagai acuan umum. Serah terima lahan dinilai dengan batas elevasi yang disepakati dan disebut dokumennya. Juga: butir QA/QC daftar periksa menilai versi hasil olah, formulir surface hanya menampilkan berkas yang lolos, titik rencana bertanda dari desain, dan penyaring data pribadi membaca teks DXF saja. Uji: `test_v3370.py`. Pembatal: `batal_106.sql`. Tanpa APK baru.

**Versi Grading berisi gambar saja (v3.36.0).** Skrip `supabase/105_v3360.sql`. Ketetapan Section Head 1 Januari 2027: versi Grading boleh diajukan tanpa surface bila membawa gambar DXF, khusus untuk titik rencana; penerbit, tanggal terbit, dan status terbit wajib. Versi seperti itu tidak bisa menggantikan versi berlaku yang membawa surface. Volume (Owner Estimate, opname) dan serah terima lahan tetap memakai surface rencana dari LandXML. Berkas titik rencana berlabel Titik rencana di Repository dan bernama lembar TTK. Uji: `test_v3360.py`. Pembatal: `batal_105.sql`. Tanpa APK baru.

**Elevasi grading dan estimasi dinding (v3.35.1).** Ketetapan Section Head 1 Januari 2027: finish grading diambil dari gambar grading saja, jadi pada unsur GRD elevasi jalan adalah grading level (subgrade) yang tertulis, tanpa angka hitungan dan tanpa mengacu gambar Internal Road; finish jalan hanya keterangan. Typical section dinding perimeter dipakai sebagai estimasi elevasi finish DPT dan diberi tanda estimasi. Tanpa skrip database. Uji: `test_v3350.py`.

**Titik rencana jalan, grading, dan dinding penahan (v3.35.0, modul Engineering langkah 2).** Skrip `supabase/104_v3350.sql`, worker `titik_gambar.py`. Internal road: spot elevation centerline dibaca pada titik yang ditunjuk simbolnya (ujung bawah segitiga, bukan titik sisip blok), berpasangan finish dan subgrade, digabung dengan laporan stasiun Civil 3D; elevasi stasiun dikenali finish atau subgrade dari spot terdekat. Grading: spot elevation sudut blok kavling bernomor nama blok. Dinding perimeter (DPT, PRM): sudut garis boundary menjadi titik pagar rencana, bernomor STA alignment, elevasi finish level dari typical section pada offset nol dan dihitung lurus di antara dua section. Layer elevasi existing tidak ikut. Objek job GRD dibuka untuk stakeout. Uji: `test_v3350.py`. Pembatal: `batal_104.sql`. Tanpa APK baru.

**Titik rencana jaringan (v3.34.0, modul Engineering langkah 1).** Skrip `supabase/103_v3340.sql`, worker `titik_gambar.py`, `web/v3340.js`. Dari versi desain unsur Engineering yang memuat DXF, worker membaca label E dan N beserta elevasi atas (TL) dan dasar (IL), menggabungkan titik yang sama antar lembar, dan melaporkan nomor ganda, dua koordinat, label meleset, serta simbol tanpa label. Titik tersimpan di `titik_jaringan`, terkunci setelah versinya diterima. `jaringan_sebar()` memasukkannya ke job stakeout (SO) unsur dan blok yang sama: job yang belum mengukur diperbarui, yang sudah mengukur hanya diberi tahu, dan titik unggahan orang tidak diganti. Uji: `test_v3340.py`. Pembatal: `batal_103.sql`. Tanpa APK baru.

**Boundary dari siteplan (v3.33.0, modul Masterplan).** Skrip `supabase/102_v3330.sql`, worker `siteplan.py`, `web/v3330.js`. Dari versi siteplan (SPL) yang memuat DXF, worker membaca kavling, jalan, dan ruang hijau. Kavling diterima hanya bila luas garisnya sama dengan luas tertulis (0,5 m²); kelompok tanpa sekat dibagi menurut luas tertulis dan ditandai. Jalan dibentuk dari as jalan, garis ROW, dan tepi kavling. `siteplan_banding()` memasangkan dengan boundary yang ada menurut letaknya; `siteplan_terap()` menyimpan setelah versi diterima Section Head, mempertahankan kode dan riwayat, dan menolak mengubah boundary yang sudah diserahterimakan, dipakai Owner Estimate disetujui, atau punya as-built. Uji: `test_v3330.py`. Pembatal: `batal_102.sql`. Tanpa APK baru.

**Sumber dan waktu terbit acuan (v3.32.0).** Skrip `supabase/101_v3320.sql`, `web/v3320.js`. Tabel `acuan_sumber` mencatat penerbit, tanggal dan status terbit, revisi, paket, serta tanggal siteplan dan topografi yang dipakai tiap versi acuan. Tanggal antar gambar boleh berbeda; tanggal terbit ikut di nama berkas (`..-REF-YYMMDD-LEMBAR_vNN`). Semua unsur gambar Engineering dan siteplan (SPL) dibuka di Desain acuan; dinding penahan memakai kode DPT. Keterangan sumber wajib saat mengajukan unsur tanpa surface. Cari berkas menampilkan sumber dan waktu tiap berkas: terbit, diukur, atau masuk. Uji: `test_v3320.py`. Pembatal: `batal_101.sql`. Tanpa APK baru.

**Kode unik dan jenis data (v3.31.0).** Skrip `supabase/100_v3310.sql`, `web/v3310.js`. Kode unsur mengikuti kode gambar Engineering: INR, DRN, SWG, WS, ELC, PJU, TEL, LP, CCTV; PRM dan RTW sementara sampai gambarnya ada. IRD ditutup untuk job baru, diganti INR. Berkas desain bernama `12_REGIONAL-BLOK-ENG-UNSUR-BAGIAN-REF-LEMBAR_vNN` lewat `acuan_namai()`, nama asli tetap di `file_name`. Jenis data ditentukan satu aturan, `berkas_kenal()`, dari kaitan desain, as-built, layer, dan volume, lalu nomor folder dan jenis job. `berkas_cari()` dipakai tab Cari berkas di Hasil; Head dan Executive tidak menerima letak berkas. Uji: `test_v3310.py`. Pembatal: `batal_100.sql`. Tanpa APK baru.

**Pimpinan melihat tanpa mengunduh (v3.30.1).** Skrip `supabase/99_v3301.sql`, `web/v3301.js`. Kebijakan penyimpanan `lgip_obj_read` menolak berkas data untuk Head dan Executive lewat `berkas_pimpinan()`; foto lapangan dan gambar pratinjau tetap tampil. `catat_ekspor()` juga menolak ekspor dari peramban oleh kedua peran itu. Pembatal: `batal_99.sql`. Tanpa APK baru.

**Repository pusat (v3.30.0).** Skrip `supabase/98_v3300.sql`, `web/v3300.js`. Portal, Hasil, tab Repository pusat: semua data spasial satu blok dalam lima rak (survey, landbank, engineering, masterplan, konstruksi dan estate) dengan versi berlaku, asal, dan riwayatnya. `katalog_daftar()` dan `katalog_blok()` hanya membaca tabel sumber, tanpa menyalin data; yang ditolak atau ditarik tidak tampil sebagai berlaku. Layer masterplan ditandai belum berversi sampai tahap Masterplan. Rak wajib per kelompok klasifikasi ada di `ref_rak_wajib` dan diatur Section Head. Letak berkas hanya diberikan kepada Data Processing dan Section Head. Tab Repository yang lama bernama Berkas per job. Pembatal: `batal_98.sql`. Tanpa APK baru.

**Batas ditetapkan Section Head dan boundary dari job (v3.29.1).** Skrip `supabase/97_v3291.sql`. Lahan bisa diterima dengan batas elevasi yang berstatus ditetapkan Section Head; siapa yang menetapkan dan dasarnya tersimpan di `serah_petak.batas` dan tercetak di berita acara, termasuk bahwa Engineering belum mengesahkan. Halaman boundary terbuka untuk PIC tetap blok dan surveyor pemegang job yang disetujui dan belum selesai di blok itu. Pembatal: `batal_97.sql`. Tanpa APK baru.

**Boundary, serah terima lahan, dan as-built (v3.29.0).** Skrip `supabase/96_v3290.sql`, `worker/lgip_worker/serah.py`, `web/v3290.js`. Satu boundary (`petak_lahan`) untuk tiap pulau kavling dan tiap jalan, seperti bounded volume di Civil 3D. PIC surveyor menginput sebagai usulan, Data Processing atau Section Head memakainya. Saat Owner Estimate dihitung, boundary yang berlaku disalin ke `volume_oe_petak`, lalu Owner Estimate, opname, dan akun final (`volume_akhir`) dihitung per boundary; jumlahnya sama dengan volume total. Serah terima lahan menilai elevasi tiap boundary terhadap permukaan rencana dengan batas dari `ref_serah_aturan`; boundary belum bisa diterima sebelum batas itu disahkan Engineering. Register as-built (`asbuilt_objek`, `asbuilt_revisi`) terikat ke boundary yang sama dan memperingatkan objek yang ditutup sebelum diukur. Akun PIC surveyor masuk Portal hanya untuk halaman boundary bloknya sendiri (tautan `web/#boundary`); menu Portal lain tetap tertutup. Contoh data tiruan siteplan 20 ha: tombol Lihat contoh. Skrip pembatal: `batal_96.sql`, dijalankan sebelum `batal_95.sql`. Tanpa APK baru.

**Owner Estimate dan opname (v3.28.0).** Skrip `supabase/95_v3280.sql`, `worker/lgip_worker/volume.py`, `web/v3280.js`, `web/volume.html`, `web/volume/`. Portal, Hasil, tab Volume & opname: Owner Estimate pekerjaan tanah berversi, opname kumulatif per periode, klaim kontraktor, dan berita acara. Semua galian dihitung dari topo asli. Di area yang rencananya timbunan, darat dikupas 0,10 m dan area basah memakai replacement material 0,50 m dari topo asli; kedua tebal ada di `ref_volume_aturan` dan disalin ke tiap Owner Estimate. Worker menghitung lewat pekerjaan `volume_tanah`. Model 3D dari titik ukur memakai three.js 0.160 (`web/volume/sumber/model3d.js`, dibundel esbuild). Opname tidak bisa disepakati selama nilai BM di wilayahnya sintetis. Harga satuan tidak dicatat. Contoh data tiruan: `web/volume.html?contoh`. Tanpa APK baru.

**Identitas LINTANG (v3.27.0).** `field/www/lintang.js` (lambang, nama, peta letak regional; dipakai bersama), `web/v3270.js`, `field/www/v3270.js`, `supabase/94_v3270.sql`. Lambang tampil di kepala, Beranda, halaman masuk, awal bilah kondisi Command Center (tidak di atas peta), dan halaman Tentang LINTANG. Setiap lambang diberi kepanjangan lewat `namaLT()`, dengan huruf L, INT, AN, G ditonjolkan. Ikon aplikasi dari `field/assets/ikon.svg` dan `ikon-depan.svg`, layar pembuka dari `pembuka.svg`. Tema bawaan bernama LINTANG: mahogany, coral, ivory (kunci simpanannya tetap `korporat`); warna status dan warna data peta tidak berubah. Skrip 94 hanya mengganti teks yang dibaca pengguna. Perlu APK baru.

**Nilai sintetis bertanda (v3.26.0).** Skrip `supabase/93_v3260.sql`, `web/v3260.js`. Kolom `titik_kontrol.sintetis` mencatat nilai mana yang belum asli; tandanya lepas begitu nilainya diganti atau Section Head memanggil `titik_asli()`. Aturan QA/QC `Q18_SINTETIS` membuat hasil yang bersandar pada sertifikat atau titik kontrol sintetis paling tinggi bersyarat. Selisih elevasi terhadap titik yang datum tingginya masih sintetis menjadi peringatan, bukan kegagalan. Tanpa APK baru.

**Analisis spasial (v3.25.3).** `web/v3253.js`: tombol Jalankan analisis menyala hanya bila layer, batas, dan isiannya lengkap; yang kurang disebut di bawah tombol. Tanpa skrip database dan tanpa APK baru.

**Riwayat kalibrasi (v3.25.2).** `web/v3252.js`: Section Head bisa memperbaiki dan menghapus catatan kalibrasi dari Tim & alat, tab Alat. Tanda "belum aktual" hilang setelah nomor sertifikat asli diisi. Tanpa skrip database dan tanpa APK baru.

**Panel notifikasi (v3.25.1).** `web/v3251.js`: semua pilihan saring terlihat, dan baris tab yang melebihi layar bisa digeser dengan roda mouse atau penggeser. Tanpa skrip database dan tanpa APK baru.

**Nama berkas mengikuti nomor folder (v3.25.0).** Skrip `supabase/92_v3250.sql`. Angka di awal nama berkas sama dengan nomor folder Repository: 00.1 batas, 00.2 gambar acuan, 00.3 titik rencana, 00.4 data yang sudah ada, 01 RAW, 02 hasil olah (termasuk surface LandXML), 03.1 gambar lapangan, 03.2 gambar hasil, 04.1 berita acara, 04.2 laporan, 05 dokumentasi. Satu fungsi, `kode_folder`, menentukan keduanya. Nama sebelum perubahan tercatat di `nama_berkas_lama`.

**Folder Repository, kesehatan server, peringatan (v3.24.0).** Skrip `supabase/91_v3240.sql`. Tiap job di Repository punya enam folder tetap: 00 Data kerja, 01 RAW, 02 Hasil olah, 03 Drawing, 04 Berita acara dan laporan, 05 Dokumentasi. Letak dan nama berkas di penyimpanan tidak berubah; folder ditentukan dari kode di awal nama (`folder_repo`). `repository_daftar` menampilkan satu folder dari banyak job. Kesehatan sistem memisahkan berkas yang ditolak dari gangguan server. Peringatan selalu punya penanggung jawab, dieskalasi hanya ke orang yang akunnya aktif (`tujuan_eskalasi`), dan sebelum `peringatan_mulai` kabarnya hanya ke Section Head.

**Kesehatan dan kecepatan (v3.23.0).** Skrip `supabase/90_v3230.sql`. Prakiraan, ringkasan eksekutif, dan daftar blok dihitung lebih cepat dengan jawaban yang sama persis; job selesai memakai hasil hitung semalam (`realisasi_beku`) selama datanya tidak berubah. Saat diterbitkan, skrip Portal digabung menjadi satu unduhan (`field/tools/gabung.py`); sumbernya tetap berkas terpisah di `web/`. Tiga cacat dibetulkan: tombol Sesuai pada kelengkapan kiriman, pengingat Job Selesai saat ada sesi olah terbuka, dan pesan kekurangan pada pengajuan desain. Seluruh fungsi database kini diperiksa dengan `plpgsql_check` bila tersedia. Perbaikan tampilan ada di `web/v3230.js`.

**Toleransi ditetapkan Section Head (v3.22.1).** Skrip `supabase/89_v3221.sql`. Toleransi punya tiga keadaan: usulan, ditetapkan Section Head (`toleransi_tetapkan`), dan disahkan Engineering. Yang ditetapkan dipakai penuh, dan berita acara mencetak bahwa Engineering belum mengesahkan. Pembatal: `supabase/pembatal/batal_89.sql`. Tidak butuh APK baru.

**Unit di HP (v3.22.0, paket 6.1 langkah 3).** Skrip `supabase/88_v3220.sql` dan `field/www/v3220.js`. Sebelum Job Mulai, PIC melihat batas toleransi dan diingatkan bila alat yang dipilih belum cukup teliti (`unit_hp`); setelah data lolos QA/QC, job menampilkan hasil tiap unit dan pola pergeserannya. Ketelitian antar-titik dipisah dari ketelitian posisi. Pembatal: `supabase/pembatal/batal_88.sql`. Butuh APK baru.

**Pemantauan konstruksi per unit (v3.21.0, paket 6.1 langkah 1 dan 2).** Skrip `supabase/87_v3210.sql`, halaman Hasil › Papan unit, dan unsur desain baru Titik konstruksi unit. DXF Engineering dibaca worker (`baca_gambar`, `worker/lgip_worker/gambar.py`), lalu `web/unit_gambar.js` mengusulkan arti layer, membagi titik ke unit, dan memberi nomor (unit, jenis, urutan). Titik menjadi versi desain acuan, masuk sendiri ke job tiap tahap (`titik_unit_pasang`), dan hasil ukurnya dinilai `kesesuaian_hitung`: sesuai, tidak sesuai, atau belum bisa diputuskan bila selisih ditambah ketelitian alat melewati toleransi. Hasil dibekukan saat disahkan (`kesesuaian_unit`), titik di luar toleransi menjadi `ketidaksesuaian` yang diputuskan Engineering. Toleransi awal (`toleransi_konstruksi`) dan ketelitian alat (`ketelitian_alat`) adalah usulan; hasilnya bertanda sementara sampai disahkan. Pembanding titik lama juga diperbaiki: elevasi kosong tidak lolos dan salah pasang jauh terbaca. Desain di blok tanpa batas proyek diperiksa terhadap batas bloknya. Pembatal: `supabase/pembatal/batal_87.sql`. Tidak butuh APK baru.

**Antrean berkas hasil olah (v3.20.2).** Skrip `supabase/86_v3202.sql`. Hasil olah dari foto udara, LandXML, atau produk lain dulu tidak pernah bisa disetujui bila diolah setelah job ditutup, karena berkas RAW-nya memang tidak naik tahap. Sekarang sumber tanpa titik ukur dianggap sah selama tidak ditahan validasi, foto udara wajib punya uji titik cek, dan hasil tambahan pada job yang sudah ditutup disetujui sekali. Data titik tetap wajib lolos QA/QC. Pembatal: `supabase/pembatal/batal_86.sql`. Tidak butuh APK baru.

**Desain acuan dan versinya (v3.20.1, paket 4.1).** Skrip `supabase/85_v3200.sql` dan halaman Hasil › Desain acuan. Desain dibuat dan disahkan Engineering; LINTANG menyimpan versi yang diterima tim survey sebagai acuan geometri, titik, elevasi, dan volume. Baru unsur grading yang dibuka. Data Processing mengirim versi (`desain_ajukan`), worker memeriksa berkas dan menghitung galian timbunan memakai `civil3d_import` dan `surface_compare`, Section Head menerimanya lewat `decide`. Prinsip pemeriksaan: yang tidak terbukti benar tidak boleh lolos (koordinat, satuan, datum, dan batas yang tidak dinyatakan ditandai; satuan selain meter dan berkas berisi beberapa surface ditolak). Tahap siap bangun wajib membawa nama pengesah, nomor, tanggal, dan PDF bertanda tangan Engineering. Surface rencana hanya bisa masuk lewat halaman ini. Bila blok punya beberapa tanah asli berlaku yang bertumpang tindih, Section Head menetapkan satu (`eg_acuan`). Pembatal: `supabase/pembatal/batal_85.sql`. Tidak butuh APK baru.

**Logo baru (v3.19.0).** Titik kontrol di dalam lingkaran bidik dengan penunjuk utara, dipilih Section Head 31 Desember 2026. Sumber vektor `field/assets/ikon.svg` dan `ikon-depan.svg`; dipakai ikon aplikasi, layar pembuka, permintaan pembaruan, dan ikon tab peramban. Kepala Portal dan aplikasi tetap memakai logo LippoLand; tanda ini menggantikan lambang lama di sana bila logo LippoLand tidak dimuat. Tanpa skrip database. Butuh APK build 57.

**APK baru langsung meminta pembaruan (v3.18.0).** Skrip `supabase/84_v3180.sql`: setelah APK terbit, alur GitHub memanggil `rilis_apk()`. Tim diberi tahu, aplikasi menawarkan pembaruan, dan versi lama terkunci mulai hari kerja berikutnya. Di Kesehatan sistem, Section Head bisa mewajibkan saat itu juga atau menahan versi yang bermasalah (`atur_rilis()`). HP tanpa sinyal tidak dikunci. Bila skrip 84 belum ada, langkah itu dilewati dengan peringatan. Butuh APK build 56.

**Daftar periksa persetujuan (v3.17.0).** Skrip `supabase/83_v3170.sql`: `cek_setuju()` memeriksa setiap hal yang menunggu keputusan Section Head menurut jenisnya, `setujui_banyak()` menyetujui yang seluruh syaratnya terpenuhi sekaligus lewat `decide()` dan menyimpan hasil pemeriksaannya di riwayat keputusan. Tampilannya `setuju.js`, sama di Portal dan HP. Uji di GitHub kini berjalan tiga sekaligus (`LGIP_UJI_SERENTAK`). Butuh APK build 55. Fungsi `luas_titik()` memakai bentuk cekung bila GEOS 3.11 ke atas, dan bentuk cembung bila lebih lama.

**Pengingat Job Selesai, notifikasi terlipat, dan terrain layar penuh di HP (v3.16.0).** Skrip `supabase/82_v3160.sql`: `ingatkan_selesai()` berjalan tiap 15 menit pada jam kerja dan mengingatkan tim bila job tampak selesai tetapi Job Selesai belum ditekan (`pengingat_selesai`, pengaturan di `app_setting.pengingat_selesai`). HP juga memasang pengingat sendiri pukul 17.15 yang tetap muncul tanpa sinyal. `web/notif.js` melipat notifikasi menurut waktu dan menyaringnya menurut klasifikasi. Penampil terrain di HP kini mesin yang sama dengan Portal: `vt_mesin.js`, `vt_gambar.js`, `vt_layer.js`, `notif.js`, dan `three.min.js` di `web/` dan `field/www/` harus selalu sama, diperiksa `test_v3160.py`. Uji penutup Terrain dan Spatial terhadap rumus tepat ada di `test_penutup.py`. Butuh APK build 54.

**Laporan harian otomatis (v3.15.0).** Skrip `supabase/81_v3150.sql`: `sesi_kerja` mencatat rentang Job Mulai sampai Job Selesai tiap tahap. Saat selesai, `laporan_otomatis()` membuat laporan tiap hari kerja untuk PIC, asisten, dan Data Processing
(kolom `otomatis`, `jam_kerja`, `bukti`); libur, cuti, dan hari job ditahan dilewati kecuali ada kegiatan. Laporan yang sudah ada tidak ditimpa. Tidak masuk antrean tinjau. Jam kerja Data Processing = gabungan rentang (`jam_orang()`).
Pengingat A02 dan A16 hanya untuk yang belum menekan Job Mulai. Portal: `web/v3150.js`. Uji: `worker/tests/test_v3150.py`.

**Nama RAW dan PROCC, kode unik, angka dari data (v3.14.0, APK build 53).** Skrip `supabase/80_v3140.sql`. Nama berkas: `0.x_<kode job dengan RAW sebelum tanggal>` untuk kiriman PIC, `1.x_<... PROCC ...>_vNN` untuk hasil Data Processing (`kode_tanda()`).
Kode job baru memuat `P01`, `P02` = pekerjaan ke berapa untuk blok, klasifikasi, type, dan object yang sama (`assignments.urut_ke`); kode lama tetap. `job_hitung()` menghitung berkas, titik unik, dan luas (surface, lalu poligon patok, lalu
sebaran titik dipotong batas proyek); mengisi laporan harian, kiriman, laporan olah, dataset, `job_titik` (KPI), dan prakiraan. Angka yang diketik di aplikasi diabaikan `angka_otomatis()`. Uji: `worker/tests/test_v3140.py`.

**Dataset pengukuran dan versi produk (v3.13.0, paket 3.2).** Skrip `supabase/79_v3130.sql`: `dataset_ukur` (satu per job lapangan; kiriman diterima = revisi) dan `dataset_berkas`; `produk_versi` dan `produk_isi`
(satu versi berlaku per blok, jenis, rincian, object, bagian); disusun pemicu `trg_dataset()` yang tidak pernah menggagalkan pekerjaan. `asal_usul(uuid)` membaca produk, dataset, alat, job, dan Work Order sekaligus;
`produk_tarik()` mengembalikan versi sebelumnya. Data existing job baru diambil dari produk yang berlaku. Portal: `web/v3130.js`, menu Hasil > Dataset dan versi. Mengosongkan data uji: hapus `assignments` lebih dulu, versi produknya ikut terhapus. Uji: `worker/tests/test_v3130.py`.

**Uji semua jenis job sampai arsip (v3.12.3, paket 2.8a).** `worker/tests/test_v3123.py` menjalankan 99 job (13 object x 2 type dan 7 jenis studio, di tiga regional) dari Work Order sampai arsip dengan peran sebenarnya.
Uji ini menemukan jam kerja kosong dihitung 24 jam lalu ditolak; diperbaiki di `supabase/78_v3123.sql`.

**Kolom lama job dihapus (v3.12.2, paket 2.2 langkah 3).** Skrip `supabase/77_v3122.sql`: `priority`, `area`, dan `job_code_lama` dihapus dari `assignments` setelah diperiksa kosong atau sama dengan
penggantinya (`prio` dari klasifikasi); `v_job_board` ditulis ulang. Portal: tiga formulir job lama yang sudah tidak dipakai dan pencarian kode lama dibuang. Butuh aplikasi HP build 52 atau lebih baru.
Uji: `worker/tests/test_v3122.py`.

**Worker lebih cepat dan pemicu langsung (v3.12.1).** Skrip `supabase/76_v3121.sql`, worker 2.6.1: kontur, titik janggal, dan fitur layer disimpan per 2.000 baris (`Job.banyak()`),
bukan satu per satu; DSM tidak lagi menandai lereng curam sebagai tanda breakline kurang, dan potongan kontur derau yang lebih pendek dari 20 kali jarak titik tidak digambar;
waktu selesai memakai `clock_timestamp()`. `dispatch_job()` menyalakan worker lewat `workflow_dispatch` dengan kunci berizin Actions saja dari Vault (`lgip_github_token`),
juga untuk job yang diulang. Uji: `worker/tests/test_v3121.py`, `test_v3120.py`.

**Layer acuan, foto udara, dan saringan lahan (v3.12.0, paket 2.7, 7.1, 5.3).** Skrip `supabase/75_v3120.sql`, worker 2.6.0 (`spasial.py`): layer acuan dari KMZ,
LandXML (bidang, alignment, garis), GeoTIFF, dan ZIP gambar dengan berkas dunianya; `uav` membangun surface dari DSM dan menguji titik cek (RMSEz, LE90, CE90);
`saring_lahan` menilai lahan dari kriteria berbobot dan mengeluarkan daerah larangan; gorong-gorong pada hidrologi, sama di browser dan worker; `blok_ringkas()` dan
`blok_tumpang()`. ECW dan DWG tidak dibaca. Uji: `worker/tests/test_v3120.py`.

**Kode regional dan APK build 51 (v3.11.0, paket 2.4 dan 2.3b).** Skrip `supabase/74_v3110.sql`: job dan proyek baru memakai kode regional resmi
(`kode_regional()`), kode lama tetap; `aturan_qa()` membawa angka perimeter, batas jarak, dan batas kerja ke HP. Android (`field/www/v3110.js`): periksa lebar
data di luar batas lahan, daftar ukur ulang dengan penunjuk arah, alasan posisi jauh, alat tiap berkas. Penilai titik janggal di `tin.js` disamakan dengan
server. `field/www/vt_mesin.js` adalah salinan `web/vt_mesin.js` dan harus sama persis. Uji: `worker/tests/test_v3110.py`.

**Integritas dan data induk geodesi (v3.10.0, paket 2.6a dan 2.5a).** Skrip `supabase/73_v3100.sql`: proyek yang berisi data tidak bisa dihapus; pekerjaan
macet hanya dipulihkan `olah_lewat_waktu()`; `ref_crs` dan `ref_datum_tinggi` menjadi daftar CRS dan datum yang sah (Q09); `batas_kerja()` memilih batas untuk
Q08, jarak posisi, dan laporan baca berkas; `integritas_periksa()` berjalan tiap malam. Skrip Wilayah Uji pindah ke `uji/wilayah_uji.sql` karena tidak pernah
dipasang di produksi. Uji: `worker/tests/test_v3100.py`.

**Alat, posisi, titik resmi, dan perimeter (v3.9.0, paket 2.3).** Skrip `supabase/72_v390.sql`: posisi petugas menyimpan alat dan jarak ke blok (hanya
peringatan), berkas ukur menyimpan semua alat (`equipment_ids`), titik KPI dihitung dari berkas yang disetujui untuk PIC job pada bulan persetujuan
(`job_titik`). Tab Alat, Perimeter lahan: data ukur harus melewati batas lahan sejauh 3 kali beda tinggi; angkanya di Data induk. Uji: `worker/tests/test_v390.py`.

**Alat terrain untuk Data Prosesor (v3.8.0).** Tab Alat di penampil terrain (`web/vt_alat.js`, `web/vt_pdf.js`): merapikan segitiga tepi, uji ketelitian dengan
titik cek (RMSEz, LE90, kelas BIG), galian dan timbunan per area, catatan ukur ulang ke PIC, tampungan bertingkat, dan lembar PDF berskala. Skrip
`supabase/71_v380.sql` menambah tabel `uji_surface` dan `catatan_terrain` serta parameter `tepi_sisi_maks` dan `tepi_sudut_maks`. Worker 2.5.0. Uji:
`worker/tests/test_v380.py`.

**Penampil terrain teknis (v3.7.0).** Halaman Terrain memakai `web/vt_mesin.js` (hitungan dari TIN) dan `web/vt_gambar.js` (denah, potongan, 3D). Data
diambil dari LandXML surface, jadi sama dengan yang dibuka di Civil 3D: interval kontur bebas, water drop, daerah tangkapan air, arah lereng, golongan
interpolasi dan ekstrapolasi, potongan memanjang dan melintang dengan Sta dan VE, unduhan DXF dan CSV, serta sepuluh gaya visual 3D. Worker 2.4.0
(`hidrologi.py`) menulis daerah tangkapan air, alur, dan cekungan ke DXF pada layer `V-SM02-HYD-WSHD-PG-EXST`, `V-SM02-HYD-STRM-LN-EXST`, dan
`V-SM02-HYD-POND-PG-EXST`. Tanpa perubahan database. Uji: `worker/tests/test_v370.py`, termasuk perbandingan mesin browser dengan worker.

**Satu kolom per makna pada job (v3.6.0).** Skrip `supabase/70_v360.sql` memindahkan prioritas klasifikasi ke `ref_job_opsi.prioritas` (wajib untuk klasifikasi; ORIG = P2). `assignments.prio` diisi pemicu dari sana, dan perubahan di Data induk ikut ke job yang masih berjalan. Tenggat yang diganti langsung melepas lama pekerjaan, jadi keduanya tidak pernah berbeda. `job_kolom_periksa()` mencari job yang kolom hitungannya berbeda, `job_kolom_samakan()` membetulkan job berjalan tanpa mengubah kode job. Kolom lama `priority`, `area`, dan `job_code_lama` belum dibuang.

**Syarat data per jenis pekerjaan (v3.5.0).** Skrip `supabase/69_v350.sql` memasang 23 butir yang disetujui: tiap keluaran punya asal (`ref_job_syarat.cara`: unggah, hitung, lapangan, pilih). Daftar patok hanya dari titik yang kodenya ditandai patok di kamus (`survey_code_dictionary.batas`: pbe, pbn, pbr, pbk, bt); titik sengketa (pbs) dan batas desa (bds) ditampilkan terpisah dan tidak membentuk luas. Selisih stakeout dihitung satu tempat (`pasangan_rencana()`). Untuk stakeout, titik rencana harus ada sebelum Job Mulai yang pertama; job yang sudah berjalan tidak terkena. `patok_usul_batas()` mengusulkan draf batas blok kelas B, `kontrol_serah()` mencatat titik kontrol yang diserahkan. Berkas turunan surface dan titik olahan tidak lagi dihitung sebagai Peta atau Data. Worker 2.3.0. Mesin terrain HP menghasilkan bentuk surface yang sama dengan server, kecuali tepi di garis batas dan penanda titik janggal; keduanya menyusul di APK berikutnya. Rangkaian uji kini juga membaca baris HASIL dari berkas uji lama yang tidak memberi kode keluar.

**Ketelitian terrain (v3.4.1).** Diuji dengan lapangan karangan yang permukaan sebenarnya diketahui (`worker/tests/tools/lapangan_terrain.py`, uji `test_v341.py`). Skrip `supabase/68_v341.sql`: versi olah menyimpan titik menurut urutan ukur, karena breakline disambung menurut urutan titik; sebelumnya urutannya berubah dan breakline melompat. Buat ulang versi olah dan surface lama yang memuat kode garis. Mesin terrain: koordinat simpul dibulatkan ke ketelitian LandXML (0,1 mm) sebelum triangulasi; tepi surface dipotong tepat di garis batas; titik janggal dinilai terhadap bidang tetangganya atau garis breakline-nya sendiri (ambang bawaan 0,3 m), dengan bobot jarak dan kelengkungan umum lahan supaya lahan bergelombang bertitik jarang tidak dituduh (v3.5.0); titik kembar yang berbeda tinggi diperingatkan. Parameter `tanpa_janggal_dari` dan tombol di Analisis Terrain (`web/v341.js`) membangun ulang surface tanpa titik yang ditandai; titik ukurnya tetap tersimpan. Hasil volume menambah galian dan timbunan di atas ambang, yang tidak memuat volume semu dari derau ukur.

**Satu hitungan tahap job dan aturan retensi (v3.4.0).** Skrip `supabase/66_v340.sql`: kolom lama `stage_code`, `stage_name`, `progress_pct` (`v_job_stage`) dan `stage_pct` (`v_job_board`) kini diturunkan dari `ref_tahap`, sehingga Portal, Command Center, Ruang kendali, tautan permintaan, dan HP dengan APK lama menampilkan tahap serta persen yang sama tanpa APK baru; `job_base_stage()` dan `job_pct()` dihapus. Persen yang dilaporkan petugas ditampilkan terpisah sebagai laporan petugas. Skrip `supabase/67_v340.sql`: `ref_retensi` (kabar terbaca 90 hari, posisi petugas 12 bulan, audit 24 bulan dan hanya bila sudah diarsipkan, log pekerjaan server 6 bulan), dijalankan `retensi_jalankan()` tiap Minggu malam. Mode awal `retensi_mode` = "hitung": belum ada yang dihapus. Berkas ukur, foto, dan hasil tidak pernah dihapus otomatis. Di Ruang Olah, bagian QA/QC server terbuka sendiri dan diberi tanda selama data ukur belum diperiksa. Uji: `worker/tests/test_v340.py`.

**Laporan harian sebagai catatan harian (v3.3.1).** Keputusan Section Head: jam kerja 8 jam (08.30 sampai 17.30, istirahat 12.00 sampai 13.00), dan hasil sebuah job dihitung saat job selesai, bukan dari laporan harian. Skrip `supabase/65_v331.sql` menyimpan jam kerja baku di `app_setting` kunci `jam_kerja` dan memasang `dp_harian_murni()`: angka titik dan berkas di laporan harian selalu 0, jam kosong diisi jam baku. Lembur tidak dihitung: `dp_jam_wajar()` menolak jam di atas jam baku, dan `hari_kerja_berikut()` memberi hari kerja lanjutan yang melewati akhir pekan, hari libur, dan cuti. Formulir laporan harian di Portal tidak lagi meminta jumlah berkas dan titik, dan daftar menandai laporan yang bukan 8 jam. Catatan: `v_kpi_person_month` masih menjumlahkan titik dari laporan harian, sehingga angka itu menjadi 0 untuk laporan baru sampai sumbernya dipindah ke job selesai (Gelombang 2). Uji: `worker/tests/test_v331.py`.

**Perbaikan dari uji terima (v3.3.0).** Skrip `supabase/64_v330.sql`: `report_gate()` kini menolak laporan pengolahan bila data ukur mentah job itu (CSV, TXT, PNT, XLS, XLSX berperan ukur) belum punya versi olah yang lolos QA/QC server dan belum dilepas Section Head; sebelumnya data mentah yang tidak pernah diperiksa lolos. `dp_jam_wajar()` membatasi jam kerja laporan harian Data Processing paling banyak 16 jam. Di Portal, dua tombol di Lokasi blok diberi nama yang tidak tertukar: "Unggah batas proyek" dan "Unggah titik blok". Uji: `worker/tests/test_v330.py`.

**Status pengembangan di Kesehatan sistem (v3.2.2).** `web/v322.js` menambah kartu "Status pengembangan LINTANG": posisi tiap ranah terhadap target, kemajuan uji terima, dan langkah berikutnya. Isinya dibaca dari `app_setting` kunci `status_lgip`, sehingga diperbarui tanpa memasang ulang Portal. Angka persen adalah perkiraan, bukan hasil ukur otomatis. Tidak ada perubahan struktur database.

**Batas blok dari berkas (v3.2.1).** `web/v321.js` menambah tombol "Unggah dari berkas" di halaman Batas blok: KML, KMZ, SHP, DXF ASCII, GeoJSON, dan LandXML (Parcel dengan Line, Curve, IrregularLine; atau CgPoint berurutan sebagai sudut). Satu berkas boleh berisi banyak poligon; nama poligon dicocokkan ke ID lokasi, kode, atau nama blok, dan bisa dikoreksi di pratinjau. Poligon untuk blok yang sama digabung menjadi satu batas. Semuanya disimpan sebagai draf lewat `batas_masuk`, jadi pemeriksaan otomatis dan pengesahan Section Head tidak berubah. Tidak ada perubahan database. DWG tidak dibaca; simpan sebagai DXF.

**Satu sumber tahap job, fase 1 (v3.2.0).** `supabase/63_v320.sql` menjadikan tiga belas tahap di `ref_tahap` satu-satunya kosa kata tahap: kolom `persen` per tahap, dan tahap baru `siap` (Siap ukur) di antara `terima` dan `ukur` (Sedang ukur). `tahap_hitung` menghitung langkah dan tahap job dalam mode sistem, sehingga hasilnya sama siapa pun pemicunya; `job_facts` kini terbaca juga dalam mode itu (sebelumnya langkah yang dicatat worker, jadwal, atau admin database bisa keliru). Pemicu peristiwa ditambah pada `survey_files`, `field_checkins`, dan `dp_daily_reports`. `tahap_selisih` menghitung job yang catatannya tertinggal (dipakai pemantau) dan `tahap_selaras` memperbaikinya tiap hari. `v_job_stage` dan `v_job_board` mendapat kolom `tahap_kode`, `tahap_nama`, `tahap_persen` di ujung; kolom lama tidak berubah, dan Portal, Android, serta worker belum membaca kolom baru. Uji: `worker/tests/test_v320.py`.

**Uji otomatis dan satu nomor versi (v3.1.1).** Alur `.github/workflows/uji.yml` berjalan pada setiap dorongan: `worker/tests/jalankan.sh` membangun database kosong dari seluruh skrip `supabase/` di atas tiruan lingkungan Supabase (`worker/tests/tools/tiruan_supabase.sql`), memuat data contoh karangan (`worker/tests/tools/data_contoh.sql`), memeriksa bahwa setiap fungsi dan tabel yang dipanggil Portal dan Android ada di database (`selaras.py`), memeriksa nomor versi (`versi.py`), lalu menjalankan seluruh berkas uji. `VERSION` di `config.js` adalah satu-satunya nomor rilis dan harus sama dengan versi tertinggi di README ini. Halaman Kesehatan sistem menampilkan rilis Portal, migrasi database terakhir, dan versi worker (`web/v311.js`). Tidak ada perubahan database.

**Validasi baca berkas (v3.1.0, Tahap 1 paket 1.5).** `supabase/62_v310.sql` menambah data induk `ref_batas_validasi`, kolom `survey_files.validasi` (lolos, catatan, ditahan, dilepas), fungsi `validasi_simpan` (worker) dan `validasi_lepas` (Section Head), serta gerbang yang menolak versi olah dan QA/QC untuk berkas yang ditahan. Worker 2.2.0 (`worker/lgip_worker/validasi.py`) membuat laporan baca untuk tiap berkas saat ingest dan impor layer: baris terbaca dan dilewati dengan nomor baris, kolom yang dipakai, tanda koma desimal, E dan N tertukar, rentang koordinat, jarak pusat data ke blok, titik kembar, geometri tidak sah, dan kelengkapan keterangan. Laporan disimpan di `survey_files.metadata -> validasi`. Mode awal `catat` (`app_setting.validasi_mode`): temuan berat hanya dicatat; mode `tahan` menahan berkas. `run_qaqc` dan 17 aturannya tidak diubah. Worker tetap berjalan di database yang belum memuat skrip 62. Uji: `worker/tests/test_v310.py`.

**Ruang kendali hanya lihat, tanpa akun (v2.8.4).** Untuk pemantau yang belum punya akun (Head of Masterplanning sampai migrasi ke IT): halaman `web/kendali.html#k=<kunci>` menampilkan ringkasan Ruang kendali, yaitu jumlah job, kesiapan tiap tim, peta lokasi blok dan daftar job aktif. Tidak memuat posisi petugas, berkas ukur, titik kontrol atau KPI perorangan, dan tidak ada yang bisa diubah. Tautan lahir tertutup; Section Head membuka, menutup dan menggantinya dari Ruang kendali › Tautan Ruang kendali, dan melihat berapa kali tautan dibuka. Skrip database: `supabase/57_v284.sql`. **ID instrumen** sekarang awalan, tipe dan nomor seri (`GNSS-S850-SN0000001`, `SOKKIA-CX105-AB0001`): awalan GNSS untuk GNSS, merk untuk jenis lain (`supabase/55_v282.sql`).

**Aturan job dan tautan (v2.8.3).** Job hanya dapat dibuat dari Work Order yang terbit (status baru atau diproses), baik oleh Section Head maupun lewat usulan Data Processing; penerbitan job tetap hanya oleh Section Head. PIC Surveyor, Asisten Surveyor dan Data Processing dapat membagikan tautan permintaan ke divisi lain (Android: Semua modul, Tautan permintaan; Portal: halaman Work Order), dan memakai formulir yang sama untuk mengajukan pekerjaan studio dengan divisi *Survey & Pemetaan (internal)*. Formulir permintaan memuat divisi *Quantity Surveyor*. Alat hanya bisa dicatat dipakai oleh personel dari tim pemilik alat. Di Ruang kendali, Section Head mendapat *Salin tautan Ruang kendali* untuk akun pemantau berperan Manajemen Eksekutif (hanya lihat). Skrip database: `supabase/56_v283.sql`. Uji lama membuat job tanpa Work Order, jadi basis data uji dijalankan dengan `app_setting.job_wajib_wo = false`; `test_v283.py` menyalakannya sendiri.

**Prakiraan (v2.6.0, langkah 1 dan 2).** Command Center, tab Prakiraan: realisasi titik dan luas dihitung otomatis dari berkas ukur yang dikirim PIC dan dari hasil olah (angka ketikan laporan harian tetap sebagai pembanding), cuaca dibaca dari laporan harian dan catatan aktivitas, lalu dihitung perkiraan selesai tiap job dan Work Order, potensi terlambat beserta sebabnya, dan produktivitas per jenis pekerjaan. Jalankan `supabase/49_v260.sql` (hanya menambah fungsi baca; tidak ada tabel baru). Selama satu jenis pekerjaan belum punya 20 job selesai, perkiraan memakai durasi baku dan laju job berjalan. Hanya Section Head yang bisa membukanya; database menolak peran lain. Job yang sudah selesai memakai angka laporan hasil akhir yang disetujui; target pada job tidak wajib. Uji: `worker/tests/test_v260.py`. Instrumen v2.8.2 (`supabase/55_v282.sql`): ID instrumen = jenis alat dan nomor seri (mis. GNSS-SN0000001), terbentuk sendiri saat nomor seri diisi; instrumen tanpa nomor seri tetap memakai ID lamanya; ID lama disimpan. Job v2.8.1 (`supabase/54_v281.sql`, `web/v281.js`): Section Head bisa membatalkan job dengan alasan (riwayat tetap ada, bisa dipulihkan) dan menghapus permanen job yang belum punya data kerja; daftar job dibatalkan ada di Papan Job. Standar Drawing v1.1 (`supabase/52_v272.sql`): layer CAD 124 kode memakai nama layer induk LippoLand, kode berawalan ab- memakai layer as-built, dan DXF dari server maupun HP memakai layer serta warna kamus v1.1 (`worker/lgip_worker/layer_induk.json`, `field/www/layer.js`), sama dengan template `LIPPOLAND_C3D_GEO_STANDARD.dwt`. Kontur, batas surface, TIN dan breakline mengikuti status surface: tanah asli (SM02 EXST), as-built (SM05 AB, bila lebih dari separuh titik berkode awalan ab-), rencana (C-SM05 DESN, surface FG). Perapian keamanan database (`supabase/51_v271.sql`): tiga tampilan KPI kembali tunduk pada RLS pemanggil, dua belas fungsi bantu diberi `search_path` tetap. Simbol peta: BM segitiga, control point bujur sangkar bersilang, check point belah ketupat bercentang, dengan pemilih jenis bergambar di formulir titik; job berupa pin (kosong = belum dimulai, berisi = sedang dikerjakan); ukuran dan bidang ketuk disesuaikan untuk layar sentuh. Halaman Cuti dan izin (Portal) dan layar Cuti dan libur (Android, Section Head): catatan bisa diubah dan dihapus dari keduanya, saringan rentang waktu dan nama, catatan orang yang akunnya nonaktif bisa diperbaiki, catatan ganda untuk orang dan tanggal yang sama ditolak (uji: `worker/tests/test_cuti.py`). Sepuluh uji alur lama (versi 0.3 sampai 0.9) diarsipkan di `worker/tests/arsip/` dan tidak ikut dijalankan.

**Tanya cepat (v2.7.0).** Command Center, tab dan tombol Tanya: delapan pertanyaan siap pakai (pekerjaan belum selesai, pekerjaan per jenis dan periode, titik kontrol dan verifikasi terakhir, produktivitas tiap PIC, perbandingan permukaan, Work Order terbuka, kalibrasi alat, data menunggu Data Processing) dengan saringan tim, periode, dan jenis pekerjaan; jawaban berupa kalimat dan tabel yang bisa diunduh. Kotak ketik memakai pencocokan kata kunci, bukan AI. Jalankan `supabase/50_v270.sql` (satu fungsi baca, `tanya`). Hanya Section Head, Head, dan Executive. Uji: `worker/tests/test_v270.py`.

**Rilis dan pemantauan (27 Desember 2026).** (1) Versi APK = dua angka pertama `VERSION` di `config.js` + nomor build (mis. 2.7.43), jadi tiap APK punya versi sendiri; setelah build diperiksa, arahkan `app_setting.versi_android` (versi dan url) ke build itu agar HP diminta memperbarui. (2) Saat Portal terbit, alamat berkas skrip diberi nomor rilis, sehingga browser tidak memakai skrip lama. (3) `.github/workflows/pantau.yml` memeriksa tiap jam: Portal, server, database, mesin olah, jadwal otomatis, kapasitas, dan aturan akses; bila ada yang gagal, GitHub mengirim email ke pemilik repositori.

**Lingkungan uji (27 Desember 2026).** Proyek Supabase kedua, LGIP-UJI, berisi struktur yang sama tanpa data tim. Saat Portal terbit, `uji/susun.py` membuat salinan situs di alamat `…/uji/` (Portal `…/uji/web/`, aplikasi web lapangan `…/uji/field/`) yang memakai server di `uji/server.json` dan menampilkan pita "LINGKUNGAN UJI". Kodenya sama persis dengan yang dipakai tim; yang berbeda hanya `config.js`. Perubahan database dicoba dulu di proyek uji sebelum dipasang ke proyek utama.

**Baru di v2.4.1 (perbaikan sebelum uji coba, tanpa fitur baru):** `claim_first_admin` hanya berlaku pada pemasangan baru (`supabase/48_v241.sql`); mesin terrain memakai CDT berlisensi MPL-2.0 sebagai pengganti Triangle, dengan hasil yang sama pada seluruh uji; Portal tidak lagi memuat skrip dari CDN dan memasang kebijakan konten (`web/csp.js`, `web/vendor/`); citra Esri tanpa kunci dilepas dan sumber citra diatur di `config.js` (`CITRA_URL`); mesin olah bisa dijalankan di PC kantor (`worker/jalankan_di_pc.bat`) dan worker GitHub dimatikan lewat variabel `LGIP_WORKER_GITHUB`; berkas data internal dipisah ke paket tersendiri. Rincian: [`docs/PERUBAHAN_v2.4.1.md`](docs/PERUBAHAN_v2.4.1.md).

**Baru di v2.4.0:** prioritas job P1 sampai P4 dihitung dari klasifikasi (`assignments.prio`, `prioritas_klas`) dan mengurutkan job PIC yang tenggatnya sama, di Android, Portal dan notifikasi; Kesehatan sistem membaca pemakaian berkas langsung dari penyimpanan beserta rinciannya (`isi_penyimpanan`) dan memberi tahu Section Head pada 70% dan 90% (`cek_kapasitas`); halaman Android dimuat ulang dengan menarik layar di ujung bawah atau atas.

**Baru di v2.3.0:** tampilan Android biru korporat dengan latar terang, huruf Roboto, kisi pintasan di Beranda, dan empat karakter peran; skor KPI menurut peran di Android (`kpi_tampil`); Sabtu, Minggu dan cuti bersama dihitung libur di tenggat, peringatan dan KPI, termasuk jam (`jam_tanpa_libur`, `mundur_kerja`); alamat server diperiksa sebelum masuk pertama kali, dan HP dapat dipindah ke server lain di domain `SERVER_DOMAIN` (`config.js`) tanpa APK baru. SQL: `47_v240.sql`.

**Baru di v2.2.0:** Head of Masterplanning membaca KPI tim dan KPI Section Head (`kpi_sh`), di Portal dan Android; kalender libur (`ref_libur`) dipakai menghitung tenggat, peringatan laporan harian dan KPI, dengan libur nasional 2027 menurut SKB 3 Menteri dan cuti bersama yang diberlakukan Section Head; job tetap boleh dikerjakan pada hari libur, dan PIC serta asisten yang bekerja diingatkan menukar hari day-off di Proint HRIS (`kerja_libur`). Hak akses per orang yang terpisah dari peran (`ref_hak`, `hak_akses`, `atur_hak`), ditegakkan database dan berlaku langsung di Portal dan Android; tool QA/QC data RAW dengan penyesuaian kode titik ke MPD-SVY-STD-01 (`field/datalama.js`) dan data lama ke Repository oleh Data Processing (`data_lama`, `simpan_data_lama`); menu Portal diringkas sehingga satu fungsi hanya ada di satu tempat; Portal rapi di layar HP; aplikasi Section Head menjadi lima tab; pengingat versi aplikasi hanya di Kesehatan sistem. SQL: `supabase/44_v220.sql`, lalu `supabase/45_v220_akses.sql`.

**Baru di v2.1.0:** Data Processing yang diberi izin Section Head dapat mengajukan job di wilayahnya, dan job baru dibuat setelah Section Head menyetujui (`usulan_job`, `ajukan_job`, `putus_usulan`); Section Head melihat siapa yang sudah memakai versi terakhir dan diberi tahu setiap ada anggota tim yang memperbarui (`status_versi`); entri umum "Lintas Divisi" tidak lagi dihitung sebagai blok tanpa PIC; tanggal dan istilah pada peringatan dan rekomendasi memakai bahasa Indonesia. SQL: `supabase/43_v210.sql`.

**Baru di v2.0.0 (versi uji coba 4 Januari 2027):** kartu informasi job di Command Center saat mouse didekatkan ke titiknya: Work Order, status, progres, jadwal, data ukur, dan analisa (`job_info`, `web/v200.js`); penampang melintang di HP; ringkasan terrain ikut kiriman dan tampil di Kontrol mutu serta Ruang Olah; batas jarak titik per klasifikasi job; catatan ekspor koordinat; DXF server memakai layer kode MPD-SVY-STD-01 yang sama dengan HP; semua alamat server ada di satu berkas `config.js`; alat gladi dan pemeriksaan pindah server di `migrasi/`. Berkas: `supabase/42_v200.sql`, `web/v200.js`, `field/www/v200.js`, `migrasi/`.

**Baru di v1.9.0:** pratinjau terrain di Android, juga tanpa sinyal: denah dan 3D, elevasi, lereng, celah data, kontur, dan daftar tempat yang perlu diperiksa sebelum pulang; ekspor DXF berlayer MPD-SVY-STD-01 yang bisa dilampirkan ke kiriman. Mesinnya (`field/www/tin.js`) menghasilkan segitiga dan kontur yang sama dengan server. Pembaca DXF di server kini membaca berkas AutoCAD dan Civil 3D berakhiran baris Windows. Pustaka Delaunator 5.0.1 dan Constrainautor 4.1.0 (ISC) diunduh `field/tools/pustaka.py`. Berkas: `supabase/41_v190.sql`, `field/www/v190.js`.

**Baru di v1.8.0:** data ukur diperiksa QA/QC di HP sebelum dikirim, juga tanpa sinyal, dengan aturan yang sama dengan server (`aturan_qa`, `field/www/qa.js`); data yang tidak lolos hanya bisa dikirim dengan alasan; Excel (XLSX, XLS) diterima dan disalin ke CSV; desimal koma dibaca utuh; aturan kalibrasi alat (Q12) kini terbaca pada versi olah; Kontrol mutu kiriman di Portal dan ruang kendali. SheetJS 0.20.3 diunduh `field/tools/pustaka.py` dengan pemeriksaan SHA-256. Berkas: `supabase/40_v180.sql`, `web/v180.js`, `field/www/v180.js`, `field/www/qa.js`. Command Center dan Tautan lintas divisi untuk Section Head di Android (`field/www/v181.js`); penjelasan singkat saat mouse didekatkan ke setiap tombol, menu, dan isian di Portal (`web/penjelasan.js`).

**Baru di v1.7.0:** kunci versi Android (aplikasi lama hanya bisa mengunduh versi baru, dijaga juga di server lewat `jaga_versi`); estimasi titik dan luas opsional; data kerja diingatkan tetapi tidak wajib; status permintaan lintas divisi mengikuti Job Mulai; ikon baru; APK tanpa cadangan data ke luar HP, kebijakan konten (CSP), dan pustaka terkunci (`package-lock.json`). Berkas: `supabase/39_v170.sql`, `web/v170.js`, `field/www/v170.js`, `field/tools/ikon.cjs`, `field/tools/amankan_manifest.py`. Setiap rilis Android: perbarui `versi_android` (nomor dan tautan APK) lalu `versi` di `app_setting` setelah APK selesai dibangun.

**Baru di v1.6.0:** kode klasifikasi LAC, TOP, MPL, ENG, PROJ, DBS; permintaan lintas divisi lewat satu tautan tanpa akun (`web/permintaan.html`), dirapikan Section Head menjadi Work Order; lama pekerjaan diisi Section Head dan tenggat dihitung darinya; titik kontrol pindah ke menu Database dengan ketelitian, foto, riwayat, lembar deskripsi dan unduhan KML; notifikasi ke aplikasi setiap versi baru. Berkas: `supabase/38_v160.sql`, `web/v160.js`, `field/www/v160.js`.

**Baru di v1.5.0:** titik kontrol (BM, control point, check point) dengan nama dan nilainya di Portal, peta Command Center dan Tools Android; cek alat di titik kontrol sebelum mengukur; koordinat titik hanya masuk server setelah izin IT dicatat Section Head; pemeriksaan batas di laptop tanpa mengunggah; konversi UTM, TM-3 dan lintang bujur; faktor skala grid ke lapangan; penyaring data pribadi; unggah berkas besar yang bisa dilanjutkan; akses baca Head of Masterplanning. Perkiraan koordinat blok tidak lagi disimpan di repositori ini. Berkas: `supabase/37_v150.sql`, `web/v150.js`, `field/www/titik.js`, `field/www/v150.js`.

**Baru di v1.4.0:** menu Portal bernomor menurut alur kerja; zona UTM dan kode SRGI2013 tiap blok dikenali dari titiknya; QA/QC Q16 menandai data di zona yang salah; cap foto dengan koordinat, kode QR berita acara dan stiker alat, pemberitahuan versi baru, laporan bulanan; paket QField untuk semua zona UTM Indonesia. Berkas: `supabase/36_v140.sql`, `web/v140.js`, `field/www/crs.js`, `field/www/v140.js`.

**Baru di v1.3.2:** Command Center dibuka dengan peta normal 2D; titik blok berwarna per tim (LKC, CKR, GMTD) yang bisa diketuk, kartu blok dengan kisi MGRS, daftar dan pencarian blok, radar di blok yang job-nya sudah dimulai, dan kabar job baru dimulai. Berkas: `web/v132.js`, `web/v120.js`.

**Baru di v1.3.1:** dua tema Portal, Militer dan Putih, dengan latar relief kontur 3D (menu akun atau halaman masuk); Beranda Android Section Head dan Data Processing menampilkan job yang menunggu data kerja; aturan QA/QC Q14 dan Q15 dipastikan aktif di server. Berkas: `supabase/35_v131.sql`, `web/v130.js`, `field/www/v130.js`.

**Baru di v1.3.0:** data kerja PIC (batas, gambar, titik rencana, data existing, spesifikasi) disiapkan Data Processing atau Section Head; berita acara wajib dengan kode unik; hasil wajib Data Processing per object; isu lapangan, area dispute, pembaruan landbank; lima object baru; satu menu untuk Portal dan Command Center, tema sistem militer, menu kiri bisa diperkecil, Titik terkini di semua peta. Berkas: `supabase/34_v130.sql`, `web/v130.js`, `field/www/v130.js`.

**v1.2.1:** pilihan baru Klasifikasi, Type dan Object hanya dibuat Section Head; kawasan baru bisa dibuat dari Tim, Wilayah kerja dan dari formulir blok. Berkas: `supabase/33_v121.sql`.

**Baru di v1.2.0:** job dibentuk dari **Klasifikasi** (6), **Type** (Survey Measurement, Stakeout Measurement) dan **Object** (8), masing-masing bisa ditambah lewat **Muat baru**; aturan olah dan QA/QC dipilih otomatis dari Object dan Type; kode job `WILAYAH-BLOK-KLASIFIKASI-TYPE-OBJECT-TTBBHH-urut`, mis. `LKC-CRESTWD-PROJ-SO-BWP-261225-01`; Job Studio adalah lanjutan otomatis job lapangan; berkas hasil olah bernama `1.0_`, `1.1_`, `1.2_` + kode job + versi; Repository disusun Wilayah / Kawasan / Blok / Klasifikasi / Tahun / Kode job; Command Center menjadi peta 3D layar penuh (MapLibre GL, OpenFreeMap, citra Esri) dengan lambang job berdenyut menurut status. Berkas: `supabase/32_v120.sql`, `web/v120.js`, `field/www/bersama.js`.

**Baru di v1.1.0:** status instrumen Tersedia, Digunakan, Rusak, Dalam perbaikan, Proses kalibrasi; alat yang dipilih PIC untuk satu job **terkunci** dan tidak bisa dipilih PIC lain sampai dikembalikan, diganti, atau job ditutup (diperiksa database, termasuk kiriman tanpa sinyal); keadaan alat dicatat saat Ganti alat dan Job Selesai; halaman **Database, Edit data** untuk Section Head: 20 bagian data induk diubah tanpa membuka Supabase, dengan riwayat perubahan. Jalankan `supabase/31_v110.sql` setelah 30. Berkas: `field/www/v110.js`, `web/v110.js`.

**Baru di v1.0.0:** check-in dan check-out dihapus, diganti satu tindakan **Kirim lokasi**; peta Command Center menampilkan semua job berjalan pada titik blok dari database; **instruksi untuk Asisten Surveyor** dari PIC atau Section Head, dengan KPI-nya; job PIC otomatis selesai saat Data Processing **menyetujui data**; laporan Data Processing per kategori (RAW, berita acara, dokumentasi, gambar menurut jenis) dan halaman **Rekap data**; setelah Section Head menyetujui, Data Processing **mempublikasikan** ke Repository; Section Head bisa mengolah data sendiri; Work Order dari Head of Masterplanning dan divisi lain. Jalankan `supabase/30_v100.sql` setelah 29. Berkas: `field/www/v100.js`, `web/v100.js`.

**Baru di v0.9.1:** halaman Peta › Lokasi blok untuk mengisi titik dan batas tiap blok (klik peta, tempel koordinat, KML, CSV, DXF, SHP, atau titik check-in); job aktif tampil di blok atau kawasannya walau PIC belum check-in, dan check-in yang jauh dari blok ditandai; peringatan otomatis untuk job lewat perkiraan, alat belum kembali dan data belum diolah, dengan notifikasi ke penanggung jawab lalu ke Section Head. Jalankan `supabase/28_v091.sql` setelah 27. Titik perkiraan awal: © kontributor OpenStreetMap.

**Baru di v0.9.0:** Job Mulai, status dan Job Selesai untuk job lapangan, job studio dan pengolahan data; alat dipilih PIC sekali saat Job Mulai, tercatat keluar sendiri dan diberitahukan ke Data Processing serta Section Head; laporan harian tersusun dari aktivitas untuk PIC, asisten dan Data Processing; pilihan tipe berkas saat kirim data; BA Generator di menu Tools (`field/www/ba.js`); unduh, olah manual dan kirim hasil dengan hasil pemeriksaan QA/QC; job tertutup dan masuk Repository per wilayah kerja setelah disetujui; job aktif, tim di lokasi, progres dan perkiraan selesai di peta Command Center (`supabase/27_v090.sql`, `field/www/v090.js`, `web/v090.js`).

**Baru di v0.8.3:** kode berkas `0.2` berita acara dan `0.3` dokumentasi lapangan (foto kiriman dan foto laporan memakai satu urutan); chat Section Head dengan semua anggota tim; Section Head menjadi administrator; Command Center bergaya ruang kendali dengan layar penuh; pilihan bahasa Indonesia dan Inggris (`supabase/25_v083.sql`, `field/www/bahasa.js`, `field/www/kamus_en.js`, `web/v083.js`).

**Baru di v0.8.2:** kiriman PIC otomatis bernama `0.0_KODEJOB` (RAW), `0.1_KODEJOB` (gambar), `0.3_KODEJOB` (berita acara, diganti `0.2` di v0.8.3), berkas berikutnya `-02`, `-03`, dan nama itu ikut saat diunduh; chat satu ruang tetap per PIC Surveyor bersama Data Processing wilayahnya dan Section Head; hak lihat dihitung sekali per permintaan sehingga tetap cepat pada ribuan job; halaman Kesehatan sistem (Database, khusus Section Head); server pengolah memeriksa antrean tiap 10 menit (`supabase/24_v082.sql`).

**Baru di v0.8.1:** logo LippoLand di atas judul; menu Akun berisi panduan per peran dan undangan dengan APK terbaru; chat tim dan chat per job, diganti di v0.8.2 (`supabase/23_v081.sql`). Berkas: `field/www/bersama.js`, `field/www/v081.js`, `web/v081.js`.

**Baru di v0.8.0:** tema per peran di Android; kirim data empat bagian (RAW, gambar, berita acara, foto) bertahap dengan draf di HP; syarat bagian per klasifikasi (`ref_job_bagian`); pemeriksaan tiap bagian oleh Data Processing; notifikasi data diterima, hasil QA/QC dan hasil disetujui untuk PIC; satu rumus progres. Jalankan `supabase/22_v080.sql`. Berkas: `field/www/v080.js`, `web/v080.js`.

**Baru di v0.7.0 (Android):** Section Head bisa menerbitkan job lagi (`21_v062.sql` + perbaikan aplikasi); layar dibuka satu per satu sehingga tidak saling menimpa saat sinyal lambat; tombol kembali di semua layar dan tombol kembali HP; beranda berisi peta posisi tim dan alur kerja yang bisa diketuk; job aktif terpisah Lapangan, Studio dan Work Order; ukuran huruf dan tombol untuk HP. Berkas: `field/www/v070.js`, `field/www/vendor/leaflet.*`.

**Baru di v0.7.0 (Portal):** menu Portal 8 (sisanya menjadi tab), Command Center 4; grafik di atas dan tabel rinci dilipat, kecuali halaman Database; tampilan HP dengan bilah bawah, laci menu dan tabel berbentuk kartu. Berkas: `web/v070.js`.

**Baru di v0.6.1:** toleransi stake out, bouwplank, as-built dan verifikasi 1 cm horizontal / 2 cm vertikal; kode tambahan `fo` (fiber optik), `plank` (baliho), `pp` (parkir paralel); hak akses diperketat di database: PIC & asisten hanya data job sendiri, Data Processing hanya mengubah data wilayahnya, akun nonaktif tertutup penuh. Uji matriks akses: `worker/tests/test_v061.py`. Skrip: `20_v061.sql`.

**Baru di v0.6.0:** sepuluh menu data menjadi tiga (**Ruang Olah, Data Proyek, Peta & Layer**); semua hasil terikat ke job; gerbang QA/QC dijaga database; langkah kerja dan laporan otomatis per klasifikasi; batas proyek dari KML, KMZ, DXF, SHP; ID instrumen `INS-LKC-…`; menu Android menurut peran dan SOW. Skrip: `19_v060.sql`.

**Baru di v0.5.2:** data di aplikasi Android (PIC Surveyor, asisten, Data Processing) dibatasi RLS menurut wilayah kerja; kode tim **KWC menjadi LKC**; kode job `WILAYAH-PROYEK-KLASIFIKASI-OBJEK-TTBBHH-urut`, mis. `LKC-CRESTWD-STK-KAVK611-261223-01` (kode lama tersimpan dan bisa dicari). Skrip: `18_v052.sql`.

**Baru di v0.5.1:** Portal dan Command Center hanya untuk Section Head dan Data Processing; Data Processing hanya melihat proyek, job, data dan peringatan di wilayah kerjanya (dijaga RLS); PIC Surveyor dan asisten hanya memakai Android; dasbor realtime Beranda dan Ruang Kendali. Skrip: `17_v051.sql`.

**Baru di v0.5.0:** kode titik mengikuti **MPD-SVY-STD-01** (121 kode + awalan `ab-`, kontrol garis, atribut) di QA/QC, surface, dan kamus Portal/Android; kode proyek dibuat dari blok wilayah kerja (`LKC-CRESTWD`, lintas blok `LKC-LINTAS`); Work Order oleh Head of Masterplanning; job diterbitkan Section Head dengan target sesuai klasifikasi; notifikasi ke Surveyor, asisten dan Data Processing. Skrip: `16_v050.sql`.

**Baru di v0.4.9:** identitas baru *Lippoland Integrated Analytics & Geospatial*; **Wilayah Kerja** (75 blok, pembagian PIC/Data Processing/asisten & SOW per personel, impor–ekspor Excel); akses Portal & Command Center dan tampilan Android berbeda per peran; pemakaian instrumen; alur terintegrasi & status realtime. Skrip: `15_v049.sql`.

**Baru di v0.4.8:** satu alur Section Head – Surveyor – Data Processing: **Papan Job** (giliran siapa & langkah berikutnya), klasifikasi job, kode job & nama berkas otomatis, lokasi baku, olah otomatis CSV/TXT, syarat kelengkapan data, dan lima perbaikan hasil uji coba 22 Des 2026. Skrip: `13_v048.sql`, `14_v048_cepat.sql` (papan cepat).

**Baru di v0.4.7:** tampilan berbahasa Indonesia di Portal, Command Center & Android; terjemahan otomatis browser dimatikan agar nama orang, kode dan data tidak berubah.

**Baru di v0.4.6:** penanggung jawab semua instrumen survey = Data Processing di tim alat itu berada (otomatis saat alat ditambah / dipindah; lisensi Civil 3D tetap per pemakai). Skrip: `12_v046.sql`. Cadangan database mingguan terenkripsi ada di repo privat `lgip-backup`.

**Baru di v0.4.5 (penyesuaian register SGP 22 Des 2026):** 14 scope of work + RACI, status job 00–99 dengan progres kumulatif, Hold beralasan, atribut personel (spesialisasi, wilayah, entitas, atasan; NIK hanya untuk Section Head / Head), standar & sumber sertifikat kalibrasi, halaman **Referensi Kerja**. Skrip: `10_v045.sql` (struktur) lalu `11_data_register.sql` (data personel & instrumen — internal, tidak ada di repo publik). `06_seed_register.sql` tidak boleh dijalankan lagi setelahnya.

**Baru di v0.4.4:** akun baru & reset password langsung dari Portal › Pengguna & Peran (fungsi server `supabase/functions/lgip-akun`, dipasang di Supabase › Edge Functions); password awal wajib diganti; APK ditandatangani dengan kunci tetap yang dibuat otomatis dan disimpan di `lgip_private.settings` — **cadangkan database**, karena tanpa kunci itu pembaruan APK tidak bisa dipasang menimpa versi lama.

**Baru di v0.4.3 (penguatan setelah pemasangan):** tabel koordinat PostGIS terkunci, akses tanpa login dicabut penuh, akun admin terlindungi, pembacaan titik survey jauh lebih cepat, audit tidak lagi membengkak, pekerjaan worker yang terputus diantrekan ulang, akun ↔ personel ↔ pemegang alat selaras, tombol Ganti password di Portal & Android, log worker publik tidak memuat nama berkas. Skrip: `09_v043.sql`.

> `supabase/06_seed_register.sql` memuat nama personel dan nomor seri alat, sehingga **tidak disimpan di repo publik**. Berkasnya ada di folder LINTANG internal.

**Baru di v0.4.2:**
- **Job Lapangan vs Job Studio.** Job lapangan (topografi, batas, stake out, as-built, BM, drone, volume) untuk PIC Surveyor & Asisten; job studio (olah data, gambar/drafting, laporan/BA, update database, peta & layout, analisis) untuk Data Processing. Menu berbeda: PIC melihat **Job Lapangan**, Data Processing melihat **Job Studio** (Portal & Android); Section Head melihat keduanya. Database menolak job lapangan untuk Data Processing dan sebaliknya; rotasi mengikuti kategori.
- Data Processing berperan seperti PIC untuk job studio: menerima WO, mengusulkan job studio bila belum diberi, melapor progres lewat laporan harian, dan mengajukan job selesai (syaratnya: job disebut di laporan harian, tanpa serah terima data).
- **KPI hanya untuk penilai** (Section Head, Head, Executive, admin). PIC, Asisten dan Data Processing tidak melihat KPI apa pun — ditutup di database.
- **Cuti & Ketidakhadiran** (Portal › Tata kelola): Section Head mencatat cuti, sakit, izin, pelatihan, dinas luar. Hari tersebut tidak dihitung di KPI, tidak memicu alert "belum lapor", dan ditandai saat memilih PIC job serta di Tim & Instrumen.
- KPI Data Processing kini juga memuat job studio tepat waktu dan waktu terima WO studio.

**Baru di v0.4.1:**
- **Tim & Instrumen** (Portal › Tata kelola): Section Head mengubah peran, regional dan status akun anggota tim, serta memindahkan instrumen antar tim/pemegang dengan keterangan berita acara. Semua perubahan tercatat; data personel di Register mengikuti akun.
- **"Mulai baru" di setiap pilihan Android**: job (check-in, kirim data) → mulai job baru; proyek → lokasi/proyek belum terdaftar; alat → alat tidak ada di daftar; anggota → belum punya akun; kendala → kendala lain; kegiatan DP → di luar job; Section Head → proyek baru saat menerbitkan job.
- **KPI tidak dapat diakses Data Processing** (menu, beranda, Command Center, dan ditutup di database). PIC/asisten hanya melihat KPI miliknya.
- **Tahap A review ekosistem**: PIC mengajukan job selesai → Section Head; Work Order "siap ditutup" otomatis; satu jalur masuk data lapangan (PIC/asisten hanya lewat Serah Terima; Data Processing/Section Head unggah langsung wajib alasan); tanggal kerja per regional (KWC & CKR = WIB, GMTD = WITA) di seluruh database; rekomendasi alat di Command Center membaca Register; worker cadangan tiap jam; istilah "Section Head" seragam.

**Baru di v0.4.0:** alur kerja berbasis peran — Section Head, Data Processing, PIC Surveyor & Asisten — di Portal, Command Center dan aplikasi Android (modul tampil sesuai peran akun saat login). Lihat bagian *Alur kerja per peran* di bawah.

**Isi v0.3.0:** Tahap 1–4 + **Register Instrumen** (personel, alat ukur, riwayat kalibrasi, lisensi software — diimpor dari dokumen register), **jalur QField–GeoPackage** dua arah, dan **tema Geodetic Datum** di ketiga aplikasi (Portal *Contour Paper*, Command Center *Datum Night*, Field App *Field Sunlight*).

### Semua sistem saling terhubung (v0.3.0)

| Dari → Ke | Yang mengalir | Otomatis? |
|---|---|---|
| Register → Field App | Hanya alat laik pakai milik tim yang bisa dipilih saat check-in & laporan | ya |
| Field App → Command Center | Check-in GPS + alat dibawa, laporan, foto; alat tidak laik → alert **A12** | ya, realtime |
| Portal / Field App → QField | Paket ZIP: proyek QGIS + GeoPackage (batas, area tugas, BM/CP tervalidasi, kamus kode, alat laik) | job worker |
| QField → Field App / Portal → Database | ZIP hasil → titik RAW (tanpa duplikat), garis/area, foto, instrumen, tanggal ukur | ya (unggahan bertanda QField langsung jadi job impor) |
| Database → QA/QC | Kalibrasi instrumen **pada tanggal ukur** (Q12), instrumen belum dipilih (Q13) | ya, setelah impor |
| Register → Command Center | Kelaikan instrumen per tim, jatuh tempo, kedaluwarsa, dipakai hari ini | ya |
| Kalibrasi baru → alert | Masa berlaku diperbarui → alert A08 selesai sendiri | ya |

---

## 1. Arsitektur

```
 HP Surveyor (APK / PWA)                Laptop kantor (browser)
 ┌──────────────────────┐               ┌──────────────────────────────────────┐
 │ Field Application    │               │ Portal  ⇄  Command Center            │
 │ check-in GPS, laporan│               │ proyek · data · QA/QC · approval     │
 │ foto, antrean offline│               │ terrain 2D/3D · analisis · Civil 3D  │
 └─────────┬────────────┘               └──────────────────┬───────────────────┘
           │ HTTPS                                          │ HTTPS
 ┌─────────▼────────────────────────────────────────────────▼──────────────────┐
 │ SUPABASE: Auth · Storage · Realtime · PostgreSQL + PostGIS                   │
 │  RLS per peran & regional · audit trail · tahap data raw→processed→          │
 │  validated→approved · QA/QC · alert & eskalasi (pg_cron) · analisis PostGIS  │
 │  antrean pekerjaan (processing_jobs) ──pg_net──► memicu worker               │
 └───────────────────────────────▲─────────────────────────────────┬────────────┘
                                 │ hasil + berkas produk            │ repository_dispatch
 ┌───────────────────────────────┴─────────────────────────────────▼────────────┐
 │ LINTANG WORKER (Python) — GitHub Actions gratis; kelak server kantor            │
 │  ingest XLSX/DXF/LandXML/LAS · transformasi CRS & geoid · TIN + breakline    │
 │  DTM · kontur · lereng · aspek · hillshade · bentuk lahan · kesesuaian       │
 │  anomali · volume galian/timbunan · paket & impor Civil 3D · impor layer      │
 └──────────────────────────────────────────────────────────────────────────────┘
```

**Pembagian kerja yang disengaja:**
- **Perhitungan engineering resmi** tetap di **Autodesk Civil 3D**. LINTANG mengirim data siap pakai (LandXML, PNEZD, DXF), lalu menerima hasil desain untuk divisualisasikan, divalidasi, dan dimonitor.
- **Analisis spasial ringan** (luas, perbandingan batas, overlay, buffer, irisan, masterplan) dijalankan langsung oleh PostGIS, sehingga hasilnya keluar seketika.
- **Pengolahan berat** (TIN, raster, LAS, volume) dikerjakan worker Python, sehingga browser dan HP tetap ringan.

### Isi paket

```
config.js                          ← SATU-SATUNYA file yang Anda ubah (URL & anon key, sumber citra)
PIHAK_KETIGA.md                    ← pustaka pihak ketiga, lisensi dan kewajibannya
index.html                         ← halaman depan
supabase/01_schema.sql             ← tabel inti, tahap data, proteksi RAW, audit
supabase/02_security.sql           ← RLS, wewenang approval, storage
supabase/03_engine.sql             ← pengolahan dasar, QA/QC, alert, eskalasi, Command Center
supabase/04_stage34.sql            ← Tahap 3–4: antrean, surface, kontur, anomali, layer, analisis, alert A10–A11
supabase/05_v030.sql               ← v0.3.0: personel, register alat & kalibrasi, lisensi, integrasi, QField, pengerasan keamanan
supabase/07_v040.sql               ← v0.4.0: Work Order, job usulan, rotasi, serah terima data, laporan olah & harian DP, perubahan data ber-approval, KPI, alert A13–A19
supabase/08_v041.sql               ← v0.4.1: job selesai, riwayat tim, pemindahan alat, alat belum terdaftar
supabase/06_seed_register.sql      ← isi Register Instrumen (29 aset, 9 personel, 18 kalibrasi) dari dokumen Section Head
docs/ANALISA_REGISTER_INSTRUMEN.md ← analisa register vs database, temuan data, rekomendasi
worker/lgip_worker/                ← mesin pengolahan Python (core, terrain, civil3d, jobs, qfield)
worker/lgip_worker/templates/      ← templat proyek QField per zona UTM (47N/48N/47S/48S/49S/50S)
worker/tools/build_qfield_template.py ← pembangun templat (PyQGIS; hanya bila templat diubah)
worker/tests/test_validation.py    ← uji validasi terhadap permukaan analitik (37 uji)
worker/tests/test_v030.py          ← uji integrasi register + QField pulang-pergi (26 uji)
worker/tests/hasil_*.json          ← hasil uji terakhir
web/index.html, stage34.js, v030.js, v040.js ← Portal + Command Center
worker/tests/test_v042.py          ← uji v0.4.2 (24 uji)
worker/tests/test_v041.py          ← uji v0.4.1 (24 uji)
worker/tests/test_v040.py          ← uji alur kerja per peran dengan RLS aktif (66 uji)
field/                             ← Field Application (PWA + pembungkus Android)
.github/workflows/                 ← build-apk.yml · deploy-pages.yml · worker.yml
```

---

## 2. Pemasangan (semua lewat browser)

> **Memperbarui dari v0.1/v0.2?** Jalankan ulang skrip **01 → 02 → 03 → 04 → 05 → 06 → 07 → 08 → 09** (semua aman diulang; kode regional LK/LC otomatis menjadi KWC/CKR), lalu unggah ulang seluruh berkas ke GitHub. APK dibangun ulang otomatis.

### Langkah 1 — Proyek Supabase
Buka https://supabase.com/dashboard dan buat proyek baru `LINTANG` (region Singapore). Simpan **password database**, karena dipakai worker di Langkah 10.

### Langkah 2 — Aktifkan extension
Database → Extensions → **Enable**:
- **pg_cron**: pemindaian alert tiap 15 menit.
- **pg_net**: memicu worker seketika saat pekerjaan dibuat.

### Langkah 3 — Jalankan skrip SQL berurutan, dari `01_schema.sql` sampai `48_v241.sql`
SQL Editor → New query → tempel → **Run**, berurutan: `01_schema.sql`, `02_security.sql`, `03_engine.sql`, `04_stage34.sql`, `05_v030.sql`, `06_seed_register.sql`, `07_v040.sql`, `08_v041.sql`, `09_v043.sql`, `10_v045.sql`, `11_data_register.sql`, `12_v046.sql`, `13_v048.sql`, `14_v048_cepat.sql`, `15_v049.sql`, `16_v050.sql`, `17_v051.sql`, `18_v052.sql`, `19_v060.sql`, `20_v061.sql`, `21_v062.sql`, lalu seterusnya menurut nomor sampai `48_v241.sql`. Skrip 06 dan 11 berisi data internal: adanya di paket internal (`LGIP-v2.4.1-internal.zip`), bukan di repo publik.
Pesan berawalan `NOTICE` itu normal.

> Cara ini untuk proyek di supabase.com. Untuk Supabase di server sendiri, jangan menjalankan skrip satu per satu; ikuti `migrasi/PANDUAN.md`.

### Langkah 4 — Pengaturan login
- Authentication → Sign In / Providers → matikan **Allow new users to sign up**.
- Authentication → URL Configuration → **Site URL** = alamat GitHub Pages (Langkah 7).
- Daftarkan anggota tim: Authentication → Users → **Add user → Create new user** (email kantor, password awal, centang *Auto Confirm User*).

### Langkah 5 — Kunci API
Project Settings → API: **Project URL**, **anon public key**, dan **service_role key**. Service role key hanya untuk GitHub Secrets di Langkah 10, jangan ditaruh di tempat lain.

### Langkah 6 — Unggah kode ke GitHub
1. Buat akun GitHub, lalu buat repository **`lgip`** (*Public*; penjelasan di bagian 6).
2. **Add file → Upload files**, lalu seret seluruh isi paket publik (`LGIP-v2.4.1.zip`), termasuk folder `.github` dan `worker`. Situs GitHub menerima paling banyak 100 berkas sekali unggah, jadi unggah per folder.
   **Jangan mengunggah isi paket internal** (`06_seed_register.sql`, `11_data_register.sql`, `mulai_baru*.sql`, `uji_langsung.sql`): berkas itu memuat nama, NIK dan email personel. `.gitignore` tidak menyaring unggahan lewat situs.
   Bila folder `.github` tidak terunggah: **Add file → Create new file**, beri nama `.github/workflows/worker.yml` (dan dua workflow lainnya), lalu tempel isinya.
3. Edit `config.js` → isi `SUPABASE_URL` dan `SUPABASE_ANON_KEY` → Commit.

### Langkah 7 — Terbitkan web
Settings → Pages → Source: **GitHub Actions**. Lalu Actions → *Deploy Web LINTANG* → **Run workflow**.
Alamat Portal: `https://namaakun.github.io/lgip/web/`

### Langkah 8 — APK Android
Actions → *Build APK LINTANG Field* → **Run workflow**. APK muncul di halaman **Releases**.

### Langkah 9 — Masuk pertama
Buka Portal → **Jadikan saya admin pertama** → Pengguna & Peran (atur peran dan regional setiap orang).

### Langkah 10 — Worker pengolahan (Tahap 3–4)

**a. Secrets GitHub.** Repo → Settings → Secrets and variables → Actions → **New repository secret**:

| Nama | Isi |
|---|---|
| `LGIP_DB_URL` | Supabase → tombol **Connect** → *Session pooler* → salin URI, ganti `[YOUR-PASSWORD]` |
| `SUPABASE_URL` | `https://xxxx.supabase.co` |
| `SUPABASE_SERVICE_KEY` | service_role key |

Uji coba: Actions → *LINTANG Worker* → **Run workflow**. Log akan berisi "Pekerjaan antre: 0".

**b. Pemicu seketika (disarankan).** Tanpa langkah ini, worker berjalan terjadwal; GitHub sering menundanya sampai satu jam.
1. GitHub → foto profil → Settings → Developer settings → **Fine-grained tokens** → Generate new token.
   *Repository access* hanya repo `lgip`; *Permissions → Repository → Actions: Read and write*, yang lain dibiarkan. Kunci ini hanya bisa menyalakan alur, tidak bisa mengubah isi repo.
2. Supabase → **Integrations → Vault → Add new secret**: nama `lgip_github_token`, isi dengan token. Jangan menaruhnya di SQL Editor karena riwayat kueri disimpan.
3. Bila nama repo berbeda: `insert into lgip_private.settings values ('github_repo','namaakun/lgip') on conflict (key) do update set value = excluded.value;`
4. Uji: buat satu pekerjaan di Portal. Di GitHub → Actions → *LINTANG Worker* harus muncul jalan baru bertanda *Manually run* dalam satu menit.

**c. Grid geoid (opsional, untuk koreksi tinggi).** Portal → 04 Antrean Pemrosesan → **Unggah grid geoid** (GeoTIFF undulasi N, mis. INAGeoid2020 dari BIG).

---

## 3. Alur kerja

```
Lapangan          Repositori (RAW)        Pengolahan (worker)             Validasi                 Engineering
────────          ────────────────        ───────────────────             ────────                 ───────────
Field App    →    Unggah CSV/XLSX/   →    Baca titik · Transformasi  →    QA/QC → Section Head  →   Paket Civil 3D
laporan+GPS       DXF/LandXML/LAS         CRS/geoid · versi processed     validasi titik            ⇣ desain di Civil 3D
                  Layer masterplan        Bangun surface (TIN)            Section Head validasi      Impor FG → validasi
                  (SHP/GeoJSON/KML)       → DTM, kontur, lereng, 3D       surface → Head approve    Δz & volume otomatis
                                          Volume galian/timbunan          engineering               Command Center
```

### Tata kelola data (ditegakkan di database)
- Data `RAW` tidak bisa diubah atau dihapus. Setiap olahan menjadi berkas baru dengan **lineage** ke sumbernya.
- Validasi titik (processed → validated) **wajib lolos QA/QC**.
- **Produk turunan** (surface/LandXML, DTM, kontur, hasil Civil 3D) **hanya bisa divalidasi bila semua data sumbernya sudah VALIDATED**.
- Tahap surface mengikuti tahap berkas LandXML-nya. Approval tetap memakai alur yang sama: Section Head → Head.

### Jenis pekerjaan pengolahan (Portal → 04 Antrean Pemrosesan, atau tombol di Repositori/Terrain)

| Pekerjaan | Masukan | Keluaran |
|---|---|---|
| **Baca titik (ingest)** | XLSX/XLS, CSV/TXT, DXF (POINT + garis), LandXML (CgPoints/surface), LAS/LAZ | Titik RAW di database (LAS: kelas ground, ditipiskan titik terendah per sel); garis DXF → layer breakline |
| **Impor layer vektor** | SHP (.zip), GeoJSON, KML, GPKG, DXF | Layer referensi + atribut (otomatis ke WGS84) |
| **Transformasi CRS / geoid** | Berkas titik | Versi processed: EPSG sumber → EPSG proyek; H = h − N (bilinear dari grid) |
| **Bangun surface** | Titik + breakline + batas | LandXML TIN, DTM/slope/aspect/hillshade GeoTIFF, DXF (titik, kontur, TIN 3DFACE, breakline), kontur GeoJSON, overlay peta, model 3D, statistik, anomali |
| **Volume / perubahan** | Surface dasar + surface pembanding atau elevasi rencana | Galian/timbunan/netto, luas, histogram, raster & peta selisih, laporan JSON |
| **Paket ke Civil 3D** | Surface | ZIP: PNEZD.csv, LandXML (CgPoints + TIN), DXF kontur & batas, BACA_SAYA; deliverable "dikirim ke Civil 3D" |
| **Impor hasil Civil 3D** | LandXML 1.2 / DXF 3DFACE | Surface FG (segitiga asli, tanpa triangulasi ulang) + cek CRS, batas, Δz terhadap EG + volume otomatis; deliverable "kembali dari Civil 3D" |

### Terrain Intelligence (06)
- **Surface**: Delaunay terbatas (*constrained*, pustaka CDT) dengan breakline, interpolasi linear, tanpa smoothing, sama dengan prinsip TIN surface Civil 3D. Titik ber-XY ganda (≤ 1 mm) dibuang. Kode yang bukan permukaan tanah (default `PHN, TL, BGN`) dapat dikecualikan.
- **Kontur** ditarik dari segitiga TIN (bukan raster), lalu potongannya disambung per elevasi.
- **Luas 2D/3D, kelas lereng, dan aspek** dihitung eksak per segitiga.
  Kelas lereng: datar 0–2 %, landai 2–8 %, agak curam 8–15 %, curam 15–25 %, sangat curam 25–40 %, terjal > 40 %.
- **Bentuk lahan** dari *Topographic Position Index* (radius 25 m): lembah, lereng bawah, datar, lereng tengah, lereng atas, punggungan.
- **Kesesuaian lahan** (aturan transparan, parameter per pekerjaan):

  | Kelas | Syarat |
  |---|---|
  | S1 | lereng ≤ 8 % |
  | S2 | lereng ≤ 15 % |
  | S3 | lereng ≤ 25 % atau berada di lembah |
  | N | lebih curam, atau di bawah elevasi rawan genangan |

- **Anomali**:
  - *Spike*: selisih simpul terhadap median tetangga TIN > maks(4·MAD; 1,0 m). Nomor titiknya ikut dicatat.
  - *Segitiga curam*: lereng > 100 % di bagian dalam TIN.
- **Peta**: overlay elevasi + hillshade, hillshade, kelas lereng, bentuk lahan, dan kesesuaian; kontur dan anomali bisa dinyalakan/dimatikan; peta selisih volume.
- **3D**: model interaktif (putar, zoom, geser, eksagerasi vertikal).

### Geospatial Analysis (07) — PostGIS, luas di zona UTM proyek
- Luas & keliling geometri yang digambar di peta.
- **Perbandingan batas** ukur vs referensi (sertifikat/LAC/masterplan): selisih luas, irisan, area "hanya ukur" dan "hanya referensi", IoU, deviasi maksimum (Hausdorff).
- **Overlay tata guna/masterplan** di dalam batas proyek: luas dan persen per kelas.
- **Buffer** (sempadan sungai, SUTET, jalan): luas terdampak dan luas bersih.
- **Irisan** dua layer, dan **cakupan** titik survey per sel grid.

Setiap hasil analisis tersimpan bersama parameter dan nama pelaksananya.

### Masterplan Monitoring (09)
Untuk setiap fitur masterplan: luas, porsi di dalam batas proyek, jumlah titik (data processed/validated), kepadatan per ha, dan status (dari kolom atribut). Temuannya berupa *sesuai*, *belum disurvey*, *kepadatan titik kurang*, atau *melewati batas proyek*.

### Command Center
Bagian Engineering Progress kini otomatis membaca:
- surface tervalidasi (DTM siap),
- pekerjaan yang sedang berjalan atau gagal,
- perhitungan volume terakhir.

Alert baru:

| Kode | Kondisi | Eskalasi |
|---|---|---|
| A10 | Pekerjaan pengolahan gagal (7 hari, belum diulang) | 24 jam → Section Head → Head |
| A11 | Surface processed dengan ≥ 10 anomali | 48 jam → Section Head |
| A12 | Instrumen tidak laik (kalibrasi/kondisi) dipakai di lapangan (v0.3.0) | 8 jam → Section Head → Head |

### Alur kerja per peran (v0.4.0)

```
Divisi Masterplanning / divisi lain
        │ permintaan
        ▼
SECTION HEAD ── Work Order ──► Job (PIC + asisten) ──► rotasi tim bila perlu
        ▲                         │ PIC menerima job (waktu terima = KPI)
        │ approval                ▼
        │      PIC SURVEYOR / ASISTEN: check-in GPS, laporan harian, QField
        │      (belum ada daily job? → Job baru usulan → approval Section Head)
        │                         │ serah terima data + dokumentasi
        │                         ▼
        │      DATA PROCESSING: terima / kembalikan → olah → QA/QC
        ├──── laporan olah data, laporan harian DP
        └──── pengajuan perubahan data (instrumen, kalibrasi, lisensi, personel, kamus kode)
```

| Peran | Portal | Aplikasi Android (tab) |
|---|---|---|
| **Section Head** (`team_leader`) | Beranda peran (antrean keputusan), Work Order, Job (terbitkan, rotasi, setujui usulan), Review & Approval (satu antrean), Perubahan Data, KPI + target | Beranda · WO & Job · Approval · Tim |
| **Data Processing** | Serah Terima Data (terima/kembalikan), Laporan Olah Data, Laporan Harian DP, ajukan perubahan register/kamus (formulir meminta alasan) | Beranda · Data Masuk · Lapor Harian · Sinkron · Riwayat |
| **PIC Surveyor / Asisten** | Job (terima, usulkan), kirim data, KPI milik sendiri | Beranda · Job · Kirim Data · Sinkron · Riwayat (+KPI) |
| **Head / Executive** | Command Center, KPI | Ringkasan · Tim |

Catatan penting:
- **Peran ditentukan profil akun** (Portal › Pengguna & Peran), bukan dipilih di HP. Bila Section Head mengubah peran, aplikasi menyesuaikan tab pada sinkron berikutnya. Bila HP dipakai akun lain, data akun sebelumnya tidak ditampilkan dan antrean kirimnya tidak dikirim atas nama akun baru.
- **Job usulan** bisa langsung dikerjakan & dilaporkan (offline juga); Section Head menyetujui atau menolak (ditolak → batal).
- **Serah terima** otomatis ditujukan ke Data Processing regional proyek. Berkas ZIP/GPKG berjenis QField langsung diimpor worker.
- **Perubahan data oleh Data Processing** (instrumen, kalibrasi, lisensi, personel, kamus kode) disimpan sebagai pengajuan sebelum→sesudah dan baru berlaku setelah disetujui Section Head; pengaju tidak dapat menyetujui sendiri. Penulisan langsung ke tabel-tabel ini kini hanya untuk Section Head/admin.
- **Proyek `<TIM>-LINTAS`** dibuat otomatis per regional sebagai wadah job tanpa proyek/WO khusus.
- **KPI** (menu KPI Kegiatan & Personel, ekspor CSV untuk laporan ke HRBP): dihitung dari data, bukan diisi. Lapangan: laporan harian di hari lapangan, disetujui tanpa revisi, serah terima ≤ H+1, job tepat waktu, waktu terima WO. Data Processing: laporan harian per hari kerja (sejak akun dibuat), respon terima data, waktu olah s.d. laporan, laporan olah tanpa revisi, lulus QA/QC. Section Head: waktu respon approval. Target dapat diubah Section Head.
- **Alert baru**: A13 job usulan > 24 jam, A14 data belum diterima DP > 4 jam, A15 diterima > 2 hari belum dilaporkan, A16 DP tanpa laporan harian kemarin, A17 perubahan data > 24 jam, A18 WO > 1 hari tanpa job, A19 job belum diterima PIC > 8 jam. Semua tertutup otomatis saat kondisi selesai.

### Register Instrumen (Portal › Tata kelola › Register Instrumen)
- **Alat ukur**: ID, tim, jenis, merk/tipe, nomor seri (dan status verifikasinya), pemegang, kondisi, status pakai, kepemilikan, kalibrasi, *boleh dipakai*, dipakai hari ini, dan **temuan data**. Aksi yang tersedia: **Kalibrasi** (tanggal, lembaga, nomor sertifikat, unggah sertifikat), **Riwayat**, dan **Ubah**.
- **Status kalibrasi dihitung otomatis**:

  | Status | Syarat |
  |---|---|
  | Berlaku | masa berlaku > 30 hari lagi |
  | Jatuh tempo 30 hari | masa berlaku ≤ 30 hari lagi |
  | Kedaluwarsa | masa berlaku sudah lewat |
  | Tidak wajib | alat tidak wajib kalibrasi |
  | Belum ada data | wajib kalibrasi, tetapi riwayat kosong |

  *Boleh dipakai* = tersedia + kondisi baik + kalibrasi tidak kedaluwarsa.
- **Lisensi software** (Civil 3D) dan **Personel** (P01…) di tab terpisah. Personel terhubung otomatis ke akun bila emailnya sama.
- **Ekspor CSV** dengan kolom persis seperti dokumen register.
- Analisa lengkap register: `docs/ANALISA_REGISTER_INSTRUMEN.md`.

### QField–GeoPackage (Portal › Data › 10 QField, Field App › Tugas)
1. **Paket**: Data Processing membuat paket per proyek atau penugasan di Portal; surveyor bisa memintanya dari Field App. Isi ZIP:
   - `lgip_lapangan.qgs`: proyek QGIS dengan formulir lengkap.
     - Kode dipilih dari kamus; instrumen dipilih dari alat laik pakai.
     - Metode, akurasi H/V (otomatis dari GNSS), dan waktu terisi otomatis; nomor titik berurutan.
     - Lampiran foto.
     - Simbologi tema Geodetic Datum, dengan basemap online Esri/OSM.
   - `lgip_lapangan.gpkg`: layer `titik_survey`, `garis_survey`, `area_survey` (kosong, siap diisi) dan referensi hanya-baca `titik_kontrol` (BM/CP tervalidasi), `batas_proyek`, `area_penugasan`.
2. **Lapangan**: QField › Buka proyek › **Impor proyek dari ZIP**. Bisa sepenuhnya offline.
   Untuk tinggi ortometrik langsung dari GNSS, atur koreksi geoid di pengaturan posisi QField.
3. **Kirim**: QField › proyek › **Kirim folder terkompresi**. Unggah ZIP itu di Field App (Tugas › *Kirim hasil QField*; tersimpan di HP bila belum ada sinyal) atau di Portal.
4. **Impor otomatis**: unggahan bertanda QField langsung menjadi job `qfield_import`:
   - Titik masuk sebagai RAW, dengan dedup berdasarkan uuid fitur QField.
   - Garis dan area masuk sebagai layer spasial.
   - Foto masuk ke storage.
   - Instrumen dan tanggal ukur terisi di berkas.
   - QA/QC berjalan, termasuk Q12 kalibrasi.

   Paket yang diunggah ke proyek yang salah ditolak.

**Mengapa GeoPackage, bukan koneksi langsung PostGIS / QFieldCloud?** Koneksi langsung butuh internet terus-menerus dan menyimpan password database di HP, sehingga melewati aturan hak akses. Sinkron offline PostGIS di QFieldCloud memerlukan paket berbayar. Jalur GeoPackage gratis, berjalan offline, dan semua data tetap masuk lewat aturan LINTANG.

### Tema Geodetic Datum
- **Portal**: *Contour Paper* (terang), dengan tombol **Mode Night**. Pilihan tersimpan per browser.
- **Command Center**: *Datum Night*.
- **Field App**: *Field Sunlight* (kontras tinggi, tombol ≥ 54 px).

Ciri bersama:
- Aksen tunggal amber (benchmark) dan huruf IBM Plex Sans/Mono.
- Tahap data dibedakan juga dengan bentuk: RAW kotak kosong, PROCESSED kotak isi, VALIDATED segitiga, APPROVED lingkaran.
- Tingkat alert dibedakan juga dengan simbol: ▲ kritis, ● warning, ■ info.
- Label CRS selalu tampil.

---

## 4. Validasi mesin pengolahan

`worker/tests/test_validation.py` menguji worker terhadap **permukaan yang jawabannya diketahui secara eksak**, plus tata kelola. Hasil terakhir: **37/37 lulus** (`worker/tests/hasil_validasi.json`).

| Uji | Hasil |
|---|---|
| Bidang miring 5 %, 400×400 m: luas 2D | 160.000,0000 m² (eksak) |
| Kelas lereng / aspek | 99,8 % "Landai 2–8 %" / 99,8 % "Barat" (sisanya segitiga di sekitar spike uji) |
| Kontur 0,5 m | 39 level; di luar pengaruh spike tepat 1 garis lurus 400,000 m per level |
| Spike +3 m pada titik P841 | terdeteksi: P841, +3,00 m |
| Breakline | utuh menjadi rangkaian sisi TIN |
| Volume vs elevasi rencana 40 m (eksak per segitiga) | galian 400.000,0000 m³ · timbunan 400.000,0000 m³ |
| Volume grid 0,5 m | 400.000,00 / 400.000,00 m³ |
| FG impor LandXML Civil 3D → volume TIN-ke-TIN | 400.000,00 / 400.000,00 m³ |
| Ingest XLSX, CSV, DXF, LAS (ground, ditipiskan), lat/lon → UTM | semua lulus; transformasi < 1 mm |
| Koreksi geoid H = h − N | tepat |
| Overlay tata guna | 80.000 / 40.000 / 10.000 m² sesuai geometri |
| Perbandingan batas | irisan 80.000 m², IoU 50 % |
| Tata kelola | surface ditolak sebelum sumber VALIDATED; diterima setelahnya; DTM siap terbaca di Command Center |
| Pekerjaan gagal | pesan jelas + alert A10 |

**Uji v0.4.1** (`worker/tests/test_v041.py`, **24/24 lulus**): job selesai & WO siap ditutup, PIC tidak bisa unggah tanpa serah terima, WIB/WITA dan tidak ada lagi tanggal server, KPI tertutup untuk Data Processing, perubahan tim & pemindahan alat, lokasi & alat baru dari lapangan, Command Center = Register. Uji v0.4.2 (`worker/tests/test_v042.py`, **24/24 lulus**): KPI tertutup untuk PIC, asisten & DP; job lapangan/studio & aturan PIC; job studio dari terima sampai ajukan selesai; usulan job studio; rotasi sesuai kategori; cuti oleh Section Head, KPI & alert menyesuaikan. Total seluruh uji: **177 lulus**.

**Uji alur kerja per peran v0.4.0** (`worker/tests/test_v040.py`, **66/66 lulus**): setiap langkah dijalankan sebagai pengguna dengan perannya (RLS aktif) — WO & job, terima job, job usulan & approval, rotasi lintas regional, serah terima & pengembalian, laporan olah & harian DP, perubahan data (sebelum/sesudah, ditolak, kode ganda, regional lain), KPI, alert A13–A19, dan penolakan untuk peran yang tidak berwenang.

**Uji integrasi v0.3.0** (`worker/tests/test_v030.py`, **26/26 lulus**):
- Register: status kalibrasi cocok dengan dokumen, dihitung per tanggal, dan kalibrasi baru memperbarui masa berlaku.
- Field App: alat tidak laik ditandai pada laporan, lalu alert A12 muncul.
- QField pulang-pergi memakai mesin QGIS 3.34 sungguhan:
  - Proyek terbuka dengan CRS benar, semua layer valid, dan formulir/daftar pilihan/nilai otomatis bekerja.
  - Data lapangan dan foto terimpor; unggah ulang tidak menggandakan.
  - QA/QC Q12 menggagalkan data dari alat tanpa kalibrasi.
  - Paket yang diunggah ke proyek salah ditolak.

Cara menjalankan ulang (butuh PostgreSQL + PostGIS dengan skrip 01–08; uji QField butuh `python3.12` ber-PyQGIS):
`LGIP_DB_URL=... LGIP_STORAGE=local LGIP_LOCAL_STORAGE=./storage python worker/tests/test_validation.py`

**Uji v2.4.1** (`worker/tests/test_v241.py`): lisensi dan sumber luar, mesin terrain CDT diperiksa mandiri (breakline menjadi sisi TIN, syarat Delaunay, luas menutup convex hull, tinggi titik potong), pengaman admin pertama, uji petik hak akses v2.1 sampai v2.4, dan pengaman katalog (RLS di semua tabel, tamu tanpa hak, `search_path` tetap). Uji lama yang menyentuh terrain (`test_validation.py` 37/37, `test_v190.py` 22/22, `test_v200.py` 11/11) memberi hasil yang sama sebelum dan sesudah penggantian pustaka.

**Kesetaraan dengan Civil 3D.**
- Volume terhadap **elevasi rencana datar** dihitung eksak per segitiga, setara metode TIN volume.
- Volume **surface ke surface** memakai grid di pusat sel. Pada uji di atas selisihnya 0 %; untuk terrain nyata, perkecil sel (mis. 0,25 m) bila butuh konvergensi lebih rapat.
- Agar hasil identik, bandingkan dengan Civil 3D memakai **titik, breakline, dan batas yang sama**. Paket Civil 3D menyediakan persis data tersebut.

---

## 5. Peran & wewenang (ringkas)

| Hak akses | PIC Surveyor / Asisten | Data Processing | Section Head | Head | Executive |
|---|---|---|---|---|---|
| Buat Work Order | — | — | ✓ | ✓ | — |
| Terbitkan job, PIC, rotasi tim | — | — | ✓ | — | — |
| Terima job, job usulan, laporan harian lapangan | ✓ | — | approve / review | — | — |
| Serah terima data & dokumentasi | kirim | terima / kembalikan | ✓ | — | — |
| Olah data, QA/QC, laporan olah, laporan harian DP | — | ✓ | review | — | — |
| Ubah register instrumen, kalibrasi, lisensi, personel, kamus | — | ajukan | ✓ + approve | — | — |
| Validasi titik & surface | — | — | ✓ | — | — |
| Approve engineering & deliverable | — | — | — | ✓ | — |
| KPI (sejak v2.3.0, dibatasi database lewat `kpi_tampil`) | PIC: skor sendiri dan asistennya; Asisten: tidak tampil | skor sendiri | semua + target | semua + KPI Section Head | semua |
| Job yang diterima | Job Lapangan | Job Studio | menerbitkan keduanya | — | — |
| Cuti & ketidakhadiran | lihat miliknya | lihat miliknya | catat | lihat | — |
| Tim & Instrumen (peran, regional, pindah alat) | — | ajukan perubahan register | ✓ | lihat | — |
| Command Center | — | lihat | penuh | penuh | lihat + komentar |

| Data dan pengolahan | PIC Surveyor / Asisten | Data Processing | Section Head | Head | Executive |
|---|---|---|---|---|---|
| Field App, laporan & foto | ✓ | ✓ | — | — | — |
| Unggah RAW | ✓ | ✓ | ✓ | — | — |
| Pengolahan (worker), QA/QC | — | ✓ | ✓ | — | — |
| Impor layer referensi | — | ✓ | ✓ | ✓ | — |
| Analisis spasial & terrain (lihat/jalankan) | lihat | ✓ | ✓ | ✓ | lihat |
| Validasi titik & surface | — | — | ✓ | — | — |
| Approve engineering & deliverable | — | — | — | ✓ | — |
| Command Center | — | lihat | penuh | penuh | lihat + komentar |

---

## 6. Keamanan & batasan prototipe

- **Anon key** memang publik. **Service role key** dan **token GitHub** hanya disimpan di GitHub Secrets dan di skema privat database, tidak pernah di aplikasi.
- **Repo public**: GitHub Pages dan GitHub Actions gratis tanpa batas menit untuk repo public. Kode terlihat publik, tetapi data tidak ada di repo.
  Bila memilih repo private, kuota Actions terbatas (±2.000 menit/bulan). Ubah jadwal cadangan worker menjadi tiap jam (`0 * * * *`) dan andalkan pemicu seketika.
- **Batas Supabase Free** (cek https://supabase.com/pricing): database ±500 MB, storage ±1 GB, proyek di-pause bila tidak dipakai ±1 minggu.
  Raster DTM 1 m untuk 16 ha berukuran ±0,5 MB. Simpan LAS/LAZ besar di SharePoint dan unggah versi yang sudah dipotong per proyek.
- **Batas worker**: satu pekerjaan maks ±45 menit; LAS maks 300.000 titik setelah penipisan (parameter `max_points`); grid DTM maks ±9 juta sel (sel diperbesar otomatis).
- **Migrasi ke server kantor**: skrip 01–04 adalah PostgreSQL/PostGIS standar, dan worker berjalan di server mana pun dengan `python -m lgip_worker --loop`. Isi `LGIP_DB_URL` ke server kantor dan `LGIP_STORAGE=local` (folder/NAS) atau storage S3-kompatibel.

---

## 7. Peta jalan

| Tahap | Isi | Status |
|---|---|---|
| 1 | Arsitektur, navigasi, autentikasi, RBAC, UI Portal & Command Center | ✅ v0.1.0 |
| 2 | Proyek, operasi lapangan, repositori, impor berkas | ✅ v0.1.0 |
| 3 | Pengolahan data, QA/QC, database spasial, visualisasi GIS | ✅ v0.2.0 |
| 4 | Terrain intelligence 2D/3D, analisis spasial, integrasi Civil 3D, monitoring masterplan | ✅ v0.2.0 |
| — | Register Instrumen, integrasi alat ↔ data ukur ↔ QA/QC, QField–GeoPackage, tema Geodetic Datum | ✅ v0.3.0 |
| — | Alur kerja berbasis peran (WO, job usulan, rotasi, serah terima, laporan olah & harian DP, perubahan data ber-approval, KPI), aplikasi Android per peran | ✅ v0.4.0 |
| — | v0.4.1 sampai v2.4.0: lihat daftar "Baru di …" di awal dokumen ini | ✅ |
| — | Perbaikan sebelum uji coba: keamanan, lisensi pustaka, sumber peta | ✅ v2.4.1 |
| 5 | Analitik Command Center lanjutan, laporan PDF harian/mingguan/bulanan otomatis | berikutnya |
| 6 | Otomasi AI (klasifikasi kode, ringkasan laporan), decision support lanjutan, integrasi Microsoft 365 | berikutnya |

Riwayat versi (v0.4.3 ke atas ada di daftar "Baru di …" di awal dokumen):
- **2.4.1** (26 Des 2026) — perbaikan sebelum uji coba 4 Januari 2027; rincian di `docs/PERUBAHAN_v2.4.1.md`.
- **0.4.2** (22 Des 2026) — Job Lapangan (PIC) vs Job Studio (Data Processing) di Portal & Android; KPI hanya untuk penilai; Cuti & Ketidakhadiran dicatat Section Head dan dipakai KPI, alert, penugasan.
- **0.4.1** (22 Des 2026) — Tim & Instrumen untuk Section Head; "Mulai baru" di setiap pilihan Android; KPI ditutup untuk Data Processing; Tahap A review: job selesai, WO siap ditutup, satu jalur unggah data, tanggal per regional (WIB/WITA), rekomendasi alat dari Register, worker per jam, istilah seragam.
- **0.4.0** (22 Des 2026) — Alur kerja berbasis peran Section Head / Data Processing / PIC Surveyor & Asisten di Portal, Command Center (9 Alur Kerja & KPI) dan Android (tab sesuai peran saat login); Work Order; job usulan & approval; rotasi tim lintas regional; serah terima data; laporan olah & harian DP; perubahan data ber-approval; KPI kegiatan & personel; alert A13–A19; proyek RUTIN per regional; label peran Section Head.
- **0.3.0** (21 Des 2026) — Register Instrumen dari dokumen Section Head (personel, alat, kalibrasi, lisensi); status kalibrasi dihitung; integrasi Field App/QA/QC (Q12–Q13)/alert A12/Command Center; jalur QField–GeoPackage; tema Geodetic Datum; kode regional KWC/CKR/GMTD; pengerasan hak eksekusi fungsi.
- **0.2.0** (21 Des 2026) — Tahap 3–4: worker Python, surface TIN + breakline, produk terrain, volume, Civil 3D dua arah, layer & analisis PostGIS, masterplan monitoring, alert A10–A11, validasi 37 uji.
- **0.1.0** (21 Des 2026) — fondasi Tahap 1–2, QA/QC & alert, Field App offline.
