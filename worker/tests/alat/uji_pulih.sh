#!/bin/bash
# Uji pulih penuh di database lokal dengan cara yang sama seperti cadangan harian (repo lgip-backup): pg_dump, enkripsi AES-256, buka, pulihkan, lalu cocokkan.
# Cadangan harian hanya membandingkan jumlah baris. Uji ini juga membandingkan isi tiap tabel, fungsi, kebijakan akses, trigger, batasan, indeks, view, dan hak.
# Pakai: uji_pulih.sh <url asal> <url server tujuan tanpa nama database>
set -euo pipefail; L=$(cd "$(dirname "$0")/../../../supabase" && pwd)/pulih_pelengkap.sql; A=$1; S=$2; B=$S/uji_pulih; K=$(mktemp -d); trap 'rm -rf "$K"' EXIT; cd "$K"; umask 077; case "$A$S" in *127.0.0.1*|*localhost*) ;; *) echo "Hanya untuk server lokal."; exit 1;; esac
SANDI=$(head -c 24 /dev/urandom | base64); t0=$(date +%s)
pg_dump "$A" -Fc -n public -n lgip_private -f lgip.dump; pg_dump "$A" -Fc --data-only -t auth.users -f akun.dump; tar cf c.tar lgip.dump akun.dump
printf '%s' "$SANDI" | gpg --batch --quiet --pinentry-mode loopback --passphrase-fd 0 --symmetric --cipher-algo AES256 -o c.gpg c.tar; U=$(stat -c %s c.gpg); rm -f *.dump c.tar; t1=$(date +%s)
printf '%s' "$SANDI" | gpg --batch --quiet --pinentry-mode loopback --passphrase-fd 0 -d c.gpg | tar x
psql "$S/postgres" -Xq -c "drop database if exists uji_pulih" -c "create database uji_pulih" 2>/dev/null; pg_dump "$A" -s -n auth -n storage -n cron -n extensions --no-owner 2>/dev/null | grep -v '^CREATE TRIGGER on_auth\|^CREATE POLICY' | psql "$B" -Xq >/dev/null 2>&1 || true
# pg_dump per skema tidak membawa ekstensi: PostGIS dan pgcrypto dipasang dulu di skema yang sama dengan asalnya
psql "$A" -XAtq -c "select format('create schema if not exists %I; create extension if not exists %I schema %I;', n.nspname, e.extname, n.nspname) from pg_extension e join pg_namespace n on n.oid = e.extnamespace where extname in ('postgis', 'pgcrypto', 'uuid-ossp', 'btree_gist', 'pg_trgm')" | psql "$B" -Xq >/dev/null 2>&1
pg_restore -d "$B" --data-only --disable-triggers akun.dump 2>g0.txt || true; pg_restore -d "$B" lgip.dump 2> galat.txt || true; psql "$B" -Xq -v ON_ERROR_STOP=1 -f "$L" && psql "$B" -Xq -v ON_ERROR_STOP=1 -f "$L" 2>/dev/null; t2=$(date +%s)
cat > isi.py <<'P'
import sys, psycopg, hashlib
a, b = [psycopg.connect(u, autocommit=True) for u in sys.argv[1:3]]; q = lambda c, s: c.execute(s).fetchall(); H = []; T = [r[0] for r in q(a, "select relname from pg_class where relnamespace='public'::regnamespace and relkind='r' and relname<>'spatial_ref_sys' order by 1")]; n = 0
for t in T:
    s = f'select count(*), coalesce(sum(hashtextextended(z::text, 7)::numeric), 0) from public."{t}" z'; x = q(a, s)[0]; n += x[0]
    try: y = q(b, s)[0]
    except Exception as e: y = str(e)[:80]
    if x != y: H.append(("tabel", t, str(x), str(y)))
print(f"tabel {len(T)}, baris {n}, isi berbeda {len(H)}")
O = {"fungsi": "select p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)) from pg_proc p where pronamespace='public'::regnamespace and prokind='f' and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e')", "hak fungsi": "select p.oid::regprocedure::text, array(select x::text from unnest(proacl) x order by 1)::text from pg_proc p where pronamespace='public'::regnamespace and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e')", "hak tabel": "select relname, array(select x::text from unnest(relacl) x order by 1)::text from pg_class where relnamespace='public'::regnamespace and relkind in ('r','v') and relname not in ('spatial_ref_sys','geometry_columns','geography_columns')",
  "kebijakan akses": "select schemaname||'.'||tablename||':'||policyname, md5(coalesce(qual,'')||coalesce(with_check,'')||cmd||roles::text) from pg_policies where schemaname in ('public','storage')", "tabel dengan RLS": "select relname, relrowsecurity::text from pg_class where relnamespace='public'::regnamespace and relkind='r' and relname<>'spatial_ref_sys'", "trigger": "select tgrelid::regclass||':'||tgname, md5(pg_get_triggerdef(oid)) from pg_trigger where not tgisinternal ", "batasan": "select conrelid::regclass||':'||conname, pg_get_constraintdef(oid) from pg_constraint where connamespace='public'::regnamespace and conrelid<>0", "indeks": "select indexname, indexdef from pg_indexes where schemaname='public'", "view": "select viewname, md5(definition) from pg_views where schemaname='public'", "siaran langsung": "select tablename, '' from pg_publication_tables where pubname='supabase_realtime'", "jadwal otomatis": "select jobname, schedule || command from cron.job", "tempat berkas": "select id, public::text from storage.buckets", "akun": "select id::text, '' from auth.users"}
for k, s in O.items():
    x, y = dict(q(a, s)), dict(q(b, s)); d = [z for z in set(x) | set(y) if x.get(z) != y.get(z)]; H += [(k, z, str(x.get(z))[:90], str(y.get(z))[:90]) for z in d]; print(f"{k} {len(x)}, berbeda {len(d)}")
for h in H[:12]: print("  BEDA", h)
u = q(b, "select id from profiles where role in ('admin','team_leader') and active limit 1")[0][0]; b.execute("select set_config('request.jwt.claim.sub',%s,false)", (str(u),)); b.execute("set role authenticated"); print("dipakai sesudah pulih:", q(b, "select jsonb_array_length(hp_blok(null)), (select count(*) from assignments), (select count(*) from v_job_board where status='in_progress')")[0]); b.execute("reset role"); b.execute("set role anon")
try: q(b, "select count(*) from assignments"); print("GAGAL: tanpa login bisa membaca"); H.append(("anon",))
except Exception: print("tanpa login tetap ditolak")
sys.exit(1 if H else 0)
P
R=0; "${PYTHON:-python3}" isi.py "$A" "$B" || R=1; echo "galat pemulihan: $(grep -c 'ERROR' galat.txt || true)"; grep "ERROR" galat.txt | sort | uniq -c | head -5 || true; echo "ukuran cadangan $((U/1048576)) MB, ambil $((t1-t0)) detik, pulih $((t2-t1)) detik"; psql "$S/postgres" -Xq -c "drop database uji_pulih"; exit $R
