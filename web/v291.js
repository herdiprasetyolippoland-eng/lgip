// LINTANG Portal v2.9.1 — wilayah kerja Regional, Kawasan, Blok; klasifikasi blok sebagai atribut terpisah
const W291 = {reg:[], klas:[], r:''};
{ const f = loadMaster; loadMaster = async function () { const r = await f(); try { const [a, b] = await Promise.all([sb.from('ref_regional').select('*').order('urut'), sb.from('ref_klas_blok').select('*').order('urut')]); W291.reg = a.data || []; W291.klas = b.data || []; } catch (e) { console.warn(e); } return r; }; }
const reg291 = k => W291.reg.find(r => r.kode === k), kaw291 = c => (S.areas || []).find(a => a.code === c), klas291n = k => W291.klas.find(x => x.kode === k);
const klasTag291 = k => { const x = klas291n(k); return x ? `<span class="tag kl291 kl291-${esc(k.slice(0, 2))}" title="${esc(x.nama)} (${esc(x.kelompok)})">${esc(k)}</span>` : ''; };

// ---------- Data induk ----------
if (typeof DI11 === 'object') {
  DI11.regional = ['Wilayah dan proyek', 'Regional', 'ref_regional', 'kode', {u:'urut', tambah:1, awal:{aktif:true, urut:50}, ket:'Tingkat teratas wilayah kerja. Kode tiga huruf menjadi bagian depan ID lokasi dan tidak bisa diganti.', simpan:r => { if (r.kode) r.kode = r.kode.toUpperCase().replace(/[^A-Z]/g, '').slice(0, 3); }},
    [['kode', 'Kode', 'text', null, {...T1k, h:'3 huruf'}], ['nama', 'Nama regional', 'text', null, T1w], ['region_id', 'Tim bawaan', 'sel', tim11, T1w], ['urut', 'Urutan', 'num', null, T1], ['aktif', 'Aktif', 'bool', null, T1]]];
  DI11.klasblok = ['Wilayah dan proyek', 'Klasifikasi blok', 'ref_klas_blok', 'kode', {u:'urut', tambah:1, awal:{aktif:true, urut:50}, ket:'Existing, Landbank, Future Development, Active Development. Klasifikasi adalah atribut blok; tidak ikut dalam ID lokasi.'},
    [['kode', 'Kode', 'text', null, T1k], ['nama', 'Nama klasifikasi', 'text', null, T1w], ['kelompok', 'Kelompok', 'text', null, T1w], ['urut', 'Urutan', 'num', null, T1], ['aktif', 'Aktif', 'bool', null, T1]]];
  if (DI11.kawasan) { DI11.kawasan[4].ket = 'Tiap kawasan berada di bawah satu regional. Kode kawasan tiga huruf menjadi bagian tengah ID lokasi.'; const C = DI11.kawasan[5];
    if (!C.some(c => c[0] === 'regional_kode')) C.splice(2, 0, ['regional_kode', 'Regional', 'sel', () => W291.reg.map(r => [r.kode, `${r.kode}, ${r.nama}`]), T1w], ['kode3', 'Kode kawasan (3 huruf)', 'text', null, {...T1w, h:'Bagian tengah ID lokasi'}]);
    const s = DI11.kawasan[4].simpan; DI11.kawasan[4].simpan = (r, baru) => { s?.(r, baru); if (r.kode3) r.kode3 = r.kode3.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 3); }; }
  if (DI11.blok) { const C = DI11.blok[5], i = C.findIndex(c => c[0] === 'area_code'); if (i >= 0) C[i][3] = () => S.areas.map(a => [a.code, `${a.regional_kode ? a.regional_kode + ' · ' : ''}${a.name}`]);
    if (!C.some(c => c[0] === 'klas')) C.splice(i + 1, 0, ['klas', 'Klasifikasi', 'sel', () => W291.klas.filter(k => k.aktif).map(k => [k.kode, `${k.kode}, ${k.nama}`]), T1w]);
    if (!C.some(c => c[0] === 'id_lokasi')) C.splice(0, 0, ['id_lokasi', 'ID lokasi', 'text', null, {...T1w, h:'Terisi sendiri dari regional, kawasan dan kode blok; tidak perlu diketik'}]);
    DI11.blok[4].ket = 'ID lokasi = REGIONAL-KAWASAN-BLOK dan terisi sendiri. Kode blok menjadi bagian kode job, jadi sebaiknya tidak diganti. Klasifikasi bisa diubah kapan saja.';
    const s = DI11.blok[4].simpan; DI11.blok[4].simpan = (r, baru) => { s?.(r, baru); delete r.id_lokasi; delete r.area_lama; }; }
}

// ---------- halaman Wilayah kerja: regional, ID lokasi, klasifikasi ----------
window.klas291 = async (id, v) => { await run(sb.from('ref_location').update({klas:v || null}).eq('id', id)); const l = (S.locAll || S.loc || []).find(x => x.id === id); if (l) l.klas = v || null; toast('Klasifikasi tersimpan'); };
window.saringReg291 = v => { W291.r = v; go('wilayah'); };
const hias291 = m => { if (!W291.reg.length || !m.isConnected) return; const L = S.locAll || S.loc || [];
    for (const c of m.querySelectorAll('.card.wk')) { const h = c.querySelector('h2'); if (!h || c.dataset.w291) continue; c.dataset.w291 = '1'; const kd = (c.querySelector('button[onclick^="wkArea("]')?.getAttribute('onclick').match(/'([^']+)'/) || [])[1], a = (S.areas || []).find(x => x.code === kd) || (S.areas || []).find(x => x.name === h.firstChild?.textContent.trim()), r = a && reg291(a.regional_kode), bungkus = c.closest('details') || c;
      if (r) { (bungkus.querySelector(':scope > summary') || h).insertAdjacentHTML('afterbegin', `<span class="rg291">${esc(r.nama)}</span>`); c.dataset.reg = r.kode; } else c.dataset.reg = '';
      if (W291.r && c.dataset.reg !== W291.r) bungkus.style.display = 'none';
      for (const e of c.querySelectorAll('.mono.muted')) { const t = e.firstChild; if (!t || t.nodeType !== 3) continue; const kode = t.textContent.trim().split(' ')[0], l = L.find(x => x.code === kode && (!a || x.area_code === a.code)); if (!l) continue;
        if (l.id_lokasi) t.textContent = t.textContent.replace(kode, l.id_lokasi);
        e.insertAdjacentHTML('beforeend', isSH() ? ` <select class="ks291" aria-label="Klasifikasi ${esc(l.name)}" onchange="klas291('${l.id}', this.value)"><option value="">klasifikasi</option>${W291.klas.filter(k => k.aktif || k.kode === l.klas).map(k => `<option value="${esc(k.kode)}" ${k.kode === l.klas ? 'selected' : ''} title="${esc(k.nama)}">${esc(k.kode)}</option>`).join('')}</select>` : ' ' + klasTag291(l.klas || '')); } }
    const tb = m.querySelector('.toolbar'); if (tb && isSH() && !tb.querySelector('#rg291s')) tb.insertAdjacentHTML('afterbegin', `<select id="rg291s" aria-label="Regional" onchange="saringReg291(this.value)"><option value="">Semua regional</option>${W291.reg.filter(r => r.aktif).map(r => `<option value="${esc(r.kode)}" ${W291.r === r.kode ? 'selected' : ''}>${esc(r.nama)}</option>`).join('')}</select>`); };
// kartu kawasan dibungkus lipatan setelah halaman selesai digambar, jadi hiasan dipasang sesudahnya
{ const f = PAGES.wilayah; if (f) PAGES.wilayah = async m => { await f(m); setTimeout(() => { try { hias291(m); } catch (e) { console.warn(e); } }, 0); }; }
document.head.insertAdjacentHTML('beforeend', `<style>
 .rg291{display:inline-block;margin-right:8px;padding:1px 8px;border-radius:10px;background:var(--soft,#EEF2F7);color:var(--ink2,#44546A);font-size:12px;font-weight:500;vertical-align:middle}
 .ks291{width:auto;min-height:26px;padding:1px 4px;font-size:11.5px;font-family:inherit;margin-left:4px} .kl291{font-size:11px}
</style>`);
