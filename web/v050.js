// =====================================================================
// LGIP v0.5.0 — KODE TITIK MPD-SVY-STD-01, WORK ORDER HEAD, JOB SECTION HEAD, NOTIFIKASI
// Aturan sebenarnya ada di database (16_v050.sql); berkas ini hanya tampilannya.
// =====================================================================
const BARU = '__baru', UNIT = {ha:'Target luasan (ha)', titik:'Target jumlah titik'};
const kodeObjek = v => { const f = String(v || '').toUpperCase().replace(/\bKAVLING\b/g, 'KAV').replace(/\bBLOK\b/g, 'BLK').replace(/[^A-Z0-9]+/g, ' ').trim(), a = f.replace(/ /g, ''); if (a && a.length <= 12) return a;
  let o = ''; for (let w of f.split(' ')) { if (!/\d/.test(w)) w = w.slice(0, 5); if (o && (o + w).length > 12) break; o += w.slice(0, 12); } return o || 'UMUM'; };   // sama dengan job_object_code() di database
const kodeTgl = d => String(d || '').slice(2, 10).replace(/-/g, '');
KIND.umum = 'Lintas blok';
document.head.insertAdjacentHTML('beforeend', `<style>
 body:not(.usul) button[onclick*="proposeForm"]{display:none}
 .bell{position:relative;background:transparent;border:1px solid rgba(255,255,255,.35);color:#E8EEF5;border-radius:8px;padding:6px 11px;font-size:13px} .bell b{background:#D9452B;color:#fff;border-radius:9px;padding:1px 7px;font-size:11.5px;margin-left:6px}
 .nt{border-bottom:1px solid var(--line);padding:10px 2px;cursor:pointer} .nt.new{border-left:4px solid var(--info);padding-left:10px} .kbox{display:grid;grid-template-columns:repeat(auto-fit,minmax(210px,1fr));gap:8px 22px} .kbox div{font-size:13px}
 .kat{display:flex;gap:6px;flex-wrap:wrap;margin:10px 0} .kat button{padding:6px 11px;font-size:12.5px}
</style>`);
const _lm50 = loadMaster;
loadMaster = async function () {
  await _lm50();
  { const {data} = await sb.from('assignments').select('id,job_code_lama').not('job_code_lama', 'is', null); S.lama = Object.fromEntries((data || []).map(x => [x.id, x.job_code_lama])); }
  const [d, s, w] = await Promise.all([sb.from('ref_division').select('*').eq('active', true).order('sort').order('name'), sb.from('app_setting').select('*'), sb.rpc('wo_can_create')]);
  S.div = d.data || []; S.set = Object.fromEntries((s.data || []).map(x => [x.key, x.value])); S.canWO = w.data === true; S.dict.sort((a, b) => a.sort - b.sort);
  document.body.classList.toggle('usul', S.set.usulan_job === true);
};

// ---------- pilihan blok per tim, dengan "muat baru" ----------
const areaName = l => l.kind === 'umum' ? 'Lintas blok' : l.status === 'usulan' ? 'Usulan (belum diperiksa)' : (S.areas.find(a => a.code === l.area_code)?.name || 'Lainnya');
const blokList = reg => (S.locAll || S.loc).filter(l => l.active !== false && (!reg || l.region_id === reg)), areaSort = l => l.kind === 'umum' ? 98 : l.status === 'usulan' ? 99 : (S.areas.find(a => a.code === l.area_code)?.sort ?? 97);
const blokOpt = (reg, v) => { const L = blokList(reg).sort((a, b) => areaSort(a) - areaSort(b) || a.sort - b.sort), G = [...new Set(L.map(areaName))];
  return `<option value="">— pilih —</option><option value="${BARU}">＋ Muat baru (belum ada di daftar)</option>${G.map(g => `<optgroup label="${esc(g)}">${L.filter(l => areaName(l) === g).map(l => `<option value="${l.id}" ${l.id === v ? 'selected' : ''}>${esc(l.name)}${reg ? '' : ' · ' + esc(regCode(l.region_id))}</option>`).join('')}</optgroup>`).join('')}`; };
const teamOpt = v => S.regions.map(r => `<option value="${r.id}" ${r.id === v ? 'selected' : ''}>${esc(r.name)} (${esc(r.code)})</option>`).join('');
const newLoc = async (sel, reg) => { const v = $(sel).value; if (v !== BARU) return v || null; const n = $(sel + '_n').value.trim(); if (n.length < 3) throw new Error('Isi nama proyek / blok baru.'); return run(sb.rpc('location_new', {p_region:+reg, p_name:n})); };
const toggleNew = sel => { const el = $(sel), b = $(sel + '_b'), f = () => { b.style.display = el.value === BARU ? '' : 'none'; }; el.addEventListener('change', f); f(); };

// ---------- WORK ORDER: permintaan lintas divisi, diisi Head of Masterplanning ----------
const refKind = r => !r ? 'memo' : /^email$/i.test(r) ? 'email' : /^wa$/i.test(r) ? 'wa' : 'memo';
window.woForm = async id => {
  let w = {priority:2, requested_date:todayW()}; if (id) w = await run(sb.from('work_orders').select('*').eq('id', id).single());
  if (!id && !S.canWO) return toast('Work Order diisi oleh Head of Masterplanning.', true);
  const k = refKind(w.reference_no), dv = S.div.map(d => d.name); if (w.requesting_division && !dv.includes(w.requesting_division)) dv.push(w.requesting_division);
  form(id ? `Ubah ${w.code}` : 'Work Order baru', [
    {type:'html', html:`<div class="row"><div><label>Diterima dari *</label><select id="wo_sr" ${is('head_geodetic') ? 'disabled' : ''}><option value="masterplanning">Head of Masterplanning</option><option value="divisi_lain" ${w.source === 'divisi_lain' ? 'selected' : ''}>Langsung dari divisi lain</option></select></div>
      <div><label>Divisi peminta *</label><select id="wo_dv" required><option value="">— pilih —</option>${dv.map(d => `<option ${d === w.requesting_division ? 'selected' : ''}>${esc(d)}</option>`).join('')}<option value="${BARU}">＋ Muat baru</option></select><div id="wo_dv_b"><input id="wo_dv_n" placeholder="Nama divisi baru" style="margin-top:6px"></div></div></div>`},
    {type:'html', html:`<div class="row"><div><label>Nama peminta *</label><input id="wo_rq" required value="${esc(w.requester_name || '')}"></div>
      <div><label>No. memo / email / surat *</label><div style="display:flex;gap:6px"><select id="wo_rk" style="flex:0 0 120px">${[['memo','Memo / surat'],['email','Email'],['wa','WA']].map(([a, l]) => `<option value="${a}" ${a === k ? 'selected' : ''}>${l}</option>`).join('')}</select><input id="wo_rn" value="${esc(k === 'memo' ? w.reference_no || '' : '')}" placeholder="No. memo / surat"></div></div></div>`},
    {n:'title', l:'Judul pekerjaan (sesuai permintaan)', v:w.title, req:1}, {n:'description', l:'Uraian pekerjaan', type:'textarea', v:w.description, rows:3},
    {type:'html', html:`<label>Proyek (daftar wilayah kerja) *</label><select id="wo_lc" required>${blokOpt(null, w.location_id)}</select><div id="wo_lc_b" class="row" style="margin-top:6px"><div><input id="wo_lc_n" placeholder="Nama proyek baru"></div><div><select id="wo_lc_r">${teamOpt(S.me.region_id || 1)}</select></div></div>${w.location_text && !w.location_id ? `<div class="muted" style="font-size:11px">Isian lama: ${esc(w.location_text)}</div>` : ''}`},
    {type:'row', items:[{n:'priority', l:'Prioritas', type:'select', req:1, v:w.priority, opts:[[1,'Tinggi'],[2,'Sedang'],[3,'Rendah']]}, {n:'requested_date', l:'Tanggal permintaan', type:'date', v:w.requested_date, req:1}, {n:'due_date', l:'Tenggat', type:'date', v:w.due_date}]},
  ], async d => {
    const dvN = $('#wo_dv').value === BARU ? $('#wo_dv_n').value.trim() : $('#wo_dv').value, rk = $('#wo_rk').value, ref = rk === 'email' ? 'Email' : rk === 'wa' ? 'WA' : $('#wo_rn').value.trim();
    if (!dvN) throw new Error('Isi nama divisi peminta.'); if (!ref) throw new Error('Isi nomor memo / surat, atau pilih Email / WA.');
    const row = {...d, priority:+d.priority, requesting_division:dvN, requester_name:$('#wo_rq').value.trim(), reference_no:ref, source:$('#wo_sr').value, location_id:await newLoc('#wo_lc', $('#wo_lc_r').value)};
    const r = await run((id ? sb.from('work_orders').update(row).eq('id', id) : sb.from('work_orders').insert(row)).select('code').single());
    toast(id ? `${r.code} diperbarui` : `${r.code} tersimpan — Section Head diberi tahu`); await loadMaster(); go(S.page === 'home' ? 'workorders' : S.page);
  });
  toggleNew('#wo_dv'); toggleNew('#wo_lc'); const rk = $('#wo_rk'), rn = $('#wo_rn'), f = () => { rn.style.display = rk.value === 'memo' ? '' : 'none'; }; rk.addEventListener('change', f); f();
};
const _wo50 = PAGES.workorders;
PAGES.workorders = async m => { await _wo50(m);
  m.querySelector('.sub').textContent = 'Permintaan pekerjaan dari Head of Masterplanning dan divisi lain, diterima dan dicatat Section Head. Job diterbitkan dari Work Order; statusnya otomatis "Diproses" saat job pertama terbit.';
  if (!S.canWO) m.querySelectorAll('button[onclick="woForm()"]').forEach(b => b.remove()); };
window.woJob = async id => { const w = await run(sb.from('work_orders').select('*').eq('id', id).single());
  form(`Job dari ${w.code}`, [{type:'html', html:`<div><b>${esc(w.title)}</b><div class="muted">${esc([w.requesting_division, w.requester_name, w.location_text].filter(Boolean).join(' · '))}</div></div>`}, {n:'k', l:'Cara kerja', type:'select', req:1, v:'lapangan', opts:[['lapangan','Diukur di lapangan, lalu otomatis menjadi Job Studio'],['studio','Tanpa pengukuran lapangan, langsung ke Data Processing']]}],
    async d => { setTimeout(() => assignForm(null, {category:d.k, work_order_id:id}), 0); }, 'Lanjut'); };

// ---------- JOB: diterbitkan Section Head ----------
window.assignForm = async (id, pre = {}) => {
  let a = {priority:2, work_date:todayW(), category:'lapangan', team_member_ids:[], ...pre}; if (id) a = await run(sb.from('assignments').select('*').eq('id', id).single());
  const studio = a.category === 'studio', [wos, lv, sc, pe] = await Promise.all([run(sb.from('work_orders').select('id,code,title,location_id,region_id,due_date,priority,description,status').order('code', {ascending:false}).limit(200)), run(sb.from('leaves').select('profile_id,start_date,end_date,kind').gte('end_date', todayW())),
    run(sb.from('location_scope').select('location_id,personnel_id,duty')), run(sb.from('personnel').select('id,profile_id')), muat12()]), lama = id && !a.objek;
  const wo = wos.filter(w => ['baru','diproses'].includes(w.status) || w.id === a.work_order_id), w0 = wos.find(w => w.id === a.work_order_id);
  if (!id && w0) { a.location_id = a.location_id || w0.location_id; a.due_date = a.due_date || w0.due_date; a.priority = w0.priority; a.description = a.description || w0.description; }
  const loc0 = (S.locAll || S.loc).find(l => l.id === a.location_id), reg0 = loc0?.region_id || w0?.region_id || S.projects.find(p => p.id === a.project_id)?.region_id || S.me.region_id || 1;
  const away = u => lv.filter(l => l.profile_id === u).map(l => ` · ${l.kind} ${fmtD(l.start_date)}–${fmtD(l.end_date)}`).join(''), acc = p => pe.find(x => x.id === p)?.profile_id;
  const ppl = roles => S.profiles.filter(u => u.active && roles.includes(u.role)), R = studio ? ['data_processor','surveyor'] : FIELD;
  const pOpt = (reg, sel, multi) => [[true, 'Tim ini'], [false, 'Tim lain']].map(([own, g]) => { const x = ppl(R).filter(u => (u.region_id === reg) === own); return x.length ? `<optgroup label="${g}">${x.map(u => `<option value="${u.id}" ${(multi ? sel.includes(u.id) : u.id === sel) ? 'selected' : ''}>${esc(u.full_name)} — ${esc(ROLE[u.role])}${own ? '' : ' · ' + esc(regCode(u.region_id))}${esc(away(u.id))}</option>`).join('')}</optgroup>` : ''; }).join('');
  form(id ? `Ubah ${a.job_code || 'job'}` : pre.usulan ? `Usulan ${pre.nomor}` : isSH() ? studio ? 'Job tanpa pengukuran lapangan' : 'Job lapangan baru' : studio ? 'Ajukan job tanpa pengukuran lapangan' : 'Ajukan job lapangan', [
    ...(isSH() ? pre.usulan ? [{type:'html', html:`<div class="note"><b>${esc(pre.pengusul)}:</b> ${esc(pre.alasan)}</div>`}] : [] : [{type:'html', html:'<div class="note">Job terbit setelah disetujui Section Head. Sampai saat itu PIC belum melihatnya.</div>'}, {n:'alasan', l:'Dasar pekerjaan', req:1, v:pre.alasan, hint:'mis. permintaan Pak Andi (PE) lewat WA, 4 Januari'}]),
    {n:'work_order_id', l:'Work Order (bila ada)', type:'select', v:a.work_order_id, opts:wo.map(w => [w.id, `${w.code} — ${w.title}`])},
    {type:'html', html:`<div class="row"><div><label>Tim *</label><select id="jb_r" required>${teamOpt(reg0)}</select></div><div><label>Blok / proyek di wilayah kerja tim *</label><select id="jb_l" ${id && !a.location_id ? '' : 'required'}></select><div id="jb_l_b"><input id="jb_l_n" placeholder="Nama blok / proyek baru" style="margin-top:6px"></div></div></div>`},
    {type:'html', html:pilih12({...a, bagian:a.bagian || (lama ? a.object_name : '')}, 'w')},
    ...(studio ? [] : [{type:'html', html:`<div id="jb_tg" class="row"><div><label for="jb_tt">Estimasi jumlah titik (opsional)</label><input id="jb_tt" type="number" min="0" step="1" inputmode="numeric" value="${esc(a.target_points ?? '')}"></div><div><label for="jb_ta">Estimasi luas area, ha (opsional)</label><input id="jb_ta" type="number" min="0" step="0.01" inputmode="decimal" value="${esc(a.target_area_ha ?? '')}"></div></div>`}]),
    {type:'html', html:`<div class="row"><div><label>${studio ? 'PIC (Data Processing atau Surveyor)' : 'PIC Surveyor'} *</label><select id="jb_p" required></select></div><div><label>${studio ? 'Anggota lain (opsional)' : 'Asisten / anggota tim (Ctrl+klik untuk banyak)'}</label><select id="jb_t" multiple size="4"></select></div></div><div class="muted" style="font-size:11.5px">${isSH() ? 'PIC dan asisten menerima notifikasi di aplikasi Android begitu job terbit.' : 'PIC dan asisten baru diberi tahu setelah Section Head menyetujui.'}</div>`},
    {n:'description', l:studio ? 'Instruksi pengolahan / keluaran yang diminta' : 'Instruksi lapangan', type:'textarea', rows:2, v:a.description},
    {type:'row', items:[{n:'work_date', l:'Tanggal mulai', type:'date', v:a.work_date, req:1}, {n:'due_date', l:'Tenggat', type:'date', v:a.due_date, req:1}, {n:'priority', l:'Prioritas', type:'select', req:1, v:a.priority, opts:[[1,'Tinggi'],[2,'Sedang'],[3,'Rendah']]}]},
    {type:'html', html:'<div id="jb_pv" style="background:var(--chip);border-radius:8px;padding:10px 12px;margin-top:10px;font-size:12.5px"></div>'},
    ...(id ? [{n:'status', l:'Status', type:'select', req:1, v:a.status, opts:['planned','in_progress','submitted','returned','approved','cancelled'].map(s => [s, STAT[s][0]])}] : [])
  ], async d => {
    if (d.due_date < d.work_date) throw new Error('Tenggat tidak boleh sebelum tanggal mulai.');
    const row = {...d}, tt = +$('#jb_tt')?.value || 0, ta = +$('#jb_ta')?.value || 0, pic = $('#jb_p').value;
    const ops = await simpan12(), l = await newLoc('#jb_l', $('#jb_r').value);
    Object.assign(row, {...ops, ...(studio ? {} : tambahan13()), category:a.category, priority:+d.priority, location_id:l, location_text:null, assigned_to:pic, team_member_ids:[...$('#jb_t').selectedOptions].map(o => o.value).filter(x => x !== pic), target_area_ha:ta || null, target_points:Math.round(tt) || null});
    if (!l) { delete row.location_id; row.location_text = a.location_text; }
    if (!id && (pre.usulan || !isSH())) return simpan21(pre, row);
    const jid = id || uid(); await run(id ? sb.from('assignments').update(row).eq('id', id) : sb.from('assignments').insert({id:jid, title:nm12('object', ops.objek) || 'Job', ...row})); const r = await run(sb.from('assignments').select('job_code').eq('id', jid).single());
    toast(id ? `${r.job_code} diperbarui` : `${r.job_code} terbit — ${studio ? 'Data Processing' : 'Surveyor dan asisten'} diberi tahu`); await loadMaster(); go(['workorders','home','board','datakerja'].includes(S.page) ? S.page : 'assignments'); if (!id && !studio) setTimeout(() => lengkapi13(jid), 300);
  }, id ? 'Simpan' : !isSH() ? 'Ajukan ke Section Head' : pre.usulan ? 'Setujui dan terbitkan' : 'Terbitkan job');
  const reg = () => +$('#jb_r').value, L = $('#jb_l'), D = $('#f_due_date'), W = $('#f_work_date'), P = $('#jb_p'), T = $('#jb_t'), WO = $('#f_work_order_id'); let due = !!D.value;
  const fill = v => { L.innerHTML = blokOpt(reg(), v); P.innerHTML = `<option value="">— pilih —</option>` + pOpt(reg(), a.assigned_to); T.innerHTML = pOpt(reg(), a.team_member_ids || [], true); L.dispatchEvent(new Event('change')); };
  const upd = () => { const t = jtOf(studio ? 'olah_data' : aturan12()), l = (S.locAll || S.loc).find(x => x.id === L.value), nmL = L.value === BARU ? $('#jb_l_n').value.trim() || 'Blok baru' : l?.name;
    if (!due && W.value && t.key) D.value = addDays(W.value, t.default_days);
    const p = lihat12(regCode(reg()), nmL, l ? l.code : L.value === BARU ? 'BARU' : 'PROYEK', kodeTgl(W.value)); $('#jb_pv').innerHTML = `<b>${esc(p.judul)}</b><div class="muted">Kode job: <span class="mono">${esc(p.kode)}-<i>urut</i></span> · Kode proyek: <span class="mono">${esc(regCode(reg()))}-${l && l.status === 'baku' ? esc(l.code) : 'LINTAS'}</span> (otomatis dari blok)</div>${studio ? '' : '<div class="muted">Job Studio: otomatis memakai kode, klasifikasi, type dan object yang sama setelah data dikirim.</div>'}${t.data_required ? `<div class="muted">Data yang dikirim: ${esc(t.data_required)}</div>` : ''}${t.output ? `<div class="muted">Hasil akhir: ${esc(t.output)}</div>` : ''}`; };
  toggleNew('#jb_l'); D.addEventListener('change', () => { due = true; });
  L.addEventListener('change', () => { if (id || !L.value || L.value === BARU) return upd(); const m = sc.filter(s => s.location_id === L.value), pic = m.filter(s => s.duty === (studio ? 'dp' : 'pic')).map(s => acc(s.personnel_id)).find(x => x && [...P.options].some(o => o.value === x));
    if (pic) P.value = pic; if (!studio) { const as = m.filter(s => s.duty === 'asisten').map(s => acc(s.personnel_id)); [...T.options].forEach(o => { o.selected = as.includes(o.value); }); } upd(); });
  $('#jb_r').addEventListener('change', () => { fill(null); upd(); }); [W, $('#jb_l_n')].forEach(e => e.addEventListener('input', upd)); pasang12(upd);
  WO.addEventListener('change', () => { const w = wos.find(x => x.id === WO.value); if (!w || id) return; if (w.region_id) $('#jb_r').value = w.region_id; fill(w.location_id); if (w.due_date) { D.value = w.due_date; due = true; } if (!$('#f_description').value) $('#f_description').value = w.description || ''; upd(); });
  fill(a.location_id || null); upd();
};

// ---------- KAMUS KODE (MPD-SVY-STD-01) ----------
const SURF = {spot:['Titik surface','good'], breakline:['Breakline','info'], none:['Hanya digambar','']}, GEO = {point:'Titik', line:'Garis', polygon:'Poligon'};
const CTRL = [['b','Mulai garis','sa1 b'],['e','Akhiri garis','sa1 e'],['c','Tutup poligon ke titik awal','bg1 c'],['a','Mulai busur','tj2 a'],['ae','Akhiri busur','tj2 ae'],['n','Titik tidak disambung ke garis','sa1 n']];
const ATTR = [['nm=','Nama / ID (BM, GCP, unit, kavling)','nm=BM-PS-01'],['jns=','Jenis / material','jns=beton'],['d=','Diameter (m)','d=0.35'],['t=','Tinggi pohon / objek (m)','t=12'],['tg=','Tinggi struktur (m)','tg=2.5'],['lbr=','Lebar (m)','lbr=7'],['kd=','Kedalaman dari muka tanah (m)','kd=0.8'],['inv=','Invert terukur langsung (m)','inv=24.315'],['ha=','Tinggi antena (m)','ha=1.802'],['no=','Nomor objek (tiang, tower, foto)','no=T45'],['ref=','Referensi titik / segmen / STA desain','ref=STA0+250'],['lt=','Jumlah lantai','lt=2'],['fn=','Fungsi bangunan','fn=ruko']];
PAGES.dictionary = async m => {
  const F = S._dk || {k:'', q:''}, kat = [...new Set(S.dict.map(d => d.feature_class))], ql = F.q.toLowerCase(), rows = S.dict.filter(d => (!F.k || d.feature_class === F.k) && (!ql || [d.code, d.description, d.cad_layer].join(' ').toLowerCase().includes(ql))), ed = isSH() || isDP();
  m.innerHTML = `<h1>Kamus Kode Titik</h1><div class="sub">Standar MPD-SVY-STD-01 (Lampiran L-1 Manual SOP MPD-SVY-MAN-01 Rev. 07). ${S.dict.filter(d => d.active).length} kode (termasuk ${S.dict.filter(d => d.active && d.standard !== 'MPD-SVY-STD-01').map(d => d.code).join(', ') || 'tanpa tambahan'} sebagai tambahan LGIP) ditambah awalan <span class="mono">ab-</span> untuk hasil konstruksi. Dipakai controller GNSS, QA/QC, pembentukan surface dan layer Civil 3D.</div>
   <div class="toolbar"><button onclick="dictXlsx()">Unduh Excel</button><button class="ghost" onclick="dictCsv()">Unduh CSV untuk controller</button>${ed ? `<button class="ghost" onclick="dictForm()">+ Kode</button><button class="ghost" onclick="aliasForm()">+ Kode setara</button>` : ''}<input placeholder="Cari kode atau nama" value="${esc(F.q)}" onchange="S._dk={...(S._dk||{k:''}),q:this.value};go('dictionary')" style="width:200px"></div>
   <div class="card"><h2 style="margin-top:0">Coba satu kode</h2><div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center"><input id="kt_i" class="mono" placeholder="mis. sa1 b lbr=0.6" style="width:240px" onkeydown="if(event.key==='Enter')kodeCek()"><button class="sm" onclick="kodeCek()">Periksa</button><span id="kt_o"></span></div>
     <details style="margin-top:12px"><summary style="cursor:pointer;font-weight:600">Aturan penulisan: [kode][no. garis] [kontrol] [atribut]</summary><div class="muted" style="margin:8px 0">Huruf kecil, tanpa spasi di dalam kode. Nomor garis membedakan garis sejenis yang berdampingan; titik tunggal tidak memakai nomor. Hasil konstruksi memakai awalan <span class="mono">ab-</span>, mis. <span class="mono">ab-sb1 b</span>.</div>
     <div class="kbox">${[...CTRL, ...ATTR].map(([a, b, c]) => `<div><b class="mono">${a}</b> ${b}<div class="muted mono" style="font-size:11.5px">${c}</div></div>`).join('')}</div></details></div>
   <div class="kat">${[['', 'Semua'], ...kat.map(k => [k, k])].map(([k, l]) => `<button class="${F.k === k ? '' : 'ghost'}" onclick="S._dk={...(S._dk||{q:''}),k:'${esc(k)}'};go('dictionary')">${esc(l)}</button>`).join('')}</div>
   ${kat.filter(k => rows.some(r => r.feature_class === k)).map(k => `<div class="card" style="overflow-x:auto"><h2 style="margin-top:0">${esc(k)}</h2>${table(rows.filter(r => r.feature_class === k), [{l:'Kode', f:r => `<b class="mono">${esc(r.code)}</b>${r.active ? '' : ' ' + tag('Nonaktif', 'warn')}${r.standard ? '' : ' ' + tag('Tambahan', 'serious')}`}, {l:'Objek', k:'description'}, {l:'Geometri', f:r => GEO[r.geom_type]}, {l:'Surface', f:r => tag(...SURF[r.surface])}, {l:'Layer CAD', f:r => `<span class="mono">${esc(r.cad_layer || '—')}</span>`}, {l:'Atribut', f:r => esc(r.attrs || '—')}, {l:'Contoh', f:r => `<span class="mono">${esc(r.example || '')}</span>`}, ...(ed ? [{l:'', f:r => `<button class="sm ghost" onclick="dictForm('${esc(r.code)}')">Edit</button>`}] : [])])}</div>`).join('') || '<div class="card muted">Tidak ada kode yang cocok.</div>'}
   <div class="card"><h2 style="margin-top:0">Kode setara</h2><div class="muted" style="font-size:12.5px">Kebiasaan lama di lapangan yang otomatis dibaca sebagai kode standar.</div>${table(S.alias, [{l:'Di lapangan', f:r => `<b class="mono">${esc(r.alias)}</b>`}, {l:'Dibaca sebagai', f:r => `<b class="mono">${esc(r.code)}</b> ${esc(S.dict.find(d => d.code === r.code)?.description || '')}${Object.keys(r.attrs || {}).length ? ` <span class="mono muted">${Object.entries(r.attrs).map(([a, b]) => esc(`${a}=${b}`)).join(' ')}</span>` : ''}`}])}</div>`;
};
window.kodeCek = async () => { const t = $('#kt_i').value, r = (await run(sb.rpc('parse_point_code', {p_text:t})))[0], d = r && S.dict.find(x => x.code === (r.code || '').replace(/^ab-/, ''));
  $('#kt_o').innerHTML = !r?.code ? '' : !r.known ? `${tag('Di luar standar', 'crit')} akan ditandai QA/QC` : `${tag('Sesuai standar', 'good')} <b class="mono">${esc(r.code)}</b> ${esc(d?.description || '')}${r.line_no != null ? ` · garis ${r.line_no}` : ''}${r.ctrl ? ` · ${r.ctrl.split(' ').map(c => esc((CTRL.find(x => x[0] === c) || [])[1] || c)).join(', ')}` : ''}${Object.keys(r.attrs || {}).length ? ' · ' + Object.entries(r.attrs).map(([a, b]) => esc(`${a}=${b}`)).join(', ') : ''}`; };
window.dictForm = code => { const d = S.dict.find(x => x.code === code) || {active:true, surface:'none', geom_type:'point'}, kat = [...new Set(S.dict.map(x => x.feature_class))];
  form(code ? `Ubah kode ${code}` : 'Kode baru', [{type:'html', html:'<div class="muted" style="font-size:12.5px">Menurut SOP, kode di luar daftar diajukan dulu dan disetujui Section Head.</div>'},
    {type:'row', items:[{n:'code', l:'Kode (huruf kecil)', v:d.code, req:1}, {n:'geom_type', l:'Geometri', type:'select', req:1, v:d.geom_type, opts:Object.entries(GEO)}, {n:'surface', l:'Masuk surface', type:'select', req:1, v:d.surface, opts:Object.entries(SURF).map(([k, v]) => [k, v[0]])}]}, {n:'description', l:'Objek', v:d.description, req:1},
    {type:'row', items:[{n:'feature_class', l:'Kategori', type:'select', req:1, v:d.feature_class, opts:kat}, {n:'cad_layer', l:'Layer CAD', v:d.cad_layer, req:1}]}, {type:'row', items:[{n:'attrs', l:'Atribut', v:d.attrs}, {n:'example', l:'Contoh', v:d.example}]}, {n:'active', l:'Aktif', type:'checkbox', v:d.active}, ...crField()],
    async x => { x.code = x.code.trim().toLowerCase(); if (!/^[a-z]{1,8}$/.test(x.code)) throw new Error('Kode hanya huruf kecil, tanpa angka dan spasi.'); await saveData('survey_code_dictionary', code || null, x); await loadMaster(); go('dictionary'); }); };
window.dictCsv = () => { const a = document.createElement('a'), qt = s => `"${String(s ?? '').replace(/"/g, '""')}"`; a.href = URL.createObjectURL(new Blob(['kode,deskripsi,geometri,layer\r\n' + S.dict.filter(d => d.active).map(d => [d.code, d.description, GEO[d.geom_type], d.cad_layer].map(qt).join(',')).join('\r\n')], {type:'text/csv'})); a.download = 'Kode_Titik_MPD-SVY-STD-01.csv'; a.click(); };
window.dictXlsx = async () => { await xlsxLib(); const X = XLSX, wb = X.utils.book_new(), D = S.dict.filter(d => d.active), add = (n, rows, w) => { const s = X.utils.aoa_to_sheet(rows); s['!cols'] = w.map(wch => ({wch})); X.utils.book_append_sheet(wb, s, n); };
  add('Kode', [['No','Kode','Objek','Kategori','Geometri','Masuk surface','Layer CAD','Atribut','Contoh'], ...D.map((d, i) => [i + 1, d.code, d.description, d.feature_class, GEO[d.geom_type], SURF[d.surface][0], d.cad_layer, d.attrs || '', d.example || ''])], [5,8,44,26,10,15,20,30,30]);
  add('Kunci Civil 3D', [['Pola kode','Layer','Layer as-built (awalan ab-)'], ...D.map(d => [d.code + '*', d.cad_layer, 'V-ASB-' + d.cad_layer.replace(/^V-/, '')])], [12,22,30]); add('Kontrol dan atribut', [['Penulisan','Arti','Contoh'], ...CTRL, ...ATTR], [12,42,20]);
  add('Kode setara', [['Di lapangan','Dibaca sebagai'], ...S.alias.map(a => [a.alias, a.code])], [16,16]); X.writeFile(wb, 'Kode_Titik_MPD-SVY-STD-01.xlsx'); };
window.processForm = fid => form('Buat versi hasil olah', [{type:'html', html:'<p class="muted" style="font-size:12.5px">Berkas mentah tetap utuh. Kode titik dirapikan ke standar MPD-SVY-STD-01.</p>'}, {n:'dup', l:'Buang duplikat identik (no, E, N, Z, kode sama)', type:'checkbox', v:true}, {n:'mis', l:'Buang titik tanpa koordinat', type:'checkbox', v:false},
  {n:'map', l:'Ganti kode di berkas ini (satu per baris: kode lama = kode standar)', type:'textarea', rows:3, hint:'mis. plank = tug'}, {n:'z', l:'Koreksi elevasi konstan (m)', type:'number', step:'0.001', v:0, hint:'Hanya untuk koreksi konstan yang terdokumentasi.'}],
  async d => { const cm = {}; for (const b of (d.map || '').split('\n').map(x => x.trim()).filter(Boolean)) { const [x, y] = b.split('=').map(z => z.trim()); if (!y || !S.dict.some(k => k.code === y.toLowerCase().replace(/^ab-/, ''))) throw new Error(`"${b}" — kode tujuan tidak ada di standar.`); cm[x.toUpperCase()] = y.toLowerCase(); }
    await run(sb.rpc('create_processed_version', {p_raw_file:fid, p_opts:{uppercase_code:false, drop_exact_duplicates:d.dup, drop_missing_coord:d.mis, code_map:cm, z_offset:+d.z || 0}})); toast('Versi hasil olah dibuat'); go('repo'); }, 'Proses');

// ---------- formulir terrain mengikuti SOP; klasifikasi memuat satuan target ----------
new MutationObserver(() => { const x = $('#f_exclude_codes'); if (x && x.value === 'PHN,TL,BGN') { x.value = ''; const h = x.parentElement.querySelector('.muted'); if (h) h.textContent = 'Biasanya kosong: titik tanah dan breakline dipilih otomatis menurut MPD-SVY-STD-01; pohon, tiang, bangunan dan titik kontrol tidak ikut.'; } }).observe($('#modalBox'), {childList:true});
window.jtEdit = k => { const t = jtOf(k); form(`Ubah klasifikasi ${t.short}`, [{n:'name', l:'Jenis job', v:t.name, req:1}, {type:'row', items:[{n:'default_days', l:'Lama kerja bawaan (hari)', type:'number', v:t.default_days, req:1}, {n:'target_unit', l:'Satuan target', type:'select', v:t.target_unit, opts:[['ha','Luasan (ha)'],['titik','Jumlah titik']]}, sowField(t.sow_code)]}, {n:'data_required', l:'Data yang harus dikirim', v:t.data_required}, {n:'output', l:'Hasil akhir', v:t.output}, ...(t.category === 'lapangan' ? [{n:'kerapatan_m', l:'Kerapatan titik (m)', type:'number', step:'0.5', v:t.kerapatan_m ?? '', hint:'Jarak grid titik, misalnya 10. Bagian yang lebih renggang ditandai celah data di HP. Boleh kosong.'}] : []),
  {n:'needs_data', l:'Wajib kirim data & laporan olah sebelum selesai', type:'checkbox', v:t.needs_data}, {n:'active', l:'Aktif', type:'checkbox', v:t.active}], async d => { await run(sb.from('ref_job_type').update({...d, default_days:+d.default_days, ...('kerapatan_m' in d ? {kerapatan_m:d.kerapatan_m === '' || d.kerapatan_m == null ? null : +d.kerapatan_m} : {})}).eq('key', k)); await loadMaster(); toast('Klasifikasi diperbarui'); go('reference'); }); };
const _ref50 = PAGES.reference;
PAGES.reference = async m => { await _ref50(m); m.querySelector('.sub').insertAdjacentHTML('afterend', `<div class="card"><h2 style="margin-top:0">Kode proyek</h2><div>Dibuat otomatis: <b class="mono">TIM-BLOK</b>, mis. <span class="mono">LKC-CRESTWD</span> untuk Crestwood. Kode muncul saat job atau Work Order pertama pada blok itu. Pekerjaan yang mencakup beberapa blok, atau blok yang belum diperiksa, masuk <span class="mono">TIM-LINTAS</span>.</div></div>
  ${isSH() ? `<div class="card" id="iz21"></div>` : ''}`);
  [...m.querySelectorAll('td')].forEach(td => { if (/^LKC-CRESTWD-STK-/.test(td.textContent)) td.parentElement.insertAdjacentHTML('beforebegin', '<tr><td><b>Kode proyek</b></td><td><span class="mono">LKC-CRESTWD</span></td><td>Tim – Kode blok wilayah kerja</td></tr>'); }); };

// ---------- notifikasi ----------
const bell = async () => { const w = $('header .who') || $('header'); if (!$('#bell')) w.insertAdjacentHTML('afterend', '<button id="bell" class="bell" onclick="bellOpen()">Notifikasi</button>');
  const {data} = await sb.from('notifications').select('*').order('created_at', {ascending:false}).limit(40); S.nt = data || []; const n = S.nt.filter(x => !x.read_at).length; $('#bell').innerHTML = `Notifikasi${n ? `<b>${n}</b>` : ''}`; };
window.bellOpen = async () => { await bell(); $('#modalBox').innerHTML = `<h1>Notifikasi</h1>${S.nt.map(n => `<div class="nt ${n.read_at ? '' : 'new'}" onclick="closeModal();${n.assignment_id ? `jobCardOpen('${n.assignment_id}')` : /^versi/.test(n.kind) ? `go('${isSH() ? 'sistem' : 'home'}')` : /^(usul_|izin_job)/.test(n.kind) ? `go('${isSH() ? 'approvals' : 'board'}')` : "go('workorders')"}"><b>${esc(n.title)}</b><div>${esc(n.body || '')}</div><div class="muted" style="font-size:12px">${fmtDT(n.created_at)}</div></div>`).join('') || '<div class="muted">Belum ada notifikasi.</div>'}<div style="text-align:right;margin-top:12px"><button onclick="closeModal()">Tutup</button></div>`; $('#modal').style.display = 'flex';
  if (S.nt.some(x => !x.read_at)) { await sb.from('notifications').update({read_at:new Date().toISOString()}).is('read_at', null); bell(); } };
const _rt50 = setupRealtime;
setupRealtime = function () { _rt50(); bell(); if (S.rt5) sb.removeChannel(S.rt5);
  S.rt5 = sb.channel('lgip-v050').on('postgres_changes', {event:'INSERT', schema:'public', table:'notifications', filter:`user_id=eq.${S.me.id}`}, p => { toast(`${p.new.title}${p.new.body ? ' — ' + p.new.body : ''}`); bell(); }).subscribe(); };
