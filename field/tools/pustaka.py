"""Mengunduh pustaka pembaca Excel (SheetJS CE 0.20.3, Apache-2.0) dan memastikan isinya persis versi yang sudah diperiksa.
Versi lama di cdnjs dan npm (0.18.5) punya celah yang sudah diumumkan, jadi tidak dipakai."""
import hashlib, pathlib, sys, time, urllib.request
URL = "https://cdn.sheetjs.com/xlsx-0.20.3/package/dist/xlsx.core.min.js"
SHA = "197255b0c278588117e45c14c1b25398562864cd9ffa9752c4b4d29f6d9bfd27"
f = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "www/vendor") / "xlsx.js"
ok = lambda b: hashlib.sha256(b).hexdigest() == SHA
if not (f.exists() and ok(f.read_bytes())):
    for n in range(4):
        try:
            b = urllib.request.urlopen(urllib.request.Request(URL, headers={"User-Agent": "lgip-build"}), timeout=60).read()
            break
        except Exception as e:
            if n == 3: sys.exit(f"SheetJS tidak bisa diunduh: {e}")
            time.sleep(5 * (n + 1))
    if not ok(b): sys.exit("Isi SheetJS berbeda dari yang sudah diperiksa. Pembangunan dihentikan.")
    f.parent.mkdir(parents=True, exist_ok=True); f.write_bytes(b)
print("SheetJS siap:", f)
