"""Pertukaran data dengan Autodesk Civil 3D: LandXML 1.2 dan DXF.

LandXML menyimpan titik surface sebagai "Northing Easting Elevation" dan
segitiga (Faces) sebagai indeks titik 1-based — format yang diimpor Civil 3D
sebagai TIN surface apa adanya (tanpa triangulasi ulang).
"""
from __future__ import annotations

import io
import os
import json
import math
import re
import xml.etree.ElementTree as ET
from datetime import datetime

import ezdxf
import numpy as np
from shapely.geometry import LineString, Polygon

NS = "http://www.landxml.org/schema/LandXML-1.2"


def _fmt(v: float, d: int = 4) -> str:
    return f"{v:.{d}f}"


def write_landxml(*, name: str, xyz: np.ndarray, tris: np.ndarray, epsg: int, vdatum: str, project: str,
                  points: list[tuple] | None = None, breaklines: list[np.ndarray] | None = None,
                  boundary: np.ndarray | None = None, description: str = "") -> bytes:
    """xyz: (n,3) E,N,Z ; tris: (m,3) indeks 0-based ; points: [(no, E, N, Z, desc)]."""
    root = ET.Element("LandXML", {"xmlns": NS, "version": "1.2", "date": datetime.now().strftime("%Y-%m-%d"),
                                  "time": datetime.now().strftime("%H:%M:%S"), "language": "English", "readOnly": "false"})
    ET.SubElement(root, "Units").append(ET.Element("Metric", {
        "areaUnit": "squareMeter", "linearUnit": "meter", "volumeUnit": "cubicMeter",
        "temperatureUnit": "celsius", "pressureUnit": "milliBars", "angularUnit": "decimal degrees", "directionUnit": "decimal degrees"}))
    ET.SubElement(root, "CoordinateSystem", {"epsgCode": str(epsg), "verticalDatum": vdatum, "desc": f"EPSG:{epsg} / {vdatum}"})
    ET.SubElement(root, "Project", {"name": project, "desc": description})
    ET.SubElement(root, "Application", {"name": "LINTANG, Lippoland Integrated Analytics & Geospatial", "manufacturer": "PT Lippoland", "version": "0.2.0"})
    if points:
        cg = ET.SubElement(root, "CgPoints", {"name": f"{name}_points"})
        for no, e, n, z, d in points:
            p = ET.SubElement(cg, "CgPoint", {"name": str(no), "desc": d or "", "code": (d or "").split(" ")[0]})
            p.text = f"{_fmt(n)} {_fmt(e)} {_fmt(z)}"
    surfs = ET.SubElement(root, "Surfaces")
    s = ET.SubElement(surfs, "Surface", {"name": name, "desc": description})
    src = ET.SubElement(s, "SourceData")
    if boundary is not None and len(boundary) > 2:
        bs = ET.SubElement(ET.SubElement(src, "Boundaries"), "Boundary", {"name": "Batas", "bndType": "outer", "edgeTrim": "true"})
        ET.SubElement(bs, "PntList2D").text = " ".join(f"{_fmt(y)} {_fmt(x)}" for x, y in boundary[:, :2])
    if breaklines:
        bl = ET.SubElement(src, "Breaklines")
        for i, line in enumerate(breaklines):
            b = ET.SubElement(bl, "Breakline", {"name": f"BL{i + 1}", "brkType": "standard"})
            ET.SubElement(b, "PntList3D").text = " ".join(f"{_fmt(y)} {_fmt(x)} {_fmt(z)}" for x, y, z in line)
    d = ET.SubElement(s, "Definition", {"surfType": "TIN", "area2DSurf": "0", "elevMax": _fmt(float(xyz[:, 2].max())),
                                         "elevMin": _fmt(float(xyz[:, 2].min()))})
    pn = ET.SubElement(d, "Pnts")
    for i, (x, y, z) in enumerate(xyz):
        ET.SubElement(pn, "P", {"id": str(i + 1)}).text = f"{_fmt(y)} {_fmt(x)} {_fmt(z)}"
    fc = ET.SubElement(d, "Faces")
    for a, b, c in tris:
        ET.SubElement(fc, "F").text = f"{a + 1} {b + 1} {c + 1}"
    ET.indent(root, space=" ")
    return b'<?xml version="1.0" encoding="UTF-8"?>\n' + ET.tostring(root, encoding="utf-8")


def read_landxml(data: bytes) -> dict:
    """Kembalikan {'surfaces':[{name, xyz, tris, breaklines}], 'points':[(no,E,N,Z,desc)], 'epsg':int|None}."""
    root = ET.fromstring(data)
    ns = root.tag.split("}")[0].strip("{") if root.tag.startswith("{") else ""
    t = (lambda x: f"{{{ns}}}{x}") if ns else (lambda x: x)
    out = {"surfaces": [], "points": [], "epsg": None, "crs": None, "vdatum": None, "satuan": None}
    un = next(iter(root.iter(t("Units"))), None)
    for u in (un if un is not None else []):
        out["satuan"] = u.get("linearUnit") or u.tag.split("}")[-1]
    cs = root.find(t("CoordinateSystem"))
    if cs is not None:
        out["crs"] = cs.get("name") or cs.get("desc") or cs.get("horizontalCoordinateSystemName")
        out["vdatum"] = cs.get("verticalDatum")
        try:
            out["epsg"] = int(cs.get("epsgCode"))
        except (TypeError, ValueError):                      # Civil 3D sering hanya menulis nama zona, misalnya UTM84-48S
            m = re.search(r"UTM(?:84|\b).{0,12}?(\d{1,2})\s*([NS])\b", " ".join(filter(None, [out["crs"], cs.get("desc")])).upper().replace("ZONE", ""))
            if m:
                out["epsg"] = (32600 if m[2] == "N" else 32700) + int(m[1])
    for cg in root.iter(t("CgPoint")):
        v = (cg.text or "").split()
        if len(v) >= 2:
            n, e = float(v[0]), float(v[1])
            z = float(v[2]) if len(v) > 2 else float("nan")
            out["points"].append((cg.get("name") or cg.get("pntRef") or "", e, n, z, cg.get("desc") or cg.get("code") or ""))
    for s in root.iter(t("Surface")):
        d = s.find(t("Definition"))
        if d is None:
            continue
        ids, coords = [], []
        for p in d.find(t("Pnts")).iter(t("P")):
            v = p.text.split()
            ids.append(p.get("id"))
            coords.append((float(v[1]), float(v[0]), float(v[2])))
        index = {k: i for i, k in enumerate(ids)}
        tris = []
        for f in d.find(t("Faces")).iter(t("F")):
            if f.get("i") == "1":          # face tak terlihat (di luar boundary Civil 3D)
                continue
            a = f.text.split()[:3]
            tris.append([index[a[0]], index[a[1]], index[a[2]]])
        bls = []
        sd = s.find(t("SourceData"))
        if sd is not None:
            for b in sd.iter(t("PntList3D")):
                v = np.array(b.text.split(), float).reshape(-1, 3)
                bls.append(v[:, [1, 0, 2]])
        out["surfaces"].append({"name": s.get("name") or "Surface", "xyz": np.array(coords, float),
                                "tris": np.array(tris, int).reshape(-1, 3), "breaklines": bls})
    return out


# Layer dan warna yang sama dengan DXF dari aplikasi Android (field/www/tin.js), supaya gambar PIC dan gambar server bisa ditumpuk langsung
# Layer mengikuti Standar Drawing v1.1 (kamus layer induk LippoLand). Warna, jenis garis dan tebal garis dibaca dari layer_induk.json.
with open(os.path.join(os.path.dirname(__file__), "layer_induk.json"), encoding="utf-8") as _f:
    LAYER_INDUK = json.load(_f)["layer"]
DXF_JENIS_GARIS = {"C": "Continuous", "D": "DASHED", "DD": "DASHDOT", "CT": "CENTER", "H": "HIDDEN"}
L_TITIK, L_TITIK_AB, L_LABEL = "V-SM02-PNT-TOPO-PT-EXST", "V-SM05-LEVEL-AB-PT-AB", "V-SM02-PNT-LBL-EXST"
L_MAYOR, L_MINOR, L_KONTUR_LABEL = "V-SM02-CNTR-MAJ-LN-EXST", "V-SM02-CNTR-MIN-LN-EXST", "V-SM02-CNTR-LBL-EXST"
L_BATAS, L_TIN, L_BREAKLINE = "V-SM02-SURF-BOUND-PG-EXST", "V-SM02-SURF-TIN-LN-EXST", "V-SM02-BRK-GEN-LN-EXST"
L_DTA, L_ALUR, L_CEKUNGAN = "V-SM02-HYD-WSHD-PG-EXST", "V-SM02-HYD-STRM-LN-EXST", "V-SM02-HYD-POND-PG-EXST"      # hidrologi dari surface (v3.7.0)
# Layer objek surface menurut statusnya: tanah asli (EXST), as-built (AB), rencana (DESN). Urutan: kontur mayor, kontur minor, angka kontur, batas, TIN, breakline.
DXF_SURFACE = {"EXST": (L_MAYOR, L_MINOR, L_KONTUR_LABEL, L_BATAS, L_TIN, L_BREAKLINE),
               "AB": ("V-SM05-CNTR-MAJ-LN-AB", "V-SM05-CNTR-MIN-LN-AB", "V-SM05-CNTR-LBL-AB", "V-SM05-SURF-BOUND-PG-AB", "V-SM05-SURF-TIN-LN-AB", "V-SM05-BRK-GEN-LN-AB"),
               "DESN": ("C-SM05-CNTR-MAJ-LN-DESN", "C-SM05-CNTR-MIN-LN-DESN", "C-SM05-CNTR-LBL-DESN", "C-SM05-SURF-BOUND-PG-DESN", "C-SM05-SURF-TIN-LN-DESN", L_BREAKLINE)}


def status_surface(kind=None, points=None) -> str:
    """Status surface untuk layer DXF. FG = rencana (DESN). Selain itu as-built (AB) bila lebih dari separuh titik berelevasi
    berkode awalan ab-; sisanya tanah asli (EXST). Aturan yang sama dipakai tin.js di HP."""
    if str(kind or "").upper() == "FG":
        return "DESN"
    z = [str(p[4] or "").strip().lower() for p in points or [] if len(p) > 4 and p[3] not in (None, 0) and str(p[4] or "").strip().lower() not in ("xx", "ab-xx")]
    return "AB" if z and sum(c.startswith("ab-") for c in z) * 2 > len(z) else "EXST"



def write_dxf(*, points=None, contours=None, boundary=None, tin=None, breaklines=None, lines=None, layers=None, layers_ab=None, garis=None,
              status: str = "EXST", text_height: float = 0.5, hidro=None) -> bytes:
    """DXF R2013 berlapis. points = [(no, e, n, z, kode[, deskripsi])], lines = [(kode, [(e, n, z)...])] garis dan poligon menurut kode,
    layers = {kode dasar: layer induk}, layers_ab = {kode dasar: layer as-built} untuk kode berawalan ab-, garis = kode yang berupa garis atau poligon.
    Titik berkode titik masuk layer kodenya; simpul garis dan poligon serta titik tanpa kode baku masuk layer titik topografi
    (as-built: V-SM05-LEVEL-AB-PT-AB); garisnya di layer kodenya. status = EXST, AB atau DESN menentukan layer kontur, angka kontur,
    batas surface, TIN dan breakline (lihat DXF_SURFACE). hidro = hasil hidrologi.hitung: daerah tangkapan air, alur, dan cekungan."""
    doc = ezdxf.new("R2013", setup=True)
    msp = doc.modelspace()

    def pakai(la):
        if la not in doc.layers:
            w, j, t = LAYER_INDUK.get(la, (7, "C", -1))
            jg = DXF_JENIS_GARIS.get(j, "Continuous")
            doc.layers.add(la, color=w, linetype=jg if jg in doc.linetypes else "Continuous", lineweight=t if t > 0 else -3)
        return la

    l_mayor, l_minor, l_klabel, l_batas, l_tin, l_brk = DXF_SURFACE.get(status, DXF_SURFACE["EXST"])
    for name in (L_TITIK, L_LABEL, l_mayor, l_minor, l_klabel, l_batas, l_tin, l_brk):
        pakai(name)
    layers, layers_ab, garis = layers or {}, layers_ab or {}, set(garis or ())

    def layer_of(code, default, titik=False):
        c = str(code or "").strip().lower()
        ab = c.startswith("ab-")
        k = c[3:] if ab else c
        if titik and k in garis:
            return pakai(L_TITIK_AB if ab else L_TITIK)
        la = (layers_ab.get(k) if ab else None) or layers.get(k)
        return pakai(la or (L_TITIK_AB if titik and ab else default))

    d = 0.6 * text_height
    for p in points or []:
        no, e, n, z, code = p[:5]
        desc = p[5] if len(p) > 5 and p[5] else code or ""
        msp.add_point((e, n, z or 0), dxfattribs={"layer": layer_of(code, L_TITIK, titik=True)})
        msp.add_text(f"{no} {'-' if z is None else format(z, '.3f')} {desc}".strip(), height=text_height,
                     dxfattribs={"layer": L_LABEL}).set_placement((e + d, n + d, z or 0))
    for code, ln in lines or []:
        closed = len(ln) > 3 and tuple(ln[0]) == tuple(ln[-1])
        msp.add_polyline3d([tuple(map(float, q)) for q in (ln[:-1] if closed else ln)], close=closed,
                           dxfattribs={"layer": layer_of(code, l_brk)})
    for z, major, line in contours or []:
        msp.add_lwpolyline([(x, y) for x, y in line], dxfattribs={"layer": l_mayor if major else l_minor, "elevation": float(z)})
        if major and len(line) > 3:
            i = len(line) // 2
            (x0, y0), (x1, y1) = line[i - 1][:2], line[i][:2]
            r = math.degrees(math.atan2(y1 - y0, x1 - x0))
            r = r - 180 if r > 90 else r + 180 if r < -90 else r
            msp.add_text(f"{float(z):g}", height=text_height * 1.2, rotation=r, dxfattribs={"layer": l_klabel}).set_placement((x0, y0, float(z)))
    if boundary is not None:
        msp.add_lwpolyline([(x, y) for x, y in boundary[:, :2]], close=True, dxfattribs={"layer": l_batas})
    if tin is not None:
        xyz, tris = tin
        for a, b, c in tris:
            pa, pb, pc = (tuple(map(float, xyz[i])) for i in (a, b, c))
            msp.add_3dface([pa, pb, pc, pc], dxfattribs={"layer": l_tin})
    for line in breaklines or []:
        msp.add_polyline3d([tuple(map(float, p)) for p in line], dxfattribs={"layer": l_brk})
    if hidro:
        poligon = lambda g: [r for p in getattr(g, "geoms", [g]) for r in (p.exterior, *p.interiors)]
        tulis = lambda t, x, y, la, k=1.0: msp.add_text(t, height=text_height * k, dxfattribs={"layer": la}).set_placement((x, y), align=ezdxf.enums.TextEntityAlignment.MIDDLE_CENTER)
        for d in hidro["dta"]:
            la = pakai(L_DTA)
            for r in poligon(d["geom"]):
                msp.add_lwpolyline(list(r.coords)[:-1], close=True, dxfattribs={"layer": la})
            t = d["geom"].representative_point()
            tulis(f"DTA {d['nomor']}  {d['luas_m2'] / 1e4:.3f} HA", t.x, t.y, la, 2.0)
        for a in hidro["alur"]:
            msp.add_lwpolyline(list(a["geom"].coords), dxfattribs={"layer": pakai(L_ALUR)})
        for g in hidro["genangan"]:
            for r in poligon(g):
                msp.add_lwpolyline(list(r.coords)[:-1], close=True, dxfattribs={"layer": pakai(L_CEKUNGAN)})
        for d in hidro["dta"]:
            if d["akhir"] == "cekungan":
                tulis(f"LIMPAS {d['elevasi_limpas_m']:.2f}  {d['volume_m3']:.0f} M3", *d["titik"], pakai(L_CEKUNGAN), 1.5)
    buf = io.StringIO()
    doc.write(buf)
    return buf.getvalue().encode("utf-8")


def read_dxf(data: bytes) -> dict:
    """Baca DXF: titik 3D (POINT, TEXT tak dipakai), garis 3D sebagai breakline/fitur, 3DFACE sebagai TIN."""
    if data[:22].startswith(b"AutoCAD Binary DXF"):
        raise ValueError("DXF biner belum didukung. Simpan ulang sebagai DXF ASCII.")
    # DXF dari AutoCAD dan Civil 3D memakai akhir baris Windows; tanpa penyeragaman isinya terbaca kosong
    doc = ezdxf.read(io.StringIO(data.decode("utf-8", errors="replace").replace("\r\n", "\n").replace("\r", "\n")))
    msp = doc.modelspace()
    pts, lines, faces = [], [], []
    for i, e in enumerate(msp.query("POINT")):
        x, y, z = e.dxf.location
        pts.append((f"DXF{i + 1}", x, y, z, e.dxf.layer))
    for e in msp.query("LWPOLYLINE"):
        el = e.dxf.elevation if e.dxf.hasattr("elevation") else 0.0
        v = np.array([(p[0], p[1], el) for p in e.get_points("xy")], float)
        if len(v) >= 2:
            lines.append({"layer": e.dxf.layer, "xyz": v, "closed": bool(e.closed)})
    for e in msp.query("POLYLINE"):
        v = np.array([tuple(vx.dxf.location) for vx in e.vertices], float)
        if len(v) >= 2 and not e.is_poly_face_mesh and not e.is_polygon_mesh:
            lines.append({"layer": e.dxf.layer, "xyz": v, "closed": bool(e.is_closed)})
    for e in msp.query("LINE"):
        lines.append({"layer": e.dxf.layer, "xyz": np.array([tuple(e.dxf.start), tuple(e.dxf.end)], float), "closed": False})
    for e in msp.query("3DFACE"):
        vs = [tuple(e.dxf.get(f"vtx{k}")) for k in range(4)]
        faces.append(vs[:3])
        if vs[3] != vs[2]:
            faces.append([vs[0], vs[2], vs[3]])
    return {"points": pts, "lines": lines, "faces": np.array(faces, float).reshape(-1, 3, 3)}


def faces_to_tin(faces: np.ndarray, tol: float = 1e-4) -> tuple[np.ndarray, np.ndarray]:
    """3DFACE (m,3,3) -> simpul unik + indeks segitiga."""
    flat = faces.reshape(-1, 3)
    key = np.round(flat[:, :2] / tol).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    return flat[first], inv.reshape(-1, 3)


def landxml_vektor(data: bytes) -> list[dict]:
    """Bidang tanah, alignment horizontal, garis PlanFeature, dan batas surface dari LandXML menjadi objek layer.
    Busur dan spiral didekati garis: busur dengan penyimpangan paling besar 1 cm, spiral lewat titik PI-nya."""
    root = ET.fromstring(data)
    ns = root.tag.split("}")[0].strip("{") if root.tag.startswith("{") else ""
    t = (lambda x: f"{{{ns}}}{x}") if ns else (lambda x: x)
    pt = {p.get("name"): p for p in root.iter(t("CgPoint")) if p.get("name")}

    def titik(e):
        if e is None:
            return None
        r = e.get("pntRef")
        v = ((pt[r].text if r in pt else e.text) or "").split()
        return (float(v[1]), float(v[0])) if len(v) >= 2 else None

    def garis(cg):
        P = []

        def tambah(q):
            if q and (not P or math.hypot(P[-1][0] - q[0], P[-1][1] - q[1]) > 1e-6):
                P.append(q)
        for g in cg:
            k = g.tag.split("}")[-1]
            a, b = titik(g.find(t("Start"))), titik(g.find(t("End")))
            if k == "Curve" and a and b:
                c = titik(g.find(t("Center")))
                tambah(a)
                if c:
                    r = math.hypot(a[0] - c[0], a[1] - c[1])
                    w0, w1 = math.atan2(a[1] - c[1], a[0] - c[0]), math.atan2(b[1] - c[1], b[0] - c[0])
                    d = (w1 - w0) % (2 * math.pi)                   # ccw; rot="cw" berarti kebalikannya
                    if (g.get("rot") or "cw") == "cw":
                        d -= 2 * math.pi
                    n = max(2, math.ceil(abs(d) / (2 * math.acos(max(0.0, 1 - 0.01 / max(r, 0.02))))))
                    for i in range(1, n):
                        tambah((c[0] + r * math.cos(w0 + d * i / n), c[1] + r * math.sin(w0 + d * i / n)))
                tambah(b)
            elif k == "IrregularLine":
                v = np.array((g.findtext(t("PntList2D")) or g.findtext(t("PntList3D")) or "").split(), float)
                m = v.reshape(-1, 2 if g.find(t("PntList2D")) is not None else 3)
                for q in [a, *[(x[1], x[0]) for x in m], b]:
                    tambah(q)
            elif k in ("Line", "Spiral"):
                tambah(a)
                if k == "Spiral":
                    tambah(titik(g.find(t("PI"))))
                tambah(b)
        return P
    O = []
    for p in root.iter(t("Parcel")):
        cg = p.find(t("CoordGeom"))
        P = garis(cg) if cg is not None else []
        if len(P) >= 3:
            O.append({"name": p.get("name"), "category": "bidang", "geom": Polygon(P), "attrs": {"jenis": "bidang", "luas": float(p.get("area") or Polygon(P).area), "sta_awal": None, "panjang": None}})
    for a in root.iter(t("Alignment")):
        cg = a.find(t("CoordGeom"))
        P = garis(cg) if cg is not None else []
        if len(P) >= 2:
            O.append({"name": a.get("name"), "category": "alignment", "geom": LineString(P), "attrs": {"jenis": "alignment", "sta_awal": float(a.get("staStart") or 0), "panjang": float(a.get("length") or LineString(P).length), "luas": None}})
    for a in root.iter(t("PlanFeature")):
        cg = a.find(t("CoordGeom"))
        P = garis(cg) if cg is not None else []
        if len(P) >= 2:
            O.append({"name": a.get("name"), "category": "garis", "geom": LineString(P), "attrs": {"jenis": "garis", "sta_awal": None, "panjang": LineString(P).length, "luas": None}})
    for s in root.iter(t("Surface")):
        for b in s.iter(t("Boundary")):
            for q in list(b.iter(t("PntList3D"))) + list(b.iter(t("PntList2D"))):
                m = np.array((q.text or "").split(), float).reshape(-1, 3 if q.tag.endswith("3D") else 2)
                if len(m) >= 3:
                    O.append({"name": f"Batas {s.get('name') or 'surface'}", "category": "batas surface", "geom": Polygon([(x[1], x[0]) for x in m]), "attrs": {"jenis": "batas surface", "luas": None, "sta_awal": None, "panjang": None}})
    return O
