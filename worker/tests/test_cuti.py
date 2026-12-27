"""Uji cuti dan ketidakhadiran: Section Head bisa mencatat, mengubah, dan menghapus; peran lain tidak (rollback)."""
import os, uuid, sys, json, datetime as dt
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
hari = one("select (now() at time zone 'Asia/Jakarta')::date"); H = lambda n: hari + dt.timedelta(days=n)
as_user(U["sh"]); i = one("insert into leaves(profile_id,kind,start_date,end_date,note) values (%s,'cuti',%s,%s,'salah tanggal') returning id", (U["svk"], H(1), H(3)))
check("Section Head mencatat ketidakhadiran", i is not None)
q("update leaves set end_date=%s, kind='sakit', note='diperbaiki' where id=%s", (H(2), i)); r = q("select kind, end_date, note, created_by from leaves where id=%s", (i,))[0]
check("Section Head memperbaiki catatan (jenis, tanggal, keterangan)", r["kind"] == "sakit" and r["end_date"] == H(2) and r["note"] == "diperbaiki" and r["created_by"] == U["sh"], r)
check("Tanggal selesai sebelum mulai ditolak database", fails("update leaves set end_date=%s where id=%s", (H(-5), i)) != "")
check("Jenis di luar daftar ditolak database", fails("update leaves set kind='bolos' where id=%s", (i,)) != "")
sup(); q("update profiles set active=false where id=%s", (U["svk"],)); as_user(U["sh"]); q("update leaves set note='orang sudah nonaktif' where id=%s", (i,)); check("Catatan orang yang akunnya nonaktif tetap bisa diperbaiki", one("select note from leaves where id=%s", (i,)) == "orang sudah nonaktif"); sup(); q("update profiles set active=true where id=%s", (U["svk"],))
as_user(U["svk"]); check("PIC melihat catatannya sendiri", one("select count(*) from leaves where id=%s", (i,)) == 1); q("update leaves set note='diubah PIC' where id=%s", (i,)); q("delete from leaves where id=%s", (i,))
as_user(U["svc"]); lihat = one("select count(*) from leaves where id=%s", (i,))
as_user(U["dpk1"]); q("update leaves set note='diubah DP' where id=%s", (i,)); q("delete from leaves where id=%s", (i,)); m = fails("insert into leaves(profile_id,kind,start_date,end_date) values (%s,'cuti',%s,%s)", (U["dpk1"], H(1), H(1)))
sup(); r = q("select note from leaves where id=%s", (i,)); check("PIC dan Data Processing tidak bisa mengubah, menghapus, atau mencatat", len(r) == 1 and r[0]["note"] == "orang sudah nonaktif" and m != "", (r, m)); check("PIC lain tidak melihat catatan orang lain", lihat == 0, lihat)
check("Perubahan tercatat di jejak audit", one("select count(*) from audit_log where table_name='leaves' and row_id=%s", (str(i),)) >= 3, one("select count(*) from audit_log where table_name='leaves'"))
as_user(U["sh"]); q("delete from leaves where id=%s", (i,)); sup(); check("Section Head menghapus catatan", one("select count(*) from leaves where id=%s", (i,)) == 0)
c.rollback(); print("HASIL cuti: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
