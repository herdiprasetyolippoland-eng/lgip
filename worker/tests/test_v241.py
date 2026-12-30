"""Uji v2.4.1: mesin terrain berlisensi terbuka (CDT), pengaman admin pertama, dan uji petik hak akses v2.1 sampai v2.4.

Bagian A dan B tidak butuh database:
    python tests/test_v241.py
Bagian C butuh database UJI dengan skrip 01 sampai 48 terpasang (semua perubahan dibatalkan di akhir):
    LGIP_DB_URL=postgresql://... python tests/test_v241.py
Bagian C tidak mau berjalan di database yang sudah berisi job, kecuali LGIP_UJI_DI_SERVER_HIDUP=1.
"""
import json, os, re, sys, uuid
import numpy as np
from scipy.spatial import ConvexHull

AKAR = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(AKAR, "worker"))
from lgip_worker import terrain as T  # noqa: E402

H = []


def cek(n, ok, x=""):
    H.append(bool(ok)); print(("LULUS " if ok else "GAGAL ") + n + ("" if ok else " :: " + str(x)[:500]), flush=True)


baca = lambda *p: open(os.path.join(AKAR, *p), encoding="utf-8").read()

# ============================== A. lisensi dan sumber luar ==============================
req = baca("worker", "requirements.txt")
cek("Worker tidak lagi memakai Triangle (tidak bebas untuk produk komersial)", not re.search(r"^triangle\b", req, re.M) and "import triangle" not in baca("worker", "lgip_worker", "terrain.py") and re.search(r"^pythoncdt\b", req, re.M))
web = "".join(baca("web", f) for f in sorted(os.listdir(os.path.join(AKAR, "web"))) if f.endswith((".js", ".html")))
hp = "".join(baca("field", "www", f) for f in sorted(os.listdir(os.path.join(AKAR, "field", "www"))) if f.endswith((".js", ".html")))
cek("Portal tidak memuat skrip dari CDN", not re.search(r"cdnjs\.cloudflare\.com|cdn\.jsdelivr\.net|unpkg\.com", web))
cek("Portal dan formulir permintaan memasang kebijakan konten", baca("web", "index.html").count('<script src="csp.js"></script>') == 1 and baca("web", "permintaan.html").count('<script src="csp.js"></script>') == 1 and "script-src 'self' 'unsafe-inline'" in baca("web", "csp.js"))
cek("Tidak ada citra Esri tanpa kunci di Portal maupun Android", "server.arcgisonline.com" not in web + hp and "LGIP_CITRA.url" in web and "LGIP_CITRA.url" in hp)
cfg = baca("config.js")
m_c = re.search(r'\n\s*CITRA_URL:\s*"([^"]*)"', cfg); m_a = re.search(r'\n\s*CITRA_ATRIBUSI:\s*"([^"]*)"', cfg)
cek("Sumber citra diatur di config.js: kosong, atau https tanpa kunci Esri lama dan dengan atribusi", m_c and "window.LGIP_CITRA" in cfg and (m_c.group(1) == "" or (m_c.group(1).startswith("https://") and "{z}" in m_c.group(1) and "arcgisonline.com" not in m_c.group(1) and m_a and m_a.group(1).strip())))
cek("Kunci layanan tidak ada di config.js", "service_role" not in cfg.replace("JANGAN PERNAH menaruh service_role key di sini", ""))
abai = baca(".gitignore")
cek("Berkas data internal dikecualikan dari repo", all(x in abai for x in ("supabase/06_seed_register.sql", "supabase/11_data_register.sql", "supabase/mulai_baru*.sql", "supabase/uji_langsung.sql")))
cek("Daftar lisensi pihak ketiga tersedia", os.path.exists(os.path.join(AKAR, "PIHAK_KETIGA.md")) and "pythoncdt" in baca("PIHAK_KETIGA.md").lower())

# ============================== B. mesin terrain ==============================
R = np.random.default_rng(241)
E0, N0 = 680123.4, 9300456.7
TOL = 1.5e-4      # titik potong dibulatkan ke ketelitian LandXML (0,1 mm), jadi letaknya di garis sampai 0,07 mm


def luas(V, F):
    P = V[F]; u, w = P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]
    return 0.5 * np.abs(u[:, 0] * w[:, 1] - u[:, 1] * w[:, 0]).sum()


def periksa(v, s, V, F):
    """(potongan breakline yang bukan sisi TIN, sisi yang melanggar syarat Delaunay, selisih luas terhadap convex hull, tinggi titik potong yang salah)"""
    E = {}
    for f in F:
        for i in range(3):
            a, b, c = int(f[i]), int(f[(i + 1) % 3]), int(f[(i + 2) % 3]); E.setdefault((min(a, b), max(a, b)), []).append(c)
    P = V[:, :2] - V[0, :2]; fx = set(); hilang = zsalah = bad = 0
    for k in range(len(s)):
        a, b = v[s[k, 0]], v[s[k, 1]]; d = b[:2] - a[:2]; L2 = (d ** 2).sum(); w = V[:, :2] - a[:2]; u = (w * d).sum(1) / L2; j = np.abs(w[:, 0] * d[1] - w[:, 1] * d[0]) / np.sqrt(L2)
        on = np.flatnonzero((j < TOL) & (u > -1e-9) & (u < 1 + 1e-9)); on = on[np.argsort(u[on])]
        for p, q in zip(on[:-1], on[1:]):
            e = (min(p, q), max(p, q)); fx.add(e); hilang += e not in E
    for i in range(len(v), len(V)):                       # titik potong: tinggi dari breakline yang paling dulu di daftar
        for k in range(len(s)):
            a, b = v[s[k, 0]], v[s[k, 1]]; d = b[:2] - a[:2]; L2 = (d ** 2).sum(); w = V[i, :2] - a[:2]; u = (w * d).sum() / L2
            if 0 <= u <= 1 and abs(w[0] * d[1] - w[1] * d[0]) / np.sqrt(L2) < TOL:
                zsalah += abs(V[i, 2] - (a[2] + u * (b[2] - a[2]))) > 1e-4; break
        else: zsalah += 1
    for (a, b), op in E.items():
        if len(op) != 2 or (a, b) in fx: continue
        A, B, C, D = P[a], P[b], P[op[0]], P[op[1]]
        if (B[0] - A[0]) * (C[1] - A[1]) - (B[1] - A[1]) * (C[0] - A[0]) < 0: A, B = B, A
        m = np.array([[A[0] - D[0], A[1] - D[1], (A - D) @ (A - D)], [B[0] - D[0], B[1] - D[1], (B - D) @ (B - D)], [C[0] - D[0], C[1] - D[1], (C - D) @ (C - D)]])
        r2 = max(m[:, 2].max(), 1e-12); bad += np.linalg.det(m) > 1e-7 * r2 * r2
    return hilang, int(bad), abs(luas(V, F) - ConvexHull(V[:, :2]).volume) / luas(V, F), int(zsalah)


def data(n, nseg=0, silang=0, digaris=0, w=500., h=400.):
    xy = np.column_stack([R.uniform(0, w, n), R.uniform(0, h, n)])
    v = np.column_stack([xy[:, 0] + E0, xy[:, 1] + N0, 20 + 2.5 * np.sin(xy[:, 0] / 37) + 1.8 * np.cos(xy[:, 1] / 29)]); seg = []
    for _ in range(nseg):
        x0 = R.uniform(10, w - 10); m = 15; ys = np.linspace(5, h - 5, m); xs = x0 + np.cumsum(R.normal(0, .3, m))
        b = len(v); v = np.vstack([v, np.column_stack([xs + E0, ys + N0, 19 + R.normal(0, .05, m)])]); seg += [(b + i, b + i + 1) for i in range(m - 1)]
    for _ in range(silang):
        a = [R.uniform(5, w / 3), R.uniform(5, h - 5)]; c = [R.uniform(2 * w / 3, w - 5), R.uniform(5, h - 5)]
        b = len(v); v = np.vstack([v, [[a[0] + E0, a[1] + N0, 21.0], [c[0] + E0, c[1] + N0, 23.0]]]); seg.append((b, b + 1))
    for _ in range(digaris):
        a, c = seg[R.integers(len(seg))]; v = np.vstack([v, (v[a] + v[c]) / 2 + [0, 0, .7]])
    return v, seg


def kasus(nama, v, seg, potong=None):
    key = np.round(v[:, :2] / 0.001).astype(np.int64); _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    v2 = v[first]; s = np.array([(inv[a], inv[b]) for a, b in seg if inv[a] != inv[b]], int).reshape(-1, 2); info = {}
    V, F = T.delaunay_terbatas(v2, s, info); k = periksa(v2, s, V, F)
    cek(f"Terrain {nama}: breakline jadi sisi, Delaunay, menutup hull, tinggi titik potong benar", np.array_equal(V[:len(v2)], v2) and k[0] == 0 and k[1] == 0 and k[2] < 1e-9 and k[3] == 0 and info["breakline_dilewati"] == 0 and (potong is None or len(V) - len(v2) == potong), (len(V), len(F), len(V) - len(v2), k, info))


P = lambda *a: np.array(a, float) + [E0, N0, 0]
bg = [(0, 0, 5), (10, 0, 5), (10, 10, 5), (0, 10, 5), (5, 5, 5), (2, 7, 5), (7.5, 2.5, 6), (20, 3, 5), (-5, 8, 5), (12, -4, 5)]
kasus("acak 2.000 tanpa breakline", *data(2000), potong=0)
kasus("5.000 titik, 6 breakline", *data(5000, 6))
kasus("20.000 titik, 12 breakline, 5 garis silang", *data(20000, 12, 5))
kasus("titik tepat di breakline", *data(2000, 5, 0, 20))
kasus("silang dan titik di breakline", *data(3000, 8, 4, 15))
kasus("tiga garis lewat satu titik", P(*bg, (0, 5, 1), (10, 5, 1), (5, 0, 2), (5, 10, 2)), [(0, 2), (1, 3), (10, 11), (12, 13)], potong=0)
kasus("sambungan T", P(*bg, (0, 3, 1), (10, 3, 1), (4, 3, 9), (4, 9, 9)), [(10, 11), (12, 13)], potong=0)
kasus("garis bertumpuk segaris", P(*bg, (0, 3, 1), (8, 3, 1), (4, 3, 2), (12, 3, 2), (1, 3, 3), (3, 3, 3)), [(10, 11), (12, 13), (14, 15)], potong=0)
kasus("segmen ganda dan terbalik", P(*bg), [(0, 2), (2, 0), (0, 2), (1, 3)], potong=0)
kasus("bangunan tertutup dipotong saluran", P(*bg, (2, 2, 7), (8, 2, 7), (8, 8, 7), (2, 8, 7), (-3, 4.5, 3), (15, 5.5, 3)), [(10, 11), (11, 12), (12, 13), (13, 10), (14, 15)], potong=2)
v = np.array([[0, 5, 10], [10, 5, 10], [4, 0, 20], [4, 10, 20], [1, 1, 0], [9, 9, 0], [8, 1, 0]], float) + [E0, N0, 0]
z = lambda s: float(T.delaunay_terbatas(v, np.array(s))[0][len(v):, 2][0])
cek("Tinggi titik potong mengikuti breakline yang lebih dulu, sama dengan mesin HP", abs(z([(0, 1), (2, 3)]) - 10) < 1e-9 and abs(z([(2, 3), (0, 1)]) - 20) < 1e-9)
try: T.delaunay_terbatas(np.array([[0, 0, 1], [1, 1, 1], [2, 2, 1], [3, 3, 1.]]), np.zeros((0, 2), int)); g = ""
except ValueError as e: g = str(e)
cek("Titik segaris ditolak dengan pesan yang jelas", "satu garis" in g, g)
tin = T.TIN.build(*[(lambda d: (d[0], [d[0][[a, b]] for a, b in d[1]]))(data(3000, 6, 2))][0])
a2 = tin.tri_geom()[0].sum()
cek("TIN.build: surface terbentuk, info terisi", len(tin.tris) > 5000 and a2 > 150000 and tin.info["titik_steiner"] >= 1 and "silang_beda_tinggi" in tin.info, (len(tin.tris), a2, tin.info))

# ============================== C. database ==============================
URL = os.environ.get("LGIP_DB_URL")
if not URL:
    print("Bagian C dilewati: LGIP_DB_URL tidak diisi.")
else:
    import psycopg
    c = psycopg.connect(URL); k = c.cursor()
    q = lambda s, a=(): k.execute(s, a)
    w = lambda s, a=(): (k.execute(s, a), k.fetchone())[1][0]
    if w("select count(*) from assignments") > 0 and os.environ.get("LGIP_UJI_DI_SERVER_HIDUP") != "1":
        print("Bagian C dilewati: database ini berisi job. Jalankan di database uji."); c.rollback()
    else:
        def sup(): q("reset role"); q("select set_config('lgip.bypass_guard','on',true)")

        def sebagai(uid):
            q("reset role"); q("select set_config('lgip.bypass_guard','off',true)")
            q("select set_config('request.jwt.claim.sub',%s,true), set_config('request.jwt.claims',%s,true)", (str(uid or ""), json.dumps({"sub": str(uid), "role": "authenticated"} if uid else {})))
            q("set local role " + ("authenticated" if uid else "anon"))

        def coba(uid, s, a=()):
            sebagai(uid); q("savepoint z")
            try: q(s, a); r = k.fetchone() if k.description else (k.rowcount,); q("release savepoint z"); return True, (r[0] if r else None)
            except Exception as e: q("rollback to savepoint z"); return False, str(e)

        sup(); lkc = w("select id from regions where code in ('LKC','KWC') order by code desc limit 1"); U = {}
        for nama, peran, aktif in (("sh", "team_leader", True), ("pic", "surveyor", True), ("dp", "data_processor", True), ("head", "head_geodetic", True), ("baru", "surveyor", False)):
            U[nama] = uuid.uuid4(); q("insert into auth.users (id, email) values (%s, %s)", (U[nama], f"uji241.{nama}@contoh.id"))
            q("update profiles set role=%s, active=%s, region_id=%s where id=%s", (peran, aktif, None if nama == "head" else lkc, U[nama]))
        q("update profiles set role='team_leader' where role='admin'")      # keadaan sejak v0.8.3: Section Head sebagai administrator
        peran = lambda n: (sup(), w("select role::text || '/' || active from profiles where id=%s", (U[n],)))[1]
        ok, r = coba(U["baru"], "select claim_first_admin()")
        cek("Akun baru yang belum aktif tidak bisa menjadi admin", ok and "Sudah ada" in r and peran("baru") == "surveyor/false", (r, peran("baru")))
        ok, r = coba(U["pic"], "select claim_first_admin()")
        cek("PIC aktif tidak bisa menjadi admin", ok and "Sudah ada" in r and peran("pic") == "surveyor/true", (r, peran("pic")))
        ok, r = coba(None, "select claim_first_admin()")
        cek("Tanpa masuk tidak bisa memanggil", not ok and "permission denied" in r, r)
        sup(); q("savepoint baru"); q("update profiles set role='surveyor' where role in ('admin','team_leader')")
        ok, r = coba(U["pic"], "select claim_first_admin()"); ok2, r2 = coba(U["baru"], "select claim_first_admin()")
        cek("Pemasangan baru: pengguna pertama menjadi admin, yang kedua ditolak", ok and "sekarang admin" in r and peran("pic") == "admin/true" and ok2 and "Sudah ada" in r2 and peran("baru") == "surveyor/false", (r, r2))
        sup(); q("rollback to savepoint baru")
        # uji petik hak akses v2.1 sampai v2.4
        sup(); hak = w("select kode from ref_hak where 'surveyor' = any(peran) order by 1 limit 1")
        ok, r = coba(U["pic"], "select atur_hak(%s,%s,true)", (U["pic"], hak)); cek("v2.2 hak akses per orang hanya diatur Section Head", not ok and "Section Head" in r, r)
        ok, r = coba(U["dp"], "insert into hak_akses (profile_id, kode, izin) values (%s,%s,true)", (U["dp"], hak)); cek("v2.2 hak_akses tidak bisa ditulis langsung", not ok and "permission denied" in r, r)
        ok, r = coba(U["sh"], "select atur_hak(%s,%s,false)", (U["pic"], hak)); sup(); cek("v2.2 Section Head bisa mencabut hak seseorang", ok and w("select izin from hak_akses where profile_id=%s and kode=%s", (U["pic"], hak)) is False, r)
        ok, r = coba(U["pic"], "select putus_usulan(%s,true,'uji','{}'::jsonb)", (uuid.uuid4(),)); cek("v2.1 usulan job hanya diputus Section Head", not ok and "Section Head" in r, r)
        ok, r = coba(U["pic"], "insert into ref_libur (tanggal, nama) values ('2031-01-05','uji')"); cek("v2.2 kalender libur tidak bisa diubah PIC", not ok, r)
        ok, r = coba(U["pic"], "select kpi_sh(current_date)"); ok2, r2 = coba(U["head"], "select kpi_sh(current_date)")
        cek("v2.2 KPI Section Head hanya untuk Section Head dan Head", not ok and ok2, (r, r2))
        ok, r = coba(U["pic"], "select count(*) from personnel_hr"); ok2, r2 = coba(U["pic"], "select count(*) from v_kpi_person_month"); ok3, r3 = coba(U["baru"], "select count(*) from personnel")
        cek("NIK dan KPI tertutup untuk PIC; akun nonaktif tidak melihat personel", (r, r2, r3) == (0, 0, 0), (r, r2, r3))
        ok, r = coba(U["pic"], "update kpi_targets set target = 1"); ok2, r2 = coba(U["pic"], "delete from audit_log"); ok3, r3 = coba(U["pic"], "update profiles set role='team_leader' where id=%s", (U["pic"],))
        cek("PIC tidak bisa mengubah target KPI, jejak audit, atau perannya sendiri", (not ok or r == 0) and (not ok2 or r2 == 0) and not ok3, (r, r2, r3))
        sup(); cek("v2.4 prioritas P1 sampai P4 dari klasifikasi", [w("select prioritas_klas(%s)", (x,)) for x in ("LAC", "TOP", "ENG", "PROJ")] == [1, 2, 3, 4])
        # pengaman katalog
        cek("Semua tabel public memakai RLS", w("select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity and not exists (select 1 from pg_depend d where d.objid=c.oid and d.deptype='e')") == 0)
        cek("Tamu tanpa akun tidak punya hak atas tabel dan view", w("select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind in ('r','v','m') and (has_table_privilege('anon', c.oid, 'SELECT') or has_table_privilege('anon', c.oid, 'INSERT') or has_table_privilege('anon', c.oid, 'UPDATE') or has_table_privilege('anon', c.oid, 'DELETE')) and not exists (select 1 from pg_depend d where d.objid=c.oid and d.deptype='e')") == 0)
        cek("Semua fungsi security definer memakai search_path tetap", w("select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.prosecdef and not exists (select 1 from unnest(coalesce(p.proconfig,'{}')) x where x like 'search_path=%%')") == 0)
        boleh = {r[0] for r in (k.execute("select distinct p.proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and has_function_privilege('anon', p.oid, 'EXECUTE') and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e')"), k.fetchall())[1]}
        cek("Fungsi yang terbuka untuk tamu hanya formulir permintaan dan versi Android", boleh == {"cek_permintaan", "jaga_versi", "kirim_permintaan", "permintaan_buka", "kendali_buka", "prioritas_klas", "versi_android", "versi_angka"}, sorted(boleh))
        c.rollback()
    c.close()
print(f"HASIL v2.4.1: {sum(H)}/{len(H)} uji lulus")
sys.exit(0 if all(H) else 1)
