"""Uji v0.4.5 — referensi SOW/status/peran, tahap job, Hold, atribut personel.
LGIP_DB_URL="host=... dbname=..." python tests/test_v045.py   (semua perubahan dibatalkan / rollback)"""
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
kwc = q("select id from regions where code='LKC'")[0]["id"]; pr = q("select id from projects where code='LKC-LINTAS'")[0]["id"]
H, V, W, D, X = (uuid.uuid4() for _ in range(5)); q("set local lgip.bypass_guard='on'")
for u, e, r in ((H, "sh", "team_leader"), (V, "sv", "surveyor"), (W, "as", "asisten_surveyor"), (D, "dp", "data_processor"), (X, "ex", "executive")):
    q("insert into auth.users(id,email) values (%s,%s)", (u, e + "@uji.id")); q("update profiles set role=%s, region_id=%s, active=true, full_name=%s where id=%s", (r, kwc, e, u))
q("set local lgip.bypass_guard='off'")
as_user(V)
check("14 scope of work, 11 status, 4 peran", [q(f"select count(*) n from {t}")[0]["n"] for t in ("ref_sow", "ref_job_status", "ref_role")] == [14, 11, 4])
check("Surveyor tidak bisa mengubah referensi", not q("update ref_sow set name='x' where code='01' returning 1"))
check("Bobot progres kumulatif sesuai referensi", [float(r["progress"]) if r["progress"] is not None else None for r in q("select progress from ref_job_status order by code")] == [0, 0, .1, .45, .7, .8, .95, 1, 1, None, None])
as_user(H)
q("insert into personnel(code,full_name,region_id,position,specialization,entity) values ('P98','Uji',%s,'surveyor','General Surveyor','OS')", (kwc,)); p = q("select id from personnel where code='P98'")[0]["id"]
q("insert into personnel_hr values (%s,'123')", (p,))
for u, n in ((V, 0), (W, 0), (D, 0), (X, 0), (H, 1)):
    as_user(u); check("NIK " + ("terbaca Section Head" if n else "tidak terbaca " + q("select my_role()::text r")[0]["r"]), len(q("select 1 from personnel_hr where personnel_id=%s", (p,))) == n)
check("NIK tidak bisa disisipkan surveyor", (as_user(V), fails("insert into personnel_hr values (%s,'9') on conflict (personnel_id) do update set employee_no='9'", (p,)))[1])
as_user(H); q("insert into work_orders(source,title,job_type,region_id,priority) values ('masterplanning','Batas blok A','batas',%s,2)", (kwc,))
w = q("select * from v_work_orders where title='Batas blok A'")[0]; check("SOW Work Order terisi dari jenis pekerjaan (batas → 06)", w["sow_code"] == "06" and w["sow_name"], w["sow_code"])
def job(title, **k):
    a = uuid.uuid4(); r = dict(id=a, project_id=pr, title=title, job_type="topografi", category="lapangan", assigned_to=V, priority=2, work_date="2026-01-02", due_date="2026-01-03"); r.update(k)
    q(f"insert into assignments({','.join(r)}) values ({','.join(['%s']*len(r))})", list(r.values())); return a
def stg(a): r = q("select stage_code s, progress_pct p from v_job_stage where id=%s", (a,))[0]; return r["s"], int(r["p"] or 0)
a = job("J1", work_order_id=w["id"]); j = q("select sow_code from assignments where id=%s", (a,))[0]["sow_code"]; check("SOW job mewarisi Work Order", j == "06", j)
b = job("J2", sow_code="14"); check("SOW pilihan Section Head tidak ditimpa", q("select sow_code s from assignments where id=%s", (b,))[0]["s"] == "14")
check("Job baru = 10 Terjadwal", stg(a) == ("10", 0), stg(a))
as_user(V); q("select accept_job(%s)", (a,)); check("Diterima PIC = 20 Persiapan (10%)", stg(a) == ("20", 10), stg(a))
check("Hold tanpa alasan ditolak", "Alasan" in (fails("select hold_job(%s,true,' ')", (a,)) or ""))
as_user(W); check("Hold oleh bukan PIC ditolak", fails("select hold_job(%s,true,'x')", (a,)))
sup(); q("select generate_alerts()"); n = q("select count(*) n from alerts where entity_id=%s and status<>'resolved'", (a,))[0]["n"]
as_user(V); q("select hold_job(%s,true,'Izin akses belum ada')", (a,)); q("select hold_job(%s,true,'Izin akses belum ada')", (a,)); check("Hold = 90, progres tetap", stg(a) == ("90", 10), stg(a))
sup(); q("select generate_alerts()"); m = q("select count(*) n from alerts where entity_id=%s and status<>'resolved'", (a,))[0]["n"]; check("Hold menutup alert terlambat & tidak muncul lagi", n > 0 and m == 0, (n, m))
as_user(V); q("select hold_job(%s,false)", (a,)); check("Lanjut kembali ke tahap semula", stg(a) == ("20", 10))
sup(); q("select generate_alerts()"); check("Setelah lanjut, alert terlambat aktif lagi", q("select count(*) n from alerts where entity_id=%s and status<>'resolved'", (a,))[0]["n"] > 0)
q("update assignments set status='in_progress' where id=%s", (a,)); check("Pengukuran = Sedang ukur, kode 30 (25%; sejak v3.4.0 persen dari ref_tahap)", stg(a) == ("30", 25), stg(a))
h = q("insert into data_handovers(project_id,assignment_id,from_user,to_user,status) values (%s,%s,%s,%s,'diterima') returning id", (pr, a, V, D))[0]["id"]; check("Data masuk ke DP = kode 40 (60%)", stg(a) == ("40", 60), stg(a)); q("set local session_replication_role='replica'"); q("update data_handovers set status='diterima' where id=%s", (h,)); q("set local session_replication_role='origin'")   # pemicu dimatikan di bawah ini, jadi catatannya diselaraskan
q("set local session_replication_role='replica'"); q("insert into processing_reports(project_id,assignment_id,submitted_by,status,summary) values (%s,%s,%s,'submitted','x')", (pr, a, D)); q("set local session_replication_role='origin'"); q("select tahap_selaras()")
check("Laporan olah masuk = Tinjauan hasil, kode 60 (85%)", stg(a) == ("60", 85), stg(a))
for u in (V, D, H, X): as_user(u); check(f"Tahap sama untuk {q('select my_role()::text r')[0]['r']}", stg(a) == ("60", 85), stg(a))
sup()
for s_, e in (("submitted", ("60", 95)), ("approved", ("80", 100))): q("set local session_replication_role='replica'"); q("update assignments set status=%s where id=%s", (s_, a)); q("set local session_replication_role='origin'"); q("select tahap_selaras()"); check(f"{s_} = {e[0]}", stg(a) == e, stg(a))
q("update work_orders set status='selesai' where id=%s", (w["id"],)); check("WO ditutup: tetap Selesai, kode 80", stg(a) == ("80", 100), stg(a))
q("update assignments set status='cancelled' where id=%s", (b,)); check("Dibatalkan = 99", stg(b)[0] == "99")
check("Progres proyek = rata-rata tahap job", float(q("select progress_pct p from v_project_health where id=%s", (pr,))[0]["p"]) == float(q("select round(avg(progress_pct),1) p from v_job_stage where project_id=%s and stage_code<>'99'", (pr,))[0]["p"]))
as_user(X); r = {x["code"]: x for x in q("select * from v_sow_summary")}; check("Ringkasan 14 SOW terhitung", len(r) == 14 and r["06"]["job_selesai"] >= 1, len(r))
sup(); bad = q("""select relname from pg_class c join pg_namespace n on n.oid=relnamespace where nspname='public' and relkind in ('r','v')
  and relname not in ('spatial_ref_sys','geometry_columns','geography_columns') and has_table_privilege('anon',c.oid,'select,insert,update,delete')"""); check("Tanpa login: tidak ada hak tabel/view", not bad, bad)
bad = q("""select p.oid::regprocedure::text f from pg_proc p join pg_namespace n on n.oid=pronamespace where nspname='public' and prokind='f'
  and has_function_privilege('anon',p.oid,'execute') and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e')"""); buka = {r["f"] for r in bad} if bad and isinstance(bad[0], dict) else set(bad); check("Tanpa login: hanya 8 fungsi pintu masuk (versi, formulir permintaan, Ruang kendali hanya lihat)", buka == {'versi_angka(text)','versi_android()','jaga_versi()','cek_permintaan(text,text)','prioritas_klas(text)','permintaan_buka(text)','kirim_permintaan(text,jsonb)','kendali_buka(text)'}, buka)
c.rollback()
ok = sum(r["lulus"] for r in R); print(f"HASIL v0.4.5: {ok}/{len(R)} uji lulus")
if os.getenv("LGIP_TEST_REPORT"): json.dump(R, open(os.environ["LGIP_TEST_REPORT"], "w"), indent=1, ensure_ascii=False)
raise SystemExit(ok != len(R))
