"""Uji v0.6.2 — simpan dengan bentuk yang sama seperti aplikasi (INSERT … RETURNING dan ON CONFLICT). Matriks lama: — matriks hak akses: setiap peran × setiap tabel × wilayah, baca, ubah, dan naik wewenang (rollback)."""
import os, uuid, sys, json
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"').replace('("svc","surveyor","CKR")', '("svc","surveyor","CKR"),("svk2","surveyor","LKC"),("ask","asisten_surveyor","LKC"),("ask2","asisten_surveyor","LKC"),("hm","head_geodetic","LKC")')
exec(src)
S1 = lambda s, a=None: [list(r.values())[0] for r in q(s, a)]
sup(); q("grant usage on schema storage to authenticated"); q("grant select,insert,update,delete on storage.objects to authenticated")
# job: a,b,f = Karawaci (a: PIC svk + asisten ask; b: svk2; f: PIC asisten ask2)  c = Sentul SICC/LKC dipegang CKR  d = Cikarang  e = Makassar
JOB = "insert into assignments(id,title,object_name,job_type,category,assigned_to,team_member_ids,location_id,work_date,due_date,target_area_ha,work_order_id) values (%s,'Blok A','Blok A',%s,%s,%s,%s,%s,'2026-12-23','2026-12-30',%s,%s) returning job_code"
def simpan(n, s, a):
    e = fails(s, a); check(n, e == "", e); return e == ""
WO = "insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values ('w','LAC','B','WA',%s) returning code,id"
as_user(U["hm"]); simpan("Head of Masterplanning menyimpan Work Order", WO, (L["CRESTWD"],)); wo = q(WO, (L["CRESTWD"],))[0]["id"]
for role in ("team_leader","admin"):
    sup(); q("set local lgip.bypass_guard='on'"); q("update profiles set role=%s where id=%s", (role, U["sh"])); q("set local lgip.bypass_guard='off'"); as_user(U["sh"])
    for t, u, b in (("LKC","svk","CRESTWD"),("CKR","svc","HWBPWK")): simpan(f"Section Head ({role}) menerbitkan job lapangan {t}", JOB, (uuid.uuid4(),"topografi","lapangan",U[u],[],L[b],1,None))
    simpan(f"Section Head ({role}) menerbitkan job dengan asisten dan Work Order", JOB, (uuid.uuid4(),"stake_out","lapangan",U["svk"],[U["ask"]],L["CRESTWD"],None,wo))
    simpan(f"Section Head ({role}) menerbitkan job studio", JOB, (uuid.uuid4(),"olah_data","studio",U["dpk1"],[],L["CRESTWD"],None,None))
    j = uuid.uuid4(); q(JOB, (j,"topografi","lapangan",U["svk"],[U["ask"]],L["CRESTWD"],1,None)); simpan(f"Section Head ({role}) mengubah job", "update assignments set object_name='Blok B',status='cancelled' where id=%s returning job_code", (j,))
j = uuid.uuid4(); q(JOB, (j,"topografi","lapangan",U["svk"],[U["ask"]],L["CRESTWD"],1,None))
for u in ("svk","ask","dpk1","hm"): as_user(U[u]); check(f"{u} tetap tidak bisa menerbitkan job", fails(JOB, (uuid.uuid4(),"topografi","lapangan",U["svk"],[],L["CRESTWD"],1,None)) != "")
as_user(U["svk2"]); check("PIC lain tidak melihat job itu", not q("select 1 from assignments where id=%s", (j,)))
p = one("select project_id from assignments where id=%s", (j,)) if (as_user(U["svk"]) or True) else 0
for u in ("svk","ask"):
    as_user(U[u]); x = uuid.uuid4()
    simpan(f"HP {u}: check-in", "insert into field_checkins(client_id,assignment_id,user_id,kind) values (%s,%s,%s,'check_in') on conflict (client_id) do nothing", (x, j, U[u]))
    simpan(f"HP {u}: laporan harian", "insert into field_reports(client_id,assignment_id,user_id,activities) values (%s,%s,%s,'x') on conflict (client_id) do nothing", (x, j, U[u]))
    r = one("select id from field_reports where client_id=%s", (x,)); simpan(f"HP {u}: foto laporan", "insert into field_photos(client_id,report_id,storage_path) values (%s,%s,'f.jpg') on conflict (client_id) do nothing", (x, r))
as_user(U["svk"]); q("select accept_job(%s)", (j,)); h = uuid.uuid4(); HS = "insert into data_handovers(id,client_id,assignment_id,project_id,from_user,kind) values (%s,%s,%s,%s,%s,'data_lapangan') on conflict (client_id) do nothing"; simpan("HP PIC: kirim data", HS, (h, h, j, p, U["svk"]))
simpan("HP PIC: berkas kiriman", "insert into survey_files(id,project_id,file_name,format,storage_path,stage,assignment_id,handover_id) values (%s,%s,'a.csv','CSV','a','raw',%s,%s)", (uuid.uuid4(), p, j, h))
as_user(U["dpk1"]); d = uuid.uuid4(); simpan("HP Data Processing: laporan harian", "insert into dp_daily_reports(client_id,user_id,report_date,activities) values (%s,%s,current_date,'x') on conflict (client_id) do nothing", (d, U["dpk1"]))
c.rollback(); print("HASIL v0.6.2: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
