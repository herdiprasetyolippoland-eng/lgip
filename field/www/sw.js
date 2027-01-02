// LINTANG Field service worker — cache aplikasi agar bisa dibuka tanpa sinyal
const CACHE = 'lgip-field-v3.53.0';
const SHELL = ['./', './index.html', './lintang.js', './v049.js', './layer.js', './v050.js', './laporan.js', './v060.js', './v070.js', './v080.js', './bersama.js', './bahasa.js', './kamus_en.js', './v081.js', './ba.js', './v090.js', './v091.js', './v100.js', './v110.js', './v130.js', './crs.js', './v140.js', './titik.js', './v150.js', './v160.js', './v170.js', './qa.js', './v180.js', './v181.js', './v190.js', './v200.js', './v210.js', './datalama.js', './v220.js', './v230.js', './v240.js', './v283.js', './v284.js', './v285.js', './v286.js', './v3110.js', './v3140.js', './vt_mesin.js', './vt_gambar.js', './vt_layer.js', './notif.js', './v3160.js', './setuju.js', './v3170.js', './v3220.js', './v3270.js', './v3400.js', './ba_hasil.js', './v3461.js', './v3520.js', './vendor/three.min.js', './tin.js', './vendor/delaunator.js', './vendor/constrainautor.js', './vendor/xlsx.js', './vendor/qrcode.js', './vendor/jsqr.js', './config.js', './vendor/supabase.js', './vendor/leaflet.js', './vendor/leaflet.css', './manifest.json', './icon.svg', './icon-192.png', './icon-512.png'];
self.addEventListener('install', e => { e.waitUntil(caches.open(CACHE).then(c => c.addAll(SHELL))); self.skipWaiting(); });
self.addEventListener('activate', e => { e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k))))); self.clients.claim(); });
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== location.origin) return;   // API Supabase tidak di-cache
  e.respondWith(fetch(e.request).then(r => { const c = r.clone(); caches.open(CACHE).then(x => x.put(e.request, c)); return r; })
    .catch(() => caches.match(e.request).then(r => r || caches.match('./index.html'))));
});
