"""Uji v3.31.0: kode unsur, nama berkas acuan, jenis data, dan hak pencarian berkas."""
import json, os, sys, uuid
import psycopg
from psycopg.rows import dict_row
D = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(D, ".."))
from lgip_worker.core import Config  # noqa: E402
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
q("delete from location_scope where location_id=%s", (L,)); q("insert into location_scope(location_id,personnel_id,duty) values (%s,%s,'dp')", (L, one("insert into personnel(code,full_name,position,region_id,profile_id) values ('P971','K DP','data_processor',1,%s) returning id", (DP,))))
print("== kode unsur"); K = {x["kode"] for x in q("select kode from ref_design_element")}; GB = {"INR", "DRN", "SWG", "WS", "ELC", "PJU", "TEL", "LP", "CCTV"}
check("Sembilan kode gambar Engineering terdaftar", GB <= K, GB - K); O = {x["kode"]: x["active"] for x in q("select kode,active from ref_job_opsi where grup='object'")}; check("Kode yang sama bisa dipilih untuk job", all(O.get(k) for k in GB | {"PRM", "DPT"}), O); check("IRD ditutup tanpa dihapus, diganti INR", O.get("IRD") is False)
check("Syarat data dan berita acara ada untuk tiap kode", (lambda r: not r)(q("select z from unnest(%s::text[]) z where not exists (select 1 from ref_job_syarat where objek=z and arah='hasil' and wajib) or not exists (select 1 from ref_ba where objek=z)", (list(GB),))), q("select distinct objek from ref_ba"))
print("== nama acuan"); lb = lambda s: one("select lembar_gambar(%s)", (s,)); check("Nomor lembar dari nama gambar", [lb(x) for x in ("ACAD-INR-UJI-DD-005-02.dwg", "ACAD-WS-UJI-DD-001-A-02.dwg", "ACAD-DRN-UJI-DD-015-B.dwg", "grading.xml", "ACAD-SWG-UJI-DD-0051.dwg")] == ["005", "001A", "015B", None, None], [lb(x) for x in ("ACAD-INR-UJI-DD-005-02.dwg", "ACAD-WS-UJI-DD-001-A-02.dwg")])
def berkas(nm, fmt, st="raw", job=None, peran="ukur", meta=None, oleh=None): return str(one("insert into survey_files(project_id,file_name,format,bucket,storage_path,size_bytes,stage,assignment_id,peran,metadata,uploaded_by) values (%s,%s,%s,'processed',%s,1234,%s,%s,%s,%s,%s) returning id", (PID, nm, fmt, f"{PID}/{uuid.uuid4()}", st, job, peran, json.dumps(meta or {}), oleh or SH)))
nm = lambda i: one("select std_name from survey_files where id=%s", (i,)); DG = one("insert into engineering_design(kode,project_id,location_id,unsur,bagian,nama,divisi) values ('SWG-UJI',%s,%s,'SWG','','Sewerage uji','Civil Engineering') returning id", (PID, L)); V = {}; F = {}
for v in (1, 2):
    V[v] = one("insert into design_version(design_id,versi,tahap,status,epsg,pengesah,no_dokumen,tgl_dokumen) values (%s,%s,'siap_bangun','draf',32748,'Eng','SWG-1','2026-08-01') returning id", (DG, v)); F[v] = [berkas("ACAD-SWG-UJI-DD-007.dwg", "DWG"), berkas("surat.pdf", "PDF"), berkas("lain.dxf", "DXF"), berkas("lain2.dxf", "DXF")]
    for i, pr in zip(F[v], ("lampiran", "pengesahan", "lampiran", "lampiran")): q("insert into design_file(version_id,file_id,peran,nama) select %s,id,%s,file_name from survey_files where id=%s", (V[v], pr, i))
    if v == 2: q("update design_version set status='diganti' where id=%s", (V[1],))
    [q("update design_version set status=%s, berlaku_pada=now() where id=%s", (z, V[v])) for z in ("diajukan", "berlaku")]
check("Gambar Engineering bernama standar", nm(F[2][0]) == f"12_{KD}-ENG-SWG-P01-REF-007_v02.dwg", nm(F[2][0])); check("Versi lama tetap bernomor versinya", nm(F[1][0]) == f"12_{KD}-ENG-SWG-P01-REF-007_v01.dwg", nm(F[1][0])); check("Pengesahan dan lampiran berbeda nama", [nm(i) for i in F[2][1:]] == [f"12_{KD}-ENG-SWG-P01-REF-{x}_v02{y}" for x, y in (("SAH", ".pdf"), ("LMP", ".dxf"), ("LMP.2", ".dxf"))], [nm(i) for i in F[2]])
check("Nama asli tidak berubah", one("select file_name from survey_files where id=%s", (F[2][0],)) == "ACAD-SWG-UJI-DD-007.dwg"); check("Dijalankan ulang tidak mengubah apa pun", one("select acuan_namai(%s)", (V[2],)) == 0)
print("== jenis data")
def job(tipe, objek): return str(one("insert into assignments(project_id,location_id,title,assigned_to,work_date,due_date,status,job_approval,category,klas,tipe,objek) values (%s,%s,'Uji jenis',%s,current_date,current_date,'planned','approved','lapangan','ENG',%s,%s) returning id", (PID, L, SV, tipe, objek)))
jn = lambda i: (lambda r: (r["jenis"], r["unsur"]))(q("select jenis,unsur from berkas_kenal() where id=%s", (i,))[0]); J1, J2, J3 = job("SM", "SWG"), job("SO", "INR"), job("SM", "ASB"); check("Kode job memuat unsur gambar", "-ENG-SM-SWG-" in one("select job_code from assignments where id=%s", (J1,)), one("select job_code from assignments where id=%s", (J1,)))
C = [("Data ukur", berkas("a.csv", "CSV", job=J1), ("UKR", "SWG")), ("Gambar hasil ukur", berkas("a.dxf", "DXF", "processed", J1, meta={"kategori": "gambar", "jenis": "Peta Situasi"}), ("GBR", "SWG")), ("Hasil olah", berkas("a_h.csv", "CSV", "processed", J1, meta={"kategori": "data"}), ("OLH", "SWG")), ("Berita acara", berkas("ba.pdf", "PDF", job=J1, peran="berita_acara"), ("BAC", "SWG")),
     ("Titik rencana stakeout", berkas("r.csv", "CSV", job=J2, peran="rencana"), ("STK", "INR")), ("Titik terpasang", berkas("t.csv", "CSV", job=J2), ("STK", "INR")), ("Data ukur untuk as-built tetap data ukur", berkas("u.csv", "CSV", job=J3), ("UKR", None)), ("Gambar as-built", berkas("asb.dxf", "DXF", "processed", J3, meta={"kategori": "gambar", "jenis": "As Built Drawing"}), ("ASB", None)), ("Desain", F[2][0], ("DSN", "SWG")), ("Berkas sistem", berkas("q.zip", "ZIP", "processed", meta={"product": "qfield_package"}), ("LLN", None))]
for n, i, h in C: check(f"{n} dikenali", jn(i) == h, jn(i))
check("Setiap berkas punya tepat satu jenis", one("select count(*)=(select count(*) from survey_files) and count(*)=count(distinct id) and bool_and(jenis in (select kode from ref_jenis_data)) from berkas_kenal()"))
print("== pencarian dan hak"); S = "select berkas_cari(%s)"; cari = lambda **k: one(S, (json.dumps(k),)); as_(SH); A = cari(loc=str(L)); n = lambda X: {x["id"] for x in X["baris"]}
check("Versi lama hanya bila diminta", F[1][0] not in n(A) and F[1][0] in n(cari(loc=str(L), lama=True))); check("Berkas sistem tidak ikut kecuali dipilih", all(x["jenis"] != "LLN" for x in A["baris"]) and C[-1][1] in n(cari(jenis="LLN")) | n(cari(jenis="LLN", lewati=50)))
B = cari(loc=str(L), q="swg 007"); check("Kata kunci boleh terpisah", n(B) == {F[2][0]}, B["baris"]); check("Nama asli ikut dicari dan ditampilkan", cari(q="acad-swg-uji-dd-007", loc=str(L))["baris"][0].get("asli") == "ACAD-SWG-UJI-DD-007.dwg"); E = cari(loc=str(L), jenis="DSN", unsur="SWG"); check("Saringan jenis dan unsur", n(E) == set(F[2]) and E["jumlah"] == 4, E["jumlah"]); check("Jumlah per jenis sama dengan hasil saringannya", all(j["n"] == cari(loc=str(L), jenis=j["kode"])["jumlah"] for j in A["jenis"]))
as_(DP); X = cari(loc=str(L)); check("Data Processing melihat bloknya dan bisa mengunduh", F[2][0] in n(X) and X["unduh"] and X["baris"][0].get("path")); as_(DPL); check("Data Processing wilayah lain tidak melihat blok ini", not n(cari(loc=str(L)))); as_(HD); X = cari(loc=str(L)); check("Head melihat daftar tanpa letak berkas", F[2][0] in n(X) and not any("path" in x or "bucket" in x for x in X["baris"])); as_(SV); check("Surveyor ditolak", "belum dibuka" in fails(S, ("{}",))); check("Fungsi dalam tidak bisa dipanggil langsung", "permission denied" in fails("select * from berkas_kenal()")); sup()
print(f"HASIL {sum(R)}/{len(R)}"); sys.exit(0 if all(R) else 1)
