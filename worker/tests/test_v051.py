"""Uji v0.5.1 — Data Processing hanya melihat wilayah kerjanya; Section Head melihat semua (rollback)."""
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
q("set local lgip.bypass_guard='on'"); q("update profiles set active=false"); q("delete from location_scope"); U = {}; P = {}
for k, r, g in (("sh","team_leader","LKC"),("dpk1","data_processor","LKC"),("khafidin","data_processor","CKR"),("andreas","data_processor","GMTD"),("dpk2","data_processor","LKC"),("svk","surveyor","LKC"),("svc","surveyor","CKR")):
    U[k] = uuid.uuid4(); q("insert into auth.users(id,email) values (%s,%s)", (U[k], k+"@u51.id")); q("update profiles set role=%s,region_id=%s,active=true,full_name=%s where id=%s", (r, reg[g], "Uji "+k, U[k]))
    q("delete from personnel where profile_id=%s", (U[k],)); P[k] = one("insert into personnel(code,full_name,position,region_id,profile_id) values (%s,%s,%s,%s,%s) returning id", ("P7%d" % len(P), "Uji "+k, r, reg[g], U[k]))
q("set local lgip.bypass_guard='off'"); L = {r["code"]: r["id"] for r in q("select id,code from ref_location")}
G = one("select code from ref_location where region_id=%s and kind<>'umum' order by sort limit 1", (reg["GMTD"],))
for b, k in (("CRESTWD","dpk1"),("CCREST","dpk2"),("SICC","khafidin"),("HWBPWK","khafidin"),(G,"andreas")): q("insert into location_scope(location_id,personnel_id,duty) values (%s,%s,'dp')", (L[b], P[k]))
def terima():   # sejak v0.8.0 job harus diterima PIC sebelum data bisa dikirim
    sup(); q("set local lgip.bypass_guard='on'"); q("update assignments set accepted_at=now() where accepted_at is null"); q("set local lgip.bypass_guard='off'")
J = {}; as_user(U["sh"])
for n, b, to in (("a","CRESTWD","svk"),("b","CCREST","svk"),("c","SICC","svc"),("d","HWBPWK","svc"),("e",G,"svk")):
    J[n] = uuid.uuid4(); q("insert into assignments(id,title,object_name,job_type,assigned_to,location_id,target_area_ha,due_date) values (%s,%s,%s,'topografi',%s,%s,1,'2026-12-30')", (J[n], n, n, U[to], L[b]))
terima(); as_user(U["sh"])
q("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values ('wo a','LAC','B','WA',%s),('wo c','LAC','B','WA',%s)", (L["CRESTWD"], L["SICC"]))
F = {}; sup(); q("grant usage on schema storage to authenticated"); q("grant select on storage.objects to authenticated")
for n, to in (("a","svk"),("b","svk"),("c","svc")):
    as_user(U[to]); pid = one("select project_id from assignments where id=%s", (J[n],)); h = uuid.uuid4()
    q("insert into data_handovers(id,client_id,project_id,assignment_id,from_user,photo_paths) values (%s,%s,%s,%s,%s,%s)", (h, h, pid, J[n], U[to], [f"foto/{n}.jpg"]))
    q("insert into field_reports(client_id,assignment_id,user_id,activities) values (%s,%s,%s,'ukur')", (uuid.uuid4(), J[n], U[to])); q("insert into field_checkins(client_id,assignment_id,user_id,kind) values (%s,%s,%s,'check_in')", (uuid.uuid4(), J[n], U[to]))
    sup(); F[n] = one("insert into survey_files(project_id,file_name,format,storage_path,stage,assignment_id) values (%s,%s,'CSV',%s,'raw',%s) returning id", (pid, n+".csv", f"raw/{n}.csv", J[n]))
    q("insert into survey_points(file_id,project_id,point_no,easting,northing,elevation,code) values (%s,%s,'1',1,1,1,'x')", (F[n], pid)); q("insert into storage.objects(bucket_id,name) values ('raw-survey',%s),('field-photos',%s)", (f"raw/{n}.csv", f"foto/{n}.jpg"))
    q("insert into alerts(rule_code,severity,dedup_key,region_id,project_id,title) values ('A04_QAQC_FAIL','critical',%s,(select region_id from projects where id=%s),%s,%s)", ("u51"+n, pid, pid, n))
T = {"assignments":"title","v_job_board":"object_name","data_handovers":"photo_paths[1]","survey_files":"file_name","field_reports":"(select object_name from assignments a where a.id=assignment_id)","field_checkins":"(select object_name from assignments a where a.id=assignment_id)","alerts":"title","work_orders":"title"}
def lihat(u):
    as_user(u); o = {}
    for t, col in T.items(): o[t] = sorted({(x["v"] or "?") for x in q(f"select {col} v from {t} where " + ("dedup_key like 'u51%%'" if t == "alerts" else "true"))})
    o["titik"] = one("select count(*) from survey_points where file_id = any(%s)", (list(F.values()),)); o["storage"] = sorted(x["name"] for x in q("select name from storage.objects where name ~ '^(raw|foto)/[abc]\\.'")); return o
def cocok(o, js, wo):
    A = lambda f: sorted(f % j for j in js if j in "abc"); obj = sorted(js)
    e = {"assignments":obj, "v_job_board":obj, "data_handovers":A("foto/%s.jpg"), "survey_files":A("%s.csv"), "field_reports":A("%s"), "field_checkins":A("%s"), "alerts":A("%s"), "work_orders":wo, "titik":len(A("%s")), "storage":sorted(A("foto/%s.jpg")+A("raw/%s.csv"))}
    o = dict(o); o["assignments"] = o["v_job_board"]; return {k: (o[k], e[k]) for k in e if o[k] != e[k]}
for u, js, wo in (("dpk1","a",["wo a"]),("dpk2","b",[]),("khafidin","cd",["wo c"]),("andreas","e",[])):
    d = cocok(lihat(U[u]), js, wo); check(f"{u}: hanya job & data bloknya, termasuk blok lintas tim", not d, d)
d = cocok(lihat(U["sh"]), "abcde", ["wo a","wo c"]); check("Section Head melihat semua", not d, d)
as_user(U["dpk1"]); check("RPC: berkas wilayah lain tidak bisa diperiksa", fails("select run_qaqc(%s)", (F["b"],)) != ""); check("RPC: berkas wilayahnya bisa diperiksa", fails("select run_qaqc(%s)", (F["a"],)) == "")
check("Tidak bisa menerima kiriman wilayah lain", fails("select handover_receive((select id from data_handovers where assignment_id=%s))", (J["b"],)) != "" or one("select 1 from data_handovers where assignment_id=%s", (J["b"],)) is None)
check("Personel lapangan: status lapangan hanya dari jobnya", {x["full_name"] for x in q("select full_name from v_field_status where last_at is not null")} == {"Uji svk"})
as_user(U["khafidin"]); check("Data blok lintas tim bisa diolah (Sentul SICC)", fails("select handover_receive(%s)", (one("select id from data_handovers where assignment_id=%s", (J["c"],)),)) == "" and fails("select run_qaqc(%s)", (F["c"],)) == "")
as_user(U["sh"]); q("select set_scope(%s,'dp',%s)", (L["CCREST"], [P["dpk1"]])); d = cocok(lihat(U["dpk1"]), "ab", ["wo a"]); check("Pembagian diubah: akses langsung ikut berubah", not d, d); d = lihat(U["dpk2"]); check("Pemegang lama tidak lagi melihat, kecuali kiriman yang ditujukan kepadanya", "a" not in d["v_job_board"], d["v_job_board"])
as_user(U["svk"]); check("Surveyor tetap melihat jobnya di Android", one("select count(*) from v_job_board") == 3)
sup(); check("Anonim tertutup", not q("select 1 from pg_proc p where pronamespace='public'::regnamespace and proname in ('dp_projects','visible_projects','storage_foreign','dp_blocks') and has_function_privilege('anon',p.oid,'execute')"))
c.rollback(); print("HASIL v0.5.1: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
