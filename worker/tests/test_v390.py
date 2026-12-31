"""Uji v3.9.0 (paket 2.3): alat pada posisi dan berkas, jarak posisi, titik resmi untuk PIC job, KPI, aturan perimeter di mesin penampil (rollback)."""
import json, os, subprocess, sys, uuid
import psycopg
D0 = os.path.dirname(os.path.abspath(__file__))
exec(open(os.path.join(D0, "test_v350.py")).read().split('sup(); print("== Aturan ==")')[0])
sup(); check("Migrasi 72 tercatat", one("select count(*) from skema_migrasi where nomor = 72") == 1)
j, pid = job("TPO", "SM", "ORIG"); sup(); B0, B1 = [r["id"] for r in q("select id from equipment order by id limit 2")]
q("update assignments set kerja = jsonb_build_object('alat', jsonb_build_array(%s::text, %s::text)), status='in_progress' where id=%s returning 1", (B0, B1, j))
# posisi
loc = one("select location_id from assignments where id=%s", (j,)); q("update projects set boundary = st_multi(st_buffer(st_setsrid(st_makepoint(106.6,-6.2),4326)::geography, 100)::geometry) where id=%s returning 1", (pid,)); q("update ref_location set project_id=%s where id=%s returning 1", (pid, loc))
def posisi(lon, lat, **k):
    as_user(U["svk"]); i = uuid.uuid4(); C = {"id": i, "client_id": uuid.uuid4(), "assignment_id": j, "user_id": U["svk"], "kind": "position", **k}; q(f"insert into field_checkins({','.join(C)}, at, geom) values ({','.join(['%s'] * len(C))}, now() - make_interval(mins => %s), st_setsrid(st_makepoint(%s,%s),4326)) returning 1", (*C.values(), len(PS) * 60, lon, lat)); PS.append(i); sup(); return q("select * from field_checkins where id=%s", (i,))[0]
PS = []; a = posisi(106.6, -6.2); b = posisi(106.6, -6.2145, alasan_jauh="mengukur perimeter"); 
check("Posisi: alat terisi dari job, jarak tersimpan", set(map(str, a["equipment_ids"])) == {str(B0), str(B1)} and float(a["jarak_km"]) == 0 and a["jauh"] is False, a)
check("Posisi 1,5 km dari batas bertanda jauh, alasan tersimpan, job tidak tertahan", b["jauh"] is True and 1.4 <= float(b["jarak_km"]) <= 1.6 and b["alasan_jauh"] == "mengukur perimeter" and one("select status::text from assignments where id=%s", (j,)) == "in_progress", b)
q("update ref_batas_validasi set nilai = 2 where kode='jarak_proyek_km' returning 1"); check("Batas jarak mengikuti Data induk", posisi(106.6, -6.2145)["jauh"] is False)
# berkas
T1 = [(str(i), 677000 + i, 9309000, 10, "x") for i in range(170)]; r = berkas(j, pid, "ukur.csv", T1, stage="raw", lolos=False); f = q("select * from survey_files where id=%s", (r,))[0]
check("Berkas ukur mencatat kedua alat; kolom tunggal kosong karena alatnya dua", len(f["equipment_ids"]) == 2 and f["equipment_id"] is None, f["equipment_ids"])
as_user(U["dpk1"]); v = one("select create_processed_version(%s, '{}')", (r,)); sup(); check("Versi olah mewarisi alat", len(one("select equipment_ids from survey_files where id=%s", (v,))) == 2)
pr = berkas(j, pid, "dtm.tif", (), fmt="GEOTIFF", meta={"product": "dtm_raster"}, lolos=False); check("Berkas produk tidak diberi alat", one("select cardinality(equipment_ids) from survey_files where id=%s", (pr,)) == 0)
as_user(U["svk"]); k = one("select berkas_alat_ubah(%s, array[%s]::uuid[])", (r, B0)); sup(); check("PIC mengoreksi alat; versi olahnya ikut", k == 2 and [str(x["equipment_id"]) for x in q("select equipment_id from survey_files where id in (%s,%s)", (r, v))] == [str(B0)] * 2, k)
as_user(U["asp"] if "asp" in U else U["dpk1"]); sup(); as_user(next(U[x] for x in U if x.startswith("sv") and x != "svk")); check("Surveyor lain tidak bisa mengoreksi", fails("select berkas_alat_ubah(%s, '{}')", (r,)) != ""); sup()
# titik resmi
q("insert into field_reports(client_id,assignment_id,user_id,report_date,points_collected,activities) values (gen_random_uuid(),%s,%s,current_date,20,'ukur') returning 1", (j, U["svk"])); r2 = berkas(j, pid, "ulang.csv", T1[:5], stage="raw", lolos=False); as_user(U["dpk1"]); v2 = one("select create_processed_version(%s, '{}')", (r2,)); sup()
q("select set_config('lgip.bypass_guard','on',true)"); q("update survey_files set stage='approved' where id in (%s,%s) returning 1", (v, v2)); q("alter table assignments disable trigger trg_job_finish_guard"); q("update assignments set status='approved' where id=%s returning 1", (j,)); t = q("select * from job_titik where assignment_id=%s", (j,))
check("Titik resmi 170 untuk PIC, titik yang terkirim dua kali dihitung sekali, ketikan 20 diabaikan", len(t) == 1 and t[0]["titik"] == 170 and t[0]["titik_lapor"] == 170 and str(t[0]["pic"]) == str(U["svk"]) and len(t[0]["berkas"]) == 2, t)
AWAL = one("select (select extract(day from wib_today()) <= 2 or date_trunc('month', now() at time zone 'UTC') <> date_trunc('month', wib_today()::timestamp))")   # dua hari pertama bulan: contoh datanya bertanggal bulan lalu
as_user(U["sh"]); K = q("select titik, titik_lapor from v_kpi_person_month where user_id=%s and bulan = date_trunc('month', wib_today())::date", (U["svk"],)); check("KPI bulan persetujuan memakai titik resmi, angka laporan terpisah", len(K) == 1 and K[0]["titik"] == 170 and (AWAL or K[0]["titik_lapor"] == 170), K)
L_ = one("select laporan_bulanan(date_trunc('month', wib_today())::date)"); x = [z for z in L_["tim"] if z["titik"]]; check("Laporan bulanan memakai titik resmi", len(x) == 1 and x[0]["titik"] == 170 and (AWAL or x[0]["titik_lapor"] == 170), x)
as_user(U["svk"]); check("PIC melihat titik resmi job-nya", len(q("select 1 from job_titik")) == 1 and fails("update job_titik set titik = 999 returning 1") != "" and fails("select job_titik_hitung(%s)", (j,)) != ""); check("Setelah disetujui, PIC tidak bisa mengubah alat", "Section Head" in fails("select berkas_alat_ubah(%s, '{}')", (r,)))
sup(); q("update assignments set status='returned' where id=%s returning 1", (j,)); check("Job dibuka lagi: titik resmi ditarik", one("select count(*) from job_titik where assignment_id=%s", (j,)) == 0)
check("View KPI tetap memakai hak pengguna (security_invoker)", one("select reloptions::text from pg_class where relname='v_kpi_person_month'") == "{security_invoker=true}")
anon(); check("Tanpa masuk akun: tertutup", all(fails(z) for z in ("select 1 from job_titik", "select berkas_alat_ubah(gen_random_uuid(), '{}')", "select job_titik_hitung(gen_random_uuid())", "select batas_angka('perimeter_kali', 3)")))
sup(); check("Angka perimeter di Data induk: 3 kali, paling kecil 5 m, lajur dalam 50 m", [float(one("select batas_angka(%s, 0)", (z,))) for z in ("perimeter_kali", "perimeter_min_m", "perimeter_dalam_m")] == [3, 5, 50]); check("Catatan terrain mengenal jenis perimeter", "perimeter" in one("select pg_get_constraintdef(oid) from pg_constraint where conname='catatan_terrain_jenis_check'"))
# perimeter: lahan 100 x 100 m di elevasi 10 (barat) naik ke 14 (timur); titik luar 20 m di barat, 6 m di timur
js = r"""const T=require(process.argv[1]);const v=[],f=[],n=26;for(let j=0;j<n;j++)for(let i=0;i<n;i++){const x=i*4;v.push(x,j*4,x>=60?14:10)}for(let j=0;j<n-1;j++)for(let i=0;i<n-1;i++){const a=j*n+i;f.push(a,a+1,a+n+1,a,a+n+1,a+n)}const M=T.mesin(Float64Array.from(v),Uint32Array.from(f)),P=[];for(let y=0;y<=100;y+=4){for(const x of[-4,-8,-12,-16,-20])P.push([x,y]);for(const x of[104,106])P.push([x,y])}
const R=M.perimeter([[[0,0],[100,0],[100,100],[0,100],[0,0]]],P,{kali:3,min:5,dalam:50}),s=k=>R.S.filter(q=>k(q)&&q.y>10&&q.y<90),b=s(q=>q.x<1),t=s(q=>q.x>99),R2=M.perimeter([[[0,0],[0,100],[100,100],[100,0],[0,0]]],P,{kali:3,min:5,dalam:50,elev:18});
console.log(JSON.stringify({b:[Math.max(...b.map(q=>q.butuh)),Math.min(...b.map(q=>q.ada)),b.every(q=>q.cukup)],t:[Math.max(...t.map(q=>q.butuh)),Math.max(...t.map(q=>q.ada)),t.some(q=>q.cukup)],panjang:R.panjang,rencana:[R2.S.filter(q=>q.x<1&&q.y>10&&q.y<90)[0].butuh,R2.S.filter(q=>q.x>99&&q.y>10&&q.y<90)[0].butuh]}))"""
R = json.loads(subprocess.run(["node", "-e", js, os.path.join(D0, "..", "..", "web", "vt_mesin.js")], capture_output=True, text=True).stdout or "{}")
check("Perimeter barat datar: perlu 5 m, ada 20 m, cukup", R.get("b") and R["b"][0] == 5 and R["b"][1] >= 5 and R["b"][2], R)
check("Perimeter timur beda 4 m dalam lajur 50 m: perlu 12 m, ada 6 m, kurang", R.get("t") and abs(R["t"][0] - 12) < .01 and 5.9 < R["t"][1] < 6.1 and not R["t"][2], R)
check("Dengan elevasi rencana 18 m: perlu 24 m di barat dan 12 m di timur, arah putar batas tidak berpengaruh", R.get("rencana") and abs(R["rencana"][0] - 24) < .01 and abs(R["rencana"][1] - 12) < .01 and abs(R["panjang"] - 400) < .01, R)
c.rollback(); print("HASIL v3.9.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
