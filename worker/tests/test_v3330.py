"""Uji v3.33.0: siteplan tiruan yang jawabannya sudah diketahui dibaca menjadi boundary, dibandingkan, dan disimpan tanpa memutus riwayat."""
import hashlib, io, json, math, os, sys, uuid
import ezdxf
import psycopg
from psycopg.rows import dict_row
D = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(D, ".."))
from lgip_worker.core import Config, run_one  # noqa: E402
from lgip_worker.jobs import HANDLERS  # noqa: E402
from lgip_worker import siteplan as SP  # noqa: E402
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
q("delete from location_scope where location_id=%s", (L,)); q("insert into location_scope(location_id,personnel_id,duty) values (%s,%s,'dp')", (L, one("insert into personnel(code,full_name,position,region_id,profile_id) values ('P973','K DP','data_processor',1,%s) returning id", (DP,))))
E0, N0 = 690000.0, 9310000.0
def gambar(lebar4=10.0, as_jalan=True, geser=(0, 0), luas=True, salah=False):
    """Empat kavling bergaris sendiri, enam kavling berkelompok tanpa sekat, satu jalan, satu ruang hijau; semuanya di dalam xref seperti gambar Masterplanning."""
    d = ezdxf.new("R2010"); d.units = 6; ms = d.modelspace(); X = d.blocks.new("SITE XREF"); L = lambda n: "SITE$0$" + n; p = lambda *v: [(E0 + geser[0] + x, N0 + geser[1] + y) for x, y in v]; kotak = lambda x0, y0, x1, y1: p((x0, y0), (x1, y0), (x1, y1), (x0, y1))
    for i in range(4):
        x1 = 10 * i + 10 if i < 3 else 30 + lebar4
        X.add_lwpolyline(kotak(10 * i, 8, x1, 23), close=True, dxfattribs={"layer": L("BTS KAVLING")}); t = (x1 - 10 * i) * 15 + (7 if salah and i == 0 else 0)
        if luas: X.add_text(f"{t:.2f}", dxfattribs={"layer": L("LUAS"), "insert": p((10 * i + 4, 18))[0]})
        X.add_text(str(i + 1), dxfattribs={"layer": L("NOMOR"), "insert": p((10 * i + 4, 12))[0]})
    h = X.add_hatch(dxfattribs={"layer": L("TIPE 5.5x15")}); h.paths.add_polyline_path(kotak(0, -15, 33, 0), is_closed=True)
    for i in range(6):
        if luas: X.add_text("82.50", dxfattribs={"layer": L("LUAS"), "insert": p((5.5 * i + 2.5, -5))[0]})
        X.add_mtext(str(i + 5), dxfattribs={"layer": L("NOMOR"), "insert": p((5.5 * i + 2.5, -10))[0]})
    X.add_lwpolyline(p((0, 0), (40, 0)), dxfattribs={"layer": L("ROW-LINE")}); X.add_lwpolyline(p((0, 8), (40, 8)), dxfattribs={"layer": L("ROW-LINE")}); X.add_lwpolyline(kotak(0, -15, 40, 23), close=True, dxfattribs={"layer": L("TAPAK")})
    if as_jalan: X.add_line(*p((0, 4), (40, 4)), dxfattribs={"layer": L("ROAD-CL")})
    X.add_mtext("JL. MAWAR 2\\P@ TAMAN", dxfattribs={"layer": L("ROAD TEXT"), "insert": p((20, 4))[0]}); X.add_lwpolyline(kotak(33, -15, 40, 0), close=True, dxfattribs={"layer": L("RUANG HIJAU")})
    if luas: X.add_text("99.00", dxfattribs={"layer": L("LUAS"), "insert": p((60, 50))[0]})
    ms.add_blockref("SITE XREF", (0, 0)); s = io.StringIO(); d.write(s); return s.getvalue().encode()
print("== membaca"); H = SP.baca_siteplan(gambar()); K = {o["kode"]: o for o in H["petak"]}; k = H["ringkas"]; check("Jumlah kavling, jalan, fasilitas benar", (k["kavling"], k["jalan"], k["fasilitas"]) == (10, 1, 1), k); check("Luas kavling sama dengan hitungan tangan", abs(k["luas_kavling"] - (600 + 495)) < .01, k); check("Luas jalan dan ruang hijau benar", abs(k["luas_jalan"] - 320) < .01 and abs(K["FAS-01"]["luas"] - 105) < .1, (k["luas_jalan"], K.get("FAS-01", {}).get("luas")))
check("Kode dari nama jalan dan nomor", {f"TAMAN2-{i}" for i in range(1, 11)} <= set(K), list(K)); b = sorted((K[f"TAMAN2-{i}"] for i in range(5, 11)), key=lambda o: o["g"].centroid.x); check("Kelompok tanpa sekat dibagi tepat 5,5 m dan ditandai", all(abs(o["luas"] - 82.5) < .01 and o["cara"] == "dibagi" and abs(o["g"].bounds[0] - E0 - 5.5 * i) < .001 for i, o in enumerate(b)), [(o["g"].bounds[0] - E0, o["cara"]) for o in b]); check("Luas tanpa garis dilaporkan, tidak ditebak", [t["luas"] for t in H["tanpa_batas"]] == [99.0], H["tanpa_batas"])
S = SP.baca_siteplan(gambar(salah=True)); check("Luas tertulis yang tidak cocok tidak diterima sebagai kavling", S["ringkas"]["kavling"] == 9 and 157.0 in [t["luas"] for t in S["tanpa_batas"]], S["ringkas"]); S = SP.baca_siteplan(gambar(as_jalan=False)); check("Tanpa as jalan: kavling tetap terbaca, jalan kosong", (S["ringkas"]["kavling"], S["ringkas"]["jalan"]) == (10, 0), S["ringkas"]); S = SP.baca_siteplan(gambar(luas=False), {"kavling": ["BTS KAVLING"]}); check("Tanpa teks luas: hanya kavling bergaris sendiri", S["ringkas"]["kavling"] == 4, S["ringkas"])
check("Angka luas Indonesia dan Inggris", [SP._angka(x) for x in ("1.234,50", "1,234.50", "82.5 m2", "L = 90,25", "1.250", "A-12")] == [1234.5, 1234.5, 82.5, 90.25, 1250.0, None], [SP._angka(x) for x in ("1.234,50", "1,234.50", "82.5 m2", "L = 90,25", "1.250", "A-12")])
def galat(f):
    try: f(); return ""
    except ValueError as e: return str(e)
check("DWG ditolak dengan petunjuk", "SAVEAS" in galat(lambda: SP.baca_siteplan(b"AC1032" + b"0" * 99)))
print("== alur"); q("update ref_location set lat=null, lon=null where id=%s", (L,)); q("delete from blok_batas where location_id=%s", (L,)); q("set lgip.bypass_guard='off'"); EP = one("select coalesce(utm_epsg, crs_kenal(crs_horizontal)) from projects where id=%s", (PID,))
def simpan(data, nama="siteplan.dxf"):
    path = f"{PID}/{uuid.uuid4()}.dxf"; d = os.path.join(CFG.local_dir, "raw-survey", path); os.makedirs(os.path.dirname(d), exist_ok=True); open(d, "wb").write(data); return str(one("insert into survey_files(project_id,file_name,format,bucket,storage_path,size_bytes,sha256,stage,peran,uploaded_by) values (%s,%s,'DXF','raw-survey',%s,%s,%s,'raw','desain',%s) returning id", (PID, nama, path, len(data), hashlib.sha256(data).hexdigest(), DP)))
as_(SH); D = str(one("select desain_buka(%s)", (json.dumps({"location_id": str(L), "unsur": "SPL", "divisi": "Masterplanning"}),))); SB = {"penerbit": "Masterplanning", "tgl_terbit": "2026-08-01", "status_terbit": "konstruksi"}
def versi(data, terima=True, n=1):
    sup(); f = simpan(data); as_(DP); r = one("select desain_ajukan(%s)", (json.dumps({"design_id": D, "tahap": "pengembangan", "epsg": EP, "catatan": "Perubahan siteplan", "berkas": [{"file_id": f, "peran": "lampiran"}], "sumber": SB, "ajukan": True}),))["id"]
    if terima: as_(SH); q("select decide('design_version',%s,'approved',null)", (r,))
    return r
def baca(v, peran=None):
    as_(DP); q("select siteplan_baca(%s,%s)", (v, json.dumps(peran) if peran else None)); sup()
    while run_one(CFG, HANDLERS): pass
    as_(DP); return one("select siteplan_hasil(%s)", (v,))
pil = lambda h, f=lambda o: True: json.dumps([{"kode": o["kode"], "jenis": o["jenis"], "nama": o.get("nama"), "geom": o["geom"]} for o in h["petak"] if f(o)]); band = lambda v, p: one("select siteplan_banding(%s,%s)", (v, p)); terap = "select siteplan_terap(%s,%s,%s::uuid[])"
v1 = versi(gambar(), terima=False); r = baca(v1); check("Worker selesai membaca", r["status"] == "done" and r["hasil"]["ringkas"]["kavling"] == 10, r.get("pesan")); h1 = r["hasil"]; g = fails(terap, (v1, pil(h1), [])); check("Belum diterima Section Head: tidak bisa disimpan", "Section Head menerima" in g, g); check("Data blok belum berubah", one("select count(*) from petak_lahan where location_id=%s", (L,)) == 0)
as_(SH); q("select decide('design_version',%s,'approved',null)", (v1,)); as_(DP); r = one(terap, (v1, pil(h1), [])); check("Tersimpan semua", (r["baru"], r["berubah"], r["sama"]) == (12, 0, 0), r); sup(); x = q("select kode,luas_m2,status,sumber_versi from petak_lahan where location_id=%s", (L,)); check("Boundary aktif, bersumber dari versi siteplan", len(x) == 12 and all(y["status"] == "aktif" and str(y["sumber_versi"]) == str(v1) for y in x), x[:2]); check("Luas di peta sama dengan gambar (beda skala UTM di bawah 0,2 persen)", all(abs(float(y["luas_m2"]) / next(o["luas"] for o in h1["petak"] if o["kode"] == y["kode"]) - 1) < .002 for y in x))
as_(DP); r = one(terap, (v1, pil(h1), [])); sup(); check("Disimpan ulang tidak menggandakan", (r["sama"], r["baru"], one("select count(*) from petak_lahan where location_id=%s", (L,))) == (12, 0, 12), r)
print("== siteplan berganti versi"); v2 = versi(gambar(lebar4=8.0)); h2 = baca(v2)["hasil"]; B = band(v2, pil(h2)); ub = [b for b in B["petak"] if b["status"] == "berubah"]; check("Hanya kavling 4 yang berubah bentuk", [b["kode_lama"] for b in ub if b["kode_lama"].startswith("TAMAN")] == ["TAMAN2-4"], ub)
sup(); ID = lambda kd: str(one("select id from petak_lahan where location_id=%s and kode=%s", (L, kd))); lama = ID("TAMAN2-4"); ganti = json.loads(pil(h2, lambda o: o["jenis"] == "kavling")); [o.update(kode="BARU-" + o["kode"][-1]) for o in ganti]; as_(DP); r = one(terap, (v2, json.dumps(ganti), [])); sup(); check("Kode di gambar berganti, riwayat boundary tetap", r["sama"] == 9 and r["berubah"] == 1 and ID("TAMAN2-4") == lama and one("select count(*) from petak_lahan where kode like 'BARU%%'") == 0, r); check("Bentuk kavling 4 mengikuti siteplan baru", abs(float(one("select luas_m2 from petak_lahan where id=%s", (lama,))) - 120) < .5)
v3 = versi(gambar()); h3 = baca(v3)["hasil"]; sup(); q("set session_replication_role = replica"); uk = str(uuid.uuid4()); q("insert into serah_petak(id,ukur_id,petak_id,hasil,status,penerima,no_ba,patok_diperiksa) values (%s,%s,%s,'siap','diterima','Uji','BA-1',true)", (uk, uuid.uuid4(), lama)); q("set session_replication_role = origin"); as_(DP); g = fails(terap, (v3, pil(h3), [])); check("Kavling yang sudah diserahterimakan tidak diubah siteplan", "TAMAN2-4 sudah diserahterimakan" in g, g); g = fails(terap, (v3, pil(h3, lambda o: o["kode"] == "TAMAN2-1"), [lama])); check("Dan tidak bisa dinonaktifkan", "tidak bisa dinonaktifkan" in g, g)
n9 = lambda o: o["jenis"] == "kavling" and o["kode"] not in ("TAMAN2-4", "TAMAN2-9"); B = band(v3, pil(h3, n9)); check("Yang tidak ada lagi dilaporkan", {"TAMAN2-9", "TAMAN2-4"} <= {x["kode"] for x in B["hilang"]}, B["hilang"]); sup(); i9 = ID("TAMAN2-9"); as_(DP); r = one(terap, (v3, pil(h3, n9), [i9])); sup(); check("Dinonaktifkan hanya yang dipilih", r["nonaktif"] == 1 and one("select status from petak_lahan where id=%s", (i9,)) == "nonaktif" and one("select status from petak_lahan where id=%s", (lama,)) == "aktif", r)
ts = json.loads(pil(h3, lambda o: o["kode"] == "TAMAN2-9")); ts[0]["kode"] = "TAMAN2-1"; as_(DP); g = fails(terap, (v3, json.dumps(ts), [])); check("Kode yang dipakai boundary lain ditolak", "sudah dipakai" in g, g); ts += [dict(ts[0])]; g = fails(terap, (v3, json.dumps(ts), [])); check("Kode ganda ditolak", "ganda" in g, g)
print("== data salah dan hak"); v4 = versi(gambar(geser=(-689000, -9309000)), terima=False); r = baca(v4); check("Koordinat lokal ditolak dengan keterangan", r["status"] == "failed" and "koordinat UTM" in r["pesan"], r); as_(DPL); check("Wilayah lain ditolak", "wilayah" in fails("select siteplan_baca(%s)", (v1,))); as_(SV); check("Surveyor ditolak", "hanya untuk" in fails("select siteplan_hasil(%s)", (v1,))); as_(HD); check("Head tidak mengubah boundary", "hanya untuk" in fails(terap, (v1, pil(h1), []))); check("Fungsi dalam tertutup", "permission denied" in fails("select petak_kunci(%s)", (lama,))); sup()
print(f"HASIL {sum(R)}/{len(R)}"); sys.exit(0 if all(R) else 1)
