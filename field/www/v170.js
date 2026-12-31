// =====================================================================
// LINTANG Android v1.7.0
//   1. Kunci versi: aplikasi yang belum diperbarui hanya bisa mengunduh versi baru dan mengirim data yang menunggu
//   2. Setiap permintaan ke server menyebut versi aplikasi, dan server menolak penulisan dari APK lama
// =====================================================================
const hp17 = () => { const u = navigator.userAgent, a = (u.match(/Android ([\d.]+)/) || [])[1], m = (u.match(/Android [\d.]+; ([^;)]+?)(?: Build|\)|;)/) || [])[1]; return asli14() ? `Aplikasi Android ${a || ''} ${m && m !== 'K' ? m : ''}`.trim() : 'Peramban'; };
{ const f = window.lgFetch; window.lgFetch = (u, o = {}) => { if (asli14() && String(u?.url || u).includes('/rest/v1/')) { const h = new Headers(o.headers || {}); h.set('X-Client-Info', `lgip-android/${CFG.VERSION}${F.syncing ? ';antre' : ''}`); o = {...o, headers:h}; } return f(u, o); }; }

const K17 = {d:null, form:false};
const muat17 = async () => { if (navigator.onLine) try { const {data, error} = await sb.rpc('versi_android'); if (!error && data?.versi) { K17.d = data; if (DB.db) await cacheSet('versi17', data); } } catch (e) { console.warn(e); } if (!K17.d && DB.db) K17.d = await cacheGet('versi17') || null; return K17.d; };
// versi yang wajib, dan versi baru yang ditawarkan selama masa tunggu (v3.18.0)
const tunggu17 = () => K17.d?.baru && Date.now() < +new Date(K17.d.wajib), wajib17 = () => K17.d?.baru && !tunggu17() ? K17.d.baru : K17.d?.versi, baru17 = () => K17.d?.baru || K17.d?.versi;
const lama17 = () => !!K17.d && K17.d.aktif !== false && urut14(wajib17()) > urut14(CFG.VERSION), ada17 = () => !!K17.d && urut14(baru17()) > urut14(CFG.VERSION);
const url17 = async d => { const u = d?.url_baru || d?.url || ''; return u.startsWith(AL20.APK_URL) ? u : (await apk81())?.url || ''; };
const gembok17 = async () => {
  // tanpa sinyal tidak dikunci: PIC tetap bisa mengukur, kuncinya berlaku begitu HP tersambung
  if (!lama17() || !navigator.onLine) { $('#k17')?.remove(); document.body.classList.remove('k17'); return tawar17(); }
  if (dirty7 && N7.st.at(-1)?.form) { if (!K17.form) toast(`Versi ${wajib17()} tersedia. Selesaikan isian ini, lalu perbarui aplikasi.`); K17.form = true; return; } K17.form = false;
  const n = F.me ? (await myOutbox()).length : 0, a = asli14(), on = navigator.onLine;
  $('#k17')?.remove(); document.body.classList.add('k17'); document.body.insertAdjacentHTML('beforeend', `<div id="k17" role="dialog" aria-modal="true" aria-labelledby="k17j"><div><img src="icon.svg" alt="" width="84" height="84"><h1 id="k17j">Perbarui LINTANG untuk melanjutkan</h1><p>Versi di HP ini <b>${esc(CFG.VERSION)}</b>. Versi terbaru <b>${esc(baru17())}</b>.</p>
   ${a ? '<ol><li>Ketuk <b>Unduh versi baru</b>, tunggu sampai selesai.</li><li>Buka berkas yang terunduh, lalu ketuk <b>Instal</b> atau <b>Perbarui</b>.</li><li>Buka LINTANG lagi dan lanjutkan pekerjaan.</li></ol><p class="kr17">Jangan hapus aplikasi lama. Pasang di atasnya supaya data di HP tetap ada.</p>' : '<p>Muat ulang halaman ini untuk memakai versi terbaru.</p>'}
   ${on ? '' : '<p class="kr17"><b>Tidak ada sinyal.</b> Sambungkan internet untuk memperbarui.</p>'}<button type="button" class="y" id="k17u" ${on ? '' : 'disabled'} onclick="perbarui17()">${a ? 'Unduh versi baru' : 'Muat ulang'}</button>
   ${n ? `<p>${n} data belum terkirim. Data ini tetap aman saat aplikasi diperbarui, dan boleh dikirim dulu.</p><button type="button" class="ghost" id="k17s" ${on ? '' : 'disabled'} onclick="kirim17(this)">Kirim ${n} data sekarang</button>` : ''}
   <button type="button" class="ghost" onclick="periksa17(this)">Periksa lagi</button></div></div>`); $('#k17u')?.focus({preventScroll:true}); };
// tawaran memperbarui: muncul sendiri sekali sehari, tidak memotong isian yang sedang dibuka
const tawar17 = async () => { if (!F.me || !navigator.onLine || lama17() || !ada17() || !tunggu17() || $('#t17') || dirty7 || F.tab === 'gbr316') return; const h = `${baru17()}|${today()}`; if (await cacheGet('tawar17') === h) return; await cacheSet('tawar17', h); const n = (await myOutbox()).length;
  document.body.insertAdjacentHTML('beforeend', `<div class="lm51" id="t17"><div role="dialog" aria-modal="true" aria-labelledby="t17j"><h2 id="t17j">LINTANG versi ${esc(baru17())} tersedia</h2><p>Perbarui selagi ada sinyal. Mulai ${new Date(K17.d.wajib).toLocaleDateString('id-ID', {weekday:'long', day:'numeric', month:'long'})} versi lama tidak bisa dipakai lagi.</p><p>Pasang di atas versi lama. Data di HP tetap ada${n ? `, termasuk ${n} yang belum terkirim` : ''}.</p><button type="button" class="y" data-a="ya">Perbarui sekarang</button><button type="button" class="ghost" data-a="nanti">Nanti</button></div></div>`);
  $('#t17').onclick = e => { const a = e.target.closest('[data-a]')?.dataset.a; if (!a) return; $('#t17').remove(); if (a === 'ya') perbarui17(); }; $('#t17 .y').focus({preventScroll:true}); };
window.perbarui17 = async () => { if (asli14()) { const u = await url17(K17.d); return u ? window.open(u, '_blank') : toast('Tautan unduh belum terbaca. Coba lagi sebentar.', true); }
  const b = $('#k17u'); if (b) b.disabled = true; await Promise.all(['./', 'index.html', 'config.js', 'sw.js', ...[...document.scripts].map(s => s.getAttribute('src')).filter(Boolean)].map(x => fetch(x, {cache:'reload'}).catch(() => {}))); location.reload(); };
window.kirim17 = async b => { b.disabled = true; try { await sync(); } finally { gembok17(); } };
window.periksa17 = async b => { b.disabled = true; await muat17(); await gembok17(); };
const jaga17 = async () => { await muat17(); await gembok17(); };

// diperiksa saat aplikasi dibuka, sebelum masuk, setiap pindah layar, saat sinyal kembali dan tiap 10 menit
{ const f = go7; go7 = window.go7 = async (...a) => { const r = await f(...a); if (K17.d) await gembok17(); return r; }; }
{ const f = window.bukaN8; window.bukaN8 = async (k, ...r) => { if (k !== 'versi') return f(k, ...r); await jaga17(); if (!lama17() && ada17()) return perbarui17(); if (!lama17()) { toast('Aplikasi ini sudah versi terbaru'); show(hm7()); } }; }
{ const f = net; net = window.net = function () { f(); if ($('#k17')) gembok17(); }; }
(async () => { for (let i = 0; i < 60 && !DB.db; i++) await new Promise(r => setTimeout(r, 100)); jaga17(); })();
addEventListener('online', jaga17); addEventListener('offline', () => { if ($('#k17')) gembok17(); }); document.addEventListener('visibilitychange', () => { if (!document.hidden) jaga17(); }); setInterval(jaga17, 6e5);
navigator.storage?.persist?.().catch(() => {});
document.head.insertAdjacentHTML('beforeend', `<style>
 body.k17{overflow:hidden} #k17{position:fixed;inset:0;z-index:9000;background:#fff;color:#0A0F16;overflow:auto;display:flex;padding:calc(env(safe-area-inset-top) + 24px) 22px 32px} #k17>div{margin:auto;width:100%;max-width:460px} #k17 img{display:block;border-radius:19px}
 #k17 h1{font-size:27px;line-height:1.18;letter-spacing:-.015em;margin:18px 0 8px} #k17 p{margin:0 0 12px;font-size:16px;line-height:1.5} #k17 ol{margin:4px 0 14px;padding-left:24px;font-size:16px;line-height:1.5} #k17 li{margin-bottom:8px;padding-left:4px} #k17 .kr17{background:#FFF1C9;color:#4A3300;border-radius:10px;padding:11px 14px} #k17 button{width:100%;min-height:54px;margin:4px 0 10px} #toast{z-index:9100!important}
</style>`);
