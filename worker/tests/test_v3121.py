"""Uji v3.12.1: pemicu langsung worker lewat workflow_dispatch, kunci dari Vault, dan job yang diulang ikut memicu. Jaringan dan Vault ditiru."""
import json, os, sys
D0 = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [D0, os.path.join(D0, "tools"), os.path.dirname(D0)]
import test_validation as V
N = [0, 0]
def check(n, ok, x=""):
    N[0 if ok else 1] += 1; print(("  LULUS " if ok else "  GAGAL ") + n + ("" if ok else f" :: {str(x)[:400]}"), flush=True)
V.setup()
with V.db() as conn, conn.cursor() as c:
    def q(s, p=()): c.execute(s, p); return c.fetchall()
    c.execute("""drop schema if exists net cascade; drop schema if exists vault cascade; create schema net; create table net.kirim (n serial, url text, body jsonb, headers jsonb);
                 create or replace function net.http_post(url text, body jsonb, headers jsonb) returns bigint language sql as 'insert into net.kirim (url, body, headers) values ($1, $2, $3) returning n::bigint';
                 create schema vault; create table vault.decrypted_secrets (name text, decrypted_secret text)""")
    job = lambda: q("insert into processing_jobs (project_id, kind, params) values (%s, 'terrain', '{}') returning id", (V.PID,))[0]["id"]
    n = lambda: q("select count(*) n from net.kirim")[0]["n"]
    job(); check("Tanpa kunci: job tetap masuk antrean, tidak ada panggilan keluar", n() == 0)
    c.execute("insert into vault.decrypted_secrets values ('lgip_github_token', ' kunci-uji ')"); j = job(); r = q("select * from net.kirim")
    check("Dengan kunci: satu panggilan ke workflow worker cabang main", len(r) == 1 and r[0]["url"] == "https://api.github.com/repos/herdiprasetyolippoland-eng/lgip/actions/workflows/worker.yml/dispatches" and r[0]["body"] == {"ref": "main"}, r)
    check("Kunci dirapikan dari spasi", r[0]["headers"]["Authorization"] == "Bearer kunci-uji")
    c.execute("update processing_jobs set status='running' where id=%s", (j,)); c.execute("update processing_jobs set status='failed' where id=%s", (j,)); a = n(); c.execute("update processing_jobs set status='queued' where id=%s", (j,))
    check("Hanya kembali ke antrean yang memicu, bukan perubahan status lain", a == 1 and n() == 2, (a, n()))
    c.execute("drop function net.http_post(text, jsonb, jsonb)"); k = job(); check("Jaringan gagal tidak menggagalkan job", bool(k) and q("select status from processing_jobs where id=%s", (k,))[0]["status"] == "queued")
    check("Fungsi pemicu tidak bisa dipanggil dari aplikasi", not q("select has_function_privilege('authenticated', 'dispatch_job()', 'execute') x")[0]["x"])
    conn.rollback()
print(f"HASIL v3.12.1: {N[0]}/{sum(N)} uji lulus"); sys.exit(N[1] > 0)
