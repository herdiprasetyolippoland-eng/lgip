"""Uji v3.12.2: kolom lama job hilang, papan job tetap utuh dan tetap mengikuti hak akses, usulan job dan QField tetap jalan, dan skrip menolak bila masih ada isi."""
import json, os, re, sys
D0 = os.path.dirname(os.path.abspath(__file__)); AK = os.path.join(D0, "..", ".."); sys.path[:0] = [D0, os.path.join(D0, "tools"), os.path.dirname(D0)]
import test_validation as V
N = [0, 0]
def check(n, ok, x=""):
    N[0 if ok else 1] += 1; print(("  LULUS " if ok else "  GAGAL ") + n + ("" if ok else f" :: {str(x)[:400]}"), flush=True)
V.setup(); SQL = open(os.path.join(AK, "supabase", "77_v3122.sql"), encoding="utf-8").read().replace("\nbegin;\n", "\n").replace("\ncommit;\n", "\n")
with V.db() as conn, conn.cursor() as c:
    def q(s, p=()): c.execute(s, p); return c.fetchall()
    kol = lambda t: {r["column_name"] for r in q("select column_name from information_schema.columns where table_schema='public' and table_name=%s", (t,))}
    A, P = kol("assignments"), kol("v_job_board")
    check("Kolom lama hilang, penggantinya ada", not A & {"priority", "area", "job_code_lama"} and "prio" in A)
    check("Papan job lengkap tanpa kolom lama", not P & {"priority", "area"} and {"prio", "opsi", "tahap_kode", "tahap_persen", "langkah", "facts", "wo_code"} <= P, P)
    r = q("select reloptions o, has_table_privilege('anon', 'v_job_board', 'select') a, has_table_privilege('authenticated', 'v_job_board', 'select') b from pg_class where relname='v_job_board'")[0]
    check("Papan job tetap mengikuti hak akses pembacanya", "security_invoker=on" in (r["o"] or []) and not r["a"] and r["b"], r)
    f = {x["proname"]: x["prosrc"] for x in q("select proname, prosrc from pg_proc where pronamespace='public'::regnamespace and proname in ('periksa_usulan', 'request_qfield_package', 'job_kolom_periksa')")}
    check("Fungsi tidak lagi menyebut kolom lama", "priority" not in f["periksa_usulan"] and "a.area" not in f["request_qfield_package"] and "job_code_lama" not in f["job_kolom_periksa"])
    check("Pemeriksaan kolom job tetap jalan", "beda" in q("select job_kolom_periksa() j")[0]["j"])
    n = q("select count(*) n from skema_migrasi where nomor=77")[0]["n"]; c.execute(SQL); check("Dijalankan ulang tanpa akibat", n == 1 and q("select count(*) n from skema_migrasi where nomor=77")[0]["n"] == 1)
    # keadaan sebelum skrip, dengan isi yang belum dipindahkan: harus menolak
    pr, u = V.PID, V.U_DP
    c.execute("begin"); c.execute("alter table assignments add column priority int default 2, add column area geometry, add column job_code_lama text"); c.execute("set local session_replication_role = replica")
    c.execute("insert into assignments (project_id, title, assigned_to, work_date, due_date, status, job_code, job_code_lama, prio) values (%s, 'uji', %s, '2027-01-04', '2027-01-05', 'planned', 'UJI-77', 'LAMA-1', 2)", (pr, u)); c.execute("set local session_replication_role = origin")
    try: c.execute(SQL); g = ""
    except Exception as e: g = str(e)
    check("Menolak bila masih ada kode lama yang belum dipindahkan", "1 kode lama" in g, g)
    c.execute("rollback")
print(f"HASIL v3.12.2: {N[0]}/{sum(N)} uji lulus"); sys.exit(N[1] > 0)
