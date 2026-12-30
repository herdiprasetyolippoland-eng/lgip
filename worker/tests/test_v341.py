"""Uji v3.4.1: ketelitian terrain pada lapangan karangan yang permukaan sebenarnya diketahui (bukit, jalan, saluran, kolam, stockpile, dinding
penahan, dua kali ukur), lewat jalur yang sama dengan produksi: baca berkas, versi olah, terrain, volume. Berkas memuat titik salah yang disengaja."""
import os, sys
import numpy as np
from shapely import Polygon, contains_xy
D0 = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [D0, os.path.join(D0, "tools"), os.path.dirname(D0)]
import test_validation as V, lapangan_terrain as L
from lgip_worker import civil3d, terrain as T
N = [0, 0]
def check(n, ok, x=""):
    N[0 if ok else 1] += 1; print(("  LULUS " if ok else "  GAGAL ") + n + (f" :: {str(x)[:300]}" if x != "" else ""), flush=True)
V.setup()
P = Polygon([(L.E0 + a, L.N0 + b) for a, b in L.BATAS]); rng = np.random.default_rng(5)
A, B = rng.uniform(-135, 145, 120000), rng.uniform(-112, 118, 120000); m = L.di_batas(A, B, -3); A, B = A[m], B[m]
with V.db() as conn, conn.cursor() as c:
    def one(s, p=()): c.execute(s, p); return next(iter(c.fetchone().values()))
    def surface(sid):
        c.execute("select f.bucket, f.storage_path from surfaces s join survey_files f on f.id=s.file_id where s.id=%s", (sid,)); x = c.fetchone()
        d = civil3d.read_landxml(open(os.path.join(V.CFG.local_dir, x["bucket"], x["storage_path"]), "rb").read())["surfaces"][0]; return d, T.TIN(d["xyz"], d["tris"])
    def galat(t, k): D = t.z_at(L.E0 + A, L.N0 + B) - (L.z2 if k else L.z1)(A, B); return float(np.sqrt(np.nanmean(D ** 2))), float(np.nanpercentile(np.abs(D), 95)), float(np.isfinite(D).mean())
    def bangun(f, nama, **p):
        r = V.enqueue(c, "terrain", f, {"name": nama, "cell": 1.0, "contour_minor": .5, "contour_major": 2.5, "boundary": "project", **p})
        if r["status"] != "done": raise SystemExit(f"terrain {nama} gagal: {r['message']}\n{r['log'][-1500:]}")
        return r["result"]["surface_id"], r["log"]
    c.execute("update projects set boundary = st_multi(st_transform(st_setsrid(st_geomfromtext(%s),32748),4326)) where id=%s", (P.wkt, V.PID)); V.as_user(c, V.U_DP)
    check("Ambang titik janggal bawaan 0,3 m", float(one("select bawaan #>> '{}' from ref_param_olah where jenis='terrain' and nama='anomaly_min_abs'")) == .3)
    S, U = [], []
    for k in (0, 1):
        t, j = L.survei(k, 11 + k, kotor=True); f = V.raw_file(c, f"UJI T{k+1}.csv", "CSV", L.csv(t).encode()); V.enqueue(c, "ingest", [f], {}); fp = one("select create_processed_version(%s, '{}') f", (f,))
        check(f"T{k+1}: urutan titik di versi olah sama dengan urutan ukur", one("select count(*) = 0 from (select source_point_id s, lag(source_point_id) over (order by id) p from survey_points where file_id=%s) x where s < p", (fp,)))
        sid, log = bangun([fp], f"T{k+1}"); d, tin = surface(sid); S.append(sid); st = one("select stats from surfaces where id=%s", (sid,))
        c.execute("select point_no from terrain_anomalies where surface_id=%s and kind='spike_vertex'", (sid,)); sp = {r["point_no"] for r in c.fetchall()}; salah = set(j["spike"])
        check(f"T{k+1}: surface bisa dibaca kembali dari LandXML tanpa segitiga cacat", tin.dibuang == 0)
        check(f"T{k+1}: tepi surface tepat di garis batas (beda luas < 1 m2)", st["tin"]["batas_tajam"] and abs(float(one("select area_2d_m2 from surfaces where id=%s", (sid,))) - P.area) < 1, st["tin"])
        check(f"T{k+1}: ketujuh titik salah (0,5 sampai 4 m) tertangkap, salah tuduh paling banyak 5", salah <= sp and len(sp - salah) <= 5, (salah - sp, len(sp - salah)))
        check(f"T{k+1}: titik kembar berbeda tinggi diperingatkan", "titik kembar berbeda tinggi" in log)
        sid2, log = bangun([fp], f"T{k+1} ulang", tanpa_janggal_dari=sid); g = galat(surface(sid2)[1], k); U.append(sid2)
        check(f"T{k+1}: dibangun ulang tanpa titik janggal, galat terhadap permukaan sebenarnya RMSE < 2,5 cm dan P95 < 4 cm (derau ukur 2 cm)", g[0] < .025 and g[1] < .04 and g[2] > .999, [round(x, 4) for x in g])
        check(f"T{k+1}: titik ukur tetap tersimpan", one("select count(*) from survey_points where file_id=%s and point_no = any(%s)", (fp, list(salah))) == len(salah))
        sid3, _ = bangun([fp], f"T{k+1} ulang 2", tanpa_janggal_dari=sid2)
        check(f"T{k+1}: titik yang sudah dikeluarkan tidak kembali pada pembangunan berikutnya", set(one("select stats->'titik_janggal_dikeluarkan' from surfaces where id=%s", (sid2,))) <= set(one("select stats->'titik_janggal_dikeluarkan' from surfaces where id=%s", (sid3,))))
    r = V.enqueue(c, "surface_compare", [], {"base_surface_id": U[0], "compare_surface_id": U[1], "cell": .5, "boundary": "project"})["result"]; g, t = r["galian_di_atas_ambang_m3"], r["timbunan_di_atas_ambang_m3"]
    check("Volume di atas ambang dalam 1,5% dari volume sebenarnya", abs(g / L.V_GAL - 1) < .015 and abs(t / L.V_TIM - 1) < .015, (round(g, 1), L.V_GAL, round(t, 1), L.V_TIM))
# mesin saja
r2 = np.random.default_rng(7)
for n, w, h, batas in ((3200, 400, 200, 8), (2000, 500, 400, 12), (1000, 500, 400, 10), (20000, 1500, 1300, 20)):      # lahan bergelombang tanpa breakline, titik rapat sampai jarang
    x, y = r2.uniform(0, w, n), r2.uniform(0, h, n); zz = 20 + 2.5 * np.sin(x / 37) + 1.8 * np.cos(y / 29) + r2.normal(0, .02, n); d = np.flatnonzero((abs(x - w / 2) < w / 2 - 30) & (abs(y - h / 2) < h / 2 - 30))[:: max(1, n // 12)][:10]; zz[d] += 3
    a, _ = T.anomalies(T.TIN.build(np.column_stack([x + 5e5, y + 9.3e6, zz])), None, 4, .3); f = {int(np.argmin(np.hypot(x + 5e5 - i["x"], y + 9.3e6 - i["y"]))) for i in a if i["kind"] == "spike_vertex"}; b = set(map(int, d))
    check(f"Lahan bergelombang {n} titik, jarak rata-rata {np.sqrt(w * h / n):.0f} m: titik salah 3 m tertangkap, salah tuduh paling banyak {batas}", b <= f and len(f - b) <= batas, (len(b & f), len(b), len(f - b)))
q = np.array([(x, y, 10.0) for x in range(0, 50, 5) for y in range(0, 50, 5)], float); w = np.vstack([q, [[100, 0, 10], [100, 5, 10]]])
F = T.TIN.build(q).tris; cacat = np.vstack([F, [[0, 11, 5]]])
try: T.TIN(q, np.vstack([F] + [F[:, [0, 2, 1]]] * 1)); ok = False
except ValueError as e: ok = "Bangun ulang" in str(e)
check("Surface dari luar yang segitiganya bertumpuk ditolak dengan pesan yang jelas", ok)
dinding = np.array([(x, y, 10.0 if y <= 20 else 13.0) for x in range(0, 41, 4) for y in (0, 5, 10, 15, 20, 20.1, 25, 30, 35, 40)], float); b1 = dinding[dinding[:, 1] == 20]; b2 = dinding[dinding[:, 1] == 20.1]
a, _ = T.anomalies(T.TIN.build(dinding, [b1, b2]), None, 4, .3, 100)
check("Dinding tegak 3 m yang diberi breakline tidak dituduh janggal", not a, [x["message"] for x in a[:3]])
print("HASIL v3.4.1: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
