"""Menyusun salinan situs untuk lingkungan UJI di <situs>/uji, memakai server dari uji/server.json.
   python3 uji/susun.py <folder situs yang sudah disusun>
Kode Portal dan aplikasi web lapangan sama persis dengan yang dipakai tim; yang berbeda hanya config.js dan pita penanda."""
import base64, json, os, re, shutil, sys
S = sys.argv[1]; U = os.path.join(S, "uji"); sv = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "server.json"), encoding="utf-8"))
peran = json.loads(base64.urlsafe_b64decode(sv["SUPABASE_ANON_KEY"].split(".")[1] + "=="))["role"]
if peran != "anon": sys.exit(f"Kunci di uji/server.json berperan {peran}. Hanya kunci anon yang boleh dipasang.")
asli = open(os.path.join(S, "config.js"), encoding="utf-8").read()
if sv["SUPABASE_URL"] in asli: sys.exit("uji/server.json menunjuk server yang sama dengan config.js.")
cfg = asli
for k in ("SUPABASE_URL", "SUPABASE_ANON_KEY", "PORTAL_URL", "APP_NAME", "SERVER_NAMA"):
    cfg, n = re.subn(rf'(\n\s*{k}:\s*")[^"]*(")', lambda m: m.group(1) + sv[k] + m.group(2), cfg)
    if n != 1: sys.exit(f"{k} tidak ditemukan tepat satu kali di config.js.")
if os.path.exists(U): shutil.rmtree(U)
os.makedirs(U)
for d in ("web", "field"): shutil.copytree(os.path.join(S, d), os.path.join(U, d))
shutil.copy(os.path.join(S, "index.html"), os.path.join(U, "index.html"))
for p in ("config.js", os.path.join("field", "config.js")): open(os.path.join(U, p), "w", encoding="utf-8").write(cfg)
pita = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "pita.js"), encoding="utf-8").read()
for d, h in (("web", "index.html"), ("web", "permintaan.html"), ("field", "index.html")):
    open(os.path.join(U, d, "pita_uji.js"), "w", encoding="utf-8").write(pita); f = os.path.join(U, d, h); t = open(f, encoding="utf-8").read()
    if "</body>" not in t: sys.exit(f"{d}/{h} tidak punya </body>.")
    open(f, "w", encoding="utf-8").write(t.replace("</body>", '<script src="pita_uji.js"></script>\n</body>', 1))
sw = os.path.join(U, "field", "sw.js"); t = open(sw, encoding="utf-8").read(); open(sw, "w", encoding="utf-8").write(re.sub(r"^const CACHE = '([^']*)'", r"const CACHE = '\1-uji'", t, count=1, flags=re.M))
print("Situs UJI siap di", U, "->", sv["SUPABASE_URL"])
