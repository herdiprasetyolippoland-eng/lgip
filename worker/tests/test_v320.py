"""Uji v3.2.0: satu sumber tahap job, fase 1 (tahap siap ukur, persen per tahap, pemicu peristiwa dilengkapi, penyelaras, kolom tahap di view; rollback)."""
import os, uuid, sys, json, time
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
def anon(): q("reset role"); q("select set_config('request.jwt.claim.sub','',true)"); q("set local role anon")
def kini(j):
    sup(); r = q("select ke_langkah l, ke_tahap t from job_peristiwa where assignment_id=%s order by id desc limit 1", (j,)); return (r[0]["l"], r[0]["t"]) if r else (None, None)
def papan(j, u="sh"):
    as_user(U[u]); r = q("select step, tahap_kode, tahap_nama, tahap_persen, stage_code, stage_name, stage_pct from v_job_board where id=%s", (j,)); sup(); return r[0] if r else None
def tahap(j): sup(); r = q("select tahap_kode k, tahap_nama n, tahap_persen p, stage_code, stage_name, progress_pct from v_job_stage where id=%s", (j,)); return r[0]
def lama(j):   # kolom lama dihitung dengan aturan sebelum v3.2.0
    sup(); return q("""select s.code, s.name, round(100 * bs.progress, 0) pct from assignments a join ref_job_status bs on bs.code = job_base_stage(a.id)
                       join ref_job_status s on s.code = case when a.status = 'cancelled' or a.job_approval = 'rejected' then '99' when a.on_hold then '90' else job_base_stage(a.id) end where a.id=%s""", (j,))[0]
def lama_sama(j): t = tahap(j); o = lama(j); return (t["stage_code"], t["stage_name"], t["progress_pct"]) == (o["code"], o["name"], o["pct"])

print("== Data induk ==")
sup(); T = {r["kode"]: r for r in q("select * from ref_tahap order by urut")}
check("Tiga belas tahap berurutan, dengan Siap ukur di antara terima dan Sedang ukur", list(T) == ['usul','terima','siap','ukur','kirim','masuk','olah','tinjau','tutup','terbit','selesai','tahan','batal'] and T["siap"]["nama"] == "Siap ukur" and T["ukur"]["nama"] == "Sedang ukur", list(T))
check("Persen per tahap sesuai keputusan; tahan dan batal tanpa persen", [float(T[k]["persen"]) for k in list(T)[:11]] == [0, 0, 10, 25, 45, 60, 75, 85, 95, 100, 100] and T["tahan"]["persen"] is None and T["batal"]["persen"] is None, [T[k]["persen"] for k in T])
check("Tahap Siap ukur berpadanan kode lama 20 (Persiapan)", T["siap"]["status_kode"] == "20")
as_user(U["sh"]); x = fails("update ref_tahap set persen = 30 where kode='ukur'"); as_user(U["dpk1"]); y = fails("update ref_tahap set persen = 99 where kode='ukur' returning kode"); sup()
check("Section Head mengubah persen tahap; peran lain tidak", x == "" and one("select persen from ref_tahap where kode='ukur'") == 30, (x, y)); q("update ref_tahap set persen = 25 where kode='ukur'")
anon(); x = [fails("select tahap_selisih()"), fails("select tahap_selaras()"), fails(f"select * from tahap_hitung('{uuid.uuid4()}')")]; as_user(U["dpk1"]); y = [fails("select tahap_selisih()"), fails("select tahap_selaras()"), fails(f"select * from tahap_hitung('{uuid.uuid4()}')")]; sup()
check("Fungsi tahap tidak bisa dipanggil tamu maupun pengguna login", all(x) and all(y), (x, y))

print("== Tahap mengikuti job ==")
as_user(U["sh"])
wo = one("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values ('wo tahap','LAC','B','WT',%s) returning id", (L["CRESTWD"],))
j = uuid.uuid4(); q("insert into assignments(id,title,object_name,job_type,assigned_to,location_id,target_area_ha,due_date,work_order_id) values (%s,'job tahap','x','topografi',%s,%s,1,'2030-12-30',%s)", (j, U["svk"], L["CRESTWD"], wo))
b = papan(j); t = tahap(j)
check("Job baru: tahap di papan job dan di v_job_stage sama dengan catatan peristiwa", b["tahap_kode"] == kini(j)[1] == t["k"] and b["tahap_nama"] == T[b["tahap_kode"]]["nama"] and float(b["tahap_persen"]) == float(T[b["tahap_kode"]]["persen"]), (b, t, kini(j)))
check("Kolom lama tidak berubah untuk job baru", lama_sama(j), (tahap(j), lama(j)))
terima(); b = papan(j)
check("Job diterima, belum mulai mengukur: langkah pic_ukur, tahap Siap ukur 10%", b["step"] == "pic_ukur" and b["tahap_kode"] == "siap" and b["tahap_nama"] == "Siap ukur" and float(b["tahap_persen"]) == 10 and kini(j) == ("pic_ukur", "siap"), (b, kini(j)))
check("Padanan lama pada saat itu adalah Persiapan (20)", b["stage_code"] == "20" and lama_sama(j), b)
n0 = one("select count(*) from job_peristiwa where assignment_id=%s", (j,))
as_user(U["svk"]); x = fails("insert into field_checkins(assignment_id, kind, geom) values (%s,'check_in', st_setsrid(st_makepoint(106.61,-6.23),4326))", (j,)); b = papan(j)
check("Check-in pertama PIC: langkah tetap pic_ukur, tahap pindah ke Sedang ukur 25% dan tercatat", x == "" and b["step"] == "pic_ukur" and b["tahap_kode"] == "ukur" and float(b["tahap_persen"]) == 25 and kini(j) == ("pic_ukur", "ukur")
      and one("select count(*) from job_peristiwa where assignment_id=%s", (j,)) == n0 + 1, (x, b, kini(j)))
e = q("select dari_tahap, ke_tahap, dari_langkah, ke_langkah, sumber from job_peristiwa where assignment_id=%s order by id desc limit 1", (j,))[0]
check("Peristiwanya mencatat dari Siap ukur ke Sedang ukur dan sumbernya", e["dari_tahap"] == "siap" and e["ke_tahap"] == "ukur" and e["dari_langkah"] == e["ke_langkah"] == "pic_ukur" and e["sumber"] in ("field_checkins", "assignments"), e)
as_user(U["svk"]); R = one("select riwayat_tahap(%s)", (j,)); sup()
check("Riwayat tahap menampilkan Siap ukur lalu Sedang ukur", [r["tahap"] for r in R][-2:] == ["siap", "ukur"] and R[-2]["nama"] == "Siap ukur", R)

print("== Pemicu tambahan ==")
as_user(U["svk"]); h = uuid.uuid4(); x0 = fails("insert into data_handovers(id, client_id, project_id, assignment_id, from_user, survey_date) select %s, %s, project_id, id, %s, current_date from assignments where id=%s", (h, h, U["svk"], j))
sup(); s0 = papan(j)["step"]; fid = uuid.uuid4()
x = fails("insert into survey_files(id, project_id, assignment_id, handover_id, file_name, format, storage_path, peran, uploaded_by) select %s, project_id, id, %s, 'ukur.csv', 'CSV', project_id::text || '/ukur.csv', 'ukur', %s from assignments where id=%s", (fid, h, U["svk"], j))   # ditulis tanpa pengguna login, seperti worker
s1 = papan(j)["step"]
check("Berkas ukur menyusul ke serah data: catatan tahap langsung mengikuti langkah yang baru", x0 == "" and x == "" and kini(j)[0] == s1 and one("select tahap_selisih()") == 0, (x0, x, s0, s1, kini(j)))
as_user(U["dpk1"]); x = fails("insert into dp_daily_reports(report_date, activities, assignment_ids) values (current_date, 'uji tahap', %s)", ([j],)); sup()
check("Laporan harian Data Processing yang memuat job ini tidak membuat catatan tertinggal", one("select tahap_selisih()") == 0, x)
check("Kolom lama tetap sama dengan hitungan lama sepanjang alur", lama_sama(j), (tahap(j), lama(j)))

print("== Tahan dan batal ==")
as_user(U["svk"]); p0 = float(papan(j)["tahap_persen"]); as_user(U["svk"]); x = fails("select hold_job(%s,true,'Izin akses belum ada')", (j,)); b = papan(j)
check("Job ditahan: tahap Ditahan, persen tetap persen tahap sebelumnya", x == "" and b["tahap_kode"] == "tahan" and float(b["tahap_persen"]) == p0 and b["stage_code"] == "90", (x, b, p0))
as_user(U["svk"]); q("select hold_job(%s,false)", (j,)); b = papan(j); check("Tahanan dilepas: kembali ke tahap semula", b["tahap_kode"] != "tahan" and float(b["tahap_persen"]) == p0, b)
as_user(U["sh"]); q("select batal_job(%s,'uji tahap batal')", (j,)); sup(); t = tahap(j)
check("Job dibatalkan: tahap Dibatalkan tanpa persen; kode lama 99", t["k"] == "batal" and t["p"] is None and t["stage_code"] == "99", t)

print("== Penyelaras ==")
as_user(U["sh"]); j2 = uuid.uuid4(); q("insert into assignments(id,title,object_name,job_type,assigned_to,location_id,target_area_ha,due_date,work_order_id) values (%s,'job selaras','x','topografi',%s,%s,1,'2030-12-30',%s)", (j2, U["svk"], L["CRESTWD"], wo)); sup()
check("Sebelum dirusak: tidak ada catatan yang tertinggal", one("select tahap_selisih()") == 0)
q("delete from job_peristiwa where assignment_id=%s", (j2,)); a = one("select tahap_selisih()"); as_user(U["sh"]); k = papan(j2); sup()
check("Catatan yang hilang terhitung sebagai tertinggal, dan papan job menampilkan tahap kosong", a == 1 and k["tahap_kode"] is None, (a, k))
r = one("select tahap_selaras()"); k = papan(j2)
check("Penyelaras memperbaikinya dan melaporkan hasilnya", r["tertinggal"] == 1 and r["diperbaiki"] == 1 and r["sisa"] == 0 and k["tahap_kode"] == kini(j2)[1] is not None and one("select sumber from job_peristiwa where assignment_id=%s order by id desc limit 1", (j2,)) == "selaras", (r, k))
r = one("select tahap_selaras()"); check("Dijalankan lagi: tidak ada yang diubah", r["tertinggal"] == 0 and r["diperbaiki"] == 0, r)

print("== Akses dan beban ==")
as_user(U["svc"]); a = q("select tahap_kode from v_job_board where id=%s", (j2,)); as_user(U["svk"]); b = q("select tahap_kode from v_job_board where id=%s", (j2,)); sup()
check("PIC job melihat tahapnya; petugas tim lain tidak melihat job itu", len(a) == 0 and len(b) == 1 and b[0]["tahap_kode"] is not None, (a, b))
t0 = time.time()
for _ in range(20): q("select catat_peristiwa(%s, 'uji')", (j2,))
ms = (time.time() - t0) / 20 * 1000; print(f"   satu kali hitung dan catat tahap: {ms:.1f} milidetik")
check("Satu kali hitung tahap di bawah 250 milidetik pada data uji", ms < 250, ms)
check("Kolom lama v_job_board dan v_job_stage masih lengkap", one("select count(*) from information_schema.columns where table_name='v_job_board' and column_name in ('stage_code','stage_name','stage_pct','step','langkah')") == 5
      and one("select count(*) from information_schema.columns where table_name='v_job_stage' and column_name in ('stage_code','stage_name','progress_pct')") == 3)
c.rollback(); print("HASIL v3.2.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
