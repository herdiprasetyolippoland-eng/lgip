"""Uji v2.8.2: ID instrumen = jenis alat dan nomor seri (rollback)."""
import os, uuid, sys, json, datetime as dt
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
sup(); lkc = reg["LKC"]
check("Instrumen bernomor seri: ID lama bernomor urut sudah berganti, ID lama tersimpan", one("select count(*) from equipment where serial_no is not null and serial_no !~* '^INS-' and code ~ '^INS-'") == 0 and one("select count(*) from equipment where code_lama ~ '^INS-.*-[0-9]{2}$' and code like '%%-' || seri_rapi(serial_no) and code !~ '^INS-'") >= 10 and one("select code = 'GNSS-S850-' || seri_rapi(serial_no) from equipment where code_lama = 'INS-LKC-GNSS-01'") and one("select code = 'TOPCON-ES105-' || seri_rapi(serial_no) from equipment where code_lama = 'INS-CKR-TS-01'"))
check("Instrumen tanpa nomor seri tetap memakai ID lamanya", one("select count(*) from equipment where serial_no is null and (code !~ '^INS-' or code_lama is not null)") == 0)
e = one("select id from equipment where serial_no is null and kind = 'DRONE' and region_id = %s limit 1", (lkc,)); lama = one("select code from equipment where id=%s", (e,)); pakai = one("select count(*) from equipment_usage where equipment_id=%s", (e,))
as_user(U["sh"]); q("update equipment set serial_no = ' 3n3-bj 77x ' where id=%s", (e,)); r = q("select code, code_lama from equipment where id=%s", (e,))[0]
check("Mengisi nomor seri mengganti ID sendiri (huruf besar, tanpa spasi dan tanda baca)", r["code"] == "DJI-MAVICAIR2-3N3BJ77X" and r["code_lama"] == lama, r)
q("update equipment set serial_no = 'ZZ-900' where id=%s", (e,)); q("update equipment set kind = 'GNSS' where id=%s", (e,)); kj = one("select code from equipment where id=%s", (e,)); q("update equipment set kind = 'DRONE' where id=%s", (e,)); r = q("select code, code_lama from equipment where id=%s", (e,))[0]
q("update equipment set model = 'Mavic 3E' where id=%s", (e,)); km = one("select code from equipment where id=%s", (e,)); q("update equipment set model = 'Mavic Air 2' where id=%s", (e,)); r = q("select code, code_lama from equipment where id=%s", (e,))[0]
check("Mengoreksi tipe mengikutkan ID", km == "DJI-MAVIC3E-ZZ900", km)
check("Mengoreksi nomor seri atau jenis mengikutkan ID; ID lama pertama tetap tersimpan", r["code"] == "DJI-MAVICAIR2-ZZ900" and kj == "GNSS-MAVICAIR2-ZZ900" and r["code_lama"] == lama, (r, kj))
q("update equipment set notes = 'catatan', code = '' where id=%s", (e,)); check("Perubahan lain, juga ID yang dikosongkan, tidak mengubah ID", one("select code from equipment where id=%s", (e,)) == "DJI-MAVICAIR2-ZZ900")
n1 = one("insert into equipment (kind, brand, model, serial_no, region_id) values ('GNSS','Uji','X','ab 12345', %s) returning code", (lkc,))
check("Alat baru dengan nomor seri: ID terbentuk sendiri", n1 == "GNSS-X-AB12345", n1)
n2 = one("insert into equipment (kind, brand, model, region_id) values ('WATERPASS','Uji','Y', %s) returning code", (lkc,)); n3 = one("insert into equipment (kind, brand, model, region_id) values ('WATERPASS','Uji','Z', %s) returning code", (lkc,))
check("Alat baru tanpa nomor seri: nomor urut berikutnya", n2.startswith("WP-") and n3.startswith("WP-") and int(n3[-2:]) == int(n2[-2:]) + 1 and n2[-2:].isdigit(), (n2, n3))
x = fails("insert into equipment (kind, brand, model, serial_no, serial_verified, region_id) values ('GNSS','Uji','X','AB-12345', true, %s)", (lkc,))
d = one("insert into equipment (kind, brand, model, serial_no, region_id) values ('GNSS','Uji','X','AB-12345', %s) returning code", (lkc,))
check("Nomor seri yang sama tidak menimpa ID alat lain", d != n1 and d.startswith("GNSS-"), (x, d))
sup(); check("Pemakaian, kalibrasi dan mutasi alat tidak berubah", one("select count(*) from equipment_usage where equipment_id=%s", (e,)) == pakai and one("select count(*) from equipment_calibrations c where not exists (select 1 from equipment q where q.id = c.equipment_id)") == 0)
check("Perubahan ID tercatat di jejak audit", one("select count(*) from audit_log where table_name='equipment' and row_id=%s and new_data->>'code' = 'DJI-MAVICAIR2-3N3BJ77X'", (str(e),)) >= 1)
as_user(U["svk"]); q("update equipment set serial_no = 'PIC-1' where id=%s", (e,)); sup(); check("PIC tidak bisa mengubah nomor seri atau ID", one("select code from equipment where id=%s", (e,)) == "DJI-MAVICAIR2-ZZ900")
c.rollback(); print("HASIL v2.8.2: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
