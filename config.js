// =====================================================================
// LGIP — konfigurasi server (SATU-SATUNYA file yang perlu diubah saat pindah server)
// Dipakai Portal, Command Center, formulir permintaan, aplikasi web lapangan dan APK.
// Ambil nilai dari Supabase › Project Settings › API
//   SUPABASE_URL      : Project URL      (https://xxxx.supabase.co)
//   SUPABASE_ANON_KEY : anon public key  (aman dipasang di aplikasi;
//                       keamanan data dijaga oleh Row Level Security)
//   PORTAL_URL        : alamat dasar situs LGIP, diakhiri garis miring
//   APK_URL           : alamat dasar tempat APK diunduh, diakhiri garis miring.
//                       HP hanya mau mengunduh pembaruan dari alamat ini
//   APK_API           : daftar rilis GitHub. Kosongkan bila APK ada di server
//                       sendiri; alamat unduhannya dibaca dari database
//   SERVER_NAMA       : nama server di layar masuk Android
//   SERVER_DOMAIN     : domain kantor yang boleh diisi sebagai server lain di HP
//   CITRA_URL         : alamat tile citra satelit ({z}/{x}/{y}, https, tanpa {s}). Kosong = hanya
//                       peta OpenStreetMap. Isi hanya dengan sumber yang lisensinya dipegang:
//                       - Esri World Imagery dengan kunci akun gratis ArcGIS Location Platform
//                         (2 juta tile gratis per bulan; batasi kunci ke alamat Portal). Contoh, periksa
//                         alamat terbarunya di dokumentasi Esri:
//                         https://ibasemaps-api.arcgis.com/arcgis/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}?token=KUNCI
//                       - tile orthophoto atau drone milik sendiri
//                       Rincian lisensi: PIHAK_KETIGA.md
//   CITRA_ATRIBUSI    : tulisan sumber citra yang wajib tampil di peta, mis. "Esri, Maxar, Earthstar Geographics"
//   CITRA_MAXZOOM     : zoom terdalam yang disediakan sumber citra
// JANGAN PERNAH menaruh service_role key di sini.
// =====================================================================
window.LGIP_CONFIG = {
  SUPABASE_URL: "https://dpddxjxrjpcwjcwxukqn.supabase.co",
  SUPABASE_ANON_KEY: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImRwZGR4anhyanBjd2pjd3h1a3FuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTc4OTI0OTAsImV4cCI6MjExMzQ2ODQ5MH0.pseM92XIUbsAYDMz0M3PRai96eeQexC1MXJIPEyu4kA",
  PORTAL_URL: "https://herdiprasetyolippoland-eng.github.io/lgip/",
  APK_URL: "https://github.com/herdiprasetyolippoland-eng/lgip/releases/",
  APK_API: "https://api.github.com/repos/herdiprasetyolippoland-eng/lgip/releases/latest",
  APP_NAME: "Lippoland Geo-Survey Intelligence Platform",
  SERVER_NAMA: "Server LGIP",
  SERVER_DOMAIN: "lippoland.id",
  CITRA_URL: "",
  CITRA_ATRIBUSI: "",
  CITRA_MAXZOOM: "19",
  VERSION: "2.4.1"
};
// Sumber citra yang dipakai semua peta (Portal, Command Center, Android). Jangan diubah; atur lewat CITRA_* di atas.
window.LGIP_CITRA = (function (c) {
  var u = String(c.CITRA_URL || "").trim(), z = parseInt(c.CITRA_MAXZOOM, 10);
  if (/^https:\/\/[^{}\s]+\/.*\{z\}/.test(u)) return { ada: true, url: u, atribusi: String(c.CITRA_ATRIBUSI || "").trim() || "Citra satelit", maxzoom: z > 0 && z < 23 ? z : 19 };
  return { ada: false, url: "https://tile.openstreetmap.org/{z}/{x}/{y}.png", atribusi: "© OpenStreetMap", maxzoom: 19 };
})(window.LGIP_CONFIG);
