# Skema dasar LGIP

- `skema_dasar_v3150.sql`: seluruh struktur database (tabel, view, fungsi, pemicu, aturan akses, indeks, komentar), setara dengan skrip `01` sampai `81`.
- `data_induk_v3150.sql`: isi data induk umum (tahap, jenis job, parameter olah, aturan QA/QC, CRS, kode survey). Daftar blok, personel, dan alat tidak ada di sini.
- `susun_dasar.sh`: menyusun ulang kedua berkas dan membuktikan sidiknya sama dengan hasil skrip bernomor.

**Kegunaan:** pemasangan baru di server lain, misalnya saat serah terima ke IT, tanpa menjalankan puluhan skrip lama. Jalankan skema, lalu data induk, lalu skrip bernomor sesudah `81`.

**Bukan untuk produksi yang sedang berjalan.** Produksi tetap diperbarui dengan skrip bernomor yang tercatat di `skema_migrasi`. Peran Supabase (`anon`, `authenticated`, `service_role`), skema `auth` dan `storage`, jadwal pg_cron, wadah berkas, dan pengaturan `pgrst.db_pre_request` dipasang terpisah oleh skrip bernomor atau panduan di `migrasi/`.

**Mencocokkan produksi dengan repo:** jalankan `select skema_sidik();` di kedua tempat.
