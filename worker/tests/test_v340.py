"""Uji v3.4.0: satu hitungan tahap job di semua layar (kolom lama diturunkan dari ref_tahap) dan aturan retensi catatan (rollback)."""
import os, uuid, sys, json
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
def anon(): q("reset role"); q("select set_config('request.jwt.claim.sub','',true)"); q("set local role anon")
sup()
print("== Satu hitungan tahap ==")
check("Migrasi 66 dan 67 tercatat", one("select count(*) from skema_migrasi where nomor in (66, 67)") == 2)
check("Dua hitungan lama tidak ada lagi", one("select count(*) from pg_proc where proname in ('job_base_stage','job_pct')") == 0)
check("Tidak ada fungsi atau view yang masih menyebut hitungan lama", one("select (select count(*) from pg_proc where pronamespace='public'::regnamespace and prosrc ~ 'job_base_stage|job_pct') + (select count(*) from pg_views where schemaname='public' and definition ~ 'job_base_stage|job_pct')") == 0)
T = {r["kode"]: r for r in q("select * from ref_tahap")}
as_user(U["sh"]); wo = one("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id,sow_code) values ('wo 340','LAC','B','W340',%s,'06') returning id", (L["CRESTWD"],))
j = uuid.uuid4(); q("insert into assignments(id,title,object_name,job_type,assigned_to,location_id,target_area_ha,due_date,work_order_id,sow_code) values (%s,'job 340','x','topografi',%s,%s,1,'2020-01-02',%s,'06')", (j, U["svk"], L["CRESTWD"], wo))
def semua(langkah, kode):
    """tahap yang sama terbaca di papan job, v_job_stage, Command Center, dan Ruang kendali, untuk tiap peran yang boleh melihat job"""
    beda = []; t = T[kode]
    for u in ("sh", "svk", "dpk1"):
        as_user(U[u]); b = q("select tahap_kode, tahap_nama, tahap_persen, stage_code, stage_name, stage_pct from v_job_board where id=%s", (j,)); s = q("select tahap_kode, tahap_nama, tahap_persen, stage_code, stage_name, progress_pct from v_job_stage where id=%s", (j,))
        if not b or not s: beda.append((u, "tidak terlihat")); continue
        b, s = b[0], s[0]; harap = (kode, t["nama"], float(t["persen"]), t["status_kode"], t["nama"], float(t["persen"]))
        for n, x in (("papan", b), ("tahap", s)):
            v = tuple(float(y) if i in (2, 5) and y is not None else y for i, y in enumerate(x.values()))
            if v != harap: beda.append((u, n, v))
        c = [x for x in (one("select job_aktif()") or []) if x["id"] == str(j)]
        if c and (c[0]["tahap_nama"], float(c[0]["tahap_persen"])) != (t["nama"], float(t["persen"])): beda.append((u, "command center", c[0]["tahap_nama"], c[0]["tahap_persen"]))
        if not c and u == "sh": beda.append((u, "tidak ada di command center"))
    as_user(U["sh"]); one("select tautan_kendali(p_aktif => true)"); sup(); k = one("select kunci from cc_tautan limit 1")
    if not k: beda.append(("ruang kendali", "tautan tidak ada"))
    else:
        kd = one("select job_code from assignments where id=%s", (j,)); r = [x for x in one("select kendali_buka(%s)", (k,))["job"] if x["kode"] == kd]
        if not r or (r[0]["tahap"], float(r[0]["persen"])) != (t["nama"], float(t["persen"])): beda.append(("ruang kendali", r[0]["tahap"] if r else None, r[0]["persen"] if r else None))
    check(f"{langkah}: tahap {t['nama']} {float(t['persen']):.0f}% sama di papan, daftar job, Command Center, dan Ruang kendali", not beda, beda)
semua("Job baru", "terima"); terima(); semua("Job diterima", "siap")
as_user(U["svk"]); q("insert into field_checkins(assignment_id, kind, geom) values (%s,'check_in', st_setsrid(st_makepoint(106.61,-6.23),4326)) returning 1", (j,)); semua("Check-in pertama", "ukur")
sup(); r = q("select job_aktif, job_selesai, job_hold, job_terlambat, progres_aktif from v_sow_summary where code='06'")[0]
check("Ringkasan SOW: job aktif dan terlambat terhitung", r["job_aktif"] >= 1 and r["job_terlambat"] >= 1 and r["job_hold"] == 0, r); a0 = r
as_user(U["svk"]); q("select hold_job(%s,true,'Izin akses belum ada')", (j,)); sup(); s = q("select stage_code, stage_name, progress_pct, tahap_kode from v_job_stage where id=%s", (j,))[0]; r = q("select * from v_sow_summary where code='06'")[0]
check("Job ditahan: nama Ditahan, persen tetap 25, tidak lagi terhitung aktif maupun terlambat", s["tahap_kode"] == "tahan" and s["stage_code"] == "90" and float(s["progress_pct"]) == 25 and r["job_hold"] == a0["job_hold"] + 1 and r["job_aktif"] == a0["job_aktif"] - 1 and r["job_terlambat"] == a0["job_terlambat"] - 1, (s, r))
as_user(U["svk"]); q("select hold_job(%s,false)", (j,)); sup(); w = q("select progress_pct from v_work_orders where id=%s", (wo,))[0]; p = q("select h.progress_pct from v_project_health h join assignments a on a.project_id = h.id where a.id=%s", (j,))[0]
check("Progres Work Order memakai persen tahap yang sama", float(w["progress_pct"]) == 25, w)
check("Progres proyek terhitung dari persen tahap", p["progress_pct"] is not None and 0 <= float(p["progress_pct"]) <= 100, p)
q("update assignments set status='cancelled' where id=%s returning 1", (j,)); s = q("select stage_code, stage_name, progress_pct, tahap_persen from v_job_stage where id=%s", (j,))[0]
check("Job dibatalkan: kode 99, tanpa persen tahap, kolom lama 0", s["stage_code"] == "99" and s["tahap_persen"] is None and float(s["progress_pct"]) == 0, s)
as_user(U["sh"]); q("update ref_tahap set nama='Siap diukur', persen=12 where kode='siap' returning 1"); sup(); check("Nama dan persen yang diubah Section Head langsung menjadi nama di kolom lama", one("select count(*) from v_job_stage where tahap_kode='siap' and (stage_name <> 'Siap diukur' or progress_pct <> 12)") == 0)

print("== Aturan retensi ==")
R = {r["kode"]: r for r in q("select * from ref_retensi order by urut")}
check("Lima aturan dengan angka yang disetujui", {k: (v["hari"], v["cara"]) for k, v in R.items()} == {"kabar": (90, "hapus"), "posisi": (365, "kosongkan"), "audit": (730, "hapus"), "olah": (180, "kosongkan"), "jadwal": (180, "hapus")}, R)
check("Mode awal hanya menghitung", one("select value from app_setting where key='retensi_mode'") == "hitung")
check("Berkas ukur, foto, dan titik tidak disebut fungsi retensi", one("select count(*) from pg_proc where proname in ('retensi_olah','retensi_jalankan') and prosrc ~ 'survey_files|survey_points|field_photos|storage|deliverables'") == 0)
u = U["svk"]; K = {}
for n, baca in (("lama_dibaca", "now() - interval '91 days'"), ("lama_belum", "null"), ("baru_dibaca", "now() - interval '89 days'")): K[n] = one(f"insert into notifications(user_id,kind,title,created_at,read_at) values (%s,'uji',%s,now() - interval '200 days',{baca}) returning id", (u, n))
q("set local session_replication_role='replica'")
c1, c2 = [one("insert into field_checkins(user_id,kind,at,geom,accuracy_m,device_info) values (%s,'position',now() - make_interval(days => %s),st_setsrid(st_makepoint(106.6,-6.2),4326),5,'HP uji') returning id", (u, h)) for h in (366, 364)]
pj = one("select id from projects limit 1"); o1, o2 = [one("insert into processing_jobs(project_id,kind,status,log,result,requested_at,finished_at) values (%s,'layer_import','done','isi log','{\"ok\":1}',now() - make_interval(days => %s),now() - make_interval(days => %s)) returning id", (pj, h, h)) for h in (181, 179)]
g1, g2, g3 = [one("insert into audit_log(at,table_name,row_id,action) values (now() - make_interval(days => %s),'uji','x','UPDATE') returning id", (h,)) for h in (800, 740, 700)]
q("set local session_replication_role='origin'")
ada = lambda t, i: one(f"select count(*) from {t} where id=%s", (i,)) == 1
n0 = one("select count(*) from retensi_jalan"); h = one("select retensi_jalankan()"); k = {x["kode"]: x for x in h["aturan"]}
check("Mode hitung: yang lewat masa simpan terhitung tepat", h["mode"] == "hitung" and k["kabar"]["kena"] == 1 and k["posisi"]["kena"] == 1 and k["olah"]["kena"] == 1 and k["audit"]["kena"] == 2 and all(x["galat"] is None for x in h["aturan"]), h)
check("Mode hitung: tidak ada yang terhapus atau dikosongkan", all(x["diproses"] == 0 for x in h["aturan"]) and ada("notifications", K["lama_dibaca"]) and ada("audit_log", g1) and one("select lat from field_checkins where id=%s", (c1,)) is not None and one("select log from processing_jobs where id=%s", (o1,)) == "isi log")
check("Tiap jalan tercatat", one("select count(*) from retensi_jalan") == n0 + 5)
q("update app_setting set value='\"hapus\"' where key='retensi_mode' returning 1"); h = one("select retensi_jalankan()"); k = {x["kode"]: x for x in h["aturan"]}
check("Mode hapus: kabar lama yang sudah dibaca hilang; yang belum dibaca dan yang baru tetap", not ada("notifications", K["lama_dibaca"]) and ada("notifications", K["lama_belum"]) and ada("notifications", K["baru_dibaca"]) and k["kabar"]["diproses"] == 1, k["kabar"])
x = q("select at, user_id, lat, lon, geom, accuracy_m, device_info from field_checkins where id=%s", (c1,))[0]; y = one("select lat from field_checkins where id=%s", (c2,))
check("Mode hapus: koordinat posisi di atas 12 bulan dikosongkan, waktunya tetap; posisi 364 hari utuh", x["lat"] is None and x["geom"] is None and x["device_info"] is None and x["at"] is not None and y is not None, x)
x = q("select log, result, status from processing_jobs where id=%s", (o1,))[0]; check("Mode hapus: log pekerjaan server dikosongkan, hasilnya tetap; pekerjaan 179 hari utuh", x["log"] is None and x["result"] == {"ok": 1} and one("select log from processing_jobs where id=%s", (o2,)) == "isi log", x)
check("Mode hapus: catatan audit tidak dihapus selama belum diarsipkan", k["audit"]["kena"] == 2 and k["audit"]["diproses"] == 0 and ada("audit_log", g1) and ada("audit_log", g2), k["audit"])
q("update ref_retensi set arsip_sampai = (now() - interval '760 days')::date where kode='audit' returning 1"); q("select retensi_jalankan()")
check("Sesudah diarsipkan sampai suatu tanggal: hanya audit sebelum tanggal itu yang dihapus", not ada("audit_log", g1) and ada("audit_log", g2) and ada("audit_log", g3))
q("update ref_retensi set aktif = false where kode='kabar' returning 1"); h = one("select retensi_jalankan()"); check("Aturan yang dinonaktifkan tidak dijalankan", "kabar" not in [x["kode"] for x in h["aturan"]], h)
q("update app_setting set value='\"entah\"' where key='retensi_mode' returning 1"); check("Mode yang tidak dikenal dianggap hanya menghitung", one("select retensi_jalankan()")["mode"] == "hitung")
as_user(U["sh"]); d = one("select retensi_lihat()"); a = fails("update ref_retensi set hari = 120 where kode='kabar' returning 1"); b = fails("update ref_retensi set hari = 10 where kode='kabar' returning 1"); e = fails("update ref_retensi set hari = 300 where kode='audit' returning 1")
check("Section Head melihat dan mengubah masa simpan; di bawah 30 hari (audit 365) ditolak", len(d["aturan"]) == 5 and a == "" and b != "" and e != "", (a, b, e))
x = {}
for n in ("svk", "dpk1"): as_user(U[n]); x[n] = (fails("select retensi_lihat()"), len(q("select 1 from ref_retensi")), fails("select retensi_jalankan()"), fails("select retensi_olah('kabar', true)"))
anon(); x["tamu"] = (fails("select retensi_lihat()"), 0, fails("select retensi_jalankan()"), fails("select retensi_olah('kabar', true)")); sup()
check("Peran lain dan tamu tidak bisa melihat, menjalankan, atau membaca aturannya", all(v[0] and v[1] == 0 and v[2] and v[3] for v in x.values()), x)
c.rollback(); print("HASIL v3.4.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
