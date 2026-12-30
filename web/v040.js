// =====================================================================
// LGIP v0.4.0 — ALUR KERJA BERBASIS PERAN
//   Section Head (team_leader)  : Work Order, job, rotasi tim, approval job usulan, laporan,
//                                 laporan olah, laporan harian DP, perubahan data
//   Data Processing             : terima data & dokumentasi, olah, laporan olah, laporan harian, ajukan perubahan data
//   PIC Surveyor & Asisten      : terima WO/job, job usulan, laporan harian, serah terima data & dokumentasi
// Semua aturan ditegakkan di database (07_v040.sql); tampilan hanya menyesuaikan.
// =====================================================================
Object.assign(ROLE, {team_leader:'Section Head', surveyor:'PIC Surveyor', asisten_surveyor:'Asisten Surveyor', data_processor:'Data Processing',
  head_geodetic:'Head of Masterplanning / Geodetic'});
const FIELD = ['surveyor','asisten_surveyor'], SHR = ['team_leader','admin'], LEAD = ['team_leader','head_geodetic','admin'];
const isSH = () => is(...SHR), isDP = () => is('data_processor'), isField = () => is(...FIELD);
Object.assign(STAT, {baru:['Baru','warn'], diproses:['Diproses','info'], selesai:['Selesai','good'], ditolak:['Ditolak','crit'], dibatalkan:['Dibatalkan','info'],
  dikirim:['Menunggu diterima','warn'], diterima:['Diterima · diolah','info'], dikembalikan:['Dikembalikan','serious'], dilaporkan:['Dilaporkan ke Section Head','info'],
  pending:['Menunggu persetujuan','warn'], rejected:['Ditolak','crit']});
// Job LAPANGAN = PIC Surveyor & Asisten · Job STUDIO = Data Processing (pengolahan data di kantor)
const JOB_TYPES_L = [['topografi','Topografi'],['batas','Batas / pengembalian patok'],['stake_out','Stake out'],['as_built','As-built'],['bm_kontrol','Pengukuran BM / kontrol'],
  ['drone','Foto udara / drone'],['volume','Volume / opname'],['lainnya','Lainnya (lapangan)']];
const JOB_TYPES_S = [['olah_data','Pengolahan data survey'],['drafting','Gambar / drafting CAD'],['laporan','Laporan / berita acara'],['update_database','Pemutakhiran database / register'],
  ['peta_layout','Peta & layout cetak'],['analisis','Analisis spasial / volume'],['studio_lainnya','Lainnya (studio)']];
const JOB_TYPES = [...JOB_TYPES_L, ...JOB_TYPES_S];
const isStudioType = k => JOB_TYPES_S.some(x => x[0] === k);
const CAT = {lapangan:['Lapangan','info'], studio:['Studio','serious']};
const sowName = c => { const s = (S.sow || []).find(x => x.code === c); return s ? `${s.code} ${s.name}` : ''; };
const sowTag = c => c ? `<span class="tag" title="${esc(sowName(c))}">SOW ${esc(c)}</span>` : '';
const sowField = v => ({n:'sow_code', l:'Lingkup kerja (kosong = otomatis dari jenis)', type:'select', v, opts:(S.sow || []).filter(s => s.active || s.code === v).map(s => [s.code, `${s.code} — ${s.name}`])});
const tahapKind = k => ({terbit:'good', selesai:'good', tahan:'crit', tinjau:'warn', tutup:'warn'})[k] || 'info';
const stageKind = c => ({'70':'good','80':'good','90':'crit','99':'info','60':'warn'})[c] || 'info';
const jobType = k => (JOB_TYPES.find(x => x[0] === k) || [k, k || '—'])[1];
const WO_SRC = [['masterplanning','Divisi Masterplanning'],['divisi_lain','Divisi lain'],['internal','Internal tim survey']];
const ENT = {field_report:['Laporan harian lapangan','reports'], assignment:['Penyelesaian job','assignments'], job_proposal:['Job baru usulan surveyor','assignments'], usulan_job:['Usulan job dari Data Processing','approvals'],
  processing_report:['Laporan olah data','preports'], dp_daily_report:['Laporan harian Data Processing','dpdaily'], change_request:['Perubahan data','changes'],
  survey_file:['Validasi berkas','repo'], deliverable:['Produk serahan','deliverables'], qaqc_run:['QA/QC','qaqc']};
const uid = () => (crypto.randomUUID ? crypto.randomUUID() : 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, c => { const r = Math.random() * 16 | 0; return (c === 'x' ? r : (r & 3 | 8)).toString(16); }));
const todayW = () => { const d = new Date(); return new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 10); };
const safeName = n => n.replace(/[^\w.\-]+/g, '_');
const FMT_OK = ['CSV','XLS','XLSX','TXT','PNT','KMZ','DOC','DOCX','SHP','GEOJSON','GEOTIFF','LAS','LAZ','DXF','DWG','LANDXML','KML','PDF','GPKG','ZIP'];
const fmtOf = name => { let e = (name.split('.').pop() || '').toUpperCase(); if (e === 'XML') e = 'LANDXML'; if (e === 'TIF' || e === 'TIFF') e = 'GEOTIFF'; return FMT_OK.includes(e) ? e : 'LAINNYA'; };
const fieldUsers = (regionOnly) => S.profiles.filter(u => u.active && FIELD.includes(u.role) && (!regionOnly || u.region_id === S.me.region_id));
const regCode = id => S.regions.find(r => r.id === id)?.code || '—';
const projCode = id => S.projects.find(p => p.id === id)?.code || '—';
const hrs = h => h == null ? '—' : (h < 48 ? `${num(h, 1)} jam` : `${num(h / 24, 1)} hari`);

// ---------- Data Processing: perubahan data induk lewat pengajuan ----------
window.crField = () => is('data_processor') ? [{n:'_reason', l:'Alasan perubahan (diajukan ke Section Head)', type:'textarea', req:1, rows:2}] : [];
window.saveData = async (table, key, row) => {
  const reason = row._reason; delete row._reason;
  if (is('data_processor')) {
    await run(sb.rpc('request_change', {p_table:table, p_key:key ? String(key) : null, p_action:key ? 'update' : 'insert', p_payload:row, p_reason:reason}));
    toast('Perubahan diajukan — berlaku setelah disetujui Section Head (menu Perubahan Data)'); return 'pending';
  }
  const kc = table === 'survey_code_dictionary' ? 'code' : 'id';
  if (key) await run(sb.from(table).update(row).eq(kc, key)); else await run(sb.from(table).insert(row));
  return 'saved';
};

// ---------- menu per peran ----------
(() => {
  const old = {}; MENU.portal.forEach(([, items]) => items.forEach(it => { old[it[0]] = it; }));
  const terrain = MENU.portal.find(g => g[0] === 'Terrain & Analisis');
  MENU.portal = [
    ['Meja kerja', [['home','Beranda peran', null]]],
    ['Alur kerja', [
      ['workorders','Work Order', null],
      ['assignments','Job / Penugasan', [...LEAD, 'executive']],
      ['jobs_field','Job Lapangan', FIELD],
      ['jobs_studio','Job Studio', ['data_processor']],
      ['reports','Laporan Harian Lapangan', [...FIELD, ...LEAD, 'data_processor']],
      ['handovers','Serah Terima Data', [...FIELD, 'data_processor', ...LEAD]],
      ['preports','Laporan Olah Data', ['data_processor', ...LEAD]],
      ['dpdaily','Laporan Harian Data Processing', ['data_processor', ...LEAD]],
    ]],
    ['Proyek & data', [old.projects, old.repo, old.qaqc, old.deliverables, old.qfield].filter(Boolean)],
    ...(terrain ? [terrain] : []),
    ['Tata kelola', [
      ['approvals','Tinjauan & Persetujuan', LEAD],
      ['changes','Perubahan Data', ['data_processor', ...LEAD]],
      ['kpi','KPI Kegiatan & Personel', [...LEAD, 'executive']],
      ['team','Tim & Instrumen', LEAD],
      ['leaves','Cuti & Ketidakhadiran', LEAD],
      ['reference','Referensi Kerja', null],
      old.equipment, old.dictionary, old.users, old.audit].filter(Boolean)],
  ];
  MENU.cc[0][1].push(['cc_workflow', '9 Alur Kerja & KPI', null]);
  // Data Processing termasuk yang dinilai KPI → tidak melihat analitik kinerja personel
  const perf = MENU.cc[0][1].find(x => x[0] === 'cc_perf'); if (perf) perf[2] = ['team_leader','head_geodetic','executive','admin'];
})();

const _rtBase = setupRealtime;
setupRealtime = function () {
  _rtBase();
  if (S.rt2) sb.removeChannel(S.rt2);
  S.rt2 = sb.channel('lgip-v040')
    .on('postgres_changes', {event:'INSERT', schema:'public', table:'data_handovers'}, p => {
      if (isDP() && p.new.to_user === S.me.id) toast('Data lapangan baru masuk — menu Serah Terima Data');
      if (['handovers','home','cc_workflow'].includes(S.page)) go(S.page); })
    .on('postgres_changes', {event:'*', schema:'public', table:'work_orders'}, () => { if (['workorders','home'].includes(S.page)) go(S.page); })
    .on('postgres_changes', {event:'*', schema:'public', table:'change_requests'}, () => { if (['changes','home','approvals'].includes(S.page)) go(S.page); })
    .subscribe();
};

// =====================================================================
// BERANDA PERAN
// =====================================================================
const todo = (n, label, page, kind = 'warn', hint = '') =>
  `<a class="todo ${n ? '' : 'zero'}" href="#" onclick="go('${page}');return false"><b class="${n ? 't-' + kind : ''}">${n}</b><span>${esc(label)}${hint ? `<small>${esc(hint)}</small>` : ''}</span></a>`;
async function myKpi() {
  const bulan = todayW().slice(0, 7) + '-01';
  const r = await run(sb.from('v_kpi_person_month').select('*').eq('bulan', bulan).eq('user_id', S.me.id));
  return r[0];
}
function kpiCard(k) {
  if (!k) return '';
  const rows = k.role === 'data_processor'
    ? [['Laporan harian (hari kerja)', k.dp_kepatuhan_pct, '%'], ['Respon terima data', k.dp_respon_jam, 'jam'], ['Waktu olah s.d. laporan', k.dp_olah_hari, 'hari'],
       ['Laporan olah disetujui tanpa revisi', k.dp_ok_pertama_pct, '%'], ['Lulus QA/QC', k.dp_qaqc_lulus_pct, '%']]
    : [['Laporan harian di hari lapangan', k.lap_kepatuhan_pct, '%'], ['Disetujui tanpa revisi', k.lap_ok_pertama_pct, '%'],
       ['Serah terima data ≤ H+1', k.lap_serah_terima_pct, '%'], ['Job tepat waktu', k.lap_job_tepat_pct, '%'], ['Waktu terima WO', k.terima_wo_jam, 'jam']];
  return `<div class="card"><h2 style="margin-top:0">KPI saya — bulan ini</h2>
    <div class="kpi-score"><b>${k.skor == null ? '—' : num(k.skor, 1)}</b><span>skor gabungan (0–100)</span></div>
    <table>${rows.map(([l, v, u]) => `<tr><td>${l}</td><td class="right mono">${v == null ? '—' : num(v, 1) + ' ' + u}</td></tr>`).join('')}</table>
    <div class="muted" style="font-size:11.5px;margin-top:6px">Komponen tanpa data belum dihitung. Rincian & target: menu KPI.</div></div>`;
}
PAGES.home = async m => {
  const head = `<h1>Selamat datang, ${esc(S.me.full_name)}</h1><div class="sub">${esc(ROLE[S.me.role])} · ${esc(regName(S.me.region_id))}</div>`;
  if (isSH()) {
    const [q, wo, pl, fs, al] = await Promise.all([run(sb.from('v_review_queue').select('entity_type,submitted_at').eq('approver', 'team_leader')),
      run(sb.from('v_work_orders').select('id,siap_ditutup').eq('status', 'diproses')), run(sb.from('v_workflow_pipeline').select('*')),
      run(sb.from('v_field_status').select('in_field,reports_today,role')), run(sb.from('alerts').select('severity').neq('status', 'resolved'))]);
    const c = t => q.filter(x => x.entity_type === t).length, sum = k => pl.reduce((a, r) => a + (r[k] || 0), 0);
    const old = q.length ? Math.round((Date.now() - new Date(q[0].submitted_at)) / 36e5) : 0;
    m.innerHTML = head + `<div class="grid2">
      <div class="card"><h2 style="margin-top:0">Perlu keputusan Anda (${q.length})</h2><div class="todos">
        ${todo(c('job_proposal'), 'Job baru usulan surveyor', 'approvals')}${todo(c('assignment'), 'Job diajukan selesai oleh PIC', 'assignments')}${todo(c('field_report'), 'Laporan harian lapangan', 'reports')}
        ${todo(c('processing_report'), 'Laporan olah data', 'preports')}${todo(c('dp_daily_report'), 'Laporan harian Data Processing', 'dpdaily')}
        ${todo(c('change_request'), 'Perubahan data (instrumen, kamus, personel)', 'changes')}${todo(c('survey_file'), 'Berkas hasil olah → validasi', 'approvals')}</div>
        ${q.length ? `<div class="muted" style="font-size:12px;margin-top:8px">Item tertua menunggu ${hrs(old)}.</div>` : ''}</div>
      <div class="card"><h2 style="margin-top:0">Alur kerja tim</h2><div class="todos">
        ${todo(sum('wo_baru'), 'Work Order baru belum dibuatkan job', 'workorders')}${todo(wo.filter(w => w.siap_ditutup).length, 'Work Order siap ditutup (semua job selesai)', 'workorders', 'good')}${todo(sum('job_belum_diterima'), 'Job belum diterima PIC', 'assignments', 'info')}
        ${todo(sum('st_menunggu'), 'Data lapangan belum diterima DP', 'handovers')}${todo(sum('st_diolah'), 'Data sedang diolah DP', 'handovers', 'info')}
        ${todo(fs.filter(x => x.in_field).length, 'Personel di lapangan sekarang', 'cc_field', 'good')}${todo(al.length, 'Peringatan terbuka', 'cc_alerts', al.some(a => a.severity === 'critical') ? 'crit' : 'warn')}</div></div></div>
      <div class="toolbar"><button onclick="woForm()">+ Work Order</button><button class="ghost" onclick="assignForm(null,{category:'lapangan'})">+ Job lapangan</button><button class="ghost" onclick="assignForm(null,{category:'studio'})">+ Job studio</button><button class="ghost" onclick="go('leaves')">Cuti</button><button class="ghost" onclick="go('kpi')">KPI tim</button><button class="ghost" onclick="go('team')">Tim & Instrumen</button></div>`;
  } else if (isDP()) {
    const [ho, cr, dd, pf, k] = await Promise.all([run(sb.from('v_handovers').select('id,status,to_user,sent_at').in('status', ['dikirim','diterima'])),
      run(sb.from('change_requests').select('status').eq('requested_by', S.me.id).gte('requested_at', new Date(Date.now() - 14 * 864e5).toISOString())),
      run(sb.from('dp_daily_reports').select('id,status').eq('user_id', S.me.id).eq('report_date', todayW())),
      run(sb.from('processing_reports').select('status').eq('submitted_by', S.me.id).eq('status', 'returned')), Promise.resolve(null)]);
    const js = await run(sb.from('assignments').select('id,accepted_at').eq('assigned_to', S.me.id).eq('category', 'studio').in('status', ['planned','in_progress','returned']));
    m.innerHTML = head + `<div class="grid2"><div class="card"><h2 style="margin-top:0">Pekerjaan saya</h2><div class="todos">
        ${todo(ho.filter(h => h.status === 'dikirim').length, 'Data lapangan menunggu diterima', 'handovers')}
        ${todo(ho.filter(h => h.status === 'diterima').length, 'Data diterima — olah & laporkan', 'handovers', 'info')}
        ${todo(js.filter(a => !a.accepted_at).length, 'Job studio belum diterima', 'jobs_studio')}${todo(js.length, 'Job studio aktif', 'jobs_studio', 'info')}
        ${todo(pf.length, 'Laporan olah dikembalikan Section Head', 'preports', 'serious')}
        ${todo(dd.length ? 0 : 1, dd.length ? 'Laporan harian hari ini sudah dikirim' : 'Laporan harian hari ini belum dibuat', 'dpdaily', 'warn')}
        ${todo(cr.filter(c => c.status === 'pending').length, 'Perubahan data menunggu Section Head', 'changes', 'info')}
        ${todo(cr.filter(c => c.status === 'rejected').length, 'Perubahan data ditolak (14 hari)', 'changes', 'serious')}</div></div>
      <div class="card"><h2 style="margin-top:0">Catatan</h2><div class="muted" style="font-size:13px">Laporan harian & laporan olah Anda ditinjau Section Head. Penilaian kinerja dikelola Section Head dan Head of Masterplanning.</div></div></div>
      <div class="toolbar"><button onclick="dpDailyForm()">+ Laporan harian</button><button class="ghost" onclick="go('board')">Papan Job</button><button class="ghost" onclick="proposeForm('studio')">+ Job studio baru (usulan)</button></div>`;
  } else if (isField()) {
    const [as, ho, rp, k] = await Promise.all([run(sb.from('assignments').select('id,accepted_at,status,job_approval,assigned_to').in('status', ['planned','in_progress','returned'])),
      run(sb.from('data_handovers').select('status').eq('from_user', S.me.id).eq('status', 'dikembalikan')),
      run(sb.from('field_reports').select('id,status').eq('user_id', S.me.id).or(`report_date.eq.${todayW()},status.eq.returned`)), Promise.resolve(null)]);
    m.innerHTML = head + `<div class="grid2"><div class="card"><h2 style="margin-top:0">Pekerjaan saya</h2><div class="todos">
        ${todo(as.filter(a => !a.accepted_at).length, 'Job / Work Order belum diterima', 'jobs_field')}
        ${todo(as.length, 'Job lapangan aktif', 'jobs_field', 'info')}${todo(as.filter(a => a.job_approval === 'pending').length, 'Job usulan menunggu Section Head', 'jobs_field', 'info')}
        ${todo(rp.filter(r => r.status === 'returned').length, 'Laporan harian dikembalikan', 'reports', 'serious')}
        ${todo(ho.length, 'Data dikembalikan Data Processing', 'handovers', 'serious')}</div>
        <div class="muted" style="font-size:12px;margin-top:8px">Laporan harian, status job dan serah terima data paling mudah lewat aplikasi Android LGIP Field.</div></div>
      <div class="card"><h2 style="margin-top:0">Catatan</h2><div class="muted" style="font-size:13px">Laporan harian & penyelesaian job Anda ditinjau Section Head. Penilaian kinerja dikelola Section Head dan Head of Masterplanning.</div></div></div>
      <div class="toolbar"><button onclick="proposeForm('lapangan')">+ Job baru (usulan)</button><button class="ghost" onclick="hoForm()">+ Kirim data ke Data Processing</button></div>`;
  } else {
    const pl = await run(sb.from('v_workflow_pipeline').select('*'));
    m.innerHTML = head + `<div class="card"><h2 style="margin-top:0">Alur kerja per regional</h2>${pipelineTable(pl)}</div>
      <div class="toolbar"><button onclick="switchApp('cc')">Buka Command Center</button></div>`;
  }
};

// =====================================================================
// WORK ORDER
// =====================================================================
PAGES.workorders = async m => {
  const fs = S._woF || 'aktif';
  let q = sb.from('v_work_orders').select('*').order('created_at', {ascending:false}).limit(300);
  if (fs === 'aktif') q = q.in('status', ['baru','diproses']);
  const rows = await run(q);
  const canW = is('team_leader','head_geodetic','admin');
  m.innerHTML = `<h1>Work Order</h1><div class="sub">Permintaan pekerjaan dari Divisi Masterplanning dan divisi lain. Section Head menerbitkan job dari Work Order dan menetapkan PIC; status WO otomatis "Diproses" saat job pertama dibuat.</div>
   <div class="toolbar">${canW ? '<button onclick="woForm()">+ Work Order</button>' : ''}
     <select onchange="S._woF=this.value;go('workorders')"><option value="aktif" ${fs === 'aktif' ? 'selected' : ''}>Aktif</option><option value="semua" ${fs === 'semua' ? 'selected' : ''}>Semua</option></select></div>
   <div class="card" style="overflow-x:auto">${table(rows, [
     {l:'No. WO', f:r => `<b class="mono">${esc(r.code)}</b><div class="muted" style="font-size:11.5px">${fmtD(r.requested_date)}</div>`},
     {l:'Peminta', f:r => `${esc((WO_SRC.find(x => x[0] === r.source) || [, r.source])[1])}<div class="muted" style="font-size:11.5px">${esc([r.requesting_division, r.requester_name].filter(Boolean).join(' · '))}${r.reference_no ? ' · ref ' + esc(r.reference_no) : ''}</div>`},
     {l:'Pekerjaan', f:r => `<b>${esc(r.title)}</b><div class="muted" style="font-size:12px">${esc(jobType(r.job_type))}${r.location_text ? ' · ' + esc(r.location_text) : ''} ${sowTag(r.sow_code)}</div>`},
     {l:'Tim', f:r => esc(r.region_code)}, {l:'Proyek', f:r => esc(r.project_code || '—')},
     {l:'Urgensi', f:r => tag(['', 'Tinggi', 'Sedang', 'Rendah'][r.priority], ['', 'crit', 'warn', 'info'][r.priority])},
     {l:'Tenggat', f:r => fmtD(r.due_date)},
     {l:'Job', f:r => r.jobs ? `<a href="#" onclick="woJobs('${r.id}','${esc(r.code)}');return false">${r.jobs} job</a> · ${esc(r.pic_names || '')}<div>${meter(r.progress_pct || 0)}</div>` : '<span class="muted">belum ada</span>'},
     {l:'Status', f:r => st(r.status) + (r.siap_ditutup ? ' ' + tag('Siap ditutup', 'good') : '') + (r.status_note ? `<div class="muted" style="font-size:11.5px">${esc(r.status_note)}</div>` : '')},
     {l:'', f:r => canW && ['baru','diproses'].includes(r.status) ? `<div style="display:flex;gap:4px;flex-wrap:wrap">
        ${isSH() ? `<button class="sm" onclick="woJob('${r.id}')">Buat job</button>` : ''}<button class="sm ghost" onclick="woForm('${r.id}')">Ubah</button>
        <button class="sm ok" onclick="woClose('${r.id}','selesai')">Selesai</button><button class="sm bad" onclick="woClose('${r.id}','ditolak')">Tolak</button></div>` : ''}
   ], 'Belum ada Work Order')}</div>`;
};
window.woForm = async id => {
  let w = {source:'masterplanning', priority:2, region_id:S.me.region_id, requested_date:todayW()};
  if (id) w = await run(sb.from('work_orders').select('*').eq('id', id).single());
  form(id ? `Ubah ${w.code}` : 'Work Order baru', [
    {type:'row', items:[{n:'source', l:'Sumber', type:'select', req:1, v:w.source, opts:WO_SRC}, {n:'requesting_division', l:'Divisi peminta', v:w.requesting_division, hint:'mis. Land Acquisition, Estate Management, Project Engineering'}]},
    {type:'row', items:[{n:'requester_name', l:'Nama peminta', v:w.requester_name}, {n:'reference_no', l:'No. memo / email / surat', v:w.reference_no}]},
    {n:'title', l:'Judul pekerjaan', v:w.title, req:1}, {n:'description', l:'Uraian / lingkup', type:'textarea', v:w.description},
    {type:'row', items:[{n:'job_type', l:'Jenis pekerjaan (lapangan / studio)', type:'select', v:w.job_type, opts:[...JOB_TYPES_L.map(([k, l]) => [k, 'Lapangan — ' + l]), ...JOB_TYPES_S.map(([k, l]) => [k, 'Studio — ' + l])]}, {n:'region_id', l:'Tim regional', type:'select', req:1, v:w.region_id, opts:S.regions.map(r => [r.id, `${r.code} — ${r.name}`])}]},
    {type:'row', items:[{n:'project_id', l:'Proyek (bila sudah ada)', type:'select', v:w.project_id, opts:projOpts()}, {n:'location_text', l:'Lokasi', v:w.location_text}]}, sowField(w.sow_code),
    {type:'row', items:[{n:'priority', l:'Urgensi permintaan', type:'select', req:1, v:w.priority, opts:[[1,'Tinggi'],[2,'Sedang'],[3,'Rendah']]},
                        {n:'requested_date', l:'Tanggal permintaan', type:'date', v:w.requested_date}, {n:'due_date', l:'Tenggat', type:'date', v:w.due_date}]},
  ], async d => {
    const row = {...d, priority:+d.priority, region_id:+d.region_id};
    if (id) await run(sb.from('work_orders').update(row).eq('id', id)); else await run(sb.from('work_orders').insert(row));
    toast('Work Order tersimpan'); go(S.page === 'home' ? 'workorders' : S.page);
  });
};
window.woClose = (id, status) => form(status === 'selesai' ? 'Tutup Work Order (selesai)' : 'Tolak Work Order',
  [{n:'status_note', l:status === 'selesai' ? 'Catatan penyelesaian' : 'Alasan penolakan', type:'textarea', req:status !== 'selesai'}],
  async d => { await run(sb.from('work_orders').update({status, status_note:d.status_note}).eq('id', id)); toast('Status Work Order diperbarui'); go('workorders'); });
window.woJob = async id => {
  const w = await run(sb.from('work_orders').select('*').eq('id', id).single());
  const rutin = S.projects.find(p => p.code === `${regCode(w.region_id)}-LINTAS`);
  assignForm(null, {work_order_id:w.id, project_id:w.project_id || rutin?.id, title:w.title, location_text:w.location_text, description:w.description, job_type:w.job_type, sow_code:w.sow_code, priority:w.priority, due_date:w.due_date,
    category:isStudioType(w.job_type) ? 'studio' : 'lapangan'});
};
window.woJobs = async (id, code) => {
  const rows = await run(sb.from('v_kpi_activity').select('*').eq('wo_code', code));
  $('#modalBox').innerHTML = `<h1>Job dari ${esc(code)}</h1>${table(rows, [{l:'Job', k:'title'}, {l:'PIC', k:'pic_name'}, {l:'Tahap', f:r => tag(r.tahap, r.tahap === 'Terlambat' ? 'crit' : 'info')},
    {l:'Titik', cls:'right', f:r => `${num(r.points_reported)}${r.target_points ? ' / ' + num(r.target_points) : ''}`}, {l:'Progres', f:r => meter(r.progress_pct)}, {l:'Status', f:r => st(r.status)}])}
    <div style="text-align:right;margin-top:12px"><button onclick="closeModal()">Tutup</button></div>`;
  $('#modal').style.display = 'flex';
};

// =====================================================================
// JOB / PENUGASAN
// =====================================================================
PAGES.jobs_field = m => PAGES.assignments(m, 'lapangan');
PAGES.jobs_studio = m => PAGES.assignments(m, 'studio');
PAGES.assignments = async (m, fixedCat) => {
  const fs = S._asFilter || 'aktif', cat = fixedCat || S._asCat || '', page = fixedCat === 'lapangan' ? 'jobs_field' : fixedCat === 'studio' ? 'jobs_studio' : 'assignments';
  let q = sb.from('assignments').select('*').order('due_date');
  if (fs === 'aktif') q = q.in('status', ['planned','in_progress','submitted','returned']);
  if (cat) q = q.eq('category', cat);
  if (fixedCat === 'studio') q = q.eq('assigned_to', S.me.id);
  const [rows, wos, stg] = await Promise.all([run(q.limit(400)).then(x => x.sort(ur24)), run(sb.from('work_orders').select('id,code')), run(sb.from('v_job_stage').select('id,tahap_kode,tahap_nama,tahap_persen'))]);
  const sg = id => stg.find(x => x.id === id) || {};
  const woc = id => wos.find(w => w.id === id)?.code;
  const today = todayW(), mine = r => r.assigned_to === S.me.id || (r.team_member_ids || []).includes(S.me.id);
  m.innerHTML = `<h1>${fixedCat === 'lapangan' ? 'Job Lapangan' : fixedCat === 'studio' ? 'Job Studio' : 'Job / Penugasan'}</h1><div class="sub">${isSH() ? 'Job lapangan untuk PIC Surveyor & Asisten; job studio (olah data, gambar, laporan, pemutakhiran database) untuk Data Processing. Terbitkan dari Work Order, rotasi tim, setujui job usulan & penyelesaian.'
      : fixedCat === 'lapangan' ? 'Terima job dari Section Head. Bila job harian belum diberikan, buat job baru (usulan) — tetap bisa dikerjakan & dilaporkan sambil menunggu persetujuan.'
      : fixedCat === 'studio' ? 'Work Order studio dari Section Head: olah data, gambar, laporan, pemutakhiran database. Terima job, laporkan progres lewat laporan harian, lalu ajukan selesai.'
      : 'Job regional.'}</div>
   <div class="toolbar">${isSH() ? `<button onclick="assignForm(null,{category:'lapangan'})">+ Job lapangan</button><button class="ghost" onclick="assignForm(null,{category:'studio'})">Tanpa pengukuran lapangan</button>` : ''}
     ${fixedCat ? `<button onclick="proposeForm('${fixedCat}')">+ Job ${fixedCat} baru (usulan)</button>` : ''}
     ${!fixedCat ? `<select onchange="S._asCat=this.value;go('assignments')"><option value="" ${!cat ? 'selected' : ''}>Lapangan & studio</option><option value="lapangan" ${cat === 'lapangan' ? 'selected' : ''}>Lapangan</option><option value="studio" ${cat === 'studio' ? 'selected' : ''}>Studio</option></select>` : ''}
     <select onchange="S._asFilter=this.value;go('${page}')"><option value="aktif" ${fs === 'aktif' ? 'selected' : ''}>Aktif</option><option value="semua" ${fs === 'semua' ? 'selected' : ''}>Semua</option></select></div>
   <div class="card" style="overflow-x:auto">${table(rows, [
     {l:'Proyek', f:r => `<span class="mono">${esc(projCode(r.project_id))}</span>`},
     {l:'Job', f:r => `<a href="#" class="mono" style="font-size:12px" onclick="jobCardOpen('${r.id}');return false">${esc(r.job_code || '')}</a> ${fixedCat ? '' : tag(CAT[r.category]?.[0] || '—', CAT[r.category]?.[1])}<div><b>${esc(r.title)}</b></div><div class="muted" style="font-size:12px">${esc([nm12('klasifikasi', r.klas) || jobType(r.job_type), nm12('type', r.tipe)].filter(Boolean).join(' · '))}${r.description ? ' · ' + esc(r.description) : ''}</div>
        <div>${r.work_order_id ? tag(woc(r.work_order_id) || 'WO', 'info') : ''}${sowTag(r.sow_code)}${r.origin === 'surveyor' ? tag(r.category === 'studio' ? 'Usulan Data Processing' : 'Usulan surveyor', r.job_approval === 'pending' ? 'warn' : r.job_approval === 'rejected' ? 'crit' : 'good') : ''}
        ${r.job_approval === 'pending' ? tag('Menunggu persetujuan', 'warn') : ''}</div>${r.proposal_note ? `<div class="muted" style="font-size:11.5px">Dasar: ${esc(r.proposal_note)}</div>` : ''}
        ${r.status === 'submitted' ? `<div style="font-size:11.5px;color:var(--good)">Diajukan selesai ${fmtDT(r.submitted_at)}${r.submit_note ? ' — ' + esc(r.submit_note) : ''}</div>` : ''}`},
     {l:'PIC · tim', f:r => esc(userName(r.assigned_to)) + (r.team_member_ids?.length ? `<div class="muted" style="font-size:11px">+ ${r.team_member_ids.map(userName).join(', ')}</div>` : '')},
     {l:'Diterima', f:r => r.accepted_at ? `<span class="muted" style="font-size:12px">${fmtDT(r.accepted_at)}</span>` : tag('Belum', 'warn')},
     {l:'Prioritas', f:r => prT(r.prio)},
     {l:'Tenggat', f:r => fmtD(r.due_date) + (r.due_date < today && ['planned','in_progress','returned'].includes(r.status) ? ' ' + tag('Terlambat', 'crit') : '')},
     {l:'Tahap', f:r => { const g = sg(r.id); return tag(g.tahap_nama || 'Belum tercatat', tahapKind(g.tahap_kode)) + (r.status === 'returned' ? tag('Dikembalikan', 'serious') : '') + (r.on_hold ? `<div class="muted" style="font-size:11.5px">Hold sejak ${fmtDT(r.hold_at)}: ${esc(r.hold_reason)}</div>` : ''); }},
     {l:'Progres', f:r => meter(sg(r.id).tahap_persen || 0) + (r.progress_pct ? `<div class="muted" style="font-size:11px">Laporan PIC ${num(r.progress_pct)}%</div>` : '')},
     {l:'', f:r => `<div style="display:flex;gap:4px;flex-wrap:wrap">${
        isSH() && r.job_approval === 'pending' ? `<button class="sm ok" onclick="decideUI('job_proposal','${r.id}','approved')">Setujui job</button><button class="sm bad" onclick="decideUI('job_proposal','${r.id}','returned')">Tolak</button>` : ''}${
        isSH() && r.status === 'submitted' ? `<button class="sm ok" onclick="decideUI('assignment','${r.id}','approved')">Setujui selesai</button><button class="sm bad" onclick="decideUI('assignment','${r.id}','returned')">Kembalikan</button>` : ''}${
        (isField() || isDP()) && r.assigned_to === S.me.id && ['planned','in_progress','returned'].includes(r.status) && r.job_approval !== 'rejected' ? `<button class="sm" onclick="submitJob('${r.id}','${r.category}')">Ajukan selesai</button>` : ''}${
        isDP() && r.assigned_to === S.me.id && ['planned','in_progress','returned'].includes(r.status) ? `<button class="sm ghost" onclick="dpDailyForm('${r.id}')">Lapor progres</button>` : ''}${
        isSH() && !['approved','cancelled'].includes(r.status) ? `<button class="sm" onclick="rotateForm('${r.id}')">Rotasi</button><button class="sm ghost" onclick="assignForm('${r.id}')">Ubah</button>` : ''}${
        (isSH() || r.assigned_to === S.me.id) && ['planned','in_progress','returned'].includes(r.status) && r.job_approval !== 'rejected' ? `<button class="sm ghost" onclick="holdJob('${r.id}',${!r.on_hold})">${r.on_hold ? 'Lanjutkan' : 'Hold'}</button>` : ''}${
        isSH() ? `<button class="sm ghost" onclick="rotHist('${r.id}')">Riwayat</button>` : ''}${
        (isField() || isDP()) && mine(r) && !r.accepted_at && r.status !== 'cancelled' ? `<button class="sm ok" onclick="acceptJob('${r.id}')">Terima job</button>` : ''}${
        isField() && mine(r) && r.category === 'lapangan' && ['planned','in_progress','returned'].includes(r.status) ? `<button class="sm ghost" onclick="hoForm('${r.id}')">Kirim data</button>` : ''}</div>`}
   ], 'Belum ada job')}</div>`;
};
window.assignForm = async (id, pre = {}) => {
  let a = {priority:2, work_date:todayW(), category:'lapangan', ...pre};
  if (id) a = await run(sb.from('assignments').select('*').eq('id', id).single());
  const studio = a.category === 'studio';
  const [wos, lv] = await Promise.all([run(sb.from('work_orders').select('id,code,title,job_type').in('status', ['baru','diproses']).order('code')),
    run(sb.from('leaves').select('profile_id,start_date,end_date,kind').gte('end_date', todayW()))]);
  const away = u => lv.filter(l => l.profile_id === u).map(l => ` · ${l.kind} ${fmtD(l.start_date)}–${fmtD(l.end_date)}`).join('');
  const field = S.profiles.filter(u => u.active && (studio ? u.role === 'data_processor' : FIELD.includes(u.role)))
    .map(u => [u.id, `${u.full_name} — ${regCode(u.region_id)} · ${ROLE[u.role]}${away(u.id)}`]);
  form(id ? `Ubah job ${studio ? 'studio' : 'lapangan'}` : (studio ? 'Job studio baru (Data Processing)' : 'Job lapangan baru (PIC Surveyor)'), [
    {type:'row', items:[{n:'work_order_id', l:'Work Order', type:'select', v:a.work_order_id, opts:wos.map(w => [w.id, `${w.code} — ${w.title}`])},
                        {n:'project_id', l:'Proyek', type:'select', req:1, v:a.project_id, opts:projOpts(), hint:'Tanpa proyek khusus: pilih <TIM>-LINTAS'}]},
    {type:'row', items:[{n:'title', l:'Judul job', v:a.title, req:1}, {n:'job_type', l:'Jenis', type:'select', req:1, v:a.job_type, opts:studio ? JOB_TYPES_S : JOB_TYPES_L}]}, sowField(a.sow_code),
    {n:'description', l:studio ? 'Instruksi pengolahan / keluaran yang diminta' : 'Uraian / instruksi lapangan', type:'textarea', v:a.description},
    {type:'row', items:[{n:'assigned_to', l:studio ? 'PIC Data Processing' : 'PIC Surveyor', type:'select', req:1, v:a.assigned_to, opts:field}, {n:'priority', l:'Prioritas', type:'select', req:1, v:a.priority, opts:[[1,'Tinggi'],[2,'Sedang'],[3,'Rendah']]}]},
    {n:'team_member_ids', l:studio ? 'Data Processing lain (opsional)' : 'Asisten / anggota tim (Ctrl+klik untuk banyak)', type:'multi', v:a.team_member_ids || [], opts:field},
    ...(lv.length ? [{type:'html', html:'<div class="muted" style="font-size:12px">Nama bertanda cuti/sakit/izin sedang atau akan tidak hadir — periksa tanggal sebelum menugaskan.</div>'}] : []),
    {type:'row', items:[{n:'work_date', l:'Tanggal mulai', type:'date', v:a.work_date, req:1}, {n:'due_date', l:'Tenggat', type:'date', v:a.due_date, req:1}]},
    ...(studio ? [] : [{type:'row', items:[{n:'target_points', l:'Estimasi jumlah titik (opsional)', type:'number', v:a.target_points}, {n:'target_area_ha', l:'Estimasi luas, ha (opsional)', type:'number', step:'0.01', v:a.target_area_ha}]}]),
    ...(id ? [{n:'status', l:'Status', type:'select', req:1, v:a.status, opts:['planned','in_progress','submitted','returned','approved','cancelled'].map(s => [s, STAT[s][0]])}] : [])
  ], async d => {
    const row = {...d, category:a.category, priority:+d.priority, target_points:d.target_points ? +d.target_points : null, target_area_ha:d.target_area_ha ? +d.target_area_ha : null,
                 team_member_ids:(d.team_member_ids || []).filter(x => x !== d.assigned_to)};
    if (id) await run(sb.from('assignments').update(row).eq('id', id)); else await run(sb.from('assignments').insert({id:uid(), ...row}));
    toast(id ? 'Job diperbarui' : `Job ${studio ? 'studio' : 'lapangan'} diterbitkan — muncul di aplikasi PIC`); go(['workorders','home'].includes(S.page) ? S.page : 'assignments');
  }, id ? 'Simpan' : 'Terbitkan job');
};
window.proposeForm = async (cat = isDP() ? 'studio' : 'lapangan') => {
  const studio = cat === 'studio';
  const [wos] = await Promise.all([run(sb.from('work_orders').select('id,code,title').in('status', ['baru','diproses']).order('code'))]);
  const projs = S.projects.filter(p => p.region_id === S.me.region_id && ['active','draft'].includes(p.status));
  const rutin = projs.find(p => p.code.endsWith('-LINTAS'));
  form(studio ? 'Job studio baru (usulan Data Processing)' : 'Job lapangan baru (usulan surveyor)', [
    {type:'html', html:'<div class="muted" style="font-size:12.5px">Dipakai bila job harian belum diberikan Section Head. Job langsung bisa dikerjakan & dilaporkan; Section Head menyetujui atau menolak.</div>'},
    {type:'row', items:[{n:'project_id', l:'Proyek', type:'select', req:1, v:rutin?.id, opts:projs.map(p => [p.id, `${p.code} — ${p.name}`])}, {n:'job_type', l:'Jenis', type:'select', req:1, opts:studio ? JOB_TYPES_S : JOB_TYPES_L}]},
    {n:'title', l:'Judul job', req:1}, {n:'description', l:'Uraian pekerjaan', type:'textarea'},
    {n:'location', l:'Lokasi baru (isi bila proyek/lokasi belum ada di daftar)', hint:'Job dicatat di proyek lintas blok tim sampai Section Head memeriksa bloknya'},
    {n:'reason', l:'Dasar pekerjaan (siapa yang meminta, kapan)', req:1, hint:'mis. Permintaan lisan Pak Andi (Project Engineering) 08.00'},
    {n:'work_order_id', l:'Work Order terkait (bila ada)', type:'select', opts:wos.map(w => [w.id, `${w.code} — ${w.title}`])},
    ...(studio ? [] : [{n:'team', l:'Anggota tim', type:'multi', opts:fieldUsers(true).filter(u => u.id !== S.me.id).map(u => [u.id, `${u.full_name} · ${ROLE[u.role]}`])}]),
    {type:'row', items:[{n:'work_date', l:'Tanggal', type:'date', v:todayW(), req:1}, {n:'due_date', l:'Target selesai', type:'date', v:todayW()}, ...(studio ? [] : [{n:'target_points', l:'Estimasi jumlah titik (opsional)', type:'number'}])]},
  ], async d => {
    await run(sb.rpc('propose_job', {p_id:uid(), p_project:d.project_id, p_title:d.title, p_description:d.description, p_job_type:d.job_type, p_work_date:d.work_date,
      p_due_date:d.due_date, p_team:d.team || [], p_target_points:d.target_points ? +d.target_points : null, p_work_order:d.work_order_id, p_reason:d.reason, p_location:d.location}));
    toast('Job diusulkan — menunggu persetujuan Section Head'); go(studio ? 'jobs_studio' : 'jobs_field');
  }, 'Usulkan job');
};
window.holdJob = async (id, hold) => {
  if (!hold) { await run(sb.rpc('hold_job', {p_assignment:id, p_hold:false})); toast('Job dilanjutkan'); return go(S.page); }
  form('Tahan job (90 Hold)', [{type:'html', html:'<div class="muted" style="font-size:12.5px">Progres tidak berubah dan peringatan keterlambatan berhenti sampai job dilanjutkan.</div>'}, {n:'reason', l:'Alasan Hold', type:'textarea', req:1, hint:'mis. izin akses belum keluar, cuaca, alat servis'}],
    async d => { await run(sb.rpc('hold_job', {p_assignment:id, p_hold:true, p_reason:d.reason})); toast('Job ditahan'); go(S.page); }, 'Tahan job');
};
window.acceptJob = async id => { await run(sb.rpc('accept_job', {p_assignment:id})); toast('Job diterima'); go(S.page); };
window.rotateForm = async id => {
  const a = await run(sb.from('assignments').select('*').eq('id', id).single());
  const field = S.profiles.filter(u => u.active && (a.category === 'studio' ? u.role === 'data_processor' : FIELD.includes(u.role))).map(u => [u.id, `${u.full_name} — ${regCode(u.region_id)} · ${ROLE[u.role]}`]);
  form(`Rotasi tim — ${a.title}`, [
    {type:'html', html:`<div class="muted" style="font-size:12.5px">Saat ini: PIC <b>${esc(userName(a.assigned_to))}</b>${a.team_member_ids?.length ? ', tim ' + esc(a.team_member_ids.map(userName).join(', ')) : ''}. Rotasi lintas regional diperbolehkan; PIC baru perlu menerima job kembali.</div>`},
    {n:'pic', l:'PIC baru', type:'select', req:1, v:a.assigned_to, opts:field}, {n:'team', l:'Anggota tim baru', type:'multi', v:a.team_member_ids || [], opts:field},
    {n:'reason', l:'Alasan rotasi', type:'textarea', req:1}
  ], async d => { await run(sb.rpc('rotate_assignment', {p_assignment:id, p_new_pic:d.pic, p_team:d.team || [], p_reason:d.reason})); toast('Tim dirotasi & tercatat'); go('assignments'); }, 'Rotasi');
};
window.rotHist = async id => {
  const rows = await run(sb.from('assignment_rotations').select('*').eq('assignment_id', id).order('rotated_at', {ascending:false}));
  $('#modalBox').innerHTML = `<h1>Riwayat rotasi tim</h1>${table(rows, [{l:'Waktu', f:r => fmtDT(r.rotated_at)}, {l:'PIC', f:r => `${esc(userName(r.old_pic))} → <b>${esc(userName(r.new_pic))}</b>`},
    {l:'Tim baru', f:r => esc((r.new_team || []).map(userName).join(', ') || '—')}, {l:'Alasan', k:'reason'}, {l:'Oleh', f:r => esc(userName(r.rotated_by))}], 'Belum pernah dirotasi')}
    <div style="text-align:right;margin-top:12px"><button onclick="closeModal()">Tutup</button></div>`;
  $('#modal').style.display = 'flex';
};

// =====================================================================
// SERAH TERIMA DATA LAPANGAN & DOKUMENTASI
// =====================================================================
PAGES.handovers = async m => {
  const fs = S._hoF || 'aktif';
  let q = sb.from('v_handovers').select('*').order('sent_at', {ascending:false}).limit(300);
  if (fs === 'aktif') q = q.in('status', ['dikirim','diterima','dikembalikan']);
  const rows = await run(q);
  m.innerHTML = `<h1>Serah Terima Data</h1><div class="sub">PIC Surveyor & asisten menyerahkan data lapangan dan dokumentasi ke Data Processing regional. Data Processing menerima (atau mengembalikan bila kurang), mengolah, lalu melaporkan ke Section Head. Waktu kirim, terima dan laporan tercatat otomatis.</div>
   <div class="toolbar">${isField() || isSH() ? '<button onclick="hoForm()">+ Kirim data</button>' : ''}
     <select onchange="S._hoF=this.value;go('handovers')"><option value="aktif" ${fs === 'aktif' ? 'selected' : ''}>Aktif</option><option value="semua" ${fs === 'semua' ? 'selected' : ''}>Semua</option></select></div>
   <div class="card" style="overflow-x:auto">${table(rows, [
     {l:'Dikirim', f:r => `${fmtDT(r.sent_at)}<div class="muted" style="font-size:11.5px">ukur ${fmtD(r.survey_date)}</div>`},
     {l:'Proyek · job', f:r => `<span class="mono">${esc(r.project_code)}</span> ${esc(r.assignment_title)}`},
     {l:'Dari → ke', f:r => `${esc(r.from_name)}<div class="muted" style="font-size:11.5px">→ ${esc(r.to_name || 'Data Processing regional')}</div>`},
     {l:'Isi', f:r => `${tag((r.kind || '').replace('_', ' '), 'info')}${r.points_count != null ? `<span class="muted"> ${num(r.points_count)} titik</span>` : ''}<div style="font-size:12px">${esc(r.note || '')}</div>`},
     {l:'Berkas', f:r => (r.file_list || []).map(f => `<div><a href="#" onclick="dl('${f.bucket}','${esc(f.storage_path)}');return false" class="mono" style="font-size:12px">${esc(f.file_name)}</a> ${st(f.stage)}</div>`).join('') || '—'},
     {l:'Foto', f:r => r.photo_paths?.length ? `<button class="sm ghost" onclick='showPhotos(${JSON.stringify(r.photo_paths)})'>${r.photo_paths.length} foto</button>` : '—'},
     {l:'Status', f:r => st(r.status) + (r.status === 'dikirim' ? `<div class="muted" style="font-size:11.5px">menunggu ${hrs(r.wait_hours)}</div>` : '')
        + (r.returned_note ? `<div style="color:var(--serious);font-size:12px">${esc(r.returned_note)}</div>` : '')},
     {l:'', f:r => `<div style="display:flex;gap:4px;flex-wrap:wrap">${(isDP() || isSH()) && r.status === 'dikirim' ? `<button class="sm ok" onclick="hoReceive('${r.id}')">Terima</button>` : ''}${
        (isDP() || isSH()) && ['dikirim','diterima'].includes(r.status) ? `<button class="sm bad" onclick="hoReturn('${r.id}')">Kembalikan</button>` : ''}${
        isDP() && r.status === 'diterima' ? `<button class="sm" onclick="roomGo('${r.assignment_id}')">Buka Ruang Olah</button>` : ''}</div>`}
   ], 'Belum ada serah terima data')}</div>`;
};
window.hoReceive = async id => { await run(sb.rpc('handover_receive', {p_id:id})); toast('Data diterima. Periksa QA/QC, lalu setujui'); go('handovers'); };
window.hoReturn = id => form('Kembalikan data ke PIC', [{n:'note', l:'Data / dokumentasi yang kurang atau perlu diperbaiki', type:'textarea', req:1}],
  async d => { await run(sb.rpc('handover_return', {p_id:id, p_note:d.note})); toast('Dikembalikan — PIC melihatnya di aplikasi Android'); go('handovers'); }, 'Kembalikan');
window.hoForm = async (aid, kind = 'data_lapangan') => {
  const as = await run(sb.from('assignments').select('id,title,project_id,status').in('status', ['planned','in_progress','returned','submitted']).order('due_date'));
  const mine = isField() ? as : as;
  form('Kirim data lapangan & dokumentasi ke Data Processing', [
    {n:'assignment_id', l:'Job', type:'select', req:1, v:aid, opts:mine.map(a => [a.id, `${projCode(a.project_id)} — ${a.title}`])},
    {type:'row', items:[{n:'kind', l:'Jenis', type:'select', req:1, v:kind, opts:[['data_lapangan','Data lapangan'],['qfield','Hasil QField (ZIP)'],['dokumentasi','Dokumentasi saja'],['revisi','Revisi data yang dikembalikan']]},
                        {n:'survey_date', l:'Tanggal ukur', type:'date', v:todayW(), req:1}, {n:'points_count', l:'Jumlah titik', type:'number'}]},
    {n:'files', l:'Berkas data (CSV/TXT/RW5/ZIP QField/GPKG/DXF…)', type:'file', multiple:true},
    {n:'photos', l:'Foto dokumentasi', type:'file', multiple:true, accept:'image/*'},
    {n:'note', l:'Catatan untuk Data Processing', type:'textarea', rows:2}
  ], async d => {
    if (!d.files?.length && !d.photos?.length) throw new Error('Lampirkan minimal satu berkas atau foto.');
    const a = mine.find(x => x.id === d.assignment_id), pid = a.project_id, hid = uid();
    const photo_paths = [];
    for (const f of d.photos || []) { const p = `${pid}/handover/${hid}/${uid()}_${safeName(f.name)}`;
      const up = await sb.storage.from('field-photos').upload(p, f); if (up.error) throw up.error; photo_paths.push(p); }
    const files = [];
    for (const f of d.files || []) { const p = `${pid}/handover/${hid}/${safeName(f.name)}`;
      const up = await sb.storage.from('raw-survey').upload(p, f); if (up.error) throw up.error; files.push([f, p]); }
    await run(sb.from('data_handovers').insert({id:hid, client_id:hid, assignment_id:d.assignment_id, from_user:S.me.id, kind:d.kind, survey_date:d.survey_date,
      points_count:d.points_count ? +d.points_count : null, note:d.note, photo_paths}));
    for (const [f, p] of files) {
      const fmt = fmtOf(f.name), qf = d.kind === 'qfield' && ['ZIP','GPKG'].includes(fmt);
      await run(sb.from('survey_files').insert({project_id:pid, assignment_id:d.assignment_id, handover_id:hid, file_name:f.name, format:fmt, storage_path:p, size_bytes:f.size,
        stage:'raw', survey_date:d.survey_date, metadata:qf ? {source:'qfield', handover_id:hid} : {source:'handover', handover_id:hid}}));
    }
    toast('Data terkirim ke Data Processing'); go('handovers');
  }, 'Kirim');
};

// =====================================================================
// LAPORAN OLAH DATA (Data Processing → Section Head)
// =====================================================================
PAGES.preports = async m => {
  const rows = await run(sb.from('processing_reports').select('*').order('submitted_at', {ascending:false}).limit(200));
  m.innerHTML = `<h1>Laporan Olah Data</h1><div class="sub">Data Processing melaporkan hasil pengolahan (berkas hasil olah / produk, jumlah titik, hasil QA/QC otomatis) ke Section Head untuk ditinjau & disetujui. Disetujui → serah terima data selesai; data lanjut divalidasi.</div>
   <div class="toolbar">${isDP() ? `<button onclick="go('board')">Buka Papan Job</button>` : ''}</div>
   <div class="card" style="overflow-x:auto">${table(rows, [
     {l:'Dikirim', f:r => fmtDT(r.submitted_at)}, {l:'Proyek', f:r => `<span class="mono">${esc(projCode(r.project_id))}</span>`},
     {l:'Oleh', f:r => esc(userName(r.submitted_by))},
     {l:'Ringkasan', f:r => esc(r.summary) + (r.issues ? `<div style="color:var(--warn);font-size:12px">Kendala: ${esc(r.issues)}</div>` : '') + (r.review_note ? `<div class="muted" style="font-size:12px">Catatan Section Head: ${esc(r.review_note)}</div>` : '')},
     {l:'Titik', cls:'right', f:r => num(r.points_processed)}, {l:'QA/QC', f:r => r.qaqc_result ? st(r.qaqc_result) : '<span class="muted">—</span>'},
     {l:'Serah terima · berkas', f:r => `${r.handover_ids.length} · ${r.file_ids.length}`}, {l:'Status', f:r => st(r.status)},
     {l:'', f:r => r.status === 'submitted' && isSH() ? `<button class="sm ok" onclick="decideUI('processing_report','${r.id}','approved')">Setujui</button> <button class="sm bad" onclick="decideUI('processing_report','${r.id}','returned')">Kembalikan</button>` : ''}
   ], 'Belum ada laporan olah')}</div>`;
};
window.preportForm = async (hoId) => {
  const [hos, files] = await Promise.all([
    run(sb.from('v_handovers').select('id,project_id,project_code,assignment_id,assignment_title,from_name,sent_at,points_count,status').in('status', ['dikirim','diterima']).order('sent_at')),
    run(sb.from('survey_files').select('id,project_id,file_name,stage,uploaded_at').in('stage', ['processed','validated']).order('uploaded_at', {ascending:false}).limit(300))]);
  const pre = hos.find(h => h.id === hoId);
  form('Laporan hasil olah data', [
    {n:'project_id', l:'Proyek', type:'select', req:1, v:pre?.project_id, opts:projOpts()},
    {n:'handover_ids', l:'Serah terima yang dilaporkan', type:'multi', v:pre ? [pre.id] : [], opts:hos.map(h => [h.id, `${h.project_code} · ${h.assignment_title} · ${h.from_name} · ${fmtDT(h.sent_at)}`])},
    {n:'file_ids', l:'Berkas hasil olah (hasil olah / produk)', type:'multi', opts:files.map(f => [f.id, `${projCode(f.project_id)} · ${f.file_name} (${f.stage})`]), hint:'Hasil QA/QC terburuk dari berkas ini diisi otomatis'},
    {n:'summary', l:'Ringkasan hasil olah', type:'textarea', req:1, v:pre ? `Olah data ${pre.assignment_title}` : ''},
    {type:'row', items:[{n:'points_processed', l:'Titik diolah', type:'number', v:pre?.points_count}, {n:'area_ha', l:'Luas (ha)', type:'number', step:'0.01'}]},
    {n:'issues', l:'Kendala / catatan', type:'textarea', rows:2}
  ], async d => {
    const bad = hos.filter(h => (d.handover_ids || []).includes(h.id) && h.project_id !== d.project_id);
    if (bad.length) throw new Error('Serah terima yang dipilih harus dari proyek yang sama.');
    await run(sb.from('processing_reports').insert({id:uid(), project_id:d.project_id, handover_ids:d.handover_ids || [], file_ids:d.file_ids || [], summary:d.summary,
      points_processed:+d.points_processed || 0, area_ha:d.area_ha ? +d.area_ha : null, issues:d.issues, submitted_by:S.me.id}));
    toast('Laporan olah dikirim ke Section Head'); go('preports');
  }, 'Kirim ke Section Head');
};

// =====================================================================
// LAPORAN HARIAN DATA PROCESSING
// =====================================================================
PAGES.dpdaily = async m => {
  const rows = await run(sb.from('dp_daily_reports').select('*').order('report_date', {ascending:false}).order('created_at', {ascending:false}).limit(200));
  m.innerHTML = `<h1>Laporan Harian Data Processing</h1><div class="sub">Catatan kegiatan per hari, ditinjau Section Head. Jam kerja 08.30 sampai 17.30, istirahat 12.00 sampai 13.00 (8 jam). Hasil sebuah job dihitung saat job itu selesai, bukan dari laporan harian.</div>
   <div class="toolbar">${isDP() ? '<button onclick="dpDailyForm()">+ Laporan harian</button>' : ''}</div>
   <div class="card" style="overflow-x:auto">${table(rows, [
     {l:'Tanggal', f:r => fmtD(r.report_date)}, {l:'Oleh', f:r => esc(userName(r.user_id))},
     {l:'Kegiatan', f:r => esc(r.activities) + (r.products ? `<div class="muted" style="font-size:12px">Produk: ${esc(r.products)}</div>` : '') + (r.obstacles ? `<div style="color:var(--warn);font-size:12px">Kendala: ${esc(r.obstacles)}</div>` : '')
        + (r.review_note ? `<div class="muted" style="font-size:12px">Catatan Section Head: ${esc(r.review_note)}</div>` : '')},
     {l:'Job', cls:'right', f:r => r.assignment_ids.length},
     {l:'Jam', cls:'right', f:r => num(r.work_hours, 1) + (r.work_hours != null && +r.work_hours !== 8 ? '<div style="color:var(--warn);font-size:11.5px">bukan 8 jam</div>' : '')}, {l:'Status', f:r => st(r.status)},
     {l:'', f:r => r.status === 'submitted' && isSH() ? `<button class="sm ok" onclick="decideUI('dp_daily_report','${r.id}','approved')">Setujui</button> <button class="sm bad" onclick="decideUI('dp_daily_report','${r.id}','returned')">Kembalikan</button>` : ''}
   ], 'Belum ada laporan harian')}</div>`;
};
window.dpDailyForm = async (preJob) => {
  const [as0, hos] = await Promise.all([run(sb.from('assignments').select('id,title,project_id,category,assigned_to').in('status', ['planned','in_progress','submitted','returned']).order('due_date')),
    run(sb.from('v_handovers').select('id,project_code,assignment_title,from_name,status').in('status', ['dikirim','diterima','dilaporkan']).order('sent_at', {ascending:false}).limit(100))]);
  const mineS = a => a.category === 'studio' && a.assigned_to === S.me.id;
  const as = [...as0.filter(mineS), ...as0.filter(a => !mineS(a))];
  form('Laporan harian Data Processing', [
    {n:'report_date', l:'Tanggal', type:'date', v:todayW(), req:1},
    {n:'activities', l:'Kegiatan hari ini', type:'textarea', req:1, hint:'mis. Olah CSV GNSS batas Blok C, koreksi kode, QA/QC, LandXML surface'},
    {n:'assignment_ids', l:'Job yang dikerjakan (job studio Anda di atas)', type:'multi', v:preJob ? [preJob] : [], opts:as.map(a => [a.id, `${a.category === 'studio' ? 'Studio' : 'Lapangan'} · ${projCode(a.project_id)} — ${a.title}`])},
    {n:'handover_ids', l:'Serah terima yang diproses', type:'multi', opts:hos.map(h => [h.id, `${h.project_code} · ${h.assignment_title} · ${h.from_name} (${STAT[h.status][0]})`])},
    {n:'work_hours', l:'Jam kerja', type:'number', step:'0.5', v:8, max:8, hint:'Jam kerja 08.30 sampai 17.30, istirahat 12.00 sampai 13.00, jadi paling banyak 8 jam. Lembur tidak dihitung: pekerjaan sesudah 17.30 dilanjutkan pada hari kerja berikutnya.'},
    {n:'products', l:'Produk yang dihasilkan', hint:'DTM, kontur, LandXML, peta A3, BA …'}, {n:'obstacles', l:'Kendala', type:'textarea', rows:2}
  ], async d => {
    await run(sb.from('dp_daily_reports').insert({client_id:uid(), user_id:S.me.id, report_date:d.report_date, activities:d.activities, assignment_ids:d.assignment_ids || [],
      handover_ids:d.handover_ids || [], files_processed:0, points_processed:0, work_hours:d.work_hours ? +d.work_hours : null,
      products:d.products, obstacles:d.obstacles}));
    let lanjut = ''; try { const {data:b} = await sb.rpc('hari_kerja_berikut', {p_user:S.me.id, p_tgl:d.report_date}); if (b) lanjut = '. Hari kerja berikutnya: ' + fmtD(b); } catch (e) {}
    toast('Laporan harian terkirim ke Section Head' + lanjut); go('dpdaily');
  }, 'Kirim');
};

// =====================================================================
// PERUBAHAN DATA (Data Processing → approval Section Head)
// =====================================================================
const TBL = {equipment:'Instrumen', equipment_calibrations:'Kalibrasi', software_licenses:'Lisensi software', personnel:'Personel', survey_code_dictionary:'Kamus kode'};
const COLL = {condition:'Kondisi', status:'Status', serial_no:'No. seri', serial_verified:'Seri terverifikasi', holder_personnel_id:'Pemegang', region_id:'Tim', notes:'Catatan',
  calibrated_on:'Tgl kalibrasi', valid_until:'Berlaku s/d', institution:'Lembaga', certificate_no:'No. sertifikat', certificate_path:'Sertifikat', equipment_id:'Alat',
  description:'Deskripsi', code:'Kode', brand:'Merk', model:'Tipe', ownership:'Kepemilikan', full_name:'Nama', position:'Jabatan', email:'Email', active:'Aktif'};
const crVal = (k, v) => v == null || v === '' ? '<span class="muted">kosong</span>' : k === 'region_id' ? esc(regCode(+v)) : esc(typeof v === 'object' ? JSON.stringify(v) : String(v));
const crDiff = r => Object.keys(r.payload).map(k => `<div style="font-size:12.5px"><b>${esc(COLL[k] || k)}</b>: ${r.action === 'update' ? crVal(k, r.before?.[k]) + ' → ' : ''}<span style="color:var(--good)">${crVal(k, r.payload[k])}</span></div>`).join('');
PAGES.changes = async m => {
  const fs = S._crF || 'pending';
  let q = sb.from('change_requests').select('*').order('requested_at', {ascending:false}).limit(200);
  if (fs !== 'all') q = q.eq('status', fs);
  const rows = await run(q);
  m.innerHTML = `<h1>Perubahan Data</h1><div class="sub">Perubahan register instrumen, kalibrasi, lisensi, personel dan kamus kode oleh Data Processing berlaku setelah disetujui Section Head. Sebelum/sesudah tersimpan; perubahan yang disetujui juga masuk jejak audit.</div>
   <div class="toolbar"><select onchange="S._crF=this.value;go('changes')">${[['pending','Menunggu persetujuan'],['approved','Disetujui'],['rejected','Ditolak'],['all','Semua']]
     .map(([v, l]) => `<option value="${v}" ${fs === v ? 'selected' : ''}>${l}</option>`).join('')}</select>
     ${isDP() ? '<span class="muted" style="font-size:12.5px">Ajukan perubahan dari menu Register Instrumen / Kamus Kode seperti biasa — formulir meminta alasan.</span>' : ''}</div>
   <div class="card" style="overflow-x:auto">${table(rows, [
     {l:'Diajukan', f:r => `${fmtDT(r.requested_at)}<div class="muted" style="font-size:11.5px">${esc(userName(r.requested_by))}</div>`},
     {l:'Data', f:r => `<b>${esc(TBL[r.target_table])}</b> ${tag(r.action === 'insert' ? 'baru' : 'ubah', 'info')}<div class="mono" style="font-size:12px">${esc(r.label || '')}</div>`},
     {l:'Perubahan (sebelum → sesudah)', f:crDiff}, {l:'Alasan', k:'reason'},
     {l:'Status', f:r => st(r.status) + (r.decision_note ? `<div class="muted" style="font-size:11.5px">${esc(r.decision_note)}</div>` : '') + (r.decided_by ? `<div class="muted" style="font-size:11px">${esc(userName(r.decided_by))} · ${fmtDT(r.decided_at)}</div>` : '')},
     {l:'', f:r => r.status === 'pending' && isSH() && r.requested_by !== S.me.id ? `<button class="sm ok" onclick="decideUI('change_request','${r.id}','approved')">Setujui</button> <button class="sm bad" onclick="decideUI('change_request','${r.id}','returned')">Tolak</button>` : ''}
   ], 'Tidak ada pengajuan')}</div>`;
};

// =====================================================================
// REVIEW & APPROVAL (satu antrean untuk semua jenis)
// =====================================================================
PAGES.approvals = async m => {
  const [q, hist] = await Promise.all([run(sb.from('v_review_queue').select('*').order('submitted_at')),
    run(sb.from('approvals').select('*').order('decided_at', {ascending:false}).limit(100))]);
  const mine = r => (r.approver === 'team_leader' && isSH()) || (r.approver === 'head_geodetic' && is('head_geodetic','admin'));
  const age = r => Math.round((Date.now() - new Date(r.submitted_at)) / 36e5);
  m.innerHTML = `<h1>Tinjauan & Persetujuan</h1><div class="sub">Section Head: job usulan surveyor, laporan harian lapangan, laporan olah & laporan harian Data Processing, perubahan data, hasil olah→tervalidasi (wajib lolos QA/QC). Head of Masterplanning: tervalidasi→disetujui & produk serahan.</div>
   <div class="card"><h2 style="margin-top:0">Menunggu keputusan (${q.length})</h2>${table(q, [{l:'Jenis', f:r => `<a href="#" onclick="go('${ENT[r.entity_type]?.[1] || 'approvals'}');return false">${esc(ENT[r.entity_type]?.[0] || r.entity_type)}</a>`},
     {l:'Proyek', f:r => esc(r.project_code || regCode(r.region_id))}, {l:'Item', k:'title'},
     {l:'Diajukan', f:r => fmtDT(r.submitted_at) + (age(r) >= 24 ? ' ' + tag(hrs(age(r)), 'warn') : '')}, {l:'Penyetuju', f:r => esc(ROLE[r.approver])},
     {l:'', f:r => mine(r) ? `<button class="sm ok" onclick="decideUI('${r.entity_type}','${r.entity_id}','approved')">Setujui</button> <button class="sm bad" onclick="decideUI('${r.entity_type}','${r.entity_id}','returned')">Kembalikan</button>` : '<span class="muted">—</span>'}])}</div>
   <div class="card"><h2 style="margin-top:0">Riwayat keputusan</h2>${table(hist, [{l:'Waktu', f:r => fmtDT(r.decided_at)}, {l:'Jenis', f:r => esc(ENT[r.entity_type]?.[0] || r.entity_type)}, {l:'Keputusan', f:r => st(r.decision)},
     {l:'Oleh', f:r => esc(userName(r.decided_by))}, {l:'Peran', f:r => esc(ROLE[r.decided_role])}, {l:'Catatan', k:'note'}])}</div>`;
};

// =====================================================================
// KPI KEGIATAN & PERSONEL
// =====================================================================
const pctCell = (v, t, lag) => v == null ? '<span class="muted">—</span>' : `<span class="${(lag ? v <= t : v >= t) ? '' : 't-warn'}">${num(v, 1)}${lag ? '' : '%'}</span>`;
PAGES.kpi = async m => {
  const months = [...Array(6)].map((_, i) => { const d = new Date(); d.setDate(1); d.setMonth(d.getMonth() - i); return d.toISOString().slice(0, 7) + '-01'; });
  const bulan = S._kpiM || months[0];
  const [pers, act, tg, sh] = await Promise.all([run(sb.from('v_kpi_person_month').select('*').eq('bulan', bulan).order('skor', {ascending:false, nullsFirst:false})),
    run(sb.from('v_kpi_activity').select('*').gte('due_date', bulan).order('due_date').limit(300)),
    run(sb.from('kpi_targets').select('*').order('applies')), run(sb.from('v_kpi_section_head').select('*').eq('bulan', bulan))]);
  const T = Object.fromEntries(tg.map(t => [t.key, +t.target]));
  const self = isField() ? pers.filter(p => p.user_id === S.me.id) : pers;
  const lap = self.filter(p => FIELD.includes(p.role)), dp = self.filter(p => p.role === 'data_processor');
  const actRows = isField() ? act.filter(a => a.assigned_to === S.me.id || (a.team_member_ids || []).includes(S.me.id)) : act;
  m.innerHTML = `<h1>KPI Kegiatan & Personel</h1><div class="sub">Dihitung otomatis dari laporan harian, serah terima, laporan olah dan persetujuan — tidak diisi manual. Skor = rata-rata capaian komponen yang memiliki data (0–100). Angka berwarna = di bawah target.</div>
   <div class="toolbar"><select onchange="S._kpiM=this.value;go('kpi')">${months.map(x => `<option value="${x}" ${x === bulan ? 'selected' : ''}>${new Date(x + 'T00:00:00').toLocaleDateString('id-ID', {month:'long', year:'numeric'})}</option>`).join('')}</select>
     <button class="ghost" onclick="kpiCsv('${bulan}')">Ekspor CSV (untuk laporan KPI ke HRBP)</button>${isSH() ? '<button class="ghost" onclick="kpiTargets()">Atur target KPI</button>' : ''}</div>
   <div class="card" style="overflow-x:auto"><h2 style="margin-top:0">PIC Surveyor & Asisten</h2>${table(lap, [
     {l:'Nama', f:r => `<b>${esc(r.full_name)}</b><div class="muted" style="font-size:11px">${esc(ROLE[r.role])} · ${esc(regCode(r.region_id))}</div>`},
     {l:'Hari lapangan', cls:'right', f:r => num(r.hari_hadir)}, {l:'Hari lapor', cls:'right', f:r => num(r.lap_hari_lapor)},
     {l:`Laporan harian ≥${T.lap_kepatuhan}%`, cls:'right', f:r => pctCell(r.lap_kepatuhan_pct, T.lap_kepatuhan)},
     {l:`Tanpa revisi ≥${T.lap_ok_pertama}%`, cls:'right', f:r => pctCell(r.lap_ok_pertama_pct, T.lap_ok_pertama)},
     {l:`Serah terima ≤H+1 ≥${T.lap_serah_terima}%`, cls:'right', f:r => pctCell(r.lap_serah_terima_pct, T.lap_serah_terima)},
     {l:`Job tepat waktu ≥${T.lap_job_tepat}%`, cls:'right', f:r => pctCell(r.lap_job_tepat_pct, T.lap_job_tepat)},
     {l:`Terima WO ≤${T.lap_terima_wo_jam} jam`, cls:'right', f:r => pctCell(r.terima_wo_jam, T.lap_terima_wo_jam, true)},
     {l:'Titik resmi', cls:'right', f:r => `${num(r.titik)}${r.titik_lapor != null && +r.titik_lapor !== +r.titik ? `<div class="muted" style="font-size:11px">dilaporkan ${num(r.titik_lapor)}</div>` : ''}`}, {l:'Skor', f:r => r.skor == null ? '—' : meter(r.skor, r.skor >= 85 ? 'good' : r.skor >= 70 ? 'warn' : 'crit')}], 'Belum ada data bulan ini')}</div>
   ${isField() ? '' : `<div class="card" style="overflow-x:auto"><h2 style="margin-top:0">Data Processing</h2>${table(dp, [
     {l:'Nama', f:r => `<b>${esc(r.full_name)}</b><div class="muted" style="font-size:11px">${esc(regCode(r.region_id))}</div>`},
     {l:'Hari kerja', cls:'right', f:r => num(r.hari_kerja)}, {l:'Hari lapor', cls:'right', f:r => num(r.dp_hari_lapor)},
     {l:`Laporan harian ≥${T.dp_kepatuhan}%`, cls:'right', f:r => pctCell(r.dp_kepatuhan_pct, T.dp_kepatuhan)},
     {l:`Respon terima ≤${T.dp_respon_jam} jam`, cls:'right', f:r => pctCell(r.dp_respon_jam, T.dp_respon_jam, true)},
     {l:`Olah ≤${T.dp_olah_hari} hari`, cls:'right', f:r => pctCell(r.dp_olah_hari, T.dp_olah_hari, true)},
     {l:`Tanpa revisi ≥${T.dp_ok_pertama}%`, cls:'right', f:r => pctCell(r.dp_ok_pertama_pct, T.dp_ok_pertama)},
     {l:`Lulus QA/QC ≥${T.dp_qaqc_lulus}%`, cls:'right', f:r => pctCell(r.dp_qaqc_lulus_pct, T.dp_qaqc_lulus)},
     {l:'Titik diolah', cls:'right', f:r => num(r.titik_olah)}, {l:'Skor', f:r => r.skor == null ? '—' : meter(r.skor, r.skor >= 85 ? 'good' : r.skor >= 70 ? 'warn' : 'crit')}], 'Belum ada data bulan ini')}</div>
   <div class="card" style="overflow-x:auto"><h2 style="margin-top:0">Section Head — waktu respon persetujuan (target ≤ ${T.sh_respon_jam} jam)</h2>${table(sh, [
     {l:'Jenis', f:r => esc(ENT[r.entity_type]?.[0] || r.entity_type)}, {l:'Keputusan', cls:'right', k:'keputusan'}, {l:'Rata-rata', cls:'right', f:r => hrs(r.rata_jam)},
     {l:'Tepat waktu', f:r => meter(r.tepat_pct, r.tepat_pct >= 90 ? 'good' : 'warn')}], 'Belum ada keputusan bulan ini')}</div>`}
   <div class="card" style="overflow-x:auto"><h2 style="margin-top:0">KPI per kegiatan (job bertenggat bulan ini & sesudahnya)</h2>${table(actRows, [
     {l:'Job', f:r => `<b>${esc(r.title)}</b><div class="muted" style="font-size:11.5px"><span class="mono">${esc(r.project_code)}</span> ${esc(r.wo_code || (r.origin === 'surveyor' ? 'usulan surveyor' : ''))} · ${esc(jobType(r.job_type))}</div>`},
     {l:'PIC', k:'pic_name'}, {l:'Tahap', f:r => tag(r.tahap, r.tahap === 'Terlambat' ? 'crit' : r.tahap === 'Selesai' || r.tahap === 'Hasil olah disetujui' ? 'good' : 'info')},
     {l:'Terima WO', cls:'right', f:r => hrs(r.terima_wo_jam)}, {l:'Lapor (hari)', cls:'right', f:r => `${num(r.reports)} (${num(r.report_days)})`},
     {l:'Titik / target', cls:'right', f:r => `${num(r.points_reported)}${r.target_points ? ' / ' + num(r.target_points) : ''}`},
     {l:'Serah terima', cls:'right', f:r => `${num(r.handovers)}${r.avg_receive_hours != null ? ' · ' + hrs(r.avg_receive_hours) : ''}`},
     {l:'Hasil olah', f:r => r.reports_olah ? `${r.reports_olah} laporan ${r.qaqc_result ? st(r.qaqc_result) : ''}` : '—'},
     {l:'Tenggat', f:r => fmtD(r.due_date) + (r.tepat_waktu === false ? ' ' + tag('Lewat', 'crit') : '')}], 'Belum ada job')}</div>`;
};
window.kpiCsv = async bulan => {
  const rows = await run(sb.from('v_kpi_person_month').select('*').eq('bulan', bulan));
  const cols = ['full_name','role','region_id','hari_hadir','lap_hari_lapor','lap_kepatuhan_pct','lap_ok_pertama_pct','lap_serah_terima_pct','lap_job_tepat_pct','terima_wo_jam','titik','titik_lapor',
    'hari_kerja','dp_hari_lapor','dp_kepatuhan_pct','dp_respon_jam','dp_olah_hari','dp_ok_pertama_pct','dp_qaqc_lulus_pct','titik_olah','skor'];
  const q = v => v == null ? '' : `"${String(v).replace(/"/g, '""')}"`;
  const csv = '\ufeff' + [cols.join(';'), ...(isField() ? rows.filter(r => r.user_id === S.me.id) : rows)
    .map(r => cols.map(c => q(c === 'role' ? ROLE[r[c]] : c === 'region_id' ? regCode(r[c]) : r[c])).join(';'))].join('\r\n');
  const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([csv], {type:'text/csv'})); a.download = `KPI_LGIP_${bulan.slice(0, 7)}.csv`; a.click();
};
window.kpiTargets = async () => {
  const tg = await run(sb.from('kpi_targets').select('*').order('applies'));
  form('Target KPI', tg.map(t => ({n:t.key, l:`${t.label} (${t.unit}) — ${t.applies.replace('_', ' ')}`, type:'number', step:'0.5', v:t.target, req:1})),
    async d => { for (const t of tg) if (+d[t.key] !== +t.target) await run(sb.from('kpi_targets').update({target:+d[t.key]}).eq('key', t.key)); toast('Target KPI diperbarui'); go('kpi'); });
};

// =====================================================================
// COMMAND CENTER — 9 ALUR KERJA & KPI
// =====================================================================
const PIPE = [['wo_baru','WO baru','Section Head'],['job_usulan','Job usulan','Section Head'],['job_belum_diterima','Job belum diterima','PIC'],['job_studio_aktif','Job studio aktif','Data Processing'],
  ['lapangan_review','Laporan lapangan','Section Head'],['st_menunggu','Data belum diterima','Data Processing'],['st_diolah','Sedang diolah','Data Processing'],
  ['olah_review','Laporan olah','Section Head'],['validasi_menunggu','Validasi data','Section Head'],['harian_dp_review','Harian DP','Section Head'],['perubahan_menunggu','Perubahan data','Section Head']];
function pipelineTable(pl) {
  return `<div style="overflow-x:auto"><table><thead><tr><th>Tim</th>${PIPE.map(([, l, w]) => `<th class="right">${l}<div class="muted" style="font-size:10.5px;font-weight:400">${w}</div></th>`).join('')}</tr></thead>
   <tbody>${pl.map(r => `<tr><td><b>${esc(r.region_code)}</b></td>${PIPE.map(([k]) => `<td class="right mono">${r[k] ? `<b class="t-${r[k] >= 5 ? 'crit' : 'warn'}">${r[k]}</b>` : '<span class="muted">0</span>'}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`;
}
const sowTable = rows => table(rows, [{l:'SOW', f:r => `<b class="mono">${esc(r.code)}</b> ${esc(r.name)}<div class="muted" style="font-size:11.5px">${esc(r.domain)} · ${esc(r.frequency)}</div>`},
  {l:'WO aktif', cls:'right', f:r => num(r.wo_aktif)}, {l:'Job aktif', cls:'right', f:r => num(r.job_aktif)}, {l:'Hold', cls:'right', f:r => r.job_hold ? tag(r.job_hold, 'crit') : '0'},
  {l:'Terlambat', cls:'right', f:r => r.job_terlambat ? tag(r.job_terlambat, 'crit') : '0'}, {l:'Selesai', cls:'right', f:r => num(r.job_selesai)}, {l:'Progres job aktif', f:r => r.progres_aktif == null ? '<span class="muted">—</span>' : meter(r.progres_aktif)}]);
PAGES.reference = async m => {
  const RC = {A:'Penanggung jawab akhir', R:'Pelaksana', S:'Pendukung', C:'Dimintai masukan', I:'Diberi tahu'}, sh = isSH(), codes = {SH:0, DP:1, SVY:2, AST:3};
  const rc = v => v ? tag(v, /A/.test(v) ? 'crit' : v === 'R' ? 'good' : v === 'S' ? 'warn' : 'info') : '—';
  m.innerHTML = `<h1>Referensi Kerja</h1><div class="sub">Lingkup kerja, pembagian tanggung jawab (RACI), tahap status job dan peran tim survey. Dipakai bersama oleh Work Order, job, Command Center dan aplikasi Android.</div>
   <div class="card" style="overflow-x:auto"><h2 style="margin-top:0">Lingkup kerja & RACI</h2>${table(S.sow, [{l:'Kode', f:r => `<b class="mono">${esc(r.code)}</b>`}, {l:'Lingkup kerja', f:r => `${esc(r.name)}${r.active ? '' : ' ' + tag('Nonaktif', 'warn')}<div class="muted" style="font-size:11.5px">${esc(r.domain)} · ${esc(r.module)}</div>`},
     {l:'Frekuensi', k:'frequency'}, {l:'Section Head', f:r => rc(r.raci_sh)}, {l:'Data Processing', f:r => rc(r.raci_dp)}, {l:'Surveyor', f:r => rc(r.raci_svy)}, {l:'Asisten', f:r => rc(r.raci_ast)},
     {l:'', f:r => sh ? `<button class="sm ghost" onclick="sowEdit('${r.code}')">Edit</button>` : ''}])}
     <div class="muted" style="font-size:12px;margin-top:6px">${Object.entries(RC).map(([k, v]) => `${k} = ${v}`).join(' · ')}</div></div>
   <div class="card" style="overflow-x:auto"><h2 style="margin-top:0">Tahap status job</h2>${table(S.tahap || [], [{l:'Tahap', f:r => tag(r.nama, tahapKind(r.kode))}, {l:'Giliran', f:r => esc(r.pelaku)},
     {l:'Progres', f:r => r.persen == null ? `<span class="muted">${r.kode === 'tahan' ? 'tetap di persen terakhir' : 'tidak dihitung'}</span>` : meter(+r.persen)}])}
     <div class="muted" style="font-size:12px;margin-top:6px">Tahap terisi otomatis dari kejadian di job, dan menjadi satu-satunya ukuran tahap di Portal, Command Center, tautan, dan aplikasi HP. Persen yang dilaporkan petugas ditampilkan terpisah sebagai laporan petugas.</div></div>
   <div class="card" style="overflow-x:auto"><h2 style="margin-top:0">Peran tim</h2>${table([...S.refRole].sort((a, b) => codes[a.code] - codes[b.code]), [{l:'Kode', f:r => `<b class="mono">${esc(r.code)}</b>`}, {l:'Peran', k:'name'}, {l:'Tanggung jawab', k:'responsibility'}, {l:'Isian di Portal', k:'portal_input'}])}</div>`;
};
window.sowEdit = code => { const s = S.sow.find(x => x.code === code), R = ['A/R','A','R','S','C','I'].map(x => [x, x]);
  form(`Ubah SOW ${code}`, [{n:'name', l:'Lingkup kerja', v:s.name, req:1}, {type:'row', items:[{n:'domain', l:'Domain', v:s.domain, req:1}, {n:'frequency', l:'Frekuensi', v:s.frequency}]},
    {type:'row', items:[{n:'raci_sh', l:'Section Head', type:'select', v:s.raci_sh, opts:R}, {n:'raci_dp', l:'Data Processing', type:'select', v:s.raci_dp, opts:R}]},
    {type:'row', items:[{n:'raci_svy', l:'Surveyor', type:'select', v:s.raci_svy, opts:R}, {n:'raci_ast', l:'Asisten', type:'select', v:s.raci_ast, opts:R}]}, {n:'active', l:'Aktif', type:'checkbox', v:s.active}],
    async d => { await run(sb.from('ref_sow').update(d).eq('code', code)); await loadMaster(); toast('Referensi diperbarui'); go('reference'); }); };
PAGES.cc_workflow = async m => {
  const bulan = todayW().slice(0, 7) + '-01';
  const [sow, pl, q, ho, kp, sh] = await Promise.all([run(sb.from('v_sow_summary').select('*').order('code')), run(sb.from('v_workflow_pipeline').select('*').order('region_id')), run(sb.from('v_review_queue').select('*').order('submitted_at').limit(10)),
    run(sb.from('v_handovers').select('*').eq('status', 'dikirim').order('sent_at').limit(10)),
    run(sb.from('v_kpi_person_month').select('*').eq('bulan', bulan).order('skor', {ascending:true, nullsFirst:false})), run(sb.from('v_kpi_section_head').select('*').eq('bulan', bulan))]);
  const shAvg = sh.length ? sh.reduce((a, r) => a + r.rata_jam * r.keputusan, 0) / sh.reduce((a, r) => a + r.keputusan, 0) : null;
  const sc = kp.filter(k => k.skor != null);
  m.innerHTML = `<h1>Alur Kerja & KPI</h1><div class="sub">Work Order → Job → Lapangan → Serah terima → Olah → Tinjauan Section Head → Validasi. Angka = item yang sedang menunggu di setiap tahap; ≥5 ditandai merah.</div>
   <div class="grid kpis" style="margin-bottom:14px">
     <div class="kpi"><div class="l">Menunggu Section Head</div><div class="v">${pl.reduce((a, r) => a + r.job_usulan + r.lapangan_review + r.olah_review + r.validasi_menunggu + r.harian_dp_review + r.perubahan_menunggu, 0)}</div></div>
     <div class="kpi"><div class="l">Data belum diterima DP</div><div class="v">${pl.reduce((a, r) => a + r.st_menunggu, 0)}</div></div>
     <div class="kpi"><div class="l">Waktu persetujuan rata-rata</div><div class="v">${shAvg == null ? '—' : hrs(Math.round(shAvg * 10) / 10)}</div></div>
     ${isDP() ? '' : `<div class="kpi"><div class="l">Skor KPI tim rata-rata</div><div class="v">${sc.length ? num(sc.reduce((a, k) => a + +k.skor, 0) / sc.length, 1) : '—'}</div></div>`}</div>
   <div class="card"><h2 style="margin-top:0">Saluran alur kerja per tim</h2>${pipelineTable(pl)}</div>
   <div class="card" style="overflow-x:auto"><h2 style="margin-top:0">Beban kerja per lingkup kerja</h2>${sowTable(sow)}</div>
   <div class="grid2"><div class="card"><h2 style="margin-top:0">Antrean persetujuan tertua</h2>${table(q, [{l:'Jenis', f:r => esc(ENT[r.entity_type]?.[0] || r.entity_type)}, {l:'Item', k:'title'},
       {l:'Menunggu', cls:'right', f:r => hrs(Math.round((Date.now() - new Date(r.submitted_at)) / 36e5))}], 'Tidak ada antrean')}</div>
     <div class="card"><h2 style="margin-top:0">Data lapangan belum diterima</h2>${table(ho, [{l:'Dari', k:'from_name'}, {l:'Ke', k:'to_name'}, {l:'Job', k:'assignment_title'},
       {l:'Menunggu', cls:'right', f:r => hrs(r.wait_hours)}], 'Semua data sudah diterima')}</div></div>
   ${isDP() ? '' : `<div class="card"><h2 style="margin-top:0">Skor KPI bulan ini (terendah dulu)</h2>${table(sc, [{l:'Nama', k:'full_name'}, {l:'Peran', f:r => esc(ROLE[r.role])}, {l:'Tim', f:r => esc(regCode(r.region_id))},
     {l:'Skor', f:r => meter(r.skor, r.skor >= 85 ? 'good' : r.skor >= 70 ? 'warn' : 'crit')}], 'Belum ada data KPI')}
     <div style="margin-top:8px"><button class="sm ghost" onclick="switchApp('portal');setTimeout(()=>go('kpi'),50)">Rincian KPI</button></div></div>`}`;
};

// ---------- matriks peran (halaman Pengguna) ----------
roleMatrix = function () {
  const R = ['surveyor','asisten_surveyor','data_processor','team_leader','head_geodetic','executive'];
  const rows = [
    ['Buat Work Order (Masterplanning / divisi lain)', ['—','—','—','✓','✓','—']],
    ['Terbitkan job, tetapkan PIC, rotasi tim', ['—','—','—','✓','—','—']],
    ['Terima WO / job lapangan, job usulan bila job harian belum ada', ['✓','✓','—','setujui','—','—']],
    ['Terima WO / job studio (olah data, gambar, laporan, pemutakhiran database), usulan job studio', ['—','—','✓','setujui','—','—']],
    ['Catat cuti / sakit / izin', ['—','—','—','✓','lihat','—']],
    ['Kirim lokasi, laporan harian lapangan & foto', ['✓','✓','—','tinjau','—','—']],
    ['Serah terima data & dokumentasi ke Data Processing', ['kirim','kirim','terima','—','—','—']],
    ['Olah data, QA/QC, laporan olah data', ['—','—','✓','tinjau','—','—']],
    ['Laporan harian Data Processing', ['—','—','✓','tinjau','—','—']],
    ['Ubah register instrumen, kalibrasi, lisensi, personel, kamus kode', ['—','—','ajukan','✓ + setujui','—','—']],
    ['Validasi data (hasil olah → tervalidasi)', ['—','—','—','✓','—','—']],
    ['Setujui data rekayasa & produk serahan', ['—','—','—','—','✓','—']],
    ['KPI (penilaian kinerja)', ['— (dinilai)','— (dinilai)','— (dinilai)','semua + target','semua','semua']],
    ['Command Center', ['—','—','lihat','penuh','penuh','lihat']],
    ['Atur pengguna & peran', ['—','—','—','✓','—','—']]];
  return `<table><thead><tr><th>Hak akses</th>${R.map(r => `<th>${esc(ROLE[r])}</th>`).join('')}</tr></thead><tbody>${rows.map(([l, v]) => `<tr><td>${l}</td>${v.map(x => `<td>${x}</td>`).join('')}</tr>`).join('')}</tbody></table>
   <div class="muted" style="font-size:12px;margin-top:6px">Admin = semua hak. Aturan ditegakkan di database (RLS & fungsi), bukan hanya di tampilan. Aplikasi Android menampilkan modul sesuai peran saat masuk.</div>`;
};

// =====================================================================
// v0.4.1 — JOB SELESAI, SATU JALUR UNGGAH DATA, TIM & INSTRUMEN
// =====================================================================
window.submitJob = (id, cat) => form('Ajukan job selesai ke Section Head', [
  {type:'html', html:cat === 'studio' ? '<div class="muted" style="font-size:12.5px">Syarat job studio: job sudah disebut di laporan harian Data Processing Anda.</div>'
    : '<div class="muted" style="font-size:12.5px">Syarat: sudah ada laporan harian dan berkas data ukur (bukan hanya foto) sudah dikirim. Job tanpa data wajib diberi alasan.</div>'},
  {n:'note', l:cat === 'studio' ? 'Ringkasan keluaran (berkas, gambar, laporan)' : 'Ringkasan hasil / alasan bila tanpa serah terima data', type:'textarea', rows:3}],
  async d => { await run(sb.rpc('submit_job', {p_assignment:id, p_note:d.note})); toast('Job diajukan selesai — menunggu Section Head'); go(S.page); }, 'Ajukan selesai');

// Satu jalur masuk data lapangan: PIC/asisten selalu lewat Serah Terima; DP/Section Head unggah langsung dengan alasan
const _uploadForm = window.uploadForm;
window.uploadForm = async () => {
  if (isField()) { toast('Data lapangan dikirim lewat Serah Terima Data agar diterima Data Processing'); return hoForm(); }
  await _uploadForm();
  const frm = $('#frm'); if (!frm || $('#f_upload_reason')) return;
  frm.querySelector('textarea, [id=f_note]')?.closest('div')?.insertAdjacentHTML('beforebegin',
    `<div><label>Alasan unggah langsung (bukan lewat serah terima) *</label><input id="f_upload_reason" required placeholder="mis. data vendor, data arsip, olah ulang"></div>`);
  frm.addEventListener('submit', () => { window._uploadReason = $('#f_upload_reason')?.value || null; }, {capture:true});
};
const _qfUpload = window.qfUpload;
window.qfUpload = () => {
  if (isField()) return hoForm(null, 'qfield');
  _qfUpload();
  const frm = $('#frm'); if (!frm) return;
  frm.querySelector('[id=f_assignment_id]')?.closest('div')?.insertAdjacentHTML('afterend',
    `<div><label>Alasan unggah langsung (PIC sebaiknya mengirim lewat aplikasi Android) *</label><input id="f_upload_reason" required></div>`);
  frm.addEventListener('submit', () => { window._uploadReason = $('#f_upload_reason')?.value || null; }, {capture:true});
};
// alasan unggah langsung ikut tersimpan di metadata berkas
(() => {
  const _from = sb.from.bind(sb);
  sb.from = t => {
    const q = _from(t);
    if (t !== 'survey_files') return q;
    const _ins = q.insert.bind(q);
    q.insert = (row, ...rest) => {
      if (window._uploadReason && row && !Array.isArray(row) && !row.handover_id) {
        row = {...row, metadata:{...(row.metadata || {}), upload_reason:window._uploadReason, uploaded_direct:true}}; window._uploadReason = null;
      }
      return _ins(row, ...rest);
    };
    return q;
  };
})();

// ---------- AKUN (fungsi server lgip-akun) ----------
async function akunFn(body){
  const {data, error} = await sb.functions.invoke('lgip-akun', {body});
  if (error) { let m = `Fungsi akun tidak dapat dihubungi. Pastikan Portal dibuka dari ${window.LGIP_CONFIG.PORTAL_URL}web/ lalu coba lagi.`; try { m = (await error.context.json()).error || m; } catch(e) {} throw new Error(m); }
  return data;
}
function showCred(r, title){
  const url = location.href.split(/[?#]/)[0], txt = `Akun LGIP\nPortal: ${url}\nEmail: ${r.email}\nKata sandi awal: ${r.password}\nGanti kata sandi saat pertama masuk.`;
  setTimeout(() => { $('#modalBox').innerHTML = `<h1>${esc(title)}</h1><div class="muted">Sampaikan langsung kepada pemilik akun. Kata sandi ini hanya tampil sekali dan tidak disimpan.</div>
    <pre class="mono" style="background:var(--chip);padding:12px;border-radius:8px;white-space:pre-wrap;user-select:all">${esc(txt)}</pre>
    ${(r.warnings || []).map(w => `<div style="margin-bottom:6px">${tag('Perhatian', 'warn')} ${esc(w)}</div>`).join('')}
    <div style="display:flex;gap:8px;justify-content:flex-end;margin-top:14px"><button class="ghost" id="cpCred">Salin</button><button onclick="closeModal();$('#modalBox').innerHTML=''">Sudah dicatat</button></div>`;
    $('#modal').style.display = 'flex';
    $('#cpCred').onclick = () => navigator.clipboard.writeText(txt).then(() => toast('Disalin'), () => toast('Pilih teksnya lalu salin manual', true)); }, 60);
}
window.accountForm = async () => {
  const pers = (await run(sb.from('personnel').select('id,code,full_name,region_id,position,email').is('profile_id', null).eq('active', true).order('code')));
  form('Akun baru', [
    {n:'pers', l:'Ambil dari Register personel', type:'select', opts:pers.map(p => [p.id, `${p.code} — ${p.full_name}`]), hint:'Kosongkan bila belum ada di Register'},
    {type:'row', items:[{n:'full_name', l:'Nama lengkap', req:1}, {n:'email', l:'Email kantor', type:'email', req:1}]},
    {type:'row', items:[{n:'role', l:'Peran', type:'select', req:1, v:'surveyor', opts:Object.entries(ROLE).filter(([k]) => k !== 'admin' || S.me.role === 'admin')},
                        {n:'region_id', l:'Tim regional', type:'select', v:S._tmR, opts:S.regions.map(r => [r.id, `${r.code} — ${r.name}`]), hint:'Wajib untuk surveyor, asisten dan Data Processing'}]}
  ], async d => { const r = await akunFn({action:'create', email:d.email, full_name:d.full_name, role:d.role, region_id:d.region_id ? +d.region_id : null, personnel_id:d.pers});
    try { await loadMaster(); go(S.page); } catch(e) {} showCred(r, 'Akun dibuat'); }, 'Buat akun');
  $('#f_pers').onchange = e => { const p = pers.find(x => x.id === e.target.value); if (!p) return;
    $('#f_full_name').value = p.full_name; if (p.email) $('#f_email').value = p.email; if (p.region_id) $('#f_region_id').value = p.region_id; if (p.position && $(`#f_role option[value="${p.position}"]`)) $('#f_role').value = p.position; };
};
window.resetPw = id => { const u = S.profiles.find(x => x.id === id) || {};
  form(`Atur ulang kata sandi — ${u.full_name || ''}`, [{type:'html', html:'<div class="muted">Kata sandi lama langsung tidak berlaku. Kata sandi baru tampil sekali dan harus diganti pemiliknya saat masuk.</div>'}],
    async () => showCred(await akunFn({action:'reset', user_id:id}), 'Kata sandi baru'), 'Reset'); };

// ---------- TIM & INSTRUMEN (Section Head) ----------
PAGES.team = async m => {
  const rg = S._tmR || S.me.region_id || S.regions[0]?.id;
  const [users, pers, eq, tc, tr, act] = await Promise.all([
    run(sb.from('profiles').select('id,full_name,email,role,region_id,active').order('full_name')),
    run(sb.from('personnel').select('*').order('code')),
    run(sb.from('v_equipment_register').select('*').order('id_instrumen')),
    run(sb.from('team_changes').select('*').order('changed_at', {ascending:false}).limit(15)),
    run(sb.from('equipment_transfers').select('*').order('moved_at', {ascending:false}).limit(15)),
    run(sb.from('assignments').select('assigned_to,team_member_ids').in('status', ['planned','in_progress','returned','submitted']))]);
  const lv = await run(sb.from('leaves').select('profile_id,kind,end_date').lte('start_date', todayW()).gte('end_date', todayW()));
  S._pers = pers; S._eqReg = eq;
  const canW = isSH();
  const members = users.filter(u => u.region_id === rg && u.role !== 'admin');
  const unlinked = pers.filter(p => p.region_id === rg && !p.profile_id);
  const unassigned = users.filter(u => !u.region_id && u.role !== 'admin');
  const persOf = id => pers.find(p => p.profile_id === id);
  const holds = id => { const p = persOf(id); return p ? eq.filter(e => e.pemegang_id === p.code).length : 0; };
  const jobs = id => act.filter(a => a.assigned_to === id || (a.team_member_ids || []).includes(id)).length;
  const teq = eq.filter(e => e.region_id === rg);
  m.innerHTML = `<h1>Tim & Instrumen</h1><div class="sub">Section Head mengatur susunan tim per regional (peran, regional, status akun) dan perpindahan instrumen antar tim / pemegang. Semua perubahan tercatat; data personel di Register mengikuti akun.</div>
   <div class="tabs" role="tablist">${S.regions.map(r => `<button role="tab" class="${r.id === rg ? 'on' : ''}" onclick="S._tmR=${r.id};go('team')">${esc(r.code)} — ${esc(r.name)}</button>`).join('')}</div>
   <div class="grid2">
    <div class="card"><h2 style="margin-top:0">Anggota tim (${members.filter(u => u.active).length} aktif)</h2>
     ${table(members, [
       {l:'Nama', f:u => `<b>${esc(u.full_name)}</b><div class="muted" style="font-size:11.5px">${esc(u.email || '')}${persOf(u.id) ? ' · ' + esc(persOf(u.id).code) : ''}</div>`},
       {l:'Peran', f:u => esc(ROLE[u.role] || u.role)}, {l:'Akun', f:u => (u.active ? tag('Aktif', 'good') : tag('Nonaktif', 'info'))
          + (lv.find(l => l.profile_id === u.id) ? ' ' + tag(`${LEAVE_K[lv.find(l => l.profile_id === u.id).kind]} s/d ${fmtD(lv.find(l => l.profile_id === u.id).end_date)}`, 'warn') : '')},
       {l:'Job aktif', cls:'right', f:u => jobs(u.id)}, {l:'Pegang alat', cls:'right', f:u => holds(u.id)},
       {l:'', f:u => canW ? `<button class="sm ghost" onclick="memberForm2('${u.id}')">Ubah</button>` : ''}], 'Belum ada anggota')}
     ${unlinked.length ? `<div class="muted" style="font-size:12px;margin-top:8px">Personel tanpa akun: ${unlinked.map(p => `${esc(p.code)} ${esc(p.full_name)}`).join(', ')} — isi email kantor di Register › Personel (terhubung otomatis ke akun dengan email sama), atau pilih personelnya lewat tombol Ubah pada anggota.</div>` : ''}
     ${canW ? `<div class="toolbar" style="margin-top:10px"><button class="sm" onclick="accountForm()">+ Akun</button><button class="sm ghost" onclick="psEdit()">+ Personel</button>${unassigned.length ? `<span class="muted" style="font-size:12px">${unassigned.length} akun belum punya regional — tampil di sini setelah diberi regional lewat Ubah.</span>` : ''}</div>` : ''}
     ${canW && unassigned.length ? table(unassigned, [{l:'Akun baru / tanpa regional', f:u => `${esc(u.full_name)} <span class="muted">${esc(u.email || '')}</span>`},
       {l:'', f:u => `<button class="sm" onclick="memberForm2('${u.id}')">Tetapkan tim</button>`}]) : ''}</div>
    <div class="card"><h2 style="margin-top:0">Instrumen tim (${teq.filter(e => e.boleh_dipakai).length}/${teq.length} laik pakai)</h2>
     ${canW ? '<div class="toolbar"><button class="sm" onclick="moveEq()">Pindahkan alat</button><button class="sm ghost" onclick="eqEdit()">+ Alat</button></div>' : ''}
     ${table(teq, [
       {l:'ID', f:e => `<b class="mono" style="white-space:nowrap">${esc(e.id_instrumen)}</b><div class="muted" style="font-size:11.5px">${esc([e.merk, e.tipe].filter(Boolean).join(' ') || e.jenis)}</div>`},
       {l:'Pemegang', f:e => esc(e.nama_pemegang || '—')}, {l:'Kalibrasi', f:e => tag(e.status_kalibrasi, CAL_KIND[e.status_kalibrasi])},
       {l:'Laik', f:e => e.boleh_dipakai ? tag('Ya', 'good') : tag('Tidak', 'crit')},
       {l:'', f:e => canW ? `<div style="display:flex;gap:4px;flex-wrap:wrap"><button class="sm" onclick="moveEq('${e.id}')">Pindah</button><button class="sm ghost" onclick="eqEdit('${e.id}')">Ubah</button><button class="sm ghost" onclick="calForm('${e.id}','${esc(e.id_instrumen)}')">Kalibrasi</button></div>` : ''}], 'Belum ada alat di tim ini')}</div></div>
   <div class="grid2">
    <div class="card"><h2 style="margin-top:0">Riwayat perubahan tim</h2>${table(tc, [{l:'Waktu', f:r => fmtDT(r.changed_at)}, {l:'Nama', f:r => esc(userName(r.profile_id))},
      {l:'Perubahan', f:r => [r.old_region !== r.new_region ? `tim ${esc(regCode(r.old_region))} → <b>${esc(regCode(r.new_region))}</b>` : '', r.old_role !== r.new_role ? `peran ${esc(ROLE[r.old_role] || '—')} → <b>${esc(ROLE[r.new_role])}</b>` : '',
        r.old_active !== r.new_active ? (r.new_active ? '<b>diaktifkan</b>' : '<b>dinonaktifkan</b>') : ''].filter(Boolean).join(' · ')}, {l:'Oleh', f:r => esc(userName(r.changed_by))}], 'Belum ada perubahan')}</div>
    <div class="card"><h2 style="margin-top:0">Riwayat pemindahan alat</h2>${table(tr, [{l:'Waktu', f:r => fmtDT(r.moved_at)}, {l:'Alat', f:r => `<span class="mono">${esc(eq.find(e => e.id === r.equipment_id)?.id_instrumen || '')}</span>`},
      {l:'Dari → ke', f:r => `${esc(regCode(r.from_region))} ${esc(pers.find(p => p.id === r.from_holder)?.code || '')} → <b>${esc(regCode(r.to_region))} ${esc(pers.find(p => p.id === r.to_holder)?.code || '')}</b>`},
      {l:'Keterangan', k:'note'}], 'Belum ada pemindahan')}</div></div>`;
};
window.memberForm2 = id => {
  const u = S.profiles.find(x => x.id === id) || {};
  const pers = S._pers || [], cur = pers.find(p => p.profile_id === id);
  form(`Ubah anggota — ${u.full_name || ''}`, [
    {type:'row', items:[{n:'role', l:'Peran', type:'select', req:1, v:u.role, opts:Object.entries(ROLE).filter(([k]) => k !== 'admin' || S.me.role === 'admin')},
                        {n:'region_id', l:'Tim regional', type:'select', req:1, v:u.region_id, opts:S.regions.map(r => [r.id, `${r.code} — ${r.name}`])}]},
    {n:'pers', l:'Data personel di Register', type:'select', v:cur?.id, opts:pers.filter(p => !p.profile_id || p.id === cur?.id).map(p => [p.id, `${p.code} — ${p.full_name}`]), hint:'Menghubungkan akun dengan pemegang alat, sehingga peringatan kalibrasi sampai ke orangnya'},
    {n:'active', l:'Akun aktif', type:'checkbox', v:u.active},
    {type:'html', html:'<div class="muted" style="font-size:12px">Job aktif orang ini tidak ikut pindah otomatis — gunakan Rotasi tim di menu Job bila perlu. Data personel di Register ikut diperbarui.</div>'}
  ], async d => { await run(sb.rpc('set_user_access', {p_user:id, p_role:d.role, p_region:+d.region_id, p_active:d.active}));
    if ((d.pers || null) !== (cur?.id || null)) {
      if (cur) await run(sb.from('personnel').update({profile_id:null, email:null}).eq('id', cur.id));
      if (d.pers) await run(sb.from('personnel').update({profile_id:id}).eq('id', d.pers));
    }
    await loadMaster(); toast('Susunan tim diperbarui & tercatat'); go('team'); });
};
window.moveEq = id => {
  const rg = S._tmR || S.me.region_id;
  const eq = S._eqReg || [], pers = S._pers || [];
  form(id ? 'Pindahkan alat' : 'Pindahkan beberapa alat', [
    {n:'ids', l:'Alat', type:'multi', req:1, v:id ? [id] : [], opts:eq.map(e => [e.id, `${e.id_instrumen} — ${e.tim} · ${e.nama_pemegang || 'tanpa pemegang'}`])},
    {type:'row', items:[{n:'region_id', l:'Tim tujuan', type:'select', req:1, v:id ? eq.find(e => e.id === id)?.region_id : rg, opts:S.regions.map(r => [r.id, `${r.code} — ${r.name}`])},
                        {n:'holder', l:'Penanggung jawab (Data Processing tim tujuan)', type:'select', hint:'Kosong = otomatis Data Processing tim tujuan', opts:pers.filter(p => p.active && p.position === 'data_processor').map(p => [p.id, `${p.code} — ${p.full_name} (${regCode(p.region_id)})`])}]},
    {n:'note', l:'Keterangan / no. berita acara serah terima alat', req:1}
  ], async d => { const n = await run(sb.rpc('transfer_equipment', {p_ids:d.ids, p_region:+d.region_id, p_holder:d.holder, p_note:d.note}));
    toast(`${n} alat dipindahkan & tercatat`); go('equipment'); }, 'Pindahkan');
};

// ---------- CUTI & KETIDAKHADIRAN (diisi Section Head) ----------
const LEAVE_K = {cuti:'Cuti', sakit:'Sakit', izin:'Izin', pelatihan:'Pelatihan', dinas_luar:'Dinas luar'};
PAGES.leaves = async m => {
  // Rentang: 60 hari terakhir (bawaan), tahun ini, atau semua catatan, supaya catatan lama pun bisa diperbaiki.
  const today = todayW(), R = S.cutiRentang || '60', O = S.cutiOrang || '';
  const from = R === 'semua' ? null : R === 'tahun' ? today.slice(0, 4) + '-01-01' : new Date(Date.now() - 60 * 864e5).toISOString().slice(0, 10);
  let q = sb.from('leaves').select('*').order('start_date', {ascending:false}); if (from) q = q.gte('end_date', from); if (O) q = q.eq('profile_id', O);
  const rows = await run(q), now = rows.filter(r => r.start_date <= today && r.end_date >= today), prof = id => S.profiles.find(p => p.id === id);
  const tindih = r => rows.some(x => x.id !== r.id && x.profile_id === r.profile_id && x.start_date <= r.end_date && x.end_date >= r.start_date);
  const orang = [...new Map(S.profiles.filter(u => u.role !== 'admin').map(u => [u.id, u])).values()].sort((x, y) => x.full_name.localeCompare(y.full_name));
  m.innerHTML = `<h1>Cuti & Ketidakhadiran</h1><div class="sub">Dicatat Section Head. Hari cuti, sakit, izin, pelatihan dan dinas luar tidak dihitung sebagai hari wajib lapor di KPI, tidak memicu peringatan "belum lapor", dan ditandai saat memilih PIC job. Catatan yang keliru bisa diubah atau dihapus di sini, termasuk yang dicatat dari HP.</div>
   <div class="toolbar">${isSH() ? '<button onclick="leaveForm()">+ Catat ketidakhadiran</button>' : ''}
     <select aria-label="Rentang waktu" style="width:auto" onchange="S.cutiRentang=this.value;go('leaves')">${[['60', '60 hari terakhir'], ['tahun', 'Tahun ini'], ['semua', 'Semua catatan']].map(([k, l]) => `<option value="${k}" ${k === R ? 'selected' : ''}>${l}</option>`).join('')}</select>
     <select aria-label="Nama" style="width:auto" onchange="S.cutiOrang=this.value;go('leaves')"><option value="">Semua orang</option>${orang.map(u => `<option value="${u.id}" ${u.id === O ? 'selected' : ''}>${esc(u.full_name)}${u.active ? '' : ' (nonaktif)'}</option>`).join('')}</select>
     <span class="muted" style="font-size:12.5px">${rows.length} catatan · ${now.length} orang tidak hadir hari ini</span></div>
   <div class="card" style="overflow-x:auto">${table(rows, [
     {l:'Nama', f:r => `<b>${esc(userName(r.profile_id))}</b><div class="muted" style="font-size:11.5px">${esc(ROLE[prof(r.profile_id)?.role] || '')} · ${esc(regCode(prof(r.profile_id)?.region_id))}${prof(r.profile_id)?.active === false ? ' · akun nonaktif' : ''}</div>`},
     {l:'Jenis', f:r => tag(LEAVE_K[r.kind] || r.kind, r.kind === 'sakit' ? 'warn' : 'info')},
     {l:'Tanggal', f:r => `${fmtD(r.start_date)} – ${fmtD(r.end_date)}` + (r.start_date <= today && r.end_date >= today ? ' ' + tag('Hari ini', 'serious') : '') + (tindih(r) ? ' ' + tag('Tumpang tindih', 'warn') : '')},
     {l:'Hari', cls:'right', f:r => Math.round((new Date(r.end_date) - new Date(r.start_date)) / 864e5) + 1},
     {l:'Keterangan', k:'note'}, {l:'Dicatat', f:r => `<span class="muted" style="font-size:12px">${esc(userName(r.created_by))} · ${fmtDT(r.created_at)}</span>`},
     {l:'', f:r => isSH() ? `<button class="sm ghost" onclick="leaveForm('${r.id}')">Ubah</button> <button class="sm bad" onclick="leaveDel('${r.id}')">Hapus</button>` : ''}
   ], O || R !== '60' ? 'Tidak ada catatan untuk saringan ini' : 'Belum ada catatan 60 hari terakhir')}</div>`;
};
window.leaveForm = async id => {
  let l = {kind:'cuti', start_date:todayW(), end_date:todayW(), profile_id:S.cutiOrang || undefined};
  if (id) l = await run(sb.from('leaves').select('*').eq('id', id).single());
  // Orang pada catatan yang sedang diubah selalu ada di daftar, walau akunnya sudah nonaktif; kalau tidak, catatannya tidak bisa diperbaiki.
  const pilihan = S.profiles.filter(u => (u.active && u.role !== 'admin') || u.id === l.profile_id);
  form(id ? 'Ubah ketidakhadiran' : 'Catat ketidakhadiran', [
    {n:'profile_id', l:'Nama', type:'select', req:1, v:l.profile_id, opts:pilihan.map(u => [u.id, `${u.full_name} — ${regCode(u.region_id)} · ${ROLE[u.role]}${u.active ? '' : ' (nonaktif)'}`])},
    {type:'row', items:[{n:'kind', l:'Jenis', type:'select', req:1, v:l.kind, opts:Object.entries(LEAVE_K)}, {n:'start_date', l:'Mulai', type:'date', req:1, v:l.start_date}, {n:'end_date', l:'Sampai', type:'date', req:1, v:l.end_date}]},
    {n:'note', l:'Keterangan (mis. no. formulir cuti)', v:l.note}
  ], async d => { if (!d.profile_id) throw new Error('Pilih nama.'); if (d.end_date < d.start_date) throw new Error('Tanggal selesai sebelum tanggal mulai.');
    // Cegah catatan ganda untuk orang dan tanggal yang sama (sering terjadi bila dicatat dari HP lalu dicatat lagi di Portal)
    let c = sb.from('leaves').select('id,kind,start_date,end_date').eq('profile_id', d.profile_id).lte('start_date', d.end_date).gte('end_date', d.start_date); if (id) c = c.neq('id', id);
    const ada = await run(c); if (ada.length) throw new Error(`${userName(d.profile_id)} sudah punya catatan ${LEAVE_K[ada[0].kind] || ada[0].kind} ${fmtD(ada[0].start_date)} – ${fmtD(ada[0].end_date)}. Ubah catatan itu, atau hapus dulu.`);
    d.note = (d.note || '').trim() || null;
    if (id) await run(sb.from('leaves').update(d).eq('id', id)); else await run(sb.from('leaves').insert(d)); toast(id ? 'Perubahan tersimpan. KPI dan peringatan menyesuaikan.' : 'Tercatat. KPI dan peringatan menyesuaikan.'); go('leaves'); });
};
window.leaveDel = id => form('Hapus catatan ketidakhadiran?', [{type:'html', html:'<div class="muted">Catatan ini akan dihapus permanen dan hari tersebut kembali dihitung sebagai hari kerja di KPI.</div>'}],
  async () => { await run(sb.from('leaves').delete().eq('id', id)); toast('Catatan dihapus'); go('leaves'); }, 'Hapus');

// ---------- gaya tambahan ----------
document.head.insertAdjacentHTML('beforeend', `<style>
.grid2{display:grid;grid-template-columns:repeat(auto-fit,minmax(340px,1fr));gap:14px;margin-bottom:14px}.grid2>.card{margin:0}
.todos{display:grid;gap:6px}
.todo{display:flex;align-items:center;gap:12px;padding:7px 10px;border:1px solid var(--line);border-radius:8px;text-decoration:none;color:var(--ink)}
.todo:hover{background:var(--hover)} .todo.zero{color:var(--ink3)}
.todo b{font-family:var(--mono);font-size:19px;min-width:46px;text-align:center;border-radius:6px;padding:2px 6px;background:var(--chip)}
.todo small{display:block;color:var(--ink3);font-size:11.5px}
.kpi-score{display:flex;align-items:baseline;gap:10px;margin-bottom:6px}.kpi-score b{font-family:var(--mono);font-size:34px;font-weight:600}.kpi-score span{color:var(--ink3);font-size:12px}
span.t-warn{padding:1px 5px;border-radius:4px}
</style>`);
