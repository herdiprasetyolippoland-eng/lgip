"""Uji v3.12.0: layer acuan (GeoTIFF, ZIP gambar dan berkas dunia, KMZ, LandXML), foto udara, saringan lahan, gorong-gorong, ringkasan dan tumpang tindih blok.
Memakai lapangan karangan yang permukaan sebenarnya diketahui, lewat worker yang sama dengan produksi."""
import io, json, math, os, subprocess, sys, tempfile, zipfile
import numpy as np
import rasterio
from rasterio.transform import from_origin
from shapely import Polygon
D0 = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [D0, os.path.join(D0, "tools"), os.path.dirname(D0)]
import test_validation as V, lapangan_terrain as L
from lgip_worker import civil3d, hidrologi, spasial, terrain as T
N = [0, 0]
def check(n, ok, x=""):
    N[0 if ok else 1] += 1; print(("  LULUS " if ok else "  GAGAL ") + n + ("" if ok else f" :: {str(x)[:500]}"), flush=True)
def tif(A, res, x0, y1, epsg=32748, **k):
    A = A if A.ndim == 3 else A[None]
    with rasterio.MemoryFile() as m:
        with m.open(driver="GTiff", height=A.shape[1], width=A.shape[2], count=A.shape[0], dtype=A.dtype, crs=f"EPSG:{epsg}" if epsg else None, transform=from_origin(x0, y1, res, res), compress="deflate", **k) as d: d.write(A)
        return m.read()
V.setup(); P = Polygon([(L.E0 + a, L.N0 + b) for a, b in L.BATAS]); rng = np.random.default_rng(7)
# DSM 0,25 m: permukaan sebenarnya + derau 3 cm + bias 2 cm, dengan lubang tanpa data
res = .25; X = np.arange(L.E0 - 150, L.E0 + 160, res) + res / 2; Y = np.arange(L.N0 + 130, L.N0 - 125, -res) - res / 2; GX, GY = np.meshgrid(X, Y)
Z = L.z1(GX - L.E0, GY - L.N0) + .02 + rng.normal(0, .03, GX.shape); Z[200:240, 300:340] = -9999; DS = tif(Z.astype("float32"), res, X[0] - res / 2, Y[0] + res / 2, nodata=-9999)
with V.db() as conn, conn.cursor() as c:
    def q(s, p=()): c.execute(s, p); return c.fetchall()
    def one(s, p=()): return next(iter(q(s, p)[0].values()))
    def baca(b, p): return open(os.path.join(V.CFG.local_dir, b, p), "rb").read()
    c.execute("update projects set boundary = st_multi(st_transform(st_setsrid(st_geomfromtext(%s),32748),4326)) where id=%s", (P.wkt, V.PID)); V.as_user(c, V.U_DP)
    print("== Foto udara")
    A, B = rng.uniform(-115, 125, 60), rng.uniform(-95, 100, 60); cek = "no,E,N,Z,dE,dN\n" + "\n".join(f"ICP{i},{L.E0+a:.3f},{L.N0+b:.3f},{float(L.z1(a,b)):.3f},{.03 if i % 2 else -.03},{.04 if i % 3 else -.04}" for i, (a, b) in enumerate(zip(A, B)))
    f = V.raw_file(c, "dsm.tif", "GEOTIFF", DS); r = V.enqueue(c, "uav", [f], {"name": "DSM uji", "titik_cek": cek, "gsd_cm": 2.5, "contour_minor": .5, "contour_major": 2.5}); check("DSM menjadi surface", r["status"] == "done", r["message"]); sid = r["result"]["surface_id"]
    s = q("select * from surfaces where id=%s", (sid,))[0]; u = q("select * from uji_surface where surface_id=%s", (sid,))[0]; h = r["result"]["uji"]
    check("DSM: segitiga curam tidak dijadikan peringatan, potongan kontur derau tidak digambar", one("select count(*) n from terrain_anomalies where surface_id=%s and kind='steep_triangle'", (sid,)) == 0
          and one("select coalesce(min(st_length(geom::geography)), 99) n from contours where surface_id=%s", (sid,)) >= 4.9)
    w = q("select extract(epoch from finished_at - started_at) d from processing_jobs where result->>'surface_id'=%s", (str(sid),))[0]["d"]; check("Waktu selesai dicatat saat selesai, bukan saat transaksi dimulai", float(w) > 1, w)
    n = [0]
    class J:                                               # ribuan baris memakai satu perintah per paket
        def exec(self, s_, a_): n[0] += 1; n.append(len(json.loads(a_[0])))
    from lgip_worker.core import Job; check("Simpan banyak: 5.000 baris = 3 perjalanan ke database", Job.banyak(J(), "x", [{"a": i} for i in range(5000)]) == 5000 and n == [3, 2000, 2000, 1000], n)
    benar = np.array([float(L.z1(a, b)) for a, b in zip(A, B)])
    check("Surface berjenis DSM, luas mengikuti batas dikurangi lubang data", s["kind"] == "DSM" and P.area - 160 < float(s["area_2d_m2"]) < P.area - 60, s["area_2d_m2"])
    check("RMSEz dan bias titik cek mendekati derau yang dibuat (3 cm dan bias 2 cm)", .02 < float(u["rmse_m"]) < .05 and .005 < float(u["rata_m"]) < .035 and u["jumlah"] == 60, (u["rmse_m"], u["rata_m"], u["jumlah"]))
    check("LE90 = 1,6499 x RMSEz, kelas pada interval 0,5 m; CE90 = 1,5175 x RMSEr", abs(float(u["le90_m"]) - 1.6499 * float(u["rmse_m"])) < 3e-4 and u["kelas"] == "1" and abs(h["rmse_r_m"] - .05) < 1e-9 and abs(h["ce90_m"] - .075875) < 1e-6, (u["le90_m"], u["kelas"], h))
    d = civil3d.read_landxml(baca(*q("select f.bucket, f.storage_path from survey_files f join surfaces s on s.file_id=f.id where s.id=%s", (sid,))[0].values()))["surfaces"][0]; t = T.TIN(d["xyz"], d["tris"]); a, b = rng.uniform(-110, 120, 4000), rng.uniform(-90, 95, 4000); e = t.z_at(L.E0 + a, L.N0 + b) - L.z1(a, b); check("Surface DSM mengikuti permukaan sebenarnya (median beda < 5 cm)", np.nanmedian(np.abs(e)) < .05, np.nanmedian(np.abs(e)))
    r = V.enqueue(c, "uav", [V.raw_file(c, "orto.tif", "GEOTIFF", tif((np.dstack([GX, GY, GX]) % 255).astype("uint8").transpose(2, 0, 1), res, X[0], Y[0]))], {}); check("Orthofoto yang dikirim sebagai DSM ditolak dengan sebabnya", r["status"] == "failed" and "satu pita" in r["message"] and one("select golongan_galat from processing_jobs where message=%s limit 1", (r["message"],)) == "data", r["message"])
    ds = rasterio.open(io.BytesIO(DS)); G = np.full((1100, 1300), np.nan, "float32")
    from rasterio.warp import calculate_default_transform, reproject
    dt, w, hh = calculate_default_transform("EPSG:32748", "EPSG:4326", ds.width, ds.height, *ds.bounds); G = np.full((hh, w), -9999, "float32"); reproject(ds.read(1), G, src_transform=ds.transform, src_crs="EPSG:32748", dst_transform=dt, dst_crs="EPSG:4326", src_nodata=-9999, dst_nodata=-9999)
    with rasterio.MemoryFile() as m:
        with m.open(driver="GTiff", height=hh, width=w, count=1, dtype="float32", crs="EPSG:4326", transform=dt, nodata=-9999) as o: o.write(G, 1)
        g4 = m.read()
    _, tg, k = spasial.dsm(g4, "geo.tif", 32748, P); zz = tg(L.E0 + A, L.N0 + B) - benar; check("DSM dalam derajat disamakan ke UTM proyek", k["epsg_berkas"] == 4326 and np.nanmedian(np.abs(zz)) < .06, (k, np.nanmedian(np.abs(zz))))
    check("Titik cek berurutan N, E dikenali; baris judul dilewati", spasial.baca_cek("no;N;E;Z\nA;9300100,0;500100,0;10".replace(",0", ".0"))[0]["e"] == 500100)
    print("== Layer acuan")
    RGB = np.zeros((3, 400, 500), "uint8"); RGB[0, :200] = 200; RGB[1, 200:] = 200; r = V.enqueue(c, "layer_import", [V.raw_file(c, "peta.tif", "GEOTIFF", tif(RGB, .5, L.E0 - 125, L.N0 + 100))], {"name": "Orthofoto uji", "category": "orthofoto"}); check("GeoTIFF menjadi layer gambar", r["status"] == "done", r["message"])
    la = q("select * from spatial_layers where id=%s", (r["result"]["layer"][0]["layer_id"],))[0]; bb = la["raster"]["bounds"]
    from pyproj import Transformer
    lo, lt = Transformer.from_crs(32748, 4326, always_xy=True).transform([L.E0 - 125, L.E0 + 125], [L.N0 - 100, L.N0 + 100]); check("Batas gambar tepat di koordinatnya (< 1,5 m)", max(abs(bb[0][1] - lo[0]), abs(bb[1][1] - lo[1]), abs(bb[0][0] - lt[0]), abs(bb[1][0] - lt[1])) * 111320 < 1.5, (bb, lo, lt))
    im = rasterio.open(io.BytesIO(baca(la["raster"]["bucket"], la["raster"]["path"]))).read(); check("Warna dan arah benar: merah di utara, hijau di selatan", im[0, im.shape[1] // 4, im.shape[2] // 2] > 150 and im[1, 3 * im.shape[1] // 4, im.shape[2] // 2] > 150)
    from PIL import Image
    bf = io.BytesIO(); Image.fromarray(RGB.transpose(1, 2, 0)).save(bf, "PNG"); zf = io.BytesIO()
    with zipfile.ZipFile(zf, "w") as z: z.writestr("peta.png", bf.getvalue()); z.writestr("peta.pgw", f"0.5\n0\n0\n-0.5\n{L.E0-125+.25}\n{L.N0+100-.25}\n")
    r = V.enqueue(c, "layer_import", [V.raw_file(c, "peta.zip", "ZIP", zf.getvalue())], {"name": "PNG", "category": "citra", "raster": True}); b2 = q("select raster from spatial_layers where id=%s", (r["result"]["layer"][0]["layer_id"],))[0]["raster"] if r["status"] == "done" else {}; check("ZIP PNG dan PGW jatuh di tempat yang sama dengan GeoTIFF", b2 and max(abs(b2["bounds"][i][j] - bb[i][j]) for i in (0, 1) for j in (0, 1)) * 111320 < .3, (r["message"], b2))
    r = V.enqueue(c, "layer_import", [V.raw_file(c, "polos.png", "PNG", bf.getvalue())], {"name": "x", "category": "citra"}); check("Gambar tanpa koordinat ditolak dengan petunjuk", r["status"] == "failed" and "berkas dunia" in r["message"], r["message"])
    kml = "<?xml version='1.0'?><kml xmlns='http://www.opengis.net/kml/2.2'><Document>" + "".join(f"<Folder><name>{n}</name>{''.join(f'<Placemark><name>{n}{i}</name><Point><coordinates>{105+i*.001},-6.33</coordinates></Point></Placemark>' for i in range(k))}</Folder>" for n, k in (("Sumur", 3), ("Tiang", 2))) + "</Document></kml>"; zf = io.BytesIO()
    with zipfile.ZipFile(zf, "w") as z: z.writestr("doc.kml", kml); z.writestr("files/a.png", b"x")
    r = V.enqueue(c, "layer_import", [V.raw_file(c, "titik.kmz", "KMZ", zf.getvalue())], {"name": "KMZ", "category": "utilitas"}); F = q("select name, attrs from spatial_features where layer_id=%s order by name", (r["result"]["layer"][0]["layer_id"],)) if r["status"] == "done" else []; check("KMZ dengan dua folder terbaca semua, nama terisi", len(F) == 5 and F[0]["name"] == "Sumur0" and F[4]["attrs"]["folder"] == "Tiang", (r["message"], F[:2]))
    R0 = 50.; cx, cy = L.E0, L.N0; lx = f"""<?xml version="1.0"?><LandXML xmlns="http://www.landxml.org/schema/LandXML-1.2" version="1.2"><CoordinateSystem epsgCode="32748"/><Parcels><Parcel name="K-01" area="5000"><CoordGeom><Line><Start>{cy} {cx}</Start><End>{cy} {cx+100}</End></Line><Line><Start>{cy} {cx+100}</Start><End>{cy+50} {cx+100}</End></Line><Line><Start>{cy+50} {cx+100}</Start><End>{cy+50} {cx}</End></Line><Line><Start>{cy+50} {cx}</Start><End>{cy} {cx}</End></Line></CoordGeom></Parcel></Parcels>
<Alignments><Alignment name="Jalan A" length="{100+math.pi*25}" staStart="1000"><CoordGeom><Line><Start>{cy} {cx-100}</Start><End>{cy} {cx}</End></Line><Curve rot="ccw" radius="50"><Start>{cy} {cx}</Start><Center>{cy+50} {cx}</Center><End>{cy+50} {cx+50}</End></Curve></CoordGeom></Alignment></Alignments></LandXML>"""
    r = V.enqueue(c, "layer_import", [V.raw_file(c, "rencana.xml", "LANDXML", lx.encode())], {"name": "LandXML", "category": "masterplan"}); F = {x["name"]: x for x in q("select name, category, attrs, st_length(st_transform(geom,32748)) p, st_area(st_transform(geom,32748)) l from spatial_features where layer_id=%s", (r["result"]["layer"][0]["layer_id"],))} if r["status"] == "done" else {}
    check("LandXML: bidang 5.000 m2; alignment dengan busur 90 derajat, panjang tepat 1 cm", F and abs(F["K-01"]["l"] - 5000) < .1 and abs(F["Jalan A"]["p"] - (100 + math.pi * 25)) < .02 and F["Jalan A"]["attrs"]["sta_awal"] == 1000, (r["message"], F))
    print("== Saringan lahan")
    ln = json.dumps({"type": "FeatureCollection", "features": [{"type": "Feature", "properties": {}, "geometry": {"type": "LineString", "coordinates": [list(x) for x in zip(*Transformer.from_crs(32748, 4326, always_xy=True).transform([L.E0 - 200, L.E0 + 200], [L.N0 - 105.] * 2))]}}]})
    r = V.enqueue(c, "layer_import", [V.raw_file(c, "jalan.geojson", "GEOJSON", ln.encode())], {"name": "Jalan akses", "category": "jalan"}); lid = r["result"]["layer"][0]["layer_id"]
    pr = {"surface_id": sid, "name": "Uji", "cell": 0.5, "kriteria": [{"nama": "Lereng", "jenis": "lereng", "bobot": 2, "batas": [[0, 100], [15, 60], [40, 0]]}, {"nama": "Jarak ke jalan", "jenis": "jarak", "bobot": 1, "layer_id": lid, "batas": [[0, 100], [200, 0]]}], "larangan": [{"nama": "Sempadan jalan 20 m", "layer_id": lid, "jarak": 20}, {"nama": "Terjal", "lereng": 40}, {"nama": "Genangan", "genangan": True}]}
    r = V.enqueue(c, "saring_lahan", [], pr); check("Saringan lahan selesai", r["status"] == "done", r["message"]); a = q("select * from analysis_runs where id=%s", (r["result"]["run_id"],))[0]; H = a["result"]
    lr = {k["nama"]: k for k in H["dikeluarkan_karena"]}; sem = P.intersection(Polygon([(L.E0 - 300, L.N0 - 125), (L.E0 + 300, L.N0 - 125), (L.E0 + 300, L.N0 - 85), (L.E0 - 300, L.N0 - 85)])).area
    check("Luas yang dinilai sama dengan luas batas (< 1%)", abs(H["luas_m2"] / P.area - 1) < .01, (H["luas_m2"], P.area)); check("Luas sempadan jalan sama dengan hitungan bidang (< 2%, sel 0,5 m)", abs(lr["Sempadan jalan 20 m"]["luas_m2"] / sem - 1) < .02, (lr, sem)); check("Jumlah luas semua kelas sama dengan luas yang dinilai", abs(sum(k["luas_m2"] for k in H["kelas"]) - H["luas_m2"]) < 1 and H["luas_efektif_m2"] < H["luas_m2"] and lr["Genangan"]["luas_m2"] > 100, H)
    k = {x["nama"]: x for x in H["kriteria"]}; check("Nilai rata-rata jarak jalan sesuai rumus (1 - jarak/200)", abs(k["Jarak ke jalan"]["nilai_rata"] - 100 * (1 - k["Jarak ke jalan"]["rata"] / 200)) < 1.5, k); check("Peta kelas tersimpan sebagai poligon berwarna", len(a["result_geojson"]["features"]) >= 3 and all(x["properties"]["warna"] for x in a["result_geojson"]["features"]))
    r = V.enqueue(c, "saring_lahan", [], {**pr, "kriteria": [{**pr["kriteria"][1], "layer_id": "00000000-0000-0000-0000-000000000000"}]}); check("Layer yang tidak ada: gagal dengan nama kriterianya", r["status"] == "failed" and "Jarak ke jalan" in r["message"], r["message"])
    x = spasial.saring(T.TIN.build(np.array([[0, 0, 0], [100, 0, 10], [100, 100, 10], [0, 100, 0.]])), [{"nama": "l", "jenis": "lereng", "bobot": 1, "batas": [[0, 100], [20, 0]]}], [], None, 1); check("Bidang miring 10%: nilai 50 di semua sel", abs(x["nilai_rata"] - 50) < .01 and x["kelas"][2]["persen"] > 99.9, (x["nilai_rata"], x["kelas"]))
    print("== Gorong-gorong")
    # lereng 2% ke timur, tanggul setinggi 3 m di tengah: tanpa gorong tergenang, dengan gorong mengalir
    xs = np.arange(0, 201, 4.); GXx, GYy = np.meshgrid(xs, np.arange(0, 101, 4.)); zt = 10 - .02 * GXx + .0006 * (GYy - 50) ** 2 + np.where((GXx >= 96) & (GXx <= 104), 3, 0); XY = np.column_stack([GXx.ravel(), GYy.ravel(), zt.ravel()]); ti = T.TIN.build(XY); go = [[88., 50., 112., 50.]]; h0, h1 = hidrologi.hitung(ti), hidrologi.hitung(ti, gorong=go)
    check("Tanpa gorong-gorong tanggul membendung; dengan gorong-gorong genangannya hilang", h0["ringkas"]["volume_genangan_m3"] > 100 and h1["ringkas"]["volume_genangan_m3"] < .1 * h0["ringkas"]["volume_genangan_m3"], (h0["ringkas"], h1["ringkas"]))
    js = "const T=require(process.argv[1]),D=JSON.parse(require('fs').readFileSync(0));const M=T.mesin(Float64Array.from(D.v),Uint32Array.from(D.f));console.log(JSON.stringify([null,D.g].map(g=>{const h=M.hidro({gorong:g});return {d:h.D.map(d=>Math.round(d.luas_das*100)/100).sort((a,b)=>b-a),v:h.D.reduce((s,d)=>s+(d.vol||0),0)}})))"
    o = json.loads(subprocess.run(["node", "-e", js, os.path.join(D0, "..", "..", "web", "vt_mesin.js")], input=json.dumps({"v": ti.xyz.ravel().tolist(), "f": ti.tris.ravel().tolist(), "g": go}), capture_output=True, text=True).stdout); w = [sorted((round(x["luas_m2"], 2) for x in z["dta"]), reverse=True) for z in (h0, h1)]
    check("Browser dan worker menghasilkan daerah tangkapan yang sama, dengan dan tanpa gorong-gorong", all(len(o[i]["d"]) == len(w[i]) and max(abs(p - r) for p, r in zip(o[i]["d"], w[i])) < .02 for i in (0, 1)) and abs(o[0]["v"] - h0["ringkas"]["volume_genangan_m3"]) < .1, (o[1]["d"][:4], w[1][:4]))
    check("Ujung di luar surface dilewati tanpa galat", hidrologi.hitung(ti, gorong=[[-50., 0., 50., 50.]])["ringkas"] == h0["ringkas"])
    check("Gorong-gorong disimpan pada surface; isian salah ditolak", one("select surface_gorong(%s, %s)", (sid, json.dumps([[L.E0, L.N0, L.E0 + 10, L.N0]]))) == 1 and len(one("select stats->'gorong' from surfaces where id=%s", (sid,))) == 1); conn.commit()
    try: c.execute("select surface_gorong(%s, '[[1,2,3]]')", (sid,)); salah = ""
    except Exception as ex: salah = str(ex)
    conn.rollback(); check("Isian gorong-gorong tidak lengkap ditolak", "hulu" in salah, salah)
    print("== Blok"); c.execute("reset role"); c.execute("select set_config('request.jwt.claim.sub','',false)")
    bl = q("select id from ref_location where kind <> 'umum' order by code limit 2"); kot = lambda x: f"st_multi(st_transform(st_makeenvelope({677000+x},9309000,{677100+x},9309100,32748),4326))"
    for i, bx in enumerate(bl): c.execute(f"update blok_batas set status='diganti' where location_id=%s and status='berlaku'", (bx["id"],)); c.execute(f"insert into blok_batas(location_id,versi,geom,kelas,metode,tanggal_ukur,status) values (%s,99,{kot(80*i)},'B','gnss_rtk','2026-12-01','berlaku')", (bx["id"],))
    c.execute("update ref_location set project_id=%s where id=%s and project_id is null", (V.PID, bl[0]["id"])); conn.commit(); V.as_user(c, V.U_TL if hasattr(V, "U_TL") else V.U_DP)
    tp = [x for x in q("select * from blok_tumpang(1)") if {str(x["a"]), str(x["b"])} == {str(b["id"]) for b in bl}]; check("Tumpang tindih dua blok 20 x 100 m terbaca 2.000 m2 (< 0,2%)", len(tp) == 1 and abs(float(tp[0]["luas_m2"]) - 2000) < 5, tp)
    rb = one("select blok_ringkas(%s)", (bl[0]["id"],)); check("Ringkasan blok memuat batas, job, surface, dan tumpang tindih", rb["batas"]["kelas"] == "B" and len(rb["tumpang"]) >= 1 and "jumlah" in rb["job"] and isinstance(rb["surface"], list), rb)
    c.execute("reset role"); check("Pemeriksaan integritas tidak lagi salah menuduh laporan pengolahan", "''processing_reports''" in one("select pg_get_functiondef('integritas_periksa()'::regprocedure)") or "'data_handovers', 'report_id', 'processing_reports'" in one("select prosrc from pg_proc where proname='integritas_periksa'"))
print(f"HASIL v3.12.0: {N[0]}/{sum(N)} uji lulus"); sys.exit(N[1] > 0)
