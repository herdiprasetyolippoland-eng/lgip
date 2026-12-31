// LINTANG Field v2.8.6 — enam penyesuaian tampilan yang disetujui Section Head (28 Des 2026)
//   1. Kepala beranda diringkas: logo LippoLand dan nama platform tetap, disusun berdampingan.
//   2. Kepala layar hanya menampilkan nama pengguna (label peran disembunyikan, nama tidak lagi terpotong).
//   3. Alur kerja: tahap yang kosong dilipat.
//   4. Kartu job milik PIC menampilkan lokasi blok, bukan nama PIC itu sendiri.
//   5. Detail job: Data kerja, Tahap job dan Riwayat dilipat; ketuk judulnya untuk membuka.
//   6. Layar job: tautan kecil "Job tanpa pengukuran lapangan" menjadi tombol.
document.head.insertAdjacentHTML('beforeend', `<style>
 #hd1{padding-top:10px!important;padding-bottom:4px!important} #hd1 b{display:grid!important;grid-template-columns:auto minmax(0,1fr);column-gap:10px;row-gap:0!important;align-items:center;font-size:14px!important;line-height:1.2!important} #hd1 b img{grid-row:1 / span 2;height:36px!important} #hd1 b small{grid-column:2;margin-top:1px!important;font-size:12.5px}
 #hsub .rl23{display:none!important} #hsub{min-width:0} #hsub [translate="no"]{display:block;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
 .lp86:not(.buka) .fr.nol{display:none!important} .tg86{display:block;width:100%;min-height:44px;margin-top:6px;padding:8px 2px;background:transparent!important;color:var(--ink2,var(--ink))!important;border:0!important;text-align:left;font-size:13.5px;font-weight:500}
 .ld86>.jd86{display:flex;align-items:center;justify-content:space-between;gap:10px;width:100%;min-height:44px;margin:0;padding:0;background:transparent!important;color:var(--ink)!important;border:0!important;text-align:left;cursor:pointer} .ld86>.jd86 h2{margin:0} .ld86>.jd86 i{flex:none;width:10px;height:10px;border-right:2px solid var(--ink2,#51607A);border-bottom:2px solid var(--ink2,#51607A);transform:rotate(45deg);margin-right:6px;transition:transform .15s} .ld86.buka>.jd86 i{transform:rotate(-135deg)}
 .ld86:not(.buka)>:not(.jd86):not(.rk86){display:none!important} .ld86 .rk86{margin-top:2px} .ld86.buka>.rk86.auto{display:none}
</style>`);
window.ukur81?.(); try { ukur81(); } catch (e) { /* kepala belum siap */ }
const S86 = {alur:false, det:new Set()};
const rapi86 = () => { const A = $('#app'); if (!A) return;
  // 3. alur kerja
  for (const c of A.querySelectorAll('.card')) { const nol = c.querySelectorAll(':scope > .fr.nol'); if (!nol.length || c.querySelector('.tg86')) continue; const ada = c.querySelectorAll(':scope > .fr:not(.nol)').length;
    c.classList.add('lp86'); c.classList.toggle('buka', S86.alur); const b = document.createElement('button'); b.type = 'button'; b.className = 'tg86';
    const t = () => { b.textContent = S86.alur ? 'Sembunyikan tahap yang kosong' : `${ada ? '' : 'Belum ada job di tahap mana pun. '}Tampilkan ${nol.length} tahap yang kosong`; b.setAttribute('aria-expanded', S86.alur); }; t(); b.onclick = () => { S86.alur = !S86.alur; c.classList.toggle('buka', S86.alur); t(); }; nol[nol.length - 1].after(b); }
  // 4. kartu job milik PIC: lokasi blok
  if (F.me && group() === 'field') { const K = [...A.querySelectorAll('.card[onclick^="jobD7("]:not([data-l86])')]; if (K.length) { K.forEach(k => k.dataset.l86 = '1'); cacheGet('assignments').then(as => { for (const k of K) { const id = (k.getAttribute('onclick').match(/jobD7\('([^']+)'/) || [])[1], a = (as || []).find(x => x.id === id), s = k.querySelector('.jl7 span'); if (!a || !s || a.assigned_to !== F.me.id) continue; const l = (typeof blok14 === 'function' ? blok14(a)?.name : null) || a.location_text; if (l) s.textContent = l; } }).catch(() => {}); } }
  // 5. detail job: lipat Data kerja, Tahap job, Riwayat
  if (F.tab === 'jobd') for (const c of A.querySelectorAll(':scope > .card:not(.ld86)')) { const h = c.querySelector(':scope > h2, :scope > .hd7 h2'); if (!h || !/^(Data kerja|Tahap job|Riwayat)/.test(h.textContent.trim())) continue; const k = h.textContent.trim(), kepala = h.parentElement === c ? h : h.parentElement;
    const j = document.createElement('button'); j.type = 'button'; j.className = 'jd86'; kepala.before(j); j.append(kepala, document.createElement('i')); c.classList.add('ld86');
    const peringatan = c.querySelector('.warn, .bad, .al8, [class*="warn"]'), n = j.nextElementSibling; if (peringatan && peringatan.parentElement === c) peringatan.classList.add('rk86'); else if (n && n.textContent.trim().length < 90 && !n.querySelector('button, input, select')) n.classList.add('rk86');
    const buka = S86.det.has(k); c.classList.toggle('buka', buka); j.setAttribute('aria-expanded', buka); j.onclick = () => { const b = !c.classList.contains('buka'); c.classList.toggle('buka', b); j.setAttribute('aria-expanded', b); b ? S86.det.add(k) : S86.det.delete(k); }; }
  // 6. tautan kecil menjadi tombol
  for (const a of A.querySelectorAll('.muted > a[onclick^="jobForm(null"]')) { const d = a.parentElement, b = document.createElement('button'); b.type = 'button'; b.className = 'ghost'; b.style.marginBottom = '12px'; b.textContent = '+ ' + a.textContent.trim(); b.setAttribute('onclick', a.getAttribute('onclick').replace(/;?\s*return false;?/, '')); a.remove(); d.after(b); } };
{ let t = 0; const o = new MutationObserver(() => { if (t) return; t = requestAnimationFrame(() => { t = 0; o.disconnect(); try { rapi86(); } catch (e) { console.warn(e); } o.observe($('#app'), {childList:true, subtree:true}); }); }); if ($('#app')) o.observe($('#app'), {childList:true, subtree:true}); }
