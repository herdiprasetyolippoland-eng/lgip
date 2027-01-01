"""Uji v3.34.0: label koordinat layout plan menjadi titik rencana, terkunci bersama versinya, dan masuk sendiri ke job stakeout."""
import hashlib, io, json, math, os, sys, uuid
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
q("delete from location_scope where location_id=%s", (L,)); q("insert into location_scope(location_id,personnel_id,duty) values (%s,%s,'dp')", (L, one("insert into personnel(code,full_name,position,region_id,profile_id) values ('P974','K DP','data_processor',1,%s) returning id", (DP,))))
E0, N0 = 690000.0, 9310000.0
from ezdxf.math import Vec2  # noqa: E402
def gambar(T, simbol=(), geser=0.0, meleset=None):
    """T: [(no, x, y, atas, dasar)]; di dalam xref, label memakai multileader seperti gambar Engineering."""
    d = ezdxf.new("R2010", setup=True); ms = d.modelspace(); X = d.blocks.new("JARINGAN XREF"); S = d.blocks.new("SMH"); S.add_circle((0, 0), .5)
    for no, x, y, a, b in T:
        e, n = E0 + x, N0 + y + geser; X.add_blockref("SMH", (e, n), dxfattribs={"layer": "X$0$MANHOLE"}); s = f"{no}\\PTL={a:+.2f}M\\PIL={b:+.2f}M\\PE={e:.3f}\\PN={n:.3f}" if a is not None else f"{no}\\PE={e:.3f}\\PN={n:.3f}"
        m = ms.add_multileader_mtext("Standard"); m.set_content(s); m.add_leader_line(ezdxf.render.mleader.ConnectionSide.left, [Vec2(e + (meleset or {}).get(no, 0), n)]); m.build(insert=Vec2(e + 5, n + 5))
    for x, y in simbol: X.add_blockref("SMH", (E0 + x, N0 + y))
    ms.add_blockref("JARINGAN XREF", (0, 0)); s = io.StringIO(); d.write(s); return s.getvalue().encode()
A = [("SMH-A.1", 0, 0, 14.03, 13.06), ("SMH-A.2", 30, 0, 13.99, 12.96), ("SMH-A.3", 60, 0, 13.95, 12.86), ("SMH-A.9", 60, 40, 13.9, 12.8), ("SMH-A.9", 90, 40, 13.8, 12.7)]; B = A[:3]
print("== membaca"); h = TG.baca_titik([("L1.dxf", gambar(A, [(120, 0), (150, 0)], meleset={"SMH-A.3": .4})), ("L2.dxf", gambar(B, geser=.29))]); P = {t["no"]: t for t in h["titik"]}
check("Nomor, koordinat, dan kedua elevasi terbaca", (P["SMH-A.1"]["e"], P["SMH-A.1"]["n"], P["SMH-A.1"]["z"], P["SMH-A.1"]["il"]) == (E0, N0, 14.03, 13.06), P.get("SMH-A.1")); check("Titik yang sama di lembar lain tidak digandakan, pilihannya disimpan", len(h["titik"]) == 5 and P["SMH-A.1"]["lain"][0]["jarak"] == .29 and h["ringkas"]["dua_letak"] == 3, h["ringkas"]); check("Nomor ganda di tempat berbeda dibedakan dan dilaporkan", {"SMH-A.9.1", "SMH-A.9.2"} <= set(P) and h["ringkas"]["ganda"] == ["SMH-A.9"], list(P)); check("Simbol tanpa label diusulkan", [(round(s["e"] - E0), round(s["n"] - N0)) for s in h["simbol"]] == [(120, 0), (150, 0)], h["simbol"]); check("Label yang menunjuk ke tempat lain dilaporkan", [(g["no"], g["jarak"]) for g in h["geser"]] == [("SMH-A.3", .4)], h["geser"])
U = TG.urai_label; x = U("CAMERA 02\n·\tTINGGI TIANG 4Meter\nE=679447.593\nN=9311812.595"); check("Keterangan tinggi tiang tidak menjadi nomor atau elevasi", (x["no"], x["z"]) == ("CAMERA-02", None), x); x = U("P.PJU-B\n3/T\nE=679492.130\nN=9311824.238"); check("Garis miring pada nomor dirapikan", x["no"] == "P.PJU-B-3-T", x); check("Teks tanpa koordinat bukan titik", U("RCP DIM 400 L=28.50 M") is None)
def galat(f):
    try: f(); return ""
    except ValueError as e: return str(e)
check("Gambar tanpa label ditolak dengan keterangan", "label koordinat" in galat(lambda: TG.baca_titik([("k.dxf", gambar([], [(1, 1)]))])))
print("== alur"); q("update ref_location set lat=null, lon=null where id=%s", (L,)); q("delete from blok_batas where location_id=%s", (L,)); EP = one("select coalesce(utm_epsg, crs_kenal(crs_horizontal)) from projects where id=%s", (PID,)); SB = {"penerbit": "Civil Engineering", "tgl_terbit": "2026-08-01", "status_terbit": "konstruksi"}
def berkas(data, nama, fmt): path = f"{PID}/{uuid.uuid4()}.{fmt.lower()}"; d = os.path.join(CFG.local_dir, "raw-survey", path); os.makedirs(os.path.dirname(d), exist_ok=True); open(d, "wb").write(data); return str(one("insert into survey_files(project_id,file_name,format,bucket,storage_path,size_bytes,sha256,stage,peran,uploaded_by) values (%s,%s,%s,'raw-survey',%s,%s,%s,'raw','desain',%s) returning id", (PID, nama, fmt, path, len(data), hashlib.sha256(data).hexdigest(), DP)))
as_(SH); D = str(one("select desain_buka(%s)", (json.dumps({"location_id": str(L), "unsur": "SWG", "divisi": "Civil Engineering"}),)))
def versi(data): sup(); f = berkas(data, "ACAD-SWG-UJI-DD-007.dxf", "DXF"); as_(DP); return one("select desain_ajukan(%s)", (json.dumps({"design_id": D, "tahap": "pengembangan", "epsg": EP, "catatan": "Perubahan jaringan", "berkas": [{"file_id": f, "peran": "lampiran"}], "sumber": SB, "ajukan": True}),))["id"]
def baca(v):
    as_(DP); q("select jaringan_baca(%s)", (v,)); sup()
    while run_one(CFG, HANDLERS): pass
    as_(DP); return one("select jaringan_data(%s)", (v,))["baca"]
def muat(v, T, el="atas", **k): sup(); f = berkas(b"x", "titik.csv", "CSV"); return json.dumps({"versi": v, "file_id": f, "elevasi": el, "titik": T} | k)
SIM = "select jaringan_simpan(%s)"; terima = lambda v: (as_(SH), q("select decide('design_version',%s,'approved',null)", (v,)))
def job(tipe="SO", objek="SWG", setuju=True): sup(); q("select set_config('lgip.bypass_guard','on',false)"); i = str(one("insert into assignments(project_id,location_id,title,assigned_to,assigned_by,work_date,due_date,status,job_approval,category,klas,tipe,objek) values (%s,%s,'Uji jaringan',%s,%s,current_date,current_date,'planned',%s,'lapangan','ENG',%s,%s) returning id", (PID, L, SV, SH, "approved" if setuju else "pending", tipe, objek))); q("select set_config('lgip.bypass_guard','off',false)"); return i
isi = lambda j: {r["point_no"]: (r["easting"], r["northing"], r["elevation"]) for r in q("select point_no,easting,northing,elevation from survey_points p join survey_files f on f.id=p.file_id where f.assignment_id=%s and f.peran='rencana'", (j,))}
v1 = versi(gambar(A[:3])); r = baca(v1); check("Worker selesai membaca", r["status"] == "done" and r["hasil"]["ringkas"]["titik"] == 3 and "lat" in r["hasil"]["titik"][0], r.get("pesan")); T = [{k: t.get(k) for k in ("no", "e", "n", "z", "il", "cara")} | {"lembar": t["lembar"][0]} for t in r["hasil"]["titik"]]; lama = job(); check("Job yang dibuat sebelum titik ada: masih kosong", isi(lama) == {})
m = muat(v1, T); as_(DP); g = fails(SIM, (muat(v1, T, "tanpa").replace('"e": 690000.0', '"e": 12.0'),)); as_(DP); g = fails(SIM, (m.replace('"e": 690000.0', '"e": 12.0'),)); check("Koordinat bukan UTM ditolak", "bukan UTM" in g, g); g = fails(SIM, (m.replace('"SMH-A.2"', '"SMHA1"'),)); check("Nomor yang mirip setelah tanda hubung hilang ditolak", "terlalu mirip" in g, g); r = one(SIM, (m,)); check("Tersimpan, belum dikirim ke job sebelum diterima", r["titik"] == 3 and not r["berlaku"], r); sup(); check("Job masih kosong", isi(lama) == {})
terima(v1); sup(); check("Diterima: titik masuk ke job yang sudah ada", isi(lama) == {"SMH-A.1": (E0, N0, 14.03), "SMH-A.2": (E0 + 30, N0, 13.99), "SMH-A.3": (E0 + 60, N0, 13.95)}, isi(lama)); check("Surveyor diberi tahu", one("select count(*) from notifications where user_id=%s and title like 'Titik rencana tersedia%%'", (SV,)) == 1); b1 = job(); check("Job baru langsung berisi titik", len(isi(b1)) == 3); check("Nama berkas job mengikuti aturan", one("select std_name from survey_files where assignment_id=%s and peran='rencana'", (b1,)).startswith("00.3_"), one("select std_name from survey_files where assignment_id=%s and peran='rencana'", (b1,))); check("Job ukur dan unsur lain tidak terisi", isi(job("SM")) == {} and isi(job("SO", "DRN")) == {})
as_(DP); g = fails(SIM, (m,)); check("Setelah diterima titik terkunci", "terkunci" in g, g); sup(); check("CSV titik dikenali sebagai data desain", one("select k.jenis from berkas_kenal() k join titik_jaringan_berkas b on b.file_id=k.id where b.version_id=%s", (v1,)) == "DSN")
print("== desain berganti versi"); q("insert into survey_files(project_id,file_name,format,bucket,storage_path,stage,assignment_id,peran,uploaded_by) values (%s,'ukur.csv','CSV','raw-survey',%s,'raw',%s,'ukur',%s)", (PID, f"{PID}/{uuid.uuid4()}", lama, SV)); man = job("SO", "SWG", False); q("insert into survey_files(project_id,file_name,format,bucket,storage_path,stage,assignment_id,peran,uploaded_by) values (%s,'manual.csv','CSV','raw-survey',%s,'raw',%s,'rencana',%s)", (PID, f"{PID}/{uuid.uuid4()}", man, DP)); q("select set_config('lgip.bypass_guard','on',false)"); q("update assignments set job_approval='approved' where id=%s", (man,)); q("select set_config('lgip.bypass_guard','off',false)")
v2 = versi(gambar([("SMH-A.1", 0, 1, 14.03, 13.06), ("SMH-A.2", 30, 1, 13.99, 12.96)])); r = baca(v2); T2 = [{k: t.get(k) for k in ("no", "e", "n", "z", "il", "cara")} for t in r["hasil"]["titik"]]; m = muat(v2, T2, "dasar"); as_(DP); one(SIM, (m,)); terima(v2); sup()
check("Job yang belum mengukur mendapat koordinat baru dan elevasi dasar", isi(b1) == {"SMH-A.1": (E0, N0 + 1, 13.06), "SMH-A.2": (E0 + 30, N0 + 1, 12.96)}, isi(b1)); check("Versi lama tetap tersimpan", one("select count(*) from job_input where assignment_id=%s and jenis='titik'", (b1,)) == 2 and one("select max(versi) from job_input where assignment_id=%s and aktif", (b1,)) == 2); check("Job yang sudah mengukur tidak diubah, hanya diberi tahu", len(isi(lama)) == 3 and one("select count(*) from notifications where user_id=%s and title like 'Titik rencana berganti%%'", (SV,)) == 1, len(isi(lama))); check("Titik yang diunggah orang tidak diganti", one("select count(*) from job_input where assignment_id=%s", (man,)) == 0)
print("== hak"); as_(SV); check("Surveyor ditolak", "hanya dibaca" in fails("select jaringan_data(%s)", (v2,))); as_(DPL); check("Wilayah lain ditolak", "wilayah" in fails("select jaringan_baca(%s)", (v2,))); as_(HD); check("Head tidak menyimpan titik", "hanya dibaca" in fails(SIM, (m,))); check("Tabel dan fungsi dalam tertutup", "permission denied" in fails("select * from titik_jaringan") and "permission denied" in fails("select jaringan_sebar(%s)", (v2,))); sup()
print(f"HASIL {sum(R)}/{len(R)}"); sys.exit(0 if all(R) else 1)
