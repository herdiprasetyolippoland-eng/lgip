// =====================================================================
// LGIP v0.4.9 — IDENTITAS BARU, AKSES PER PERAN, WILAYAH KERJA, PEMAKAIAN INSTRUMEN
// Aturan sebenarnya ada di database (15_v049.sql); berkas ini hanya tampilannya.
// =====================================================================
Object.assign(ROLE, {team_leader:'Section Head – Senior Surveyor', admin:'Section Head – Senior Surveyor', data_processor:'Land Surveyor Data Processing'});
const LEADX = [...LEAD, 'executive'], isLead = () => is(...LEADX);

// ---------- logo ----------
const LOGO = s => `<svg role="img" aria-label="Logo LGIP" width="${s}" height="${s}" viewBox="0 0 44 44" style="flex:none"><path d="M22 4 40.5 37h-37z" fill="none" stroke="#F2B632" stroke-width="2.8" stroke-linejoin="round"/><circle cx="22" cy="26" r="3.6" fill="#F2B632"/><path d="M22 14v22M11 26h22" stroke="currentColor" stroke-width="1.5"/></svg>`;
const BRAND_N = 'Lippoland Geo-Survey Intelligence Platform', BRAND_S = 'Land Surveyor Div - Masterplanning Share Service';
document.title = 'LGIP — ' + BRAND_N;
document.head.insertAdjacentHTML('beforeend', `<style>
 header .brand{gap:14px;color:#E8EEF5;flex:1 1 100%;min-width:0} header .brand .bn{font-size:clamp(17px,1.75vw,25px);line-height:1.15;font-weight:700;letter-spacing:-.01em} header .brand small{font-size:clamp(11.5px,.95vw,14px);color:#C9D5E3;margin-top:3px}
 header .brand svg{width:clamp(42px,3.8vw,58px);height:auto} header .who{margin-left:auto}
 .lbrand{display:flex;gap:18px;align-items:center;margin-bottom:18px} .lbrand b{display:block;font-size:25px;line-height:1.15;letter-spacing:-.01em} .lbrand span{display:block;color:var(--ink2);margin-top:5px;font-size:13.5px} .login{max-width:500px}
 .flow{display:grid;grid-template-columns:repeat(auto-fill,minmax(196px,1fr));gap:12px 26px} .fs{position:relative;border:1px solid var(--line);border-top:5px solid var(--c);border-radius:10px;background:var(--panel);padding:11px 13px;cursor:pointer;text-align:left;color:var(--ink);font-weight:400}
 .fs:hover{background:var(--hover)} .fs b{display:block;font-family:var(--mono);font-size:26px} .fs i{font-style:normal;font-size:11.5px;color:var(--ink3);display:block} .fs span{font-weight:600} .fs:not(:last-child)::after{content:"→";position:absolute;right:-20px;top:38%;color:var(--ink3);font-size:17px}
 .wk td{padding:5px 8px;vertical-align:middle} .wk select{padding:5px 7px;min-width:150px} .wk .none select{border-color:var(--warn)} .sowg{display:flex;gap:4px;flex-wrap:wrap} .sowg label{display:inline-flex;margin:0;gap:4px;border:1px solid var(--line);border-radius:6px;padding:3px 7px;font-size:12px;font-family:var(--mono);cursor:pointer} .sowg input{width:auto}
 .layout{flex-wrap:nowrap} main{flex:1 1 0} nav{flex:0 0 250px} @media(max-width:1000px){nav{flex-basis:190px} nav a{padding:8px 12px;font-size:13px} nav .grp{padding:12px 12px 4px} main{padding:16px 16px 40px}} @media(max-width:700px){.layout{flex-direction:column} nav{flex:none;max-width:none;max-height:210px;overflow:auto;border-bottom:1px solid var(--line)} main{flex:none;width:100%} .crs{display:none}}
</style>`);
{ const b = $('header .brand'); if (b) b.innerHTML = `${LOGO(52)}<div><div class="bn">${BRAND_N}</div><small>${BRAND_S}</small></div><small id="ver" class="mono" style="align-self:flex-end;margin-left:auto"></small>`; }
const _loginBase = showLogin;
showLogin = function (msg) { _loginBase(msg); const c = $('.login'); c.querySelector('h1').outerHTML = `<div class="lbrand">${LOGO(76)}<div><b>${BRAND_N}</b><span>${BRAND_S}</span></div></div>`; c.querySelector('.sub').textContent = 'Geospatial Portal & Command Center'; };

// ---------- menu & akses per peran ----------
(() => {
  const strip = l => l.replace(/^\d+\s+/, '');
  ['portal', 'cc'].forEach(k => MENU[k].forEach(g => g[1].forEach(it => { it[1] = strip(it[1]); })));
  MENU.portal[0][1].push(['flow', 'Alur Terintegrasi', null], ['wilayah', 'Wilayah Kerja', null]);
  const at = MENU.portal.find(g => g[1].some(x => x[0] === 'equipment'))[1]; at.splice(at.findIndex(x => x[0] === 'equipment') + 1, 0, ['usage', 'Pemakaian Instrumen', ['data_processor', ...SHR]]);
  const cc = MENU.cc[0][1]; ['cc_overview','cc_field','cc_perf','cc_decision','cc_workflow'].forEach(k => { const x = cc.find(i => i[0] === k); if (x) x[2] = LEADX; });
  cc.splice(1, 0, ['cc_flow', 'Status Realtime Pekerjaan', null]);
})();
const allowed = k => { for (const a of Object.values(MENU)) for (const [, items] of a) { const x = items.find(i => i[0] === k); if (x) return !x[2] || is(...x[2]); } return true; };
const _goBase = go;
go = async function (k) { if (!allowed(k)) { toast('Menu ini hanya untuk Section Head.', true); k = S.app === 'cc' ? 'cc_flow' : 'home'; } await _goBase(k);
  if (!isLead()) document.querySelectorAll('#main .sub, #main .muted').forEach(e => { if (!e.children.length && /\bKPI\b/.test(e.textContent)) e.textContent = e.textContent.replace(/[^.:]*\bKPI\b[^.]*\.?/g, '').trim(); }); };
const _ccAl = PAGES.cc_alerts;
PAGES.cc_alerts = async m => { await _ccAl(m); if (isDP()) m.querySelectorAll('button[onclick*="escalate"],button[onclick*="\'resolve\'"]').forEach(b => b.remove()); };

// ---------- data induk mengikuti wilayah & SOW ----------
const _lm49 = loadMaster;
loadMaster = async function () {
  await _lm49();
  const [sc, ar] = await Promise.all([run(sb.rpc('my_scope')), run(sb.from('ref_area').select('*').order('sort'))]);
  S.scope = sc || {blok:[], sow:[], dibagi:true}; S.areas = ar || []; S.locAll = S.loc;
  if (isLead()) return;
  const ids = new Set(S.scope.blok.map(b => b.id)); S.loc = S.locAll.filter(l => ids.has(l.id)).map(l => ({...l, region_id:S.me.region_id}));
  if (S.scope.sow.length) [JOB_TYPES_L, JOB_TYPES_S].forEach(T => { const keep = T.filter(([k]) => S.scope.sow.includes(jtOf(k).sow_code)); T.splice(0, 99, ...keep); });
  S.refRole = (S.refRole || []).filter(r => r.code !== 'SH'); S.sow = (S.sow || []).filter(s => !['01','04','13'].includes(s.code));
};
const _assign49 = window.assignForm;      // blok dipilih → PIC & asisten pemegang blok terisi
window.assignForm = async (id, pre) => {
  await _assign49(id, pre); if (id) return;
  const [sc, pe] = await Promise.all([run(sb.from('location_scope').select('location_id,personnel_id,duty')), run(sb.from('personnel').select('id,profile_id'))]), acc = p => pe.find(x => x.id === p)?.profile_id;
  const L = $('#f_location'), A = $('#f_assigned_to'), T = $('#f_team_member_ids'); if (!L || !A) return;
  L.addEventListener('change', () => { const l = S.loc.find(x => x.status === 'baku' && x.name.toLowerCase() === L.value.trim().toLowerCase()); if (!l) return;
    const mine = sc.filter(s => s.location_id === l.id), pic = mine.filter(s => s.duty === (pre?.category === 'studio' ? 'dp' : 'pic')).map(s => acc(s.personnel_id)).find(x => x && [...A.options].some(o => o.value === x));
    if (pic) { A.value = pic; toast('PIC diisi dari pembagian wilayah — boleh diganti'); }
    const as = mine.filter(s => s.duty === 'asisten').map(s => acc(s.personnel_id)); if (T) [...T.options].forEach(o => { if (as.includes(o.value)) o.selected = true; }); });
  // semua blok bisa dipilih, tidak hanya milik tim proyek
  const dl = $('#dlLoc'); if (dl) dl.innerHTML = S.loc.map(l => `<option value="${esc(l.name)}">${esc(l.code)} · ${esc(S.areas.find(a => a.code === l.area_code)?.name || 'usulan')}</option>`).join('');
};

// ---------- alur terintegrasi & status realtime ----------
const FLOW = [['Work Order', 'Section Head', 'workorders', null], ['Usulan & penerimaan job', 'Section Head / PIC', 'board', ['sh_usulan','pic_terima','dp_terima_job']], ['Akuisisi lapangan', 'PIC Surveyor', 'board', ['pic_ukur','pic_hold']], ['Kirim data', 'PIC Surveyor', 'board', ['pic_kirim','pic_ulang']],
  ['Terima data', 'Data Processing', 'handovers', ['dp_terima','dp_cek']], ['Olah & QA/QC', 'Data Processing', 'board', ['dp_olah','dp_perbaiki','dp_kerja']], ['Terrain & analisis', 'Data Processing', 'jobs', null], ['Tinjauan hasil', 'Section Head', 'board', ['sh_olah']], ['Publikasi ke Repository', 'Data Processing', 'board', ['pic_ajukan','dp_ajukan','sh_selesai','dp_publish']], ['Database final', 'Selesai', 'board', ['selesai']]];
const FCOL = {'Section Head':'var(--warn)', 'PIC Surveyor':'var(--info)', 'Data Processing':'var(--serious)', 'Selesai':'var(--good)'};
async function flowPage(m, title) {
  const [bd, wo, pj, tutup] = await Promise.all([papan82('id,job_code,title,step,giliran,giliran_nama,langkah,sejak,terlambat,region_code', 0).then(x => x.sort((a, b) => String(a.sejak).localeCompare(String(b.sejak)))), run(sb.from('v_work_orders').select('id,status')), run(sb.from('processing_jobs').select('id,status').in('status', ['queued','running'])), sb.from('assignments').select('id', {count:'exact', head:true}).eq('status', 'approved')]);
  const n = [wo.filter(w => ['baru','diproses'].includes(w.status)).length, ...FLOW.slice(1).map(f => f[3]?.[0] === 'selesai' ? tutup.count || 0 : f[3] ? bd.filter(b => f[3].includes(b.step)).length : pj.length)], act = bd.filter(b => !['selesai','batal'].includes(b.step));
  m.innerHTML = `<h1>${title}</h1><div class="sub">Pekerjaan yang sedang berada di tiap tahap. Diperbarui langsung saat tim bekerja di Android atau Portal. Terakhir dimuat ${new Date().toLocaleTimeString('id-ID', {hour:'2-digit', minute:'2-digit'})}.</div>
   <div class="flow" style="margin-bottom:18px">${FLOW.map((f, i) => { const by = f[1].split(/[ ,/]+(?=PIC|lalu)/)[0], ok = allowed(f[2]); return `<button class="fs" style="--c:${FCOL[f[1]] || FCOL[by] || 'var(--info)'}" onclick="${ok ? `switchApp('portal');setTimeout(()=>go('${f[2]}'),60)` : ''}"><i>${esc(f[1])}</i><span>${esc(f[0])}</span><b>${n[i]}</b></button>`; }).join('')}</div>
   <div class="card"><h2 style="margin-top:0">Pekerjaan berjalan (${act.length})</h2>${table(act, [{l:'Job', f:r => `<a href="#" class="mono" onclick="jobCardOpen('${r.id}');return false">${esc(r.job_code)}</a><div>${esc(r.title)}</div>`}, {l:'Giliran', f:r => `${tag(r.giliran, TURN[r.giliran])}<div class="muted" style="font-size:12px">${esc(r.giliran_nama || '')}</div>`}, {l:'Langkah berikutnya', f:r => esc(r.langkah)}, {l:'Menunggu', f:r => since(r.sejak) + (r.terlambat ? ' ' + tag('Terlambat', 'crit') : '')}], 'Tidak ada pekerjaan berjalan')}</div>`;
}
PAGES.flow = m => flowPage(m, 'Alur Terintegrasi');
PAGES.cc_flow = m => flowPage(m, 'Status Realtime Pekerjaan');
const _rt49 = setupRealtime;
setupRealtime = function () {
  _rt49(); if (S.rt3) sb.removeChannel(S.rt3); let t; const upd = pages => () => { clearTimeout(t); t = setTimeout(() => { if (pages.includes(S.page) && $('#modal').style.display !== 'flex') go(S.page); }, 1500); };
  const c = sb.channel('lgip-v049'), F = ['flow','cc_flow','board'];
  ['assignments','data_handovers','processing_reports','processing_jobs'].forEach(x => c.on('postgres_changes', {event:'*', schema:'public', table:x}, upd(F)));
  c.on('postgres_changes', {event:'*', schema:'public', table:'location_scope'}, () => { if (!isSH()) loadMaster().then(upd(['wilayah'])); }).on('postgres_changes', {event:'*', schema:'public', table:'equipment_usage'}, upd(['usage']));
  S.rt3 = c.subscribe();
};

// ---------- WILAYAH KERJA ----------
const KIND = {proyek:'Proyek', landbank:'Landbank', macroinfra:'Macroinfra', tmd:'TMD', komersial:'Komersial'}, DUTY = {pic:'surveyor', dp:'data_processor', asisten:'asisten_surveyor'};
PAGES.wilayah = async m => {
  if (!isSH()) { const b = S.scope.blok, g = [...new Set(b.map(x => x.area))];
    m.innerHTML = `<h1>${isLead() ? 'Wilayah Kerja' : 'Wilayah Kerja Saya'}</h1><div class="sub">Ditetapkan Section Head. Pilihan blok dan jenis job di Portal dan Android mengikuti daftar ini.</div>${S.scope.dibagi ? '' : `<div class="card">${tag('Belum dibagi', 'warn')} Section Head belum membagi blok untuk Anda, jadi semua blok tim masih tampil.</div>`}
     ${S.scope.sow.length ? `<div class="card"><b>Lingkup kerja:</b> ${S.scope.sow.map(c => esc(sowName(c) || c)).join(' · ')}</div>` : ''}${g.map(a => `<div class="card"><h2 style="margin-top:0">${esc(a)}</h2>${table(b.filter(x => x.area === a), [{l:'Kode', f:r => `<b class="mono">${esc(r.code)}</b>`}, {l:'Blok / proyek', k:'name'}, {l:'Jenis', f:r => KIND[r.kind]}, {l:'PIC Surveyor', f:r => esc(r.pic || '—')}, {l:'Data Processing', f:r => esc(r.dp || '—')}])}</div>`).join('')}`; return; }
  const [sc, pe] = await Promise.all([run(sb.from('location_scope').select('*')), run(sb.from('personnel').select('id,full_name,position,region_id,profile_id,sow_codes,active').eq('active', true).order('full_name'))]);
  const F = S._wk || {a:'', k:false}, blk = S.loc.filter(l => l.status === 'baku' && l.area_code && l.active), us = S.loc.filter(l => l.status === 'usulan'); Object.assign(S, {wkS:sc, wkP:pe, wkB:blk});
  const of = (l, d) => sc.filter(s => s.location_id === l && s.duty === d).map(s => s.personnel_id), nm = id => pe.find(p => p.id === id)?.full_name || '—', opt = (d, sel) => `<option value="">— belum —</option>${pe.filter(p => p.position === DUTY[d]).map(p => `<option value="${p.id}" ${p.id === sel ? 'selected' : ''}>${esc(p.full_name)} · ${esc(regCode(p.region_id))}</option>`).join('')}`;
  const no = d => blk.filter(l => !of(l.id, d).length).length, crew = pe.filter(p => Object.values(DUTY).includes(p.position)), areas = S.areas.filter(a => !F.a || a.code === F.a);
  const cell = (l, d) => { const x = of(l.id, d); return `<div class="${x.length ? '' : 'none'}">${x.length > 1 ? `<button class="sm ghost" onclick="wkMulti('${l.id}','${d}')">${x.map(nm).map(esc).join(', ')}</button>` : `<select aria-label="${d} ${esc(l.name)}" onchange="wkSet('${l.id}','${d}',this.value)">${opt(d, x[0])}</select>`}</div>`; };
  m.innerHTML = `<h1>Wilayah Kerja</h1><div class="sub">Tetapkan pemegang tiap blok. Perubahan langsung tersimpan dan langsung mengubah pilihan di Android personel tersebut.</div>
   <div class="grid kpis" style="margin-bottom:14px">${[['Blok terdaftar', blk.length], ['Tanpa PIC Surveyor', no('pic')], ['Tanpa Data Processing', no('dp')], ['Lokasi usulan tim', us.length]].map(([l, v]) => `<div class="kpi"><div class="l">${l}</div><div class="v">${v}</div></div>`).join('')}</div>
   <div class="toolbar"><select onchange="S._wk={...(S._wk||{}),a:this.value};go('wilayah')"><option value="">Semua kawasan</option>${S.areas.map(a => `<option value="${a.code}" ${F.a === a.code ? 'selected' : ''}>${esc(a.name)}</option>`).join('')}</select>
     <label class="chk"><input type="checkbox" ${F.k ? 'checked' : ''} onchange="S._wk={...(S._wk||{}),k:this.checked};go('wilayah')">Hanya yang belum lengkap</label><button onclick="wkExport()">Unduh Excel</button><button class="ghost" onclick="$('#wkF').click()">Impor Excel</button><input type="file" id="wkF" accept=".xlsx,.xls" style="display:none" onchange="wkImport(this.files[0])"><button class="ghost" onclick="blokForm()">+ Blok</button></div>
   ${us.length ? `<div class="card"><h2 style="margin-top:0">Lokasi usulan tim</h2><div class="muted" style="font-size:12.5px">Nama yang diketik tim. Gabungkan ke blok yang benar, atau jadikan blok baru.</div>${table(us, [{l:'Nama dari tim', f:r => `<b>${esc(r.name)}</b> <span class="mono muted">${esc(r.code)}</span>`}, {l:'Gabung ke blok', f:r => `<select id="mg_${r.id}"><option value="">— pilih —</option>${blk.map(l => `<option value="${l.id}">${esc(l.name)}</option>`).join('')}</select>`}, {l:'', f:r => `<button class="sm" onclick="wkMerge('${r.id}')">Gabungkan</button> <button class="sm ghost" onclick="blokForm('${r.id}')">Jadikan blok</button>`}])}</div>` : ''}
   ${areas.map(a => { const x = blk.filter(l => l.area_code === a.code && (!F.k || !of(l.id, 'pic').length || !of(l.id, 'dp').length)).sort((p, q) => p.sort - q.sort); return x.length ? `<div class="card wk"><div style="display:flex;gap:10px;align-items:center;flex-wrap:wrap;margin-bottom:8px"><h2 style="margin:0;flex:1">${esc(a.name)} <span class="muted">(${x.length})</span></h2><button class="sm ghost" onclick="wkArea('${a.code}')">Tetapkan sekaligus</button></div>
     ${table(x, [{l:'Blok / proyek', f:l => `<b>${esc(l.name)}</b><div class="mono muted" style="font-size:11px">${esc(l.code)} · ${KIND[l.kind]} · ${esc(regCode(l.region_id))} <a href="#" onclick="blokForm('${l.id}');return false">ubah</a></div>`}, {l:'PIC Surveyor', f:l => cell(l, 'pic')}, {l:'Data Processing', f:l => cell(l, 'dp')}, {l:'Asisten', f:l => `<button class="sm ghost" onclick="wkMulti('${l.id}','asisten')">${of(l.id, 'asisten').map(nm).map(esc).join(', ') || '+ asisten'}</button>`}])}</div>` : ''; }).join('')}
   <div class="card" id="wkSow"><h2 style="margin-top:0">Lingkup kerja (SOW) & beban per personel</h2><div class="muted" style="font-size:12.5px">Centang SOW yang boleh dikerjakan. Pilihan ini menentukan jenis job, menu dan tombol di Android, dan siapa yang bisa diberi job. Bertanda bawaan = mengikuti peran.</div>
    ${table(crew, [{l:'Personel', f:p => `<b>${esc(p.full_name)}</b><div class="muted" style="font-size:11.5px">${esc(ROLE[p.position])} · ${esc(regCode(p.region_id))}${p.profile_id ? '' : ' · belum punya akun'}</div>`}, {l:'Blok', cls:'right', f:p => String(sc.filter(s => s.personnel_id === p.id).length)}, {l:'SOW', f:p => `<div class="sowg">${S.sow.filter(s => s.active).map(s => `<label title="${esc(s.name)}"><input type="checkbox" value="${s.code}" ${(p.sow_codes.length ? p.sow_codes : ROLE_SOW[p.position] || []).includes(s.code) ? 'checked' : ''} onchange="wkSow('${p.id}',this)">${s.code}</label>`).join('')}${p.sow_codes.length ? `<button class="sm ghost" onclick="sowReset('${p.id}')">Kembali ke bawaan</button>` : '<span class="muted" style="font-size:12px;align-self:center">bawaan</span>'}</div>`}])}</div>`;
};
window.wkSet = async (l, d, v) => { await run(sb.rpc('set_scope', {p_location:l, p_duty:d, p_people:v ? [v] : []})); toast('Tersimpan'); const y = scrollY; await go('wilayah'); scrollTo(0, y); };
window.wkMulti = (l, d) => { const b = S.wkB.find(x => x.id === l); form(`${d === 'asisten' ? 'Asisten' : d === 'dp' ? 'Data Processing' : 'PIC Surveyor'} — ${b.name}`, [{n:'p', l:'Pilih satu atau lebih (Ctrl+klik)', type:'multi', v:S.wkS.filter(s => s.location_id === l && s.duty === d).map(s => s.personnel_id), opts:S.wkP.filter(p => p.position === DUTY[d]).map(p => [p.id, `${p.full_name} · ${regCode(p.region_id)}`])}],
  async x => { await run(sb.rpc('set_scope', {p_location:l, p_duty:d, p_people:x.p})); go('wilayah'); }); };
window.wkArea = a => { const P = d => S.wkP.filter(p => p.position === DUTY[d]).map(p => [p.id, `${p.full_name} · ${regCode(p.region_id)}`]), x = S.wkB.filter(l => l.area_code === a), keep = 'Kosong = tidak diubah';
  form(`Tetapkan ${x.length} blok — ${S.areas.find(z => z.code === a).name}`, [{n:'pic', l:'PIC Surveyor', type:'select', opts:P('pic'), hint:keep}, {n:'dp', l:'Data Processing', type:'select', opts:P('dp'), hint:keep}, {n:'asisten', l:'Asisten', type:'select', opts:P('asisten'), hint:keep}, {n:'only', l:'Hanya blok yang belum terisi', type:'checkbox', v:true}],
    async d => { for (const k of ['pic','dp','asisten']) if (d[k]) for (const l of x) { if (d.only && S.wkS.some(s => s.location_id === l.id && s.duty === k)) continue; await run(sb.rpc('set_scope', {p_location:l.id, p_duty:k, p_people:[d[k]]})); } toast('Pembagian tersimpan'); go('wilayah'); }, 'Tetapkan'); };
const ROLE_SOW = {surveyor:['02','05','06','11','14'], asisten_surveyor:['02','05','06','11','14'], data_processor:['02','05','06','08','09','10','11','14']};   // sama dengan role_sow() di database
window.sowReset = async id => { await run(sb.from('personnel').update({sow_codes:[]}).eq('id', id)); toast('SOW mengikuti bawaan peran'); go('wilayah'); };
window.wkSow = async (id, el) => { const v = [...el.closest('.sowg').querySelectorAll('input:checked')].map(i => i.value).sort(); if (!v.length) { el.checked = true; return toast('Minimal satu SOW', true); } await run(sb.from('personnel').update({sow_codes:v}).eq('id', id)); toast('SOW tersimpan'); };
window.wkMerge = async id => { const to = $('#mg_' + id).value; if (!to) return toast('Pilih blok tujuan', true); const n = await run(sb.rpc('merge_location', {p_from:id, p_to:to})); toast(`${n} job dipindahkan ke blok baku`); await loadMaster(); go('wilayah'); };
window.blokForm = id => { const l = S.loc.find(x => x.id === id) || {region_id:1, kind:'proyek', area_code:S._wk?.a}; form(id ? `Blok ${l.name}` : 'Blok baru', [{n:'name', l:'Nama blok / proyek', v:l.name, req:1}, {type:'row', items:[{n:'code', l:'Kode (2–8 huruf/angka)', v:l.code, req:1}, {n:'kind', l:'Jenis', type:'select', v:l.kind, req:1, opts:Object.entries(KIND)}]},
  {type:'row', items:[{n:'area_code', l:'Kawasan', type:'select', v:l.area_code, req:1, opts:S.areas.map(a => [a.code, a.name])}, {n:'region_id', l:'Tim', type:'select', v:l.region_id, req:1, opts:S.regions.map(r => [r.id, r.code])}]}, {type:'row', items:[{n:'lat', l:'Lintang pusat (mis. -6.2356)', type:'number', step:'any', v:l.lat}, {n:'lon', l:'Bujur pusat (mis. 106.6012)', type:'number', step:'any', v:l.lon}]}, ...(id ? [{n:'active', l:'Aktif', type:'checkbox', v:l.active}] : [])],
  async d => { const r = {...d, region_id:+d.region_id, code:d.code.toUpperCase().replace(/[^A-Z0-9]/g, ''), lat:d.lat ? +d.lat : null, lon:d.lon ? +d.lon : null, status:'baku'}; if (S.loc.some(x => x.code === r.code && x.id !== id)) throw new Error('Kode blok sudah dipakai.'); await run(id ? sb.from('ref_location').update(r).eq('id', id) : sb.from('ref_location').insert(r)); await loadMaster(); toast('Blok tersimpan'); go('wilayah'); }); };

// ---------- Excel ----------
const xlsxLib = () => window.XLSX ? Promise.resolve() : new Promise((ok, no) => { const s = document.createElement('script'); s.src = 'https://cdnjs.cloudflare.com/ajax/libs/xlsx/0.18.5/xlsx.full.min.js'; s.onload = ok; s.onerror = () => no(new Error('Pustaka Excel tidak dapat dimuat. Periksa internet.')); document.head.appendChild(s); });
window.wkExport = async () => { await xlsxLib(); const X = XLSX, wb = X.utils.book_new(), nm = (l, d, i = 0) => S.wkP.find(p => p.id === S.wkS.filter(s => s.location_id === l && s.duty === d)[i]?.personnel_id)?.full_name || '';
  const rows = S.areas.flatMap(a => S.wkB.filter(l => l.area_code === a.code).sort((p, q) => p.sort - q.sort).map(l => [l.code, a.name, l.name, KIND[l.kind], regCode(l.region_id), nm(l.id, 'pic'), nm(l.id, 'dp'), nm(l.id, 'asisten'), nm(l.id, 'asisten', 1)]));
  const w1 = X.utils.aoa_to_sheet([['Kode blok','Kawasan','Blok / proyek','Jenis','Tim','PIC Surveyor','Data Processing','Asisten 1','Asisten 2'], ...rows]); w1['!cols'] = [12,24,32,12,8,26,26,24,24].map(wch => ({wch}));
  const sw = S.sow.filter(s => s.active), w2 = X.utils.aoa_to_sheet([['Nama','Peran','Tim', ...sw.map(s => s.code)], ...S.wkP.filter(p => Object.values(DUTY).includes(p.position)).map(p => [p.full_name, ROLE[p.position], regCode(p.region_id), ...sw.map(s => p.sow_codes.includes(s.code) ? 'x' : '')])]); w2['!cols'] = [26,30,8, ...sw.map(() => 5)].map(wch => ({wch}));
  X.utils.book_append_sheet(wb, w1, 'Wilayah Kerja'); X.utils.book_append_sheet(wb, w2, 'SOW Personel'); X.writeFile(wb, `LGIP_Wilayah_Kerja_${todayW()}.xlsx`); };
window.wkImport = async f => { if (!f) return; try { await xlsxLib(); const wb = XLSX.read(await f.arrayBuffer()), rd = (n, key) => { const s = wb.Sheets[n]; if (!s) return null; const a = XLSX.utils.sheet_to_json(s, {header:1, defval:'', raw:false}), h = a.findIndex(r => r.some(c => String(c).trim() === key)); if (h < 0) return null; const H = a[h].map(c => String(c).trim()); return a.slice(h + 1).filter(r => String(r[H.indexOf(key)]).trim()).map(r => Object.fromEntries(H.map((k, i) => [k, String(r[i] ?? '').trim()]))); };
  const A = rd('Wilayah Kerja', 'Kode blok'); if (!A) throw new Error('Lembar "Wilayah Kerja" dengan kolom "Kode blok" tidak ditemukan.'); const B = rd('SOW Personel', 'Nama') || [];
  const blok = A.map(r => ({kode:r['Kode blok'], pic:[r['PIC Surveyor']].filter(Boolean), dp:[r['Data Processing']].filter(Boolean), asisten:[r['Asisten 1'], r['Asisten 2']].filter(Boolean)})), sow = B.map(r => ({nama:r.Nama, sow:Object.keys(r).filter(k => /^\d{1,2}$/.test(k) && r[k]).map(k => k.padStart(2, '0'))}));
  const e = blok.filter(b => !b.pic.length || !b.dp.length).length; form('Impor pembagian wilayah', [{type:'html', html:`<div>${blok.length} blok dan ${sow.length} personel akan mengikuti isi berkas <b>${esc(f.name)}</b>.${e ? `<div style="margin-top:8px">${tag('Perhatian', 'warn')} ${e} blok belum lengkap (PIC atau Data Processing kosong). Sel kosong akan mengosongkan pembagian yang ada.</div>` : ''}</div>`}],
    async () => { const r = await run(sb.rpc('import_scope', {p_blok:blok, p_sow:sow})); toast(`${r.blok} blok dan ${r.personel} personel diperbarui`); go('wilayah'); }, 'Terapkan'); } catch (e) { toast(e.message, true); } finally { $('#wkF').value = ''; } };

// ---------- PEMAKAIAN INSTRUMEN ----------
const COND = [['baik','Baik'],['perlu_servis','Perlu servis'],['rusak','Rusak']];
PAGES.usage = async m => {
  const [eq, us] = await Promise.all([run(sb.from('v_equipment_register').select('*').order('id_instrumen')), run(sb.from('v_equipment_usage').select('*').order('out_at', {ascending:false}).limit(200))]);
  const now = id => us.find(u => u.equipment_id === id && !u.in_at), mine = e => isSH() || e.region_id === S.me.region_id; S.usEq = eq;
  m.innerHTML = `<h1>Pemakaian Instrumen</h1><div class="sub">Penanggung jawab: Land Surveyor Data Processing di tiap wilayah. Catat alat keluar dan kembali agar satu alat tidak dipakai dua job.</div>
   <div class="grid kpis" style="margin-bottom:14px">${[['Siap dipakai', eq.filter(e => e.boleh_dipakai && !now(e.id)).length], ['Sedang dipakai', eq.filter(e => now(e.id)).length], ['Servis / rusak', eq.filter(e => ['maintenance','broken'].includes(e.status)).length], ['Belum laik pakai', eq.filter(e => !e.boleh_dipakai).length]].map(([l, v]) => `<div class="kpi"><div class="l">${l}</div><div class="v">${v}</div></div>`).join('')}</div>
   <div class="card">${table(eq, [{l:'Instrumen', f:e => `<b class="mono">${esc(e.id_instrumen)}</b><div class="muted">${esc([e.jenis, e.merk, e.tipe].filter(Boolean).join(' '))}</div>`}, {l:'Status', f:e => { const u = now(e.id); return u ? tag('Dipakai', 'info') : tag(e.boleh_dipakai ? 'Siap' : ['maintenance','broken'].includes(e.status) ? e.status_pakai : 'Tidak laik', e.boleh_dipakai ? 'good' : 'crit'); }}, {l:'Kalibrasi', f:e => `${esc(e.status_kalibrasi || '—')}${e.berlaku_sd ? `<div class="muted">s/d ${fmtD(e.berlaku_sd)}</div>` : ''}`},
     {l:'Pemakai & job', f:e => { const u = now(e.id); return u ? `<b>${esc(u.pemakai)}</b><div class="muted">${esc(u.job_code || 'tanpa job')} · sejak ${fmtDT(u.out_at)}</div>` : esc(e.dipakai_hari_ini ? 'Dipakai hari ini: ' + e.dipakai_hari_ini : '—'); }}, {l:'', f:e => !mine(e) ? '' : now(e.id) ? `<button class="sm" onclick="eqIn('${e.id}')">Catat kembali</button>` : `${e.boleh_dipakai ? `<button class="sm" onclick="eqOut('${e.id}')">Catat keluar</button> ` : ''}<button class="sm ghost" onclick="eqIn('${e.id}')">Ubah kondisi</button>`}])}</div>
   <div class="card"><h2 style="margin-top:0">Riwayat</h2>${table(us.slice(0, 40), [{l:'Alat', f:u => `<span class="mono">${esc(u.code)}</span>`}, {l:'Pemakai', k:'pemakai'}, {l:'Job', f:u => esc(u.job_code || '—')}, {l:'Keluar', f:u => fmtDT(u.out_at)}, {l:'Kembali', f:u => u.in_at ? fmtDT(u.in_at) : tag('Dipakai', 'info')}, {l:'Jam', cls:'right', f:u => num(u.jam, 1)}, {l:'Kondisi kembali', f:u => esc((COND.find(c => c[0] === u.in_condition) || [])[1] || '—') + (u.in_note ? `<div class="muted">${esc(u.in_note)}</div>` : '')}], 'Belum ada catatan')}</div>`;
};
window.eqOut = async id => { const e = S.usEq.find(x => x.id === id), [pe, js] = await Promise.all([run(sb.from('personnel').select('id,full_name,position,region_id').eq('active', true).eq('region_id', e.region_id).order('full_name')), papan82('id,job_code,title,region_code,step', 0)]);
  form(`Alat keluar — ${e.id_instrumen}`, [{n:'p', l:'Dipakai oleh', type:'select', req:1, opts:pe.filter(p => p.position !== 'team_leader').map(p => [p.id, p.full_name])}, {n:'a', l:'Untuk job', type:'select', opts:js.filter(j => !['selesai','batal'].includes(j.step) && j.region_code === e.tim).map(j => [j.id, `${j.job_code} — ${j.title}`])}, {n:'n', l:'Kelengkapan / catatan', hint:'mis. 2 baterai, tribrach, pole'}],
    async d => { await run(sb.rpc('equipment_out', {p_equipment:id, p_personnel:d.p, p_assignment:d.a, p_note:d.n})); toast('Pemakaian dicatat'); go('usage'); }, 'Catat keluar'); };
window.eqIn = id => { const e = S.usEq.find(x => x.id === id); form(`Kondisi alat — ${e.id_instrumen}`, [{n:'c', l:'Kondisi', type:'select', req:1, v:'baik', opts:COND}, {n:'n', l:'Catatan (wajib bila perlu servis atau rusak)', type:'textarea', rows:2}], async d => { await run(sb.rpc('equipment_in', {p_equipment:id, p_condition:d.c, p_note:d.n})); toast('Status alat diperbarui'); go('usage'); }, 'Simpan'); };
const _ref49 = PAGES.reference;
PAGES.reference = async m => { await _ref49(m); if (!isSH()) m.querySelectorAll('button[onclick^="locEdit"]').forEach(b => b.remove()); };
