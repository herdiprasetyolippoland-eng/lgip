// LINTANG Field v3.14 (APK build 53) — berkas, titik, dan luas dihitung dari data, bukan diketik
const DR314 = {surface:'dari surface', batas:'dari poligon patok', titik:'dari sebaran titik di dalam batas'};
const kotak314 = o => `<div class="pr51" style="margin:6px 0">${[[nf(o.berkas), 'berkas data'], [nf(o.titik), 'titik'], [o.luas_m2 ? `${nf(o.luas_m2 / 1e4, 3)} ha` : '—', o.luas_m2 ? DR314[o.luas_dari] || 'luas' : 'luas belum ada']].map(([b, s]) => `<div><b>${b}</b><span>${s}</span></div>`).join('')}</div>`;
window.ukuran314 = async a => { const e = $('#uk314'); if (!e || !a?.id) return; const id = a.id, tulis = (o, ket) => { const x = $('#uk314'); if (x) x.innerHTML = `<label>Terhitung dari data</label>${o ? kotak314(o) : ''}<div class="muted">${ket}</div>`; };
  let o = await cacheGet('ukuran:' + id) || null; tulis(o, o ? 'Memeriksa angka terbaru.' : 'Memeriksa data job ini.');
  if (navigator.onLine) try { const {data, error} = await sb.rpc('job_ukuran', {p:id}); if (!error && data) { o = {titik:data.titik, berkas:data.berkas_ukur, luas_m2:data.luas_m2, luas_dari:data.luas_dari}; await cacheSet('ukuran:' + id, o); } } catch (x) { console.warn(x); }
  const d = await cacheGet('draf:' + id), siap = (d?.raw || []).reduce((s, f) => s + (f.qa?.n || 0), 0), n = d?.raw?.length || 0;
  tulis(o?.berkas ? o : null, `${n ? `${nf(n)} berkas, ${nf(siap)} titik menunggu dikirim di HP ini. ` : ''}${o?.berkas ? 'Angka ini masuk laporan dan KPI, tidak perlu diketik.' : 'Jumlah berkas, titik, dan luas terisi sendiri setelah data dikirim. Tidak perlu diketik.'}`); };
