"""Uji v0.4.3 — penguatan keamanan, tautan personel, audit, pemeliharaan, RLS cepat.
LGIP_DB_URL="host=... dbname=..." python tests/test_v043.py   (semua perubahan dibatalkan / rollback)"""
import json, os, uuid
import psycopg
from psycopg.rows import dict_row
R = []
def check(n, ok, d=""):
    R.append({"uji": n, "lulus": bool(ok), "detail": str(d)}); print(("  LULUS " if ok else "  GAGAL ") + n, "" if ok else f"— {d}")
c = psycopg.connect(os.environ["LGIP_DB_URL"], row_factory=dict_row); c.autocommit = False
def q(s, a=None):
    k = c.execute(s, a); return k.fetchall() if k.description else []
def as_user(u, role="authenticated"):
    q("reset role"); q("select set_config('request.jwt.claim.sub', %s, true)", (str(u) if u else "",)); q(f"set local role {role}")
def sup(): q("reset role"); q("select set_config('request.jwt.claim.sub','',true)")
def fails(s, a=None):
    q("savepoint s")
    try: q(s, a); q("release savepoint s"); return None
    except psycopg.Error as e: q("rollback to savepoint s"); return str(e).split("\n")[0]
A, H, V = (uuid.uuid4() for _ in range(3))
kwc = q("select id from regions where code='LKC'")[0]["id"]
q("set local lgip.bypass_guard='on'"); q("update profiles set role='executive' where role='admin'"); q("set local lgip.bypass_guard='off'")
for u, e in ((A, "adm@uji.id"), (H, "sh@uji.id"), (V, "sv@uji.id")): q("insert into auth.users(id,email) values (%s,%s)", (u, e))
as_user(A); check("Admin pertama dapat diklaim saat belum ada admin", "sekarang admin" in q("select claim_first_admin() x")[0]["x"])
as_user(V); check("Klaim kedua ditolak", "Sudah ada" in q("select claim_first_admin() x")[0]["x"])
as_user(A); q("select set_user_access(%s,'team_leader',%s,true)", (H, kwc)); q("select set_user_access(%s,'surveyor',%s,true)", (V, kwc))
check("Admin terakhir tidak bisa menonaktifkan diri", "satu-satunya admin" in (fails("select set_user_access(%s,'admin',null,false)", (A,)) or ""))
as_user(H); check("Section Head tidak bisa menurunkan admin", "oleh admin" in (fails("select set_user_access(%s,'surveyor',%s,false)", (A, kwc)) or ""))
check("Section Head tidak bisa mengangkat admin", fails("select set_user_access(%s,'admin',%s,true)", (V, kwc)))
as_user(V); check("Surveyor tidak bisa mengganti email profilnya", "Email" in (fails("update profiles set email='lain@uji.id' where id=%s", (V,)) or ""))
check("Surveyor tetap bisa mengganti nama profilnya", fails("update profiles set full_name='Budi' where id=%s", (V,)) is None)
n = q("select count(*) n from spatial_ref_sys")[0]["n"]
sup(); q("grant all on spatial_ref_sys to anon, authenticated")   # meniru hak bawaan Supabase
for role in ("anon", "authenticated"):
    as_user(V if role != "anon" else None, role)
    check(f"spatial_ref_sys tidak bisa dihapus/diubah ({role})", fails("delete from spatial_ref_sys where srid=32748") and fails("update spatial_ref_sys set srtext='x' where srid=32748") and fails("insert into spatial_ref_sys(srid) values (999001)"))
check("spatial_ref_sys tetap terbaca untuk transformasi", n > 1000 and q("select st_x(st_transform(st_setsrid(st_makepoint(106.6,-6.2),4326),32748)) x")[0]["x"] > 600000)
sup(); bad = q("""select relname from pg_class c join pg_namespace n on n.oid=relnamespace where nspname='public' and relkind in ('r','v')
  and relname not in ('spatial_ref_sys','geometry_columns','geography_columns') and has_table_privilege('anon',c.oid,'select,insert,update,delete')""")
check("Tanpa login: tidak ada hak tabel/view LGIP", not bad, bad)
bad = q("""select p.oid::regprocedure::text f from pg_proc p join pg_namespace n on n.oid=pronamespace where nspname='public' and prokind='f'
  and has_function_privilege('anon',p.oid,'execute') and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e')""")
buka = {r["f"] for r in bad} if bad and isinstance(bad[0], dict) else set(bad)
check("Tanpa login: hanya 8 fungsi pintu masuk yang bisa dipanggil (versi, formulir permintaan, Ruang kendali hanya lihat)", buka == {'versi_angka(text)','versi_android()','jaga_versi()','cek_permintaan(text,text)','prioritas_klas(text)','permintaan_buka(text)','kirim_permintaan(text,jsonb)','kendali_buka(text)'}, buka)
as_user(H)
q("insert into personnel(code,full_name,region_id,position,email) values ('P98','Budi',%s,'surveyor','SV@uji.id')", (kwc,))
p = q("select * from personnel where code='P98'")[0]
check("Personel dengan email akun yang sudah ada langsung terhubung", p["profile_id"] == V, p)
q("insert into personnel(code,full_name,region_id,position) values ('P97','Admin',%s,'team_leader')", (kwc,))
q("update personnel set profile_id=%s where code='P97'", (A,)); p7 = q("select * from personnel where code='P97'")[0]
check("Akun admin tanpa regional tidak mengosongkan tim/jabatan personel", p7["region_id"] == kwc and p7["position"] == "team_leader", p7)
sup(); q("update personnel set active=false where region_id=%s and position='data_processor'", (kwc,)); q("update personnel set position='data_processor' where id=%s", (p["id"],)); as_user(H)   # v0.4.6: pemegang = Data Processing regional
q("insert into equipment(code,kind,region_id,holder_personnel_id,condition,status) values ('INS-LKC-UJI-01','WATERPASS',%s,%s,'baik','available')", (kwc, p["id"]))
e = q("select * from equipment where code='INS-LKC-UJI-01'")[0]
check("Pemegang alat (akun) mengikuti personel", e["holder_id"] == V)
q("insert into equipment_calibrations(equipment_id,calibrated_on,valid_until) values (%s,current_date-400,current_date-35)", (e["id"],))
sup(); q("select generate_alerts()"); al = q("select * from alerts where dedup_key='A08:'||%s", (e["id"],))
check("Alert kalibrasi memiliki PIC", al and al[0]["responsible_id"] == V, al)
b = q("select count(*) n from audit_log")[0]["n"]; q("select generate_alerts()"); q("select generate_alerts()")
check("Pemindaian ulang alert tidak menambah audit", q("select count(*) n from audit_log")[0]["n"] == b)
q("update alerts set status='acknowledged' where id=%s", (al[0]["id"],)); check("Perubahan alert yang nyata tetap diaudit", q("select count(*) n from audit_log")[0]["n"] == b + 1)
pr = q("select id from projects where code='LKC-LINTAS'")[0]["id"]
q("insert into processing_jobs(project_id,kind,status,started_at,attempts) values (%s,'terrain','running',now()-interval '2 hours',1),(%s,'ingest','running',now()-interval '2 hours',3),(%s,'transform','running',now()-interval '10 minutes',1)", (pr,)*3)
q("select generate_alerts()"); q("select olah_lewat_waktu()"); s = {r["kind"]: r["status"] for r in q("select kind,status from processing_jobs where attempts in (1,3) and project_id=%s and requested_at=now()", (pr,))}
check("Pekerjaan worker yang terputus diantrekan ulang / digagalkan", s == {"terrain": "queued", "ingest": "failed", "transform": "running"}, s)
g = q("select id from projects where code='GMTD-LINTAS'")[0]["id"]
for x, y in ((pr, 1), (g, 2)):
    f = uuid.uuid4(); q("insert into survey_files(id,project_id,file_name,format,storage_path) values (%s,%s,'u.csv','CSV','x')", (f, x)); q("insert into survey_points(project_id,file_id,stage,point_no,easting,northing) values (%s,%s,'raw',%s,680000,9300000)", (x, f, f"UJI{y}"))
as_user(V); check("RLS titik: surveyor hanya melihat titik dari job-nya", not q("select 1 from survey_points where point_no like 'UJI2%%'"))
as_user(H); check("RLS titik: Section Head melihat semua regional", len(q("select 1 from survey_points where point_no like 'UJI%%'")) == 2)
as_user(H); o = q("select active_projects from v_cc_overview")[0]["active_projects"]; a = q("select count(*) n from projects where status='active' and code not like '%%-LINTAS'")[0]["n"]
check("Proyek -LINTAS tidak dihitung sebagai proyek aktif", o == a, (o, a))
c.rollback()
ok = sum(r["lulus"] for r in R); print(f"HASIL v0.4.3: {ok}/{len(R)} uji lulus")
if os.getenv("LGIP_TEST_REPORT"): json.dump(R, open(os.environ["LGIP_TEST_REPORT"], "w"), indent=1, ensure_ascii=False)
raise SystemExit(ok != len(R))
