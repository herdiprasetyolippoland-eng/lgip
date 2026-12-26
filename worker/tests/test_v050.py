"""Uji v0.5.0 — kode titik MPD-SVY-STD-01, kode proyek per blok, Work Order Head, job Section Head, notifikasi (rollback)."""
import os, uuid, sys
import psycopg
from psycopg.rows import dict_row
N=[0,0]
def check(n, ok, d=""): N[0 if ok else 1]+=1; print(("  LULUS " if ok else "  GAGAL ")+n, "" if ok else f"— {d}")
c = psycopg.connect(os.environ["LGIP_DB_URL"], row_factory=dict_row)
def q(s, a=None): k = c.execute(s, a); return k.fetchall() if k.description else []
def one(s, a=None): r = q(s, a); return list(r[0].values())[0] if r else None
def sup(): q("reset role"); q("select set_config('request.jwt.claim.sub','',true)")
def as_user(u): q("reset role"); q("select set_config('request.jwt.claim.sub',%s,true)", (str(u),)); q("set local role authenticated")
def fails(s, a=None):
    q("savepoint s")
    try: q(s, a); q("release savepoint s"); return ""
    except psycopg.Error as e: q("rollback to savepoint s"); return str(e).split("\n")[0]
reg = {r["code"]: r["id"] for r in q("select id,code from regions")}
q("set local lgip.bypass_guard='on'"); q("update profiles set active=false"); q("delete from location_scope")
q("update app_setting set value='false' where key='usulan_job'"); U = {}; P = {}
for k, r in (("sh","team_leader"),("hd","head_geodetic"),("sv","surveyor"),("as","asisten_surveyor"),("dp","data_processor")):
    U[k] = uuid.uuid4(); q("insert into auth.users(id,email) values (%s,%s)", (U[k], k+"@u50.id")); q("update profiles set role=%s,region_id=%s,active=%s,full_name=%s where id=%s", (r, reg["LKC"], k != "hd", "Uji "+k, U[k]))
    q("delete from personnel where profile_id=%s", (U[k],)); P[k] = one("insert into personnel(code,full_name,position,region_id,profile_id) values (%s,%s,%s,%s,%s) returning id", ("P8%d" % len(P), "Uji "+k, r, reg["LKC"], U[k]))
q("set local lgip.bypass_guard='off'"); L = {r["code"]: r["id"] for r in q("select id,code from ref_location")}
# A. kode
check("121 kode MPD-SVY-STD-01 + awalan ab-", one("select count(*) from survey_code_dictionary where active and standard='MPD-SVY-STD-01'") == 121)
pc = lambda t: q("select * from parse_point_code(%s)", (t,))[0]
for t, w in (("swg","msw"),("PHB","pnl"),("pju","lpj"),("base a","sgr"),("base ha=1.8","base"),("SA1 b","sa"),("ab-sb1 b","ab-sb"),("jl","jl")): check(f"{t} → {w}", pc(t)["code"] == w and pc(t)["known"], pc(t))
check("Kode di luar standar tidak ditebak", not pc("zzq")["known"] and not pc("QW 3")["known"] and not pc("x5y")["known"])
# D. proyek
check("Tidak ada lagi proyek RUTIN", one("select count(*) from projects where code like '%%RUTIN%%'") == 0)
sup(); 
def job(obj, loc, to="sv", **k):
    i = uuid.uuid4(); d = dict(id=i, title=obj, object_name=obj, job_type="topografi", assigned_to=U[to], location_id=loc, target_area_ha=2, work_date="2026-12-23", due_date="2026-12-30", team_member_ids=[U["as"]] if to == "sv" else []); d.update(k)
    return f"insert into assignments({','.join(d)}) values ({','.join(['%s']*len(d))})", list(d.values()), i
as_user(U["sv"]); s, a, _ = job("X", L["CRESTWD"]); check("Surveyor tidak bisa menerbitkan job", fails(s, a) != "")
check("Usulan job mati secara bawaan", "Section Head" in fails("select propose_job(p_id=>%s,p_project=>(select id from projects where code='LKC-LINTAS'),p_title=>'a',p_object=>'a',p_job_type=>'topografi',p_reason=>'uji')", (uuid.uuid4(),)))
as_user(U["dp"]); check("Data Processing tidak bisa menerbitkan job", fails(s, a) != "")
as_user(U["sh"]); s, a, j1 = job("Lahan utara", L["CRESTWD"]); m = fails(s, a); check("Section Head menerbitkan job lapangan tanpa memilih proyek", m == "", m)
r = q("select a.job_code, p.code, p.utm_epsg from assignments a join projects p on p.id=a.project_id where a.id=%s", (j1,)); check("Kode proyek dibentuk dari blok", r and r[0]["code"] == "LKC-CRESTWD", r); print("     ", r)
s, a, j2 = job("Batas manado", L["HVMANADO"]); m = fails(s, a); r = q("select p.code, p.utm_epsg, p.crs_horizontal from assignments a join projects p on p.id=a.project_id where a.id=%s", (j2,)); check("Zona UTM mengikuti blok (Manado 51N)", r and r[0]["utm_epsg"] == 32651, (m, r))
sup(); check("Notifikasi job ke Surveyor dan Asisten", {x["user_id"] for x in q("select user_id from notifications where assignment_id=%s and kind='job_baru'", (j1,))} == {U["sv"], U["as"]})
as_user(U["as"]); check("Asisten membaca notifikasinya saja", one("select count(*) from notifications") == 2 and one("select count(distinct user_id) from notifications") == 1); q("update notifications set read_at=now()"); check("Notifikasi ditandai dibaca", one("select count(*) from notifications where read_at is null") == 0)
# pindah blok: kiriman ikut (sejak v0.8.0 job diterima dulu sebelum data dikirim)
as_user(U["sv"]); q("select accept_job(%s)", (j1,)); h = uuid.uuid4(); m = fails("insert into data_handovers(id,client_id,project_id,assignment_id,from_user,to_user) select %s,%s,project_id,id,%s,%s from assignments where id=%s", (h, h, U["sv"], U["dp"], j1)); check("Kirim data", m == "", m)
sup(); pid = one("select project_id from assignments where id=%s", (j1,)); f = one("insert into survey_files(project_id,file_name,format,storage_path,crs_horizontal,crs_vertical,stage,assignment_id) values (%s,'a.csv','CSV','x','SRGI2013 / UTM 48S','INAGeoid2020','raw',%s) returning id", (pid, j1))
pts = [("1","bm nm=BM-01",None),("2","sa1 b",None),("3","sa1",None),("4","sa1 e",None),("5","SWG",None),("6","zzq",None),("7","xx ket=miring",None),("8","bl1",None),("9","bl1",None),("10","ab-sb1 b","ab-sb"),("11","cp",None),("12","base a","base")]
for i, (n, d, k) in enumerate(pts): q("insert into survey_points(file_id,project_id,point_no,easting,northing,elevation,code,description,geom) values (%s,%s,%s,%s,%s,10,%s,%s,st_setsrid(st_makepoint(106.6+%s*0.0001,-6.2),4326))", (f, pid, n, 670000+i*10, 9300000, k if k else d.split()[0], d, i))
got = [x["code"] for x in q("select code from survey_points where file_id=%s order by id", (f,))]; check("Kode titik terbaca saat masuk", got == ["bm","sa","sa","sa","msw","zzq","xx","bl","bl","ab-sb","cp","sgr"], got)
as_user(U["dp"]); run = one("select run_qaqc(%s)", (f,)); I = q("select rule_code, message from qaqc_issues where run_id=%s", (run if not isinstance(run, dict) else run["id"],)); G = lambda k: [x["message"] for x in I if x["rule_code"] == k]
check("QA/QC: hanya zzq di luar standar", len(G("Q06_UNKNOWN_CODE")) == 1 and "zzq" in G("Q06_UNKNOWN_CODE")[0], G("Q06_UNKNOWN_CODE")); check("QA/QC: garis bl1 tanpa kontrol", any("bl1" in x for x in G("Q14_LINE_CONTROL")) and not any("sa1" in x for x in G("Q14_LINE_CONTROL")), G("Q14_LINE_CONTROL")); check("QA/QC: cp tanpa nama", len(G("Q15_ATTR_MISSING")) == 1, G("Q15_ATTR_MISSING")); check("QA/QC: BM dikenali", not G("Q11_BM_MISSING"))
as_user(U["sh"]); m = fails("update assignments set location_id=%s where id=%s", (L["CCREST"], j1)); np_ = one("select project_id from assignments where id=%s", (j1,)); sup(); check("Pindah blok: kiriman, berkas & titik ikut", m == "" and np_ != pid and one("select project_id from data_handovers where id=%s", (h,)) == np_ and one("select project_id from survey_files where id=%s", (f,)) == np_ and one("select count(*) from survey_points where file_id=%s and project_id=%s", (f, np_)) == 12, m)
# E. work order
wo = "insert into work_orders(title,description,requesting_division,requester_name,reference_no,location_id,due_date) values ('Permintaan uji','uraian',%s,'Budi',%s,%s,'2026-12-30') returning id"
as_user(U["dp"]); check("Data Processing tidak bisa membuat Work Order", fails(wo, ("LAC","WA",L["CRESTWD"])) != "")
as_user(U["sh"]); check("Section Head mencatat WO selama akun Head belum ada", fails(wo, ("LAC","WA",L["CRESTWD"])) == "")
sup(); q("set local lgip.bypass_guard='on'"); q("update profiles set active=true where id=%s", (U["hd"],)); q("set local lgip.bypass_guard='off'")
as_user(U["sh"]); check("Setelah Head aktif: Section Head tetap boleh mencatat WO (sejak v1.0.0)", fails(wo, ("LAC","WA",L["CRESTWD"])) == "")
as_user(U["hd"]); w = one(wo, ("Divisi Baru","email",L["CRESTWD"])); r = q("select source, region_id, location_text from work_orders where id=%s", (w,))[0]; check("WO: sumber Masterplanning, regional & proyek dari blok", r["source"] == "masterplanning" and r["region_id"] == reg["LKC"] and r["location_text"] == "Crestwood", r); check("Divisi baru tersimpan", one("select count(*) from ref_division where name='Divisi Baru'") == 1)
s, a, _ = job("H", L["CRESTWD"]); check("Head tidak menerbitkan job", fails(s, a) != "")
n = one("select location_new(%s::smallint,'Kawasan Uji Baru')", (reg["LKC"],)); check("Muat blok baru", n is not None)
sup(); check("Section Head diberi tahu WO baru", one("select count(*) from notifications where user_id=%s and kind='wo_baru'", (U["sh"],)) == 1)
as_user(U["sh"]); s, a, j3 = job("Studio", L["CRESTWD"], to="dp", job_type=one("select key from ref_job_type where category='studio' order by sort limit 1"), target_area_ha=None, work_order_id=w); m = fails(s, a); check("Job studio untuk Data Processing", m == "", m)
s, a, j4 = job("Usulan", n); m = fails(s, a); check("Blok usulan masuk proyek lintas blok", m == "" and one("select p.code from assignments a join projects p on p.id=a.project_id where a.id=%s", (j4,)) == "LKC-LINTAS", m)
sup(); check("Anonim tertutup", not q("select 1 from pg_proc p where pronamespace='public'::regnamespace and proname in ('location_new','parse_point_code','notify_users','location_project','wo_can_create') and has_function_privilege('anon',p.oid,'execute')"))
c.rollback(); print("HASIL v0.5.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
