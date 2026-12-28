"""Uji v2.9.2: batas poligon blok berkelas (rollback)."""
import os, uuid, sys, json
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
def anon(): q("reset role"); q("select set_config('request.jwt.claim.sub','',true)"); q("set local role anon")
J = json.dumps
sup(); q("update ref_location set lat = -6.24054, lon = 106.60068 where code = 'BELMONT'"); q("update ref_location set lat = -6.22946, lon = 106.59636 where code = 'BTLPALM'")
e0, n0 = [float(v) for v in one("select st_x(p) || ',' || st_y(p) from (select st_transform(st_setsrid(st_makepoint(106.60068, -6.24054), 4326), 32748) p) z").split(",")]
def kotak(s, de=0, dn=0): h = s / 2; return [dict(no=i + 1, nama=f"P{i + 1}", x=e0 + de + a * h, y=n0 + dn + b * h, z=20.0) for i, (a, b) in enumerate([(-1, -1), (1, -1), (1, 1), (-1, 1)])]
def masuk(**k): return one("select batas_masuk(%s::jsonb)", (J(k),))
check("Lima kelas batas, termasuk kelas S untuk data sintetis", one("select string_agg(kode, '' order by urut) from ref_kelas_batas") == "ABCDS")
as_user(U["dpk1"]); r = masuk(blok="LKR-CEN-BELMONT", kelas="B", metode="gnss_rtk", tanggal_ukur="2026-12-20", epsg=32748, titik=kotak(200), catatan="uji")
check("Data Processing memasukkan batas dari daftar sudut UTM; hasilnya draf versi 1", r["status"] == "draf" and r["versi"] == 1 and r["jumlah_titik"] == 4, r)
check("Luas dihitung sendiri dan sesuai (200 m x 200 m)", abs(float(r["luas_m2"]) - 40000) < 400 and abs(float(r["keliling_m"]) - 800) < 8, r)
b1 = r["id"]; t = q("select nomor, nama, x, lat, lon, z from blok_batas_titik where batas_id = %s order by nomor", (b1,))
check("Sudut batas tersimpan dengan koordinat asal dan lintang bujur", len(t) == 4 and t[0]["nama"] == "P1" and abs(t[0]["x"] - (e0 - 100)) < 0.001 and abs(t[0]["lat"] + 6.2414) < 0.01 and t[0]["z"] == 20.0, t[:1])
check("Draf belum tampil sebagai batas berlaku", len(one("select batas_geojson()")["features"]) == 0 and len(one("select batas_geojson(true)")["features"]) == 1)
x = fails("select batas_sahkan(%s, true)", (b1,)); check("Data Processing tidak bisa mengesahkan", x != "", x)
x = fails("insert into blok_batas (location_id, versi, geom, kelas, metode) select location_id, 9, geom, 'D', 'lain' from blok_batas where id = %s", (b1,)); y = fails("update blok_batas set status = 'berlaku' where id = %s returning id", (b1,))
sup(); check("Tabel batas tidak bisa ditulis langsung, hanya lewat fungsi", x != "" and one("select status from blok_batas where id = %s", (b1,)) == "draf", (x, y))
as_user(U["svk"]); x = fails("select batas_masuk(%s::jsonb)", (J(dict(blok="BELMONT", kelas="D", metode="lain", titik=kotak(50))),)); check("Petugas lapangan tidak memasukkan batas", x != "", x)
as_user(U["sh"]); r = one("select batas_sahkan(%s, true)", (b1,)); g = one("select batas_geojson()")["features"]
check("Section Head mengesahkan; batas menjadi berlaku dan tampil di peta dengan ID lokasi", r["status"] == "berlaku" and len(g) == 1 and g[0]["properties"]["id_lokasi"] == "LKR-CEN-BELMONT" and g[0]["properties"]["kelas"] == "B" and g[0]["geometry"]["type"] == "MultiPolygon", r)
x = fails("select batas_sahkan(%s, true)", (b1,)); check("Batas yang sudah berlaku tidak bisa disahkan ulang", x != "", x)
as_user(U["dpk1"]); r = masuk(blok="BELMONT", kelas="A", metode="total_station", tanggal_ukur="2026-12-27", epsg=32748, titik=kotak(300)); b2 = r["id"]
check("Versi 2: perubahan luas lebih dari 20 persen menjadi temuan", r["versi"] == 2 and any(t["kode"] == "luas_ubah" for t in r["temuan"]), r)
as_user(U["sh"]); one("select batas_sahkan(%s, true)", (b2,)); sup()
check("Setelah versi 2 disahkan: versi 1 berstatus diganti, hanya satu yang berlaku", one("select status from blok_batas where id = %s", (b1,)) == "diganti" and one("select count(*) from blok_batas where status = 'berlaku' and location_id = (select location_id from blok_batas where id = %s)", (b2,)) == 1)
check("Pengesahan tercatat di jejak audit", one("select count(*) from audit_log where table_name = 'blok_batas' and action = 'batas_sahkan'") == 2)
as_user(U["dpk1"]); r = masuk(blok="BTLPALM", kelas="C", metode="foto_udara", epsg=32748, titik=kotak(200, de=200))
check("Batas blok lain yang menimpa: temuan tumpang tindih dan titik pusat di luar batas", {"tumpang", "pusat"} <= {t["kode"] for t in r["temuan"]} and "LKR-CEN-BELMONT" in J(r["temuan"]), r["temuan"])
b3 = r["id"]; as_user(U["sh"]); x = fails("select batas_sahkan(%s, false)", (b3,)); r = one("select batas_sahkan(%s, false, 'salah blok')", (b3,))
check("Menolak draf wajib memakai alasan", x != "" and r["status"] == "ditolak", (x, r))
as_user(U["dpk1"]); p = kotak(200); silang = [dict(x=t["x"], y=t["y"]) for t in (p[0], p[2], p[1], p[3])]; sup(); dobel = one("select code from ref_location group by 1 having count(*) > 1 limit 1"); as_user(U["dpk1"])
G = [("urutan sudut membuat garis memotong diri", dict(blok="BELMONT", kelas="D", metode="lain", epsg=32748, titik=silang)), ("kurang dari 3 sudut", dict(blok="BELMONT", kelas="D", metode="lain", epsg=32748, titik=p[:2])),
     ("koordinat UTM diberi EPSG 4326", dict(blok="BELMONT", kelas="D", metode="lain", epsg=4326, titik=p)), ("EPSG tidak dikenal", dict(blok="BELMONT", kelas="D", metode="lain", epsg=99999, titik=p)),
     ("kelas A tanpa tanggal ukur", dict(blok="BELMONT", kelas="A", metode="gnss_rtk", epsg=32748, titik=p)), ("kelas B dengan metode digitasi", dict(blok="BELMONT", kelas="B", metode="digitasi_peta", tanggal_ukur="2026-12-01", epsg=32748, titik=p)),
     ("kelas S dengan metode ukur", dict(blok="BELMONT", kelas="S", metode="gnss_rtk", epsg=32748, titik=p)), ("blok tidak ada", dict(blok="TIDAKADA", kelas="D", metode="lain", epsg=32748, titik=p)),
     ("kode blok ganda", dict(blok=dobel, kelas="D", metode="lain", epsg=32748, titik=p)), ("kelas tidak dikenal", dict(blok="BELMONT", kelas="Z", metode="lain", epsg=32748, titik=p)), ("job tidak ada", dict(blok="BELMONT", kelas="D", metode="lain", epsg=32748, titik=p, job="XX-000"))]
gagal = [n for n, d in G if fails("select batas_masuk(%s::jsonb)", (J(d),)) == ""]
check("Sebelas masukan keliru ditolak dengan pesan (urutan sudut, EPSG, kelas, blok, job)", not gagal, gagal)
ll = q("select lat, lon from blok_batas_titik where batas_id = %s order by nomor", (b2,)); ring = [[t["lon"], t["lat"]] for t in ll] + [[ll[0]["lon"], ll[0]["lat"]]]
r = masuk(blok="BELMONT", kelas="D", metode="digitasi_peta", geojson=dict(type="Feature", properties={}, geometry=dict(type="Polygon", coordinates=[ring])))
check("Masukan GeoJSON (WGS84) diterima dan luasnya sama dengan sumbernya", r["status"] == "draf" and abs(float(r["luas_m2"]) - 90000) < 900, r)
as_user(U["sh"]); x = fails("select batas_sintetis_buat()"); y = fails("select batas_sintetis_hapus()"); check("Data sintetis hanya bisa dibuat dan dihapus admin database", x != "" and y != "", (x, y))
sup(); r = one("select batas_sintetis_buat()"); s = q("select count(*) n, count(*) filter (where status = 'berlaku' and metode = 'sintetis') ok, min(jumlah_titik) a, max(jumlah_titik) b from blok_batas where kelas = 'S'")[0]
check("Data sintetis: satu batas kelas S per blok yang punya titik pusat dan belum punya batas", r["dibuat"] >= 1 and s["n"] == r["dibuat"] == s["ok"] and s["a"] >= 7 and s["b"] <= 11 and one("select count(*) from blok_batas where kelas = 'S' and location_id = (select location_id from blok_batas where id = %s)", (b2,)) == 0, (r, s))
check("Dijalankan ulang tidak menggandakan", one("select batas_sintetis_buat()")["dibuat"] == 0)
n = one("select batas_sintetis_hapus()"); check("Hapus sintetis hanya membuang kelas S; batas hasil ukur tetap", n == r["dibuat"] and one("select count(*) from blok_batas where kelas = 'S'") == 0 and one("select status from blok_batas where id = %s", (b2,)) == "berlaku")
anon(); x = fails("select count(*) from blok_batas"); y = fails("select batas_geojson()"); z = fails("select count(*) from ref_kelas_batas"); sup(); check("Tanpa login tidak ada yang terbaca", x != "" and y != "" and z != "", (x, y, z))
c.execute(open(os.path.join(os.path.dirname(__file__), "..", "..", "supabase", "60_v292.sql")).read())
check("Skrip dijalankan ulang: data batas tetap, tercatat di buku migrasi", one("select status from blok_batas where id = %s", (b2,)) == "berlaku" and one("select count(*) from skema_migrasi where nomor = 60") == 1)
c.rollback(); print("HASIL v2.9.2: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
