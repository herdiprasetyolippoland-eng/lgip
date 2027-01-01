"""Uji v3.36.0: versi Grading berisi gambar saja untuk titik rencana; volume tetap memakai surface."""
import math, hashlib, io, json, math, os, sys, uuid
import ezdxf
import psycopg
from psycopg.rows import dict_row
D = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(D, ".."))
from lgip_worker.core import Config, run_one  # noqa: E402
from lgip_worker.jobs import HANDLERS  # noqa: E402
from lgip_worker import titik_gambar as TG  # noqa: E402
CFG = Config(); R = []
def check(n, ok, d=""): R.append(bool(ok)); print(("  LULUS " if ok else "  GAGAL ") + n + (f" — {str(d)[:700]}" if not ok and d != "" else ""), flush=True)
c = psycopg.connect(CFG.db_url, autocommit=True, row_factory=dict_row).cursor()
def q(s, a=None): c.execute(s, a); return c.fetchall() if c.description else []
def one(s, a=None): r = q(s, a); return list(r[0].values())[0] if r else None
def sup(): c.execute("reset role"); c.execute("select set_config('request.jwt.claim.sub','',false)")
def as_(u): sup(); c.execute("select set_config('request.jwt.claim.sub',%s,false)", (u,)); c.execute("set role authenticated")
def fails(s, a=None):
    try: c.execute(s, a); return ""
    except psycopg.Error as e: return str(e).split("\n")[0]
SH, DP, SV, DPL, HD = (str(uuid.uuid4()) for _ in range(5)); sup()
for u, n, r, g in ((SH, "K SH", "team_leader", 1), (DP, "K DP", "data_processor", 1), (SV, "K SV", "surveyor", 1), (DPL, "K DP lain", "data_processor", 3), (HD, "K Head", "head_geodetic", None)):
    q("insert into auth.users(id,email,raw_user_meta_data) values (%s,%s,%s)", (u, f"{u[:8]}@uji", json.dumps({"full_name": n}))); q("select set_config('lgip.bypass_guard','on',false)")
    q("insert into profiles(id,full_name,role,region_id,active) values (%s,%s,%s,%s,true) on conflict (id) do update set role=excluded.role, region_id=excluded.region_id, active=true, full_name=excluded.full_name", (u, n, r, g))
L = one("select id from ref_location where region_id=1 and kind<>'umum' and status='baku' and active order by code limit 1"); PID = one("select location_project(%s)", (L,)); KD = one("select kode_regional(id,region_id)||'-'||code from ref_location where id=%s", (L,))
q("delete from location_scope where location_id=%s", (L,)); q("insert into location_scope(location_id,personnel_id,duty) values (%s,%s,'dp')", (L, one("insert into personnel(code,full_name,position,region_id,profile_id) values ('P977','K DP','data_processor',1,%s) returning id", (DP,))))
E0, N0 = 690000.0, 9310000.0
check("Migrasi 105 tercatat", one("select count(*) from skema_migrasi where nomor=105") == 1); q("update ref_location set lat=null, lon=null where id=%s", (L,)); q("delete from blok_batas where location_id=%s", (L,))
def dxf(n=4):
    d = ezdxf.new("R2010"); ms = d.modelspace()
    for i in range(n): ms.add_mtext(f"GL-{i + 1}\\PE: {E0 + 10 * i:.3f}\\PN: {N0 + 5 * i:.3f}\\PTL: +{14 + i / 10:.2f}", dxfattribs={"insert": (E0 + 10 * i + 2, N0 + 5 * i + 2)})
    s = io.StringIO(); d.write(s); return s.getvalue().encode()
def berkas(data, nama, fmt): path = f"{PID}/{uuid.uuid4()}.{fmt.lower()}"; d = os.path.join(CFG.local_dir, "raw-survey", path); os.makedirs(os.path.dirname(d), exist_ok=True); open(d, "wb").write(data); return str(one("insert into survey_files(project_id,file_name,format,bucket,storage_path,size_bytes,sha256,stage,peran,uploaded_by) values (%s,%s,%s,'raw-survey',%s,%s,%s,'raw','desain',%s) returning id", (PID, nama, fmt, path, len(data), hashlib.sha256(data + nama.encode()).hexdigest(), DP)))
q("set lgip.bypass_guard='off'"); EP = one("select coalesce(utm_epsg, crs_kenal(crs_horizontal)) from projects where id=%s", (PID,)); SB = {"penerbit": "Civil Engineering", "tgl_terbit": "2023-07-10", "status_terbit": "tender", "revisi": "02", "paket": "2. For Tender-230710-Package 02-Grading Plan-Uji-02"}
def buka(u, b=""): as_(SH); i = str(one("select desain_buka(%s)", (json.dumps({"location_id": str(L), "unsur": u, "bagian": b, "divisi": "Civil Engineering"}),))); sup(); return i
def isi(D, f, **k): return json.dumps({"design_id": D, "tahap": "pengembangan", "epsg": EP, "berkas": [{"file_id": x, "peran": "lampiran"} for x in f], "ajukan": True} | k)
AJ = "select desain_ajukan(%s)"; print("== pengajuan"); D1 = buka("GRD"); fp, fx = berkas(b"%PDF", "gambar.pdf", "PDF"), berkas(dxf(), "ACAD-GRD-UJI-DD-003.dxf", "DXF")
as_(DP); g = fails(AJ, (isi(D1, [fp], sumber=SB),)); check("Grading tanpa surface dan tanpa DXF tetap ditolak", "surface rencana" in g and "gambar DXF" in g, g)
g = fails(AJ, (isi(D1, [fx]),)); check("Gambar saja wajib mencatat penerbit dan tanggal terbit", "tanggal terbit" in g, g)
r = one(AJ, (isi(D1, [fx, fp], sumber=SB),)); sup(); V = r["id"]; v = q("select status, periksa, acuan_produk_id from design_version where id=%s", (V,))[0]; check("Grading berisi gambar DXF bisa diajukan tanpa surface", r["status"] == "diajukan" and v["periksa"] == "tanpa_surface" and v["acuan_produk_id"] is None, (r, v))
check("Nama berkas memuat tanggal terbit", one("select std_name from survey_files where id=%s", (fx,)) == f"12_{KD}-ENG-GRD-P01-REF-230710-003_v01.dxf", one("select std_name from survey_files where id=%s", (fx,)))
print("== titik rencana"); as_(DP); q("select jaringan_baca(%s)", (V,)); sup()
while run_one(CFG, HANDLERS): pass
as_(DP); h = one("select jaringan_data(%s)", (V,))["baca"]; check("Titik terbaca dari gambar", h["status"] == "done" and len(h["hasil"]["titik"]) == 4, h.get("pesan")); sup(); cv = berkas(b"x", "titik.csv", "CSV"); as_(DP)
r = one("select jaringan_simpan(%s)", (json.dumps({"versi": V, "file_id": cv, "elevasi": "atas", "titik": [{k: t.get(k) for k in ("no", "e", "n", "z", "il", "cara", "label")} for t in h["hasil"]["titik"]]}),)); check("Titik tersimpan", r["titik"] == 4, r)
sup(); q("select set_config('request.jwt.claim.sub',%s,false)", (SH,)); ck = one("select cek_satu('design_version',%s)", (V,)); check("Daftar periksa persetujuan tidak meminta tanah asli untuk gambar saja", ck["siap"] and all(x["ok"] for x in ck["cek"]), ck["cek"]); as_(SH); q("select decide('design_version',%s,'approved',null)", (V,)); sup(); check("Diterima Section Head", one("select status from design_version where id=%s", (V,)) == "berlaku")
b = q("select f.std_name, k.jenis, k.rinci from survey_files f join berkas_kenal() k on k.id=f.id where f.id=%s", (cv,))[0]; check("Berkas titik dikenali sebagai titik rencana dan bernama TTK", (b["jenis"], b["rinci"]) == ("DSN", "Titik rencana") and b["std_name"] == f"12_{KD}-ENG-GRD-P01-REF-230710-TTK_v01.csv", b)
q("select set_config('lgip.bypass_guard','on',false)"); j = one("insert into assignments(project_id,location_id,title,assigned_to,assigned_by,work_date,due_date,status,job_approval,category,klas,tipe,objek) values (%s,%s,'Uji grading',%s,%s,current_date,current_date,'planned','approved','lapangan','ENG','SO','GRD') returning id", (PID, L, SV, SH))
check("Titik masuk ke job stakeout grading", one("select count(*) from survey_points p join survey_files f on f.id=p.file_id where f.assignment_id=%s and f.peran='rencana'", (j,)) == 4); q("set lgip.bypass_guard='off'")
print("== penjaga"); D2 = buka("GRD", "B"); q("select set_config('lgip.bypass_guard','on',false)"); W = one("insert into design_version(design_id,versi,tahap,status,epsg) values (%s,1,'konsep','draf',%s) returning id", (D2, EP)); q("insert into design_file(version_id,file_id,peran,nama,sidik) values (%s,%s,'surface','rencana.xml','s')", (W, berkas(b"<LandXML/>", "rencana.xml", "LANDXML"))); q("update design_version set status='diajukan' where id=%s", (W,)); q("update design_version set status='berlaku' where id=%s", (W,)); q("set lgip.bypass_guard='off'")
as_(DP); g = fails(AJ, (isi(D2, [berkas(dxf(2), "ACAD-GRD-UJI-DD-004.dxf", "DXF")], sumber=SB, catatan="gambar titik saja"),)); sup(); check("Gambar saja tidak menggantikan versi berlaku yang membawa surface", "membawa surface" in g, g); check("Versi ber-surface tetap berlaku", one("select status from design_version where id=%s", (W,)) == "berlaku")
D3 = buka("INR"); as_(DP); g = fails(AJ, (isi(D3, [berkas(dxf(2), "ACAD-INR-UJI-DD-047.dxf", "DXF")]),)); r = one(AJ, (isi(D3, [berkas(dxf(2), "ACAD-INR-UJI-DD-048.dxf", "DXF")], sumber=SB),)); sup(); check("Unsur tanpa surface tidak berubah", "tanggal terbit" in g and r["status"] == "diajukan", (g, r))
check("Owner Estimate tetap wajib surface rencana", one("select is_nullable from information_schema.columns where table_name='volume_oe' and column_name='rencana_id'") == "NO")
print(f"HASIL {sum(R)}/{len(R)}"); sys.exit(0 if all(R) else 1)
