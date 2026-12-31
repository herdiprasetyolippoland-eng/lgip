// =====================================================================
// LINTANG Android v0.5.2 — wilayah kerja, notifikasi job, Work Order Head of Masterplanning, job oleh Section Head, kamus kode titik
// =====================================================================
const BARU = '__baru', UNIT = {ha:'Target luasan (ha)', titik:'Target jumlah titik'}, isHead = () => F.me?.role === 'head_geodetic';
const kodeObjek = v => { const f = String(v || '').toUpperCase().replace(/\bKAVLING\b/g, 'KAV').replace(/\bBLOK\b/g, 'BLK').replace(/[^A-Z0-9]+/g, ' ').trim(), a = f.replace(/ /g, ''); if (a && a.length <= 12) return a;
  let o = ''; for (let w of f.split(' ')) { if (!/\d/.test(w)) w = w.slice(0, 5); if (o && (o + w).length > 12) break; o += w.slice(0, 12); } return o || 'UMUM'; };   // sama dengan job_object_code() di database
const kodeTgl = d => String(d || '').slice(2, 10).replace(/-/g, '');
document.head.insertAdjacentHTML('beforeend', `<style>
 body:not(.usul) button[onclick*="newJob"],body:not(.usul) .usulan{display:none!important}
 .bell{width:auto;min-height:40px;padding:4px 12px;font-size:14px;background:#fff;color:var(--ink);border:2px solid #C9D0D9;border-radius:10px;margin-left:8px} .bell b{background:var(--crit);color:#fff;border-radius:10px;padding:1px 8px;margin-left:6px}
 .nt{padding:12px 0;border-bottom:1px solid #E3E7EC} .nt.new{border-left:6px solid var(--amber);padding-left:12px}
</style>`);

// ---------- data rujukan (tersimpan di HP) ----------
const _ref50 = loadRef;
loadRef = async function () {
  await _ref50();
  if (navigator.onLine && F.me) { const [l, d, s, k, w] = await Promise.all([sb.from('ref_location').select('id,region_id,code,name,kind,status,area_code,sort,active,lat,lon,utm_epsg').order('sort'), sb.from('ref_division').select('*').eq('active', true).order('sort').order('name'), sb.from('app_setting').select('*'),
      sb.from('survey_code_dictionary').select('code,description,feature_class,geom_type,surface,attrs,example,sort').eq('active', true).order('sort'), sb.rpc('wo_can_create')]);
    if (l.data) await cacheSet('loc', F.loc = l.data); if (d.data) F.div = d.data; if (s.data) await cacheSet('setting', s.data); if (k.data?.length) await cacheSet('kode', k.data); F.canWO = w.data === true; }
  F.set = Object.fromEntries((await cacheGet('setting') || []).map(x => [x.key, x.value])); document.body.classList.toggle('usul', F.set.usulan_job === true);
};
const _new50 = window.newJob;
window.newJob = async (...a) => { await loadRef(); if (F.set.usulan_job !== true) return toast('Job diterbitkan oleh Section Head. Hubungi Section Head untuk pekerjaan baru.', true); return _new50(...a); };
const regL = id => F.regions?.find(r => r.id === id) || {}, blokOf = reg => (F.loc || []).filter(l => l.active !== false && (!reg || l.region_id === reg));
const grp = l => l.kind === 'umum' ? 'Lintas blok' : l.status === 'usulan' ? 'Usulan (belum diperiksa)' : (F.scope?.blok || []).find(b => b.id === l.id)?.area || 'Lainnya';
const blokO = (reg, v) => { const L = blokOf(reg), G = [...new Set(L.map(grp))].sort((a, b) => /^(Lintas|Usulan|Lainnya)/.test(a) - /^(Lintas|Usulan|Lainnya)/.test(b)); return `<option value="">— pilih —</option><option value="${BARU}">＋ Muat baru (belum ada di daftar)</option>${G.map(g => `<optgroup label="${esc(g)}">${L.filter(l => grp(l) === g).map(l => `<option value="${l.id}" ${l.id === v ? 'selected' : ''}>${esc(l.name)}${reg ? '' : ' · ' + esc(regL(l.region_id).code || '')}</option>`).join('')}</optgroup>`).join('')}`; };
const regO = v => F.regions.map(r => `<option value="${r.id}" ${r.id === v ? 'selected' : ''}>${esc(r.name)} (${esc(r.code)})</option>`).join('');
const tgl = (id, box) => { const e = $(id), f = () => { $(box).style.display = e.value === BARU ? 'block' : 'none'; }; e.addEventListener('change', f); f(); };
const locNew = async (sel, nm, reg) => { const v = $(sel).value; if (v !== BARU) return v || null; const n = $(nm).value.trim(); if (n.length < 3) throw new Error('Isi nama proyek / blok baru'); const {data, error} = await sb.rpc('location_new', {p_region:+reg, p_name:n}); if (error) throw error; return data; };
const LV = () => isHead() ? 'wohead' : 'wo';

// ---------- WORK ORDER (Head of Masterplanning) ----------
window.woForm = async () => {
  if (needNet()) return; await loadUsers(); await loadRef(); if (!F.canWO) return toast('Work Order diisi oleh Head of Masterplanning', true);
  $('#app').innerHTML = card(`<h2>Work Order baru</h2><form id="wf"><label>Diterima dari *</label><select id="w_sr" ${isHead() ? 'disabled' : ''}><option value="masterplanning">Head of Masterplanning</option><option value="divisi_lain">Langsung dari divisi lain</option></select>
    <label>Divisi peminta *</label><select id="w_dv" required><option value="">— pilih —</option>${(F.div || []).map(d => `<option>${esc(d.name)}</option>`).join('')}<option value="${BARU}">＋ Muat baru</option></select><div class="newbox" id="w_dvb"><label>Nama divisi *</label><input id="w_dvn"></div>
    <label>Nama peminta *</label><input id="w_rq" required>
    <label>No. memo / email / surat *</label><div class="row"><select id="w_rk"><option value="memo">Memo / surat</option><option value="Email">Email</option><option value="WA">WA</option></select><input id="w_rn" placeholder="No. memo / surat"></div>
    <label>Judul pekerjaan *</label><input id="w_t" required placeholder="sesuai permintaan"><label>Uraian pekerjaan</label><textarea id="w_d" rows="3"></textarea>
    <label>Proyek (daftar wilayah kerja) *</label><select id="w_l" required>${blokO()}</select><div class="newbox" id="w_lb"><label>Nama proyek baru *</label><input id="w_ln"><label>Tim</label><select id="w_lr">${regO(F.me.region_id || 1)}</select></div>
    <div class="row"><div><label>Urgensi permintaan</label><select id="w_p"><option value="1">Tinggi</option><option value="2" selected>Sedang</option><option value="3">Rendah</option></select></div><div><label>Tenggat</label><input type="date" id="w_due"></div></div>
    <button type="submit" class="y" style="margin-top:14px">Simpan Work Order</button>${back(LV())}</form>`);
  tgl('#w_dv', '#w_dvb'); tgl('#w_l', '#w_lb'); $('#w_rk').onchange = () => { $('#w_rn').style.display = $('#w_rk').value === 'memo' ? '' : 'none'; };
  $('#wf').onsubmit = async e => { e.preventDefault(); const b = e.submitter; if (b) b.disabled = true; try {
    const dv = $('#w_dv').value === BARU ? $('#w_dvn').value.trim() : $('#w_dv').value, rf = $('#w_rk').value === 'memo' ? $('#w_rn').value.trim() : $('#w_rk').value; if (!dv) throw new Error('Isi nama divisi'); if (!rf) throw new Error('Isi nomor memo / surat, atau pilih Email / WA');
    const {data, error} = await sb.from('work_orders').insert({source:$('#w_sr').value, requesting_division:dv, requester_name:$('#w_rq').value.trim(), reference_no:rf, title:$('#w_t').value.trim(), description:$('#w_d').value.trim() || null, location_id:await locNew('#w_l', '#w_ln', $('#w_lr').value), priority:+$('#w_p').value, due_date:$('#w_due').value || null}).select('code').single();
    if (error) throw error; toast(`${data.code} tersimpan`); show(LV()); } catch (x) { toast(x.message, true); } finally { if (b) b.disabled = false; } };
};
VIEWS.wohead = async () => { if (needNet()) return; await loadRef(); const w = await q(sb.from('v_work_orders').select('*').order('created_at', {ascending:false}).limit(60)), W = {baru:['Baru','warn'], diproses:['Diproses',''], selesai:['Selesai','ok'], ditolak:['Ditolak','bad']};
  $('#app').innerHTML = (F.canWO ? '<button class="y" style="margin-bottom:12px" onclick="woForm()">＋ Work Order</button>' : '') + (w.map(x => card(`<span class="tag code">${esc(x.code)}</span><span class="tag ${W[x.status]?.[1] || ''}">${W[x.status]?.[0] || esc(x.status)}</span><div style="font-weight:700;margin-top:6px">${esc(x.title)}</div><div class="muted">${esc([x.requesting_division, x.requester_name, x.location_text].filter(Boolean).join(' · '))}</div><div class="muted">${x.jobs ? `${x.jobs} job · progres ${nf(x.progress_pct)}%${x.pic_names ? ' · ' + esc(x.pic_names) : ''}` : 'Menunggu Section Head menerbitkan job'}</div>`)).join('') || none('Belum ada Work Order.')); };
const _wo50 = VIEWS.wo; VIEWS.wo = async () => { await loadRef(); await _wo50(); if (!F.canWO) document.querySelectorAll('#app button[onclick="woForm()"]').forEach(b => b.remove()); document.querySelectorAll('#app button[onclick^="jobForm(\'"]').forEach(b => { b.textContent = 'Buat job dari WO'; }); };
const _shh = VIEWS.shhome; VIEWS.shhome = async () => { await _shh(); if (!F.canWO) document.querySelectorAll('#app button[onclick="woForm()"]').forEach(b => { b.textContent = '+ Job lapangan'; b.setAttribute('onclick', "jobForm(null,'lapangan')"); }); };

// ---------- JOB (Section Head) ----------
window.jobForm = async (woId, cat) => {
  if (needNet()) return; await loadUsers(); await loadRef(); await muat12(); const K = await wkData(), wos = F.shWos || (F.shWos = await q(sb.from('v_work_orders').select('*').in('status', ['baru','diproses']).order('created_at', {ascending:false}))), w = wos.find(x => x.id === woId) || {};
  if (!cat) { $('#app').innerHTML = card(`<h2>Job dari ${esc(w.code || 'Work Order')}</h2><div style="font-weight:600">${esc(w.title || '')}</div><div class="pick" style="margin-top:12px"><button onclick="jobForm('${woId}','lapangan')">Diukur di lapangan<small>lalu otomatis menjadi Job Studio</small></button><button onclick="jobForm('${woId}','studio')">Tanpa pengukuran lapangan<small>langsung ke Data Processing</small></button></div>${back('wo')}`); return; }
  const st = cat === 'studio', roles = catRoles(cat);
  const us = window.usul21?.() || null, sh = group() === 'sh', kmb = back(sh ? 'wo' : 'usulan');
  $('#app').innerHTML = card(`<h2>${sh ? st ? 'Job tanpa pengukuran lapangan' : 'Job lapangan baru' : us ? `Ubah ${esc(us.nomor)}` : st ? 'Ajukan job tanpa pengukuran lapangan' : 'Ajukan job lapangan'}</h2>${sh ? '' : '<div class="muted" style="margin-bottom:8px">Job terbit setelah disetujui Section Head. Sampai saat itu PIC belum melihatnya.</div>'}<form id="jbf">${sh ? '' : `<label for="b_al">Dasar pekerjaan *</label><input id="b_al" required minlength="5" value="${esc(us?.alasan || '')}" placeholder="mis. permintaan Pak Andi (PE), 4 Januari">`}<label>Work Order (bila ada)</label><select id="b_w"><option value="">— tanpa Work Order —</option>${wos.map(x => `<option value="${x.id}" ${x.id === w.id ? 'selected' : ''}>${esc(x.code)} — ${esc(x.title)}</option>`).join('')}</select>
    <label>Tim *</label><select id="b_r">${regO(w.region_id || F.me.region_id || 1)}</select><label>Blok / proyek *</label><select id="b_l" required></select><div class="newbox" id="b_lb"><label>Nama blok / proyek baru *</label><input id="b_ln"></div>
    ${pilih12()}
    ${st ? '' : '<div id="b_tg" class="row"><div><label for="b_tt">Estimasi titik (opsional)</label><input id="b_tt" type="number" inputmode="numeric" min="0" step="1"></div><div><label for="b_ta">Estimasi luas, ha (opsional)</label><input id="b_ta" type="number" inputmode="decimal" min="0" step="0.01"></div></div>'}
    <label>${st ? 'PIC (Data Processing atau Surveyor)' : 'PIC Surveyor'} *</label><select id="b_pic" required></select><label>${st ? 'Anggota lain (opsional)' : 'Asisten / anggota tim'}</label><div id="b_tm"></div>
    <div class="row"><div><label>Mulai</label><input type="date" id="b_wd" value="${today()}" required></div><div><label>Tenggat *</label><input type="date" id="b_dd" required></div></div><label>Instruksi</label><textarea id="b_d" rows="2"></textarea>
    <div class="card soft" id="b_pv" style="margin:12px 0 0"></div><button type="submit" class="y" style="margin-top:14px">${sh ? 'Terbitkan job' : 'Ajukan ke Section Head'}</button>${kmb}</form>`);
  let due = false; const reg = () => +$('#b_r').value, acc = id => K.p.find(p => p.id === id)?.profile_id, U = r => F.userList.filter(u => roles.includes(u.role)).sort((a, b) => (b.region_id === r) - (a.region_id === r));
  const people = (pic, tm) => { const r = reg(); $('#b_pic').innerHTML = `<option value="">— pilih —</option>` + U(r).map(u => `<option value="${u.id}" ${u.id === pic ? 'selected' : ''}>${esc(u.full_name)} · ${esc(regL(u.region_id).code || '')}</option>`).join(''); $('#b_tm').innerHTML = checks('b_team', U(r).filter(u => u.region_id === r || tm.includes(u.id)).map(u => [u.id, `${esc(u.full_name)} · ${ROLE_L[u.role]}`])); document.querySelectorAll('[name="b_team"]').forEach(c => { c.checked = tm.includes(c.value); }); };
  const upd = () => { const t = jtO(st ? 'olah_data' : aturan12()), l = F.loc.find(x => x.id === $('#b_l').value); if (!due && t.key) $('#b_dd').value = addD($('#b_wd').value, t.default_days || 1);
    const p = lihat12(regL(reg()).code || '', l?.name || $('#b_ln').value.trim(), l ? l.code : 'BARU', kodeTgl($('#b_wd').value)); $('#b_pv').innerHTML = `<b>${esc(p.judul)}</b><div class="muted">Kode job <b class="mono" style="overflow-wrap:anywhere">${esc(p.kode)}-urut</b>${t.data_required ? ' · data: ' + esc(t.data_required) : ''}</div>`; };
  const blok = () => { const m = K.s.filter(s => s.location_id === $('#b_l').value); people(m.filter(s => s.duty === (st ? 'dp' : 'pic')).map(s => acc(s.personnel_id)).find(Boolean), st ? [] : m.filter(s => s.duty === 'asisten').map(s => acc(s.personnel_id)).filter(Boolean)); upd(); };
  const team = v => { $('#b_l').innerHTML = blokO(reg(), v); $('#b_l').dispatchEvent(new Event('change')); };
  const fromWo = () => { const x = wos.find(z => z.id === $('#b_w').value); if (!x) return team(null); if (x.region_id) $('#b_r').value = x.region_id; if (x.due_date) { $('#b_dd').value = x.due_date; due = true; } if (!$('#b_d').value) $('#b_d').value = x.description || ''; team(F.loc.find(l => l.id === x.location_id || (x.location_text && l.name === x.location_text))?.id); };
  tgl('#b_l', '#b_lb'); $('#b_l').addEventListener('change', blok); $('#b_r').onchange = () => team(null); $('#b_w').onchange = fromWo; $('#b_dd').onchange = () => { due = true; }; $('#jbf').addEventListener('input', upd); pasang12(upd); fromWo();
  $('#jbf').onsubmit = async e => { e.preventDefault(); const b = e.submitter; if (b) b.disabled = true; try { const tt = +$('#b_tt')?.value || 0, ta = +$('#b_ta')?.value || 0, pic = $('#b_pic').value; if ($('#b_dd').value < $('#b_wd').value) throw new Error('Tenggat tidak boleh sebelum tanggal mulai');
    const ops = await simpan12(), x = wos.find(z => z.id === $('#b_w').value), jid = uuid(), row = {id:jid, title:nm12('object', ops.objek) || 'Job', ...ops, location_id:await locNew('#b_l', '#b_ln', reg()), category:cat, assigned_to:pic, team_member_ids:picked('b_team').filter(i => i !== pic), work_date:$('#b_wd').value, due_date:$('#b_dd').value,
      target_area_ha:ta || null, target_points:Math.round(tt) || null, description:$('#b_d').value.trim() || null, work_order_id:x?.id || null, priority:x?.priority || 2};
    if (!sh) return await kirim21(row, us, $('#b_al').value);
    const {error} = await sb.from('assignments').insert(row);
    if (error) throw error; const {data} = await sb.from('assignments').select('job_code').eq('id', jid).maybeSingle(); toast(`${data?.job_code || 'Job'} terbit — tim diberi tahu`); F.jc = cat; F.js = 'semua'; show('wo'); } catch (x) { toast(x.message, true); } finally { if (b) b.disabled = false; } };
};

// ---------- KAMUS KODE TITIK (bisa dibuka tanpa sinyal) ----------
VIEWS.kode = async () => { const D = await cacheGet('kode') || [], ql = (F.kq || '').toLowerCase(), S1 = {spot:['Surface','ok'], breakline:['Breakline','warn'], none:['','']}, x = D.filter(d => !ql || `${d.code} ${d.description}`.toLowerCase().includes(ql));
  $('#app').innerHTML = card(`<h2>Kamus kode titik</h2><div class="muted">MPD-SVY-STD-01. Tulis: <b class="mono">[kode][no. garis] [kontrol] [atribut]</b>, huruf kecil.</div><input id="kq" placeholder="Cari, mis. saluran" value="${esc(F.kq || '')}" style="margin-top:10px"><details class="more"><summary>Kontrol garis dan awalan as-built</summary><div class="muted"><b>b</b> mulai · <b>e</b> akhir · <b>c</b> tutup poligon · <b>a</b> mulai busur · <b>ae</b> akhir busur · <b>n</b> tidak disambung<br><b>ab-</b> untuk hasil konstruksi, mis. <span class="mono">ab-sb1 b</span></div></details>`)
   + ([...new Set(x.map(d => d.feature_class))].map(k => `<details class="card" ${ql ? 'open' : ''}><summary style="font-weight:700">${esc(k)} (${x.filter(d => d.feature_class === k).length})</summary>${x.filter(d => d.feature_class === k).map(d => `<div class="li"><span class="tag code">${esc(d.code)}</span>${S1[d.surface][0] ? `<span class="tag ${S1[d.surface][1]}">${S1[d.surface][0]}</span>` : ''}<div style="font-weight:600">${esc(d.description)}</div><div class="muted mono" style="font-size:13px">${esc(d.example || '')}</div></div>`).join('')}</details>`).join('') || none(D.length ? 'Tidak ada kode yang cocok.' : 'Sambungkan internet sekali untuk mengunduh kamus.')) + back(group() === 'sh' ? 'modul' : TABS[group()][0][0]);
  const i = $('#kq'); i.onchange = () => { F.kq = i.value.trim(); show('kode'); }; };
MOD.kode[2] = 'kode';
const kBtn = '<button class="ghost" style="margin-bottom:12px" onclick="show(\'kode\')">Kamus kode titik</button>';
for (const v of ['home', 'dphome']) { const f = VIEWS[v]; VIEWS[v] = async () => { await f(); const s = $('#app .card.soft:last-of-type') || $('#app').lastElementChild; s.insertAdjacentHTML('beforebegin', kBtn); }; }

// ---------- NOTIFIKASI ----------
const LN = () => window.Capacitor?.isNativePlatform?.() ? window.Capacitor.Plugins?.LocalNotifications : null;
const bell = async () => { const n = (await cacheGet('notif') || []).filter(x => !x.read_at).length; if (!$('#bell')) $('.who')?.insertAdjacentHTML('beforeend', '<button id="bell" class="bell" onclick="show(\'notif\')"></button>'); if ($('#bell')) $('#bell').innerHTML = `Notifikasi${n ? `<b>${n}</b>` : ''}`; };
async function notifPull() { if (!navigator.onLine || !F.me) return bell(); const {data} = await sb.from('notifications').select('*').order('created_at', {ascending:false}).limit(150); if (!data) return bell();
  const seen = await cacheGet('notif_seen'), baru = data.filter(x => !x.read_at && (!seen || x.created_at > seen)); await cacheSet('notif', data); if (data[0]) await cacheSet('notif_seen', data[0].created_at); await bell();
  if (!baru.length) return; if (navigator.vibrate) navigator.vibrate(200); toast(baru.length > 1 ? `${baru.length} notifikasi baru` : `${baru[0].title} — ${baru[0].body || ''}`);
  const L = LN(); if (L) try { await L.schedule({notifications:baru.slice(0, 5).map(x => ({id:parseInt(x.id.slice(0, 7), 16), title:x.title, body:x.body || '', channelId:'job'}))}); } catch (e) { console.warn(e); } }
VIEWS.notif = async () => { const d = await cacheGet('notif') || []; $('#app').innerHTML = card(`<h2>Notifikasi</h2>${d.map(n => `<div class="nt ${n.read_at ? '' : 'new'}" role="button" onclick="show('${n.kind === 'wo_baru' ? 'wo' : n.kind === 'data_masuk' ? 'inbox' : group() === 'dp' ? 'olah' : group() === 'sh' ? 'wo' : 'tasks'}')"><div style="font-weight:700">${esc(n.title)}</div><div>${esc(n.body || '')}</div><div class="muted">${fmtDT(n.created_at)}</div></div>`).join('') || '<div class="muted">Belum ada notifikasi.</div>'}`) + back(TABS[group()][0][0]);
  if (navigator.onLine && d.some(x => !x.read_at)) { const t = new Date().toISOString(); const {error} = await sb.from('notifications').update({read_at:t}).is('read_at', null); if (!error) { d.forEach(x => { x.read_at = x.read_at || t; }); await cacheSet('notif', d); bell(); } } };
const _rd50 = refreshData;
refreshData = async function () { await _rd50(); if (!F.me) return; await notifPull();
  if (navigator.onLine && !F.rtN) F.rtN = sb.channel('lgip-notif').on('postgres_changes', {event:'INSERT', schema:'public', table:'notifications', filter:`user_id=eq.${F.me.id}`}, () => notifPull()).subscribe(); };
const _bt50 = buildTabs;
buildTabs = function () { TABS.lead = [['leadhome','⌂','Ringkasan'], ...(isHead() ? [['wohead','☰','Work Order']] : []), ['team','◎','Tim']]; _bt50(); const L = LN(); if (L && !F.lnOk) { F.lnOk = true; L.requestPermissions().catch(() => {}); L.createChannel?.({id:'job', name:'Job dan data', importance:5, visibility:1}).catch(() => {}); } };
document.addEventListener('visibilitychange', () => { if (!document.hidden && F.me) refreshData(); });

// ---------- WILAYAH KERJA (v0.5.2) ----------
// Database hanya mengirim data wilayah kerja akun ini; HP menampilkan wilayahnya dan membuang data lama bila tim dipindah Section Head
const SCOPED = () => ['surveyor','asisten_surveyor','data_processor'].includes(F.me?.role);
const wilHead = async () => { if (!SCOPED()) return; if (navigator.onLine && F.me.region_id) { const {data} = await sb.from('regions').select('id,code,name').eq('id', F.me.region_id).maybeSingle(); if (data) await cacheSet('tim', data); }
  const t = await cacheGet('tim'); $('#hsub').textContent = `${F.me.full_name} · ${({surveyor:'PIC Surveyor', asisten_surveyor:'Asisten', data_processor:'Data Processing'})[F.me.role]}${t && t.id === F.me.region_id ? ` · ${t.code}` : ''}`; };
const _bt52 = buildTabs; buildTabs = function () { _bt52(); wilHead(); };
const _rd52 = refreshData; refreshData = async function () {
  if (navigator.onLine && F.me) { const {data} = await sb.from('profiles').select('region_id').eq('id', F.me.id).maybeSingle(), w = await cacheGet('wil');
    if (data) { if (w !== undefined && w !== data.region_id) { await clearCache(); F.scope = null; F.loc = []; F.me.region_id = data.region_id; await cacheSet('me', F.me); toast('Wilayah kerja Anda berubah. Data diperbarui.'); } await cacheSet('wil', data.region_id); } }
  await _rd52(); await wilHead(); };
