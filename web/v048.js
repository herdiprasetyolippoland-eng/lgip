// =====================================================================
// LGIP v0.4.8 — SATU ALUR UNTUK SECTION HEAD, DATA PROCESSING & SURVEYOR
//   Papan Job (giliran siapa & langkah berikutnya) · Kartu Job · klasifikasi, kode job, lokasi baku
//   Olah otomatis CSV/TXT (baca titik → rapikan kode → QA/QC → laporan)
// =====================================================================
const TURN = {'Section Head':'warn', 'Surveyor':'info', 'Data Processing':'serious', 'Selesai':'good'};
const _lmBase = loadMaster;
loadMaster = async function () {
  await _lmBase();
  const [t, l, a] = await Promise.all([sb.from('ref_job_type').select('*').order('sort'), sb.from('ref_location').select('*').order('name'), sb.from('survey_code_alias').select('*').order('alias')]);
  S.jtype = t.data || []; S.loc = l.data || []; S.alias = a.data || [];
  if (S.jtype.length) {
    const list = c => S.jtype.filter(x => x.category === c && x.active).map(x => [x.key, x.name]);
    JOB_TYPES_L.splice(0, 99, ...list('lapangan')); JOB_TYPES_S.splice(0, 99, ...list('studio')); JOB_TYPES.splice(0, 99, ...S.jtype.map(x => [x.key, x.name]));
  }
};
MENU.portal[0][1].push(['board', 'Papan Job', null]);
const jtOf = k => (S.jtype || []).find(x => x.key === k) || {};
const addDays = (d, n) => { const x = new Date(d + 'T00:00:00Z'); x.setUTCDate(x.getUTCDate() + n); return x.toISOString().slice(0, 10); };
const locList = reg => (S.loc || []).filter(l => !reg || l.region_id === reg);
function wireJob(getReg) {   // lokasi baku, nama job & tenggat terisi sesuai jenis
  const L = $('#f_location'), O = $('#f_object'), K = $('#f_job_type'), D = $('#f_due_date'), W = $('#f_work_date'), P = $('#jobPrev');
  if (L) { L.setAttribute('list', 'dlLoc'); L.insertAdjacentHTML('afterend', `<datalist id="dlLoc">${locList(getReg?.()).map(l => `<option value="${esc(l.name)}">${esc(l.code)}</option>`).join('')}</datalist>`); }
  let touched = !!D?.value; if (D) D.addEventListener('change', () => { touched = true; });
  const upd = () => { const t = jtOf(K?.value);
    if (D && !touched && W?.value && t.key) D.value = addDays(W.value, t.default_days);
    if (P) P.innerHTML = `<b>${esc([(t.name || 'Jenis').split(' / ')[0], L?.value.trim() || 'Lokasi', O?.value.trim() || 'Objek'].join(' · '))}</b><div class="muted">Kode job dibuat otomatis: <span class="mono">TIM-${esc(t.short || 'XXX')}-TTBB-urut</span></div>
      ${t.data_required ? `<div class="muted">Data yang dikirim: ${esc(t.data_required)}</div>` : ''}${t.output ? `<div class="muted">Hasil akhir: ${esc(t.output)}</div>` : ''}`; };
  [L, O, K, W].forEach(e => e?.addEventListener('input', upd)); K?.addEventListener('change', upd); upd();
}
const PREV = {type:'html', html:'<div id="jobPrev" style="background:var(--chip);border-radius:8px;padding:10px 12px;margin-top:10px;font-size:12.5px"></div>'};

// ---------- formulir job Section Head ----------
window.assignForm = async (id, pre = {}) => {
  let a = {priority:2, work_date:todayW(), category:'lapangan', ...pre};
  if (id) a = await run(sb.from('assignments').select('*').eq('id', id).single());
  const studio = a.category === 'studio';
  const [wos, lv] = await Promise.all([run(sb.from('work_orders').select('id,code,title').in('status', ['baru','diproses']).order('code')),
    run(sb.from('leaves').select('profile_id,start_date,end_date,kind').gte('end_date', todayW()))]);
  const away = u => lv.filter(l => l.profile_id === u).map(l => ` · ${l.kind} ${fmtD(l.start_date)}–${fmtD(l.end_date)}`).join('');
  const ppl = S.profiles.filter(u => u.active && (studio ? u.role === 'data_processor' : FIELD.includes(u.role))).map(u => [u.id, `${u.full_name} — ${regCode(u.region_id)} · ${ROLE[u.role]}${away(u.id)}`]);
  form(id ? `Ubah ${a.job_code || 'job'}` : studio ? 'Job studio baru (Data Processing)' : 'Job lapangan baru (Surveyor)', [
    {type:'row', items:[{n:'work_order_id', l:'Work Order', type:'select', v:a.work_order_id, opts:wos.map(w => [w.id, `${w.code} — ${w.title}`])}, {n:'project_id', l:'Proyek', type:'select', req:1, v:a.project_id, opts:projOpts(), hint:'Belum ada proyek: pilih <TIM>-LINTAS'}]},
    {type:'row', items:[{n:'job_type', l:'Klasifikasi job', type:'select', req:1, v:a.job_type, opts:studio ? JOB_TYPES_S : JOB_TYPES_L}, {n:'location', l:'Lokasi (pilih dari daftar, atau ketik bila baru)', v:a.location_text, req:!studio && !id}]},
    {n:'object', l:'Objek / bagian yang dikerjakan', v:a.object_name || (id ? null : a.title), req:!id, hint:id && !a.object_name ? `Nama sekarang: ${a.title}. Isi bila ingin memakai nama baku.` : 'mis. Blok A sisi barat, Kavling K6-11'}, PREV,
    {n:'description', l:studio ? 'Instruksi pengolahan / keluaran yang diminta' : 'Instruksi lapangan', type:'textarea', rows:2, v:a.description}, sowField(a.sow_code),
    {type:'row', items:[{n:'assigned_to', l:studio ? 'PIC Data Processing' : 'PIC Surveyor', type:'select', req:1, v:a.assigned_to, opts:ppl}, {n:'priority', l:'Prioritas', type:'select', req:1, v:a.priority, opts:[[1,'Tinggi'],[2,'Sedang'],[3,'Rendah']]}]},
    {n:'team_member_ids', l:studio ? 'Data Processing lain (opsional)' : 'Asisten / anggota tim (Ctrl+klik untuk banyak)', type:'multi', v:a.team_member_ids || [], opts:ppl},
    {type:'row', items:[{n:'work_date', l:'Tanggal mulai', type:'date', v:a.work_date, req:1}, {n:'due_date', l:'Tenggat', type:'date', v:a.due_date, req:1}, ...(studio ? [] : [{n:'target_points', l:'Estimasi jumlah titik (opsional)', type:'number', v:a.target_points}])]},
    ...(id ? [{n:'status', l:'Status', type:'select', req:1, v:a.status, opts:['planned','in_progress','submitted','returned','approved','cancelled'].map(s => [s, STAT[s][0]])}] : [])
  ], async d => {
    if (d.due_date < d.work_date) throw new Error('Tenggat tidak boleh sebelum tanggal mulai.');
    const {location, object, ...row} = d, loc = (location || '').trim(), hit = locList().find(l => l.name.toLowerCase() === loc.toLowerCase() && l.region_id === S.projects.find(p => p.id === d.project_id)?.region_id);
    Object.assign(row, {category:a.category, priority:+d.priority, target_points:d.target_points ? +d.target_points : null, team_member_ids:(d.team_member_ids || []).filter(x => x !== d.assigned_to), location_text:loc || null, location_id:hit?.id || null, object_name:(object || '').trim() || null});
    const jid = id || uid(); await run(id ? sb.from('assignments').update(row).eq('id', id) : sb.from('assignments').insert({id:jid, title:row.object_name || 'Job', ...row})); const r = await run(sb.from('assignments').select('job_code').eq('id', jid).single());
    toast(id ? `${r.job_code} diperbarui` : `${r.job_code} diterbitkan — muncul di aplikasi PIC`); await loadMaster(); go(['workorders','home','board'].includes(S.page) ? S.page : 'assignments');
  }, id ? 'Simpan' : 'Terbitkan job');
  wireJob(() => S.projects.find(p => p.id === $('#f_project_id')?.value)?.region_id);
};
window.proposeForm = async (cat = isDP() ? 'studio' : 'lapangan') => {
  const studio = cat === 'studio', [wos] = await Promise.all([run(sb.from('work_orders').select('id,code,title').in('status', ['baru','diproses']).order('code')), muat12()]);
  const projs = S.projects.filter(p => p.region_id === S.me.region_id && ['active','draft'].includes(p.status)), rutin = projs.find(p => p.code.endsWith('-LINTAS'));
  form(studio ? 'Usulkan job tanpa pengukuran lapangan' : 'Job lapangan baru (usulan)', [
    {n:'location', l:'Blok (pilih dari daftar, atau ketik bila baru)', req:!studio}, {type:'html', html:pilih12({}, 'w')}, PREV,
    {n:'reason', l:'Dasar pekerjaan: siapa yang meminta, kapan', req:1, hint:'mis. Pak Andi (Project Engineering), 22 Des 08.00'}, {n:'description', l:'Uraian', type:'textarea', rows:2},
    {type:'row', items:[{n:'project_id', l:'Proyek', type:'select', req:1, v:rutin?.id, opts:projs.map(p => [p.id, `${p.code} — ${p.name}`])}, {n:'work_order_id', l:'Work Order terkait (bila ada)', type:'select', opts:wos.map(w => [w.id, `${w.code} — ${w.title}`])}]},
    ...(studio ? [] : [{n:'team', l:'Anggota tim', type:'multi', opts:fieldUsers(true).filter(u => u.id !== S.me.id).map(u => [u.id, `${u.full_name} · ${ROLE[u.role]}`])}]),
    {type:'row', items:[{n:'work_date', l:'Tanggal', type:'date', v:todayW(), req:1}, {n:'due_date', l:'Target selesai', type:'date', req:1}, ...(studio ? [] : [{n:'target_points', l:'Estimasi jumlah titik (opsional)', type:'number'}])]},
  ], async d => {
    const ops = await simpan12(); await run(sb.rpc('propose_job', {p_id:uid(), p_project:d.project_id, p_title:nm12('object', ops.objek), p_opsi:ops, p_description:d.description, p_job_type:studio ? 'olah_data' : aturan12(), p_work_date:d.work_date, p_due_date:d.due_date, p_team:d.team || [],
      p_target_points:d.target_points ? +d.target_points : null, p_work_order:d.work_order_id, p_reason:d.reason, p_location:d.location}));
    toast('Job diusulkan — menunggu persetujuan Section Head'); await loadMaster(); go('board');
  }, 'Usulkan job');
  const L = $('#f_location'), dl = document.createElement('datalist'); dl.id = 'dlLoc12'; dl.innerHTML = locList(S.me.region_id).map(l => `<option value="${esc(l.name)}">`).join(''); L.after(dl); L.setAttribute('list', 'dlLoc12'); let tD = false; $('#f_due_date').addEventListener('change', () => { tD = true; });
  const pv = () => { const l = locList(S.me.region_id).find(x => x.name.toLowerCase() === L.value.trim().toLowerCase()), w = $('#f_work_date').value, p = lihat12(regCode(S.me.region_id), L.value.trim(), l?.code || 'BARU', w.slice(2).replace(/-/g, '')), t = jtOf(studio ? 'olah_data' : aturan12()); if (!tD && w) $('#f_due_date').value = addDays(w, t.default_days || 1); $('#jobPrev').innerHTML = `<b>${esc(p.judul)}</b><div class="muted">Kode job: <span class="mono">${esc(p.kode)}-<i>urut</i></span></div>`; };
  pasang12(pv); L.addEventListener('input', pv); $('#f_work_date').addEventListener('change', pv); pv();
};

// ---------- papan job ----------
const myTurn = r => r.giliran === 'Section Head' ? isSH() : r.giliran === 'Data Processing' ? isDP() && (r.category !== 'studio' || r.assigned_to === S.me.id) : r.giliran === 'Surveyor' ? r.assigned_to === S.me.id || (['pic_terima','pic_ukur','pic_kirim','pic_ulang'].includes(r.step) && (r.team_member_ids || []).includes(S.me.id)) : false;
const since = t => { const h = Math.max(0, (Date.now() - new Date(t)) / 36e5); return h < 1 ? 'baru saja' : h < 48 ? `${Math.round(h)} jam` : `${Math.round(h / 24)} hari`; };
const jobCard = r => `<div class="jc ${r.terlambat ? 'late' : ''}" onclick="jobCardOpen('${r.id}')"><div class="mono" style="font-size:11.5px;color:var(--ink2)">${prT(r.prio)} ${esc(r.job_code)}${r.wo_code ? ' · ' + esc(r.wo_code) : ''}</div>
  <b>${esc(r.title)}</b><div class="muted" style="font-size:12px">${esc(r.pic_name || '—')} · tenggat ${fmtD(r.due_date)}</div>
  <div class="nx">→ ${esc(r.langkah)}</div><div style="display:flex;gap:4px;flex-wrap:wrap;align-items:center">${r.terlambat ? tag('Terlambat', 'crit') : ''}${r.on_hold ? tag('Hold', 'crit') : ''}${r.location_status === 'usulan' ? tag('Lokasi baru', 'serious') : ''}${r.step === 'selesai' && r.needs_data && !r.facts?.ada_data ? tag('Tanpa data', 'warn') : ''}<span class="muted" style="font-size:11.5px">${r.step === 'selesai' ? '' : since(r.sejak)}</span></div></div>`;
// job aktif seluruhnya, ditambah job selesai terbaru; job lama lain ditemukan lewat pencarian kode
window.papan82 = async (kol0 = '*', nSelesai = 60, cari = '') => { const kol = kol0 === '*' || /\bprio\b/.test(kol0) ? kol0 : kol0 + ',prio', c = cari.replace(/[%,()*]/g, ' ').trim(), [A, id] = await Promise.all([run(sb.from('v_job_board').select(kol).in('status', ['planned','in_progress','returned','submitted']).order('due_date').limit(500)),
  nSelesai ? run((c ? sb.from('assignments').select('id').eq('status', 'approved').or(`job_code.ilike.%${c}%,title.ilike.%${c}%`) : sb.from('assignments').select('id').eq('status', 'approved')).order('updated_at', {ascending:false}).limit(nSelesai)) : []]);
  A.sort((a, b) => a.due_date && b.due_date ? ur24(a, b) : 0); return id.length ? [...A, ...await run(sb.from('v_job_board').select(kol).in('id', id.map(x => x.id)))] : A; };
PAGES.board = async m => {
  const all = (await papan82('*', 60, S._bd?.q || '')).filter(r => r.step !== 'batal'), F = S._bd || {q:'', r:'', mine:false};
  const rows = all.filter(r => (!F.r || r.region_code === F.r) && (!F.mine || myTurn(r)) && (!F.q || [r.job_code, S.lama?.[r.id], r.title, r.pic_name, r.wo_code, r.location_name].join(' ').toLowerCase().includes(F.q.toLowerCase())));
  const mine = all.filter(myTurn).length, cols = ['Section Head','Surveyor','Data Processing','Selesai'], done = rows.filter(r => r.giliran === 'Selesai').sort((a, b) => (b.submitted_at || b.created_at).localeCompare(a.submitted_at || a.created_at)).slice(0, 15);
  m.innerHTML = `<style>.bd{display:grid;grid-template-columns:repeat(4,minmax(210px,1fr));gap:12px;overflow-x:auto}.bd h2{margin:0 0 8px;font-size:14px;display:flex;justify-content:space-between}
    .jc{background:var(--panel);border:1px solid var(--line);border-radius:8px;padding:10px 12px;margin-bottom:8px;cursor:pointer}.jc:hover{border-color:var(--ink2)}.jc.late{border-left:4px solid var(--crit)}.jc .nx{margin:6px 0;font-weight:600;font-size:12.5px}</style>
   <h1>Papan Job</h1><div class="sub">Satu papan untuk Section Head, Surveyor dan Data Processing. Kolom menunjukkan giliran siapa; tulisan bertanda → adalah langkah berikutnya. Klik kartu untuk isi lengkap job.</div>
   <div class="toolbar">${isSH() ? `<button onclick="assignForm(null,{category:'lapangan'})">+ Job lapangan</button><button class="ghost" onclick="assignForm(null,{category:'studio'})">Tanpa pengukuran lapangan</button>` : isField() || isDP() ? `<button onclick="proposeForm()">+ Usulkan job</button>` : ''}
     <button class="${F.mine ? '' : 'ghost'}" onclick="S._bd={...(S._bd||{q:'',r:''}),mine:${!F.mine}};go('board')">Giliran saya (${mine})</button>
     <select onchange="S._bd={...(S._bd||{q:''}),r:this.value};go('board')"><option value="">Semua tim</option>${S.regions.map(r => `<option ${F.r === r.code ? 'selected' : ''}>${esc(r.code)}</option>`).join('')}</select>
     <input placeholder="Cari kode, lokasi, PIC" value="${esc(F.q || '')}" onchange="S._bd={...(S._bd||{}),q:this.value};go('board')" style="width:200px"></div>
   <div class="bd">${cols.map(c => { const x = c === 'Selesai' ? done : rows.filter(r => r.giliran === c); return `<div><h2><span>${c === 'Selesai' ? 'Selesai (15 terakhir)' : 'Giliran ' + c}</span>${tag(String(c === 'Selesai' ? rows.filter(r => r.giliran === c).length : x.length), TURN[c])}</h2>${x.map(jobCard).join('') || '<div class="muted" style="font-size:12.5px">Tidak ada job.</div>'}</div>`; }).join('')}</div>`;
};
const STEPS = ['Job terbit','Diterima PIC','Ukur & laporan','Data dikirim','Data diterima DP','Olah & QA/QC','Ditinjau SH','Selesai'];
const stepNo = r => ({sh_usulan:0, pic_terima:1, dp_terima_job:1, pic_ukur:2, dp_kerja:5, pic_kirim:3, pic_ulang:3, dp_terima:4, dp_cek:4, dp_publish:7, dp_olah:5, dp_perbaiki:5, sh_olah:6, pic_ajukan:7, dp_ajukan:7, sh_selesai:7, selesai:8}[r.step] ?? 2);
window.jobCardOpen = async id => {
  const [r, rep, ho, fl, pr, ap] = await Promise.all([run(sb.from('v_job_board').select('*').eq('id', id).single()), run(sb.from('field_reports').select('*').eq('assignment_id', id).order('created_at')), run(sb.from('v_handovers').select('*').eq('assignment_id', id).order('sent_at')),
    run(sb.from('survey_files').select('id,file_name,std_name,stage,bucket,storage_path,uploaded_at,format').eq('assignment_id', id).order('uploaded_at')), run(sb.from('processing_reports').select('*').eq('assignment_id', id).order('submitted_at')), run(sb.from('approvals').select('*').eq('entity_id', id))]);
  const f = r.facts || {}, n = stepNo(r), me = myTurn(r), act = [];
  const b = (l, js, c = '') => act.push(`<button class="${c}" onclick="closeModal();${js}">${l}</button>`), hoNew = ho.find(h => h.status === 'dikirim'), hoIn = ho.find(h => h.status === 'diterima' && (h.file_list || []).some(x => !/\.(jpe?g|png|heic|webp)$/i.test(x.file_name))), prNew = pr.find(p => p.status === 'submitted');
  if (r.step === 'sh_usulan' && isSH()) { b('Setujui job', `decideUI('job_proposal','${id}','approved')`, 'ok'); b('Tolak', `decideUI('job_proposal','${id}','returned')`, 'bad'); b('Ubah klasifikasi / tenggat', `assignForm('${id}')`, 'ghost'); }
  else if (r.step === 'sh_olah' && isSH() && prNew) { b('Setujui hasil olah', `decideUI('processing_report','${prNew.id}','approved')`, 'ok'); b('Kembalikan', `decideUI('processing_report','${prNew.id}','returned')`, 'bad'); }
  else if (r.step === 'sh_selesai' && isSH()) { b('Setujui selesai', `decideUI('assignment','${id}','approved')`, 'ok'); b('Kembalikan', `decideUI('assignment','${id}','returned')`, 'bad'); }
  else if (['pic_terima','dp_terima_job'].includes(r.step) && me) b('Terima job', `acceptJob('${id}')`, 'ok');
  else if (['pic_kirim','pic_ulang'].includes(r.step) && me) b('Kirim data', `hoForm('${id}'${r.step === 'pic_ulang' ? ",'revisi'" : ''})`);
  else if (['pic_ajukan','dp_ajukan'].includes(r.step) && me) b('Ajukan selesai', `submitJob('${id}','${r.category}')`);
  else if (r.step === 'dp_kerja' && me) b('Isi laporan harian', `dpDailyForm('${id}')`);
  else if (r.step === 'dp_terima' && isDP() && hoNew) { b('Terima data', `hoReceive('${hoNew.id}')`, 'ok'); b('Kembalikan', `hoReturn('${hoNew.id}')`, 'bad'); }
  else if (r.step === 'dp_olah' && isDP() && hoIn) { b('Olah & periksa otomatis (CSV/TXT)', `olahHandover('${hoIn.id}')`); b('Laporkan hasil olah', `preportForm('${hoIn.id}')`, 'ghost'); }
  else if (r.step === 'dp_perbaiki' && isDP() && ho.length) b('Laporkan perbaikan', `preportForm('${(hoIn || ho[ho.length - 1]).id}')`);
  if (isSH() && !['selesai','batal','sh_usulan'].includes(r.step)) b('Ubah', `assignForm('${id}')`, 'ghost');
  const ev = [[r.created_at, 'Job dibuat' + (r.wo_code ? ` dari ${r.wo_code}` : ''), r.proposal_note], [r.accepted_at, 'Diterima ' + (r.pic_name || 'PIC')], [f.checkin, 'Lokasi terkirim'], [f.kerja?.setuju?.at, 'Data disetujui ' + (f.kerja?.setuju?.oleh || ''), f.kerja?.setuju?.catatan],
    ...rep.map(x => [x.created_at, `Laporan harian ${userName(x.user_id)} — ${num(x.progress_pct)}%`, x.activities]), ...ho.map(h => [h.sent_at, `Data dikirim ${h.from_name}`, `${h.files} berkas, ${(h.photo_paths || []).length} foto${h.note ? ' · ' + h.note : ''}`]),
    ...ho.filter(h => h.received_at).map(h => [h.received_at, `Data diterima ${userName(h.received_by)}`]), ...ho.filter(h => h.returned_at).map(h => [h.returned_at, 'Data dikembalikan', h.returned_note]),
    ...pr.map(p => [p.submitted_at, `Laporan hasil olah ${userName(p.submitted_by)}`, p.summary + (p.issues ? ' · Kendala: ' + p.issues : '')]), ...pr.filter(p => p.reviewed_at).map(p => [p.reviewed_at, `Hasil olah ${p.status === 'approved' ? 'disetujui' : 'dikembalikan'}`, p.review_note]),
    [r.submitted_at, 'Diajukan selesai', r.submit_note], ...ap.map(x => [x.decided_at, `${x.entity_type === 'job_proposal' ? 'Usulan job' : 'Penyelesaian job'} ${x.decision === 'approved' ? 'disetujui' : 'dikembalikan'} — ${userName(x.decided_by)}`, x.note])].filter(e => e[0]).sort((x, y) => x[0].localeCompare(y[0]));
  const tl = r.category === 'studio' ? STEPS.map((s, i) => [2,3,4].includes(i) ? null : s) : STEPS;
  $('#modalBox').innerHTML = `<div class="mono muted">${esc(r.job_code)}${r.wo_code ? ' · ' + esc(r.wo_code) : ''} · ${esc(r.project_code)}${S.lama?.[r.id] ? ` · kode lama ${esc(S.lama[r.id])}` : ''}</div><h1 style="margin:2px 0 6px">${esc(r.title)}</h1>
   <div>${prT(r.prio)}${tag(r.type_name || jobType(r.job_type), 'info')}${sowTag(r.sow_code)}${tag(`${r.stage_code} ${r.stage_name}`, stageKind(r.stage_code))}${r.terlambat ? tag('Terlambat', 'crit') : ''}</div>
   <div style="display:flex;gap:3px;margin:14px 0 4px">${tl.map((s, i) => s ? `<div style="flex:1;border-top:4px solid ${i < n ? 'var(--good)' : i === n ? 'var(--warn)' : 'var(--line)'};padding-top:4px;font-size:11px;${i === n ? 'font-weight:700' : 'color:var(--ink2)'}">${s}</div>` : '').join('')}</div>
   ${['selesai','batal'].includes(r.step) ? '' : `<div style="background:var(--chip);border-radius:8px;padding:10px 12px;margin:10px 0"><b>Giliran ${esc(r.giliran)}${r.giliran_nama && r.giliran_nama !== r.giliran ? ' — ' + esc(r.giliran_nama) : ''}</b><div>${esc(r.langkah)}</div></div>`}
   <div style="display:flex;gap:6px;flex-wrap:wrap;margin-bottom:10px">${act.join('')}</div>
   ${table([['PIC', r.pic_name], ['Tim', (r.team_member_ids || []).map(userName).join(', ')], ['Lokasi', r.location_name ? `${r.location_name} (${r.location_code || '—'})` : null], ['Mulai – tenggat', `${fmtD(r.work_date)} – ${fmtD(r.due_date)}`],
     ['Data yang diminta', jtOf(r.job_type).data_required], ['Hasil akhir', jtOf(r.job_type).output], ['Titik terbaca · QA/QC', r.category === 'studio' ? null : `${num(f.titik)} titik · ${f.qa ? STAT[f.qa]?.[0] || f.qa : 'belum diperiksa'}`]].filter(x => x[1]), [{l:'Identitas', f:x => `<span class="muted">${x[0]}</span>`}, {l:'', f:x => esc(x[1])}])}
   <h2>Berkas</h2>${table(fl, [{l:'Nama baku', f:x => `<a href="#" class="mono" style="font-size:12px" onclick="dl('${x.bucket}','${esc(x.storage_path)}');return false">${esc(x.std_name || x.file_name)}</a><div class="muted" style="font-size:11px">asli: ${esc(x.file_name)}</div>`}, {l:'Tahap', f:x => st(x.stage)}], 'Belum ada berkas')}
   <h2>Riwayat</h2>${ev.map(e => `<div style="display:flex;gap:10px;padding:5px 0;border-bottom:1px solid var(--line);font-size:12.5px"><span class="muted" style="min-width:92px">${fmtDT(e[0])}</span><span><b>${esc(e[1])}</b>${e[2] ? `<div class="muted">${esc(e[2])}</div>` : ''}</span></div>`).join('')}
   <div style="text-align:right;margin-top:12px"><button class="ghost" onclick="closeModal()">Tutup</button></div>`;
  $('#modal').style.display = 'flex';
};
window.hoReceive = async id => { await run(sb.rpc('handover_receive', {p_id:id})); toast('Data diterima. Periksa QA/QC, lalu setujui'); go(S.page); };

// ---------- olah otomatis & laporan hasil ----------
const colOrder = text => { const v = text.split(/\r?\n/).map(l => belahT(l).map(angT)).filter(c => c.length >= 4 && !isNaN(c[1]) && !isNaN(c[2])).slice(0, 50); if (!v.length) return null;
  const med = i => v.map(c => Math.abs(c[i])).sort((a, b) => a - b)[v.length >> 1], a = med(1), b = med(2); return a > 1e6 && b < 1e6 ? 'PNEZD' : b > 1e6 && a < 1e6 ? 'PENZD' : null; };
window.olahHandover = async hid => {
  const files = await run(sb.from('survey_files').select('*').eq('handover_id', hid).eq('stage', 'raw')), pts = files.filter(f => ['CSV','TXT','PNT'].includes(f.format));
  if (!pts.length) { toast('Tidak ada berkas titik CSV/TXT. Olah di Civil 3D, lalu lampirkan hasilnya.', true); return preportForm(hid); }
  const done = [], notes = [];
  for (const f of pts) {
    toast(`Membaca ${f.file_name}…`);
    const had = await run(sb.from('survey_points').select('id').eq('file_id', f.id).limit(1));
    if (!had.length) {
      const d = await sb.storage.from(f.bucket).download(f.storage_path); if (d.error) throw d.error;
      const text = await d.data.text(), ord = /^P(NE|EN)ZD$/.test(f.column_order || '') ? f.column_order : colOrder(text); if (!ord) { notes.push(`${f.file_name}: urutan kolom tidak dikenali (harus P,N,E,Z,D atau P,E,N,Z,D dalam UTM)`); continue; }
      const p = parsePoints(text, ord); for (let i = 0; i < p.length; i += 500) await run(sb.from('survey_points').insert(p.slice(i, i + 500).map(x => ({...x, project_id:f.project_id, file_id:f.id, stage:'raw'}))));
      notes.push(`${f.file_name}: ${p.length} titik (${ord})`);
    }
    let kid = (await run(sb.from('survey_files').select('id').eq('parent_file_id', f.id).eq('stage', 'processed').limit(1)))[0]?.id;
    if (!kid) kid = await run(sb.rpc('create_processed_version', {p_raw_file:f.id, p_opts:{uppercase_code:true, drop_exact_duplicates:true, drop_missing_coord:false, code_map:Object.fromEntries(S.alias.map(a => [a.alias, a.code])), z_offset:0}}));
    toast('Menjalankan QA/QC…'); const rid = await run(sb.rpc('run_qaqc', {p_file:kid})), q = await run(sb.from('qaqc_runs').select('*').eq('id', rid).single());
    notes.push(`QA/QC ${STAT[q.result]?.[0] || q.result}, skor ${num(q.score)}: ${num(q.n_critical)} kritis, ${num(q.n_warning)} peringatan`); done.push(kid);
  }
  await preportForm(hid, done, notes);
};
window.preportForm = async (hoId, pick = [], notes = []) => {
  const [hos, files] = await Promise.all([run(sb.from('v_handovers').select('id,project_id,project_code,assignment_id,assignment_title,from_name,sent_at,points_count,status').in('status', ['dikirim','diterima']).order('sent_at')),
    run(sb.from('survey_files').select('id,project_id,assignment_id,file_name,std_name,stage').in('stage', ['processed','validated']).order('uploaded_at', {ascending:false}).limit(300))]);
  const pre = hos.find(h => h.id === hoId); if (!pre) return toast('Pilih kiriman yang sudah diterima, lalu tekan Laporkan hasil olah.', true);
  const fl = files.filter(f => f.assignment_id === pre.assignment_id);
  form('Laporan hasil olah data', [
    {type:'html', html:`<div style="background:var(--chip);border-radius:8px;padding:10px 12px;font-size:12.5px"><b>${esc(pre.assignment_title)}</b><div class="muted">Kiriman ${esc(pre.from_name)}, ${fmtDT(pre.sent_at)}</div>${notes.map(n => `<div>${esc(n)}</div>`).join('')}</div>`},
    {n:'file_ids', l:'Hasil olah yang sudah ada di sistem', type:'multi', v:pick, opts:fl.map(f => [f.id, f.std_name || f.file_name])},
    {n:'hasil', l:'Tambah berkas hasil (DWG, DXF, LandXML, PDF, CSV)', type:'file', multiple:true}, {n:'summary', l:'Ringkasan hasil: apa yang dikerjakan & kesimpulannya', type:'textarea', req:1, v:notes.join('\n')},
    {type:'row', items:[{n:'points_processed', l:'Titik diolah', type:'number', v:pre.points_count}, {n:'area_ha', l:'Luas (ha)', type:'number', step:'0.01'}]}, {n:'issues', l:'Kendala (wajib bila belum ada berkas hasil)', type:'textarea', rows:2}
  ], async d => {
    const ids = [...(d.file_ids || [])]; if (!ids.length && !d.hasil?.length && !(d.issues || '').trim()) throw new Error('Lampirkan berkas hasil, atau jelaskan kendalanya.');
    const raw = (await run(sb.from('survey_files').select('id').eq('handover_id', hoId).eq('stage', 'raw').limit(1)))[0]?.id;
    for (const f of d.hasil || []) { const p = `${pre.project_id}/hasil/${pre.assignment_id}/${uid()}_${safeName(f.name)}`, up = await sb.storage.from('processed').upload(p, f); if (up.error) throw up.error; const id = uid();
      await run(sb.from('survey_files').insert({id, project_id:pre.project_id, assignment_id:pre.assignment_id, file_name:f.name, format:fmtOf(f.name), bucket:'processed', storage_path:p, size_bytes:f.size, stage:'processed', parent_file_id:raw || null, survey_date:todayW(), metadata:{source:'hasil_olah', handover_id:hoId}})); ids.push(id); }
    await run(sb.from('processing_reports').insert({id:uid(), project_id:pre.project_id, handover_ids:[hoId], file_ids:ids, summary:d.summary, points_processed:+d.points_processed || 0, area_ha:d.area_ha ? +d.area_ha : null, issues:d.issues, submitted_by:S.me.id}));
    toast('Laporan olah dikirim ke Section Head'); go(['board','handovers'].includes(S.page) ? S.page : 'preports');
  }, 'Kirim ke Section Head');
};

// ---------- referensi: klasifikasi, lokasi, penamaan, kode setara ----------
const _refBase = PAGES.reference;
PAGES.reference = async m => {
  await _refBase(m); const sh = isSH(), edL = isSH() || isDP(), used = {}; (await run(sb.from('assignments').select('location_id').not('location_id', 'is', null))).forEach(x => { const l = (S.loc || []).find(z => z.id === x.location_id), k = l ? (S.regions.find(r => r.id === l.region_id)?.code || '') + l.code : ''; used[k] = (used[k] || 0) + 1; });
  m.querySelector('.sub').insertAdjacentHTML('afterend', `
   <div class="card" style="overflow-x:auto"><h2 style="margin-top:0">Penamaan baku (dibuat otomatis)</h2>${table([['Kode job', 'LKC-CRESTWD-PROJ-SO-BWP-261225-01', 'Wilayah kerja – Blok – Klasifikasi – Type – Object – Tanggal mulai (TTBBHH) – Nomor urut per wilayah per tanggal. Mengikuti isian sampai job diterima, setelah itu tetap. Job Studio memakai kode yang sama'], ['Nama job', 'Stakeout Measurement · Crestwood · Bouwplank Kavling K6-11', 'Type · Blok · Object dan bagiannya'], ['Kiriman: data mentah', '0.0_LKC-CRESTWD-PROJ-SO-BWP-261225-01.csv', '0.0 _ Kode job. Berkas berikutnya pada kriteria yang sama ditambah -02, -03, dan seterusnya'], ['Kiriman: gambar', '0.1_LKC-CRESTWD-PROJ-SO-BWP-261225-01.dwg', '0.1 _ Kode job'], ['Kiriman: berita acara', '0.2_LKC-CRESTWD-PROJ-SO-BWP-261225-01.pdf', '0.2 _ Kode job'], ['Kiriman: dokumentasi lapangan', '0.3_LKC-CRESTWD-PROJ-SO-BWP-261225-01.jpg', '0.3 _ Kode job. Berlaku untuk foto kiriman dan foto laporan harian'], ['Hasil olah: data', '1.0_LKC-CRESTWD-PROJ-SO-BWP-261225-01_v01.csv', '1.0 _ Kode job _ Versi. Versi berikutnya _v02, _v03'], ['Hasil olah: gambar', '1.1_LKC-CRESTWD-PROJ-SO-BWP-261225-01_ASBUILT_v01.dwg', '1.1 _ Kode job _ Jenis gambar _ Versi. Jenis: TOPO, SITUASI, CS (Cross Section), LS (Long Section), VOLUME, ASBUILT'], ['Hasil olah: laporan', '1.2_LKC-CRESTWD-PROJ-SO-BWP-261225-01_v01.pdf', '1.2 _ Kode job _ Versi'], ['Repository', 'Karawaci / Lippo Village / Crestwood / Construction Monitoring / 2026 / kode job', 'Wilayah / Kawasan / Blok / Klasifikasi / Tahun / Kode job'], ['Work Order', 'WO-2026-0001', 'Nomor urut per tahun']],
     [{l:'Item', f:x => `<b>${x[0]}</b>`}, {l:'Contoh', f:x => `<span class="mono">${x[1]}</span>`}, {l:'Susunan', f:x => x[2]}])}</div>
   <div class="card" style="overflow-x:auto"><h2 style="margin-top:0">Aturan olah dan QA/QC</h2><div class="muted" style="font-size:12.5px">Dipilih otomatis dari Object dan Type: menentukan data yang diminta, toleransi dan hasil akhir.</div>${table(S.jtype, [{l:'Kode', f:r => `<b class="mono">${esc(r.short)}</b>`}, {l:'Jenis job', f:r => `${esc(r.name)}${r.active ? '' : ' ' + tag('Nonaktif', 'warn')}`}, {l:'Kategori', f:r => tag(CAT[r.category][0], CAT[r.category][1])}, {l:'SOW', k:'sow_code'},
     {l:'Data yang dikirim', f:r => esc(r.data_required || '—')}, {l:'Hasil akhir', f:r => esc(r.output || '—')}, {l:'Wajib data', f:r => r.needs_data ? 'Ya' : '—'}, {l:'Lama', f:r => `${r.default_days} hari`}, {l:'Kerapatan', f:r => r.kerapatan_m ? `${num(r.kerapatan_m, 1)} m` : '—'}, {l:'', f:r => sh ? `<button class="sm ghost" onclick="jtEdit('${r.key}')">Edit</button>` : ''}])}</div>
   <div class="card" style="overflow-x:auto"><h2 style="margin-top:0">Lokasi baku</h2><div class="muted" style="font-size:12.5px">Lokasi yang diketik tim masuk sebagai usulan. Periksa nama & kodenya, isi koordinat pusat (dipakai paket QField), lalu jadikan baku.</div>
     ${edL ? '<div class="toolbar"><button onclick="locEdit()">+ Lokasi</button></div>' : ''}${table(S.loc, [{l:'Tim', f:r => esc(regCode(r.region_id))}, {l:'Kode', f:r => `<b class="mono">${esc(r.code)}</b>`}, {l:'Nama', k:'name'}, {l:'Koordinat pusat', f:r => r.lat != null ? `<span class="mono">${num(r.lat, 6)}, ${num(r.lon, 6)}</span>` : '—'},
     {l:'Job', cls:'right', f:r => num(used[regCode(r.region_id) + r.code] || 0)}, {l:'Status', f:r => tag(r.status === 'baku' ? 'Baku' : 'Usulan', r.status === 'baku' ? 'good' : 'warn')}, {l:'', f:r => edL ? `<button class="sm ghost" onclick="locEdit('${r.id}')">Edit</button>` : ''}], 'Belum ada lokasi')}</div>`);
};
window.jtEdit = k => { const t = jtOf(k); form(`Ubah klasifikasi ${t.short}`, [{n:'name', l:'Jenis job', v:t.name, req:1}, {type:'row', items:[{n:'default_days', l:'Lama kerja bawaan (hari)', type:'number', v:t.default_days, req:1}, sowField(t.sow_code)]}, {n:'data_required', l:'Data yang harus dikirim', v:t.data_required}, {n:'output', l:'Hasil akhir', v:t.output},
  {n:'needs_data', l:'Wajib kirim data & laporan olah sebelum selesai', type:'checkbox', v:t.needs_data}, {n:'active', l:'Aktif', type:'checkbox', v:t.active}], async d => { await run(sb.from('ref_job_type').update({...d, default_days:+d.default_days}).eq('key', k)); await loadMaster(); toast('Klasifikasi diperbarui'); go('reference'); }); };
window.locEdit = id => { const l = S.loc.find(x => x.id === id) || {region_id:S.me.region_id || 1, status:'baku'};
  form(id ? `Ubah lokasi ${l.code}` : 'Lokasi baru', [{type:'row', items:[{n:'region_id', l:'Tim', type:'select', req:1, v:l.region_id, opts:S.regions.map(r => [r.id, r.code])}, {n:'code', l:'Kode (2–8 huruf/angka)', v:l.code, req:1}]}, {n:'name', l:'Nama lokasi', v:l.name, req:1}, {type:'row', items:[{n:'lat', l:'Lintang pusat (mis. -6.2356)', type:'number', step:'any', v:l.lat}, {n:'lon', l:'Bujur pusat (mis. 106.6012)', type:'number', step:'any', v:l.lon}]},
    {type:'row', items:[{n:'project_id', l:'Proyek terkait', type:'select', v:l.project_id, opts:projOpts()}, {n:'status', l:'Status', type:'select', req:1, v:l.status, opts:[['usulan','Usulan'],['baku','Baku']]}]}],
    async d => { const row = {...d, region_id:+d.region_id, code:d.code.toUpperCase().replace(/[^A-Z0-9]/g, ''), lat:d.lat ? +d.lat : null, lon:d.lon ? +d.lon : null}; await run(id ? sb.from('ref_location').update(row).eq('id', id) : sb.from('ref_location').insert(row)); await loadMaster(); toast('Lokasi tersimpan'); go('reference'); }); };
const _dictBase = PAGES.dictionary;
PAGES.dictionary = async m => { await _dictBase(m); m.insertAdjacentHTML('beforeend', `<div class="card"><h2 style="margin-top:0">Kode setara</h2><div class="muted" style="font-size:12.5px">Kode singkat dari lapangan yang otomatis diganti ke kode baku saat data diolah.</div>${isDP() || isSH() ? '<div class="toolbar"><button onclick="aliasForm()">+ Kode setara</button></div>' : ''}
  ${table(S.alias, [{l:'Kode di lapangan', f:r => `<b class="mono">${esc(r.alias)}</b>`}, {l:'Menjadi', f:r => `<span class="mono">${esc(r.code)}</span> ${esc(S.dict.find(d => d.code === r.code)?.description || '')}`}])}</div>`); };
window.aliasForm = () => form('Kode setara', [{n:'alias', l:'Kode di lapangan', req:1}, {n:'code', l:'Kode baku', type:'select', req:1, opts:S.dict.filter(d => d.active).map(d => [d.code, `${d.code} — ${d.description}`])}], async d => { await run(sb.from('survey_code_alias').upsert({alias:d.alias.trim().toUpperCase(), code:d.code})); await loadMaster(); toast('Tersimpan'); go('dictionary'); });
