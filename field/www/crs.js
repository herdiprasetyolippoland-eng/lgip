// =====================================================================
// LGIP v1.4.0 — sistem koordinat dari letak titik, kode QR, dan pembacaan kode. Dipakai Portal dan Android.
//   Kode EPSG simpanan memakai keluarga 326xx/327xx; kode resmi SRGI2013 untuk UTM 9476-9482 (46U-52U) dan 9487-9494 (47S-54S).
//   Batas bidang tanah BPN memakai TM-3 derajat, EPSG 23830-23845.
// =====================================================================
const CRS14 = (() => {
  const rad = Math.PI / 180, a = 6378137, f = 1 / 298.257222101, e2 = f * (2 - f);
  const tm3nm = u => { const i = u - 23830; return `${46 + (i + 1) / 2 | 0}.${i % 2 ? 1 : 2}`; }, srgi = u => u >= 32646 && u <= 32652 ? u - 32646 + 9476 : u >= 32747 && u <= 32754 ? u - 32747 + 9487 : null, nama = u => !u ? '' : u === 4326 ? 'Lintang bujur' : u < 23846 ? `TM-3 zona ${tm3nm(u)}` : u ? `UTM ${u % 100}${u > 32700 ? 'S' : 'N'}` : '';
  // proyeksi ke zona yang diminta (zona blok, bukan selalu zona alamiah)
  const tm = (la, lo, lo0, k0, fe, fn) => { const p = la * rad, s = Math.sin(p), c = Math.cos(p), t = Math.tan(p) ** 2, ep = e2 / (1 - e2), C = ep * c * c, A = (lo - lo0) * rad * c, N = a / Math.sqrt(1 - e2 * s * s), M = a * ((1 - e2 / 4 - 3 * e2 ** 2 / 64 - 5 * e2 ** 3 / 256) * p - (3 * e2 / 8 + 3 * e2 ** 2 / 32 + 45 * e2 ** 3 / 1024) * Math.sin(2 * p) + (15 * e2 ** 2 / 256 + 45 * e2 ** 3 / 1024) * Math.sin(4 * p) - 35 * e2 ** 3 / 3072 * Math.sin(6 * p));
    return {e:fe + k0 * N * (A + (1 - t + C) * A ** 3 / 6 + (5 - 18 * t + t * t + 72 * C - 58 * ep) * A ** 5 / 120), n:fn + k0 * (M + N * Math.tan(p) * (A * A / 2 + (5 - t + 9 * C + 4 * C * C) * A ** 4 / 24 + (61 - 58 * t + t * t + 600 * C - 330 * ep) * A ** 6 / 720)), k:k0 * (1 + (1 + C) * A * A / 2 + (5 - 4 * t + 42 * C + 13 * C * C - 28 * ep) * A ** 4 / 24), g:Math.atan(Math.tan((lo - lo0) * rad) * s) / rad}; };
  const utm = (la, lo, u) => tm(la, lo, (u % 100) * 6 - 183, .9996, 5e5, u > 32700 ? 1e7 : 0);
  const par = u => u >= 23830 && u <= 23845 ? [94.5 + 3 * (u - 23830), .9999, 2e5, 15e5] : [(u % 100) * 6 - 183, .9996, 5e5, u > 32700 ? 1e7 : 0], ke = (la, lo, u) => u === 4326 ? {e:+lo, n:+la, k:1, g:0} : tm(+la, +lo, ...par(u));
  // balik ke lintang bujur: iterasi Newton pada rumus maju, teliti di bawah 0,1 mm
  const balik = (e, n, u) => { if (u === 4326) return {lat:+n, lon:+e}; const [lo0, k0, fe, fn] = par(u); let la = (n - fn) / k0 / 111132.95, lo = lo0 + (e - fe) / k0 / (111319.49 * Math.cos(la * rad)); for (let i = 0; i < 8; i++) { const x = tm(la, lo, lo0, k0, fe, fn), de = e - x.e, dn = n - x.n, g = x.g * rad, E = de * Math.cos(g) + dn * Math.sin(g), N = dn * Math.cos(g) - de * Math.sin(g), s = Math.sin(la * rad), w = Math.sqrt(1 - e2 * s * s); la += N / x.k / (a * (1 - e2) / w ** 3) / rad; lo += E / x.k / (a / w * Math.cos(la * rad)) / rad; if (Math.hypot(de, dn) < 1e-5) break; } return {lat:la, lon:lo}; };
  // jarak lapangan = jarak grid / f. h = tinggi titik (m); undulasi geoid di Indonesia berpengaruh di bawah 0,2 cm per 100 m
  const faktor = (la, lo, u, h = 0) => { const s = Math.sin(la * rad), R = a * Math.sqrt(1 - e2) / (1 - e2 * s * s), k = ke(la, lo, u).k, kh = R / (R + (+h || 0)); return {k, kh, f:k * kh}; };
  const auto = (la, lo) => (la >= 0 ? 32600 : 32700) + Math.min(60, Math.floor((lo + 180) / 6) + 1);
  const dari = (la, lo, pakai) => { if (la == null || lo == null) return null; la = +la; lo = +lo; const u = auto(la, lo), z = pakai || u, x = utm(la, lo, z), d = Math.min(...[lo - ((u % 100) * 6 - 186), (u % 100) * 6 - 180 - lo].map(v => v * 111.32 * Math.cos(la * rad))), i = lo >= 93 && lo < 141 ? Math.floor((lo - 93) / 3) : null;
    return {epsg:z, otomatis:u, nama:nama(z), srgi:srgi(z), e:x.e, n:x.n, k:x.k, konv:x.g, cm:(x.k - 1) * 1e4, m2:(1 / (x.k * x.k) - 1) * 1e4, tepi:d, sebelah:lo - ((u % 100) * 6 - 186) < 3 ? u - 1 : u + 1, tm3:i == null ? null : 23830 + i, tm3nama:i == null ? '' : `${46 + (i + 1) / 2 | 0}.${i % 2 ? 1 : 2}`, tm3xy:i == null ? null : tm(la, lo, 94.5 + 3 * i, .9999, 2e5, 15e5)}; };
  const ZONA = [32646, 32647, 32648, 32649, 32650, 32651, 32652, 32747, 32748, 32749, 32750, 32751, 32752, 32753, 32754];
  return {dari, utm, auto, ke, balik, faktor, TM3:Array.from({length:16}, (_, i) => 23830 + i), srgi, nama, ZONA, label:u => `SRGI2013 / ${nama(u)}`};
})();

// ---------- kode QR ----------
const DASAR14 = 'https://herdiprasetyolippoland-eng.github.io/lgip/field/', tautan14 = (j, k) => `${DASAR14}#${j}=${encodeURIComponent(k)}`;
const muat14 = (src, ada) => ada() ? Promise.resolve() : new Promise((y, t) => { const s = document.createElement('script'); s.src = src; s.onload = y; s.onerror = () => t(new Error('Komponen kode QR belum termuat. Coba lagi saat ada internet.')); document.head.append(s); });
const VD14 = location.pathname.includes('/web') ? '../field/vendor/' : 'vendor/', mat14 = async t => { await muat14(VD14 + 'qrcode.js', () => window.qrcode); const q = window.qrcode(0, 'M'); q.addData(t); q.make(); const n = q.getModuleCount(); return {n, gelap:(r, c) => q.isDark(r, c)}; };
const svg14 = async (t, s = 120) => { const m = await mat14(t), d = []; for (let r = 0; r < m.n; r++) for (let c = 0; c < m.n; c++) if (m.gelap(r, c)) d.push(`M${c + 4} ${r + 4}h1v1h-1z`); return `<svg viewBox="0 0 ${m.n + 8} ${m.n + 8}" width="${s}" height="${s}" shape-rendering="crispEdges" role="img" aria-label="Kode QR"><rect width="100%" height="100%" fill="#fff"/><path d="${d.join('')}" fill="#000"/></svg>`; };
// hasil pindai: tautan LGIP, atau kode yang diketik
const baca14 = s => { s = String(s || '').trim(); const m = s.match(/#(alat|ba)=([^&\s]+)/); if (m) return {j:m[1], k:decodeURIComponent(m[2]).toUpperCase()}; const b = s.toUpperCase().replace(/[\s-]/g, ''); if (/^[0-9A-HJKMNP-TV-Z]{12}$/.test(b)) return {j:'ba', k:b}; return /^[\w.\/-]{3,40}$/.test(s) ? {j:'alat', k:s.toUpperCase()} : null; };
const rapi14 = k => String(k).replace(/(.{4})(?=.)/g, '$1-');
window.CRS14N = CRS14.nama;
