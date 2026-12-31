"""LGIP v0.8.2 — nama berkas menurut kriteria, chat per PIC, hak lihat himpunan = hak lihat per baris, jumlah titik, kesehatan sistem."""
import sys, uuid, json, psycopg
exec(open(__file__.replace("test_v082", "test_v062")).read().split('JOB = "insert')[0])
JOB = "insert into assignments(id,title,object_name,job_type,category,assigned_to,team_member_ids,location_id,work_date,due_date,target_area_ha,accepted_at) values (%s,'B',%s,'topografi','lapangan',%s,%s,%s,current_date,current_date+3,1,now()) returning 1"
j, j2 = uuid.uuid4(), uuid.uuid4(); as_user(U["sh"]); q(JOB, (j, "B1", U["svk"], [U["ask"]], L["CRESTWD"])); q(JOB, (j2, "B2", U["svk2"], [], L["CRESTWD"])); kode = one("select job_code from assignments where id=%s", (j,)); kd = "-RAW-".join((kode.rsplit("-", 2)[0], "-".join(kode.rsplit("-", 2)[1:]))); pid = one("select project_id from assignments where id=%s", (j,))
# ---------- nama berkas
sup(); q("select set_config('lgip.bypass_guard','on',true)"); h = uuid.uuid4(); q("insert into data_handovers(id,project_id,assignment_id,from_user) values (%s,%s,%s,%s) returning 1", (h, pid, j, U["svk"]))
def kirim(n, fmt, peran):
    i = uuid.uuid4(); return q("insert into survey_files(id,project_id,assignment_id,handover_id,file_name,format,storage_path,stage,peran) values (%s,%s,%s,%s,%s,%s,%s,'raw',%s) returning id,std_name", (i, pid, j, h, n, fmt, f"{h}/{i}", peran))[0]
a1 = kirim("Data lapangan.CSV", "CSV", "ukur"); check("RAW = 0.0_kode", a1["std_name"] == f"01_{kd}.csv", a1)
check("RAW kedua -02", kirim("b.csv", "CSV", "ukur")["std_name"] == f"01_{kd}-02.csv"); check("RAW ketiga -03 walau jenis lain", kirim("c.txt", "TXT", "ukur")["std_name"] == f"01_{kd}-03.txt")
d1 = kirim("site.dwg", "DWG", "gambar"); check("Gambar = 0.1_kode", d1["std_name"] == f"03.1_{kd}.dwg", d1); check("Gambar PDF -02", kirim("site.pdf", "PDF", "gambar")["std_name"] == f"03.1_{kd}-02.pdf")
check("Berita acara = 0.2_kode", kirim("ba.pdf", "PDF", "berita_acara")["std_name"] == f"04.1_{kd}.pdf"); check("Berita acara lembar 2", kirim("ba2.jpg", "LAINNYA", "berita_acara")["std_name"] == f"04.1_{kd}-02.jpg")
check("Titik rencana terpisah", kirim("rc.csv", "CSV", "rencana")["std_name"] == f"00.3_{kode}_RENCANA.csv"); check("RAW tidak terganggu titik rencana", kirim("d.csv", "CSV", "ukur")["std_name"] == f"01_{kd}-04.csv")
for n in range(5, 12): x = kirim(f"{n}.csv", "CSV", "ukur")
check("Nomor sampai dua angka", x["std_name"] == f"01_{kd}-11.csv", x)
q("update survey_files set assignment_id=assignment_id where id=%s returning 1", (a1["id"],)); check("Diperbarui: nomor tetap", one("select std_name from survey_files where id=%s", (a1["id"],)) == f"01_{kd}.csv")
q("update survey_files set peran='berita_acara' where id=%s returning 1", (d1["id"],)); check("Kriteria dikoreksi: nama ikut", one("select std_name from survey_files where id=%s", (d1["id"],)) == f"04.1_{kd}-03.dwg")
ol = uuid.uuid4(); check("Hasil olah memakai pola 1.0", "02_" in q("insert into survey_files(id,project_id,parent_file_id,file_name,format,storage_path,stage,peran) values (%s,%s,%s,'o.csv','CSV',%s,'processed','ukur') returning std_name", (ol, pid, a1["id"], f"db://{ol}"))[0]["std_name"])
check("Daftar kiriman memakai nama baku", all(f["file_name"].startswith(("00.3_","01_","03.1_","04.1_")) for f in one("select file_list from v_handovers where id=%s", (h,))))
# ---------- jumlah titik
q("insert into survey_points(project_id,file_id,stage,point_no,northing,easting,elevation,code) select %s,%s,'raw',g::text,9300000+g,680000+g,20,'x' from generate_series(1,250) g returning 1", (pid, a1["id"])); check("Jumlah titik tercatat", one("select n from titik_berkas where file_id=%s", (a1["id"],)) == 250)
as_user(U["sh"]); check("Fakta job memuat titik", one("select job_facts(%s)", (j,))["titik"] == 250); check("Titik proyek", one("select raw_points from v_project_health where id=%s", (pid,)) >= 250)
# ---------- hak lihat
for u in U:
    as_user(U[u]); x = {r["id"] for r in q("select id from (select visible_jobs() id) z")}; sup(); semua = [r["id"] for r in q("select id from assignments")]; as_user(U[u]); y = {i for i in semua if one("select can_see_assignment(%s)", (i,))}; z = {r["id"] for r in q("select id from assignments")}
    check(f"Hak lihat {u} sama ({len(y)} job)", x == y and (z == y or u in ("sh","team_leader")), (len(x), len(y), len(z)))
# ---------- chat
tulis = lambda u, pic, t, job=None: (as_user(U[u]), fails("insert into chat_messages(id,pic_id,assignment_id,user_id,body) values (gen_random_uuid(),%s,%s,%s,%s)", (U[pic], job, U[u], t)))[1]
for u in ("svk","dpk1","sh"): check(f"{u} menulis di ruang PIC", tulis(u, "svk", "halo " + u, j) == "")
for u in ("svk2","svc","ask","hm"): check(f"{u} tidak bisa menulis di ruang PIC lain", tulis(u, "svk", "x") != "")
for u in ("svk2","svc","ask"): as_user(U[u]); check(f"{u} tidak bisa membaca", "hanya untuk anggota" in fails("select chat_isi(%s)", (U["svk"],)) and not q("select 1 from chat_messages where pic_id=%s", (U["svk"],)))
as_user(U["svk"]); M = one("select chat_isi(%s)", (U["svk"],)); check("Isi, nama dan kode job", [m["body"] for m in M] == ["halo svk","halo dpk1","halo sh"] and all(m["kode"] == kode for m in M), M)
R = one("select chat_ruang()"); check("PIC hanya punya satu ruang", len(R) == 1 and R[0]["pic"] == str(U["svk"]) and R[0]["baru"] == 2, R); check("Satu notifikasi per ruang", one("select count(*) from notifications where kind='chat'") == 1)
q("select chat_dibaca(%s)", (f"pic:{U['svk']}",)); check("Setelah dibuka: nol", one("select chat_ruang()")[0]["baru"] == 0 and one("select count(*) from notifications where kind='chat' and read_at is null") == 0)
check("Kode job PIC lain tidak ikut", tulis("svk", "svk", "y", j2) == "" and one("select assignment_id from chat_messages where body='y'") is None); check("Atas nama orang lain ditolak", fails("insert into chat_messages(pic_id,user_id,body) values (%s,%s,'x')", (U["svk"], U["sh"])) != "")
check("Pesan kosong ditolak", tulis("svk", "svk", "   ") != ""); check("Pesan tidak bisa diubah atau dihapus", fails("delete from chat_messages") != "" and fails("update chat_messages set body='y'") != "")
as_user(U["sh"]); check("Section Head melihat semua anggota", len(one("select chat_ruang()")) == one("select count(*) from profiles where role in ('surveyor','data_processor','asisten_surveyor') and active"))
# ---------- kesehatan
as_user(U["sh"]); K = one("select kesehatan_sistem()"); check("Kesehatan sistem", K["job_aktif"] >= 2 and K["db_mb"] > 0 and K["tim"]); as_user(U["dpk1"]); check("Kesehatan hanya Section Head", "Section Head" in fails("select kesehatan_sistem()"))
c.rollback(); print("HASIL v0.8.2: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
