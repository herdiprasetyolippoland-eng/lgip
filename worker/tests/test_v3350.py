"""Uji v3.35.0: laporan stasiun, sudut plot, dan elevasi rencana tertulis menjadi titik rencana."""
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
q("delete from location_scope where location_id=%s", (L,)); q("insert into location_scope(location_id,personnel_id,duty) values (%s,%s,'dp')", (L, one("insert into personnel(code,full_name,position,region_id,profile_id) values ('P975','K DP','data_processor',1,%s) returning id", (DP,))))
E0, N0 = 690000.0, 9310000.0
def laporan(nama, B, elev=True): kol = "Elevation" if elev else "Tangential Direction"; return f"Alignment Incremental Station Report\\P\\PClient:\\PAlignment Name: {nama}^I^I\\PDescription:", "^I".join(("Station", "Northing", "Easting", kol)) + "\\P" + "\\P".join(f"{a}^I{N0 + n:,.4f}m^I{E0 + e:,.4f}m^I" + (f"{z:.3f}m " if elev else "N1%%d 04' 59\"W ") for a, n, e, z in B)
def dxf(*isi, kop=()):
    """isi: ("sta", nama, baris, elev) | ("spot", layer, e, n, z, sub, sudut, tulisan) | ("garis", layer, titik) | ("teks", layer, e, n, s)"""
    d = ezdxf.new("R2010"); ms = d.modelspace(); X = d.blocks.new("LEVEL XREF"); T = d.blocks.new("TANDA"); T.add_lwpolyline([(0, .43), (-.64, .43), (-.32, -.21)], close=True); T.add_lwpolyline([(0, .43), (-2.13, .43)])
    for x in isi:
        if x[0] == "sta":
            h, b = laporan(*x[1:]); ms.add_mtext(h, dxfattribs={"insert": (E0 + 300, N0)}); ms.add_mtext(b, dxfattribs={"insert": (E0 + 300, N0 - 5)})
        elif x[0] == "spot":
            _, la, e, n, z, sb_, a = x[:7]; c, s = math.cos(math.radians(a)), math.sin(math.radians(a)); P = lambda u, v: (E0 + e + c * u - s * v, N0 + n + s * u + c * v)
            X.add_blockref("TANDA", P(.32, .21), dxfattribs={"layer": "X$0$" + la, "rotation": a}); X.add_mtext(f"+{z:.2f}", dxfattribs={"layer": "X$0$" + la, "insert": P(-1.81, 1.43)})
            if sb_: X.add_mtext(f"+{sb_:.2f}", dxfattribs={"layer": "X$0$teks-Sub-Grade-Level", "insert": P(-1.81, -.2)})
        elif x[0] == "garis": X.add_lwpolyline([(E0 + e, N0 + n) for e, n in x[2]], close=x[3] if len(x) > 3 else False, dxfattribs={"layer": "X$0$" + x[1]})
        else: X.add_mtext(x[4], dxfattribs={"layer": "X$0$" + x[1], "insert": (E0 + x[2], N0 + x[3])})
    ms.add_blockref("LEVEL XREF", (0, 0)); [d.layouts.get("Layout1").add_mtext(k) for k in kop]; s = io.StringIO(); d.write(s); return s.getvalue().encode()
def xy(t): return round(t["e"] - E0, 2), round(t["n"] - N0, 2)
print("== internal road"); STA = [("0+000.00", 0, 0, 13.8), ("0+020.00", 0, 20, 13.781), ("1+074.92", 0, 74.92, 13.73)]
J = dxf(("sta", "JALAN CA-3-1", STA), ("garis", "WKK-ROAD-CL", [(0, 0), (80, 0)]), ("spot", "teks-propose-RL", 0, 0, 14.33, 13.80, 0), ("spot", "teks-propose-RL", 50, 0, 14.28, 13.75, 90), ("spot", "teks-propose-RL", 60, 1, 14.27, 13.74, 180), ("spot", "teks-eks-RL", 5, 3, 13.1, None, 0), ("spot", "teks-eks-RL", 9, 3, 13.1, None, 0), ("spot", "teks-eks-RL", 15, 3, 13.1, None, 0))
h = TG.baca_titik([("a.dxf", J), ("b.dxf", J)], "INR"); P = {t["no"]: t for t in h["titik"]}; r = h["ringkas"]
check("Stasiun dan spot centerline terbaca sekali walau ada di dua lembar", sorted(P) == ["CA-3-1-000", "CA-3-1-020", "CA-3-1-1074.92", "CA-3-1-E01", "CA-3-1-E02"] and len(P["CA-3-1-020"]["lembar"]) == 2, sorted(P))
check("Letak spot di ujung segitiga, bukan titik sisip, juga saat simbol diputar", (xy(P["CA-3-1-E01"]), xy(P["CA-3-1-E02"])) == ((50, 0), (60, 1)), (xy(P["CA-3-1-E01"]), xy(P["CA-3-1-E02"])))
check("Finish dan subgrade berpasangan", [(P[k]["z"], P[k]["il"]) for k in ("CA-3-1-000", "CA-3-1-E01", "CA-3-1-E02")] == [(14.33, 13.8), (14.28, 13.75), (14.27, 13.74)] and r["subgrade"] == 3)
check("Elevasi stasiun dikenali subgrade, finish dihitung dari tebal perkerasan", r["arti_stasiun"] == "subgrade" and r["tebal"] == 0.53 and (P["CA-3-1-020"]["z"], P["CA-3-1-020"]["il"]) == (14.311, 13.781) and "dihitung" in P["CA-3-1-020"]["label"], r)
check("Spot yang menyimpang dari centerline dilaporkan", r["jauh_as"] == ["CA-3-1-E02"], r["jauh_as"]); check("Elevasi existing tidak ikut", not h["simbol"] and r["jalan"] == 3)
h = TG.baca_titik([("a.dxf", dxf(("sta", "JALAN CA-3-1", STA)))], "INR"); check("Tanpa lembar elevasi, arti elevasi stasiun tidak ditebak", h["ringkas"]["arti_stasiun"] == "belum pasti" and h["titik"][0]["il"] is None)
h = TG.baca_titik([("a.dxf", dxf(("sta", "PLOT-A1", [("0+000.00", 0, 0, 0), ("0+020.00", 0, 20, 0), ("0+080.00", 0, 0, 0)], False)))], "GRD"); check("Alignment tertutup tidak mengulang titik awal dan arah singgung bukan elevasi", [(t["no"], t["z"]) for t in h["titik"]] == [("PLOT-A1-000", None), ("PLOT-A1-020", None)])
h = TG.baca_titik([("a.dxf", J)], "GRD"); P = {t["no"]: t for t in h["titik"]}
check("Pada unsur grading, elevasi jalan adalah grading level yang tertulis, tanpa hitungan", [(P[k]["z"], P[k]["il"]) for k in ("CA-3-1-000", "CA-3-1-020", "CA-3-1-E01")] == [(13.8, None), (13.781, None), (13.75, None)] and "dihitung" not in P["CA-3-1-020"]["label"] and "hanya keterangan" in P["CA-3-1-E01"]["label"] and h["ringkas"]["elevasi_dasar"] == 0 and h["ringkas"]["tebal"] is None, [(t["no"], t["z"], t["il"], t["label"]) for t in h["titik"]])
print("== grading"); G = dxf(*[("spot", "teks-propose-GL", e, n, 14.1 + i / 100, None, 0) for i, (e, n) in enumerate([(0, 20), (30, 20), (0, 0), (30, 0), (100, 0)])], ("teks", "Teks Plot", 15, 10, "A1"), ("teks", "Teks Plot", 105, 5, "B2"), *[("spot", "teks-EG", 10 * i, 60, 13.2, None, 0) for i in range(4)])
h = TG.baca_titik([("g.dxf", G)], "GRD"); check("Spot sudut blok kavling bernomor nama blok", [(t["no"], *xy(t), t["z"]) for t in h["titik"]] == [("A1-G01", 0, 20, 14.1), ("A1-G02", 30, 20, 14.11), ("A1-G03", 0, 0, 14.12), ("A1-G04", 30, 0, 14.13), ("B2-G01", 100, 0, 14.14)], [(t["no"], *xy(t), t["z"]) for t in h["titik"]])
h = TG.baca_titik([("g.dxf", G), ("a.dxf", J)], "INR"); check("Pada internal road, elevasi kavling hanya usulan", h["ringkas"]["kavling"] == 0 and {s["blok"] for s in h["simbol"]} == {"teks-propose-GL"})
print("== dinding perimeter"); B = [(0, 0), (40, 0), (40, 10), (60, 10), (60, 50), (0, 50)]
def seksi(sisi, L): return dxf(*[y for i, (sta, fin, ada) in enumerate(L) for y in (("teks", "C-LABELS", 500 + 30 * i, 0, f"STA. {sta} ({i + 1})"), ("teks", "C-LABELS", 510 + 30 * i, 6, f"0.00          {ada:.3f}         {fin:.3f}"), ("teks", "C-LABELS", 510.5 + 30 * i, 6, f"0.35          {ada:.3f}         99.000"))], kop=[f"GRADING PLAN\\PPERIMETER DPT\\PSISI {sisi}"])
D_ = [("st.dxf", dxf(("garis", "WKK-Boundary Development", B, True), ("garis", "WKK-KANSTIN", B, True), ("sta", "PERIM-SELATAN", [("0+000.00", 0, 0, 0), ("0+020.00", 0, 20, 0), ("0+040.00", 0, 40, 0), ("0+060.00", 10, 50, 0)], False))), ("st2.dxf", dxf(("garis", "WKK-Boundary Development", B, True), ("sta", "PERIM-TIMUR", [("0+000.00", 50, 60, 0), ("0+040.00", 10, 60, 0)], False))), ("s1.dxf", seksi("SELATAN", [("0+000.00", 14.0, 13.5), ("0+020.00", 14.1, 13.6), ("0+040.00", 14.2, 13.7), ("0+060.00", 14.4, 13.8)])), ("s2.dxf", seksi("TIMUR", [("0+000.00", 15.0, 13.5), ("0+040.00", 14.6, 13.6)]))]
h = TG.baca_titik(D_, "DPT"); P = {t["no"]: t for t in h["titik"]}; r = h["ringkas"]["batas"]; check("Sudut boundary dan stasiun menjadi titik pagar", sorted(P) == ["BATAS-01", "PERIM-SELATAN-000", "PERIM-SELATAN-020", "PERIM-SELATAN-040", "PERIM-SELATAN-050", "PERIM-SELATAN-060", "PERIM-TIMUR-000", "PERIM-TIMUR-040"], sorted(P))
check("Elevasi dari typical section pada offset nol", (P["PERIM-SELATAN-020"]["z"], P["PERIM-TIMUR-000"]["z"]) == (14.1, 15.0) and "13.600" in P["PERIM-SELATAN-020"]["label"]); check("Sudut di antara dua section dihitung lurus", xy(P["PERIM-SELATAN-050"]) == (40, 10) and P["PERIM-SELATAN-050"]["z"] == 14.3, P["PERIM-SELATAN-050"])
check("Garis yang berlawanan arah dengan stasiun tetap benar, sudut tanpa stasiun ditandai", P["PERIM-TIMUR-040"]["z"] == 14.6 and r["sudut"] == 6 and r["tanpa_sta"] == 1 and P["BATAS-01"]["z"] is None, r)
h = TG.baca_titik(D_[:3], "PRM"); check("Sisi tanpa typical section disebut", h["ringkas"]["batas"]["tanpa_section"] == ["PERIM-TIMUR"] and {t["no"]: t["z"] for t in h["titik"]}["PERIM-TIMUR-000"] is None, h["ringkas"]["batas"])
print("== alur grading"); q("update ref_location set lat=null, lon=null where id=%s", (L,)); q("delete from blok_batas where location_id=%s", (L,)); check("Objek Grading bisa dipilih untuk job", one("select active from ref_job_opsi where grup='object' and kode='GRD'")); EP = one("select coalesce(utm_epsg, crs_kenal(crs_horizontal)) from projects where id=%s", (PID,))
def berkas(data, nama, fmt): path = f"{PID}/{uuid.uuid4()}.{fmt.lower()}"; d = os.path.join(CFG.local_dir, "raw-survey", path); os.makedirs(os.path.dirname(d), exist_ok=True); open(d, "wb").write(data); return str(one("insert into survey_files(project_id,file_name,format,bucket,storage_path,size_bytes,sha256,stage,peran,uploaded_by) values (%s,%s,%s,'raw-survey',%s,%s,%s,'raw','desain',%s) returning id", (PID, nama, fmt, path, len(data), hashlib.sha256(data).hexdigest(), DP)))
D = one("insert into engineering_design(kode,project_id,location_id,unsur,bagian,nama,divisi) values ('GRD-UJI-35',%s,%s,'GRD','','Grading uji','Civil Engineering') returning id", (PID, L)); V = str(one("insert into design_version(design_id,versi,tahap,status,epsg) values (%s,1,'pengembangan','draf',%s) returning id", (D, EP))); q("insert into design_file(version_id,file_id,peran,nama) values (%s,%s,'lampiran','lev.dxf')", (V, berkas(G, "lev.dxf", "DXF"))); q("update design_version set status='diajukan' where id=%s", (V,))
as_(DP); q("select jaringan_baca(%s)", (V,)); sup()
while run_one(CFG, HANDLERS): pass
as_(DP); r = one("select jaringan_data(%s)", (V,))["baca"]; check("Worker memakai unsur desain dan memberi letak peta", r["status"] == "done" and len(r["hasil"]["titik"]) == 5 and "lat" in r["hasil"]["titik"][0], r.get("pesan")); sup(); cv = berkas(b"x", "titik.csv", "CSV"); as_(DP); r = one("select jaringan_simpan(%s)", (json.dumps({"versi": V, "file_id": cv, "elevasi": "atas", "titik": [{k: t[k] for k in ("no", "e", "n", "z", "il", "cara", "label")} for t in r["hasil"]["titik"]]}),)); check("Titik elevasi tersimpan", r["titik"] == 5, r); sup(); q("update design_version set status='berlaku' where id=%s", (V,)); q("select set_config('lgip.bypass_guard','on',false)")
j = one("insert into assignments(project_id,location_id,title,assigned_to,assigned_by,work_date,due_date,status,job_approval,category,klas,tipe,objek) values (%s,%s,'Uji grading',%s,%s,current_date,current_date,'planned','approved','lapangan','ENG','SO','GRD') returning id", (PID, L, SV, SH)); check("Masuk ke job stakeout grading dengan elevasinya", [(x["point_no"], x["elevation"]) for x in q("select point_no,elevation from survey_points p join survey_files f on f.id=p.file_id where f.assignment_id=%s order by point_no", (j,))] == [("A1-G01", 14.1), ("A1-G02", 14.11), ("A1-G03", 14.12), ("A1-G04", 14.13), ("B2-G01", 14.14)])
print(f"HASIL {sum(R)}/{len(R)}"); sys.exit(0 if all(R) else 1)
