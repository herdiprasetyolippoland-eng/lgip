// LINTANG Portal v3.1.1 — Kesehatan sistem: rilis Portal, migrasi database terakhir, dan versi worker berdampingan
{ const f = PAGES.sistem; if (f) PAGES.sistem = async m => { await f(m); try { if (!m.isConnected || m.querySelector('.vs311')) return;
    const [a, b] = await Promise.all([sb.from('skema_migrasi').select('nomor,berkas,dijalankan_at').order('nomor', {ascending:false}).limit(1), sb.from('survey_files').select('metadata->>worker,uploaded_at').not('metadata->>worker', 'is', null).order('uploaded_at', {ascending:false}).limit(1)]);
    const mg = a.data?.[0], wk = b.data?.[0], kotak = (j, n, k) => `<div><span>${j}</span><b>${esc(n)}</b><small>${esc(k || '')}</small></div>`;
    (m.querySelector('.toolbar') || m.querySelector('h1')).insertAdjacentHTML('afterend', `<div class="card vs311"><h2 style="margin-top:0">Versi yang berjalan</h2><div class="vg311">
      ${kotak('Rilis Portal', 'v' + (CFG.VERSION || '?'), 'dari config.js')}
      ${kotak('Migrasi database terakhir', mg ? String(mg.nomor) : a.error ? 'tidak terbaca' : 'belum ada', mg ? `${mg.berkas || ''}${mg.dijalankan_at ? ', ' + fmtDT(mg.dijalankan_at) : ''}` : 'hanya terbaca Section Head')}
      ${kotak('Worker pada hasil olah terakhir', wk?.worker || 'belum ada hasil olah', wk ? fmtDT(wk.uploaded_at) : '')}</div></div>`);
  } catch (e) { console.warn(e); } }; }
document.head.insertAdjacentHTML('beforeend', `<style>
 .vg311{display:grid;grid-template-columns:repeat(3,1fr);gap:10px} .vg311 div{border:1px solid var(--line);border-radius:8px;padding:9px 12px} .vg311 span{display:block;font-size:11.5px;color:var(--ink2,#6B655F)} .vg311 b{display:block;font-size:19px;margin:2px 0} .vg311 small{font-size:11.5px;color:var(--ink2,#6B655F)}
 @media(max-width:640px){.vg311{grid-template-columns:1fr}}
</style>`);
