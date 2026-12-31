"""Menggabungkan skrip Portal menjadi satu berkas unduhan saat diterbitkan, supaya browser cukup sekali meminta ke server.
   python3 field/tools/gabung.py <folder situs>/web
Berkas sumber tidak berubah. Tiap berkas tetap dijalankan sendiri-sendiri sesuai urutan di index.html, jadi galat di satu
berkas tidak menghentikan berkas berikutnya, dan nama berkas tetap terbaca di konsol browser."""
import json, os, re, sys
W = sys.argv[1]; H = os.path.join(W, "index.html"); t = open(H, encoding="utf-8").read()
awal = t.rfind("</script>", 0, t.index('<script src="stage34.js">')) + len("</script>"); kepala, ekor = t[:awal], t[awal:]
pola = re.compile(r'<script src="([^"?]+\.js)"></script>\n?'); daftar = pola.findall(ekor)
if len(daftar) < 50 or pola.sub("", ekor).strip() != "</body>\n</html>": sys.exit("Susunan skrip di akhir index.html berbeda dari yang diharapkan. Penggabungan dihentikan.")
isi = [[n.replace("../", ""), open(os.path.normpath(os.path.join(W, n)), encoding="utf-8").read()] for n in daftar]
js = ("/* Hasil gabungan otomatis. Sumbernya ada di folder web/ repo LINTANG. */\n(function () { var L = " + json.dumps(isi, ensure_ascii=False).replace("\u2028", "\\u2028").replace("\u2029", "\\u2029") +
      ";\nfor (var i = 0; i < L.length; i++) { var s = document.createElement('script'); s.textContent = L[i][1] + '\\n//# sourceURL=' + L[i][0]; document.body.appendChild(s); } })();\n")
open(os.path.join(W, "gabungan.js"), "w", encoding="utf-8").write(js)
open(H, "w", encoding="utf-8").write(kepala + '\n<script src="gabungan.js"></script>\n</body>\n</html>\n')
print(f"{len(daftar)} skrip digabung menjadi gabungan.js ({len(js.encode()) // 1024} KB)")
