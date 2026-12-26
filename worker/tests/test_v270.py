"""Uji v2.7.0 — Tanya cepat: delapan pertanyaan siap pakai, saringan tim/periode/jenis, akses hanya Section Head dan manajemen (rollback)."""
import os, uuid, sys, json, datetime as dt
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
hari = one("select (now() at time zone 'Asia/Jakarta')::date"); H = lambda n: hari + dt.timedelta(days=n)
T = lambda k, **p: (as_user(U["sh"]) or one("select tanya(%s, %s)", (k, json.dumps(p))))
sup(); q("set local lgip.bypass_guard='on'"); q("delete from assignments"); q("delete from work_orders"); q("delete from titik_kontrol"); q("update equipment set calibration_due = null"); q("set local lgip.bypass_guard='off'")
as_user(U["sh"]); q("select set_scope(%s,'pic',%s)", (L["CRESTWD"], [P["svk"]])); q("select set_scope(%s,'pic',%s)", (L["HWBPWK"], [P["svc"]]))
def job(typ, obj, tenggat, to="svk", loc="CRESTWD", terima_=True, **k):
    as_user(U["sh"]); i = uuid.uuid4(); d = dict(id=i, title=obj, object_name=obj, job_type=typ, category="lapangan", assigned_to=U[to], location_id=L[loc], due_date=tenggat, work_date=H(-3)); d.update(k)
    q(f"insert into assignments({','.join(d)}) values ({','.join(['%s'] * len(d))})", list(d.values()))
    if terima_: as_user(U[to]); q("select accept_job(%s)", (i,))
    return i
pj = lambda j: one("select project_id from assignments where id=%s", (j,))
a = job("topografi", "Blok A", H(10), target_area_ha=4); b = job("stake_out", "Kavling B", H(-2), target_points=20); cj = job("drone", "Foto udara C", H(5), to="svc", loc="HWBPWK", terima_=False)
# kiriman data untuk job A: 12 titik kemarin, menunggu Data Processing
as_user(U["svk"]); h = uuid.uuid4(); q("insert into data_handovers(id,client_id,project_id,assignment_id,from_user,survey_date) values (%s,%s,%s,%s,%s,%s)", (h, h, pj(a), a, U["svk"], H(-1)))
f = one("insert into survey_files(project_id,file_name,format,storage_path,stage,assignment_id,handover_id,peran,survey_date) values (%s,'u.csv','CSV','raw/u.csv','raw',%s,%s,'ukur',%s) returning id", (pj(a), a, h, H(-1)))
sup(); [q("insert into survey_points(file_id,project_id,stage,point_no,easting,northing,elevation,code) values (%s,%s,'raw',%s,%s,%s,40,'x')", (f, pj(a), str(i), 675000 + i * 10, 9306000 + (i % 3) * 10)) for i in range(12)]
q("insert into field_reports(client_id,assignment_id,user_id,report_date,activities,points_collected,area_ha,weather) values (%s,%s,%s,%s,'ukur',10,0.5,'Hujan')", (uuid.uuid4(), a, U["svk"], H(-1)))

r = T("job_belum"); check("Belum selesai: 3 pekerjaan, 1 lewat tenggat, kalimat jawaban menyebut angkanya", len(r["baris"]) == 3 and r["jawaban"].startswith("3 pekerjaan belum selesai") and "1 melewati tenggat" in r["jawaban"] and [x for x in r["baris"] if x["lewat_hari"]][0]["pekerjaan"] == "Kavling B", r["jawaban"])
check("Kolom dan halaman sumber ikut dikembalikan", [k[0] for k in r["kolom"]][:3] == ["kode", "pekerjaan", "jenis"] and r["halaman"] == "board")
r = T("job_belum", tim="CKR"); check("Saringan tim", len(r["baris"]) == 1 and r["baris"][0]["tim"] == "CKR" and "di tim CKR" in r["jawaban"], r["jawaban"])
r = T("job_belum", jenis="stake_out"); check("Saringan jenis pekerjaan", len(r["baris"]) == 1 and r["baris"][0]["pekerjaan"] == "Kavling B")
r = T("job_jenis", jenis="drone", bulan=6); check("Pekerjaan UAV 6 bulan terakhir", len(r["baris"]) == 1 and r["baris"][0]["pekerjaan"] == "Foto udara C" and "6 bulan" in r["judul"], r)
sup(); q("set local lgip.bypass_guard='on'"); q("update assignments set work_date=%s where id=%s", (H(-400), cj)); q("set local lgip.bypass_guard='off'"); r = T("job_jenis", jenis="drone", bulan=6); check("Di luar periode tidak ikut", len(r["baris"]) == 0); r = T("job_jenis", jenis="drone", bulan=24); check("Periode 24 bulan memuatnya", len(r["baris"]) == 1)

sup(); rg = reg["LKC"]; q("insert into app_setting(key,value) values ('izin_koordinat','{\"ya\": true}') on conflict (key) do update set value = excluded.value")   # di server sungguhan koordinat titik kontrol baru boleh disimpan setelah izin IT dicatat
en = {"e": 675000.0, "n": 9306000.0}   # UTM 48S, sekitar Karawaci
t1 = one("insert into titik_kontrol(region_id,location_id,nama,jenis,e,n,z,epsg,tgl_ukur) values (%s,%s,'BM-01','bm',%s,%s,40,32748,%s) returning id", (rg, L["CRESTWD"], en["e"], en["n"], H(-90))); t2 = one("insert into titik_kontrol(region_id,location_id,nama,jenis,e,n,z,epsg,tgl_ukur) values (%s,%s,'BM-02','bm',%s,%s,41,32748,%s) returning id", (rg, L["CRESTWD"], en["e"] + 100, en["n"], H(-90)))
q("insert into titik_cek(id,titik_id,nama,region_id,dh_cm,dz_cm,tol_h,tol_v,ok,kondisi,oleh,at) values (gen_random_uuid(),%s,'BM-01',%s,1.2,0.8,3,3,true,'baik',%s,now()-interval '40 days'),(gen_random_uuid(),%s,'BM-01',%s,5.5,0.9,3,3,false,'geser',%s,now()-interval '2 days')", (t1, rg, U["dpk1"], t1, rg, U["dpk1"]))
r = T("bm_verifikasi"); X = {x["nama"]: x for x in r["baris"]}
check("BM: verifikasi TERAKHIR yang dipakai, yang belum pernah ditandai", X["BM-01"]["hasil"] == "Di luar toleransi" and X["BM-01"]["kondisi"] == "geser" and X["BM-01"]["dh_cm"] == 5.5 and X["BM-02"]["hasil"] == "Belum pernah" and "1 sudah diverifikasi, 1 belum pernah" in r["jawaban"], r["jawaban"])

r = T("produktivitas"); X = {x["pic"]: x for x in r["baris"]}
check("Produktivitas: titik dari berkas ukur, hari hujan dari laporan harian", (H(-1).month != hari.month) or (X["Uji svk"]["titik"] == 12 and X["Uji svk"]["hari_ukur"] == 1 and X["Uji svk"]["hari_hujan"] == 1 and X["Uji svk"]["job"] == 2), X.get("Uji svk")); check("PIC tanpa pekerjaan tetap tampil dengan nol", X["Uji svc"]["titik"] == 0, X.get("Uji svc"))
r = T("data_menunggu"); check("Data menunggu Data Processing", len(r["baris"]) == 1 and r["baris"][0]["pekerjaan"] == "Blok A" and r["baris"][0]["berkas"] == 1, r)
as_user(U["sh"]); q("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id,due_date) values ('WO lewat','LAC','B','W1',%s,%s),('WO baru','QS','B','W2',%s,%s)", (L["CRESTWD"], H(-3), L["HWBPWK"], H(9)))
r = T("wo_terbuka"); check("Work Order terbuka dan yang lewat tenggat", len(r["baris"]) == 2 and "1 melewati tenggat" in r["jawaban"] and r["baris"][0]["judul"] == "WO lewat", r["jawaban"])
sup(); e = q("select id from equipment order by code limit 2"); q("update equipment set calibration_due=%s, calibration_required=true where id=%s", (H(-5), e[0]["id"])); q("update equipment set calibration_due=%s, calibration_required=true where id=%s", (H(200), e[1]["id"]))
r = T("alat_kalibrasi"); check("Kalibrasi: hanya yang jatuh tempo dalam 60 hari, yang lewat dihitung", len(r["baris"]) == 1 and r["baris"][0]["sisa_hari"] == -5 and "1 sudah lewat" in r["jawaban"], r["jawaban"])
r = T("banding_permukaan"); check("Belum ada perbandingan permukaan: dijawab apa adanya, tidak galat", r["baris"] == [] and r["jawaban"].startswith("Belum ada perbandingan"), r["jawaban"])
sup(); s1 = one("insert into surfaces(project_id,name,kind,assignment_id) values (%s,'EG awal','EG',%s) returning id", (pj(a), a)); s2 = one("insert into surfaces(project_id,name,kind,assignment_id) values (%s,'EG baru','EG',%s) returning id", (pj(a), a)); q("insert into surface_comparisons(project_id,name,base_surface_id,compare_surface_id,cut_m3,fill_m3,net_m3,area_m2,assignment_id) values (%s,'Opname 1',%s,%s,1200.4,300.2,900.2,10000,%s)", (pj(a), s1, s2, a))
r = T("banding_permukaan"); check("Perbandingan permukaan: cut dan fill", len(r["baris"]) == 1 and r["baris"][0]["cut_m3"] == 1200.4 and r["baris"][0]["dasar"] == "EG awal" and r["baris"][0]["pembanding"] == "EG baru" and "total cut 1200" in r["jawaban"], r["jawaban"])

# akses
as_user(U["sh"]); check("Pertanyaan tak dikenal ditolak", "tidak dikenal" in fails("select tanya('hapus_semua','{}')")); check("Tim tak dikenal ditolak", "tidak dikenal" in fails("select tanya('job_belum', %s)", (json.dumps({"tim": "XXX"}),))); check("Isian saringan tidak bisa menyisipkan perintah", "tidak dikenal" in fails("select tanya('job_belum', %s)", (json.dumps({"jenis": "x'; drop table assignments; --"}),)) and one("select count(*) from assignments") == 3)
for u, nm in (("svk", "PIC"), ("dpk1", "Data Processing")): as_user(U[u]); check(f"{nm} ditolak", "Section Head dan manajemen" in fails("select tanya('job_belum','{}')"))
sup(); q("set local lgip.bypass_guard='on'"); q("update profiles set role='head_geodetic' where id=%s", (U["dpk2"],)); q("set local lgip.bypass_guard='off'"); as_user(U["dpk2"]); check("Head boleh bertanya", fails("select tanya('job_belum','{}')") == "")
sup(); check("Tanpa login tertutup; hanya membaca; search_path tetap", one("select count(*) from pg_proc where proname='tanya' and not has_function_privilege('anon', oid, 'execute') and provolatile='s' and prosecdef and proconfig::text like '%%search_path=public%%'") == 1)
c.rollback(); print("HASIL v2.7.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
