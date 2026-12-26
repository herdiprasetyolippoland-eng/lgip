// Penanda lingkungan UJI: pita tetap di atas halaman, supaya tidak tertukar dengan Portal yang dipakai tim.
(function () { var p = function () { if (document.getElementById('pitaUji')) return; var d = document.createElement('div'); d.id = 'pitaUji';
  d.textContent = 'LINGKUNGAN UJI \u2014 bukan data kerja'; d.setAttribute('role', 'note');
  d.style.cssText = 'position:fixed;left:50%;top:0;transform:translateX(-50%);z-index:99999;background:#B45309;color:#fff;font:600 11.5px/1.2 Roboto,system-ui,sans-serif;padding:3px 12px;border-radius:0 0 8px 8px;letter-spacing:.04em;pointer-events:none';
  document.body.appendChild(d); document.title = '[UJI] ' + document.title.replace(/^\[UJI\] /, ''); };
  if (document.body) p(); else document.addEventListener('DOMContentLoaded', p); })();
