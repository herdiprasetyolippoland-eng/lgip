"""Uji v3.3.1: laporan harian Data Processing sebagai catatan harian saja (jam baku 8, angka hasil job tidak dibawa; rollback)."""
import os, uuid, sys, json
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
def anon(): q("reset role"); q("select set_config('request.jwt.claim.sub','',true)"); q("set local role anon")
sup(); s = one("select value from app_setting where key='jam_kerja'")
check("Migrasi 65 tercatat dan jam kerja baku tersimpan: 08.30 sampai 17.30, istirahat 12.00 sampai 13.00, 8 jam", one("select count(*) from skema_migrasi where nomor = 65") == 1 and s == {"mulai": "08:30", "selesai": "17:30", "istirahat_mulai": "12:00", "istirahat_selesai": "13:00", "jam": 8}, s)
def harian(tgl, jam, titik=700, berkas=3):
    as_user(U["dpk1"]); i = uuid.uuid4(); x = fails("insert into dp_daily_reports(client_id,user_id,report_date,activities,work_hours,points_processed,files_processed) values (%s,%s,%s,'uji 331',%s,%s,%s) returning 1", (i, U["dpk1"], tgl, jam, titik, berkas)); sup()
    r = q("select work_hours, points_processed, files_processed, status from dp_daily_reports where client_id=%s", (i,)); return x, (r[0] if r else None), i
x, r, i1 = harian("2031-02-03", 8)
check("Laporan harian dengan 700 titik dan 3 berkas: tersimpan sebagai 0 titik dan 0 berkas", x == "" and r["points_processed"] == 0 and r["files_processed"] == 0 and float(r["work_hours"]) == 8, (x, r))
x, r, i2 = harian("2031-02-04", None)
check("Jam kerja kosong diisi jam baku 8", x == "" and float(r["work_hours"]) == 8, (x, r))
x, _, _ = harian("2031-02-05", 8.5); y, r, _ = harian("2031-02-06", 4)
check("Lembur tidak dihitung: 8,5 jam ditolak dengan petunjuk melanjutkan hari kerja berikutnya; 4 jam diterima", "paling banyak 8 jam" in x and "hari kerja berikutnya" in x and y == "" and float(r["work_hours"]) == 4, (x, y, r))
sup(); q("update app_setting set value = jsonb_set(value, '{jam}', '7') where key='jam_kerja' returning 1"); x, r, _ = harian("2031-02-07", None); q("update app_setting set value = jsonb_set(value, '{jam}', '8') where key='jam_kerja' returning 1")
check("Jam baku mengikuti pengaturan bila diubah Section Head", float(r["work_hours"]) == 7, r)
sup(); q("insert into ref_libur(tanggal, nama) values ('2031-02-10', 'Libur uji 331') on conflict do nothing"); as_user(U["dpk1"])
a1 = one("select hari_kerja_berikut(%s, '2031-02-07')", (U["dpk1"],)); a2 = one("select hari_kerja_berikut(%s, '2031-02-05')", (U["dpk1"],)); x = fails("select hari_kerja_berikut(%s, '2031-02-07')", (U["svk"],)); sup()
check("Hari kerja berikutnya: Jumat 7 Februari 2031 berlanjut ke Selasa 11 (melewati Sabtu, Minggu, dan libur Senin); Rabu ke Kamis", str(a1) == "2031-02-11" and str(a2) == "2031-02-06", (a1, a2))
check("Hari kerja berikutnya hanya untuk diri sendiri atau Section Head", "diri sendiri" in x, x)
as_user(U["sh"]); a3 = one("select hari_kerja_berikut(%s, '2031-02-07')", (U["dpk1"],)); sup(); check("Section Head boleh menanyakan untuk anggota tim", str(a3) == "2031-02-11", a3)
rid = one("select id from dp_daily_reports where client_id=%s", (i1,)); as_user(U["sh"]); x = fails("select decide('dp_daily_report', %s, 'approved', null)", (rid,)); sup(); r = q("select status, points_processed from dp_daily_reports where client_id=%s", (i1,))[0]
check("Section Head menyetujui laporan harian seperti biasa", x == "" and r["status"] == "approved" and r["points_processed"] == 0, (x, r))
anon(); a = fails("select dp_harian_murni()"); as_user(U["dpk1"]); b = fails("select dp_harian_murni()"); sup()
check("Fungsi pemicu tidak bisa dipanggil tamu maupun pengguna login", a != "" and b != "", (a, b))
c.rollback(); print("HASIL v3.3.1: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
