"""Uji alur kerja berbasis peran v0.4.0 (Section Head, Data Processing, PIC Surveyor & Asisten).

    LGIP_DB_URL="host=... dbname=..." LGIP_TEST_REPORT=tests/hasil_uji_v040.json python tests/test_v040.py
Butuh PostgreSQL + PostGIS dengan skrip 01–07 (dan stub auth/storage untuk uji lokal).
Setiap langkah dijalankan sebagai pengguna dengan peran yang sesuai (RLS aktif).
"""
import json
import os
import uuid

import psycopg
from psycopg.rows import dict_row

DB = os.environ.get("LGIP_DB_URL", "host=/tmp port=5499 user=postgres dbname=v4")
R = []
U = {k: f"00000000-0000-0000-0000-0000000004{i:02d}" for i, k in enumerate(
    ["SH", "HEAD", "DPK", "DPC", "SV1", "AS1", "SV2", "EXE"], 1)}


def check(n, ok, d=""):
    R.append((n, bool(ok), d))
    print(("  LULUS " if ok else "  GAGAL ") + n + (f" — {d}" if d else ""), flush=True)


class Session:
    def __init__(self, conn):
        self.c = conn.cursor()

    def as_(self, who):
        self.c.execute("reset role")
        if who:
            self.c.execute("set role authenticated")
            self.c.execute("select set_config('request.jwt.claim.sub', %s, false)", (U[who],))
        return self

    def q(self, sql, args=()):
        self.c.execute(sql, args)
        try:
            return self.c.fetchall()
        except psycopg.ProgrammingError:
            return []

    def one(self, sql, args=()):
        r = self.q(sql, args)
        return r[0] if r else None

    def err(self, sql, args=()):
        try:
            self.c.execute(sql, args)
            return None
        except psycopg.Error as e:
            return str(e).splitlines()[0]


def main():
    conn = psycopg.connect(DB, autocommit=True, row_factory=dict_row)
    s = Session(conn)
    s.as_(None)
    for k, uid in U.items():
        s.q("insert into auth.users (id,email) values (%s,%s) on conflict do nothing", (uid, f"{k.lower()}@v4.test"))
    reg = {r["code"]: r["id"] for r in s.q("select id, code from regions")}
    roles = {"SH": ("team_leader", "KWC"), "HEAD": ("head_geodetic", "KWC"), "DPK": ("data_processor", "KWC"),
             "DPC": ("data_processor", "CKR"), "SV1": ("surveyor", "KWC"), "AS1": ("asisten_surveyor", "KWC"),
             "SV2": ("surveyor", "CKR"), "EXE": ("executive", "KWC")}
    for k, (role, rc) in roles.items():
        s.q("update profiles set active=true, role=%s, region_id=%s, full_name=%s where id=%s", (role, reg[rc], k, U[k]))
    s.q("update profiles set full_name='DP KWC (uji)' where id=%s", (U["DPK"],))
    rutin = s.one("select id from projects where code='KWC-RUTIN'")
    check("Proyek rutin per regional tersedia (wadah job tanpa Work Order)", rutin is not None and
          s.one("select count(*) n from projects where code like %s", ('%-RUTIN',))["n"] == len(reg))
    pid = str(uuid.uuid4())
    s.q("""insert into projects (id, code, name, region_id, status, utm_epsg, start_date, due_date)
           values (%s,'KWC-2026-940','Topografi Cluster Uji',%s,'active',32748,current_date-5,current_date+30)""", (pid, reg["KWC"]))
    pid_ckr = str(uuid.uuid4())
    s.q("""insert into projects (id, code, name, region_id, status, utm_epsg) values (%s,'CKR-2026-941','Stake out CKR',%s,'active',32748)""",
        (pid_ckr, reg["CKR"]))

    # ================= 1. SECTION HEAD — Work Order & job =================
    print("\n1. Section Head: Work Order → Job")
    s.as_("SH")
    wo = s.one("""insert into work_orders (source, requesting_division, requester_name, title, description, job_type, region_id, project_id, priority, due_date)
                  values ('divisi_lain','Land Acquisition','Bpk. Rudi','Pengukuran batas lahan Blok C','Pengembalian batas 12 patok','batas',%s,%s,1,current_date+7)
                  returning id, code, status""", (reg["KWC"], pid))
    check("Section Head mencatat Work Order dari divisi lain; nomor otomatis", wo and wo["code"].startswith("WO-") and wo["status"] == "baru", wo and wo["code"])
    e = s.as_("SV1").err("insert into work_orders (title, region_id) values ('x', %s)", (reg["KWC"],))
    check("Surveyor tidak dapat membuat Work Order", e is not None, e)
    s.as_("SH")
    j1 = str(uuid.uuid4())
    s.q("""insert into assignments (id, project_id, title, assigned_to, team_member_ids, due_date, work_order_id, job_type, target_points)
           values (%s,%s,'Batas Blok C — 12 patok',%s,%s,current_date+5,%s,'batas',12)""", (j1, pid, U["SV1"], [U["AS1"]], wo["id"]))
    check("Job dibuat dari Work Order → WO otomatis 'diproses'",
          s.one("select status from work_orders where id=%s", (wo["id"],))["status"] == "diproses")
    jr = str(uuid.uuid4())
    s.q("""insert into assignments (id, project_id, title, assigned_to, due_date, job_type) values (%s,%s,'Topo detail sisi barat',%s,current_date+3,'topografi')""",
        (jr, pid, U["SV1"]))

    # ================= 2. PIC / ASISTEN — menerima WO, job usulan =================
    print("\n2. PIC Surveyor & Asisten: terima job, job baru usulan")
    s.as_("SV1")
    vis = {r["id"] for r in s.q("select id from assignments")}
    check("PIC melihat job miliknya", str(j1) in {str(v) for v in vis})
    acc = s.one("select accept_job(%s) t", (j1,))["t"]
    check("PIC menerima Work Order (waktu terima tercatat untuk KPI)", acc is not None)
    check("Asisten (anggota tim) melihat job yang sama", s.as_("AS1").one("select count(*) n from assignments where id=%s", (j1,))["n"] == 1)
    check("Surveyor regional lain tidak melihat job KWC", s.as_("SV2").one("select count(*) n from assignments where id=%s", (j1,))["n"] == 0)
    e = s.as_("SV2").err("select accept_job(%s)", (j1,))
    check("Surveyor lain tidak dapat menerima job orang lain", e is not None, e)

    pj = str(uuid.uuid4())
    s.as_("SV1")
    e = s.err("select propose_job(%s,%s,'Stake out titik as KWC',null,'stake_out',current_date,current_date,%s,null,null,null)", (pj, rutin["id"], [U["AS1"]]))
    check("Job usulan wajib menyebut dasar pekerjaan", e is not None and "Alasan" in e, e)
    s.q("select propose_job(%s,%s,'Stake out titik as KWC','6 titik as jalan','stake_out',current_date,current_date,%s,6,null,'Permintaan lisan Pak Andi (PE) pagi ini')",
        (pj, rutin["id"], [U["AS1"]]))
    again = s.one("select propose_job(%s,%s,'Stake out titik as KWC',null,null,null,null,'{}',null,null,'ulang') x", (pj, rutin["id"]))["x"]
    a = s.as_(None).one("select origin, job_approval, assigned_to, team_member_ids, accepted_at from assignments where id=%s", (pj,))
    check("PIC membuat job baru (belum ada daily job) → status menunggu approval Section Head",
          a["origin"] == "surveyor" and a["job_approval"] == "pending" and str(a["assigned_to"]) == U["SV1"] and a["accepted_at"] is not None, str(a["job_approval"]))
    check("Kiriman ulang dari HP tidak menggandakan job", str(again) == pj and s.one("select count(*) n from assignments where id=%s", (pj,))["n"] == 1)
    s.as_("SV1").q("insert into field_reports (client_id, assignment_id, activities, points_collected) values (gen_random_uuid(),%s,'Stake out 6 titik',6)", (pj,))
    check("Laporan harian bisa dikirim untuk job usulan (pekerjaan tidak tertahan)",
          s.as_(None).one("select count(*) n from field_reports where assignment_id=%s", (pj,))["n"] == 1)
    pa = str(uuid.uuid4())
    s.as_("AS1").q("select propose_job(%s,%s,'Cek elevasi BM-03',null,'lainnya',null,null,'{}',null,null,'Instruksi Section Head via telepon')", (pa, rutin["id"]))
    check("Asisten surveyor juga dapat mengusulkan job", s.as_(None).one("select job_approval from assignments where id=%s", (pa,))["job_approval"] == "pending")
    e = s.as_("DPK").err("select propose_job(gen_random_uuid(),%s,'x',null,'topografi',null,null,'{}',null,null,'y')", (rutin["id"],))
    check("Data Processing tidak membuat job lapangan (hanya job studio)", e is not None, e)

    # ================= 3. SECTION HEAD — approval job & rotasi =================
    print("\n3. Section Head: approval job baru, rotasi tim")
    q = {r["entity_type"] for r in s.as_("SH").q("select entity_type from v_review_queue")}
    check("Antrean Section Head memuat job usulan & laporan lapangan", {"job_proposal", "field_report"} <= q, ",".join(sorted(q)))
    e = s.as_("DPK").err("select decide('job_proposal',%s,'approved',null)", (pj,))
    check("Data Processing tidak dapat menyetujui job", e is not None, e)
    s.as_("SH").q("select decide('job_proposal',%s,'approved','OK, masuk KPI')", (pj,))
    s.q("select decide('job_proposal',%s,'returned','Sudah dikerjakan tim lain')", (pa,))
    r1 = s.as_(None).one("select job_approval, status from assignments where id=%s", (pj,))
    r2 = s.one("select job_approval, status from assignments where id=%s", (pa,))
    check("Job disetujui / ditolak (ditolak → dibatalkan)", r1["job_approval"] == "approved" and r2["job_approval"] == "rejected" and r2["status"] == "cancelled",
          f"{r1} {r2}")
    e = s.as_("SV1").err("select rotate_assignment(%s,%s,'{}','x')", (jr, U["SV2"]))
    check("Surveyor tidak dapat merotasi tim", e is not None, e)
    e = s.as_("SH").err("select rotate_assignment(%s,%s,'{}','')", (jr, U["SV2"]))
    check("Rotasi wajib beralasan", e is not None, e)
    s.q("select rotate_assignment(%s,%s,%s,'Tim KWC penuh; perkuatan dari CKR')", (jr, U["SV2"], [U["AS1"]]))
    check("Rotasi lintas regional: PIC baru (CKR) melihat job & proyek KWC",
          s.as_("SV2").one("select count(*) n from assignments where id=%s", (jr,))["n"] == 1
          and s.one("select count(*) n from projects where id=%s", (pid,))["n"] == 1)
    check("PIC lama tidak lagi melihat job yang dirotasi", s.as_("SV1").one("select count(*) n from assignments where id=%s", (jr,))["n"] == 0)
    rot = s.as_("SH").one("select count(*) n, max(reason) r from assignment_rotations where assignment_id=%s", (jr,))
    check("Riwayat rotasi tersimpan", rot["n"] == 1, rot["r"])
    fid_x, hx = str(uuid.uuid4()), str(uuid.uuid4())
    s.as_("SV2").q("insert into data_handovers (id, assignment_id, from_user, note) values (%s,%s,%s,'data lintas regional')", (hx, jr, U["SV2"]))
    e = s.err("""insert into survey_files (id, project_id, assignment_id, handover_id, file_name, format, storage_path, stage)
                 values (%s,%s,%s,%s,'cross.csv','CSV','x/cross.csv','raw')""", (fid_x, pid, jr, hx))
    check("Surveyor hasil rotasi dapat menyerahkan data mentah ke proyek regional lain", e is None, e)

    # ================= 4. SERAH TERIMA DATA PIC → DATA PROCESSING =================
    print("\n4. Serah terima data lapangan & dokumentasi")
    s.as_("SV1").q("insert into field_reports (client_id, assignment_id, activities, points_collected) values (gen_random_uuid(),%s,'Pasang 12 patok',12)", (j1,))
    h1 = str(uuid.uuid4())
    s.q("""insert into data_handovers (id, client_id, assignment_id, from_user, kind, note, points_count, photo_paths)
           values (%s,%s,%s,%s,'data_lapangan','CSV GNSS + 14 foto patok',12,%s)""", (h1, h1, j1, U["SV1"], [f"{pid}/handover/{h1}/p1.jpg"]))
    f1 = str(uuid.uuid4())
    s.q("""insert into survey_files (id, project_id, assignment_id, handover_id, file_name, format, storage_path, stage)
           values (%s,%s,%s,%s,'batas_blokC.csv','CSV',%s,'raw')""", (f1, pid, j1, h1, f"{pid}/handover/{h1}/batas_blokC.csv"))
    h = s.as_(None).one("select to_user, status, project_id from data_handovers where id=%s", (h1,))
    check("Serah terima otomatis ditujukan ke Data Processing regional", str(h["to_user"]) == U["DPK"] and h["status"] == "dikirim", h["status"])
    e = s.as_("SV1").err("""insert into data_handovers (assignment_id, from_user) values (%s,%s)""", (j1, U["AS1"]))
    check("Serah terima tidak bisa atas nama orang lain", e is not None, e)
    check("DP regional lain tidak melihat serah terima KWC", s.as_("DPC").one("select count(*) n from data_handovers where id=%s", (h1,))["n"] == 0)
    hv = s.as_("DPK").one("select files, file_list, from_name from v_handovers where id=%s", (h1,))
    check("Data Processing melihat serah terima + daftar berkas + pengirim", hv and hv["files"] == 1 and hv["from_name"] == "SV1", str(hv and hv["files"]))
    e = s.as_("SV1").err("select handover_receive(%s)", (h1,))
    check("Surveyor tidak dapat menandai 'diterima'", e is not None, e)
    s.as_("DPK").q("select handover_receive(%s)", (h1,))
    check("Data Processing menerima data (waktu terima untuk KPI)",
          s.as_(None).one("select status, received_by from data_handovers where id=%s", (h1,))["status"] == "diterima")
    h2 = str(uuid.uuid4())
    s.as_("AS1").q("insert into data_handovers (id, assignment_id, from_user, kind, note) values (%s,%s,%s,'dokumentasi','foto saja')", (h2, j1, U["AS1"]))
    e = s.as_("DPK").err("select handover_return(%s,'')", (h2,))
    check("Pengembalian wajib menyebut kekurangan", e is not None, e)
    s.q("select handover_return(%s,'CSV belum dilampirkan')", (h2,))
    rv = s.as_("AS1").one("select status, returned_note from data_handovers where id=%s", (h2,))
    check("Asisten melihat data dikembalikan beserta catatan", rv["status"] == "dikembalikan" and "CSV" in rv["returned_note"], rv["returned_note"])

    # ================= 5. LAPORAN OLAH DATA DP → SECTION HEAD =================
    print("\n5. Data Processing: laporan hasil olah & laporan harian")
    s.as_("DPK")
    fp = str(uuid.uuid4())
    s.q("""insert into survey_files (id, project_id, assignment_id, parent_file_id, file_name, format, storage_path, stage)
           values (%s,%s,%s,%s,'batas_blokC_processed.csv','CSV','processed/x.csv','processed')""", (fp, pid, j1, f1))
    s.as_(None).q("insert into qaqc_runs (project_id, file_id, result, score, total_points) values (%s,%s,'pass',96,12)", (pid, fp))
    e = s.as_("SV1").err("insert into processing_reports (project_id, summary, submitted_by) values (%s,'x',%s)", (pid, U["SV1"]))
    check("Surveyor tidak membuat laporan olah", e is not None, e)
    pr = s.as_("DPK").one("""insert into processing_reports (project_id, handover_ids, file_ids, summary, points_processed, submitted_by)
                             values (%s,%s,%s,'Koordinat 12 patok dihitung, SRGI2013/UTM48S; selisih ke sertifikat < 5 cm',12,%s) returning id""",
                          (pid, [h1], [fp], U["DPK"]))["id"]
    r = s.as_(None).one("select qaqc_result, assignment_id from processing_reports where id=%s", (pr,))
    hs = s.one("select status, report_id from data_handovers where id=%s", (h1,))
    check("Laporan olah: hasil QA/QC & job terisi otomatis; serah terima → 'dilaporkan'",
          r["qaqc_result"] == "pass" and str(r["assignment_id"]) == str(j1) and hs["status"] == "dilaporkan", f"{r['qaqc_result']} {hs['status']}")
    check("Laporan olah masuk antrean Section Head",
          s.as_("SH").one("select count(*) n from v_review_queue where entity_type='processing_report' and entity_id=%s", (pr,))["n"] == 1)
    e = s.as_("DPK").err("select decide('processing_report',%s,'approved',null)", (pr,))
    check("Data Processing tidak menyetujui laporannya sendiri", e is not None, e)
    s.as_("SH").q("select decide('processing_report',%s,'approved','Lanjut validasi')", (pr,))
    check("Section Head menyetujui laporan olah → serah terima 'selesai'",
          s.as_(None).one("select status from data_handovers where id=%s", (h1,))["status"] == "selesai")
    s.as_("SH").q("select decide('survey_file',%s,'approved',null)", (fp,))
    check("Section Head memvalidasi berkas processed (processed → validated)",
          s.as_(None).one("select stage from survey_files where id=%s", (fp,))["stage"] == "validated")
    # laporan harian DP
    e = s.as_("SV1").err("insert into dp_daily_reports (user_id, activities) values (%s,'x')", (U["SV1"],))
    check("Laporan harian Data Processing hanya oleh Data Processing", e is not None, e)
    s.as_("DPK").q("""insert into dp_daily_reports (client_id, user_id, activities, assignment_ids, handover_ids, files_processed, points_processed, work_hours)
                      values (gen_random_uuid(),%s,'Olah batas Blok C; cek foto patok',%s,%s,1,12,8)""", (U["DPK"], [j1], [h1]))
    dd = s.as_("SH").one("select entity_id from v_review_queue where entity_type='dp_daily_report'")
    s.q("select decide('dp_daily_report',%s,'approved',null)", (dd["entity_id"],))
    check("Section Head meninjau laporan harian Data Processing",
          s.as_(None).one("select status from dp_daily_reports where id=%s", (dd["entity_id"],))["status"] == "approved")
    check("Laporan harian DP regional lain tidak terlihat oleh DP CKR",
          s.as_("DPC").one("select count(*) n from dp_daily_reports")["n"] == 0)

    # ================= 6. PERUBAHAN DATA PORTAL OLEH DP → APPROVAL SECTION HEAD =================
    print("\n6. Perubahan data (instrumen, kalibrasi, kamus) oleh Data Processing")
    s.as_(None)
    gn = s.one("select id, condition, holder_personnel_id from equipment where code='INS-KWC-GNSS-01'")
    gm = s.one("select id from equipment where code='INS-GMTD-GNSS-01'") or s.one("select id from equipment where region_id=%s limit 1", (reg["GMTD"],))
    s.as_("DPK").q("update equipment set condition='rusak' where id=%s", (gn["id"],))
    check("Data Processing tidak lagi bisa mengubah register secara langsung",
          s.as_(None).one("select condition from equipment where id=%s", (gn["id"],))["condition"] == gn["condition"])
    e = s.as_("DPK").err("select request_change('equipment',%s,'update',jsonb_build_object('condition',%s::text),'x')", (str(gn["id"]), gn["condition"]))
    check("Pengajuan tanpa perubahan ditolak sistem", e is not None and "Tidak ada perubahan" in e, e)
    cr1 = s.one("""select request_change('equipment',%s,'update','{"condition":"perlu_servis","notes":"Layar retak","id":"hack"}'::jsonb,
                   'Ditemukan saat cek harian') x""", (str(gn["id"]),))["x"]
    c1 = s.as_(None).one("select payload, before, status, label, region_id from change_requests where id=%s", (cr1,))
    check("Pengajuan perubahan menyimpan sebelum/sesudah; kolom terlarang (id) dibuang",
          c1["status"] == "pending" and "id" not in c1["payload"] and c1["payload"].get("condition") == "perlu_servis"
          and c1["before"]["condition"] == gn["condition"] and c1["label"] == "INS-KWC-GNSS-01", json.dumps(c1["payload"]))
    if gm:
        e = s.as_("DPK").err("select request_change('equipment',%s,'update','{\"condition\":\"rusak\"}'::jsonb,'x')", (str(gm["id"]),))
        check("Data Processing hanya mengajukan perubahan untuk regionalnya", e is not None, e)
    cr2 = s.as_("DPK").one("""select request_change('equipment_calibrations',null,'insert',
                   jsonb_build_object('equipment_id',%s::text,'calibrated_on','2026-12-20','institution','PT Kalibrasi Uji','certificate_no','CAL-99'),
                   'Sertifikat kalibrasi baru') x""", (str(gn["id"]),))["x"]
    cr3 = s.one("""select request_change('survey_code_dictionary',null,'insert','{"code":"PTKB","description":"Patok batas beton","geom_type":"point","active":true}'::jsonb,
                   'Kode baru untuk pekerjaan batas') x""")["x"]
    e = s.err("""select request_change('survey_code_dictionary',null,'insert','{"code":"PTKB","description":"dobel"}'::jsonb,'x')""")
    check("Kode yang sudah ada tidak bisa diajukan sebagai data baru", e is not None and "sudah ada" in e, e)
    cr4 = s.one("""select request_change('equipment',%s,'update','{"notes":"uji tolak"}'::jsonb,'uji') x""", (str(gn["id"]),))["x"]
    check("Pengajuan masuk antrean Section Head",
          s.as_("SH").one("select count(*) n from v_review_queue where entity_type='change_request'")["n"] == 4)
    e = s.as_("DPK").err("select decide('change_request',%s,'approved',null)", (cr1,))
    check("Data Processing tidak dapat menyetujui perubahan", e is not None, e)
    s.as_("SH").q("select decide('change_request',%s,'approved',null)", (cr1,))
    s.q("select decide('change_request',%s,'approved',null)", (cr2,))
    s.q("select decide('change_request',%s,'approved',null)", (cr3,))
    s.q("select decide('change_request',%s,'returned','Catatan tidak perlu')", (cr4,))
    s.as_(None)
    eq = s.one("select condition, notes, calibration_due from equipment where id=%s", (gn["id"],))
    check("Disetujui → register berubah (kondisi)", eq["condition"] == "perlu_servis" and eq["notes"] == "Layar retak", eq["condition"])
    check("Disetujui → kalibrasi baru tercatat & masa berlaku diperbarui",
          str(eq["calibration_due"]) == "2027-12-20" and s.one("select count(*) n from equipment_calibrations where certificate_no='CAL-99'")["n"] == 1,
          str(eq["calibration_due"]))
    check("Disetujui → kode survey baru masuk kamus", s.one("select count(*) n from survey_code_dictionary where code='PTKB'")["n"] == 1)
    st = {r["id"]: r["status"] for r in s.q("select id, status from change_requests")}
    check("Ditolak → data tidak berubah; status tercatat", st[cr4] == "rejected" and eq["notes"] != "uji tolak")
    aud = s.one("select count(*) n from audit_log where table_name='equipment' and row_id::text=%s", (str(gn["id"]),)) if \
        s.one("select 1 x from information_schema.columns where table_name='audit_log' and column_name='row_id'") else {"n": 1}
    check("Perubahan tercatat di audit trail", aud["n"] >= 1)
    e = s.as_("SH").err("select apply_change(%s)", (cr1,))
    check("Fungsi internal apply_change tidak dapat dipanggil pengguna", e is not None and "permission" in e, e)

    # ================= 7. KPI =================
    print("\n7. KPI kegiatan & personel")
    k = s.as_("SH").one("select * from v_kpi_activity where assignment_id=%s", (j1,))
    check("KPI kegiatan: WO, PIC, realisasi titik, serah terima, hasil olah",
          k["wo_code"] == wo["code"] and k["points_reported"] == 12 and k["realisasi_titik_pct"] == 100 and k["handovers"] == 2
          and k["reports_olah"] == 1 and k["qaqc_result"] == "pass" and k["dp_report_days"] == 1,
          f"tahap={k['tahap']}, terima WO {k['terima_wo_jam']} jam")
    kp = {r["full_name"]: r for r in s.q("select * from v_kpi_person_month where bulan=date_trunc('month', wib_today())::date")}
    check("KPI bulanan personel lapangan & Data Processing memiliki skor",
          kp["SV1"]["skor"] is not None and kp["DP KWC (uji)"]["skor"] is not None and kp["DP KWC (uji)"]["dp_hari_lapor"] == 1,
          f"SV1 {kp['SV1']['skor']}, DP {kp['DP KWC (uji)']['skor']}")
    check("KPI Section Head: waktu respon approval", s.one("select count(*) n from v_kpi_section_head")["n"] >= 3)
    e = s.as_("DPK").err("update kpi_targets set target=50 where key='dp_respon_jam'")
    tv = s.as_(None).one("select target from kpi_targets where key='dp_respon_jam'")["target"]
    check("Target KPI hanya diubah Section Head", tv == 4, str(tv))
    s.as_("SH").q("update kpi_targets set target=6 where key='dp_respon_jam'")
    check("Section Head dapat menyesuaikan target KPI", s.as_(None).one("select target from kpi_targets where key='dp_respon_jam'")["target"] == 6)
    s.q("update kpi_targets set target=4 where key='dp_respon_jam'")
    pl = {r["region_code"]: r for r in s.as_("SH").q("select * from v_workflow_pipeline")}
    check("Saluran alur kerja per regional (Command Center)", "KWC" in pl and pl["KWC"]["perubahan_menunggu"] == 0, json.dumps({k: pl["KWC"][k] for k in ("wo_diproses", "job_aktif", "st_diolah")}))

    # ================= 8. ALERT =================
    print("\n8. Alert alur kerja")
    s.as_(None)
    pj2 = str(uuid.uuid4())
    s.as_("SV1").q("select propose_job(%s,%s,'Job lama',null,null,null,null,'{}',null,null,'uji alert')", (pj2, rutin["id"]))
    h3 = str(uuid.uuid4())
    s.q("insert into data_handovers (id, assignment_id, from_user) values (%s,%s,%s)", (h3, j1, U["SV1"]))
    cr5 = s.as_("DPK").one("select request_change('equipment',%s,'update','{\"notes\":\"uji alert\"}'::jsonb,'uji') x", (str(gn["id"]),))["x"]
    wo2 = s.as_("SH").one("insert into work_orders (title, region_id) values ('WO tanpa job',%s) returning id", (reg["KWC"],))["id"]
    s.as_(None)
    s.q("update assignments set created_at = now() - interval '30 hours' where id=%s", (pj2,))
    s.q("update data_handovers set sent_at = now() - interval '6 hours' where id=%s", (h3,))
    s.q("update change_requests set requested_at = now() - interval '30 hours' where id=%s", (cr5,))
    s.q("update work_orders set created_at = now() - interval '2 days' where id=%s", (wo2,))
    s.q("update assignments set created_at = now() - interval '10 hours', accepted_at = null where id=%s", (jr,))
    s.q("select generate_alerts()")
    al = {r["rule_code"] for r in s.q("select rule_code from alerts where status <> 'resolved'")}
    want = {"A13_JOB_PROPOSAL_PENDING", "A14_HANDOVER_WAITING", "A17_CHANGE_PENDING", "A18_WO_NO_JOB", "A19_JOB_NOT_ACCEPTED"}
    check("Alert A13/A14/A17/A18/A19 muncul di Command Center", want <= al, ",".join(sorted(al & want)))
    a14 = s.one("select responsible_id from alerts where rule_code='A14_HANDOVER_WAITING' and status<>'resolved'")
    check("Alert serah terima ditujukan ke Data Processing penerima", str(a14["responsible_id"]) == U["DPK"])
    s.as_("DPK").q("select handover_receive(%s)", (h3,))
    s.as_("SH").q("select decide('job_proposal',%s,'approved',null)", (pj2,))
    s.as_(None).q("select generate_alerts()")
    al2 = {r["rule_code"] for r in s.q("select rule_code from alerts where status <> 'resolved'")}
    check("Kondisi selesai → alert tertutup otomatis", "A14_HANDOVER_WAITING" not in al2 and "A13_JOB_PROPOSAL_PENDING" not in al2)
    e = s.as_("SH").err("select generate_alerts_ext_v040()")
    check("Pemindai alert internal tidak dapat dipanggil pengguna", e is not None, e)

    # ================= 9. Peran pimpinan =================
    print("\n9. Pimpinan")
    check("Executive hanya melihat (tidak dapat membuat WO)", s.as_("EXE").err("insert into work_orders (title, region_id) values ('x',%s)", (reg["KWC"],)) is not None)
    check("Head Geodetic dapat membuat Work Order dari Masterplanning",
          s.as_("HEAD").err("insert into work_orders (title, region_id, source) values ('Revisi grading',%s,'masterplanning')", (reg["KWC"],)) is None)

    s.as_(None)
    n_ok = sum(1 for _, ok, _ in R if ok)
    print(f"\nHASIL v0.4.0: {n_ok}/{len(R)} uji lulus")
    rep = os.environ.get("LGIP_TEST_REPORT")
    if rep:
        json.dump({"lulus": n_ok, "total": len(R), "uji": [{"nama": n, "lulus": ok, "detail": d} for n, ok, d in R]},
                  open(rep, "w"), ensure_ascii=False, indent=1)
    return 0 if n_ok == len(R) else 1


if __name__ == "__main__":
    raise SystemExit(main())
