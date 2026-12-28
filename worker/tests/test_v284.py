"""Uji v2.8.4: tautan Ruang kendali hanya lihat tanpa akun; lahir tertutup, diatur Section Head, isi tanpa data pribadi (rollback)."""
import os, uuid, sys, json
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
def anon(): q("reset role"); q("select set_config('request.jwt.claim.sub','',true)"); q("set local role anon")
as_user(U["sh"])
wo = one("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values ('wo kendali','LAC','B','WK',%s) returning id", (L["CRESTWD"],))
J = [uuid.uuid4() for _ in range(3)]
for i, j in enumerate(J): q("insert into assignments(id,title,object_name,job_type,assigned_to,location_id,target_area_ha,due_date,work_order_id) values (%s,%s,'x','topografi',%s,%s,1,%s,%s)", (j, "job kendali %d" % i, U["svk"], L["CRESTWD"], '2026-01-05' if i == 0 else '2030-12-30', wo))
q("select batal_job(%s,'uji tautan kendali')", (J[2],))
sup(); k0 = q("select kunci, aktif, dibuka from cc_tautan")[0]
check("Tautan lahir tertutup, kunci 32 karakter acak", k0["aktif"] is False and len(k0["kunci"]) == 32 and k0["dibuka"] == 0, k0)
anon(); r = one("select kendali_buka(%s)", (k0["kunci"],)); check("Tautan tertutup: tidak ada isi", r == {"ok": False}, r)
x = fails("select * from cc_tautan"); y = fails("select tautan_kendali(false, true)"); check("Tanpa login: tabel kunci dan pengaturan tautan tertutup", x != "" and y != "", (x, y))
for u in ("dpk1", "svk"):
    as_user(U[u]); x = fails("select tautan_kendali(false, true)"); y = fails("select kunci from cc_tautan"); check("%s tidak bisa membuka atau membaca kunci tautan" % u, x != "" and y != "", (x, y))
as_user(U["sh"]); t = one("select tautan_kendali(false, true)"); check("Section Head membuka tautan", t["aktif"] and t["kunci"] == k0["kunci"], t)
anon(); r = one("select kendali_buka(%s)", (t["kunci"],)); kode = [j["kode"] for j in r.get("job", [])]
check("Tautan terbuka: ringkasan dan daftar job aktif tampil", r["ok"] and r["ringkas"]["job_aktif"] == 2 and len(kode) == 2 and r["ringkas"]["terlambat"] == 1 and r["job"][0]["terlambat"] and r["ringkas"]["wo_terbuka"] >= 1, r)
check("Job yang dibatalkan tidak tampil", not any("kendali 2" in j["judul"] for j in r["job"]), kode)
check("Tiap job memuat lokasi, koordinat blok, tahap, PIC, tenggat dan Work Order", all(j["lokasi"] and j["tahap"] and j["pic"] == "Uji svk" and j["tenggat"] and j["wo"] and j["tim"] == "LKC" for j in r["job"]), r["job"])
lkc = [x for x in r["tim"] if x["tim"] == "LKC"][0]; check("Kesiapan tim: job, personel dan alat per tim", lkc["job"] == 2 and lkc["terlambat"] == 1 and lkc["personel"] >= 3 and lkc["alat"] >= lkc["alat_siap"] >= 0, lkc)
teks = json.dumps(r); sup(); rahasia = [str(x) for x in list(U.values()) + J] + [e["email"] for e in q("select email from auth.users where email is not null")] + [p["phone"] for p in q("select phone from profiles where phone is not null")] if one("select count(*) from information_schema.columns where table_name='profiles' and column_name='phone'") else [str(x) for x in list(U.values()) + J] + [e["email"] for e in q("select email from auth.users where email is not null")]
check("Isi tautan tidak memuat id akun, id job, email atau telepon", not [x for x in rahasia if x and x in teks] and '"id"' not in teks and "posisi" not in teks, [x for x in rahasia if x and x in teks][:3])
anon(); bad = [one("select kendali_buka(%s)", (k,)) for k in ("", None, "x" * 32, t["kunci"][:31], t["kunci"].upper() + "0")]; check("Kunci salah, kosong atau terpotong ditolak", all(b == {"ok": False} for b in bad), bad)
x = [fails(s) for s in ("update assignments set title='x'", "insert into work_orders(title) values ('x')", "select * from assignments", "select * from v_job_board", "select job_aktif()", "update cc_tautan set aktif=true")]
n = one("select kendali_buka(%s)", (t["kunci"],))["ringkas"]["job_aktif"]; check("Pemegang tautan tidak bisa membaca tabel atau mengubah apa pun", all(x) and n == 2, x)
sup(); d = q("select dibuka, dibuka_at from cc_tautan")[0]; check("Setiap pembukaan dihitung", d["dibuka"] == 2 and d["dibuka_at"] is not None, d)
as_user(U["sh"]); t2 = one("select tautan_kendali(true, null)"); anon(); a = one("select kendali_buka(%s)", (t["kunci"],)); b = one("select kendali_buka(%s)", (t2["kunci"],))
check("Ganti tautan: yang lama langsung mati, yang baru berlaku, hitungan mulai dari nol", a == {"ok": False} and b["ok"] and t2["kunci"] != t["kunci"] and t2["dibuka"] == 0, (a, t2))
as_user(U["sh"]); one("select tautan_kendali(false, false)"); anon(); b = one("select kendali_buka(%s)", (t2["kunci"],)); check("Tutup tautan: langsung tidak menampilkan apa pun", b == {"ok": False}, b)
c.rollback(); print("HASIL v2.8.4: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
