#!/bin/bash
# Menjalankan seluruh uji LGIP pada database kosong yang dibangun dari skrip di repo.
#   LGIP_UJI_PG=postgresql://postgres:postgres@127.0.0.1:5432 bash worker/tests/jalankan.sh
# Butuh: psql, python dengan worker/requirements.txt, dan PostgreSQL + PostGIS yang boleh membuat database.
set -u
cd "$(dirname "$0")/../.."
PG=${LGIP_UJI_PG:-postgresql://postgres:postgres@127.0.0.1:5432}; PY=${PYTHON:-python}; TPL=lgip_uji_tpl; SIMPAN=$(mktemp -d); gagal=0
q() { psql "$PG/$1" -X -q -v ON_ERROR_STOP=1 "${@:2}"; }
echo "== Membangun database dari skrip di repo"
q postgres -c "drop database if exists $TPL" -c "create database $TPL" || exit 1
q $TPL -f worker/tests/tools/tiruan_supabase.sql > /dev/null 2>&1 || { echo "  GAGAL tiruan_supabase.sql"; exit 1; }
n=0; for f in $(ls supabase/[0-9]*.sql | sort); do n=$((n + 1)); q $TPL -f "$f" > /dev/null 2> "$SIMPAN/galat.txt" || { echo "  GAGAL $f: $(grep -m1 ERROR "$SIMPAN/galat.txt")"; exit 1; }; done
echo "  LULUS $n skrip, migrasi terakhir $(q $TPL -A -t -c 'select max(nomor) from skema_migrasi')"
q $TPL -f worker/tests/tools/data_contoh.sql > /dev/null 2> "$SIMPAN/galat.txt" || { echo "  GAGAL data_contoh.sql: $(grep -m1 ERROR "$SIMPAN/galat.txt")"; exit 1; }
echo "== Selaras klien dan versi"
(cd worker && LGIP_DB_URL="$PG/$TPL" $PY tests/tools/selaras.py) || gagal=1
$PY worker/tests/tools/versi.py || gagal=1
echo "== Berkas uji"
for t in $(ls worker/tests/test_*.py | sort); do
  nama=$(basename "$t" .py); db=lgip_uji_${nama#test_}
  q postgres -c "drop database if exists $db" -c "create database $db template $TPL" > /dev/null 2>&1; mkdir -p "$SIMPAN/$db"
  (cd worker && LGIP_DB_URL="$PG/$db" LGIP_STORAGE=local LGIP_LOCAL_STORAGE="$SIMPAN/$db" LGIP_PAR="$PWD/tests/tools/n.js" timeout 900 $PY tests/$nama.py > "$SIMPAN/$nama.txt" 2>&1); kode=$?
  # berkas uji lama tidak memberi kode keluar: baca juga baris hasilnya (mis. HASIL 35/36)
  if [ $kode -eq 0 ] && grep -E '^HASIL' "$SIMPAN/$nama.txt" | grep -oE '[0-9]+/[0-9]+' | awk -F/ '$1 != $2 { x = 1 } END { exit !x }'; then kode=99; fi
  if [ $kode -eq 0 ]; then echo "  LULUS $nama"; else gagal=1; echo "  GAGAL $nama (kode $kode)"; grep -E "GAGAL|^XX|Error|Traceback" "$SIMPAN/$nama.txt" | head -8 | cut -c1-400; fi
  q postgres -c "drop database if exists $db" > /dev/null 2>&1
done
q postgres -c "drop database if exists $TPL" > /dev/null 2>&1; rm -rf "$SIMPAN"
[ $gagal -eq 0 ] && echo "HASIL: semua lulus" || echo "HASIL: ada yang gagal"
exit $gagal
