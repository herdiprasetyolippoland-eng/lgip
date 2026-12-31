// =====================================================================
// LINTANG v0.3.0 — Register Instrumen, Personel, Lisensi, jalur QField–GeoPackage,
// tambahan Command Center. Memakai fungsi bersama dari index.html & stage34.js.
// =====================================================================
MENU.portal.find(g => g[0] === 'Data')[1].push(['qfield', '10 QField (GeoPackage)', ['data_processor','team_leader','head_geodetic','admin','surveyor','asisten_surveyor']]);
JOBK.qfield_package = 'Paket QField (GeoPackage)';
JOBK.qfield_import = 'Impor hasil QField';

const CAL_KIND = {'Berlaku':'good', 'Jatuh tempo 30 hari':'warn', 'Kedaluwarsa':'crit', 'Tidak wajib':'info', 'Belum ada data':'serious'};
const KIND_OPTS = [['GNSS','Receiver GNSS'],['TOTAL_STATION','Total station'],['WATERPASS','Waterpass'],['DRONE','Drone'],['LIDAR','LiDAR'],['LAINNYA','Lainnya']];
const OWN_OPTS = [['milik_sendiri','Milik sendiri'],['dalam_pengadaan','Dalam pengadaan'],['sewa','Sewa'],['vendor','Vendor / konsultan']];
const fmtDate = d => d ? new Date(d + (String(d).length === 10 ? 'T00:00:00' : '')).toLocaleDateString('id-ID', {day:'2-digit', month:'short', year:'numeric'}) : '—';
const issues = a => (a || []).map(x => `<span class="issue">${esc(x)}</span>`).join('');

// =====================================================================
// REGISTER INSTRUMEN (menggantikan halaman Peralatan)
// =====================================================================
PAGES.equipment = async m => {
  const tab = S._regTab || 'alat';
  const canEq = is('team_leader','admin','data_processor'), canAdm = is('team_leader','admin','data_processor');
  m.innerHTML = `<h1>Register Instrumen</h1>
   <div class="sub">Alat ukur, lisensi software, personel pemegang dan riwayat kalibrasi. Status kalibrasi & "boleh dipakai" dihitung otomatis setiap hari (WIB) — dipakai aplikasi Android, QA/QC (Q12) dan Command Center.</div>
   <div class="tabs" role="tablist">${[['alat','Alat ukur'],['lisensi','Lisensi software'],['personel','Personel'],['ringkasan','Ringkasan per tim']]
     .map(([k, l]) => `<button role="tab" class="${k === tab ? 'on' : ''}" onclick="S._regTab='${k}';go('equipment')">${l}</button>`).join('')}</div>
   <div id="regBody"><div class="empty">Memuat…</div></div>`;
  const b = $('#regBody');
  if (tab === 'alat') {
    const rows = await run(sb.from('v_equipment_register').select('*').order('id_instrumen'));
    const f = S._regF || {tim:'', st:'', q:'', bad:false};
    const vis = rows.filter(r => (!f.tim || r.tim === f.tim) && (!f.st || r.status_kalibrasi === f.st) && (!f.bad || !r.boleh_dipakai || (r.temuan_data || []).length)
      && (!f.q || JSON.stringify([r.id_instrumen, r.merk, r.tipe, r.nomor_seri, r.nama_pemegang]).toLowerCase().includes(f.q.toLowerCase())));
    b.innerHTML = `<div class="toolbar">
       <select onchange="S._regF={...(S._regF||{}),tim:this.value};go('equipment')"><option value="">Semua tim</option>${S.regions.map(r => `<option ${f.tim === r.code ? 'selected' : ''}>${r.code}</option>`).join('')}</select>
       <select onchange="S._regF={...(S._regF||{}),st:this.value};go('equipment')"><option value="">Semua status kalibrasi</option>${Object.keys(CAL_KIND).map(k => `<option ${f.st === k ? 'selected' : ''}>${k}</option>`).join('')}</select>
       <input placeholder="Cari ID, merk, seri, pemegang" value="${esc(f.q || '')}" onchange="S._regF={...(S._regF||{}),q:this.value};go('equipment')">
       <label class="chk"><input type="checkbox" ${f.bad ? 'checked' : ''} onchange="S._regF={...(S._regF||{}),bad:this.checked};go('equipment')">Hanya yang perlu tindakan</label>
       ${canEq ? '<button onclick="eqEdit()">+ Alat</button>' : ''}<button class="ghost" onclick="exportRegister()">Ekspor CSV (format register)</button></div>
     <div class="card" style="overflow-x:auto">${table(vis, [
       {l:'ID instrumen', f:r => `<b class="mono" style="white-space:nowrap">${esc(r.id_instrumen)}</b><div class="muted" style="font-size:11.5px">${esc(r.tim)} · ${esc(r.jenis)}</div>`},
       {l:'Status', f:r => `${stt11(r)}<div class="muted" style="font-size:11.5px;margin-top:3px">${kett11(r) || esc(r.kepemilikan)}</div>`},
       {l:'Merk · tipe / no. seri', f:r => `${esc([r.merk, r.tipe].filter(Boolean).join(' ') || '—')}<div class="mono muted" style="font-size:11.5px">${r.nomor_seri ? esc(r.nomor_seri) + (r.serial_verified ? '' : ' · belum diverifikasi') : 'seri —'}</div>`},
       {l:'Penanggung jawab', f:r => r.pemegang_id ? `<span class="mono">${esc(r.pemegang_id)}</span><div style="font-size:12.5px">${esc(r.nama_pemegang)}</div>` : '—'},
       {l:'Kondisi', f:r => esc(r.kondisi || '—')},
       {l:'Kalibrasi', f:r => `${tag(r.status_kalibrasi, CAL_KIND[r.status_kalibrasi])}<div class="mono muted" style="font-size:11.5px;margin-top:3px;white-space:nowrap">${r.berlaku_sd ? fmtDate(r.kalibrasi_terakhir) + ' → ' + fmtDate(r.berlaku_sd) : ''}</div>`},
       {l:'Boleh dipakai', f:r => r.boleh_dipakai ? tag('Ya', 'good') : tag('Tidak', 'crit')},
       {l:'Temuan data', f:r => issues(r.temuan_data) || '<span class="muted">—</span>'},
       {l:'', f:r => `<div style="display:flex;gap:4px;flex-wrap:wrap;min-width:150px"><button class="sm ghost" onclick="calHist('${r.id}')">Riwayat</button>` + (canEq ? `<button class="sm" onclick="eqEdit('${r.id}')">Edit</button><button class="sm ghost" onclick="stat11('${r.id}','equipment')">Status</button><button class="sm ghost" onclick="calForm('${r.id}','${esc(r.id_instrumen)}')">Kalibrasi</button>` : '') + '</div>'}
     ], 'Tidak ada alat sesuai filter')}</div>
     <div class="muted" style="font-size:12px">Aturan "boleh dipakai": status Tersedia atau Digunakan, kondisi baik, dan kalibrasi Berlaku / Jatuh tempo 30 hari / Tidak wajib. Masa berlaku = tanggal kalibrasi + interval alat (default 12 bulan).</div>`;
  } else if (tab === 'lisensi') {
    const rows = await run(sb.from('v_software_register').select('*').order('id_lisensi'));
    b.innerHTML = `<div class="toolbar">${canAdm ? '<button onclick="swEdit()">+ Lisensi</button>' : ''}</div>
     <div class="card" style="overflow-x:auto">${table(rows, [{l:'ID lisensi', f:r => `<b class="mono">${esc(r.id_lisensi)}</b>`}, {l:'Tim', k:'tim'}, {l:'Produk', k:'produk'},
       {l:'Pemegang', f:r => `<span class="mono">${esc(r.pemegang_id || '')}</span> ${esc(r.nama_pemegang || '—')}`},
       {l:'Status', f:r => tag(r.status_pakai, r.status_pakai === 'Tersedia' ? 'good' : 'serious')}, {l:'Kepemilikan', k:'kepemilikan'},
       {l:'Jenis lisensi', f:r => esc(r.license_type || '—')}, {l:'Berakhir', cls:'right', f:r => fmtDate(r.expires_on)},
       {l:'Temuan data', f:r => issues(r.temuan_data) || '<span class="muted">—</span>'},
       {l:'', f:r => canAdm ? `<button class="sm ghost" onclick="swEdit('${r.id}')">Edit</button>` : ''}])}</div>
     <div class="muted" style="font-size:12px">Lisensi dipisah dari alat ukur karena tidak dikalibrasi. Kunci lisensi TIDAK disimpan; isi hanya rujukan kontrak/PO.</div>`;
  } else if (tab === 'personel') {
    const seeHr = is('team_leader','head_geodetic','admin');
    const [rows, hr] = await Promise.all([run(sb.from('personnel').select('*').order('code')), seeHr ? run(sb.from('personnel_hr').select('*')) : []]);
    b.innerHTML = `<div class="toolbar">${canAdm ? '<button onclick="psEdit()">+ Personel</button>' : ''}</div>
     <div class="card" style="overflow-x:auto">${table(rows, [{l:'Kode', f:r => `<b class="mono">${esc(r.code)}</b>`}, {l:'Nama', f:r => `${esc(r.full_name)}<div class="muted" style="font-size:11.5px">${esc(r.specialization || '')}</div>`},
       {l:'Tim', f:r => esc(S.regions.find(x => x.id === r.region_id)?.code || '—')}, {l:'Jabatan', f:r => esc(ROLE[r.position] || r.position || '—')},
       {l:'Wilayah kerja', f:r => esc(r.work_area || '—')}, {l:'Entitas', f:r => r.entity === 'OS' ? tag('Outsource', 'warn') : esc(r.entity || '—')},
       ...(seeHr ? [{l:'NIK', f:r => `<span class="mono">${esc(hr.find(h => h.personnel_id === r.id)?.employee_no || '—')}</span>`}] : []),
       {l:'Atasan', f:r => esc(rows.find(x => x.id === r.supervisor_id)?.code || '—')},
       {l:'Email', f:r => esc(r.email || '—')}, {l:'Akun LINTANG', f:r => r.profile_id ? tag('Terhubung', 'good') : tag('Belum', 'warn')},
       {l:'', f:r => canAdm ? `<button class="sm ghost" onclick="psEdit('${r.id}')">Edit</button>` : ''}])}</div>
     <div class="muted" style="font-size:12px">Personel bisa dicatat sebelum punya akun. Saat akun dengan email yang sama dibuat, keduanya terhubung otomatis.</div>`;
  } else {
    const rows = await run(sb.from('v_equipment_summary').select('*').order('tim'));
    b.innerHTML = `<div class="card">${table(rows, [{l:'Tim', f:r => `<b>${esc(r.tim)}</b>`}, {l:'Total alat', cls:'right', k:'total'},
      {l:'Boleh dipakai', f:r => meter(100 * r.boleh_dipakai / (r.total || 1), 'good')}, {l:'Jatuh tempo ≤30 hari', cls:'right', f:r => r.jatuh_tempo ? tag(r.jatuh_tempo, 'warn') : '0'},
      {l:'Kedaluwarsa', cls:'right', f:r => r.kedaluwarsa ? tag(r.kedaluwarsa, 'crit') : '0'}, {l:'Pengadaan', cls:'right', k:'pengadaan'},
      {l:'Tersedia', cls:'right', k:'tersedia'}, {l:'Digunakan', cls:'right', k:'digunakan'}, {l:'Rusak', cls:'right', k:'rusak'}, {l:'Dalam perbaikan', cls:'right', k:'perbaikan'}, {l:'Proses kalibrasi', cls:'right', k:'proses_kalibrasi'}, {l:'Baris dengan temuan data', cls:'right', k:'dengan_temuan'}])}</div>`;
  }
};
window.exportRegister = async () => {
  const rows = await run(sb.from('v_asset_register').select('*').order('urut').order('id_aset'));
  const cols = ['id_aset','tim','jenis','merk','tipe','nomor_seri','pemegang_id','nama_pemegang','kondisi','status_pakai','kepemilikan','wajib_kalibrasi','kalibrasi_terakhir','berlaku_sd','status_kalibrasi','boleh_dipakai','sumber_data'];
  const head = ['ID Instrumen','Tim','Jenis','Merk','Tipe','Nomor Seri','Pemegang (ID)','Nama Pemegang','Kondisi','Status Pakai','Kepemilikan','Wajib Kalibrasi','Kalibrasi Terakhir','Berlaku s/d','Status Kalibrasi','Boleh Dipakai','Sumber Data'];
  const q = v => v == null ? '' : `"${String(v).replace(/"/g, '""')}"`;
  const csv = '\ufeff' + [head.map(q).join(';'), ...rows.map(r => cols.map(c => q(r[c])).join(';'))].join('\r\n');
  const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([csv], {type:'text/csv'}));
  a.download = `Register_Instrumen_${new Date().toISOString().slice(0, 10)}.csv`; a.click();
};
async function personnelOpts() { return (await run(sb.from('personnel').select('id,code,full_name').eq('active', true).order('code'))).map(p => [p.id, `${p.code} — ${p.full_name}`]); }
async function dpOpts() { return (await run(sb.from('personnel').select('id,code,full_name,region_id').eq('active', true).eq('position', 'data_processor').order('code'))).map(p => [p.id, `${p.code} — ${p.full_name} (${S.regions.find(r => r.id === p.region_id)?.code || ''})`]); }
window.eqEdit = async id => {
  let e = {kind:'GNSS', status:'available', condition:'baik', ownership:'milik_sendiri', calibration_required:true, calibration_interval_months:12, region_id:S.me.region_id};
  if (id) e = await run(sb.from('equipment').select('*').eq('id', id).single());
  form(id ? `Ubah ${e.code}` : 'Alat baru', [
    {type:'row', items:[{n:'code', l:'ID instrumen', v:e.code, hint:(e.code_lama ? `ID sebelumnya: ${e.code_lama}. ` : '') + 'Terisi sendiri dari merk, tipe dan nomor seri, mis. GNSS-S850-SN0000001 atau SOKKIA-CX105-AB0001. Boleh dikosongkan; tanpa nomor seri dipakai nomor urut.'}, {n:'kind', l:'Jenis', type:'select', req:1, v:e.kind, opts:KIND_OPTS}]},
    {type:'row', items:[{n:'brand', l:'Merk', v:e.brand}, {n:'model', l:'Tipe', v:e.model}]},
    {type:'row', items:[{n:'serial_no', l:'Nomor seri', v:e.serial_no}, {n:'serial_verified', l:'Nomor seri sudah dicek fisik', type:'checkbox', v:e.serial_verified}]},
    {type:'row', items:[{n:'region_id', l:'Tim', type:'select', req:1, v:e.region_id, opts:S.regions.map(r => [r.id, `${r.code} — ${r.name}`])},
                        {n:'holder_personnel_id', l:'Penanggung jawab (Data Processing tim)', type:'select', v:e.holder_personnel_id, opts:await dpOpts(), hint:'Kosong = otomatis Data Processing tim alat'}]},
    {type:'row', items:[{n:'condition', l:'Kondisi', type:'select', v:e.condition, opts:[['baik','Baik'],['perlu_servis','Perlu servis'],['rusak','Rusak']]},
                        {n:'status', l:'Status pakai', type:'select', req:1, v:e.status, opts:optSt11(e.status)}]},
    {type:'row', items:[{n:'ownership', l:'Kepemilikan', type:'select', req:1, v:e.ownership, opts:OWN_OPTS},
                        {n:'calibration_interval_months', l:'Interval kalibrasi (bulan)', type:'number', v:e.calibration_interval_months}]},
    {n:'calibration_required', l:'Wajib kalibrasi', type:'checkbox', v:e.calibration_required},
    {n:'data_source', l:'Sumber data', v:e.data_source}, {n:'notes', l:'Catatan', type:'textarea', v:e.notes, rows:2}, ...crField()
  ], async d => {
    const row = {...d, region_id:+d.region_id, calibration_interval_months:+d.calibration_interval_months || 12,
                 brand_model:[d.brand, d.model].filter(Boolean).join(' ') || null};
    if (await saveData('equipment', id, row) === 'saved') toast('Register diperbarui'); go('equipment');
  });
};
window.calForm = (id, code) => form(`Catat kalibrasi — ${code}`, [
  {type:'row', items:[{n:'calibrated_on', l:'Tanggal kalibrasi', type:'date', req:1}, {n:'valid_until', l:'Berlaku s/d (kosong = otomatis +interval)', type:'date'}]},
  {type:'row', items:[{n:'institution', l:'Lembaga / laboratorium'}, {n:'certificate_no', l:'No. sertifikat'}]}, {n:'standard_ref', l:'Standar acuan', hint:'mis. ISO 17123-8 (GNSS), ISO 17123-3 & -4 (total station), ISO 17123-2 (waterpass)'},
  {n:'file', l:'Sertifikat (PDF / foto, opsional)', type:'file', accept:'.pdf,image/*'}, {n:'notes', l:'Catatan', type:'textarea', rows:2}, ...crField()
], async d => {
  let certificate_path = null;
  if (d.file?.length) { const f = d.file[0]; certificate_path = `kalibrasi/${code}/${Date.now()}_${f.name.replace(/[^\w.\-]+/g, '_')}`;
    const up = await sb.storage.from('reference').upload(certificate_path, f); if (up.error) throw up.error; }
  const res = await saveData('equipment_calibrations', null, {equipment_id:id, calibrated_on:d.calibrated_on, valid_until:d.valid_until, institution:d.institution,
    certificate_no:d.certificate_no, standard_ref:d.standard_ref, data_source:'Input portal', certificate_path, notes:d.notes, _reason:d._reason});
  if (res === 'saved') toast('Kalibrasi tercatat — status & peringatan diperbarui otomatis'); go('equipment');
}, 'Simpan kalibrasi');
window.calHist = async id => {
  const rows = await run(sb.from('equipment_calibrations').select('*').eq('equipment_id', id).order('calibrated_on', {ascending:false}));
  $('#modalBox').innerHTML = `<h1>Riwayat kalibrasi</h1>${table(rows, [{l:'Tanggal', f:r => fmtDate(r.calibrated_on)}, {l:'Berlaku s/d', f:r => fmtDate(r.valid_until)},
    {l:'Lembaga', k:'institution'}, {l:'No. sertifikat', f:r => esc(r.certificate_no || '—') + (/sintetis/i.test(r.data_source || '') ? ' ' + tag('belum aktual', 'warn') : '')}, {l:'Standar', f:r => esc(r.standard_ref || '—')},
    {l:'Sertifikat', f:r => r.certificate_path ? `<button class="sm ghost" onclick="dl('reference','${esc(r.certificate_path)}')">Unduh</button>` : '—'}, {l:'Catatan', k:'notes'}], 'Belum ada riwayat kalibrasi')}
    <div style="text-align:right;margin-top:12px"><button onclick="closeModal()">Tutup</button></div>`;
  $('#modal').style.display = 'flex';
};
window.swEdit = async id => {
  let s = {product:'Civil 3D', status:'available', ownership:'milik_sendiri'};
  if (id) s = await run(sb.from('software_licenses').select('*').eq('id', id).single());
  form(id ? `Ubah ${s.code}` : 'Lisensi baru', [
    {type:'row', items:[{n:'code', l:'ID lisensi', v:s.code, req:1, hint:'SFT-<TIM>-<PRODUK>-<NO>'}, {n:'product', l:'Produk', v:s.product, req:1}]},
    {type:'row', items:[{n:'region_id', l:'Tim', type:'select', v:s.region_id, opts:S.regions.map(r => [r.id, r.code])}, {n:'holder_personnel_id', l:'Pemegang', type:'select', v:s.holder_personnel_id, opts:await personnelOpts()}]},
    {type:'row', items:[{n:'status', l:'Status', type:'select', v:s.status, opts:[['available','Tersedia'],['procurement','Pengadaan'],['expired','Kedaluwarsa'],['retired','Tidak aktif']]}, {n:'ownership', l:'Kepemilikan', type:'select', v:s.ownership, opts:OWN_OPTS}]},
    {type:'row', items:[{n:'license_type', l:'Jenis lisensi', v:s.license_type, hint:'subscription / perpetual / network'}, {n:'expires_on', l:'Berakhir', type:'date', v:s.expires_on}]},
    {n:'license_key_ref', l:'Rujukan kontrak / PO (bukan kunci lisensi)', v:s.license_key_ref}, {n:'notes', l:'Catatan', type:'textarea', v:s.notes, rows:2}, ...crField()
  ], async d => { d.region_id = d.region_id ? +d.region_id : null;
    await saveData('software_licenses', id, d); S._regTab = 'lisensi'; go('equipment'); });
};
window.psEdit = async id => {
  let p = {active:true};
  if (id) p = await run(sb.from('personnel').select('*').eq('id', id).single());
  const canHr = is('team_leader','admin'), nik = canHr && id ? (await run(sb.from('personnel_hr').select('*').eq('personnel_id', id)))[0]?.employee_no : null;
  form(id ? `Ubah ${p.code}` : 'Personel baru', [
    {type:'row', items:[{n:'code', l:'Kode', v:p.code, req:1, hint:'P01, P02, …'}, {n:'full_name', l:'Nama lengkap', v:p.full_name, req:1}]},
    {type:'row', items:[{n:'region_id', l:'Tim', type:'select', v:p.region_id, opts:S.regions.map(r => [r.id, r.code])}, {n:'position', l:'Jabatan', type:'select', v:p.position, opts:Object.entries(ROLE)}]},
    {type:'row', items:[{n:'specialization', l:'Spesialisasi', v:p.specialization}, {n:'work_area', l:'Wilayah kerja', v:p.work_area}]},
    {type:'row', items:[{n:'entity', l:'Entitas', type:'select', v:p.entity, opts:[['LK','LK'],['LC','LC'],['GMTD','GMTD'],['OS','OS — Outsource']]}, {n:'supervisor_id', l:'Atasan', type:'select', v:p.supervisor_id, opts:(await personnelOpts()).filter(x => x[0] !== id)}]},
    ...(canHr ? [{n:'employee_no', l:'NIK (hanya terlihat Section Head / Head)', v:nik}] : []),
    {type:'row', items:[{n:'email', l:'Email kantor', type:'email', v:p.email}, {n:'profile_id', l:'Akun LINTANG', type:'select', v:p.profile_id, opts:S.profiles.map(u => [u.id, u.full_name])}]},
    {n:'active', l:'Aktif', type:'checkbox', v:p.active}, ...crField()
  ], async d => { d.region_id = d.region_id ? +d.region_id : null; d.code = d.code.toUpperCase();
    if (is('data_processor')) delete d.profile_id;
    const no = d.employee_no; delete d.employee_no;
    const res = await saveData('personnel', id, d);
    if (canHr && res === 'saved' && (no || '') !== (nik || '')) { const pid = id || (await run(sb.from('personnel').select('id').eq('code', d.code).single())).id;
      await run(sb.from('personnel_hr').upsert({personnel_id:pid, employee_no:no || null})); }
    go('team'); });
};

// =====================================================================
// 10 QFIELD — paket keluar & hasil masuk
// =====================================================================
PAGES.qfield = async m => {
  const pid = projSel();
  const [asg, pk, im] = await Promise.all([
    run(sb.from('assignments').select('id,title,status').eq('project_id', pid).in('status', ['planned','in_progress','returned','submitted'])),
    run(sb.from('qfield_packages').select('*, survey_files(file_name,bucket,storage_path), assignments(title)').eq('project_id', pid).order('created_at', {ascending:false})),
    run(sb.from('qfield_imports').select('*, survey_files(file_name,stage,equipment_id,survey_date,uploaded_by)').eq('project_id', pid).order('created_at', {ascending:false}))]);
  const quality = await run(sb.from('v_quality_files').select('file_id,score,result').eq('project_id', pid));
  const qm = Object.fromEntries(quality.map(q => [q.file_id, q]));
  const canPkg = is('data_processor','team_leader','head_geodetic','admin');
  m.innerHTML = `<h1>QField — GeoPackage</h1>
   <div class="sub">Pengukuran spasial tanpa sinyal di QField, terhubung penuh ke database: paket dibuat dari proyek & register, hasil kembali otomatis sebagai data mentah dengan instrumen, tanggal ukur, foto dan QA/QC.</div>
   <div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(220px,1fr));margin-bottom:14px">
     ${[['1','Paket','Portal / aplikasi Android membuat ZIP: proyek QGIS + GeoPackage (batas, area tugas, BM/CP tervalidasi, kamus kode, alat laik).'],
        ['2','Lapangan','QField › Impor proyek dari ZIP. Ukur titik/garis/area; kode & alat dari daftar, akurasi GNSS & waktu terisi otomatis.'],
        ['3','Kirim','QField › Kirim folder terkompresi. Unggah ZIP di aplikasi Android (bisa tanpa sinyal, terkirim saat ada sinyal) atau di halaman ini.'],
        ['4','Impor','Worker: titik mentah (tanpa duplikat), garis/area → layer, foto, instrumen → QA/QC (Q12 kalibrasi) → Command Center.']]
       .map(([n, t, d]) => `<div class="card" style="margin:0"><div class="mono" style="color:var(--amber-ink);font-size:12px;font-weight:600">LANGKAH ${n}</div><div style="font-weight:600;margin:2px 0 4px">${t}</div><div class="muted" style="font-size:12.5px">${d}</div></div>`).join('')}
   </div>
   <div class="toolbar"><select onchange="S._p34=this.value;go('qfield')">${projOpts().map(([v, l]) => `<option value="${v}" ${v === pid ? 'selected' : ''}>${esc(l)}</option>`).join('')}</select>
     <select id="qf_a"><option value="">Seluruh proyek</option>${asg.map(a => `<option value="${a.id}">${esc(a.title)}</option>`).join('')}</select>
     <button class="amber" onclick="qfPackage()">Buat paket QField</button>
     <button class="ghost" onclick="qfUpload()">Unggah hasil QField</button></div>
   <div class="card"><h2 style="margin-top:0">Paket</h2>${table(pk, [{l:'Dibuat', f:r => fmtDT(r.created_at)}, {l:'Area', f:r => esc(r.assignments?.title || 'Seluruh proyek')},
     {l:'EPSG', cls:'right', k:'epsg'}, {l:'Isi', f:r => `<span class="muted" style="font-size:12px">${Object.entries(r.layers || {}).filter(([, v]) => v).map(([k, v]) => `${k} ${v}`).join(' · ')}</span>`},
     {l:'Paket ID', f:r => `<span class="mono" style="font-size:11px">${esc(String(r.id).slice(0, 8))}</span>`},
     {l:'', f:r => r.survey_files ? `<button class="sm" onclick="dl('${r.survey_files.bucket}','${esc(r.survey_files.storage_path)}')">Unduh ZIP</button>` : ''}], 'Belum ada paket untuk proyek ini')}</div>
   <div class="card"><h2 style="margin-top:0">Hasil masuk</h2>${table(im, [{l:'Diterima', f:r => fmtDT(r.created_at)}, {l:'Berkas', f:r => esc(r.survey_files?.file_name)},
     {l:'Oleh', f:r => esc(userName(r.survey_files?.uploaded_by))}, {l:'Titik baru', cls:'right', k:'points_new'}, {l:'Duplikat dilewati', cls:'right', k:'points_skipped'},
     {l:'Garis / area', cls:'right', f:r => `${r.lines} / ${r.polygons}`}, {l:'Foto', cls:'right', k:'photos'},
     {l:'Tanggal ukur', f:r => fmtDate(r.survey_files?.survey_date)},
     {l:'QA/QC', f:r => qm[r.file_id] ? `${st(qm[r.file_id].result)} <span class="mono">${qm[r.file_id].score}</span>` : '—'},
     {l:'Paket', f:r => r.package_id ? tag('terdaftar', 'good') : tag('tanpa paket', 'warn')},
     {l:'', f:r => r.job_id ? `<button class="sm ghost" onclick="jobLog('${r.job_id}')">Log</button>` : ''}], 'Belum ada hasil QField')}</div>
   ${canPkg ? '' : '<div class="muted" style="font-size:12px">Surveyor: minta paket untuk penugasan Anda lewat aplikasi Android › Tugas.</div>'}`;
};
window.qfPackage = async () => {
  const pid = projSel(), aid = $('#qf_a').value || null;
  if (aid && !is('data_processor','team_leader','head_geodetic','admin')) { await run(sb.rpc('request_qfield_package', {p_assignment:aid})); }
  else await run(sb.rpc('enqueue_job', {p_project:pid, p_kind:'qfield_package', p_inputs:[], p_params:aid ? {assignment_id:aid} : {}}));
  toast('Paket QField sedang dibuat — muncul di daftar dalam ±1 menit');
};
window.qfUpload = () => {
  const pid = projSel();
  form('Unggah hasil QField', [
    {type:'html', html:'<p class="muted" style="font-size:12.5px">Pilih ZIP dari QField (Kirim folder terkompresi) atau berkas lgip_lapangan.gpkg. Impor berjalan otomatis.</p>'},
    {n:'file', l:'Berkas ZIP / GPKG', type:'file', req:1, accept:'.zip,.gpkg'},
    {n:'assignment_id', l:'Penugasan', type:'select', opts:[...document.querySelectorAll('#qf_a option')].filter(o => o.value).map(o => [o.value, o.textContent])}
  ], async d => {
    const f = d.file[0]; const fmt = /\.gpkg$/i.test(f.name) ? 'GPKG' : 'ZIP';
    const path = `${pid}/qfield/${Date.now()}_${f.name.replace(/[^\w.\-]+/g, '_')}`;
    const up = await sb.storage.from('raw-survey').upload(path, f); if (up.error) throw up.error;
    await run(sb.from('survey_files').insert({project_id:pid, assignment_id:d.assignment_id, file_name:f.name, format:fmt, storage_path:path, size_bytes:f.size,
      stage:'raw', instrument:'QField', column_order:'QField GPKG', metadata:{source:'qfield'}}));
    toast('Terunggah — impor QField berjalan otomatis'); go('qfield');
  }, 'Unggah');
};
// formulir pekerjaan generik untuk jenis QField
const _jobForm = window.jobForm;
window.jobForm = (kind, pre = {}) => {
  if (kind === 'qfield_package') { go('qfield'); return; }
  if (kind === 'qfield_import') { go('qfield'); setTimeout(qfUpload, 400); return; }
  return _jobForm(kind, pre);
};

// =====================================================================
// LAPORAN LAPANGAN: tampilkan alat tidak laik
// =====================================================================
const _reports = PAGES.reports;
PAGES.reports = async m => {
  await _reports(m);
  const bad = await run(sb.from('field_reports').select('id,equipment_issues,report_date,user_id').neq('equipment_issues', '{}').order('report_date', {ascending:false}).limit(50));
  if (bad.length) m.insertAdjacentHTML('beforeend', `<div class="card"><h2 style="margin-top:0">Instrumen tidak laik dipakai (dari laporan)</h2>${table(bad, [
    {l:'Tanggal', f:r => fmtDate(r.report_date)}, {l:'Petugas', f:r => esc(userName(r.user_id))}, {l:'Temuan', f:r => issues(r.equipment_issues)}])}</div>`);
};

// =====================================================================
// COMMAND CENTER: register instrumen
// =====================================================================
const _ccOverview = PAGES.cc_overview;
PAGES.cc_overview = async m => {
  await _ccOverview(m);
  const s = await run(sb.from('v_equipment_summary').select('*'));
  const t = k => s.reduce((a, r) => a + (r[k] || 0), 0);
  const g = m.querySelector('.kpis');
  if (g) g.insertAdjacentHTML('beforeend', `<div class="kpi"><div class="l">Instrumen laik pakai</div><div class="v">${t('boleh_dipakai')}/${t('total')}</div>
     <div class="s">${t('kedaluwarsa') ? tag(t('kedaluwarsa') + ' kedaluwarsa', 'crit') : ''} ${t('jatuh_tempo') ? tag(t('jatuh_tempo') + ' jatuh tempo', 'warn') : ''}</div></div>`);
};
PAGES.cc_field = async m => {
  const [fs, eq, sm] = await Promise.all([run(sb.from('v_field_status').select('*').order('region_id')),
    run(sb.from('v_equipment_register').select('*').order('id_instrumen')), run(sb.from('v_equipment_summary').select('*').order('tim'))]);
  const act = eq.filter(e => !e.boleh_dipakai || e.status_kalibrasi === 'Jatuh tempo 30 hari' || e.status !== 'available' && e.status !== 'procurement');
  m.innerHTML = `<h1>Kendali Operasi Lapangan</h1><div class="sub">Status petugas, posisi GPS terakhir, laporan hari ini, dan kelaikan instrumen dari Register · langsung</div>
   <div class="card">${table(fs, [{l:'Petugas', f:r => `<b>${esc(r.full_name)}</b><div class="muted" style="font-size:11px">${esc(ROLE[r.role])}</div>`}, {l:'Regional', k:'region_name'},
     {l:'Status', f:r => r.in_field ? tag('Di lapangan', 'good') : tag('Tidak aktif', 'info')},
     {l:'Posisi terakhir', f:r => r.lat ? `${fmtDT(r.last_at)}<div class="mono muted" style="font-size:11px">${r.lat.toFixed(5)}, ${r.lon.toFixed(5)} ±${num(r.accuracy_m)} m</div>` : '—'},
     {l:'Penugasan aktif', k:'active_assignments'}, {l:'Laporan hari ini', f:r => r.reports_today ? tag(r.reports_today + ' terkirim', 'good') : (r.in_field ? tag('Belum', 'warn') : '—')}])}</div>
   <div class="grid two"><div class="card"><h2 style="margin-top:0">Kelaikan instrumen per tim</h2>${table(sm, [{l:'Tim', f:r => `<b>${esc(r.tim)}</b>`},
       {l:'Laik pakai', f:r => meter(100 * r.boleh_dipakai / (r.total || 1), 'good')}, {l:'Jatuh tempo', cls:'right', k:'jatuh_tempo'}, {l:'Kedaluwarsa', cls:'right', k:'kedaluwarsa'},
       {l:'Digunakan', cls:'right', k:'digunakan'}, {l:'Rusak', cls:'right', k:'rusak'}, {l:'Perbaikan', cls:'right', k:'perbaikan'}, {l:'Dikalibrasi', cls:'right', k:'proses_kalibrasi'}])}</div>
     <div class="card"><h2 style="margin-top:0">Perlu perhatian</h2>${table(act, [{l:'Alat', f:r => `<b class="mono">${esc(r.id_instrumen)}</b>`}, {l:'Status', f:r => stt11(r) + `<div class="muted" style="font-size:11.5px">${kett11(r)}</div>`},
       {l:'Kalibrasi', f:r => `${tag(r.status_kalibrasi, CAL_KIND[r.status_kalibrasi])}<div class="muted mono" style="font-size:11px">s/d ${fmtDate(r.berlaku_sd)}</div>`},
       {l:'Boleh dipakai', f:r => r.boleh_dipakai ? tag('Ya', 'good') : tag('Tidak', 'crit')}], 'Semua instrumen laik')}</div></div>`;
};
