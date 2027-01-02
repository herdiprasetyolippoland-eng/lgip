"""Menyusun supabase/pulih_pelengkap.sql dari database yang skripnya lengkap: semua yang tidak ikut di cadangan harian (pg_dump hanya skema public dan lgip_private). Pakai: buat_pelengkap.py <url> > supabase/pulih_pelengkap.sql"""
import sys, re, glob, os, psycopg
c = psycopg.connect(sys.argv[1]); q = lambda s: c.execute(s).fetchall(); D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../supabase"); n = q("select max(nomor) from skema_migrasi")[0][0]
print(f"""-- Pelengkap pemulihan LINTANG (sampai skrip {n}). Dijalankan sekali SESUDAH lgip.dump dipulihkan ke project baru.
-- Cadangan harian hanya membawa skema public dan lgip_private. Berkas ini mengembalikan sisanya: tempat berkas beserta aturan aksesnya,
-- siaran langsung, trigger akun baru, penjaga tabel sistem koordinat, dan jadwal otomatis. Aman dijalankan ulang.
begin;""")
for i, p in q("select id, public from storage.buckets order by 1"): print(f"insert into storage.buckets (id, name, public) values ('{i}', '{i}', {str(p).lower()}) on conflict (id) do nothing;")
for t, pn, cmd, ro, qu, wc in q("select tablename, policyname, cmd, array_to_string(roles, ', '), qual, with_check from pg_policies where schemaname='storage' order by 1, 2"):
    print(f"drop policy if exists {pn} on storage.{t};\ncreate policy {pn} on storage.{t} for {cmd.lower()} to {ro}" + (f" using ({qu})" if qu else "") + (f" with check ({wc})" if wc else "") + ";")
T = ", ".join("'" + r[0] + "'" for r in q("select tablename from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' order by 1"))
print(f"do $$ declare t text; begin if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then create publication supabase_realtime; end if;\n  foreach t in array array[{T}] loop if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then execute format('alter publication supabase_realtime add table public.%I', t); end if; end loop; end $$;")
for nm, rel, d in q("select tgname, tgrelid::regclass::text, pg_get_triggerdef(oid) from pg_trigger where not tgisinternal and tgrelid in ('auth.users'::regclass, 'public.spatial_ref_sys'::regclass)"):
    if rel == "spatial_ref_sys": print(f"do $$ begin if not exists (select 1 from pg_trigger where tgname = '{nm}' and tgrelid = 'public.spatial_ref_sys'::regclass) then {d}; end if; exception when insufficient_privilege then raise notice 'Penjaga spatial_ref_sys dilewati: tabelnya milik server.'; end $$;")
    else: print(f"drop trigger if exists {nm} on {rel};\n{d};")
J = {}   # jadwal dibaca dari skripnya; yang terakhir menang, yang dibatalkan dibuang
for f in sorted(glob.glob(D + "/[0-9]*.sql"), key=lambda f: int(os.path.basename(f).split("_")[0])):
    for nm, w, k in re.findall(r"cron\.schedule\('([a-z_]+)',\s*'([^']+)',\s*(?:\$\$|')\s*(select [^$']+?);?\s*(?:\$\$|')", open(f, encoding="utf-8").read()): J[nm] = (w, k + ";")
print("do $$ begin if not exists (select 1 from pg_namespace where nspname = 'cron') then raise notice 'pg_cron belum aktif. Nyalakan di Database, Extensions, lalu jalankan berkas ini lagi.'; return; end if;")
for nm, (w, k) in sorted(J.items()): print(f"  perform cron.schedule('{nm}', '{w}', '{k}');")
print("end $$;\ncommit;")
