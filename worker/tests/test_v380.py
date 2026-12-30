"""Uji v3.8.0: parameter tepi surface, uji titik cek, catatan ukur ulang berikut hak aksesnya (rollback), dan kesamaan pengupasan tepi browser dengan worker."""
import json, os, subprocess, sys, uuid
import numpy as np, psycopg
D0 = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [os.path.join(D0, "tools"), os.path.dirname(D0)]
src = open(os.path.join(D0, "test_v350.py")).read().split('sup(); print("== Aturan ==")')[0]
exec(src)
sup(); check("Migrasi 71 tercatat", one("select count(*) from skema_migrasi where nomor = 71") == 1)
v = lambda p: one("select param_periksa('terrain', %s)", (json.dumps(p),))
as_user(U["sh"]); a, b = v({"tepi_sisi_maks": 18, "tepi_sudut_maks": 150}), v({"tepi_sudut_maks": 60})
check("Batas tepi dikenali, sudut di bawah 91 derajat ditolak", a["sah"] and not b["sah"], b["masalah"])
j, pid = job("IRD", "SO", "PROJ"); sup(); s = uuid.uuid4(); q("insert into surfaces(id,project_id,name,kind,source_file_ids,crs_epsg,stage) values (%s,%s,'S380','EG','{}',32748,'processed') returning 1", (s, pid))
T = [{"no": f"C{i}", "e": E0 + i, "n": N0, "z": 10, "zs": 10 + (.05 if i % 2 else -.05)} for i in range(40)]
def simpan(iv, titik=T, u="dpk1"): as_user(U[u]); i = uuid.uuid4(); x = fails("select uji_surface_simpan(%s)", (json.dumps({"id": str(i), "surface_id": str(s), "interval": iv, "titik": titik}),)); return i, x
i1, x = simpan(.5); r = q("select * from uji_surface where id=%s", (i1,)); check("Titik cek: RMSEz 0,05, LE90 0,0825, kelas 1 pada interval 0,5 m", x == "" and float(r[0]["rmse_m"]) == .05 and float(r[0]["le90_m"]) == .0825 and r[0]["kelas"] == "1" and r[0]["jumlah"] == 40, x or r)
K = [one("select kelas from uji_surface where id=%s", (simpan(iv)[0],)) for iv in (.165, .12, .07, .06)]; check("Kelas menurut interval: 1, 2, 3, luar", K == ["1", "2", "3", "luar"], K)
check("Data Processing tidak bisa menulis atau mengubah tabel langsung", all(fails(z) for z in ("insert into uji_surface(surface_id,project_id,interval_m,jumlah,rmse_m,le90_m,kelas,titik) values (gen_random_uuid(),gen_random_uuid(),1,1,0,0,'1','[]')", "update uji_surface set le90_m = 0 returning 1", "delete from catatan_terrain returning 1")))
check("Titik tanpa elevasi surface ditolak", simpan(.5, [{"no": "1", "e": 1, "n": 1, "z": 1}])[1] != ""); check("Surveyor tidak bisa menyimpan uji", "Data Processing" in simpan(.5, u="svk")[1])
as_user(U["svk"]); check("Surveyor tidak melihat uji surface yang bukan dari job-nya", len(q("select 1 from uji_surface")) == 0)
def cat(bentuk, u="dpk1", **k): as_user(U[u]); return fails("select catatan_terrain_simpan(%s)", (json.dumps({"surface_id": str(s), "jenis": "titik", "bentuk": bentuk, "e": E0 + 5, "n": N0 + 5, **k}),))
check("Catatan titik dan area tersimpan", cat([[E0, N0]], uraian="tepi saluran") == "" and cat([[E0, N0], [E0 + 9, N0], [E0, N0 + 9]], jenis="celah") == ""); check("Bentuk dua titik dan jenis asing ditolak", cat([[1, 1], [2, 2]]) != "" and cat([[1, 1]], jenis="lain") != ""); check("Surveyor tidak bisa membuat catatan", cat([[E0, N0]], u="svk") != "")
as_user(U["dpk1"]); C = q("select nomor, status, lat, lon from catatan_terrain where surface_id=%s order by nomor", (s,)); check("Nomor urut dan posisi peta terisi", [c["nomor"] for c in C] == [1, 2] and -7 < C[0]["lat"] < -5 and 105 < C[0]["lon"] < 108, C)
as_user(U["svk"]); check("Draf tidak terlihat PIC", len(q("select 1 from catatan_terrain")) == 0)
as_user(U["dpk1"]); n = one("select catatan_terrain_kirim(%s, %s)", (s, j)); y = fails("select catatan_terrain_kirim(%s, %s)", (s, j)); check("Dua catatan terkirim sekali, kirim ulang tanpa draf ditolak", n == 2 and "belum dikirim" in y, (n, y))
as_user(U["svk"]); N_ = q("select title, body from notifications where kind='ukur_ulang' and user_id=%s", (U["svk"],)); L_ = q("select id, status from catatan_terrain order by nomor"); check("PIC menerima kabar berisi koordinat dan melihat catatannya", len(N_) == 1 and "2 titik" in N_[0]["title"] and f"E {E0+5:.2f}" in N_[0]["body"] and len(L_) == 2, N_)
check("PIC menutup catatan, tidak bisa membatalkan", fails("select catatan_terrain_tutup(%s, true)", (L_[1]["id"],)) != "" and one("select catatan_terrain_tutup(%s)", (L_[0]["id"],)) == "selesai")
as_user(U["sh"]); check("Job di luar proyek surface ditolak", "proyek surface" in fails("select catatan_terrain_kirim(%s, %s)", (s, uuid.uuid4())))
anon(); check("Tanpa masuk akun: tabel dan fungsi tertutup", all(fails(z) for z in ("select 1 from uji_surface", "select 1 from catatan_terrain", "select uji_surface_simpan('{}')", "select catatan_terrain_simpan('{}')", "select catatan_terrain_kirim(gen_random_uuid(), gen_random_uuid())", "select catatan_terrain_tutup(gen_random_uuid())")))
sup(); check("Semua tabel baru ber-RLS dan punya arti di kamus data", one("select count(*) from pg_class where relname in ('uji_surface','catatan_terrain') and relrowsecurity and obj_description(oid) is not null") == 2)
# pengupasan tepi: browser = worker, dan celah di tengah tidak berlubang
import lapangan_terrain as LP
from lgip_worker import civil3d, terrain as TR
t, _ = LP.survei(0, 11, kotor=False); P = np.array([(e, nn, z) for _, nn, e, z, k in t if k == "x" and not (np.hypot(e - LP.E0 - 20, nn - LP.N0 + 60) < 25)]); tin = TR.TIN.build(P)
lx = "/tmp/uji380.xml"; open(lx, "wb").write(civil3d.write_landxml(name="k", xyz=tin.xyz, tris=tin.tris, epsg=32748, vdatum="x", project="p", points=None, breaklines=None, boundary=None, description=""))
js = "const T=require(process.argv[1]),L=T.landxml(require('fs').readFileSync(process.argv[2],'utf8')),M=T.mesin(Float64Array.from(L.v),Uint32Array.from(L.f));console.log(JSON.stringify([[18,0],[10,0],[0,150],[12,130]].map(p=>{const r=M.kupas(...p);return [r.n,r.luas]})))"
R = json.loads(subprocess.run(["node", "-e", js, os.path.join(D0, "..", "..", "web", "vt_mesin.js"), lx], capture_output=True, text=True).stdout); d = civil3d.read_landxml(open(lx, "rb").read())["surfaces"][0]; tt = TR.TIN(d["xyz"], d["tris"]); a2 = tt.tri_geom()[0]
W = [(int(m.sum()), float(a2[m].sum())) for m in (TR.kupas_tepi(tt.xyz, tt.tris, *p) for p in ((18, 0), (10, 0), (0, 150), (12, 130)))]; check("Pengupasan tepi di browser sama dengan worker", all(x[0] == y[0] and abs(x[1] - y[1]) < .01 for x, y in zip(R, W)) and W[0][0] > 5, (R, W))
r2 = TR.TIN.build(P, tepi_sisi=18); r3 = TR.TIN.build(P, max_edge=18); check("Celah di tengah tetap tertutup dengan batas tepi, berlubang dengan batas lama", np.isfinite(r2.z_at(np.array([LP.E0 + 20.]), np.array([LP.N0 - 60.])))[0] and not np.isfinite(r3.z_at(np.array([LP.E0 + 20.]), np.array([LP.N0 - 60.])))[0] and len(r2.tris) < len(tin.tris), (len(tin.tris), len(r2.tris), len(r3.tris)))
c.rollback(); print("HASIL v3.8.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
