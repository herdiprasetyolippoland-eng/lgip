// hasil baca gambar (stdin) menjadi unit dan titik rencana, dengan modul yang sama seperti Portal
const G = require('../../../web/unit_gambar.js'), g = JSON.parse(require('fs').readFileSync(0)), M = G.tebak(g), U = G.unit(g, M), peil = Object.fromEntries(U.unit.map(u => [u.kode, 17])), T = G.titik(g, M, U.unit, {peil, beda:{PCG:-.8, BWP:0, KLM:0, SLF:-.3, ASB:0}, tinggi:3, lantai:true});
console.log(JSON.stringify({peran:M, unit:U.unit.map(u => ({kode:u.kode, batas:u.batas, peil:17})), titik:T.titik, luar:T.luar, ganda:U.ganda}));
