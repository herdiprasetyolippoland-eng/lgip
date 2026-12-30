"""LGIP v1.1.0 — status instrumen, alat terkunci pada satu job, data induk diubah Section Head."""
import sys, uuid, json, psycopg
exec(open(__file__.replace("test_v110", "test_v062")).read().split('JOB = "insert')[0])
JOB = "insert into assignments(id,title,object_name,job_type,category,assigned_to,team_member_ids,location_id,work_date,due_date,target_area_ha) values (%s,%s,%s,%s,%s,%s,%s,%s,current_date,current_date+3,1) returning 1"
def job(pic): i = uuid.uuid4(); as_user(U["sh"]); q(JOB, (i, "J", str(i)[:6], "topografi", "lapangan", pic, [], L["CRESTWD"])); return i
def cat(u, **k): as_user(u); k.setdefault("id", str(uuid.uuid4())); return one("select catat_aktivitas(%s::jsonb)", (json.dumps(k, default=str),))
def gagal(u, **k): as_user(u); k.setdefault("id", str(uuid.uuid4())); return fails("select catat_aktivitas(%s::jsonb)", (json.dumps(k, default=str),))
def rg1(e): sup(); return q("select e.status,e.condition,e.status_note,(select count(*) from equipment_usage where equipment_id=e.id and in_at is null) n,(select q.profile_id from equipment_usage u join personnel q on q.id=u.personnel_id where u.equipment_id=e.id and in_at is null) p from equipment e where id=%s", (e,))[0]
sup(); rg = one("select region_id from profiles where id=%s", (U["svk"],)); A, B = U["svk"], U["svk2"]; check("Dua PIC terhubung ke personel", one("select count(*) from personnel where profile_id = any(%s)", ([A, B],)) == 2)
al = [str(r["id"]) for r in q("select id from equipment where region_id=%s and equipment_usable(id) order by code limit 3", (rg,))]; e1, e2, e3 = al; kode = one("select code from equipment where id=%s", (e1,))
j1, j2 = job(A), job(B)
cat(A, assignment_id=j1, jenis="mulai", alat=[e1]); r = rg1(e1); check("Alat menjadi Digunakan", r["status"] == "in_use" and r["p"] == A, r)
as_user(B); v = q("select status_pakai,dipakai_oleh,dipakai_kode,bisa_dipilih from v_equipment_register where id=%s", (e1,))[0]; check("PIC lain melihat pemakai dan job", v["status_pakai"] == "Digunakan" and v["dipakai_oleh"] and v["dipakai_kode"] and v["bisa_dipilih"] is False, v)
m = gagal(B, assignment_id=j2, jenis="mulai", alat=[e1]); check("PIC lain ditolak", "sedang digunakan" in m and kode in m, m); sup(); check("Job yang ditolak tidak ikut mulai", one("select kerja->'lapangan'->>'mulai' from assignments where id=%s", (j2,)) is None)
m = gagal(B, assignment_id=j2, jenis="mulai", alat=[e2, e1]); check("Satu alat bentrok menolak semuanya", "sedang digunakan" in m and rg1(e2)["status"] == "available")
cat(B, assignment_id=j2, jenis="mulai", alat=[e2]); check("Alat lain bisa dipilih", rg1(e2)["p"] == B)
j3 = job(A); cat(A, assignment_id=j3, jenis="mulai", alat=[e1]); sup(); check("PIC yang sama boleh memakai alatnya di job lain miliknya", one("select assignment_id from equipment_usage where equipment_id=%s and in_at is null", (e1,)) == j3)
cat(A, assignment_id=j1, jenis="status", kegiatan="lanjut", progres=30); check("Status biasa tidak mengubah alat", rg1(e1)["n"] == 1)
check("Ganti ke alat orang lain ditolak", "sedang digunakan" in gagal(A, assignment_id=j3, jenis="status", kegiatan="Ganti alat", alat=[e2]))
check("Kerusakan wajib dijelaskan", "Jelaskan" in gagal(A, assignment_id=j3, jenis="status", kegiatan="Ganti alat", alat=[e3], alat_kondisi="rusak"))
cat(A, assignment_id=j3, jenis="status", kegiatan="Ganti alat", alat=[e3], alat_kondisi="perlu_servis", alat_catatan="tribrach longgar"); r = rg1(e1); check("Alat lama jadi Dalam perbaikan", r["status"] == "maintenance" and r["n"] == 0 and r["status_note"] == "tribrach longgar", r); check("Alat baru terkunci", rg1(e3)["p"] == A)
m = gagal(B, assignment_id=j2, jenis="status", kegiatan="Ganti", alat=[e1]); check("Alat dalam perbaikan tidak bisa dipilih", "Dalam perbaikan" in m, m)
as_user(A); check("PIC tidak bisa mengubah status alat", "tanggung jawab" in fails("select set_status_alat(%s,'available')", (e1,))); check("PIC tidak bisa melepas alat orang lain", "sedang digunakan" in fails("select kembalikan_alat(%s)", (e2,)))
check("Job berjalan: alat tidak dilepas diam-diam", "belum selesai" in fails("select kembalikan_alat(%s)", (e3,)))
cat(A, assignment_id=j3, jenis="selesai", kegiatan="Selesai ukur"); check("Belum dikembalikan: tetap terkunci", rg1(e3)["status"] == "in_use"); as_user(A); q("select kembalikan_alat(%s,'baik')", (e3,)); check("PIC mengembalikan: tersedia lagi", rg1(e3)["status"] == "available")
cat(B, assignment_id=j2, jenis="selesai", kegiatan="Selesai ukur", alat_kondisi="baik"); check("Job Selesai sekaligus mengembalikan", rg1(e2)["status"] == "available" and rg1(e2)["n"] == 0); sup(); check("Data Processing tahu alat kembali", "dikembalikan, kondisi baik" in (one("select body from notifications where kind='ukur_selesai' and assignment_id=%s limit 1", (j2,)) or ""))
cat(A, assignment_id=j1, jenis="status", kegiatan="pakai e2", alat=[e2]); m = gagal(B, assignment_id=j2, jenis="mulai", alat=[e2]); check("Mulai lagi dengan alat lama yang sudah dipakai orang lain ditolak", "sedang digunakan" in m, m)
# Data Processing dan Section Head
as_user(U["dpk1"]); check("Kalibrasi wajib isi lembaga", "lembaga" in fails("select set_status_alat(%s,'calibration')", (e3,))); q("select set_status_alat(%s,'calibration','Lab BIG',current_date+7)", (e3,)); r = rg1(e3); check("Proses kalibrasi", r["status"] == "calibration"); check("Alat dikalibrasi tidak bisa dipilih", "Proses kalibrasi" in gagal(B, assignment_id=j2, jenis="mulai", alat=[e3]))
as_user(U["sh"]); q("insert into equipment_calibrations(equipment_id,calibrated_on,valid_until,institution) values (%s,current_date,current_date+365,'Lab BIG') returning 1", (e3,)); check("Sertifikat dicatat: Tersedia lagi", rg1(e3)["status"] == "available")
as_user(U["dpk1"]); q("select set_status_alat(%s,'broken','jatuh')", (e2,)); r = rg1(e2); check("Rusak saat dipakai: pemakaian ditutup", r["status"] == "broken" and r["condition"] == "rusak" and r["n"] == 0, r); as_user(U["dpk1"]); q("select set_status_alat(%s,'available',null)", (e2,)); check("Alat kembali siap pakai", rg1(e2)["status"] == "available" and rg1(e2)["condition"] == "baik")
as_user(U["sh"]); check("Digunakan tidak bisa diisi manual", "terisi sendiri" in fails("update equipment set status='in_use' where id=%s returning 1", (e2,)))
cat(A, assignment_id=j1, jenis="status", kegiatan="pakai e2", alat=[e2]); as_user(U["sh"]); q("update assignments set assigned_to=%s where id=%s returning 1", (B, j1)); cat(B, assignment_id=j1, jenis="mulai", alat=[e2]); check("PIC diganti: alat job yang sama ikut", rg1(e2)["p"] == B and rg1(e2)["n"] == 1)
as_user(U["sh"]); q("update assignments set status='cancelled' where id=%s returning 1", (j1,)); check("Job dibatalkan: alat bebas", rg1(e2)["status"] == "available")
# data induk
TB = {"ref_area": "name", "regions": "coverage", "ref_division": "name", "ref_job_bagian": "ket", "survey_code_dictionary": "example", "alert_rules": "name", "qaqc_rules": "name", "kpi_targets": "label", "ref_sow": "name", "ref_job_status": "meaning", "ref_role": "name", "ref_job_type": "output", "survey_code_alias": "code", "software_licenses": "notes", "personnel": "work_area", "ref_location": "name", "equipment": "notes"}
for t, kl in TB.items():
    as_user(U["sh"]); n0 = one("select count(*) from audit_log where table_name=%s", (t,)); set_ = f"{kl}={kl}||' '" if t != "survey_code_alias" else "attrs='{\"x\":\"1\"}'"
    if t in ("equipment", "software_licenses", "personnel"): set_ = f"{kl}='uji'"
    if t == "ref_job_bagian": set_ = "ket=coalesce(ket,'')||' '"
    if t in ("survey_code_dictionary",): set_ = "example=coalesce(example,'')||' '"
    if t == "ref_job_type": set_ = "output=coalesce(output,'')||' '"
    x = q(f"update {t} set {set_} where ctid=(select ctid from {t} limit 1) returning 1"); n1 = one("select count(*) from audit_log where table_name=%s", (t,)); check(f"Section Head ubah {t}, tercatat", len(x) == 1 and n1 == n0 + 1, (len(x), n0, n1))
    for u in ("dpk1", "svk"):
        if t == "survey_code_alias" and u == "dpk1": continue
        as_user(U[u]); check(f"{u} tidak bisa ubah {t}", len(q(f"update {t} set {set_} where ctid=(select ctid from {t} limit 1) returning 1")) == 0)
c.rollback(); print("HASIL v1.1.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
