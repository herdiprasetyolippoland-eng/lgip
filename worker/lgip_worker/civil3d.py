"""Pertukaran data dengan Autodesk Civil 3D: LandXML 1.2 dan DXF.

LandXML menyimpan titik surface sebagai "Northing Easting Elevation" dan
segitiga (Faces) sebagai indeks titik 1-based — format yang diimpor Civil 3D
sebagai TIN surface apa adanya (tanpa triangulasi ulang).
"""
from __future__ import annotations

import io
import xml.etree.ElementTree as ET
from datetime import datetime

import ezdxf
import numpy as np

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
    ET.SubElement(root, "Application", {"name": "LGIP Geospatial Intelligence Platform", "manufacturer": "PT Lippoland", "version": "0.2.0"})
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
    out = {"surfaces": [], "points": [], "epsg": None}
    cs = root.find(t("CoordinateSystem"))
    if cs is not None and cs.get("epsgCode"):
        try:
            out["epsg"] = int(cs.get("epsgCode"))
        except ValueError:
            pass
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


def write_dxf(*, points=None, contours=None, boundary=None, tin=None, breaklines=None, text_height: float = 0.5) -> bytes:
    """DXF R2013 berlapis standar AIA:
    V-TOPO-PNTS (POINT 3D + label), V-TOPO-MAJR/MINR (kontur LWPOLYLINE ber-elevasi),
    V-TOPO-BNDY (batas), V-TOPO-TIN (3DFACE), V-TOPO-BRKL (breakline 3D)."""
    doc = ezdxf.new("R2013", setup=True)
    msp = doc.modelspace()
    for name, color in [("V-TOPO-PNTS", 7), ("V-TOPO-PNTS-TXT", 8), ("V-TOPO-MAJR", 1), ("V-TOPO-MINR", 9),
                        ("V-TOPO-BNDY", 2), ("V-TOPO-TIN", 252), ("V-TOPO-BRKL", 6)]:
        doc.layers.add(name, color=color)
    for no, e, n, z, d in points or []:
        msp.add_point((e, n, z), dxfattribs={"layer": "V-TOPO-PNTS"})
        msp.add_text(f"{no} {z:.3f}", height=text_height, dxfattribs={"layer": "V-TOPO-PNTS-TXT"}).set_placement((e + 0.3, n + 0.3))
    for z, major, line in contours or []:
        msp.add_lwpolyline([(x, y) for x, y in line], dxfattribs={"layer": "V-TOPO-MAJR" if major else "V-TOPO-MINR", "elevation": float(z)})
    if boundary is not None:
        msp.add_lwpolyline([(x, y) for x, y in boundary[:, :2]], close=True, dxfattribs={"layer": "V-TOPO-BNDY"})
    if tin is not None:
        xyz, tris = tin
        for a, b, c in tris:
            pa, pb, pc = (tuple(map(float, xyz[i])) for i in (a, b, c))
            msp.add_3dface([pa, pb, pc, pc], dxfattribs={"layer": "V-TOPO-TIN"})
    for line in breaklines or []:
        msp.add_polyline3d([tuple(map(float, p)) for p in line], dxfattribs={"layer": "V-TOPO-BRKL"})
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
