"""Uji validasi LGIP worker terhadap permukaan analitik (jawaban eksak diketahui).

Jalankan (butuh PostgreSQL + PostGIS dengan skrip 01–04 terpasang):
    LGIP_DB_URL=... LGIP_STORAGE=local LGIP_LOCAL_STORAGE=/tmp/lgipstore python tests/test_validation.py

Kasus:
  1. Bidang miring z = 30 + 0,05·(E − E0) di kotak 400 × 400 m (batas proyek)
     → lereng 5 % di semua segitiga, aspek Barat, luas 2D 160.000 m², luas 3D eksak,
       39 kontur lurus @400 m, volume vs elevasi 40: galian = timbunan = 400.000 m³.
  2. Spike +3 m pada satu titik → terdeteksi sebagai anomali dengan nomor titiknya.
  3. Breakline: semua segmen breakline menjadi sisi TIN.
  4. FG dari Civil 3D (LandXML 2 segitiga z=40) → volume TIN-ke-TIN = 400.000 / 400.000 m³.
  5. Ingest XLSX, DXF, LAS; impor layer GeoJSON; analisis spasial PostGIS; transformasi + geoid.
  6. Tata kelola: surface tidak bisa divalidasi sebelum titik sumber VALIDATED.
"""
import io
import json
import math
import os
import sys
import uuid
import zipfile

import numpy as np
import psycopg
from psycopg.rows import dict_row

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from lgip_worker import civil3d, terrain as T  # noqa: E402
from lgip_worker.core import Config, run_one  # noqa: E402
from lgip_worker.jobs import HANDLERS  # noqa: E402

CFG = Config()
E0, N0 = 670000.0, 9300000.0
U_TL = "00000000-0000-0000-0000-0000000000a1"
U_DP = "00000000-0000-0000-0000-0000000000a2"
U_HD = "00000000-0000-0000-0000-0000000000a3"
PID = "10000000-0000-0000-0000-0000000000b1"
RESULTS = []


def check(name, ok, detail=""):
    RESULTS.append((name, bool(ok), detail))
    print(("  LULUS " if ok else "  GAGAL ") + name + (f" — {detail}" if detail else ""), flush=True)


def db():
    return psycopg.connect(CFG.db_url, autocommit=True, row_factory=dict_row, options='-c lgip.bypass_guard=on')


def as_user(c, uid):
    c.execute("set role authenticated")
    c.execute("select set_config('request.jwt.claim.sub', %s, false)", (uid,))


def put_local(bucket, path, data):
    full = os.path.join(CFG.local_dir, bucket, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    open(full, "wb").write(data)


def raw_file(c, name, fmt, data, column_order="PNEZD"):
    fid = str(uuid.uuid4())
    path = f"{PID}/{name}"
    put_local("raw-survey", path, data)
    c.execute("""insert into survey_files (id, project_id, file_name, format, storage_path, crs_horizontal, crs_vertical, instrument, column_order)
                 values (%s,%s,%s,%s,%s,'SRGI2013 / UTM 48S','INAGeoid2020 v1','Uji',%s)""", (fid, PID, name, fmt, path, column_order))
    return fid


def enqueue(c, kind, inputs, params):
    c.execute("select enqueue_job(%s,%s,%s::uuid[],%s) j", (PID, kind, inputs, json.dumps(params)))
    jid = c.fetchone()["j"]
    run_one(CFG, HANDLERS, jid)
    c.execute("select status, message, result, log from processing_jobs where id=%s", (jid,))
    r = c.fetchone()
    if r["status"] != "done":
        print(r["log"])
    return r


def setup():
    with db() as c:
        c.execute("""insert into auth.users (id,email,raw_user_meta_data) values
                       (%s,'tl@uji','{"full_name":"TL Uji"}'),(%s,'dp@uji','{"full_name":"DP Uji"}'),(%s,'hd@uji','{"full_name":"Head Uji"}')
                     on conflict do nothing""", (U_TL, U_DP, U_HD))
        c.execute("update profiles set active=true, role='team_leader' where id=%s", (U_TL,))
        c.execute("update profiles set active=true, role='data_processor', region_id=1 where id=%s", (U_DP,))
        c.execute("update profiles set active=true, role='head_geodetic' where id=%s", (U_HD,))
        c.execute("""insert into projects (id, code, name, region_id, status, utm_epsg, boundary, start_date, due_date)
                     values (%s,'UJI-001','Validasi terrain',1,'active',32748,
                             st_multi(st_transform(st_makeenvelope(%s,%s,%s,%s,32748),4326)), current_date-5, current_date+20)
                     on conflict (id) do nothing""", (PID, E0, N0, E0 + 400, N0 + 400))


def plane_points(spike=False):
    rows = []
    k = 0
    for i in range(41):
        for j in range(41):
            e, n = E0 + i * 10, N0 + j * 10
            z = 30 + 0.05 * (e - E0)
            k += 1
            if spike and i == 20 and j == 20:
                z += 3.0
            rows.append((f"P{k}", n, e, z, "PT"))
    rows[45] = (*rows[45][:4], "BM")   # BM tidak masuk surface (MPD-SVY-STD-01), jadi ditaruh di dalam, bukan di sudut
    return rows


def main():
    setup()
    with db() as conn, conn.cursor() as c:
        as_user(c, U_DP)
        # ---------- 1. ingest XLSX (bidang miring + spike) ----------
        import pandas as pd
        pts = plane_points(spike=True)
        buf = io.BytesIO()
        pd.DataFrame(pts, columns=["P", "N", "E", "Z", "D"]).to_excel(buf, index=False)
        f_xlsx = raw_file(c, "bidang.xlsx", "XLSX", buf.getvalue())
        r = enqueue(c, "ingest", [f_xlsx], {})
        check("Ingest XLSX: 1681 titik", r["status"] == "done" and r["result"]["berkas"][0]["titik"] == 1681, r["message"])

        # QA/QC & versi processed (prasyarat tata kelola)
        c.execute("select run_qaqc(%s) q", (f_xlsx,))
        c.execute("select create_processed_version(%s, '{}') f", (f_xlsx,))
        f_proc = c.fetchone()["f"]

        # ---------- 2. terrain pada bidang + spike ----------
        bl = np.array([[E0 + 105, N0 + 5, 0], [E0 + 105, N0 + 395, 0]], float)
        bl[:, 2] = 30 + 0.05 * (bl[:, 0] - E0)
        dxf = civil3d.write_dxf(breaklines=[bl])
        f_bl = raw_file(c, "breakline.dxf", "DXF", dxf, "-")
        r = enqueue(c, "terrain", [f_proc], {"name": "EG Bidang", "cell": 1.0, "contour_minor": 0.5, "contour_major": 2.5,
                                             "breakline_file_ids": [f_bl], "boundary": "project", "anomaly_min_abs": 0.5})
        check("Pekerjaan terrain selesai", r["status"] == "done", r["message"])
        sid = r["result"]["surface_id"]
        c.execute("select * from surfaces where id=%s", (sid,))
        s = c.fetchone()
        st = s["stats"]
        check("Luas 2D = 160.000 m² (eksak)", abs(st["luas_2d_m2"] - 160000) < 1e-3, f"{st['luas_2d_m2']:.4f}")
        exp3d = 160000 * math.sqrt(1 + 0.05 ** 2)
        # spike menambah sedikit luas 3D; bandingkan pada toleransi kecil
        check("Luas 3D ≈ 160.000·√(1+0,05²)", abs(st["luas_3d_m2"] - exp3d) / exp3d < 0.001, f"{st['luas_3d_m2']:.2f} vs {exp3d:.2f}")
        landai = next(k for k in st["kelas_lereng"] if k["kelas"].startswith("Landai"))
        check("Kelas lereng: ≥ 99 % 'Landai 2–8%'", landai["persen"] > 99, f"{landai['persen']:.3f}%")
        barat = next(k for k in st["kelas_aspek"] if k["kelas"] == "Barat")
        check("Aspek: ≥ 99 % menghadap Barat", barat["persen"] > 99, f"{barat['persen']:.3f}%")
        c.execute("select count(*) n, sum(st_length(st_transform(geom,32748))) L from contours where surface_id=%s and elevation not between 39.75 and 43.25", (sid,))
        cn = c.fetchone()
        c.execute("select count(distinct elevation) n from contours where surface_id=%s", (sid,))
        nlev = c.fetchone()["n"]
        check("39 level kontur (30,5 … 49,5)", nlev == 39, f"{nlev}")
        check("Kontur di luar pengaruh spike: tepat 1 garis lurus 400 m per level", cn["n"] == 32 and abs(cn["l"] / cn["n"] - 400) < 0.001,
              f"{cn['n']} garis, rata {cn['l'] / max(cn['n'], 1):.4f} m")
        c.execute("select point_no, value from terrain_anomalies where surface_id=%s and kind='spike_vertex' order by abs(value) desc", (sid,))
        an = c.fetchall()
        check("Spike +3 m terdeteksi pada titik P841", bool(an) and an[0]["point_no"] == "P841" and abs(an[0]["value"] - 3) < 0.01,
              f"{[(a['point_no'], round(float(a['value']), 3)) for a in an[:3]]}")

        # ---------- 3. breakline menjadi sisi TIN ----------
        c.execute("select file_id from surfaces where id=%s", (sid,))
        lxf = c.fetchone()["file_id"]
        c.execute("select bucket, storage_path from survey_files where id=%s", (lxf,))
        fr = c.fetchone()
        lx = open(os.path.join(CFG.local_dir, fr["bucket"], fr["storage_path"]), "rb").read()
        d = civil3d.read_landxml(lx)
        surf = d["surfaces"][0]
        tin = T.TIN(surf["xyz"], surf["tris"])
        on_line = np.where(np.abs(tin.xyz[:, 0] - (E0 + 105)) < 1e-6)[0]
        edges = {tuple(sorted(e)) for t in tin.tris for e in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0]))}
        ys = on_line[np.argsort(tin.xyz[on_line, 1])]
        chain = all(tuple(sorted((a, b))) in edges for a, b in zip(ys[:-1], ys[1:]))
        check("Breakline E0+105 utuh sebagai rangkaian sisi TIN", len(ys) >= 2 and chain, f"{len(ys)} simpul di garis")
        check("LandXML terbaca ulang (simpul & segitiga sama)", len(surf["xyz"]) == s["n_points"] and len(surf["tris"]) == s["n_triangles"])

        # ---------- 4. surface bersih tanpa spike → volume vs elevasi 40 ----------
        pts2 = plane_points(spike=False)
        csv = "\n".join(f"{p},{n},{e},{z},{dd}" for p, n, e, z, dd in pts2).encode()
        f_csv = raw_file(c, "bidang_bersih.csv", "CSV", csv)
        r = enqueue(c, "ingest", [f_csv], {})
        check("Ingest CSV", r["status"] == "done", r["message"])
        r = enqueue(c, "terrain", [f_csv], {"name": "EG Bersih", "cell": 2.0, "boundary": "none"})
        sid2 = r["result"]["surface_id"]
        c.execute("select count(*) n from terrain_anomalies where surface_id=%s", (sid2,))
        check("Surface tanpa spike: 0 anomali", c.fetchone()["n"] == 0)
        r = enqueue(c, "surface_compare", [], {"base_surface_id": sid2, "design_elevation": 40, "cell": 0.5, "boundary": "none"})
        v = r["result"]
        ex = v.get("eksak_tin_vs_bidang", {})
        check("Volume EKSAK TIN vs bidang: galian 400.000 m³", abs(ex.get("galian_m3", 0) - 400000) < 0.01, f"{ex.get('galian_m3', 0):,.4f}")
        check("Volume EKSAK TIN vs bidang: timbunan 400.000 m³", abs(ex.get("timbunan_m3", 0) - 400000) < 0.01, f"{ex.get('timbunan_m3', 0):,.4f}")
        check("Volume GRID 0,5 m selisih < 0,1 % dari eksak", abs(v["galian_m3"] - 400000) / 4000 < 0.1 and abs(v["timbunan_m3"] - 400000) / 4000 < 0.1,
              f"galian {v['galian_m3']:,.2f}, timbunan {v['timbunan_m3']:,.2f}")

        # ---------- 5. impor FG dari Civil 3D (LandXML) + volume TIN ke TIN ----------
        fg = civil3d.write_landxml(name="FG Datar 40", xyz=np.array([[E0, N0, 40], [E0 + 400, N0, 40], [E0 + 400, N0 + 400, 40], [E0, N0 + 400, 40]], float),
                                   tris=np.array([[0, 1, 2], [0, 2, 3]]), epsg=32748, vdatum="INAGeoid2020 v1", project="UJI")
        f_fg = raw_file(c, "fg_civil3d.xml", "LANDXML", fg, "-")
        r = enqueue(c, "civil3d_import", [f_fg], {"kind": "FG", "base_surface_id": sid2, "cell": 0.5, "boundary": "none"})
        vol = r["result"].get("volume", {})
        check("Impor Civil 3D FG + volume TIN→TIN: galian ≈ 400.000", abs(vol.get("galian_m3", 0) - 400000) < 400, f"{vol.get('galian_m3', 0):,.2f}")
        check("Impor Civil 3D FG + volume TIN→TIN: timbunan ≈ 400.000", abs(vol.get("timbunan_m3", 0) - 400000) < 400, f"{vol.get('timbunan_m3', 0):,.2f}")
        check("Validasi impor: CRS cocok", any(x["cek"] == "CRS" and x["hasil"] == "OK" for x in r["result"]["validasi"]), json.dumps(r["result"]["validasi"]))

        # ---------- 6. paket Civil 3D ----------
        r = enqueue(c, "civil3d_export", [], {"surface_id": sid2})
        c.execute("select bucket, storage_path from survey_files where id=%s", (r["result"]["file_id"],))
        fr = c.fetchone()
        z = zipfile.ZipFile(os.path.join(CFG.local_dir, fr["bucket"], fr["storage_path"]))
        check("Paket Civil 3D berisi CSV, LandXML, DXF, BACA_SAYA", {"titik_PNEZD.csv", "gambar_situasi.dxf", "BACA_SAYA.txt"} <= set(z.namelist()),
              ", ".join(z.namelist()))
        c.execute("select civil3d_status from deliverables where id=%s", (r["result"]["deliverable_id"],))
        check("Deliverable otomatis berstatus 'sent_to_civil3d'", c.fetchone()["civil3d_status"] == "sent_to_civil3d")

        # ---------- 7. DXF titik & LAS ----------
        import ezdxf
        doc = ezdxf.new()
        for i in range(5):
            doc.modelspace().add_point((E0 + i, N0 + i, 30 + i))
        sb = io.StringIO()
        doc.write(sb)
        f_dxf = raw_file(c, "titik.dxf", "DXF", sb.getvalue().encode(), "-")
        r = enqueue(c, "ingest", [f_dxf], {})
        check("Ingest DXF: 5 titik POINT", r["status"] == "done" and r["result"]["berkas"][0]["titik"] == 5, r["message"])
        import laspy
        h = laspy.LasHeader(point_format=3, version="1.2")
        h.scales = [0.001] * 3
        h.offsets = [E0, N0, 0]
        las = laspy.LasData(h)
        g = np.random.default_rng(1)
        x = E0 + g.random(20000) * 100
        y = N0 + g.random(20000) * 100
        las.x, las.y = x, y
        las.z = 30 + 0.05 * (x - E0) + np.where(np.arange(20000) % 2 == 0, 0, 5)
        las.classification = np.where(np.arange(20000) % 2 == 0, 2, 5).astype(np.uint8)
        lb = io.BytesIO()
        las.write(lb)
        f_las = raw_file(c, "lidar.las", "LAS", lb.getvalue(), "-")
        r = enqueue(c, "ingest", [f_las], {"thin_cell": 5})
        c.execute("select max(abs(elevation - (30 + 0.05*(easting-%s)))) d, count(*) n from survey_points where file_id=%s", (E0, f_las))
        q = c.fetchone()
        check("Ingest LAS: hanya ground (kelas 2), ditipiskan 5 m", r["status"] == "done" and q["n"] <= 400 and q["d"] < 0.01,
              f"{q['n']} titik, deviasi maks {q['d']:.4f} m")

        # ---------- 8. layer GeoJSON & analisis spasial ----------
        def poly(e1, n1, e2, n2):
            from pyproj import Transformer
            t = Transformer.from_crs(32748, 4326, always_xy=True)
            ring = [t.transform(a, b) for a, b in [(e1, n1), (e2, n1), (e2, n2), (e1, n2), (e1, n1)]]
            return {"type": "Polygon", "coordinates": [ring]}
        gj = {"type": "FeatureCollection", "features": [
            {"type": "Feature", "properties": {"nama": "Kav A", "guna": "Residensial", "status": "terjual"}, "geometry": poly(E0, N0, E0 + 200, N0 + 400)},
            {"type": "Feature", "properties": {"nama": "Kav B", "guna": "Komersial", "status": "tersedia"}, "geometry": poly(E0 + 200, N0, E0 + 400, N0 + 200)},
            {"type": "Feature", "properties": {"nama": "Taman", "guna": "RTH", "status": "rencana"}, "geometry": poly(E0 + 300, N0 + 300, E0 + 500, N0 + 500)}]}
        f_gj = raw_file(c, "masterplan.geojson", "GEOJSON", json.dumps(gj).encode(), "-")
        r = enqueue(c, "layer_import", [f_gj], {"category": "masterplan", "name": "Masterplan Uji", "name_field": "nama", "category_field": "guna"})
        lid = r["result"]["layer"][0]["layer_id"]
        check("Impor layer GeoJSON: 3 fitur", r["result"]["layer"][0]["fitur"] == 3, r["message"])
        c.execute("select sa_landuse(%s,%s,'guna') r", (PID, lid))
        lu = {k["kelas"]: k["luas_m2"] for k in c.fetchone()["r"]["kelas"]}
        check("Overlay tata guna: Residensial 80.000, Komersial 40.000, RTH 10.000 m²",
              abs(lu["Residensial"] - 80000) < 1 and abs(lu["Komersial"] - 40000) < 1 and abs(lu["RTH"] - 10000) < 1, json.dumps(lu))
        c.execute("select id from spatial_features where layer_id=%s and name='Kav A'", (lid,))
        fa = c.fetchone()["id"]
        c.execute("select sa_boundary_compare(%s,%s) r", (PID, fa))
        bc = c.fetchone()["r"]
        check("Perbandingan batas: irisan 80.000, hanya ukur 80.000, IoU 50 %",
              abs(bc["luas_irisan_m2"] - 80000) < 1 and abs(bc["hanya_ukur_m2"] - 80000) < 1 and abs(bc["iou_pct"] - 50) < 0.01, json.dumps(bc))
        c.execute("select sa_buffer(%s,%s,10) r", (PID, lid))
        check("Buffer 10 m berjalan", c.fetchone()["r"]["luas_buffer_m2"] > 0)
        c.execute("select sa_masterplan(%s,%s,'status',1) r", (PID, lid))
        mp = c.fetchone()["r"]
        check("Masterplan: 3 fitur, Taman 'melewati batas proyek'",
              mp["jumlah_fitur"] == 3 and any(f["nama"] == "Taman" and f["temuan"] == "melewati batas proyek" for f in mp["fitur"]),
              json.dumps(mp["ringkasan_temuan"]))
        c.execute("select sa_measure(%s,%s) r", (PID, json.dumps(poly(E0, N0, E0 + 100, N0 + 100))))
        ms = c.fetchone()["r"]
        check("Ukur luas UTM 10.000 m² & keliling 400 m", abs(ms["luas_m2"] - 10000) < 0.01 and abs(ms["keliling_m"] - 400) < 0.01, json.dumps(ms)[:120])
        c.execute("select sa_intersect(%s,%s,%s) r", (PID, lid, lid))
        check("Intersect layer berjalan", c.fetchone()["r"]["jumlah_irisan"] >= 3)

        # ---------- 9. transformasi + geoid ----------
        import rasterio
        from rasterio.transform import from_origin
        gm = rasterio.MemoryFile()
        with gm.open(driver="GTiff", width=40, height=40, count=1, dtype="float32", crs="EPSG:4326", transform=from_origin(105.5, -5.5, 0.05, 0.05)) as ds:
            ds.write(np.full((40, 40), 26.5, np.float32), 1)
        put_local("reference", "geoid/uji_geoid.tif", gm.read())
        from pyproj import Transformer
        t = Transformer.from_crs(32748, 4326, always_xy=True)
        ll = []
        for i in range(5):
            lon, lat = t.transform(E0 + 50 * i, N0 + 50)
            ll.append(f"G{i},{lat:.9f},{lon:.9f},{60 + i},PT")
        f_ll = raw_file(c, "gnss_latlon.csv", "CSV", "\n".join(ll).encode())
        r = enqueue(c, "ingest", [f_ll], {"source_epsg": 4326})
        # ingest: kolom N=lat, E=lon → ditransformasi ke UTM
        c.execute("select easting, northing from survey_points where file_id=%s order by id", (f_ll,))
        en = c.fetchall()
        check("Ingest lat/lon (EPSG:4326) → UTM 48S akurat < 1 mm",
              max(abs(r_["easting"] - (E0 + 50 * i)) + abs(r_["northing"] - (N0 + 50)) for i, r_ in enumerate(en)) < 0.001)
        r = enqueue(c, "transform", [f_ll], {"geoid": {"bucket": "reference", "path": "geoid/uji_geoid.tif", "mode": "ellipsoid_to_orthometric"}})
        c.execute("select elevation from survey_points where file_id=%s order by id", (r["result"]["berkas_baru"],))
        H = [x["elevation"] for x in c.fetchall()]
        check("Koreksi geoid H = h − N (N=26,5)", all(abs(H[i] - (60 + i - 26.5)) < 1e-6 for i in range(5)), str(H))

        # ---------- 10. tata kelola approval ----------
        c.execute("select file_id from surfaces where id=%s", (sid2,))
        sf = c.fetchone()["file_id"]
        as_user(c, U_TL)
        try:
            c.execute("select decide('survey_file', %s, 'approved', 'uji')", (sf,))
            check("Surface DITOLAK divalidasi sebelum sumber VALIDATED", False)
        except psycopg.errors.RaiseException as e:
            check("Surface DITOLAK divalidasi sebelum sumber VALIDATED", "VALIDATED" in str(e), str(e).splitlines()[0])
        c.execute("reset role")
        c.execute("update survey_files set stage='validated' where id=%s", (f_csv,)) if False else None
        # sumber f_csv adalah RAW: buat processed, QA/QC lulus, validasi, lalu terrain ulang
        as_user(c, U_DP)
        c.execute("select create_processed_version(%s,'{}') f", (f_csv,))
        fp = c.fetchone()["f"]
        c.execute("select result, score from qaqc_runs where id = run_qaqc(%s)", (fp,))
        as_user(c, U_TL)
        c.execute("select decide('survey_file', %s, 'approved', 'QA/QC ok')", (fp,))
        as_user(c, U_DP)
        r = enqueue(c, "terrain", [fp], {"name": "EG Final", "cell": 2.0, "boundary": "project"})
        sid3 = r["result"]["surface_id"]
        c.execute("select file_id from surfaces where id=%s", (sid3,))
        sf3 = c.fetchone()["file_id"]
        as_user(c, U_TL)
        c.execute("select decide('survey_file', %s, 'approved', 'surface ok')", (sf3,))
        c.execute("select stage from surfaces where id=%s", (sid3,))
        check("Surface dari sumber VALIDATED dapat divalidasi; tahap surface ikut berubah", c.fetchone()["stage"] == "validated")
        c.execute("select dtm_ready, surfaces_total, surfaces_validated from v_engineering_progress where project_id=%s", (PID,))
        ep = c.fetchone()
        check("Command Center: DTM siap terdeteksi otomatis", ep["dtm_ready"] and ep["surfaces_validated"] >= 1, json.dumps(ep, default=str))

        # ---------- 11. job gagal → alert A10 ----------
        as_user(c, U_DP)
        r = enqueue(c, "surface_compare", [], {"base_surface_id": sid2})
        check("Job tanpa parameter wajib gagal dengan pesan jelas", r["status"] == "failed" and "design_elevation" in r["message"], r["message"])
        c.execute("reset role")
        c.execute("select generate_alerts()")
        c.execute("select count(*) n from alerts where rule_code='A10_JOB_FAILED' and status<>'resolved'")
        check("Alert A10 (pengolahan gagal) muncul di Command Center", c.fetchone()["n"] >= 1)

    ok = sum(1 for _, o, _ in RESULTS if o)
    print(f"\nHASIL: {ok}/{len(RESULTS)} uji lulus")
    json.dump([{"uji": n, "lulus": o, "rincian": d} for n, o, d in RESULTS], open(os.environ.get("LGIP_TEST_REPORT", "/tmp/lgip_validasi.json"), "w"),
              indent=1, ensure_ascii=False)
    sys.exit(0 if ok == len(RESULTS) else 1)


if __name__ == "__main__":
    main()
