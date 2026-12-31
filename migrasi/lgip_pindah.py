#!/usr/bin/env python3
"""Alat pindah server LGIP: dari Supabase luar ke Supabase di server kantor.

  python3 lgip_pindah.py periksa-sumber     baca saja: ringkasan isi server lama
  python3 lgip_pindah.py kunci-lama         server lama menjadi baca saja: tidak ada data masuk selama dipindah
  python3 lgip_pindah.py buka-lama          membatalkan kunci-lama, dipakai bila pemindahan dibatalkan
  python3 lgip_pindah.py ekspor             ambil database, akun dan daftar berkas ke folder kerja
  python3 lgip_pindah.py impor              pasang ke server baru yang masih kosong
  python3 lgip_pindah.py berkas             salin berkas dan foto lewat Storage API
  python3 lgip_pindah.py bandingkan         bandingkan kedua server sampai isi barisnya

Alamat dan kunci dibaca dari variabel lingkungan, tidak pernah ditulis ke berkas atau layar:
  LGIP_ASAL_DB, LGIP_ASAL_URL, LGIP_ASAL_KUNCI         server lama: PostgreSQL, alamat API, kunci service_role
  LGIP_TUJUAN_DB, LGIP_TUJUAN_URL, LGIP_TUJUAN_KUNCI   server baru
  LGIP_KERJA   folder kerja (bawaan ./pindah). Isinya data pribadi dan koordinat: simpan di disk terenkripsi, hapus setelah selesai.
  LGIP_PG      awalan perintah pg_dump dan pg_restore 17 bila tidak terpasang di komputer ini, misalnya:
               docker run --rm -i --network host -v $LGIP_KERJA:$LGIP_KERJA postgres:17

Kebutuhan: Python 3.10+, psycopg, requests, dan pg_dump versi 17 atau lebih baru."""
import hashlib, json, os, shlex, subprocess, sys, time, urllib.parse
from pathlib import Path

import psycopg, requests

KERJA = Path(os.environ.get("LGIP_KERJA", "pindah"))
PG = shlex.split(os.environ.get("LGIP_PG", ""))
SKEMA = ("public", "lgip_private")
WADAH = ("raw-survey", "field-photos", "processed", "deliverables", "reference")
# berubah sendiri setiap saat, jadi tidak ikut dibandingkan isinya
BERGERAK = {"app_setting": "key not in ('worker_terakhir','cadangan_terakhir')"}


def butuh(*nama):
    kurang = [n for n in nama if not os.environ.get(n)]
    if kurang:
        sys.exit("Belum diisi: " + ", ".join(kurang))
    return [os.environ[n] for n in nama]


def hub(url):
    return psycopg.connect(url, autocommit=True, options="-c statement_timeout=600000 -c timezone=UTC -c extra_float_digits=3 -c datestyle=ISO")


def sql(c, s, a=None):
    return c.execute(s, a).fetchall()


def satu(c, s, a=None):
    r = c.execute(s, a).fetchone()
    return r[0] if r else None


def jalankan(args, masuk=None, keluar=None, diam=False):
    """Kata sandi di URL tidak boleh tampil bila perintah gagal, jadi galat ditulis tanpa argumennya."""
    r = subprocess.run(PG + args, stdin=masuk, stdout=keluar or subprocess.PIPE, stderr=subprocess.PIPE)
    if r.returncode and not diam:
        sys.exit(f"{args[0]} gagal:\n" + r.stderr.decode(errors="replace")[-3000:])
    return r


def sidik(url):
    """Sidik jari satu server: struktur, aturan akses, dan isi tiap tabel."""
    with hub(url) as c:
        o = {"versi_pg": satu(c, "show server_version"), "versi_lgip": satu(c, "select value #>> '{}' from app_setting where key='versi'")}
        T = [t for t, in sql(c, "select relname from pg_class where relnamespace='public'::regnamespace and relkind='r' and relname<>'spatial_ref_sys' order by 1")]
        isi = {}
        for t in T:
            w = BERGERAK.get(t, "true")
            isi[t] = list(sql(c, f"select count(*), coalesce(md5(string_agg(md5(x::text), '' order by md5(x::text))), '-') from public.\"{t}\" x where {w}")[0])
        o["isi"] = isi
        o["akun"] = list(sql(c, "select count(*), coalesce(md5(string_agg(id::text||coalesce(email,'')||coalesce(encrypted_password,''), '' order by id)), '-') from auth.users")[0])
        o["rahasia_apk"] = satu(c, "select md5(coalesce(string_agg(key||value, '' order by key), '')) from lgip_private.settings") if satu(c, "select to_regclass('lgip_private.settings') is not null") else "-"
        o["berkas"] = [list(r) for r in sql(c, "select bucket_id, count(*), coalesce(sum((metadata->>'size')::bigint),0)::bigint from storage.objects group by 1 order by 1")]
        S = {}
        S["kolom"] = sql(c, "select table_name, string_agg(column_name||' '||udt_name||' '||is_nullable, ',' order by column_name) from information_schema.columns where table_schema='public' and table_name not in ('spatial_ref_sys','geography_columns','geometry_columns') group by 1 order by 1")
        S["fungsi"] = sql(c, "select p.oid::regprocedure::text, md5(regexp_replace(prosrc, '\\s+', ' ', 'g'))||prosecdef::text||provolatile::text from pg_proc p where pronamespace='public'::regnamespace and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e') order by 1")
        S["hak_fungsi"] = sql(c, "select p.oid::regprocedure::text, has_function_privilege('anon',p.oid,'execute')::text||has_function_privilege('authenticated',p.oid,'execute')::text from pg_proc p where pronamespace='public'::regnamespace and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e') order by 1")
        S["hak_tabel"] = sql(c, "select k.relname, (select string_agg(r||':'||h, ',' order by r, h) from unnest(array['anon','authenticated']) r, unnest(array['select','insert','update','delete']) h where has_table_privilege(r, k.oid, h)) from pg_class k where relnamespace='public'::regnamespace and relkind in ('r','v') and relname not in ('spatial_ref_sys','geography_columns','geometry_columns') order by 1")
        S["rls"] = sql(c, "select relname, relrowsecurity::text from pg_class where relnamespace='public'::regnamespace and relkind='r' and relname<>'spatial_ref_sys' order by 1")
        S["aturan"] = sql(c, "select schemaname||'.'||tablename||'.'||policyname, md5(cmd||coalesce(regexp_replace(qual,'\\s+',' ','g'),'')||coalesce(regexp_replace(with_check,'\\s+',' ','g'),'')||roles::text) from pg_policies where schemaname='public' or schemaname='storage' and policyname like 'lgip%' order by 1")
        S["pemicu"] = sql(c, "select tgrelid::regclass::text||'.'||tgname::text, tgenabled::text from pg_trigger where not tgisinternal and (tgrelid in (select oid from pg_class where relnamespace='public'::regnamespace) or tgrelid='auth.users'::regclass) order by 1")
        S["tampilan"] = sql(c, "select viewname, md5(regexp_replace(definition,'\\s+',' ','g')) from pg_views where schemaname='public' and viewname not in ('geography_columns','geometry_columns') order by 1")
        S["indeks"] = sql(c, "select indexname, indexdef from pg_indexes where schemaname='public' order by 1")
        S["urutan"] = sql(c, "select sequencename, coalesce(last_value,0)::text from pg_sequences where schemaname='public' order by 1")
        S["wadah"] = sql(c, "select id, public::text from storage.buckets order by 1")
        S["langsung"] = sql(c, "select tablename, 'ya' from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' order by 1")
        S["jadwal"] = sql(c, "select jobname, schedule||' '||command||' '||active from cron.job where jobname like 'lgip%' order by 1") if satu(c, "select to_regclass('cron.job') is not null") else []
        o["struktur"] = {k: {str(a): str(b) for a, b in v} for k, v in S.items()}
        return o


def ringkas(o):
    n = {k: len(v) for k, v in o["struktur"].items()}
    print(f"PostgreSQL {o['versi_pg']}, LGIP {o['versi_lgip']}")
    print(f"{len(o['isi'])} tabel, {sum(v[0] for v in o['isi'].values())} baris, {o['akun'][0]} akun, {n['fungsi']} fungsi, {n['aturan']} aturan akses, {n['pemicu']} pemicu, {n['jadwal']} jadwal")
    print("Berkas: " + (", ".join(f"{b} {j} ({u / 1e6:.1f} MB)" for b, j, u in o["berkas"]) or "kosong"))


def periksa_sumber():
    ringkas(sidik(butuh("LGIP_ASAL_DB")[0]))


def _kunci(nyala):
    with hub(butuh("LGIP_ASAL_DB")[0]) as c:
        c.execute("set default_transaction_read_only = off")
        db = satu(c, "select current_database()")
        c.execute(f'alter database "{db}" ' + ("set default_transaction_read_only = on" if nyala else "reset default_transaction_read_only"))
        # sambungan yang sudah terbuka diputus supaya aturan baru langsung berlaku
        n = 0
        for pid, in sql(c, "select pid from pg_stat_activity where datname=current_database() and pid<>pg_backend_pid() and usename in ('authenticator','supabase_auth_admin','supabase_storage_admin','postgres')"):
            try:
                n += bool(satu(c, "select pg_terminate_backend(%s)", (pid,)))
            except psycopg.Error:
                pass
    print(("Server lama sekarang baca saja" if nyala else "Server lama menerima data lagi") + f". {n} sambungan lama diputus.")


def ekspor():
    db, = butuh("LGIP_ASAL_DB")
    KERJA.mkdir(mode=0o700, exist_ok=True)
    awal = sidik(db)
    os.umask(0o077)
    with open(KERJA / "lgip.dump", "wb") as f:
        jalankan(["pg_dump", db, "-Fc", "--no-owner"] + [x for s in SKEMA for x in ("-n", s)], keluar=f)
    # kolom akun disebut satu per satu karena versi Supabase Auth di kedua server bisa berbeda
    with hub(db) as c, open(KERJA / "akun.json", "w") as f:
        json.dump({t: satu(c, f"select coalesce(json_agg(x), '[]') from auth.{t} x") for t in ("users", "identities")}, f)
        T = {}
        T["policies"] = [r[0] for r in sql(c, """select format('create policy %I on storage.objects as %s for %s to %s%s%s', policyname, permissive, cmd, (select string_agg(quote_ident(r), ', ') from unnest(roles) r),
              case when qual is not null then ' using ('||qual||')' else '' end, case when with_check is not null then ' with check ('||with_check||')' else '' end)
              from pg_policies where schemaname='storage' and tablename='objects' and policyname like 'lgip%'""")]
        T["ekstensi"] = {k: v for k, v in sql(c, "select extname::text, extnamespace::regnamespace::text from pg_extension")}
        T["buckets"] = [r[0] for r in sql(c, "select row_to_json(b) from (select id, name, public, file_size_limit, allowed_mime_types from storage.buckets) b")]
        T["cron"] = [list(r) for r in sql(c, "select jobname, schedule, command from cron.job where jobname like 'lgip%' and active")] if satu(c, "select to_regclass('cron.job') is not null") else []
        T["realtime"] = [r[0] for r in sql(c, "select tablename from pg_publication_tables where pubname='supabase_realtime' and schemaname='public'")]
        T["pemicu_luar"] = [r[0] for r in sql(c, "select replace(pg_get_triggerdef(t.oid), ' FUNCTION '||p.proname||'(', ' FUNCTION public.'||p.proname||'(') from pg_trigger t join pg_proc p on p.oid=t.tgfoid where (tgrelid='auth.users'::regclass or tgrelid in (select objid from pg_depend where classid='pg_class'::regclass and deptype='e')) and not tgisinternal and p.pronamespace='public'::regnamespace")]
    json.dump(T, open(KERJA / "pelengkap.json", "w"))
    akhir = sidik(db)
    json.dump(akhir, open(KERJA / "sidik_asal.json", "w"))
    ringkas(akhir)
    if awal["isi"] != akhir["isi"]:
        beda = [t for t in akhir["isi"] if awal["isi"].get(t) != akhir["isi"][t]]
        sys.exit(f"PERHATIAN: data berubah selama ekspor ({', '.join(beda)}). Tutup penulisan di server lama, lalu ulangi ekspor.")
    print(f"Ekspor selesai di {KERJA}/")


def impor():
    db, = butuh("LGIP_TUJUAN_DB")
    if not (KERJA / "sidik_asal.json").exists():
        sys.exit(f"Hasil ekspor belum lengkap di {KERJA}/. Jalankan ekspor sampai selesai dulu.")
    A, T = json.load(open(KERJA / "akun.json")), json.load(open(KERJA / "pelengkap.json"))
    with hub(db) as c:
        if satu(c, "select to_regclass('public.profiles') is not null"):
            sys.exit("Server tujuan sudah berisi LGIP. Impor hanya ke server yang masih kosong.")
        if satu(c, "select count(*) from auth.users where not id::text = any(%s)", ([r["id"] for r in A["users"]],)):
            sys.exit("Server tujuan sudah punya akun lain. Impor hanya ke server yang masih kosong.")
        for e in ("postgis", "pgcrypto", "uuid-ossp"):   # skemanya disamakan dengan server lama
            c.execute(f'create extension if not exists "{e}" with schema {T["ekstensi"].get(e, "extensions")}')
        for e in ("pg_cron", "pg_net"):
            try:
                c.execute(f"create extension if not exists {e}")
            except psycopg.Error as x:
                print(f"  {e} belum bisa dipasang: {str(x).splitlines()[0]}")
        Lm = satu(c, "select extnamespace::regnamespace::text from pg_extension where extname='postgis'")
        if Lm != T["ekstensi"].get("postgis"):
            sys.exit(f"PostGIS di server baru ada di skema {Lm}, di server lama {T['ekstensi'].get('postgis')}. Pakai server yang masih kosong.")
        # izin bawaan server baru dicabut dulu. Bila dibiarkan, tiap tabel dan fungsi yang dipasang ikut terbuka untuk pengunjung tanpa login
        for j in ("tables", "sequences", "functions"):
            c.execute(f"alter default privileges in schema public revoke all on {j} from anon, authenticated, service_role")
    # akun lebih dulu: tabel profil merujuk ke akun, dan pemicu pembuat profil belum terpasang
    with psycopg.connect(db) as c:
        for t in ("users", "identities"):
            ada = {k for k, in sql(c, "select column_name from information_schema.columns where table_schema='auth' and table_name=%s and is_generated='NEVER'", (t,))}
            for r in A[t]:
                k = [x for x in r if x in ada and r[x] is not None]
                c.execute(f"insert into auth.{t} ({', '.join(chr(34) + x + chr(34) for x in k)}) select {', '.join(chr(34) + x + chr(34) for x in k)} from json_populate_record(null::auth.{t}, %s::json) on conflict do nothing", (json.dumps(r),))
            print(f"auth.{t}: {len(A[t])} baris")
    with open(KERJA / "lgip.dump", "rb") as f:
        r = jalankan(["pg_restore", "-l"], masuk=f)
    # skema public dan ekstensi sudah ada; berkas daftar dipakai supaya sisanya wajib berhasil semua
    daftar = [b for b in r.stdout.decode().splitlines() if not (" SCHEMA - public" in b or " COMMENT - SCHEMA public" in b or " EXTENSION " in b or "spatial_ref_sys" in b or " DEFAULT ACL " in b and "supabase_admin" in b)]
    ber = str((KERJA / "daftar").resolve())   # bila pg_restore berjalan di kontainer, folder kerja harus terpasang di jalur yang sama
    Path(ber).write_text("\n".join(daftar)); os.chmod(ber, 0o644)
    with open(KERJA / "lgip.dump", "rb") as f:
        r = jalankan(["pg_restore", "-d", db, "--no-owner", "--exit-on-error", "--single-transaction", "-L", ber], masuk=f, diam=True)
    if r.returncode:
        sys.exit("Database gagal dipasang, tidak ada yang tersimpan:\n" + r.stderr.decode()[-3000:])
    print("Struktur, aturan akses dan isi database terpasang")
    with psycopg.connect(db) as c:
        for s in T["pemicu_luar"]:
            c.execute(s)
        for b in T["buckets"]:
            c.execute("insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values (%s,%s,%s,%s,%s) on conflict (id) do nothing", (b["id"], b["name"], b["public"], b["file_size_limit"], b["allowed_mime_types"]))
        for p in T["policies"]:
            c.execute(p)
        ada = {x for x, in sql(c, "select tablename from pg_publication_tables where pubname='supabase_realtime' and schemaname='public'")}
        for t in T["realtime"]:
            if t not in ada:
                c.execute(f'alter publication supabase_realtime add table public."{t}"')
        for n, w, k in T["cron"]:
            c.execute("select cron.schedule(%s,%s,%s)", (n, w, k))
        # pengolahan di server kantor memeriksa antrean sendiri; pemicu ke GitHub dilepas supaya data tidak dikirim keluar
        c.execute("delete from lgip_private.settings where key in ('github_repo','github_token')")
        c.execute("notify pgrst, 'reload schema'")
    print(f"{len(T['buckets'])} wadah berkas, {len(T['policies'])} aturan berkas, {len(T['cron'])} jadwal, {len(T['realtime'])} tabel notifikasi langsung")
    print("Impor selesai. Lanjutkan dengan: berkas, lalu bandingkan")


def berkas():
    dbA, uA, kA, uB, kB = butuh("LGIP_ASAL_DB", "LGIP_ASAL_URL", "LGIP_ASAL_KUNCI", "LGIP_TUJUAN_URL", "LGIP_TUJUAN_KUNCI")
    s = requests.Session()
    h = lambda k: {"apikey": k, "Authorization": "Bearer " + k}
    with hub(dbA) as c:
        L = sql(c, "select bucket_id, name, coalesce(metadata->>'mimetype','application/octet-stream'), coalesce((metadata->>'size')::bigint,0) from storage.objects where bucket_id = any(%s) order by 1, 2", (list(WADAH),))
    catat, gagal, total = {}, [], 0
    for i, (b, n, m, u) in enumerate(L, 1):
        p = f"{b}/{urllib.parse.quote(n)}"
        try:
            r = s.get(f"{uA.rstrip('/')}/storage/v1/object/{p}", headers=h(kA), timeout=600); r.raise_for_status()
            w = s.post(f"{uB.rstrip('/')}/storage/v1/object/{p}", headers=h(kB) | {"Content-Type": m, "x-upsert": "true"}, data=r.content, timeout=600); w.raise_for_status()
            k = s.get(f"{uB.rstrip('/')}/storage/v1/object/{p}", headers=h(kB), timeout=600); k.raise_for_status()
            a, z = hashlib.sha256(r.content).hexdigest(), hashlib.sha256(k.content).hexdigest()
            if a != z or len(r.content) != u:
                raise ValueError(f"isi tidak sama (ukuran {len(r.content)} dari {u})")
            catat[p] = a; total += u
        except Exception as x:
            gagal.append((p, str(x).split("?")[0][:200]))
        if i % 100 == 0:
            print(f"  {i} dari {len(L)}")
    KERJA.mkdir(mode=0o700, exist_ok=True)
    json.dump(catat, open(KERJA / "sidik_berkas.json", "w"))
    print(f"{len(catat)} dari {len(L)} berkas tersalin dan dibaca ulang, {total / 1e6:.1f} MB")
    for p, x in gagal:
        print("  GAGAL", p, x)
    if gagal:
        sys.exit(1)


def bandingkan():
    dbB, = butuh("LGIP_TUJUAN_DB")
    A = json.load(open(KERJA / "sidik_asal.json")); B = sidik(dbB); salah = 0

    def lapor(n, ok, ket=""):
        nonlocal salah
        salah += not ok
        print(("SAMA   " if ok else "BEDA   ") + n + (f": {ket}" if ket else ""))
    beda = [f"{t} {A['isi'].get(t, ['-'])[0]} → {B['isi'].get(t, ['-'])[0]}" for t in sorted(set(A["isi"]) | set(B["isi"])) if A["isi"].get(t) != B["isi"].get(t)]
    lapor("Isi tabel", not beda, "; ".join(beda) or f"{len(A['isi'])} tabel, {sum(v[0] for v in A['isi'].values())} baris, sama sampai isi barisnya")
    lapor("Akun dan kata sandi", A["akun"] == B["akun"], f"{A['akun'][0]} → {B['akun'][0]} akun")
    nm = {"kolom": "Kolom tabel", "fungsi": "Fungsi", "hak_fungsi": "Hak menjalankan fungsi", "hak_tabel": "Hak tabel", "rls": "Penguncian baris (RLS)", "aturan": "Aturan akses", "pemicu": "Pemicu", "tampilan": "Tampilan", "indeks": "Indeks", "urutan": "Nomor urut", "wadah": "Wadah berkas", "langsung": "Notifikasi langsung", "jadwal": "Jadwal otomatis"}
    for k, n in nm.items():
        a, b = A["struktur"][k], B["struktur"][k]; d = [x for x in sorted(set(a) | set(b)) if a.get(x) != b.get(x)]
        lapor(n, not d, ", ".join(d[:12]) if d else str(len(a)))
    lapor("Berkas dan foto", A["berkas"] == B["berkas"], f"{sum(x[1] for x in A['berkas'])} → {sum(x[1] for x in B['berkas'])} berkas, {sum(x[2] for x in B['berkas']) / 1e6:.1f} MB")
    print(f"PostgreSQL {A['versi_pg']} → {B['versi_pg']}")
    print("LULUS: kedua server sama." if not salah else f"BELUM LULUS: {salah} bagian berbeda. Jangan buka server baru untuk tim.")
    sys.exit(bool(salah))


if __name__ == "__main__":
    P = {"periksa-sumber": periksa_sumber, "kunci-lama": lambda: _kunci(True), "buka-lama": lambda: _kunci(False), "ekspor": ekspor, "impor": impor, "berkas": berkas, "bandingkan": bandingkan}
    if len(sys.argv) != 2 or sys.argv[1] not in P:
        sys.exit(__doc__)
    t = time.time(); P[sys.argv[1]](); print(f"({time.time() - t:.0f} detik)")
