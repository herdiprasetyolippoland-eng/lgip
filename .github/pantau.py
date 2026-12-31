"""Pemeriksaan berkala LINTANG. Dijalankan .github/workflows/pantau.yml tiap jam.
Bila ada yang gagal, workflow ini gagal dan GitHub mengirim email ke pemilik repositori.
Hanya membaca. Tidak mencetak alamat database maupun kunci apa pun."""
import json, os, re, subprocess, sys, time, urllib.request

cfg = open("config.js", encoding="utf-8").read()
v = lambda k: (re.search(rf'\n\s*{k}:\s*"([^"]*)"', cfg) or [0, ""])[1]
PORTAL, SERVER, KUNCI = v("PORTAL_URL"), v("SUPABASE_URL"), v("SUPABASE_ANON_KEY")
gagal, catatan = [], []

def ambil(url, data=None, kepala=None):
    for coba in range(3):                       # tiga kali, supaya gangguan jaringan sesaat tidak dianggap galat
        try:
            r = urllib.request.urlopen(urllib.request.Request(url, data=data, headers=kepala or {}), timeout=25)
            return r.status, r.read().decode("utf-8", "replace")
        except Exception as e:
            galat = f"{type(e).__name__}: {getattr(e, 'code', '')} {getattr(e, 'reason', '')}".strip()
            time.sleep(8)
    return 0, galat

def cek(nama, ok, rinci=""):
    (catatan if ok else gagal).append(f"{nama}{': ' + rinci if rinci else ''}"); print(("OK    " if ok else "GAGAL ") + nama + (f" :: {rinci}" if rinci else ""), flush=True)

if os.environ.get("PANTAU_TANPA_WEB") != "1":
    s, t = ambil(PORTAL + "web/"); cek("Portal terbuka", s == 200 and "<title>LINTANG" in t and "csp.js" in t, f"status {s}, {len(t)} huruf")
    s, t = ambil(SERVER + "/auth/v1/health", kepala={"apikey": KUNCI}); cek("Server masuk (auth) menjawab", s == 200, f"status {s}")
    s, t = ambil(SERVER + "/rest/v1/rpc/versi_android", data=b"{}", kepala={"apikey": KUNCI, "Authorization": "Bearer " + KUNCI, "Content-Type": "application/json"})
    try: versi = json.loads(t).get("versi")
    except Exception: versi = None
    cek("Database menjawab lewat API", s == 200 and bool(versi), f"status {s}, versi Android terkunci {versi}")

DB = os.environ.get("LGIP_DB_URL", "")
if not DB: cek("Sambungan database untuk pemeriksaan dalam", False, "secret LGIP_DB_URL kosong")
else:
    SQL = """select json_build_object(
      'olah_menit', (select round(extract(epoch from now() - (value#>>'{}')::timestamptz) / 60) from app_setting where key = 'worker_terakhir'),
      'antre_lama', (select count(*) from processing_jobs where status = 'queued' and requested_at < now() - interval '2 hours'),
      'olah_gagal', (select case when to_regprocedure('public.gagal_server(processing_jobs)') is null then 0 else (xpath('/row/n/text()', query_to_xml($q$select count(*) as n from processing_jobs j where gagal_server(j) and requested_at > now() - interval '24 hours'$q$, false, true, '')))[1]::text::int end),
      'jadwal_gagal', (select count(*) from (select distinct on (d.jobid) d.status from cron.job_run_details d join cron.job j using (jobid) where j.active and d.status in ('failed', 'succeeded') order by d.jobid, d.start_time desc) z where z.status = 'failed'),
      'jadwal_aktif', (select count(*) from cron.job where active),
      'db_mb', round(pg_database_size(current_database()) / 1048576.0),
      'batas_mb', coalesce((select (value->>'db')::numeric from app_setting where key = 'batas_mb'), 500),
      'admin', (select count(*) from profiles where active and role in ('admin', 'team_leader')),
      'tanpa_rls', (select count(*) from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity and relname <> 'spatial_ref_sys'),
      'terbuka_anon', (select count(*) from pg_class c where relnamespace = 'public'::regnamespace and relkind in ('r','v','m') and relname not in ('spatial_ref_sys','geometry_columns','geography_columns') and has_table_privilege('anon', c.oid, 'select,insert,update,delete')),
      'tahap_tertinggal', (select case when to_regprocedure('public.tahap_selisih()') is null then -1 else (select (xpath('/row/n/text()', query_to_xml('select public.tahap_selisih() as n', false, true, '')))[1]::text::int) end),
      'fungsi_anon', (select count(*) from pg_proc p where pronamespace = 'public'::regnamespace and has_function_privilege('anon', p.oid, 'execute') and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')))"""
    p = subprocess.run(["psql", DB, "-XAtq", "-v", "ON_ERROR_STOP=1", "-c", SQL], capture_output=True, text=True, timeout=90)
    if p.returncode != 0: cek("Database menjawab langsung", False, "psql gagal (rincian disembunyikan agar alamat tidak tercetak)")
    else:
        d = json.loads(p.stdout.strip().splitlines()[-1]); mati = os.environ.get("LGIP_WORKER_GITHUB") == "mati"
        cek("Mesin olah memberi tanda dalam 2 jam", mati or (d["olah_menit"] is not None and d["olah_menit"] <= 120), "dimatikan di GitHub, tidak diperiksa" if mati else f"{d['olah_menit']} menit lalu")
        cek("Tidak ada pekerjaan olah yang mengantre lebih dari 2 jam", d["antre_lama"] == 0, f"{d['antre_lama']} pekerjaan")
        cek("Tidak ada gangguan server olah dalam 24 jam", d["olah_gagal"] == 0, f"{d['olah_gagal']} pekerjaan; berkas yang ditolak karena isinya tidak dihitung")
        cek("Putaran terakhir semua jadwal otomatis berhasil", d["jadwal_gagal"] == 0 and d["jadwal_aktif"] >= 1, f"{d['jadwal_gagal']} gagal, {d['jadwal_aktif']} jadwal aktif")
        cek("Database di bawah 80% kapasitas", d["db_mb"] < 0.8 * float(d["batas_mb"]), f"{d['db_mb']} MB dari {d['batas_mb']} MB")
        cek("Ada admin aktif", d["admin"] >= 1, f"{d['admin']} akun")
        cek("Semua tabel memakai pengaman baris", d["tanpa_rls"] == 0, f"{d['tanpa_rls']} tabel tanpa RLS")
        cek("Tidak ada tabel yang terbuka tanpa login", d["terbuka_anon"] == 0, f"{d['terbuka_anon']} tabel")
        cek("Catatan tahap job tidak ada yang tertinggal", d["tahap_tertinggal"] <= 0, "belum terpasang" if d["tahap_tertinggal"] < 0 else f"{d['tahap_tertinggal']} job")
        cek("Fungsi tanpa login tetap 8 pintu masuk", d["fungsi_anon"] == 8, f"{d['fungsi_anon']} fungsi")

ringkas = [f"## Pantau LINTANG: {'ADA YANG GAGAL' if gagal else 'semua baik'}", ""] + [f"- GAGAL: {x}" for x in gagal] + [f"- baik: {x}" for x in catatan]
if os.environ.get("GITHUB_STEP_SUMMARY"): open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8").write("\n".join(ringkas) + "\n")
sys.exit(1 if gagal else 0)
