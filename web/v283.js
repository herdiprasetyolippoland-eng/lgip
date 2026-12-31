// LINTANG Portal v2.8.3 — job hanya dari Work Order yang terbit; tautan permintaan untuk petugas; tautan Ruang kendali
const u283 = k => new URL('permintaan.html#k=' + k, location.origin + location.pathname.replace(/[^/]*$/, '')).href;
const salin283 = async (u, apa) => { try { await navigator.clipboard.writeText(u); toast(apa + ' disalin'); } catch (e) { form(apa, [{type:'html', html:`<textarea rows="3" readonly onfocus="this.select()">${esc(u)}</textarea><p class="muted">Tekan Ctrl+C untuk menyalin.</p>`}], async () => {}, 'Tutup'); } };

// ---------- 1. job wajib dari Work Order ----------
{ const f = window.assignForm; window.assignForm = async (id, pre = {}) => { await f(id, pre); const w = $('#f_work_order_id'); if (!w || id) return;
    w.required = true; const l = document.querySelector('label[for="f_work_order_id"]') || w.closest('div')?.querySelector('label'); if (l) l.textContent = 'Work Order *';
    if (![...w.options].some(o => o.value) && !$('#w283')) w.insertAdjacentHTML('afterend', '<div class="hint" id="w283">Belum ada Work Order yang terbit. Job dibuat dari Work Order, jadi terbitkan Work Order lebih dulu.</div>'); }; }

// ---------- 2. tautan permintaan untuk PIC, Asisten dan Data Processing ----------
{ const f = PAGES.workorders; PAGES.workorders = async m => { await f(m); if (isSH() || !is('data_processor', 'surveyor', 'asisten_surveyor') || S.page !== 'workorders' || m.querySelector('#k283')) return;
    const {data:T, error} = await sb.rpc('tautan_bagikan'); if (error || !T || S.page !== 'workorders' || m.querySelector('#k283')) return;
    S.u283 = T.aktif && T.kunci ? u283(T.kunci) : null;
    (m.querySelector('.sub') || m.querySelector('h1')).insertAdjacentHTML('afterend', `<div class="card" id="k283"><h2>Tautan permintaan</h2>${S.u283
      ? `<p>Bagikan ke divisi lain saat koordinasi di lapangan. Mereka mengisi tanpa akun dan tidak melihat job, peta, atau data lain. Untuk pengolahan data rutin atau pekerjaan studio tim sendiri, buka formulir dan pilih divisi Survey &amp; Pemetaan (internal). Permintaan menjadi Work Order setelah diterima Section Head.</p><div class="toolbar"><button onclick="salin283(S.u283, 'Tautan permintaan')">Salin tautan</button><button class="ghost" onclick="window.open(S.u283, '_blank', 'noopener')">Ajukan Work Order</button></div>`
      : '<p class="muted">Tautan sedang ditutup Section Head. Divisi lain belum bisa mengirim permintaan.</p>'}</div>`); }; }

// ---------- 3. tautan Ruang kendali hanya lihat, tanpa akun (v2.8.4) ----------
const k284 = k => new URL('kendali.html#k=' + k, location.origin + location.pathname.replace(/[^/]*$/, '')).href;
window.cc283 = async () => { const {data:T, error} = await sb.rpc('tautan_kendali'); if (error || !T) return toast('Tautan Ruang kendali belum tersedia di server.', true); S.t284 = T; const u = k284(T.kunci);
  form('Tautan Ruang kendali', [{type:'html', html:`<p>Untuk pemantau yang belum punya akun, misalnya Head of Masterplanning. Pemegang tautan melihat ringkasan Ruang kendali: jumlah job, kesiapan tim, dan daftar job aktif. Mereka tidak melihat posisi petugas, berkas ukur, atau KPI perorangan, dan tidak bisa mengubah apa pun.</p>
    <p>Status: <b>${T.aktif ? 'Dibuka' : 'Ditutup'}</b>${T.dibuka ? `. Sudah dibuka ${num(T.dibuka)} kali, terakhir ${fmtDT(T.dibuka_at)}` : ''}.</p>
    ${T.aktif ? `<label for="u284">Tautan</label><textarea id="u284" rows="3" readonly onfocus="this.select()">${esc(u)}</textarea><p class="muted">Kirim hanya ke orang yang dituju. Siapa pun yang memegang tautan ini bisa membukanya.</p>` : '<p class="muted">Selama ditutup, tautan tidak menampilkan apa pun.</p>'}
    <div class="toolbar"><button type="button" class="ghost" onclick="atur284({p_aktif:${!T.aktif}})">${T.aktif ? 'Tutup tautan' : 'Buka tautan'}</button>${T.aktif ? '<button type="button" class="ghost" onclick="atur284({p_ganti:true})">Ganti tautan</button>' : ''}</div>
    ${T.aktif ? '<p class="muted">Ganti bila tautan tersebar ke orang lain. Tautan lama langsung tidak berlaku.</p>' : ''}`}], async () => { if (T.aktif) await salin283(u, 'Tautan Ruang kendali'); }, T.aktif ? 'Salin tautan' : 'Tutup'); };
window.atur284 = async a => { const {error} = await sb.rpc('tautan_kendali', a); if (error) return toast(error.message, true); toast(a.p_ganti ? 'Tautan diganti. Tautan lama tidak berlaku lagi' : a.p_aktif ? 'Tautan dibuka' : 'Tautan ditutup'); cc283(); };
{ const f = switchApp; switchApp = window.switchApp = function (a) { f(a); if (a !== 'cc' || !isSH() || $('#cc283')) return;
    $('#nav').insertAdjacentHTML('beforeend', '<div class="grp">Bagikan</div><a href="#" id="cc283">Tautan Ruang kendali</a>'); $('#cc283').onclick = e => { e.preventDefault(); cc283(); }; }; }
