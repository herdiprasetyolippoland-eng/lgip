"""Uji v3.7.0: hidrologi dari surface (daerah tangkapan air, alur, cekungan) di worker dan DXF, serta kesamaan mesin penampil di browser
dengan worker: luas, kontur, potongan, water drop, dan daerah tangkapan air dari LandXML yang sama."""
import io, json, os, subprocess, sys
import ezdxf, numpy as np
D0 = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [D0, os.path.join(D0, "tools"), os.path.dirname(D0)]
import test_validation as V, lapangan_terrain as L
from lgip_worker import civil3d, hidrologi as H, terrain as T
N = [0, 0]
def check(n, ok, x=""):
    N[0 if ok else 1] += 1; print(("  LULUS " if ok else "  GAGAL ") + n + (f" :: {str(x)[:300]}" if x != "" else ""), flush=True)
def petak(f, a=20, n=41):
    X, Y = np.meshgrid(np.linspace(-a, a, n), np.linspace(-a, a, n)); i = np.arange(n * n).reshape(n, n); q = lambda s: s.ravel()
    return T.TIN(np.c_[q(X), q(Y), q(f(X, Y))], np.vstack([np.c_[q(i[:-1, :-1]), q(i[:-1, 1:]), q(i[1:, 1:])], np.c_[q(i[:-1, :-1]), q(i[1:, 1:]), q(i[1:, :-1])]]))
# jawaban yang diketahui
h = H.hitung(petak(lambda x, y: 10 - .02 * np.abs(x) - .001 * y)); b = [d["luas_m2"] for d in h["dta"]]
kiri = sum(d["luas_m2"] for d in h["dta"] if d["titik"][0] < 0)
check("Atap dua sisi: air terbagi dua di garis punggung", abs(kiri / 1600 - .5) < .02 and not h["genangan"], (round(kiri), len(b)))
h = H.hitung(petak(lambda x, y: .1 * np.maximum(np.abs(x), np.abs(y)))); d = h["dta"][0]
check("Cekungan limas terbalik: volume 1.066,7 m3, limpas 2,00 m, dalam 2 m", h["ringkas"]["jumlah_cekungan"] == 1 and abs(d["volume_m3"] / 1066.7 - 1) < .05 and abs(d["elevasi_limpas_m"] - 2) < .06 and abs(d["dalam_m"] - 2) < .1, (round(d["volume_m3"], 1), round(d["elevasi_limpas_m"], 3), round(d["dalam_m"], 3)))
h = H.hitung(petak(lambda x, y: 5 + .03 * x)); check("Bidang miring: tanpa cekungan, semua air keluar di sisi rendah", not h["genangan"] and all(q["titik"][0] < -18 for q in h["dta"]) and abs(sum(q["luas_m2"] for q in h["dta"]) - 1600) < 1e-6)
V.setup()
with V.db() as conn, conn.cursor() as c:
    def one(s, p=()): c.execute(s, p); return next(iter(c.fetchone().values()))
    def isi(fid): c.execute("select bucket, storage_path from survey_files where id=%s", (fid,)); x = c.fetchone(); return os.path.join(V.CFG.local_dir, x["bucket"], x["storage_path"])
    V.as_user(c, V.U_DP); t, _ = L.survei(0, 11, kotor=False); f = V.raw_file(c, "UJI H.csv", "CSV", L.csv(t).encode()); V.enqueue(c, "ingest", [f], {}); fp = one("select create_processed_version(%s, '{}') f", (f,))
    r = V.enqueue(c, "terrain", [fp], {"name": "UJI H", "cell": 1.0, "contour_minor": .5, "contour_major": 2.5, "boundary": "none"}); check("Surface selesai dibangun", r["status"] == "done", r["message"]); sid = r["result"]["surface_id"]
    c.execute("select stats, products, area_2d_m2 from surfaces where id=%s", (sid,)); s = c.fetchone(); hs = s["stats"].get("hidrologi") or {}
    check("Ringkasan hidrologi tersimpan di surface", hs.get("jumlah_dta", 0) > 3 and hs.get("jumlah_cekungan", 0) >= 1 and abs(hs["luas_dta_m2"] - float(s["area_2d_m2"])) < 1, hs)
    dx = ezdxf.read(io.StringIO(open(isi(s["products"]["dxf"]["file_id"]), encoding="utf-8").read())); ms = dx.modelspace(); q = lambda la, j="LWPOLYLINE": list(ms.query(f'{j}[layer=="{la}"]'))
    check("DXF tanpa galat menurut pemeriksa ezdxf", not dx.audit().errors); check("DXF memuat tiga layer hidrologi dengan warna Standar Drawing", all(la in dx.layers for la in (civil3d.L_DTA, civil3d.L_ALUR, civil3d.L_CEKUNGAN)) and [dx.layers.get(la).dxf.color for la in (civil3d.L_DTA, civil3d.L_ALUR, civil3d.L_CEKUNGAN)] == [6, 140, 5])
    check("DXF: setiap daerah tangkapan punya garis dan tulisan luas", len(q(civil3d.L_DTA)) >= hs["jumlah_dta"] and len(q(civil3d.L_DTA, "TEXT")) == hs["jumlah_dta"] and len(q(civil3d.L_ALUR)) > 3 and len(q(civil3d.L_CEKUNGAN)) >= 1)
    lx = isi(s["products"]["landxml"]["file_id"]); d = civil3d.read_landxml(open(lx, "rb").read())["surfaces"][0]; tin = T.TIN(d["xyz"], d["tris"])
    p = subprocess.run(["node", os.path.join(D0, "tools", "terrain_js.js"), lx], capture_output=True, text=True); check("Mesin browser membaca LandXML", p.returncode == 0, p.stderr[-300:] if p.returncode else ""); J = json.loads(p.stdout); hw = H.hitung(tin)
    check("Browser = worker: luas surface", abs(J["luas"] - float(s["area_2d_m2"])) < .5, (round(J["luas"], 2), float(s["area_2d_m2"])))
    k = sum(float(np.hypot(*np.diff(np.asarray(g)[:, :2], axis=0).T).sum()) for _, _, g in T.contours(tin, .5, 2.5)); check("Browser = worker: panjang kontur", abs(J["kontur"] / k - 1) < .003, (round(J["kontur"], 1), round(k, 1)))
    P = np.array([[a, b, np.nan if z is None else z] for a, b, z in J["potongan"]]); D = P[:, 2] - tin.z_at(P[:, 0], P[:, 1]); check("Browser = worker: elevasi potongan sampai 1 mm", np.isfinite(D).sum() > 190 and np.nanmax(np.abs(D)) < .001, float(np.nanmax(np.abs(D))))
    a, b = J["dta"], [g["luas_m2"] for g in hw["dta"]]; check("Browser = worker: daerah tangkapan air", len(a) == len(b) and max(abs(x - y) for x, y in zip(a, b)) < 15 and abs(J["alur"] / sum(g["geom"].length for g in hw["alur"]) - 1) < .04, ([round(x) for x in a[:6]], [round(x) for x in b[:6]], round(J["alur"]), round(sum(g["geom"].length for g in hw["alur"]))))
    check("Water drop tidak pernah naik", J["n"] > 1000 and J["naik"] == 0, (J["n"], J["naik"])); check("Golongan dukungan data menjumlah ke luas surface", abs(sum(J["dukungan"]) - J["luas"]) < .01, J["dukungan"])
    check("Penulisan Sta", J["sta"] == ["0+000", "1+250", "0+012,50", "12+50"], J["sta"])
    # DXF hasil LGIP yang diunggah lagi sebagai breakline: garis hidrologi tidak ikut
    check("Garis hidrologi terbaca sebagai layer sendiri", {civil3d.L_DTA, civil3d.L_ALUR} <= {x["layer"] for x in civil3d.read_dxf(open(isi(s["products"]["dxf"]["file_id"]), "rb").read())["lines"]})
print("HASIL v3.7.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
