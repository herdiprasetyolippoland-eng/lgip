// =====================================================================
// LINTANG Android v2.0.0 — versi uji coba 4 Januari 2027
//   1. (Penampang melintang digantikan alat Potongan di penampil terrain sejak v3.16.0)
//   2. Ringkasan terrain (luas, breakline, celah) dihitung saat berkas dipilih dan ikut kiriman
//   3. Kerapatan titik mengikuti klasifikasi job
//   4. Setiap ekspor koordinat dicatat, juga saat tanpa sinyal
// =====================================================================
const catat20 = async p => { const id = uuid(); await DB.put('outbox', {id, owner:F.me.id, type:'rpc', fn:'catat_ekspor', args:{p:{...p, id, at:new Date().toISOString()}}, title:'Catatan ekspor koordinat', created:Date.now()}); sync(); };

// ---------- ringkasan terrain yang ikut kiriman ----------
// Hanya pelengkap: bila gagal dihitung, berkas tetap bisa dikirim
const ringkas20 = async (g, Q, R, J) => { g.ter = null; const K = R?.dict?.[0]?.s === undefined ? null : R.dict; if (!K || !Q?.length) return; try { mulai19(); g.ter = (await minta19('ringkas', {P:Q.filter(p => p.code !== 'xx' && p.code !== 'ab-xx').map(({no, e, n, z, code, line, ctrl}) => ({no, e, n, z, code, line, ctrl})), dict:Object.fromEntries(K.filter(x => x.k).map(x => [x.c, x.s])), batas:batas19(J), jarak:J?.jarak})).r; } catch (e) { console.warn('ringkasan terrain', e.message); } };
const rng20 = u => u.dariJob ? `Lebih renggang dari ${nf(u.kerapatan, 1)} m, kerapatan untuk klasifikasi job ini` : `Jarak titik lebih dari ${nf(u.batasCelah, 1)} m`;
const teks20 = t => !t ? '' : `<div class="tr20"><b>${ha19(t.luas)}</b>, ${nf(t.titik)} titik di surface, ${nf(t.breakline)} breakline${t.tutup != null ? `, menutup ${nf(t.tutup, 1)}% batas proyek` : ''}.${t.celah >= 1 ? ` <span class="${t.celah >= 5 ? 'x' : ''}">Celah ${nf(t.celah, 1)}% dari luas, ${t.dari === 'klasifikasi' ? 'lebih renggang dari kerapatan' : 'jarak titik lebih dari'} ${nf(t.jarak, 1)} m.</span>` : ' Tidak ada celah besar.'}${t.menonjol ? ` ${nf(t.menonjol)} titik tingginya menonjol.` : ''}</div>`;

document.head.insertAdjacentHTML('beforeend', '<style>.tr20{margin-top:6px} .tr20 .x{font-weight:600;color:#B42332}</style>');
