// =====================================================================
// LINTANG v2.6.0 — PRAKIRAAN (Command Center, tab Prakiraan)
// Realisasi otomatis dari berkas ukur dan hasil olah, cuaca dari laporan harian, perkiraan selesai,
// potensi terlambat, Work Order, dan produktivitas per jenis pekerjaan. Halaman ini hanya membaca:
// semua angka dihitung fungsi database prakiraan() dan realisasi_job() (supabase/49_v260.sql).
// =====================================================================
{
  const P26 = {D:null, tim:'', buka:null};
  const PERAN26 = ['team_leader','admin'];   // hanya Section Head; database menolak peran lain
  const RS26 = {telat:['Berpotensi terlambat','crit'], rawan:['Rawan','warn'], aman:['Aman','good'], tanpa_tenggat:['Tanpa tenggat','info']};
  const SB26 = {laporan:'laporan hasil akhir', olah:'hasil olah', kirim:'kiriman PIC', ketik:'laporan harian'};
  const DS26 = {laju:'dari laju job ini', standar:'dari durasi baku', diajukan:'sudah diajukan selesai'};
  const tg26 = d => d ? new Date(d + 'T00:00:00').toLocaleDateString('id-ID', {day:'2-digit', month:'short'}) : '—';
  const ag26 = (v, d = 2) => v == null ? '—' : (+v).toLocaleString('id-ID', {maximumFractionDigits:d});
  const pil26 = (k, t) => `<span class="pl26" style="background:var(--t-${k});color:var(--t-${k}-ink)">${esc(t)}</span>`;

  document.head.insertAdjacentHTML('beforeend', `<style id="css26">
  .st26{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:10px;margin-bottom:14px}
  .st26>div{background:var(--panel);border:1px solid var(--line);border-radius:var(--radius);padding:12px 14px}
  .st26 b{display:block;font-size:26px;line-height:1.1;font-weight:700;font-variant-numeric:tabular-nums}
  .st26 small{display:block;color:var(--ink3);font-size:12px;margin-top:3px}
  .st26 .k26{border-left:4px solid var(--t-crit-ink)} .st26 .w26{border-left:4px solid var(--t-warn-ink)} .st26 .g26{border-left:4px solid var(--t-good-ink)}
  .pl26{display:inline-block;font-size:11.5px;font-weight:600;padding:2px 9px;border-radius:999px;white-space:nowrap}
  .tb26 td{vertical-align:top} .tb26 tr.br26{cursor:pointer} .tb26 tr.br26:hover td{background:var(--panel2)}
  .tb26 .kd26{font-family:var(--mono);font-size:11.5px;color:var(--ink3)} .tb26 .jd26{font-weight:600}
  .tb26 .kc26{color:var(--ink3);font-size:12px;margin-top:2px}
  .bt26{height:6px;background:var(--chip);border-radius:3px;overflow:hidden;margin:5px 0 3px;min-width:110px}
  .bt26>i{display:block;height:100%;background:var(--h2,#7A2427);border-radius:3px}
  .sb26{margin:4px 0 0;padding:0;list-style:none;font-size:12px;color:var(--ink2,var(--ink3))} .sb26 li:before{content:'· '}
  .hd26{display:flex;gap:10px;align-items:flex-end;justify-content:space-between;flex-wrap:wrap}
  .ct26{color:var(--ink3);font-size:12px;margin-top:10px;line-height:1.5}
  .ks26{color:var(--ink3);padding:18px 4px;text-align:center}
  @media (max-width:760px){.tb26 th:nth-child(3),.tb26 td:nth-child(3){display:none}}
  </style>`);

  const baris26 = j => { const r = j.realisasi || {}, [rl, rk] = RS26[j.risiko] || ['—', 'info'], pct = j.target > 0 ? Math.min(100, Math.round(100 * r.nilai / j.target)) : null;
    return `<tr class="br26" onclick="rinci26('${j.id}')" title="Lihat rincian harian">
      <td><div class="jd26">${esc(j.judul)}</div><div class="kd26">${esc(j.kode || '')}</div><div class="kc26">${esc(j.jenis)} · ${esc(j.tim || '')} · ${esc(j.pic || 'belum ada PIC')}${j.wo ? ' · ' + esc(j.wo) : ''}</div></td>
      <td>${j.target > 0 ? `<b>${ag26(r.nilai)}</b> dari ${ag26(j.target)} ${esc(j.satuan)}<div class="bt26"><i style="width:${pct}%"></i></div>` : `<b>${ag26(r.nilai)}</b> ${esc(j.satuan || '')}<div class="kc26">target belum diisi</div>`}
        <div class="kc26">sumber: ${SB26[r.sumber] || '—'}${r.olah?.titik ? ` · olah ${ag26(r.olah.titik, 0)} titik` : ''}${r.kirim?.titik ? ` · kirim ${ag26(r.kirim.titik, 0)} titik` : ''}</div></td>
      <td>${j.laju != null ? `<b>${ag26(j.laju)}</b> ${esc(j.satuan)} per hari` : '—'}<div class="kc26">${j.hari_kerja} hari ukur${j.hari_hujan ? `, ${j.hari_hujan} hari hujan` : ''}</div></td>
      <td><b>${tg26(j.selesai)}</b>${j.sisa_hari ? `<div class="kc26">paling cepat ${tg26(j.cepat)}, paling lambat ${tg26(j.lambat)}</div>` : ''}<div class="kc26">${DS26[j.dasar] || ''}</div></td>
      <td>${tg26(j.tenggat)}</td>
      <td>${pil26(rk, j.risiko === 'telat' && j.telat_hari ? `Terlambat ${j.telat_hari} hari` : rl)}${j.sebab?.length ? `<ul class="sb26">${j.sebab.map(s => `<li>${esc(s)}</li>`).join('')}</ul>` : ''}</td></tr>`; };

  const gambar26 = () => { const m = $('#pk26'); if (!m || !P26.D) return; const D = P26.D, t = P26.tim, J = D.job.filter(j => !t || j.tim === t), tims = [...new Set(D.job.map(j => j.tim).filter(Boolean))].sort();
    const n = k => J.filter(j => j.risiko === k).length, W = D.wo.filter(w => !t || D.job.some(j => j.wo === w.kode && j.tim === t));
    m.innerHTML = `
    <div class="hd26"><div><h1>Prakiraan</h1><div class="sub">Dihitung dari berkas ukur yang dikirim PIC, hasil olah Data Processing, dan laporan harian. Diperbarui ${new Date(D.dibuat).toLocaleTimeString('id-ID', {hour:'2-digit', minute:'2-digit'})}.</div></div>
      <div class="segm" role="tablist">${[['', 'Semua'], ...tims.map(x => [x, x])].map(([k, l]) => `<button role="tab" class="${k === t ? 'on' : ''}" onclick="tim26('${k}')">${esc(l)}</button>`).join('')}<button class="ghost sm" onclick="muat26()" title="Hitung ulang sekarang">Muat ulang</button></div></div>
    <div class="st26"><div><b>${J.length}</b><small>Job aktif</small></div><div class="k26"><b>${n('telat')}</b><small>Berpotensi terlambat</small></div><div class="w26"><b>${n('rawan')}</b><small>Rawan bila hujan atau laju turun</small></div><div class="g26"><b>${n('aman')}</b><small>Aman</small></div><div><b>${D.ringkas.hujan14 ?? 0}</b><small>Hari hujan, 14 hari terakhir</small></div></div>
    <div class="card"><h2 style="margin-top:0">Perkiraan selesai dan potensi terlambat</h2>
      ${J.length ? `<table class="tb26"><thead><tr><th>Job</th><th>Realisasi</th><th>Laju</th><th>Perkiraan selesai</th><th>Tenggat</th><th>Status dan sebab</th></tr></thead><tbody>${J.map(baris26).join('')}</tbody></table>` : '<div class="ks26">Tidak ada job aktif.</div>'}
      <div class="ct26">Job yang sudah selesai memakai angka laporan hasil akhir. Job berjalan memakai hasil olah bila sudah ada, lalu kiriman PIC, lalu angka laporan harian. Target pada job tidak wajib; tanpa target, perkiraan memakai durasi baku. Luas dihitung dari poligon terluar sebaran titik, jadi untuk area yang bentuknya berlekuk angkanya sedikit lebih besar dari luas sebenarnya. Klik baris untuk rincian per hari.</div></div>
    <div class="card"><h2 style="margin-top:0">Work Order</h2>
      ${W.length ? `<table class="tb26"><thead><tr><th>Work Order</th><th>Job aktif</th><th>Perkiraan selesai</th><th>Tenggat</th><th>Status</th></tr></thead><tbody>${W.map(w => { const [l, k] = RS26[w.risiko] || ['—', 'info']; return `<tr><td><div class="jd26">${esc(w.judul || '')}</div><div class="kd26">${esc(w.kode)}</div></td><td>${w.job_aktif} dari ${w.job}</td><td><b>${tg26(w.selesai)}</b><div class="kc26">paling lambat ${tg26(w.lambat)}</div></td><td>${tg26(w.tenggat)}</td><td>${pil26(k, l)}</td></tr>`; }).join('')}</tbody></table>` : '<div class="ks26">Belum ada Work Order dengan job aktif.</div>'}
      <div class="ct26">Perkiraan Work Order mengikuti job yang paling lama selesainya.</div></div>
    <div class="card"><h2 style="margin-top:0">Produktivitas per jenis pekerjaan</h2>
      ${D.produktivitas.length ? `<table class="tb26"><thead><tr><th>Jenis pekerjaan</th><th class="right">Job</th><th class="right">Hari ukur</th><th class="right">Rata-rata per hari</th><th class="right">Hari kering</th><th class="right">Hari hujan</th><th>Dasar</th></tr></thead><tbody>${D.produktivitas.map(p => `<tr><td class="jd26">${esc(p.jenis)}</td><td class="right">${p.job}</td><td class="right">${p.hari_kerja}</td><td class="right">${p.laju != null ? ag26(p.laju) + ' ' + esc(p.satuan || '') : '—'}</td><td class="right">${ag26(p.laju_kering)}</td><td class="right">${ag26(p.laju_hujan)}</td><td>${p.dasar === 'riwayat' ? pil26('good', `Riwayat ${p.job_selesai} job`) : pil26('info', `Standar, baru ${p.job_selesai} job selesai`)}</td></tr>`).join('')}</tbody></table>` : '<div class="ks26">Belum ada job lapangan.</div>'}
      <div class="ct26">Selama satu jenis pekerjaan belum punya 20 job selesai, perkiraan memakai durasi baku dan laju job berjalan. Setelah itu beralih ke riwayat tim sendiri.</div></div>`; };

  window.tim26 = k => { P26.tim = k; gambar26(); };
  window.muat26 = async () => { const m = $('#pk26'); if (!m) return; m.innerHTML = '<div class="ks26">Menghitung prakiraan…</div>'; const {data, error} = await sb.rpc('prakiraan');
    if (S.page !== 'prakiraan26' || !$('#pk26')) return;
    if (error) { $('#pk26').innerHTML = `<h1>Prakiraan</h1><div class="card"><b>Prakiraan belum bisa dihitung.</b><div class="ct26">${/does not exist|schema cache|PGRST202/i.test(error.message || error.code || '') ? 'Fungsi database untuk halaman ini belum dipasang. Jalankan <code>supabase/49_v260.sql</code> di SQL Editor Supabase, lalu muat ulang halaman.' : esc(error.message || 'Galat tidak dikenal')}</div></div>`; return; }
    P26.D = data; gambar26(); };
  window.rinci26 = async id => { const j = P26.D?.job.find(x => x.id === id); if (!j) return; const {data:r, error} = await sb.rpc('realisasi_job', {p:id}); if (error) return toast(error.message, true);
    $('#modalBox').innerHTML = `<h2 style="margin-top:0">${esc(j.judul)}</h2><div class="sub">${esc(j.kode || '')} · ${esc(j.jenis)} · ${esc(j.pic || '')}</div>
      <table class="tb26"><thead><tr><th>Sumber</th><th class="right">Titik</th><th class="right">Luas (ha)</th><th>Keterangan</th></tr></thead><tbody>
        <tr><td>Kiriman PIC</td><td class="right">${ag26(r.kirim.titik, 0)}</td><td class="right">${ag26(r.kirim.luas_ha)}</td><td>${r.kirim.berkas} berkas ukur</td></tr>
        <tr><td>Hasil olah</td><td class="right">${ag26(r.olah.titik, 0)}</td><td class="right">${ag26(r.olah.luas_ha)}</td><td>${r.olah.berkas ? `${r.olah.berkas} berkas, QA/QC ${esc(r.olah.qa || 'belum diperiksa')}` : 'belum diolah'}</td></tr>
        ${r.laporan?.disetujui ? `<tr><td>Laporan hasil akhir</td><td class="right">${ag26(r.laporan.titik, 0)}</td><td class="right">${ag26(r.laporan.luas_ha)}</td><td>disetujui ${tg26(String(r.laporan.disetujui).slice(0, 10))}</td></tr>` : ''}
        <tr><td>Laporan harian (ketikan)</td><td class="right">${ag26(r.ketik.titik, 0)}</td><td class="right">${ag26(r.ketik.luas_ha)}</td><td>pembanding</td></tr></tbody></table>
      <h2>Per hari</h2>${r.harian.length ? `<table class="tb26"><thead><tr><th>Tanggal</th><th class="right">Titik terkirim</th><th class="right">Titik ketikan</th><th class="right">Luas ketikan</th><th>Cuaca</th></tr></thead><tbody>${r.harian.map(h => `<tr><td>${tg26(h.tgl)}</td><td class="right">${ag26(h.titik_kirim, 0)}</td><td class="right">${ag26(h.titik_ketik, 0)}</td><td class="right">${ag26(h.luas_ketik)}</td><td>${h.hujan ? pil26('warn', h.cuaca && h.cuaca !== 'Cerah' && h.cuaca !== 'Berawan' ? h.cuaca : 'Kendala cuaca') : esc(h.cuaca || '—')}${h.dari_catatan ? ' <span class="kc26">dari catatan</span>' : ''}</td></tr>`).join('')}</tbody></table>` : '<div class="ks26">Belum ada data harian.</div>'}
      <div style="text-align:right;margin-top:12px"><button onclick="closeModal()">Tutup</button></div>`; $('#modal').style.display = 'flex'; };

  PAGES.prakiraan26 = async m => { m.innerHTML = '<div id="pk26"></div>'; await muat26(); };
  MENU._semua[0][1].push(['prakiraan26', 'Prakiraan', PERAN26]);
  if (SUB.cc_overview && !SUB.cc_overview.some(x => x[0] === 'prakiraan26')) { const i = SUB.cc_overview.findIndex(x => x[0] === 'cc_perf'); SUB.cc_overview.splice(i < 0 ? SUB.cc_overview.length : i + 1, 0, ['prakiraan26', 'Prakiraan']); }
  PAR.prakiraan26 = 'cc_overview';
  // Halaman Kendali (peta layar penuh) tidak menampilkan deretan tab, jadi Prakiraan diberi tombol sendiri di dok, di sebelah Analisis.
  const tb26 = `<button class="an13 pk26b" onclick="S.nav=true;go('prakiraan26');S.nav=false" title="Perkiraan selesai, potensi terlambat, produktivitas"><svg viewBox="0 0 24 24" width="21" height="21" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M3 17l5-5 4 3 8-9M15 6h5v5"/></svg>Prakiraan</button>`;
  let antre26 = 0; const dok26 = () => { antre26 = 0; try { const d = $('#d12'); if (!d || !S.me || !allowed('prakiraan26') || d.querySelector('.pk26b')) return; const a = d.querySelector('.an13'); if (a) a.insertAdjacentHTML('afterend', tb26); } catch (e) { console.warn(e); } };
  new MutationObserver(() => { if (!antre26) antre26 = requestAnimationFrame(dok26); }).observe(document.body, {childList:true, subtree:true});
}
