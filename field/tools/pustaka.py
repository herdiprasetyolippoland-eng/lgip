"""Mengunduh pustaka Android dan memastikan isinya persis versi yang sudah diperiksa.
SheetJS CE 0.20.3 (Apache-2.0): versi di cdnjs dan npm (0.18.5) punya celah yang sudah diumumkan, jadi tidak dipakai.
Delaunator 5.0.1 dan Constrainautor 4.1.0 (ISC): triangulasi untuk pratinjau terrain."""
import hashlib, io, pathlib, sys, tarfile, time, urllib.request
P = [("xlsx.js", "https://cdn.sheetjs.com/xlsx-0.20.3/package/dist/xlsx.core.min.js", None, "197255b0c278588117e45c14c1b25398562864cd9ffa9752c4b4d29f6d9bfd27"),
     ("delaunator.js", "https://registry.npmjs.org/delaunator/-/delaunator-5.0.1.tgz", "package/delaunator.min.js", "56f3e7c17ce43168756f905293d5b71f5dbe19d5b9b58b02b1207adb7e25f15a"),
     ("constrainautor.js", "https://registry.npmjs.org/@kninnug/constrainautor/-/constrainautor-4.1.0.tgz", "package/lib/Constrainautor.min.js", "12d8dd1d60cde77734b568964697a7599c1316d8c2d4dcd13504356ecdcb13c9")]
d = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "www/vendor"); d.mkdir(parents=True, exist_ok=True)
for nama, url, isi, sha in P:
    f = d / nama; ok = lambda b: hashlib.sha256(b).hexdigest() == sha
    if not (f.exists() and ok(f.read_bytes())):
        for n in range(4):
            try:
                b = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "lgip-build"}), timeout=60).read()
                break
            except Exception as e:
                if n == 3: sys.exit(f"{nama} tidak bisa diunduh: {e}")
                time.sleep(5 * (n + 1))
        if isi: b = tarfile.open(fileobj=io.BytesIO(b)).extractfile(isi).read()
        if not ok(b): sys.exit(f"Isi {nama} berbeda dari yang sudah diperiksa. Pembangunan dihentikan.")
        f.write_bytes(b)
    print("Siap:", f)
