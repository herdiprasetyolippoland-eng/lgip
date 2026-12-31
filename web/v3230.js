// LINTANG v3.23.0 — perbaikan tampilan hasil uji layar 31 Desember 2026: menu ringkas, jadwal dan Command Center di HP, pintasan Beranda, sasaran sentuh.
document.head.insertAdjacentHTML('beforeend', `<style>
 body.mn13 #nav .n14{right:1px;top:-1px;min-width:0;padding:0 4px;font-size:10.5px!important;line-height:15px;background:#671F22;color:#fff;border-radius:8px;z-index:1}
 #bell b{background:#C2331B} .night .un7 i[style*="--warn"],.night .un7 i[style*="--good"]{color:#14181F;text-shadow:none} .night .rg291{background:#2B3627;color:#E4E6D4}
 @media (min-width:1240px){#pt25{grid-template-columns:repeat(9,minmax(0,1fr))}}
 @media (max-width:767px){
  .gt .ax span:nth-child(even):not([style*="font-weight"]),.gt .ax span:has(+ [style*="font-weight"]),.gt .ax [style*="font-weight"] + span{display:none}
  .d12 em{right:0;top:2px;font-size:10.5px!important;padding:0 3px;min-width:0}
  .i7{width:36px;height:36px;min-height:36px;margin-left:4px}
  .hb a{min-height:36px}
  .hr23{display:flex;flex-wrap:nowrap;gap:8px;flex:1 1 100%} .hr23 button{flex:0 0 48px!important;width:48px} .hr23 input{flex:1 1 0;min-width:0}
 }</style>`);
{ const f = PAGES.harian; PAGES.harian = async m => { await f(m); const i = m.querySelector('.toolbar input[type=date]'), a = i?.previousElementSibling, b = i?.nextElementSibling; if (!a || !b || a.tagName !== 'BUTTON' || b.tagName !== 'BUTTON') return;
  const d = document.createElement('div'); d.className = 'hr23'; a.before(d); d.append(a, i, b); }; }
