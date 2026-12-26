# Usulan: uji coba LGIP dengan sumber terbuka dan layanan gratis, sebelum diajukan ke Tim IT

26 Desember 2026. Dokumen ini memisahkan tiga hal: yang sudah beres di v2.4.1, yang perlu dikerjakan Section Head selama uji coba, dan yang baru bisa diputuskan bersama IT. Ini bahan kerja teknis, bukan pendapat hukum.

## 1. Batas uji coba yang diusulkan

| Hal | Usulan |
|---|---|
| Lama | 4 Januari sampai 15 Januari 2027 (dua minggu kerja), lalu evaluasi |
| Pengguna | Tim Geodetic Engineering saja (16 personel); divisi lain hanya lewat formulir permintaan |
| Data pribadi | Nama, email kantor, peran, wilayah, dan lokasi saat menekan Kirim lokasi. **NIK dan nomor telepon tidak diisi** selama uji coba |
| Data kerja | Job dan berkas ukur yang sedang berjalan. Koordinat titik kontrol tetap menunggu izin IT (aturan v1.5.0) |
| Biaya | Rp 0: Supabase Free, GitHub publik, pustaka terbuka |
| Sifat | Sistem pendamping. Catatan resmi tetap di tempat yang sekarang sampai IT menyetujui |

Tanggal 15 Januari dipilih karena PP 33/2026 (peraturan pelaksana UU PDP, termasuk transfer data ke luar negeri) dilaporkan mulai berlaku 16 Januari 2027.

## 2. Keadaan tiap aturan setelah v2.4.1

| Aturan | Keadaan | Sisa tindakan | Oleh |
|---|---|---|---|
| Lisensi pustaka | Semua terbuka; Triangle sudah diganti. Daftar di `PIHAK_KETIGA.md` | – | selesai |
| Citra satelit | Esri tanpa kunci sudah dilepas; peta memakai OpenStreetMap | Pilih sumber citra dan isi `CITRA_URL` (akun ArcGIS Location Platform gratis, atau orthophoto sendiri) | Section Head |
| Tile OpenStreetMap | Alamat dan atribusi sesuai kebijakan; pemakaian 16 orang tergolong ringan | Jangan menambah fitur unduh tile untuk dipakai tanpa sinyal | – |
| GitHub Actions | Bangun APK dan terbitkan situs: pemakaian CI/CD yang semestinya. Mesin olah: sakelar dan skrip PC kantor sudah ada | Jalankan `worker/jalankan_di_pc.bat` di satu PC, lalu `LGIP_WORKER_GITHUB = mati` | Section Head / Data Processing |
| GitHub Pages | Hanya menyajikan berkas statis; kata sandi dikirim browser langsung ke Supabase lewat HTTPS, tidak ke Pages | Ketentuan Pages tidak memperuntukkannya bagi layanan bisnis. Untuk uji coba dua minggu risikonya kecil; untuk pemakaian tetap pindah ke server kantor | IT |
| Supabase Free | Proyek tidak akan dijeda selama dipakai tiap hari. Tidak ada cadangan bawaan | Cadangan harian (bagian 4) | Section Head |
| UU PDP | Server di Singapura. Data pribadi diperkecil (bagian 1) | Pemberitahuan tertulis ke tim (bagian 5); keputusan lokasi data | Section Head, lalu IT/Legal |
| Repo publik | HEAD bersih. Riwayat masih memuat 9 nama personel, nomor seri alat, dan 17 perkiraan koordinat blok | Bersihkan riwayat (bagian 3) | Section Head |
| Kepemilikan | Repo dan proyek Supabase di akun perorangan | Pindahkan ke akun organisasi perusahaan | IT |

## 3. Membersihkan riwayat repo

Menghapus berkas tidak menghapus riwayatnya: `supabase/06_seed_register.sql` (9 nama personel dan nomor seri alat) masih terbaca di commit `8c0d248`. Perkiraan koordinat 17 blok di commit `beddb74` berasal dari OpenStreetMap, jadi boleh dibiarkan.

**Cara yang disarankan: tulis ulang riwayat dengan git.** Releases, Secrets, Pages dan nomor build tetap.
1. Di laptop yang punya git: `git clone` repo, lalu `git filter-repo --invert-paths --path supabase/06_seed_register.sql`.
2. `git push --force origin main`, dan dorong ulang tag (`git push --force --tags`).
3. Minta GitHub Support menghapus commit lama yang tidak lagi terhubung, karena commit itu masih bisa dibuka lewat alamat langsungnya sampai dibersihkan.

**Jangan membuat repo baru dengan nama yang sama** sebagai jalan pintas: nomor build APK akan mulai lagi dari 1, dan Android menolak memasang APK bernomor lebih kecil di atas yang sudah terpasang (build 39).

Bila tidak dibersihkan, catat sebagai risiko yang diterima: yang terbuka adalah nama dan nomor seri, bukan NIK, email, atau koordinat ukur.

## 4. Cadangan dan kunci

- **Cadangan harian.** Paket Free tidak punya cadangan. Cadangan mingguan terenkripsi di repo privat `lgip-backup` dinaikkan menjadi harian selama uji coba (`pg_dump -Fc`, dienkripsi, ditambah salinan bucket Storage).
- **Uji pulih satu kali** ke database kosong sebelum 4 Januari, lalu bandingkan jumlah baris tiap tabel dengan server.
- **Kunci tanda tangan APK** hanya ada di `lgip_private.settings`. Simpan satu salinan terenkripsi di luar database. Tanpa kunci itu APK tidak bisa diperbarui di HP yang sudah terpasang.
- **Kata sandi database dan service key** hanya di GitHub Secrets dan di `worker/lgip.env` pada satu PC.

## 5. Data pribadi selama uji coba

1. Kirim pemberitahuan singkat ke 16 personel sebelum akun diaktifkan: data apa yang dicatat (nama, email kantor, lokasi saat Kirim lokasi, foto lapangan), untuk apa (penugasan, laporan, KPI), siapa yang bisa melihat (matriks README bagian 5), disimpan di mana (Supabase, Singapura), dan sampai kapan (akhir uji coba, lalu diputuskan IT). Minta balasan "setuju".
2. Jangan mengisi kolom NIK di Portal sampai lokasi data diputuskan.
3. Lokasi dicatat hanya saat tombol ditekan; tidak ada pelacakan terus-menerus. Pertahankan.
4. Bila uji coba dihentikan: ekspor, lalu hapus proyek Supabase.

## 6. Yang diajukan ke IT setelah uji coba

Lampiran yang sudah tersedia: `README.md` (arsitektur dan matriks peran), `PIHAK_KETIGA.md`, `docs/PERUBAHAN_v2.4.1.md` (hasil uji), `migrasi/PANDUAN.md` (pindah ke server kantor, sudah digladi 25 Desember 2026), dan catatan pemeriksaan v2.4.0.

Yang diminta dari IT:
1. Keputusan lokasi data: Supabase di server kantor (perangkat lunaknya Apache-2.0, gratis) atau tetap di luar negeri dengan dasar Pasal 56 UU PDP.
2. Satu mesin Linux dengan Docker, satu alamat HTTPS di domain kantor, SMTP untuk reset kata sandi, dan cadangan harian.
3. Akun organisasi GitHub (atau repo internal) sebagai pemilik kode, dengan perlindungan cabang `main`.
4. Izin koordinat titik kontrol masuk server (aturan v1.5.0).
5. Tinjauan keamanan mandiri atas Portal sebelum dipakai di luar tim.

## 7. Ukuran lulus uji coba

- Semua job dua minggu itu tercatat dari Work Order sampai Repository tanpa jalur di luar LGIP.
- Tidak ada data yang hilang; uji pulih cadangan berhasil.
- Tidak ada akun berperan `admin` yang tidak dikenal; jejak audit lengkap.
- Pemakaian Supabase di bawah 70% (halaman Kesehatan sistem).
- Tidak ada temuan keamanan baru dari tim, dan daftar di bagian 2 tinggal baris milik IT.

## Sumber ketentuan

- GitHub Terms for Additional Products and Features (Actions, Pages): https://docs.github.com/en/site-policy/github-terms/github-terms-for-additional-products-and-features
- GitHub Pages limits: https://docs.github.com/en/pages/getting-started-with-github-pages/github-pages-limits
- Supabase, project pausing: https://supabase.com/docs/guides/platform/free-project-pausing
- UU 27/2022 Pasal 56 dan PP 33/2026: https://www.hukumonline.com/berita/a/perdagangan-digital-dan-pengaturan-aliran-data-lintas-batas-lt6ac74dbe8a3c3/
- Triangle (Shewchuk): https://www.cs.cmu.edu/~quake/triangle.html
- Esri, ringkasan ketentuan basemap: https://www.esri.com/content/dam/arcgisonline/docs/tou_summary.pdf
- ArcGIS Location Platform, harga dan batas gratis: https://location.arcgis.com/pricing/
- OpenStreetMap Tile Usage Policy: https://operations.osmfoundation.org/policies/tiles/
- EOX Sentinel-2 cloudless, lisensi: https://cloudless.eox.at/license-non-commercial
