# Komponen pihak ketiga LINTANG dan lisensinya

Berlaku untuk v2.4.1. Daftar ini memuat pustaka yang dipasang, ikut dibagikan, atau dipanggil LINTANG, beserta syarat yang harus dipenuhi. Kode LINTANG sendiri milik PT Lippoland dan tidak diberi lisensi terbuka; repo publik tanpa berkas LICENSE berarti semua hak dipegang pemiliknya.

Ini ringkasan teknis, bukan pendapat hukum. Naskah lisensi yang mengikat ada di tiap pustaka.

## 1. Ikut dibagikan bersama aplikasi (Portal dan Android)

| Pustaka | Versi | Lisensi | Letak | Kewajiban |
|---|---|---|---|---|
| Leaflet | 1.9.4 | BSD-2-Clause | `web/vendor/`, `field/www/vendor/` | Catatan hak cipta di berkas dipertahankan |
| Leaflet.draw | 1.0.4 | MIT | `web/vendor/` | Sama |
| MapLibre GL JS | 5.24.2 | BSD-3-Clause | `web/vendor/` | Sama |
| three.js | r128 | MIT | `web/vendor/`, `field/www/vendor/` | Sama |
| three.js | 0.160.0 | MIT | `web/volume/model3d.js` (terbundel, termasuk OrbitControls dan Sky) | Sama |
| supabase-js | 2.121.0 | MIT | `field/www/vendor/` (dipakai Portal juga) | Sama |
| Delaunator | 5.0.1 | ISC | `field/www/vendor/` | Sama |
| Constrainautor | 4.1.0 | ISC | `field/www/vendor/` | Sama |
| SheetJS Community Edition | 0.20.3 | Apache-2.0 | `field/www/vendor/` | Catatan hak cipta dipertahankan |
| jsQR | – | Apache-2.0 | `field/www/vendor/` | Sama |
| QR Code Generator (Kazuhiko Arase) | – | MIT | `field/www/vendor/` | Sama. "QR Code" merek dagang DENSO WAVE |
| Capacitor dan plugin resminya | 6.x | MIT | di dalam APK | – |

Semua berkas di `web/vendor/` dan tiga berkas Android diunduh `field/tools/pustaka.py` dari registri npm (SheetJS dari cdn.sheetjs.com) dan ditolak bila SHA-256-nya berbeda dari yang tercatat.

## 2. Mesin olah (worker Python)

| Pustaka | Lisensi | Catatan |
|---|---|---|
| NumPy, SciPy, pandas, Shapely, GeoPandas, Rasterio | BSD-3-Clause | – |
| laspy | BSD-2-Clause | lazrs: MIT |
| pyproj, pyogrio, ezdxf, openpyxl | MIT | PROJ dan GDAL di dalamnya: MIT |
| Matplotlib | lisensi Matplotlib (turunan PSF, setara BSD) | – |
| Pillow | MIT-CMU | – |
| requests | Apache-2.0 | – |
| psycopg 3 | LGPL-3.0 | Dipakai tanpa diubah; boleh untuk pemakaian internal maupun komersial |
| **pythoncdt (CDT)** | MPL-2.0 (ditambah BSD-3-Clause dan Apache-2.0 dengan pengecualian LLVM) | Pengganti Triangle sejak v2.4.1. Dipakai tanpa diubah |
| GEOS (di dalam Shapely) | LGPL-2.1 | Dipakai tanpa diubah |

**Dihapus di v2.4.1: Triangle (J. R. Shewchuk).** Pembungkus Python-nya berlabel LGPL, tetapi pustaka Triangle di dalamnya berhak cipta dan menurut pembuatnya tidak boleh dijual atau dimasukkan ke produk komersial tanpa lisensi. Debian menaruhnya di arsip non-free.

## 3. Platform

| Komponen | Lisensi / ketentuan | Catatan |
|---|---|---|
| PostgreSQL | PostgreSQL License | – |
| PostGIS | GPL-2.0-or-later | Dipakai sebagai layanan, tidak dibagikan |
| Supabase (perangkat lunak) | Apache-2.0 | Bisa dipasang di server sendiri |
| Supabase (layanan paket Free) | Ketentuan Supabase | Proyek dijeda bila sepi 7 hari; tanpa cadangan |
| GitHub Pages dan Actions | Ketentuan GitHub | Lihat `docs/USULAN_UJICOBA_v2.4.1.md` |
| QField | GPL-2.0 | Aplikasi terpisah; LINTANG hanya membuat paket datanya |
| Autodesk Civil 3D | Berbayar | Di luar LINTANG; LINTANG hanya bertukar berkas |

## 4. Peta, citra dan data

| Sumber | Dipakai untuk | Ketentuan | Yang harus dipenuhi |
|---|---|---|---|
| OpenStreetMap (`tile.openstreetmap.org`) | Peta jalan | Data: ODbL. Server tile: Tile Usage Policy OSMF | Atribusi "© OpenStreetMap" tampil; bukan pemakaian berat; tidak mengunduh tile untuk dipakai tanpa sinyal |
| OpenFreeMap (`tiles.openfreemap.org`) | Peta vektor Command Center | Gratis tanpa kunci; data © OpenMapTiles © OpenStreetMap | Atribusi tampil |
| Terrain Tiles (AWS Open Data, `s3.amazonaws.com/elevation-tiles-prod`) | Relief 3D Command Center | Data terbuka gabungan beberapa sumber | Atribusi tampil. Hanya untuk orientasi, bukan elevasi kerja |
| Citra satelit | Latar citra | **Sentinel-2 cloudless 2016 (EOX), CC BY 4.0**, tanpa kunci, diisi di `config.js` (`CITRA_URL`) | Atribusi wajib tampil (`CITRA_ATRIBUSI`); 10 m per piksel, tahun 2016 |
| Google Fonts (IBM Plex, Saira, Roboto) | Huruf | SIL OFL 1.1 / Apache-2.0 | – |
| INAGeoid2020 (BIG) | Koreksi tinggi | Diunggah pengguna | Ikuti ketentuan BIG |

### Pilihan citra satelit
- **Esri World Imagery dengan kunci.** Akun ArcGIS Location Platform gratis dan memberi 2 juta tile per bulan. Buat API key khusus basemap, batasi ke alamat Portal, lalu isi `CITRA_URL`. Alamat tile tanpa kunci (`server.arcgisonline.com`) yang dipakai sampai v2.4.0 tidak lagi dipakai, karena ketentuan Esri mensyaratkan perangkat lunak Esri atau langganan.
- **Orthophoto atau foto drone milik sendiri** yang disajikan sebagai tile XYZ. Paling tepat untuk pekerjaan survey karena tanggal dan ketelitiannya diketahui.
- **Sentinel-2 cloudless 2016 (EOX)**, yang terpasang sejak 27 Desember 2026. Halaman lisensi EOX (cloudless.eox.at) menyebut lapisan 2016 berlisensi CC BY 4.0 dan alamat layanannya boleh dipakai langsung di aplikasi dengan atribusi; syarat nonkomersial hanya untuk lapisan 2018 sampai 2025. Tulisan lama EOX menyebut layanan tile-nya untuk pemakaian nonkomersial, jadi sebelum dipakai tetap di luar uji coba, minta konfirmasi tertulis ke EOX atau ganti dengan orthophoto sendiri. Ketelitiannya 10 m per piksel: untuk konteks kawasan, bukan untuk melihat bangunan atau batas bidang.
