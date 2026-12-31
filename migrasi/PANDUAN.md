# Pindah LGIP ke server kantor

Urutan ini sudah dijalankan utuh di server gladi pada 25 Desember 2026 dengan data uji: Supabase server sendiri (paket Docker resmi, PostgreSQL 17.6) ke Supabase server sendiri lain yang kosong. Yang belum pernah dijalankan: dari Supabase luar yang sedang dipakai, HTTPS dengan domain kantor, email reset kata sandi, dan APK di HP lewat jaringan seluler.

Gladi kedua pada 31 Desember 2026 dengan LGIP 3.26.0, bagian database saja: 137 tabel dan 552 fungsi berpindah ke database kosong dan sama sampai isi barisnya. Gladi ini menemukan dan membetulkan izin bawaan server baru yang membuka semua fungsi tanpa login.

## Yang disiapkan IT

1. Linux dengan Docker, dan paket [Supabase untuk server sendiri](https://supabase.com/docs/guides/self-hosting/docker). Jalankan `sh utils/generate-keys.sh`, lalu isi `SUPABASE_PUBLIC_URL`, `API_EXTERNAL_URL`, `SITE_URL`, SMTP, dan `DISABLE_SIGNUP=true` di `.env`.
2. Satu alamat HTTPS. Teruskan `/auth/v1`, `/rest/v1`, `/storage/v1`, `/realtime/v1`, `/functions/v1` ke port 8000, dan `/lgip/`, `/unduh/` ke port 8080. Studio (`/`) dan port database hanya dari jaringan kantor.
3. Koneksi keluar saat pemasangan ke Docker Hub, PyPI, `jsr.io`, `registry.npmjs.org` dan `cdn.sheetjs.com`. Tanpa `jsr.io`, layanan `functions` tidak mau hidup.

**Jangan memasang LGIP dengan menjalankan skrip di `supabase/` satu per satu.** Paket Supabase terbaru mencabut hak bawaan tabel, sehingga aplikasi ditolak dengan pesan *permission denied*. Alat di bawah membawa hak aksesnya sekaligus.

## Memindahkan data

Kunci dan kata sandi diisi sebagai variabel lingkungan oleh pemegangnya, tidak ditulis di berkas. Daftarnya ada di `python3 migrasi/lgip_pindah.py`.

| Langkah | Perintah | Hasil yang diharapkan |
|---|---|---|
| 1 | `periksa-sumber` | Jumlah tabel, akun dan berkas server lama |
| 2 | `kunci-lama` | Server lama baca saja. Tidak ada yang bisa masuk atau mengirim |
| 3 | `ekspor` | "Ekspor selesai". Berhenti bila data berubah di tengah jalan |
| 4 | `impor` | Struktur, isi, akun, jadwal, wadah berkas terpasang. Bila gagal, tidak ada yang tersimpan setengah |
| 5 | `berkas` | Semua berkas tersalin, dibaca ulang, dan sidik SHA-256-nya sama |
| 6 | `bandingkan` | **LULUS: kedua server sama.** Selain itu, jangan buka server baru |

Batal sebelum dipakai tim: jalankan `buka-lama`. Tidak ada data yang hilang. Folder kerja berisi data pribadi dan koordinat; hapus setelah selesai.

## Memasang aplikasi

1. Isi `config.js`: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `PORTAL_URL`, `APK_URL`, dan kosongkan `APK_API`. Itu satu-satunya berkas yang diubah.
2. `sh migrasi/susun_situs.sh <folder docker>/lgip/situs`. Skrip berhenti bila alamat atau kuncinya salah.
3. Salin `supabase/functions/lgip-akun` ke `volumes/functions/`, dan isi `LGIP_ORIGINS` di `.env` dengan alamat Portal.
4. `docker build -t lgip-worker -f migrasi/Dockerfile .`, salin `migrasi/compose.lgip.yml` ke folder docker, lalu `docker compose -f docker-compose.yml -f compose.lgip.yml up -d`.

## APK

- APK baru dibangun dari `config.js` baru dan harus memakai kunci tanda tangan yang sama. Kuncinya ikut pindah di `lgip_private.settings`.
- HP hanya mau mengunduh pembaruan dari alamat yang tertulis di APK yang sedang terpasang. Jadi APK pertama untuk server baru tetap diterbitkan di GitHub Releases, dan `versi_android` di **server lama** diarahkan ke sana sebelum `kunci-lama`. Sesudah itu unduhan berikutnya boleh dari server kantor.
- Data yang belum terkirim tetap ada di HP setelah APK diperbarui, dan terkirim ke server baru karena nomor akunnya sama.
- QR di berita acara lama menunjuk ke alamat lama. Biarkan situs lama hidup sebagai pengalih.

## Setelah pindah

- Skema `arsip_uji` dan `arsip_261224` (salinan data uji lama) tidak ikut dipindah. Simpan lewat cadangan bila masih diperlukan.
- Halaman *Kesehatan sistem* di Portal harus menunjukkan mesin olah berjalan (tanda setiap 5 menit).
- Cadangan harian: `pg_dump -Fc` seluruh database dan folder `volumes/storage`, terenkripsi, di mesin lain. Uji pulih sebelum server lama ditutup.
- Kunci versi image Docker yang lulus uji. Perbarui hanya setelah dicoba di server percobaan.
