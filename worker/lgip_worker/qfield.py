"""Jalur QField–GeoPackage (v0.3.0).

Paket keluar (qfield_package)
    ZIP berisi lgip_lapangan.qgs (proyek QGIS siap QField, formulir & simbologi)
    + lgip_lapangan.gpkg (layer ukur kosong + referensi read-only) + BACA_SAYA.txt.
    Dibuka di QField: Buka proyek › Impor proyek dari ZIP.

Impor balik (qfield_import)
    QField › proyek › "Kirim folder terkompresi" menghasilkan ZIP (gpkg + foto DCIM).
    Diunggah lewat Field App / Portal → otomatis menjadi job ini → titik RAW, fitur garis/area,
    foto, instrumen & tanggal ukur, dengan lineage ke paket asalnya.

Skema layer DI SINI harus sama dengan templat .qgs (dibangun tools/build_qfield_template.py).
"""
from __future__ import annotations

import io
import json
import math
import os
import re
import tempfile
import uuid
import zipfile
from datetime import datetime, timezone

import numpy as np
import pandas as pd

from .core import Job, JobError

PKG_NAME = "lgip_lapangan"
TEMPLATE_DIR = os.path.join(os.path.dirname(__file__), "templates")
SUPPORTED_EPSG = (*range(32646, 32653), *range(32747, 32755))   # seluruh zona UTM Indonesia

# nama layer → (tipe geometri, kolom)
LAYERS = {
    "titik_survey": ("Point Z", {"uuid": str, "no_titik": str, "kode": str, "deskripsi": str, "alat": str, "metode": str,
                                 "akurasi_h": float, "akurasi_v": float, "tinggi_antena": float, "surveyor": str,
                                 "waktu": "datetime", "foto": str, "catatan": str}),
    "garis_survey": ("LineString Z", {"uuid": str, "kode": str, "deskripsi": str, "alat": str, "surveyor": str,
                                      "waktu": "datetime", "catatan": str}),
    "area_survey": ("Polygon Z", {"uuid": str, "kode": str, "deskripsi": str, "surveyor": str, "waktu": "datetime",
                                  "foto": str, "catatan": str}),
    "titik_kontrol": ("Point Z", {"no_titik": str, "kode": str, "deskripsi": str, "e": float, "n": float, "z": float,
                                  "sumber": str}),
    "batas_proyek": ("MultiPolygon", {"kode_proyek": str, "nama": str}),
    "area_penugasan": ("MultiPolygon", {"judul": str, "pic": str, "tenggat": str}),
}
TABLES = {
    "kamus_kode": {"kode": str, "label": str, "kelas": str, "geometri": str},
    "alat": {"kode": str, "label": str, "jenis": str, "status_kalibrasi": str},
    "lgip_paket": {"kunci": str, "nilai": str},
}


def _empty(cols: dict) -> dict:
    out = {}
    for k, t in cols.items():
        out[k] = pd.Series([], dtype="datetime64[ns, UTC]" if t == "datetime" else ("float64" if t is float else "object"))
    return out


def write_gpkg(path: str, epsg: int, data: dict[str, list[dict]], tables: dict[str, list[dict]]):
    """data: layer → list of {'geometry': shapely, field: value}; layer tanpa data ditulis kosong (skema tetap)."""
    import geopandas as gpd
    import pyogrio
    for name, (gtype, cols) in LAYERS.items():
        rows = data.get(name) or []
        if rows:
            df = pd.DataFrame([{k: r.get(k) for k in cols} for r in rows])
            for k, t in cols.items():
                if t == "datetime":
                    df[k] = pd.to_datetime(df[k], utc=True)
                elif t is float:
                    df[k] = pd.to_numeric(df[k])
            g = gpd.GeoDataFrame(df, geometry=[r["geometry"] for r in rows], crs=f"EPSG:{epsg}")
        else:
            g = gpd.GeoDataFrame(_empty(cols), geometry=gpd.GeoSeries([], crs=f"EPSG:{epsg}"))
        pyogrio.write_dataframe(g, path, layer=name, driver="GPKG", geometry_type=gtype, promote_to_multi=False)
    for name, cols in TABLES.items():
        rows = tables.get(name) or []
        df = pd.DataFrame([{k: r.get(k) for k in cols} for r in rows]) if rows else pd.DataFrame(_empty(cols))
        pyogrio.write_dataframe(df, path, layer=name, driver="GPKG")


def project_qgs(epsg: int, extent: tuple[float, float, float, float], title: str) -> bytes:
    """Templat proyek per zona UTM; extent & judul diisi per paket."""
    fp = os.path.join(TEMPLATE_DIR, f"qfield_{epsg}.qgs")
    if os.path.exists(fp):
        x = open(fp, encoding="utf-8").read()
    elif epsg in SUPPORTED_EPSG:
        x = _zona_lain(epsg)
    else:
        raise JobError(f"Zona EPSG:{epsg} di luar zona UTM Indonesia")
    xmin, ymin, xmax, ymax = extent
    for k, v in (("__XMIN__", xmin), ("__YMIN__", ymin), ("__XMAX__", xmax), ("__YMAX__", ymax)):
        x = x.replace(k, f"{v:.3f}")
    x = x.replace("__TITLE__", _xml(title))
    return x.encode("utf-8")


def _zona_lain(epsg: int) -> str:
    """Zona tanpa templat sendiri: templat 48S/48N dengan blok sistem koordinat diganti (hanya blok itu yang berbeda antar zona)."""
    from pyproj import CRS
    dasar, geser = (32748, 29550) if epsg > 32700 else (32648, 29516)   # geser: nomor internal QGIS
    x, c = open(os.path.join(TEMPLATE_DIR, f"qfield_{dasar}.qgs"), encoding="utf-8").read(), CRS.from_epsg(epsg)
    lama, baru = f"{dasar % 100}{'S' if dasar > 32700 else 'N'}", f"{epsg % 100}{'S' if epsg > 32700 else 'N'}"
    x = re.sub(r"<wkt>PROJCRS\[\"WGS 84 / UTM zone " + lama + r".*?</wkt>", lambda _: "<wkt>" + c.to_wkt() + "</wkt>", x, flags=re.S)
    x = x.replace(f"+zone={dasar % 100} ", f"+zone={epsg % 100} ").replace(f"<srsid>{dasar - geser}</srsid>", f"<srsid>{epsg - geser}</srsid>")
    return x.replace(str(dasar), str(epsg)).replace(f"UTM zone {lama}", f"UTM zone {baru}")


def _xml(s: str) -> str:
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")


# ---------------------------------------------------------------------------
# PAKET KELUAR
# ---------------------------------------------------------------------------
def handle_qfield_package(job: Job):
    from shapely import wkt as swkt
    p = job.params
    epsg = job.epsg
    if epsg not in SUPPORTED_EPSG:
        raise JobError(f"Zona EPSG:{epsg} belum didukung paket QField")
    proj = job.project
    pkg_id = str(uuid.uuid4())
    data: dict[str, list] = {}
    bnd = proj.get("boundary_utm")
    if bnd:
        data["batas_proyek"] = [{"geometry": swkt.loads(bnd), "kode_proyek": proj["code"], "nama": proj["name"]}]
    asg = None
    if p.get("assignment_id"):
        asg = job.q1("""select a.*, st_astext(st_transform(a.area, %s)) area_utm, pf.full_name pic
                        from assignments a left join profiles pf on pf.id = a.assigned_to where a.id = %s and a.project_id = %s""",
                     (epsg, p["assignment_id"], proj["id"]))
        if not asg:
            raise JobError("Penugasan tidak ditemukan pada proyek ini")
        if asg["area_utm"]:
            data["area_penugasan"] = [{"geometry": swkt.loads(asg["area_utm"]), "judul": asg["title"], "pic": asg["pic"],
                                       "tenggat": str(asg["due_date"])}]
    # titik kontrol: BM / CP dari data validated/approved (untuk pengikatan & stake-out)
    from shapely.geometry import Point
    ctl = job.q("""select distinct on (point_no) point_no, code, description, easting, northing, elevation, stage
                   from survey_points where project_id = %s and stage in ('validated','approved')
                     and code_base(code) in ('bm','tbm','cp','gcp','pbk') and easting is not null
                   order by point_no, stage desc""", (proj["id"],))
    data["titik_kontrol"] = [{"geometry": Point(r["easting"], r["northing"], r["elevation"] or 0), "no_titik": r["point_no"],
                              "kode": r["code"], "deskripsi": r["description"], "e": r["easting"], "n": r["northing"],
                              "z": r["elevation"], "sumber": r["stage"]} for r in ctl]
    codes = job.q("select code, description, feature_class, geom_type from survey_code_dictionary where active order by sort, code")
    eq = job.q("""select e.code, e.brand_model, e.kind, equipment_cal_status(e.id) st, k.valid_until
                  from equipment e left join lateral (select max(valid_until) valid_until from equipment_calibrations c
                                                      where c.equipment_id = e.id) k on true
                  where e.region_id = %s and equipment_usable(e.id) order by e.code""", (proj["region_id"],))
    tables = {
        "kamus_kode": [{"kode": c["code"], "label": f"{c['code']} — {c['description']}", "kelas": c["feature_class"],
                        "geometri": c["geom_type"]} for c in codes],
        "alat": [{"kode": e["code"], "label": f"{e['code']} — {e['brand_model'] or e['kind']}"
                  + (f" (kalibrasi s/d {e['valid_until']:%d-%m-%Y})" if e["valid_until"] else ""),
                  "jenis": e["kind"], "status_kalibrasi": e["st"]} for e in eq],
        "lgip_paket": [{"kunci": k, "nilai": str(v)} for k, v in {
            "package_id": pkg_id, "project_id": proj["id"], "project_code": proj["code"], "epsg": epsg,
            "assignment_id": p.get("assignment_id") or "", "generated_at": datetime.now(timezone.utc).isoformat(),
            "lgip_version": "0.3.0", "crs_vertical": proj["crs_vertical"]}.items()],
    }
    # extent: area penugasan → batas proyek → titik kontrol
    from shapely.geometry import MultiPoint
    # extent fokus: area penugasan → (bila tidak ada) batas proyek → titik kontrol
    geoms = next(([r["geometry"] for r in data[k]] for k in ("area_penugasan", "batas_proyek", "titik_kontrol") if data.get(k)), [])
    if not geoms and p.get("assignment_id"):   # v0.4.8: lokasi baku / check-in job, radius 400 m
        c = job.q1("select st_x(g) x, st_y(g) y from (select st_transform(qfield_center(%s), %s) g) t where g is not null", (p["assignment_id"], epsg))
        if c:
            geoms = [Point(c["x"], c["y"]).buffer(400)]
    if not geoms:
        raise JobError("Proyek belum punya batas / area penugasan / titik kontrol untuk menentukan area peta")
    from shapely.ops import unary_union
    b = unary_union([g if g.geom_type != "Point" else g.buffer(50) for g in geoms]).bounds
    pad = max(b[2] - b[0], b[3] - b[1]) * 0.1 + 20
    extent = (b[0] - pad, b[1] - pad, b[2] + pad, b[3] + pad)
    with tempfile.TemporaryDirectory() as td:
        gp = os.path.join(td, f"{PKG_NAME}.gpkg")
        write_gpkg(gp, epsg, data, tables)
        gpkg = open(gp, "rb").read()
    title = f"{proj['code']} — {asg['title'] if asg else proj['name']}"
    qgs = project_qgs(epsg, extent, title)
    readme = f"""PAKET QFIELD — LGIP v0.3.0
Proyek   : {proj['code']} {proj['name']}
Penugasan: {asg['title'] if asg else '(seluruh proyek)'}
CRS      : EPSG:{epsg} ({proj['crs_horizontal']}), tinggi {proj['crs_vertical']}
Paket ID : {pkg_id}

1. Di HP: QField › Buka proyek › Impor proyek dari ZIP › pilih berkas ini.
2. Ukur: layer "titik_survey" (titik), "garis_survey" (jalan, saluran, pagar), "area_survey".
   Kode & alat dipilih dari daftar; akurasi GNSS terisi otomatis. Hanya alat yang laik kalibrasi tampil.
3. Selesai: proyek › ⋮ › Kirim folder terkompresi (ZIP) › simpan / bagikan,
   lalu unggah di LGIP Field › Tugas › "Kirim hasil QField". Data masuk otomatis sebagai RAW.
Layer titik_kontrol (BM/CP tervalidasi), batas_proyek dan area_penugasan hanya-baca.
"""
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr(f"{PKG_NAME}.qgs", qgs)
        z.writestr(f"{PKG_NAME}.gpkg", gpkg)
        z.writestr("BACA_SAYA.txt", readme)
        z.writestr("DCIM/", b"")
    safe = re.sub(r"[^\w\-]+", "_", f"QField_{(asg.get('job_code') if asg else None) or proj['code']}")[:80]
    fid = job.register_file(name=f"{safe}.zip", fmt="ZIP", data=buf.getvalue(), product="qfield_package", sources=[],
                            bucket="deliverables", subdir="qfield", extra_meta={"package_id": pkg_id,
                            "assignment_id": p.get("assignment_id"), "epsg": epsg})
    job.exec("insert into qfield_packages (id, project_id, assignment_id, file_id, epsg, layers, created_by) values (%s,%s,%s,%s,%s,%s,%s)",
             (pkg_id, proj["id"], p.get("assignment_id"), fid, epsg,
              json.dumps({k: len(v) for k, v in data.items()} | {"kamus_kode": len(codes), "alat": len(eq)}), job.row.get("requested_by")))
    return {"package_id": pkg_id, "file_id": fid, "titik_kontrol": len(ctl), "kode": len(codes), "alat_laik": len(eq),
            "ringkasan": f"Paket QField {title}: {len(ctl)} titik kontrol, {len(codes)} kode, {len(eq)} alat laik pakai"}


# ---------------------------------------------------------------------------
# IMPOR BALIK
# ---------------------------------------------------------------------------
def _read_layer(gp: str, name: str):
    import geopandas as gpd
    import pyogrio
    names = [l[0] for l in pyogrio.list_layers(gp)]
    if name not in names:
        return None
    return gpd.read_file(gp, layer=name) if pyogrio.read_info(gp, layer=name).get("geometry_type") else pd.DataFrame(
        pyogrio.read_dataframe(gp, layer=name, read_geometry=False))


def handle_qfield_import(job: Job):
    fid = job.row["input_file_ids"][0]
    f, data = job.read_file(fid)
    photos: dict[str, bytes] = {}
    with tempfile.TemporaryDirectory() as td:
        gp = os.path.join(td, f"{PKG_NAME}.gpkg")
        if f["format"] == "ZIP":
            with zipfile.ZipFile(io.BytesIO(data)) as z:
                names = z.namelist()
                gpk = [n for n in names if n.lower().endswith(".gpkg") and not n.startswith("__MACOSX")]
                if not gpk:
                    raise JobError("ZIP tidak berisi GeoPackage (.gpkg)")
                pick = next((n for n in gpk if os.path.basename(n) == f"{PKG_NAME}.gpkg"), gpk[0])
                open(gp, "wb").write(z.read(pick))
                root = os.path.dirname(pick)
                for n in names:
                    if re.search(r"\.(jpe?g|png|heic)$", n, re.I):
                        rel = n[len(root) + 1:] if root and n.startswith(root + "/") else n
                        photos[rel] = z.read(n)
        elif f["format"] == "GPKG":
            open(gp, "wb").write(data)
        else:
            raise JobError("Impor QField menerima GeoPackage (.gpkg) atau ZIP folder proyek QField")
        meta = _read_layer(gp, "lgip_paket")
        meta = dict(zip(meta["kunci"], meta["nilai"])) if meta is not None and len(meta) else {}
        if meta.get("project_id") and meta["project_id"] != str(job.project["id"]):
            raise JobError(f"Paket milik proyek {meta.get('project_code')} — unggah ke proyek tersebut")
        epsg = int(meta.get("epsg") or job.epsg)
        if epsg != job.epsg:
            raise JobError(f"EPSG paket {epsg} berbeda dengan proyek {job.epsg}")
        pts = _read_layer(gp, "titik_survey")
        lines = _read_layer(gp, "garis_survey")
        polys = _read_layer(gp, "area_survey")
    pkg_id = meta.get("package_id") or (job.params.get("package_id") or None)
    known = pkg_id and job.q1("select 1 from qfield_packages where id=%s", (pkg_id,))
    # foto → bucket field-photos
    photo_map = {}
    for rel, b in photos.items():
        path = f"{job.project['id']}/qfield/{fid}/{re.sub(r'[^\w.\-/]+', '_', rel)}"
        job.store.upload("field-photos", path, b, "image/jpeg")
        photo_map[rel] = path
        photo_map[os.path.basename(rel)] = path
    # titik
    new = skipped = 0
    rows, alat, waktu = [], set(), []
    existing = {r["ext_id"] for r in job.q("select ext_id from survey_points where project_id=%s and ext_id is not null", (job.project["id"],))}
    acc = []
    if pts is not None and len(pts):
        for _, r in pts.iterrows():
            g = r.geometry
            if g is None or g.is_empty:
                continue
            ext = str(r.get("uuid") or "") or None
            if ext and ext in existing:
                skipped += 1
                continue
            z = g.z if g.has_z and not (isinstance(g.z, float) and math.isnan(g.z)) else None
            desc = " ".join(str(x) for x in (r.get("kode"), r.get("deskripsi")) if x is not None and str(x) not in ("", "nan", "None"))
            rows.append((r.get("no_titik") or None, g.x, g.y, z, r.get("kode"), desc or None, ext))
            if r.get("alat") and str(r.get("alat")) != "nan":
                alat.add(str(r["alat"]))
            if pd.notna(r.get("waktu")):
                t = pd.Timestamp(r["waktu"])
                waktu.append(t.tz_localize("Asia/Jakarta") if t.tzinfo is None else t)   # QField menyimpan waktu lokal HP
            if pd.notna(r.get("akurasi_h")):
                acc.append(float(r["akurasi_h"]))
        with job.conn.cursor() as c:
            with c.copy("copy survey_points (project_id, file_id, stage, point_no, easting, northing, elevation, code, description, ext_id) from stdin") as cp:
                for no, e, n, z, code, desc, ext in rows:
                    cp.write_row((job.project["id"], fid, "raw", None if no in (None, "nan") else str(no), e, n, z,
                                  (str(code).lower() if code and str(code) != "nan" else None), desc, ext))
        new = len(rows)
    # garis & area → layer spasial
    from pyproj import Transformer
    from shapely.ops import transform as shp_transform
    tf = Transformer.from_crs(f"EPSG:{epsg}", "EPSG:4326", always_xy=True)
    feats = []
    seen = {r["u"] for r in job.q("""select f.attrs->>'uuid' u from spatial_features f join spatial_layers l on l.id = f.layer_id
                                      where l.project_id = %s and f.attrs ? 'uuid'""", (job.project["id"],))}
    feat_skipped = 0
    for df, kind in ((lines, "garis"), (polys, "area")):
        if df is None:
            continue
        for _, r in df.iterrows():
            if r.geometry is None or r.geometry.is_empty:
                continue
            if r.get("uuid") and str(r["uuid"]) in seen:
                feat_skipped += 1
                continue
            g = shp_transform(lambda x, y, z=None: (*tf.transform(x, y), z) if z is not None else tf.transform(x, y), r.geometry)
            attrs = {k: (None if pd.isna(v) else (v.isoformat() if hasattr(v, "isoformat") else v))
                     for k, v in r.drop(labels="geometry").items()}
            if attrs.get("foto"):
                attrs["foto_storage"] = photo_map.get(attrs["foto"]) or photo_map.get(os.path.basename(str(attrs["foto"])))
            feats.append((kind, str(r.get("kode") or kind), g, attrs))
    layer_id = None
    if feats:
        layer_id = str(uuid.uuid4())
        job.exec("""insert into spatial_layers (id, project_id, region_id, name, category, source_file_id, source_crs, feature_count, attr_fields, created_by, stage)
                    values (%s,%s,%s,%s,'batas_ukur',%s,%s,%s,%s,%s,'raw')""",
                 (layer_id, job.project["id"], job.project["region_id"], f"QField — {f['file_name']}", fid, f"EPSG:{epsg}", len(feats),
                  ["uuid", "kode", "deskripsi", "surveyor", "waktu", "catatan"], job.row.get("requested_by")))
        with job.conn.cursor() as c:
            for kind, name, g, attrs in feats:
                c.execute("insert into spatial_features (layer_id, name, category, attrs, geom) values (%s,%s,%s,%s, st_geomfromewkt(%s))",
                          (layer_id, name, kind, json.dumps(attrs, default=str), f"SRID=4326;{g.wkt}"))
    # foto titik
    photo_pts = []
    if pts is not None and "foto" in pts:
        for _, r in pts.iterrows():
            if r.get("foto") and str(r["foto"]) != "nan":
                photo_pts.append({"uuid": r.get("uuid"), "no_titik": r.get("no_titik"),
                                  "path": photo_map.get(str(r["foto"])) or photo_map.get(os.path.basename(str(r["foto"])))})
    # instrumen & tanggal ukur → berkas (dipakai QA/QC Q12)
    eq_id = None
    if len(alat) == 1:
        e = job.q1("select id from equipment where code=%s", (next(iter(alat)),))
        eq_id = e["id"] if e else None
    sdate = min(waktu).tz_convert("Asia/Jakarta").date() if waktu else None
    qmeta = {"qfield": {"package_id": pkg_id, "paket_terdaftar": bool(known), "titik_baru": new, "titik_dilewati": skipped,
                        "garis_area": len(feats), "garis_area_dilewati": feat_skipped, "foto": len(photos), "alat": sorted(alat), "foto_titik": photo_pts[:500],
                        "akurasi_h_rata_m": float(np.mean(acc)) if acc else None, "akurasi_h_maks_m": float(np.max(acc)) if acc else None}}
    job.exec("""update survey_files set equipment_id = coalesce(equipment_id, %s), survey_date = coalesce(survey_date, %s),
                  instrument = coalesce(nullif(instrument,''), %s), column_order = coalesce(nullif(column_order,''), 'QField GPKG'),
                  crs_horizontal = coalesce(nullif(crs_horizontal,''), %s), crs_vertical = coalesce(nullif(crs_vertical,''), %s),
                  metadata = metadata || %s where id = %s""",
             (eq_id, sdate, ", ".join(sorted(alat)) or "QField", job.project["crs_horizontal"],
              meta.get("crs_vertical") or job.project["crs_vertical"], json.dumps(qmeta, default=str), fid))
    job.exec("""insert into qfield_imports (package_id, project_id, file_id, job_id, points_new, points_skipped, lines, polygons, photos, layer_id)
                values (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)""",
             (pkg_id if known else None, job.project["id"], fid, job.id, new, skipped,
              sum(1 for k, *_ in feats if k == "garis"), sum(1 for k, *_ in feats if k == "area"), len(photos), layer_id))
    # QA/QC otomatis supaya hasil langsung terlihat di Portal & Command Center
    qrun = None
    if new:
        qrun = job.q1("select run_qaqc_system(%s) id", (fid,))["id"]
    return {"titik_baru": new, "titik_dilewati_duplikat": skipped, "garis_area": len(feats), "foto": len(photos),
            "alat": sorted(alat), "tanggal_ukur": str(sdate) if sdate else None, "qaqc_run": str(qrun) if qrun else None,
            "ringkasan": f"QField: {new} titik baru ({skipped} sudah ada), {len(feats)} garis/area, {len(photos)} foto"
                         + (f"; alat {', '.join(sorted(alat))}" if alat else "")}
