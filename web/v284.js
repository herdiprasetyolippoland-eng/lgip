// LINTANG Portal v2.8.4 — mengisi nomor seri instrumen yang belum ada; ID instrumen berganti sendiri di database
const rapi284 = t => String(t || '').toUpperCase().replace(/[^A-Z0-9]/g, ''),
  id284 = (e, seri) => [e.kind === 'GNSS' ? 'GNSS' : rapi284(e.merk) || ({TOTAL_STATION:'TS', WATERPASS:'WP', DRONE:'UAV', LIDAR:'LDR'})[e.kind] || 'LAIN', rapi284(e.tipe), rapi284(seri)].filter(Boolean).join('-');
const kartu284 = async m => { if (m.querySelector('#ks284')) return; const {data:L, error} = await sb.from('v_equipment_register').select('id,id_instrumen,tim,region_id,jenis,kind,merk,tipe,nomor_seri,status').is('nomor_seri', null).order('id_instrumen'); if (error || !L?.length || m.querySelector('#ks284')) return;
  const A = L.filter(e => e.status !== 'retired'); if (!A.length) return; S.ks284 = A;
  (m.querySelector('.sub') || m.querySelector('h1')).insertAdjacentHTML('afterend', `<div class="card" id="ks284"><h2 style="margin-top:0">${A.length} instrumen belum punya nomor seri</h2><p class="muted">ID instrumen dibentuk dari merk, tipe dan nomor seri. Selama nomor seri kosong, instrumen memakai ID lama. ${isSH() ? 'Isi nomor seri di sini; ID berganti sendiri setelah disimpan.' : 'Pengisian nomor seri dilakukan Section Head.'}</p>
    <div style="overflow-x:auto">${table(A, [{l:'ID sekarang', f:e => `<b class="mono">${esc(e.id_instrumen)}</b>`}, {l:'Tim', f:e => esc(e.tim || '')}, {l:'Instrumen', f:e => esc([e.jenis, e.merk, e.tipe].filter(Boolean).join(' ') || '—')}, ...(isSH() ? [{l:'', f:e => `<button class="sm" onclick="seri284('${e.id}')">Isi nomor seri</button>`}] : [])], '')}</div></div>`); };
window.seri284 = id => { const e = (S.ks284 || []).find(x => x.id === id); if (!e) return;
  form(`Nomor seri ${e.id_instrumen}`, [{type:'html', html:`<p>${esc([e.jenis, e.merk, e.tipe].filter(Boolean).join(' '))}, tim ${esc(e.tim || '')}.${e.merk && e.tipe ? '' : ' <b>Merk atau tipe instrumen ini masih kosong</b>; lengkapi lewat Ubah di daftar alat supaya ID-nya lengkap.'}</p>`},
    {n:'serial_no', l:'Nomor seri', req:1, hint:'Salin dari pelat atau stiker di badan alat. Spasi dan tanda baca diabaikan saat membentuk ID.'},
    {n:'serial_verified', l:'Nomor seri sudah dicek fisik', type:'checkbox'},
    {type:'html', html:'<p>ID baru: <b class="mono" id="p284">—</b></p>'}],
    async d => { const s = String(d.serial_no || '').trim(); if (rapi284(s).length < 3) throw new Error('Nomor seri terlalu pendek. Periksa lagi pelat alat.');
      const {data:kembar} = await sb.from('v_equipment_register').select('id_instrumen').eq('nomor_seri', s).neq('id', id).limit(1); if (kembar?.length) throw new Error(`Nomor seri ini sudah dipakai ${kembar[0].id_instrumen}. Periksa lagi.`);
      const r = await run(sb.from('equipment').update({serial_no:s, serial_verified:!!d.serial_verified}).eq('id', id).select('code').single());
      toast(`Nomor seri tersimpan. ID sekarang ${r?.code || "diperbarui"}`); closeModal(); go(S.page); }, 'Simpan nomor seri');
  const i = $('#f_serial_no'), p = $('#p284'); if (i && p) i.oninput = () => { p.textContent = rapi284(i.value).length >= 3 ? id284(e, i.value) : '—'; }; };
for (const k of ['equipment', 'usage']) { const f = PAGES[k]; if (f) PAGES[k] = async m => { await f(m); if (m.isConnected !== false && (k !== 'equipment' || (S._regTab || 'alat') === 'alat')) kartu284(m); }; }
