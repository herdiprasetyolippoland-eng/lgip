"""LGIP v0.8.0 — kiriman empat bagian, progres, notifikasi hasil. Jalankan pada database uji app70/dx (akun contoh)."""
import sys, uuid, json, psycopg
exec(open(__file__.replace("test_v080", "test_v062")).read().split('JOB = "insert')[0])   # koneksi dan akun contoh yang sama
JOB = "insert into assignments(id,title,object_name,job_type,category,assigned_to,team_member_ids,location_id,work_date,due_date,target_area_ha) values (%s,'B','B',%s,'lapangan',%s,%s,%s,current_date,current_date+3,1) returning job_code"
def bag(j): return {x["k"]: x for x in one("select job_bagian(%s)", (j,))}
def kirim(j, u, files, foto=()):
    as_user(U[u]); h = uuid.uuid4(); p = one("select project_id from assignments where id=%s", (j,)); e = fails("insert into data_handovers(id,client_id,project_id,assignment_id,from_user,photo_paths) values (%s,%s,%s,%s,%s,%s)", (h, h, p, j, U[u], list(foto)))
    for n, f, pr in files: e = e or fails("insert into survey_files(id,project_id,file_name,format,storage_path,stage,assignment_id,handover_id,peran) values (%s,%s,%s,%s,%s,'raw',%s,%s,%s)", (uuid.uuid4(), p, n, f, f"{h}/{n}", j, h, pr))
    return h, e
j = uuid.uuid4(); as_user(U["sh"]); q(JOB, (j, "topografi", U["svk"], [U["ask"]], L["CRESTWD"]))
as_user(U["svk"]); b = bag(j); check("Topografi: RAW, berita acara, foto wajib; gambar opsional (sejak v1.3.0 kontur dan peta dibuat Data Processing)", [b[k]["wajib"] for k in ("raw","gambar","berita_acara","foto")] == [True, False, True, True], b)
check("Kirim sebelum terima ditolak", "Terima job" in kirim(j, "svk", [])[1]); q("select accept_job(%s)", (j,)); pct = lambda: one("select stage_pct from v_job_board where id=%s", (j,)); p0 = pct()
h1, e = kirim(j, "svk", [("terrain.dwg","DWG","gambar")]); check("Gambar saja bisa dikirim dulu", not e, e); as_user(U["svk"]); b = bag(j); check("Gambar terkirim, RAW belum", b["gambar"]["st"] == "dikirim" and b["raw"]["st"] == "belum", b)
q("reset role"); ada_ = one("select job_has_data(%s)", (j,)); q("set local role authenticated"); check("Gambar tidak dianggap data ukur", ada_ is False); check("Ajukan selesai tanpa alasan ditolak", fails("select submit_job(%s,null)", (j,)) != "")
as_user(U["dpk1"]); q("select handover_receive(%s)", (h1,)); check("Gambar diterima tanpa RAW: giliran tetap di PIC", one("select step from v_job_board where id=%s", (j,)) in ("pic_ukur","pic_kirim"), one("select step from v_job_board where id=%s", (j,))); check("Bagian belum dikirim tidak bisa diperiksa", "belum dikirim" in fails("select bagian_cek(%s,'foto',true)", (j,))); check("Minta perbaikan wajib catatan", fails("select bagian_cek(%s,'gambar',false,'')", (j,)) != "")
q("select bagian_cek(%s,'gambar',false,'BM belum ada')", (j,)); as_user(U["svk"]); check("Gambar perlu diperbaiki", bag(j)["gambar"]["st"] == "perbaiki"); check("PIC tidak bisa memeriksa sendiri", fails("select bagian_cek(%s,'gambar',true)", (j,)) != "")
check("PIC mendapat notifikasi perbaikan", one("select count(*) from notifications where assignment_id=%s and kind='data_kembali'", (j,)) == 1); kirim(j, "svk", [("r1.dwg","DWG","gambar"),("ukur.pnt","PNT","ukur")], ["a.jpg"]); as_user(U["svk"]); b = bag(j); check("Revisi menggantikan permintaan perbaikan", b["gambar"]["st"] == "dikirim" and b["foto"]["st"] == "dikirim" and b["raw"]["st"] == "dikirim", b)
check("Progres naik setelah kiriman lengkap", pct() > p0, (p0, pct())); as_user(U["dpk1"]); h2 = one("select id from data_handovers where assignment_id=%s and status='dikirim'", (j,)); q("select handover_return(%s,'foto buram')", (h2,)); as_user(U["svk"]); b = bag(j); check("Kiriman dikembalikan: RAW dan foto perlu diperbaiki", b["raw"]["st"] == b["foto"]["st"] == "perbaiki", b)
for u in ("svk2","svc"): as_user(U[u]); check(f"{u} tidak melihat kiriman job orang lain", one("select job_bagian(%s)", (j,)) is None)
as_user(U["dpk2"]); print("   DP lain:", fails("select bagian_cek(%s,'gambar',true)", (j,))[:90]); as_user(U["ask"]); check("Asisten anggota tim bisa melihat", one("select job_bagian(%s)", (j,)) is not None); check("Asisten tidak bisa memeriksa", fails("select bagian_cek(%s,'gambar',true)", (j,)) != "")
as_user(U["svk"]); check("PIC tidak bisa mengubah syarat", q("update ref_job_bagian set syarat='tidak' where job_type='topografi' returning 1") == [] )
sup(); q("update assignments set created_at='2026-01-01' where id=%s", (j,)); as_user(U["svk"]); b = bag(j); check("Job lama hanya wajib RAW", b["raw"]["wajib"] and not b["gambar"]["wajib"])
c.rollback(); print("HASIL v0.8.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
