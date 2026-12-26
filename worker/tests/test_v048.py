"""Uji v0.4.8 — alur end-to-end SH → Surveyor → DP → database, klasifikasi, kode job, 5 perbaikan (rollback)."""
import json, os, uuid
import psycopg
from psycopg.rows import dict_row
R = []
def check(n, ok, d=""): R.append({"uji": n, "lulus": bool(ok), "detail": str(d)}); print(("  LULUS " if ok else "  GAGAL ") + n, "" if ok else f"— {d}")
c = psycopg.connect(os.environ["LGIP_DB_URL"], row_factory=dict_row)
if c.execute("select to_regclass('app_setting') t").fetchone(): c.execute("update app_setting set value='true' where key='usulan_job'")  # uji alur usulan (v0.5.0: bawaan mati)
def q(s, a=None): k = c.execute(s, a); return k.fetchall() if k.description else []
def sup(): q("reset role"); q("select set_config('request.jwt.claim.sub','',true)")
def as_user(u): q("reset role"); q("select set_config('request.jwt.claim.sub',%s,true)", (str(u),)); q("set local role authenticated")
def fails(s, a=None):
    q("savepoint s")
    try: q(s, a); q("release savepoint s"); return None
    except psycopg.Error as e: q("rollback to savepoint s"); return str(e).split("\n")[0]
kwc = q("select id from regions where code='LKC'")[0]["id"]; pr = q("select id from projects where code='LKC-LINTAS'")[0]["id"]
H, V, W, D, O = (uuid.uuid4() for _ in range(5)); q("set local lgip.bypass_guard='on'")
q("update profiles set active=false")
for u, e, r in ((H, "sh", "team_leader"), (V, "sv", "surveyor"), (W, "as", "asisten_surveyor"), (D, "dp", "data_processor"), (O, "sv2", "surveyor")):
    q("insert into auth.users(id,email) values (%s,%s)", (u, e + "@uji.id")); q("update profiles set role=%s,region_id=%s,active=true,full_name=%s where id=%s", (r, kwc, e, u))
q("set local lgip.bypass_guard='off'")
def b(a): return q("select * from v_job_board where id=%s", (a,))[0]
def langkah(a, step, who): x = b(a); check(f"Giliran: {who} — {x['langkah']}", x["step"] == step and x["giliran"] == who, (x["step"], x["giliran"], x["facts"]))
# 1. WO & job
as_user(H); q("insert into work_orders(source,title,job_type,region_id,priority) values ('masterplanning','Topo Crest','topografi',%s,2)", (kwc,)); wo = q("select id from work_orders where title='Topo Crest'")[0]["id"]
a = uuid.uuid4(); q("insert into assignments(id,project_id,title,object_name,location_text,job_type,assigned_to,team_member_ids,work_date,due_date,work_order_id,priority) values (%s,%s,'-','Blok A sisi barat','Crestwood','topografi',%s,%s,'2026-12-23','2026-12-26',%s,2)", (a, pr, V, [W], wo))
x = b(a); check("Kode job LKC-CRESTWD-TOP-…", x["job_code"].startswith("LKC-CRESTWD-TOP-BLKASISI-"), x["job_code"]); check("Nama job baku", x["title"] == "Topografi · Crestwood · Blok A sisi barat", x["title"])
check("SOW & lokasi terisi", x["sow_code"] == "05" and x["location_code"] == "CRESTWD", (x["sow_code"], x["location_code"])); kode = x["job_code"]
q("update assignments set job_code='X', object_name='Blok A' where id=%s", (a,)); kode = kode.replace('BLKASISI','BLKA'); check("Kode job tidak bisa ditulis manual", b(a)["job_code"] == kode, b(a)["job_code"])
a2 = uuid.uuid4(); q("insert into assignments(id,project_id,title,location_text,job_type,assigned_to,work_date,due_date,priority) values (%s,%s,'T','  crestwood ','batas',%s,'2026-12-23','2026-12-26',2)", (a2, pr, V))
check("Lokasi sama tidak tercatat dua kali", b(a2)["location_code"] == "CRESTWD"); check("Nomor urut naik", int(b(a2)["job_code"][-2:]) == int(kode[-2:]) + 1, b(a2)["job_code"])
langkah(a, "pic_terima", "Surveyor")
as_user(V); q("select accept_job(%s)", (a,)); langkah(a, "pic_ukur", "Surveyor")
check("QField tanpa lokasi ditolak jelas", "Check-in" in (fails("select request_qfield_package(%s)", (a,)) or ""))
g = "SRID=4326;POINT(106.60 -6.23)"
for s in (0, 1, 20): q("insert into field_checkins(client_id,user_id,assignment_id,kind,at,geom,accuracy_m) values (%s,%s,%s,'check_in',now()+make_interval(secs=>%s),%s,8)", (uuid.uuid4(), V, a, s, g))
check("Check-in ganda tersaring", q("select count(*) n from field_checkins where assignment_id=%s", (a,))[0]["n"] == 1)
j1 = q("select request_qfield_package(%s) i", (a,))[0]["i"]; check("QField diterima setelah check-in, tanpa antrean ganda", j1 == q("select request_qfield_package(%s) i", (a,))[0]["i"])
# 2. laporan asisten 100% tidak menyelesaikan job
as_user(W); q("insert into field_reports(client_id,assignment_id,user_id,report_date,activities,progress_pct) values (%s,%s,%s,'2026-12-23','ukur',100)", (uuid.uuid4(), a, W))
check("Laporan 100% tidak otomatis menyelesaikan job", b(a)["status"] == "in_progress", b(a)["status"]); langkah(a, "pic_kirim", "Surveyor")
as_user(V); check("Ajukan selesai tanpa data ditolak", "Data ukur belum" in (fails("select submit_job(%s)", (a,)) or ""))
def ho(files):
    h = uuid.uuid4(); q("insert into data_handovers(id,client_id,project_id,assignment_id,from_user) values (%s,%s,%s,%s,%s)", (h, h, pr, a, V)); fs = []
    for n, f in files:
        i = uuid.uuid4(); fs.append(i); q("insert into survey_files(id,project_id,assignment_id,handover_id,file_name,format,storage_path,survey_date,column_order) values (%s,%s,%s,%s,%s,%s,%s,'2026-12-23','PNEZD')", (i, pr, a, h, n, f, str(i)))
    return h, fs
h0, f0 = ho([("foto.jpg", "LAINNYA")]); check("Foto saja belum dianggap data", "Data ukur belum" in (fails("select submit_job(%s)", (a,)) or ""))
h1, f1 = ho([("HS A.csv", "CSV")]); sn = q("select std_name s from survey_files where id=%s", (f1[0],))[0]["s"]; check("Nama berkas baku", sn == f"0.0_{kode}.csv", sn); langkah(a, "dp_terima", "Data Processing")
# 3. DP
as_user(D); q("select handover_receive(%s)", (h0,)); q("select handover_return(%s,'Kode belum lengkap')", (h1,)); sup(); q("update data_handovers set sent_at=now()-interval '1 hour' where id in (%s,%s)", (h0, h1)); as_user(D); langkah(a, "pic_ulang", "Surveyor")
as_user(V); h2, f2 = ho([("HS A rev.csv", "CSV")]); check("Berkas kedua diberi -02", q("select std_name s from survey_files where id=%s", (f2[0],))[0]["s"] == f"0.0_{kode}-02.csv")
as_user(D); q("select handover_receive(%s)", (h2,)); langkah(a, "dp_olah", "Data Processing")
pts = [("1", 673443.649, 9307445.524, 29.423, "SWG"), ("2", 673432.57, 9307438.829, 29.112, "JL"), ("3", 673421.781, 9307443.002, 29.142, "PJU")]
for p in pts: q("insert into survey_points(project_id,file_id,point_no,easting,northing,elevation,code,description,stage) values (%s,%s,%s,%s,%s,%s,%s,%s,'raw')", (pr, f2[0], *p[:4], p[4], p[4]))
al = {r["alias"]: r["code"] for r in q("select * from survey_code_alias")}
pf = q("select create_processed_version(p_raw_file=>%s,p_opts=>%s) i", (f2[0], json.dumps({"uppercase_code": True, "drop_exact_duplicates": True, "drop_missing_coord": False, "code_map": al, "z_offset": 0})))[0]["i"]
rid = q("select run_qaqc(p_file=>%s) i", (pf,))[0]["i"]
check("Kode JL→JLN, SWG & PJU dikenal kamus", not q("select 1 from qaqc_issues where run_id=%s and rule_code='Q06_UNKNOWN_CODE'", (rid,)))
r = q("select * from survey_files where id=%s", (pf,))[0]; check("Hasil olah terikat job & bernama baku", r["assignment_id"] == a and "_OLAH_v01" in (r["std_name"] or ""), (r["assignment_id"], r["std_name"]))
check("Laporan olah tanpa hasil ditolak", "Lampirkan" in (fails("insert into processing_reports(project_id,handover_ids,summary,submitted_by) values (%s,%s,'x',%s)", (pr, [h2], D)) or ""))
as_user(V); q("select submit_job(%s,'gambar menyusul')", (a,)); as_user(H); check("Penyelesaian ditahan sampai data selesai diolah", "belum selesai diolah" in (fails("select decide('assignment',%s,'approved')", (a,)) or ""))
q("select decide('assignment',%s,'returned','tunggu olah data')", (a,))
as_user(D); q("insert into processing_reports(project_id,handover_ids,file_ids,summary,points_processed,submitted_by) values (%s,%s,%s,'Selesai',3,%s)", (pr, [h2], [pf], D)); langkah(a, "sh_olah", "Section Head")
as_user(H); pid = q("select id from processing_reports where assignment_id=%s", (a,))[0]["id"]; q("select decide('processing_report',%s,'approved')", (pid,)); langkah(a, "pic_kirim", "Surveyor")
as_user(V); q("select submit_job(%s,'gambar menyusul')", (a,)); langkah(a, "sh_selesai", "Section Head"); as_user(H); q("select decide('assignment',%s,'approved')", (a,)); langkah(a, "selesai", "Selesai")
for u in (V, D, H): as_user(u); check("Papan sama untuk " + q("select my_role()::text r")[0]["r"], b(a)["facts"]["titik"] == 3 and b(a)["facts"]["olahan"] == 1, b(a)["facts"])
as_user(O); check("Surveyor lain tidak melihat isi job orang", (q("select facts from v_job_board where id=%s", (a,)) or [{"facts": None}])[0]["facts"] is None)
# 4. usulan
as_user(V); p1, p2 = uuid.uuid4(), uuid.uuid4()
q("select propose_job(p_id=>%s,p_project=>%s,p_title=>'Lama',p_job_type=>'as_built',p_work_date=>'2026-12-23',p_due_date=>'2026-12-23',p_reason=>'x')", (p1, pr)); check("Aplikasi lama: tenggat ikut jenis job (+2 hari)", str(b(p1)["due_date"]) == "2026-12-25", b(p1)["due_date"])
q("select propose_job(p_id=>%s,p_project=>%s,p_title=>null,p_job_type=>'reduksi_data',p_work_date=>'2026-12-23',p_reason=>'x',p_location=>'HWB Ciujung Serang',p_object=>'surface topo')", (p2, pr)); x = b(p2)
check("Usulan: nama, kode & lokasi baku", x["title"] == "Reduksi · HWB Ciujung Serang · surface topo" and "-RDU-" in x["job_code"] and x["location_code"] == "HCS", (x["title"], x["job_code"], x["location_code"])); langkah(p2, "sh_usulan", "Section Head")
check("Surveyor tidak bisa mengubah klasifikasi", not q("update ref_job_type set name='x' returning 1")); check("Lokasi baru berstatus usulan", x["location_status"] == "usulan")
sup(); bad = q("select p.oid::regprocedure::text f from pg_proc p where pronamespace='public'::regnamespace and has_function_privilege('anon',p.oid,'execute') and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e')"); check("Tanpa login: tidak ada fungsi", not bad, bad)
bad = q("select relname from pg_class where relnamespace='public'::regnamespace and relkind='r' and not relrowsecurity and relname<>'spatial_ref_sys'"); check("RLS aktif di semua tabel", not bad, bad)
c.rollback(); ok = sum(r["lulus"] for r in R); print(f"HASIL v0.4.8: {ok}/{len(R)} uji lulus")
if os.getenv("LGIP_TEST_REPORT"): json.dump(R, open(os.environ["LGIP_TEST_REPORT"], "w"), indent=1, ensure_ascii=False)
raise SystemExit(ok != len(R))
