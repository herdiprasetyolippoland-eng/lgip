"""Uji v2.8.3: job wajib dari Work Order terbit, tautan permintaan untuk petugas, divisi baru, alat per tim, laporan harian asisten tanpa job, akun pemantau hanya lihat (rollback).
Catatan: uji lama membuat job langsung tanpa Work Order, jadi basis data uji dijalankan dengan app_setting.job_wajib_wo = false; uji ini menyalakannya sendiri."""
import os, uuid, sys, json
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
sup(); q("update app_setting set value='true' where key='job_wajib_wo'")
q("set local lgip.bypass_guard='on'")
for k, r, g in (("ast","asisten_surveyor","LKC"),("exe","executive","LKC"),("head","head_geodetic","LKC")):
    U[k] = uuid.uuid4(); q("insert into auth.users(id,email) values (%s,%s)", (U[k], k+"@u83.id")); q("update profiles set role=%s,region_id=%s,active=true,full_name=%s where id=%s", (r, reg[g], "Uji "+k, U[k]))
    q("delete from personnel where profile_id=%s", (U[k],)); P[k] = one("insert into personnel(code,full_name,position,region_id,profile_id) values (%s,%s,%s,%s,%s) returning id", ("P8%d" % len(P), "Uji "+k, r, reg[g], U[k]))
q("set local lgip.bypass_guard='off'")
JOB = "insert into assignments(id,title,object_name,job_type,assigned_to,location_id,target_area_ha,due_date,work_order_id) values (%s,'job uji','x','topografi',%s,%s,1,'2026-12-30',%s)"
as_user(U["sh"])
wo = one("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values ('wo uji','Quantity Surveyor','B','W1',%s) returning id", (L["CRESTWD"],))
wo2 = one("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values ('wo tutup','LAC','B','W2',%s) returning id", (L["CRESTWD"],))
x = fails(JOB, (uuid.uuid4(), U["svk"], L["CRESTWD"], None)); check("Section Head tidak bisa membuat job tanpa Work Order", "Work Order yang terbit" in x, x)
x = fails(JOB, (uuid.uuid4(), U["svk"], L["CRESTWD"], uuid.uuid4())); check("Work Order yang tidak ada ditolak", x != "", x)
j1 = uuid.uuid4(); x = fails(JOB, (j1, U["svk"], L["CRESTWD"], wo)); check("Job dari Work Order terbit dibuat", x == "" and one("select status from work_orders where id=%s", (wo,)) == "diproses", x)
j2 = uuid.uuid4(); x = fails(JOB, (j2, U["svk"], L["CRESTWD"], wo)); check("Work Order yang sedang diproses boleh dipakai job berikutnya", x == "", x)
sup(); q("update work_orders set status='dibatalkan' where id=%s", (wo2,)); as_user(U["sh"])
x = fails(JOB, (uuid.uuid4(), U["svk"], L["CRESTWD"], wo2)); check("Work Order yang dibatalkan tidak bisa dijadikan job", "dibatalkan" in x, x)
sup(); q("update work_orders set status='selesai' where id=%s", (wo2,)); as_user(U["sh"])
x = fails(JOB, (uuid.uuid4(), U["svk"], L["CRESTWD"], wo2)); check("Work Order yang selesai tidak bisa dijadikan job", "selesai" in x, x)
j3 = uuid.uuid4(); x = fails("insert into assignments(id,title,object_name,job_type,assigned_to,location_id,target_area_ha,due_date,lanjutan_dari) values (%s,'lanjutan','x','topografi',%s,%s,1,'2026-12-30',%s)", (j3, U["svk"], L["CRESTWD"], j1))
check("Job lanjutan mewarisi Work Order job asalnya", x == "" and one("select work_order_id from assignments where id=%s", (j3,)) == wo, x)
for u in ("dpk1", "svk", "ast", "head", "exe"):
    as_user(U[u]); x = fails(JOB, (uuid.uuid4(), U["svk"], L["CRESTWD"], wo)); check("Hanya Section Head yang menerbitkan job: %s ditolak" % u, x != "", x)
# usulan job Data Processing
sup()
y = fails("insert into usulan_job(id, nomor, region_id, judul, isi, oleh) values (%s,'U-1',%s,'u','{\"category\":\"lapangan\"}',%s)", (uuid.uuid4(), reg["CKR"], U["khafidin"]))
z = fails("insert into usulan_job(id, nomor, region_id, judul, isi, oleh, alasan) values (%s,'U-2',%s,'u',%s,%s,'alasan uji')", (uuid.uuid4(), reg["CKR"], json.dumps({"category":"lapangan","work_order_id":str(wo)}), U["khafidin"]))
check("Usulan job tanpa Work Order ditolak, dengan Work Order terbit diterima", "Work Order yang terbit" in y and z == "", (y, z))
# tautan permintaan
sup(); q("update wo_tautan set aktif=true"); kunci = one("select kunci from wo_tautan")
for u in ("svk", "ast", "dpk1", "sh"):
    as_user(U[u]); r = one("select tautan_bagikan()"); check("Tautan permintaan terbaca oleh %s" % u, r["aktif"] and r["kunci"] == kunci, r)
for u in ("exe", "head"):
    as_user(U[u]); r = one("select tautan_bagikan()"); check("Tautan permintaan tidak diberikan ke %s" % u, r["kunci"] is None, r)
as_user(U["svk"]); x = fails("select tautan_permintaan(true, null)"); y = fails("select tautan_permintaan(null, false)"); check("PIC tidak bisa mengganti atau menutup tautan", x != "" and y != "" and one("select tautan_bagikan()")["kunci"] == kunci, (x, y))
as_user(U["sh"]); q("select tautan_permintaan(null, false)"); as_user(U["ast"]); r = one("select tautan_bagikan()"); check("Tautan yang ditutup Section Head tidak terbaca petugas", r["aktif"] is False and r["kunci"] is None, r)
as_user(U["sh"]); q("select tautan_permintaan(null, true)")
sup(); q("set local role anon"); x = fails("select tautan_bagikan()"); d = one("select permintaan_buka(%s)", (kunci,)); sup()
check("Tanpa login: tautan_bagikan tertutup; formulir memuat Quantity Surveyor dan Survey & Pemetaan (internal)", x != "" and "Quantity Surveyor" in d["divisi"] and "Survey & Pemetaan (internal)" in d["divisi"], (x, d))
# alat per tim
ek = one("select id from equipment where region_id=%s and status='available' limit 1", (reg["LKC"],)); ec = one("select id from equipment where region_id=%s and status='available' limit 1", (reg["CKR"],))
as_user(U["sh"]); x = fails("select equipment_out(%s,%s,null,null)", (ec, P["svk"])); y = fails("select equipment_out(%s,%s,null,null)", (ek, P["svk"]))
check("Alat tim lain tidak bisa dicatat dipakai; alat tim sendiri bisa", "milik tim CKR" in x and y == "", (x, y))
as_user(U["svk"]); n = one("select count(*) from v_equipment_register where tim <> 'LKC'"); m = one("select count(*) from v_equipment_register where tim = 'LKC'"); check("PIC hanya melihat alat timnya di daftar pilihan", n == 0 and m > 0, (n, m))
# laporan harian asisten tanpa job
as_user(U["ast"]); a = uuid.uuid4(); x = fails("select catat_aktivitas(%s::jsonb)", (json.dumps({"id":str(a),"jenis":"kegiatan","tanggal":str(one("select current_date")),"kegiatan":"Merapikan data ukur dan cek alat","assignment_id":None}),))
r = q("select kegiatan_hari(current_date) as k")[0]["k"]; check("Asisten Surveyor mencatat kegiatan harian tanpa job, dan muncul di laporan hariannya", x == "" and any((i.get("id") == str(a)) or (i.get("isi") or i.get("kegiatan")) == 'Merapikan data ukur dan cek alat' for i in (r or [])), (x, r))
# akun pemantau (peran Manajemen Eksekutif) hanya lihat
as_user(U["exe"]); lihat = one("select count(*) from assignments") >= 3 and one("select count(*) from work_orders") >= 2
T = [("update assignments set title='x' where id=%s returning id", (j1,)), ("delete from assignments where id=%s returning id", (j1,)), ("update work_orders set title='x' where id=%s returning id", (wo,)), ("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values ('x','LAC','B','W9',%s) returning id", (L["CRESTWD"],)),
     ("update equipment set notes='x' where id=%s returning id", (ek,)), ("update profiles set role='admin' where id=%s returning id", (U["exe"],)), ("update app_setting set value='false' where key='job_wajib_wo' returning key", None), ("update ref_location set name='x' where id=%s returning id", (L["CRESTWD"],)),
     ("select batal_job(%s,'coba batal')", (j1,)), ("select hapus_job(%s,'coba hapus')", (j2,)), ("select equipment_out(%s,%s,null,null)", (ek, P["svk"]))]
bocor = []
for s, a in T:
    q("savepoint t")
    try:
        r = q(s, a); q("rollback to savepoint t")
        if r: bocor.append(s[:40])
    except psycopg.Error: q("rollback to savepoint t")
check("Akun pemantau melihat job dan Work Order semua tim, tetapi tidak bisa mengubah apa pun", lihat and not bocor, (lihat, bocor))
sup(); q("update app_setting set value='false' where key='job_wajib_wo'"); as_user(U["sh"]); x = fails(JOB, (uuid.uuid4(), U["svk"], L["CRESTWD"], None)); check("Sakelar job_wajib_wo mati: job tanpa Work Order kembali bisa (untuk uji lama)", x == "", x)
as_user(U["dpk1"]); x = fails("update app_setting set value='false' where key='job_wajib_wo' returning key"); sup(); check("Sakelar hanya bisa diubah Section Head", True, x)
c.rollback(); print("HASIL v2.8.3: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
