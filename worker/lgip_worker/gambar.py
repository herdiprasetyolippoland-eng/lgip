"""Pembaca gambar unit (paket 6.1): mengubah DXF Engineering menjadi bahan mentah titik rencana per unit.

Yang dibaca hanya bentuk dan letaknya. Arti tiap layer (batas kavling, pancang, as kolom, dan seterusnya) dipilih Data Processing di Portal,
lalu Section Head menerima hasilnya sebagai versi desain. Modul ini tidak menebak ukuran atau elevasi.
"""
from __future__ import annotations

import io
import math

import ezdxf

MAKS = {"titik": 30000, "poligon": 6000, "garis": 20000, "teks": 20000}
SATUAN = {0: None, 1: "inci", 2: "kaki", 4: "milimeter", 5: "sentimeter", 6: "meter"}


def _teks(e) -> str:
    try:
        s = e.plain_text() if e.dxftype() == "MTEXT" else e.dxf.text
    except Exception:
        return ""
    return " ".join(str(s).split())[:60]


def _uraikan(ent, layer0=None, dalam=0):
    """Isi blok dikeluarkan bertingkat; layer '0' di dalam blok mengikuti layer bloknya, sama seperti di AutoCAD."""
    for e in ent:
        la = e.dxf.layer if e.dxf.hasattr("layer") else "0"
        la = layer0 if la == "0" and layer0 else la
        if e.dxftype() == "INSERT":
            yield e, la
            if dalam < 4:
                try:
                    anak = [v for k in (e.multi_insert() if e.mcount > 1 else [e]) for v in k.virtual_entities()]
                except Exception:
                    continue
                yield from _uraikan(anak, la, dalam + 1)
        else:
            yield e, la


def baca_gambar(data: bytes) -> dict:
    if data[:4] == b"AC10" or data[:22].startswith(b"AutoCAD Binary DXF"):
        raise ValueError("Berkas ini DWG atau DXF biner. Di AutoCAD atau Civil 3D pakai SAVEAS, lalu pilih DXF.")
    try:
        doc = ezdxf.read(io.StringIO(data.decode("utf-8", errors="replace").replace("\r\n", "\n").replace("\r", "\n")))
    except Exception as x:
        raise ValueError("DXF tidak bisa dibaca. Simpan ulang dari AutoCAD atau Civil 3D sebagai DXF.") from x
    L, urut, o = {}, [], {k: [] for k in MAKS}
    mati = {la.dxf.name for la in doc.layers if la.is_off() or la.is_frozen()}

    def lap(nama):
        if nama not in L:
            L[nama] = {"nama": nama, "lingkaran": 0, "titik": 0, "blok": 0, "poligon": 0, "garis": 0, "teks": 0, "tersembunyi": nama in mati}
            urut.append(nama)
        return L[nama], urut.index(nama)

    r = lambda v: round(float(v), 4)
    lewat = 0
    for e, la in _uraikan(doc.modelspace()):
        t = e.dxftype()
        try:
            if t in ("CIRCLE", "POINT", "INSERT"):
                d, i = lap(la)
                if t == "CIRCLE":
                    c = e.ocs().to_wcs(e.dxf.center); x = {"k": "C", "r": r(e.dxf.radius)}
                elif t == "POINT":
                    c = e.dxf.location; x = {"k": "P"}
                else:
                    c = e.ocs().to_wcs(e.dxf.insert); x = {"k": "I", "b": e.dxf.name[:40]}
                    a = [" ".join(str(q.dxf.text).split())[:60] for q in e.attribs if str(q.dxf.text).strip()]
                    if a:
                        x["t"] = a[:6]
                        for q in e.attribs:
                            s = str(q.dxf.text).strip()
                            if s:
                                p = q.dxf.insert; o["teks"].append({"l": i, "x": r(p[0]), "y": r(p[1]), "s": " ".join(s.split())[:60]})
                d[{"C": "lingkaran", "P": "titik", "I": "blok"}[x["k"]]] += 1
                o["titik"].append({"l": i, "x": r(c[0]), "y": r(c[1]), "z": r(c[2]), **x})
            elif t in ("LWPOLYLINE", "POLYLINE"):
                if t == "LWPOLYLINE":
                    v = [tuple(p)[:3] for p in e.vertices_in_wcs()]; tutup = bool(e.closed)
                else:
                    if e.is_poly_face_mesh or e.is_polygon_mesh:
                        continue
                    v = [tuple(p) for p in e.points_in_wcs()]; tutup = bool(e.is_closed)
                if len(v) > 3 and math.dist(v[0][:2], v[-1][:2]) < 0.005:
                    v, tutup = v[:-1], True
                if len(v) < 2:
                    continue
                d, i = lap(la); j = "poligon" if tutup and len(v) >= 3 else "garis"; d[j] += 1
                o[j].append({"l": i, "v": [[r(p[0]), r(p[1])] for p in v[:400]], "z": r(v[0][2])})
            elif t == "LINE":
                d, i = lap(la); d["garis"] += 1; o["garis"].append({"l": i, "v": [[r(e.dxf.start[0]), r(e.dxf.start[1])], [r(e.dxf.end[0]), r(e.dxf.end[1])]], "z": r(e.dxf.start[2])})
            elif t in ("TEXT", "MTEXT"):
                s = _teks(e)
                if s:
                    p = e.dxf.insert
                    if t == "TEXT" and (e.dxf.halign or e.dxf.valign) and e.dxf.hasattr("align_point"):
                        p = e.dxf.align_point
                    d, i = lap(la); d["teks"] += 1; o["teks"].append({"l": i, "x": r(p[0]), "y": r(p[1]), "s": s})
        except Exception:
            lewat += 1
    for k, n in MAKS.items():
        if len(o[k]) > n:
            raise ValueError(f"Gambar ini memuat {len(o[k])} {k}, batasnya {n}. Simpan hanya layer unit yang diperlukan, lalu unggah ulang.")
    if not o["titik"] and not o["poligon"] and not o["garis"]:
        raise ValueError("Tidak ada objek yang terbaca di model space.")
    return {"layer": [L[n] for n in urut], **o, "satuan": SATUAN.get(doc.units, "lain"), "dilewati": lewat}


def periksa_letak(g: dict, pusat, jarak_m: float = 5000.0) -> str:
    """Gambar arsitektur sering memakai koordinat lokal atau milimeter; itu ditolak, bukan digeser diam-diam."""
    X = [t["x"] for t in g["titik"]] + [v[0] for p in g["poligon"] + g["garis"] for v in p["v"]]
    Y = [t["y"] for t in g["titik"]] + [v[1] for p in g["poligon"] + g["garis"] for v in p["v"]]
    X.sort(); Y.sort(); x, y = X[len(X) // 2], Y[len(Y) // 2]
    if math.dist((x, y), pusat) <= jarak_m:
        return f"pusat gambar {math.dist((x, y), pusat):.0f} m dari blok"
    if any(math.dist((x * f, y * f), pusat) <= jarak_m for f in (0.001, 0.01, 0.0254, 0.3048)):
        raise ValueError("Gambar berada di koordinat proyek, tetapi satuannya bukan meter. Ubah satuan gambar menjadi meter, lalu ekspor ulang.")
    if math.dist((y, x), pusat) <= jarak_m:
        raise ValueError("Timur dan utara pada gambar tertukar.")
    raise ValueError(f"Gambar tidak berada di koordinat UTM blok ini (pusat gambar E {x:.1f}, N {y:.1f}). Letakkan dulu pada koordinat proyek di Civil 3D, lalu ekspor ulang.")
