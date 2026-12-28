# Skema dasar LGIP

`skema_dasar_v290.sql` memuat seluruh struktur database LGIP (tabel, view, fungsi, pemicu, aturan akses, indeks, komentar) dalam satu berkas, setara dengan menjalankan skrip `01` sampai `58` berurutan. Tidak berisi data.

- **Kegunaan:** pemasangan baru di server lain (misalnya saat migrasi ke IT) dan bahan baca struktur secara utuh.
- **Bukan untuk produksi yang sedang berjalan.** Produksi tetap diperbarui dengan skrip bernomor; tiap skrip tercatat di tabel `skema_migrasi`.
- **Cara membuat ulang:** `pg_dump --schema-only --no-owner -n public` dari database yang dibangun lewat skrip bernomor.
- **Mencocokkan produksi dengan repo:** jalankan `select skema_sidik();` di kedua tempat. Sidik yang sama berarti struktur sama. Tabel `spatial_ref_sys` dan fungsi milik ekstensi (PostGIS) tidak ikut dihitung.
- Data awal (personel, alat, nomor seri) tidak ada di repo ini.
