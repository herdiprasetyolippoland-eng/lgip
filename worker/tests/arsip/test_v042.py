"""Uji v0.4.2: KPI hanya untuk penilai, cuti diisi Section Head, job lapangan (PIC) vs job studio (Data Processing).

    LGIP_DB_URL="host=... dbname=..." LGIP_TEST_REPORT=tests/hasil_uji_v042.json python tests/test_v042.py
Jalankan SETELAH tests/test_v040.py dan tests/test_v041.py pada database yang sama.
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
    pid = s.one("select id from projects where code='LKC-2026-940'")["id"]
    rutin = s.one("select id from projects where code='LKC-RUTIN'")["id"]

    print("\n1. KPI hanya untuk penilai")
    for who in ["SV1", "AS1", "DPK"]:
        k = s.as_(who).one("select (select count(*) from v_kpi_person_month) p, (select count(*) from v_kpi_activity) a, (select count(*) from v_productivity_30d) d, (select count(*) from kpi_targets) t")
        check(f"{who} tidak melihat KPI apa pun", all(v == 0 for v in k.values()), json.dumps(k))
    for who in ["SH", "HEAD", "EXE"]:
        n = s.as_(who).one("select count(distinct user_id) n from v_kpi_person_month")["n"]
        check(f"{who} melihat KPI seluruh tim", n >= 5, str(n))

    print("\n2. Job lapangan vs job studio")
    js = str(uuid.uuid4())
    s.as_("SH").q("insert into assignments (id, project_id, title, assigned_to, due_date, job_type) values (%s,%s,'Olah & gambar situasi Blok C',%s,current_date+3,'drafting')", (js, pid, U["DPK"]))
    jl = str(uuid.uuid4())
    s.q("insert into assignments (id, project_id, title, assigned_to, due_date, job_type) values (%s,%s,'Detail situasi Blok D',%s,current_date+3,'topografi')", (jl, pid, U["SV1"]))
    cat = {str(r["id"]): r["category"] for r in s.as_(None).q("select id, category from assignments where id = any(%s::uuid[])", ([js, jl],))}
    check("Kategori otomatis: drafting → studio, topografi → lapangan", cat[js] == "studio" and cat[jl] == "lapangan", json.dumps(cat))
    e = s.as_("SH").err("insert into assignments (project_id, title, assigned_to, due_date, job_type) values (%s,'Topo salah PIC',%s,current_date+1,'topografi')", (pid, U["DPK"]))
    check("Job lapangan tidak bisa diberikan ke Data Processing", e is not None, e)
    e = s.err("insert into assignments (project_id, title, assigned_to, due_date, job_type) values (%s,'Drafting salah PIC',%s,current_date+1,'drafting')", (pid, U["SV1"]))
    check("Job studio tidak bisa diberikan ke PIC Surveyor", e is not None, e)
    e = s.err("insert into assignments (project_id, title, assigned_to, team_member_ids, due_date, job_type) values (%s,'Campur',%s,%s,current_date+1,'topografi')", (pid, U["SV1"], [U["DPK"]]))
    check("Anggota tim harus sesuai kategori", e is not None, e)
    check("Data Processing menerima Work Order studio", s.as_("DPK").one("select accept_job(%s) t", (js,))["t"] is not None)
    e = s.err("select submit_job(%s, null)", (js,))
    check("Job studio belum bisa diajukan selesai tanpa laporan harian DP yang menyebutnya", e is not None and "laporan harian Data Processing" in e, e)
    s.q("insert into dp_daily_reports (client_id, user_id, activities, assignment_ids) values (gen_random_uuid(),%s,'Gambar situasi Blok C',%s)", (U["DPK"], [js]))
    s.q("select submit_job(%s, 'Gambar & laporan selesai')", (js,))
    check("Data Processing mengajukan job studio selesai (tanpa serah terima data)",
          s.as_(None).one("select status from assignments where id=%s", (js,))["status"] == "submitted")
    ps = str(uuid.uuid4())
    s.as_("DPK").q("select propose_job(%s,%s,'Update database BM regional',null,'update_database',null,null,'{}',null,null,'Permintaan Section Head lisan')", (ps, rutin))
    check("Data Processing mengusulkan job studio bila belum diberi",
          s.as_(None).one("select category, job_approval from assignments where id=%s", (ps,)) == {"category": "studio", "job_approval": "pending"})
    e = s.as_("SH").err("select rotate_assignment(%s,%s,'{}','uji')", (js, U["SV1"]))
    check("Rotasi job studio hanya ke Data Processing", e is not None, e)
    k = s.as_("SH").one("select tahap, category from v_kpi_activity where assignment_id=%s", (js,))
    check("KPI kegiatan job studio tercatat (tahap & kategori)", k["category"] == "studio" and k["tahap"] in ("Dikerjakan di studio", "Diajukan selesai"), json.dumps(k))
    kd = s.one("select dp_job_tepat_pct, dp_terima_wo_jam from v_kpi_person_month where user_id=%s and bulan=date_trunc('month', region_today(%s::smallint))::date", (U["DPK"], reg["LKC"]))
    check("KPI Data Processing memuat job studio (tepat waktu & terima WO)", kd["dp_terima_wo_jam"] is not None, json.dumps(kd, default=str))
    pl = {r["region_code"]: r for r in s.q("select * from v_workflow_pipeline")}
    check("Command Center memisahkan job lapangan & studio", pl["LKC"]["job_studio_aktif"] >= 1 and pl["LKC"]["job_aktif"] >= 1,
          f"lapangan {pl['LKC']['job_aktif']}, studio {pl['LKC']['job_studio_aktif']}")

    print("\n3. Cuti diisi Section Head")
    e = s.as_("SV1").err("insert into leaves (profile_id, start_date, end_date) values (%s, current_date, current_date)", (U["SV1"],))
    check("PIC tidak dapat mengisi cuti sendiri", e is not None, e)
    e = s.as_("DPK").err("insert into leaves (profile_id, start_date, end_date) values (%s, current_date, current_date)", (U["DPK"],))
    check("Data Processing tidak dapat mengisi cuti", e is not None, e)
    s.as_("SH").q("insert into leaves (profile_id, start_date, end_date, kind, note) values (%s, region_today(%s::smallint) - 3, region_today(%s::smallint) + 1, 'cuti', 'Cuti tahunan')",
                  (U["DPC"], reg["CKR"], reg["CKR"]))
    check("Section Head mencatat cuti; terbaca 'sedang cuti'", s.as_(None).one("select on_leave(%s, region_today(%s::smallint)) x", (U["DPC"], reg["CKR"]))["x"] is True)
    s.q("update profiles set created_at = now() - interval '20 days' where id=%s", (U["DPC"],))
    hk = s.as_("SH").one("select hari_kerja from v_kpi_person_month where user_id=%s and bulan=date_trunc('month', region_today(%s::smallint))::date", (U["DPC"], reg["CKR"]))["hari_kerja"]
    s.as_(None).q("delete from leaves where profile_id=%s", (U["DPC"],))
    hk2 = s.as_("SH").one("select hari_kerja from v_kpi_person_month where user_id=%s and bulan=date_trunc('month', region_today(%s::smallint))::date", (U["DPC"], reg["CKR"]))["hari_kerja"]
    check("Hari cuti tidak dihitung sebagai hari kerja wajib lapor", hk < hk2, f"dengan cuti {hk}, tanpa cuti {hk2}")
    s.as_("SH").q("insert into leaves (profile_id, start_date, end_date, kind) values (%s, region_today(%s::smallint) - 2, region_today(%s::smallint), 'sakit')", (U["DPC"], reg["CKR"], reg["CKR"]))
    s.as_(None).q("select generate_alerts()")
    a16 = s.one("select count(*) n from alerts where rule_code='A16_DP_DAILY_MISSING' and responsible_id=%s and status<>'resolved'", (U["DPC"],))["n"]
    check("Tidak ada alert 'tidak lapor' untuk yang sedang cuti/sakit", a16 == 0, str(a16))
    check("Pegawai melihat catatan cutinya sendiri, bukan milik orang lain",
          s.as_("DPC").one("select count(*) n from leaves")["n"] >= 1 and s.as_("SV1").one("select count(*) n from leaves")["n"] == 0)

    s.as_(None)
    n_ok = sum(1 for _, ok, _ in R if ok)
    print(f"\nHASIL v0.4.2: {n_ok}/{len(R)} uji lulus")
    rep = os.environ.get("LGIP_TEST_REPORT")
    if rep:
        json.dump({"lulus": n_ok, "total": len(R), "uji": [{"nama": a, "lulus": b, "detail": c} for a, b, c in R]}, open(rep, "w"), ensure_ascii=False, indent=1)
    return 0 if n_ok == len(R) else 1


if __name__ == "__main__":
    raise SystemExit(main())
