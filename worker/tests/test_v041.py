"""Uji v0.4.1: job selesai, satu jalur data, tanggal per regional, KPI tertutup untuk Data Processing,
Tim & Instrumen (Section Head), alat belum terdaftar, rekomendasi alat dari Register.

    LGIP_DB_URL="host=... dbname=..." LGIP_TEST_REPORT=tests/hasil_uji_v041.json python tests/test_v041.py
Jalankan SETELAH tests/test_v040.py pada database yang sama (memakai pengguna & data uji v0.4.0).
"""
import json
import os
import sys
import uuid

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_v040 import DB, U, Session, R, check  # noqa: E402
import psycopg  # noqa: E402
from psycopg.rows import dict_row  # noqa: E402


def main():
    R.clear()
    conn = psycopg.connect(DB, autocommit=True, row_factory=dict_row)
    s = Session(conn)
    s.as_(None)
    reg = {r["code"]: r["id"] for r in s.q("select id, code from regions")}
    pid = s.one("select id from projects where code='KWC-2026-940'")["id"]
    rutin = s.one("select id from projects where code='KWC-RUTIN'")["id"]

    print("\n1. Job selesai diajukan PIC → Section Head")
    j = str(uuid.uuid4())
    s.as_("SH").q("insert into assignments (id, project_id, title, assigned_to, team_member_ids, due_date) values (%s,%s,'Topo saluran',%s,%s,current_date+2)",
                  (j, pid, U["SV1"], [U["AS1"]]))
    e = s.as_("SV1").err("select submit_job(%s, null)", (j,))
    check("Tidak bisa diajukan selesai tanpa laporan harian", e is not None and "laporan harian" in e, e)
    s.q("insert into field_reports (client_id, assignment_id, activities, points_collected) values (gen_random_uuid(),%s,'Ukur saluran',40)", (j,))
    e = s.err("select submit_job(%s, null)", (j,))
    check("Tanpa serah terima data: wajib alasan", e is not None and "serah terima" in e, e)
    e = s.as_("AS1").err("select submit_job(%s, 'x')", (j,))
    check("Hanya PIC yang mengajukan job selesai (asisten tidak)", e is not None, e)
    h = str(uuid.uuid4())
    s.as_("SV1").q("insert into data_handovers (id, assignment_id, from_user, note) values (%s,%s,%s,'CSV saluran')", (h, j, U["SV1"]))
    s.q("select submit_job(%s, 'Selesai 40 titik')", (j,))
    s.q("select submit_job(%s, 'kiriman ulang dari HP')", (j,))
    a = s.as_(None).one("select status, submitted_at, submit_note from assignments where id=%s", (j,))
    check("PIC mengajukan job selesai → status 'submitted' (kiriman ulang aman)", a["status"] == "submitted" and a["submitted_at"] and a["submit_note"] == "Selesai 40 titik")
    check("Masuk antrean Section Head", s.as_("SH").one("select count(*) n from v_review_queue where entity_type='assignment' and entity_id=%s", (j,))["n"] == 1)
    s.q("select decide('assignment',%s,'approved','OK')", (j,))
    check("Section Head menyetujui → job selesai, progres 100%",
          s.as_(None).one("select status, progress_pct from assignments where id=%s", (j,)) == {"status": "approved", "progress_pct": 100})
    wo = s.as_("SH").one("insert into work_orders (title, region_id) values ('WO uji tutup',%s) returning id", (reg["KWC"],))["id"]
    j2 = str(uuid.uuid4())
    s.q("insert into assignments (id, project_id, title, assigned_to, due_date, work_order_id) values (%s,%s,'Job WO',%s,current_date+1,%s)", (j2, pid, U["SV1"], wo))
    s.as_(None).q("update assignments set status='approved' where id=%s", (j2,))
    check("Work Order otomatis 'siap ditutup' saat semua jobnya selesai",
          s.as_("SH").one("select siap_ditutup from v_work_orders where id=%s", (wo,))["siap_ditutup"] is True)

    print("\n2. Satu jalur masuk data lapangan")
    e = s.as_("SV1").err("""insert into survey_files (project_id, assignment_id, file_name, format, storage_path, stage) values (%s,%s,'langsung.csv','CSV','x/l.csv','raw')""", (pid, j))
    check("PIC tidak bisa unggah data mentah tanpa serah terima", e is not None, e)
    e = s.err("""insert into survey_files (project_id, assignment_id, handover_id, file_name, format, storage_path, stage) values (%s,%s,%s,'st.csv','CSV','x/st.csv','raw')""", (pid, j, h))
    check("PIC mengunggah sebagai bagian serah terima", e is None, e)
    e = s.as_("DPK").err("""insert into survey_files (project_id, file_name, format, storage_path, stage, metadata) values (%s,'dp.csv','CSV','x/dp.csv','raw','{"upload_reason":"data vendor"}')""", (pid,))
    check("Data Processing tetap boleh unggah langsung (dengan alasan)", e is None, e)

    print("\n3. Tanggal per regional (WIB / WITA)")
    t = s.as_(None).one("select region_today(%s) kwc, region_today(%s) gmtd, (now() at time zone 'Asia/Makassar')::date wita, (now() at time zone 'Asia/Jakarta')::date wib", (reg["KWC"], reg["GMTD"]))
    tz = s.one("select timezone from regions where code='GMTD'")["timezone"]
    check("GMTD memakai WITA, KWC memakai WIB", tz == "Asia/Makassar" and t["gmtd"] == t["wita"] and t["kwc"] == t["wib"], json.dumps(t, default=str))
    n = s.one("select count(*) n from pg_proc p join pg_namespace ns on ns.oid=p.pronamespace where ns.nspname='public' and p.prokind='f' and pg_get_functiondef(p.oid) ~ 'current_date'")["n"]
    v = s.one("select count(*) n from pg_views where schemaname='public' and definition ~ 'CURRENT_DATE'")["n"]
    check("Tidak ada lagi fungsi / tampilan yang memakai tanggal server (UTC)", n == 0 and v == 0, f"fungsi {n}, view {v}")

    print("\n4. KPI tertutup untuk Data Processing")
    k_dp = s.as_("DPK").one("select (select count(*) from v_kpi_person_month) p, (select count(*) from v_kpi_activity) a, (select count(*) from v_kpi_section_head) h, (select count(*) from kpi_targets) t, (select count(*) from v_productivity_30d) d")
    check("Data Processing tidak melihat KPI apa pun (personel, kegiatan, Section Head, target, produktivitas)", all(v == 0 for v in k_dp.values()), json.dumps(k_dp))
    k_sv = s.as_("SV1").one("select (select count(*) from v_kpi_person_month) p, (select count(*) from v_kpi_activity) a, (select count(*) from kpi_targets) t")
    check("PIC & asisten juga tidak melihat KPI (v0.4.2: hanya penilai)", all(v == 0 for v in k_sv.values()), json.dumps(k_sv))
    k_sh = s.as_("SH").one("select count(distinct user_id) n from v_kpi_person_month")["n"]
    check("Section Head melihat KPI seluruh personel lapangan & Data Processing", k_sh >= 5, str(k_sh))

    print("\n5. Tim & Instrumen oleh Section Head")
    s.as_(None).q("update personnel set profile_id=%s where code='P12'", (U["SV2"],))
    s.as_("SH").q("select set_user_access(%s,'surveyor',%s,true)", (U["SV2"], reg["KWC"]))
    tc = s.one("select old_region, new_region from team_changes where profile_id=%s order by changed_at desc limit 1", (U["SV2"],))
    pp = s.as_(None).one("select region_id, position from personnel where code='P12'")
    check("Pindah tim tercatat di riwayat & data personel ikut berubah",
          tc and tc["old_region"] == reg["CKR"] and tc["new_region"] == reg["KWC"] and pp["region_id"] == reg["KWC"] and pp["position"] == "surveyor", json.dumps(pp))
    e = s.as_("DPK").err("select set_user_access(%s,'surveyor',%s,true)", (U["SV2"], reg["CKR"]))
    check("Data Processing tidak dapat mengubah tim", e is not None, e)
    eq = [r["id"] for r in s.as_(None).q("select id from equipment where region_id=%s and kind='GNSS' order by code limit 2", (reg["KWC"],))]
    holder = s.one("select id from personnel where code='P12'")["id"]
    e = s.as_("SH").err("select transfer_equipment(%s::uuid[],%s,%s,'')", ([str(x) for x in eq], reg["GMTD"], holder))
    check("Pemindahan alat wajib keterangan (berita acara)", e is not None, e)
    n = s.one("select transfer_equipment(%s::uuid[],%s::smallint,%s,'BA-ALAT-2026-12-01 pinjam ke GMTD') n", ([str(x) for x in eq], reg["GMTD"], holder))["n"]
    mv = s.as_(None).one("select count(*) n from equipment where id = any(%s::uuid[]) and region_id=%s and holder_personnel_id=%s", ([str(x) for x in eq], reg["GMTD"], holder))["n"]
    check("Section Head memindahkan 2 alat ke tim GMTD + pemegang baru, riwayat tersimpan",
          n == 2 and mv == 2 and s.one("select count(*) n from equipment_transfers where equipment_id = any(%s::uuid[])", ([str(x) for x in eq],))["n"] == 2)
    e = s.as_("DPK").err("select transfer_equipment(%s::uuid[],%s::smallint,null,'x')", ([str(eq[0])], reg["KWC"]))
    check("Data Processing tidak dapat memindahkan alat", e is not None, e)
    s.as_("SH").q("update equipment set condition='perlu_servis' where id=%s", (eq[0],))
    check("Section Head mengubah data instrumen langsung", s.as_(None).one("select condition from equipment where id=%s", (eq[0],))["condition"] == "perlu_servis")

    print("\n6. 'Mulai baru' dari lapangan")
    pj = str(uuid.uuid4())
    s.as_("SV1").q("select propose_job(%s,%s,'Cek patok lokasi baru',null,'batas',null,null,'{}',null,null,'Telepon Estate 09.00','Kavling Jl. Boulevard Timur')", (pj, rutin))
    check("Job usulan untuk lokasi yang belum punya proyek (lokasi tercatat)",
          s.as_(None).one("select location_text from assignments where id=%s", (pj,))["location_text"] == "Kavling Jl. Boulevard Timur")
    s.as_("SV1").q("insert into field_reports (client_id, assignment_id, activities, equipment_other) values (gen_random_uuid(),%s,'pakai alat pinjaman','Total station pinjaman vendor')", (pj,))
    iss = s.as_(None).one("select equipment_issues from field_reports where assignment_id=%s", (pj,))["equipment_issues"]
    check("Alat yang belum terdaftar dicatat & ditandai sebagai temuan alat", any("belum terdaftar" in x for x in iss), str(iss))

    print("\n7. Command Center = Register")
    rec = s.as_("SH").q("select subject, finding from cc_recommendations() where category='Peralatan'")
    reg_bad = s.q("select id_instrumen from v_equipment_register where not boleh_dipakai and status not in ('procurement','retired')")
    check("Rekomendasi alat di Command Center sama dengan Register", {r["subject"].split(' ')[0] for r in rec} == {r["id_instrumen"] for r in reg_bad},
          f"{len(rec)} alat")

    s.as_(None)
    n_ok = sum(1 for _, ok, _ in R if ok)
    print(f"\nHASIL v0.4.1: {n_ok}/{len(R)} uji lulus")
    rep = os.environ.get("LGIP_TEST_REPORT")
    if rep:
        json.dump({"lulus": n_ok, "total": len(R), "uji": [{"nama": a, "lulus": b, "detail": c} for a, b, c in R]}, open(rep, "w"), ensure_ascii=False, indent=1)
    return 0 if n_ok == len(R) else 1


if __name__ == "__main__":
    raise SystemExit(main())
