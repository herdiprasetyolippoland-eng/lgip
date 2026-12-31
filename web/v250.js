// =====================================================================
// LINTANG Portal v2.5.0 — tema LINTANG (v3.27.0; sebelumnya Korporat biru)
//   1. Mahogany dan coral LippoLand di atas latar ivory, huruf Roboto, kartu bersudut lembut; relief kontur 3D tetap
//   2. Empat karakter peran seperti di Android: warna aksen dan gambar alat ukurnya
//   3. Beranda: sapaan berkarakter, lalu kisi pintasan ke semua modul
//   4. Halaman masuk: server diperiksa lebih dulu, baru email kantor dan kata sandi
//   Tema Putih dan Militer tetap bisa dipilih di menu akun. Warna status (baik, peringatan, kritis) tidak diubah.
// =====================================================================
{
  // alat ukur khas tiap peran, sama dengan field/www/v230.js: jaring kontrol, permukaan TIN, total station, rambu dan nivo
  const KR25 = {
    sh: '<path d="M12 74 44 22 84 50 112 16M12 74l72-24M44 22l68-6M84 50l20 28-92-4"/><g class="a"><circle cx="44" cy="22" r="6"/><circle cx="84" cy="50" r="6"/><circle cx="12" cy="74" r="5"/><circle cx="112" cy="16" r="5"/><circle cx="104" cy="78" r="5"/></g>',
    dp: '<path d="M8 58 36 40l26 14 24-22 28 14M8 58l26 22 28-26 24 24 28-32M36 40l-2 40M62 54l24 24M86 32v46"/><g class="a"><path d="M8 36l28-18 26 14 24-22 28 14"/></g>',
    pic: '<path d="M58 56 38 88M66 56l20 32M62 56v32M48 56h28"/><rect x="48" y="24" width="28" height="26" rx="4"/><path d="M52 24v-8h20v8M44 32v12M80 32v12"/><g class="a"><circle cx="62" cy="37" r="7"/><path d="M69 37h43" stroke-dasharray="5 5"/></g>',
    ast: '<path d="M84 8h16v80H84z"/><path d="M28 60 14 88M36 60l14 28M32 60v28M18 44h28v12H18z"/><g class="a"><path d="M84 18h8v8h-8M92 34h8v8h-8M84 50h8v8h-8M92 66h8v8h-8"/><path d="M46 50h38" stroke-dasharray="5 5"/></g>'};
  const PERAN25 = {team_leader: 'sh', admin: 'sh', head_geodetic: 'sh', executive: 'sh', data_processor: 'dp', surveyor: 'pic', asisten_surveyor: 'ast'};
  const kr25 = () => PERAN25[S.me?.role] || 'sh';
  const korp25 = () => document.body.classList.contains('korp');

  document.head.insertAdjacentHTML('beforeend', `<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Roboto:wght@400;500;700&family=Roboto+Mono:wght@400;500&display=swap"><style>
 body.korp{--sans:Roboto,"Open Sans",system-ui,"Segoe UI",Arial,sans-serif;--cond:Roboto,"Open Sans",system-ui,sans-serif;--mono:"Roboto Mono",ui-monospace,monospace;--radius:12px;--h1:#4E1518;--h2:#7A2427;--rc:#D9361F;--ra:#F5D08A;font-family:var(--sans)}
 body.korp[data-kr=dp]{--rc:#0A7C88;--ra:#5EE0E6} body.korp[data-kr=pic]{--rc:#1B7A41;--ra:#B4E455} body.korp[data-kr=ast]{--rc:#B04A17;--ra:#FFB273}
 body.korp.mil.paper,body.korp.mil.paper.ops{--bg:#FBF7F0;--panel:#FFFFFF;--panel2:#FCF9F3;--line:#E6DACB;--line2:#F0E8DC;--ink:#241718;--ink2:#4A3A38;--ink3:#64524E;--link:#671F22;--field:#FFFFFF;--hover:#FAEFE4;--btn:#671F22;--btn-ink:#FFFFFF;--chip:#F3EADF;--nav-on:#F8E7DC;--map:#EAE2D6}
 .korp #lat13{opacity:.55}
 .korp h1,.korp h2,.korp h3,.korp .login b{font-family:var(--sans);font-weight:700;letter-spacing:0} .korp.mil h1{font-size:clamp(22px,2vw,27px)} .korp .sub,.korp .muted,.korp label{color:var(--ink3)} .korp label{font-weight:400}
 .korp button{font-family:var(--sans);font-weight:500;border-radius:10px} .korp input,.korp select,.korp textarea{border-radius:10px;font-family:var(--sans)}
 /* kepala: pita mahogany dengan garis kontur */
 .korp.paper.mil header,.korp.paper.mil.ops header{background:linear-gradient(100deg,var(--h1),var(--h2));border-bottom:0;color:#fff;box-shadow:0 1px 6px rgba(78,21,24,.25)}
 .korp.paper.mil header::before{content:"";position:absolute;inset:0;pointer-events:none;opacity:.16;background:repeating-radial-gradient(ellipse 60% 190% at 86% 130%,transparent 0 17px,#fff 17px 18px)} .korp.paper.mil header{position:relative} .korp.paper.mil header>*{position:relative}
 .korp.paper.mil header .brand,.korp.paper.mil header .brand .bn{color:#fff} .korp.paper.mil header .brand .bn{font-family:var(--sans);font-weight:500} .korp.paper.mil header .brand small{color:#F6E4D8}
 .korp.paper.mil .ib,.korp.paper.mil .bell{border-color:#FFFFFF66;color:#fff;border-radius:10px;background:#FFFFFF14} .korp.paper.mil .ib:hover{background:#FFFFFF2E}
 .korp.paper #ks13,.korp.paper #ks13 button{color:#fff} .korp.paper #ks13 button{font-family:var(--sans)} .korp.paper #ks13 time small{color:#F6E4D8}
 /* menu kiri */
 .korp.paper.mil nav,.korp.paper.mil.ops nav{background:#fff;border-right-color:var(--line)} .korp.paper.mil nav a,.korp.paper.mil.ops nav a{font:500 15.5px var(--sans);color:var(--ink2);border-radius:10px;margin:1px 10px;padding:10px 12px}
 .korp.paper.mil nav a:hover{background:var(--hover);color:var(--ink)} .korp.paper.mil nav a.on{background:var(--nav-on);color:#671F22;font-weight:700;box-shadow:inset 4px 0 0 var(--rc)} .korp.paper.mil nav a.on::after{display:none}
 .korp.paper.mil nav a.on .no14{background:#671F22;color:#fff;border-color:#671F22} .korp.paper.mil nav .f14+.f14::before{background:#DCC8B8} .korp.paper .mn13b{color:var(--ink3);border-top-color:var(--line);font-family:var(--sans)} .korp .n14{background:#F8E7DC;color:var(--ink)}
 /* kartu, tombol pilihan, bilah bawah */
 .korp.paper.mil .card,.korp.paper.mil.ops .card,.korp.paper.mil.ops .pn{border-color:#E8DDCF;border-radius:14px;box-shadow:0 1px 3px rgba(80,40,25,.07)}
 .korp.paper.mil .segm button.on,.korp.paper.mil .d12 button.on{background:#671F22;color:#fff} .korp button.ghost{border-color:#CDA99B;color:#671F22}
 .korp.paper.mil #bb7{background:#fff;border-top-color:var(--line);box-shadow:0 -2px 10px rgba(80,40,25,.08)} .korp.paper.mil #bb7 button{color:var(--ink3);font-family:var(--sans)} .korp.paper.mil #bb7 button.on{color:#671F22;border-top-color:var(--rc);font-weight:700}
 .korp.paper.mil .leaflet-bar a,.korp.paper.mil .leaflet-control-layers{border-color:var(--line);color:var(--ink)} .korp.paper.mil .leaflet-bar a:hover,.korp.paper .tk13 button:hover{background:var(--hover)} .korp.paper.mil .leaflet-control-attribution a,.korp.paper .k12 .bk{color:#671F22}
 .korp.paper.mil .d12 button:hover,.korp.paper.mil .l12 button:hover,.korp.paper.mil .j12:hover,.korp.paper.mil .v12 button:hover{background:var(--hover)!important} .korp.paper .v12 button.on{color:var(--link);font-weight:700}
 .korp .tm13 button[data-t=korporat] i{background:linear-gradient(135deg,#4E1518 50%,#FBF7F0 50%)}
 /* sapaan berkarakter dan kisi pintasan di Beranda */
 #hero25{position:relative;overflow:hidden;display:flex;align-items:center;gap:18px;margin:0 0 14px;padding:20px 24px;border-radius:16px;color:#fff;background:linear-gradient(100deg,var(--h1),var(--h2));box-shadow:0 2px 10px rgba(78,21,24,.22)}
 #hero25::before{content:"";position:absolute;inset:0;opacity:.18;background:repeating-radial-gradient(ellipse 70% 150% at 92% 120%,transparent 0 15px,#fff 15px 16px)}
 #hero25>*{position:relative} #hero25 div{flex:1;min-width:0} #hero25 small{display:inline-block;font:500 12.5px var(--sans);letter-spacing:.04em;text-transform:uppercase;color:var(--h1);background:var(--ra);border-radius:999px;padding:3px 11px;margin-bottom:8px}
 #hero25 b{display:block;font:700 clamp(21px,2.1vw,28px)/1.2 var(--sans);text-wrap:balance} #hero25 span{display:block;margin-top:4px;font-size:14.5px;color:#F6E4D8}
 #hero25 svg{flex:0 0 auto;width:clamp(96px,11vw,150px);fill:none;stroke:#fff;stroke-width:3;stroke-linecap:round;stroke-linejoin:round} #hero25 svg .a{stroke:var(--ra)} #hero25 svg .a circle{fill:var(--ra)}
 #pt25{display:grid;grid-template-columns:repeat(auto-fill,minmax(118px,1fr));gap:10px;margin:0 0 16px} #pt25 button{display:flex;flex-direction:column;align-items:center;justify-content:center;gap:8px;min-height:92px;padding:12px 8px;background:#fff;color:var(--ink);border:1px solid #E8DDCF;border-radius:14px;font:500 14px/1.25 var(--sans);text-align:center;box-shadow:0 1px 3px rgba(80,40,25,.06)}
 #pt25 button:hover{background:var(--hover);border-color:#CDA99B} #pt25 button:focus-visible{outline:3px solid var(--ra);outline-offset:2px} #pt25 i{display:grid;place-items:center;width:42px;height:42px;border-radius:12px;background:#F8E7DC;color:#671F22;font:700 17px var(--sans);font-style:normal} #pt25 i svg{width:22px;height:22px;stroke:currentColor}
 body:not(.korp) #hero25,body:not(.korp) #pt25{display:none} .korp h1.h25{position:absolute;left:-9999px}
 /* halaman masuk */
 #srv25{display:flex;align-items:center;gap:10px;margin:14px 0 4px;padding:10px 12px;border:1px solid var(--line);border-radius:10px;background:var(--panel2);font-size:13.5px;color:var(--ink2)} #srv25 i{flex:0 0 10px;height:10px;border-radius:50%;background:#A3958C} #srv25.ok i{background:var(--good)} #srv25.gagal i{background:var(--crit)} #srv25 b{display:block;color:var(--ink);font-weight:500} #srv25 span{overflow-wrap:anywhere}
 .korp .login.card{border-radius:16px;border-top:5px solid #671F22;box-shadow:0 8px 30px rgba(78,21,24,.16)} .korp .login h1{color:#4E1518}
 @media(max-width:760px){#hero25{padding:16px;gap:10px} #hero25 svg{width:84px} #pt25{grid-template-columns:repeat(3,1fr);gap:8px} #pt25 button{min-height:84px;font-size:13px}}
 @media print{#hero25,#pt25{display:none}}
</style>`);

  // ---------- karakter peran ----------
  { const f = applyTheme; applyTheme = function () { f(); document.body.dataset.kr = kr25(); }; }

  // ---------- Beranda: sapaan dan kisi pintasan ----------
  const SAPA25 = {sh: 'Section Head', dp: 'Data Processing', pic: 'PIC Surveyor', ast: 'Asisten Surveyor'};
  const beranda25 = () => {
    const m = document.querySelector('main'); if (!m || !S.me) return;
    const h = [...m.querySelectorAll('h1')].find(x => berjudul(x, 'Selamat datang'));
    if (!h) { document.getElementById('hero25')?.remove(); document.getElementById('pt25')?.remove(); return; }
    if (document.getElementById('hero25')) return;
    document.body.dataset.kr = kr25();
    const k = kr25(), nama = esc(S.me.full_name || ''), peran = esc(ROLE[S.me.role] || SAPA25[k]), tim = S.me.region_id ? esc(regName(S.me.region_id)) : 'Semua wilayah';
    h.classList.add('h25'); let jangkar = h; while (jangkar.parentElement && jangkar.parentElement !== m) jangkar = jangkar.parentElement;   // sapaan selebar halaman, di atas baris judul
    jangkar.insertAdjacentHTML('beforebegin', `<div id="hero25"><div><small>${peran}</small><b>Selamat datang, ${nama}</b><span>${tim} · ${new Date().toLocaleDateString('id-ID', {weekday: 'long', day: 'numeric', month: 'long', year: 'numeric'})}</span></div>${window.beranda27?.() || `<svg viewBox="0 0 122 94" aria-hidden="true">${KR25[k]}</svg>`}</div>`);
    const L = [...document.querySelectorAll('nav a')].filter(a => !a.classList.contains('on') && a.offsetParent !== null && a.textContent.trim());
    if (!L.length) return;
    const kisi = document.createElement('div'); kisi.id = 'pt25'; kisi.setAttribute('role', 'navigation'); kisi.setAttribute('aria-label', 'Pintasan modul');
    L.forEach(a => { const b = document.createElement('button'); b.type = 'button'; const sv = a.querySelector('svg'), no = a.querySelector('.no14'); const t = [...a.childNodes].filter(n => n.nodeType === 3 || (n.nodeType === 1 && !n.matches('svg,.no14'))).map(n => n.textContent).join(' ').replace(/\s+/g, ' ').trim() || a.textContent.replace(/^\s*\d+\s*/, '').trim();
      b.innerHTML = `<i>${sv ? sv.outerHTML : esc(no ? no.textContent.trim() : t[0])}</i>${esc(t)}`; b.onclick = () => a.click(); kisi.append(b); });
    document.getElementById('hero25').insertAdjacentElement('afterend', kisi);
  };

  // ---------- halaman masuk: server diperiksa dulu ----------
  const masuk25 = () => {
    const f = document.getElementById('lf'); if (!f || document.getElementById('srv25')) return;
    let host = ''; try { host = new URL(CFG.SUPABASE_URL).host; } catch (e) { host = ''; }
    f.insertAdjacentHTML('beforebegin', `<div id="srv25" role="status"><i></i><div><b>${esc(CFG.SERVER_NAMA || 'Server LINTANG')}</b><span>Memeriksa ${esc(host)}…</span></div></div>`);
    const kotak = document.getElementById('srv25'), tulis = (kelas, t) => { kotak.className = kelas; kotak.querySelector('span').textContent = t; };
    const tombol = f.querySelector('button[type=submit]'); if (tombol) tombol.disabled = true;
    const c = new AbortController(), w = setTimeout(() => c.abort(), 9000);
    fetch(CFG.SUPABASE_URL + '/auth/v1/health', {headers: {apikey: CFG.SUPABASE_ANON_KEY}, signal: c.signal})
      .then(r => { if (!r.ok) throw new Error(r.status); tulis('ok', `Terhubung ke ${host}. Silakan masuk dengan email kantor.`); })
      .catch(() => tulis('gagal', `Server ${host} tidak menjawab. Periksa internet, lalu muat ulang halaman.`))
      .finally(() => { clearTimeout(w); if (tombol) tombol.disabled = false; });
  };

  let antre25 = 0;
  new MutationObserver(() => { if (antre25) return; antre25 = requestAnimationFrame(() => { antre25 = 0; try { masuk25(); if (korp25()) beranda25(); } catch (e) { console.warn(e); } }); }).observe(document.body, {childList: true, subtree: true});
  masuk25();
}
