#!/bin/sh
# Menyusun situs LGIP dari repositori ke satu folder siap pasang. Isi dulu config.js dengan alamat server baru.
#   sh migrasi/susun_situs.sh /jalur/docker/lgip/situs
set -eu
cd "$(dirname "$0")/.."; T=${1:?Sebutkan folder tujuan}
python3 - <<'PY'
import base64, json, re, sys
s = open("config.js").read(); v = lambda k: (re.search(rf'\n\s*{k}:\s*"([^"]*)"', s) or [0, ""])[1]
if ".supabase.co" in v("SUPABASE_URL"): sys.exit("config.js masih memakai server lama. Ganti SUPABASE_URL dan SUPABASE_ANON_KEY.")
for k in ("SUPABASE_URL", "SUPABASE_ANON_KEY", "PORTAL_URL", "APK_URL"):
    if not v(k): sys.exit(f"{k} di config.js masih kosong.")
for k in ("PORTAL_URL", "APK_URL"):
    if not v(k).endswith("/"): sys.exit(f"{k} harus diakhiri garis miring.")
try: peran = json.loads(base64.urlsafe_b64decode(v("SUPABASE_ANON_KEY").split(".")[1] + "=="))["role"]
except Exception: peran = "anon" if v("SUPABASE_ANON_KEY").startswith("sb_publishable_") else "tidak dikenal"
if peran != "anon": sys.exit(f"Kunci di config.js berperan {peran}. Hanya kunci anon yang boleh dipasang di aplikasi.")
PY
mkdir -p "$T/field"; cp index.html config.js "$T/"; cp -r web "$T/"; cp -r field/www/. "$T/field/"; cp config.js "$T/field/config.js"
python3 field/tools/pustaka.py "$T/field/vendor"
python3 field/tools/pustaka.py "$T/web/vendor" portal
# alamat berkas skrip diberi nomor rilis, supaya browser tidak memakai skrip lama setelah situs dipasang ulang
V=$(date +%y%m%d%H%M)
sed -i -E "s/(<script src=\"[^\"?]+\.js)\"/\1?v=$V\"/g" "$T/web/index.html" "$T/web/permintaan.html"
sed -i "s/^const CACHE = '[^']*'/const CACHE = 'lgip-field-$V'/" "$T/field/sw.js"
echo "Situs siap di $T"
