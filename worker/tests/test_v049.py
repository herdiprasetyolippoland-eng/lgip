"""Uji v0.4.9 — wilayah kerja, SOW, akses per peran, pemakaian instrumen (rollback)."""
import json, os, uuid
import psycopg
from psycopg.rows import dict_row
N=[0,0]
def check(n, ok, d=""): N[0 if ok else 1]+=1; print(("  LULUS " if ok else "  GAGAL ")+n, "" if ok else f"— {d}")
c = psycopg.connect(os.environ["LGIP_DB_URL"], row_factory=dict_row)
if c.execute("select to_regclass('app_setting') t").fetchone(): c.execute("update app_setting set value='true' where key='usulan_job'")  # uji alur usulan (v0.5.0: bawaan mati)
def q(s, a=None): k = c.execute(s, a); return k.fetchall() if k.description else []
def sup(): q("reset role"); q("select set_config('request.jwt.claim.sub','',true)")
def as_user(u): q("reset role"); q("select set_config('request.jwt.claim.sub',%s,true)", (str(u),)); q("set local role authenticated")
def fails(s, a=None):
    q("savepoint s")
    try: q(s, a); q("release savepoint s"); return ""
    except psycopg.Error as e: q("rollback to savepoint s"); return str(e).split("\n")[0]
reg = {r["code"]: r["id"] for r in q("select id,code from regions")}; pr = q("select id from projects where code='LKC-LINTAS'")[0]["id"]
q("set local lgip.bypass_guard='on'"); q("update profiles set active=false"); q("delete from location_scope")
U = {}; P = {}
for k, r in (("sh","team_leader"),("sv","surveyor"),("sv2","surveyor"),("as","asisten_surveyor"),("dp","data_processor"),("dp2","data_processor")):
    U[k] = uuid.uuid4(); q("insert into auth.users(id,email) values (%s,%s)", (U[k], k+"@uji.id")); q("update profiles set role=%s,region_id=%s,active=true,full_name=%s where id=%s", (r, reg["LKC"], "Uji "+k, U[k]))
    q("delete from personnel where profile_id=%s", (U[k],)); P[k] = q("insert into personnel(code,full_name,position,region_id,profile_id) values (%s,%s,%s,%s,%s) returning id", ("P94%d" % len(P), "Uji "+k, r, reg["LKC"], U[k]))[0]["id"]
q("set local lgip.bypass_guard='off'")
L = {r["code"]: r["id"] for r in q("select id,code from ref_location")}
sc = lambda: q("select my_scope() s")[0]["s"]
def job(obj, lok, jt="topografi"): return "select propose_job(p_id=>%s,p_project=>%s,p_title=>%s,p_object=>%s,p_job_type=>%s,p_reason=>'uji',p_location=>%s)", (uuid.uuid4(), pr, obj, obj, jt, lok)
as_user(U["sv"]); s = sc(); check("Belum dibagi: tampil blok tim sendiri saja", not s["dibagi"] and len(s["blok"]) == q("select count(*) n from ref_location where region_id=%s and status='baku' and kind<>'umum'", (reg["LKC"],))[0]["n"])
check("Surveyor tidak bisa membagi wilayah", "Section Head" in fails("select set_scope(%s,'pic',%s)", (L["CRESTWD"], [P["sv"]])))
fails("insert into location_scope(location_id,personnel_id,duty) values (%s,%s,'pic')", (L["CCREST"], P["sv"])); check("Tulis langsung ditolak", not q("select 1 from location_scope"))
as_user(U["sh"]); check("Section Head melihat semua blok baku", len(sc()["blok"]) == q("select count(*) n from ref_location where status='baku' and kind<>'umum'")[0]["n"], len(sc()["blok"]))
q("select set_scope(%s,'pic',%s)", (L["CRESTWD"], [P["sv"]])); q("select set_scope(%s,'dp',%s)", (L["CRESTWD"], [P["dp2"]])); q("select set_scope(%s,'pic',%s)", (L["HWBPWK"], [P["sv"]]))
check("Peran salah ditolak", "tidak sesuai" in fails("select set_scope(%s,'pic',%s)", (L["CCREST"], [P["dp"]])))
q("update personnel set sow_codes='{05,11}' where id=%s", (P["sv"],))
as_user(U["sv"]); s = sc(); check("Setelah dibagi: hanya blok miliknya, termasuk lintas tim", sorted(b["code"] for b in s["blok"]) == ["CRESTWD","HWBPWK"], s); check("SOW terbatas", s["sow"] == ["05","11"])
check("Job di blok sendiri diterima", fails(*job("A","Crestwood")) == ""); m = fails(*job("B","Cendana Crest")); check("Job di blok lain ditolak", "luar wilayah" in m, m)
m = fails(*job("C","Crestwood","batas")); check("SOW di luar tugas ditolak", "SOW 06" in m, m)
check("Blok lintas tim dikenali, tidak jadi duplikat", fails(*job("D","HWB Purwakarta")) == "" and q("select count(*) n from ref_location where name='HWB Purwakarta'")[0]["n"] == 1)
check("Lokasi baru tetap bisa diusulkan", fails(*job("E","Lahan baru X")) == "")
a = q("select id from assignments where object_name='A'")[0]["id"]; h = uuid.uuid4(); q("insert into data_handovers(id,client_id,project_id,assignment_id,from_user) values (%s,%s,%s,%s,%s)", (h, h, pr, a, U["sv"]))
sup(); check("Data terkirim ke Data Processing pemegang blok", q("select to_user from data_handovers where id=%s", (h,))[0]["to_user"] == U["dp2"])
as_user(U["sh"]); r = q("select import_scope(%s,%s) r", (json.dumps([{"kode":"ccrest","pic":["Uji sv2"],"dp":["uji dp"],"asisten":["Uji as"]}]), json.dumps([{"nama":"Uji sv2","sow":["05","11","14"]}])))[0]["r"]; check("Impor Excel", r == {"blok":1,"personel":1}, r)
check("Impor salah nama dibatalkan dengan pesan jelas", "tidak ada di daftar" in fails("select import_scope(%s)", (json.dumps([{"kode":"CCREST","pic":["Siapa"]}]),)))
u = q("select id from ref_location where name='Lahan baru X'")[0]["id"]; check("Gabung lokasi usulan", q("select merge_location(%s,%s) n", (u, L["CCREST"]))[0]["n"] == 1)
as_user(U["as"]); check("Asisten hanya melihat bloknya", [b["code"] for b in sc()["blok"]] == ["CCREST"])
# instrumen
sup(); e = q("select id from equipment where region_id=%s and equipment_usable(id) limit 1", (reg["LKC"],)); e = e[0]["id"] if e else q("insert into equipment(code,kind,region_id,condition,calibration_required) values ('INS-LKC-XX-01','GNSS',%s,'baik',false) returning id", (reg["LKC"],))[0]["id"]
e2 = q("select id from equipment where region_id=%s limit 1", (reg["CKR"],))
as_user(U["dp"]); check("DP mencatat alat keluar", fails("select equipment_out(%s,%s,%s)", (e, P["sv"], a)) == ""); check("Alat tidak bisa dobel", "masih dipakai" in fails("select equipment_out(%s,%s)", (e, P["sv2"])))
if e2: check("DP tidak mengatur alat tim lain", "bukan tanggung jawab" in fails("select equipment_out(%s,%s)", (e2[0]["id"], P["sv"])))
check("Rusak wajib alasan", "Jelaskan" in fails("select equipment_in(%s,'rusak')", (e,))); q("select equipment_in(%s,'perlu_servis','tribrach longgar')", (e,)); check("Status alat ikut berubah", q("select status from equipment where id=%s", (e,))[0]["status"] == "maintenance")
# akses DP
q("reset role"); q("insert into alerts(rule_code,severity,dedup_key,region_id,title) values ('A17_CHANGE_PENDING','info','u1',%s,'x'),('A04_QAQC_FAIL','critical','u2',%s,'y')", (reg["LKC"], reg["LKC"]))
as_user(U["dp"]); check("DP: hanya peringatan teknis", [x["dedup_key"] for x in q("select dedup_key from alerts where dedup_key in ('u1','u2')")] == ["u2"])
check("DP: data kinerja kosong", all(q(f"select count(*) n from {v}")[0]["n"] == 0 for v in ("v_kpi_person_month","v_productivity_30d","v_team_productivity_30d","v_approval_latency")))
check("DP tidak bisa mengubah lokasi baku", "" != fails("insert into ref_location(region_id,code,name) values (%s,'ZZZ','z')", (reg["LKC"],)))
as_user(U["sh"]); check("Section Head tetap melihat kinerja", q("select count(*) n from v_productivity_30d")[0]["n"] > 0)
sup(); check("Anonim tertutup", not q("select 1 from pg_proc p where pronamespace='public'::regnamespace and proname in ('my_scope','set_scope','import_scope','equipment_out') and has_function_privilege('anon',p.oid,'execute')"))
c.rollback(); print(N)
