// LINTANG Portal v3.4.1 — Analisis Terrain: bangun ulang surface tanpa titik janggal
//   Titik ukur tidak dihapus. Titik yang ditandai hanya tidak dipakai di surface baru; surface lama tetap ada sebagai pembanding.
window.ulang341 = async id => {
  const [s, A] = await Promise.all([run(sb.from('surfaces').select('id,project_id,name,source_file_ids,params').eq('id', id).single()), run(sb.from('terrain_anomalies').select('point_no,value').eq('surface_id', id).eq('kind', 'spike_vertex').limit(1000))]);
  if (!A.length) return toast('Tidak ada titik janggal di surface ini', true);
  const daftar = A.slice(0, 15).map(a => `${esc(a.point_no || 'tanpa nomor')} (${a.value > 0 ? '+' : ''}${num2(a.value)} m)`).join(', ');
  form('Bangun ulang tanpa titik janggal', [{type:'html', html:`<p>${num(A.length)} titik tidak dipakai di surface baru: ${daftar}${A.length > 15 ? ', dan lainnya' : ''}.</p><p class="muted">Periksa dulu di peta. Tepi galian, dinding, atau tumpukan yang belum diberi kode garis juga bisa ditandai; bila memang bentuk tanahnya, beri kode garis lalu bangun surface seperti biasa. Titik ukur tetap tersimpan.</p>`},
    {n:'name', l:'Nama surface baru', req:1, v:`${String(s.name).replace(/ tanpa titik janggal( \d+)?$/, '')} tanpa titik janggal`}],
    async d => { await run(sb.rpc('enqueue_job', {p_project:s.project_id, p_kind:'terrain', p_inputs:s.source_file_ids || [], p_params:{...(s.params || {}), name:d.name, tanpa_janggal_dari:s.id}})); toast('Surface baru masuk antrean pemrosesan'); go('jobs'); }, 'Bangun ulang');
};
{ const f = PAGES.terrain; if (f) PAGES.terrain = async m => { await f(m); try { const el = m.querySelector('#tanom'), pilih = m.querySelectorAll('.toolbar select')[1]; if (!el || !pilih?.value || !is('data_processor', 'team_leader', 'admin') || m.querySelector('.tj341')) return;
    if (!/Spike simpul/.test(el.textContent) && !(window.terjemah && el.textContent.includes(window.terjemah('Spike simpul')))) return;
    el.insertAdjacentHTML('beforebegin', `<div class="toolbar tj341"><button class="ghost" onclick="ulang341('${esc(pilih.value)}')">Bangun ulang tanpa titik janggal</button></div>`); } catch (e) { console.warn(e); } }; }
