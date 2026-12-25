// Ikon aplikasi dari sumber vektor: assets/ikon.svg (utuh) dan assets/ikon-depan.svg (lapisan depan ikon adaptif)
const sharp = require('sharp'), KUNING = '#FFC400', MALAM = '#0B1626';
const polos = (n, w) => sharp({create:{width:n, height:n, channels:4, background:w}});
// 'adaptif': dijalankan setelah capacitor-assets, latar ikon memenuhi seluruh bidang tanpa tepi
if (process.argv[2] === 'adaptif') { const fs = require('fs'); for (const n of ['ic_launcher', 'ic_launcher_round']) { const p = `android/app/src/main/res/mipmap-anydpi-v26/${n}.xml`; fs.writeFileSync(p, fs.readFileSync(p, 'utf8').replace(/<background>[\s\S]*?<\/background>/, '<background android:drawable="@mipmap/ic_launcher_background" />')); } }
else (async () => {
  await sharp('assets/ikon.svg', {density:300}).resize(1024, 1024).png().toFile('assets/icon-only.png');
  await sharp('assets/ikon-depan.svg', {density:300}).resize(1024, 1024).png().toFile('assets/icon-foreground.png');
  await polos(1024, KUNING).png().toFile('assets/icon-background.png');
  const i = await sharp('assets/ikon.svg', {density:300}).resize(640, 640).png().toBuffer();
  for (const f of ['splash.png', 'splash-dark.png']) await polos(2732, MALAM).composite([{input:i, gravity:'center'}]).png().toFile('assets/' + f);
})().catch(e => { console.error(e); process.exit(1); });
