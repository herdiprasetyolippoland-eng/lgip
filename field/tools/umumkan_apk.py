"""Setelah APK terbit: pastikan berkasnya bisa diunduh, lalu minta HP tim memperbarui (rilis_apk di database)."""
import os, sys, time, urllib.request
import psycopg

versi, url = sys.argv[1], sys.argv[2]
for i in range(10):
    try:
        with urllib.request.urlopen(urllib.request.Request(url, method="HEAD"), timeout=30) as r:
            if r.status == 200 and int(r.headers.get("Content-Length") or 0) > 1_000_000:
                break
    except OSError:
        pass
    time.sleep(6)
else:
    raise SystemExit("APK belum bisa diunduh, jadi HP tim tidak diminta memperbarui.")
with psycopg.connect(os.environ["LGIP_DB_URL"], prepare_threshold=None) as c:
    if c.execute("select to_regprocedure('public.rilis_apk(text,text,boolean)')").fetchone()[0] is None:
        print("::warning::Skrip 84 belum dijalankan di database. HP tim belum diminta memperbarui."); raise SystemExit(0)
    h = c.execute("select rilis_apk(%s, %s)", (versi, url)).fetchone()[0]
print(f"Versi {versi}: {h['hasil']}." + (f" Wajib mulai {h['wajib']}." if h.get("baru") == versi else " Langsung wajib." if h["hasil"] == "diumumkan" else ""))
