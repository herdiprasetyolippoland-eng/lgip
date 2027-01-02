"""Uji v3.0.0 — Tahap 1 Worker Python: parameter sah, golongan galat, batas ulang, tinjauan, notifikasi.

    LGIP_DB_URL=... LGIP_STORAGE=local LGIP_LOCAL_STORAGE=/tmp/lgipstore python tests/test_v300.py
Database uji dibuang setelah selesai; uji ini benar-benar menjalankan worker (run_one) dengan modul olah tiruan.
"""
import json
import os
import sys
import uuid

import psycopg
import requests
from psycopg.rows import dict_row

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from lgip_worker import core  # noqa: E402
from lgip_worker.core import Config, JobError, run_one, lewat_waktu  # noqa: E402

CFG = Config()
U_TL, U_DP, U_SV, PID = (str(uuid.uuid4()) for _ in range(4))
R = []


def check(name, ok, detail=""):
    R.append(bool(ok))
    print(("  LULUS " if ok else "  GAGAL ") + name + (f" — {str(detail)[:400]}" if not ok and detail != "" else ""), flush=True)


c = psycopg.connect(CFG.db_url, autocommit=True, row_factory=dict_row, options="-c lgip.bypass_guard=on")
def q(s, a=None):
    k = c.execute(s, a); return k.fetchall() if k.description else []
def one(s, a=None):
    r = q(s, a); return list(r[0].values())[0] if r else None
def sup(): c.execute("reset role"); c.execute("select set_config('request.jwt.claim.sub', '', false)")
def sebagai(u): sup(); c.execute("select set_config('request.jwt.claim.sub', %s, false)", (u,)); c.execute("set role authenticated")
def anon(): sup(); c.execute("set role anon")
def gagal(s, a=None):
    try: c.execute(s, a); return ""
    except psycopg.Error as e: return str(e).split("\n")[0]
def kirim(kind, params, u=U_DP):
    sebagai(u); j = one("select enqueue_job(%s,%s,'{}'::uuid[],%s::jsonb)", (PID, kind, json.dumps(params))); sup(); return str(j)
def jb(j): return q("select * from processing_jobs where id=%s", (j,))[0]
def notif(j=None, kind=None): return q("select user_id::text u, kind, title, body from notifications where kind like 'olah_%%' and (%s::text is null or kind = %s) order by created_at", (kind, kind))
def bersih(): c.execute("delete from notifications where kind like 'olah_%'")

c.execute("""insert into auth.users (id,email,raw_user_meta_data) values (%s,'tl@uji','{"full_name":"TL Uji"}'),(%s,'dp@uji','{"full_name":"DP Uji"}'),(%s,'sv@uji','{"full_name":"SV Uji"}')""", (U_TL, U_DP, U_SV))
c.execute("update profiles set active=true, role='team_leader' where id=%s", (U_TL,)); c.execute("update profiles set active=true, role='data_processor', region_id=1 where id=%s", (U_DP,)); c.execute("update profiles set active=true, role='surveyor', region_id=1 where id=%s", (U_SV,))
c.execute("update profiles set active=false where id not in (%s,%s,%s)", (U_TL, U_DP, U_SV))
c.execute("""insert into projects (id, code, name, region_id, status, utm_epsg, boundary, start_date, due_date) values (%s,'UJI-300','Uji worker',1,'active',32748,
             st_multi(st_transform(st_makeenvelope(655000,9309000,655400,9309400,32748),4326)), current_date-5, current_date+20)""", (PID,))

print("== Struktur dan hak ==")
check("Delapan belas jenis olah, 93 parameter, 9 kode galat, mode awal peringatan", one("select count(*) from ref_jenis_olah") == 18 and one("select count(*) from ref_param_olah") == 93 and one("select count(*) from ref_galat") == 9 and one("select value #>> '{}' from app_setting where key='param_mode'") == "peringatan")
check("Tujuh kolom baru di antrean semuanya boleh kosong; daftar status tidak berubah", one("select count(*) from information_schema.columns where table_name='processing_jobs' and column_name in ('golongan_galat','ulang_setelah','tinjau','tinjau_oleh','tinjau_pada','tinjau_catatan','param_masalah') and is_nullable='YES'") == 7 and "cancelled" in one("select pg_get_constraintdef(oid) from pg_constraint where conrelid='processing_jobs'::regclass and pg_get_constraintdef(oid) like '%queued%'"))
anon(); x = [gagal(f"select count(*) from {t}") for t in ("ref_param_olah", "ref_jenis_olah", "ref_galat", "olah_galat")] + [gagal("select param_periksa('terrain','{}')"), gagal("select olah_rekap()"), gagal("select olah_gagal(gen_random_uuid(),'data','X','x')")]; sup()
check("Tanpa login: tabel dan fungsi baru tidak bisa dipakai", all(x), x)
sebagai(U_DP); x = [gagal("update ref_param_olah set maksimum = 1 where jenis='terrain' and nama='cell' returning nama"), gagal("insert into ref_galat(kode,golongan,pesan) values ('X','data','x')"), gagal("insert into olah_galat(jenis,golongan,kode) values ('terrain','data','X')"), gagal("select olah_gagal(gen_random_uuid(),'data','X','x')"), gagal("select olah_lewat_waktu()"), gagal("update app_setting set value='\"tolak\"' where key='param_mode' returning key")]
sup(); check("Data Processing membaca data induk tetapi tidak mengubahnya, dan tidak bisa memanggil fungsi worker", one("select maksimum from ref_param_olah where jenis='terrain' and nama='cell'") == 50 and all(x[1:5]) and one("select value #>> '{}' from app_setting where key='param_mode'") == "peringatan", x)
sebagai(U_TL); x = gagal("update ref_param_olah set maksimum = 40 where jenis='terrain' and nama='cell'"); y = gagal("update ref_jenis_olah set batas_menit = 45 where jenis='terrain'"); sup()
check("Section Head mengubah batas parameter dan batas waktu lewat data induk", x == "" and y == "" and one("select maksimum from ref_param_olah where jenis='terrain' and nama='cell'") == 40 and one("select batas_menit from ref_jenis_olah where jenis='terrain'") == 45)
c.execute("update ref_param_olah set maksimum = 50 where jenis='terrain' and nama='cell'"); c.execute("update ref_jenis_olah set batas_menit = 60 where jenis='terrain'")

print("== Pemeriksaan parameter ==")
SAH = {  # muatan seperti yang dikirim Portal dan aplikasi lapangan
 "ingest": {"source_epsg": 32748, "thin_cell": 2, "ground_only": True},
 "layer_import": {"name": "Jalan", "category": "masterplan", "name_field": "NAMA", "source_epsg": 32748},
 "transform": {"source_epsg": 4326, "geoid": {"bucket": "reference", "path": "geoid/x.tif", "mode": "ellipsoid_to_orthometric"}},
 "terrain": {"name": "EG UJI", "kind": "EG", "contour_minor": 0.5, "contour_major": 2.5, "boundary": "project", "boundary_buffer": 0, "breakline_file_ids": [], "exclude_codes": ["PHN", "TL"],
             "suitability": {"s1_max_slope": 8, "s2_max_slope": 15, "s3_max_slope": 25, "flood_elevation": None}, "anomaly_min_abs": 1.0, "steep_pct": 100, "assignment_id": str(uuid.uuid4())},
 "surface_compare": {"base_surface_id": str(uuid.uuid4()), "design_elevation": 21.5, "cell": 0.5, "boundary": "project", "change_threshold": 0.1},
 "civil3d_export": {"surface_id": str(uuid.uuid4()), "title": "EG", "due_date": "2027-01-15", "create_deliverable": True},
 "civil3d_import": {"kind": "IMPORT", "cell": 0.5, "assignment_id": str(uuid.uuid4())},
 "qfield_package": {}, "qfield_import": {"package_id": str(uuid.uuid4())}}
TIDAK = {"ingest": ({"thin_cell": 0.01, "max_points": 5.5}, {"thin_cell", "max_points"}), "layer_import": ({"name": 5}, {"name"}), "transform": ({"geoid": "x.tif"}, {"geoid"}),
 "terrain": ({"kind": "XX", "contour_minor": 0.01, "contour_major": 0.01, "suitability": {"s1_max_slope": 20, "s2_max_slope": 15}, "aneh": 1}, {"kind", "contour_minor", "contour_major", "suitability", "aneh"}),
 "surface_compare": ({"cell": 0}, {"base_surface_id", "compare_surface_id", "cell"}), "civil3d_export": ({"due_date": "besok"}, {"surface_id", "due_date"}), "civil3d_import": ({"max_dz": 1000, "compute_volume": "ya"}, {"max_dz", "compute_volume"}),
 "qfield_package": ({"salah": 1}, {"salah"}), "qfield_import": ({"package_id": [1]}, {"package_id"})}
sebagai(U_DP); bad = [k for k, p in SAH.items() if not one("select param_periksa(%s,%s::jsonb)", (k, json.dumps(p)))["sah"]]
check("Muatan sah untuk sembilan jenis pekerjaan diterima tanpa masalah", not bad, bad)
bad = {}
for k, (p, harap) in TIDAK.items():
    v = one("select param_periksa(%s,%s::jsonb)", (k, json.dumps(p))); dapat = {m["nama"] for m in v["masalah"]}
    if v["sah"] or dapat != harap: bad[k] = (dapat, harap)
check("Muatan keliru untuk sembilan jenis pekerjaan ditandai, dan semua masalahnya disebut sekaligus", not bad, bad)
v = one("select param_periksa('terrain','{}'::jsonb)"); sup()
check("Parameter lengkap berisi nilai bawaan dari data induk", v["lengkap"].get("contour_minor") == 0.5 and v["lengkap"].get("kind") == "EG" and v["lengkap"].get("dxf_max_faces") == 60000 and "cell" not in v["lengkap"], v["lengkap"])
j1 = kirim("surface_compare", TIDAK["surface_compare"][0]); r = jb(j1)
check("Mode peringatan: pekerjaan tetap masuk antrean dan masalahnya tercatat", r["status"] == "queued" and {m["nama"] for m in r["param_masalah"]} == TIDAK["surface_compare"][1], r["param_masalah"])
c.execute("update processing_jobs set status='cancelled' where id=%s", (j1,))
c.execute("update app_setting set value='\"tolak\"' where key='param_mode'")
sebagai(U_DP); x = gagal("select enqueue_job(%s,'surface_compare','{}'::uuid[],%s::jsonb)", (PID, json.dumps(TIDAK["surface_compare"][0]))); n0 = one("select count(*) from processing_jobs"); y = gagal("select enqueue_job(%s,'surface_compare','{}'::uuid[],%s::jsonb)", (PID, json.dumps(SAH["surface_compare"]))); sup()
check("Mode tolak: ditolak saat dikirim dengan satu pesan yang menyebut tiap parameter; yang sah tetap diterima", x.startswith("Parameter tidak sah: ") and all(n in x for n in ("base_surface_id wajib diisi", "compare_surface_id", "cell = 0 di bawah batas 0.1 m")) and y == "" and one("select count(*) from processing_jobs") == n0 + 1, (x, y))
c.execute("update processing_jobs set status='cancelled' where status='queued'")
sebagai(U_SV); x = gagal("select enqueue_job(%s,'surface_compare','{}'::uuid[],'{}'::jsonb)", (PID,)); sup()
check("Hak kirim tidak berubah: petugas lapangan tetap ditolak", "Pengolahan data hanya" in x or "regional" in x, x)

print("== Worker: golongan galat, ulang, parkir ==")
N = {"n": 0, "gagal_dulu": 0, "galat": None}
def h_tiruan(job):
    N["n"] += 1
    if N["galat"] is not None and N["n"] <= N["gagal_dulu"]: raise N["galat"]
    if job.params.get("name") == "berkas": job.register_file(name=f"hasil_{job.id}.csv", fmt="CSV", data=b"a,b\n1,2\n", product="uji", sources=[])
    return {"ringkasan": "Uji selesai"}
H = {k: h_tiruan for k in ("surface_compare", "civil3d_export", "ingest")}
def jalankan(j, n=1, galat=None, gagal_dulu=0, mundur=True):
    N.update(n=0, galat=galat, gagal_dulu=gagal_dulu)
    for _ in range(n):
        if mundur: c.execute("update processing_jobs set ulang_setelah = now() - interval '1 second' where id=%s and ulang_setelah is not null", (j,))
        run_one(CFG, H, j)
    return jb(j)
OK = SAH["surface_compare"]
bersih(); j = kirim("surface_compare", OK); r = jalankan(j); n = notif()
check("Berhasil: selesai, satu notifikasi ke peminta saja", r["status"] == "done" and r["golongan_galat"] is None and [(x["u"], x["kind"]) for x in n] == [(U_DP, "olah_selesai")] and "Banding permukaan selesai" in n[0]["title"], n)
bersih(); j = kirim("surface_compare", OK); r = jalankan(j, galat=JobError("Kode titik di luar standar"), gagal_dulu=9); n = notif(); g = q("select * from olah_galat where job_id=%s", (j,))
check("Galat data: gagal pada percobaan pertama, tidak diulang, tidak diparkir, tercatat", r["status"] == "failed" and r["golongan_galat"] == "data" and r["tinjau"] is None and r["attempts"] == 1 and len(g) == 1 and g[0]["kode"] == "DATA" and g[0]["versi_worker"] == core.VERSION and r["message"] == "Kode titik di luar standar", (r["status"], g))
check("Gagal: satu notifikasi untuk peminta dan satu untuk Section Head, berisi saran", sorted(x["u"] for x in n) == sorted([U_DP, U_TL]) and all(x["kind"] == "olah_gagal" and "Saran:" in x["body"] for x in n), n)
bersih(); j = kirim("surface_compare", OK); N.update(n=0, galat=requests.exceptions.ConnectionError("putus"), gagal_dulu=2); run_one(CFG, H, j); r = jb(j)
menit = one("select round(extract(epoch from (ulang_setelah - now())) / 60.0, 1) from processing_jobs where id=%s", (j,))
check("Galat sementara, percobaan 1: diantre ulang dengan jeda sekitar 2 menit", r["status"] == "queued" and r["golongan_galat"] == "sementara" and 1.8 <= float(menit) <= 2.1 and "Diulang otomatis" in r["message"], (r["status"], menit))
check("Selama masa tunggu pekerjaan tidak bisa diambil worker", run_one(CFG, H, j) is False and jb(j)["attempts"] == 1)
c.execute("update processing_jobs set ulang_setelah = now() - interval '1 second' where id=%s", (j,)); run_one(CFG, H, j); menit = one("select round(extract(epoch from (ulang_setelah - now())) / 60.0, 1) from processing_jobs where id=%s", (j,))
c.execute("update processing_jobs set ulang_setelah = now() - interval '1 second' where id=%s", (j,)); run_one(CFG, H, j); r = jb(j); n = notif()
check("Percobaan 2 jeda sekitar 4 menit; percobaan 3 berhasil; dua galat tercatat; hanya satu notifikasi (selesai)", 3.8 <= float(menit) <= 4.1 and r["status"] == "done" and r["attempts"] == 3 and one("select count(*) from olah_galat where job_id=%s and golongan='sementara' and kode='PENYIMPANAN'", (j,)) == 2 and [x["kind"] for x in n] == ["olah_selesai"], (menit, r["status"], r["attempts"], n))
bersih(); j = kirim("surface_compare", OK); r = jalankan(j, n=3, galat=requests.exceptions.Timeout("lama"), gagal_dulu=9); n = notif()
check("Galat sementara tiga kali: berhenti, diparkir untuk Section Head, satu notifikasi 'perlu ditinjau' per penerima", r["status"] == "failed" and r["attempts"] == 3 and r["tinjau"] == "perlu" and one("select count(*) from olah_galat where job_id=%s", (j,)) == 3 and len(n) == 2 and all("perlu ditinjau" in x["title"] for x in n), (r["status"], r["attempts"], r["tinjau"], n))
j_parkir = j
bersih(); j = kirim("surface_compare", OK); r = jalankan(j, galat=ValueError("nilai aneh"), gagal_dulu=9); g = q("select id, kode, golongan from olah_galat where job_id=%s", (j,))[0]; j_program = j
check("Galat program: tidak diulang, langsung diparkir", r["status"] == "failed" and r["attempts"] == 1 and r["golongan_galat"] == "program" and r["tinjau"] == "perlu" and g["kode"] == "TAK_TERDUGA" and "ValueError" in r["message"], (r["status"], g))
sebagai(U_DP); x = gagal("select rincian from olah_galat where id=%s", (g["id"],)); y = one("select olah_rincian(%s)", (g["id"],)); z = one("select count(*) from olah_galat where id=%s", (g["id"],)); sebagai(U_TL); w = one("select olah_rincian(%s)", (g["id"],)); sup()
check("Rincian teknis hanya terbaca Section Head; Data Processing melihat catatan galat tanpa rinciannya", x != "" and y is None and z == 1 and w and "Traceback" in w and "ValueError" in w, (x, y, z, (w or "")[:60]))
sebagai(U_SV); x = one("select count(*) from olah_galat"); sup(); check("Petugas lapangan tidak melihat catatan galat", x == 0, x)
j = str(one("insert into processing_jobs (project_id, kind, params, requested_by) values (%s,'surface_compare',%s::jsonb,%s) returning id", (PID, json.dumps({"cell": 0}), U_DP))); r = jalankan(j)
check("Mode tolak, pekerjaan tak sah yang masuk langsung ke antrean: worker menggagalkannya tanpa menjalankan modul dan tanpa mengulang", r["status"] == "failed" and r["golongan_galat"] == "data" and N["n"] == 0 and one("select kode from olah_galat where job_id=%s", (j,)) == "PARAMETER" and r["message"].startswith("Parameter tidak sah"), (r["status"], N["n"], r["message"]))
c.execute("update app_setting set value='\"peringatan\"' where key='param_mode'"); j = str(one("insert into processing_jobs (project_id, kind, params, requested_by) values (%s,'surface_compare',%s::jsonb,%s) returning id", (PID, json.dumps({"cell": 0}), U_DP))); r = jalankan(j)
check("Mode peringatan: pekerjaan tetap dijalankan dan peringatannya masuk log", r["status"] == "done" and N["n"] == 1 and "Peringatan. Parameter tidak sah" in (r["log"] or ""), (r["status"], (r["log"] or "")[-200:]))
j = str(one("insert into processing_jobs (project_id, kind, params, requested_by) values (%s,'transform','{}'::jsonb,%s) returning id", (PID, U_DP))); r = jalankan(j)
check("Jenis pekerjaan yang tidak dikenal worker: gagal dengan pesan jelas dan diparkir", r["status"] == "failed" and r["tinjau"] == "perlu" and "tidak dikenal worker" in r["message"], (r["status"], r["message"]))

print("== Batas waktu, hasil kembar, metadata ==")
j = kirim("surface_compare", OK); c.execute("update processing_jobs set status='running', attempts=1, started_at = now() - interval '61 minutes' where id=%s", (j,)); n = lewat_waktu(CFG); r = jb(j)
check("Pekerjaan berjalan melewati batas 60 menit: dihentikan, tercatat LEWAT_WAKTU, diantre ulang", n == 1 and r["status"] == "queued" and one("select kode from olah_galat where job_id=%s", (j,)) == "LEWAT_WAKTU", (n, r["status"]))
c.execute("update processing_jobs set status='running', attempts=3, started_at = now() - interval '61 minutes' where id=%s", (j,)); n = lewat_waktu(CFG); r = jb(j)
check("Melewati batas waktu pada percobaan ketiga: gagal dan diparkir", n == 1 and r["status"] == "failed" and r["tinjau"] == "perlu", (n, r["status"], r["tinjau"]))
j = kirim("surface_compare", OK); c.execute("update processing_jobs set status='running', attempts=1, started_at = now() - interval '30 minutes' where id=%s", (j,)); n = lewat_waktu(CFG)
check("Pekerjaan yang masih di dalam batas waktu tidak diganggu", n == 0 and jb(j)["status"] == "running"); c.execute("update processing_jobs set status='cancelled' where id=%s", (j,))
j = kirim("surface_compare", dict(OK, name="berkas")); r = jalankan(j); f = q("select metadata from survey_files where metadata->>'job_id' = %s", (j,))
check("Metadata hasil: versi worker, sidik kode, lama proses, dan parameter lengkap", len(f) == 1 and f[0]["metadata"].get("worker") == core.VERSION and "sidik_kode" in f[0]["metadata"] and f[0]["metadata"].get("lama_detik") is not None and f[0]["metadata"].get("params_lengkap", {}).get("boundary") == "project", f)
c.execute("update processing_jobs set status='queued' where id=%s", (j,)); r = jalankan(j)
check("Mengulang pekerjaan yang sudah menghasilkan berkas tidak membuat berkas kedua dan tidak menjalankan modul lagi", r["status"] == "done" and N["n"] == 0 and one("select count(*) from survey_files where metadata->>'job_id' = %s", (j,)) == 1 and "percobaan sebelumnya" in r["message"], (r["status"], N["n"], r["message"]))

print("== Tinjauan Section Head dan rekap ==")
sebagai(U_DP); x = gagal("select olah_tinjau(%s,'ulang')", (j_parkir,)); sebagai(U_TL); y = gagal("select olah_tinjau(%s,'tutup')", (j_program,)); z = gagal("select olah_tinjau(%s,'hapus','x')", (j_program,))
v = one("select olah_tinjau(%s,'ulang','coba lagi')", (j_parkir,)); w = one("select olah_tinjau(%s,'tutup','sudah dilaporkan ke pengembang')", (j_program,)); k = gagal("select olah_tinjau(%s,'tutup','lagi')", (j_program,)); sup()
check("Hanya Section Head yang meninjau; menutup wajib bercatatan; aksi tak dikenal dan tinjauan kedua ditolak", x != "" and y != "" and z != "" and k != "", (x, y, z, k))
check("Ulangi membuat pekerjaan baru yang antre; pekerjaan lama ditutup dengan catatan siapa dan kapan", v["pekerjaan_baru"] and jb(v["pekerjaan_baru"])["status"] == "queued" and jb(j_parkir)["tinjau"] == "ditutup" and str(jb(j_parkir)["tinjau_oleh"]) == U_TL and "Diulang" in jb(j_parkir)["tinjau_catatan"] and jb(j_program)["tinjau_catatan"] == "sudah dilaporkan ke pengembang")
c.execute("update processing_jobs set status='cancelled' where id=%s", (v["pekerjaan_baru"],))
sebagai(U_TL); k = one("select olah_rekap(30)"); sebagai(U_DP); k2 = one("select olah_rekap()"); sebagai(U_SV); x = gagal("select olah_rekap()"); sup()
sc = next(x_ for x_ in k["per_jenis"] if x_["jenis"] == "surface_compare")
check("Rekap: jumlah selesai, galat data, gangguan sementara, dan galat program per jenis cocok dengan kejadian uji", len(k["per_jenis"]) == 18 and sc["selesai"] == one("select count(*) from processing_jobs where kind='surface_compare' and status='done'") and sc["data"] == 2 and sc["sementara"] == 7 and sc["program"] == 1 and k["tersering"][0]["kode"] == "PENYIMPANAN" and k2["hari"] == 30 and x != "", (sc, k["tersering"][:2], x))
check("Rekap menghitung yang masih perlu ditinjau", k["perlu_ditinjau"] == one("select count(*) from processing_jobs where tinjau='perlu'"), k["perlu_ditinjau"])

print("== Kesesuaian mundur ==")
bersih(); j = kirim("civil3d_export", SAH["civil3d_export"]); c.execute("select * from claim_job('worker-lama', %s)", (j,)); c.execute("update processing_jobs set status='failed', finished_at=now(), message='ValueError: lama' where id=%s", (j,)); n = notif(); sup()
check("Worker versi 2.0.0 (menulis status gagal langsung): notifikasi tetap terkirim ke peminta dan Section Head", len(n) == 2 and jb(j)["golongan_galat"] is None, n)
sebagai(U_TL); lain = next(x_ for x_ in one("select olah_rekap()")["per_jenis"] if x_["jenis"] == "civil3d_export")["lain"]; v = one("select retry_job(%s)", (j,)); sup()
check("Tombol Ulangi (retry_job) tetap bekerja; kegagalan worker lama terhitung 'belum digolongkan'", lain == 1 and jb(str(v))["status"] == "queued", (lain, v)); c.execute("update processing_jobs set status='cancelled' where id=%s", (v,))
bersih(); j = str(one("insert into processing_jobs (project_id, kind, params, requested_by) values (%s,'ingest','{}'::jsonb,%s) returning id", (PID, U_DP))); r = jalankan(j); n = notif()
check("Ingest selesai mengirim satu notifikasi ke peminta (bukan PIC job itu)", r["status"] == "done" and [x["kind"] for x in n] == ["olah_selesai"], (r["status"], n))
c.execute(open(os.path.join(os.path.dirname(__file__), "..", "..", "supabase", "61_v300.sql"), encoding="utf-8").read())
check("Skrip dijalankan ulang: data induk yang diubah, catatan galat, dan pemicu tetap; tercatat di buku migrasi", one("select count(*) from olah_galat") > 10 and one("select count(*) from skema_migrasi where nomor = 61") == 1 and one("select count(*) from pg_trigger where tgname='trg_zz_olah_kabar'") == 1 and one("select count(*) from ref_param_olah") == 93)
print("HASIL v3.0.0: %d/%d uji lulus" % (sum(R), len(R))); sys.exit(0 if all(R) else 1)
