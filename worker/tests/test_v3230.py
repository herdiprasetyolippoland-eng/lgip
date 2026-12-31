"""Uji v3.23.0: kecepatan tanpa mengubah jawaban. Hasil skrip 90 dibandingkan dengan cara hitung lama (dari pembatal) untuk Section Head, Data Processing, dan surveyor."""
import json, os, re, subprocess, sys, tempfile, uuid
import psycopg
from psycopg.rows import dict_row
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from lgip_worker.core import Config  # noqa: E402
AK = os.path.join(os.path.dirname(__file__), "..", ".."); CFG = Config(); R = []
def check(n, ok, d=""): R.append(bool(ok)); print(("  LULUS " if ok else "  GAGAL ") + n + (f" — {str(d)[:600]}" if not ok and d != "" else ""), flush=True)
c = psycopg.connect(CFG.db_url, autocommit=True, row_factory=dict_row)
def q(s, a=None): k = c.execute(s, a); return k.fetchall() if k.description else []
def one(s, a=None): r = q(s, a); return list(r[0].values())[0] if r else None
def sup(): c.execute("reset role"); c.execute("select set_config('request.jwt.claim.sub','',false)")
def as_(u): sup(); c.execute("select set_config('request.jwt.claim.sub',%s,false)", (u,)); c.execute("set role authenticated")
SH, DP, SV, SV2 = (str(uuid.uuid4()) for _ in range(4))
for u, n, r in ((SH, "Uji SH", "team_leader"), (DP, "Uji DP", "data_processor"), (SV, "Uji SV", "surveyor"), (SV2, "Uji SV dua", "surveyor")):
    q("insert into auth.users(id,email,raw_user_meta_data) values (%s,%s,%s)", (u, u[:8] + "@uji", json.dumps({"full_name": n}))); q("update profiles set active=true, role=%s, region_id=1 where id=%s", (r, u))
L = [x["id"] for x in q("select id from ref_location where region_id=1 and kind<>'umum' and status='baku' order by code limit 4")]; q("set lgip.bypass_guard='on'"); J = []
for i in range(12):
    j = str(uuid.uuid4()); J.append(j)
    q("""insert into assignments(id,title,category,assigned_to,assigned_by,project_id,location_id,work_date,due_date,status,job_type,objek,tipe,klas,job_approval) values (%s,%s,'lapangan',%s,%s,location_project(%s),%s,current_date-%s,current_date-%s+3,'planned','topografi','TPO','SM','TOP','approved')""", (j, f"Uji cepat {i}", SV if i % 3 else SV2, SH, L[i % 4], L[i % 4], i * 9, i * 9))
q("alter table assignments disable trigger user"); q("update assignments set status='approved' where id = any(%s)", (J[:8],)); q("update assignments set status='in_progress', accepted_at=now() where id = any(%s)", (J[8:10],)); q("alter table assignments enable trigger user"); q("alter table survey_files disable trigger user"); q("alter table survey_points disable trigger user")
for i, j in enumerate(J[:10]):
    for st in ("raw", "processed"):
        f = str(uuid.uuid4()); q("insert into survey_files(id,project_id,assignment_id,file_name,format,bucket,storage_path,size_bytes,stage,peran,uploaded_by,survey_date) select %s,project_id,id,'t.csv','CSV','processed',%s,10,%s,'ukur',assigned_to,work_date from assignments where id=%s", (f, f, st, j))
        q("insert into survey_points(project_id,file_id,stage,point_no,easting,northing,elevation,code) select a.project_id,%s,%s,g::text,677000+(g%%10)*(5+%s),9309000+(g/10)*7,20,'x' from assignments a, generate_series(1,%s) g where a.id=%s", (f, st, i, 40 + i * 11, j))
q("alter table survey_files enable trigger user"); q("alter table survey_points enable trigger user")
for i in range(9): q("insert into field_reports(assignment_id,user_id,report_date,activities,weather,points_collected,area_ha,status,project_id) select id,assigned_to,work_date,'Mengukur',%s,10,0.2,'submitted',project_id from assignments where id=%s", ("hujan" if i % 2 else "cerah", J[i])) if one("select count(*) from information_schema.columns where table_name='field_reports' and column_name='project_id'") else q("insert into field_reports(assignment_id,user_id,report_date,activities,weather,points_collected,area_ha,status) select id,assigned_to,work_date,'Mengukur',%s,10,0.2,'submitted' from assignments where id=%s", ("hujan" if i % 2 else "cerah", J[i]))
q("set lgip.bypass_guard='off'")
def potret():
    o = {}
    for n, u in (("SH", SH), ("DP", DP), ("SV", SV)):
        as_(u); o[n] = dict(papan=one("select md5(string_agg(j::text, ',' order by id)) from v_job_board j"), n=one("select count(*) from v_job_board"), jejak=one("select md5(string_agg(p::text, ',' order by id)) from job_peristiwa p"), blok=one("select md5(blok_lokasi()::text)"), pra=one("select prakiraan() - 'dibuat'") if n == "SH" else None)
    sup(); return o
baru = potret(); n = one("select realisasi_bekukan()"); beku = potret(); check("Job selesai tersimpan semalam", n >= 8 and one("select count(*) from realisasi_beku where assignment_id = any(%s)", (J,)) == 8, n)
check("Prakiraan sama dengan dan tanpa simpanan", baru == beku, [k for k in baru if baru[k] != beku[k]]); check("Tidak menghitung ulang bila data tetap", one("select realisasi_bekukan()") == 0)
p = baru["SH"]["pra"]; check("Prakiraan berisi realisasi dan hari hujan", p["job_selesai"] >= 8 and any(x["hari_hujan"] for x in p["produktivitas"]) and any((x["laju"] or 0) > 0 for x in p["produktivitas"]), json.dumps(p)[:500])
# data job selesai berubah: simpanan lama tidak boleh dipakai
def ubah(nama, s, a=()):
    q("set lgip.bypass_guard='on'"); q("begin"); q("set local session_replication_role = replica"); q(s, a); q("commit"); q("set lgip.bypass_guard='off'"); a1 = one("select jejak from realisasi_beku where assignment_id=%s", (J[1],)) != one("select realisasi_jejak(%s)", (J[1],)); check(f"Perubahan {nama} membatalkan simpanan", a1); q("select realisasi_bekukan()")
ubah("titik", "delete from survey_points where id in (select s.id from survey_points s join survey_files f on f.id=s.file_id where f.assignment_id=%s limit 5)", (J[1],)); ubah("laporan harian", "update field_reports set points_collected = 77 where assignment_id=%s", (J[1],)); ubah("tanggal ukur berkas", "update survey_files set survey_date = survey_date - 1 where assignment_id=%s", (J[1],))
ubah("batas proyek", "update projects set boundary = st_multi(st_makeenvelope(106.6,-6.3,106.62,-6.28,4326)) where id=(select project_id from assignments where id=%s)", (J[1],))
segar = potret(); q("delete from realisasi_beku"); check("Sesudah berubah, hasil sama dengan hitung penuh", potret() == segar)
as_(SV); check("Surveyor hanya membaca riwayat jobnya", one("select count(*) from job_peristiwa where assignment_id not in (select id from assignments where assigned_to = auth.uid() or auth.uid() = any(team_member_ids))") == 0)
def tolak(s):
    try: c.execute(s); return False
    except psycopg.Error: return True
check("Simpanan dan fungsinya tertutup dari pengguna", tolak("select * from realisasi_beku") and tolak("select realisasi_bekukan()") and tolak("select realisasi_jejak(gen_random_uuid())")); as_(SV); check("Prakiraan tetap hanya Section Head", tolak("select prakiraan()")); sup()
# cara lama (pembatal) harus memberi jawaban yang sama persis, lalu dipasang kembali
def jalan(f): r = subprocess.run(["psql", CFG.db_url, "-X", "-q", "-v", "ON_ERROR_STOP=1", "-f", os.path.join(AK, "supabase", f)], capture_output=True, text=True); return r.returncode == 0 or r.stderr[-400:]
kini = potret(); r = jalan("pembatal/batal_90.sql"); lama = potret(); check("Pembatal 90 jalan", r is True, r); check("Jawaban sama persis dengan cara hitung v3.22.1", kini == lama, [(k, x) for k in kini for x in kini[k] if kini[k][x] != lama[k][x]])
r = jalan("90_v3230.sql"); r2 = jalan("90_v3230.sql"); check("Skrip 90 bisa diulang", r is True and r2 is True, (r, r2)); check("Sesudah dipasang lagi tetap sama", potret() == kini)
# tiga cacat yang ditemukan pemeriksaan statis
def pesan(s, a=None):
    try: c.execute(s, a); return ""
    except psycopg.Error as e: return str(e).split("\n")[0]
q("set lgip.bypass_guard='on'"); G = str(uuid.uuid4()); q("begin"); q("set local session_replication_role = replica"); q("insert into survey_files(id,project_id,assignment_id,file_name,format,bucket,storage_path,size_bytes,stage,peran,uploaded_by) select %s,project_id,id,'denah.dwg','DWG','raw-survey',%s,10,'raw','gambar',assigned_to from assignments where id=%s", (G, G, J[8])); q("commit"); q("set lgip.bypass_guard='off'")
as_(SH); r = pesan("select bagian_cek(%s,'gambar',true)", (J[8],)); sup(); check("Tombol Sesuai pada kelengkapan kiriman berjalan", r == "" and one("select hasil from job_bagian_cek where assignment_id=%s", (J[8],)) == "sesuai", r)
q("begin"); q("set local session_replication_role = replica"); q("delete from sesi_kerja"); q("insert into sesi_kerja(assignment_id,tahap,mulai) values (%s,'olah',now() - interval '20 days')", (J[8],)); q("commit"); r = pesan("select ingatkan_selesai((date_trunc('week', now() at time zone 'Asia/Jakarta') + interval '9 days 10 hours') at time zone 'Asia/Jakarta')"); check("Pengingat berjalan saat ada sesi olah terbuka", r == "", r)
as_(SH); DE = str(one("select desain_buka(%s::jsonb)", (json.dumps({"location_id": str(L[1]), "unsur": "GRD", "divisi": "Civil Engineering"}),))); sup(); EP = one("select coalesce(p.utm_epsg, crs_kenal(p.crs_horizontal)) from projects p join engineering_design d on d.project_id = p.id where d.id=%s", (DE,))
as_(SH); r = pesan("select desain_ajukan(%s::jsonb)", (json.dumps(dict(design_id=DE, tahap="konsep", epsg=EP)),)); sup(); check("Desain tanpa berkas ditolak dengan daftar kekurangan", "Belum lengkap: minimal satu berkas desain" in r, r)
kode = one("select prosrc from pg_proc where proname='desain_ajukan'"); check("Daftar kekurangan desain disusun dengan benar", "kr := kr || '" not in kode and kode.count("array_append(kr,") == 6)
if one("select count(*) from pg_available_extensions where name='plpgsql_check'"):
    q("create extension if not exists plpgsql_check"); X = q("""select p.proname f, k.message m, left(k.query, 90) q from pg_proc p join pg_language l on l.oid = p.prolang, lateral plpgsql_check_function_tb(p.oid, fatal_errors := false, other_warnings := false, performance_warnings := false, extra_warnings := false) k
      where l.lanname = 'plpgsql' and p.pronamespace = 'public'::regnamespace and p.prorettype <> 'trigger'::regtype and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e') and k.level = 'error' and k.message !~ '"_q" does not exist|vault\\.'"""); check("Tidak ada fungsi yang menunjuk tabel, kolom, atau fungsi yang tidak ada", not X, X)
# penggabungan skrip Portal
with tempfile.TemporaryDirectory() as d:
    import shutil
    shutil.copytree(os.path.join(AK, "web"), d + "/web"); shutil.copytree(os.path.join(AK, "field", "www"), d + "/field"); src = open(d + "/web/index.html", encoding="utf-8").read(); L0 = re.findall(r'<script src="([^"]+)"></script>', src[src.index('<script src="stage34.js">'):])
    g = [sys.executable, os.path.join(AK, "field", "tools", "gabung.py"), d + "/web"]; r = subprocess.run(g, capture_output=True, text=True); js = open(d + "/web/gabungan.js", encoding="utf-8").read(); isi = json.JSONDecoder().raw_decode(js[js.index("var L = ") + 8:])[0]
    check("Gabungan memuat semua skrip berurutan dan utuh", r.returncode == 0 and [x[0] for x in isi] == [x.replace("../", "") for x in L0] and all(x[1] == open(os.path.normpath(os.path.join(d, "web", y)), encoding="utf-8").read() for x, y in zip(isi, L0)), r.stderr)
    check("Halaman hanya meminta satu berkas gabungan", open(d + "/web/index.html", encoding="utf-8").read().count('<script src="gabungan.js"></script>') == 1); check("Susunan yang tidak dikenal menghentikan penerbitan", subprocess.run(g, capture_output=True).returncode != 0)
print(f"\nv3.23.0: {sum(R)}/{len(R)} LULUS"); sys.exit(0 if all(R) else 1)
