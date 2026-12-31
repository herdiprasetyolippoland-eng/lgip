/* LINTANG — kebijakan konten Portal, Command Center dan formulir permintaan (v2.4.1).
   Halaman hanya boleh memuat skrip dari situs ini sendiri, dan hanya boleh tersambung ke
   server LINTANG (config.js), sumber peta, dan huruf. Dimuat tepat setelah config.js. */
(function () {
  var G = window.LGIP_CONFIG || {}, C = window.LGIP_CITRA || {};
  var asal = function (x) { try { return new URL(x).origin; } catch (e) { return ''; } };
  var u = asal(G.SUPABASE_URL), citra = C.ada ? asal(C.url) : '';
  var lain = [G.PORTAL_URL, G.APK_URL, G.APK_API].map(asal).filter(function (x, i, a) { return x && x !== location.origin && a.indexOf(x) === i; }).join(' ');
  var peta = 'https://tile.openstreetmap.org ' + citra;
  var isi = ["default-src 'self'",
    "script-src 'self' 'unsafe-inline'",
    "style-src 'self' 'unsafe-inline' https://fonts.googleapis.com",
    "font-src 'self' data: https://fonts.gstatic.com",
    "img-src 'self' data: blob: " + u + ' ' + peta,
    "media-src 'self' blob: " + u,
    "connect-src 'self' data: blob: " + u + ' ' + u.replace(/^http/, 'ws') + ' https://tiles.openfreemap.org https://s3.amazonaws.com ' + peta + ' ' + lain,
    "worker-src 'self' blob:", "child-src 'self' blob:",
    "object-src 'none'", "frame-src 'none'", "base-uri 'self'", "form-action 'self'"].join('; ');
  document.write('<meta http-equiv="Content-Security-Policy" content="' + isi.replace(/\s+/g, ' ').replace(/"/g, '') + '">');
  document.addEventListener('securitypolicyviolation', function (e) {          // jejak di konsol bila ada yang ditolak
    try { console.warn('LINTANG kebijakan konten menolak ' + e.violatedDirective + ': ' + (e.blockedURI || '')); } catch (x) {}
  });
})();
