// LINTANG Field v2.8.3 — job hanya dari Work Order yang terbit; tautan permintaan untuk PIC, Asisten dan Data Processing
// ---------- 1. job wajib dari Work Order ----------
{ const f = window.jobForm; window.jobForm = async (woId, cat) => { await f(woId, cat); const w = $('#b_w'); if (!w) return;
    const o = w.querySelector('option[value=""]'); if (o) o.textContent = 'Pilih Work Order';
    const l = w.previousElementSibling; if (l?.tagName === 'LABEL' && !l.textContent.includes('*')) l.textContent = l.textContent.trim() + ' *';
    if (w.options.length < 2 && !$('#w283')) w.insertAdjacentHTML('afterend', '<div class="muted" id="w283" style="margin-top:6px">Belum ada Work Order yang terbit. Job dibuat dari Work Order, jadi terbitkan Work Order lebih dulu.</div>'); }; }
document.addEventListener('submit', e => { const w = $('#b_w'); if (e.target?.id !== 'jbf' || !w || w.value) return; e.preventDefault(); e.stopPropagation(); toast('Pilih Work Order lebih dulu. Job hanya dibuat dari Work Order yang terbit.', true); w.scrollIntoView({block:'center'}); }, true);

// ---------- 2. tautan permintaan untuk petugas ----------
Object.assign(TTL7, {bagi28:'Tautan permintaan'}); LIVE7.push('bagi28');
const boleh283 = () => ['field', 'dp'].includes(group());
VIEWS.bagi28 = async () => { if (!boleh283()) return show(hm7()); if (needNet()) return; let T = null; try { T = await q(sb.rpc('tautan_bagikan')); } catch (e) { console.warn(e); }
  if (!T) return void ($('#app').innerHTML = card('<h2>Tautan permintaan</h2><div class="muted">Belum tersedia di server. Hubungi Section Head.</div>'));
  if (!T.aktif || !T.kunci) return void ($('#app').innerHTML = card('<h2>Tautan permintaan</h2><div class="muted">Tautan sedang ditutup Section Head. Divisi lain belum bisa mengirim permintaan.</div>'));
  F.t18 = T; const u = url18(T.kunci);
  $('#app').innerHTML = card(`<h2>Tautan permintaan</h2><div class="muted" style="margin-bottom:10px">Bagikan ke divisi lain saat koordinasi di lapangan. Mereka mengisi tanpa akun dan tidak melihat job, peta, atau data lain. Permintaan menjadi Work Order setelah diterima Section Head.</div><textarea id="u18" rows="3" readonly aria-label="Tautan permintaan" onfocus="this.select()" style="font-size:13px">${esc(u)}</textarea><button class="y" style="margin-top:10px" onclick="bagi18()">Bagikan tautan</button><button class="ghost" style="margin-top:8px" onclick="salin18()">Salin tautan</button>`)
   + card(`<h2>Pekerjaan studio tim sendiri</h2><div class="muted" style="margin-bottom:10px">Untuk pengolahan data rutin, atau hari tanpa agenda lapangan, ajukan lewat formulir yang sama. Pilih divisi Survey &amp; Pemetaan (internal). Prioritas mengikuti klasifikasi job.</div><a style="display:block;text-align:center;padding:13px;border:1px solid color-mix(in srgb,var(--gr) 30%,#fff);border-radius:12px;text-decoration:none;font-weight:600;color:var(--ink)" href="${esc(u)}" target="_blank" rel="noopener">Ajukan Work Order</a>`); };
{ const f = VIEWS.tools; VIEWS.tools = async () => { await f(); const g = $('#app .t39'); if (!g || !boleh283() || $('#b283')) return;
    g.insertAdjacentHTML('afterbegin', `<button id="b283" onclick="show('bagi28')">${ic7('tautan', 28)}<span>Tautan permintaan<small>Bagikan ke divisi lain, atau ajukan pekerjaan studio</small></span></button>`); }; }
