"""Mengunduh pustaka pihak ketiga dan memastikan isinya persis versi yang sudah diperiksa (SHA-256).

    python3 field/tools/pustaka.py <folder>            pustaka Android  (field/www/vendor)
    python3 field/tools/pustaka.py <folder> portal     pustaka Portal   (web/vendor)

Android:
  SheetJS CE 0.20.3 (Apache-2.0): versi di cdnjs dan npm (0.18.5) punya celah yang sudah diumumkan, jadi tidak dipakai.
  Delaunator 5.0.1 dan Constrainautor 4.1.0 (ISC): triangulasi untuk pratinjau terrain.
Portal (sejak v2.4.1 tidak lagi memuat skrip dari CDN):
  Leaflet 1.9.4 (BSD-2-Clause), Leaflet.draw 1.0.4 (MIT), MapLibre GL JS 5.24.2 (BSD-3-Clause), three.js r128 (MIT).
  supabase-js 2.121.0 (MIT) dipakai bersama dari field/www/vendor/supabase.js.
Daftar lisensi lengkap: PIHAK_KETIGA.md."""
import hashlib, io, pathlib, sys, tarfile, time, urllib.request
NPM = "https://registry.npmjs.org/"
LEAFLET, DRAW = NPM + "leaflet/-/leaflet-1.9.4.tgz", NPM + "leaflet-draw/-/leaflet-draw-1.0.4.tgz"
MAPLIBRE, THREE = NPM + "maplibre-gl/-/maplibre-gl-5.24.2.tgz", NPM + "three/-/three-0.128.0.tgz"
ANDROID = [
    ("xlsx.js", "https://cdn.sheetjs.com/xlsx-0.20.3/package/dist/xlsx.core.min.js", None, "197255b0c278588117e45c14c1b25398562864cd9ffa9752c4b4d29f6d9bfd27"),
    ("delaunator.js", NPM + "delaunator/-/delaunator-5.0.1.tgz", "package/delaunator.min.js", "56f3e7c17ce43168756f905293d5b71f5dbe19d5b9b58b02b1207adb7e25f15a"),
    ("constrainautor.js", NPM + "@kninnug/constrainautor/-/constrainautor-4.1.0.tgz", "package/lib/Constrainautor.min.js", "12d8dd1d60cde77734b568964697a7599c1316d8c2d4dcd13504356ecdcb13c9")]
PORTAL = [
    ("leaflet.js", LEAFLET, "package/dist/leaflet.js", "db49d009c841f5ca34a888c96511ae936fd9f5533e90d8b2c4d57596f4e5641a"),
    ("leaflet.css", LEAFLET, "package/dist/leaflet.css", "a7837102824184820dfa198d1ebcd109ff6d0ff9a2672a074b9a1b4d147d04c6"),
    ("images/layers.png", LEAFLET, "package/dist/images/layers.png", "1dbbe9d028e292f36fcba8f8b3a28d5e8932754fc2215b9ac69e4cdecf5107c6"),
    ("images/layers-2x.png", LEAFLET, "package/dist/images/layers-2x.png", "066daca850d8ffbef007af00b06eac0015728dee279c51f3cb6c716df7c42edf"),
    ("images/marker-icon.png", LEAFLET, "package/dist/images/marker-icon.png", "574c3a5cca85f4114085b6841596d62f00d7c892c7b03f28cbfa301deb1dc437"),
    ("images/marker-icon-2x.png", LEAFLET, "package/dist/images/marker-icon-2x.png", "00179c4c1ee830d3a108412ae0d294f55776cfeb085c60129a39aa6fc4ae2528"),
    ("images/marker-shadow.png", LEAFLET, "package/dist/images/marker-shadow.png", "264f5c640339f042dd729062cfc04c17f8ea0f29882b538e3848ed8f10edb4da"),
    ("leaflet.draw.js", DRAW, "package/dist/leaflet.draw.js", "b22a1f7385308e5adadd85a4c2d84e9fc523ebd70d37868cba0fe2387362460b"),
    ("leaflet.draw.css", DRAW, "package/dist/leaflet.draw.css", "5f30f74696873efee5cd7f6ab7eda7d63e5c5a3e3c3b6e0ab2068662928df31f"),
    ("images/spritesheet.png", DRAW, "package/dist/images/spritesheet.png", "a8978a1d3d21d8ee6f16cce342ff67fc47c4241f52161f05baf88f15e1058199"),
    ("images/spritesheet-2x.png", DRAW, "package/dist/images/spritesheet-2x.png", "fa2c95e0610f3787c879645e42b86ad010c305f8312e116841730d00d4ab72b7"),
    ("images/spritesheet.svg", DRAW, "package/dist/images/spritesheet.svg", "7077bae968047180921324df351d95fe2f021cdaefa01e20645162402f767da4"),
    ("maplibre-gl.js", MAPLIBRE, "package/dist/maplibre-gl.js", "e9981d3455ab05bc493f11b7ec16148d4445335722dc1f48effb8abccf896db9"),
    ("maplibre-gl.css", MAPLIBRE, "package/dist/maplibre-gl.css", "ab1e70d59ec40465bae7e7030da2f3ccf28133fd502e62bd598eefbadfd7a732"),
    ("three.min.js", THREE, "package/build/three.min.js", "9274bbcec8d96168626c732b5d31c775aa8cfb7eaa0599bec0c175908a2c1ce2")]

d = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "www/vendor")
P = PORTAL if len(sys.argv) > 2 and sys.argv[2] == "portal" else ANDROID
unduhan = {}                                              # satu arsip diunduh sekali walau dipakai beberapa berkas


def ambil(url):
    if url not in unduhan:
        for n in range(4):
            try:
                unduhan[url] = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "lgip-build"}), timeout=60).read()
                break
            except Exception as e:
                if n == 3: sys.exit(f"{url} tidak bisa diunduh: {e}")
                time.sleep(5 * (n + 1))
    return unduhan[url]


for nama, url, isi, sha in P:
    f = d / nama; f.parent.mkdir(parents=True, exist_ok=True); ok = lambda b: hashlib.sha256(b).hexdigest() == sha
    if not (f.exists() and ok(f.read_bytes())):
        b = ambil(url)
        if isi: b = tarfile.open(fileobj=io.BytesIO(b)).extractfile(isi).read()
        if not ok(b): sys.exit(f"Isi {nama} berbeda dari yang sudah diperiksa. Pembangunan dihentikan.")
        f.write_bytes(b)
    print("Siap:", f)
