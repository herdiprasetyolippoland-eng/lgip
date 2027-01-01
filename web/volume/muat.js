// LINTANG v3.28.0: menyiapkan data layar Owner Estimate dan opname, lalu memuat model 3D dan layarnya.
//   volume.html?id=<uuid>  data nyata lewat volume_data(), memakai sesi masuk Portal dan hak akses database
//   volume.html?contoh     data tiruan dari volume/contoh.json, tanpa masuk
(async () => {
  const $ = i => document.getElementById(i), V = '3280', G = window.LGIP_CONFIG || {}, qs = new URLSearchParams(location.search), id = qs.get('id');
  const berhenti = (t, a) => { $('mt').innerHTML = ''; $('mt').append(t); if (a) { const e = document.createElement('p'); e.innerHTML = a; $('mt').append(e); } };
  const skrip = u => new Promise((ok, no) => { const s = document.createElement('script'); s.src = u + '?v=' + V; s.onload = ok; s.onerror = () => no(new Error('Berkas ' + u + ' tidak bisa dimuat')); document.body.append(s); });
  const tampil = async D => { window.DATA = D; $('mt').hidden = true; $('isi').hidden = false; for (const u of ['volume/pdf.js', 'volume/model3d.js', 'volume/layar.js']) await skrip(u); if (!window.SIAP3D) throw new Error('Model 3D tidak bisa dibuka. Peramban ini tidak menyediakan WebGL'); };
  const biner = (s, T) => { const b = Uint8Array.from(atob(s), c => c.charCodeAt(0)); return new T(b.buffer); };
  const K = ['PD', 'PB', 'KD', 'RB', 'GAL', 'TIM'];
  const cincin = g => !g ? [] : g.type === 'Polygon' ? g.coordinates : g.type === 'MultiPolygon' ? g.coordinates.flat() : [];
  const didalam = (x, y, R) => { let c = false; for (const r of R) for (let i = 0, j = r.length - 1; i < r.length; j = i++) { const [a, b] = r[i], [p, q] = r[j]; if ((b > y) !== (q > y) && x < (p - a) * (y - b) / (q - b) + a) c = !c; } return c; };

  // bentuk jawaban volume_data menjadi data layar
  window.susunData = (H, aku) => {
    const o = H.oe, r = o.ringkas, z = r.z, sr = r.sel_m, nx = r.nx, ny = r.ny, LX = nx * sr, LY = ny * sr, op = H.opname.filter(x => x.ringkas), NO = op.length;
    const tinggi = (s, ganti) => { const k = biner(s, Uint16Array), f = new Float32Array(k.length); for (let i = 0; i < k.length; i++) f[i] = k[i] === 65535 ? ganti ? ganti[i] : NaN : z.z0 + k[i] / 200; return f; };
    const Z = {z0:tinggi(z.topo)}; Z.zd = tinggi(z.rencana); op.forEach((x, i) => Z['z' + (i + 1)] = tinggi(x.ringkas.z.ukur, Z['z' + i]));
    for (let i = 0; i < Z.z0.length; i++) if (Z.zd[i] !== Z.zd[i]) for (const k in Z) Z[k][i] = NaN;
    const v = {}, L = q => Float32Array.from(biner(q, Int32Array), a => a / 10); for (const k of K) v[k + 'o'] = L(r.lapis[k + 'o']); op.forEach((x, i) => { for (const k of K) v[k + 's' + (i + 1)] = L(x.ringkas.lapis[k + 's']); for (const k of ['GAL', 'TIM']) v[k + 'l' + (i + 1)] = L(x.ringkas.lapis[k + 'l']); });
    const N = nx * ny, kelas = new Uint8Array(N), buka = new Uint8Array(N).fill(99), veg = new Uint8Array(N).fill(1), a = o.aturan, usul = H.basah.filter(b => !b.dipastikan), RU = usul.flatMap(b => cincin(b.geom_m)); let pot = 0, sg = [0, 0, 0], st = [0, 0, 0];
    for (let c = 0; c < N; c++) { const d = v.PDo[c], w = v.PBo[c], x = (c % nx + .5) * sr, y = (Math.floor(c / nx) + .5) * sr; if (d + w <= 0) continue;
      kelas[c] = w > d ? v.RBo[c] > .5 * w * a.replacement_basah_m ? 2 : 3 : v.KDo[c] > .5 * d * a.kupas_darat_m ? 1 : 4; if (kelas[c] === 2 || kelas[c] === 3) veg[c] = 4; else if (RU.length && didalam(r.x0 + x, r.y0 + y, RU)) { kelas[c] = kelas[c] === 1 ? 6 : 7; pot += d; }
      for (let n = NO; n; n--) if (v['PDs' + n][c] + v['PBs' + n][c] > .5 * (d + w)) buka[c] = n; for (const [s, q] of [[sg, v.GALo[c]], [st, v.TIMo[c]]]) { s[0] += q; s[1] += q * x; s[2] += q * y; } }
    let lo = Infinity, hi = -Infinity; for (const k in Z) for (const q of Z[k]) if (q === q) { if (q < lo) lo = q; if (q > hi) hi = q; } if (!(hi > lo)) { lo -= .5; hi = lo + 1; }
    const OE = Object.fromEntries(H.item.map(i => [i.item, +i.oe])), per = x => Object.fromEntries(x.item.map(i => [i.item, {sah:+i.sah, lewat:+i.lewat, luas:+i.luas_m2 || 0, batas:+i.batas || 0}]));
    const KL = {}, ALS = {}, noBA = {}; op.forEach((x, n) => { for (const i of x.item) { if (i.klaim != null) KL[n + 1 + i.item] = +i.klaim; if (i.alasan) ALS[n + 1 + i.item] = i.alasan; } if (x.no_berita_acara) noBA[n + 1] = x.no_berita_acara; });
    return {NYATA:true, id:o.id, kode:o.kode, versi:o.versi, nama:o.nama, proyek:o.proyek, status:o.status, LX, LY, DN:z.d, DC:sr, E0:r.x0, N0:r.y0, NO, TGL:[null, ...op.map(x => x.tgl_ukur)], z:Z, v, kelas, buka, veg, phn:[], air:null, pK:[], pB:H.basah.filter(b => b.dipastikan).flatMap(b => cincin(b.geom_m)).map(q => q.map(([x, y]) => [x - r.x0, y - r.y0])),
      ZC:(lo + hi) / 2, DAS:lo - Math.max(3, (hi - lo) * .35), EL:[lo, hi], luas:+o.luas_m2, cakupan:+o.cakupan_pct, aturan:a, crs:'EPSG:' + o.epsg, datum:(o.datum_tinggi || 'Belum dicatat') + (o.datum_sintetis ? ', nilai BM sintetis' : ''), sintetis:o.datum_sintetis, mutu:r.mutu, KL, ALS, noBA, boleh:['data_processor', 'team_leader', 'admin'].includes(aku.role), kunci:['team_leader', 'admin'].includes(aku.role),
      opn:op.map(x => ({id:x.id, urut:x.urut, status:x.status, cakupan:+x.cakupan_pct, mutu:x.ringkas.mutu, no:x.no_berita_acara})), pihak:[{n:['team_leader', 'admin'].includes(aku.role) ? aku.full_name || '' : '', j:'Section Head Land Surveyor'}, {n:o.penyetuju_qs || '', j:'Quantity Surveyor'}, {n:'', j:'Kontraktor pelaksana'}],
      R:{OE, opn:op.map(x => ({...per(x), hist:x.ringkas.mutu?.sebaran})), basah_galian:+o.basah_galian_m2 || 0, darat_galian:+o.darat_galian_m2 || 0, potensi:pot, angkut:sg[0] && st[0] ? Math.hypot(sg[1] / sg[0] - st[1] / st[0], sg[2] / sg[0] - st[2] / st[0]) : 0}};
  };

  try {
    if (qs.has('contoh')) { const q = await fetch('volume/contoh.json?v=' + V); if (!q.ok) throw new Error('Contoh tidak bisa dimuat'); return await tampil(await q.json()); }
    if (!/^[0-9a-f-]{36}$/i.test(id || '')) return berhenti('Pilih Owner Estimate dari Portal.', '<a href="index.html#volume">Buka Portal</a>');
    const sb = supabase.createClient(G.SUPABASE_URL, G.SUPABASE_ANON_KEY), {data:{session}} = await sb.auth.getSession(); if (!session) return berhenti('Masuk ke Portal dulu, lalu buka lagi halaman ini.', '<a href="index.html#volume">Masuk ke Portal</a>');
    const [{data:aku}, {data:H, error}] = await Promise.all([sb.from('profiles').select('full_name,role').eq('id', session.user.id).maybeSingle(), sb.rpc('volume_data', {p:id})]); if (error) throw error;
    if (!H.oe.ringkas?.z) return berhenti('Volume masih dihitung. Buka lagi beberapa menit lagi.', '<a href="index.html#volume">Kembali ke Portal</a>');
    const D = window.susunData(H, aku || {}), pesan = (t, salah) => { const e = $('kpesan') || Object.assign(document.createElement('div'), {id:'kpesan', role:'status'}); e.style.cssText = `position:fixed;right:18px;bottom:18px;z-index:9;max-width:420px;padding:12px 16px;border-radius:10px;color:#fff;background:${salah ? '#A32020' : '#17603f'}`; e.textContent = t; document.body.append(e); clearTimeout(pesan.t); pesan.t = setTimeout(() => e.remove(), salah ? 7000 : 2500); };
    window.simpanKlaim = async (n, k, v, als) => { const p = D.opn[n - 1]; if (!p || p.status !== 'draf' || v == null) return; const {error:e} = await sb.rpc('opname_klaim', {p:p.id, p_item:k, p_klaim:v, p_disepakati:null, p_alasan:als || null}); pesan(e ? 'Belum tersimpan: ' + e.message : 'Klaim tersimpan', !!e); };
    window.kunciStatus = (n, siap) => { const e = $('kcb'), p = D.opn[n - 1]; e.hidden = !p; if (!p) return; if (p.status === 'disepakati') { e.innerHTML = '<b>Opname ini sudah disepakati dan terkunci.</b>'; return; } if (!D.kunci) { e.innerHTML = '<span class=ket>Opname dikunci Section Head sesudah berita acara ditandatangani.</span>'; return; }
      e.innerHTML = `<h3 style="margin-top:0">Kunci opname</h3><p class=ket style="margin-top:0">Lakukan sesudah berita acara ditandatangani semua pihak. Klaim dan volumenya tidak bisa diubah lagi.</p><button type=button class=kc id=kunciB ${siap && !D.sintetis ? '' : 'disabled'}>Kunci Opname ${p.urut}</button>${D.sintetis ? '<p class=ket>Menunggu nilai BM asli.</p>' : ''}`;
      $('kunciB').onclick = async () => { const no = $('bno').value.trim(); if (!no) return pesan('Isi nomor berita acara dulu.', true); if (!confirm(`Kunci Opname ${p.urut} dengan berita acara ${no}?`)) return; const {error:x} = await sb.rpc('opname_sepakati', {p:p.id, p_ba:no}); if (x) return pesan(x.message, true); location.reload(); }; };
    await tampil(D);
  } catch (e) { console.error(e); $('isi').hidden = true; $('mt').hidden = false; berhenti('Halaman tidak bisa dibuka: ' + (e.message || e), '<a href="index.html#volume">Kembali ke Portal</a>'); }
})();
