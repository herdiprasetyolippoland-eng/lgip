// LINTANG Portal v3.1.0 — Tahap 1 paket 1.5: laporan baca berkas, tanda status validasi, pelepasan oleh Section Head
const V310 = {lolos:['Lolos', '#2E7D4F'], catatan:['Lolos dengan catatan', '#9A5B00'], ditahan:['Ditahan', '#A32020'], dilepas:['Dilepas Section Head', '#1F5E9C']}, KL310 = {skema:'Skema', crs:'CRS', geometri:'Geometri', metadata:'Metadata'};
const tag310 = s => s && V310[s] ? `<span class="g310" style="--w:${V310[s][1]}">${V310[s][0]}</span>` : '', n310 = x => Number(x || 0).toLocaleString('id-ID');
const kolom310 = k => { if (!k) return ''; if (k.jenis === 'layer') return `${n310(k.fitur)} fitur${k.tidak_sah ? `, ${n310(k.tidak_sah)} geometri tidak sah (${n310(k.diperbaiki)} diperbaiki)` : ''}${k.geometri_kosong ? `, ${n310(k.geometri_kosong)} tanpa geometri` : ''}`;
  const P = ['P', 'N', 'E', 'Z', 'D'].filter(x => k[x]).map(x => `${x} = kolom ${k[x]}`).join(', '); return [k.cara ? `Dibaca menurut ${esc(k.cara)}` : '', P, k.epsg_sumber ? `EPSG:${k.epsg_sumber}` : '', k.jarak_blok_km != null ? `pusat data ${String(k.jarak_blok_km).replace('.', ',')} km dari blok` : ''].filter(Boolean).join(' · '); };
const isi310 = (f, v) => { const T = v.temuan || [], B = T.filter(t => t.tingkat === 'berat'), R = T.filter(t => t.tingkat !== 'berat'), baris = r => `<div class="tm310 ${r.tingkat === 'berat' ? 'b' : ''}"><div><span class="k310">${esc(KL310[r.kelompok] || r.kelompok)}</span> ${esc(r.pesan)}</div>${r.saran ? `<div class="muted" style="font-size:12.5px">${esc(r.saran)}</div>` : ''}</div>`;
  return `<div class="lp310"><div>${tag310(f.validasi)} <span class="muted" style="font-size:12.5px">${v.mode === 'tahan' ? 'Mode tahan' : 'Mode catat saja'}${v.pada ? ' · diperiksa ' + fmtDT(v.pada) : ''}</span></div>
    <div class="ag310"><div><b>${n310(v.terbaca)}</b><span>terbaca</span></div><div><b>${n310(v.dilewati)}</b><span>baris dilewati</span></div><div><b>${B.length}</b><span>temuan berat</span></div><div><b>${R.length}</b><span>catatan</span></div></div>
    ${kolom310(v.kolom) ? `<div class="muted" style="font-size:12.5px">${kolom310(v.kolom)}${v.baris_judul ? ' · baris pertama adalah judul' : ''}${v.baris_kosong ? ` · ${n310(v.baris_kosong)} baris kosong` : ''}</div>` : ''}
    ${(v.rincian_lewat || []).concat(v.rincian_catat || []).map(r => `<div class="rc310"><b>${esc(r.sebab)}</b>: ${n310(r.jumlah)} baris. Nomor baris: ${r.baris.join(', ')}${r.jumlah > r.baris.length ? ', dan seterusnya' : ''}</div>`).join('')}
    ${T.length ? B.concat(R).map(baris).join('') : '<div class="muted">Tidak ada temuan.</div>'}
    ${v.lepas ? `<div class="rc310"><b>Dilepas</b> oleh ${esc(userName(v.lepas.oleh) || 'Section Head')}, ${fmtDT(v.lepas.pada)}: ${esc(v.lepas.catatan || '')}</div>` : ''}</div>`; };
window.baca310 = async id => { const f = await run(sb.from('survey_files').select('id,file_name,validasi,metadata').eq('id', id).single()), v = f.metadata?.validasi;
  if (!v) return toast('Berkas ini belum punya laporan baca. Laporan dibuat saat berkas dibaca worker versi 2.2.0 ke atas.', true);
  const tahan = f.validasi === 'ditahan' && isSH();
  form('Laporan baca: ' + f.file_name, [{type:'html', html:isi310(f, v)}, ...(tahan ? [{type:'html', html:'<div class="muted" style="margin-top:10px">Berkas ini ditahan dan tidak bisa masuk QA/QC. Bila temuannya sudah diperiksa dan berkas memang boleh dipakai, lepaskan dengan catatan. Catatan tersimpan bersama berkas.</div>'}, {n:'catatan', l:'Catatan pelepasan', type:'textarea', rows:2}] : [])],
    async d => { if (!tahan) return closeModal(); if (!(d.catatan || '').trim()) return toast('Catatan pelepasan wajib diisi. Pakai Batal bila hanya ingin menutup.', true); await run(sb.rpc('validasi_lepas', {p_file:id, p_catatan:d.catatan})); closeModal(); toast('Berkas dilepas'); go(S.page || 'qaqc'); }, tahan ? 'Lepas berkas' : 'Tutup'); };

// ---------- Hasil QA/QC server: kartu laporan baca berkas ----------
const kartu310 = async (m, saring) => { const {data:F, error} = await sb.from('survey_files').select('id,file_name,format,project_id,assignment_id,validasi,uploaded_by,uploaded_at,lap:metadata->validasi').not('validasi', 'is', null).order('uploaded_at', {ascending:false}).limit(200); if (error || !m.isConnected) return;
  const L = (F || []).filter(f => !saring || f.validasi === saring), nT = (F || []).filter(f => f.validasi === 'ditahan').length; m.querySelector('.kv310')?.remove();
  m.insertAdjacentHTML('beforeend', `<div class="card kv310"><h2 style="margin-top:0">Laporan baca berkas</h2><div class="sub">Pemeriksaan saat berkas dibaca, sebelum QA/QC: baris yang terbaca dan dilewati, CRS, geometri, dan kelengkapan keterangan.${nT ? ` <b>${nT} berkas ditahan.</b>` : ''}</div>
    <div class="segm" style="margin:8px 0">${[['', 'Semua'], ['ditahan', 'Ditahan'], ['catatan', 'Dengan catatan'], ['dilepas', 'Dilepas'], ['lolos', 'Lolos']].map(([k, l]) => `<button class="${(saring || '') === k ? 'on' : ''}" onclick="saring310('${k}')">${l}</button>`).join('')}</div>
    ${L.length ? `<table class="tb29 t310"><thead><tr><th>Berkas</th><th>Proyek</th><th>Status</th><th class="r">Terbaca</th><th class="r">Dilewati</th><th>Temuan berat</th><th></th></tr></thead><tbody>${L.map(f => { const v = f.lap || {}, B = (v.temuan || []).filter(t => t.tingkat === 'berat');
      return `<tr><td>${esc(f.file_name)}<div class="muted" style="font-size:11.5px">${esc(userName(f.uploaded_by) || '')}, ${fmtDT(f.uploaded_at)}</div></td><td>${esc(S.projects.find(p => p.id === f.project_id)?.code || '')}</td><td>${tag310(f.validasi)}</td><td class="r">${n310(v.terbaca)}</td><td class="r">${n310(v.dilewati)}</td><td style="font-size:12.5px">${B.map(t => esc(t.pesan)).join('<br>')}</td><td><button class="sm ghost" onclick="baca310('${f.id}')">Laporan baca</button></td></tr>`; }).join('')}</tbody></table>` : '<div class="empty">Belum ada berkas pada saringan ini.</div>'}</div>`); };
window.saring310 = k => { const m = document.querySelector('.kv310')?.parentElement; if (m) kartu310(m, k); };
{ const f = PAGES.qaqc; if (f) PAGES.qaqc = async m => { await f(m); try { await kartu310(m, ''); } catch (e) { console.warn(e); } }; }

// ---------- Ruang job: peringatan bila ada berkas yang ditahan ----------
if (typeof roomDraw === 'function') { const f = roomDraw; roomDraw = async function () { await f(); try { const id = S.room, r = document.querySelector('#room'); if (!id || !r) return;
    const {data:F} = await sb.from('survey_files').select('id,file_name,validasi').eq('assignment_id', id).in('validasi', ['ditahan', 'catatan', 'dilepas']).order('uploaded_at'); if (!F?.length || S.room !== id) return; r.querySelector('.rj310')?.remove();
    const T = F.filter(x => x.validasi === 'ditahan'); if (!T.length && $('#j342')) return;   // v3.42.0: laporan baca ada di langkah Baca titik
    (r.querySelector('.toolbar') || r.firstElementChild).insertAdjacentHTML('afterend', `<div class="card rj310 ${T.length ? 'b' : ''}"><b>${T.length ? `${T.length} berkas ditahan validasi baca berkas dan belum bisa masuk QA/QC.` : 'Laporan baca berkas'}</b><div style="margin-top:6px">${F.map(x => `<div class="br310">${tag310(x.validasi)} ${esc(x.file_name)} <button class="sm ghost" onclick="baca310('${x.id}')">Laporan baca</button></div>`).join('')}</div></div>`);
  } catch (e) { console.warn(e); } }; }

// ---------- Data induk ----------
if (typeof DI11 === 'object') DI11.batasvalidasi = ['Pengolahan data', 'Batas validasi, jarak, dan perimeter', 'ref_batas_validasi', 'kode', {u:'urut', ket:'Angka batas yang menentukan temuan berat saat berkas dibaca. Temuan berat menahan berkas hanya bila mode validasi "tahan"; dalam mode "catat saja" temuan hanya dicatat. Angka jarak posisi dan perimeter hanya memberi peringatan.', simpan:r => { delete r.kode; }},
  [['nama', 'Batas', 'text'], ['nilai', 'Nilai', 'des'], ['satuan', 'Satuan', 'text'], ['uraian', 'Arti', 'text']]];

document.head.insertAdjacentHTML('beforeend', `<style>
 .g310{display:inline-block;padding:0 8px;border-radius:10px;font-size:11.5px;white-space:nowrap;color:var(--w);border:1px solid var(--w);background:color-mix(in srgb,var(--w) 9%,transparent)}
 .lp310{display:grid;gap:10px} .ag310{display:grid;grid-template-columns:repeat(4,1fr);gap:8px} .ag310 div{border:1px solid var(--line);border-radius:8px;padding:8px 10px} .ag310 b{display:block;font-size:19px} .ag310 span{font-size:11.5px;color:var(--ink2,#6B655F)}
 .tm310{border-left:3px solid #C9A227;padding:4px 0 4px 10px;font-size:13px} .tm310.b{border-left-color:#A32020} .k310{font-size:11px;text-transform:uppercase;letter-spacing:.04em;color:var(--ink2,#6B655F);margin-right:4px}
 .rc310{font-size:12.5px;background:var(--soft,#F4F1EC);border-radius:6px;padding:7px 10px;overflow-wrap:anywhere} .t310 .r{text-align:right} .t310 button{white-space:nowrap} .kv310{margin-top:14px;overflow-x:auto}
 .rj310{margin:10px 0;padding:10px 14px} .rj310.b{border-left:4px solid #A32020} .br310{display:flex;gap:8px;align-items:center;flex-wrap:wrap;padding:3px 0;font-size:13px}
 @media(max-width:640px){.ag310{grid-template-columns:repeat(2,1fr)}}
</style>`);
