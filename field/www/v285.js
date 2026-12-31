// LINTANG Field v2.8.5 — penyesuaian tampilan hasil tinjauan semua layar pada HP 360 px
//   1. Saringan (chip) satu baris yang bisa digeser, tidak lagi turun menjadi dua atau tiga baris.
//   2. Kode job, label tahap, label peran dan menu bawah minimal 12,5 px.
//   3. Tombol peta (perbesar, perkecil, Satelit) dan tautan Ganti kata sandi / Keluar setinggi 44 px supaya mudah diketuk.
document.head.insertAdjacentHTML('beforeend', `<style>
 .chs{flex-wrap:nowrap!important;overflow-x:auto;scrollbar-width:none;-webkit-overflow-scrolling:touch;padding-bottom:2px} .chs::-webkit-scrollbar{display:none} .chs button{flex:none!important;white-space:nowrap}
 .tag.code{font-size:12.5px;overflow-wrap:anywhere} .ch8 span{font-size:12.5px} .tabs a{font-size:12.5px} .rl23{font-size:12.5px} .st28 button{font-size:12.5px} .t3 button{font-size:13px}
 #app .leaflet-bar a{width:44px!important;height:44px!important;line-height:44px!important;font-size:22px} .sat7{min-height:44px!important;font-size:14px!important} .leaflet-container .leaflet-control-attribution{font-size:11px}
 #app a[onclick^="viewPassword"],#app a[onclick^="logout"]{display:inline-block;min-height:44px;padding:12px 10px;line-height:20px}
</style>`);
