// LINTANG v3.25.1 — semua pilihan saring notifikasi terlihat; baris tab yang lebih panjang dari layar bisa digeser dengan mouse.
document.head.insertAdjacentHTML('beforeend', `<style>
 #nl316 .nf .sr{flex-wrap:wrap;overflow:visible} html:has(#nl316),body:has(#nl316){overflow:hidden}
 @media(max-width:767px){#nl316 .nf .sr{position:static}}
 @media(hover:hover) and (pointer:fine){.subtab,.segm,.pf324,.l12,.vt .hd,.vt .pb{scrollbar-width:thin!important}}
</style>`);
document.addEventListener('wheel', e => { const b = e.target.closest?.('.subtab,.segm,.pf324,.l12,.vt .hd,.vt .pb'); if (!b || b.scrollWidth <= b.clientWidth + 1 || Math.abs(e.deltaX) > Math.abs(e.deltaY)) return; const s = b.scrollLeft; b.scrollLeft += e.deltaY; if (b.scrollLeft !== s) e.preventDefault(); }, {passive:false});
if (window.KAMUS_EN) for (const [k, v] of Object.entries({'Data dan QA/QC':'Data and QA/QC', 'Sistem':'System', 'Alat dan lokasi':'Instruments and location', 'Instruksi dan pesan':'Instructions and messages', 'Saring notifikasi':'Filter notifications', 'Hasil olah #':'Processed result #', 'Data kerja #':'Work data #', 'Berita acara dan laporan #':'Minutes and reports #', 'Dokumentasi #':'Documentation #', 'Semua object':'All objects', 'Semua type':'All types', '# job selesai':'# jobs finished',
  'Perbarui LINTANG ke versi #':'Update LINTANG to version #', 'Perbarui selagi ada sinyal. Mulai #/#/# aplikasi lama terkunci. Data yang belum terkirim tetap aman di HP.':'Update while you have signal. From #/#/# the old app is locked. Unsent data stays safe on the phone.', 'Baca gambar unit selesai':'Unit drawing read', 'Impor Civil 3D gagal':'Civil 3D import failed'})) if (!Object.hasOwn(window.KAMUS_EN, k)) window.KAMUS_EN[k] = v;
