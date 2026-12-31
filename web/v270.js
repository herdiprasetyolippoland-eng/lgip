// =====================================================================
// LINTANG v2.7.0 — TANYA CEPAT (Command Center)
// Pertanyaan siap pakai untuk manajemen dan Section Head. Jawaban dihitung fungsi database tanya()
// (supabase/50_v270.sql); halaman ini hanya membaca. Kotak ketik memakai pencocokan kata kunci, BUKAN AI:
// ia memilih pertanyaan terdekat dari daftar dan mengisi saringannya.
// =====================================================================
{
  const PERAN27 = ['team_leader','admin','head_geodetic','executive'];
  const T27 = {k:'job_belum', tim:'', bulan:{}, jenis:'', D:null, jt:null, teks:''};
  // [kode, pertanyaan, kata kunci, saringan yang berlaku, pilihan periode (bulan), bawaan]
  const Q27 = [
    ['job_belum', 'Berapa pekerjaan survey yang belum selesai?', ['belum selesai','belum','tertunda','berjalan','outstanding'], {tim:1, jenis:1}],
    ['job_jenis', 'Apa saja pekerjaan dalam beberapa bulan terakhir?', ['bulan terakhir','selama','riwayat','apa saja','uav','lidar','drone'], {tim:1, jenis:1}, [[3,'3 bulan'],[6,'6 bulan'],[12,'12 bulan'],[24,'24 bulan']], 6],
    ['bm_verifikasi', 'BM dan titik kontrol mana yang punya verifikasi terbaru?', ['bm','benchmark','titik kontrol','verifikasi'], {tim:1}],
    ['produktivitas', 'Bagaimana produktivitas tiap surveyor?', ['produktivitas','produktifitas','kinerja surveyor','masing-masing surveyor'], {tim:1}, [[0,'Bulan ini'],[1,'Bulan lalu'],[2,'2 bulan lalu']], 0],
    ['banding_permukaan', 'Bandingkan hasil survey dengan data sebelumnya (cut and fill)', ['banding','cut','fill','volume','sebelumnya','opname'], {tim:1}, [[6,'6 bulan'],[12,'12 bulan'],[24,'24 bulan']], 12],
    ['wo_terbuka', 'Work Order mana yang masih terbuka?', ['work order','wo ','permintaan'], {tim:1}],
    ['alat_kalibrasi', 'Alat mana yang kalibrasinya segera jatuh tempo?', ['alat','kalibrasi','instrumen'], {tim:1}],
    ['data_menunggu', 'Data lapangan mana yang menunggu Data Processing?', ['menunggu','data lapangan','kiriman','belum diolah'], {tim:1}]];
  const TIM27 = [['LKC', ['lkc','karawaci']], ['CKR', ['ckr','cikarang']], ['GMTD', ['gmtd','makassar']]];
  const JNS27 = [['drone', ['uav','lidar','drone','foto udara']], ['topografi', ['topografi','topo ']], ['stake_out', ['stake out','stakeout']], ['bm_kontrol', ['bm kontrol','pemasangan bm']], ['batas', ['batas','patok']], ['as_built', ['as built','as-built']], ['volume', ['volume']], ['utilitas', ['utilitas']], ['bouwplank', ['bouwplank']]];
  const ANGKA27 = {satu:1, dua:2, tiga:3, empat:4, lima:5, enam:6, tujuh:7, delapan:8, sembilan:9, sepuluh:10, setahun:12, 'dua belas':12};
  const BELUM27 = [[/jaringan utilitas|as[- ]?built lengkap/, 'Portal belum menyimpan jaringan utilitas maupun status kelengkapan as-built, jadi pertanyaan ini belum bisa dijawab. Yang tersedia: daftar pekerjaan utilitas dan as-built menurut job.']];
  const q27 = k => Q27.find(x => x[0] === k);
  const tg27 = d => d ? new Date(String(d).slice(0, 10) + 'T00:00:00').toLocaleDateString('id-ID', {day:'2-digit', month:'short', year:'numeric'}) : '—';
  const sel27 = (t, v) => t === 'tgl' ? tg27(v) : v == null || v === '' ? '—' : t === 'angka' ? (+v).toLocaleString('id-ID', {maximumFractionDigits:2}) : esc(v);

  document.head.insertAdjacentHTML('beforeend', `<style id="css27">
  .tk27{display:flex;gap:8px;margin-bottom:12px} .tk27 input{flex:1;min-width:0}
  .ps27{display:grid;grid-template-columns:repeat(auto-fill,minmax(230px,1fr));gap:8px;margin-bottom:14px}
  .ps27 button{text-align:left;background:var(--panel);color:var(--ink);border:1px solid var(--line);border-radius:var(--radius);padding:11px 13px;font-weight:500;line-height:1.35;white-space:normal;height:auto}
  .ps27 button.on{border-color:var(--h2,#7A2427);box-shadow:inset 0 0 0 1px var(--h2,#7A2427);font-weight:600}
  .sr27{display:flex;gap:10px;flex-wrap:wrap;align-items:center;margin-bottom:12px} .sr27 select{width:auto}
  .jw27{font-size:17px;font-weight:600;line-height:1.45;margin:2px 0 12px}
  .ct27{color:var(--ink3);font-size:12px;line-height:1.5} .ks27{color:var(--ink3);padding:18px 4px;text-align:center}
  .al27{display:flex;gap:8px;flex-wrap:wrap;justify-content:space-between;align-items:center;margin-top:12px}
  </style>`);

  // pencocokan kata kunci: pilih pertanyaan terdekat dan isi saringan dari teks
  const cocok27 = teks => { const t = ' ' + teks.toLowerCase().replace(/[?.,!]/g, ' ').replace(/\s+/g, ' ') + ' '; for (const [re, pesan] of BELUM27) if (re.test(t)) return {pesan};
    let k = null, skor = 0; for (const [kode, , kunci] of Q27) { const s = kunci.reduce((n, w) => n + (t.includes(w) ? w.length : 0), 0); if (s > skor) { skor = s; k = kode; } }
    const tim = TIM27.find(([, K]) => K.some(w => t.includes(w)))?.[0] || '', jenis = JNS27.find(([, K]) => K.some(w => t.includes(w)))?.[0] || '';
    let bulan = null; const m = t.match(/(\d+)\s*bulan/); if (m) bulan = +m[1]; else for (const [w, n] of Object.entries(ANGKA27)) if (t.includes(w + ' bulan') || (w === 'setahun' && t.includes(w))) bulan = n; if (/tahun terakhir|setahun/.test(t) && !bulan) bulan = 12;
    if (!k && jenis) k = 'job_jenis'; if (k === 'job_belum' && bulan) k = 'job_jenis'; if (/bulan lalu/.test(t) && k === 'produktivitas') bulan = 1; else if (/bulan ini/.test(t) && k === 'produktivitas') bulan = 0;
    return k ? {k, tim, jenis, bulan} : {pesan:'Pertanyaan itu belum ada padanannya. Pilih salah satu pertanyaan di bawah, atau pakai kata seperti: belum selesai, UAV, BM, produktivitas, Work Order, kalibrasi.'}; };

  const gambar27 = () => { const m = $('#tc27'); if (!m) return; const Q = q27(T27.k), D = T27.D, per = Q[4], bl = T27.bulan[T27.k] ?? Q[5];
    m.innerHTML = `<h1>Tanya cepat</h1><div class="sub">Pilih pertanyaan atau ketik dengan kata Anda sendiri. Jawaban dihitung langsung dari data Portal saat ini.</div>
    <form class="tk27" onsubmit="event.preventDefault();ketik27()"><input id="in27" value="${esc(T27.teks)}" placeholder="Misalnya: pekerjaan UAV enam bulan terakhir di Cikarang" aria-label="Ketik pertanyaan"><button>Tanya</button></form>
    <div class="ps27">${Q27.map(([k, l]) => `<button class="${k === T27.k ? 'on' : ''}" onclick="pilih27('${k}')">${esc(l)}</button>`).join('')}</div>
    <div class="card"><div class="sr27"><div class="segm" role="tablist">${[['', 'Semua tim'], ...S.regions.filter(r => TIM27.some(x => x[0] === r.code)).map(r => [r.code, r.code])].map(([k, l]) => `<button role="tab" class="${k === T27.tim ? 'on' : ''}" onclick="saring27('tim','${k}')">${esc(l)}</button>`).join('')}</div>
      ${per ? `<select aria-label="Periode" onchange="saring27('bulan', this.value)">${per.map(([v, l]) => `<option value="${v}" ${+v === +bl ? 'selected' : ''}>${l}</option>`).join('')}</select>` : ''}
      ${Q[3].jenis ? `<select aria-label="Jenis pekerjaan" onchange="saring27('jenis', this.value)"><option value="">Semua jenis pekerjaan</option>${(T27.jt || []).map(j => `<option value="${esc(j.key)}" ${j.key === T27.jenis ? 'selected' : ''}>${esc(j.name)}</option>`).join('')}</select>` : ''}</div>
      <div id="jw27">${T27.pesan ? `<div class="jw27">${esc(T27.pesan)}</div>` : !D ? '<div class="ks27">Menghitung…</div>' : `<h2 style="margin-top:0">${esc(D.judul)}</h2><div class="jw27">${esc(D.jawaban)}</div>
        ${D.baris.length ? `<table><thead><tr>${D.kolom.map(c => `<th class="${c[2] === 'angka' ? 'right' : ''}">${esc(c[1])}</th>`).join('')}</tr></thead><tbody>${D.baris.map(r => `<tr>${D.kolom.map(c => `<td class="${c[2] === 'angka' ? 'right' : ''}">${sel27(c[2], r[c[0]])}</td>`).join('')}</tr>`).join('')}</tbody></table>` : '<div class="ks27">Tidak ada baris untuk saringan ini.</div>'}
        <div class="al27"><span class="ct27">Dihitung ${new Date(D.dibuat).toLocaleTimeString('id-ID', {hour:'2-digit', minute:'2-digit'})} dari data Portal. ${D.baris.length} baris.</span><span>${D.baris.length ? '<button class="ghost sm" onclick="unduh27()">Unduh CSV</button> ' : ''}<button class="ghost sm" onclick="salin27()">Salin jawaban</button>${typeof allowed === 'function' && PAGES[D.halaman] && allowed(D.halaman) ? ` <button class="sm" onclick="go('${D.halaman}')">Buka halaman sumber</button>` : ''}</span></div>`}</div></div>
    <div class="ct27">Kotak ketik memakai pencocokan kata kunci, bukan kecerdasan buatan: ia memilih pertanyaan terdekat dari daftar di atas. Semua angka dihitung database, sama dengan yang tampil di halaman Portal lainnya.</div>`; };

  const hitung27 = async () => { T27.pesan = null; T27.D = null; gambar27(); const Q = q27(T27.k), p = {}; if (T27.tim) p.tim = T27.tim; if (Q[4]) p.bulan = T27.bulan[T27.k] ?? Q[5]; if (Q[3].jenis && T27.jenis) p.jenis = T27.jenis;
    const {data, error} = await sb.rpc('tanya', {p_kode:T27.k, p}); if (S.page !== 'tanya27') return;
    if (error) { T27.pesan = /does not exist|schema cache|PGRST202/i.test(error.message || error.code || '') ? 'Fungsi database untuk Tanya cepat belum dipasang. Jalankan supabase/50_v270.sql di SQL Editor Supabase.' : (error.message || 'Galat tidak dikenal'); return gambar27(); }
    T27.D = data; gambar27(); };
  window.pilih27 = k => { T27.k = k; T27.teks = ''; hitung27(); };
  window.saring27 = (a, v) => { if (a === 'bulan') T27.bulan[T27.k] = +v; else T27[a] = v; hitung27(); };
  window.ketik27 = () => { const t = $('#in27').value.trim(); T27.teks = t; if (!t) return; const c = cocok27(t); if (c.pesan) { T27.pesan = c.pesan; T27.D = null; return gambar27(); }
    T27.k = c.k; T27.tim = c.tim; T27.jenis = q27(c.k)[3].jenis ? c.jenis : ''; if (c.bulan != null && q27(c.k)[4]) T27.bulan[c.k] = c.bulan; hitung27(); };
  window.salin27 = async () => { try { await navigator.clipboard.writeText(`${T27.D.judul}\n${T27.D.jawaban}`); toast('Jawaban disalin'); } catch (e) { toast('Browser tidak mengizinkan menyalin', true); } };
  window.unduh27 = () => { const D = T27.D, s = v => { const x = v == null ? '' : String(v); return /[",;\n]/.test(x) ? '"' + x.replace(/"/g, '""') + '"' : /^[=+\-@]/.test(x) ? "'" + x : x; };
    const csv = '\ufeff' + [D.kolom.map(c => s(c[1])).join(';'), ...D.baris.map(r => D.kolom.map(c => s(r[c[0]])).join(';'))].join('\r\n'), a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([csv], {type:'text/csv;charset=utf-8'})); a.download = `LINTANG_${D.kode}_${new Date().toISOString().slice(0, 10)}.csv`; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 3000); };

  PAGES.tanya27 = async m => { m.innerHTML = '<div id="tc27"></div>'; if (!T27.jt) { const {data} = await sb.from('ref_job_type').select('key,name,category,sort').eq('active', true).order('sort'); T27.jt = (data || []).filter(j => j.category === 'lapangan'); } await hitung27(); };
  MENU._semua[0][1].push(['tanya27', 'Tanya cepat', PERAN27]);
  if (SUB.cc_overview && !SUB.cc_overview.some(x => x[0] === 'tanya27')) SUB.cc_overview.splice(1, 0, ['tanya27', 'Tanya cepat']);
  PAR.tanya27 = 'cc_overview';
  // tombol di dok halaman Kendali (halaman itu tidak menampilkan deretan tab)
  const tb27 = `<button class="an13 tc27b" onclick="S.nav=true;go('tanya27');S.nav=false" title="Pertanyaan siap pakai tentang pekerjaan, BM, produktivitas, Work Order, alat"><svg viewBox="0 0 24 24" width="21" height="21" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12a8 8 0 01-11.6 7.1L4 20l1-4.5A8 8 0 1121 12zM9.5 9.5a2.5 2.5 0 114 2c-.9.6-1.5 1.1-1.5 2M12 16.5h.01"/></svg>Tanya</button>`;
  let antre27 = 0; const dok27 = () => { antre27 = 0; try { const d = $('#d12'); if (!d || !S.me || !allowed('tanya27') || d.querySelector('.tc27b')) return; const a = d.querySelector('.an13'); if (a) a.insertAdjacentHTML('beforebegin', tb27); } catch (e) { console.warn(e); } };
  new MutationObserver(() => { if (!antre27) antre27 = requestAnimationFrame(dok27); }).observe(document.body, {childList:true, subtree:true});
}
