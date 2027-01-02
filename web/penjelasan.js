// =====================================================================
// LINTANG Portal v1.8.0 — penjelasan singkat saat mouse didekatkan ke tombol, menu, tab, isian, dan pilihan
// Menambah penjelasan: tulis "label|penjelasan" di daftar yang sesuai. Label tanpa tanda + dan tanpa angka dalam kurung.
// Urutan pencarian: atribut data-ket, aturan menurut fungsi tombol (KF18), lalu label (KT18, KI18).
// =====================================================================
const kunci18 = s => String(s || '').replace(/\s+/g, ' ').replace(/^[+＋‹←×▸▾\s]+/, '').replace(/[\s›→*:]+$/, '').replace(/\s*\([\d.,]+\)$/, '').trim().toLowerCase();
const baca18 = t => new Map(t.trim().split('\n').map(l => l.split('|')).filter(x => x[1]).flatMap(([k, v]) => k.split(';').map(a => [kunci18(a), v.trim()])));

// ---------- menu dan tab: kunci halaman ----------
const KM18 = new Map(`
beranda|Yang menunggu tindakan Anda hari ini.
cc|Keadaan semua job, tim, dan blok.
minta|Work Order yang masuk dan jadwalnya. Semua pemeriksaan dimulai dari sini.
job|Job berjalan, data kerjanya, dan laporan harian tim.
olah|Ruang job, QA/QC, terrain, dan alat hitung.
setuju|Semua keputusan yang menunggu, beserta checklistnya.
repo|Semua data menurut blok dan folder, versi, berita acara, dan laporan.
lahan|Regional, Kawasan, Blok, batas, dan titik kontrol.
desain|Masterplan, petak, dan gambar Engineering beserta sumbernya.
bangun|Volume, serah terima lahan, unit bangunan, dan as-built.
tim|Anggota, hak akses, wilayah kerja, alat, KPI, dan cuti.
standar|Data induk, kode titik, riwayat, dan kesehatan sistem.
home|Ringkasan hari ini: job berjalan, hal yang menunggu tindakan, dan kegiatan tim.
cc_overview|Ruang kendali: peta job aktif, peringatan, kesiapan tim, dan keputusan yang menunggu.
landbank3400|Data lahan menurut Regional, Kawasan, dan Blok: batas, bidang, jalan, sungai, tata guna, topo, dan lembar parameternya. Data baru masuk lewat Input data.
workorders|Permintaan pekerjaan yang masuk. Dari sini Work Order dijadikan job.
blok|Daftar blok beserta titik koordinat dan batasnya.
prjdata|Data tiap proyek dan batas lahannya.
peta|Peta batas proyek, blok, dan hasil pekerjaan.
layers|Lapisan peta yang diunggah: batas, masterplan, atau data lain.
board|Semua job berjalan menurut tahap, dan siapa yang mendapat giliran berikutnya.
assignments|Jadwal dan daftar job lapangan maupun studio.
jobs_field|Job pengukuran di lapangan.
jobs_studio|Lanjutan job setelah data ukur dikirim, dikerjakan Data Processing.
datakerja|Berkas rujukan untuk tiap job: batas area, gambar, dan spesifikasi.
harian|Kegiatan setiap anggota tim per hari.
reports|Laporan harian yang dikirim surveyor dan asisten dari lapangan.
usage|Riwayat alat yang dibawa keluar dan dikembalikan.
qfield|Paket peta untuk aplikasi QField dan pengembalian hasilnya.
room|Job yang datanya sudah tiba: mana yang siap ditinjau, mana yang berhenti, dan sebabnya. Pembacaan, QA/QC, dan permukaan berjalan sendiri.
handovers|Data yang dikirim PIC dan menunggu diterima atau diperiksa.
qaqc|Pemeriksaan mutu data ukur oleh server dan daftar temuannya.
kontrol18|Hasil pemeriksaan di HP PIC dibandingkan dengan pemeriksaan server.
lokal15|Memeriksa data ukur terhadap titik kontrol di laptop ini. Koordinat tidak dikirim ke server.
konversi15|Mengubah koordinat antar zona UTM dan lintang bujur.
terrain|Permukaan tanah (surface), kontur, dan model 3D dari data ukur.
analysis|Analisis permukaan: kemiringan, volume, dan perubahan.
masterplan|Membandingkan hasil ukur dengan masterplan.
preports|Laporan hasil pengolahan data per job.
dpdaily|Laporan kegiatan harian Data Processing.
jobs|Pekerjaan hitung yang sedang antre atau berjalan di server.
approvals|Semua yang menunggu persetujuan: job, laporan, dan berkas.
changes|Permintaan mengubah data yang perlu disetujui Section Head.
arsip|Hasil akhir yang sudah disetujui, tersusun per wilayah dan job.
deliverables|Produk serahan dan statusnya sampai Civil 3D.
ba14|Semua berita acara dan keadaannya: perlu diperiksa, menunggu tanda tangan, siap disahkan, atau berlaku.
rekap|Rekapitulasi job dan data untuk diunduh.
bulanan|Laporan bulanan siap cetak atau simpan sebagai PDF.
repo|Semua berkas yang tersimpan, dari data mentah sampai hasil.
team|Anggota tim per regional beserta tugasnya.
wilayah|Pembagian blok kepada PIC Surveyor dan Data Processing.
equipment|Daftar alat ukur: pemegang, kondisi, dan masa kalibrasi.
kpi|Skor tim dan skor Section Head. Hanya untuk Section Head dan Head of Masterplanning.
akses22|Peran dan izin tiap orang. Perubahannya langsung berlaku di Portal dan Android.
lama22|Memeriksa data ukur mentah, menyesuaikan kode titik, dan memasukkan data lama ke Repository.
cuti22|Catatan cuti dan kalender hari libur.
riwayat22|Siapa mengubah data dan siapa mengekspor koordinat.
mutu22|Hasil QA/QC dari HP dan dari server.
alat22|Daftar alat, status, kalibrasi dan pemakaiannya.
analisis22|Analisis spasial dan perbandingan dengan masterplan.
peta22|Peta proyek dan layer acuan.
libur|Hari libur yang dipakai untuk tenggat, peringatan dan KPI.
+ hari libur|Menambah hari libur, misalnya libur perusahaan.
berlakukan semua|Menghitung semua cuti bersama tahun ini sebagai hari libur.
leaves|Catatan cuti dan ketidakhadiran anggota tim.
data11|Memperbaiki data dasar: wilayah, blok, proyek, alat, dan personel.
titik15|Daftar BM, titik kontrol, dan titik cek.
dictionary|Kode titik baku yang dipakai saat mengukur.
users|Akun pengguna, peran, dan status aktifnya.
reference|Jenis job, klasifikasi, dan ketentuan kerja.
audit|Catatan siapa mengubah apa dan kapan.
sistem|Kondisi server, cadangan data, dan versi aplikasi tim.
flow|Urutan kerja dari permintaan sampai hasil, beserta jumlah job di tiap tahap.
ekspor20|Siapa mengeluarkan berkas berkoordinat, dari job mana, dan kapan.
projects|Daftar proyek survey dan progresnya.
cc_alerts|Hal yang menyimpang dan perlu ditangani, misalnya job terlambat.
ringkas3510|Luas, kendala, dan kelengkapan landbank tiap regional, serta banding antar-blok.
neraca3510|Pembagian luas kavling, jalan, dan fasilitas terhadap luas blok.
dampak3510|Pekerjaan yang masih memakai versi gambar lama.
bangun3500|Kemajuan konstruksi tiap blok dari semua modul, dihitung dari data yang sudah disahkan.
ruas3500|Kemajuan jalan dan jaringan menurut meter dan tahap.
aset3500|Daftar aset terbangun dan serah terimanya ke Estate.
kaitan3480|Mengikat unit ke petak dan as-built ke versi gambar.
beban3491|Prakiraan beban personel dan alat tiap tim untuk beberapa minggu ke depan.
triwulan3491|Indikator, pekerjaan, mutu, dan hasil selama tiga bulan, siap dicetak.
pimpinan3490|Delapan indikator divisi per tim terhadap target, beserta trennya.
cc_perf|Perbandingan hasil kerja antar tim dan waktu.
tanya27|Pertanyaan siap pakai tentang pekerjaan, titik kontrol, produktivitas, Work Order, dan alat. Untuk Section Head dan manajemen.
prakiraan26|Perkiraan selesai tiap job dan Work Order, potensi terlambat, dan produktivitas. Dihitung dari berkas ukur, hasil olah, dan laporan harian. Hanya untuk Section Head.
cc_field|Siapa yang sedang di lapangan dan apa yang dikerjakan hari ini.
cc_quality|Hasil QA/QC data dari semua tim.
cc_eng|Kemajuan data rekayasa dan produk Civil 3D.
cc_decision|Saran tindakan berdasarkan data yang ada.
cc_map|Peta seluruh proyek dan posisi tim.
cc_flow|Status semua pekerjaan saat ini.
cc_workflow|Kelancaran alur kerja antar tahap.`.trim().split('\n').map(l => l.split('|')));

// ---------- aturan menurut fungsi tombol ----------
const KF18 = [
  [/^woJob\(/, 'Membuat job dari Work Order ini. Judul, lokasi, dan tenggat terisi otomatis, lalu Anda memilih PIC dan timnya.'],
  [/^woClose\([^)]*'ditolak'/, 'Tidak melanjutkan Work Order ini. Alasan wajib ditulis, dan tidak ada job yang dibuat.'],
  [/^woClose\([^)]*'selesai'/, 'Menutup Work Order karena semua pekerjaannya sudah tuntas.'],
  [/^woForm\('/, 'Memperbaiki isi Work Order, misalnya judul, lokasi, atau tenggat.'],
  [/^woForm\(/, 'Mencatat permintaan pekerjaan baru. Job dibuat dari Work Order ini setelah disimpan.'],
  [/^woJobs\(/, 'Melihat job yang sudah dibuat dari Work Order ini.'],
  [/^decideUI\('job_proposal'[^)]*'approved'/, 'Menerima usulan job. Setelah itu job bisa dikerjakan PIC.'],
  [/^decideUI\('job_proposal'[^)]*'(returned|rejected)'/, 'Tidak menerima usulan job ini. Pengusul membaca alasan yang Anda tulis.'],
  [/^decideUI\('change_request'[^)]*'approved'/, 'Menyetujui perubahan. Data langsung diperbarui sesuai pengajuan.'],
  [/^decideUI\('change_request'[^)]*'(returned|rejected)'/, 'Menolak perubahan. Data tetap seperti semula, pengaju membaca alasannya.'],
  [/^decideUI\('assignment'[^)]*'approved'/, 'Menyatakan job selesai. Job ditutup dan pindah ke riwayat.'],
  [/^decideUI\('assignment'[^)]*'returned'/, 'Mengembalikan job kepada PIC untuk dilengkapi, disertai alasannya.'],
  [/^decideUI\([^)]*'validated'/, 'Menandai data sudah diperiksa dan benar, sebelum persetujuan akhir.'],
  [/^decideUI\([^)]*'approved'/, 'Menyetujui berkas atau laporan ini. Catatan boleh ditambahkan.'],
  [/^decideUI\([^)]*'(returned|rejected)'/, 'Mengembalikan ke pengirim untuk diperbaiki. Alasan wajib ditulis.'],
  [/^holdJob\([^)]*false/, 'Melanjutkan job yang sebelumnya ditahan.'], [/^holdJob\(/, 'Menghentikan job sementara, misalnya karena cuaca atau izin. Alasan ditulis.'],
  [/^(jobCardOpen|S\.pil)\(/, 'Membuka kartu job: tahap, tim, tenggat, dan riwayatnya.'], [/^roomGo\(/, 'Membuka Ruang job untuk job ini: data masuk, pemeriksaan, dan hasil.'], [/^roomBack\(/, 'Kembali ke daftar Ruang job.'],
  [/^kunci3450\(/, 'Memeriksa nama pihak dan catatan, lalu mengunci isinya supaya bisa ditandatangani.'], [/^buka3450\(/, 'Membuka isi yang sudah dikunci. Semua tanda tangan diulang.'], [/^sahkan3450\(/, 'Menyatakan berita acara ini berlaku. Isinya tidak bisa diubah lagi.'], [/^susun3450\(/, 'Menyusun berita acara dari hasil terbaru yang disetujui.'], [/^ttd3450\(/, 'Membuka bidang tanda tangan di layar ini.'], [/^pdf3450\(/, 'Mengunduh PDF dari isi yang tersimpan. Sebelum disahkan, lembarnya diberi tanda.'],
  [/^lepas3440\(/, 'Mengeluarkan berkas ini dari hitungan. Berkas dan titiknya tetap tersimpan.'], [/^pakai3440\(/, 'Memasukkan lagi berkas ini ke hitungan.'], [/^banding3440\(/, 'Menghitung ulang banding dengan versi acuan yang berlaku sekarang. Hasil lama tetap tersimpan.'], [/^opname3440\(/, 'Membuka formulir opname di menu Konstruksi dengan permukaan dan tanggal dari job ini.'], [/^serah3440\(/, 'Membuka penilaian lahan di menu Konstruksi dengan permukaan, tanggal, dan batas dari job ini.'],
  [/^setuju342\(/, 'Menyatakan data dari PIC boleh dipakai. Kirimannya tercatat diterima dan pekerjaan PIC selesai.'], [/^kembali342\(/, 'Mengembalikan kiriman ke PIC. Sebabnya sudah terisi dan bisa diubah.'], [/^ulang342\(/, 'Menjalankan lagi pembacaan, QA/QC, atau permukaan. Berkas mentah dan hasil lama tetap tersimpan.'], [/^jeda342\(true/, 'Data baru di job ini tidak diproses otomatis sampai dilanjutkan.'], [/^jeda342\(/, 'Menjalankan lagi jalur otomatis job ini.'], [/^manual342\(/, 'Membaca titik dan menjalankan QA/QC dari browser ini, tanpa menunggu mesin olah.'], [/^acuanPilih3430\(/, 'Memilih desain yang menjadi pembanding job ini. Pilihan ini dipakai juga untuk kiriman berikutnya.'], [/^pilih3421\(/, 'Melihat titik yang menempati tempat yang sama, lalu memilih mana yang dipakai. Data mentah tidak berubah.'], [/^riwayat342\(/, 'Melihat kapan jalur ini pernah dijalankan dan hasilnya.'],
  [/^projectDetail\(/, 'Membuka rincian proyek ini.'], [/^petaKe\(/, 'Mengarahkan peta ke proyek ini.'], [/^showLayer\(/, 'Menampilkan lapisan ini di peta.'],
  [/^(dl|ambil13|foto83)\(/, 'Mengunduh atau membuka berkas ini.'], [/^acceptJob\(/, 'Menyatakan job diterima dan akan dikerjakan.'],
  [/^submitJob\(/, 'Mengajukan job selesai ke Section Head untuk ditutup.'], [/^S\._qaRun/, 'Menampilkan temuan QA/QC untuk berkas ini.'],
  [/^hoForm\(/, 'Mengirim data ukur dan dokumentasi ke Data Processing.'], [/^hoReceive\(/, 'Menyatakan data diterima. Pemeriksaan dan pengolahan bisa dimulai.'], [/^hoReturn\(/, 'Mengembalikan data ke PIC karena ada yang kurang. Tulis apa yang harus diperbaiki.'],
  [/^ajukan21\([^)]*studio/, 'Mengajukan job untuk Data Processing tanpa pengukuran. Terbit setelah disetujui Section Head.'], [/^ajukan21\(/, 'Mengajukan job pengukuran di wilayah Anda. Terbit setelah disetujui Section Head.'], [/^ubah21\(/, 'Membuka isi usulan untuk diperiksa atau diperbaiki.'], [/^tarik21\(/, 'Membatalkan usulan yang belum diputuskan.'], [/^decideUI\('usulan_job'[^)]*'approved'/, 'Menerbitkan job dari usulan ini. PIC langsung diberi tahu.'], [/^decideUI\('usulan_job'/, 'Mengembalikan usulan. Pengusul membaca alasan yang Anda tulis dan bisa memperbaikinya.'], [/^lihat21\(/, 'Melihat siapa yang sudah dan belum memakai versi terakhir.'], [/^ajak21\(/, 'Menyalin pesan berisi tautan unduh untuk dikirim lewat WA atau email.'],
  [/^proposeForm\(/, 'Mengusulkan job baru. Job berjalan setelah disetujui Section Head.'], [/^assignForm\(null[^)]*studio/, 'Membuat job yang langsung dikerjakan Data Processing, tanpa pengukuran.'], [/^assignForm\(('|")/, 'Mengubah isi job: PIC, tim, jadwal, atau uraian.'], [/^assignForm\(/, 'Menerbitkan job pengukuran baru: pilih blok, PIC, tim, dan jadwalnya.'],
  [/^jobUji\([^)]*studio/, 'Membuat job uji tanpa pengukuran di Wilayah Uji. Tidak memengaruhi data tim.'], [/^jobUji\(/, 'Membuat job uji di Wilayah Uji. Tidak memengaruhi data tim.'],
  [/^rotateForm\(/, 'Mengganti PIC atau anggota tim di tengah pekerjaan. Alasannya dicatat.'], [/^rotHist\(/, 'Melihat pergantian PIC dan tim pada job ini.'], [/^(deptJob|jobLog)\(/, 'Melihat catatan proses di server, berguna bila ada yang gagal.'],
  [/^alertHist\(/, 'Melihat siapa saja yang sudah menangani peringatan ini.'], [/^calUbah52\(/, 'Memperbaiki tanggal, lembaga, nomor, atau berkas sertifikat ini.'], [/^calHapus52\(/, 'Menghapus catatan kalibrasi ini untuk seterusnya. Tercatat di Riwayat.'], [/^calHist\(/, 'Melihat riwayat kalibrasi alat ini.'], [/^riwayat11\(/, 'Melihat perubahan yang pernah dilakukan pada data ini.'],
  [/^(calForm)\(/, 'Mencatat hasil kalibrasi: tanggal, masa berlaku, dan sertifikat.'], [/^eqOut\(/, 'Mencatat alat dibawa keluar: siapa pemakainya dan untuk job apa.'], [/^stat11\([^)]*,\s*(1|true)\)/, 'Mencatat alat sudah kembali beserta kondisinya.'], [/^stat11\(/, 'Mengubah keadaan alat, misalnya rusak, diperbaiki, atau dikalibrasi.'], [/^moveEq\(/, 'Memindahkan alat ke tim lain beserta penanggung jawabnya.'],
  [/^eqEdit\((null|\)|undefined)/, 'Mendaftarkan alat ukur baru.'], [/^eqEdit\(/, 'Memperbaiki data alat ini.'], [/^psEdit\((null|\)|undefined)/, 'Mendaftarkan anggota tim baru di register personel.'], [/^psEdit\(/, 'Memperbaiki data anggota ini.'], [/^swEdit\((null|\)|undefined)/, 'Mendaftarkan lisensi software. Kunci lisensi tidak disimpan di sini.'], [/^swEdit\(/, 'Memperbaiki data lisensi ini.'],
  [/^blokForm\((null|\)|undefined)/, 'Menambah blok baru ke wilayah kerja.'], [/^blokForm\(/, 'Mengubah nama, kode, jenis, atau pembagian blok ini.'], [/^wkMulti\(/, 'Memilih asisten untuk blok ini.'], [/^wkMerge\(/, 'Menggabungkan blok ini ke blok baku. Job yang memakainya ikut dipindahkan.'], [/^wkArea\(/, 'Mengisi PIC dan Data Processing untuk semua blok di kawasan ini sekaligus.'],
  [/^leaveForm\((null|\)|undefined)/, 'Mencatat cuti atau ketidakhadiran anggota tim.'], [/^leaveForm\(/, 'Memperbaiki catatan ketidakhadiran ini.'], [/^leaveDel\(/, 'Menghapus catatan ketidakhadiran ini.'],
  [/^dictForm\((null|\)|undefined)/, 'Menambah kode titik baru ke kamus.'], [/^dictForm\(/, 'Memperbaiki kode titik ini.'], [/^aliasForm\(/, 'Menyamakan kode yang biasa ditulis di lapangan dengan kode baku.'], [/^sowEdit\(/, 'Mengatur lingkup kerja: siapa yang mengerjakan dan seberapa sering.'], [/^jtEdit\(/, 'Mengatur jenis job: lama kerja bawaan dan data yang harus dikirim.'], [/^locEdit\((null|\)|undefined)/, 'Menambah lokasi baru.'], [/^locEdit\(/, 'Memperbaiki data lokasi ini.'],
  [/^titikForm15\((null|\)|undefined)/, 'Menambah BM, titik kontrol, atau titik cek satu per satu.'], [/^titikForm15\(/, 'Memperbaiki data titik ini.'], [/^hapusTitik15\(/, 'Titik di laptop dihapus. Titik di server dinonaktifkan dan tidak tampil lagi di HP PIC.'], [/^rinci16\(/, 'Melihat rincian titik: koordinat, foto, dan riwayatnya.'],
  [/^batasForm\(|^batasBlok1\(/, 'Mengunggah garis batas dari KML, DXF, atau SHP.'], [/^titikForm1\(/, 'Mengisi titik banyak blok sekaligus dari KML atau CSV.'], [/^unggah13\([^)]*true/, 'Mengunggah versi baru. Versi lama tetap tersimpan.'], [/^unggah13\(/, 'Mengunggah berkas rujukan ini untuk job.'], [/^lepas13\(/, 'Melepas berkas dari data kerja. Berkasnya tetap tersimpan sebagai versi lama.'], [/^hasil13\(/, 'Mengunggah berkas hasil yang diminta untuk job ini.'],
  [/^permintaan16\(/, 'Membuka permintaan divisi lain untuk dilihat atau dijadikan Work Order.'], [/^balas16\([^)]*'ditolak'/, 'Tidak menerima permintaan. Alasan Anda terbaca oleh peminta di halaman permintaan.'], [/^balas16\(/, 'Menanyakan hal yang belum jelas. Catatan terbaca oleh peminta di halaman permintaan.'],
  [/^tautan16\([^)]*p_ganti/, 'Membuat tautan baru. Tautan lama langsung tidak berlaku.'], [/^tautan16\([^)]*true/, 'Membuka kembali tautan supaya divisi lain bisa mengirim permintaan.'], [/^tautan16\(/, 'Menutup tautan. Divisi lain tidak bisa mengirim permintaan sampai dibuka lagi.'],
  [/^kunci17\(/, 'Bila aktif, aplikasi Android versi lama hanya bisa dipakai untuk mengunduh pembaruan.'], [/^izin15\(/, 'Mencatat bahwa IT mengizinkan koordinat disimpan di server. Selama belum ada izin, koordinat tetap di laptop.'],
  [/^toggleTheme\(|^tema13\(/, 'Mengganti tampilan antara terang dan gelap.'], [/^gantiBahasa\(|gantiBahasa\('id'\)/, 'Mengganti bahasa tampilan.'], [/^laci7\(/, 'Membuka daftar menu lengkap.'], [/^kecil13\(/, 'Menyempitkan atau melebarkan menu di sisi kiri.'], [/^bellOpen\(/, 'Membuka notifikasi terbaru Anda.'], [/^layar83\(/, 'Menampilkan ruang kendali satu layar penuh, atau keluar darinya.'], [/^dasar83\(/, 'Mengganti latar peta antara citra satelit dan peta gelap.'],
  [/^chatP81\(/, 'Membuka percakapan dengan anggota tim.'], [/^(tutup81)\(/, 'Menutup jendela ini.'], [/^chatJob82\(|chatJob82\(/, 'Membuka percakapan dengan PIC tentang job ini.'], [/^panduanP81\(/, 'Membuka panduan penggunaan sesuai peran.'], [/^undanganP81\(/, 'Menampilkan teks undangan dan tautan APK terbaru untuk tim.'],
  [/^(lepas12|lepasBlok32)\(/, 'Kembali ke daftar semua yang ada di peta.'], [/^saring12\(/, 'Menampilkan atau menyembunyikan job dengan status ini di peta.'], [/^wilayah12\(|S\.dR=/, 'Menampilkan data tim ini saja. Pilih Semua untuk seluruh wilayah.'], [/^dekat32\(/, 'Mendekatkan peta ke wilayah tim ini.'], [/^pilihJob12\(|pilihJob12\(/, 'Menunjukkan job ini di peta beserta rinciannya.'], [/^tuju(83|Job9)\(/, 'Mengarahkan peta ke tempat ini.'],
  [/^buka12\('job'/, 'Daftar job aktif beserta status dan progresnya.'], [/^buka12\('blok'/, 'Daftar blok dan titiknya di peta.'], [/^buka12\('ingat'/, 'Peringatan yang masih aktif dan mutu kiriman data.'], [/^buka12\('tim'/, 'Siapa yang sedang mengukur dan keadaan alat tiap tim.'], [/^buka12\('putus'/, 'Hal yang menunggu keputusan atau tindakan Anda.'], [/^buka12\('log'/, 'Kegiatan terakhir dari semua tim.'],
  [/^alertAct\([^)]*'(ack|acknowledge)/, 'Menandai bahwa Anda sedang menangani peringatan ini.'], [/^alertAct\([^)]*'escalat/, 'Meneruskan peringatan ke atasan supaya segera ditangani.'], [/^alertAct\([^)]*'comment/, 'Menulis catatan pada peringatan ini.'], [/^alertAct\([^)]*'resol/, 'Menutup peringatan karena masalahnya sudah beres.'],
  [/^jobAct\([^)]*(retry|ulang)/, 'Menjalankan ulang proses yang gagal.'], [/^jobAct\([^)]*(cancel|batal)/, 'Membatalkan proses yang masih antre.'], [/^delivSubmit\(/, 'Mengajukan produk ini untuk disetujui.'], [/^msDone\(/, 'Menandai tonggak ini sudah tercapai.'],
  [/^S\.us11/, 'Menyaring daftar menurut keadaan ini.'], [/^S\.hr9=/, 'Berpindah ke tanggal ini.'], [/^A9\.f/, 'Menyaring Repository menurut pilihan ini.'], [/^S\.d11/, 'Membuka bagian data ini untuk diperbaiki.'], [/^S\._dk/, 'Menyaring kamus kode menurut kelompok ini.'], [/^S\._tmR/, 'Menampilkan anggota dan alat tim ini.'], [/^ubah11\(\)/, 'Menambah data baru di bagian ini.'], [/^ubah11\(/, 'Memperbaiki data ini.'], [/^hapus11\(/, 'Menghapus data ini. Data yang masih dipakai tidak bisa dihapus.'],
  [/^L1\.q=.*L1\.z=/, 'Menampilkan blok di zona UTM ini.'], [/^L1\.z=/, 'Menyaring blok menurut zona UTM.'],
  [/^taruh1\(/, 'Memakai lokasi yang dikirim tim sebagai titik blok.'], [/^simpan1\(/, 'Menyimpan titik ini sebagai letak blok.'], [/^isu13\(/, 'Menulis tanggapan atas isu yang dilaporkan dari lapangan.'], [/^zona14\(/, 'Memakai zona UTM sebelah untuk blok ini. Alasan perlu ditulis.'], [/^tutupUji\(/, 'Menutup atau membuka kembali akun khusus uji coba.'], [/^resetUji\(|^resetPw\(/, 'Membuat kata sandi baru. Kata sandi lama langsung tidak berlaku.'],
  [/^dJobs\(/, 'Menampilkan daftar job yang dihitung di angka ini.'], [/^lihat15\(/, 'Menunjukkan titik ini di denah.'],
  [/^dk13\(/, 'Membuka data kerja job: batas area, gambar, dan spesifikasi.'], [/^dispute13\(/, 'Membandingkan luas batas rujukan dengan luas hasil ukur.'], [/^lembar16\(/, 'Mencetak lembar deskripsi titik beserta fotonya.'], [/^stiker14\(/, 'Mencetak stiker QR untuk ditempel di alat.'], [/^tarikBa14\(/, 'Menyatakan berita acara tidak berlaku lagi. Pemindaian berikutnya menampilkan status itu.'], [/^cekBa14\(/, 'Memeriksa apakah kode berita acara ini asli dan masih berlaku.'],
  [/^S\.rf\.s=/, 'Menyaring daftar job menurut keadaan ini.'], [/^S\.bl14/, 'Menampilkan laporan untuk bulan yang dipilih.'], [/^A9\.|^S\.b\.f/, 'Menyaring daftar menurut pilihan ini.']];

// ---------- tombol menurut label ----------
const KT18 = baca18(`
batal|Menutup formulir tanpa menyimpan.
tutup;selesai dilihat|Menutup jendela ini.
simpan|Menyimpan isian ini.
simpan ke server|Menyimpan titik ini ke server supaya bisa dipakai tim.
simpan di laptop ini|Menyimpan titik hanya di laptop ini. Koordinat tidak dikirim ke server.
keluar|Keluar dari akun Anda di perangkat ini.
masuk|Masuk memakai email dan kata sandi LINTANG.
ganti kata sandi|Mengganti kata sandi akun Anda.
command center;ruang kendali;buka command center|Membuka ruang kendali: peta job aktif, peringatan, dan kesiapan tim.
geospatial portal|Membuka Portal untuk mengelola data dan pekerjaan.
akun;akun baru|Membuat akun baru untuk anggota tim dan menentukan perannya.
anggota|Menambah anggota ke proyek ini.
personel|Mendaftarkan anggota tim baru di register personel.
alat|Mendaftarkan alat ukur baru.
lisensi|Mendaftarkan lisensi software. Kunci lisensi tidak disimpan di sini.
blok|Menambah blok baru ke wilayah kerja.
kawasan|Menambah kawasan baru, tempat blok dikelompokkan.
lokasi|Menambah lokasi baru.
proyek baru|Mendaftarkan proyek survey baru.
work order|Mencatat permintaan pekerjaan baru. Job dibuat dari Work Order ini setelah disimpan.
job lapangan|Menerbitkan job pengukuran baru: pilih blok, PIC, tim, dan jadwalnya.
job studio|Membuat job yang langsung dikerjakan Data Processing, tanpa pengukuran.
tanpa pengukuran lapangan|Membuat job yang langsung dikerjakan Data Processing, tanpa pengukuran.
usulkan job;usulkan tanpa pengukuran lapangan|Mengusulkan job baru. Job berjalan setelah disetujui Section Head.
terbitkan job di sini|Menerbitkan job baru dengan blok ini sudah terpilih.
penugasan baru;terbitkan job;terbitkan|Menerbitkan job dan memberi tahu PIC yang dipilih.
laporan harian|Menulis laporan kegiatan Anda hari ini.
tambah kegiatan|Menambah satu kegiatan ke laporan hari ini.
kirim data;kirim data ke data processing|Mengirim data ukur dan dokumentasi ke Data Processing.
unggah data survey|Mengunggah data langsung, misalnya data vendor atau arsip lama. Data dari job sebaiknya dikirim lewat aplikasi Android.
unggah & impor layer|Mengunggah lapisan peta dari SHP, KML, GeoJSON, GPKG, atau DXF.
unggah grid geoid / referensi|Mengunggah grid geoid untuk mengubah tinggi elipsoid menjadi tinggi ortometrik.
unggah hasil qfield|Mengunggah paket yang sudah diisi di QField.
unggah titik (kml, csv)|Mengisi titik banyak blok sekaligus dari KML atau CSV.
aktifkan penghapusan|Mulai membuang catatan yang lewat masa simpan setiap Minggu malam. Berkas ukur, foto, dan hasil tidak tersentuh.
kembali ke hanya menghitung|Menghentikan penghapusan. Retensi kembali hanya menghitung.
ubah masa simpan|Membuka daftar masa simpan tiap jenis catatan.
unggah dari berkas (kml, shp, dxf, landxml)|Mengunggah batas banyak blok sekaligus dari KML, SHP, DXF, GeoJSON, atau LandXML. Hasilnya draf.
unggah batas (kml, dxf, shp);unggah batas proyek (kml, dxf, shp);unggah batas;ganti batas|Mengunggah garis batas dari KML, DXF, atau SHP.
buka csv;buka csv titik|Membaca daftar titik dari berkas CSV. Titik diperiksa dulu sebelum disimpan.
impor excel|Membaca pembagian wilayah kerja dari berkas Excel.
tambah|Menambah data baru di bagian ini.
kode|Menambah kode titik baru ke kamus.
kode setara|Menyamakan kode yang biasa ditulis di lapangan dengan kode baku.
titik|Menambah BM, titik kontrol, atau titik cek satu per satu.
tonggak|Menambah tahap penting beserta tanggal targetnya.
foto|Menambah foto titik ini.
instruksi langsung ke asisten|Mengirim tugas singkat ke asisten, tanpa membuat job.
catat ketidakhadiran|Mencatat cuti atau ketidakhadiran anggota tim.
produk serahan|Mencatat produk yang akan diserahkan.
pekerjaan baru|Menjalankan perhitungan baru di server.
bangun surface;surface|Membuat permukaan tanah dan kontur dari titik ukur.
baca titik|Membaca titik dari berkas mentah menjadi dataset yang bisa diolah.
transformasi|Mengubah sistem koordinat atau tinggi suatu berkas.
volume / perubahan|Menghitung galian, timbunan, atau perubahan antara dua permukaan.
model 3d|Melihat permukaan tanah dalam bentuk tiga dimensi.
peta selisih|Menampilkan beda tinggi dua permukaan di peta.
sembunyikan|Menghilangkan peta selisih dari tampilan.
tampilkan|Menampilkan hasil ini.
lihat|Menampilkan rinciannya.
jalankan analisis;analisis|Membuka atau menjalankan analisis data ini.
impor civil 3d;impor hasil desain civil 3d|Mengambil hasil desain dari Civil 3D (LandXML atau DXF) ke LINTANG.
paket civil 3d;kirim paket ke civil 3d|Menyiapkan berkas yang siap dibuka di Civil 3D.
impor layer|Mengambil lapisan peta dari berkas yang sudah diunggah.
buat paket qfield|Membuat paket peta dan formulir untuk dibuka di QField.
csv pnezd|Mengunduh titik dengan urutan P,N,E,Z,D untuk Civil 3D.
qa/qc|Memeriksa mutu berkas ini di server.
buat hasil olah|Membuat versi rapi dari data mentah. Berkas aslinya tidak berubah.
validasi;validasi surface|Menandai data sudah diperiksa dan benar, sebelum persetujuan akhir.
setujui|Menyetujui pengajuan ini. Catatan boleh ditambahkan.
setujui job|Menerima usulan job. Setelah itu job bisa dikerjakan PIC.
setujui selesai|Menyatakan job selesai. Job ditutup dan pindah ke riwayat.
setujui data;setujui data rekayasa|Menyatakan data layak dipakai untuk langkah berikutnya.
kembalikan|Mengembalikan ke pengirim untuk diperbaiki. Alasan wajib ditulis.
tolak|Tidak menerima pengajuan ini. Alasannya terbaca oleh pengaju.
lepas dengan alasan|Mengizinkan data dipakai walau tidak lolos QA/QC. Hanya Section Head, dan alasannya dicatat.
terima|Menyatakan data diterima. Pemeriksaan dan pengolahan bisa dimulai.
terima job|Menyatakan job diterima dan akan dikerjakan.
ajukan|Mengajukan untuk disetujui.
ajukan selesai|Mengajukan job selesai ke Section Head untuk ditutup.
publikasikan|Memasukkan hasil yang sudah disetujui ke Repository.
job mulai|Menandai pekerjaan dimulai. Waktu mulai langsung tercatat.
job selesai|Menandai pekerjaan selesai dan mencatat waktunya.
perbarui status|Mengisi progres terakhir dan perkiraan selesai.
lapor progres|Mencatat kemajuan pekerjaan ini.
rotasi|Mengganti PIC atau anggota tim di tengah pekerjaan. Alasannya dicatat.
hold;tahan|Menghentikan job sementara, misalnya karena cuaca atau izin. Alasan ditulis.
lanjutkan|Melanjutkan job yang sebelumnya ditahan.
ubah;edit|Memperbaiki data ini.
ubah status;status|Mengubah keadaan data ini.
ubah klasifikasi / tenggat|Memperbaiki klasifikasi atau tenggat sebelum usulan disetujui.
hapus|Menghapus data ini. Anda diminta memastikan dulu.
nonaktifkan titik|Titik disimpan, tetapi tidak tampil lagi di HP PIC.
hapus dari laptop ini|Menghapus titik dari laptop ini saja.
riwayat;riwayat perubahan|Melihat perubahan yang pernah terjadi.
log|Melihat catatan proses di server, berguna bila ada yang gagal.
unduh|Mengunduh berkas ini.
unduh csv|Mengunduh daftar ini sebagai CSV.
unduh excel|Mengunduh daftar ini sebagai Excel.
unduh zip|Mengunduh semua berkas dalam satu ZIP.
unduh csv untuk controller|Mengunduh kode titik untuk dimasukkan ke controller alat ukur.
unduh daftar blok (csv)|Mengunduh daftar blok sebagai contoh untuk diisi koordinatnya.
unduh folder job (zip)|Mengunduh semua berkas job ini dalam satu ZIP.
unduh paket lapangan|Mengunduh titik kontrol untuk dibawa ke lapangan.
unduh bentuk lain|Mengunduh titik sebagai KML, CSV Civil 3D, atau contoh kosong.
unduh aplikasi android|Mengunduh APK terbaru untuk HP Android.
ekspor csv (format register)|Mengunduh daftar sesuai format register instrumen.
ekspor csv (untuk laporan kpi ke hrbp)|Mengunduh nilai KPI untuk dilaporkan ke HRBP.
cetak / simpan pdf;cetak atau simpan pdf|Membuka jendela cetak. Pilih Simpan sebagai PDF bila tidak dicetak.
cetak deskripsi|Mencetak lembar deskripsi titik beserta fotonya.
cetak stiker qr|Mencetak stiker QR untuk ditempel di alat.
salin;salin teks;salin ringkasan|Menyalin teks untuk ditempel di pesan atau email.
salin tautan|Menyalin tautan permintaan untuk dikirim ke divisi lain.
atur tautan|Membuka, menutup, atau mengganti tautan permintaan.
buka halamannya|Melihat halaman permintaan seperti yang dilihat divisi lain.
rapikan|Melengkapi permintaan divisi lain, lalu menjadikannya Work Order.
jadikan work order|Membuat Work Order dari permintaan ini. Setelah itu job bisa diterbitkan.
minta keterangan|Menanyakan hal yang belum jelas. Catatan terbaca oleh peminta di halaman permintaan.
tidak diterima|Tidak menerima permintaan ini. Alasan terbaca oleh peminta.
buat job|Membuat job dari Work Order ini. Judul, lokasi, dan tenggat terisi otomatis, lalu Anda memilih PIC dan timnya.
tetapkan tim|Memilih PIC, asisten, dan Data Processing.
tetapkan sekaligus|Mengisi PIC dan Data Processing untuk semua blok di kawasan ini sekaligus.
gabungkan|Menggabungkan blok ini ke blok baku. Job yang memakainya ikut dipindahkan.
jadikan blok|Menjadikan nama lokasi ini blok baku di wilayah kerja.
kembali ke bawaan|Mengembalikan lingkup kerja ke bawaan perannya.
atur|Mengatur peran dan status akun ini.
atur ulang kata sandi;kata sandi baru|Membuat kata sandi baru. Kata sandi lama langsung tidak berlaku.
atur batas peringatan|Menentukan kapan peringatan muncul, misalnya berapa hari sebelum tenggat.
atur target kpi|Menentukan target dan bobot KPI.
jalankan pemindaian sekarang|Memeriksa semua job sekarang, tanpa menunggu jadwal otomatis.
ingatkan|Mengirim notifikasi pengingat ke orang yang belum memperbarui aplikasi.
ingatkan yang belum memperbarui|Mengirim notifikasi ke semua yang masih memakai aplikasi versi lama.
tangani|Menandai bahwa Anda sedang menangani peringatan ini.
eskalasi|Meneruskan peringatan ke atasan supaya segera ditangani.
komentar|Menulis catatan pada peringatan ini.
selesai|Menandai ini sudah tuntas.
kalibrasi;catat hasil kalibrasi|Mencatat hasil kalibrasi: tanggal, masa berlaku, dan sertifikat.
catat keluar|Mencatat alat dibawa keluar: siapa pemakainya dan untuk job apa.
catat kembali|Mencatat alat sudah kembali beserta kondisinya.
pindah;pindahkan alat|Memindahkan alat ke tim lain beserta penanggung jawabnya.
sudah dicatat|Menutup jendela. Kata sandi tidak ditampilkan lagi setelah ini.
buka papan job;papan job|Membuka semua job menurut tahapnya.
buka ruang olah;ruang olah|Membuka Ruang Olah: data masuk, pemeriksaan, dan hasil.
buka kartu job;kartu job;kartu job dan riwayat|Membuka kartu job: tahap, tim, tenggat, dan riwayatnya.
chat pic;chat pic job ini|Membuka percakapan dengan PIC job ini.
kirim|Mengirim yang sudah Anda tulis.
data kerja|Membuka data kerja job: batas area, gambar, dan spesifikasi.
lengkapi|Mengisi data yang belum ada.
isi|Mengisi bagian ini.
dari repository|Mencari berkas yang sudah ada, tanpa mengunggah ulang.
pakai|Memakai berkas ini sebagai data kerja job.
lepas|Melepas berkas ini. Berkas aslinya tetap tersimpan.
ganti versi|Mengunggah versi baru. Versi lama tetap tersimpan.
unggah|Mengunggah berkas yang diminta.
hitung;hitung ulang|Menghitung selisih luas batas rujukan dengan hasil ukur.
perbarui|Memperbarui data ini dari hasil terakhir.
konversikan|Mengubah koordinat yang Anda isi ke sistem tujuan.
periksa|Menjalankan pemeriksaan pada isian ini.
periksa kode|Memeriksa apakah kode berita acara ini asli dan masih berlaku.
simpan jumlah dan hasil|Menyimpan ringkasan pemeriksaan ke job. Koordinatnya tidak ikut dikirim.
simpan batas|Menyimpan garis batas yang Anda gambar.
simpan titik|Menyimpan titik ini sebagai letak blok.
titik ini sudah benar|Memastikan letak perkiraan blok ini memang benar.
pakai titik kiriman lokasi|Memakai lokasi yang dikirim tim sebagai titik blok.
pakai zona lain|Memakai zona UTM sebelah untuk blok ini. Alasan perlu ditulis.
posisi saya|Mengarahkan peta ke lokasi Anda sekarang.
posisi terakhir tim|Menampilkan lokasi terakhir yang dikirim anggota tim.
layar penuh;keluar layar penuh|Menampilkan ruang kendali satu layar penuh, atau keluar darinya.
rincian;rincian kpi|Melihat rinciannya.
semua zona|Menampilkan blok dari semua zona UTM.
semua wilayah;semua;semua tim|Menampilkan data semua wilayah.
giliran saya|Hanya job yang menunggu tindakan Anda.
notifikasi|Membuka notifikasi terbaru Anda.
panduan penggunaan|Membuka panduan penggunaan sesuai peran.
undangan dan apk terbaru|Menampilkan teks undangan dan tautan APK terbaru untuk tim.
kosongkan data uji|Menghapus semua data di Wilayah Uji. Data tim tidak tersentuh.
buat akun|Membuat akun khusus uji coba.
tanggapi|Menulis tanggapan atas isu yang dilaporkan dari lapangan.
eg|Tampilkan atau pilih permukaan tanah asli.
lainnya|Membuka pilihan lain.
menu|Membuka daftar menu lengkap.
i|Menampilkan atau menyembunyikan penjelasan halaman ini.
titik terkini|Menampilkan titik yang baru dikirim dari lapangan.
lanjut|Melanjutkan ke langkah berikutnya.
baca berkas|Membaca isi berkas dan memeriksanya sebelum disimpan.
buat lembar stiker|Menyiapkan lembar stiker QR yang siap dicetak.
ganti|Mengganti dengan pilihan yang baru.
jalankan;proses|Menjalankan perhitungan di server.
kirim instruksi;kirim ke asisten|Mengirim tugas ini ke asisten yang dipilih.
kirim ke pic|Mengembalikan ke PIC beserta catatan Anda.
kirim ke section head|Mengirim laporan ini untuk ditinjau Section Head.
kirim status|Menyimpan progres terakhir job ini.
pindahkan|Memindahkan alat ke tim yang dipilih.
simpan kalibrasi|Menyimpan hasil kalibrasi alat ini.
tahan job|Menghentikan job sementara beserta alasannya.
tarik|Menyatakan berita acara ini tidak berlaku lagi.
terapkan;tetapkan|Menyimpan pembagian ini.
mode gelap;mode terang|Mengganti tampilan antara terang dan gelap.
militer|Tampilan gelap bergaya ruang kendali.
putih|Tampilan terang dengan latar putih.
bahasa indonesia|Menampilkan LINTANG dalam bahasa Indonesia.
english|Menampilkan LINTANG dalam bahasa Inggris.
buka lgip field|Membuka aplikasi lapangan versi web.
ke tahap berikutnya|Memindahkan job ke tahap berikutnya.
alat ukur|Daftar alat ukur di register.
lisensi software|Daftar lisensi software dan masa berlakunya.
ringkasan per tim|Jumlah alat, lisensi, dan personel tiap tim.
tampilkan semua|Menampilkan seluruh daftar.
ringkas|Menampilkan daftar singkat saja.
citra satelit|Memakai foto satelit sebagai latar peta.
peta gelap|Memakai peta gelap sebagai latar.
perlu tindakan|Hanya yang menunggu tindakan.
sudah diproses|Permintaan yang sudah dijadikan Work Order atau tidak diterima.
sebelumnya|Mundur satu langkah.
berikutnya|Maju satu langkah.`);

// ---------- isian formulir menurut label ----------
const KI18 = baca18(`
kerapatan titik;kerapatan titik (m)|Jarak grid titik ukur yang diminta. Bagian yang lebih renggang ditandai celah data di HP.
rentang waktu|Memilih berapa hari ke belakang yang ditampilkan.
cara ekspor|Menyaring menurut cara berkas dikeluarkan.
email kantor;email untuk masuk|Alamat email yang dipakai untuk masuk ke LINTANG.
kata sandi|Kata sandi akun LINTANG Anda.
kata sandi baru|Kata sandi pengganti. Pakai yang tidak dipakai di tempat lain.
ulangi kata sandi baru|Tulis sekali lagi supaya tidak salah ketik.
peran|Menentukan menu dan data yang bisa dibuka orang ini.
akun aktif|Bila dimatikan, orang ini tidak bisa masuk.
akun lgip|Akun yang dipakai orang ini untuk masuk.
nama lengkap;nama|Nama yang tampil di job dan laporan.
nik (hanya terlihat section head / head)|Nomor induk karyawan. Hanya terlihat Section Head dan Head.
jabatan|Jabatan resmi di perusahaan.
spesialisasi|Keahlian utama, misalnya topografi atau GNSS.
atasan|Orang yang menjadi atasan langsung.
entitas|Badan usaha tempat orang ini terdaftar.
regional;tim;tim regional;wilayah kerja|Tim yang menangani: Karawaci, Cikarang, atau Makassar.
tim tujuan|Tim yang akan menerima alat ini.
kawasan|Kelompok wilayah tempat blok berada.
nama kawasan;nama kawasan baru|Nama kawasan seperti yang dipakai sehari-hari.
kode (boleh kosong);kode, boleh kosong;kode kawasan baru|Singkatan 2 sampai 8 huruf atau angka. Dibuat otomatis bila kosong.
kode (2–8 huruf/angka)|Singkatan yang dipakai dalam kode job dan nama berkas.
blok;blok di wilayah kerja;blok / proyek di wilayah kerja tim;blok (pilih dari daftar, atau ketik bila baru);blok (boleh kosong);blok tujuan|Blok tempat pekerjaan. PIC dan zona UTM mengikuti blok ini.
nama blok / proyek;nama blok / proyek baru|Nama blok seperti di wilayah kerja.
hanya blok yang belum terisi|Blok yang sudah punya PIC tidak diubah.
hanya yang belum lengkap|Hanya blok yang belum punya PIC atau Data Processing.
proyek;proyek (bila sudah ada);proyek terkait;proyek (daftar wilayah kerja);proyek tujuan;nama proyek baru|Proyek yang menaungi pekerjaan atau berkas ini.
kode proyek|Kode singkat proyek, dipakai di nama berkas.
nama proyek|Nama lengkap proyek.
jenis survey|Jenis pekerjaan ukur di proyek ini.
kode landbank|Kode lahan di database landbank, bila ada.
tujuan|Untuk apa pekerjaan ini dilakukan.
lingkup pekerjaan;lingkup kerja;uraian / lingkup|Apa saja yang dikerjakan dan batasannya.
lingkup kerja (kosong = otomatis dari jenis)|Kosongkan bila mengikuti jenis pekerjaannya.
crs horizontal;sistem koordinat;sistem koordinat berkas;sistem koordinat data ukur;epsg sumber;epsg sumber koordinat;epsg zona utm (tampilan peta);zona|Sistem koordinat yang dipakai, misalnya UTM 48S untuk Jakarta dan Tangerang.
sistem koordinat bila tidak tertulis di berkas;sistem koordinat batas bila tidak tertulis di berkas;epsg bila tanpa .prj / dxf;epsg bila berkas tanpa .prj / dxf|Dipakai hanya bila berkasnya tidak menyebut sistem koordinat.
datum tinggi|Acuan tinggi, misalnya geoid atau elipsoid.
alasan memakai zona sebelah|Kenapa blok ini tidak memakai zona menurut letaknya.
status;status baru|Keadaan terakhir data ini.
mulai;tanggal mulai|Tanggal pekerjaan dimulai.
tenggat;target selesai;tenggat desain;paling lambat|Tanggal paling lambat pekerjaan harus selesai.
perkiraan lama pekerjaan (hari);lama pekerjaan (hari)|Berapa hari pekerjaan ini. Tenggat dihitung dari angka ini.
hari yang dihitung|Menentukan akhir pekan ikut dihitung atau tidak.
lama kerja bawaan (hari)|Lama kerja yang terisi otomatis saat jenis job ini dipilih.
tanggal permintaan|Tanggal permintaan diterima dari divisi lain.
tanggal|Tanggal kegiatan ini.
tanggal ukur|Tanggal data diukur di lapangan.
sampai|Hari terakhir tidak masuk.
bulan laporan|Bulan yang dirangkum dalam laporan.
judul;judul pekerjaan;judul pekerjaan (sesuai permintaan);judul job;judul penugasan;judul produk serahan|Nama singkat pekerjaan yang mudah dikenali tim.
uraian;uraian pekerjaan;uraian / instruksi;uraian / instruksi lapangan;instruksi lapangan;instruksi|Apa yang harus dikerjakan dan hal khusus yang perlu diperhatikan.
instruksi pengolahan / keluaran yang diminta|Hasil olahan apa yang diminta dan dalam bentuk apa.
prioritas|P1 sampai P4, otomatis dari klasifikasi. Mengurutkan job PIC yang tenggatnya sama.
urgensi permintaan|Tinggi untuk permintaan yang harus segera dijadikan job.
klasifikasi job;jenis job|Kelompok pekerjaan. Menentukan data yang harus dikirim dan hasil akhirnya.
type job|Cara atau metode pengukuran untuk klasifikasi ini.
object pekerjaan;objek pekerjaan;objek;objek / bagian yang dikerjakan|Benda atau bagian yang diukur, misalnya jalan, saluran, atau kavling.
cara kerja;jenis pekerjaan (lapangan / studio)|Diukur di lapangan dulu, atau langsung dikerjakan Data Processing.
pic;pic surveyor|Orang yang bertanggung jawab atas job. Hanya PIC yang menerima dan mengirim data.
pic baru|Pengganti PIC untuk job ini.
pic data processing;data processing;penanggung jawab (data processing tim);penanggung jawab (data processing tim tujuan)|Data Processing yang bertanggung jawab. Instrumen tiap wilayah juga dipegang Data Processing.
data processing lain (opsional)|Anggota lain yang ikut mengolah data.
asisten;asisten surveyor;asisten / anggota tim (ctrl+klik untuk banyak);anggota tim;anggota tim (ctrl+klik untuk banyak);anggota tim baru|Orang yang ikut bekerja. Tahan Ctrl sambil klik untuk memilih lebih dari satu.
pilih satu atau lebih (ctrl+klik)|Tahan Ctrl sambil klik untuk memilih lebih dari satu.
penanggung jawab;tanggung jawab|Orang yang bertanggung jawab.
estimasi jumlah titik (opsional);estimasi titik|Perkiraan jumlah titik. Boleh dikosongkan.
estimasi luas, ha (opsional);estimasi luas area, ha (opsional)|Perkiraan luas area. Boleh dikosongkan.
satuan target|Hasil dihitung dalam luas atau jumlah titik.
luas (ha)|Luas yang sudah dikerjakan, dalam hektare.
jumlah titik;titik diolah|Banyaknya titik pada berkas ini.
work order;work order terkait (bila ada);work order (bila ada)|Permintaan yang menjadi dasar pekerjaan ini.
sumber;diterima dari|Asal permintaan atau data ini.
divisi peminta;nama divisi baru|Divisi yang meminta pekerjaan.
nama peminta|Orang yang meminta pekerjaan.
no. memo / email / surat;no. memo / surat;nomor surat|Nomor dokumen permintaan, supaya mudah dilacak.
dasar pekerjaan: siapa yang meminta, kapan;dasar pekerjaan (siapa yang meminta, kapan)|Tulis singkat, misalnya permintaan Planning tanggal 12 Desember.
lokasi;nama lokasi;lokasi (pilih dari daftar, atau ketik bila baru);lokasi baru (isi bila proyek/lokasi belum ada di daftar)|Tempat pekerjaan dilakukan.
berkas;berkas data (csv/txt/rw5/zip qfield/gpkg/dxf…);berkas mentah;isi berkas|Berkas yang diunggah. Berkas asli selalu disimpan utuh.
urutan kolom (csv/txt titik)|Urutan kolom di berkas, misalnya nomor, northing, easting, tinggi, kode.
instrumen;instrumen (dari register);alat|Alat yang dipakai. Diambil dari register supaya masa kalibrasinya ikut diperiksa.
penugasan;penugasan terkait (opsional);job;untuk job;lanjutan dari job|Job yang terkait dengan data ini.
job (kosongkan bila di luar job)|Kosongkan bila kegiatannya tidak termasuk job mana pun.
job yang dikerjakan (job studio anda di atas)|Job yang Anda kerjakan hari ini.
catatan;catatan / metadata;catatan versi;catatan pemeriksaan;kelengkapan atau catatan;catatan untuk data processing;catatan untuk peminta|Keterangan tambahan yang perlu diketahui orang lain.
catatan (opsional)|Boleh dikosongkan.
catatan (wajib)|Wajib diisi supaya keputusan ini bisa dilacak.
catatan penyelesaian|Ringkasan hasil saat Work Order ditutup.
alasan;alasan penolakan;alasan pengembalian;alasan hold;alasan rotasi;alasan hasil belum lengkap|Tulis alasannya dengan jelas. Alasan tersimpan di riwayat.
alasan pelepasan|Kenapa data yang tidak lolos tetap boleh dipakai. Tersimpan di riwayat.
alasan perubahan (diajukan ke section head)|Perubahan baru berlaku setelah disetujui Section Head.
alasan unggah langsung (bukan lewat serah terima);alasan unggah langsung (pic sebaiknya mengirim lewat aplikasi android);alasan unggah langsung (bukan lewat kiriman surveyor)|Kenapa data tidak dikirim PIC lewat aplikasi Android.
data / dokumentasi yang kurang atau perlu diperbaiki;yang harus diperbaiki;yang harus dikerjakan ulang;keterangan yang dibutuhkan|Sebutkan jelas apa yang kurang, supaya tidak bolak-balik.
buang duplikat identik (no, e, n, z, kode sama)|Titik yang sama persis hanya disimpan satu.
buang titik tanpa koordinat|Baris tanpa easting atau northing tidak dipakai.
seragamkan kode jadi huruf besar|Semua kode titik ditulis dengan huruf besar.
koreksi elevasi konstan (m)|Ditambahkan ke tinggi semua titik, misalnya untuk memperbaiki tinggi antena.
koreksi kode (json);ganti kode di berkas ini (satu per baris: kode lama = kode standar)|Mengganti kode yang salah tulis menjadi kode baku.
geometri|Bentuk objek: titik, garis, atau area.
deskripsi|Penjelasan arti kode ini.
kelas fitur|Kelompok objek di peta.
layer cad|Nama layer yang dipakai di gambar.
kode;kode (huruf kecil);kode baku|Kode titik baku sesuai standar MPD-SVY-STD-01.
kode di lapangan|Tulisan yang biasa dipakai di lapangan untuk kode ini.
masuk surface|Titik dengan kode ini ikut membentuk permukaan tanah atau tidak.
atribut|Keterangan tambahan di belakang kode, misalnya lebar.
contoh|Contoh penulisan yang benar.
aktif|Bila dimatikan, tidak muncul lagi di pilihan.
penipisan las/laz (m)|Jarak antar titik setelah dikurangi. Angka lebih besar membuat berkas lebih ringan.
las: hanya kelas ground (2) bila tersedia|Hanya titik permukaan tanah yang dipakai, tanpa pohon dan bangunan.
nama layer|Nama lapisan yang tampil di peta.
kategori|Kelompok lapisan ini, misalnya batas atau masterplan.
kolom nama fitur;kolom kelas;kolom kelas / guna lahan;kolom kelas (kosong = kategori fitur)|Nama kolom di berkas yang berisi nama atau kelas objek.
arah koreksi|Dari tinggi elipsoid ke ortometrik, atau sebaliknya.
grid geoid (bucket reference/geoid)|Grid yang dipakai untuk mengubah jenis tinggi.
berkas titik;berkas titik yang sudah lolos qa/qc;berkas titik (csv atau txt);berkas csv atau txt;data ukur (csv, txt, pnt)|Berkas berisi daftar titik ukur.
nama surface;nama surface di landxml (opsional)|Nama permukaan tanah ini.
jenis surface|Tanah asli (EG), desain (FG), atau permukaan lain.
ukuran sel dtm (m, kosong = otomatis);ukuran sel (m);sel hitung (m);sel hitung volume (m)|Kerapatan hitungan. Makin kecil makin teliti, tetapi makin lama.
sisi segitiga maks (m, pangkas tepi)|Segitiga yang sisinya lebih panjang dari ini dibuang, supaya tepi tidak melebar.
interval kontur minor (m)|Jarak tinggi antar garis kontur biasa.
interval kontur mayor (m)|Jarak tinggi antar garis kontur tebal yang diberi angka.
batas surface;batas|Area yang dihitung: batas proyek atau seluruh titik.
buffer batas (m);jarak buffer (m)|Area ditambah selebar ini di luar garis batas.
layer breakline (opsional);berkas breakline dxf / landxml (opsional)|Garis patahan, misalnya tepi saluran, supaya bentuk tanahnya benar.
kode titik yang tidak masuk surface|Kode yang diabaikan, misalnya pohon dan bangunan.
s1: lereng maks (%);s2: lereng maks (%);s3: lereng maks (%)|Batas kemiringan untuk kelas ini.
elevasi rawan genangan (m, opsional)|Area di bawah tinggi ini ditandai rawan tergenang.
spike: selisih minimum (m)|Beda tinggi yang dianggap janggal terhadap titik di sekitarnya.
segitiga curam > (%)|Kemiringan di atas angka ini ditandai untuk diperiksa.
surface;surface dasar (mis. eg / survey lama)|Permukaan awal yang menjadi pembanding.
surface pembanding (fg / survey baru);bandingkan dengan eg (untuk validasi δz & volume)|Permukaan yang dibandingkan dengan permukaan dasar.
…atau elevasi rencana datar (m)|Isi bila rencananya rata pada satu ketinggian.
ambang perubahan signifikan (m)|Beda tinggi di bawah angka ini dianggap tidak berubah.
nama perhitungan|Nama untuk mengenali hasil hitungan ini.
dataset sumber|Data yang menjadi dasar produk ini.
status civil 3d|Sampai di mana produk ini di Civil 3D.
catat sebagai produk serahan (status: dikirim ke civil 3d)|Produk ikut tercatat di daftar serahan.
produk serahan terkait (status → kembali dari civil 3d)|Status produk ini diperbarui setelah impor.
berkas hasil civil 3d (landxml 1.2 / dxf 3dface) — unggah dulu di repositori|Pilih berkas yang sudah diunggah di Repository.
berkas geotiff|Citra atau permukaan dalam format GeoTIFF.
berkas (shp dalam .zip, geojson, kml, gpkg, dxf);berkas vektor (shp .zip / geojson / kml / gpkg / dxf)|Untuk SHP, satukan semua berkasnya dalam satu ZIP.
batas area (kml, dxf, shp, geojson);batas proyek (geojson / kml, opsional)|Garis batas area kerja.
layer dxf / folder kml|Isi bila garis batas ada di layer atau folder tertentu.
jadikan juga batas proyek ini|Garis yang sama dipakai sebagai batas proyek.
poligon hasil ukur (opsional)|Tanpa berkas, poligon dibentuk dari titik yang lolos QA/QC.
fitur referensi;layer tata guna / masterplan|Rujukan yang dibandingkan dengan hasil ukur.
fitur hasil ukur|Objek hasil pengukuran di lapangan.
kontur|Menampilkan garis kontur di peta.
anomali|Menampilkan titik atau area yang janggal.
id instrumen|Kode alat di register.
merk;merek/model;tipe|Merek dan tipe alat sesuai yang tertulis di badan alat.
nomor seri|Nomor pada badan alat. Dipakai untuk mencocokkan sertifikat kalibrasi.
nomor seri sudah dicek fisik|Centang bila sudah dicocokkan dengan alatnya langsung.
pemegang|Orang yang memegang alat saat ini.
kondisi|Keadaan fisik terakhir.
status pakai|Tersedia, sedang dipakai, atau tidak bisa dipakai.
kepemilikan|Milik perusahaan atau sewa.
wajib kalibrasi|Alat ini diperingatkan bila masa kalibrasinya habis.
interval kalibrasi (bulan)|Jarak waktu antar kalibrasi.
jatuh tempo kalibrasi|Tanggal alat harus dikalibrasi lagi.
tanggal kalibrasi|Tanggal di sertifikat kalibrasi.
berlaku s/d (kosong = otomatis +interval)|Kosongkan bila mengikuti interval kalibrasi alat.
lembaga / laboratorium|Tempat alat dikalibrasi.
no. sertifikat|Nomor di sertifikat kalibrasi.
standar acuan|Standar yang dipakai lembaga kalibrasi.
sertifikat (pdf / foto, opsional)|Pindaian atau foto sertifikat.
keterangan / no. berita acara serah terima alat|Nomor berita acara atau catatan saat alat diserahkan.
dipakai oleh|Orang yang membawa alat ini.
sumber data|Dari mana data ini diperoleh.
id lisensi;produk;jenis lisensi|Data lisensi software. Jangan menulis kunci lisensi.
berakhir|Tanggal lisensi habis masa berlakunya.
rujukan kontrak / po (bukan kunci lisensi)|Nomor kontrak atau pembelian. Jangan menulis kunci lisensi.
berkas zip / gpkg|Paket hasil isian dari QField.
hanya yang perlu tindakan|Menyembunyikan data yang tidak bermasalah.
jenis|Jenis data atau pekerjaan ini.
jenis titik|BM, titik kontrol, atau titik cek.
nama titik|Nama yang tertulis di pilar atau patok.
easting (m)|Koordinat timur dalam UTM, enam angka di depan koma.
northing (m)|Koordinat utara dalam UTM, tujuh angka di depan koma.
elevasi (m)|Tinggi titik dalam meter.
epoch|Waktu acuan koordinat, misalnya 2021.0.
metode|Cara titik ini diukur, misalnya statik atau RTK.
orde atau kelas|Kelas ketelitian titik kontrol.
dipasang oleh|Pihak yang memasang titik ini.
ketelitian horizontal (cm);horizontal (cm)|Ketelitian mendatar dalam sentimeter.
ketelitian vertikal (cm);vertikal (cm)|Ketelitian tinggi dalam sentimeter.
letak dan penanda|Petunjuk supaya titik mudah ditemukan di lapangan.
dari;ke|Sistem koordinat asal dan tujuan.
titik: nama, e, n, z atau p,n,e,z,d|Tempel daftar titik, satu titik per baris.
bentuk|Format berkas yang diunduh.
lintang pusat (mis. -6.2356);bujur pusat (mis. 106.6012);koordinat lintang, bujur|Koordinat tengah lokasi dalam derajat desimal.
progres (%)|Perkiraan bagian pekerjaan yang sudah selesai.
perkiraan selesai|Tanggal pekerjaan diperkirakan selesai menurut petugas.
rencana kerja|Yang akan dikerjakan berikutnya.
kegiatan yang dikerjakan;kegiatan hari ini;ringkasan pekerjaan|Ceritakan singkat apa yang dikerjakan.
jam kerja|Lama bekerja hari ini, dalam jam.
kendala;kendala / catatan;kendala (wajib bila belum ada berkas hasil);kendala (wajib, karena belum ada berkas hasil)|Hambatan yang memengaruhi pekerjaan.
ringkasan hasil;ringkasan hasil olah;ringkasan hasil: apa yang dikerjakan & kesimpulannya|Apa yang dikerjakan dan kesimpulannya.
produk yang dihasilkan|Hasil yang jadi hari ini, misalnya peta atau CSV bersih.
berkas diolah|Jumlah berkas yang diolah.
serah terima yang dilaporkan;serah terima yang diproses|Kiriman data yang dikerjakan.
berkas hasil olah (hasil olah / produk);tambah berkas hasil (dwg, dxf, landxml, pdf, csv);hasil olah yang sudah ada di sistem|Berkas hasil yang diserahkan untuk job ini.
hasil pemeriksaan qa/qc|Kesimpulan pemeriksaan: lolos atau lolos dengan catatan.
bagian yang dikirim pic|Bagian kiriman yang diperiksa: data, gambar, foto, atau berita acara.
foto dokumentasi|Foto kegiatan di lapangan.
jenis gambar|Gambar yang diunggah termasuk jenis apa.
domain;frekuensi|Kelompok dan seberapa sering pekerjaan ini dilakukan.
data yang harus dikirim|Kiriman yang diminta dari PIC untuk jenis job ini.
hasil akhir|Produk yang harus ada saat job selesai.
wajib kirim data & laporan olah sebelum selesai|Job tidak bisa ditutup sebelum data dan laporannya lengkap.
izinkan surveyor dan data processing mengusulkan job (tetap perlu persetujuan section head)|Bila aktif, mereka bisa mengusulkan job. Job tetap berjalan setelah Anda setujui.
tanggapan|Jawaban Anda atas isu ini.
tautan|Alamat yang dibagikan ke divisi lain.
tulis pesan|Tulis pesan, lalu tekan Kirim.
tentang job|Pesan dikaitkan dengan job ini.
status laporan|Menyaring laporan menurut keadaannya.
tahap|Menyaring job menurut tahapnya.
tampilkan|Memilih data yang ditampilkan.
keterangan (mis. no. formulir cuti)|Nomor formulir atau catatan singkat.
ambil dari register personel|Memilih orang yang sudah terdaftar, supaya datanya sama.
data personel di register|Data orang ini di register personel.
nama milestone|Nama tahap penting proyek.
spesifikasi teknis (json)|Ketentuan teknis proyek dalam format JSON.
berkas hasil|Berkas hasil yang diserahkan untuk job ini.`);

// pilihan di dalam daftar: penjelasan untuk pilihan yang sedang terpasang
const KO18 = baca18(`
diukur di lapangan, lalu otomatis menjadi job studio|PIC mengukur dulu. Setelah data dikirim, job berlanjut ke Data Processing.
tanpa pengukuran lapangan, langsung ke data processing|Tidak ada pengukuran. Job langsung dikerjakan Data Processing.
senin sampai jumat|Sabtu dan Minggu tidak dihitung.
setiap hari, termasuk akhir pekan|Sabtu dan Minggu ikut dihitung.
lolos, data bisa diolah|Data benar dan lengkap.
lolos dengan catatan|Data bisa diolah, tetapi ada hal yang perlu diperhatikan.
batas proyek|Hanya area di dalam garis batas proyek.
seluruh surface|Seluruh permukaan, tanpa dipotong batas.
tepi titik (tin)|Mengikuti tepi luar titik ukur.
eg — existing ground|Permukaan tanah asli sebelum dikerjakan.
fg — desain|Permukaan tanah rencana.
dsm — permukaan atas|Permukaan termasuk pohon dan bangunan.
usulan|Belum berlaku sampai ditetapkan sebagai baku.
baku|Dipakai resmi oleh semua tim.
baik|Bisa dipakai.
perlu servis|Masih bisa dipakai, tetapi perlu diperbaiki.
rusak|Tidak bisa dipakai.
p,n,e,z,d|Nomor, northing, easting, tinggi, kode. Urutan umum Civil 3D.
p,e,n,z,d|Nomor, easting, northing, tinggi, kode.`);

// isian yang labelnya berubah-ubah: dicocokkan menurut polanya
const KP18 = [[/^pic (?!surveyor|baru|data)/, 'Memilih PIC Surveyor untuk blok ini. Langsung tersimpan.'], [/^dp /, 'Memilih Data Processing untuk blok ini. Langsung tersimpan.'], [/^batas .*(belum|lewat|tanpa|mendekati|menunggu|gagal|tidak laik|jatuh tempo|melewati)/, 'Peringatan muncul setelah melewati angka ini.'], [/ — (lapangan|data processing|section head)$/, 'Nilai yang harus dicapai untuk kegiatan ini.'], [/^keterangan /, 'Petunjuk yang dibaca PIC saat mengirim bagian ini.'], [/^(data ukur \(raw\)|gambar|foto lapangan|berita acara lapangan)$/, 'Menentukan bagian ini wajib, opsional, atau tidak diminta.'], [/^interval kontur/, 'Jarak tinggi antar garis kontur, dalam meter.'], [/^skala/, 'Skala gambar yang diminta.'], [/^prioritas atau daftar/, 'Bagian mana yang didahulukan atau diperbarui.'], [/^anggota lain/, 'Orang lain yang ikut mengerjakan. Boleh dikosongkan.'], [/^kode berita acara/, 'Kode yang tercetak di berita acara, di bawah QR.'], [/^perkiraan selesai perbaikan/, 'Kapan alat diperkirakan bisa dipakai lagi.'], [/^catatan status/, 'Keterangan tambahan tentang keadaan ini.'], [/^(section head|surveyor)$/, 'Peran orang ini dalam pekerjaan tersebut.'], [/^mis\. sa1/, 'Tulis kode seperti di lapangan untuk memeriksa artinya.']];
const KD18 = {jk:'Jenis perhitungan yang dijalankan di server.', mp_l:'Lapisan masterplan yang dibandingkan.', mp_a:'Data ukur yang dibandingkan.', mp_d:'Kepadatan titik di bawah angka ini ditandai kurang rapat.', qf_a:'Membatasi paket untuk satu job, atau seluruh proyek.', u16:'Tautan yang dibagikan ke divisi lain.', kt_i:'Tulis kode seperti di lapangan untuk memeriksa artinya.'};

// ---------- pencari penjelasan ----------
const label18 = e => { const j = /^(SELECT|INPUT|TEXTAREA)$/.test(e.tagName); if (!j) return e.dataset.l18 || (e.querySelector(':scope > span') && !e.querySelector('small') && e.matches('#nav a') ? e.querySelector(':scope > span').textContent : e.textContent.trim() || e.getAttribute('aria-label') || e.dataset.judul18 || e.title || '');
  const w = e.closest('label'); if (w) return w.textContent; const l = e.id && document.querySelector(`label[for="${CSS.escape(e.id)}"]`); if (l) return l.textContent; const p = e.previousElementSibling?.tagName === 'LABEL' ? e.previousElementSibling : e.parentElement?.querySelector(':scope > label'); return p?.textContent || e.getAttribute('aria-label') || e.placeholder || ''; };
window.jelas18 = e => { if (!e || e.matches('.s12')) return null; if (e.id === 'uB') return 'Akun Anda: ganti kata sandi, tema, bahasa, panduan, dan keluar.'; if (e.dataset.ket) return e.dataset.ket; if (/^wkSow/.test(e.getAttribute('onchange') || '')) { e.closest('label')?.removeAttribute('title'); return `${S.sow.find(s => s.code === e.value)?.name || 'Lingkup kerja ' + e.value}. Dicentang bila menjadi tugas orang ini. Langsung tersimpan.`; } const L = label18(e), k = kunci18(L), on = (e.getAttribute('onclick') || '').replace(/^\s*(event\.\w+\(\);?|closeModal\(\);?|switchApp\('\w+'\);?)+/, '').replace(/^S\.nav=true;/, '');
  if (/^(SELECT|INPUT|TEXTAREA)$/.test(e.tagName)) { if (e.type === 'submit' || e.type === 'button') return KT18.get(kunci18(e.value)) || null; const o = e.tagName === 'SELECT' && !e.multiple && KO18.get(kunci18(e.selectedOptions[0]?.textContent)), t = KD18[e.id] || KI18.get(k) || KI18.get(k.split(/ \(/)[0]) || KP18.find(([r]) => r.test(k))?.[1] || (e.type === 'checkbox' && e.closest('.ar1,[id^=ar]') ? 'Bila dimatikan, peringatan ini tidak muncul.' : null) || (/^cari/.test(k) ? 'Ketik sebagian kata, daftar langsung tersaring.' : null); if (!t && !o && e.closest('.toolbar,.dh,.card,.hd16') && e.tagName === 'SELECT') return 'Memilih data yang ditampilkan di halaman ini.'; return t ? t + (o ? `\nPilihan sekarang: ${o}` : '') : o || null; }
  const z = /^L1\.q=.*L1\.z=/.test(on), h = z ? null : e.dataset.k || on.match(/^go\('(\w+)'\)/)?.[1] || on.match(/^setTimeout\(\(\)=>go\('(\w+)'\)/)?.[1]; if (h && KM18.has(h)) return KM18.get(h);
  for (const [r, t] of KF18) if (r.test(on)) return t; if (/^switchApp\('cc'/.test(e.getAttribute('onclick') || '')) return KM18.get('cc_overview'); if (/^switchApp\('portal'/.test(e.getAttribute('onclick') || '') && !on) return 'Kembali ke Portal.';
  if (e.tagName === 'SUMMARY') return KT18.get(k) || 'Buka atau tutup bagian ini.'; if (/^mailto:/.test(e.getAttribute('href') || '')) return 'Menulis email ke alamat ini.';
  return KT18.get(k) || (e.type === 'submit' ? `Menyimpan isian ini${k && k !== 'simpan' ? ` dan menjalankan: ${L.trim().toLowerCase()}` : ''}.` : null); };

// ---------- gelembung penjelasan ----------
const G18 = {e:null, t:null, b:null}; const SEL18 = 'button,a[href],a[onclick],[role=tab],[onclick],summary,select,input:not([type=hidden]),textarea,label';
const tutup18 = () => { clearTimeout(G18.t); if (G18.e) { if (G18.e.dataset.judul18) { G18.e.title = G18.e.dataset.judul18; delete G18.e.dataset.judul18; } G18.e.removeAttribute('aria-describedby'); } G18.e = null; if (G18.b) G18.b.hidden = true; };
const buka18 = (e, cepat) => { if (G18.e === e) return; tutup18(); const t = jelas18(e); if (!t) return; G18.e = e; if (e.title) { e.dataset.judul18 = e.title; e.removeAttribute('title'); } G18.t = setTimeout(() => { if (!e.isConnected) return tutup18(); let b = G18.b; if (!b) { b = G18.b = document.createElement('div'); b.id = 'ket18'; b.setAttribute('role', 'tooltip'); } (document.fullscreenElement || document.body).appendChild(b); b.textContent = t; b.hidden = false; e.setAttribute('aria-describedby', 'ket18');
  const r = e.getBoundingClientRect(), w = b.offsetWidth, h = b.offsetHeight, menu = e.matches('#nav a'), kiri = !menu && e.closest('td') && r.left - w > 18, sisi = menu || kiri, x = menu ? r.right + 10 : kiri ? r.left - w - 10 : Math.min(Math.max(8, r.left + r.width / 2 - w / 2), innerWidth - w - 8), y = sisi ? Math.min(Math.max(8, r.top + r.height / 2 - h / 2), innerHeight - h - 8) : r.bottom + 8 + h > innerHeight ? Math.max(8, r.top - h - 8) : r.bottom + 8; b.style.left = x + 'px'; b.style.top = y + 'px'; }, cepat ? 150 : 450); };
const cari18 = n => { let e = n?.closest?.(SEL18); if (!e || e.closest('#ket18')) return null; if (e.tagName === 'LABEL') { const c = e.control || e.querySelector('input,select,textarea') || (['SELECT','INPUT','TEXTAREA'].includes(e.nextElementSibling?.tagName) ? e.nextElementSibling : null); return c; } return e; };
document.addEventListener('pointerover', v => { if (v.pointerType === 'touch') return; const e = cari18(v.target); if (e) buka18(e); else tutup18(); });
document.addEventListener('focusin', v => { const e = cari18(v.target); if (e && !/^(SELECT|INPUT|TEXTAREA)$/.test(e.tagName) && e.matches(':focus-visible')) buka18(e, true); });
for (const x of ['pointerdown', 'keydown', 'focusout']) document.addEventListener(x, tutup18, true); addEventListener('scroll', tutup18, true); document.documentElement.addEventListener('pointerleave', tutup18);
document.head.insertAdjacentHTML('beforeend', `<style>#ket18{position:fixed;z-index:100000;max-width:min(320px,calc(100vw - 16px));padding:9px 12px;border-radius:8px;background:#10201C;color:#F1F7F4;border:1px solid #3B5C51;font-size:13.5px;line-height:1.45;font-weight:400;white-space:pre-line;pointer-events:none;box-shadow:0 6px 20px rgba(0,0,0,.28)} body.paper #ket18{background:#671F22;border-color:#671F22;color:#fff} @media print{#ket18{display:none}}</style>`);
