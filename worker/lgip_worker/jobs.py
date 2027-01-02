"""Penangan setiap jenis pekerjaan pengolahan LINTANG."""
from __future__ import annotations

import io
import json
import math
import os
import tempfile
import uuid
import zipfile

import re

import numpy as np
from pyproj import Transformer
from shapely import wkt as swkt
from shapely.geometry import LineString, MultiPolygon, Polygon, mapping, shape
from shapely.ops import transform as shp_transform

from . import civil3d, hidrologi, spasial, terrain as T, validasi as V
from .core import Job, JobError

# ===========================================================================
# Bantu: titik, batas, breakline, CRS
# ===========================================================================
def _tf(src: int, dst: int):
    return Transformer.from_crs(f"EPSG:{src}", f"EPSG:{dst}", always_xy=True)


def load_points(job: Job, file_ids: list) -> tuple[np.ndarray, list[str], list[str], dict]:
    rows = job.q("""select id, point_no, easting, northing, elevation, code, stage, file_id from survey_points
                    where file_id = any(%s::uuid[]) and easting is not null and northing is not null
                      and elevation is not null and elevation <> 0 and coalesce(code,'') not in ('xx','ab-xx') order by id""", (list(map(str, file_ids)),))
    if not rows:
        raise JobError("Tidak ada titik berkoordinat & berelevasi pada berkas yang dipilih")
    stages = {}
    for r in rows:
        stages[r["stage"]] = stages.get(r["stage"], 0) + 1
    xyz = np.array([(r["easting"], r["northing"], r["elevation"]) for r in rows], float)
    return xyz, [r["point_no"] or "" for r in rows], [r["code"] or "" for r in rows], stages


_base = lambda c: re.sub(r"^ab-", "", (c or "").lower())


def code_lines(rows, pick):
    """Garis menurut kode + nomor garis: b mulai, e akhir, c tutup, n tidak disambung (busur a/ae didekati garis lurus).
    Aturan yang sama dipakai aplikasi Android (tin.js). Hasil: ([(kode, [(e, n, z)...])], jumlah titik busur)."""
    out, cur, arcs = [], {}, 0
    for r in rows:
        if not pick(_base(r["code"])):
            continue
        k, ct = (r["code"], r["line_no"]), (r["ctrl"] or "").split()
        if "n" in ct:
            continue
        if "b" in ct:
            if len(cur.get(k, [])) > 1:
                out.append((k[0], cur[k]))
            cur[k] = []
        elif k not in cur:
            if "c" not in ct:
                continue                                  # belum dimulai dengan b: tetap titik, tidak disambung
            cur[k] = []
        arcs += "a" in ct
        cur[k].append((r["easting"], r["northing"], r["elevation"]))
        if "c" in ct and len(cur[k]) > 2:
            cur[k].append(cur[k][0])
        if "e" in ct or "c" in ct:
            if len(cur[k]) > 1:
                out.append((k[0], cur[k]))
            del cur[k]
    return out + [(k[0], v) for k, v in cur.items() if len(v) > 1], arcs


def sop_surface(job: Job, file_ids: list):
    """Standar MPD-SVY-STD-01: kode 'spot' & 'breakline' masuk surface, 'none' hanya digambar, kode di luar standar ditolak.
    Hasil: (kode → status surface, fungsi kode dasar, daftar breakline, jumlah busur)."""
    dic = {r["code"]: r["surface"] for r in job.q("select code, surface from survey_code_dictionary where active")}
    rows = job.q("""select easting, northing, elevation, code, line_no, ctrl from survey_points where file_id = any(%s::uuid[]) and easting is not null
                    and northing is not null and elevation is not null and elevation <> 0 order by id""", (list(map(str, file_ids)),))
    out, arcs = code_lines(rows, lambda c: dic.get(c) == "breakline")
    return dic, _base, [np.array(v, float) for _, v in out], arcs


def dxf_objects(job: Job, file_ids: list) -> dict:
    """Isi DXF menurut kode: semua titik (termasuk yang hanya digambar, misalnya pohon dan tiang), garis, poligon, dan layer CAD-nya."""
    dic = {r["code"]: r for r in job.q("select code, geom_type, cad_layer, to_jsonb(d) ->> 'cad_layer_ab' as cad_layer_ab from survey_code_dictionary d")}
    rows = job.q("""select point_no, easting, northing, elevation, code, line_no, ctrl, description from survey_points where file_id = any(%s::uuid[])
                    and easting is not null and northing is not null and coalesce(code, '') not in ('xx','ab-xx') order by id""", (list(map(str, file_ids)),))
    ln, _ = code_lines([r for r in rows if r["elevation"]], lambda c: (dic.get(c) or {}).get("geom_type") in ("line", "polygon"))
    return {"points": [(r["point_no"] or "", r["easting"], r["northing"], r["elevation"], r["code"], r["description"]) for r in rows], "lines": ln,
            "layers": {k: v["cad_layer"] for k, v in dic.items() if v["cad_layer"]},
            "layers_ab": {k: v["cad_layer_ab"] for k, v in dic.items() if v.get("cad_layer_ab")},
            "garis": [k for k, v in dic.items() if v["geom_type"] in ("line", "polygon")]}


def dxf_text_height(tin: T.TIN) -> float:
    """Tinggi tulisan mengikuti kerapatan titik, sama dengan aplikasi Android."""
    t = np.asarray(tin.tris)
    e = np.unique(np.sort(np.vstack([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), axis=1), axis=0)
    return float(np.clip(np.median(np.linalg.norm(tin.xyz[e[:, 0], :2] - tin.xyz[e[:, 1], :2], axis=1)) / 8, 0.2, 2.0))


def project_boundary_utm(job: Job):
    b = job.project.get("boundary_utm")
    return swkt.loads(b) if b else None


def feature_utm(job: Job, feature_id: int):
    r = job.q1("select st_astext(st_transform(geom, %s)) g from spatial_features where id=%s", (job.epsg, feature_id))
    if not r:
        raise JobError(f"Fitur {feature_id} tidak ditemukan")
    return swkt.loads(r["g"])


def resolve_boundary(job: Job, spec):
    """spec: 'project' | 'none'/'hull' | {feature_id: n}"""
    if spec in (None, "project"):
        b = project_boundary_utm(job)
        return (b, "batas proyek") if b is not None else (None, "tepi TIN")
    if isinstance(spec, dict) and spec.get("feature_id"):
        return feature_utm(job, int(spec["feature_id"])), f"fitur {spec['feature_id']}"
    return None, "tepi TIN"


def load_breaklines(job: Job) -> list[np.ndarray]:
    p = job.params
    out = []
    if p.get("breakline_layer_id"):
        rows = job.q("""select st_astext(st_transform(st_force3d(geom), %s)) g from spatial_features
                        where layer_id=%s and geometrytype(geom) in ('LINESTRING','MULTILINESTRING')""",
                     (job.epsg, p["breakline_layer_id"]))
        for r in rows:
            g = swkt.loads(r["g"])
            for ln in getattr(g, "geoms", [g]):
                c = np.array(ln.coords, float)
                if c.shape[1] == 3 and len(c) >= 2:
                    out.append(c)
    for fid in p.get("breakline_file_ids") or []:
        f, data = job.read_file(fid)
        if f["format"] == "DXF":
            out += [ln["xyz"] for ln in civil3d.read_dxf(data)["lines"] if ln["layer"] not in (civil3d.L_DTA, civil3d.L_ALUR, civil3d.L_CEKUNGAN)]      # garis hidrologi bukan breakline
        elif f["format"] == "LANDXML":
            for s in civil3d.read_landxml(data)["surfaces"]:
                out += s["breaklines"]
    return [b for b in out if np.isfinite(b).all()]


def _region_geojson_4326(job: Job, geom_utm):
    t = _tf(job.epsg, 4326)
    return shp_transform(t.transform, geom_utm)


def _wkt_utm(job: Job, geom):
    return f"SRID={job.epsg};{geom.wkt}"


# ===========================================================================
# INGEST: XLSX/XLS/CSV/TXT/DXF/LandXML/LAS/LAZ → titik RAW; vektor → layer
# ===========================================================================
def _copy_points(job: Job, file_id, project_id, rows, stage="raw", run_id=None, source_ids=None):
    with job.conn.cursor() as c:
        with c.copy("copy survey_points (project_id, file_id, stage, point_no, easting, northing, elevation, code, description, "
                    "source_point_id, run_id) from stdin") as cp:
            for i, (no, e, n, z, d) in enumerate(rows):
                code = (str(d).split(" ")[0].rstrip("0123456789").lower() or None) if d else None
                cp.write_row((project_id, file_id, stage, str(no) if no is not None else None, e, n,
                              None if z is None or (isinstance(z, float) and math.isnan(z)) else z, code, d or None,
                              source_ids[i] if source_ids else None, run_id))


def _points_from_table(df, order: str, lap=None, awal: int = 1):
    """Titik dari tabel. lap (validasi.Laporan) mencatat kolom yang dipakai dan baris yang dilewati; awal = nomor baris data pertama."""
    cols = [str(c).strip().upper() for c in df.columns]
    names = {"P": ["P", "POINT", "NO", "PNT", "NAMA", "ID"], "N": ["N", "NORTHING", "Y", "UTARA"],
             "E": ["E", "EASTING", "X", "TIMUR"], "Z": ["Z", "ELEV", "ELEVATION", "H", "TINGGI"], "D": ["D", "DESC", "DESCRIPTION", "KODE", "CODE", "KET"]}
    idx = {k: next((cols.index(a) for a in al if a in cols), None) for k, al in names.items()}
    cara = "nama kolom"
    if idx["N"] is None or idx["E"] is None:
        o = order or "PNEZD"
        idx = {k: o.index(k) if k in o and o.index(k) < len(cols) else None for k in "PNEZD"}
        cara = f"urutan kolom {o}"
    if lap is not None:
        lap.kolom = {"cara": cara, "jumlah_kolom": len(cols), **{k: (None if v is None else v + 1) for k, v in idx.items()}}
    out = []
    for i, row in enumerate(df.itertuples(index=False)):
        try:
            e, n = float(row[idx["E"]]), float(row[idx["N"]])
        except (TypeError, ValueError):
            if lap is not None:
                if i == 0 and awal == 1 and not any(_bilangan(v) for v in row):
                    lap.judul = True
                else:
                    lap.lewati("E atau N bukan angka", i + awal)
            continue
        zr = row[idx["Z"]] if idx["Z"] is not None else None
        try:
            z = float(zr) if zr not in (None, "") else None
        except (TypeError, ValueError):
            z = None  # sebelum v3.1.0 elevasi bukan angka menghentikan seluruh pekerjaan
            if lap is not None:
                lap.catat("elevasi bukan angka, disimpan tanpa elevasi", i + awal)
        if lap is not None and (math.isnan(e) or math.isnan(n)):
            lap.catat("E atau N kosong", i + awal)
        out.append((row[idx["P"]] if idx["P"] is not None else None, e, n, z,
                    str(row[idx["D"]]) if idx["D"] is not None and row[idx["D"]] is not None else None))
    return out


def _bilangan(v) -> bool:
    try:
        return math.isfinite(float(v))
    except (TypeError, ValueError):
        return False


def handle_ingest(job: Job):
    import pandas as pd
    res = {"berkas": []}
    src_epsg = int(job.params.get("source_epsg") or job.epsg)
    tf = _tf(src_epsg, job.epsg) if src_epsg != job.epsg else None
    batas = V.batas(job)
    for fid in job.row["input_file_ids"]:
        f, data = job.read_file(fid)
        if f["stage"] != "raw":
            raise JobError(f"{f['file_name']}: ingest hanya untuk berkas RAW")
        if job.q1("select 1 from survey_points where file_id=%s limit 1", (fid,)):
            res["berkas"].append({"berkas": f["file_name"], "catatan": "titik sudah pernah dibaca — dilewati"})
            continue
        fmt, pts, layer_feats = f["format"], [], None
        lap = V.Laporan(batas)
        job.log(f"Membaca {f['file_name']} ({fmt})")
        if fmt in ("XLSX", "XLS"):
            hdr = job.params.get("has_header", True)
            df = pd.read_excel(io.BytesIO(data), header=0 if hdr else None)
            pts = _points_from_table(df, f.get("column_order") or "PNEZD", lap, 2 if hdr else 1)
        elif fmt in ("CSV", "TXT", "PNT"):
            txt = data.decode("utf-8", errors="replace")
            sep = "," if "," in txt[:2000] else (";" if ";" in txt[:2000] else r"\s+")
            V.periksa_teks(lap, txt)
            if not lap.punya("KOMA_DESIMAL"):  # berkas berkoma desimal terbaca keliru; tidak dibaca, temuannya menjelaskan
                try:
                    df = pd.read_csv(io.StringIO(txt), sep=sep, header=None, engine="python", dtype=str)
                except pd.errors.ParserError as ex:
                    raise JobError(f"{f['file_name']}: jumlah kolom tidak sama di setiap baris ({ex}). Periksa pemisah kolom.") from ex
                df.columns = [str(i) for i in range(df.shape[1])]
                pts = _points_from_table(df, f.get("column_order") or "PNEZD", lap)
        elif fmt == "DXF":
            d = civil3d.read_dxf(data)
            # layer titik dikenali sebagai kode bila tepat satu kode memakainya: layer induk v1.1, layer as-built (menjadi ab-kode) atau nama lama
            kd = {}
            for r in job.q("select code, cad_layer, to_jsonb(d) ->> 'cad_layer_ab' as ab, to_jsonb(d) ->> 'cad_layer_lama' as lama from survey_code_dictionary d"):
                for la, c in ((r["cad_layer"], r["code"]), (r["ab"], "ab-" + r["code"]), (r["lama"], r["code"])):
                    if la:
                        kd.setdefault(la.upper(), set()).add(c)
            kode = lambda lay: next(iter(kd[lay.upper()])) if len(kd.get(str(lay).upper(), ())) == 1 else lay
            pts = [(no, x, y, z, kode(lay)) for no, x, y, z, lay in d["points"]]
            if d["lines"]:
                layer_feats = [{"name": ln["layer"], "category": ln["layer"], "geom": LineString(ln["xyz"]) if not ln["closed"]
                                else Polygon(ln["xyz"][:, :2]), "attrs": {"dxf_layer": ln["layer"], "z_min": float(ln["xyz"][:, 2].min())}}
                               for ln in d["lines"] if len(ln["xyz"]) >= (2 if not ln["closed"] else 3)]
        elif fmt == "LANDXML":
            d = civil3d.read_landxml(data)
            pts = d["points"]
            if not pts and d["surfaces"]:
                s = d["surfaces"][0]
                pts = [(f"S{i + 1}", x, y, z, "SURFACE") for i, (x, y, z) in enumerate(s["xyz"])]
        elif fmt in ("LAS", "LAZ"):
            pts = _las_points(job, data, f)
        elif fmt in ("SHP", "GEOJSON", "KML", "GPKG", "ZIP"):
            raise JobError(f"{f['file_name']}: berkas vektor diimpor lewat pekerjaan 'layer_import'")
        else:
            raise JobError(f"Format {fmt} belum didukung untuk ingest titik")
        lap.terbaca = len(pts)
        V.periksa_titik(lap, job, f, pts, src_epsg, fmt in ("XLSX", "XLS", "CSV", "TXT", "PNT"))
        lap.tutup()
        if tf and pts:
            xs, ys = tf.transform([p[1] for p in pts], [p[2] for p in pts])
            pts = [(p[0], x, y, p[3], p[4]) for p, x, y in zip(pts, xs, ys)]
        _copy_points(job, fid, job.project["id"], pts)
        info = {"berkas": f["file_name"], "titik": len(pts)}
        if layer_feats:
            lid = _create_layer(job, name=f"{f['file_name']} (garis DXF)", category="breakline", feats=layer_feats,
                                src_epsg=src_epsg, source_file=fid)
            info["layer_garis"] = str(lid)
            info["jumlah_garis"] = len(layer_feats)
        job.exec("update survey_files set metadata = metadata || %s where id=%s",
                 (json.dumps({"ingest": {"job_id": str(job.id), "titik": len(pts), "epsg_sumber": src_epsg}}), fid))
        status = V.simpan(job, fid, lap)
        info.update({"validasi": status, "dilewati": lap.dilewati, "temuan_berat": sum(t["tingkat"] == "berat" for t in lap.temuan),
                     "temuan_ringan": sum(t["tingkat"] == "ringan" for t in lap.temuan)})
        res["berkas"].append(info)
        job.log(f"{f['file_name']}: {len(pts)} titik RAW tersimpan" + (f", {lap.dilewati} baris dilewati" if lap.dilewati else "")
                + (f"; validasi: {status}" if status else ""))
        for t in lap.temuan:
            if t["tingkat"] == "berat":
                job.log(f"  validasi ({t['kelompok']}): {t['pesan']}")
    res["ringkasan"] = "; ".join(f"{b['berkas']}: {b.get('titik', 0)} titik" + (" (ditahan validasi)" if b.get("validasi") == "ditahan" else "")
                                 for b in res["berkas"])
    return res


def _las_points(job: Job, data: bytes, f: dict):
    import laspy
    las = laspy.read(io.BytesIO(data))
    x, y, z = np.asarray(las.x), np.asarray(las.y), np.asarray(las.z)
    cls = np.asarray(las.classification)
    ground = cls == 2
    used = "kelas 2 (ground)" if ground.any() and job.params.get("ground_only", True) else "semua titik"
    if ground.any() and job.params.get("ground_only", True):
        x, y, z = x[ground], y[ground], z[ground]
    cell = float(job.params.get("thin_cell", 2.0))
    key = np.floor(np.column_stack([x, y]) / cell).astype(np.int64)
    order = np.lexsort((z, key[:, 1], key[:, 0]))          # titik terendah per sel (pendekatan permukaan tanah)
    k = key[order]
    first = np.ones(len(k), bool)
    first[1:] = np.any(k[1:] != k[:-1], axis=1)
    sel = order[first]
    cap = int(job.params.get("max_points", 300000))
    if len(sel) > cap:
        raise JobError(f"{len(sel)} titik setelah penipisan {cell} m melebihi batas {cap}; perbesar thin_cell")
    job.log(f"LAS: {len(las.points)} titik, dipakai {used}, ditipiskan sel {cell} m → {len(sel)} titik (minimum per sel)")
    return [(f"L{i + 1}", float(x[j]), float(y[j]), float(z[j]), "LIDAR") for i, j in enumerate(sel)]


# ===========================================================================
# LAYER IMPORT: SHP(zip)/GeoJSON/KML/GPKG/DXF → spatial_layers + spatial_features
# ===========================================================================
SIMPAN_FITUR = """insert into spatial_features (layer_id, name, category, attrs, geom)
    select l, n, c, a, st_geomfromewkt(g) from jsonb_to_recordset(%s::jsonb) as t(l uuid, n text, c text, a jsonb, g text)"""


def _create_layer(job: Job, *, name, category, feats, src_epsg, source_file, attr_fields=None, hitung=None):
    lid = str(uuid.uuid4())
    t = _tf(src_epsg, 4326) if src_epsg != 4326 else None
    job.exec("""insert into spatial_layers (id, project_id, region_id, name, category, source_file_id, source_crs, feature_count, attr_fields, created_by)
                values (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)""",
             (lid, job.project["id"], job.project["region_id"], name, category, source_file, f"EPSG:{src_epsg}", len(feats),
              attr_fields or [], job.row.get("requested_by")))
    baris = []
    for ft in feats:
        g = ft["geom"]
        if t:
            g = shp_transform(lambda x, y, z=None: (*t.transform(x, y), z) if z is not None else t.transform(x, y), g)
        if not g.is_valid:
            g = g.buffer(0) if g.geom_type in ("Polygon", "MultiPolygon") else g
            if hitung is not None:
                hitung["tidak_sah"] = hitung.get("tidak_sah", 0) + 1
                hitung["diperbaiki" if g.is_valid and not g.is_empty else "tetap_tidak_sah"] = hitung.get("diperbaiki" if g.is_valid and not g.is_empty else "tetap_tidak_sah", 0) + 1
        baris.append({"l": lid, "n": ft.get("name"), "c": ft.get("category"), "a": ft.get("attrs") or {}, "g": f"SRID=4326;{g.wkt}"})
    job.banyak(SIMPAN_FITUR, baris)
    return lid


def handle_layer_import(job: Job):
    import geopandas as gpd
    p = job.params
    res = {"layer": []}
    batas = V.batas(job)
    for fid in job.row["input_file_ids"]:
        f, data = job.read_file(fid)
        cat = p.get("category", "lainnya")
        name = p.get("name") or f["file_name"]
        if f["format"] == "DXF":
            d = civil3d.read_dxf(data)
            feats = [{"name": ln["layer"], "category": ln["layer"],
                      "geom": Polygon(ln["xyz"][:, :2]) if ln["closed"] and len(ln["xyz"]) >= 3 else LineString(ln["xyz"]),
                      "attrs": {"dxf_layer": ln["layer"]}} for ln in d["lines"] if len(ln["xyz"]) >= 2]
            src = int(p.get("source_epsg") or job.epsg)
            hit = {}
            lid = _create_layer(job, name=name, category=cat, feats=feats, src_epsg=src, source_file=fid, attr_fields=["dxf_layer"], hitung=hit)
            lap = V.Laporan(batas)
            V.periksa_layer(lap, f, len(feats), hit)
            res["layer"].append({"layer_id": lid, "nama": name, "fitur": len(feats), "validasi": V.simpan(job, fid, lap)})
            continue
        if f["format"] in ("GEOTIFF", "PNG") or f["format"] == "ZIP" and p.get("raster"):
            try:
                png, bounds, ket = spasial.raster_acuan(data, f["file_name"], int(p.get("source_epsg") or job.epsg), int(p.get("maks_piksel") or 4096))
            except ValueError as ex:
                raise JobError(str(ex)) from ex
            lid = str(uuid.uuid4())
            path = f"{job.project['id']}/layer/{lid}.png"
            job.put("processed", path, png, "PNG")
            job.exec("""insert into spatial_layers (id, project_id, region_id, name, category, source_file_id, source_crs, feature_count, attr_fields, created_by, raster)
                        values (%s,%s,%s,%s,%s,%s,%s,0,'{}',%s,%s)""", (lid, job.project["id"], job.project["region_id"], name, cat, fid, f"EPSG:{ket['epsg']}", job.row.get("requested_by"),
                                                                      json.dumps({"bucket": "processed", "path": path, "bounds": bounds, **ket})))
            lap = V.Laporan(batas)
            V.periksa_layer(lap, f, 1, {}, 0, ket["epsg"] if ket["sumber_crs"] == "anggapan" and not p.get("source_epsg") else None)
            res["layer"].append({"layer_id": lid, "nama": name, "fitur": 0, "raster": True, "epsg_sumber": ket["epsg"], "validasi": V.simpan(job, fid, lap)})
            job.log(f"Gambar {name}: {ket['piksel'][0]} x {ket['piksel'][1]} piksel, EPSG:{ket['epsg']} dari {ket['sumber_crs']}")
            continue
        if f["format"] == "LANDXML":
            feats = civil3d.landxml_vektor(data)
            if not feats:
                raise JobError(f"{f['file_name']}: LandXML tidak berisi bidang, garis, alignment, atau batas. Untuk surface, pakai Impor Civil 3D.")
            hit = {}
            src = civil3d.read_landxml(data)["epsg"] or int(p.get("source_epsg") or job.epsg)
            lid = _create_layer(job, name=name, category=cat, feats=feats, src_epsg=src, source_file=fid, attr_fields=["jenis", "sta_awal", "panjang", "luas"], hitung=hit)
            lap = V.Laporan(batas)
            V.periksa_layer(lap, f, len(feats), hit)
            res["layer"].append({"layer_id": lid, "nama": name, "fitur": len(feats), "epsg_sumber": src, "validasi": V.simpan(job, fid, lap)})
            continue
        with tempfile.TemporaryDirectory() as td:
            ext = {"KMZ": ".kml", "SHP": ".zip", "ZIP": ".zip", "GEOJSON": ".geojson", "KML": ".kml", "GPKG": ".gpkg"}.get(f["format"])
            if not ext:
                raise JobError(f"Format {f['format']} bukan berkas vektor")
            fp = os.path.join(td, "in" + ext)
            if f["format"] == "KMZ":
                with zipfile.ZipFile(io.BytesIO(data)) as z:
                    k = [n for n in z.namelist() if n.lower().endswith(".kml")]
                    if not k:
                        raise JobError(f"{f['file_name']}: KMZ tidak berisi KML.")
                    data = z.read("doc.kml" if "doc.kml" in k else k[0])
            with open(fp, "wb") as fh:
                fh.write(data)
            if ext == ".kml":                                  # KML menyimpan tiap folder sebagai lapisan sendiri; semuanya dibaca
                import pandas as pd
                import pyogrio
                bag = [gpd.read_file(fp, layer=n).assign(folder=n) for n, _ in pyogrio.list_layers(fp)]
                bag = [b for b in bag if len(b)]
                if not bag:
                    raise JobError(f"{f['file_name']}: tidak ada objek di dalam berkas.")
                gdf = gpd.GeoDataFrame(pd.concat(bag, ignore_index=True), crs=4326)
            else:
                gdf = gpd.read_file(f"zip://{fp}" if ext == ".zip" else fp)
        dianggap = None
        if gdf.crs is None:
            dianggap = int(p.get("source_epsg") or 4326)
            gdf = gdf.set_crs(epsg=dianggap)
        src = gdf.crs.to_epsg() or 4326
        semula = len(gdf)
        gdf = gdf[gdf.geometry.notna()]
        name_col = p.get("name_field") or ("Name" if f["format"] in ("KML", "KMZ") and "Name" in gdf.columns else None)
        cat_col = p.get("category_field")
        attrs = [c for c in gdf.columns if c != "geometry"]
        feats = [{"name": str(r[name_col]) if name_col and name_col in gdf.columns else None,
                  "category": str(r[cat_col]) if cat_col and cat_col in gdf.columns else cat,
                  "geom": r.geometry, "attrs": {k: (None if (isinstance(r[k], float) and math.isnan(r[k])) else r[k]) for k in attrs}}
                 for _, r in gdf.iterrows()]
        hit = {}
        lid = _create_layer(job, name=name, category=cat, feats=feats, src_epsg=src, source_file=fid, attr_fields=attrs, hitung=hit)
        lap = V.Laporan(batas)
        V.periksa_layer(lap, f, len(feats), hit, semula - len(gdf), dianggap if not p.get("source_epsg") else None)
        res["layer"].append({"layer_id": lid, "nama": name, "fitur": len(feats), "epsg_sumber": src, "validasi": V.simpan(job, fid, lap)})
        job.log(f"Layer {name}: {len(feats)} fitur (EPSG:{src} → 4326)")
    res["ringkasan"] = "; ".join(f"{x['nama']}: {x['fitur']} fitur" for x in res["layer"])
    return res


# ===========================================================================
# TRANSFORM: CRS + koreksi geoid → versi PROCESSED baru
# ===========================================================================
def _geoid_sampler(job: Job, spec: dict):
    import rasterio
    data = job.store.download(spec.get("bucket", "reference"), spec["path"])
    mf = rasterio.MemoryFile(data)
    ds = mf.open()
    band = ds.read(1).astype(float)
    if ds.nodata is not None:
        band[band == ds.nodata] = np.nan
    to_grid = _tf(job.epsg, ds.crs.to_epsg() or 4326)

    def sample(e, n):
        gx, gy = to_grid.transform(e, n)
        col, row = ~ds.transform * (np.asarray(gx), np.asarray(gy))
        c0, r0 = np.floor(col - 0.5).astype(int), np.floor(row - 0.5).astype(int)
        fc, fr = col - 0.5 - c0, row - 0.5 - r0
        H, W = band.shape
        if (c0 < 0).any() or (r0 < 0).any() or (c0 + 1 >= W).any() or (r0 + 1 >= H).any():
            raise JobError("Sebagian titik berada di luar cakupan grid geoid")
        v = (band[r0, c0] * (1 - fc) * (1 - fr) + band[r0, c0 + 1] * fc * (1 - fr)
             + band[r0 + 1, c0] * (1 - fc) * fr + band[r0 + 1, c0 + 1] * fc * fr)   # bilinear
        if np.isnan(v).any():
            raise JobError("Nilai undulasi geoid kosong pada sebagian titik")
        return v
    return sample


def handle_transform(job: Job):
    p = job.params
    fid = job.row["input_file_ids"][0]
    f = job.file(fid)
    src = int(p.get("source_epsg") or job.epsg)
    rows = job.q("select id, point_no, easting, northing, elevation, description from survey_points where file_id=%s order by id", (fid,))
    if not rows:
        raise JobError("Berkas tidak berisi titik")
    e = np.array([r["easting"] if r["easting"] is not None else np.nan for r in rows], float)
    n = np.array([r["northing"] if r["northing"] is not None else np.nan for r in rows], float)
    z = np.array([r["elevation"] if r["elevation"] is not None else np.nan for r in rows], float)
    steps = []
    if src != job.epsg:
        e, n = _tf(src, job.epsg).transform(e, n)
        e, n = np.asarray(e), np.asarray(n)
        steps.append(f"EPSG:{src} → EPSG:{job.epsg}")
    N = None
    if p.get("geoid"):
        g = p["geoid"]
        ok = np.isfinite(e) & np.isfinite(n)
        N = np.full(len(e), np.nan)
        N[ok] = _geoid_sampler(job, g)(e[ok], n[ok])
        if g.get("mode", "ellipsoid_to_orthometric") == "ellipsoid_to_orthometric":
            z = z - N
            steps.append(f"H = h − N (grid {g['path']})")
        else:
            z = z + N
            steps.append(f"h = H + N (grid {g['path']})")
    if not steps:
        raise JobError("Tidak ada transformasi: isi source_epsg berbeda atau parameter geoid")
    run = job.q1("""insert into processing_runs (project_id, input_file_id, kind, params, output_stage, status, run_by, finished_at, log)
                    values (%s,%s,'transform',%s,'processed','done',%s, now(), %s) returning id""",
                 (job.project["id"], fid, json.dumps(p), job.row.get("requested_by"), "; ".join(steps)))["id"]
    newf = str(uuid.uuid4())
    vdatum = p.get("vertical_datum_out") or (job.project["crs_vertical"] if p.get("geoid") else f["crs_vertical"])
    job.exec("""insert into survey_files (id, project_id, assignment_id, file_name, format, bucket, storage_path, stage, version, parent_file_id,
                  crs_horizontal, crs_vertical, instrument, column_order, metadata, lineage, uploaded_by)
                values (%s,%s,%s,%s,%s,'processed',%s,'processed',
                        coalesce((select max(version) from survey_files where parent_file_id=%s),1)+1, %s,%s,%s,%s,%s,%s,%s,%s)""",
             (newf, job.project["id"], f["assignment_id"], f["file_name"].rsplit(".", 1)[0] + "_transform." + f["file_name"].rsplit(".", 1)[-1],
              f["format"], f"db://survey_points/{run}", fid, fid, job.project["crs_horizontal"], vdatum, f["instrument"], f["column_order"],
              json.dumps(f["metadata"] or {}), json.dumps((f["lineage"] or []) + [{"step": "transform", "run_id": str(run), "langkah": steps}]),
              job.row.get("requested_by")))
    out = [(r["point_no"], None if not np.isfinite(a) else float(a), None if not np.isfinite(b) else float(b),
            None if not np.isfinite(c) else float(c), r["description"]) for r, a, b, c in zip(rows, e, n, z)]
    _copy_points(job, newf, job.project["id"], out, stage="processed", run_id=run, source_ids=[r["id"] for r in rows])
    job.outputs.append(newf)
    res = {"berkas_baru": newf, "titik": len(out), "langkah": steps}
    if N is not None:
        res["undulasi_N"] = {"min": float(np.nanmin(N)), "maks": float(np.nanmax(N)), "rata": float(np.nanmean(N))}
    res["ringkasan"] = f"{len(out)} titik: " + "; ".join(steps)
    return res


# ===========================================================================
# TERRAIN: surface TIN + seluruh produk Terrain Intelligence
# ===========================================================================
def _build_products(job: Job, *, tin: T.TIN, name: str, kind: str, sources: list, names=None, points_for_export=None,
                    breaklines=None, boundary_txt="", method="", extra_stats=None, objects=None, kontur_min=0.0):
    p = job.params
    sid = str(uuid.uuid4())
    sub = f"surfaces/{sid}"
    cell = float(p.get("cell") or T.auto_cell(tin))
    minor, major = float(p.get("contour_minor", 0.5)), float(p.get("contour_major", 2.5))
    job.progress(30, f"DTM grid {cell} m")
    Z, tfm, cell = T.grid_from_tin(tin, cell)
    slope, aspect = T.horn(Z, cell)
    hs = T.hillshade(slope, aspect)
    tpi, sd = T.tpi_landform(Z, cell, float(p.get("tpi_radius", 25)))
    land = T.landform_classes(tpi, sd, slope)
    suit = T.suitability(Z, slope, land, p.get("suitability") or {})
    sclass = T.slope_class_grid(slope)
    job.progress(45, "Statistik & klasifikasi")
    st = T.statistics(tin, Z, cell)
    st["bentuk_lahan"] = T.class_areas(land, T.LANDFORM_NAMES, cell)
    st["kesesuaian"] = T.class_areas(suit, T.SUIT_NAMES, cell)
    st["kesesuaian_parameter"] = p.get("suitability") or {}
    st["tin"] = tin.info | {"simpul": int(len(tin.xyz)), "segitiga": int(len(tin.tris))}
    st |= extra_stats or {}
    job.progress(55, "Kontur dari TIN")
    cons = T.contours(tin, minor, major)
    if kontur_min > 0:                                        # bintik derau DSM: potongan kontur yang sangat pendek tidak digambar
        semua = len(cons)
        cons = [q for q in cons if float(np.hypot(*np.diff(q[2][:, :2], axis=0).T).sum()) >= kontur_min]
        if semua > len(cons):
            job.log(f"{semua - len(cons)} potongan kontur lebih pendek dari {kontur_min:g} m tidak digambar (derau DSM); surface tidak diubah")
    job.progress(60, "Anomali")
    anom, thr = T.anomalies(tin, names, k=float(p.get("anomaly_k", 4)), min_abs=float(p.get("anomaly_min_abs", 0.3)),
                            steep_pct=float("inf") if kind == "DSM" else float(p.get("steep_pct", 100)))   # DSM rapat: lereng curam terukur, bukan tanda breakline kurang
    st["anomali"] = {"jumlah": len(anom), "ambang_spike_m": thr,
                     "spike": sum(a["kind"] == "spike_vertex" for a in anom), "segitiga_curam": sum(a["kind"] == "steep_triangle" for a in anom)}
    rings = tin.outline()
    outer = rings[0] if rings else None
    vd = job.project["crs_vertical"]
    job.progress(65, "Berkas LandXML, GeoTIFF, DXF")
    lx = civil3d.write_landxml(name=name, xyz=tin.xyz, tris=tin.tris, epsg=job.epsg, vdatum=vd, project=job.project["code"],
                               points=points_for_export, breaklines=breaklines, boundary=outer,
                               description=f"{method}; dibuat LINTANG job {job.id}")
    lx_id = job.register_file(name=f"{_safe(name)}_surface.xml", fmt="LANDXML", data=lx, product="surface", sources=sources, subdir=sub,
                              extra_meta={"surface_id": sid, "surface_kind": kind})
    products = {"landxml": {"file_id": lx_id}}
    for key, arr, dtype in [("dtm", Z, "float32"), ("slope", slope, "float32"), ("aspect", aspect, "float32")]:
        products[key + "_tif"] = {"file_id": job.register_file(name=f"{_safe(name)}_{key}.tif", fmt="GEOTIFF",
                                                               data=T.geotiff(arr, tfm, job.epsg, dtype), product=f"{key}_raster",
                                                               sources=sources, subdir=sub, extra_meta={"surface_id": sid, "cell": cell})}
    products["hillshade_tif"] = {"file_id": job.register_file(name=f"{_safe(name)}_hillshade.tif", fmt="GEOTIFF",
                                                              data=T.geotiff(np.where(np.isfinite(Z), np.nan_to_num(hs) * 254 + 1, 0).astype("uint8"), tfm, job.epsg, "uint8"),
                                                              product="hillshade_raster", sources=sources, subdir=sub,
                                                              extra_meta={"surface_id": sid})}
    hid = None
    try:                                                     # tambahan; surface tetap jadi walau bagian ini gagal
        gor = [[float(v) for v in q] for q in p.get("gorong") or [] if len(q) == 4]
        hid = hidrologi.hitung(tin, gorong=gor)
        if gor:
            st["gorong"] = gor
        st["hidrologi"] = hid["ringkas"] | {"param": hid["param"]}
    except Exception as x:                                   # noqa: BLE001
        job.log(f"Hidrologi dilewati: {type(x).__name__} {x}")
    dxf = civil3d.write_dxf(hidro=hid, **(objects or {"points": points_for_export}), status=civil3d.status_surface(kind, (objects or {}).get("points") or points_for_export), text_height=dxf_text_height(tin), contours=[(z, m, ln) for z, m, ln in cons], boundary=outer,
                            tin=(tin.xyz, tin.tris) if len(tin.tris) <= int(p.get("dxf_max_faces", 60000)) else None, breaklines=breaklines)
    products["dxf"] = {"file_id": job.register_file(name=f"{_safe(name)}_kontur_tin.dxf", fmt="DXF", data=dxf, product="contours_dxf",
                                                    sources=sources, subdir=sub, extra_meta={"surface_id": sid})}
    t4326 = _tf(job.epsg, 4326)
    gj = {"type": "FeatureCollection", "features": [
        {"type": "Feature", "properties": {"z": z, "major": m},
         "geometry": {"type": "LineString", "coordinates": [list(t4326.transform(x, y)) for x, y in ln]}} for z, m, ln in cons]}
    products["contours_geojson"] = {"file_id": job.register_file(name=f"{_safe(name)}_kontur.geojson", fmt="GEOJSON",
                                                                 data=json.dumps(gj).encode(), product="contours_vector", sources=sources,
                                                                 subdir=sub, extra_meta={"surface_id": sid})}
    job.progress(80, "Overlay peta & model 3D")
    vmin, vmax = np.nanpercentile(Z, 1), np.nanpercentile(Z, 99)
    for key, rgba in [("elevation", T.colorize(Z, vmin, vmax, "terrain", hs)),
                      ("hillshade", T.colorize(hs, 0, 1, "gray")),
                      ("slope", T.classed(sclass, T.SLOPE_COLORS)),
                      ("landform", T.classed(land, T.LANDFORM_COLORS)),
                      ("suitability", T.classed(suit, T.SUIT_COLORS))]:
        png, bounds = T.rgba_overlay(rgba, tfm, job.epsg)
        products[f"{key}_png"] = job.put("processed", f"{job.project['id']}/{sub}/{key}.png", png, "PNG") | {"bounds": bounds}
    products["grid3d"] = job.put("processed", f"{job.project['id']}/{sub}/grid3d.json", T.grid3d_json(Z, tfm, job.epsg), "JSON")
    products["legend"] = {"elevation": [float(vmin), float(vmax)],
                          "slope": [[c[2], T.SLOPE_COLORS[i + 1]] for i, c in enumerate(T.SLOPE_CLASSES)],
                          "landform": [[T.LANDFORM_NAMES[k], v] for k, v in T.LANDFORM_COLORS.items()],
                          "suitability": [[T.SUIT_NAMES[k], v] for k, v in T.SUIT_COLORS.items()]}
    job.progress(90, "Menyimpan ke database")
    ext = MultiPolygon([Polygon(r[:, :2]) for r in rings[:1]]) if rings else None
    job.exec("""insert into surfaces (id, project_id, name, kind, source_file_ids, file_id, job_id, stage, method, crs_epsg, n_points,
                  n_triangles, n_breaklines, cell_size, z_min, z_max, z_mean, z_std, area_2d_m2, area_3d_m2, extent, stats, products, params, created_by)
                values (%s,%s,%s,%s,%s,%s,%s,'processed',%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,
                        case when %s::text is null then null else st_multi(st_transform(st_geomfromewkt(%s), 4326)) end, %s,%s,%s,%s)""",
             (sid, job.project["id"], name, kind, [str(s) for s in sources], lx_id, job.id, method, job.epsg, int(len(tin.xyz)),
              int(len(tin.tris)), int(getattr(tin, "n_breaklines", 0)), cell, st["z_min"], st["z_max"], st["z_rata"], st["z_std"],
              st["luas_2d_m2"], st["luas_3d_m2"], ext.wkt if ext else None, _wkt_utm(job, ext) if ext else None,
              json.dumps(st), json.dumps(products), json.dumps(p), job.row.get("requested_by")))
    job.banyak("""insert into contours (surface_id, elevation, is_major, geom)
                  select s, z, m, st_multi(st_transform(st_geomfromewkt(g), 4326)) from jsonb_to_recordset(%s::jsonb) as t(s uuid, z double precision, m boolean, g text)""",
               [{"s": sid, "z": float(z), "m": bool(m), "g": _wkt_utm(job, LineString(ln))} for z, m, ln in cons])
    job.banyak("""insert into terrain_anomalies (surface_id, kind, severity, point_no, z, value, message, geom)
                  select s, k, t::severity, p, z, v, m, st_transform(st_setsrid(st_makepoint(x, y), e), 4326)
                  from jsonb_to_recordset(%s::jsonb) as t(s uuid, k text, t text, p text, z double precision, v double precision, m text, x double precision, y double precision, e int)""",
               [{"s": sid, "k": a["kind"], "t": a["severity"], "p": None if a["point_no"] is None else str(a["point_no"]), "z": float(a["z"]),
                 "v": None if a["value"] is None else float(a["value"]), "m": a["message"], "x": float(a["x"]), "y": float(a["y"]), "e": int(job.epsg)} for a in anom])
    return sid, st, len(cons), len(anom)


def _safe(s: str) -> str:
    return "".join(ch if ch.isalnum() or ch in "-_" else "_" for ch in s)[:60]


def titik_janggal(job: Job, surface_id) -> set:
    """Titik yang ditandai janggal di surface yang dipilih, berikut yang sudah dikeluarkan pada pembangunan sebelumnya.
    Dikenali dari koordinat dan tingginya (mm), bukan dari nomor titik, karena nomor bisa berulang di berkas lain."""
    out, sudah = set(), set()
    while surface_id and str(surface_id) not in sudah and len(sudah) < 20:
        sudah.add(str(surface_id))
        s = job.q1("select params from surfaces where id=%s and project_id=%s", (surface_id, job.project["id"]))
        if not s:
            raise JobError("Surface asal titik janggal tidak ditemukan di proyek ini")
        for r in job.q("""select st_x(g) x, st_y(g) y, z from (select st_transform(geom, %s) g, z from terrain_anomalies
                          where surface_id=%s and kind='spike_vertex' and geom is not null) t""", (job.epsg, surface_id)):
            out.add((float(r["x"]), float(r["y"]), float(r["z"])))
        surface_id = (s["params"] or {}).get("tanpa_janggal_dari")
    return out


def _di(pt, buang) -> bool:
    return any(abs(pt[0] - x) < 0.002 and abs(pt[1] - y) < 0.002 and abs(pt[2] - z) < 0.002 for x, y, z in buang)


def handle_terrain(job: Job):
    p = job.params
    files = job.row["input_file_ids"]
    job.progress(5, "Memuat titik")
    xyz, names, codes, stages = load_points(job, files)
    if "raw" in stages:
        job.log(f"Peringatan: {stages['raw']} titik masih tahap RAW — surface hanya untuk pratinjau sampai data divalidasi")
    exclude = {c.upper() for c in p.get("exclude_codes", [])}
    if exclude:
        m = np.array([c.upper() not in exclude for c in codes])
        xyz, names = xyz[m], [n for n, k in zip(names, m) if k]
        codes = [c for c, k in zip(codes, m) if k]
        job.log(f"Kode dikecualikan {sorted(exclude)} → {int((~m).sum())} titik dibuang")
    bls = load_breaklines(job)
    if p.get("sop", True):
        dic, base, sop_bl, arcs = sop_surface(job, files)
        st_ = [dic.get(base(c)) for c in codes]
        if any(st_):                                      # berkas tanpa kode sama sekali tetap dipakai utuh
            m = np.array([x in ("spot", "breakline") for x in st_])
            nn, unk = sum(x == "none" for x in st_), sum(x is None for x in st_)
            if m.sum() < 3:
                raise JobError(f"{'Hanya ' + str(int(m.sum())) if m.any() else 'Tidak ada'} titik yang masuk surface menurut MPD-SVY-STD-01 ({nn} titik hanya digambar, {unk} kode di luar standar). Perbaiki kode titik tanah (x, xv, bl, tba …) dulu.")
            xyz, names, codes = xyz[m], [n for n, k in zip(names, m) if k], [c for c, k in zip(codes, m) if k]
            bls = list(bls) + sop_bl
            job.log(f"MPD-SVY-STD-01: {int(m.sum())} titik masuk surface, {len(sop_bl)} breakline dari kode garis, {nn} titik hanya digambar, {unk} kode di luar standar tidak dipakai"
                    + (f"; {arcs} busur didekati garis lurus" if arcs else ""))
    buang = titik_janggal(job, p["tanpa_janggal_dari"]) if p.get("tanpa_janggal_dari") else set()
    if buang:                                             # keputusan pengguna: titik ukur tetap tersimpan, hanya tidak dipakai di surface ini
        m = np.array([not _di(t, buang) for t in xyz])
        nomor = [n for n, k in zip(names, m) if not k]
        xyz, names, codes = xyz[m], [n for n, k in zip(names, m) if k], [c for c, k in zip(codes, m) if k]
        bls = [b for b in (np.array([t for t in ln if not _di(t, buang)], float).reshape(-1, 3) for ln in bls) if len(b) > 1]
        job.log(f"Tanpa titik janggal: {len(nomor)} titik tidak dipakai ({', '.join(filter(None, nomor[:30]))}{', …' if len(nomor) > 30 else ''})")
    bnd, bnd_txt = resolve_boundary(job, p.get("boundary", "project"))
    if bnd is not None:
        bnd = bnd.buffer(float(p.get("boundary_buffer", 0)))
    job.progress(15, f"Triangulasi {len(xyz)} titik, {len(bls)} breakline, batas: {bnd_txt}")
    try:
        tin = T.TIN.build(xyz, bls, bnd, p.get("max_edge"), tepi_sisi=p.get("tepi_sisi_maks"), tepi_sudut=p.get("tepi_sudut_maks"))
    except ValueError as e:                               # titik segaris atau terlalu sedikit: kesalahan data, bukan kesalahan program
        raise JobError(str(e)) from e
    if len(tin.tris) == 0:
        raise JobError("Tidak ada segitiga tersisa — periksa batas / max_edge / zona UTM titik")
    job.log(f"TIN: {len(tin.xyz)} simpul, {len(tin.tris)} segitiga; duplikat XY {tin.info['titik_duplikat_xy']}, "
            f"dipangkas {tin.info['segitiga_dipangkas']}")
    if tin.info.get("segitiga_tepi_dibuang"):
        job.log(f"Tepi dirapikan: {tin.info['segitiga_tepi_dibuang']} segitiga dibuang (sisi maks {p.get('tepi_sisi_maks') or '-'} m, sudut maks {p.get('tepi_sudut_maks') or '-'} derajat)")
    if tin.info.get("duplikat_beda_tinggi"):
        job.log(f"Peringatan: {tin.info['duplikat_beda_tinggi']} titik kembar berbeda tinggi lebih dari 5 cm; yang dipakai titik yang diukur lebih dulu")
    # nama titik untuk simpul (urutan simpul TIN ≠ urutan titik) — cocokkan via koordinat
    key = {(round(x, 3), round(y, 3)): nm for (x, y, _), nm in zip(xyz, names)}
    vnames = [key.get((round(x, 3), round(y, 3)), "") for x, y, _ in tin.xyz]
    obj = dxf_objects(job, files) if p.get("include_points", True) else None
    if obj and buang:
        obj["points"] = [t for t in obj["points"] if t[3] is None or not _di(t[1:4], buang)]
        obj["lines"] = [(k, g) for k, g in ((k, [t for t in ln if not _di(t, buang)]) for k, ln in obj["lines"]) if len(g) > 1]
    pts_export = [(nm, x, y, z, c) for (x, y, z), nm, c in zip(xyz, names, codes)] if p.get("include_points", True) else None
    name = p.get("name") or f"EG {job.project['code']}"
    sid, st, ncons, nanom = _build_products(job, tin=tin, name=name, kind=p.get("kind", "EG"), sources=files, names=vnames,
                                            points_for_export=pts_export, breaklines=bls, boundary_txt=bnd_txt,
                                            objects=obj,
                                            method="TIN Delaunay terbatas + breakline (linear, tanpa smoothing)",
                                            extra_stats={"tahap_sumber": stages, "batas": bnd_txt, **({"titik_janggal_dikeluarkan": nomor} if buang else {})})
    return {"surface_id": sid, "simpul": len(tin.xyz), "segitiga": len(tin.tris), "kontur": ncons, "anomali": nanom,
            "luas_2d_m2": st["luas_2d_m2"], "z_min": st["z_min"], "z_max": st["z_max"],
            "ringkasan": f"Surface {name}: {len(tin.tris)} segitiga, {ncons} garis kontur, {nanom} anomali, "
                         f"luas {st['luas_2d_m2'] / 10000:.3f} ha, Z {st['z_min']:.2f}–{st['z_max']:.2f} m"}


# ===========================================================================
# SURFACE COMPARE: volume galian/timbunan & deteksi perubahan
# ===========================================================================
def load_surface(job: Job, surface_id) -> tuple[dict, T.TIN]:
    s = job.q1("select * from surfaces where id=%s", (surface_id,))
    if not s:
        raise JobError(f"Surface {surface_id} tidak ditemukan")
    f, data = job.read_file(s["file_id"])
    d = civil3d.read_landxml(data)["surfaces"][0]
    return s, T.TIN(d["xyz"], d["tris"])


def kisi_beda(job: Job, tb: T.TIN, tc: T.TIN | None, bnd, cell: float, h: float | None = None):
    """Selisih tc - tb pada pusat sel, NaN di luar batas atau di luar salah satu permukaan. Dipakai banding manual dan jalur otomatis."""
    lo, hi = tb.xyz[:, :2].min(0), tb.xyz[:, :2].max(0)
    if tc is not None:                                        # hanya daerah yang dicakup keduanya, supaya sel tidak membesar karena luas salah satunya
        lo, hi = np.maximum(lo, tc.xyz[:, :2].min(0)), np.minimum(hi, tc.xyz[:, :2].max(0))
    if bnd is not None:
        bx = np.array(bnd.bounds)
        lo, hi = np.maximum(lo, bx[:2]), np.minimum(hi, bx[2:])
    if (hi <= lo).any():
        raise JobError("Kedua permukaan tidak bertumpang tindih di dalam batas hitungan, jadi tidak ada yang bisa dibandingkan")
    while ((hi - lo) / cell).prod() > 9_000_000:
        cell *= 2
    x0, y1 = np.floor(lo[0] / cell) * cell, np.ceil(hi[1] / cell) * cell
    nx, ny = int(np.ceil((hi[0] - x0) / cell)), int(np.ceil((y1 - lo[1]) / cell))
    X, Y = np.meshgrid(x0 + (np.arange(nx) + 0.5) * cell, y1 - (np.arange(ny) + 0.5) * cell)
    job.progress(30, f"Grid {nx}×{ny} sel {cell} m")
    zb = tb.z_at(X, Y)
    zc = tc.z_at(X, Y) if tc is not None else np.full_like(zb, h)
    D = zc - zb                                               # + timbunan (fill), - galian (cut)
    if bnd is not None:
        from shapely import contains_xy
        D[~contains_xy(bnd, X, Y)] = np.nan
    if not np.isfinite(D).any():
        raise JobError("Kedua permukaan tidak bertumpang tindih di dalam batas hitungan, jadi tidak ada yang bisa dibandingkan")
    return D, X, Y, x0, y1, cell, zb, zc


def permukaan_cocok(a: dict, b: dict):
    """v3.42.0: dua permukaan berdatum tinggi atau bersistem koordinat beda tidak dibandingkan. Yang belum tercatat tidak menahan."""
    for kol, apa in (("crs_epsg", "Sistem koordinatnya"), ("datum_tinggi", "Datum tingginya")):
        x, y = a.get(kol), b.get(kol)
        if x and y and x != y:
            raise JobError(f"{apa} berbeda: {a['name']} memakai {x}, {b['name']} memakai {y}. Samakan dulu, atau pilih permukaan lain.")


def handle_surface_compare(job: Job):
    p = job.params
    base, tb = load_surface(job, p["base_surface_id"])
    if p.get("compare_surface_id"):
        comp, tc = load_surface(job, p["compare_surface_id"])
        permukaan_cocok(base, comp)
        label = f"{base['name']} → {comp['name']}"
    elif p.get("design_elevation") is not None:
        comp, tc = None, None
        h = float(p["design_elevation"])
        label = f"{base['name']} → elevasi rencana {h:.3f}"
    else:
        raise JobError("Isi compare_surface_id atau design_elevation")
    bnd, bnd_txt = resolve_boundary(job, p.get("boundary", "project"))
    D, X, Y, x0, y1, cell, _, _ = kisi_beda(job, tb, tc, bnd, float(p.get("cell", 0.5)), h if tc is None else None)
    v = np.isfinite(D)
    A = cell * cell
    fill = float(D[v & (D > 0)].sum() * A)
    cut = float(-D[v & (D < 0)].sum() * A)
    res = {"perbandingan": label, "sel_m": cell, "batas": bnd_txt, "metode": "Grid (TIN ke TIN, interpolasi linear di pusat sel)",
           "galian_m3": cut, "timbunan_m3": fill, "netto_m3": fill - cut,
           "luas_galian_m2": float((v & (D < 0)).sum() * A), "luas_timbunan_m2": float((v & (D > 0)).sum() * A),
           "luas_dibandingkan_m2": float(v.sum() * A),
           "datum_tinggi": base.get("datum_tinggi") or (comp or {}).get("datum_tinggi"), "datum_belum_tercatat": bool(comp) and not (base.get("datum_tinggi") and comp.get("datum_tinggi")),
           "selisih_rata_m": float(np.nanmean(D)), "selisih_min_m": float(np.nanmin(D)), "selisih_maks_m": float(np.nanmax(D))}
    if tc is None and bnd is None:
        cx, fx = T.volume_vs_plane_exact(tb, h)
        res["eksak_tin_vs_bidang"] = {"galian_m3": cx, "timbunan_m3": fx, "catatan": "integrasi eksak per segitiga (setara TIN volume Civil 3D)"}
        res["selisih_grid_vs_eksak_pct"] = {"galian": 100 * (cut - cx) / cx if cx else None, "timbunan": 100 * (fill - fx) / fx if fx else None}
    thr = float(p.get("change_threshold", 0.10))
    res["perubahan_signifikan_m2"] = float((v & (np.abs(D) > thr)).sum() * A)
    res["ambang_perubahan_m"] = thr
    # selisih di bawah ambang adalah derau ukur kedua survei; di lahan luas derau itu menumpuk menjadi galian dan timbunan semu
    res["galian_di_atas_ambang_m3"] = float(-D[v & (D < -thr)].sum() * A)
    res["timbunan_di_atas_ambang_m3"] = float(D[v & (D > thr)].sum() * A)
    res["netto_di_atas_ambang_m3"] = res["timbunan_di_atas_ambang_m3"] - res["galian_di_atas_ambang_m3"]
    hist, edges = np.histogram(D[v], bins=20)
    res["histogram"] = [{"dari": float(edges[i]), "sampai": float(edges[i + 1]), "sel": int(hist[i])} for i in range(20)]
    tfm = __import__("rasterio.transform", fromlist=["from_origin"]).from_origin(x0, y1, cell, cell)
    m = float(np.nanmax(np.abs(D))) or 1.0
    rgba = T.colorize(D, -m, m, "RdBu")         # merah = galian, biru = timbunan
    png, bounds = T.rgba_overlay(rgba, tfm, job.epsg)
    cid = str(uuid.uuid4())
    sub = f"comparisons/{cid}"
    srcs = [base["file_id"]] + ([comp["file_id"]] if comp else [])
    products = {"diff_png": job.put("processed", f"{job.project['id']}/{sub}/selisih.png", png, "PNG") | {"bounds": bounds, "range": [-m, m]},
                "diff_tif": {"file_id": job.register_file(name=f"selisih_{_safe(label)}.tif", fmt="GEOTIFF", data=T.geotiff(D, tfm, job.epsg),
                                                          product="volume_diff_raster", sources=srcs, subdir=sub)},
                "report_json": {"file_id": job.register_file(name=f"volume_{_safe(label)}.json", fmt="JSON",
                                                             data=json.dumps(res, indent=1).encode(), product="volume_report",
                                                             sources=srcs, subdir=sub)}}
    job.exec("""insert into surface_comparisons (id, project_id, name, base_surface_id, compare_surface_id, design_elevation, boundary_source,
                  cell_size, cut_m3, fill_m3, net_m3, cut_area_m2, fill_area_m2, area_m2, stats, products, job_id)
                values (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)""",
             (cid, job.project["id"], p.get("name") or label, base["id"], comp["id"] if comp else None, p.get("design_elevation"), bnd_txt,
              cell, cut, fill, fill - cut, res["luas_galian_m2"], res["luas_timbunan_m2"], res["luas_dibandingkan_m2"],
              json.dumps(res), json.dumps(products), job.id))
    res["comparison_id"] = cid
    res["ringkasan"] = f"{label}: galian {cut:,.1f} m³, timbunan {fill:,.1f} m³, netto {fill - cut:,.1f} m³"
    return res


# ===========================================================================
# VOLUME TANAH: Owner Estimate dan opname (paket 6.2)
# ===========================================================================
def handle_volume_tanah(job: Job):
    from . import volume as V
    oe = job.q1("select * from volume_oe where id=%s", (job.params["oe_id"],))
    if not oe:
        raise JobError("Owner Estimate tidak ditemukan")
    op = job.q1("select * from volume_opname where id=%s and oe_id=%s", (job.params["opname_id"], oe["id"])) if job.params.get("opname_id") else None
    if job.params.get("opname_id") and not op:
        raise JobError("Opname tidak ditemukan")
    if (op or oe)["job_id"] != job.id:
        return {"ringkasan": "Dilewati: sudah ada hitungan yang lebih baru"}

    def poli(sql, a):
        r = job.q1(f"select st_astext(st_transform(st_union({sql.split('|')[0]}), %s)) g from {sql.split('|')[1]}", (oe["epsg"], a))
        return swkt.loads(r["g"]) if r and r["g"] else None
    batas = poli("batas|volume_oe where id=%s", oe["id"])
    basah = poli("geom|volume_basah where dipastikan and oe_id=%s", oe["id"])
    _, topo = load_surface(job, oe["topo_id"])
    _, renc = load_surface(job, oe["rencana_id"])
    ukur = load_surface(job, op["surface_id"])[1] if op else None
    job.progress(30, "Menghitung volume")
    a, luas = oe["aturan"], batas.area
    a_sesuai = float(a["ambang_m"])
    # boundary: disalin dari petak_lahan saat Owner Estimate dihitung, lalu dipakai ulang oleh semua opnamenya
    ada = job.q1("select to_regclass('public.volume_oe_petak') is not null ada")["ada"]
    if ada and not op:
        job.exec("delete from volume_oe_petak where oe_id=%s", (oe["id"],))
        job.exec("""insert into volume_oe_petak (oe_id, petak_id, kode, jenis, nama, geom, luas_m2)
                    select %s, p.id, p.kode, p.jenis, p.nama, p.geom, p.luas_m2 from petak_lahan p, volume_oe e where e.id=%s and p.project_id=e.project_id and p.status='aktif'
                       and p.geom && e.batas and st_area(st_intersection(p.geom, e.batas)) > 0.5 * st_area(p.geom) and (e.location_id is null or e.location_id=p.location_id) on conflict (oe_id, kode) do nothing""", (oe["id"], oe["id"]))
    PB = job.q("select id, st_astext(st_transform(geom, %s)) g from volume_oe_petak where oe_id=%s order by kode", (oe["epsg"], oe["id"])) if ada else []
    sr = next(s for s in (2, 4, 5, 8, 10, 16, 20, 40) if luas / s ** 2 <= 20000 or s == 40)
    h = V.hitung(topo, renc, batas, basah, ukur, poli("buka|volume_opname where id=%s", op["id"]) if op else None, poli("dasar_basah|volume_opname where id=%s", op["id"]) if op else None,
                 kd=float(a["kupas_darat_m"]), rb=float(a["replacement_basah_m"]), ambang=float(a["ambang_m"]), sel=float(a["sel_m"]), ringkas=sr, petak=[swkt.loads(r["g"]) for r in PB] or None)
    if h["cakupan_pct"] <= 0:
        raise JobError("Permukaan tidak menutup area pekerjaan. Periksa batas dan sistem koordinatnya")
    r = h.pop("ringkas")
    b64 = lambda q: __import__("base64").b64encode(q.tobytes()).decode()
    ny, nx = r["lapis"]["PDo"].shape
    K = dict(batas=batas.buffer(1e-3), x0=r["x0"], y0=r["y0"], nx=nx * 2 + 1, ny=ny * 2 + 1, d=sr / 2)
    z0, kt, zt = V.kisi(topo, **K)
    zr = V.kisi(renc, **K, z0=z0)
    z, mutu = {"d": sr / 2, "nx": K["nx"], "ny": K["ny"], "z0": z0}, None
    if op:
        zu = V.kisi(ukur, **K, z0=z0)
        z["ukur"] = b64(zu[1])
        s = (zu[2] - zr[2])[np.isfinite(zu[2]) & np.isfinite(zr[2])]
        mutu = {"titik": int(len(ukur.xyz)), "segitiga": int(len(ukur.tris)), "sesuai_pct": float(100 * (np.abs(s) <= a_sesuai).mean()) if len(s) else None,
                "sebaran": np.histogram(np.clip(s, -1.499, 1.499), bins=30, range=(-1.5, 1.5))[0].tolist()}
    else:
        z["topo"], z["rencana"] = b64(kt), b64(zr[1])
        mutu = {"titik": int(len(topo.xyz)), "segitiga": int(len(topo.tris))}
    ringkas = json.dumps({"z": z, "mutu": mutu, "sel_m": r["sel_m"], "x0": r["x0"], "y0": r["y0"], "nx": int(r["lapis"]["PDo"].shape[1]), "ny": int(r["lapis"]["PDo"].shape[0]),
                          "lapis": {k: b64(np.round(v * 10).astype("<i4")) for k, v in r["lapis"].items() if op is None or not k.endswith("o")}})
    I = h["item"]
    B = h.pop("petak", None)
    for r, q in zip(PB, B or []):
        for k, v in q["item"].items():
            job.exec("""insert into volume_petak (oe_petak_id, opname_id, item, volume, lewat, luas_m2) values (%s,%s,%s,%s,%s,%s)
                        on conflict (oe_petak_id, opname_id, item) do update set volume=excluded.volume, lewat=excluded.lewat, luas_m2=excluded.luas_m2""", (r["id"], op["id"] if op else None, k, v["sah"] if op else v["oe"], v["lewat"], v["luas"]))
    if op:
        job.exec("update volume_opname set cakupan_pct=%s, ringkas=%s where id=%s", (h["cakupan_pct"], ringkas, op["id"]))
        for k, v in I.items():
            job.exec("""insert into volume_opname_item (opname_id, item, sah, lewat, luas_m2) values (%s,%s,%s,%s,%s)
                        on conflict (opname_id, item) do update set sah=excluded.sah, lewat=excluded.lewat, luas_m2=excluded.luas_m2""", (op["id"], k, v["sah"], v["lewat"], v["luas"]))
    else:
        job.exec("update volume_oe set luas_m2=%s, basah_galian_m2=%s, darat_galian_m2=%s, cakupan_pct=%s, ringkas=%s where id=%s", (h["luas_m2"], h["basah_rencana_galian_m2"], h["darat_rencana_galian_m2"], h["cakupan_pct"], ringkas, oe["id"]))
        for k, v in I.items():
            job.exec("insert into volume_oe_item (oe_id, item, volume) values (%s,%s,%s) on conflict (oe_id, item) do update set volume=excluded.volume", (oe["id"], k, v["oe"]))
    x, nama = ("sah", f"{oe['kode']} opname {op['urut']}") if op else ("oe", oe["kode"])
    h["ringkasan"] = f"{nama}: galian {I['GAL'][x]:,.0f} m³, timbunan {I['TIM'][x]:,.0f} m³, kupasan {I['KD'][x]:,.0f} m³, replacement {I['RB'][x]:,.0f} m³"
    return h


# ===========================================================================
# SERAH TERIMA LAHAN: titik hasil ukur terhadap rencana di tiap petak (paket 6.3)
# ===========================================================================
def handle_serah_lahan(job: Job):
    from . import serah as H
    u = job.q1("select * from serah_ukur where id=%s", (job.params["ukur_id"],))
    if not u:
        raise JobError("Pengukuran serah terima tidak ditemukan")
    if u["job_id"] != job.id:
        return {"ringkasan": "Dilewati: sudah ada hitungan yang lebih baru"}
    s, renc = load_surface(job, u["rencana_id"])
    _, ukur = load_surface(job, u["surface_id"])
    job.progress(30, "Menilai petak")
    a, jml = u["aturan"], {"siap": 0, "perbaikan": 0, "belum": 0}
    P = job.q("select id, kode, st_astext(st_transform(geom, %s)) g from petak_lahan where id = any(%s) order by kode", (s["crs_epsg"], u["petak"]))
    for r in P:
        h = H.nilai(renc, ukur.xyz, swkt.loads(r["g"]), float(a["naik_mm"]), float(a["turun_mm"]), None if a.get("u_mm") is None else float(a["u_mm"]),
                    dalam=float(a["dalam_pct"]), cakupan=float(a["cakupan_pct"]), jarak=float(a["jarak_m"]), curam=float(a["lereng_pct"]), tepi=float(a["tepi_m"]))
        jml[h["hasil"]] += 1
        job.exec("""insert into serah_petak (ukur_id, petak_id, n, dalam_pct, rata_mm, sd_mm, min_mm, maks_mm, cakupan_pct, u_mm, peil_m, hasil, sebab, titik) values (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)
                    on conflict (ukur_id, petak_id) do nothing""", (u["id"], r["id"], h["n"], h["dalam_pct"], h["rata_mm"], h["sd_mm"], h["min_mm"], h["maks_mm"], h["cakupan_pct"], h["u_mm"], h["peil_m"], h["hasil"], h["sebab"], json.dumps(h["titik"])))
    return {"petak": len(P), **jml, "ringkasan": f"{len(P)} petak dinilai: {jml['siap']} siap, {jml['perbaikan']} perlu perbaikan, {jml['belum']} belum bisa diputuskan"}


def handle_parameter_lahan(job: Job):
    """Paket 2 Landbank: elevasi, lereng, genangan, dan luas bersih untuk satu lembar parameter."""
    from . import lahan as H
    u = job.q1("select z.*, b.location_id lok from landbank_lembar z join blok_batas b on b.id = z.batas_id where z.id=%s", (job.params["lembar_id"],))
    if not u:
        raise JobError("Lembar parameter tidak ditemukan")
    if str(u["job_id"]) != str(job.id):
        return {"ringkasan": "Dilewati: sudah ada hitungan yang lebih baru"}
    s, tin = load_surface(job, job.params["surface_id"])
    ep, a = s["crs_epsg"] or job.epsg, u["aturan"]
    # sungai dari layer acuan dan dari data landbank (v3.41.0); sebelum skrip 110 terpasang hanya layer acuan
    acuan = "landbank_acuan" if job.q1("select to_regclass('public.landbank_acuan') r")["r"] else "(select f.geom, y.category jenis from spatial_features f join spatial_layers y on y.id = f.layer_id)"
    g = job.q1(f"""select st_astext(st_transform(b.geom, %s)) g, (select st_astext(st_buffer(st_union(st_transform(st_makevalid(f.geom), %s)), %s)) from {acuan} f
                   where f.jenis = 'sungai_sempadan' and f.geom && st_expand(b.geom, 0.01)) sp from blok_batas b where b.id = %s""", (ep, ep, float(a["sempadan_m"]), u["batas_id"]))
    job.progress(25, "Menghitung lereng dan genangan")
    try:
        o, bentuk = H.medan(tin, swkt.loads(g["g"]), a, swkt.loads(g["sp"]) if g["sp"] else None)
    except ValueError as ex:
        raise JobError(str(ex)) from ex
    t = _tf(ep, 4326)
    job.exec("update landbank_lembar set medan=%s, medan_geom=%s where id=%s and job_id=%s", (json.dumps(o), json.dumps(H.geojson(bentuk, t.transform)), u["id"], job.id))
    return {"lembar_id": str(u["id"]), "ringkasan": f"Lereng rata-rata {o['lereng']['rata']}%, genangan {o['genangan']['luas_m2']} m², luas bersih {o['bersih']['persen']}%"}


# ===========================================================================
# CIVIL 3D — paket keluar & impor hasil desain
# ===========================================================================
def handle_civil3d_export(job: Job):
    p = job.params
    s, tin = load_surface(job, p["surface_id"])
    pts = []
    for fid in p.get("point_file_ids") or s["source_file_ids"]:
        pts += job.q("select point_no, northing, easting, elevation, description from survey_points where file_id=%s and easting is not null order by id", (fid,))
    csv = "\n".join(f"{r['point_no'] or ''},{r['northing']:.4f},{r['easting']:.4f},{(r['elevation'] or 0):.4f},{r['description'] or ''}" for r in pts)
    _, lx = job.read_file(s["file_id"])
    cons = job.q("select elevation, is_major, st_astext(st_transform(geom, %s)) g from contours where surface_id=%s", (job.epsg, s["id"]))
    lines = []
    for c in cons:
        for ln in swkt.loads(c["g"]).geoms:
            lines.append((float(c["elevation"]), c["is_major"], np.array(ln.coords)))
    bnd = project_boundary_utm(job)
    bnd_arr = np.array(bnd.exterior.coords) if isinstance(bnd, Polygon) else (np.array(bnd.geoms[0].exterior.coords) if bnd is not None else None)
    fids = p.get("point_file_ids") or s["source_file_ids"]
    ob = dxf_objects(job, fids) if fids else {}
    dxf = civil3d.write_dxf(**ob, status=civil3d.status_surface(s["kind"], ob.get("points")), text_height=dxf_text_height(tin), contours=lines, boundary=bnd_arr)
    readme = f"""PAKET DATA UNTUK AUTODESK CIVIL 3D — LINTANG
Proyek      : {job.project['code']} {job.project['name']}
Surface     : {s['name']} ({s['kind']}, tahap {s['stage']})
CRS         : EPSG:{job.epsg} ({job.project['crs_horizontal']}), datum tinggi {job.project['crs_vertical']}
Isi:
  1. titik_PNEZD.csv      → Points > Point Creation Tools > Import Points (format PNEZD comma delimited)
  2. {_safe(s['name'])}.xml → Insert > LandXML (surface TIN + CgPoints, tanpa triangulasi ulang)
  3. gambar_situasi.dxf   → INSERT / XREF. Layer mengikuti Standar Drawing v1.1 (template LIPPOLAND_C3D_GEO_STANDARD.dwt):
                            titik, garis dan poligon pada layer induk kodenya, kontur, batas surface dan TIN di layer tanah asli (V-SM02 ... EXST),
                            as-built (V-SM05 ... AB) atau rencana (C-SM05 ... DESN) menurut jenis surface. Layernya sama dengan DXF dari HP
Setelah desain selesai, ekspor surface desain (FG) ke LandXML 1.2 lalu unggah ke LINTANG
(Repositori Data) dan jalankan "Impor hasil Civil 3D". Perhitungan desain tetap di Civil 3D.
"""
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("BACA_SAYA.txt", readme)
        z.writestr("titik_PNEZD.csv", csv)
        z.writestr(f"{_safe(s['name'])}.xml", lx)
        z.writestr("gambar_situasi.dxf", dxf)
    fid = job.register_file(name=f"civil3d_{_safe(s['name'])}.zip", fmt="ZIP", data=buf.getvalue(), product="civil3d_package",
                            sources=[s["file_id"]] + list(p.get("point_file_ids") or []), bucket="deliverables", subdir="civil3d",
                            stage="processed")
    did = None
    if p.get("create_deliverable", True):
        did = job.q1("""insert into deliverables (project_id, kind, title, file_id, stage, civil3d_status, due_date, status, created_by)
                        values (%s,'LANDXML',%s,%s,'processed','sent_to_civil3d',%s,'draft',%s) returning id""",
                     (job.project["id"], p.get("title") or f"Paket Civil 3D — {s['name']}", fid, p.get("due_date"), job.row.get("requested_by")))["id"]
    return {"file_id": fid, "deliverable_id": str(did) if did else None, "titik": len(pts), "kontur": len(lines),
            "ringkasan": f"Paket Civil 3D {s['name']}: {len(pts)} titik, LandXML, {len(lines)} kontur"}


def handle_civil3d_import(job: Job):
    p = job.params
    fid = job.row["input_file_ids"][0]
    f, data = job.read_file(fid)
    if f["format"] == "LANDXML":
        try:
            d = civil3d.read_landxml(data)
        except SyntaxError as ex:                             # ParseError XML: berkas rusak, bukan kesalahan program
            raise JobError(f"{f['file_name']} rusak atau bukan LandXML ({ex}). Ekspor ulang dari Civil 3D") from ex
        if not d["surfaces"]:
            raise JobError("LandXML tidak berisi surface")
        if d["satuan"] and d["satuan"].lower() not in ("meter", "metre", "metric"):
            raise JobError(f"LandXML memakai satuan {d['satuan']}, bukan meter. Ubah satuan gambar dan ekspor di Civil 3D, lalu kirim ulang")
        want, ada = p.get("surface_name"), [x["name"] for x in d["surfaces"]]
        if want and want not in ada:
            raise JobError(f"Surface {want} tidak ada di berkas. Yang ada: {', '.join(ada)}")
        if not want and len(ada) > 1:                         # memilih sendiri yang pertama bisa berarti memakai tanah asli sebagai rencana
            raise JobError(f"Berkas berisi {len(ada)} surface: {', '.join(ada)}. Tulis nama surface yang dipakai, atau ekspor satu surface saja")
        s = next(x for x in d["surfaces"] if not want or x["name"] == want)
        xyz, tris, sname, epsg_decl = s["xyz"], s["tris"], s["name"], d["epsg"]
    elif f["format"] == "DXF":
        faces = civil3d.read_dxf(data)["faces"]
        if not len(faces):
            raise JobError("DXF tidak berisi 3DFACE")
        xyz, tris = civil3d.faces_to_tin(faces)
        sname, epsg_decl, d = f["file_name"].rsplit(".", 1)[0], None, {"satuan": None, "vdatum": None, "crs": None}
    else:
        raise JobError("Impor Civil 3D menerima LandXML atau DXF (3DFACE)")
    tin = T.TIN(xyz, tris)
    tin.info = {"sumber": "Civil 3D", "titik_duplikat_xy": 0, "segitiga_dipangkas": 0}
    tin.n_breaklines = 0
    checks, tahu = [], "PERIKSA" if p.get("desain") else "TIDAK DINYATAKAN"      # untuk desain, yang tidak terbukti benar tidak boleh lolos sendiri
    asli = epsg_decl
    if epsg_decl and epsg_decl != job.epsg:                   # kode resmi SRGI2013 (mis. 9488) setara dengan kode UTM yang dipakai LINTANG (32748)
        epsg_decl = (job.q1("select epsg from ref_crs where epsg_resmi=%s", (epsg_decl,)) or {}).get("epsg") or epsg_decl
    if epsg_decl and epsg_decl != job.epsg:
        checks.append({"cek": "CRS", "hasil": "GAGAL", "rincian": f"LandXML menyatakan EPSG:{epsg_decl}, proyek EPSG:{job.epsg}"})
    else:
        checks.append({"cek": "CRS", "hasil": "OK" if epsg_decl else tahu, "rincian": f"EPSG {asli}" if epsg_decl else f"berkas tidak menyebut sistem koordinat; dianggap EPSG {job.epsg}"})
    if f["format"] == "DXF" or not d["satuan"]:
        checks.append({"cek": "Satuan", "hasil": tahu, "rincian": "berkas tidak menyebut satuan; dianggap meter"})
    vb = d["vdatum"] and (job.q1("select datum_kenal(%s) k", (d["vdatum"],)) or {}).get("k")
    if p.get("desain") and p.get("datum") and vb != p["datum"]:
        checks.append({"cek": "Datum tinggi", "hasil": "PERIKSA", "rincian": f"berkas menyebut {d['vdatum']}, isian {p['datum']}" if d["vdatum"] else "berkas tidak menyebut datum tinggi"})
    bnd, nama_batas, kelas = project_boundary_utm(job), "proyek", None
    if bnd is None and p.get("desain"):   # v3.21.0: blok tanpa batas proyek diperiksa terhadap batas bloknya
        rb = job.q1("select st_astext(st_transform(b.geom, %s)) g, b.kelas from design_version v join engineering_design d on d.id = v.design_id join blok_batas b on b.location_id = d.location_id and b.status = 'berlaku' where v.id = %s order by b.versi desc limit 1", (job.epsg, p["desain"]))
        if rb:
            bnd, nama_batas, kelas = swkt.loads(rb["g"]), "blok", rb["kelas"]
    if bnd is not None:
        from shapely import contains_xy
        inside = contains_xy(bnd.buffer(float(p.get("boundary_tolerance", 5))), xyz[:, 0], xyz[:, 1]).mean() * 100
        checks.append({"cek": f"Di dalam batas {nama_batas} (+toleransi)", "hasil": "OK" if inside >= 99 and kelas != "S" else "PERIKSA", "rincian": f"{inside:.1f}% simpul" + ("; batas bloknya masih sementara" if kelas == "S" else "")})
    elif p.get("desain"):
        checks.append({"cek": "Batas proyek", "hasil": "PERIKSA", "rincian": "proyek dan blok belum punya batas, jadi posisinya belum diperiksa"})
    base_id = p.get("base_surface_id")
    if base_id:
        _, tb = load_surface(job, base_id)
        pu = tin.xyz[tin.tris].mean(axis=1)                    # pusat segitiga; simpul di tepi bisa jatuh tepat di garis batas
        di = np.isfinite(tb.z_at(pu[:, 0], pu[:, 1])).mean() * 100
        if p.get("desain") and di < 99:
            checks.append({"cek": "Di dalam cakupan tanah asli", "hasil": "PERIKSA", "rincian": f"{di:.0f}% segitiga; sisanya tidak ikut dihitung"})
        dz = tin.xyz[:, 2] - tb.z_at(tin.xyz[:, 0], tin.xyz[:, 1])
        dz = dz[np.isfinite(dz)]
        if len(dz):
            mx = float(np.abs(dz).max())
            checks.append({"cek": "Beda tinggi terhadap EG", "hasil": "OK" if mx <= float(p.get("max_dz", 15)) else "PERIKSA",
                           "rincian": f"rata {dz.mean():+.2f} m, maks |Δz| {mx:.2f} m"})
    kind = p.get("kind", "FG")
    sid, st, ncons, nanom = _build_products(job, tin=tin, name=p.get("name") or f"{kind} {sname}", kind=kind, sources=[fid],
                                            method="LandXML/DXF Civil 3D (segitiga asli, tanpa triangulasi ulang)",
                                            extra_stats={"validasi_impor": checks})
    res = {"surface_id": sid, "segitiga": len(tris), "validasi": checks}
    if p.get("deliverable_id"):
        job.exec("update deliverables set civil3d_status='returned', file_id=coalesce(file_id, %s) where id=%s", (fid, p["deliverable_id"]))
    if base_id and p.get("compute_volume", True):
        job.row["params"] = {"base_surface_id": base_id, "compare_surface_id": sid, "cell": p.get("cell", 0.5),
                             "boundary": p.get("boundary", "project"), "name": f"Volume EG → {kind} {sname}"}
        vol = handle_surface_compare(job)
        res["volume"] = {k: vol[k] for k in ("galian_m3", "timbunan_m3", "netto_m3", "comparison_id")}
    bad = [c for c in checks if c["hasil"] in ("GAGAL", "PERIKSA")]
    res["ringkasan"] = f"Surface {kind} dari Civil 3D: {len(tris)} segitiga; validasi " + ("perlu diperiksa: " + ", ".join(c['cek'] for c in bad) if bad else "OK") + \
        (f"; galian {res['volume']['galian_m3']:,.1f} m³ / timbunan {res['volume']['timbunan_m3']:,.1f} m³" if "volume" in res else "")
    return res


from .qfield import handle_qfield_import, handle_qfield_package  # noqa: E402

# ===========================================================================
# FOTO UDARA: DSM -> surface dan uji titik cek
# ===========================================================================
def handle_uav(job: Job):
    p = job.params
    fid = job.row["input_file_ids"][0]
    f, data = job.read_file(fid)
    bnd, bnd_txt = resolve_boundary(job, p.get("boundary", "project"))
    if bnd is not None:
        bnd = bnd.buffer(float(p.get("boundary_buffer", 0)))
    job.progress(10, "Membaca DSM")
    cek = spasial.baca_cek(p.get("titik_cek") or "")
    try:
        xyz, tinggi, ket = spasial.dsm(data, f["file_name"], job.epsg, bnd, p.get("cell"))
    except ValueError as ex:
        raise JobError(str(ex)) from ex
    if len(xyz) < 3:
        raise JobError("DSM terlalu sedikit isinya di dalam batas proyek.")
    job.log(f"DSM {ket['resolusi_asli_m']} m, EPSG:{ket['epsg_berkas']}; surface memakai {len(xyz)} titik berjarak {ket['sel_m']} m")
    u = spasial.uji_cek(tinggi, cek) if cek else None
    job.progress(20, "Triangulasi")
    s = ket["sel_m"]
    tin = T.TIN.build(xyz, None, bnd, 3 * s)              # celah DSM tidak dijembatani
    if len(tin.tris) == 0:
        raise JobError("Tidak ada segitiga tersisa. Periksa batas proyek dan DSM.")
    name = p.get("name") or f"DSM {job.project['code']}"
    gsd = p.get("gsd_cm")
    ex = {"uav": {**ket, "gsd_cm": gsd, "orthofoto": p.get("orthofoto") or None, "uji": {k: v for k, v in (u or {}).items() if k != "titik"} or None}, "batas": bnd_txt}
    sid, st, ncons, nanom = _build_products(job, tin=tin, name=name, kind="DSM", sources=[fid], names=None, points_for_export=None, breaklines=None, boundary_txt=bnd_txt,
                                            method="DSM foto udara, titik beraturan dari raster", extra_stats=ex,
                                            kontur_min=20 * s)
    if u and u["jumlah"]:
        iv = float(p.get("contour_minor", 0.5))
        le = u["le90_m"]
        job.exec("""insert into uji_surface (surface_id, project_id, interval_m, jumlah, di_luar, rata_m, rmse_m, le90_m, maks_m, kelas, sumber, catatan, titik, oleh)
                    values (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)""",
                 (sid, job.project["id"], iv, u["jumlah"], u["di_luar"], round(u["rata_m"], 4), round(u["rmse_m"], 4), round(le, 4), round(u["maks_m"], 4),
                  "1" if le <= .5 * iv else "2" if le <= .75 * iv else "3" if le <= 1.25 * iv else "luar", "Titik cek foto udara (ICP)",
                  f"Planimetrik {u['jumlah_h']} titik: RMSEr {u['rmse_r_m']:.3f} m, CE90 {u['ce90_m']:.3f} m" if u.get("jumlah_h") else None,
                  json.dumps([{"no": q["no"], "e": q["e"], "n": q["n"], "z": q["z"], "zs": round(q["zs"], 4)} for q in u["titik"]]), job.row.get("requested_by")))
    elif cek:
        job.log("Peringatan: semua titik cek berada di luar DSM")
    t = f", RMSEz {u['rmse_m']:.3f} m dari {u['jumlah']} titik cek" if u and u["jumlah"] else ", belum ada titik cek"
    return {"surface_id": sid, "simpul": len(tin.xyz), "segitiga": len(tin.tris), "uji": (ex["uav"]["uji"]), "ringkasan": f"Surface DSM {name}: {len(tin.tris)} segitiga, luas {st['luas_2d_m2'] / 10000:.3f} ha{t}"}


# ===========================================================================
# SARINGAN LAHAN
# ===========================================================================
def _geom_layer(job: Job, layer_id, kategori=None, radius: float = 2000.0):
    """Gabungan objek satu layer dalam UTM, hanya yang berada di sekitar proyek."""
    r = job.q1("""select st_astext(st_union(st_transform(st_makevalid(f.geom), %s))) g, count(*) n from spatial_features f join spatial_layers l on l.id = f.layer_id
                 where f.layer_id = %s and (l.project_id = %s or l.project_id is null) and (%s::text is null or f.category = %s)""", (job.epsg, layer_id, job.project["id"], kategori, kategori))
    return swkt.loads(r["g"]) if r and r["g"] else None


def handle_saring_lahan(job: Job):
    p = job.params
    s, tin = load_surface(job, p["surface_id"])
    if str(s["project_id"]) != str(job.project["id"]):
        raise JobError("Surface bukan milik proyek ini.")
    area, txt = resolve_boundary(job, p.get("boundary", "project"))
    nm = {str(r["id"]): r["name"] for r in job.q("select id, name from spatial_layers where project_id = %s or project_id is null", (job.project["id"],))}
    KR, LR = [], []
    for k in p.get("kriteria") or []:
        k = dict(k)
        if k.get("jenis") == "jarak":
            if str(k.get("layer_id")) not in nm:
                raise JobError(f"Layer untuk kriteria {k.get('nama')} tidak ditemukan di proyek ini.")
            k["geom"] = _geom_layer(job, k["layer_id"], k.get("kategori"))
        KR.append(k)
    for k in p.get("larangan") or []:
        k = dict(k)
        if k.get("genangan"):
            hid = hidrologi.hitung(tin, gorong=(s["stats"] or {}).get("gorong"))
            k["geom"] = _poligon_genangan(hid)
        elif k.get("layer_id"):
            if str(k["layer_id"]) not in nm:
                raise JobError(f"Layer untuk larangan {k.get('nama')} tidak ditemukan di proyek ini.")
            k["geom"] = _geom_layer(job, k["layer_id"], k.get("kategori"))
        LR.append(k)
    if not KR:
        raise JobError("Isi paling sedikit satu kriteria.")
    job.progress(30, "Menghitung kesesuaian")
    try:
        r = spasial.saring(tin, KR, LR, area, p.get("cell"))
    except (ValueError, KeyError, TypeError) as ex:
        raise JobError(str(ex)) from ex
    t = _tf(job.epsg, 4326)
    from shapely.ops import transform as stf
    wr = {i: (n, w) for i, (_, n, w) in enumerate(spasial.KELAS, 1)} | {9: ("Dikeluarkan", "#8A929C")}
    gj = {"type": "FeatureCollection", "features": [{"type": "Feature", "properties": {"kelas": wr[i][0], "warna": wr[i][1], "luas_m2": round(g.area, 1)}, "geometry": mapping(stf(t.transform, g))} for i, g in r["poligon"] if not g.is_empty]}
    tif = job.register_file(name=f"{_safe(p.get('name') or 'saringan_lahan')}_nilai.tif", fmt="GEOTIFF", data=T.geotiff(r["nilai"], r["transform"], job.epsg, "float32"), product="saringan_raster", sources=[s["file_id"]], subdir="analisis")
    hasil = {"nama": p.get("name") or "Saringan lahan", "surface": s["name"], "area": txt, "luas_m2": round(r["luas_m2"], 1), "luas_efektif_m2": round(r["efektif_m2"], 1), "persen_efektif": round(100 * r["efektif_m2"] / r["luas_m2"], 2),
             "nilai_rata": None if r["nilai_rata"] is None else round(r["nilai_rata"], 1), "sel_m": round(r["sel_m"], 2), "kelas": [{**k, "luas_m2": round(k["luas_m2"], 1), "persen": round(k["persen"], 2)} for k in r["kelas"]],
             "kriteria": [{**k, "rata": round(k["rata"], 2), "nilai_rata": round(k["nilai_rata"], 1)} for k in r["kriteria"]], "dikeluarkan_karena": [{**k, "luas_m2": round(k["luas_m2"], 1)} for k in r["larangan"]], "raster_file_id": tif}
    aid = str(uuid.uuid4())
    job.exec("insert into analysis_runs (id, project_id, kind, params, result, result_geojson, run_by, assignment_id) values (%s,%s,'saring_lahan',%s,%s,%s,%s,%s)",
             (aid, job.project["id"], json.dumps(p), json.dumps(hasil), json.dumps(gj), job.row.get("requested_by"), job.row.get("assignment_id")))
    return {"run_id": aid, "luas_efektif_m2": hasil["luas_efektif_m2"], "ringkasan": f"{hasil['nama']}: efektif {r['efektif_m2'] / 1e4:.3f} ha dari {r['luas_m2'] / 1e4:.3f} ha ({hasil['persen_efektif']}%)"}


def _poligon_genangan(hid):
    G = list(hid.get("genangan") or [])
    from shapely.ops import unary_union
    return unary_union([g if g.is_valid else g.buffer(0) for g in G]) if G else None


def handle_baca_gambar(job: Job):
    """Paket 6.1: gambar unit dari Engineering dibaca menjadi titik, garis batas, dan teks. Hasilnya bahan pilihan di Portal, belum menjadi titik rencana."""
    from . import gambar as G
    f, data = job.read_file(job.row["input_file_ids"][0])
    r = job.q1("""select l.name, st_x(p) x, st_y(p) y from engineering_design d join ref_location l on l.id = d.location_id, lateral (select st_transform(coalesce((select st_centroid(b.geom) from blok_batas b where b.location_id = l.id and b.status = 'berlaku' limit 1), st_setsrid(st_makepoint(l.lon, l.lat), 4326)), %s) p) q where d.id = %s""", (job.epsg, job.params["gambar"]))
    try:
        g = G.baca_gambar(data)
        letak = G.periksa_letak(g, (r["x"], r["y"])) if r and r["x"] is not None else "letak blok belum tercatat, jadi posisi gambar belum diperiksa"
    except ValueError as x:
        raise JobError(f"{f['file_name']}: {x}") from x
    job.log(f"{len(g['layer'])} layer, {len(g['titik'])} titik atau lingkaran, {len(g['poligon'])} garis tertutup, {len(g['teks'])} teks; {letak}")
    return {"gambar": g, "letak": letak, "berkas": f["file_name"]}


def handle_baca_siteplan(job: Job):
    """v3.33.0: siteplan dibaca menjadi usulan boundary. Belum mengubah data blok; penyimpanannya diputuskan di Portal."""
    from . import siteplan as SP
    from pyproj import Transformer
    f, data = job.read_file(job.row["input_file_ids"][0])
    r = job.q1("""select l.name, st_x(p) x, st_y(p) y from design_version v join engineering_design d on d.id = v.design_id join ref_location l on l.id = d.location_id, lateral (select st_transform(coalesce((select st_centroid(b.geom) from blok_batas b where b.location_id = l.id and b.status = 'berlaku' limit 1), st_setsrid(st_makepoint(l.lon, l.lat), 4326)), %s) p) q where v.id = %s""", (job.epsg, job.params["siteplan"]))
    try:
        h = SP.baca_siteplan(data, job.params.get("peran"))
        P = [o["g"].centroid for o in h["petak"]]; x, y = (sorted(getattr(p, k) for p in P)[len(P) // 2] for k in ("x", "y"))
        if not (100000 < x < 900000 and 1000000 < y < 10000000):
            raise ValueError("Gambar tidak berada di koordinat UTM dalam meter. Minta gambar pada koordinat proyek, lalu ekspor ulang.")
        letak = "letak blok belum tercatat, jadi posisi gambar belum diperiksa"
        if r and r["x"] is not None:
            j = ((x - r["x"]) ** 2 + (y - r["y"]) ** 2) ** 0.5; letak = f"pusat gambar {j:.0f} m dari blok"
            if j > 5000:
                raise ValueError(f"Gambar berada {j / 1000:.1f} km dari blok {r['name']}. Periksa koordinat gambar atau blok yang dipilih.")
    except ValueError as x:
        raise JobError(f"{f['file_name']}: {x}") from x
    T = Transformer.from_crs(job.epsg, 4326, always_xy=True)
    from shapely.geometry import mapping
    from shapely.ops import transform
    for o in h["petak"]:
        g = transform(lambda x, y: tuple([round(float(v), 9) for v in a] for a in T.transform(x, y)), o.pop("g")); g = g if g.is_valid else SP._rapi(g.buffer(0)); o["geom"] = mapping(g)
    k = h["ringkas"]; job.log(f"{k['kavling']} kavling, {k['jalan']} jalan, {k['fasilitas']} fasilitas, {len(h['tanpa_batas'])} luas tanpa garis yang cocok; {letak}")
    return {**h, "letak": letak, "berkas": f["file_name"]}


def handle_baca_titik(job: Job):
    """v3.34.0: label koordinat pada layout plan Engineering dibaca menjadi usulan titik rencana. Penyimpanannya diputuskan di Portal."""
    from . import titik_gambar as TG
    from pyproj import Transformer
    B = [job.read_file(i) for i in job.row["input_file_ids"]]
    r = job.q1("""select l.name, d.unsur, st_x(p) x, st_y(p) y from design_version v join engineering_design d on d.id = v.design_id join ref_location l on l.id = d.location_id, lateral (select st_transform(coalesce((select st_centroid(b.geom) from blok_batas b where b.location_id = l.id and b.status = 'berlaku' limit 1), st_setsrid(st_makepoint(l.lon, l.lat), 4326)), %s) p) q where v.id = %s""", (job.epsg, job.params["titik"]))
    try:
        h = TG.baca_titik([(f["file_name"], d) for f, d in B], r and r["unsur"]); P = h["titik"] or h["simbol"]; x, y = (sorted(t[k] for t in P)[len(P) // 2] for k in ("e", "n")); letak = "letak blok belum tercatat, jadi posisi gambar belum diperiksa"
        if r and r["x"] is not None:
            j = ((x - r["x"]) ** 2 + (y - r["y"]) ** 2) ** 0.5; letak = f"pusat titik {j:.0f} m dari blok"
            if j > 5000:
                raise ValueError(f"Titik berada {j / 1000:.1f} km dari blok {r['name']}. Periksa koordinat gambar atau blok yang dipilih.")
    except ValueError as x:
        raise JobError(str(x)) from x
    T = Transformer.from_crs(job.epsg, 4326, always_xy=True)
    for t in h["titik"] + h["simbol"]:
        t["lon"], t["lat"] = (round(v, 8) for v in T.transform(t["e"], t["n"]))
    k = h["ringkas"]; job.log(f"{k['titik']} titik dari {len(B)} gambar, {k['simbol']} simbol tanpa label, {k['elevasi_rencana']} elevasi rencana; {letak}")
    return {**h, "letak": letak}


def handle_rantai_olah(job: Job):
    """v3.42.0: jalur otomatis dari data tiba sampai permukaan."""
    from . import rantai
    return rantai.jalan(job)


HANDLERS = {"rantai_olah": handle_rantai_olah, "parameter_lahan": handle_parameter_lahan, "baca_titik": handle_baca_titik, "baca_siteplan": handle_baca_siteplan, "serah_lahan": handle_serah_lahan, "volume_tanah": handle_volume_tanah, "baca_gambar": handle_baca_gambar, "uav": handle_uav, "saring_lahan": handle_saring_lahan, "qfield_package": handle_qfield_package, "qfield_import": handle_qfield_import, "ingest": handle_ingest, "layer_import": handle_layer_import, "transform": handle_transform, "terrain": handle_terrain,
            "surface_compare": handle_surface_compare, "civil3d_export": handle_civil3d_export, "civil3d_import": handle_civil3d_import}
