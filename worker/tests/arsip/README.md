# Uji lama yang diarsipkan (27 Desember 2026)

Sepuluh berkas di folder ini menguji alur versi 0.3 sampai 0.9 langkah demi langkah: format kode job, nama berkas baku,
urutan giliran, aturan SOW, dan bentuk data peta job aktif. Semua itu sudah diganti versi berikutnya, sehingga uji ini
gagal pada sistem sekarang. Berkasnya disimpan sebagai catatan dan **tidak ikut dijalankan**.

Uji ini tidak pernah menyentuh Portal, Android, atau database tim; mengarsipkannya tidak mengubah sistem yang berjalan.

| Berkas | Yang diuji | Uji sekarang yang mencakup alurnya |
|---|---|---|
| test_v030.py | Impor QField, alur awal lapangan ke olah | test_v100.py, test_validation.py |
| test_v040.py | Papan job, peran, wilayah versi 0.4 | test_v100.py, test_v110.py, test_v241.py |
| test_v041.py, test_v042.py | KPI dan laporan versi 0.4 | test_v110.py, test_v130.py |
| test_v048.py | Kode job dan nama berkas versi 0.4.8 | test_v052.py, test_v120.py |
| test_v060.py | Ruang Olah, gerbang QA/QC, SOW versi 0.6 | test_v062.py, test_v100.py, test_v130.py |
| test_v061.py | Keterikatan hasil ke job versi 0.6.1 | test_v062.py, test_v131.py |
| test_v090.py, test_v091.py | Aktivitas lapangan dan peta job aktif versi 0.9 | test_v100.py, test_v120.py |
| test_v092.py | Wilayah uji dan penutupan job versi 0.9.2 (14 dari 15 lulus) | test_v100.py, test_v260.py |

Yang tidak tercakup uji sekarang: impor QField versi 0.3 dan beberapa pemeriksaan papan job versi 0.4.

`test_v061.py` masih dipakai sebagian: bagian persiapannya (akun, wilayah, job contoh) dipinjam oleh test_v131, test_v140,
test_v150, dan test_v160. Jangan dihapus tanpa memindahkan bagian itu.
