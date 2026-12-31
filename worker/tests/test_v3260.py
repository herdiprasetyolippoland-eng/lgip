"""Uji v3.26.0: nilai sintetis selalu bertanda, hasilnya paling tinggi bersyarat, dan tandanya lepas hanya oleh nilai asli."""
import json, os, subprocess, sys, uuid
import psycopg
from psycopg.rows import dict_row
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from lgip_worker.core import Config  # noqa: E402
AK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."); CFG = Config(); R = []
def check(n, ok, d=""): R.append(bool(ok)); print(("  LULUS " if ok else "  GAGAL ") + n + (f" — {str(d)[:700]}" if not ok and d != "" else ""), flush=True)
c = psycopg.connect(CFG.db_url, autocommit=True, row_factory=dict_row)
def q(s, a=None): k = c.execute(s, a); return k.fetchall() if k.description else []
def one(s, a=None): r = q(s, a); return list(r[0].values())[0] if r else None
def sup(): q("reset role"); q("select set_config('request.jwt.claim.sub','',false)"); q("set lgip.bypass_guard='on'")
def as_(u): sup(); q("set lgip.bypass_guard='off'"); q("select set_config('request.jwt.claim.sub',%s,false)", (u,)); q("set role authenticated")
def fails(s, a=None):
    try: q(s, a); return ""
    except psycopg.Error as e: return str(e).split("\n")[0]
def jalan(f): r = subprocess.run(["psql", CFG.db_url, "-X", "-q", "-v", "ON_ERROR_STOP=1", "-f", os.path.join(AK, "supabase", f)], capture_output=True, text=True); return r.returncode == 0 or r.stderr[-500:]
SH, DP = str(uuid.uuid4()), str(uuid.uuid4())
for u, n, r in ((SH, "Uji SH", "team_leader"), (DP, "Uji DP", "data_processor")): q("insert into auth.users(id,email,raw_user_meta_data) values (%s,%s,%s)", (u, u[:8] + "@uji", json.dumps({"full_name": n}))); q("update profiles set active=true, role=%s, region_id=1 where id=%s", (r, u))
sup(); L = one("select id from ref_location where region_id=1 and kind<>'umum' and status='baku' and coalesce(utm_epsg,32748)=32748 order by code limit 1"); PID = one("select location_project(%s)", (L,)); q("update ref_location set lat=null, lon=null where id=%s", (L,)); q("update projects set boundary=null where id=%s", (PID,))
PE = one("select id from personnel where profile_id=%s", (DP,)) or one("insert into personnel(code,full_name,position,region_id,profile_id) values ('P926','Uji DP','data_processor',1,%s) returning id", (DP,)); q("insert into location_scope(location_id,personnel_id,duty) values (%s,%s,'dp') on conflict do nothing", (L, PE))
E, N, Z = 680000., 9310000., 25.
def alat(kode, cert, src, sampai="current_date+200", dari="current_date-100"):
    i = one("insert into equipment(code,kind,region_id,status,condition,calibration_required) values (%s,'GNSS',1,'available','baik',true) returning id", (kode,)); q(f"insert into equipment_calibrations(equipment_id,calibrated_on,valid_until,certificate_no,data_source) values (%s,{dari},{sampai},%s,%s)", (i, cert, src)); return i
ASLI, SINT = alat("UJI-ASLI", "KAN-001", "Input portal"), alat("UJI-SINT", "SINT/KAL/1", "Sintetis")
as_(SH); q("select set_izin_koordinat(true,'Surat uji 1')"); sup()
def bm(nama, sint, datum="INAGEOID2020_V1", sd=2.): return one("insert into titik_kontrol(region_id,nama,jenis,e,n,z,epsg,datum_tinggi,sd_h_cm,sd_v_cm,sintetis) values (1,%s,'bm',%s,%s,%s,32748,%s,%s,%s,%s) returning id", (nama, E, N, Z, datum, sd, sd, sint))
SEMUA = ["datum_tinggi", "sd_h_cm", "sd_v_cm"]; BA, BS, BK = bm("UJIBM1", []), bm("UJIBM2", SEMUA), bm("UJIBM3", [], None, None)
def berkas(al, nama_bm, dz=0., dh=0.):
    sup(); f = str(uuid.uuid4()); q("insert into survey_files(id,project_id,file_name,format,bucket,storage_path,size_bytes,stage,equipment_id,equipment_ids,survey_date,crs_horizontal,crs_vertical,instrument,column_order) values (%s,%s,'u.csv','CSV','raw-survey',%s,10,'raw',%s,%s,current_date,'UTM 48S','INAGeoid2020 v1','x','PENZD')", (f, PID, f, al, [al]))
    for i in range(40): q("insert into survey_points(project_id,file_id,stage,point_no,easting,northing,elevation,code,description) values (%s,%s,'raw',%s,%s,%s,%s,'x','tanah')", (PID, f, str(i + 1), E + 5 + 5 * (i % 8), N + 5 + 5 * (i // 8), Z + .01 * i))
    q("insert into survey_points(project_id,file_id,stage,point_no,easting,northing,elevation,code,description,attrs) values (%s,%s,'raw',%s,%s,%s,%s,'bm','bm','{\"nm\":\"x\"}')", (PID, f, nama_bm, E + dh, N, Z + dz)); as_(DP); r = one("select run_qaqc(%s)", (f,)); sup()
    return one("select result::text from qaqc_runs where id=%s", (r,)), {x["rule_code"]: (x["severity"], x["message"]) for x in q("select rule_code, severity::text severity, message from qaqc_issues where run_id=%s", (r,))}
r, m = berkas(ASLI, "UJIBM1"); check("Alat dan titik kontrol asli: lolos penuh", r == "pass" and "Q18_SINTETIS" not in m, (r, m))
r, m = berkas(SINT, "UJIBM1"); check("Sertifikat sintetis: bersyarat, alatnya disebut", r == "conditional" and "UJI-SINT" in m["Q18_SINTETIS"][1], (r, m))
r, m = berkas(ASLI, "UJIBM2"); check("Titik kontrol sintetis: bersyarat, titiknya disebut", r == "conditional" and "UJIBM2" in m["Q18_SINTETIS"][1], (r, m))
r, m = berkas(ASLI, "UJIBM1", dz=.5); check("Elevasi beda 50 cm terhadap BM asli: kritis", m["Q17_BM_DIFF"][0] == "critical", m)
r, m = berkas(ASLI, "UJIBM2", dz=.5); check("Elevasi beda 50 cm terhadap BM berdatum sintetis: peringatan, sebabnya ditulis", m["Q17_BM_DIFF"][0] == "warning" and "belum pasti" in m["Q17_BM_DIFF"][1], m)
r, m = berkas(ASLI, "UJIBM3", dz=.5); check("Datum tinggi kosong: aturan lama tetap, sama dengan HP", m["Q17_BM_DIFF"][0] == "critical", m)
r, m = berkas(ASLI, "UJIBM2", dh=.5); check("Horizontal beda 50 cm tetap kritis", m["Q17_BM_DIFF"][0] == "critical", m)
q("insert into equipment_calibrations(equipment_id,calibrated_on,valid_until,certificate_no,data_source) values (%s,current_date-10,current_date+300,'KAN-002','Input portal')", (SINT,)); r, m = berkas(SINT, "UJIBM1"); check("Sertifikat asli yang berlaku lebih lama menggantikan yang sintetis", r == "pass", (r, m))
X = alat("UJI-LEWAT", "SINT/KAL/2", "Sintetis", "current_date-5"); r, m = berkas(X, "UJIBM1"); check("Alat yang kalibrasinya lewat tetap gagal", r == "fail" and "Q12_INSTRUMENT_CAL" in m, (r, m))
s = lambda i: one("select sintetis from titik_kontrol where id=%s", (i,))
P = lambda **k: json.dumps([{"id": str(BS), "region_id": 1, "nama": "UJIBM2", "jenis": "bm", "e": E, "n": N, "z": Z, "epsg": 32748, "datum_tinggi": "INAGEOID2020_V1", "sd_h_cm": 2, "sd_v_cm": 2, "orde": "", **k}])
as_(SH); q("select simpan_titik(%s::jsonb)", (P(ket="patok beton"),)); sup(); check("Mengubah keterangan saja: tanda tetap", s(BS) == SEMUA, s(BS))
as_(SH); q("select simpan_titik(%s::jsonb)", (P(sd_h_cm=0.8),)); sup(); check("Ketelitian horizontal diganti: hanya tandanya yang lepas", s(BS) == ["datum_tinggi", "sd_v_cm"], s(BS))
as_(DP); check("Data Processing tidak bisa menyatakan asli", "Section Head" in fails("select titik_asli(%s)", (BS,))); check("Tanda tidak bisa diubah langsung dari aplikasi", "permission denied" in fails("update titik_kontrol set sintetis='{}'")); check("Fungsi bantu tertutup", "permission denied" in fails("select * from kalibrasi_acuan(%s,current_date)", (SINT,)))
as_(SH); check("Titik kosong tidak bisa dinyatakan asli", "Isi datum" in fails("select titik_asli(%s)", (BK,))); q("select titik_asli(%s)", (BS,)); sup(); check("Section Head menyatakan asli: tanda lepas", s(BS) == [], s(BS)); r, m = berkas(ASLI, "UJIBM2"); check("Sesudah itu lolos penuh", r == "pass", (r, m))
check("Perubahan tanda tercatat di jejak audit", one("select count(*) from audit_log where table_name='titik_kontrol' and row_id=%s and old_data->'sintetis' <> new_data->'sintetis'", (str(BS),)) >= 2)
check("Nama kolom lain ditolak sebagai tanda", "check constraint" in fails("update titik_kontrol set sintetis='{e}' where id=%s", (BS,))); check("Satu alat tetap tidak bisa keluar dua kali", one("select count(*) from pg_indexes where tablename='equipment_usage' and indexdef like '%%UNIQUE%%in_at IS NULL%%'") == 1)
q("update titik_kontrol set sintetis=%s where id=%s", (SEMUA, BS)); r = jalan("pembatal/batal_93.sql"); check("Pembatal: nilai sintetis dikosongkan, nilai asli tetap", r is True and one("select datum_tinggi from titik_kontrol where id=%s", (BS,)) is None and one("select datum_tinggi from titik_kontrol where id=%s", (BA,)) is not None, r); check("Skrip bisa dipasang lagi", jalan("93_v3260.sql") is True)
print(f"HASIL v3.26.0: {sum(R)}/{len(R)} uji lulus"); sys.exit(0 if all(R) else 1)
