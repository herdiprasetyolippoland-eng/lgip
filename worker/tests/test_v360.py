"""Uji v3.6.0 (paket 2.2): prioritas dari Data induk, kolom hitungan job dijaga, pemeriksaan dan penyamaan kolom (rollback)."""
import os, uuid, sys, json
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
def anon(): q("reset role"); q("select set_config('request.jwt.claim.sub','',true)"); q("set local role anon")
as_user(U["sh"]); WO = one("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values ('wo360','LAC','B','W360',%s) returning id", (L["CRESTWD"],))
def job(klas="TOP", objek="TPO", tipe="SM", **k):
    as_user(U["sh"]); j = uuid.uuid4(); d = dict(id=j, title="judul bebas", assigned_to=U["svk"], location_id=L["CRESTWD"], work_order_id=WO, klas=klas, tipe=tipe, objek=objek, bagian="uji", work_date="2027-01-04", due_date="2027-01-15", **k)
    q(f"insert into assignments({','.join(d)}) values ({','.join(['%s']*len(d))}) returning 1", tuple(d.values())); return j
def baca(j): sup(); return q("select * from assignments where id=%s", (j,))[0]
sup(); check("Migrasi 70 tercatat", one("select count(*) from skema_migrasi where nomor = 70") == 1)
K = {r["kode"]: r["prioritas"] for r in q("select kode, prioritas from ref_job_opsi where grup='klasifikasi'")}
check("Prioritas klasifikasi: ORIG P2, lainnya tetap", K == {"LAC": 1, "MPL": 1, "TOP": 2, "DBS": 2, "ORIG": 2, "ENG": 3, "PROJ": 4}, K)
check("Arti ORIG tertulis dan membedakannya dari MC(0) dan opname", "belum punya data lapangan" in one("select ket from ref_job_opsi where kode='ORIG'") and "opname" in one("select ket from ref_job_opsi where kode='ORIG'"))
J = {k: job(k) for k in K}; check("Tiap klasifikasi menghasilkan prioritas job yang benar", {k: baca(j)["prio"] for k, j in J.items()} == K, {k: baca(j)["prio"] for k, j in J.items()})
j = job("PROJ", prio=1, object_name="salah", job_type="batas", location_text="bukan blok"); a = baca(j)
check("Isian yang sengaja berbeda diganti hitungan", (a["prio"], a["object_name"], a["job_type"]) == (4, "Topografi Original uji", "topografi") and a["location_text"] != "bukan blok" and a["title"].endswith("Topografi Original uji"), (a["prio"], a["object_name"], a["job_type"], a["location_text"], a["title"]))
as_user(U["sh"]); q("update assignments set prio=1, job_type='batas', object_name='ganti', title='ganti', location_text='ganti' where id=%s returning 1", (j,)); b = baca(j)
check("Diubah langsung: tetap mengikuti hitungan", all(a[k] == b[k] for k in ("prio", "job_type", "object_name", "title", "location_text", "job_code")), {k: (a[k], b[k]) for k in ("prio", "job_type", "object_name", "title", "location_text")})
as_user(U["sh"]); q("update assignments set klas='LAC' where id=%s returning 1", (j,)); check("Klasifikasi diganti: prioritas ikut", baca(j)["prio"] == 1)
print("== Tenggat ==")
j = job(durasi_hari=3); a = baca(j); hk = lambda n: str(one("select hari_kerja_ke('2027-01-04', %s, false)", (n,))); check("Tenggat dihitung dari lama pekerjaan", str(a["due_date"]) == hk(3) and hk(3) != "2027-01-15", a["due_date"])
as_user(U["sh"]); q("update assignments set due_date='2027-01-20' where id=%s returning 1", (j,)); a = baca(j); check("Tenggat diganti langsung: berlaku, lama pekerjaan dilepas", str(a["due_date"]) == "2027-01-20" and a["durasi_hari"] is None, (a["due_date"], a["durasi_hari"]))
as_user(U["sh"]); q("update assignments set durasi_hari=5 where id=%s returning 1", (j,)); a = baca(j); check("Lama diisi lagi: tenggat dihitung", str(a["due_date"]) == hk(5) and a["durasi_hari"] == 5, a["due_date"])
as_user(U["sh"]); q("update assignments set durasi_hari=null, due_date='2027-02-01' where id=%s returning 1", (j,)); check("Cara Portal (lama dikosongkan bersama tenggat) tetap jalan", str(baca(j)["due_date"]) == "2027-02-01")
print("== Data induk ==")
sel = J["ENG"]; sup(); q("alter table assignments disable trigger trg_job_finish_guard"); q("update assignments set status='approved' where id=%s returning 1", (sel,)); q("alter table assignments enable trigger trg_job_finish_guard"); jalan = job("ENG"); kode = baca(jalan)["job_code"]
as_user(U["sh"]); q("update ref_job_opsi set prioritas=1 where kode='ENG' returning 1"); check("Prioritas di Data induk diganti: job berjalan ikut, job selesai tetap, kode tetap", baca(jalan)["prio"] == 1 and baca(sel)["prio"] == 3 and baca(jalan)["job_code"] == kode, (baca(jalan)["prio"], baca(sel)["prio"]))
sup(); check("Papan job memakai prioritas yang sama", q("select prio from v_job_board where id=%s", (jalan,))[0]["prio"] == 1 and q("select prio from v_job_board where id=%s", (sel,))[0]["prio"] == 3)
as_user(U["sh"]); x = fails("select opsi_baru('klasifikasi','Estate Baru','ESB')"); y = one("select opsi_baru('klasifikasi','Estate Baru','ESB',null,3)"); z = fails("update ref_job_opsi set prioritas=null where kode='TOP' returning 1"); w = fails("update ref_job_opsi set prioritas=2 where grup='object' and kode='TPO' returning 1")
check("Klasifikasi baru wajib berprioritas; object tidak boleh punya prioritas", "wajib diberi prioritas" in x and y == "ESB" and z and w, (x, y, z, w)); check("Type dan object baru tetap tanpa prioritas", one("select opsi_baru('object','Jalan Uji')") is not None)
check("Job dengan klasifikasi baru: P3", baca(job("ESB"))["prio"] == 3)
print("== Pemeriksaan ==")
as_user(U["sh"]); D = one("select job_kolom_periksa()"); check("Semula semua sama, kecuali job selesai yang memang tidak diubah", all(not b["berjalan"] for b in D["beda"]) and D["job"] >= 10, D["beda"][:4])
q("update ref_job_opsi set nama='Topografi Asli' where grup='object' and kode='TPO' returning 1"); D = one("select job_kolom_periksa()"); n = [b for b in D["beda"] if b["berjalan"]]; check("Nama object diganti: perbedaan ditemukan pada Object dan Judul", {b["kolom"] for b in n} == {"Object", "Judul"} and len(n) >= 10, n[:3])
kd = {r["id"]: r["job_code"] for r in q("select id, job_code from assignments")}; r = one("select job_kolom_samakan()"); check("Disamakan: job berjalan bersih, kode job tidak berubah", r["dibetulkan"] >= 5 and not [b for b in r["sisa"] if b["berjalan"]] and kd == {x["id"]: x["job_code"] for x in q("select id, job_code from assignments")}, r)
check("Job selesai tidak ikut diubah", baca(sel)["object_name"] == "Topografi Original uji")
x = {}
for u in ("svk", "dpk1"): as_user(U[u]); x[u] = (fails("select job_kolom_periksa()"), fails("select job_kolom_samakan()"))
anon(); x["tamu"] = (fails("select job_kolom_periksa()"), fails("select job_kolom_samakan()")); sup(); check("Peran lain dan tamu ditolak", all(a and b for a, b in x.values()), x)
c.rollback(); print("HASIL v3.6.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
