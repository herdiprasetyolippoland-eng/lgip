// =====================================================================
// LINTANG Android v2.4.0
//   1. Prioritas P1 sampai P4: label, urutan, dan keterangan tenggat yang sama
//   2. Muat ulang halaman dengan menarik layar di ujung bawah atau ujung atas
// =====================================================================
document.head.insertAdjacentHTML('beforeend', `<style>
 .as.q1{border-left-color:#4E1518} .as.q2{border-left-color:#A14B43} .as.q3{border-left-color:#9DBCE4} .as.q4{border-left-color:#C3CBD6}
 .sm24{margin-top:6px;font-size:14px;font-weight:500;color:#4E1518}
 html{overscroll-behavior-y:contain}
 #tr24{position:fixed;left:50%;z-index:8;display:flex;align-items:center;gap:8px;padding:9px 16px;border-radius:20px;background:#4E1518;color:#fff;font-size:14px;font-weight:500;white-space:nowrap;box-shadow:0 2px 10px rgba(80,40,25,.25);opacity:0;pointer-events:none;transform:translate(-50%,0)}
 #tr24.on{opacity:1} #tr24.bw{bottom:calc(84px + env(safe-area-inset-bottom))} #tr24.at{top:calc(74px + env(safe-area-inset-top))}
 #tr24 svg{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:2.4;stroke-linecap:round} #tr24.jl svg{animation:p24 .8s linear infinite} @keyframes p24{to{transform:rotate(360deg)}}
 @media (prefers-reduced-motion:reduce){#tr24.jl svg{animation:none}}
</style>`);

// ---------- 1. prioritas ----------
const giliran24 = a => stepOf(a).startsWith('pic_') && stepOf(a) !== 'pic_hold' ? 1 : 0;
const sama24 = async a => { const L = (group() === 'field' ? await cacheGet('assignments') : F.bd || await cacheGet('papan')) || [], X = sebaya24(L, a), i = X.findIndex(x => x.id === a.id); return i >= 0 && X.length > 1 ? `<div class="sm24">Tenggat sama dengan ${X.length - 1} job lain. Kerjakan ke-${i + 1} dari ${X.length}.</div>` : ''; };
{ const f = window.jobForm; window.jobForm = async (...a) => { await f(...a); const D = $('#b_dd'), P = $('#b_pic'), K = $('#p12_klas'); if (!D || !P || !K || $('#pr24')) return; D.closest('.row').insertAdjacentHTML('afterend', '<div id="pr24" class="muted" role="status" style="margin-top:8px"></div>');
  const L = navigator.onLine ? await papan7().catch(() => F.bd || []) : F.bd || [], h = () => { const el = $('#pr24'); if (!el) return; const p = PK24[K.value], ini = {assigned_to:P.value, due_date:D.value, prio:p, status:'planned', work_date:$('#b_wd').value}, X = P.value && D.value ? sebaya24([...L, ini], ini) : []; el.innerHTML = p ? `<div>${prT(p)} Prioritas otomatis dari klasifikasi.</div>${X.length > 1 ? urutanHtml24(X, ini, 'PIC ini') : ''}` : ''; };
  $('#jbf').addEventListener('change', () => setTimeout(h, 30)); h(); }; }

// ---------- 2. tarik untuk memuat ulang ----------
// Baru dimulai bila halaman sudah di ujung saat jari menyentuh layar, jadi menggulir sampai bawah saja tidak memuat ulang.
const muat24 = async () => { const en = N7.st.at(-1); if (!en || !F.me) return; const isian = en.form || dirty7 || !!document.querySelector('#app form, #app textarea'), y = scrollY;
  if (!navigator.onLine) return toast('Tidak ada internet. Yang tampil data tersimpan terakhir.', true);
  sync(); await refreshData(); if (N7.st.at(-1) !== en) return; if (isian) return toast('Data diperbarui. Isian Anda tetap di tempatnya.'); en.y = y; await go7(en, 'back'); toast('Halaman diperbarui'); };
{ const el = document.createElement('div'); el.id = 'tr24'; el.setAttribute('role', 'status'); document.body.append(el); const BTS = 90, IK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20 11a8 8 0 1 0-2.3 6.3M20 5v6h-6"/></svg>'; let t = null, sibuk = false;
  const ujung = () => { const d = document.documentElement; return {at:scrollY <= 1, bw:scrollY + innerHeight >= d.scrollHeight - 2}; }, tutup = () => { el.className = ''; };
  addEventListener('touchstart', e => { t = null; if (sibuk || !F.me || e.touches.length > 1 || !(e.target.closest?.('#app') || [document.body, document.documentElement].includes(e.target)) || e.target.closest('.leaflet-container,canvas,video,input[type=range],select')) return; for (let n = e.target; n && n.id !== 'app'; n = n.parentElement) if (n.scrollHeight > n.clientHeight + 4 && /auto|scroll/.test(getComputedStyle(n).overflowY)) return;
    t = {x:e.touches[0].clientX, y:e.touches[0].clientY, u:ujung(), a:null, ok:false}; }, {passive:true});
  addEventListener('touchmove', e => { if (!t) return; if (e.touches.length > 1) { t = null; return tutup(); } const dy = e.touches[0].clientY - t.y, dx = Math.abs(e.touches[0].clientX - t.x), a = dy < 0 ? 'bw' : 'at', j = Math.abs(dy), u = ujung(); if (!t.a) { if (j < 14) return; if (dx > j || !t.u[a]) { t = null; return; } t.a = a; }
    if (a !== t.a || !u[a]) { t.ok = false; return tutup(); } t.ok = j >= BTS; el.className = `on ${a}`; el.innerHTML = IK + (t.ok ? 'Lepas untuk memuat ulang' : 'Tarik lagi untuk memuat ulang'); }, {passive:true});
  const lepas = async () => { const x = t; t = null; if (!x?.ok) return tutup(); sibuk = true; el.className = `on jl ${x.a}`; el.innerHTML = IK + 'Memuat ulang…'; try { await muat24(); } catch (e) { toast(idn(e.message), true); } finally { sibuk = false; tutup(); } };
  addEventListener('touchend', lepas); addEventListener('touchcancel', () => { t = null; if (!sibuk) tutup(); }); }
{ const f = window.bukaN8; window.bukaN8 = async (k, ...r) => k === 'kapasitas' ? toast('Rinciannya di Portal, menu Kesehatan sistem.') : f(k, ...r); }
