"""Uji v3.5.0 (paket 2.1): syarat data per jenis pekerjaan, daftar patok dari kode, selisih stakeout, titik rencana wajib, titik kontrol, usulan batas (rollback)."""
import os, uuid, sys, json
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
def anon(): q("reset role"); q("select set_config('request.jwt.claim.sub','',true)"); q("set local role anon")
def job(objek, tipe, klas="TOP"):
    as_user(U["sh"]); wo = one("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values (%s,'LAC','B','W350',%s) returning id", (f"wo {objek}{tipe}", L["CRESTWD"]))
    j = uuid.uuid4(); q("insert into assignments(id,title,assigned_to,location_id,target_area_ha,due_date,work_order_id,klas,tipe,objek,bagian) values (%s,'job 350',%s,%s,1,'2030-12-30',%s,%s,%s,%s,'uji') returning 1", (j, U["svk"], L["CRESTWD"], wo, klas, tipe, objek))
    sup(); return j, one("select project_id from assignments where id=%s", (j,))
def berkas(j, pid, nama, titik=(), fmt="CSV", peran="ukur", stage="processed", induk=None, meta=None, lolos=True):
    sup(); f = uuid.uuid4(); q("insert into survey_files(id,project_id,assignment_id,parent_file_id,file_name,format,storage_path,size_bytes,stage,peran,survey_date,metadata) values (%s,%s,%s,%s,%s,%s,%s,1000,%s,%s,'2026-12-30',%s) returning 1", (f, pid, j, induk, nama, fmt, f"u/{f}", stage, peran, json.dumps(meta or {})))
    for no, x, y, z, k in titik: q("insert into survey_points(project_id,file_id,stage,point_no,easting,northing,elevation,code) values (%s,%s,%s,%s,%s,%s,%s,%s) returning 1", (pid, f, stage, no, x, y, z, k))
    if lolos and stage != "raw": q("update survey_files set stage='validated' where id=%s returning 1", (f,))
    return f
def hasil(j, u="dpk1"): as_user(U[u]); r = {x["k"]: x for x in one("select hasil_job(%s)", (j,))["daftar"]}; sup(); return r
def mulai(j):
    as_user(U["svk"]); x = fails("select catat_aktivitas(%s)", (json.dumps({"id": str(uuid.uuid4()), "assignment_id": str(j), "jenis": "mulai", "alat_lain": "alat uji"}),)); sup(); return x
E0, N0 = 677000.0, 9309000.0
KOTAK = [("1", E0, N0, 10, "pbe"), ("2", E0 + 100, N0, 10, "pbn"), ("3", E0 + 100, N0 + 50, 10, "bt"), ("4", E0, N0 + 50, 10, "pbk")]
sup(); print("== Aturan ==")
check("Migrasi 69 tercatat", one("select count(*) from skema_migrasi where nomor = 69") == 1)
K = {r["code"]: r["batas"] for r in q("select code, batas from survey_code_dictionary where batas is not null")}
check("Kode patok, sengketa, dan batas desa sesuai keputusan", K == {"pbe": "patok", "pbn": "patok", "pbr": "patok", "pbk": "patok", "bt": "patok", "pbs": "sengketa", "bds": "desa"}, K)
R = {(r["objek"], r["sifat"], r["arah"], r["k"]): r for r in q("select * from ref_job_syarat")}
check("Titik rencana wajib untuk stakeout IRD, STR, STM, LBD, dan aturan umum; tidak wajib untuk bouwplank", all(R[(o, "stakeout", "input", "titik")]["wajib"] for o in ("IRD", "STR", "STM", "LBD", "*")) and not R[("BWP", "stakeout", "input", "titik")]["wajib"])
check("Tidak ada data kerja lain yang menahan job", not [k for k, r in R.items() if k[2] == "input" and r["wajib"] and k[3] != "titik"])
check("Serah terima meminta peta, berita acara, titik kontrol, dan selisih", all({"data", "selisih", "peta", "ba", "kontrol"} == {k[3] for k in R if k[:3] == (o, "stakeout", "hasil")} for o in ("STR", "STM")))

check("Serah terima lewat stakeout memakai berita acara serah terima", {r["objek"]: r["kode"] for r in q("select objek, kode from ref_ba where sifat='stakeout' and objek in ('STR','STM')")} == {"STR": "BA-PROJ-02", "STM": "BA-PROJ-03"})

print("== Batas lahan ==")
j, pid = job("LBD", "SM", "LAC"); h = hasil(j); check("Belum ada data: daftar patok belum ada dan ditandai dihitung LGIP", not h["data"]["ada"] and h["data"]["cara"] == "hitung" and h["data"]["wajib"], h["data"])
f0 = berkas(j, pid, "ukur.csv", stage="raw"); berkas(j, pid, "detail.csv", [(str(i), E0 + i, N0 + i, 10, "x") for i in range(20)], induk=f0)
h = hasil(j); as_user(U["dpk1"]); r = one("select job_result(%s)", (j,)); check("Titik detail tanpa kode patok tidak menjadi patok", not h["data"]["ada"] and "Baru 0" in h["data"]["isi"] and r["patok"] == 0 and "baris" not in r and "luas_m2" not in r, (h["data"], r.get("patok")))
sup(); check("Tanpa patok: poligon ukur tidak terbentuk", one("select poligon_ukur(%s)", (j,)) is None)
berkas(j, pid, "patok.csv", KOTAK + [("5", E0 + 50, N0 + 90, 10, "pbs"), ("6", E0 - 50, N0, 10, "bds"), ("7", E0 + 10, N0 + 10, 10, "x")])
h = hasil(j); as_user(U["dpk1"]); r = one("select job_result(%s)", (j,))
check("Empat patok membentuk luas 5.000 m2; sengketa, desa, dan detail tidak ikut", h["data"]["ada"] and h["data"]["isi"].startswith("4 patok") and r["patok"] == 4 and float(r["luas_m2"]) == 5000 and r["sah"], (h["data"], r["patok"], r.get("luas_m2")))
check("Titik sengketa dan batas desa ditampilkan terpisah", sorted((x["kode"], x["peran"]) for x in r["lain"]) == [("bds", "desa"), ("pbs", "sengketa")], r["lain"])
check("Usulan batas tidak wajib dan belum ada", not h["batas_draf"]["wajib"] and not h["batas_draf"]["ada"])
as_user(U["svk"]); a = fails("select patok_usul_batas(%s)", (j,)); as_user(U["dpk1"]); b = fails("select patok_usul_batas(%s,'digitasi_peta')", (j,)); u = one("select patok_usul_batas(%s)", (j,)); c2 = fails("select patok_usul_batas(%s)", (j,)); sup()
bb = q("select kelas, status, metode, epsg_asal, jumlah_titik, luas_m2, job_id, tanggal_ukur::text t from blok_batas where id=%s", (u["id"],))[0]
check("Usulan masuk sebagai draf kelas B, terikat job, dengan empat sudut", (bb["kelas"], bb["status"], bb["metode"], bb["epsg_asal"], bb["jumlah_titik"], bb["job_id"], bb["t"]) == ("B", "draf", "gnss_rtk", 32748, 4, j, "2026-12-30") and abs(float(bb["luas_m2"]) - 5000) < 25, bb)
check("Surveyor ditolak, cara ukur di luar pilihan ditolak, usulan kedua ditolak", "Data Processing" in a and "cara ukur" in b and "sudah ada" in c2, (a, b, c2))
check("Batas yang berlaku tidak berubah oleh usulan", one("select count(*) from blok_batas where job_id=%s and status='berlaku'", (j,)) == 0); h = hasil(j); check("Hasil menyebut draf", h["batas_draf"]["ada"] and h["batas_draf"]["isi"].startswith("Draf, 0,5"), h["batas_draf"])
j, pid = job("LBD", "SM", "LAC"); berkas(j, pid, "silang.csv", [KOTAK[0], ("2", *KOTAK[2][1:]), ("3", *KOTAK[1][1:]), KOTAK[3]]); as_user(U["dpk1"]); check("Garis batas berpotongan: usulan ditolak", "berpotongan" in fails("select patok_usul_batas(%s)", (j,)))
j, pid = job("LBD", "SM", "LAC"); berkas(j, pid, "tidak_lolos.csv", KOTAK, lolos=False); check("Patok dari berkas yang belum lolos QA/QC tidak dihitung", not hasil(j)["data"]["ada"])
berkas(j, pid, "patok_manual.csv", meta={"luaran": "data"}); check("Tanpa titik berkode, daftar patok yang diunggah tetap diterima", hasil(j)["data"]["ada"])

print("== Stakeout ==")
REN = [("P1", E0, N0, 10, ""), ("P2", E0 + 10, N0, 10, ""), ("P3", E0 + 20, N0, 10, "")]
for o in ("IRD", "STR", "STM", "LBD", "MC0"):
    j, pid = job(o, "SO", "PROJ"); x = mulai(j); st = one("select kerja #>> '{lapangan,mulai}' from assignments where id=%s", (j,)); berkas(j, pid, "rencana.csv", REN, peran="rencana", stage="raw"); y = mulai(j)
    check(f"{o}: tanpa titik rencana ditolak mulai, sesudah ada bisa mulai", "itik rencana" in x and "belum ada" in x and st is None and y == "", (x, y))
    h = hasil(j); check(f"{o}: selisih belum lengkap sebelum ada data ukur", not h["selisih"]["ada"] and h["selisih"]["wajib"] and h["selisih"]["isi"].startswith("0 dari 3") and not h["data"]["ada"], h["selisih"])
    berkas(j, pid, "pasang.csv", [("P1", E0 + .005, N0, 10.005, "pbn"), ("P2", E0 + 10, N0 + .03, 10, "pbn"), ("BM1", E0, N0, 10, "bm")]); h = hasil(j); check(f"{o}: dua dari tiga titik", h["selisih"]["isi"].startswith("2 dari 3") and not h["selisih"]["ada"] and h["data"]["ada"] and h["data"]["isi"].startswith("2 titik"), (h["selisih"], h["data"]))
    berkas(j, pid, "pasang2.csv", [("99", E0 + 20.01, N0, 10, "pbn")]); h = hasil(j); as_user(U["dpk1"]); r = one("select job_result(%s)", (j,)); sup()
    check(f"{o}: lengkap, selisih terbesar 3,0 cm, sama dengan register di Ruang Olah", h["selisih"]["ada"] and "3,0 cm" in h["selisih"]["isi"] and r["rencana"] == 3 and r["terukur"] == 3 and float(r["dh_maks"]) == 3 and [b["cara"] for b in r["baris"]] == ["nomor", "nomor", "terdekat"], (h["selisih"], r.get("dh_maks")))
j, pid = job("STR", "SO", "PROJ"); berkas(j, pid, "r.csv", REN, peran="rencana", stage="raw"); berkas(j, pid, "kontur.dxf", fmt="DXF", meta={"product": "contours"}); h = hasil(j)
check("Berkas turunan surface tidak dihitung sebagai peta serah terima", not h["peta"]["ada"], h["peta"]); berkas(j, pid, "peta.dxf", fmt="DXF", meta={"luaran": "peta", "kategori": "gambar"}); berkas(j, pid, "ba.pdf", fmt="PDF", peran="berita_acara", stage="raw"); q("insert into ba_terbit(kode,sidik,nomor,jenis,tanggal,assignment_id,oleh,pihak) select upper(substr(md5(%s),1,12)), md5(%s)||md5(%s), 'BA-UJI/'||job_code, 'Serah terima', current_date, id, assigned_to, (select jsonb_agg(jsonb_build_object('n',x,'j',x,'ttd',true)) from unnest(array['PIC','Project']) x) from assignments where id=%s", (str(j), str(j), str(j), j)); h = hasil(j)
check("Peta yang diunggah dan berita acara dari surveyor dikenali", h["peta"]["ada"] and h["ba"]["ada"] and h["ba"]["cara"] == "lapangan", (h["peta"], h["ba"]))
as_user(U["sh"]); one("select set_izin_koordinat(true,'Surat IT uji 350')"); sup(); q("insert into titik_kontrol(region_id,location_id,nama,jenis,e,n,z,epsg) select region_id,id,'BM-UJI-350','bm',677000,9309000,10,32748 from ref_location where id=%s returning 1", (L["CRESTWD"],)); t = one("select id from titik_kontrol where nama='BM-UJI-350'")
as_user(U["svk"]); one("select kontrol_serah(%s,%s::uuid[])", (j, [str(t)])); x = fails("select kontrol_serah(%s,%s::uuid[])", (j, [str(uuid.uuid4())])); h = hasil(j); check("Titik kontrol yang diserahkan tercatat; titik tak dikenal ditolak", h["kontrol"]["ada"] and "BM-UJI-350" in h["kontrol"]["isi"] and "tidak ditemukan" in x, (h["kontrol"], x))
k = one("select hasil_kurang(%s)", (j,)); check("Yang masih kurang tinggal daftar terpasang dan selisih", sorted(k) == ["Daftar koordinat terpasang", "Selisih rencana terhadap terpasang"], k)
j, pid = job("BWP", "SO", "PROJ"); check("Bouwplank tetap bisa dimulai tanpa titik rencana", mulai(j) == ""); h = hasil(j); check("Bouwplank: selisih tidak wajib", not h["selisih"]["wajib"])
j, pid = job("IRD", "SO", "PROJ"); q("update assignments set kerja = '{\"lapangan\":{\"mulai\":\"2026-12-29T01:00:00Z\"}}', status='in_progress' where id=%s returning 1", (j,)); check("Job yang sudah berjalan sebelum aturan ini tidak tertahan", mulai(j) == "")

print("== Data dan jaringan ==")
j, pid = job("UTL", "SM", "ENG"); f0 = berkas(j, pid, "u.csv", stage="raw"); berkas(j, pid, "u_olah.csv", [("1", E0, N0, 1, "x")], induk=f0); h = hasil(j); check("Titik olahan tidak dihitung sebagai data utilitas", not h["data"]["ada"], h["data"])
check("Utilitas tanpa spesifikasi tetap bisa dimulai, tetapi diingatkan", mulai(j) == "" and "Spesifikasi" in one("select input_kurang(%s)", (j,)))
as_user(U["dpk1"]); one("select set_spek(%s,%s)", (j, json.dumps({"jenis_utilitas": "air bersih", "lain": "x"}))); sup(); check("Spesifikasi menerima jenis utilitas, menolak isian tak dikenal", one("select spek from assignments where id=%s", (j,)) == {"jenis_utilitas": "air bersih"})
anon(); a = [fails(s) for s in ("select pasangan_rencana('%s')" % j, "select kontrol_serah('%s','{}')" % j, "select patok_usul_batas('%s')" % j)]; as_user(U["dpk1"]); b = fails("select pasangan_rencana('%s')" % j); sup(); check("Tamu tidak bisa memanggil fungsi baru; hitungan dalam tidak terbuka untuk pengguna", all(a) and bool(b), (a, b))
c.rollback(); print("HASIL v3.5.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
