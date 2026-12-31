// LINTANG v3.25.2 — riwayat kalibrasi bisa diperbaiki dan dihapus Section Head. Masa berlaku alat memakai tanggal paling akhir, jadi catatan lama yang keliru harus bisa disingkirkan.
{ const baru52 = r => /sintetis/i.test(r.data_source || ''), polos52 = r => `${fmtDate(r.calibrated_on)}${r.certificate_no ? `, sertifikat ${r.certificate_no}` : ''}`;
  let R52 = [], alat52 = null;
  const asal = window.calHist;
  window.calHist = async id => {
    if (!isSH()) return asal(id);
    alat52 = id; R52 = await run(sb.from('equipment_calibrations').select('*').eq('equipment_id', id).order('calibrated_on', {ascending:false}));
    const akhir = R52.reduce((a, r) => !a || (r.valid_until || '') > (a.valid_until || '') ? r : a, null);
    $('#modalBox').innerHTML = `<h1>Riwayat kalibrasi</h1>${R52.length > 1 ? '<p class="muted">Masa berlaku alat mengikuti tanggal berlaku yang paling akhir. Hapus catatan lama yang keliru supaya statusnya benar.</p>' : ''}${table(R52, [{l:'Tanggal', f:r => fmtDate(r.calibrated_on)}, {l:'Berlaku s/d', f:r => fmtDate(r.valid_until) + (R52.length > 1 && r === akhir ? ' ' + tag('dipakai', 'good') : '')},
      {l:'No. sertifikat', f:r => `<div>${esc(r.certificate_no || '—')}${baru52(r) ? ' ' + tag('belum aktual', 'warn') : ''}${[r.institution, r.standard_ref, r.notes].filter(Boolean).map(x => `<div class="muted" style="font-size:13px;overflow-wrap:anywhere">${esc(x)}</div>`).join('')}${r.certificate_path ? `<button class="sm ghost" style="margin-top:4px" onclick="dl('reference','${esc(r.certificate_path)}')">Unduh</button>` : ''}</div>`},
      {l:'', f:r => `<span style="display:inline-flex;gap:6px"><button class="sm ghost" style="white-space:nowrap" onclick="calUbah52('${r.id}')">Ubah</button><button class="sm ghost" style="white-space:nowrap;color:var(--crit)" onclick="calHapus52('${r.id}')">Hapus</button></span>`}], 'Belum ada riwayat kalibrasi')}
      <div style="text-align:right;margin-top:12px"><button onclick="closeModal()">Tutup</button></div>`;
    $('#modal').style.display = 'flex';
  };
  // sesudah simpan: segarkan halaman di belakang, lalu buka lagi riwayat alat yang sama
  const segar52 = async (id, pesan) => { closeModal(); await go(S.page); await calHist(id); toast(pesan); };
  window.calUbah52 = id => { const r = R52.find(x => x.id === id), alat = alat52; if (!r) return;
    form('Ubah catatan kalibrasi', [
      {type:'row', items:[{n:'calibrated_on', l:'Tanggal kalibrasi', type:'date', req:1, v:r.calibrated_on}, {n:'valid_until', l:'Berlaku s/d', type:'date', req:1, v:r.valid_until}]},
      {type:'row', items:[{n:'institution', l:'Lembaga / laboratorium', v:r.institution}, {n:'certificate_no', l:'No. sertifikat', v:r.certificate_no}]}, {n:'standard_ref', l:'Standar acuan', v:r.standard_ref},
      {n:'file', l:r.certificate_path ? 'Ganti sertifikat (PDF / foto, opsional)' : 'Sertifikat (PDF / foto, opsional)', type:'file', accept:'.pdf,image/*'}, {n:'notes', l:'Catatan', type:'textarea', rows:2, v:r.notes}
    ], async d => {
      if (d.valid_until < d.calibrated_on) throw new Error('Tanggal berlaku tidak boleh sebelum tanggal kalibrasi.');
      const teks = v => (typeof v === 'string' ? v.trim() : v) || null, w = {calibrated_on:d.calibrated_on, valid_until:d.valid_until, institution:teks(d.institution), certificate_no:teks(d.certificate_no), standard_ref:teks(d.standard_ref), notes:teks(d.notes)};
      if (d.file?.length) { const f = d.file[0], p = `kalibrasi/${alat}/${Date.now()}_${f.name.replace(/[^\w.\-]+/g, '_')}`, up = await sb.storage.from('reference').upload(p, f); if (up.error) throw up.error; w.certificate_path = p; }
      // tanda "belum aktual" hilang hanya bila nomor sertifikatnya sudah diganti dengan yang asli
      if (baru52(r) && w.certificate_no && w.certificate_no !== r.certificate_no && !/^SINT/i.test(w.certificate_no)) w.data_source = 'Input portal';
      const {data, error} = await sb.from('equipment_calibrations').update(w).eq('id', id).select('id'); if (error) throw error; if (!data?.length) throw new Error('Perubahan ditolak. Hanya Section Head yang bisa mengubah data ini.');
      setTimeout(() => segar52(alat, 'Catatan kalibrasi diperbarui'), 0); // sesudah formulir menutup dirinya
    }, 'Simpan perubahan'); };
  window.calHapus52 = async id => { const r = R52.find(x => x.id === id), alat = alat52; if (!r) return;
    if (!confirm(`Hapus catatan kalibrasi ${polos52(r)}? Tidak bisa dibatalkan.${R52.length === 1 ? ' Alat ini akan tidak punya catatan kalibrasi.' : ''}`)) return;
    const {data, error} = await sb.from('equipment_calibrations').delete().eq('id', id).select('id'); if (error) return toast(error.message, true); if (!data?.length) return toast('Penghapusan ditolak.', true);
    await segar52(alat, 'Catatan kalibrasi dihapus'); };
}
if (window.KAMUS_EN) for (const [k, v] of Object.entries({'Masa berlaku alat mengikuti tanggal berlaku yang paling akhir. Hapus catatan lama yang keliru supaya statusnya benar.':'The instrument follows the latest validity date. Delete wrong old records so its status is correct.', 'dipakai':'in use', 'belum aktual':'not actual yet', 'Ubah catatan kalibrasi':'Edit calibration record', 'Berlaku s/d':'Valid until', 'Lembaga / laboratorium':'Institution / laboratory', 'Ganti sertifikat (PDF / foto, opsional)':'Replace certificate (PDF / photo, optional)', 'Sertifikat (PDF / foto, opsional)':'Certificate (PDF / photo, optional)', 'Tanggal berlaku tidak boleh sebelum tanggal kalibrasi.':'The validity date cannot be before the calibration date.', 'Catatan kalibrasi diperbarui':'Calibration record updated', 'Catatan kalibrasi dihapus':'Calibration record deleted'})) if (!Object.hasOwn(window.KAMUS_EN, k)) window.KAMUS_EN[k] = v;
