"""Uji v0.6.1 — matriks hak akses: setiap peran × setiap tabel × wilayah, baca, ubah, dan naik wewenang (rollback)."""
import os, uuid, sys, json
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"').replace('("svc","surveyor","CKR")', '("svc","surveyor","CKR"),("svk2","surveyor","LKC"),("ask","asisten_surveyor","LKC"),("ask2","asisten_surveyor","LKC"),("hm","head_geodetic","LKC")')
exec(src)
S1 = lambda s, a=None: [list(r.values())[0] for r in q(s, a)]
sup(); q("grant usage on schema storage to authenticated"); q("grant select,insert,update,delete on storage.objects to authenticated")
# job: a,b,f = Karawaci (a: PIC svk + asisten ask; b: svk2; f: PIC asisten ask2)  c = Sentul SICC/LKC dipegang CKR  d = Cikarang  e = Makassar
J = {}; F = {}; H = {}; SF = {}; as_user(U["sh"])
for n, b, to, tm in (("a","CRESTWD","svk",["ask"]),("b","CCREST","svk2",[]),("f","CRESTWD","ask2",[]),("c","SICC","svc",[]),("d","HWBPWK","svc",[]),("e",G,"sh",[])):
    J[n] = uuid.uuid4(); q("insert into assignments(id,title,object_name,job_type,assigned_to,location_id,target_area_ha,due_date,team_member_ids) values (%s,%s,%s,'topografi',%s,%s,1,'2026-12-30',%s)", (J[n], n, n, U[to], L[b], [U[t] for t in tm]))
as_user(U["hm"])
for n, b in (("a","CRESTWD"),("b","CCREST"),("f","CRESTWD"),("c","SICC"),("d","HWBPWK"),("e",G)): q("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values (%s,'LAC','B','WA',%s)", (n, L[b]))
sup(); PJ = {n: one("select project_id from assignments where id=%s", (i,)) for n, i in J.items()}; PIC = {"a":"svk","b":"svk2","f":"ask2","c":"svc","d":"svc","e":"sh"}
for n, j in J.items():
    p, u = PJ[n], U[PIC[n]]; H[n] = h = uuid.uuid4()
    q("select set_config('request.jwt.claim.sub',%s,true)", (str(u),)); q("set local lgip.bypass_guard='on'")
    q("insert into data_handovers(id,client_id,project_id,assignment_id,from_user,photo_paths,note) values (%s,%s,%s,%s,%s,%s,%s)", (h, h, p, j, u, [f"{p}/handover/{h}/{n}.jpg"], n))
    q("insert into field_reports(client_id,assignment_id,user_id,activities) values (%s,%s,%s,%s)", (uuid.uuid4(), j, u, n)); q("insert into field_checkins(client_id,assignment_id,user_id,kind) values (%s,%s,%s,'check_in')", (uuid.uuid4(), j, u))
    F[n] = f = one("insert into survey_files(project_id,file_name,format,storage_path,stage,assignment_id,handover_id,uploaded_by) values (%s,%s,'CSV',%s,'raw',%s,%s,%s) returning id", (p, n, f"{p}/handover/{h}/{n}.csv", j, h, u))
    q("insert into survey_points(file_id,project_id,point_no,easting,northing,elevation,code) values (%s,%s,%s,1,1,1,'x')", (f, p, n))
    r = one("insert into qaqc_runs(project_id,file_id,total_points,result) values (%s,%s,1,'pass') returning id", (p, f)); q("insert into qaqc_issues(run_id,rule_code,severity,message) values (%s,'Q07_MISSING_DESC','info',%s)", (r, n))
    SF[n] = s = one("insert into surfaces(project_id,name,kind,assignment_id) values (%s,%s,'EG',%s) returning id", (p, n, j))
    q("insert into surface_comparisons(project_id,name,base_surface_id,assignment_id) values (%s,%s,%s,%s)", (p, n, s, j))
    q("insert into processing_jobs(project_id,kind,assignment_id,message,requested_by) values (%s,'terrain',%s,%s,%s)", (p, j, n, U["sh"])); q("insert into processing_runs(project_id,kind,assignment_id,log) values (%s,'uji',%s,%s)", (p, j, n))
    q("insert into analysis_runs(project_id,kind,assignment_id,params,run_by) values (%s,'measure',%s,%s,%s)", (p, j, json.dumps({"n": n}), U["sh"])); q("insert into deliverables(project_id,kind,title,assignment_id) values (%s,'KONTUR',%s,%s)", (p, n, j))
    q("insert into processing_reports(id,project_id,assignment_id,summary,issues,submitted_by) values (%s,%s,%s,%s,%s,%s)", (uuid.uuid4(), p, j, n, "uji", U["sh"]))
    q("insert into alerts(rule_code,severity,dedup_key,entity_type,entity_id,region_id,project_id,title) values ('A04_QAQC_FAIL','critical',%s,'assignment',%s,(select region_id from projects where id=%s),%s,%s)", ("u61"+n, j, p, p, n))
    for b, x in (("raw-survey","csv"),("field-photos","jpg")): q("insert into storage.objects(bucket_id,name) values (%s,%s)", (b, f"{p}/handover/{h}/{n}.{x}"))
    q("insert into storage.objects(bucket_id,name) values ('processed',%s)", (f"{p}/hasil/{j}/{n}.tif",))
q("select set_config('request.jwt.claim.sub','',true)"); q("set local lgip.bypass_guard='off'"); q("insert into leaves(profile_id,start_date,end_date,kind,note) select %s,current_date,current_date,'cuti','u61'", (U["svk2"],))
T = {"assignments":"object_name","v_job_board":"object_name","data_handovers":"note","v_handovers":"note","field_reports":"activities","field_checkins":"(select object_name from assignments a where a.id=assignment_id)","survey_files":"file_name","survey_points":"point_no","qaqc_runs":"(select object_name from assignments a where a.id=assignment_id)","qaqc_issues":"message","surfaces":"name","surface_comparisons":"name",
     "processing_jobs":"message","processing_runs":"log","analysis_runs":"params->>'n'","deliverables":"title","processing_reports":"summary","alerts":"title","work_orders":"title"}
def lihat(u):
    as_user(U[u]); o = {t: sorted({x["v"] or "?" for x in q(f"select {col} v from {t}") if (x["v"] or "?") in "abcdef?"}) for t, col in T.items()}
    o["storage"] = sorted({x.rsplit("/", 1)[1][0] for x in S1("select name from storage.objects where name ~ '/[a-f]\\.(csv|jpg|tif)$'")}); o["hasil"] = sorted({x.rsplit("/", 1)[1][0] for x in S1("select name from storage.objects where name ~ '/[a-f]\\.tif$'")}); return o
HR = {"svk":"a","svk2":"b","ask":"a","ask2":"f","svc":"cd","dpk1":"af","dpk2":"b","khafidin":"cd","andreas":"e","sh":"abcdef","hm":"abcdef"}
lap = ("svk","svk2","ask","ask2","svc")
for u, js in HR.items():
    o = lihat(u); beda = {}
    for t, v in o.items():
        e = sorted(js)
        if u in lap and t == "work_orders": e = []                            # WO hanya bila job-nya berasal dari WO
        if u == "ask" and t in ("field_reports","field_checkins"): e = []     # laporan orang lain
        if u in lap and t == "hasil": continue
        if v != e: beda[t] = (v, e)
    check(f"BACA {u}: {len(o)} sumber data hanya berisi job {js}", not beda, beda)
# ---- tabel yang tertutup menurut peran
TUTUP = {"lap": ["audit_log","kpi_targets","personnel_hr","change_requests","v_kpi_section_head","v_kpi_person_month","dp_daily_reports"], "dp": ["audit_log","kpi_targets","personnel_hr","v_kpi_section_head","v_kpi_person_month"]}
sup(); q("insert into change_requests(target_table,action,payload,reason,label,requested_by) values ('equipment','insert','{}','u','u61',%s)", (U["dpk1"],))
for g, us in (("lap", lap), ("dp", ("dpk1","khafidin","andreas","dpk2"))):
    for u in us:
        as_user(U[u]); b = [t for t in TUTUP[g] if one(f"select count(*) from {t}")]; b += ["cuti rekan"] if one("select count(*) from leaves where profile_id<>%s", (U[u],)) else []; b += ["status cuti rekan"] if u != "svk2" and one("select on_leave(%s,current_date)", (U["svk2"],)) else []
        check(f"TERTUTUP {u}: audit, KPI, HR, cuti rekan", not b, b)
# ---- ubah tanpa saringan: tidak ada baris wilayah lain yang berubah
def ubah(u, sql, a=None):
    as_user(U[u]); q("savepoint u")
    try: n = c.execute(sql, a).rowcount
    except psycopg.Error as e: n = 0
    q("rollback to savepoint u"); return n
U_ = {"survey_points":"code='x'","surfaces":"name=name","qaqc_issues":"message=message","deliverables":"title=title","survey_files":"file_name=file_name","assignments":"title=title","processing_jobs":"message=message","field_reports":"activities=activities","data_handovers":"note=note","projects":"name=name","equipment":"code=code","personnel":"full_name=full_name","leaves":"note=note","alerts":"title=title","ref_job_type":"name=name","location_scope":"duty=duty","kpi_targets":"target=target","qaqc_rules":"name=name","work_orders":"title=title","profiles":"full_name=full_name"}
for u, js in HR.items():
    if u in ("sh","hm"): continue
    n = {t: ubah(u, f"update {t} set {x}") for t, x in U_.items()}; h = {t: ubah(u, f"delete from {t}") for t in U_}
    izin = {"profiles":1} if u in lap else {"profiles":1, "survey_points":None, "surfaces":len(js), "qaqc_issues":len(js), "deliverables":len(js), "survey_files":len(js)}
    beda = {t: v for t, v in n.items() if v and (t not in izin or (izin[t] is not None and v > izin[t]))}; beda.update({"hapus "+t: v for t, v in h.items() if v and not (t == "survey_points" and u not in lap)})
    check(f"UBAH {u}: tidak bisa mengubah data di luar perannya", not beda, beda)
# ---- naik wewenang & masukan atas nama orang lain
for u in ("svk","ask","dpk1"):
    as_user(U[u]); sj = [("ubah peran sendiri","update profiles set role='admin' where id=%s",(U[u],)),("pindah tim","update profiles set region_id=%s where id=%s",(reg["GMTD"],U[u])),("set_user_access","select set_user_access(%s,'admin',%s,true)",(U[u],reg["LKC"])),("bagi blok","select set_scope(%s,'pic',%s)",(L["CRESTWD"],[P["svk"]])),("setujui job","select decide('assignment',%s,'approved',null)",(J["a"],)),
        ("terbitkan job","insert into assignments(title,object_name,job_type,assigned_to,location_id,due_date) values ('x','x','topografi',%s,%s,'2026-12-30')",(U["svk"],L["CRESTWD"])),("rotasi","select rotate_assignment(%s,%s,'{}','x')",(J["a"],U["svk2"])),("lepas QA/QC","select qa_release(%s,'alasan yang panjang')",(F["a"],)),("pindah alat","select transfer_equipment('{}',%s,null,'x')",(reg["CKR"],)),
        ("laporan atas nama orang lain","insert into field_reports(client_id,assignment_id,user_id,activities) values (gen_random_uuid(),%s,%s,'x')",(J["a"],U["svk2"])),("kiriman atas nama orang lain","insert into data_handovers(id,project_id,assignment_id,from_user) values (gen_random_uuid(),%s,%s,%s)",(PJ["b"],J["b"],U["svk2"])),("jalankan pemantauan","select run_monitoring_now()",None),("impor pembagian","select import_scope('[]','[{\"nama\":\"x\",\"sow\":[]}]')",None)]
    b = [n for n, s, a in sj if fails(s, a) == ""]; check(f"NAIK WEWENANG {u}: {len(sj)} percobaan ditolak", not b, b)
as_user(U["ask"]); check("Asisten bukan PIC tidak bisa mengirim data", fails("insert into data_handovers(id,project_id,assignment_id,from_user) values (gen_random_uuid(),%s,%s,%s)", (PJ["a"],J["a"],U["ask"])) != "")
as_user(U["ask2"]); check("Data ditolak sebelum job diterima", "Terima job" in fails("insert into data_handovers(id,project_id,assignment_id,from_user) values (gen_random_uuid(),%s,%s,%s)", (PJ["f"],J["f"],U["ask2"]))); fails("select accept_job(%s)", (J["f"],)); check("Asisten yang menjadi PIC bisa mengirim data", fails("insert into data_handovers(id,project_id,assignment_id,from_user) values (gen_random_uuid(),%s,%s,%s)", (PJ["f"],J["f"],U["ask2"])) == "")
as_user(U["svk"]); fi = "insert into survey_files(project_id,file_name,format,storage_path,stage,assignment_id,handover_id) values (%s,'x.csv','CSV','x','raw',%s,%s)"
check("PIC melampirkan berkas ke kirimannya", fails(fi, (PJ["a"],J["a"],H["a"])) == "", fails(fi, (PJ["a"],J["a"],H["a"]))); check("PIC tidak bisa menempel berkas ke kiriman rekan", fails(fi, (PJ["b"],J["b"],H["b"])) != ""); check("PIC tidak bisa menulis titik ukur langsung", fails("insert into survey_points(file_id,project_id,point_no) values (%s,%s,'z')", (F["a"],PJ["a"])) != "")
for u, j in (("svk","b"),("svk","d"),("ask","b"),("dpk1","b"),("dpk1","d"),("khafidin","a"),("andreas","a")):
    as_user(U[u]); b = [f for f, s, a in (("job_room","select job_room(%s)",(J[j],)),("job_result","select job_result(%s)",(J[j],)),("run_qaqc","select run_qaqc(%s)",(F[j],)),("olah","select create_processed_version(%s,'{}')",(F[j],)),("terima","select handover_receive(%s)",(H[j],)),("kembalikan","select handover_return(%s,'x')",(H[j],)),("batal antrean","select cancel_job((%s)::uuid)",(None,)),("qfield","select request_qfield_package(%s)",(J[j],)),("accept","select accept_job(%s)",(J[j],)),("submit","select submit_job(%s,'x')",(J[j],)),("hold","select hold_job(%s,true,'x')",(J[j],)),("batas","select set_boundary(null,%s,'{\"type\":\"Polygon\",\"coordinates\":[[[106.6,-6.3],[106.61,-6.3],[106.61,-6.31],[106.6,-6.3]]]}',4326,'x')",(PJ[j],))) if fails(s, a) == ""]
    b += ["titik peta"] if one("select job_points(%s)", (J[j],)) else []; b += ["fakta job"] if one("select job_facts(%s)", (J[j],)) else []; check(f"FUNGSI {u} pada job {j} di luar haknya ditolak", not b, b)
sup(); idk = one("select id from processing_jobs where message='d'"); ida = one("select id from processing_jobs where message='a'"); as_user(U["dpk1"]); check("Batal antrean: hanya wilayahnya", fails("select cancel_job(%s)", (idk,)) != "" and fails("select cancel_job(%s)", (ida,)) == "")
up = "insert into storage.objects(bucket_id,name) values (%s,%s)"
check("Unggah hasil: Data Processing hanya ke proyek wilayahnya", fails(up, ("processed", f"{PJ['a']}/hasil/x.tif")) == "" and fails(up, ("processed", f"{PJ['d']}/hasil/x.tif")) != ""); as_user(U["svk"]); check("PIC: unggah data mentah boleh, hasil olah tidak", fails(up, ("raw-survey", f"{PJ['a']}/handover/x/x.csv")) == "" and fails(up, ("processed", f"{PJ['a']}/x.tif")) != "")
check("PIC: unggahan baru dari HP terbaca oleh pengirimnya", fails("insert into storage.objects(bucket_id,name,owner) values ('raw-survey',%s,%s) returning id", (f"{PJ['a']}/handover/baru/z.csv", U["svk"])) == "")
check("Berkas tanpa catatan di proyek wilayah lain tertutup", not q("select 1 from storage.objects where name like %s", (f"{PJ['d']}/%",)))
# ---- anonim & akun nonaktif
sup(); check("Anonim: tidak ada tabel, view, atau fungsi terbuka", not q("select 1 from pg_class c where relnamespace='public'::regnamespace and relkind in ('r','v') and relname not in ('spatial_ref_sys','geometry_columns','geography_columns') and has_table_privilege('anon',c.oid,'select')") and not q("select 1 from pg_proc p where pronamespace='public'::regnamespace and has_function_privilege('anon',p.oid,'execute') and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e')"))
q("set local lgip.bypass_guard='on'"); q("update profiles set active=false where id=%s", (U["svk"],)); q("set local lgip.bypass_guard='off'"); o = lihat("svk"); b = {t: v for t, v in o.items() if v}; b.update({"region": 1} if q("select 1 from projects") or q("select 1 from equipment") or q("select 1 from personnel where profile_id is distinct from %s", (U["svk"],)) else {}); check("Akun dinonaktifkan: tidak melihat data apa pun", not b, b)
# ---- toleransi & kode tambahan
sup(); check("Toleransi 1/2 cm pada empat klasifikasi", [(r["tol_h_cm"], r["tol_v_cm"]) for r in q("select tol_h_cm,tol_v_cm from ref_job_type where key in ('stake_out','bouwplank','as_built','verifikasi')")] == [(1, 2)] * 4 and one("select count(*) from ref_job_type where tol_h_cm is not null") == 4)
pc = lambda t: q("select * from parse_point_code(%s)", (t,))[0]
check("Kode FO, PLANK, PP dikenali termasuk nomor garis & kontrol", [(pc(t)["code"], pc(t)["line_no"], pc(t)["ctrl"], pc(t)["known"]) for t in ("FO","fo1 b","PLANK","Baliho","PP 3" , "pp2 e","ab-fo1","FO3")] == [("fo",None,None,True),("fo",1,"b",True),("plank",None,None,True),("plank",None,None,True),("pp",None,None,True),("pp",2,"e",True),("ab-fo",1,None,True),("fo",3,None,True)], [(pc(t)["code"], pc(t)["line_no"], pc(t)["ctrl"], pc(t)["known"]) for t in ("FO","fo1 b","PLANK","Baliho","PP 3","pp2 e","ab-fo1","FO3")])
check("Kamus: 121 standar + 3 tambahan", one("select count(*) from survey_code_dictionary where active") == 124)
c.rollback(); print("HASIL v0.6.1: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
