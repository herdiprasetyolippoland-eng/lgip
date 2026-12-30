#!/bin/bash
# Menyusun ulang skema dasar dari skrip bernomor, lalu membuktikan bahwa hasilnya sama.
#   LGIP_UJI_PG=postgresql://postgres:postgres@127.0.0.1:5432 bash supabase/dasar/susun_dasar.sh v3100
# Butuh psql, pg_dump, dan PostgreSQL + PostGIS lokal. Tidak pernah dijalankan terhadap staging atau produksi.
set -eu
cd "$(dirname "$0")/../.."
PG=${LGIP_UJI_PG:?isi LGIP_UJI_PG}; V=${1:?isi nomor versi, misalnya v3100}; D=supabase/dasar; A=lgip_dasar_a; B=lgip_dasar_b
q() { psql "$PG/$1" -X -q -v ON_ERROR_STOP=1 "${@:2}"; }
baru() { q postgres -c "drop database if exists $1" -c "create database $1"; q "$1" -f worker/tests/tools/tiruan_supabase.sql > /dev/null 2>&1; }
baru $A; for f in $(ls supabase/[0-9]*.sql | sort); do q $A -f "$f" > /dev/null 2>&1 || { echo "GAGAL $f"; exit 1; }; done
rm -f $D/skema_dasar_v*.sql $D/data_induk_v*.sql
bersih() { grep -vE '^\\(un)?restrict |^CREATE SCHEMA public;|^COMMENT ON SCHEMA public'; }
EKS=$(grep -ihE "^ *create extension" supabase/[0-9]*.sql | sed "s/^ *//" | sort -u)
{ echo "$EKS"; pg_dump "$PG/$A" --schema-only --no-owner -n public | bersih; } > $D/skema_dasar_$V.sql
# bagian di luar skema public: pemicu akun, wadah berkas, dan aturan akses berkas
{ echo; echo "-- di luar skema public"; echo "set search_path = public;"
  q $A -A -t -c "select pg_get_triggerdef(t.oid) || ';' from pg_trigger t join pg_class c on c.oid = t.tgrelid join pg_proc p on p.oid = t.tgfoid where not t.tgisinternal and p.pronamespace = 'public'::regnamespace and (c.relnamespace <> 'public'::regnamespace or c.relname = 'spatial_ref_sys') order by 1"
  q $A -A -t -c "select format('insert into storage.buckets (id, name, public) values (%L, %L, %L) on conflict (id) do nothing;', id, name, public) from storage.buckets order by id"
  q $A -A -t -c "select format('create policy %I on %I.%I as %s for %s to %s%s%s;', policyname, schemaname, tablename, permissive, cmd, array_to_string(roles, ', '), ' using (' || qual || ')', ' with check (' || with_check || ')') from pg_policies where schemaname = 'storage' order by policyname"
} >> $D/skema_dasar_$V.sql
# data induk umum saja; daftar blok, kawasan, personel, dan alat diisi terpisah
T=$(q $A -A -t -c "select string_agg('-t public.' || relname, ' ') from pg_class where relkind = 'r' and relnamespace = 'public'::regnamespace and (relname like 'ref\_%' and relname not in ('ref_location', 'ref_area') or relname in ('regions', 'skema_migrasi', 'app_setting', 'qaqc_rules', 'survey_code_dictionary'))")
{ echo "set session_replication_role = replica;"; pg_dump "$PG/$A" --data-only --inserts --no-owner $T | bersih; echo "set session_replication_role = origin;"; } > $D/data_induk_$V.sql
baru $B; q $B -f $D/skema_dasar_$V.sql > /dev/null; q $B -f $D/data_induk_$V.sql > /dev/null
S="select skema_sidik()::text"; [ "$(q $A -A -t -c "$S")" = "$(q $B -A -t -c "$S")" ] && { P="select md5(coalesce(string_agg(policyname || cmd || coalesce(qual, '') || coalesce(with_check, ''), ',' order by policyname), '')) from pg_policies where schemaname = 'storage'"; [ "$(q $A -A -t -c "$P")" = "$(q $B -A -t -c "$P")" ] || { echo "BEDA aturan berkas"; exit 1; }; echo "SAMA: skema dasar $V setara dengan skrip bernomor sampai $(q $B -A -t -c 'select max(nomor) from skema_migrasi')"; } || { echo "BEDA"; q $A -A -t -c "$S"; q $B -A -t -c "$S"; exit 1; }
q postgres -c "drop database $A" -c "drop database $B"
