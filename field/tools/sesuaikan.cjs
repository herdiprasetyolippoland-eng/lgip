// Capacitor 6 memanggil tar lama (tar.default.extract); tar yang sudah ditambal hanya punya tar.extract.
// Dijalankan sekali setelah npm ci. Berhenti dengan pesan jelas bila isi berkasnya tidak lagi seperti yang dikenal.
const fs = require('fs'), p = require.resolve('@capacitor/cli/dist/util/template.js'), s = fs.readFileSync(p, 'utf8'), lama = 'tar_1.default.extract(', baru = '(tar_1.default ?? tar_1).extract(';
if (s.includes(baru)) console.log('tar sudah disesuaikan'); else if (!s.includes(lama)) { console.error('Isi ' + p + ' berubah: periksa tools/sesuaikan.cjs'); process.exit(1); } else {
  const b = s.replace(/const tar_1 = .*/, 'const tar_1 = require("tar");').replace(lama, baru); fs.writeFileSync(p, b); if (typeof require('tar').extract !== 'function') { console.error('tar.extract tidak ada'); process.exit(1); } console.log('tar disesuaikan untuk Capacitor 6'); }
