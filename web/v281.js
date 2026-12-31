// LINTANG v2.8.1 — Section Head membatalkan, memulihkan dan menghapus job yang salah atau dibatalkan.
// Database: supabase/54_v281.sql (batal_job, pulih_job, hapus_job). Sebelum skrip itu dijalankan, tombol di bawah tidak muncul.
if (!document.getElementById('css281')) document.head.insertAdjacentHTML('beforeend', `<style id="css281">
 .jb281{display:inline-flex;gap:8px;flex-wrap:wrap} .jb281 .hps{color:var(--crit,#B4232F);border-color:var(--crit,#B4232F)}
 .ct281{background:#FBE3E5;border:1px solid #E9A3A8;color:#7A1420;border-radius:8px;padding:9px 12px;margin:10px 0;font-size:13.5px}
 .ls281{display:grid;gap:8px;max-height:60vh;overflow:auto;margin:10px 0} .ls281 .it{border:1px solid var(--line,#CBD3DC);border-radius:8px;padding:9px 12px} .ls281 .it .ak{display:flex;gap:8px;flex-wrap:wrap;margin-top:8px}
 @media(pointer:coarse){.jb281 button,.ls281 button{min-height:44px}}
</style>`);
const baca281 = async q => { const {data, error} = await q; return error ? null : data; };   // null = kolom v2.8.1 belum ada di database

{ const f = window.jobCardOpen; window.jobCardOpen = async id => { await f(id); const box = $('#modalBox'); if (!isSH() || !box || box.querySelector('.jb281')) return;
    const a = (await baca281(sb.from('assignments').select('id,job_code,status,job_approval,batal_alasan,batal_at,batal_oleh').eq('id', id)))?.[0]; if (!a || a.status === 'approved') return;
    const batal = a.status === 'cancelled' || a.job_approval === 'rejected', tutup = [...box.querySelectorAll('button')].at(-1); if (!tutup) return;
    tutup.insertAdjacentHTML('beforebegin', `<span class="jb281">${batal ? (a.batal_at ? `<button class="ghost" onclick="jobPulih('${id}')">Pulihkan job</button>` : '') : a.job_approval === 'pending' ? '' : `<button class="ghost hps" onclick="jobBatal('${id}')">Batalkan job</button>`}<button class="ghost hps" onclick="jobHapus('${id}')">Hapus job</button></span>`);
    if (a.batal_at) box.querySelector('h1')?.insertAdjacentHTML('afterend', `<div class="ct281"><b>Dibatalkan ${fmtD(a.batal_at)}</b> oleh ${esc(userName(a.batal_oleh))}. Alasan: ${esc(a.batal_alasan || '')}</div>`); }; }

const kode281 = async id => (await baca281(sb.from('assignments').select('job_code,title').eq('id', id)))?.[0] || {};
window.jobBatal = async id => { const a = await kode281(id);
  form(`Batalkan job ${a.job_code || ''}`, [{type:'html', html:`<div class="note">Job hilang dari papan dan dari HP tim, tetapi catatan, berkas dan riwayatnya tetap tersimpan. Job yang dibatalkan bisa dipulihkan dari daftar <b>Dibatalkan</b> di Papan Job. PIC diberi tahu beserta alasannya.</div>`},
    {n:'alasan', l:'Alasan pembatalan', type:'textarea', req:1}], async d => { await run(sb.rpc('batal_job', {p_job:id, p_alasan:d.alasan})); toast('Job dibatalkan'); go(S.page); }, 'Batalkan job'); };
window.jobHapus = async id => { const a = await kode281(id);
  form(`Hapus job ${a.job_code || ''}`, [{type:'html', html:`<div class="ct281"><b>Penghapusan tidak bisa dibatalkan.</b> Hanya job yang belum punya data kerja (kiriman data, laporan harian, berkas, hasil olah) yang bisa dihapus; job yang sudah punya data kerja hanya bisa dibatalkan. Kode job, alasan dan nama Anda tetap tercatat di jejak audit.</div>`},
    {n:'alasan', l:'Alasan penghapusan', type:'textarea', req:1}, {n:'yakin', l:`Ketik HAPUS untuk memastikan`, req:1}],
    async d => { if (String(d.yakin).trim().toUpperCase() !== 'HAPUS') throw new Error('Ketik HAPUS pada kolom terakhir untuk memastikan.'); await run(sb.rpc('hapus_job', {p_job:id, p_alasan:d.alasan})); toast('Job dihapus'); go(S.page); }, 'Hapus permanen'); };
window.jobPulih = async id => { if (!confirm('Pulihkan job ini ke papan? Tim akan melihatnya lagi.')) return; await run(sb.rpc('pulih_job', {p_job:id})); closeModal(); toast('Job dipulihkan'); go(S.page); };

// daftar job yang dibatalkan: dari sini job dipulihkan atau dihapus
window.batalList = async () => { const L = await baca281(sb.from('assignments').select('id,job_code,title,status,job_approval,batal_alasan,batal_at,batal_oleh,created_at').or('status.eq.cancelled,job_approval.eq.rejected').order('created_at', {ascending:false}).limit(200));
  const box = $('#modalBox'); box.innerHTML = `<h1>Job dibatalkan (${L ? L.length : 0})</h1>${L === null ? '<div class="note">Fitur ini menunggu pembaruan database (54_v281.sql).</div>' : `<div class="sub">Job yang dibatalkan Section Head atau usulan yang ditolak. Pulihkan bila batalnya keliru, atau hapus bila memang salah input.</div>
    <div class="ls281">${L.map(a => `<div class="it"><b class="mono">${esc(a.job_code || '')}</b> · ${esc(a.title || '')}<div class="muted" style="font-size:12.5px">${a.batal_at ? `Dibatalkan ${fmtD(a.batal_at)} oleh ${esc(userName(a.batal_oleh))}. Alasan: ${esc(a.batal_alasan || '')}` : a.job_approval === 'rejected' ? 'Usulan job ditolak' : 'Dibatalkan'}</div>
      <div class="ak"><button class="ghost sm" onclick="jobCardOpen('${a.id}')">Lihat</button>${a.batal_at ? `<button class="ghost sm" onclick="jobPulih('${a.id}')">Pulihkan</button>` : ''}<button class="ghost sm hps" style="color:var(--crit,#B4232F)" onclick="jobHapus('${a.id}')">Hapus</button></div></div>`).join('') || '<div class="muted">Tidak ada job yang dibatalkan.</div>'}</div>`}
    <div style="text-align:right;margin-top:12px"><button onclick="closeModal()">Tutup</button></div>`; $('#modal').style.display = 'flex'; };

// tombol "Dibatalkan" di Papan Job (Section Head)
{ const f = PAGES.board; if (f) PAGES.board = async m => { await f(m); if (!isSH()) return; const tb = m.querySelector('.toolbar'); if (!tb || tb.querySelector('.bt281')) return;
    const n = await baca281(sb.from('assignments').select('id', {count:'exact', head:true}).or('status.eq.cancelled,job_approval.eq.rejected').then(r => r.error ? {error:r.error} : {data:r.count}));
    if (n === null) return; tb.insertAdjacentHTML('beforeend', `<button class="ghost bt281" onclick="batalList()">Dibatalkan (${n})</button>`); }; }
