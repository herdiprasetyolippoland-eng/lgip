// LGIP Portal v3.8.0 — Analisis Terrain memakai penampil teknis (vt_mesin.js, vt_gambar.js)
//   Surface dibaca dari LandXML yang sama dengan yang dibuka di Civil 3D; garis kode dan titik dari hasil ukur sumbernya.
//   Halaman lama tetap ada di tombol "Tabel dan berkas". Alat Data Prosesor (v3.8.0) ada di vt_alat.js; penyimpanannya lewat api370.
// Warna, jenis garis, dan tebal layer menurut Standar Drawing v1.1 (salinan layer_induk.json untuk layer yang dipakai kamus kode)
const LAYER370 = Object.fromEntries(Object.entries({
  '1,C,13':'V-SM02-HYD-FLOOD-PT-EXST',
  '1,C,18':'V-SM02-ROAD-ABUT-PT-EXST V-SM05-TOPW-PT-AB',
  '1,C,25':'V-SM01-MONU-TDT-PT-EXST V-SM02-BRK-RW-TOP-LN-EXST V-SM02-ROAD-BRDG-LN-EXST V-SM03-CHK-PT-EXST V-SM04-PEIL-PT-EXST V-SM06-ELP-PT-EXST V-SM06-HYDRANT-PT-EXST V-SM06-PANEL-PT-EXST V-SM06-TRAFO-PT-EXST V-SM07-BM-V-PT-EXST',
  '1,C,35':'V-SM06-TOWER-HV-PT-EXST',
  '1,CT,18':'V-SM02-ROAD-CNTR-LN-EXST',
  '1,D,18':'V-SM02-BRK-RW-TOE-LN-EXST',
  '1,DD,18':'V-SM06-CABLE-OH-LN-EXST',
  '1,H,18':'V-SM06-CABLE-UG-LN-EXST',
  '10,C,18':'V-SM02-BRK-CUT-TOP-LN-EXST',
  '10,D,18':'V-SM02-BRK-CUT-BOT-LN-EXST',
  '14,C,18':'V-SM02-PIT-PG-EXST',
  '2,C,13':'V-SM02-SPOT-HIGH-PT-EXST',
  '2,C,18':'V-SM05-LEVEL-AB-PT-AB',
  '2,C,25':'V-SM01-MONU-PT-EXST V-SM03-GCP-PT-EXST V-SM04-STK-CHECK-PT-EXST V-SM06-PJU-PT-EXST V-SM07-CP-H-PT-EXST',
  '250,CT,25':'V-SM02-ROAD-RAIL-LN-EXST',
  '252,C,18':'V-SM02-ROAD-CURB-TOP-LN-EXST',
  '253,C,13':'V-SM02-ROAD-CURB-FL-LN-EXST',
  '3,C,13':'V-SM02-SITE-FIELD-PG-EXST V-SM02-VEG-CLMP-PG-EXST',
  '3,C,18':'V-SM02-TREE-PT-EXST V-SM04-LOT-PT-EXST V-SM07-CHK-PT-EXST',
  '3,C,25':'V-SM01-MONU-NEW-PT-EXST V-SM02-TREE-L-PT-EXST',
  '3,D,13':'V-SM02-VEG-SHRB-PG-EXST',
  '3,DD,13':'V-SM02-VEG-ORCH-PG-EXST',
  '30,C,13':'V-SM02-ROAD-BUMP-LN-EXST',
  '30,C,18':'V-SM02-BRK-GEN-LN-EXST V-SM02-BRK-TOE-LN-EXST V-SM02-BRK-TOP-LN-EXST V-SM05-SUBG-PT-AB V-SM06-BILLBOARD-PT-EXST V-SM06-SIGN-PT-EXST',
  '30,C,25':'V-SM01-MONU-REC-PT-EXST V-SM07-TBM-PT-EXST',
  '32,C,18':'V-SM02-BRK-FILL-TOP-LN-EXST',
  '32,D,18':'V-SM02-BRK-FILL-TOE-LN-EXST',
  '33,D,9':'V-SM02-LC-OPEN-PG-EXST',
  '34,C,18':'V-SM02-BRK-LEVEE-TOP-LN-EXST',
  '34,C,25':'V-SM06-MH-SWR-PT-EXST V-SM06-STP-PG-EXST',
  '34,D,13':'V-SM02-BRK-LEVEE-TOE-LN-EXST V-SM02-ROAD-TRAIL-LN-EXST',
  '34,D,25':'V-SM06-PIPE-SWR-LN-EXST',
  '4,C,13':'V-SM02-SPOT-LOW-PT-EXST',
  '4,C,18':'V-SM02-BRK-DRAIN-TOP-LN-EXST V-SM03-TKO-PT-EXST V-SM05-INV-PT-AB V-SM06-DRAIN-INFL-PT-EXST V-SM06-DRAIN-INLT-PT-EXST V-SM06-DRAIN-OUTF-PT-EXST',
  '4,C,25':'V-SM01-MONU-ADM-PT-EXST V-SM02-WATER-EDGE-LN-EXST V-SM06-DRAIN-BOX-PT-EXST V-SM06-DRAIN-CULV-PT-EXST V-SM06-MH-PT-EXST',
  '4,D,13':'V-SM02-BRK-DRAIN-INV-LN-EXST V-SM02-BRK-POND-BED-LN-EXST',
  '4,DD,13':'V-SM02-SWAMP-PG-EXST',
  '4,H,25':'V-SM06-DRAIN-COVR-LN-EXST',
  '40,C,18':'V-SM02-STOCK-PG-EXST',
  '40,C,25':'V-SM06-VALVE-GAS-PT-EXST',
  '40,DD,25':'V-SM06-PIPE-GAS-LN-EXST',
  '42,C,13':'V-SM02-BRK-DIKE-LN-EXST',
  '42,D,13':'V-SM02-LC-PADDY-PG-EXST',
  '5,C,13':'V-SM02-HYD-WL-PT-EXST',
  '5,C,18':'V-SM04-GSB-PT-EXST V-SM06-WTR-MTR-PT-EXST',
  '5,C,25':'V-SM02-BRK-RIV-TOP-LN-EXST V-SM06-HYD-GATE-PT-EXST V-SM06-PIPE-WTR-LN-EXST V-SM06-VALVE-PT-EXST V-SM07-GNSS-BASE-PT-EXST',
  '5,D,13':'V-SM02-BRK-RIV-BED-LN-EXST',
  '6,C,18':'V-SM05-DEPTH-PT-AB V-SM06-CCTV-PT-EXST V-SM06-HH-PT-EXST V-SM06-TUGU-PT-EXST',
  '6,C,25':'V-SM01-BNDY-DISPUTE-PT-TEMP V-SM04-BWP-INF-PT-EXST V-SM04-BWP-UNIT-PT-EXST V-SM06-BTS-PT-EXST V-SM06-FENCE-LN-EXST V-SM06-GATE-PT-EXST V-SM06-POLE-TEL-PT-EXST',
  '6,D,18':'V-SM02-FENCE-LN-EXST',
  '6,D,25':'V-SM06-FIBER-LN-EXST',
  '6,D,35':'V-SM01-BNDY-SURV-LN-EXST',
  '7,C,13':'V-SM02-PNT-TOPO-PT-EXST',
  '7,C,9':'V-SM02-ROAD-MARK-LN-EXST',
  '8,C,0':'V-SM02-QA-VOID-PT-TEMP',
  '8,C,13':'V-SM02-PNT-TOPO-VEG-PT-EXST V-SM02-QA-NOTE-PT-TEMP V-SM02-QA-OBST-PT-TEMP V-SM02-QA-PHOTO-PT-TEMP V-SM02-QA-REP-PT-TEMP V-SM02-ROAD-PAVE-PG-EXST V-SM02-STRC-STAIR-LN-EXST',
  '8,C,18':'V-SM02-BRK-ROAD-LN-EXST V-SM02-ROAD-MEDN-LN-EXST',
  '8,C,25':'V-SM02-BLDG-PG-EXST V-SM06-BLDG-POST-PG-EXST',
  '8,DD,13':'V-SM02-SITE-GRAVE-PG-EXST',
  '82,D,9':'V-SM02-LC-LAWN-PG-EXST',
  '9,C,13':'V-SM02-ROAD-PARK-LN-EXST V-SM02-ROAD-WALK-LN-EXST',
  '9,D,13':'V-SM02-ROAD-SHLD-LN-EXST',
  '9,D,18':'V-SM02-BLDG-TEMP-PG-EXST',
  '9,H,13':'V-SM02-BLDG-RUIN-PG-EXST',
  '94,C,18':'V-SM02-VEG-FRST-PG-EXST',
}).flatMap(([w, k]) => { const [a, g, t] = w.split(','); return k.split(' ').map(n => [n, [+a, g, +t]]); }));
// lintang bujur ke UTM atau TM-3 (Transverse Mercator, deret Krueger orde 4; WGS84 dan SRGI2013)
const keTM370 = (lat, lon, epsg) => { const u = epsg >= 32601 && epsg <= 32660 ? [epsg - 32600, 0] : epsg >= 32701 && epsg <= 32760 ? [epsg - 32700, 1e7] : null, t = epsg >= 23830 && epsg <= 23845 ? epsg - 23830 : null; if (!u && t === null) return null; const l0 = (u ? u[0] * 6 - 183 : 94.5 + 3 * t) * Math.PI / 180, k0 = u ? .9996 : .9999, FE = u ? 5e5 : 2e5, FN = u ? u[1] : 15e5, a = 6378137, f = 1 / 298.257223563, n = f / (2 - f), n2 = n * n, n3 = n2 * n, n4 = n3 * n, A = a / (1 + n) * (1 + n2 / 4 + n4 / 64), al = [n / 2 - 2 * n2 / 3 + 5 * n3 / 16 + 41 * n4 / 180, 13 * n2 / 48 - 3 * n3 / 5 + 557 * n4 / 1440, 61 * n3 / 240 - 103 * n4 / 140, 49561 * n4 / 161280], e = Math.sqrt(f * (2 - f)), s = Math.sin(lat * Math.PI / 180), dl = lon * Math.PI / 180 - l0, T = Math.sinh(Math.atanh(s) - e * Math.atanh(e * s)), xi = Math.atan2(T, Math.cos(dl)), et = Math.asinh(Math.sin(dl) / Math.hypot(T, Math.cos(dl))); let X = et, Y = xi; al.forEach((q, i) => { const j = 2 * (i + 1); X += q * Math.cos(j * xi) * Math.sinh(j * et); Y += q * Math.sin(j * xi) * Math.cosh(j * et); }); return [FE + k0 * A * X, FN + k0 * A * Y]; };

const semua370 = async (buat, n = 1000) => { const O = []; for (let i = 0; ; i += n) { const d = await run(buat().range(i, i + n - 1)); O.push(...d); if (d.length < n || O.length >= 200000) return O; } };
async function mesin370(s, pusat) {
  const id = s.products?.landxml?.file_id || s.file_id, f = id && await run(sb.from('survey_files').select('bucket,storage_path').eq('id', id).maybeSingle()); if (!f) throw new Error('Berkas LandXML surface ini tidak ada.');
  const url = await signed({bucket:f.bucket, path:f.storage_path}); if (!url) throw new Error('Berkas LandXML tidak bisa dibuka dengan akun ini.'); const r = await fetch(url); if (!r.ok) throw new Error('Berkas LandXML gagal diunduh.'); const L = VTM.landxml(await r.text()); if (L.f.length < 3) throw new Error('Berkas LandXML tidak berisi surface TIN.');
  if (!pusat) { let a = 1e99, b = 1e99; for (let i = 0; i < L.v.length; i += 3) { a = Math.min(a, L.v[i]); b = Math.min(b, L.v[i + 1]); } pusat = [Math.floor(a / 100) * 100, Math.floor(b / 100) * 100]; }
  const V = Float64Array.from(L.v); for (let i = 0; i < V.length; i += 3) { V[i] -= pusat[0]; V[i + 1] -= pusat[1]; } return {m:VTM.mesin(V, Uint32Array.from(L.f)), pusat};
}
const ring370 = (g, epsg, p) => !g ? null : (g.type === 'Polygon' ? [g.coordinates] : g.type === 'MultiPolygon' ? g.coordinates : []).flat().map(r => r.map(([x, y]) => { const q = keTM370(y, x, epsg); return q && [q[0] - p[0], q[1] - p[1]]; })).filter(r => r.length > 3 && r.every(Boolean));
const JS370 = {EG:'Tanah asli', FG:'Rencana', AB:'As-built', DSM:'DSM', LIDAR:'LiDAR', IMPORT:'Impor Civil 3D'};
// penyimpanan untuk alat Data Prosesor. Hak akhir tetap diperiksa database
const api370 = (s, pid) => { const gr = async L => { await run(sb.rpc('surface_gorong', {p_surface:s.id, p_garis:L})); s.stats = {...(s.stats || {}), gorong:L}; }; const bisa = is('data_processor', 'team_leader', 'admin'), rp = (f, a) => run(sb.rpc(f, a)); return !bisa ? {riwayatUji:() => uji370(s.id)} : {
  gorong:gr, riwayatUji:() => uji370(s.id), simpanUji:d => rp('uji_surface_simpan', {p:{...d, surface_id:s.id}}),
  bangun:(t, k) => form(k ? 'Bangun surface dengan tepi yang dirapikan' : 'Bangun surface dengan perimeter', [{type:'html', html:`<p>${k ? `${num(k.n)} segitiga di tepi tidak ikut, luas berkurang ${num(k.luas, 0)} m².` : `Data ukur sampai ${num(t.boundary_buffer)} m di luar batas lahan ikut masuk surface.`} Surface ini tetap ada sebagai pembanding.</p>`}, {n:'name', l:'Nama surface baru', req:1, v:`${String(s.name).replace(/ (tepi rapi|dengan perimeter)( \d+)?$/, '')} ${k ? 'tepi rapi' : 'dengan perimeter'}`}],
    async d => { const p = {...(s.params || {}), name:d.name}; if (s.stats?.gorong?.length) p.gorong = s.stats.gorong; for (const [n, v] of Object.entries(t)) v ? p[n] = v : delete p[n]; await rp('enqueue_job', {p_project:pid, p_kind:'terrain', p_inputs:s.source_file_ids || [], p_params:p}); toast('Surface baru masuk antrean pemrosesan'); }, 'Bangun'),
  catatan:{daftar:() => run(sb.from('catatan_terrain').select('*').eq('surface_id', s.id).order('nomor')), simpan:d => rp('catatan_terrain_simpan', {p:{...d, surface_id:s.id}}), kirim:j => rp('catatan_terrain_kirim', {p_surface:s.id, p_job:j}), tutup:(id, b) => rp('catatan_terrain_tutup', {p_id:id, p_batal:!!b}),
    job:async () => (await run(sb.from('assignments').select('id,job_code,assigned_to').eq('project_id', pid).eq('category', 'lapangan').not('status', 'in', '(approved,cancelled)').order('created_at', {ascending:false}))).filter(a => a.assigned_to).map(a => ({...a, pic:userName(a.assigned_to)}))}}; };
const uji370 = async id => (await run(sb.from('uji_surface').select('id,at,oleh,jumlah,le90_m,rmse_m,kelas,interval_m').eq('surface_id', id).order('at', {ascending:false}).limit(10))).map(u => ({...u, waktu:fmtDT(u.at), nama:userName(u.oleh)}));
{ const lama = PAGES.terrain; if (lama) { PAGES.terrain = async m => {
    if (S._t370 === 'lama') { await lama(m); const h = m.querySelector('h1'); h?.insertAdjacentHTML('afterend', '<div class="toolbar"><button onclick="S._t370=\'\';go(\'terrain\')">Kembali ke gambar</button></div>'); return; }
    const pid = projSel(), surfs = pid ? await run(sb.from('surfaces').select('*').eq('project_id', pid).order('created_at', {ascending:false})) : []; if (!surfs.length) return lama(m);
    const s = surfs.find(x => x.id === S._surf) || surfs[0], bisa = is('data_processor', 'team_leader', 'admin'); m.innerHTML = '<div id="vt370" class="card" style="padding:0;border:0"><div class="empty" style="padding:40px">Memuat surface.</div></div>'; const el = m.querySelector('#vt370');
    try { const P = S.projects.find(p => p.id === pid) || {}, epsg = +s.crs_epsg || +P.utm_epsg || 32748, src = s.source_file_ids || [];
      const [{m:M, pusat}, titik, kamus, batas, atur] = await Promise.all([mesin370(s), src.length ? semua370(() => sb.from('survey_points').select('point_no,easting,northing,elevation,code,line_no,ctrl').in('file_id', src).order('id')).catch(() => []) : [], run(sb.from('survey_code_dictionary').select('code,description,cad_layer,geom_type,surface').eq('active', true)).catch(() => []), run(sb.from('projects').select('boundary,crs_horizontal,crs_vertical').eq('id', pid).maybeSingle()).catch(() => null), run(sb.from('ref_batas_validasi').select('kode,nilai').like('kode', 'perimeter%')).catch(() => [])]);
      if (!m.isConnected || !el.isConnected) return; const K = {}; for (const k of kamus) K[String(k.code).toLowerCase()] = {nama:String(k.description || k.code).replace(/\s*\([^)]*\)/g, '').replace(/\s*\/\s*[^:]+(?=:)/, '').trim(), layer:k.cad_layer, w:LAYER370[k.cad_layer] || [8, 'C', 13], j:k.geom_type, s:k.surface};
      const [E0, N0] = pusat, R = titik.map(t => ({...t, easting:t.easting - E0, northing:t.northing - N0})), garis = VTM.garisKode(R, k => K[k] && K[k].j !== 'point'), B = ring370(batas?.boundary, epsg, pusat), pr = s.params || {}, iv = +pr.contour_minor || .5;
      const T = R.map(t => ({x:t.easting, y:t.northing, z:t.elevation, no:t.point_no || '', k:String(t.code || '').toLowerCase().replace(/^ab-/, '')})).filter(t => t.z != null && (!K[t.k] || K[t.k].s !== 'none' || ['bm', 'cp', 'tbm'].includes(t.k)));
      const kep = `<select data-surf aria-label="Surface">${surfs.map(x => `<option value="${x.id}" ${x.id === s.id ? 'selected' : ''}>${esc(x.name)}</option>`).join('')}</select>`;
      const an = s.stats?.anomali || {}, aksi = `<h3>Surface</h3><table><tr><td>Nama</td><td>${esc(s.name)}</td></tr><tr><td>Jenis</td><td>${esc(JS370[s.kind] || s.kind)}</td></tr><tr><td>Tahap</td><td>${st(s.stage)}</td></tr><tr><td>Dibuat</td><td>${fmtDT(s.created_at)}</td></tr><tr><td>Titik janggal</td><td>${num(an.spike || 0)}</td></tr><tr><td>Segitiga dipangkas</td><td>${num(s.stats?.tin?.segitiga_dipangkas || 0)}</td></tr></table>
        <h3>Proyek</h3><select data-proj aria-label="Proyek">${projOpts().map(([v, l]) => `<option value="${v}" ${v === pid ? 'selected' : ''}>${esc(l)}</option>`).join('')}</select><h3>Olah</h3><div class="bar">${bisa ? `<button class="b" onclick="jobForm('terrain')">Bangun surface</button><button class="b" onclick="jobForm('surface_compare',{base:'${s.id}'})">Volume</button><button class="b" onclick="jobForm('civil3d_export',{surface:'${s.id}'})">Paket Civil 3D</button>${an.spike ? `<button class="b" onclick="ulang341('${s.id}')">Bangun ulang tanpa titik janggal</button>` : ''}` : ''}<button class="b" onclick="S._t370='lama';go('terrain')">Tabel dan berkas</button></div>`;
      const v = VTG.pasang(el, {gorong:s.stats?.gorong, nama:s.name, berkas:String(s.name).replace(/[^\w-]+/g, '_').slice(0, 60), jenis:s.kind, m:M, E0, N0, titik:T, garis, kamus:K, batas:B?.length ? B : null, crs:batas?.crs_horizontal || `EPSG:${epsg}`, vd:batas?.crs_vertical || '', iv, tiap:Math.max(1, Math.round((+pr.contour_major || iv * 5) / iv)), kepala:kep, aksi, aturan:Object.fromEntries((atur || []).map(a => [{perimeter_kali:'kali', perimeter_min_m:'min', perimeter_dalam_m:'dalam'}[a.kode], +a.nilai]).filter(a => a[0])), api:api370(s, pid), proyek:P.code || '', pengguna:S.me?.full_name || '',
        lain:surfs.filter(x => x.id !== s.id).map(x => ({id:x.id, nama:`${x.name} (${JS370[x.kind] || x.kind})`})), muatLain:async id => { const x = surfs.find(q => q.id === id); return {m:(await mesin370(x, pusat)).m, nama:x.name, jenis:x.kind}; }});
      window.VT370 = v; el.addEventListener('change', e => { if (e.target.dataset.surf !== undefined) { S._surf = e.target.value; go('terrain'); } if (e.target.dataset.proj !== undefined) { S._p34 = e.target.value; S._surf = null; go('terrain'); } });
      const tinggi = () => { if (!v.A.isConnected) return removeEventListener('resize', tinggi); v.A.style.height = Math.max(420, innerHeight - v.A.getBoundingClientRect().top - scrollY - 10) + 'px'; }; tinggi(); addEventListener('resize', tinggi); if (S._menu370 !== 1) v.A.classList.add('penuh'); requestAnimationFrame(() => { tinggi(); v.muat(); });
      el.addEventListener('click', e => { if (e.target.closest('[data-a=penuh]')) { S._menu370 = v.A.classList.contains('penuh') ? 0 : 1; tinggi(); requestAnimationFrame(() => { v.pas(); v.segar(); }); } });
    } catch (e) { console.warn(e); if (!el.isConnected) return; el.innerHTML = `<div style="padding:20px"><p>${esc(e.message || 'Surface tidak bisa dibuka.')}</p><button onclick="S._t370='lama';go('terrain')">Buka tampilan lama</button></div>`; } }; } }
// di dalam penampil, petunjuk tombol hanya dari penampil sendiri; pencarian label umum bisa salah makna
addEventListener('load', () => { const f = window.jelas18; if (f) window.jelas18 = e => e?.closest?.('.vt') ? e.dataset.ket || null : f(e); });
