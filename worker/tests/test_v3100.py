"""Uji v3.10.0 (paket 2.6a dan 2.5a): integritas, satu pemulihan pekerjaan, hak fungsi, data induk CRS dan datum, batas kerja (rollback)."""
import json, os, uuid
D0 = os.path.dirname(os.path.abspath(__file__))
exec(open(os.path.join(D0, "test_v350.py")).read().split('sup(); print("== Aturan ==")')[0])
sup(); check("Migrasi 73 tercatat", one("select count(*) from skema_migrasi where nomor = 73") == 1)
j, pid = job("TPO", "SM", "ORIG"); sup(); T1 = [(str(i), 677000 + i, 9309000, 10 + i % 3, "x") for i in range(20)]; r = berkas(j, pid, "ukur.csv", T1, stage="raw", lolos=False)
# proyek dan pemulihan
check("Proyek berisi data tidak bisa dihapus", "violates foreign key" in fails("delete from projects where id=%s", (pid,)) or "foreign key" in fails("delete from projects where id=%s", (pid,)))
kd = "K" + uuid.uuid4().hex[:6]; q("insert into projects(code,name,region_id,utm_epsg) select %s,'kosong',region_id,utm_epsg from projects where id=%s returning 1", (kd, pid)); check("Proyek kosong tetap bisa dihapus", len(q("delete from projects where code=%s returning 1", (kd,))) == 1)
q("insert into processing_jobs(project_id,kind,status,started_at,attempts,params) values (%s,'terrain','running',now()-interval '5 hours',1,'{}') returning id", (pid,)); pj = one("select id from processing_jobs where project_id=%s and status='running'", (pid,))
q("select generate_alerts_ext_v043()"); check("Fungsi peringatan tidak lagi mengubah pekerjaan macet", one("select status from processing_jobs where id=%s", (pj,)) == "running")
q("select olah_lewat_waktu()"); check("olah_lewat_waktu memulihkan dan mencatat galatnya", one("select status from processing_jobs where id=%s", (pj,)) != "running" and one("select count(*) from olah_galat where project_id=%s", (pid,)) >= 1)
# kode blok
L = q("select region_id, area_code, code from ref_location where kind <> 'umum' and upper(code) <> 'ALL' and area_code is not null limit 1")[0]
check("Kode blok kembar dalam satu regional ditolak", "ref_location_region_id_code_key" in fails("insert into ref_location(region_id,area_code,code,name,kind) values (%s,%s,%s,'kembar','proyek') returning 1", (L["region_id"], L["area_code"], L["code"])))
# hak dan kode mati
check("Fungsi dan view mati sudah tidak ada", one("select count(*) from pg_proc where proname in ('equipment_holder_sync','personnel_from_profile','surface_project','epsg_tm3','equipment_in','kosongkan_uji','berkas_uji')") == 0 and one("select to_regclass('v_job_lama_tahap')::text") is None)
n = one("select count(*) from pg_proc p where pronamespace='public'::regnamespace and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e') and has_function_privilege('authenticated',p.oid,'execute')"); check("Fungsi terbuka untuk pengguna login turun dari 265", n <= 239, n)   # 225 di v3.10.0, ditambah asal_usul, produk_tarik (v3.13.0), job_ukuran (v3.14.0), harian_otomatis (v3.15.0)
check("Semua kolom geometri berindeks spasial", one("select count(*) from geometry_columns g where f_table_schema='public' and to_regclass(f_table_name) in (select oid from pg_class where relkind='r') and not exists (select 1 from pg_index i join pg_attribute a on a.attrelid=i.indrelid and a.attnum=i.indkey[0] where i.indrelid=f_table_name::regclass and a.attname=f_geometry_column)") == 0)
check("Tabel khusus fungsi diberi keterangan", all("sengaja" in one("select obj_description(%s::regclass)", (t,)) for t in ("cc_tautan", "chat_reads", "titik_berkas", "wo_tautan")))
# CRS
for t, e in (("SRGI2013 / UTM 48S", 32748), ("WGS 84 / UTM zone 48S", 32748), ("srgi2013/utm 48s", 32748), ("EPSG:9490", 32750), ("DGN95 / TM-3 48.2", 23834), ("dari berkas", None), ("SRGI2013 / UTM 60S", None)):
    check(f"CRS '{t}' dikenali sebagai {e}", one("select crs_kenal(%s)", (t,)) == e)
f = q("select epsg, datum_tinggi from survey_files where id=%s", (r,))[0]; f0 = q("select crs_horizontal,crs_vertical from survey_files where id=%s", (r,))[0]
q("update survey_files set crs_horizontal='SRGI2013 / UTM 48S', crs_vertical='INAGeoid2020 v1' where id=%s returning 1", (r,)); f = q("select epsg, datum_tinggi from survey_files where id=%s", (r,))[0]; check("Berkas menyimpan CRS dan datum dari data induk", f == {"epsg": 32748, "datum_tinggi": "INAGEOID2020_V1"}, f)
def qa(): 
    q("select set_config('lgip.system','on',true)"); x = one("select run_qaqc(%s)", (r,)); q("select set_config('lgip.system','',true)"); return q("select rule_code, severity::text s, message from qaqc_issues where run_id = (select id from qaqc_runs where file_id=%s order by run_at desc, id limit 1)", (r,))
def terakhir(k): q("delete from qaqc_runs where file_id=%s returning 1", (r,)); return [x for x in qa() if x["rule_code"] == k]
check("Q09 lolos untuk CRS terdaftar", terakhir("Q09_MISSING_CRS") == [])
q("update survey_files set crs_vertical='MSL kira-kira' where id=%s returning 1", (r,)); x = terakhir("Q09_MISSING_CRS"); check("Q09 kritis untuk datum di luar data induk, menyebut namanya", len(x) == 1 and x[0]["s"] == "critical" and "MSL kira-kira" in x[0]["message"], x)
q("update survey_files set crs_vertical='INAGeoid2020 v1' where id=%s returning 1", (r,))
q("insert into surfaces(id,project_id,name,kind,source_file_ids,crs_epsg,stage) values (gen_random_uuid(),%s,'S3100','EG',array[%s]::uuid[],32748,'processed') returning 1", (pid, r)); check("Surface mewarisi datum tinggi", one("select datum_tinggi from surfaces where name='S3100'") == "INAGEOID2020_V1")
# batas kerja
loc = one("select location_id from assignments where id=%s", (j,)); q("update ref_location set project_id=%s where id=%s returning 1", (pid, loc)); q("update projects set boundary=null, utm_epsg=32748 where id=%s returning 1", (pid,)); q("delete from blok_batas where location_id=%s returning 1", (loc,))
def blok(kelas, e, n): q("update blok_batas set status='diganti' where location_id=%s and status='berlaku' returning 1", (loc,)); q("insert into blok_batas(location_id,versi,geom,kelas,metode,tanggal_ukur,status) values (%s,(select coalesce(max(versi),0)+1 from blok_batas where location_id=%s),st_multi(st_transform(st_buffer(st_setsrid(st_makepoint(%s,%s),32748),100),4326)),%s,case when %s='S' then 'sintetis' else 'gnss_rtk' end,'2026-12-01','berlaku') returning 1", (loc, loc, e, n, kelas, kelas))
S_ = lambda: q("select sumber, pasti from batas_kerja(%s)", (pid,))
check("Tanpa batas apa pun: tidak ada batas kerja", S_() == [] and terakhir("Q08_OUTSIDE_BOUNDARY") == [])
blok("S", 677000, 9309000); check("Batas sintetis dipakai sebagai batas sementara", S_()[0]["pasti"] is False and "kelas S" in S_()[0]["sumber"]); check("Titik di dalam batas blok: Q08 lolos", terakhir("Q08_OUTSIDE_BOUNDARY") == [])
q("update projects set boundary=st_multi(st_transform(st_buffer(st_setsrid(st_makepoint(677000,9309000),32748),50),4326)) where id=%s returning 1", (pid,)); check("Batas proyek mendahului batas sintetis", S_()[0]["sumber"] == "batas proyek")
blok("B", 679000, 9309000); x = terakhir("Q08_OUTSIDE_BOUNDARY"); check("Batas blok terukur mendahului batas proyek; 20 titik di luarnya ditandai", S_()[0]["sumber"] == "batas blok kelas A sampai C" and len(x) == 20 and "batas blok" in x[0]["message"], x[:1])
lon, lat = [float(v) for v in q("select st_x(g) x, st_y(g) y from (select st_transform(st_setsrid(st_makepoint(677000,9309000),32748),4326) g) z")[0].values()]; x = one("select jarak_blok(%s,%s,%s)", (loc, lat, lon)); check("Jarak posisi dihitung ke batas blok", x["jauh"] is True and 1.8 <= float(x["km"]) <= 2.0, x)
# integritas
a = one("select integritas_periksa()"); q("update surfaces set source_file_ids = array_append(source_file_ids, gen_random_uuid()) where name='S3100' returning 1"); b = one("select integritas_periksa()")
check("Pengenal putus ditemukan dan dirinci", b["masalah"] == a["masalah"] + 1 and any(z["tabel"] == "surfaces" for z in b["rincian"]), b); check("Section Head mendapat satu kabar", one("select count(distinct title) from notifications where kind='integritas' and title like %s", (f"{b['masalah']} pengenal%",)) == 1)
as_user(U["svk"]); check("Surveyor membaca daftar CRS, tidak mengubah, tidak menjalankan pemeriksaan", len(q("select 1 from ref_crs")) == 32 and q("update ref_crs set aktif=false returning 1") == [] and "Section Head" in fails("select integritas_periksa()") and fails("select batas_kerja(%s)", (pid,)) != "")
as_user(U["sh"]); check("Section Head menambah datum", len(q("insert into ref_datum_tinggi(kode,nama,jenis) values ('UJI','Uji','lokal') returning 1")) == 1 and "masalah" in one("select integritas_periksa()"))
anon(); check("Tanpa masuk akun: tertutup", all(fails(z) for z in ("select 1 from ref_crs", "select 1 from integritas_jalan", "select integritas_periksa()")))
c.rollback(); print("HASIL v3.10.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
