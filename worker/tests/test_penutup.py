"""Uji penutup Terrain Intelligence dan Spatial Analysis. Permukaan dan bidangnya karangan dengan rumus tepat, lalu tiga mesin terrain (server, penampil
Portal dan HP, mesin lapangan HP) dan fungsi analisis database dibandingkan dengan rumus itu, bukan dengan sesamanya. Toleransi ditulis di tiap baris (rollback)."""
import os, math, subprocess
src = open(os.path.join(os.path.dirname(__file__), "test_v3150.py")).read().split('a, z = K[-7]')[0]; exec(compile(src, "v3150", "exec"))
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..")); import numpy as np
from lgip_worker import terrain as T, hidrologi as HD, spasial as SP
from shapely.geometry import Polygon, LineString, Point, box, mapping, shape
from pyproj import Transformer, Geod
def dekat(a, b, tol): return a is not None and abs(float(a) - float(b)) <= tol
E0, N0 = 690000.0, 9310000.0; rng = np.random.default_rng(7)

# ---------- Terrain ----------
def kisi(w, h, c, acak=0): 
    P = [(x + (rng.uniform(-acak, acak) if 0 < x < w else 0), y + (rng.uniform(-acak, acak) if 0 < y < h else 0)) for x in np.arange(0, w + .1, c) for y in np.arange(0, h + .1, c)]; return P
bidang = lambda x, y: 20 + .03 * x + .04 * y; lembah = lambda x, y: 10 + .05 * abs(x - 50) + .02 * y; dt = lambda d: 0 if d >= 20 else 2.0 * min(1, (20 - d) / 10)
kolam = lambda x, y: 30 - dt(max(abs(x - 50), abs(y - 50)))       # limas terpancung 40 x 40 m ke 20 x 20 m, dalam 2 m
kotak = lambda s: [(50 - s, 50 - s), (50 + s, 50 - s), (50 + s, 50 + s), (50 - s, 50 + s), (50 - s, 50 - s)]
S = {}
def pasang(nama, f, pt, garis, h, garisP=None):
    xyz = np.array([(E0 + x, N0 + y, f(x, y)) for x, y in pt]); bl = [np.array([(E0 + x, N0 + y, f(x, y)) for x, y in g]) for g in garis]; tin = T.TIN.build(xyz, bl or None)
    P = [dict(e=E0 + x, n=N0 + y, z=f(x, y), code="gnd", line="", ctrl="") for x, y in pt]
    for i, g in enumerate(garis): P += [dict(e=E0 + x, n=N0 + y, z=f(x, y), code="tba", line=str(i + 1), ctrl="b" if k == 0 else "e" if k == len(g) - 1 else "") for k, (x, y) in enumerate(g)]
    q = [(float(rng.uniform(2, 98)), float(rng.uniform(2, 98))) for _ in range(200)]; S[nama] = dict(tin=tin, f=f, V=tin.xyz.tolist(), F=tin.tris.tolist(), P=P, dict={"tba": "breakline", "gnd": "spot"}, h=h, q=q, garis=garisP, jarak=[5, 20, 40, 60, 80])
pasang("bidang", bidang, kisi(100, 100, 10, 3), [], 23.5, [(5, 5), (75, 65)])
pt = [p for p in kisi(100, 100, 5) if max(abs(p[0] - 50), abs(p[1] - 50)) not in (10, 20) and not (abs(p[0] - 50) == abs(p[1] - 50) == 15)]; pasang("kolam", kolam, pt, [kotak(20), kotak(10)] + [[(50 + a * 10, 50 + b * 10), (50 + a * 20, 50 + b * 20)] for a in (-1, 1) for b in (-1, 1)], 30.0, [(10, 50), (95, 50)])
pasang("lembah", lembah, [p for p in kisi(100, 100, 10) if p[0] != 50], [[(50, y) for y in np.arange(0, 100.1, 10)]], 12.0, [(5, 50), (95, 50)])
d = {k: {a: b for a, b in s.items() if a not in ("tin", "f")} for k, s in S.items()}; r = subprocess.run(["node", os.path.join(os.path.dirname(__file__), "tools", "penutup.js")], input=json.dumps(dict(E0=E0, N0=N0, S=d)), capture_output=True, text=True); JS = json.loads(r.stdout) if r.returncode == 0 else sys.exit(r.stderr[-1500:])
A3 = {"bidang": 1e4 * math.sqrt(1 + .0025), "lembah": 1e4 * math.sqrt(1 + .0029), "kolam": 1e4 - 1200 + 1200 * math.sqrt(1.04)}; VK = 2 / 3 * (1600 + 400 + 800)
for n, s in S.items():
    a2, a3, sl, asp, _ = s["tin"].tri_geom(); j = JS[n]; print("==", n)
    check("Luas datar 10.000 m2 dan luas permukaan, tiga mesin, 0,01 m2", all(dekat(v, 1e4, .01) for v in (a2.sum(), j["luas"], j["hp"]["luas"])) and all(dekat(v, A3[n], .02) for v in (a3.sum(), j["luas3"], j["hp"]["luas3"])), (a2.sum(), a3.sum(), j["luas"], j["luas3"], j["hp"], A3[n]))
    zb = [s["f"](*p) for p in s["q"]]; zs = s["tin"].z_at(np.array([E0 + p[0] for p in s["q"]]), np.array([N0 + p[1] for p in s["q"]])); check("Elevasi di 200 titik acak, 1 mm", max(abs(a - b) for a, b in zip(zs, zb)) < .001 and max(abs(a - b) for a, b in zip(j["z"], zb)) < .001, (max(abs(np.array(zs) - zb)), max(abs(np.array(j["z"]) - zb))))
    kt = T.contours(s["tin"], .5, 2.5); e1 = max(abs(s["f"](x - E0, y - N0) - lv) for lv, _, C in kt for x, y in C); e2 = max(abs(s["f"](k["p"][i], k["p"][i + 1]) - k["z"]) for k in j["kontur"] for i in range(0, len(k["p"]), 2)); pj = sum(LineString(C).length for _, _, C in kt); pk = sum(math.hypot(k["p"][i] - k["p"][i - 2], k["p"][i + 1] - k["p"][i - 1]) for k in j["kontur"] for i in range(2, len(k["p"]), 2)); check("Setiap simpul kontur berada di elevasinya, 1 mm; panjang sama di dua mesin", e1 < .001 and e2 < .001 and abs(pj - pk) < .05, (e1, e2, pj, pk, [(lv, round(LineString(C).length, 2)) for lv, _, C in kt], [(k["z"], len(k["p"]), k["p"][:4]) for k in j["kontur"]]))
    (x0, y0), (x1, y1) = s["garis"]; L = math.hypot(x1 - x0, y1 - y0); check("Potongan memanjang, 1 mm", all(dekat(v, s["f"](x0 + (x1 - x0) * t / L, y0 + (y1 - y0) * t / L), .001) for t, v in zip(s["jarak"], j["pot"])), j["pot"])
j = JS["bidang"]; _, _, sl, asp, _ = S["bidang"]["tin"].tri_geom(); check("Lereng 5% dan arah 216,87 derajat di semua segitiga", all(dekat(v, 5, .001) for v in (sl.min(), sl.max(), *j["lereng"], j["hp"]["lereng"])) and all(dekat(v, 216.8699, .01) for v in (asp.min(), asp.max(), *j["arah"])), (sl.min(), sl.max(), j["lereng"], j["arah"]))
c1, f1 = T.volume_vs_plane_exact(S["bidang"]["tin"], 23.5); u = np.linspace(0, 100, 2001); u = (u[1:] + u[:-1]) / 2; G = bidang(*np.meshgrid(u, u)) - 23.5; vb = float(G[G > 0].sum() * .0025); check("Volume galian dan timbunan ke elevasi rata: server 0,01%, penampil 0,1%", dekat(c1, vb, vb * 1e-4) and dekat(f1, vb, vb * 1e-4) and dekat(j["gal"], vb, vb * 1e-3) and dekat(j["tim"], vb, vb * 1e-3), (c1, f1, j["gal"], j["tim"], vb))
j = JS["kolam"]; c2, f2 = T.volume_vs_plane_exact(S["kolam"]["tin"], 30.0); h = HD.hitung(S["kolam"]["tin"], .5); g = [x for x in h["dta"] if x.get("vol")] if "dta" in h else []; ck = max(j["dta"], key=lambda x: x["vol"]); check("Volume kolam limas terpancung 1.866,67 m3, server 0,01 m3", dekat(f2, VK, .01) and dekat(c2, 0, .01), (c2, f2)); check("Tampungan cekungan 0,5%, dalam 2 m, muka air 30 m", dekat(ck["vol"], VK, VK * .005) and dekat(ck["dalam"], 2, .01) and dekat(ck["muka"], 30, .01), ck)
j = JS["lembah"]; t = max(j["dta"], key=lambda x: x["luas"]); check("Lembah: seluruh luas mengalir ke satu titik keluar di ujung dasar lembah", dekat(t["luas"], 1e4, 100) and t["t"] == "batas" and dekat(t["x"], 50, 1.5) and t["y"] < 1.5, j["dta"][:3])

# ---------- Spatial ----------
print("== analisis spasial"); j0 = baru(); sup(); PID = one("select project_id from assignments where id=%s", (j0,)); q("set local lgip.bypass_guard='on'"); ke = Transformer.from_crs(32748, 4326, always_xy=True).transform; geo = lambda g: __import__('shapely').transform(g, ke, interleaved=False); Gd = Geod(ellps="WGS84")
B0 = box(E0, N0, E0 + 400, N0 + 300); q("update projects set utm_epsg=32748, boundary=st_multi(st_setsrid(st_geomfromgeojson(%s),4326)) where id=%s", (json.dumps(mapping(geo(B0))), PID)); q("set local lgip.bypass_guard='off'")
def lapis(nama, F):
    l = uuid.uuid4(); q("insert into spatial_layers(id,project_id,name,category) values (%s,%s,%s,'lainnya')", (l, PID, nama)); return l, [one("insert into spatial_features(layer_id,name,category,attrs,geom) values (%s,%s,%s,%s,st_setsrid(st_geomfromgeojson(%s),4326)) returning id", (l, n, k, json.dumps({"fungsi": k}), json.dumps(mapping(geo(g))))) for n, k, g in F]
jalan, titik1 = LineString([(E0 + 50, N0 + 150), (E0 + 350, N0 + 150)]), Point(E0 + 200, N0 + 150); La, _ = lapis("Lahan", [("A", "hunian", box(E0, N0, E0 + 200, N0 + 300)), ("B", "niaga", box(E0 + 200, N0, E0 + 500, N0 + 100))]); Lb, _ = lapis("Jalan", [("J", "jalan", jalan)]); Lc, _ = lapis("Titik", [("T", "menara", titik1)]); Ld, F1 = lapis("Acuan", [("R", "acuan", box(E0 + 3, N0 + 4, E0 + 403, N0 + 304))])
as_user(U["sh"]); R = lambda s, *a: one("select " + s, a)
m = R("sa_measure(%s,%s)", PID, json.dumps(mapping(geo(box(E0, N0, E0 + 100, N0 + 100))))); ag = abs(Gd.geometry_area_perimeter(geo(box(E0, N0, E0 + 100, N0 + 100)))[0]); check("Ukur: luas proyeksi 10.000 m2, keliling 400 m, luas geodesik, titik tengah", dekat(m["luas_m2"], 1e4, .02) and dekat(m["keliling_m"], 400, .002) and dekat(m["luas_geodesik_m2"], ag, .05) and dekat(m["centroid"]["E"], E0 + 50, .002) and dekat(m["centroid"]["N"], N0 + 50, .002), (m, ag))
b = R("sa_buffer(%s,%s,10)", PID, Lb); lb = 300 * 20 + math.pi * 100; check("Buffer jalan 10 m, 0,05%", dekat(b["luas_buffer_m2"], lb, lb * 5e-4) and dekat(b["luas_terdampak_dalam_batas_m2"], lb, lb * 5e-4), (b, lb)); b = R("sa_buffer(%s,%s,100)", PID, Lc); lb = math.pi * 1e4; check("Buffer titik 100 m, 0,1%", dekat(b["luas_buffer_m2"], lb, lb * 1e-3), (b["luas_buffer_m2"], lb))
i = R("sa_intersect(%s,%s,%s)", PID, La, Lb); check("Tumpang susun jalan di atas lahan: 150 m", dekat(i["panjang_irisan_m"], 150, .01) and i["jumlah_irisan"] == 1, i)
g = R("sa_landuse(%s,%s)", PID, La); kk = {x["kelas"]: float(x["luas_m2"]) for x in g["kelas"]}; check("Penggunaan lahan dipotong batas proyek: 60.000, 20.000, sisa 40.000 m2", dekat(kk["hunian"], 6e4, .1) and dekat(kk["niaga"], 2e4, .1) and dekat(g["luas_tak_terklasifikasi_m2"], 4e4, .2), g)
v = R("sa_boundary_compare(%s,%s)", PID, F1[0]); ir = 397 * 296; check("Banding batas: irisan, IoU, simpangan 5 m", dekat(v["luas_irisan_m2"], ir, .2) and dekat(v["iou_pct"], 100 * ir / (2 * 120000 - ir), .01) and dekat(v["deviasi_maks_m"], 5, .002), v)
p = R("boundary_preview(%s,4326)", json.dumps(mapping(geo(B0)))); check("Luas pratinjau batas = luas geodesik", dekat(p["luas_ha"], abs(Gd.geometry_area_perimeter(geo(B0))[0]) / 1e4, .001), p)
tin = S["bidang"]["tin"]; o = SP.saring(tin, [dict(nama="Lereng", jenis="lereng", bobot=60, batas=[[0, 100], [5, 100], [15, 0]]), dict(nama="Jarak jalan", jenis="jarak", bobot=40, batas=[[0, 100], [100, 0]], geom=LineString([(E0, N0), (E0, N0 + 100)]))], [dict(nama="Sempadan", geom=box(E0 + 60, N0 + 60, E0 + 90, N0 + 90), jarak=0)], sel=1.0)
nl = 60 + 40 * (1 - ((50 * 1e4 - 75 * 900) / 9100) / 100); check("Saringan lahan: luas, yang dikeluarkan 900 m2, nilai rata-rata sesuai rumus", dekat(o["luas_m2"], 1e4, 150) and dekat(o["luas_m2"] - o["efektif_m2"], 900, 35) and dekat(o["nilai_rata"], nl, .5), (o["nilai_rata"], nl))
sup(); cv = q("select * from project_coverage(%s,100)", (PID,))[0]; check("Cakupan titik: petak dihitung di sistem koordinat proyek", cv["cells_total"] >= 12 and cv["cells_covered"] == 0, cv)
sup(); c.rollback(); print("HASIL penutup: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
