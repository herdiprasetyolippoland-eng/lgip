# LGIP v2.4.1 — perbaikan sebelum uji coba (26 Desember 2026)

Tidak ada fitur baru. Rilis ini menutup temuan pemeriksaan v2.4.0 yang bisa diselesaikan di kode, supaya uji coba 4 Januari 2027 berjalan dengan pustaka berlisensi terbuka dan layanan gratis yang dipakai sesuai ketentuannya.

## 1. Yang berubah

| # | Temuan v2.4.0 | Perbaikan | Berkas |
|---|---|---|---|
| 1 | `claim_first_admin()` memberi peran admin ke akun mana pun bila tidak ada akun berperan `admin` | Hanya berlaku bila belum ada admin maupun Section Head (pemasangan baru). Hak tamu dicabut | `supabase/48_v241.sql` |
| 2 | Mesin terrain memakai Triangle, yang tidak bebas untuk produk komersial | Diganti CDT (`pythoncdt`, MPL-2.0). Breakline disiapkan dengan aturan yang sama dengan mesin HP | `worker/lgip_worker/terrain.py`, `worker/requirements.txt` |
| 3 | Portal memuat lima pustaka dari CDN tanpa pemeriksaan isi, `supabase-js` versi mengambang, tanpa kebijakan konten | Pustaka diunduh saat situs disusun dan diperiksa SHA-256; Portal dan formulir permintaan memasang kebijakan konten | `web/csp.js`, `web/index.html`, `web/permintaan.html`, `web/stage34.js`, `web/v120.js`, `field/tools/pustaka.py`, `.github/workflows/deploy-pages.yml`, `migrasi/susun_situs.sh` |
| 4 | Citra Esri World Imagery dipakai tanpa akun atau kunci | Alamat tanpa kunci dilepas. Sumber citra diatur di `config.js`; bila kosong, semua peta memakai OpenStreetMap | `config.js`, `web/index.html`, `web/v083.js`, `web/v120.js`, `field/www/index.html`, `field/www/v070.js`, `field/www/v150.js`, `field/www/v181.js` |
| 5 | Mesin olah produksi berjalan di GitHub Actions | Mesin olah bisa dijalankan di PC kantor; worker GitHub dimatikan lewat variabel repo, tanpa mengubah kode | `worker/jalankan_di_pc.bat`, `worker/lgip.env.contoh`, `.github/workflows/worker.yml` |
| 6 | Berkas data internal ada di paket yang sama dengan kode publik | Dipisah ke `LGIP-v2.4.1-internal.zip`; `.gitignore` dilengkapi | `.gitignore` |
| 7 | README menyebut semua komponen "tanpa lisensi"; tidak ada daftar lisensi | Daftar lisensi dan kewajiban; README diralat | `PIHAK_KETIGA.md`, `README.md` |
| 8 | Rilis 2.1.0 sampai 2.4.0 tanpa berkas uji | Uji baru: lisensi, terrain, admin pertama, uji petik hak akses, pengaman katalog | `worker/tests/test_v241.py` |
| 9 | Alamat tile OSM memakai `{s}`, aplikasi Android tidak menyebut dirinya | Alamat tile sesuai kebijakan OSM; nama aplikasi ditambahkan ke User-Agent | `web/index.html`, `web/v083.js`, `field/capacitor.config.json` |

Lain-lain: `config.js` versi 2.4.1; `field/www/sw.js` nama cache 2.4.1; README (Langkah 3, Langkah 6, tabel bagian 5, peta jalan).

## 2. Hasil uji

Dijalankan 26 Desember 2026 di PostgreSQL 16.16 + PostGIS 3.4 lokal dengan tiruan lingkungan Supabase, bukan di server LGIP.

| Uji | Hasil |
|---|---|
| 48 skrip SQL terpasang berurutan; `48_v241.sql` dijalankan dua kali | tanpa galat |
| `test_v241.py` (baru) | 38/38; di skema v2.4.0 uji admin pertama gagal seperti seharusnya |
| `test_validation.py` (terrain, volume, Civil 3D, tata kelola) | 37/37, sama dengan sebelum penggantian pustaka |
| `test_v190.py` (mesin HP dibanding server, sampai 48.000 titik) | 22/22, rincian sama kecuali diagonal pada grid beraturan |
| `test_v200.py` (DXF HP dibanding server) | 11/11 |
| Triangle lama dibanding CDT baru pada 19 kasus acak dan khusus, sampai 300.000 titik | jumlah simpul, segitiga dan luas sama; segitiga identik 100% kecuali pada titik yang nyaris segaris dengan breakline, yang kini dipecah seperti di HP |
| Portal, formulir permintaan dan aplikasi lapangan di Chromium | 21/21: tidak ada yang ditolak kebijakan konten, tidak ada permintaan ke CDN, peta dan 3D termuat dari situs sendiri |

Satu perbedaan perilaku yang disengaja: pada breakline bersilangan dengan tinggi berbeda, tinggi titik potong kini selalu diambil dari breakline yang lebih dulu di daftar (sama dengan HP). Triangle memakai potongan garis yang sudah terpecah, sehingga pada tiga garis atau lebih yang saling silang hasilnya bisa berbeda. Jumlah persilangan seperti itu dicatat di `stats` surface sebagai `silang_beda_tinggi`.

**Belum diuji:** server Supabase yang dipakai tim, akun sungguhan, APK baru di HP, `jalankan_di_pc.bat` di Windows, dan tampilan tile peta (lingkungan uji tidak punya akses ke server tile).

## 3. Urutan pemasangan

1. **Cadangkan database** (pg_dump) sebelum apa pun.
2. Supabase › SQL Editor: jalankan `supabase/48_v241.sql`. Lalu jalankan kueri pemeriksaan di bagian 2 skrip itu; hasil yang diharapkan 0 baris.
3. GitHub: unggah isi `LGIP-v2.4.1.zip` dengan urutan ini (situs GitHub menerima paling banyak 100 berkas sekali unggah): berkas di folder utama (`config.js`, `README.md`, `PIHAK_KETIGA.md`, `index.html`, `.gitignore`), lalu `web/`, lalu `field/`, lalu `supabase/`, `worker/`, `docs/`, `migrasi/`, dan terakhir `.github/`. Jangan mengunggah isi paket internal.
4. Actions: tunggu *Deploy Web LGIP* dan *Build APK LGIP Field* yang terakhir selesai. Buka Portal, tekan Ctrl+F5.
5. Tiap unggahan `config.js` atau `field/` membangun satu APK; pakai yang terakhir. Catat nomor build-nya di halaman Releases, isi `NN` pada bagian 3 `48_v241.sql`, lalu jalankan dua baris itu. Sesudah itu HP diminta memperbarui.
6. Citra satelit: isi `CITRA_URL` dan `CITRA_ATRIBUSI` di `config.js` bila sumbernya sudah ada (lihat `PIHAK_KETIGA.md`). Mengubah `config.js` membangun ulang APK.
7. Mesin olah di PC kantor (opsional selama uji coba, disarankan sebelum diajukan ke IT): `worker/jalankan_di_pc.bat`, lalu variabel repo `LGIP_WORKER_GITHUB = mati`.

Bila Portal bermasalah setelah langkah 4, lihat konsol browser (F12): penolakan kebijakan konten tertulis sebagai "LGIP kebijakan konten menolak …". Untuk kembali ke keadaan sebelumnya, unggah ulang `web/` dari paket v2.4.0; `48_v241.sql` tidak perlu dibatalkan.

## 4. Catatan untuk pekerjaan berikutnya

- 36 berkas uji lama dijalankan pada skema terbaru sebelum dan sesudah perubahan ini; hasilnya sama persis untuk semuanya. Namun 18 di antaranya (v0.3.0 sampai v0.9.2, dan v1.8.0) sudah tidak cocok dengan skema terbaru dan gagal di kedua keadaan. Uji itu perlu diperbarui atau diarsipkan, supaya "semua uji lulus" kembali bisa dipakai sebagai gerbang rilis.
- `profiles.phone` dan `profiles.employee_no` tidak dipakai aplikasi tetapi terbaca rekan satu wilayah bila terisi. Biarkan kosong; kolomnya dihapus pada rilis berikut.
- Bucket Storage belum dibatasi ukuran dan jenis berkas.
- `jalankan_di_pc.bat` ditulis untuk Windows dan belum dijalankan di Windows.
