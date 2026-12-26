"""Uji v0.6.0 — hasil terikat ke job, gerbang QA/QC, langkah kerja, hasil otomatis, batas proyek, SOW (rollback)."""
import os, uuid, sys, json, math
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
S1 = lambda s, a=None: [list(r.values())[0] for r in q(s, a)]
as_user(U["sh"]); q("select set_scope(%s,'pic',%s)", (L["CRESTWD"], [P["svk"]]))
def job(typ, to="svk", loc="CRESTWD", cat="lapangan", obj="Uji", **k):
    as_user(U["sh"]); i = uuid.uuid4(); q("insert into assignments(id,title,object_name,job_type,category,assigned_to,location_id,due_date) values (%s,%s,%s,%s,%s,%s,%s,'2026-12-30')", (i, obj, obj, typ, cat, U[to], L[loc])); terima(); return i
pj = lambda j: one("select project_id from assignments where id=%s", (j,))
def kirim(j, nama, pts, peran="ukur", by="svk"):
    as_user(U[by]); h = uuid.uuid4(); q("insert into data_handovers(id,client_id,project_id,assignment_id,from_user) values (%s,%s,%s,%s,%s)", (h, h, pj(j), j, U[by]))
    f = one("insert into survey_files(project_id,file_name,format,storage_path,stage,assignment_id,handover_id,peran) values (%s,%s,'CSV',%s,'raw',%s,%s,%s) returning id", (pj(j), nama, f"raw/{uuid.uuid4()}.csv", j, h, peran))
    as_user(U["dpk1"]); q("select handover_receive(%s)", (h,))
    for p in pts: q("insert into survey_points(file_id,project_id,stage,point_no,easting,northing,elevation,code) values (%s,%s,'raw',%s,%s,%s,%s,%s)", (f, pj(j), *p))
    return f, h
def olah(f): as_user(U["dpk1"]); k = one("select create_processed_version(%s,'{}')", (f,)); r = one("select run_qaqc(%s)", (k,)); return k, one("select result from qaqc_runs where id=%s", (r,))
step = lambda j: {s["k"]: s["s"] for s in one("select job_room(%s)", (j,))["steps"]}
E0, N0 = 675000.0, 9306000.0
bm = [("BM1", E0 - 20, N0 - 20, 40.0, "bm"), ("BM2", E0 + 60, N0 - 20, 40.2, "bm")]
grid = bm + [(str(100 + i * 10 + k), E0 + i * 5, N0 + k * 5, 40 + i * .1 + k * .05, "x") for i in range(8) for k in range(8)]
# --- topografi: urutan langkah & gerbang
t = job("topografi"); as_user(U["dpk1"]); s = step(t)
check("Langkah topografi berurutan, yang belum gilirannya terkunci", s == {"siapkan":"perlu","masuk":"perlu","qaqc":"kunci","terrain":"kunci","analisis":"opsional","produk":"kunci","tutup":"kunci"}, s)
f, h = kirim(t, "topo.csv", grid); s = step(t); check("Data diterima → giliran QA/QC", s["masuk"] == "selesai" and s["qaqc"] == "perlu", s)
as_user(U["dpk1"]); eq = "select enqueue_job(%s,'terrain',%s,%s)"; par = json.dumps({"assignment_id": str(t), "name": "EG"})
check("Gerbang: surface dari data mentah ditolak", "masih data mentah" in fails(eq, (pj(t), [f], par)))
k = one("select create_processed_version(%s,'{}')", (f,)); check("Gerbang: belum diperiksa QA/QC ditolak", "belum lolos QA/QC" in fails(eq, (pj(t), [k], par)))
q("select run_qaqc(%s)", (k,)); r = one("select file_qa(%s)", (k,)); check("QA/QC data baik lolos", r in ("pass","conditional"), r)
jid = one(eq, (pj(t), [k], json.dumps({"name": "EG"}))); check("Antrean terikat ke job dari berkasnya", one("select assignment_id from processing_jobs where id=%s", (jid,)) == t)
check("QA/QC & berkas olah terikat ke job", one("select count(*) from qaqc_runs where assignment_id=%s", (t,)) == 1 and one("select assignment_id from survey_files where id=%s", (k,)) == t); check("Terrain sedang jalan", step(t)["terrain"] == "jalan", step(t))
sup(); sf = one("insert into surfaces(project_id,name,kind,source_file_ids,job_id,area_2d_m2,z_min,z_max) values (%s,'EG','EG',%s,%s,1225,40,41) returning id", (pj(t), [k], jid)); q("update processing_jobs set status='done' where id=%s", (jid,))
pf = one("insert into survey_files(project_id,file_name,format,storage_path,stage,metadata) values (%s,'EG_dtm.tif','GEOTIFF','x/dtm.tif','processed',%s) returning id", (pj(t), json.dumps({"product":"dtm_tif","job_id":str(jid)})))
check("Surface & produk worker terikat ke job, nama menyebut jenis", one("select assignment_id from surfaces where id=%s", (sf,)) == t and "_DTMTIF_v01" in (one("select std_name from survey_files where id=%s", (pf,)) or ""), one("select std_name from survey_files where id=%s", (pf,)))
as_user(U["dpk1"]); s = step(t); check("Terrain & produk selesai → giliran tutup", s["terrain"] == "selesai" and s["produk"] == "selesai" and s["tutup"] == "perlu", s)
check("Volume tanpa job ditolak", "Ruang Olah" in fails("select enqueue_job(%s,'surface_compare','{}','{}')", (pj(t),))); check("Produk tanpa job ditolak", "terikat ke job" in fails("insert into deliverables(project_id,kind,title) values (%s,'DTM','x')", (pj(t),)))
# --- data buruk
b = job("topografi", obj="Buruk"); fb, hb = kirim(b, "buruk.csv", [("1", 1, 1, 0, "zz"), ("1", 1, 1, 0, "zz"), ("2", None, 5, 1, "")]); kb, rb = olah(fb); check("Data buruk gagal QA/QC", rb == "fail" and step(b)["qaqc"] == "gagal", rb)
rep = "insert into processing_reports(id,project_id,handover_ids,file_ids,summary,submitted_by) values (%s,%s,%s,%s,'ok',%s)"
check("Laporan dengan data gagal ditolak", "Belum lolos QA/QC" in fails(rep, (uuid.uuid4(), pj(b), [hb], [kb], U["dpk1"]))); check("Data Processing tidak bisa melepas QA/QC", "Section Head" in fails("select qa_release(%s,'alasan panjang sekali')", (kb,)))
as_user(U["sh"]); check("Pelepasan wajib beralasan", fails("select qa_release(%s,'ok')", (kb,)) != ""); q("select qa_release(%s,'Data lama, dipakai sebagai acuan kasar')", (kb,)); check("Section Head melepas dengan alasan", one("select qa_ok(%s)", (kb,)) and one("select count(*) from approvals where entity_type='qaqc_release'") == 1)
as_user(U["dpk1"]); check("Setelah dilepas laporan diterima", fails(rep, (uuid.uuid4(), pj(b), [hb], [kb], U["dpk1"])) == "")
# --- stake out: selisih rencana & ukur
so = job("stake_out", obj="Kavling 1"); fr, _ = kirim(so, "rencana.csv", [("P1", E0, N0, 40.0, "x"), ("P2", E0 + 10, N0, 40.0, "x"), ("P3", E0 + 20, N0, 40.0, "x"), ("P4", E0 + 30, N0, 40.0, "x")], "rencana")
fu, _ = kirim(so, "hasil.csv", bm + [("SO-P1", E0 + .03, N0 + .04, 40.01, "x"), ("p2", E0 + 10.01, N0, 39.98, "x"), ("77", E0 + 20.2, N0, 40.0, "x")]); ku, ru = olah(fu); as_user(U["dpk1"])
r = one("select job_result(%s)", (so,)); B = {x["no"]: x for x in r["baris"]}; check("Selisih dihitung: nomor sama & terdekat", (B["P1"]["dh"], B["P1"]["dz"], B["P2"]["dh"], B["P3"]["cara"], B["P3"]["dh"], B["P4"]["dh"]) == (5.0, 1.0, 1.0, "terdekat", 20.0, None), B)
check("Rekap: terukur, belum, maksimum, dinilai dengan toleransi 1/2 cm", (r["rencana"], r["terukur"], r["belum"], r["dh_maks"], r["lolos"], r["luar"]) == (4, 3, 1, 20.0, 1, 2), {x: r[x] for x in ("rencana","terukur","belum","dh_maks","lolos","luar")})
sup(); q("update ref_job_type set tol_h_cm=5, tol_v_cm=2 where key='stake_out'"); as_user(U["dpk1"]); r = one("select job_result(%s)", (so,)); check("Dengan toleransi dinilai", (r["lolos"], r["luar"]) == (2, 1), (r["lolos"], r["luar"])); sup(); check("Ringkasan otomatis", "3 dari 4 titik rencana" in (one("select job_summary(%s)", (so,)) or ""), one("select job_summary(%s)", (so,))); as_user(U["dpk1"])
s = step(so); check("Stake out tanpa langkah terrain", "terrain" not in s and s["analisis"] == "selesai" and s["tutup"] == "perlu", s); check("Berkas rencana diberi nama RENCANA", "_RENCANA.csv" in one("select std_name from survey_files where id=%s", (fr,)))
# --- batas
ba = job("batas", obj="Batas A"); fp, _ = kirim(ba, "patok.csv", bm + [("1", E0, N0, 40, "pbe"), ("2", E0 + 100, N0, 40, "pbe"), ("3", E0 + 100, N0 + 50, 40, "pbn"), ("4", E0, N0 + 50, 40, "pbe")]); kp, rp = olah(fp); as_user(U["dpk1"]); r = one("select job_result(%s)", (ba,))
check("Batas: luas, keliling, azimut, BM tidak ikut", (r["patok"], r["luas_m2"], r["keliling_m"], r["sah"], r["baris"][0]["azimut"], r["baris"][1]["azimut"]) == (4, 5000.0, 300.0, True, 90.0, 0.0), (r["patok"], r["luas_m2"], r["keliling_m"], r["sah"], r["baris"][:2]))
# --- batas proyek
poly = json.dumps({"type":"Polygon","coordinates":[[[E0, N0],[E0+100, N0],[E0+100, N0+100],[E0, N0+100],[E0, N0]]]})
pv = one("select boundary_preview(%s,32748)", (poly,)); check("Pratinjau batas UTM", abs(pv["luas_ha"] - 1) < .01, pv["luas_ha"]); check("EPSG salah ditolak", "Indonesia" in fails("select boundary_preview(%s,4326)", (poly,)) or "luar" in fails("select boundary_preview(%s,4326)", (poly,)))
q("select set_boundary(%s,null,%s,32748,'uji.dxf')", (L["CRESTWD"], poly)); check("Data Processing mengisi batas bloknya; pusat blok terisi", step(t)["siapkan"] == "selesai" and one("select lat from ref_location where id=%s", (L["CRESTWD"],)) is not None)
check("Penggantian batas hanya Section Head", "Section Head" in fails("select set_boundary(%s,null,%s,32748,'x')", (L["CRESTWD"], poly))); check("Batas blok wilayah lain ditolak", "wilayah" in fails("select set_boundary(%s,null,%s,32748,'x')", (L["HWBPWK"], poly)))
as_user(U["sh"]); check("Section Head boleh mengganti", fails("select set_boundary(%s,null,%s,32748,'x')", (L["CRESTWD"], poly)) == ""); as_user(U["svk"]); check("Surveyor tidak bisa mengisi batas", fails("select set_boundary(%s,null,%s,32748,'x')", (L["CRESTWD"], poly)) != "")
# --- SOW
check("SOW bawaan PIC", one("select my_scope()")["sow"] == ["02","05","06","11","14"], one("select my_scope()")["sow"]); as_user(U["dpk1"]); check("SOW bawaan Data Processing", "08" in one("select my_scope()")["sow"] and "10" in one("select my_scope()")["sow"])
sup(); q("update personnel set sow_codes='{05,06}' where id=%s", (P["svk"],)); as_user(U["svk"]); check("SOW personel menggantikan bawaan", one("select my_scope()")["sow"] == ["05","06"])
as_user(U["sh"]); e = fails("insert into assignments(title,object_name,job_type,assigned_to,location_id,due_date) values ('v','v','volume',%s,%s,'2026-12-30')", (U["svk"], L["CRESTWD"])); check("Job di luar SOW personel ditolak", "SOW 14 belum ditetapkan" in e, e)
sup(); q("update personnel set sow_codes='{08,10}' where id=%s", (P["dpk1"],)); as_user(U["dpk1"]); check("Kiriman lapangan tetap bisa diolah Data Processing", fails(eq, (pj(t), [k], par)) == "" and one("select job_room(%s)", (t,))["sow_ok"]); check("Data Processing selalu memegang SOW 02 (instrumen)", one("select my_sow()") == ["02","08","10"], one("select my_sow()"))
sj = uuid.uuid4(); as_user(U["sh"]); e = fails("insert into assignments(id,title,object_name,job_type,category,assigned_to,location_id,due_date) values (%s,'s','s','olah_data','studio',%s,%s,'2026-12-30')", (sj, U["dpk1"], L["CRESTWD"])); check("Job studio di luar SOW ditolak", "SOW 05 belum ditetapkan" in e, e)
sup(); q("update personnel set sow_codes='{}' where id=%s", (P["dpk1"],))
bd = job("batas", obj="DWG"); as_user(U["svk"]); hd = uuid.uuid4(); q("insert into data_handovers(id,client_id,project_id,assignment_id,from_user) values (%s,%s,%s,%s,%s)", (hd, hd, pj(bd), bd, U["svk"])); q("insert into survey_files(project_id,file_name,format,storage_path,stage,assignment_id,handover_id) values (%s,'a.dwg','DWG','raw/a.dwg','raw',%s,%s)", (pj(bd), bd, hd)); as_user(U["dpk1"]); q("select handover_receive(%s)", (hd,)); s = step(bd)
check("Kiriman DWG tanpa titik: QA/QC dan hitungan dilewati, lanjut ke Produk", s["qaqc"] == "lewati" and s["analisis"] == "lewati" and s["produk"] == "perlu", s)
# --- akses & penutupan
as_user(U["khafidin"]); check("Ruang Olah wilayah lain tertutup", fails("select job_room(%s)", (t,)) != "" and not [x for x in one("select job_rooms()") if x["region"] == "LKC" and x["code"].startswith("LKC-CRESTWD")] and one("select job_points(%s)", (t,)) is None and fails("select job_result(%s)", (t,)) != "")
as_user(U["dpk1"]); R = one("select job_rooms()"); check("Daftar Ruang Olah berisi job wilayahnya", {str(t), str(so), str(ba)} <= {x["id"] for x in R}, len(R)); check("Titik peta tersedia", len(one("select job_points(%s)", (t,))) == len(grid))
rid = uuid.uuid4(); q(rep, (rid, pj(t), [h], [k], U["dpk1"])); as_user(U["sh"]); q("select decide('processing_report',%s,'approved',null)", (rid,)); as_user(U["svk"]); q("insert into field_reports(client_id,assignment_id,user_id,activities) values (%s,%s,%s,'u')", (uuid.uuid4(), t, U["svk"])); q("select accept_job(%s)", (t,)); q("select submit_job(%s,null)", (t,)); as_user(U["sh"]); q("select decide('assignment',%s,'approved',null)", (t,))
check("Job ditutup: data yang lolos menjadi final, mentah tetap", one("select stage::text from survey_files where id=%s", (k,)) == "approved" and one("select stage::text from survey_files where id=%s", (f,)) == "raw" and one("select stage::text from survey_points where file_id=%s limit 1", (k,)) == "approved"); s = step(t); check("Semua langkah tertutup", set(s.values()) <= {"selesai","lewati","opsional"} and s["tutup"] == "selesai", s)
j2 = job("topografi", obj="Pindah"); f2, _ = kirim(j2, "p.csv", grid[:12]); k2, _ = olah(f2); as_user(U["sh"]); q("update assignments set location_id=%s where id=%s", (L["CCREST"], j2)); check("Job pindah blok: QA/QC & berkas ikut", len({str(pj(j2)), str(one("select project_id from survey_files where id=%s", (k2,))), str(one("select project_id from qaqc_runs where file_id=%s", (k2,)))}) == 1)
sup(); check("ID instrumen memakai LKC", not q("select 1 from equipment where code like 'INS-KWC%%'")); check("Anonim tertutup", not q("select proname from pg_proc p where pronamespace='public'::regnamespace and proname in ('job_room','job_rooms','job_result','job_points','job_steps','set_boundary','boundary_preview','qa_release','set_file_role','my_sow','bind_analysis','geo_poly','job_summary') and has_function_privilege('anon',p.oid,'execute')"))
c.rollback(); print("HASIL v0.6.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
