"""Uji v3.20.0 (paket 4.1): objek dan versi desain. Worker sungguhan membaca LandXML karangan dengan jawaban yang diketahui; hak akses, penguncian, dan satu versi berlaku."""
import hashlib, json, os, sys, threading, uuid
import numpy as np, psycopg
from psycopg.rows import dict_row
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from lgip_worker import civil3d as C  # noqa: E402
from lgip_worker.core import Config, run_one  # noqa: E402
from lgip_worker.jobs import HANDLERS  # noqa: E402
CFG = Config(); SH, DP, SV, HD, EX, DPL = (str(uuid.uuid4()) for _ in range(6)); R = []
def check(n, ok, d=""): R.append(bool(ok)); print(("  LULUS " if ok else "  GAGAL ") + n + (f" — {str(d)[:600]}" if not ok and d != "" else ""), flush=True)
c = psycopg.connect(CFG.db_url, autocommit=True, row_factory=dict_row)
def q(s, a=None): k = c.execute(s, a); return k.fetchall() if k.description else []
def one(s, a=None): r = q(s, a); return list(r[0].values())[0] if r else None
def sup(): c.execute("reset role"); c.execute("select set_config('request.jwt.claim.sub','',false)")
def as_(u): sup(); c.execute("select set_config('request.jwt.claim.sub',%s,false)", (u,)); c.execute("set role authenticated")
def fails(s, a=None):
    try: c.execute(s, a); return ""
    except psycopg.Error as e: return str(e).split("\n")[0]
NM = {SH: ("Uji SH", "team_leader"), DP: ("Uji DP", "data_processor"), SV: ("Uji SV", "surveyor"), HD: ("Uji Head", "head_geodetic"), EX: ("Uji Exec", "executive"), DPL: ("Uji DP lain", "data_processor")}
for u, (n, r) in NM.items(): q("insert into auth.users(id,email,raw_user_meta_data) values (%s,%s,%s)", (u, u[:8] + "@uji", json.dumps({"full_name": n}))); q("update profiles set active=true, role=%s, region_id=%s where id=%s", (r, 3 if u == DPL else 1, u))
q("set lgip.bypass_guard='on'"); KD = ["P991", "P992", "P993"]; L, L2 = [x["id"] for x in q("select id from ref_location where region_id=1 and kind<>'umum' and status='baku' order by code limit 2")]; PER = {u: one("insert into personnel(code,full_name,position,region_id,profile_id) values (%s,%s,%s,%s,%s) returning id", (KD.pop(), NM[u][0], NM[u][1], 3 if u == DPL else 1, u)) for u in (DP, SV, DPL)}
q("delete from location_scope where location_id=%s", (L,)); q("insert into location_scope(location_id,personnel_id,duty) values (%s,%s,'dp')", (L, PER[DP])); PID = one("select location_project(%s)", (L,)); q("select location_project(%s)", (L2,)); EP = one("select utm_epsg from projects where id=%s", (PID,)); DT = one("select kode from ref_datum_tinggi order by kode limit 1"); VT = one("select nama from ref_datum_tinggi where kode=%s", (DT,)); q("set lgip.bypass_guard='off'")
E0, N0 = 690000., 9310000.
def xml(z, w=100., h=100., x0=0., epsg=None, k=10.):
    xs, ys = np.arange(0, w + .1, k), np.arange(0, h + .1, k); f = z if callable(z) else (lambda x, y: z); P = np.array([(E0 + x0 + x, N0 + y, f(x, y)) for y in ys for x in xs]); m = len(xs); T = [t for j in range(len(ys) - 1) for i in range(m - 1) for t in ((j * m + i, j * m + i + 1, (j + 1) * m + i), (j * m + i + 1, (j + 1) * m + i + 1, (j + 1) * m + i))]
    return C.write_landxml(name="FG", xyz=P, tris=np.array(T), epsg=epsg or EP, vdatum=VT, project="UJI")
def simpan(data, nama="fg.xml", fmt="LANDXML", u=DP, peran="desain", pid=None):
    i, path = str(uuid.uuid4()), f"{pid or PID}/{uuid.uuid4()}_{nama}"; d = os.path.join(CFG.local_dir, "raw-survey", path); os.makedirs(os.path.dirname(d), exist_ok=True); open(d, "wb").write(data)
    as_(u); q("insert into survey_files(id,project_id,file_name,format,bucket,storage_path,size_bytes,sha256,stage,peran,crs_horizontal,crs_vertical) values (%s,%s,%s,%s,'raw-survey',%s,%s,%s,'raw',%s,%s,%s)", (i, pid or PID, nama, fmt, path, len(data), hashlib.sha256(data).hexdigest(), peran, f"EPSG:{EP}", VT)); return i
def kerja():
    sup(); n = 0
    while run_one(CFG, HANDLERS): n += 1
    return n
def muatan(D, f=None, **k): return json.dumps({"design_id": D, "tahap": "konsep", "epsg": EP, "datum_tinggi": DT, "acuan_surface_id": EG, "catatan": "Elevasi platform dinaikkan", "param": {"GRD.ELEV": 10}, "berkas": [{"file_id": f, "peran": "surface"}] if f else [], "ajukan": True} | k, default=str)
def ajukan(D, f=None, u=DP, **k): as_(u); return one("select desain_ajukan(%s::jsonb)", (muatan(D, f, **k),))
def tolak(D, f=None, u=DP, **k): as_(u); return fails("select desain_ajukan(%s::jsonb)", (muatan(D, f, **k),))
def V(i): sup(); return q("select * from design_version where id=%s", (i,))[0]
def rinci(D, u=SH): as_(u); return one("select desain_rinci(%s)", (D,))
def putus(i, k="approved", n=None, u=SH): as_(u); return fails("select decide('design_version',%s,%s,%s)", (i, k, n))
def kabar(u, t): sup(); return one("select count(*) from notifications where user_id=%s and kind='desain' and title like %s", (u, t))

# tanah asli yang berlaku: job survey dengan surface EG datar +9,00 m, versi produk 1
sup(); q("set lgip.bypass_guard='on'"); JOB = str(uuid.uuid4()); q("insert into assignments(id,title,category,assigned_to,location_id,project_id,work_date,due_date,status) values (%s,'Topografi uji','lapangan',%s,%s,%s,current_date,current_date,'in_progress')", (JOB, SV, L, PID)); q("set lgip.bypass_guard='off'")
def eg(z, versi, w=100.):
    f = simpan(xml(z, w, w), f"eg{versi}.xml", peran="ukur"); sup(); s = one("insert into surfaces(project_id,name,kind,source_file_ids,file_id,crs_epsg,assignment_id,datum_tinggi,area_2d_m2) values (%s,%s,'EG',%s,%s,%s,%s,%s,10000) returning id", (PID, f"EG v{versi}", [f], f, EP, JOB, DT))
    q("update produk_versi set status='diganti', diganti_pada=now() where project_id=%s and jenis='surface' and status='berlaku'", (PID,)); p = one("insert into produk_versi(project_id,location_id,jenis,rinci,versi,status,assignment_id,bagian) values (%s,%s,'surface','EG',%s,'berlaku',%s,'') returning id", (PID, L, versi, JOB if versi == 1 else JOB2)); q("insert into produk_isi(produk_id,surface_id,nama) values (%s,%s,'EG')", (p, s)); return str(s)
JOB2 = str(uuid.uuid4()); q("set lgip.bypass_guard='on'"); q("insert into assignments(id,title,category,assigned_to,location_id,project_id,work_date,due_date,status) values (%s,'Topografi uji 2','lapangan',%s,%s,%s,current_date,current_date,'in_progress')", (JOB2, SV, L, PID)); q("set lgip.bypass_guard='off'"); EG = eg(9., 1)

print("== Membuka desain")
buka = lambda u, **k: (as_(u), fails("select desain_buka(%s::jsonb)", (json.dumps({"location_id": str(L), "unsur": "GRD", "divisi": "Civil Engineering"} | k),)))[1]
check("Data Processing tidak bisa membuka desain", "wewenang Section Head" in buka(DP)); as_(SH); D = str(one("select desain_buka(%s::jsonb)", (json.dumps({"location_id": str(L), "unsur": "GRD", "divisi": "Civil Engineering"}),))); sup(); d = q("select * from engineering_design where id=%s", (D,))[0]
check("Kode dibuat sistem dan terikat pada blok", d["kode"].endswith("-GRD-01") and str(d["project_id"]) == str(PID) and d["kode"].count("-") >= 3, d["kode"]); check("Desain kembar pada blok, unsur, dan bagian yang sama ditolak", "sudah ada" in buka(SH)); check("Bagian lain di blok yang sama mendapat nomor berikutnya", buka(SH, bagian="Tahap 2") == "" and one("select count(*) from engineering_design where kode like %s", (d["kode"][:-2] + "02",)) == 1)

print("== Versi 1: +10,00 m di atas tanah asli +9,00 m")
f1 = simpan(xml(10.)); r1 = ajukan(D, f1); v1 = r1["id"]; v = V(v1); j = q("select * from processing_jobs where id=%s", (v["job_id"],))[0]
check("Diajukan dan masuk antrean worker tanpa menempel pada job survey", r1["versi"] == 1 and v["periksa"] == "menunggu" and j["kind"] == "civil3d_import" and j["assignment_id"] is None and j["param_masalah"] is None, (v, j)); as_(SH); check("Belum bisa diputuskan sebelum diperiksa", "masih diperiksa" in putus(v1) and one("select count(*) from v_review_queue where entity_type='design_version'") == 0)
kerja(); v = V(v1); x = rinci(D)["versi"][0]
check("Worker selesai: lolos, surface dan volume tercatat", v["periksa"] == "lolos" and v["surface_id"] and v["banding_eg_id"], (v, q("select status,message,log from processing_jobs"))); check("Timbunan terhadap tanah asli 10.000 m3 (±0,5%)", abs(x["volume"]["timbunan_m3"] - 10000) <= 50 and x["volume"]["galian_m3"] == 0, x["volume"])
check("Hasil worker tidak masuk ke job survey dan tidak memenuhi antrean berkas", one("select count(*) from survey_files where assignment_id=%s and metadata ? 'desain'", (JOB,)) == 0 and one("select count(*) from surfaces where job_id=%s and assignment_id is not null", (v["job_id"],)) == 0 and one("select count(*) from surface_comparisons where assignment_id is not null") == 0 and one("select count(*) from v_review_queue where entity_type='survey_file'") == 0 and one("select count(*) from design_file where version_id=%s and peran='hasil'", (v1,)) > 3)
as_(SH); Q = q("select * from v_review_queue where entity_type='design_version'"); K = [y for y in one("select cek_setuju()") if y["t"] == "design_version"]; check("Muncul di antrean persetujuan dengan daftar periksa yang lengkap", len(Q) == 1 and len(K) == 1 and K[0]["siap"] and len(K[0]["cek"]) == 3, K)
check("Data Processing tidak bisa menyetujui", "wewenang Section Head" in putus(v1, u=DP)); as_(SH); b = one("select setujui_banyak(%s::jsonb)", (json.dumps([{"t": "design_version", "id": v1}]),)); check("Setuju sekaligus berlaku untuk desain", b[0]["ok"] and V(v1)["status"] == "berlaku" and kabar(DP, "%v1 berlaku") == 1, b)

print("== Versi 2: +10,50 m")
check("Berkas dan parameter yang sama persis ditolak", "sama persis" in tolak(D, f1)); f2 = simpan(xml(10.5)); check("Catatan perubahan wajib mulai versi 2", "catatan perubahan" in tolak(D, f2, catatan="")); r2 = ajukan(D, f2, param={"GRD.ELEV": 10.5, "GRD.LAHAN": 1}); v2 = r2["id"]; n = kerja(); k = rinci(D)["banding"]
check("Banding dengan versi berlaku dibuat otomatis", r2["versi"] == 2 and n == 2 and len(k) == 1 and k[0]["a"] == v1 and k[0]["b"] == v2 and k[0]["volume"], (n, k)); vo = k[0]["volume"]; check("U1 Timbunan versi 1 ke 2 = 5.000 m3 (±0,5%)", abs(vo["timbunan_m3"] - 5000) <= 25 and vo["galian_m3"] == 0 and abs(vo["berubah_m2"] - 10000) <= 50 and vo["ambang_m"] == .02, vo)
p = {y["kode"]: y for y in k[0]["param"]}; check("Beda parameter: nilai lama, baru, dan selisih", p["GRD.ELEV"]["a"] == 10 and p["GRD.ELEV"]["b"] == 10.5 and p["GRD.ELEV"]["selisih"] == .5 and p["GRD.LAHAN"]["a"] is None, p)
check("Versi ketiga menunggu sampai versi 2 diputuskan", "masih menunggu keputusan" in tolak(D, f2)); putus(v2); check("Versi 1 menjadi diganti, versi 2 berlaku", V(v1)["status"] == "diganti" and str(V(v1)["diganti_oleh"]) == v2 and V(v2)["status"] == "berlaku")

print("== U2 hanya separuh bertumpang tindih")
f3 = simpan(xml(11.5, x0=50.)); v3 = ajukan(D, f3)["id"]; kerja(); k = [y for y in rinci(D)["banding"] if y["b"] == v3][0]; check("Volume hanya di daerah yang sama, sisanya dilaporkan sebagai luas", abs(k["volume"]["timbunan_m3"] - 5000) <= 25 and abs(k["volume"]["luas_m2"] - 5000) <= 25 and abs(k["hanya_a_m2"] - 5000) <= 25 and abs(k["hanya_b_m2"] - 5000) <= 25, k)
check("Dikembalikan wajib beralasan", "wajib diisi" in putus(v3, "returned") and putus(v3, "returned", "Batas platform salah") == "" and V(v3)["status"] == "dikembalikan" and V(v2)["status"] == "berlaku")

print("== U3 penolakan")
fx = simpan(xml(12., epsg=32750 if EP != 32750 else 32748)); v4 = ajukan(D, fx)["id"]; kerja(); v = V(v4); check("LandXML dengan EPSG lain dikembalikan otomatis dengan alasan", v["status"] == "dikembalikan" and v["periksa"] == "gagal" and "EPSG" in v["alasan"] and kabar(DP, "%v4 ditolak") == 1, v); check("EPSG isian berbeda dari blok ditolak saat dikirim", "berbeda dari blok" in tolak(D, f3, epsg=4326))
rs = simpan(b"<LandXML>rusak"); v5 = ajukan(D, rs)["id"]; kerja(); v = V(v5); sup(); check("Berkas rusak: dikembalikan, bukan macet", v["status"] == "dikembalikan" and "tidak bisa dibaca" in v["alasan"], (v, q("select status,message from processing_jobs where id=%s", (v["job_id"],))))
as_(DP); check("Batas parameter ditetapkan Section Head saja", "Section Head" in fails("select desain_param_atur('{\"kode\":\"GRD.LAHAN\"}')")); as_(SH); q("select desain_param_atur('{\"kode\":\"GRD.LAHAN\",\"minimum\":0.5,\"maksimum\":8,\"wajib\":true}')")
check("Parameter wajib kosong dan di luar batas ditolak dengan namanya", "Kemiringan lahan" in tolak(D, f3) and "di atas batas 8" in tolak(D, f3, param={"GRD.LAHAN": 12}) and "di bawah batas 0.5" in tolak(D, f3, param={"GRD.LAHAN": .1}) and "harus berupa angka" in tolak(D, f3, param={"GRD.LAHAN": "lima"}) and "bukan milik unsur" in tolak(D, f3, param={"JLN.LEBAR": 6}))
fd = simpan(b"%PDF", "gambar.pdf", "PDF"); check("Grading tanpa surface atau tanpa acuan ditolak; PDF bukan surface", "surface rencana" in tolak(D, None, berkas=[{"file_id": fd, "peran": "lampiran"}], param={"GRD.LAHAN": 1}) and "tanah asli acuan" in tolak(D, f3, acuan_surface_id=None, param={"GRD.LAHAN": 1}) and "LandXML atau DXF" in tolak(D, fd)); check("Datum tinggi berbeda dari tanah asli ditolak", "Datum tinggi desain berbeda" in tolak(D, f3, datum_tinggi=one("select kode from ref_datum_tinggi where kode<>%s limit 1", (DT,))))
sup(); fl = simpan(xml(1.), pid=one("select project_id from ref_location where id=%s", (L2,)), u=SH); check("Berkas milik proyek lain ditolak", "tidak ditemukan di proyek" in tolak(D, fl, param={"GRD.LAHAN": 1})); sup(); check("Penolakan tidak meninggalkan draf", one("select count(*) from design_version where design_id=%s and status='draf'", (D,)) == 0)

print("== Draf, penguncian, dan akses")
r6 = ajukan(D, f3, ajukan=False, param={}); check("Draf boleh belum lengkap dan bisa disimpan ulang pada nomor yang sama", r6["status"] == "draf" and ajukan(D, f3, ajukan=False, param={"GRD.LAHAN": 2}, tahap="pengembangan")["id"] == r6["id"] and V(r6["id"])["tahap"] == "pengembangan"); r6b = ajukan(D, f3, param={"GRD.LAHAN": 2}); kerja(); sup()
check("U6 Isi versi yang sudah diajukan terkunci, juga untuk server", r6b["id"] == r6["id"] and "tidak bisa diubah" in fails("update design_version set catatan='x' where id=%s", (r6["id"],)) and "tidak bisa diubah" in fails("update design_parameter set nilai=9 where version_id=%s", (r6["id"],)) and "tidak bisa diubah" in fails("delete from design_file where version_id=%s", (r6["id"],)) and "tidak bisa berubah" in fails("update design_version set status='draf' where id=%s", (v1,)))
as_(DP); check("Pengguna tidak bisa menulis langsung ke tabel", all(fails(s) for s in ("insert into engineering_design(kode,project_id,location_id,unsur,nama) select 'x',project_id,location_id,'JLN','x' from engineering_design limit 1", "update design_version set status='berlaku'", "delete from design_version", "update ref_design_param set wajib=true")))
as_(SV); x = [one(f"select count(*) from {t}") for t in ("engineering_design", "design_version", "design_file", "design_parameter", "design_comparison")] + [fails("select desain_daftar()"), fails("select desain_rinci(%s)", (D,))]; check("U5 Surveyor tidak membaca desain", x[:5] == [0] * 5 and all("belum dibuka" in y for y in x[5:]), x)
as_(HD); h = [one("select jsonb_array_length(desain_daftar())"), fails("select desain_tarik(%s,'alasan uji')", (v2,)), tolak(D, f3, u=HD)]; as_(EX); h.append(one("select jsonb_array_length(desain_daftar())")); as_(DPL); h.append(one("select jsonb_array_length(desain_daftar())")); h.append(fails("select desain_rinci(%s)", (D,))); check("Head dan Executive hanya membaca; DP regional lain tidak melihat", h[0] == 2 and h[1] and h[2] and h[3] == 2 and h[4] == 0 and "tidak ditemukan" in h[5], h)
sup(); q("set role anon"); x = fails("select desain_daftar()"); y = fails("select * from design_version"); sup(); check("Tanpa login tidak ada akses", bool(x and y))

print("== U4 dua keputusan bersamaan")
v6 = r6["id"]; H = []
def serentak():
    k = psycopg.connect(CFG.db_url, row_factory=dict_row); k.execute("select set_config('request.jwt.claim.sub',%s,true)", (SH,)); k.execute("set local role authenticated")
    try: k.execute("select decide('design_version',%s,'approved','uji serentak')", (v6,)); k.commit(); H.append("ok")
    except psycopg.Error as e: k.rollback(); H.append(str(e).split("\n")[0])
    k.close()
t = [threading.Thread(target=serentak) for _ in range(3)]; [x.start() for x in t]; [x.join() for x in t]; sup(); check("Satu berhasil, tetap satu versi berlaku", H.count("ok") == 1 and one("select count(*) from design_version where design_id=%s and status='berlaku'", (D,)) == 1 and one("select count(*) from approvals where entity_id=%s", (v6,)) == 1, H)

print("== U7 tanah asli diganti")
EGL = EG; EG = eg(9.2, 2); as_(SH); x = [y for y in one("select desain_daftar()") if y["id"] == D][0]; check("Desain berlaku ditandai perlu ditinjau dan dikabarkan", x["berlaku"]["tinjau"] and kabar(SH, "%perlu ditinjau") >= 1 and kabar(DP, "%perlu ditinjau") >= 1, x); check("Acuan lama tidak bisa dipakai lagi", "EG yang berlaku" in tolak(D, f2, acuan_surface_id=EGL, param={"GRD.LAHAN": 2}))
v7 = ajukan(D, f2, param={"GRD.LAHAN": 2}, u=SH)["id"]; kerja(); as_(SH); K = [y for y in one("select cek_setuju()") if y["id"] == v7][0]; check("Pengajuan sendiri ditandai pada daftar periksa dan riwayat, tidak ikut setuju sekaligus", not K["siap"] and putus(v7, n="Disetujui sendiri selama satu admin") == "" and rinci(D)["versi"][0]["sendiri"], K)
as_(SH); check("Menarik versi wajib beralasan dan tidak menghidupkan versi lama", "Alasan wajib" in fails("select desain_tarik(%s,'x')", (v7,)) and fails("select desain_tarik(%s,'Salah acuan platform')", (v7,)) == "" and V(v7)["status"] == "ditarik" and one("select count(*) from design_version where design_id=%s and status='berlaku'", (D,)) == 0)

print("== Banding pilihan, unsur tanpa surface, dan jalur lama")
as_(DP); i1 = one("select desain_banding(%s,%s)", (v6, v1)); i2 = one("select desain_banding(%s,%s)", (v1, v6)); n = kerja(); sup(); k = q("select * from design_comparison where id=%s", (i1,))[0]; check("Dua versi mana pun bisa dibandingkan, urutannya selalu lama ke baru, tidak dihitung dua kali", i1 == i2 and str(k["versi_a"]) == v1 and n == 1 and k["banding_id"], (n, k))
as_(SH); q("select desain_buka(%s::jsonb)", (json.dumps({"location_id": str(L), "unsur": "JLN"}),)); sup(); J = str(one("select id from engineering_design where unsur='JLN'")); x = ajukan(J, None, acuan_surface_id=None, param={"JLN.KELAS": "Lokal", "JLN.LEBAR": "6"}, berkas=[{"file_id": fd, "peran": "lampiran"}]); check("Jalan tanpa surface diajukan dengan berkas dan parameter", V(x["id"])["periksa"] == "tanpa_surface" and putus(x["id"]) == "" and rinci(J)["versi"][0]["param"] == {"JLN.KELAS": "Lokal", "JLN.LEBAR": 6}, x)
as_(SH); q("select desain_buka(%s::jsonb)", (json.dumps({"id": J, "status": "ditutup"}),)); check("Desain yang ditutup tidak menerima versi", "sudah ditutup" in tolak(J, None))
f9 = simpan(xml(13.)); as_(DP); x = fails("select enqueue_job(%s,'civil3d_import',array[%s]::uuid[],'{\"kind\":\"FG\"}')", (PID, f9)); check("Gerbang wajib job untuk impor biasa tetap berlaku", "terikat ke job" in x, x); sup(); q("update survey_files set assignment_id=%s where id=%s", (JOB, f9)); as_(DP); j9 = one("select enqueue_job(%s,'civil3d_import',array[%s]::uuid[],'{\"kind\":\"FG\"}')", (PID, f9)); kerja(); sup(); check("Impor FG lewat job tetap menempel pada job dan masuk antrean berkas", str(one("select assignment_id from surfaces where job_id=%s", (j9,))) == JOB and one("select count(*) from survey_files where assignment_id=%s and metadata->>'job_id'=%s and not metadata ? 'desain'", (JOB, str(j9))) > 3 and one("select count(*) from v_review_queue where entity_type='survey_file'") > 0)
jauh = simpan(xml(10., x0=900.)); v8 = ajukan(D, jauh, param={"GRD.LAHAN": 2})["id"]; kerja(); v = V(v8); check("Surface yang tidak menyentuh tanah asli ditolak dengan alasan yang jelas", v["status"] == "dikembalikan" and "bertumpang tindih" in v["alasan"], v)
n = sum(R); print(f"HASIL v3.20.0: {n}/{len(R)} uji lulus"); sys.exit(n != len(R))
