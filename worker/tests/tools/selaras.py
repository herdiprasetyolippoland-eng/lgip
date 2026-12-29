"""Pemeriksaan selaras: setiap fungsi dan tabel yang dipanggil Portal dan Android harus ada di database.

    LGIP_DB_URL=... python tests/tools/selaras.py        (dijalankan dari folder worker)
Keluar dengan kode 1 bila ada panggilan ke nama yang tidak ada.
"""
import glob
import os
import re
import sys

import psycopg

AKAR = os.path.join(os.path.dirname(__file__), "..", "..", "..")
c = psycopg.connect(os.environ["LGIP_DB_URL"], autocommit=True)
fungsi = {r[0] for r in c.execute("select proname from pg_proc where pronamespace = 'public'::regnamespace")}
tabel = {r[0] for r in c.execute("select relname from pg_class where relnamespace = 'public'::regnamespace and relkind in ('r', 'v')")}
wadah = {r[0] for r in c.execute("select id from storage.buckets")}
salah = []
for nama, pola in (("Portal", "web/*.js"), ("Portal", "web/*.html"), ("Android", "field/www/*.js"), ("Android", "field/www/*.html")):
    for f in sorted(glob.glob(os.path.join(AKAR, pola))):
        t = open(f, encoding="utf-8", errors="replace").read()
        for m in re.finditer(r"\.rpc\(\s*['\"`]([A-Za-z0-9_]+)['\"`]", t):
            if m.group(1) not in fungsi:
                salah.append(f"{nama} {os.path.basename(f)}: fungsi {m.group(1)} tidak ada di database")
        for m in re.finditer(r"\.from\(\s*['\"`]([A-Za-z0-9_-]+)['\"`]", t):
            if m.group(1) not in tabel and m.group(1) not in wadah:
                salah.append(f"{nama} {os.path.basename(f)}: tabel atau view {m.group(1)} tidak ada di database")
for s in sorted(set(salah)):
    print("  GAGAL " + s)
print(f"HASIL selaras: {len(fungsi)} fungsi, {len(tabel)} tabel dan view; {len(set(salah))} panggilan ke nama yang tidak ada")
sys.exit(1 if salah else 0)
