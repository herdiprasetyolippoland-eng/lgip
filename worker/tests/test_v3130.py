"""Uji v3.13.0 (paket 3.2): dataset pengukuran, versi produk, asal-usul, data existing dari produk berlaku, akses, dan pekerjaan yang tidak pernah tergagalkan."""
import os
src = open(os.path.join(os.path.dirname(__file__), "test_v3123.py")).read().split("JT = [x[")[0]; exec(compile(src, "v3123", "exec"))
def PR(j): sup(); return q("select * from produk_versi where assignment_id=%s order by jenis, rinci", (j,))
def DS(j): sup(); r = q("select * from dataset_ukur where assignment_id=%s", (j,)); return r[0] if r else None
def jobbaru(r, ob, tp="SM"):
    as_user(U["sh"]); wo = one("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values ('Uji','LAC','Uji','U1',%s) returning id", (B[r],)); j = uuid.uuid4()
    q("insert into assignments(id,title,klas,tipe,objek,category,assigned_to,location_id,work_date,due_date,work_order_id,target_area_ha) values (%s,'Job','TOP',%s,%s,'lapangan',%s,%s,%s,%s+3,%s,1)", (j, tp, ob, U[TIM[r][2]], B[r], hari, hari, wo)); return j
def notif(u, j): sup(); return [x["title"] for x in q("select title from notifications where user_id=%s and assignment_id=%s", (U[u], j))] if one("select count(*) from information_schema.columns where table_name='notifications' and column_name='assignment_id'") else [x["title"] for x in q("select title from notifications where user_id=%s", (U[u],))]
sup(); SEBELUM = one("select count(*) from produk_versi")
j1, a1, _ = lapangan("LKC", "TPO", "SM"); d = DS(j1); p1 = PR(j1)
check("Dataset tersusun otomatis: resmi, revisi 1, titik dan nilai QA tercatat", d and d["status"] == "resmi" and d["revisi"] == 1 and d["titik"] == 26 and d["qa_hasil"] in ("pass", "conditional") and d["qa_skor"] is not None and d["kode"] == "DS-" + a1["job_code"] and d["epsg"], d)
b = q("select peran, count(*) n from dataset_berkas where dataset_id=%s group by 1", (d["id"],)); check("Dataset memuat berkas mentah dan olahannya", {x["peran"]: x["n"] for x in b} == {"mentah": 1, "olahan": 1}, b)
check("Produk versi 1 berlaku untuk peta, kontur, dan data", {x["jenis"] for x in p1} >= {"peta", "kontur"} and all(x["versi"] == 1 and x["status"] == "berlaku" and x["dataset_id"] == d["id"] for x in p1), p1)
# job berjalan memakai v1, lalu v2 terbit
jx = jobbaru("LKC", "TPO"); as_user(U["dpk1"]); I = [i for x in one("select data_kerja(%s)", (jx,))["daftar"] if x["k"] == "existing" for i in x["item"]]
check("Data existing job berikutnya dari produk berlaku, dengan versinya", I and all(i["produk"] and i["produk"]["status"] == "berlaku" and i["produk"]["versi"] == 1 for i in I if i.get("produk") is not None) and any(i.get("produk") for i in I), I)
j2, a2, _ = lapangan("LKC", "TPO", "SM"); p2 = PR(j2); p1 = PR(j1)
check("Pengukuran ulang menjadi versi 2; versi 1 ditandai diganti dan menunjuk penggantinya", all(x["versi"] == 2 and x["status"] == "berlaku" for x in p2) and all(x["status"] == "diganti" and x["diganti_oleh"] in [y["id"] for y in p2] and x["diganti_pada"] for x in p1 if x["jenis"] in {y["jenis"] for y in p2}), (p1, p2))
check("Hanya satu versi berlaku per blok, jenis, object, dan bagian", one("select count(*) from (select 1 from produk_versi where status='berlaku' group by coalesce(location_id,project_id), jenis, rinci, objek, bagian having count(*) > 1) x") == 0)
as_user(U["dpk1"]); I = [i for x in one("select data_kerja(%s)", (jx,))["daftar"] if x["k"] == "existing" for i in x["item"] if i.get("produk")]
check("Job berjalan melihat datanya sudah diganti versi 2", I and all(i["produk"]["status"] == "diganti" and i["produk"]["pengganti"] == 2 for i in I), I)
check("PIC job itu diberi tahu, satu kali", sum("tidak berlaku lagi" in t for t in notif("svk", jx)) == 1, notif("svk", jx))
as_user(U["dpk1"]); C = one("select cari_input(%s)", (jx,)); check("Pemilih data existing menandai versi lama dan baru", {c["produk"]["status"] for c in C if c["produk"]} == {"berlaku", "diganti"}, C[:3])
jy = jobbaru("LKC", "IRD"); as_user(U["dpk1"]); I = [i for x in one("select data_kerja(%s)", (jy,))["daftar"] if x["k"] == "existing" for i in x["item"]]; check("Job sesudahnya hanya menerima versi 2", I and all(i["produk"]["versi"] == 2 for i in I if i.get("produk")), I)
j3, _, _ = lapangan("LKC", "UTL", "SM"); check("Object lain tidak mengganti produk topografi", all(x["versi"] == 1 for x in PR(j3)) and all(x["status"] == "berlaku" for x in PR(j2)))
j4, _, _ = lapangan("CKR", "TPO", "SM"); check("Blok lain punya urutan versinya sendiri", all(x["versi"] == 1 for x in PR(j4)))
# asal-usul
P2 = [x for x in PR(j2) if x["jenis"] == "peta"][0]; as_user(U["dpk1"]); A = one("select asal_usul(%s)", (P2["id"],))
check("Asal produk terbaca dalam satu panggilan: isi, riwayat, dataset, alat, job, Work Order", A["produk"]["versi"] == 2 and len(A["produk"]["riwayat"]) == 2 and A["produk"]["isi"][0]["ada"] and A["dataset"]["berkas"][0]["titik"] == 26 and A["dataset"]["alat"] and A["dataset"]["datum"] is not None and A["job"]["kode"] == a2["job_code"] and A["job"]["wo"]["kode"] and A["job"]["tinjau"], A)
check("Asal juga terbaca dari berkas, dataset, dan job", all(one("select asal_usul(%s)", (x,))["job"]["kode"] == a2["job_code"] for x in (A["produk"]["isi"][0]["file_id"], A["dataset"]["id"], j2)))
as_user(U["khafidin"]); check("Data Prosesor regional lain tidak membaca asal, produk, dan dataset", "di luar wilayah" in fails("select asal_usul(%s)", (P2["id"],)) and one("select count(*) from produk_versi where assignment_id=%s", (j2,)) == 0 and one("select count(*) from v_produk where assignment_id=%s", (j2,)) == 0 and one("select count(*) from dataset_ukur where assignment_id=%s", (j2,)) == 0)
as_user(U["svm"]); check("Surveyor lain tidak membacanya", one("select count(*) from v_produk where assignment_id=%s", (j2,)) == 0 and fails("select asal_usul(%s)", (P2["id"],)) != "")
as_user(U["sh"]); check("Tidak ada peran yang bisa menulis langsung", all(fails(s) != "" for s in ("update produk_versi set status='berlaku'", "insert into ref_produk(kode,nama) values ('x','x')", "delete from dataset_ukur", "update dataset_berkas set revisi=9")) and fails("select dataset_susun(%s)", (j2,)) != "" and fails("select produk_susun(%s)", (j2,)) != "")
sup(); check("Tamu tidak bisa membaca atau memanggil", not any(one("select has_table_privilege('anon',%s,'select')", (t,)) for t in ("dataset_ukur", "dataset_berkas", "produk_versi", "produk_isi", "v_produk", "ref_produk")) and not any(one("select has_function_privilege('anon',%s,'execute')", (f,)) for f in ("asal_usul(uuid)", "produk_tarik(uuid,text)", "produk_status(uuid,uuid)")))
f2 = A["produk"]["isi"][0]["file_id"]; check("Berkas produk yang berlaku tidak bisa terhapus", "produk yang berlaku" in fails("delete from survey_files where id=%s", (f2,)))
# penarikan
as_user(U["dpk1"]); x = fails("select produk_tarik(%s,'salah datum')", (P2["id"],)); as_user(U["sh"]); y = fails("select produk_tarik(%s,'')", (P2["id"],)); r = one("select produk_tarik(%s,'Salah datum tinggi')", (P2["id"],)); k = {x["versi"]: x["status"] for x in (sup() or q("select versi, status from produk_versi where jenis='peta' and objek='TPO' and location_id=%s", (B["LKC"],)))}
check("Versi salah ditarik Section Head dengan alasan; versi sebelumnya berlaku lagi", "Section Head" in x and "Alasan" in y and r == {"ditarik": 2, "berlaku": 1} and k == {1: "berlaku", 2: "ditarik"}, (x, y, r, k))
j5, _, _ = lapangan("LKC", "TPO", "SM"); k = {x["versi"]: x["status"] for x in (sup() or q("select versi, status from produk_versi where jenis='peta' and objek='TPO' and location_id=%s", (B["LKC"],)))}; check("Terbit berikutnya bernomor 3, bukan memakai ulang nomor yang ditarik", k == {1: "diganti", 2: "ditarik", 3: "berlaku"}, k)
# revisi kiriman
as_user(U["svk"]); q("select accept_job(%s)", (jx,)); cat("svk", assignment_id=jx, jenis="mulai", alat=[ALAT["LKC"]]); as_user(U["sh"]); pid = one("select project_id from assignments where id=%s", (jx,))
def kirim(j, nama, g):
    as_user(U["svk"]); h = uuid.uuid4(); q("insert into data_handovers(id,client_id,assignment_id,from_user,kind,survey_date) values (%s,%s,%s,%s,'data_lapangan',%s)", (h, h, j, U["svk"], hari)); f = berkas("svk", pid, j, nama, "CSV", h=h); sup(); titik(f, pid, g); return h, f
h1, f1 = kirim(jx, "a.csv", 0); check("Kiriman yang belum diterima belum menjadi dataset", DS(jx) is None); as_user(U["dpk1"]); q("select handover_receive(%s)", (h1,)); d1 = DS(jx); check("Diterima: dataset masuk, revisi 1", d1 and d1["status"] == "masuk" and d1["revisi"] == 1 and d1["titik"] == 26, d1)
h2, f2 = kirim(jx, "b.csv", 60); as_user(U["dpk1"]); q("select handover_receive(%s)", (h2,)); d2 = DS(jx); check("Kiriman tambahan: revisi 2 pada dataset yang sama; BM yang sama dihitung sekali", d2["id"] == d1["id"] and d2["revisi"] == 2 and d2["titik"] == 51, d2)
as_user(U["dpk1"]); q("select handover_return(%s,'Titik di luar blok')", (h2,)); d2 = DS(jx); check("Kiriman yang dikembalikan keluar dari dataset", d2["revisi"] == 1 and d2["titik"] == 26, d2)
as_user(U["sh"]); q("select batal_job(%s,'Uji batal')", (jx,)); check("Job dibatalkan: dataset batal, tanpa produk", DS(jx)["status"] == "batal" and not PR(jx))
# surface terpilih, dan kegagalan penyusunan
sup(); q("savepoint z"); q("create or replace function dataset_susun(p uuid) returns uuid language plpgsql as $$ begin raise exception 'rusak'; end $$"); j6, _, _ = lapangan("GMTD", "TPO", "SM"); check("Penyusunan gagal tidak menggagalkan pekerjaan", papan(j6)["step"] == "selesai" and not PR(j6)); sup(); q("rollback to savepoint z")
j7 = jobbaru("GMTD", "TPO"); sup(); pid7 = one("select project_id from assignments where id=%s", (j7,)); S = [one("insert into surfaces(project_id,assignment_id,name,kind,crs_epsg,created_at) values (%s,%s,%s,%s,32750,now()+%s*interval '1 minute') returning id", (pid7, j7, n, k, i)) for i, (n, k) in enumerate((("EG coba", "EG"), ("EG akhir", "EG"), ("DSM", "DSM")))]
q("set local lgip.bypass_guard='on'"); q("set local session_replication_role='replica'"); q("update assignments set status='approved' where id=%s", (j7,)); q("set local session_replication_role='origin'"); n = one("select produk_susun(%s)", (j7,)); q("set local lgip.bypass_guard='off'")
Z = q("select v.rinci, i.nama, i.surface_id from produk_versi v join produk_isi i on i.produk_id=v.id where v.assignment_id=%s and v.jenis='surface' order by 1", (j7,)); check("Surface: satu per jenis, yang terakhir; EG dan DSM terpisah", n == 2 and [(z["rinci"], z["nama"]) for z in Z] == [("DSM", "DSM"), ("EG", "EG akhir")], (n, Z)); check("Disusun ulang tidak menggandakan versi", one("select produk_susun(%s)", (j7,)) == 0)
as_user(U["sh"]); check("Fungsi bantu tertutup dari aplikasi", all("permission denied" in fails(f"select {f}") for f in ("produk_status(null,null)", "produk_kabari(null)", "produk_susun(null)", "dataset_susun(null)")))
sup(); c.rollback(); print("HASIL v3.13.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
