// LINTANG Portal v3.2.1 — Batas blok dari berkas: KML, KMZ, SHP, DXF (ASCII), GeoJSON, LandXML
//   Satu berkas boleh berisi banyak poligon. Tiap poligon dicocokkan ke blok lewat namanya, lalu
//   disimpan sebagai draf lewat batas_masuk (fungsi yang sama dengan jalur CSV), sehingga
//   pemeriksaan otomatis dan pengesahan Section Head tetap berlaku. Tidak ada perubahan database.
const BATAS321 = (() => {
  const nrm = s => String(s || '').toUpperCase().replace(/[^A-Z0-9]/g, '');
  const anak = (e, n) => [...(e?.children || [])].filter(c => c.localName === n);
  // LandXML: Parcel (Line, Curve, IrregularLine) atau, bila tidak ada Parcel, CgPoint berurutan sebagai sudut.
  // Koordinat LandXML ditulis utara lalu timur; di sini dibalik menjadi [timur, utara].
  function landxml(t, nama) { const d = new DOMParser().parseFromString(t, 'text/xml'); if (d.querySelector('parsererror') || d.documentElement.localName !== 'LandXML') throw new Error(`${nama || 'Berkas'} bukan LandXML yang terbaca`);
    const ep = +(d.getElementsByTagNameNS('*', 'CoordinateSystem')[0]?.getAttribute('epsgCode') || 0) || null, P = {}, urut = [], o = [], lewat = [];
    const angka = s => String(s || '').trim().split(/\s+/).map(Number);
    for (const c of d.getElementsByTagNameNS('*', 'CgPoint')) { const v = angka(c.textContent); if (v.length >= 2 && isFinite(v[0]) && isFinite(v[1])) { const p = [v[1], v[0]]; if (c.getAttribute('name')) P[c.getAttribute('name')] = p; urut.push(p); } }
    const tk = e => { if (!e) return null; const r = e.getAttribute('pntRef'); if (r && P[r]) return P[r]; const v = angka(e.textContent); return v.length >= 2 && isFinite(v[0]) && isFinite(v[1]) ? [v[1], v[0]] : null; };
    const jarak = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
    for (const pc of d.getElementsByTagNameNS('*', 'Parcel')) { const cg = anak(pc, 'CoordGeom')[0]; if (!cg) continue; const r = [], nm = pc.getAttribute('name') || pc.getAttribute('desc') || ''; let rusak = '';
      const tambah = p => { if (p && (!r.length || jarak(r.at(-1), p) > 1e-4)) r.push(p); };
      for (const s of cg.children) { const a = tk(anak(s, 'Start')[0]), b = tk(anak(s, 'End')[0]); if (!a || !b) { rusak = 'ada ruas tanpa titik awal atau akhir'; break; } tambah(a);
        if (s.localName === 'Curve') { const c = tk(anak(s, 'Center')[0]); if (!c) { rusak = 'ada lengkung tanpa titik pusat'; break; } const a0 = Math.atan2(a[1] - c[1], a[0] - c[0]), R = jarak(a, c); let sw = Math.atan2(b[1] - c[1], b[0] - c[0]) - a0;
          if (s.getAttribute('rot') === 'cw') { while (sw >= 0) sw -= 2 * Math.PI; } else { while (sw <= 0) sw += 2 * Math.PI; } const k = Math.max(4, Math.ceil(Math.abs(sw) / 0.1)); for (let i = 1; i < k; i++) tambah([c[0] + R * Math.cos(a0 + sw * i / k), c[1] + R * Math.sin(a0 + sw * i / k)]); }
        else if (s.localName === 'IrregularLine') { const l2 = anak(s, 'PntList2D')[0], l3 = anak(s, 'PntList3D')[0], v = angka((l2 || l3)?.textContent), n = l3 && !l2 ? 3 : 2; for (let i = 0; i + 1 < v.length; i += n) if (isFinite(v[i]) && isFinite(v[i + 1])) tambah([v[i + 1], v[i]]); }
        tambah(b); }
      if (!rusak && r.length >= 3 && jarak(r[0], r.at(-1)) > 0.01) rusak = 'garisnya tidak tertutup';
      if (r.length > 1 && jarak(r[0], r.at(-1)) <= 0.01) r.pop();
      if (rusak || r.length < 3) { lewat.push(`${nm || 'Parcel tanpa nama'}: ${rusak || 'kurang dari 3 sudut'}`); continue; }
      o.push({name:nm.trim(), layer:'Parcel', epsg:ep, geom:{type:'Polygon', coordinates:[[...r, r[0]]]}}); }
    if (!o.length && urut.length >= 3) { const r = jarak(urut[0], urut.at(-1)) <= 0.01 ? urut.slice(0, -1) : urut; o.push({name:'', layer:'CgPoint', epsg:ep, geom:{type:'Polygon', coordinates:[[...r, r[0]]]}}); }
    return {poligon:o, lewat}; }
  const luasCincin = r => { let s = 0; for (let i = 0; i < r.length - 1; i++) s += r[i][0] * r[i + 1][1] - r[i + 1][0] * r[i][1]; return Math.abs(s / 2); };
  // luas kira-kira untuk pratinjau; luas resmi dihitung server
  const kira = f => { const R = f.geom.coordinates, derajat = Math.max(...R[0].map(c => Math.max(Math.abs(c[0]), Math.abs(c[1])))) <= 180, k = derajat ? 111320 * 110540 * Math.cos(R[0].reduce((a, c) => a + c[1], 0) / R[0].length * Math.PI / 180) : 1; return (luasCincin(R[0]) - R.slice(1).reduce((a, r) => a + luasCincin(r), 0)) * k; };
  async function baca(files) { const X = files.filter(f => /\.(xml|landxml)$/i.test(f.name)), Y = files.filter(f => !/\.(xml|landxml)$/i.test(f.name)); let o = [], lewat = [];
    for (const f of X) { const h = landxml(await f.text(), f.name); o.push(...h.poligon); lewat.push(...h.lewat); }
    if (Y.length) { try { o.push(...await BACAGEO.read(Y)); } catch (e) { if (!o.length) throw e; lewat.push(e.message); } }
    if (!o.length) throw new Error(lewat.length ? `Tidak ada poligon yang terbaca. ${lewat.slice(0, 3).join('; ')}` : 'Tidak ada poligon tertutup di berkas ini.');
    o.forEach(f => { f.derajat = Math.max(...f.geom.coordinates[0].map(c => Math.max(Math.abs(c[0]), Math.abs(c[1])))) <= 180; if (f.derajat && !f.epsg) f.epsg = 4326; f.sudut = f.geom.coordinates[0].length - 1; f.kira = kira(f); }); return {poligon:o, lewat}; }
  // nama poligon ke blok: ID lokasi, lalu kode, lalu nama; bila tidak ada yang persis, nama yang termuat dan hanya satu
  function cocok(nama, L) { const k = nrm(nama); if (!k) return ''; const a = L.filter(l => nrm(l.id_lokasi) === k); if (a.length === 1) return a[0].id; const b = L.filter(l => nrm(l.code) === k); if (b.length === 1) return b[0].id; const c = L.filter(l => nrm(l.name) === k); if (c.length === 1) return c[0].id;
    if (k.length < 5) return ''; const d = L.filter(l => [l.id_lokasi, l.name].some(x => { const n = nrm(x); return n.length >= 5 && (k.includes(n) || n.includes(k)); })); return d.length === 1 ? d[0].id : ''; }
  // poligon bertujuan sama digabung menjadi satu batas (MultiPolygon bila lebih dari satu bidang)
  function gabung(F, epsg) { const G = {}; F.filter(f => f.to).forEach(f => { const g = G[f.to] = G[f.to] || {e:f.epsg || epsg, c:[], n:[]}; if ((f.epsg || epsg) !== g.e) g.campur = true; g.c.push(f.geom.coordinates); g.n.push(f.name); });
    return Object.entries(G).map(([id, g]) => ({id, epsg:g.e, campur:!!g.campur, bidang:g.c.length, geojson:g.c.length === 1 ? {type:'Polygon', coordinates:g.c[0]} : {type:'MultiPolygon', coordinates:g.c}})); }
  return {landxml, baca, cocok, gabung, nrm};
})();

const U321 = {F:[], lewat:[], epsg:null, src:''};
const blok321 = () => (S.locAll || S.loc || []).filter(l => l.active !== false && l.area_code).sort((a, b) => (a.id_lokasi || a.code).localeCompare(b.id_lokasi || b.code));
window.unggah321 = () => { Object.assign(U321, {F:[], lewat:[], epsg:null, src:''});
  $('#modalBox').innerHTML = `<h1>Unggah batas blok dari berkas</h1><div class="sub">KML, KMZ, SHP (ZIP, atau pilih .shp, .dbf dan .prj sekaligus), DXF (ASCII), GeoJSON, atau LandXML. Satu berkas boleh berisi banyak poligon; nama tiap poligon adalah kode blok atau ID lokasinya. DWG tidak bisa dibaca langsung: simpan sebagai DXF dari Civil 3D.</div>
    <label for="u321_f">Berkas</label><input type="file" id="u321_f" multiple accept=".kml,.kmz,.zip,.shp,.dbf,.prj,.shx,.cpg,.dxf,.geojson,.json,.xml,.landxml"><div id="u321_b"></div>
    <div style="display:flex;gap:8px;justify-content:flex-end;margin-top:14px"><button class="ghost" onclick="closeModal()">Batal</button><button id="u321_s" disabled onclick="simpan321()">Simpan sebagai draf</button></div>`; $('#modal').style.display = 'flex';
  $('#u321_f').onchange = async e => { const B = $('#u321_b'); B.innerHTML = '<div class="empty">Membaca berkas…</div>'; $('#u321_s').disabled = true;
    try { const fs = [...e.target.files], h = await BATAS321.baca(fs), L = blok321(); U321.src = fs.map(f => f.name).join(', ').slice(0, 200); U321.lewat = h.lewat; U321.F = h.poligon; U321.epsg = null;
      U321.F.forEach(f => { f.to = BATAS321.cocok(f.name, L); }); if (U321.F.length === 1 && !U321.F[0].to && L.length === 1) U321.F[0].to = L[0].id; tabel321(); }
    catch (x) { B.innerHTML = `<div class="note">${esc(x.message)}</div>`; } }; };
window.tabel321 = () => { const L = blok321(), F = U321.F, tahu = F.every(f => f.epsg), ep0 = F.find(f => f.epsg)?.epsg, K = (B292.K || []).filter(k => k.aktif && k.kode !== 'S'), T = F.map((f, i) => [f, i]).sort((a, b) => (b[0].to ? 1 : 0) - (a[0].to ? 1 : 0) || b[0].kira - a[0].kira), show = T.slice(0, 80);
  if (!U321.epsg) U321.epsg = ep0 || 32748; const v = id => $('#' + id)?.value, k0 = v('u321_k') || 'D', m0 = v('u321_m') || 'digitasi_peta', t0 = v('u321_t') || '', c0 = v('u321_c') || '';
  $('#u321_b').innerHTML = `${U321.lewat.length ? `<div class="note" style="margin-top:10px">${U321.lewat.length} bagian tidak terbaca: ${esc(U321.lewat.slice(0, 4).join('; '))}</div>` : ''}
    <div class="grid two" style="margin-top:12px"><div><label for="u321_k">Kelas batas</label><select id="u321_k">${K.map(k => `<option value="${k.kode}" ${k.kode === k0 ? 'selected' : ''}>${k.kode} · ${esc(k.nama)}</option>`).join('')}</select></div>
      <div><label for="u321_m">Cara diperoleh</label><select id="u321_m">${MT292.map(([a, b]) => `<option value="${a}" ${a === m0 ? 'selected' : ''}>${esc(b)}</option>`).join('')}</select></div>
      <div><label for="u321_t">Tanggal ukur (wajib untuk kelas A dan B)</label><input type="date" id="u321_t" value="${esc(t0)}"></div>
      ${tahu ? `<div><label>Sistem koordinat</label><div style="padding:8px 0">${esc(BACAGEO.EPSG.find(e => e[0] === ep0)?.[1] || 'EPSG ' + ep0)} (dari berkas)</div></div>` : `<div><label for="u321_e">Sistem koordinat berkas</label><select id="u321_e" onchange="U321.epsg=+this.value">${BACAGEO.EPSG.map(([c, l]) => `<option value="${c}" ${c === U321.epsg ? 'selected' : ''}>${esc(l)}</option>`).join('')}</select></div>`}</div>
    <label for="u321_c">Catatan (sumber, nomor gambar, revisi)</label><input id="u321_c" value="${esc(c0)}">
    <div class="tb321">${table(show, [{l:'Poligon di berkas', f:([f, i]) => `<b>${esc(f.name || 'Tanpa nama ' + (i + 1))}</b>${f.layer ? `<div class="muted" style="font-size:11.5px">${esc(f.layer)}</div>` : ''}`}, {l:'Sudut', cls:'right', f:([f]) => f.sudut}, {l:'Luas kira-kira', cls:'right', f:([f]) => f.kira ? num(f.kira / 1e4, 3) + ' ha' : '—'},
      {l:'Menjadi batas blok', f:([f, i]) => `<select aria-label="Blok tujuan" onchange="U321.F[${i}].to=this.value;hitung321()"><option value="">— tidak dipakai —</option>${L.map(l => `<option value="${l.id}" ${l.id === f.to ? 'selected' : ''}>${esc(l.id_lokasi || l.code)} · ${esc(l.name)}</option>`).join('')}</select>`}])}</div>
    ${T.length > 80 ? `<div class="muted">Menampilkan 80 dari ${T.length} poligon.</div>` : ''}<div id="u321_i" class="muted" style="margin-top:6px"></div>`; hitung321(); };
window.hitung321 = () => { const G = BATAS321.gabung(U321.F, U321.epsg), n = U321.F.filter(f => f.to).length, x = U321.F.length - n, g = G.filter(q => q.bidang > 1).length;
  $('#u321_s').disabled = !G.length; $('#u321_i').textContent = G.length ? `${G.length} blok akan mendapat draf batas dari ${n} poligon${g ? `; ${g} blok terdiri dari beberapa bidang` : ''}${x ? `; ${x} poligon tidak dipakai` : ''}. Luas resmi dihitung server saat disimpan.` : 'Belum ada poligon yang cocok dengan blok. Pilih blok tujuan di kolom kanan.'; };
window.simpan321 = async () => { const L = blok321(), G = BATAS321.gabung(U321.F, U321.epsg), kelas = $('#u321_k').value, metode = $('#u321_m').value, tgl = $('#u321_t').value, I = $('#u321_i');
  if ('AB'.includes(kelas) && !tgl) return void (I.textContent = 'Kelas A dan B memerlukan tanggal ukur.');
  if ('AB'.includes(kelas) && !['gnss_rtk', 'gnss_statik', 'total_station'].includes(metode)) return void (I.textContent = 'Kelas A dan B hanya untuk batas yang diukur GNSS atau total station.');
  const c = G.find(q => q.campur); if (c) return void (I.textContent = 'Poligon untuk satu blok berasal dari sistem koordinat berbeda. Unggah terpisah.');
  $('#u321_s').disabled = true; const H = [];
  for (const [i, q] of G.entries()) { const l = L.find(x => x.id === q.id); I.textContent = `Menyimpan ${i + 1} dari ${G.length}: ${l.id_lokasi || l.code}…`;
    const {data, error} = await sb.rpc('batas_masuk', {p:{blok:l.id_lokasi || l.code, kelas, metode, tanggal_ukur:tgl || null, epsg:q.epsg, catatan:$('#u321_c').value || null, berkas:U321.src || null, geojson:q.geojson}});
    H.push({l, ok:!error, pesan:error ? error.message : `Draf versi ${data.versi}, ${ha292(data.luas_m2)} ha, ${data.jumlah_titik} sudut`, temuan:error ? 0 : (data.temuan || []).filter(t => t.tingkat !== 'catatan').length}); }
  const ok = H.filter(h => h.ok).length;
  $('#modalBox').innerHTML = `<h1>Hasil unggah batas</h1><div class="sub">${ok} dari ${H.length} blok tersimpan sebagai draf. Draf belum berlaku sampai disahkan Section Head.</div>
    <div class="tb321">${table(H, [{l:'Blok', f:h => `<b>${esc(h.l.id_lokasi || h.l.code)}</b><div class="muted" style="font-size:11.5px">${esc(h.l.name)}</div>`}, {l:'Hasil', f:h => h.ok ? esc(h.pesan) : `<span style="color:#C62828">Ditolak: ${esc(h.pesan)}</span>`}, {l:'Temuan', cls:'right', f:h => h.ok ? (h.temuan || 'tidak ada') : '—'}])}</div>
    <div style="display:flex;justify-content:flex-end;margin-top:14px"><button onclick="closeModal();go('batas292')">Tutup dan lihat draf</button></div>`; };
{ const f = PAGES.batas292; if (f) PAGES.batas292 = async m => { await f(m); try { const t = m.querySelector('.toolbar'); if (t && boleh292() && !t.querySelector('.b321')) t.querySelector('button')?.insertAdjacentHTML('afterend', '<button class="b321" onclick="unggah321()">Unggah dari berkas (KML, SHP, DXF, LandXML)</button>'); } catch (e) { console.warn(e); } }; }
document.head.insertAdjacentHTML('beforeend', '<style>.tb321{max-height:280px;overflow:auto;margin-top:10px}.tb321 select{max-width:280px}</style>');
