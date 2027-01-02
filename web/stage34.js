// =====================================================================
// LINTANG v0.2.0 — Tahap 3 & 4 di Portal
//   04 Antrean Pemrosesan · 06 Analisis Terrain (2D & 3D)
//   07 Analisis Spasial · 09 Pemantauan Masterplan · Layer Referensi
//   08 Integrasi Civil 3D (paket keluar / impor hasil desain)
// Memakai fungsi bersama dari index.html (sb, S, run, form, table, tag, st, meter, makeMap, …)
// =====================================================================

// ---------- menu ----------
MENU.portal.splice(2, 0, ['Terrain & Analisis', [
  ['jobs', '04 Antrean Pemrosesan', ['data_processor','team_leader','head_geodetic','admin']],
  ['terrain', '06 Analisis Terrain', null],
  ['analysis', '07 Analisis Spasial', null],
  ['masterplan', '09 Pemantauan Masterplan', null],
  ['layers', 'Layer Referensi', null],
]]);

const JOBK = {ingest:'Baca titik (ingest)', layer_import:'Impor layer vektor', transform:'Transformasi CRS / geoid', terrain:'Bangun surface (terrain)',
  surface_compare:'Bandingkan surface / volume', civil3d_export:'Paket ke Civil 3D', civil3d_import:'Impor hasil Civil 3D'};
const POINT_FMT = ['CSV','TXT','XLS','XLSX','DXF','LANDXML','LAS','LAZ'];
const VECTOR_FMT = ['SHP','ZIP','GEOJSON','KML','GPKG','DXF'];
const LAYER_CAT = ['orthofoto','citra','masterplan','landbank','batas_legal','batas_ukur','tata_guna','jalan','utilitas','sungai_sempadan','breakline','rencana','lainnya'];
const num2 = v => num(v, 2);

// tombol di Repositori Data
window.stage34Buttons = r => {
  if (r.metadata?.product) return `<span class="tag t-info">produk: ${esc(r.metadata.product)}</span> `;
  let b = '';
  if (r.stage === 'raw' && ['XLS','XLSX','DXF','LANDXML','LAS','LAZ'].includes(r.format)) b += `<button class="sm" onclick="jobForm('ingest',{inputs:['${r.id}'],project:'${r.project_id}'})">Baca titik</button> `;
  if (r.stage === 'raw' && VECTOR_FMT.includes(r.format)) b += `<button class="sm ghost" onclick="jobForm('layer_import',{inputs:['${r.id}'],project:'${r.project_id}'})">Impor layer</button> `;
  if (POINT_FMT.includes(r.format)) {
    b += `<button class="sm ghost" onclick="jobForm('transform',{inputs:['${r.id}'],project:'${r.project_id}'})">Transformasi</button> `;
    b += `<button class="sm" onclick="jobForm('terrain',{inputs:['${r.id}'],project:'${r.project_id}'})">Surface</button> `;
  }
  if (r.stage === 'raw' && ['LANDXML','DXF'].includes(r.format)) b += `<button class="sm ghost" onclick="jobForm('civil3d_import',{inputs:['${r.id}'],project:'${r.project_id}'})">Impor Civil 3D</button> `;
  return b;
};

// ---------- realtime status pekerjaan ----------
(function () {
  const ch = sb.channel('lgip-jobs').on('postgres_changes', {event:'UPDATE', schema:'public', table:'processing_jobs'}, p => {
    const j = p.new;
    if (j.status !== p.old?.status && (j.status === 'done' || j.status === 'failed'))
      toast(`${JOBK[j.kind]}: ${j.status === 'done' ? 'selesai' : 'GAGAL'} — ${j.message || ''}`, j.status === 'failed');
    if (S.page === 'jobs') go('jobs');
  }).subscribe();
})();

// =====================================================================
// FORMULIR PEKERJAAN
// =====================================================================
async function projectFiles(pid, filter, lolos) {
  const rows = (await run(sb.from('survey_files').select('id,file_name,std_name,format,stage,metadata,qa_release_at').eq('project_id', pid).order('uploaded_at', {ascending:false}).limit(500))).filter(filter || (() => true));
  if (!lolos) return rows.map(f => [f.id, `${f.std_name || f.file_name} (${({raw:'RAW', processed:'hasil olah', validated:'lolos QA/QC', approved:'disetujui', archived:'arsip'})[f.stage] || f.stage})`]);
  // v3.37.0: hanya berkas yang lolos QA/QC, sama dengan yang diterima server
  const Q = {}; for (const r of await run(sb.from('qaqc_runs').select('file_id,result,run_at').eq('project_id', pid).order('run_at', {ascending:false}).limit(1000))) Q[r.file_id] ||= r.result;
  const L = rows.filter(f => ['validated', 'approved'].includes(f.stage) || f.qa_release_at || ['pass', 'conditional'].includes(Q[f.id]));
  return L.map(f => [f.id, `${f.std_name || f.file_name}${Q[f.id] === 'conditional' ? ', lolos bersyarat' : ''}`]);
}
async function projectSurfaces(pid) {
  return (await run(sb.from('surfaces').select('id,name,kind,stage').eq('project_id', pid).order('created_at', {ascending:false})))
    .map(s => [s.id, `${s.name} — ${s.kind} (${s.stage})`]);
}
async function projectLayers(pid, cat) {
  let q = sb.from('spatial_layers').select('id,name,category,feature_count,attr_fields,project_id').order('created_at', {ascending:false});
  const lama = typeof layerLama3481 === 'function' ? await layerLama3481() : new Map();
  return (await run(q)).filter(l => (!l.project_id || l.project_id === pid) && (!cat || l.category === cat) && lama.get(l.id)?.status !== 'diganti').map(l => ({...l, versi:lama.get(l.id)?.versi}));
}
const projSel = () => S._p34 || S._repoProject || S.projects[0]?.id;

window.jobForm = async (kind, pre = {}) => {
  const pid = pre.project || projSel();
  if (!pid) return toast('Buat proyek dulu', true);
  const P = S.projects.find(p => p.id === pid);
  const inputs = pre.inputs || [], perJob = ['terrain','surface_compare','civil3d_export','civil3d_import'].includes(kind), inRoom = S.page === 'room' && S.R?.proyek.id === pid ? S.room : '';
  const jobs60 = perJob ? await run(sb.from('assignments').select('id,job_code,title').eq('project_id', pid).not('status', 'in', '(cancelled)').order('created_at', {ascending:false})) : [];
  const head = {type:'html', html:`<p class="muted" style="font-size:12.5px">Proyek <b>${esc(P.code)}</b> · EPSG ${P.utm_epsg}. Pekerjaan dijalankan worker di server; hasil masuk Repositori sebagai versi <b>hasil olah</b> dengan jejak asal-usul.</p>`};
  let fields = [head, ...(perJob ? [{n:'_job', l:'Job', type:'select', req:1, v:inRoom || pre.job || (jobs60.length === 1 ? jobs60[0].id : ''), opts:jobs60.map(j => [j.id, `${j.job_code} — ${j.title}`]), hint:'Hasilnya tersimpan di job ini'}] : [])], build;
  if (kind === 'ingest') {
    fields.push({n:'inputs', l:'Berkas mentah', type:'multi', req:1, v:inputs, opts: await projectFiles(pid, f => f.stage === 'raw' && POINT_FMT.includes(f.format))},
      {type:'row', items:[{n:'source_epsg', l:'EPSG sumber', type:'number', v:P.utm_epsg, hint:'4326 bila lat/lon (N=lat, E=lon)'},
                          {n:'thin_cell', l:'Penipisan LAS/LAZ (m)', type:'number', step:'0.1', v:2}]},
      {n:'ground_only', l:'LAS: hanya kelas ground (2) bila tersedia', type:'checkbox', v:true});
    build = d => [d.inputs, {source_epsg:+d.source_epsg, thin_cell:+d.thin_cell, ground_only:d.ground_only}];
  } else if (kind === 'layer_import') {
    fields.push({n:'inputs', l:'Berkas vektor (SHP .zip / GeoJSON / KML / GPKG / DXF)', type:'multi', req:1, v:inputs, opts: await projectFiles(pid, f => VECTOR_FMT.includes(f.format))},
      {type:'row', items:[{n:'name', l:'Nama layer'}, {n:'category', l:'Kategori', type:'select', req:1, v:'masterplan', opts:LAYER_CAT}]},
      {type:'row', items:[{n:'name_field', l:'Kolom nama fitur', hint:'mis. NAMA / BLOK'}, {n:'category_field', l:'Kolom kelas', hint:'mis. GUNA_LAHAN'}]},
      {n:'source_epsg', l:'EPSG bila berkas tanpa .prj / DXF', type:'number', v:P.utm_epsg});
    build = d => [d.inputs, {name:d.name, category:d.category, name_field:d.name_field, category_field:d.category_field, source_epsg:+d.source_epsg}];
  } else if (kind === 'transform') {
    const grids = ((await sb.storage.from('reference').list('geoid')).data || []).filter(x => /\.tif+$/i.test(x.name)).map(x => ['geoid/' + x.name, x.name]);
    fields.push({n:'inputs', l:'Berkas titik', type:'select', req:1, v:inputs[0], opts: await projectFiles(pid, f => POINT_FMT.includes(f.format) && !f.metadata?.product)},
      {n:'source_epsg', l:'EPSG sumber koordinat', type:'number', v:P.utm_epsg, hint:`Hasil selalu di EPSG proyek ${P.utm_epsg}`},
      {type:'row', items:[{n:'geoid', l:'Grid geoid (bucket reference/geoid)', type:'select', opts:grids, hint:grids.length?'':'Unggah grid dulu di Antrean Pemrosesan'},
                          {n:'mode', l:'Arah koreksi', type:'select', v:'ellipsoid_to_orthometric', opts:[['ellipsoid_to_orthometric','h elipsoid → H ortometrik (H = h − N)'],['orthometric_to_ellipsoid','H → h (h = H + N)']]}]});
    build = d => [[d.inputs], Object.assign({source_epsg:+d.source_epsg}, d.geoid ? {geoid:{bucket:'reference', path:d.geoid, mode:d.mode}} : {})];
  } else if (kind === 'terrain') {
    const bl = await projectLayers(pid, 'breakline');
    fields.push({n:'inputs', l:'Berkas titik yang sudah lolos QA/QC', type:'multi', req:1, v:inputs, opts: await projectFiles(pid, f => f.stage !== 'raw' && POINT_FMT.includes(f.format) && !f.metadata?.product, true)},
      {type:'row', items:[{n:'name', l:'Nama surface', v:`EG ${P.code}`, req:1}, {n:'kind', l:'Jenis', type:'select', req:1, v:'EG', opts:[['EG','EG — existing ground'],['DSM','DSM — permukaan atas'],['LIDAR','LiDAR']]}]},
      {type:'row', items:[{n:'cell', l:'Ukuran sel DTM (m, kosong = otomatis)', type:'number', step:'0.05'}, {n:'max_edge', l:'Sisi segitiga maks (m, pangkas tepi)', type:'number', step:'1'}]},
      {type:'row', items:[{n:'contour_minor', l:'Interval kontur minor (m)', type:'number', step:'0.05', v:0.5}, {n:'contour_major', l:'Interval kontur mayor (m)', type:'number', step:'0.05', v:2.5}]},
      {type:'row', items:[{n:'boundary', l:'Batas surface', type:'select', v:'project', opts:[['project','Batas proyek'],['none','Tepi titik (TIN)']]}, {n:'boundary_buffer', l:'Ikutkan data di luar batas sampai (m)', type:'number', v:0}]},
      {n:'breakline_layer_id', l:'Layer breakline (opsional)', type:'select', opts: bl.map(l => [l.id, `${l.name} (${l.feature_count})`])},
      {n:'breakline_file_ids', l:'Berkas breakline DXF / LandXML (opsional)', type:'multi', opts: await projectFiles(pid, f => ['DXF','LANDXML'].includes(f.format))},
      {n:'exclude_codes', l:'Kode titik yang TIDAK masuk surface', v:'PHN,TL,BGN', hint:'pisahkan koma — mis. pohon, tiang, atap bangunan'},
      {type:'html', html:'<h2>Kesesuaian lahan & anomali</h2>'},
      {type:'row', items:[{n:'s1', l:'S1: lereng maks (%)', type:'number', v:8}, {n:'s2', l:'S2: lereng maks (%)', type:'number', v:15}]},
      {type:'row', items:[{n:'s3', l:'S3: lereng maks (%)', type:'number', v:25}, {n:'flood', l:'Elevasi rawan genangan (m, opsional)', type:'number', step:'0.01'}]},
      {type:'row', items:[{n:'anomaly_min_abs', l:'Titik janggal: selisih minimum (m)', type:'number', step:'0.05', v:0.3}, {n:'steep_pct', l:'Segitiga curam > (%)', type:'number', v:100}]});
    build = d => [d.inputs, {name:d.name, kind:d.kind, cell:d.cell?+d.cell:null, max_edge:d.max_edge?+d.max_edge:null,
      contour_minor:+d.contour_minor, contour_major:+d.contour_major, boundary:d.boundary, boundary_buffer:+d.boundary_buffer||0,
      breakline_layer_id:d.breakline_layer_id, breakline_file_ids:d.breakline_file_ids,
      exclude_codes:(d.exclude_codes||'').split(',').map(x=>x.trim()).filter(Boolean),
      suitability:{s1_max_slope:+d.s1, s2_max_slope:+d.s2, s3_max_slope:+d.s3, flood_elevation:d.flood?+d.flood:null},
      anomaly_min_abs:+d.anomaly_min_abs, steep_pct:+d.steep_pct}];
  } else if (kind === 'surface_compare') {
    const sf = await projectSurfaces(pid);
    fields.push({n:'base', l:'Surface dasar (mis. EG / survey lama)', type:'select', req:1, v:pre.base, opts:sf},
      {type:'row', items:[{n:'comp', l:'Surface pembanding (FG / survey baru)', type:'select', opts:sf}, {n:'design', l:'…atau elevasi rencana datar (m)', type:'number', step:'0.001'}]},
      {type:'row', items:[{n:'cell', l:'Sel hitung (m)', type:'number', step:'0.05', v:0.5}, {n:'boundary', l:'Batas', type:'select', v:'project', opts:[['project','Batas proyek'],['none','Seluruh surface']]}]},
      {type:'row', items:[{n:'thr', l:'Ambang perubahan signifikan (m)', type:'number', step:'0.01', v:0.10}, {n:'name', l:'Nama perhitungan'}]});
    build = d => { if (!d.comp && d.design === null) throw new Error('Pilih surface pembanding atau isi elevasi rencana');
      return [[], {base_surface_id:d.base, compare_surface_id:d.comp, design_elevation:d.design===null?null:+d.design, cell:+d.cell, boundary:d.boundary, change_threshold:+d.thr, name:d.name}]; };
  } else if (kind === 'civil3d_export') {
    fields.push({n:'surface', l:'Surface', type:'select', req:1, v:pre.surface, opts: await projectSurfaces(pid)},
      {type:'row', items:[{n:'title', l:'Judul produk serahan'}, {n:'due', l:'Tenggat desain', type:'date'}]},
      {n:'mk', l:'Catat sebagai produk serahan (status: dikirim ke Civil 3D)', type:'checkbox', v:true});
    build = d => [[], {surface_id:d.surface, title:d.title, due_date:d.due, create_deliverable:d.mk}];
  } else if (kind === 'civil3d_import') {
    const dl = await run(sb.from('deliverables').select('id,title,civil3d_status').eq('project_id', pid).in('civil3d_status', ['sent_to_civil3d','design_in_progress']));
    fields.push({n:'inputs', l:'Berkas hasil Civil 3D (LandXML 1.2 / DXF 3DFACE) — unggah dulu di Repositori', type:'select', req:1, v:inputs[0],
        opts: await projectFiles(pid, f => f.stage === 'raw' && ['LANDXML','DXF'].includes(f.format))},
      {type:'row', items:[{n:'kind', l:'Jenis surface', type:'select', v:'IMPORT', req:1, opts:[['IMPORT','Surface impor lain (bukan rencana)']]}, {n:'surface_name', l:'Nama surface di LandXML (opsional)'}]},
      {n:'base', l:'Bandingkan dengan EG (untuk validasi Δz & volume)', type:'select', opts: await projectSurfaces(pid)},
      {n:'deliverable', l:'Produk serahan terkait (status → kembali dari Civil 3D)', type:'select', opts: dl.map(x => [x.id, x.title])},
      {n:'cell', l:'Sel hitung volume (m)', type:'number', step:'0.05', v:0.5});
    build = d => [[d.inputs], {kind:d.kind, surface_name:d.surface_name, base_surface_id:d.base, deliverable_id:d.deliverable, cell:+d.cell}];
  }
  form(JOBK[kind], fields, async d => {
    const [inp, params] = build(d); if (d._job) params.assignment_id = d._job;
    Object.keys(params).forEach(k => (params[k] === null || params[k] === undefined || params[k] === '') && delete params[k]);
    await run(sb.rpc('enqueue_job', {p_project:pid, p_kind:kind, p_inputs:inp || [], p_params:params}));
    toast('Pekerjaan masuk antrean — worker akan memprosesnya'); go('jobs');
  }, 'Jalankan');
};

// =====================================================================
// 04 ANTREAN PEMROSESAN
// =====================================================================
PAGES.jobs = async m => {
  const rows = await run(sb.from('processing_jobs').select('*').order('requested_at', {ascending:false}).limit(150));
  const dur = r => r.started_at ? Math.round(((r.finished_at ? new Date(r.finished_at) : new Date()) - new Date(r.started_at)) / 1000) + ' dtk' : '—';
  m.innerHTML = `<h1>Antrean Pemrosesan Data</h1>
   <div class="sub">Pekerjaan berat (TIN, DTM, kontur, volume, LandXML, LAS, geoid) dijalankan worker Python di server, bukan di browser. Status diperbarui langsung.</div>
   <div class="toolbar"><select id="jk">${Object.entries(JOBK).map(([k, l]) => `<option value="${k}">${l}</option>`).join('')}</select>
     <button onclick="jobForm($('#jk').value)">+ Pekerjaan baru</button>
     <button class="ghost" onclick="geoidUpload()">Unggah grid geoid / referensi</button></div>
   <div class="card">${table(rows, [
     {l:'Diminta', f:r => `${fmtDT(r.requested_at)}<div class="muted" style="font-size:11px">${esc(userName(r.requested_by))}</div>`},
     {l:'Proyek', f:r => esc(S.projects.find(p => p.id === r.project_id)?.code)}, {l:'Pekerjaan', f:r => esc(JOBK[r.kind])},
     {l:'Status', f:r => ({queued:tag('Antre','info'), running:tag('Berjalan','warn'), done:tag('Selesai','good'), failed:tag('Gagal','crit'), cancelled:tag('Batal','info')})[r.status]},
     {l:'Progres', f:r => meter(r.progress, r.status === 'failed' ? 'crit' : r.status === 'done' ? 'good' : null)},
     {l:'Pesan', f:r => `<span style="font-size:12.5px">${esc(r.message || '')}</span>`}, {l:'Durasi', f:dur},
     {l:'', f:r => `<button class="sm ghost" onclick="jobLog('${r.id}')">Log</button> ` +
        (r.status === 'queued' ? `<button class="sm ghost" onclick="jobAct('cancel_job','${r.id}')">Batal</button>` : '') +
        (['failed','cancelled'].includes(r.status) ? `<button class="sm" onclick="jobAct('retry_job','${r.id}')">Ulangi</button>` : '') +
        (r.status === 'done' && r.kind === 'terrain' ? `<button class="sm" onclick="S._surf='${r.result?.surface_id}';S._p34='${r.project_id}';go('terrain')">Lihat</button>` : '')}
   ], 'Belum ada pekerjaan')}</div>
   <div class="card muted" style="font-size:12.5px">Pekerjaan yang antre lebih dari ±10 menit berarti worker belum terpicu. Lihat panduan bagian "Worker" (pengaturan pemicu GitHub di Supabase).</div>`;
};
window.jobLog = async id => {
  const j = await run(sb.from('processing_jobs').select('*').eq('id', id).single());
  $('#modalBox').innerHTML = `<h1>${esc(JOBK[j.kind])}</h1><div class="sub">${st(j.status)} · worker ${esc(j.worker || '—')} · percobaan ${j.attempts}</div>
    <h2>Parameter</h2><pre class="sum" style="max-height:160px;overflow:auto">${esc(JSON.stringify(j.params, null, 1))}</pre>
    ${j.result ? `<h2>Hasil</h2><pre class="sum" style="max-height:220px;overflow:auto">${esc(JSON.stringify(j.result, null, 1))}</pre>` : ''}
    <h2>Log</h2><pre class="sum" style="max-height:260px;overflow:auto;font-family:ui-monospace,monospace;font-size:12px">${esc(j.log || '')}</pre>
    <div style="text-align:right;margin-top:12px"><button onclick="closeModal()">Tutup</button></div>`;
  $('#modal').style.display = 'flex';
};
window.jobAct = async (fn, id) => { await run(sb.rpc(fn, {p_job:id})); toast('Tercatat'); go('jobs'); };
window.geoidUpload = () => form('Unggah berkas referensi', [
  {type:'html', html:'<p class="muted" style="font-size:12.5px">Grid geoid (GeoTIFF undulasi N, mis. INAGeoid2020 dari BIG) dipakai pekerjaan Transformasi. Disimpan di bucket <b>reference/geoid/</b>.</p>'},
  {n:'file', l:'Berkas GeoTIFF', type:'file', accept:'.tif,.tiff', req:1}
], async d => { const f = d.file[0];
  const up = await sb.storage.from('reference').upload('geoid/' + f.name.replace(/[^\w.\-]+/g, '_'), f, {upsert:true}); if (up.error) throw up.error;
  toast('Grid tersimpan: geoid/' + f.name); }, 'Unggah');

// =====================================================================
// 06 TERRAIN INTELLIGENCE
// =====================================================================
const OVL = {elevation:'Elevasi + hillshade', hillshade:'Hillshade', slope:'Kelas lereng', landform:'Bentuk lahan (TPI)', suitability:'Kesesuaian lahan'};
PAGES.terrain = async m => {
  const pid = projSel();
  const surfs = pid ? await run(sb.from('surfaces').select('id,name,kind,stage,created_at,z_min,z_max,area_2d_m2').eq('project_id', pid).order('created_at', {ascending:false})) : [];
  const sid = surfs.find(s => s.id === S._surf) ? S._surf : surfs[0]?.id;
  const s = sid ? await run(sb.from('surfaces').select('*').eq('id', sid).single()) : null;
  const cmps = pid ? await run(sb.from('surface_comparisons').select('*').eq('project_id', pid).order('created_at', {ascending:false})) : [];
  const canP = is('data_processor','team_leader','admin');
  m.innerHTML = `<h1>Analisis Terrain</h1><div class="sub">Surface TIN (Delaunay terbatas + breakline, linear tanpa penghalusan) — DTM, kontur, lereng, aspek, hillshade, bentuk lahan, kesesuaian, anomali, volume.</div>
   <div class="toolbar"><select onchange="S._p34=this.value;S._surf=null;go('terrain')">${projOpts().map(([v, l]) => `<option value="${v}" ${v === pid ? 'selected' : ''}>${esc(l)}</option>`).join('')}</select>
     <select onchange="S._surf=this.value;go('terrain')">${surfs.map(x => `<option value="${x.id}" ${x.id === sid ? 'selected' : ''}>${esc(x.name)} · ${x.kind} · ${x.stage}</option>`).join('') || '<option>— belum ada surface —</option>'}</select>
     ${canP ? `<button onclick="jobForm('terrain')">+ Bangun surface</button>` : ''}
     ${s && canP ? `<button class="ghost" onclick="jobForm('surface_compare',{base:'${s.id}'})">Volume / perubahan</button><button class="ghost" onclick="jobForm('civil3d_export',{surface:'${s.id}'})">Paket Civil 3D</button>` : ''}
     ${s ? `<button class="ghost" onclick="view3d('${s.id}')">Model 3D</button>` : ''}</div>
   ${!s ? '<div class="card empty">Belum ada surface. Bangun dari berkas titik di Repositori (tombol "Surface") atau tombol di atas.</div>' : terrainBody(s, cmps)}`;
  if (s) await terrainMap(s, cmps);
};
function terrainBody(s, cmps) {
  const t = s.stats || {}, an = t.anomali || {};
  const k = (l, v, sub) => `<div class="kpi"><div class="l">${l}</div><div class="v" style="font-size:21px">${v}</div><div class="s">${sub || ''}</div></div>`;
  const cls = (rows) => table(rows || [], [{l:'Kelas', k:'kelas'}, {l:'Luas (ha)', cls:'right', f:r => num(r.luas_m2 / 1e4, 3)}, {l:'Porsi', f:r => meter(r.persen)}]);
  return `<div class="grid kpis">
     ${k('Tahap', st(s.stage), s.method || '')}
     ${k('Elevasi', `${num2(s.z_min)} – ${num2(s.z_max)}`, `rata ${num2(s.z_mean)} · relief ${num2(t.relief_m)} m`)}
     ${k('Luas 2D', num(s.area_2d_m2 / 1e4, 3) + ' ha', `3D ${num(s.area_3d_m2 / 1e4, 3)} ha (rasio ${num(t.rasio_3d_2d, 4)})`)}
     ${k('TIN', num(s.n_triangles) + ' segitiga', `${num(s.n_points)} simpul · ${s.n_breaklines || 0} breakline · sel DTM ${s.cell_size} m`)}
     ${k('Lereng rata-rata', num(t.lereng_rata_pct, 1) + '%', 'tertimbang luas segitiga')}
     ${k('Anomali', an.jumlah ?? 0, `${an.spike || 0} spike · ${an.segitiga_curam || 0} segitiga curam`)}
   </div>
   <div class="card" style="margin-top:12px"><div class="toolbar" style="margin-bottom:8px">
      ${Object.entries(OVL).map(([v, l], i) => `<label class="chk"><input type="radio" name="ovl" value="${v}" ${i === 0 ? 'checked' : ''}>${l}</label>`).join('')}
      <label class="chk"><input type="checkbox" id="cnt" checked>Kontur</label>
      <label class="chk"><input type="checkbox" id="anm" checked>Anomali</label>
      <span class="muted">Opasitas</span><input type="range" id="opa" min="0" max="100" value="85" style="width:110px"></div>
      <div id="tmap" class="map" style="height:520px"></div><div id="tleg" style="margin-top:8px;font-size:12px"></div></div>
   <div class="grid two">
     <div class="card"><h2 style="margin-top:0">Kelas lereng (eksak per segitiga)</h2>${cls(t.kelas_lereng)}</div>
     <div class="card"><h2 style="margin-top:0">Kesesuaian lahan</h2>${cls(t.kesesuaian)}
       <div class="muted" style="font-size:11.5px;margin-top:6px">Aturan: S1 lereng ≤ ${t.kesesuaian_parameter?.s1_max_slope ?? 8}%, S2 ≤ ${t.kesesuaian_parameter?.s2_max_slope ?? 15}%, S3 ≤ ${t.kesesuaian_parameter?.s3_max_slope ?? 25}% atau lembah; N lebih curam${t.kesesuaian_parameter?.flood_elevation != null ? ` atau elevasi < ${t.kesesuaian_parameter.flood_elevation} m` : ''}.</div></div>
     <div class="card"><h2 style="margin-top:0">Bentuk lahan (indeks posisi topografi)</h2>${cls(t.bentuk_lahan)}</div>
     <div class="card"><h2 style="margin-top:0">Arah hadap lereng (aspek)</h2>${cls(t.kelas_aspek)}</div>
     <div class="card"><h2 style="margin-top:0">Hipsometri (sebaran luas per elevasi)</h2>${table(t.hipsometri || [], [{l:'Elevasi (m)', f:r => `${num2(r.dari)} – ${num2(r.sampai)}`}, {l:'Luas (ha)', cls:'right', f:r => num(r.luas_m2 / 1e4, 3)}, {l:'Porsi', f:r => meter(r.persen)}])}
       <div class="muted" style="font-size:12px;margin-top:6px">Persentil: ${Object.entries(t.persentil || {}).map(([a, b]) => `${a} ${num2(b)}`).join(' · ')} · σ ${num2(s.z_std)} m</div></div>
     <div class="card"><h2 style="margin-top:0">Berkas produk</h2><div id="tfiles" class="muted">Memuat…</div>
       ${t.validasi_impor ? `<h2>Validasi impor Civil 3D</h2>${table(t.validasi_impor, [{l:'Cek', k:'cek'}, {l:'Hasil', f:r => tag(r.hasil, r.hasil === 'OK' ? 'good' : r.hasil === 'GAGAL' ? 'crit' : 'warn')}, {l:'Rincian', k:'rincian'}])}` : ''}
       ${t.tin ? `<h2>Kualitas triangulasi</h2><div style="font-size:12.5px">Titik masuk ${num(t.tin.titik_masuk)} · duplikat XY dibuang ${num(t.tin.titik_duplikat_xy)} · titik Steiner (perpotongan breakline) ${num(t.tin.titik_steiner)} · segitiga dipangkas ${num(t.tin.segitiga_dipangkas)} · batas: ${esc(t.batas || '-')}</div>` : ''}</div>
   </div>
   <div class="card"><h2 style="margin-top:0">Anomali terrain</h2><div id="tanom">Memuat…</div></div>
   <div class="card"><h2 style="margin-top:0">Volume galian / timbunan & deteksi perubahan</h2>${table(cmps, [
     {l:'Perhitungan', f:r => `<b>${esc(r.name)}</b><div class="muted" style="font-size:11px">sel ${r.cell_size} m · ${esc(r.boundary_source || '')} · ${fmtDT(r.created_at)}</div>`},
     {l:'Galian (m³)', cls:'right', f:r => num(r.cut_m3, 1)}, {l:'Timbunan (m³)', cls:'right', f:r => num(r.fill_m3, 1)}, {l:'Netto (m³)', cls:'right', f:r => `<b>${num(r.net_m3, 1)}</b>`},
     {l:'Luas galian / timbunan (m²)', cls:'right', f:r => `${num(r.cut_area_m2)} / ${num(r.fill_area_m2)}`},
     {l:'Berubah > ambang', cls:'right', f:r => r.stats?.perubahan_signifikan_m2 != null ? num(r.stats.perubahan_signifikan_m2) + ' m²' : '—'},
     {l:'Galian / timbunan di atas ambang (m³)', cls:'right', f:r => r.stats?.galian_di_atas_ambang_m3 != null ? `<b>${num(r.stats.galian_di_atas_ambang_m3, 1)} / ${num(r.stats.timbunan_di_atas_ambang_m3, 1)}</b><div class="muted" style="font-size:11px">selisih > ${num(r.stats.ambang_perubahan_m, 2)} m</div>` : '—'},
     {l:'', f:r => `<button class="sm ghost" onclick="showDiff('${r.id}')">Peta selisih</button>`}], 'Belum ada perhitungan volume')}
     <div class="muted" style="font-size:12px;margin-top:6px">Metode grid TIN-ke-TIN (interpolasi linear di pusat sel). Kolom galian dan timbunan menghitung semua selisih, termasuk derau ukur beberapa sentimeter yang di lahan luas menumpuk menjadi volume semu; kolom di atas ambang hanya menghitung selisih yang melewati ambang, jadi lebih tepat untuk dua survei lapangan. Lapisan yang lebih tipis dari ambang tidak terhitung di sana. Untuk elevasi rencana datar tanpa batas, hasil juga dibandingkan dengan integrasi eksak per segitiga (setara TIN volume Civil 3D).</div></div>`;
}
async function signed(prod) { if (!prod?.path) return null; const {data} = await sb.storage.from(prod.bucket).createSignedUrl(prod.path, 3600); return data?.signedUrl; }
async function terrainMap(s, cmps) {
  const map = makeMap('tmap'); S._tmap = map;
  const P = s.products || {};
  let ov = null;
  const setOv = async key => {
    if (ov) map.removeLayer(ov);
    const p = P[key + '_png']; const url = await signed(p);
    if (url) { ov = L.imageOverlay(url, p.bounds, {opacity:$('#opa').value / 100}).addTo(map); ov.bringToBack(); if (!map._fitted) { map.fitBounds(p.bounds); map._fitted = 1; } }
    legend(key, P.legend || {});
  };
  document.querySelectorAll('input[name=ovl]').forEach(r => r.onchange = () => setOv(r.value));
  $('#opa').oninput = e => ov && ov.setOpacity(e.target.value / 100);
  await setOv('elevation');
  const many = s.stats?.tin && s.n_triangles > 200000;
  const cg = await run(sb.rpc('surface_contours_geojson', {p_surface:s.id, p_major_only:!!many}));
  const cl = L.geoJSON(cg, {style:f => ({color:f.properties.major ? '#5a3a1a' : '#8a6a44', weight:f.properties.major ? 1.6 : 0.7, opacity:.9})})
    .bindTooltip(l => `Kontur ${num2(l.feature.properties.z)} m`, {sticky:true}).addTo(map);
  $('#cnt').onchange = e => e.target.checked ? cl.addTo(map) : map.removeLayer(cl);
  const an = await run(sb.from('terrain_anomalies').select('id,kind,severity,point_no,z,value,message,lat,lon').eq('surface_id', s.id).limit(1000));
  const ag = L.layerGroup().addTo(map);
  an.filter(a => a.lat != null).forEach(a => L.circleMarker([a.lat, a.lon], {radius:6, color:'#0b1626', weight:2, fillColor:a.kind === 'spike_vertex' ? '#d0434c' : '#d99a1e', fillOpacity:1})
    .bindTooltip(`${esc(a.point_no || '')} ${esc(a.message)}`).addTo(ag));
  $('#anm').onchange = e => e.target.checked ? ag.addTo(map) : map.removeLayer(ag);
  $('#tanom').innerHTML = table(an, [{l:'Jenis', f:r => r.kind === 'spike_vertex' ? tag('Spike simpul', 'crit') : tag('Segitiga curam', 'warn')}, {l:'Titik', k:'point_no'},
    {l:'Z', cls:'right', f:r => num(r.z, 3)}, {l:'Nilai', cls:'right', f:r => num(r.value, 2)}, {l:'Keterangan', k:'message'}], 'Tidak ada anomali terdeteksi');
  // berkas produk
  const ids = Object.values(P).map(x => x?.file_id).filter(Boolean);
  const files = ids.length ? await run(sb.from('survey_files').select('id,file_name,format,bucket,storage_path,stage').in('id', ids)) : [];
  $('#tfiles').innerHTML = table(files, [{l:'Berkas', k:'file_name'}, {l:'Format', k:'format'}, {l:'Tahap', f:r => st(r.stage)},
    {l:'', f:r => `<button class="sm ghost" onclick="dl('${r.bucket}','${esc(r.storage_path)}')">Unduh</button>` +
       (r.format === 'LANDXML' && r.stage === 'processed' && is('team_leader','admin') ? ` <button class="sm ok" onclick="decideUI('survey_file','${r.id}','approved')">Validasi surface</button>` : '') +
       (r.format === 'LANDXML' && r.stage === 'validated' && is('head_geodetic','admin') ? ` <button class="sm ok" onclick="decideUI('survey_file','${r.id}','approved')">Setujui data rekayasa</button>` : '')}]);
}
function legend(key, lg) {
  let h = '';
  if (key === 'elevation') h = `<span class="muted">Elevasi</span> <span style="display:inline-block;width:180px;height:10px;vertical-align:middle;border-radius:3px;background:linear-gradient(90deg,#333399,#00a3ff,#4cd97b,#f2e28a,#8a6a44,#fff)"></span> ${num2(lg.elevation?.[0])} – ${num2(lg.elevation?.[1])} m (P1–P99)`;
  else if (lg[key]) h = lg[key].map(([n, c]) => `<span style="display:inline-flex;align-items:center;gap:5px;margin-right:12px"><i style="width:12px;height:12px;background:${c};border-radius:2px;display:inline-block"></i>${esc(n)}</span>`).join('');
  else h = '<span class="muted">Hillshade: azimut 315°, altitude 45°</span>';
  $('#tleg').innerHTML = h;
}
window.showDiff = async id => {
  const c = await run(sb.from('surface_comparisons').select('*').eq('id', id).single());
  const p = c.products?.diff_png; const url = await signed(p); const map = S._tmap;
  if (S._diff) map.removeLayer(S._diff);
  S._diff = L.imageOverlay(url, p.bounds, {opacity:.85}).addTo(map); map.fitBounds(p.bounds);
  $('#tleg').innerHTML = `<b>${esc(c.name)}</b> — <span style="display:inline-block;width:180px;height:10px;vertical-align:middle;border-radius:3px;background:linear-gradient(90deg,#67001f,#f4a582,#f7f7f7,#92c5de,#053061)"></span>
    galian ${num2(p.range[0])} m … timbunan +${num2(p.range[1])} m · galian ${num(c.cut_m3, 1)} m³ · timbunan ${num(c.fill_m3, 1)} m³ <button class="sm ghost" onclick="map_clearDiff()">Sembunyikan</button>`;
};
window.map_clearDiff = () => { if (S._diff) S._tmap.removeLayer(S._diff); S._diff = null; legend('elevation', {}); };

// ---------- model 3D (three.js) ----------
function loadThree() { return window.THREE ? Promise.resolve() : new Promise((ok, no) => { const sc = document.createElement('script');
  sc.src = 'vendor/three.min.js'; sc.onload = ok; sc.onerror = no; document.head.appendChild(sc); }); }
window.view3d = async sid => {
  const s = await run(sb.from('surfaces').select('name,products').eq('id', sid).single());
  const url = await signed(s.products.grid3d); if (!url) return toast('Model 3D belum tersedia', true);
  const [g] = await Promise.all([fetch(url).then(r => r.json()), loadThree()]);
  $('#modalBox').style.width = 'min(1100px,100%)';
  $('#modalBox').innerHTML = `<h1>Model 3D — ${esc(s.name)}</h1><div class="toolbar"><span class="muted">Seret: putar · gulir: zoom · Shift+seret: geser</span>
    <span class="muted">Eksagerasi vertikal</span><input type="range" id="vx" min="1" max="10" step="0.5" value="2" style="width:140px"><b id="vxv">2×</b>
    <button class="sm" style="margin-left:auto" onclick="closeModal();$('#modalBox').style.width=''">Tutup</button></div><div id="v3" style="height:560px;border-radius:8px;overflow:hidden"></div>`;
  $('#modal').style.display = 'flex';
  const el = $('#v3'), W = el.clientWidth, H = 560;
  const R = new THREE.WebGLRenderer({antialias:true}); R.setSize(W, H); R.setPixelRatio(devicePixelRatio); el.appendChild(R.domElement);
  const scene = new THREE.Scene(); scene.background = new THREE.Color(0x0d1a2b);
  const cam = new THREE.PerspectiveCamera(45, W / H, 1, 1e6);
  const {nx, ny, dx, dy, zmin, zmax} = g, w = (nx - 1) * dx, h = (ny - 1) * dy, zc = (zmin + zmax) / 2;
  const pos = new Float32Array(nx * ny * 3), col = new Float32Array(nx * ny * 3), idx = [];
  const ramp = t => { const s = [[0, .2, .2, .6], [.25, 0, .64, 1], [.5, .3, .85, .48], [.75, .95, .89, .54], [.9, .54, .42, .27], [1, 1, 1, 1]];
    for (let i = 1; i < s.length; i++) if (t <= s[i][0]) { const a = s[i - 1], b = s[i], f = (t - a[0]) / (b[0] - a[0]); return [a[1] + f * (b[1] - a[1]), a[2] + f * (b[2] - a[2]), a[3] + f * (b[3] - a[3])]; } return [1, 1, 1]; };
  for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) { const k = j * nx + i, z = g.z[k];
    pos[k * 3] = i * dx - w / 2; pos[k * 3 + 1] = z == null ? 0 : z - zc; pos[k * 3 + 2] = j * dy - h / 2;
    const c = ramp(z == null ? 0 : (z - zmin) / ((zmax - zmin) || 1)); col.set(c, k * 3); }
  for (let j = 0; j < ny - 1; j++) for (let i = 0; i < nx - 1; i++) { const a = j * nx + i, b = a + 1, c = a + nx, d = c + 1;
    if ([a, b, c, d].every(q => g.z[q] != null)) idx.push(a, c, b, b, c, d); }
  const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.BufferAttribute(pos, 3)); geo.setAttribute('color', new THREE.BufferAttribute(col, 3));
  geo.setIndex(idx); geo.computeVertexNormals();
  const mesh = new THREE.Mesh(geo, new THREE.MeshLambertMaterial({vertexColors:true, side:THREE.DoubleSide})); scene.add(mesh);
  scene.add(new THREE.AmbientLight(0xffffff, .55)); const sun = new THREE.DirectionalLight(0xffffff, .75); sun.position.set(-1, 1.2, -1); scene.add(sun);
  let ex = 2, az = .8, el2 = .7, dist = Math.max(w, h) * 1.2, tx = 0, tz = 0;
  const upd = () => { mesh.scale.set(1, ex, 1); cam.position.set(tx + dist * Math.cos(el2) * Math.sin(az), dist * Math.sin(el2), tz + dist * Math.cos(el2) * Math.cos(az)); cam.lookAt(tx, 0, tz); R.render(scene, cam); };
  $('#vx').oninput = e => { ex = +e.target.value; $('#vxv').textContent = ex + '×'; upd(); };
  let drag = null; el.onmousedown = e => drag = {x:e.clientX, y:e.clientY, s:e.shiftKey}; window.onmouseup = () => drag = null;
  el.onmousemove = e => { if (!drag) return; const ddx = e.clientX - drag.x, ddy = e.clientY - drag.y; drag.x = e.clientX; drag.y = e.clientY;
    if (drag.s) { tx -= ddx * dist / 800 * Math.cos(az); tz += ddx * dist / 800 * Math.sin(az); } else { az -= ddx * .01; el2 = Math.min(1.5, Math.max(.05, el2 + ddy * .01)); } upd(); };
  el.onwheel = e => { e.preventDefault(); dist *= e.deltaY > 0 ? 1.1 : .9; upd(); };
  upd();
};

// =====================================================================
// LAYER REFERENSI
// =====================================================================
PAGES.layers = async m => {
  const pid = projSel();
  const rows = await projectLayers(pid);
  m.innerHTML = `<h1>Layer Referensi</h1><div class="sub">Masterplan, landbank, batas legal/LAC, tata guna, jalan, utilitas, sempadan, breakline — dipakai analisis spasial & pemantauan masterplan.</div>
   <div class="toolbar"><select onchange="S._p34=this.value;go('layers')">${projOpts().map(([v, l]) => `<option value="${v}" ${v === pid ? 'selected' : ''}>${esc(l)}</option>`).join('')}</select>
     ${is('data_processor','team_leader','head_geodetic','admin') ? `<button onclick="layerUpload()">+ Unggah & impor layer</button>` : ''}</div>
   <div class="grid two"><div class="card">${table(rows, [{l:'Layer', f:r => `<a href="#" onclick="showLayer('${r.id}');return false"><b>${esc(r.name)}</b></a>${r.versi ? ` <span class="muted">v${r.versi}</span>` : ''}`},
      {l:'Kategori', k:'category'}, {l:'Fitur', cls:'right', k:'feature_count'}, {l:'Atribut', f:r => `<span class="muted" style="font-size:11px">${esc((r.attr_fields || []).slice(0, 6).join(', '))}</span>`},
      {l:'Lingkup', f:r => r.project_id ? 'proyek' : 'regional'}], 'Belum ada layer')}</div>
     <div class="card"><div id="lmap" class="map" style="height:440px"></div></div></div>`;
  S._lmap = makeMap('lmap');
};
window.showLayer = async id => {
  const gj = await run(sb.rpc('layer_geojson', {p_layer:id, p_limit:5000}));
  if (S._ll) S._lmap.removeLayer(S._ll);
  S._ll = L.geoJSON(gj, {style:{color:'#f2b632', weight:1.5, fillOpacity:.15}, pointToLayer:(f, ll) => L.circleMarker(ll, {radius:4})})
    .bindTooltip(l => Object.entries(l.feature.properties).filter(([k]) => !k.startsWith('_') || k === '_name').slice(0, 8).map(([k, v]) => `${esc(k)}: ${esc(v)}`).join('<br>')).addTo(S._lmap);
  fitTo(S._lmap, S._ll);
};
window.layerUpload = () => {
  const pid = projSel(); const P = S.projects.find(p => p.id === pid);
  form('Unggah layer vektor', [
    {n:'file', l:'Berkas (SHP dalam .zip, GeoJSON, KML, GPKG, DXF)', type:'file', req:1, accept:'.zip,.geojson,.json,.kml,.gpkg,.dxf'},
    {type:'row', items:[{n:'name', l:'Nama layer', req:1}, {n:'category', l:'Kategori', type:'select', req:1, v:'masterplan', opts:LAYER_CAT}]},
    {type:'row', items:[{n:'name_field', l:'Kolom nama fitur'}, {n:'category_field', l:'Kolom kelas / guna lahan'}]},
    {n:'source_epsg', l:'EPSG bila tanpa .prj / DXF', type:'number', v:P.utm_epsg}
  ], async d => {
    const f = d.file[0]; const ext = (f.name.split('.').pop() || '').toUpperCase();
    const fmt = ({ZIP:'SHP', JSON:'GEOJSON'})[ext] || ext;
    const path = `${pid}/${Date.now()}_${f.name.replace(/[^\w.\-]+/g, '_')}`;
    const up = await sb.storage.from('raw-survey').upload(path, f); if (up.error) throw up.error;
    const sha = [...new Uint8Array(await crypto.subtle.digest('SHA-256', await f.arrayBuffer()))].map(b => b.toString(16).padStart(2, '0')).join('');
    const file = await run(sb.from('survey_files').insert({project_id:pid, file_name:f.name, format:fmt, storage_path:path, size_bytes:f.size, sha256:sha,
      stage:'raw', crs_horizontal:'dari berkas', crs_vertical:'-', instrument:'Layer referensi', column_order:'-', metadata:{layer:d.name}}).select().single());
    await run(sb.rpc('enqueue_job', {p_project:pid, p_kind:'layer_import', p_inputs:[file.id],
      p_params:{name:d.name, category:d.category, name_field:d.name_field, category_field:d.category_field, source_epsg:+d.source_epsg}}));
    toast('Berkas tersimpan, impor layer masuk antrean'); go('jobs');
  }, 'Unggah & impor');
};

// =====================================================================
// 07 ANALISIS SPASIAL & 09 MASTERPLAN
// =====================================================================
const SA = {
  measure:{l:'Luas & keliling (gambar di peta)'}, boundary_compare:{l:'Perbandingan batas ukur vs referensi'},
  landuse:{l:'Overlay tata guna / masterplan dalam batas proyek'}, buffer:{l:'Buffer & luas terdampak (sempadan, SUTET, jalan)'},
  intersect:{l:'Irisan dua layer'}, coverage:{l:'Cakupan titik survey (sel grid)'}
};
PAGES.analysis = async m => {
  const pid = projSel();
  const layers = await projectLayers(pid);
  const hist = await run(sb.from('analysis_runs').select('id,kind,run_at,run_by,result').eq('project_id', pid).order('run_at', {ascending:false}).limit(20));
  const kind = S._sa || 'landuse';
  const lsel = (id, lab, cat) => `<div><label>${lab}</label><select id="${id}">${layers.filter(l => !cat || cat.includes(l.category)).map(l => `<option value="${l.id}">${esc(l.name)} (${l.category}, ${l.feature_count})</option>`).join('') || '<option value="">— belum ada layer —</option>'}</select></div>`;
  const inputs = {
    measure:'<p class="muted">Gambar poligon / garis di peta, lalu klik Jalankan.</p>',
    boundary_compare:`<div class="row">${lsel('sa_l1', 'Layer referensi (sertifikat / LAC / masterplan)')}<div><label>Fitur referensi</label><select id="sa_f1"></select></div></div>
      <div class="row">${lsel('sa_l2', 'Layer hasil ukur (kosong = batas proyek)')}<div><label>Fitur hasil ukur</label><select id="sa_f2"><option value="">Batas proyek</option></select></div></div>`,
    landuse:`<div class="row">${lsel('sa_l1', 'Layer tata guna / masterplan')}<div><label>Kolom kelas (kosong = kategori fitur)</label><select id="sa_attr"></select></div></div>`,
    buffer:`<div class="row">${lsel('sa_l1', 'Layer sumber (sungai, SUTET, jalan …)')}<div><label>Jarak buffer (m)</label><input id="sa_d" type="number" value="15"></div></div>`,
    intersect:`<div class="row">${lsel('sa_l1', 'Layer A')}${lsel('sa_l2', 'Layer B')}</div>`,
    coverage:`<div class="row"><div><label>Ukuran sel (m)</label><input id="sa_c" type="number" value="50"></div><div></div></div>`
  };
  m.innerHTML = `<h1>Analisis Geospasial</h1><div class="sub">Semua luas dihitung di zona UTM proyek (meter) oleh PostGIS; setiap hasil tersimpan dengan parameter & pelaksana.</div>
   <div class="toolbar"><select onchange="S._p34=this.value;go('analysis')">${projOpts().map(([v, l]) => `<option value="${v}" ${v === pid ? 'selected' : ''}>${esc(l)}</option>`).join('')}</select>
     <select onchange="S._sa=this.value;go('analysis')">${Object.entries(SA).map(([k, v]) => `<option value="${k}" ${k === kind ? 'selected' : ''}>${v.l}</option>`).join('')}</select></div>
   <div class="grid two"><div><div class="card">${inputs[kind]}<div style="margin-top:12px"><button id="sa_run">Jalankan analisis</button></div></div>
       <div class="card"><h2 style="margin-top:0">Hasil</h2><div id="sa_out" class="muted">Belum dijalankan.</div></div>
       <div class="card"><h2 style="margin-top:0">Riwayat</h2>${table(hist, [{l:'Waktu', f:r => fmtDT(r.run_at)}, {l:'Analisis', f:r => esc(SA[r.kind]?.l || r.kind)}, {l:'Oleh', f:r => esc(userName(r.run_by))},
          {l:'', f:r => `<button class="sm ghost" onclick="saShow('${r.id}')">Tampilkan</button>`}])}</div></div>
     <div class="card"><div id="samap" class="map" style="height:620px"></div></div></div>`;
  const map = makeMap('samap'); S._samap = map;
  const h = await run(sb.from('v_project_health').select('boundary_geojson').eq('id', pid).single());
  if (h.boundary_geojson) fitTo(map, L.geoJSON(h.boundary_geojson, {style:{color:'#f2b632', weight:2, fill:false, dashArray:'6 4'}}).addTo(map));
  const featFill = async (ls, fs, keepFirst) => { const el = $('#' + ls); if (!el) return; const f = async () => {
      const rows = el.value ? await run(sb.from('spatial_features').select('id,name,category').eq('layer_id', el.value).order('id').limit(1000)) : [];
      $('#' + fs).innerHTML = (keepFirst ? '<option value="">Batas proyek</option>' : '') + rows.map(r => `<option value="${r.id}">${esc(r.name || r.category || r.id)}</option>`).join(''); };
    el.onchange = f; await f(); };
  if (kind === 'boundary_compare') { await featFill('sa_l1', 'sa_f1'); $('#sa_l2').insertAdjacentHTML('afterbegin', '<option value="" selected>— batas proyek —</option>'); await featFill('sa_l2', 'sa_f2', true); }
  if (kind === 'landuse') { const f = () => { const l = layers.find(x => x.id === $('#sa_l1').value);
      $('#sa_attr').innerHTML = '<option value="">(kategori fitur)</option>' + (l?.attr_fields || []).map(a => `<option>${esc(a)}</option>`).join(''); }; $('#sa_l1').onchange = f; f(); }
  let drawn = null;
  if (kind === 'measure') { drawn = new L.FeatureGroup().addTo(map);
    map.addControl(new L.Control.Draw({edit:{featureGroup:drawn}, draw:{circle:false, marker:false, circlemarker:false}}));
    map.on(L.Draw.Event.CREATED, e => { drawn.clearLayers(); drawn.addLayer(e.layer); }); }
  $('#sa_run').onclick = async () => {
    let r;
    if (kind === 'measure') { const gj = drawn.toGeoJSON(false).features[0]; if (!gj) return toast('Gambar geometri dulu', true); r = await run(sb.rpc('sa_measure', {p_project:pid, p_geojson:gj})); }
    else if (kind === 'boundary_compare') r = await run(sb.rpc('sa_boundary_compare', {p_project:pid, p_ref_feature:+$('#sa_f1').value, p_survey_feature:$('#sa_f2').value ? +$('#sa_f2').value : null}));
    else if (kind === 'landuse') r = await run(sb.rpc('sa_landuse', {p_project:pid, p_layer:$('#sa_l1').value, p_attr:$('#sa_attr').value || null}));
    else if (kind === 'buffer') r = await run(sb.rpc('sa_buffer', {p_project:pid, p_layer:$('#sa_l1').value, p_distance:+$('#sa_d').value}));
    else if (kind === 'intersect') r = await run(sb.rpc('sa_intersect', {p_project:pid, p_layer_a:$('#sa_l1').value, p_layer_b:$('#sa_l2').value}));
    else if (kind === 'coverage') { const c = await run(sb.rpc('project_coverage', {p_project:pid, p_cell_m:+$('#sa_c').value})); r = c[0] || {}; renderSA(r, null); return; }
    saShow(r.run_id);
  };
};
window.saShow = async id => { const a = await run(sb.from('analysis_runs').select('*').eq('id', id).single()); renderSA(a.result, a.result_geojson); };
function renderSA(res, gj) {
  const scalars = Object.entries(res).filter(([k, v]) => v === null || typeof v !== 'object');
  const arrays = Object.entries(res).filter(([k, v]) => Array.isArray(v) && v.length && typeof v[0] === 'object');
  const objs = Object.entries(res).filter(([k, v]) => v && typeof v === 'object' && !Array.isArray(v));
  const lab = k => k.replace(/_/g, ' ').replace(/\bm2\b/, '(m²)').replace(/\bpct\b/, '(%)').replace(/\bm\b$/, '(m)');
  $('#sa_out').innerHTML = `<table>${scalars.filter(([k]) => k !== 'run_id').map(([k, v]) => `<tr><td class="muted">${esc(lab(k))}</td><td class="right"><b>${typeof v === 'number' ? num(v, 3) : esc(v)}</b></td></tr>`).join('')}
     ${objs.map(([k, v]) => `<tr><td class="muted">${esc(lab(k))}</td><td class="right">${Object.entries(v).map(([a, b]) => `${esc(a)}: <b>${typeof b === 'number' ? num(b, 3) : esc(b)}</b>`).join('<br>')}</td></tr>`).join('')}</table>
     ${arrays.map(([k, v]) => `<h2>${esc(lab(k))}</h2>` + table(v.slice(0, 300), Object.keys(v[0]).map(c => ({l:c.replace(/_/g, ' '), cls:typeof v[0][c] === 'number' ? 'right' : '',
        f:r => c === 'persen' ? meter(r[c]) : c === 'temuan' ? tag(r[c], r[c] === 'sesuai' ? 'good' : r[c] === 'belum disurvey' ? 'crit' : 'warn') : (typeof r[c] === 'number' ? num(r[c], 2) : esc(r[c]))})))).join('')}`;
  const map = S._samap || S._mpmap; if (!map) return;
  if (S._saL) map.removeLayer(S._saL);
  if (gj) {
    const pal = ['#3b82c4', '#f2b632', '#2f9e6b', '#d0434c', '#9b6fd1', '#d9682b', '#63a4d8', '#a6c94f'], cm = {};
    const color = p => ({hanya_ukur:'#d0434c', hanya_referensi:'#3b82c4', irisan:'#2f9e6b', buffer:'#9b6fd1', terdampak:'#d0434c', sesuai:'#2f9e6b',
      'belum disurvey':'#d0434c', 'kepadatan titik kurang':'#d99a1e', 'melewati batas proyek':'#d9682b'})[p.kelas || p.temuan] || (cm[p.kelas] ??= pal[Object.keys(cm).length % pal.length]);
    S._saL = L.geoJSON(gj, {style:f => ({color:color(f.properties), weight:1.5, fillOpacity:.35})})
      .bindTooltip(l => Object.entries(l.feature.properties).map(([k, v]) => `${esc(k)}: ${esc(typeof v === 'number' ? num(v, 2) : v)}`).join('<br>')).addTo(map);
    fitTo(map, S._saL);
  }
}
PAGES.masterplan = async m => {
  const pid = projSel();
  const layers = await projectLayers(pid, 'masterplan');
  m.innerHTML = `<h1>Pemantauan Masterplan</h1><div class="sub">Survey vs masterplan per fitur: sudah tersurvey, kepadatan titik (data hasil olah/tervalidasi), dan fitur yang melewati batas proyek.</div>
   <div class="toolbar"><select onchange="S._p34=this.value;go('masterplan')">${projOpts().map(([v, l]) => `<option value="${v}" ${v === pid ? 'selected' : ''}>${esc(l)}</option>`).join('')}</select>
     <select id="mp_l">${layers.map(l => `<option value="${l.id}">${esc(l.name)} (${l.feature_count})</option>`).join('') || '<option value="">— unggah layer kategori masterplan dulu —</option>'}</select>
     <select id="mp_a"></select><span class="muted">Kepadatan min</span><input id="mp_d" type="number" value="20" style="width:80px;min-width:0"><span class="muted">titik/ha</span>
     <button id="mp_run">Analisis</button></div>
   <div class="grid two"><div class="card"><div id="sa_out" class="muted">Pilih layer masterplan lalu klik Analisis.</div></div><div class="card"><div id="mpmap" class="map" style="height:600px"></div></div></div>`;
  S._samap = null; S._mpmap = makeMap('mpmap');
  const fa = () => { const l = layers.find(x => x.id === $('#mp_l').value); $('#mp_a').innerHTML = '<option value="">(kolom status: tidak ada)</option>' + (l?.attr_fields || []).map(a => `<option>${esc(a)}</option>`).join(''); };
  $('#mp_l').onchange = fa; fa();
  $('#mp_run').onclick = async () => { if (!$('#mp_l').value) return;
    const r = await run(sb.rpc('sa_masterplan', {p_project:pid, p_layer:$('#mp_l').value, p_status_attr:$('#mp_a').value || null, p_min_density:+$('#mp_d').value}));
    saShow(r.run_id); };
};
