// LINTANG Portal v3.0.0 — Tahap 1 Worker Python: petunjuk dan batas parameter, golongan galat, perlu ditinjau, rekap galat
const O300 = {P:[], J:[], G:[]}, GOL300 = {data:['Data', '#9A5B00'], sementara:['Sementara', '#1F5E9C'], program:['Program', '#A32020']};
{ const f = loadMaster; loadMaster = async function () { const r = await f(); try { const [a, b, c] = await Promise.all([sb.from('ref_param_olah').select('*').eq('aktif', true).order('urut'), sb.from('ref_jenis_olah').select('*').order('urut'), sb.from('ref_galat').select('*')]); O300.P = a.data || []; O300.J = b.data || []; O300.G = c.data || []; } catch (e) { console.warn(e); } return r; }; }
const gol300 = g => g && GOL300[g] ? `<span class="g300" style="--w:${GOL300[g][1]}">${GOL300[g][0]}</span>` : '', nama300 = k => O300.J.find(x => x.jenis === k)?.nama || (typeof JOBK === 'object' && JOBK[k]) || k;
const angka300 = n => Number(n).toLocaleString('id-ID', {maximumFractionDigits:3});
// nama parameter di server -> nama isian di formulir
const ISI300 = {ingest:{source_epsg:'source_epsg', thin_cell:'thin_cell'}, layer_import:{source_epsg:'source_epsg', name:'name', category:'category'}, transform:{source_epsg:'source_epsg', geoid:'geoid'},
  terrain:{name:'name', kind:'kind', cell:'cell', max_edge:'max_edge', contour_minor:'contour_minor', contour_major:'contour_major', boundary:'boundary', boundary_buffer:'boundary_buffer', exclude_codes:'exclude_codes', 'suitability.s1_max_slope':'s1', 'suitability.s2_max_slope':'s2', 'suitability.s3_max_slope':'s3', 'suitability.flood_elevation':'flood', suitability:'s1', anomaly_min_abs:'anomaly_min_abs', steep_pct:'steep_pct'},
  surface_compare:{base_surface_id:'base', compare_surface_id:'comp', design_elevation:'design', cell:'cell', boundary:'boundary', change_threshold:'thr', name:'name'}, civil3d_export:{surface_id:'surface', title:'title', due_date:'due'},
  civil3d_import:{kind:'kind', surface_name:'surface_name', base_surface_id:'base', deliverable_id:'deliverable', cell:'cell'}};
const batas300 = d => [d.minimum != null && d.maksimum != null ? `antara ${angka300(d.minimum)} dan ${angka300(d.maksimum)}${d.satuan ? ' ' + d.satuan : ''}` : d.minimum != null ? `paling kecil ${angka300(d.minimum)}${d.satuan ? ' ' + d.satuan : ''}` : d.maksimum != null ? `paling besar ${angka300(d.maksimum)}${d.satuan ? ' ' + d.satuan : ''}` : '', d.wajib ? 'wajib' : ''].filter(Boolean).join(' · ');
const petunjuk300 = kind => { const M = ISI300[kind] || {}; for (const d of O300.P.filter(x => x.jenis === kind)) { const el = M[d.nama] && document.querySelector('#f_' + M[d.nama]), t = batas300(d); if (!el || !t || el.dataset.b300) continue; el.dataset.b300 = '1'; if (d.minimum != null) el.min = d.minimum; if (d.maksimum != null) el.max = d.maksimum; el.insertAdjacentHTML('afterend', `<div class="hint300">Batas: ${esc(t)}</div>`); } };
const tandai300 = (kind, masalah) => { document.querySelectorAll('.salah300').forEach(e => e.classList.remove('salah300')); document.querySelectorAll('.err300').forEach(e => e.remove()); const M = ISI300[kind] || {}; let n = 0;
  for (const m of masalah) { const el = M[m.nama] && document.querySelector('#f_' + M[m.nama]); if (!el) continue; el.classList.add('salah300'); el.insertAdjacentHTML('afterend', `<div class="err300">${esc(idn300(m.pesan))}</div>`); n++; } return n; };
const idn300 = t => String(t).replace(/(\d)\.(\d)/g, '$1,$2');
const urai300 = pesan => String(pesan).replace(/^Parameter tidak sah: /, '').split('; ').map(x => { const i = x.indexOf(' '); return {nama:x.slice(0, i), pesan:x.slice(i + 1)}; });
{ const f = window.jobForm; if (f) window.jobForm = async (kind, pre) => { const r = await f(kind, pre); try { O300.kind = kind; petunjuk300(kind); } catch (e) { console.warn(e); } return r; }; }
// penolakan parameter ditampilkan di isian yang salah; peringatan ditampilkan setelah pekerjaan masuk antrean
{ const rpc0 = sb.rpc.bind(sb); sb.rpc = (fn, args, ...sisa) => { const q = rpc0(fn, args, ...sisa); if (fn !== 'enqueue_job') return q;
    return (async () => { const r = await q; try {
      if (r.error && /^Parameter tidak sah: /.test(r.error.message || '')) { tandai300(args.p_kind, urai300(r.error.message)); r.error.message = idn300(r.error.message); }
      else if (!r.error && r.data) { const {data} = await sb.from('processing_jobs').select('param_masalah').eq('id', r.data).maybeSingle(); if (data?.param_masalah?.length) setTimeout(() => toast('Masuk antrean dengan peringatan: ' + data.param_masalah.map(m => `${m.nama} ${idn300(m.pesan)}`).join('; '), true), 900); }
    } catch (e) { console.warn(e); } return r; })(); }; }

// ---------- Antrean Pemrosesan: golongan galat, percobaan, perlu ditinjau ----------
window.tinjau300 = (id, aksi) => form(aksi === 'ulang' ? 'Ulangi pekerjaan' : 'Tutup dengan catatan', [{n:'catatan', l:aksi === 'ulang' ? 'Catatan (boleh kosong)' : 'Catatan penutupan', type:'textarea', rows:3, req:aksi === 'tutup' ? 1 : 0}],
  async v => { const {error} = await sb.rpc('olah_tinjau', {p_job:id, p_aksi:aksi, p_catatan:v.catatan}); if (error) throw new Error(error.message); toast(aksi === 'ulang' ? 'Pekerjaan baru masuk antrean' : 'Ditutup'); go('jobs'); }, aksi === 'ulang' ? 'Ulangi' : 'Tutup');
window.rinci300 = async (id, el) => { const kotak = el.nextElementSibling; if (kotak.dataset.isi) return void (kotak.hidden = !kotak.hidden); const {data, error} = await sb.rpc('olah_rincian', {p_galat:id}); kotak.dataset.isi = '1'; kotak.hidden = false; kotak.textContent = error ? error.message : data || 'Tidak ada rincian.'; };
{ const f = PAGES.jobs; if (f) PAGES.jobs = async m => { await f(m); try {
    const {data:J, error} = await sb.from('processing_jobs').select('id,kind,project_id,assignment_id,message,attempts,requested_by,golongan_galat,ulang_setelah,tinjau,param_masalah,status').order('requested_at', {ascending:false}).limit(150); if (error || !J || !m.isConnected) return;
    const P = Object.fromEntries(J.map(j => [j.id, j]));
    for (const b of m.querySelectorAll('button[onclick^="jobLog("]')) { const id = (b.getAttribute('onclick').match(/'([^']+)'/) || [])[1], j = P[id], tr = b.closest('tr'); if (!j || !tr || tr.dataset.o300) continue; tr.dataset.o300 = '1'; const sel = tr.children[3]; if (!sel) continue;
      const t = [gol300(j.status === 'failed' || j.status === 'queued' ? j.golongan_galat : null), j.attempts > 1 ? `<span class="muted k300">percobaan ${j.attempts}</span>` : '', j.status === 'queued' && j.ulang_setelah && new Date(j.ulang_setelah) > new Date() ? `<span class="muted k300">diulang ${new Date(j.ulang_setelah).toLocaleTimeString('id-ID', {hour:'2-digit', minute:'2-digit'})}</span>` : '',
        j.tinjau === 'perlu' ? '<span class="g300" style="--w:#A32020">Perlu ditinjau</span>' : '', j.param_masalah?.length ? `<span class="g300" style="--w:#9A5B00" title="${esc(j.param_masalah.map(x => `${x.nama} ${idn300(x.pesan)}`).join('\n'))}">${j.param_masalah.length} peringatan parameter</span>` : ''].filter(Boolean).join(' ');
      if (t) sel.insertAdjacentHTML('beforeend', `<div class="b300">${t}</div>`); }
    const T = J.filter(j => j.tinjau === 'perlu'); if (!T.length || !(isSH() || ['data_processor', 'head_geodetic'].includes(S.me?.role))) return;
    const [{data:G}, {data:A}] = await Promise.all([sb.from('olah_galat').select('id,job_id,kode,golongan,percobaan,terjadi_pada').in('job_id', T.map(j => j.id)).order('terjadi_pada', {ascending:false}), sb.from('assignments').select('id,job_code').in('id', T.map(j => j.assignment_id).filter(Boolean))]);
    const html = `<div class="card pt300"><h2 style="margin-top:0">Perlu ditinjau (${T.length})</h2><div class="sub">Pekerjaan olah yang berhenti dan menunggu keputusan Section Head.</div>${T.map(j => { const g = (G || []).find(x => x.job_id === j.id), ref = g && O300.G.find(x => x.kode === g.kode), kode = (A || []).find(a => a.id === j.assignment_id)?.job_code;
      return `<div class="br300"><div><b>${esc(nama300(j.kind))}</b> · ${esc(S.projects.find(p => p.id === j.project_id)?.code || '')}${kode ? ` · job ${esc(kode)}` : ''} <span class="muted">· diminta ${esc(userName(j.requested_by) || '')}, ${j.attempts} percobaan</span>
        <div style="margin-top:4px">${gol300(j.golongan_galat)}${g ? `<span class="muted k300">kode ${esc(g.kode)}</span>` : ''}</div><div class="ps300">${esc(j.message || ref?.pesan || '')}${ref?.saran ? ` <b>Saran:</b> ${esc(ref.saran)}` : ''}</div>
        ${g && isSH() ? `<a href="#" class="muted k300" onclick="rinci300('${g.id}', this);return false">Rincian teknis</a><pre class="rc300" hidden></pre>` : ''}</div>
        ${isSH() ? `<div class="ak300"><button class="sm ghost" onclick="tinjau300('${j.id}', 'tutup')">Tutup dengan catatan</button><button class="sm" onclick="tinjau300('${j.id}', 'ulang')">Ulangi</button></div>` : ''}</div>`; }).join('')}</div>`;
    if (m.isConnected && !m.querySelector('.pt300')) (m.querySelector('.toolbar') || m.querySelector('h1')).insertAdjacentHTML('afterend', html);
  } catch (e) { console.warn(e); } }; }

// ---------- Kesehatan sistem: rekap galat ----------
{ const f = PAGES.sistem; if (f) PAGES.sistem = async m => { await f(m); try { const {data:k, error} = await sb.rpc('olah_rekap', {p_hari:30}); if (error || !k || !m.isConnected || m.querySelector('.rk300')) return;
    const B = k.per_jenis.filter(x => x.selesai + x.data + x.sementara + x.program + x.lain > 0);
    m.insertAdjacentHTML('beforeend', `<div class="card rk300"><h2 style="margin-top:0">Rekap pengolahan ${k.hari} hari</h2><div class="sub">Selesai dan gagal per jenis pekerjaan. "Sementara" menghitung gangguan yang diulang otomatis, bukan pekerjaan yang gagal.${k.perlu_ditinjau ? ` <b>${k.perlu_ditinjau} pekerjaan perlu ditinjau</b> di Antrean Pemrosesan.` : ''}</div>
      ${B.length ? `<table class="tb29 t300"><thead><tr><th>Jenis pekerjaan</th><th class="r">Selesai</th><th class="r">Galat data</th><th class="r">Gangguan sementara</th><th class="r">Galat program</th><th class="r">Belum digolongkan</th></tr></thead><tbody>${B.map(x => `<tr><td>${esc(x.nama)}</td><td class="r">${x.selesai}</td><td class="r">${x.data}</td><td class="r">${x.sementara}</td><td class="r">${x.program}</td><td class="r">${x.lain}</td></tr>`).join('')}</tbody></table>` : '<div class="muted">Belum ada pekerjaan olah dalam kurun ini.</div>'}
      ${k.tersering.length ? `<div class="muted" style="font-size:12.5px;margin-top:8px">Galat tersering: ${k.tersering.map(t => `${esc(t.pesan)} (${t.n})`).join(', ')}.</div>` : ''}</div>`); } catch (e) { console.warn(e); } }; }

// ---------- Data induk ----------
if (typeof DI11 === 'object') {
  const JN300 = [['teks', 'Teks'], ['bilangan', 'Bilangan'], ['bulat', 'Bilangan bulat'], ['ya_tidak', 'Ya atau tidak'], ['pilihan', 'Pilihan'], ['pilihan_objek', 'Pilihan atau objek'], ['daftar', 'Daftar'], ['objek', 'Objek'], ['pengenal', 'Pengenal'], ['tanggal', 'Tanggal']];
  DI11.paramolah = ['Pengolahan data', 'Parameter olah', 'ref_param_olah', 'kunci', {u:'urut', ket:'Daftar parameter yang sah untuk tiap jenis pekerjaan olah. Minimum dan maksimum adalah batas yang diperiksa saat pekerjaan dikirim. Nama parameter tidak bisa diganti karena dipakai mesin olah.', simpan:r => { delete r.kunci; delete r.jenis; delete r.nama; delete r.jenis_nilai; }},
    [['jenis', 'Jenis pekerjaan', 'text', null, T1k], ['nama', 'Parameter', 'text', null, T1k], ['uraian', 'Arti', 'text'], ['satuan', 'Satuan', 'text', null, T1], ['minimum', 'Minimum', 'des', null, T1w], ['maksimum', 'Maksimum', 'des', null, T1w], ['wajib', 'Wajib', 'bool', null, T1], ['aktif', 'Aktif', 'bool', null, T1]]];
  DI11.jenisolah = ['Pengolahan data', 'Jenis olah dan batas waktu', 'ref_jenis_olah', 'jenis', {u:'urut', ket:'Pekerjaan olah yang berjalan lebih lama dari batas ini dihentikan dan diulang; setelah tiga kali, diparkir untuk ditinjau.', simpan:r => { delete r.jenis; }},
    [['jenis', 'Kode', 'text', null, T1k], ['nama', 'Nama', 'text', null, T1w], ['batas_menit', 'Batas waktu (menit)', 'num', null, T1w], ['aktif', 'Aktif', 'bool', null, T1]]];
  DI11.pesangalat = ['Pengolahan data', 'Pesan galat', 'ref_galat', 'kode', {u:'kode', ket:'Kalimat yang ditampilkan saat pekerjaan olah gagal. Kode dan golongan dipakai mesin olah dan tidak bisa diganti di sini.', simpan:r => { delete r.kode; delete r.golongan; }},
    [['kode', 'Kode', 'text', null, T1k], ['golongan', 'Golongan', 'text', null, T1k], ['pesan', 'Pesan', 'text', null, T1w], ['saran', 'Saran perbaikan', 'text'], ['aktif', 'Aktif', 'bool', null, T1]]];
}
document.head.insertAdjacentHTML('beforeend', `<style>
 .g300{display:inline-block;padding:0 8px;border-radius:10px;font-size:11.5px;white-space:nowrap;color:var(--w);border:1px solid var(--w);background:color-mix(in srgb,var(--w) 9%,transparent);margin-right:4px} .k300{font-size:11.5px;margin-right:6px} .b300{margin-top:4px;line-height:1.9}
 .hint300{font-size:11.5px;color:var(--ink2,#6B655F);margin-top:2px} .err300{font-size:12px;color:#B03A2E;margin-top:2px} .salah300{border-color:#C0392B!important;background:#FFF5F4!important}
 .br300{display:flex;gap:14px;justify-content:space-between;align-items:flex-start;padding:11px 0;border-top:1px solid var(--line)} .br300:first-of-type{border-top:0} .ps300{margin-top:5px;font-size:13px} .ak300{display:flex;gap:6px;white-space:nowrap}
 .rc300{margin:6px 0 0;padding:8px 10px;background:var(--soft,#F4F1EC);border-radius:6px;font-size:11.5px;max-height:260px;overflow:auto;white-space:pre-wrap} .t300 .r{text-align:right}
 @media(max-width:640px){.br300{flex-direction:column} .ak300{flex-wrap:wrap}}
</style>`);
