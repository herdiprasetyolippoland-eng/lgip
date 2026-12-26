"""Uji v0.4.6 — penanggung jawab instrumen = Data Processing regional (rollback)."""
import os, uuid
import psycopg
from psycopg.rows import dict_row
R = []
def check(n, ok, d=""): R.append(bool(ok)); print(("  LULUS " if ok else "  GAGAL ") + n, "" if ok else f"— {d}")
c = psycopg.connect(os.environ["LGIP_DB_URL"], row_factory=dict_row)
if c.execute("select to_regclass('app_setting') t").fetchone(): c.execute("update app_setting set value='true' where key='usulan_job'")  # uji alur usulan (v0.5.0: bawaan mati)
def q(s, a=None): k = c.execute(s, a); return k.fetchall() if k.description else []
reg = {r["code"]: r["id"] for r in q("select id,code from regions")}
dp = {r["region_id"]: r["id"] for r in q("select id,region_id from personnel where position='data_processor' and active")}
check("Semua instrumen dipegang Data Processing regionalnya", not q("select 1 from equipment e join personnel p on p.id=holder_personnel_id where e.status<>'retired' and (p.position<>'data_processor' or p.region_id<>e.region_id)"))
sv = q("select id from personnel where position='surveyor' limit 1")[0]["id"]
u = uuid.uuid4(); q("set local lgip.bypass_guard='on'"); q("insert into auth.users(id,email) values (%s,'u@uji.id')", (u,)); q("update profiles set role='team_leader',active=true,region_id=%s where id=%s", (reg["LKC"], u)); q("set local lgip.bypass_guard='off'")
lic = q("select id,holder_personnel_id h from software_licenses order by code"); 
q("select set_config('request.jwt.claim.sub',%s,true)", (str(u),)); q("set local role authenticated")
q("insert into equipment(code,kind,region_id,condition,status) values ('INS-CKR-UJI-01','WATERPASS',%s,'baik','available')", (reg["CKR"],))
g = lambda: q("select * from equipment where code='INS-CKR-UJI-01'")[0]
check("Alat baru tanpa pemegang → Data Processing tim", g()["holder_personnel_id"] == dp[reg["CKR"]])
q("update equipment set holder_personnel_id=%s where code='INS-CKR-UJI-01'", (sv,)); check("Surveyor sebagai pemegang dikembalikan ke Data Processing", g()["holder_personnel_id"] == dp[reg["CKR"]])
q("select transfer_equipment(%s::uuid[],%s::smallint,null,'BA uji')", ([str(g()["id"])], reg["GMTD"]))
t = q("select * from equipment_transfers where equipment_id=%s", (g()["id"],))
check("Pindah tim → penanggung jawab ikut pindah & tercatat", g()["holder_personnel_id"] == dp[reg["GMTD"]] and t[0]["to_holder"] == dp[reg["GMTD"]], t)
q("reset role"); check("Lisensi software tidak terpengaruh", q("select id,holder_personnel_id h from software_licenses order by code") == lic)
c.rollback(); print(f"HASIL v0.4.6: {sum(R)}/{len(R)} uji lulus"); raise SystemExit(not all(R))
