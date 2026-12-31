"""Uji v2.6.0 — Prakiraan: realisasi otomatis dari berkas ukur dan hasil olah, cuaca dari laporan harian,
prakiraan selesai, potensi terlambat, produktivitas. Semua fungsi hanya membaca (rollback)."""
import os, uuid, sys, json, datetime as dt
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
hari = one("select (now() at time zone 'Asia/Jakarta')::date"); H = lambda n: hari + dt.timedelta(days=n)
as_user(U["sh"]); q("select set_scope(%s,'pic',%s)", (L["CRESTWD"], [P["svk"]]))
def job(typ, obj, tenggat, to="svk", loc="CRESTWD", terima_=True, **k):
    as_user(U["sh"]); i = uuid.uuid4(); d = dict(id=i, title=obj, object_name=obj, job_type=typ, category="lapangan", assigned_to=U[to], location_id=L[loc], due_date=tenggat, work_date=H(-3)); d.update(k)
    q(f"insert into assignments({','.join(d)}) values ({','.join(['%s'] * len(d))})", list(d.values()))
    if terima_: as_user(U[to]); q("select accept_job(%s)", (i,))
    return i
pj = lambda j: one("select project_id from assignments where id=%s", (j,))
def kirim(j, nama, pts, tgl, by="svk"):
    as_user(U[by]); h = uuid.uuid4(); q("insert into data_handovers(id,client_id,project_id,assignment_id,from_user,survey_date) values (%s,%s,%s,%s,%s,%s)", (h, h, pj(j), j, U[by], tgl))
    f = one("insert into survey_files(project_id,file_name,format,storage_path,stage,assignment_id,handover_id,peran,survey_date) values (%s,%s,'CSV',%s,'raw',%s,%s,'ukur',%s) returning id", (pj(j), nama, f"raw/{uuid.uuid4()}.csv", j, h, tgl))
    sup()
    for p in pts: q("insert into survey_points(file_id,project_id,stage,point_no,easting,northing,elevation,code) values (%s,%s,'raw',%s,%s,%s,%s,%s)", (f, pj(j), *p))
    return f, h
def lapor(j, tgl, titik, ha, cuaca, by="svk", kat=None, ket=None):
    sup(); q("insert into field_reports(client_id,assignment_id,user_id,report_date,activities,points_collected,area_ha,weather,obstacle_category,obstacles) values (%s,%s,%s,%s,'ukur',%s,%s,%s,%s,%s)", (uuid.uuid4(), j, U[by], tgl, titik, ha, cuaca, kat, ket))
E0, N0 = 675000.0, 9306000.0
kisi = lambda n, d: [(str(i * n + k), E0 + i * d, N0 + k * d, 40.0, "x") for i in range(n) for k in range(n)]      # n x n titik, jarak d meter
PR = lambda: (as_user(U["sh"]) or one("select prakiraan()")); JB = lambda R, j: next(x for x in R["job"] if x["id"] == str(j))

# --- 1. realisasi otomatis
a = job("topografi", "Blok A", H(10), target_area_ha=4)
f1, h1 = kirim(a, "h1.csv", kisi(6, 20), H(-2)); lapor(a, H(-2), 30, 0.9, "Cerah")          # 36 titik, 100 x 100 m = 1 ha
f2, h2 = kirim(a, "h2.csv", [(str(900 + i), E0 + 100 + i * 20, N0 + k * 20, 40.0, "x") for i in range(1, 6) for k in range(6)], H(-1)); lapor(a, H(-1), 28, 0.8, "Hujan")   # 30 titik, melebar ke 200 m
as_user(U["sh"]); r = one("select realisasi_job(%s)", (a,))
check("Titik terkirim dan laporan harian dihitung dari berkas ukur; ketikan diabaikan", r["kirim"]["titik"] == 66 and r["kirim"]["berkas"] == 2 and r["ketik"]["titik"] == 66, r)
check("Luas terkirim dari sebaran titik (200 x 100 m = 2 ha)", abs(r["kirim"]["luas_ha"] - 2.0) < 0.01, r["kirim"]); check("Luas laporan harian dihitung per hari ukur", 1.5 < r["ketik"]["luas_ha"] <= 2.0, r["ketik"])
check("Belum diolah: sumber realisasi adalah kiriman PIC", r["sumber"] == "kirim" and r["satuan"] == "ha" and abs(r["nilai"] - 2.0) < 0.01, r)
check("Rincian harian: 2 hari, titik per tanggal ukur", [(x["tgl"], x["titik_kirim"]) for x in r["harian"]] == [(str(H(-2)), 36), (str(H(-1)), 30)], r["harian"])
sup(); k1 = one("insert into survey_files(project_id,file_name,format,storage_path,stage,assignment_id,parent_file_id,version) values (%s,'o1.csv','CSV','p/o1','processed',%s,%s,1) returning id", (pj(a), a, f1))
for p in kisi(6, 20)[:30]: q("insert into survey_points(file_id,project_id,stage,point_no,easting,northing,elevation,code) values (%s,%s,'processed',%s,%s,%s,%s,%s)", (k1, pj(a), *p))
k2 = one("insert into survey_files(project_id,file_name,format,storage_path,stage,assignment_id,parent_file_id,version) values (%s,'o2.csv','CSV','p/o2','processed',%s,%s,2) returning id", (pj(a), a, f1))
for p in kisi(6, 20)[:34]: q("insert into survey_points(file_id,project_id,stage,point_no,easting,northing,elevation,code) values (%s,%s,'processed',%s,%s,%s,%s,%s)", (k2, pj(a), *p))
q("insert into qaqc_runs(project_id,file_id,total_points,result,assignment_id) values (%s,%s,34,'pass',%s)", (pj(a), k2, a))
as_user(U["sh"]); r = one("select realisasi_job(%s)", (a,)); check("Sudah diolah: memakai versi olah terakhir saja", r["olah"]["titik"] == 34 and r["olah"]["berkas"] == 1 and r["olah"]["qa"] == "lolos" and r["sumber"] == "olah", r)
check("Kiriman PIC dan hasil olah tampil berdampingan", r["kirim"]["titik"] == 66 and r["olah"]["titik"] == 34)
sup(); q("update data_handovers set status='dikembalikan' where id=%s", (h2,)); as_user(U["sh"]); r = one("select realisasi_job(%s)", (a,)); check("Kiriman yang dikembalikan tidak dihitung", r["kirim"]["titik"] == 36 and r["kirim"]["berkas"] == 1, r["kirim"]); sup(); q("update data_handovers set status='diterima' where id=%s", (h2,))

# --- 2. cuaca dari laporan harian dan catatan
as_user(U["sh"]); hr = {x["tgl"]: x for x in one("select realisasi_job(%s)", (a,))["harian"]}
check("Cuaca dibaca dari laporan harian PIC", hr[str(H(-2))]["cuaca"] == "Cerah" and not hr[str(H(-2))]["hujan"] and hr[str(H(-1))]["cuaca"] == "Hujan" and hr[str(H(-1))]["hujan"], hr)
sup(); q("insert into aktivitas(id,user_id,assignment_id,tahap,jenis,tanggal,at,kegiatan,kendala_kategori,kendala) values (gen_random_uuid(),%s,%s,'olah','kegiatan',%s,now(),'Olah data','cuaca','Data hari ini sedikit')", (U["dpk1"], a, H(0)))
q("insert into aktivitas(id,user_id,assignment_id,tahap,jenis,tanggal,at,kegiatan) values (gen_random_uuid(),%s,%s,'lapangan','kegiatan',%s,now(),'Menunggu, gerimis sejak pagi')", (U["svk"], a, H(-4)))
as_user(U["sh"]); hr = {x["tgl"]: x for x in one("select realisasi_job(%s)", (a,))["harian"]}
check("Kendala cuaca dari catatan Data Processing terbaca", hr[str(H(0))]["hujan"] and not hr[str(H(0))]["dari_catatan"], hr.get(str(H(0)))); check("Kata hujan atau gerimis di catatan bebas ditandai sebagai dari catatan", hr[str(H(-4))]["hujan"] and hr[str(H(-4))]["dari_catatan"], hr.get(str(H(-4))))

# --- 3. prakiraan, potensi terlambat
b = job("stake_out", "Kavling B", H(-1), target_points=100)                                    # tenggat lewat, belum ada data
jc = job("stake_out", "Kavling C", H(20), target_points=40, terima_=False)                        # belum diterima
d = job("bm_kontrol", "BM D", H(30), target_points=10); kirim(d, "bm.csv", kisi(2, 50), H(-1)); lapor(d, H(-1), 4, 0, "Cerah")   # 4 dari 10 titik dalam 1 hari
e = job("topografi", "Blok E", H(15), target_area_ha=2); as_user(U["sh"]); q("select hold_job(%s,true,%s)", (e, "Menunggu izin warga"))
R = PR(); x = JB(R, a)
check("Job A: laju dari realisasi otomatis", x["dasar"] == "laju" and x["hari_kerja"] == 2 and x["hari_hujan"] >= 1 and x["realisasi"]["sumber"] == "olah" and x["laju"] > 0 and x["selesai"] and x["cepat"] <= x["selesai"] <= x["lambat"], x)
check("Job A: hari hujan disebut sebagai sebab", any("hari hujan" in s for s in x["sebab"]), x["sebab"])
x = JB(R, b); check("Job B: tenggat lewat tanpa data = terlambat, dengan sebab", x["risiko"] == "telat" and x["telat_hari"] >= 1 and "Belum ada pengukuran tercatat" in x["sebab"] and x["dasar"] == "standar", x)
x = JB(R, jc); check("Job C: belum diterima PIC disebut", "Belum diterima PIC" in x["sebab"] and x["risiko"] == "aman", x)
x = JB(R, d); check("Job D: 4 dari 10 titik dalam 1 hari, sisa 2 hari kerja", x["dasar"] == "laju" and x["laju"] == 4 and x["sisa"] == 6 and x["sisa_hari"] == 2 and x["realisasi"]["sumber"] == "kirim" and x["risiko"] == "aman", x)
x = JB(R, e); check("Job E: ditahan disebut dengan alasannya dan tidak pernah berstatus aman", x["ditahan"] and x["risiko"] == "rawan" and any(s.startswith("Job ditahan") for s in x["sebab"]), x)
check("Urutan: yang terlambat di atas", R["job"][0]["risiko"] == "telat", [j["risiko"] for j in R["job"]]); check("Ringkasan menghitung risiko", R["ringkas"]["telat"] >= 1 and R["ringkas"]["aktif"] == len(R["job"]) and R["ringkas"]["hujan14"] >= 1, R["ringkas"])
sup(); sel = one("select tambah_hari_kerja(%s, 0)", (hari,)); check("Prakiraan selesai tidak jatuh di hari libur", all(one("select hari_libur(%s)", (j["selesai"],)) is None for j in R["job"] if j["selesai"] and j["sisa_hari"]), [j["selesai"] for j in R["job"]])

# --- 4. produktivitas
T = {p["jenis"]: p for p in R["produktivitas"]}; t = next(v for k, v in T.items() if "opograf" in k)
check("Produktivitas per jenis pekerjaan, dipisah hari kering dan hujan", t["hari_kerja"] >= 2 and t["laju"] and t["laju_kering"] is not None and t["laju_hujan"] is not None and t["satuan"] == "ha", t)
check("Dasar ditandai standar selama job selesai belum 20", all(p["dasar"] == "standar" for p in R["produktivitas"]) and R["job_selesai"] < 20, R["job_selesai"])

# --- 5. Work Order
as_user(U["sh"]); w = one("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id,due_date) values ('WO uji','LAC','B','W26',%s,%s) returning id", (L["CRESTWD"], H(-1))); sup(); q("set local lgip.bypass_guard='on'"); q("update assignments set work_order_id=%s where id in (%s,%s)", (w, a, b)); q("set local lgip.bypass_guard='off'")
R = PR(); W = [x for x in R["wo"] if x["judul"] == "WO uji"]; check("Work Order: perkiraan dari job terlama, ditandai terlambat", len(W) == 1 and W[0]["job_aktif"] == 2 and W[0]["risiko"] == "telat" and W[0]["selesai"] >= JB(R, b)["selesai"], W)

# --- 5b. target tidak wajib; job selesai memakai angka laporan hasil akhir
g = job("topografi", "Blok G tanpa target", H(8)); R = PR(); x = JB(R, g); check("Job tanpa target tetap punya perkiraan dari durasi baku", x["target"] is None and x["dasar"] == "standar" and x["selesai"] is not None, x)
sup(); q("update survey_files set qa_release_at = now(), qa_release_by = %s, qa_release_note = 'uji: berkas mentah dilepas, QA/QC bukan pokok uji ini' where assignment_id = %s and stage = 'raw' and peran = 'ukur' and format in ('CSV','TXT','PNT','XLS','XLSX') returning 1", (U["sh"], a))   # sejak v3.3.0 data mentah harus diperiksa atau dilepas sebelum dilaporkan
as_user(U["dpk1"]); q("select setujui_data(%s,'bersyarat','Uji: berkas pendukung menyusul')", (a,)); rp = uuid.uuid4(); q("insert into processing_reports(id,project_id,assignment_id,handover_ids,file_ids,summary,issues,points_processed,area_ha,submitted_by,periksa) values (%s,%s,%s,%s,'{}','akhir','tanpa berkas, uji',31,0.91,%s,'lolos')", (rp, pj(a), a, [h1], U["dpk1"]))
as_user(U["sh"]); r = one("select realisasi_job(%s)", (a,)); check("Laporan belum disetujui: belum menjadi sumber", r["sumber"] == "olah" and r["laporan"]["disetujui"] is None, r["laporan"])
m = fails("select decide('processing_report',%s,'approved',null)", (rp,)); r = one("select realisasi_job(%s)", (a,)); check("Laporan disetujui tetapi belum dipublikasikan: masih memakai hasil olah", r["sumber"] == "olah" and r["laporan"]["disetujui"] is not None, r["laporan"])
as_user(U["dpk1"]); m2 = fails("select publikasikan(%s)", (a,)); m = m or m2; sup(); st = one("select status::text from assignments where id=%s", (a,)); as_user(U["sh"]); r = one("select realisasi_job(%s)", (a,))
check("Job selesai (dipublikasikan ke Repository): realisasi dari laporan hasil akhir yang disetujui", m == "" and st == "approved" and r["sumber"] == "laporan" and r["laporan"]["titik"] == 60 and abs(float(r["nilai"]) - 0.91) > 0.1, (m, m2, st, r["sumber"], r["laporan"])); R = PR()
check("Job selesai keluar dari daftar aktif dan masuk hitungan riwayat", str(a) not in [j["id"] for j in R["job"]] and R["job_selesai"] >= 1, R["job_selesai"])

# --- 6. akses dan sifat hanya-baca
for u, n in (("svk", "PIC pemilik job"), ("svc", "PIC wilayah lain"), ("dpk1", "Data Processing wilayahnya"), ("khafidin", "Data Processing wilayah lain")):
    as_user(U[u]); check(f"{n}: prakiraan ditolak", "Section Head" in fails("select prakiraan()")); check(f"{n}: rincian realisasi ditolak", "Section Head" in fails("select realisasi_job(%s)", (a,)))
as_user(U["sh"]); check("Section Head tetap bisa membuka keduanya", fails("select prakiraan()") == "" and fails("select realisasi_job(%s)", (a,)) == "")
sup(); check("Tanpa login tertutup", not q("select proname from pg_proc where proname in ('prakiraan','realisasi_job','realisasi_inti','realisasi_harian','tambah_hari_kerja') and has_function_privilege('anon', oid, 'execute')"))
check("Fungsi bantu tidak bisa dipanggil langsung oleh akun", not q("select proname from pg_proc where proname in ('realisasi_inti','realisasi_harian','tambah_hari_kerja') and has_function_privilege('authenticated', oid, 'execute')"))
check("Kelima fungsi hanya membaca (STABLE) dan memakai search_path tetap", one("select count(*) from pg_proc where proname in ('prakiraan','realisasi_job','realisasi_inti','realisasi_harian','tambah_hari_kerja') and provolatile = 's' and prosecdef and proconfig::text like '%%search_path=public%%'") == 5)
c.rollback(); print("HASIL v2.6.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
