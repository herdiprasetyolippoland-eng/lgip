"""Uji v3.3.0: laporan pengolahan ditolak bila data ukur mentah belum diperiksa QA/QC server; jam kerja laporan harian dibatasi (rollback)."""
import os, uuid, sys, json
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
def anon(): q("reset role"); q("select set_config('request.jwt.claim.sub','',true)"); q("set local role anon")
def job(nama):
    as_user(U["sh"]); wo = one("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values (%s,'LAC','B','W330',%s) returning id", ("wo " + nama, L["CRESTWD"]))
    j = uuid.uuid4(); q("insert into assignments(id,title,object_name,job_type,assigned_to,location_id,target_area_ha,due_date,work_order_id) values (%s,%s,'x','topografi',%s,%s,1,'2030-12-30',%s)", (j, nama, U["svk"], L["CRESTWD"], wo))
    sup(); q("update assignments set kerja=coalesce(kerja,'{}')||'{\"setuju\":{\"at\":\"2026-12-30\"}}' where id=%s returning 1", (j,)); return j, one("select project_id from assignments where id=%s", (j,))
def berkas(j, pid, nama, fmt, peran="ukur", stage="raw", induk=None, h=None):
    sup(); f = uuid.uuid4(); q("insert into survey_files(id,project_id,assignment_id,handover_id,parent_file_id,file_name,format,storage_path,size_bytes,stage,peran) values (%s,%s,%s,%s,%s,%s,%s,%s,1000,%s,%s) returning 1", (f, pid, j, h, induk, nama, fmt, f"u330/{f}", stage, peran)); return f
def lapor(j, pid, u="dpk1"):
    sup(); q("update assignments set kerja=coalesce(kerja,'{}')||'{\"setuju\":{\"at\":\"2026-12-30\"}}' where id=%s returning 1", (j,)); as_user(U[u]); x = fails("insert into processing_reports(id,project_id,assignment_id,summary,issues,submitted_by,alasan_kurang) values (%s,%s,%s,'uji 330','belum ada berkas, uji',%s,'uji') returning 1", (uuid.uuid4(), pid, j, U[u])); sup(); return x

print("== Gerbang laporan pengolahan ==")
sup(); check("Migrasi 64 tercatat", one("select count(*) from skema_migrasi where nomor = 64") == 1)
j, pid = job("mentah belum diperiksa"); r = berkas(j, pid, "ukur.csv", "CSV"); x = lapor(j, pid)
check("Data ukur mentah CSV belum diperiksa: laporan ditolak dengan nama berkas dan petunjuk", "belum diperiksa QA/QC server" in x and "ukur.csv" in x and "Ruang Olah" in x, x)
v = berkas(j, pid, "ukur_olah.csv", "CSV", stage="processed", induk=r); x = lapor(j, pid)
check("Sudah ada versi olah tetapi belum lolos QA/QC: tetap ditolak", "belum diperiksa QA/QC server" in x, x)
sup(); q("update survey_files set stage = 'validated' where id=%s returning 1", (v,)); x = lapor(j, pid)
check("Versi olah lolos QA/QC: laporan diterima", x == "", x)
j, pid = job("dilepas"); r = berkas(j, pid, "lepas.txt", "TXT"); x = lapor(j, pid); sup(); q("update survey_files set qa_release_at = now(), qa_release_by = %s, qa_release_note = 'uji' where id=%s returning 1", (U["sh"], r)); y = lapor(j, pid)
check("Berkas mentah yang dilepas Section Head dengan alasan: laporan diterima", x != "" and y == "", (x, y))
j, pid = job("bukan tabel titik"); berkas(j, pid, "gambar.dwg", "DWG"); berkas(j, pid, "awan.las", "LAS"); berkas(j, pid, "batas.kml", "KML"); x = lapor(j, pid)
check("Job tanpa berkas tabel titik (DWG, LAS, KML): tidak ditahan gerbang ini", x == "", x)
j, pid = job("titik rencana"); berkas(j, pid, "rencana.csv", "CSV", peran="rencana"); x = lapor(j, pid)
check("Titik rencana bukan data ukur: tidak ditahan", x == "", x)
j, pid = job("kiriman dikembalikan"); as_user(U["svk"]); sup()
h = uuid.uuid4(); q("insert into data_handovers(id,project_id,assignment_id,from_user,kind,status,points_count) values (%s,%s,%s,%s,'data_lapangan','dikirim',10) returning 1", (h, pid, j, U["svk"])); q("update data_handovers set status = 'dikembalikan' where id=%s returning 1", (h,)); st = one("select status from data_handovers where id=%s", (h,)); q("update assignments set kerja=coalesce(kerja,'{}')||'{\"setuju\":{\"at\":\"2026-12-30\"}}' where id=%s returning 1", (j,)); berkas(j, pid, "kembali.csv", "CSV", h=h); x = lapor(j, pid)
check("Berkas dari kiriman yang dikembalikan tidak ikut menahan", st == "dikembalikan" and x == "", (st, x))
sup(); q("update data_handovers set status = 'diterima' where id=%s returning 1", (h,)); x = lapor(j, pid)
check("Kiriman yang sama setelah diterima: menahan laporan", "kembali.csv" in x, x)
j, pid = job("sistem"); berkas(j, pid, "s.csv", "CSV"); sup(); x = fails("insert into processing_reports(id,project_id,assignment_id,summary,issues,submitted_by) values (%s,%s,%s,'sistem','uji',%s) returning 1", (uuid.uuid4(), pid, j, U["dpk1"]))
check("Mode sistem (tanpa pengguna) tidak ditahan, seperti sebelumnya", x == "", x)
as_user(U["dpk1"]); x = fails("insert into processing_reports(id,project_id,summary,issues,submitted_by) values (%s,%s,'tanpa job','uji',%s) returning 1", (uuid.uuid4(), pid, U["dpk1"])); sup()
check("Laporan tanpa job tidak diperiksa gerbang baru", "belum diperiksa QA/QC server" not in x, x)

print("== Jam kerja laporan harian ==")
def harian(jam, tgl): as_user(U["dpk1"]); x = fails("insert into dp_daily_reports(client_id,user_id,report_date,activities,work_hours) values (%s,%s,%s,'uji',%s) returning 1", (uuid.uuid4(), U["dpk1"], tgl, jam)); sup(); return x
x = harian(24, "2030-01-02"); y = harian(16.5, "2030-01-03"); z = harian(8, "2030-01-04"); w = harian(None, "2030-01-05")
check("24 jam dan 16,5 jam ditolak dengan pesan; 8 jam dan kosong diterima", "paling banyak" in x and "paling banyak" in y and z == "" and w == "", (x, y, z, w))
sup(); q("alter table dp_daily_reports disable trigger trg_jam_wajar"); q("insert into dp_daily_reports(client_id,user_id,report_date,activities,work_hours) values (%s,%s,'2030-01-06','lama',24) returning 1", (uuid.uuid4(), U["dpk1"])); q("alter table dp_daily_reports enable trigger trg_jam_wajar")
x = fails("update dp_daily_reports set activities = 'lama, diubah' where report_date = '2030-01-06' returning 1"); y = fails("update dp_daily_reports set work_hours = 20 where report_date = '2030-01-06' returning 1"); z = fails("update dp_daily_reports set work_hours = 8 where report_date = '2030-01-06' returning 1")
check("Baris lama 24 jam tetap bisa diubah isinya; jam hanya bisa diganti ke nilai yang wajar", x == "" and "paling banyak" in y and z == "", (x, y, z))

print("== Hak ==")
anon(); a = [fails("select report_gate()"), fails("select dp_jam_wajar()")]; as_user(U["dpk1"]); b = [fails("select report_gate()"), fails("select dp_jam_wajar()")]; sup()
check("Fungsi pemicu tidak bisa dipanggil tamu maupun pengguna login", all(a) and all(b), (a, b))
c.rollback(); print("HASIL v3.3.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
