# Analisa Register Instrumen terhadap Database LGIP

Dokumen sumber: **REGISTER INSTRUMEN** (data Section Head, Des 2026), 6 halaman, 29 baris aset.
Dianalisa terhadap skema LGIP v0.2.0 dan diterapkan di **v0.3.0** (`supabase/05_v030.sql`, `supabase/06_seed_register.sql`).

## 1. Ringkasan

- **Penyesuaian dapat dilakukan**, tanpa mengubah atau menghapus data lama (migrasi aditif). Register lebih lengkap daripada tabel `equipment` v0.2, jadi skema yang diperluas, bukan register yang dipangkas.
- **Status kalibrasi dan "boleh dipakai" kini dihitung database.** Hasilnya cocok **21/21 baris** dengan kolom register per 21 Des 2026. Contohnya INS-GMTD-WP-01 Kedaluwarsa → Tidak, LiDAR "Belum ada data" → Tidak, dan GNSS GMTD jatuh tempo 22-Des-2026.
- **Register kini tersambung ke seluruh ekosistem:**
  - Field App hanya menawarkan alat laik pakai.
  - Laporan yang memakai alat tidak laik ditandai, dan Command Center menerima alert A12.
  - QA/QC menggagalkan data dari instrumen tanpa kalibrasi berlaku (Q12).
  - Paket QField hanya memuat alat laik.
  - Command Center menampilkan kelaikan instrumen per tim.

## 2. Pemetaan kolom register → database

| Kolom register | Database v0.3.0 | Catatan |
|---|---|---|
| ID Instrumen | `equipment.code` | Format INS-<TIM>-<JENIS>-<NO> dipertahankan |
| Tim (KWC/CKR/GMTD) | `regions.code` | Kode regional LGIP diubah dari LK/LC menjadi **KWC/CKR/GMTD** agar sama dengan register (otomatis saat skrip 01 dijalankan ulang) |
| Jenis | `equipment.kind` | Receiver GNSS→GNSS, Total station→TOTAL_STATION, Waterpass→WATERPASS, Drone→DRONE, LiDAR→LIDAR |
| Merk / Tipe | `equipment.brand` / `equipment.model` (baru) | Dulu satu kolom `brand_model`, yang tetap terisi untuk kompatibilitas |
| Nomor Seri | `equipment.serial_no` + `serial_verified` (baru) | Unik hanya bila sudah terverifikasi fisik |
| Pemegang (ID) / Nama | tabel baru **`personnel`** (P01…P17) → `equipment.holder_personnel_id` | Pemegang tidak wajib punya akun; terhubung otomatis ke akun bila email sama |
| Kondisi | `equipment.condition` (baik / perlu_servis / rusak) | |
| Status Pakai | `equipment.status` (+ `procurement`) | Status "Dipakai hari ini" dihitung dari check-in Field App |
| Kepemilikan | `equipment.ownership` (baru) | milik_sendiri / dalam_pengadaan / sewa / vendor |
| Wajib Kalibrasi | `equipment.calibration_required` (baru) | |
| Kalibrasi Terakhir | tabel baru **`equipment_calibrations`** (riwayat, sertifikat, lembaga) | Riwayat tersimpan, tidak ditimpa |
| Berlaku s/d | `equipment_calibrations.valid_until` | Otomatis = tanggal kalibrasi + interval (default 12 bulan) |
| Status Kalibrasi | fungsi `equipment_cal_status()` | **Dihitung**, tidak disimpan (lihat 3.6) |
| Boleh Dipakai | fungsi `equipment_usable()` | **Dihitung** |
| Sumber Data | `equipment.data_source` | |
| SFT-…-CAD (Civil 3D) | tabel baru **`software_licenses`** | Dipisah dari alat ukur (lihat 3.5) |

## 3. Temuan kualitas data

| # | Temuan | Baris terdampak | Penanganan di v0.3.0 |
|---|---|---|---|
| 3.1 | **Nomor seri tidak konsisten dengan catatan "SINTETIS (awalan SINT-)".** Header menyebut nomor seri sintetis berawalan SINT-, tetapi tidak satu pun nomor seri memakai awalan itu. Kolom Sumber Data menandai hampir semua baris "nomor seri sintetis". | 10 baris bernomor seri | Disimpan apa adanya dengan `serial_verified = false`. Muncul sebagai temuan "nomor seri belum terverifikasi / sintetis" sampai dicek fisik. |
| 3.2 | **Nomor seri kosong** meski Sumber Data menyebut "nomor seri sintetis". | INS-KWC-TS-01…04, INS-KWC-UAV-01, INS-CKR-UAV-01, INS-GMTD-GNSS-01/02, INS-GMTD-TS-01, INS-GMTD-WP-01, INS-KWC-LDR-01 | Temuan "nomor seri kosong" |
| 3.3 | **LiDAR berkondisi "Baik" padahal Belum tersedia / Dalam pengadaan.** | INS-KWC-LDR-01 | Kondisi dikosongkan sampai alat diterima. Status "procurement"; "boleh dipakai" = Tidak. |
| 3.4 | **Kode tim pada ID tidak sama dengan kolom Tim.** | SFT-KWC-CAD-07 & -08 (ID "KWC", Tim "CKR", pemegang P12 & P14 dari CKR) | Kolom Tim dianggap benar. Ketidaksesuaian kode tampil sebagai temuan untuk dikoreksi pemilik register. |
| 3.5 | **Lisensi software tercampur dengan instrumen ukur.** Kolom kondisi, kalibrasi, dan nomor seri tidak relevan untuk lisensi, dan sel-selnya kosong. | 8 baris SFT | Dipindah ke tabel `software_licenses`. View `v_asset_register` tetap menggabungkan keduanya dalam format register untuk ekspor. |
| 3.6 | **Status Kalibrasi & Boleh Dipakai berupa nilai tersimpan**, sehingga akan basi tanpa pembaruan manual (contoh: GNSS GMTD menjadi Kedaluwarsa pada 23-Des-2026). | 21 baris | Dihitung otomatis per tanggal (WIB). Berlaku juga untuk tanggal lampau, sehingga QA/QC memeriksa kelaikan **pada tanggal ukur**, bukan hari ini. |
| 3.7 | **Instrumen GMTD dengan kalibrasi kritis**: INS-GMTD-WP-01 kedaluwarsa (28-Nov-2026), INS-GMTD-GNSS-01/02 berakhir 22-Des-2026. | 3 alat GMTD | Alert A08 (jatuh tempo kalibrasi) dan A12 (dipakai saat tidak laik). Daftar "Perlu perhatian" di Command Center. |
| 3.8 | **Tidak ada riwayat kalibrasi dan bukti sertifikat**, hanya tanggal terakhir. | semua | Tabel riwayat dengan lembaga, nomor sertifikat, dan berkas sertifikat (bucket `reference/kalibrasi/`) |
| 3.9 | **Tidak ada kaitan antara alat dan data ukur.** Tidak bisa ditelusuri data mana yang diukur dengan alat mana. | — | `survey_files.equipment_id` + `survey_date`, diisi dari formulir unggah, Field App, dan formulir QField |
| 3.10 | **Format tanggal teks berbahasa Indonesia** (12-Mei-2026, 22-Des-2025). | semua | Disimpan sebagai tipe `date`; tampilan mengikuti locale Indonesia |
| 3.11 | **Nomor kode personel tidak berurutan** (P01, P02, P04, P05, P07, P09, P12, P14, P17), jadi register personel belum lengkap. | — | Tabel `personnel` siap diisi seluruh anggota tim |

## 4. Kelayakan penyesuaian

| Aspek | Hasil |
|---|---|
| Kesesuaian struktur | Semua kolom register punya tempat. Tidak ada informasi yang hilang. |
| Dampak ke data v0.1–v0.2 | Aditif (`add column if not exists`, tabel baru). Kode regional LK/LC diganti otomatis tanpa memutus relasi. |
| Dampak ke aplikasi | Halaman Peralatan diganti Register Instrumen. Field App, QA/QC, alert, dan Command Center membaca view yang sama. |
| Keamanan | RLS per tim. Riwayat kalibrasi hanya bisa ditulis Data Processing tim sendiri atau Team Leader. Lisensi hanya oleh Team Leader. Kunci lisensi tidak disimpan. |
| Uji | Status 21/21 cocok dengan dokumen. Uji integrasi v0.3.0 lulus 26/26, uji regresi v0.2.0 lulus 37/37. |

## 5. Rekomendasi perbaikan

**Database (sudah diterapkan di v0.3.0):**
1. Register sebagai master data: personel, alat ukur, riwayat kalibrasi, dan lisensi di tabel terpisah yang saling terhubung.
2. Status kalibrasi dan kelaikan dihitung, bukan diketik.
3. Jejak instrumen pada setiap berkas ukur (alat + tanggal ukur), dengan QA/QC Q12 dan alert A12.
4. Lisensi software dipisah dari instrumen ukur.
5. Kode regional diseragamkan menjadi KWC/CKR/GMTD.
6. Pengerasan keamanan fungsi. Fungsi internal (antrean worker, pemindai alert) sebelumnya bisa dipanggil pengguna mana pun karena hak `PUBLIC` bawaan PostgreSQL. Celah ini ditutup di bagian F skrip 05.

**Data register (perlu tindakan pemilik register):**
1. Verifikasi fisik nomor seri 10 alat, lalu centang "Nomor seri sudah dicek fisik". Isi nomor seri yang kosong (11 alat).
2. Koreksi ID SFT-KWC-CAD-07/08 menjadi SFT-CKR-CAD-01/02, atau ubah kolom Tim bila memang milik KWC.
3. Kalibrasi ulang INS-GMTD-WP-01 (kedaluwarsa) dan INS-GMTD-GNSS-01/02 (berakhir 22-Des-2026) sebelum dipakai. Catat di Portal › Register › Kalibrasi beserta sertifikatnya.
4. Lengkapi email dan jabatan personel agar terhubung ke akun LGIP.
5. Tetapkan interval kalibrasi per jenis alat bila berbeda dari 12 bulan.
