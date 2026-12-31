"""Uji v3.20.2: antrean "Berkas hasil olah". Keadaan nyata yang macet (foto udara RAW dan saringan lahan pada job yang sudah ditutup) harus bisa disetujui; data titik yang belum lolos QA/QC tetap tertahan."""
import json, os, sys, uuid
import psycopg
from psycopg.rows import dict_row
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from lgip_worker.core import Config  # noqa: E402
CFG = Config(); SH, DP = str(uuid.uuid4()), str(uuid.uuid4()); R = []
def check(n, ok, d=""): R.append(bool(ok)); print(("  LULUS " if ok else "  GAGAL ") + n + (f" — {str(d)[:600]}" if not ok and d != "" else ""), flush=True)
c = psycopg.connect(CFG.db_url, autocommit=True, row_factory=dict_row)
def q(s, a=None): k = c.execute(s, a); return k.fetchall() if k.description else []
def one(s, a=None): r = q(s, a); return list(r[0].values())[0] if r else None
def sup(): c.execute("reset role"); c.execute("select set_config('request.jwt.claim.sub','',false)")
def as_(u): sup(); c.execute("select set_config('request.jwt.claim.sub',%s,false)", (u,)); c.execute("set role authenticated")
def fails(s, a=None):
    try: c.execute(s, a); return ""
    except psycopg.Error as e: return str(e).split("\n")[0]
for u, n, r in ((SH, "Uji SH", "team_leader"), (DP, "Uji DP", "data_processor")): q("insert into auth.users(id,email,raw_user_meta_data) values (%s,%s,%s)", (u, u[:8] + "@uji", json.dumps({"full_name": n}))); q("update profiles set active=true, role=%s, region_id=1 where id=%s", (r, u))
L = one("select id from ref_location where region_id=1 and kind<>'umum' and status='baku' order by code limit 1"); PID = one("select location_project(%s)", (L,)); EP = one("select utm_epsg from projects where id=%s", (PID,))
def job(status="in_progress"):
    sup(); q("set lgip.bypass_guard='on'"); j = str(uuid.uuid4()); q("insert into assignments(id,title,category,assigned_to,location_id,project_id,work_date,due_date,status) values (%s,'Uji antrean','studio',%s,%s,%s,current_date,current_date,%s)", (j, SH, L, PID, status)); return j
W = [0]
def berkas(j, stage="processed", fmt="GEOTIFF", produk=None, sumber=(), sur=None, titik=0, qa=None, val=None):
    sup(); q("set lgip.bypass_guard='on'"); i = str(uuid.uuid4()); W[0] += 1; m = {"product": produk, "source_file_ids": [str(x) for x in sumber], "surface_id": sur} if produk else {}
    q("insert into survey_files(id,project_id,assignment_id,file_name,format,bucket,storage_path,size_bytes,stage,peran,metadata,uploaded_at,uploaded_by) values (%s,%s,%s,%s,%s,'raw-survey',%s,10,%s,'ukur',%s,now()+%s*interval '1 second',%s)", (i, PID, j, f"b{W[0]}.dat", fmt, i, stage, json.dumps(m), W[0], SH))
    if val: q("update survey_files set validasi=%s where id=%s", (val, i))
    for k in range(titik): q("insert into survey_points(project_id,file_id,stage,point_no,easting,northing,elevation) values (%s,%s,%s,%s,500000,9300000,10)", (PID, i, stage, str(k)))
    if qa: q("insert into qaqc_runs(project_id,file_id,total_points,result) values (%s,%s,1,%s)", (PID, i, qa))
    return i
def surface(j, uji): sup(); return str(one("insert into surfaces(project_id,name,kind,crs_epsg,assignment_id,stats) values (%s,'DSM','DSM',%s,%s,%s) returning id", (PID, EP, j, json.dumps({"uav": {"uji": uji} if uji else {}}))))
def antre(i): as_(SH); return next((x for x in one("select cek_setuju()") if x["id"] == i), None)
def tahap(i): sup(); return one("select stage::text from survey_files where id=%s", (i,))
def banyak(I): as_(SH); return one("select setujui_banyak(%s::jsonb)", (json.dumps([{"t": "survey_file", "id": i} for i in I]),))

J = job(); raw = berkas(J, "raw"); s = surface(J, {"jumlah": 40, "rmse_m": 0.0324}); P7 = [berkas(J, produk=p, sumber=[raw], sur=s, fmt=f) for p, f in (("dtm_raster", "GEOTIFF"), ("surface", "LANDXML"), ("slope_raster", "GEOTIFF"), ("contours_dxf", "DXF"))]; sar = berkas(J, produk="saringan_raster", sumber=[P7[1]])
q("set lgip.bypass_guard='on'"); q("update assignments set status='approved' where id=%s", (J,)); q("update survey_files set stage='processed' where id = any(%s::uuid[])", (P7 + [sar],))
a = antre(P7[0]); check("Foto udara RAW dengan titik cek: siap disetujui", a and a["siap"], a); check("Ketelitian titik cek terbaca di rincian", a and any("0.032 m dari 40 titik" in str(r) for r in a["rinci"]), a and a["rinci"]); check("Produk berantai (saringan dari surface) ikut siap", (antre(sar) or {}).get("siap"), antre(sar))
as_(SH); g = fails("select decide('survey_file',%s,'approved','x')", (sar,)); check("Menyetujui saringan sendirian tetap ditolak: surface sumbernya belum", "sumbernya" in g and tahap(sar) == "processed", g)
h = banyak([sar] + P7); check("Lima berkas disetujui dalam satu tekan, urutan apa pun", all(x["ok"] for x in h), h); check("Job sudah ditutup: langsung disetujui dan hilang dari antrean", all(tahap(i) == "approved" and antre(i) is None for i in P7 + [sar]), [tahap(i) for i in P7]); check("Berkas RAW tetap RAW", tahap(raw) == "raw")

J = job(); raw = berkas(J, "raw"); d = berkas(J, produk="dtm_raster", sumber=[raw], sur=surface(J, None)); a = antre(d); check("Foto udara tanpa titik cek: tidak siap, sebabnya disebut", a and not a["siap"] and any("titik cek" in x["t"] and not x["ok"] for x in a["cek"]), a)
J = job(); raw = berkas(J, "raw", "CSV", titik=3, qa="pass"); d = berkas(J, produk="surface", sumber=[raw]); a = antre(d); check("Surface langsung dari titik RAW tetap tertahan", a and not a["siap"] and any(x.get("k") for x in a["cek"] if not x["ok"]), a); as_(SH); check("... dan tetap ditolak oleh keputusan satuan", fails("select decide('survey_file',%s,'approved','x')", (d,)) != "")
raw = berkas(J, "raw", "CSV"); d = berkas(J, produk="surface", sumber=[raw]); check("CSV yang titiknya belum terbaca tidak lolos sebagai berkas tanpa titik", not antre(d)["siap"])
raw = berkas(J, "raw", "LANDXML", val="ditahan"); d = berkas(J, produk="surface", sumber=[raw]); check("Sumber yang ditahan validasi tidak lolos", not antre(d)["siap"])
p = berkas(J, fmt="CSV", titik=3, qa="fail"); d = berkas(J, produk="surface", sumber=[p]); check("Titik olahan yang gagal QA/QC: turunannya tertahan", not antre(d)["siap"])
p = berkas(J, fmt="CSV", titik=3, qa="conditional"); d = berkas(J, produk="surface", sumber=[p]); check("Titik olahan lolos QA/QC: turunannya siap", antre(d)["siap"], antre(d)); h = banyak([d, p]); check("Titik dan turunannya disetujui bersama; job masih jalan, jadi tahap tervalidasi", all(x["ok"] for x in h) and tahap(d) == tahap(p) == "validated", (h, tahap(d), tahap(p)))
J2 = job(); p = berkas(J2, fmt="CSV", titik=3, qa="pass"); d = berkas(J, produk="surface", sumber=[p]); check("Sumber dari job lain yang belum tervalidasi tidak dihitung", not antre(d)["siap"], antre(d))
as_(DP); check("Data Processing tidak bisa memutuskan", fails("select decide('survey_file',%s,'approved','x')", (d,)) != ""); check("Fungsi bantu tidak bisa dipanggil dari luar", all("permission denied" in fails(f"select {x}", (d,)) for x in ("sumber_sah(%s)", "sumber_berkas(%s)", "uji_foto(%s)")))
n = sum(R); print(f"HASIL v3.20.2: {n}/{len(R)} uji lulus"); sys.exit(n != len(R))
