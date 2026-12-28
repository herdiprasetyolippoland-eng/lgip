"""Uji v2.8.1: Section Head membatalkan, memulihkan dan menghapus job; peran lain tidak; job berdata tidak bisa dihapus (rollback)."""
import os, uuid, sys, json, datetime as dt
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
J = {}; as_user(U["sh"])
wo = one("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values ('wo uji batal','LAC','B','WB',%s) returning id", (L["CRESTWD"],))
for n in "abcd":
    J[n] = uuid.uuid4(); q("insert into assignments(id,title,object_name,job_type,assigned_to,location_id,target_area_ha,due_date,work_order_id) values (%s,%s,%s,'topografi',%s,%s,1,'2026-12-30',%s)", (J[n], "job " + n, n, U["svk"], L["CRESTWD"], wo if n == "a" else None))
kode = {n: one("select job_code from assignments where id=%s", (J[n],)) for n in J}
check("Work order menjadi diproses saat job dibuat", one("select status from work_orders where id=%s", (wo,)) == "diproses")
# ---- batal ----
check("Alasan pembatalan wajib", "Alasan" in fails("select batal_job(%s,%s)", (J["a"], "  ")))
as_user(U["svk"]); check("PIC tidak bisa membatalkan job", "Section Head" in fails("select batal_job(%s,%s)", (J["a"], "salah lokasi")))
check("PIC tidak bisa menghapus job", "Section Head" in fails("select hapus_job(%s,%s)", (J["a"], "salah lokasi")))
as_user(U["dpk1"]); check("Data Processing tidak bisa membatalkan atau menghapus job", "Section Head" in fails("select batal_job(%s,%s)", (J["a"], "salah lokasi")) and "Section Head" in fails("select hapus_job(%s,%s)", (J["a"], "salah lokasi")))
as_user(U["sh"]); q("select batal_job(%s,%s)", (J["a"], "salah lokasi, diganti job lain")); r = q("select status::text s, batal_alasan, batal_oleh, batal_dari, on_hold from assignments where id=%s", (J["a"],))[0]
check("Section Head membatalkan job: status, alasan dan pelaku tercatat", r["s"] == "cancelled" and r["batal_alasan"] == "salah lokasi, diganti job lain" and r["batal_oleh"] == U["sh"] and r["batal_dari"] == "planned", r)
check("Job yang dibatalkan hilang dari papan aktif, tercatat sebagai Dibatalkan", one("select step from v_job_board where id=%s", (J["a"],)) == "batal")
check("Work order kembali ke baru bila tidak ada job lain", one("select status from work_orders where id=%s", (wo,)) == "baru")
sup(); check("PIC diberi tahu pembatalan beserta alasannya", one("select count(*) from notifications where assignment_id=%s and kind='job_batal' and user_id=%s and body like %s", (J["a"], U["svk"], "%salah lokasi%")) == 1)
as_user(U["sh"]); check("Job yang sudah dibatalkan tidak bisa dibatalkan lagi", "sudah dibatalkan" in fails("select batal_job(%s,%s)", (J["a"], "ulang lagi")))
# ---- pulih ----
q("select pulih_job(%s)", (J["a"],)); r = q("select status::text s, batal_alasan, batal_at from assignments where id=%s", (J["a"],))[0]
check("Section Head memulihkan job yang dibatalkan", r["s"] == "planned" and r["batal_alasan"] is None and r["batal_at"] is None and one("select status from work_orders where id=%s", (wo,)) == "diproses", r)
check("Job yang tidak dibatalkan tidak bisa dipulihkan", "tidak sedang dibatalkan" in fails("select pulih_job(%s)", (J["b"],)))
# ---- hapus ----
check("Alasan penghapusan wajib", "Alasan" in fails("select hapus_job(%s,%s)", (J["b"], "x")))
q("select hapus_job(%s,%s)", (J["b"], "job ganda, salah input")); sup()
check("Section Head menghapus job tanpa data kerja", one("select count(*) from assignments where id=%s", (J["b"],)) == 0)
a = q("select action, old_data->>'batal_alasan' al, old_data->>'job_code' kd from audit_log where table_name='assignments' and row_id=%s and action='DELETE'", (str(J["b"]),))
check("Penghapusan tercatat di jejak audit beserta alasan dan kode job", len(a) == 1 and a[0]["al"] == "DIHAPUS: job ganda, salah input" and a[0]["kd"] == kode["b"], a)
check("PIC diberi tahu job dihapus", one("select count(*) from notifications where user_id=%s and title=%s", (U["svk"], "Job " + kode["b"] + " dihapus")) == 1)
# job berdata: laporan harian
terima(); as_user(U["svk"]); q("insert into field_reports(assignment_id,user_id,report_date,activities,progress_pct) values (%s,%s,current_date,'ukur',10)", (J["c"], U["svk"]))
as_user(U["sh"]); x = fails("select hapus_job(%s,%s)", (J["c"], "salah job, hapus saja"))
check("Job yang sudah punya data kerja tidak bisa dihapus, hanya dibatalkan", "laporan harian" in x and "Batalkan saja" in x and one("select count(*) from assignments where id=%s", (J["c"],)) == 1, x)
q("select batal_job(%s,%s)", (J["c"], "proyek ditunda manajemen")); sup(); check("Job berdata bisa dibatalkan dan laporannya tetap ada", one("select status::text from assignments where id=%s", (J["c"],)) == "cancelled" and one("select count(*) from field_reports where assignment_id=%s", (J["c"],)) == 1)
as_user(U["sh"]); q("select batal_job(%s,%s)", (J["d"], "dibatalkan pemohon")); q("select hapus_job(%s,%s)", (J["d"], "sudah dibatalkan, dibersihkan")); sup(); check("Job yang dibatalkan dan tanpa data bisa dihapus", one("select count(*) from assignments where id=%s", (J["d"],)) == 0)
# job selesai
q("set local lgip.bypass_guard='on'"); q("update assignments set submit_note='tanpa data, uji', status='approved' where id=%s", (J["a"],)); q("set local lgip.bypass_guard='off'"); as_user(U["sh"])
check("Job yang sudah selesai tidak bisa dibatalkan atau dihapus", "sudah selesai" in fails("select batal_job(%s,%s)", (J["a"], "coba batalkan")) and "sudah selesai" in fails("select hapus_job(%s,%s)", (J["a"], "coba hapus")))
sup(); check("Tanpa login fungsi tidak bisa dipanggil", not one("select has_function_privilege('anon','batal_job(uuid,text)','execute') or has_function_privilege('anon','hapus_job(uuid,text)','execute') or has_function_privilege('anon','pulih_job(uuid)','execute')"))
as_user(U["svk"]); check("PIC tidak bisa menghapus baris job langsung dari tabel", (q("delete from assignments where id=%s", (J["c"],)), one("select count(*) from assignments where id=%s", (J["c"],)))[1] == 1)
c.rollback(); print("HASIL v2.8.1: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
