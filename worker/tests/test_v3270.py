"""Uji v3.27.0: nama lama tidak tersisa di teks yang dibaca pengguna, pengenal teknis tetap, dan skrip 94 bisa dibatalkan."""
import glob, os, re, subprocess, sys
import psycopg
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from lgip_worker.core import Config  # noqa: E402
AK = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")); CFG = Config(); R = []
def check(n, ok, d=""): R.append(bool(ok)); print(("  LULUS " if ok else "  GAGAL ") + n + (f" — {str(d)[:700]}" if not ok and d != "" else ""), flush=True)
baca = lambda p: open(os.path.join(AK, p), encoding="utf-8").read()
sisa = []
for p in sorted(glob.glob(AK + "/web/*.js") + glob.glob(AK + "/web/*.html") + glob.glob(AK + "/field/www/*.js") + glob.glob(AK + "/field/www/*.html") + glob.glob(AK + "/field/www/*.json") + [AK + "/index.html"]):
    for i, b in enumerate(open(p, encoding="utf-8"), 1):
        if re.match(r"\s*(//|/\*|\*|<!--)", b): continue
        if re.search(r"(?<![\w-])LGIP(?![-_\w])|Geo-Survey Intelligence|Geospatial Intelligence Platform", b): sisa.append(f"{os.path.relpath(p, AK)}:{i}")
check("Nama lama tidak tersisa di Portal dan aplikasi HP", not sisa, sisa)
c = baca("field/capacitor.config.json"); check("Nama aplikasi LINTANG, pengenal paket tetap supaya HP memperbarui tanpa memasang ulang", '"appName": "LINTANG"' in c and '"appId": "id.lippoland.geospatial.field"' in c)
b = baca(".github/workflows/build-apk.yml"); check("Berkas APK bernama LINTANG, kunci tanda tangan tidak berubah", "LINTANG-Field-" in b and "LGIP-Field-" not in b and "key.alias=lgip" in b)
sw = baca("field/www/sw.js"); check("Berkas lambang ikut tersimpan untuk pemakaian tanpa sinyal", "./lintang.js" in sw and "./v3270.js" in sw and os.path.isfile(AK + "/field/www/lintang.js"))
check("Pantau mencari judul halaman yang baru", "<title>LINTANG" in baca(".github/pantau.py") and "<title>LINTANG" in baca("web/index.html"))
db = psycopg.connect(CFG.db_url, autocommit=True); one = lambda s, a=None: db.execute(s, a).fetchone()[0]
F = "select coalesce(string_agg(proname, ',' order by proname), '') from pg_proc where pronamespace = 'public'::regnamespace and prosrc ~ 'LGIP'"; HK = "select md5(string_agg(oid::regprocedure::text || coalesce(proacl::text, ''), ',' order by oid)) from pg_proc where pronamespace = 'public'::regnamespace"
T = "select (select count(*) from ref_hak where ket ~ 'LGIP') + (select count(*) from ref_job_syarat where ket ~ 'LGIP') + (select count(*) from ref_produk where uraian ~ 'LGIP') + (select count(*) from survey_code_dictionary where standard ~ 'LGIP')"
def jalan(f): r = subprocess.run(["psql", CFG.db_url, "-v", "ON_ERROR_STOP=1", "-q", "-f", os.path.join(AK, "supabase", f)], capture_output=True, text=True); return r.returncode == 0 or r.stderr[-400:]
check("Tidak ada fungsi yang memakai nama lama", one(F) == "", one(F)); check("Data induk memakai nama baru", one(T) == 0, one(T))
h = one(HK); r = jalan("pembatal/batal_94.sql"); check("Pembatal mengembalikan nama lama", r is True and one(T) > 0 and "jaga_versi" in one(F), r); r = jalan("94_v3270.sql"); check("Skrip bisa dipasang lagi", r is True and one(T) == 0 and one(F) == "", r); check("Hak akses fungsi tidak berubah", one(HK) == h)
print(f"HASIL v3.27.0: {sum(R)}/{len(R)} uji lulus"); sys.exit(0 if all(R) else 1)
