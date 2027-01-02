# Memulihkan LINTANG dari cadangan

Dipakai bila database rusak, terhapus, atau pindah ke project baru. Kerjakan berurutan. Kata sandi dan kunci diketik sendiri oleh Section Head di laptopnya.

## Yang perlu disiapkan
| Bahan | Tempatnya |
|---|---|
| Berkas `cadangan-TANGGAL-JAM.tar.gpg` | repo `lgip-backup`, bagian Releases |
| Kata sandi pembuka cadangan | disimpan Section Head |
| Project Supabase baru atau server kantor, PostgreSQL 17 | dibuat dulu, kosong |
| `gpg`, `psql`, `pg_restore` versi 17 | laptop yang menjalankan |

## Langkah
1. Buka cadangan: `gpg -d -o cadangan.tar cadangan-TANGGAL-JAM.tar.gpg`, lalu `tar xf cadangan.tar`. Hasilnya `lgip.dump`, `akun.dump`, dan `jumlah.txt`.
2. Di project baru, nyalakan ekstensi `postgis` dan `pgcrypto` di skema yang sama dengan project lama, serta `pg_cron`. Cadangan tidak membawa ekstensi. Bila PostGIS gagal dipasang karena trigger `ensure_rls`, matikan trigger itu sebentar.
3. Pulihkan akun: `pg_restore -d "$BARU" --data-only akun.dump`.
4. Pulihkan isi: `pg_restore -d "$BARU" --no-owner lgip.dump`. Pesan `schema "public" already exists` wajar.
5. Jalankan `supabase/pulih_pelengkap.sql`. Ini mengembalikan aturan tempat berkas, siaran langsung, trigger akun baru, dan sebelas jadwal otomatis.
6. Kembalikan berkas dan foto dengan `berkas.py` dari repo `lgip-backup`.
7. Cocokkan jumlah baris dengan `jumlah.txt`.
8. Ganti alamat server dan kunci publik di `config.js`, isi ulang secret GitHub, lalu terbitkan Portal dan APK.
9. Masuk sebagai Section Head, buka Kesehatan sistem, lalu satu job dan satu berkas.

## Yang sudah diuji
2 Januari 2027, dengan data buatan setahun di server uji: 182 tabel (913.025 baris), 783 fungsi, 330 aturan akses, 302 trigger, 968 batasan, 731 indeks, 29 view, dan 14 akun kembali tanpa perbedaan. Diulang dengan `worker/tests/alat/uji_pulih.sh`.

## Yang belum diuji
Langkah 6 dan 8 dengan project sungguhan, dan cadangan asli dengan kata sandi aslinya. Cadangan asli dipulihkan otomatis tiap malam di GitHub, tetapi hanya jumlah barisnya yang dicocokkan. Gladi penuh dilakukan bersama IT saat migrasi.
