"""Uji v3.12.3 (paket 2.8a): setiap jenis job dari Work Order sampai arsip, di tiga regional, oleh peran yang sebenarnya, tanpa jalan pintas.
Lapangan: 13 object x 2 type x 3 regional = 78 job, dengan titik karangan yang melewati QA/QC, versi olahan, laporan, persetujuan, dan publikasi. Studio: 6 jenis x 3 regional = 18 job."""
import json, os, sys, uuid
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0]
exec(src); GAGAL = []
def cat(u, **k): as_user(U[u]); k.setdefault("id", str(uuid.uuid4())); return one("select catat_aktivitas(%s::jsonb)", (json.dumps(k, default=str),))
def papan(j): as_user(U["sh"]); return q("select step, tahap_kode, tahap_persen from v_job_board where id=%s", (j,))[0]
# satu tim lengkap tiap regional: Data Prosesor dan Surveyor yang memegang dua blok
TIM = {"LKC": ("LKR", "dpk1", "svk"), "CKR": ("LCK", "khafidin", "svc"), "GMTD": ("GMT", "andreas", "svm")}
sup(); q("set local lgip.bypass_guard='on'"); U["svm"] = uuid.uuid4(); q("insert into auth.users(id,email) values (%s,'svm@u51.id')", (U["svm"],)); q("update profiles set role='surveyor',region_id=%s,active=true,full_name='Uji svm' where id=%s", (reg["GMTD"], U["svm"]))
q("delete from personnel where profile_id=%s", (U["svm"],)); P["svm"] = one("insert into personnel(code,full_name,position,region_id,profile_id) values ('P799','Uji svm','surveyor',%s,%s) returning id", (reg["GMTD"], U["svm"])); q("update personnel set sow_codes='{}' where profile_id = any(%s)", ([U[x] for t in TIM.values() for x in t[1:]],)); q("delete from location_scope")
B = {}
for r, (kd, dp, sv) in TIM.items():
    B[r] = one("select id from ref_location where region_id=%s and kind<>'umum' and status='baku' order by sort, code limit 1", (reg[r],)); q("insert into location_scope(location_id,personnel_id,duty) values (%s,%s,'dp')", (B[r], P[dp]))
ALAT = {r: str(one("select id from equipment where region_id=%s and equipment_usable(id) order by code limit 1", (reg[r],))) for r in TIM}
as_user(U['sh']); q("select set_izin_koordinat(true,'Surat uji')"); sup(); KTR = {r: one("insert into titik_kontrol(region_id,nama,jenis,e,n,z,epsg) values (%s,%s,'bm',%s,9310000,30,%s) returning id", (reg[r], f"BM-UJI-{r}", *((680000, 32748) if r != 'GMTD' else (770000, 32750)))) for r in TIM}
q("set local lgip.bypass_guard='off'"); hari = one("select (now() at time zone 'Asia/Jakarta')::date")
OBJ = [r["kode"] for r in q("select kode from ref_job_opsi where grup='object' and active order by kode")]; TIPE = ["SM", "SO"]
PATOK = one("select code from survey_code_dictionary where batas='patok' and active order by code limit 1")
def titik(fid, pid, geser=0., kode="x", bm=True):
    E, Nn = 680000., 9310000.; R = [(str(i * 10 + k + 1), E + i * 10 + geser, Nn + k * 10 + geser, 30 + .02 * i + .03 * k + geser, kode) for i in range(5) for k in range(5)] if kode == "x" else [(str(n + 1), E + a + geser, Nn + b + geser, 30 + geser, kode) for n, (a, b) in enumerate(((0, 0), (40, 0), (40, 40), (0, 40)))]
    if bm: R.append(("BM1", E - 15, Nn - 15, 29.5, "bm"))
    for no, e, n, z, k in R: q("insert into survey_points(project_id,file_id,stage,point_no,easting,northing,elevation,code) values (%s,%s,'raw',%s,%s,%s,%s,%s)", (pid, fid, no, e, n, z, k))
def berkas(u, pid, j, nama, fmt, peran="ukur", stage="raw", h=None, meta=None, bucket="raw-survey"):
    f = uuid.uuid4(); as_user(U[u]); q("insert into survey_files(id,project_id,assignment_id,handover_id,file_name,format,bucket,storage_path,size_bytes,stage,peran,metadata,survey_date,equipment_id) values (%s,%s,%s,%s,%s,%s,%s,%s,2000,%s,%s,%s,%s,%s)", (f, pid, j, h, nama, fmt, bucket, f"{pid}/{f}_{nama}", stage, peran, json.dumps(meta or {}), hari, None)); return f
def lapangan(r, ob, tp):
    kd, dp, sv = TIM[r]; as_user(U["sh"]); wo = one("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values ('Uji','LAC','Uji','U1',%s) returning id", (B[r],)); j = uuid.uuid4()
    q("insert into assignments(id,title,klas,tipe,objek,category,assigned_to,location_id,work_date,due_date,work_order_id,target_area_ha) values (%s,'Job','TOP',%s,%s,'lapangan',%s,%s,%s,%s+3,%s,1)", (j, tp, ob, U[sv], B[r], hari, hari, wo)); a = q("select * from assignments where id=%s", (j,))[0]; pid = a["project_id"]
    assert a["job_code"].startswith(f"{kd}-") and f"-TOP-{tp}-{ob}-" in a["job_code"], a["job_code"]
    as_user(U[sv]); q("select accept_job(%s)", (j,)); assert papan(j)["step"] == "pic_ukur"
    if tp == "SO":                                         # stakeout tanpa titik rencana harus ditolak dulu
        as_user(U[dp]); tw = [x for x in one("select data_kerja(%s)", (j,))["daftar"] if x["k"] == "titik"][0]["wajib"]; as_user(U[sv]); x = fails("select catat_aktivitas(%s::jsonb)", (json.dumps({"id": str(uuid.uuid4()), "assignment_id": str(j), "jenis": "mulai", "alat": [ALAT[r]]}),))
        assert bool(x) == bool(tw) or not tw, x
        if x or not tw:
            f = berkas(dp, pid, j, "rencana.csv", "CSV", "rencana"); titik(f, pid, 0, PATOK, False); q("select input_tambah(%s::jsonb)", (json.dumps({"assignment_id": str(j), "jenis": "titik", "nama_asli": "rencana.csv", "format": "CSV", "ukuran": 2000, "path": f"{pid}/{f}_rencana.csv", "file_id": str(f)}),))
    if papan(j)["tahap_kode"] != "ukur": cat(sv, assignment_id=j, jenis="mulai", alat=[ALAT[r]])
    cat(sv, assignment_id=j, jenis="selesai", kegiatan="Tuntas", titik=26, luas=1)
    as_user(U[sv]); BG = [x["k"] for x in one("select job_bagian(%s)", (j,)) if x["wajib"]]; h = uuid.uuid4(); q("insert into data_handovers(id,client_id,assignment_id,from_user,kind,survey_date,points_count,photo_paths) values (%s,%s,%s,%s,'data_lapangan',%s,26,%s)", (h, h, j, U[sv], hari, [f"{h}/a.jpg"] if "foto" in BG else []))
    f = berkas(sv, pid, j, "ukur.csv", "CSV", h=h); sup(); titik(f, pid, .004 if tp == "SO" else 0, PATOK if tp == "SO" or a["job_type"] == "batas" else "x"); berkas(sv, pid, j, "ba.pdf", "PDF", "berita_acara", h=h); sup(); q("insert into ba_terbit(kode,sidik,nomor,jenis,tanggal,assignment_id,oleh,pihak) select upper(substr(md5(%s),1,12)), md5(%s)||md5(%s), 'BA-UJI/'||job_code, 'Serah terima', current_date, id, assigned_to, (select jsonb_agg(jsonb_build_object('n',x,'j',x,'ttd',true)) from unnest(array['PIC','Project']) x) from assignments where id=%s", (str(j), str(j), str(j), j))
    if "gambar" in BG: berkas(sv, pid, j, "sketsa.dxf", "DXF", "gambar", h=h)
    as_user(U[dp]); q("select handover_receive(%s)", (h,)); q("select run_qaqc(%s)", (f,)); v = one("select create_processed_version(%s,'{\"uppercase_code\":true,\"drop_exact_duplicates\":true}')", (f,)); q("select run_qaqc(%s)", (v,)); s = papan(j)["step"]; assert s == "dp_cek", ("kelengkapan", s)
    as_user(U[dp]); hs = one("select result from qaqc_runs where file_id=%s order by run_at desc limit 1", (v,)); assert hs in ("pass", "conditional"), ("QA", hs, one("select summary from qaqc_runs where file_id=%s order by run_at desc limit 1", (v,)))
    q("select setujui_data(%s,%s,'uji lengkap')", (j, "lolos" if hs == "pass" else "bersyarat")); assert papan(j)["step"] == "dp_olah"; cat(dp, assignment_id=j, jenis="mulai"); G = []
    as_user(U[dp]); D = one("select hasil_job(%s)", (j,))["daftar"]
    for d in D:                                            # luaran yang berupa berkas diunggah; yang dihitung LGIP tidak
        if d["wajib"] and not d["ada"] and d["k"] not in ("kontrol", "selisih"): G.append(berkas(dp, pid, j, f"{d['k']}.dwg", "DWG", stage="processed", bucket="processed", meta={"source": "hasil_olah", "kategori": "gambar", "luaran": d["k"]}))
    if any(d["k"] == "kontrol" and not d["ada"] for d in D):
        t = KTR[r]
        as_user(U[dp]); q("select kontrol_serah(%s,%s)", (j, [t]))
    as_user(U[dp]); ku = one("select hasil_job(%s)", (j,))["kurang"]; cat(dp, assignment_id=j, jenis="selesai", kegiatan="Hasil lengkap"); rp = uuid.uuid4()
    as_user(U[dp]); q("insert into processing_reports(id,project_id,assignment_id,handover_ids,file_ids,summary,submitted_by,periksa,periksa_note,alasan_kurang) values (%s,%s,%s,%s,%s,'Hasil',%s,%s,'uji',%s)", (rp, pid, j, [h], G + [v], U[dp], "lolos" if hs == "pass" else "bersyarat", "uji: belum ada" if ku else None)); assert papan(j)["step"] == "sh_olah"
    as_user(U["sh"]); q("select decide('processing_report',%s,'approved')", (rp,)); assert papan(j)["step"] == "dp_publish"; as_user(U[dp]); q("select publikasikan(%s)", (j,)); return j, a, ku
def studio(r, jt):
    kd, dp, sv = TIM[r]; as_user(U["sh"]); wo = one("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values ('Uji','LAC','Uji','U1',%s) returning id", (B[r],)); j = uuid.uuid4()
    q("insert into assignments(id,title,object_name,job_type,category,assigned_to,location_id,work_date,due_date,work_order_id) values (%s,'Job','Uji studio',%s,'studio',%s,%s,%s,%s+3,%s)", (j, jt, U[dp], B[r], hari, hari, wo)); a = q("select * from assignments where id=%s", (j,))[0]
    as_user(U[dp]); q("select accept_job(%s)", (j,)); cat(dp, assignment_id=j, jenis="mulai"); cat(dp, assignment_id=j, jenis="selesai", kegiatan="Selesai"); berkas(dp, a["project_id"], j, "hasil.pdf", "PDF", stage="processed", bucket="processed", meta={"source": "hasil_olah", "kategori": "laporan"}); as_user(U[dp]); q("select submit_job(%s,'Selesai')", (j,)); assert papan(j)["step"] == "sh_selesai"
    as_user(U["sh"]); q("select decide('assignment',%s,'approved')", (j,)); as_user(U[dp]); q("select publikasikan(%s)", (j,)); return j, a, []
JT = [x["key"] for x in q("select key from ref_job_type where category='studio' order by key")]; HAS = {}; sel = {"SM": 0, "SO": 0}
for r in TIM:
    for ob, tp, fn in [(o, t, "l") for o in OBJ for t in TIPE] + [(x, "-", "s") for x in JT]:
        q("savepoint satu") if not sup() else 0
        try:
            j, a, ku = lapangan(r, ob, tp) if fn == "l" else studio(r, ob); b = papan(j); as_user(U["sh"]); z = q("select * from arsip_job where assignment_id=%s", (j,)); T = z[0]["tahap"] if z else {}
            perlu = ("terbit", "terima", "mulai", "setuju", "publik") + (("ukur_selesai", "kirim", "data_setuju", "olah_mulai", "olah_selesai") if fn == "l" else ("olah_selesai",))
            assert b["step"] == "selesai" and float(b["tahap_persen"]) == 100, ("akhir", b); assert z and all(T.get(x) for x in perlu), ("tahap arsip", [x for x in perlu if not T.get(x)]); assert z[0]["wilayah"] and z[0]["berkas"] >= (1 if fn == "s" else 3), ("isi arsip", z[0]["wilayah"], z[0]["berkas"])
            as_user(U[TIM[[x for x in TIM if x != r][0]][1]]); assert one("select count(*) from arsip_job where assignment_id=%s", (j,)) == 0, "arsip terbaca Data Prosesor regional lain"
            if tp == "SO": as_user(U["sh"]); S = [d for d in one("select hasil_job(%s)", (j,))["daftar"] if d["k"] == "selisih"]; assert not S or S[0]["ada"] or not S[0]["wajib"], ("selisih", S)
            HAS[r, ob, tp] = ku; sup(); q("release savepoint satu")
        except (AssertionError, psycopg.Error, IndexError, TypeError, KeyError) as e:
            q("rollback to savepoint satu"); GAGAL.append((r, ob, tp, str(e).split("\n")[0][:260])); print("   ", GAGAL[-1], flush=True)
for r in TIM:
    n = [k for k in HAS if k[0] == r]; check(f"{r}: 26 jenis job lapangan dan {len(JT)} jenis studio sampai arsip", len(n) == len(OBJ) * 2 + len(JT), [g for g in GAGAL if g[0] == r][:3])
kur = {k: v for k, v in HAS.items() if v}; check("Semua luaran wajib terpenuhi tanpa alasan pengecualian", not kur, list(kur.items())[:4])
sup(); check("Jam kerja yang tidak diisi memakai jam baku 8 jam, bukan 24", one("select count(*) from dp_daily_reports where user_id=%s and work_hours is distinct from 8", (U['dpk1'],)) == 0 and one("select count(*) from dp_daily_reports where user_id=%s", (U['dpk1'],)) > 0, q("select work_hours, count(*) from dp_daily_reports group by 1"))
check("Kode job unik", one("select count(*) = count(distinct job_code) from assignments"))
check("Integritas data setelah 99 job: tidak ada masalah", (lambda x: not x or x.get("masalah", 0) in (0, [], None))(one("select integritas_periksa()")), one("select integritas_periksa()"))
sup(); c.rollback(); print("HASIL v3.12.3: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
