"""Uji integrasi v0.3.0: register instrumen, integrasi Field App / QA/QC / alert, dan jalur QField–GeoPackage.

    LGIP_DB_URL=... LGIP_STORAGE=local LGIP_LOCAL_STORAGE=/tmp/lgipstore python tests/test_v030.py
Butuh PostgreSQL + PostGIS dengan skrip 01–06 dan /usr/bin/python3.12 ber-PyQGIS untuk simulasi QField.
"""
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import uuid
import zipfile

import psycopg
from psycopg.rows import dict_row

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
from lgip_worker.core import Config, run_one  # noqa: E402
from lgip_worker.jobs import HANDLERS  # noqa: E402

CFG = Config()
R = []
TL, DP, SV = ("00000000-0000-0000-0000-0000000000d1", "00000000-0000-0000-0000-0000000000d2", "00000000-0000-0000-0000-0000000000d3")
PID = "10000000-0000-0000-0000-0000000000e1"
AID = "20000000-0000-0000-0000-0000000000e1"


def check(n, ok, d=""):
    R.append((n, bool(ok), d))
    print(("  LULUS " if ok else "  GAGAL ") + n + (f" — {d}" if d else ""), flush=True)


def as_user(c, uid):
    c.execute("set role authenticated")
    c.execute("select set_config('request.jwt.claim.sub', %s, false)", (uid,))


def new_handover(c):
    """v0.4.1: data lapangan masuk lewat serah terima (satu jalur masuk data)."""
    hid = str(uuid.uuid4())
    c.execute("insert into data_handovers (id, assignment_id, from_user, kind, note) values (%s,%s,%s,'qfield','hasil QField')", (hid, AID, SV))
    return hid


def run_queued(c):
    while run_one(CFG, HANDLERS):
        pass


def main():
    conn = psycopg.connect(CFG.db_url, autocommit=True, row_factory=dict_row)
    c = conn.cursor()
    # ---------- data dasar ----------
    c.execute("""insert into auth.users (id,email) values (%s,'tl@v3'),(%s,'dp@v3'),(%s,'sv@v3') on conflict do nothing""", (TL, DP, SV))
    kwc = c.execute("select id from regions where code='KWC'").fetchone()["id"]
    c.execute("update profiles set active=true, role='team_leader' where id=%s", (TL,))
    c.execute("update profiles set active=true, role='data_processor', region_id=%s where id=%s", (kwc, DP))
    c.execute("update profiles set active=true, role='surveyor', region_id=%s where id=%s", (kwc, SV))
    c.execute("""insert into projects (id, code, name, region_id, status, utm_epsg, boundary, start_date, due_date)
                 values (%s,'KWC-2026-901','Uji QField',%s,'active',32748, st_multi(st_transform(st_makeenvelope(670000,9300000,670300,9300300,32748),4326)),
                         current_date-3, current_date+20) on conflict do nothing""", (PID, kwc))
    c.execute("""insert into assignments (id, project_id, title, assigned_to, due_date, area)
                 values (%s,%s,'Topo blok uji',%s,current_date+5, st_multi(st_transform(st_makeenvelope(670050,9300050,670200,9300200,32748),4326)))
                 on conflict do nothing""", (AID, PID, SV))
    # titik kontrol tervalidasi (BM) untuk paket
    fbm = str(uuid.uuid4())
    c.execute("""insert into survey_files (id, project_id, file_name, format, storage_path, stage, crs_horizontal, crs_vertical)
                 values (%s,%s,'bm_validated.csv','CSV','db://bm','validated','SRGI2013','INAGeoid2020')""", (fbm, PID))
    c.execute("""insert into survey_points (project_id, file_id, stage, point_no, easting, northing, elevation, code, description)
                 values (%s,%s,'validated','BM-01',670100,9300100,30.512,'BM','BM proyek'),(%s,%s,'validated','CP-02',670150,9300150,30.9,'CP','GCP')""",
              (PID, fbm, PID, fbm))

    # ---------- 1. register ----------
    rows = c.execute("select id_instrumen, status_kalibrasi, boleh_dipakai from v_equipment_register").fetchall()
    reg = {r["id_instrumen"]: r for r in rows}
    exp = {"INS-GMTD-WP-01": ("Kedaluwarsa", False), "INS-KWC-LDR-01": ("Belum ada data", False), "INS-KWC-UAV-01": ("Tidak wajib", True),
           "INS-KWC-GNSS-01": ("Berlaku", True)}
    check("Register: status kalibrasi & boleh dipakai sesuai dokumen (sampel 4 alat)",
          all((reg[k]["status_kalibrasi"], reg[k]["boleh_dipakai"]) == v for k, v in exp.items()),
          json.dumps({k: [reg[k]["status_kalibrasi"], reg[k]["boleh_dipakai"]] for k in exp}))
    st = c.execute("select equipment_cal_status((select id from equipment where code='INS-KWC-GNSS-01'), '2027-02-11') s").fetchone()["s"]
    check("Status kalibrasi dihitung per tanggal (GNSS-01 pada 11-02-2027 → Kedaluwarsa)", st == "Kedaluwarsa", st)
    # kalibrasi baru memperbarui calibration_due otomatis
    c.execute("insert into equipment_calibrations (equipment_id, calibrated_on, institution) select id, '2026-12-01', 'Lab uji' from equipment where code='INS-GMTD-WP-01'")
    r = c.execute("select calibration_due, (select status_kalibrasi from v_equipment_register where id_instrumen='INS-GMTD-WP-01') s from equipment where code='INS-GMTD-WP-01'").fetchone()
    check("Kalibrasi baru → masa berlaku +12 bulan & status kembali Berlaku", str(r["calibration_due"]) == "2027-12-01" and r["s"] == "Berlaku", str(r))
    c.execute("delete from equipment_calibrations where institution='Lab uji'")

    # ---------- 2. Field App: alat tidak laik ditandai + alert A12 ----------
    as_user(c, SV)
    wp = c.execute("select id from equipment where code='INS-GMTD-WP-01'").fetchone()
    c.execute("reset role")
    c.execute("update equipment set region_id=%s where code='INS-KWC-LDR-01'", (kwc,))
    ldr = c.execute("select id from equipment where code='INS-KWC-LDR-01'").fetchone()["id"]
    gn = c.execute("select id from equipment where code='INS-KWC-GNSS-01'").fetchone()["id"]
    as_user(c, SV)
    c.execute("""insert into field_reports (client_id, assignment_id, activities, equipment_ids) values (gen_random_uuid(), %s, 'uji alat', %s::uuid[])""",
              (AID, [str(gn), str(ldr)]))
    c.execute("reset role")
    iss = c.execute("select equipment_issues from field_reports where activities='uji alat'").fetchone()["equipment_issues"]
    check("Laporan lapangan tetap tersimpan; alat tidak laik ditandai (LiDAR)", len(iss) == 1 and "INS-KWC-LDR-01" in iss[0], str(iss))
    c.execute("select generate_alerts()")
    a = c.execute("select count(*) n from alerts where rule_code='A12_EQUIP_UNUSABLE_USED' and status<>'resolved'").fetchone()["n"]
    check("Alert A12 'instrumen tidak laik dipakai' muncul di Command Center", a == 1)

    # ---------- 3. Paket QField ----------
    as_user(c, SV)
    jid = c.execute("select request_qfield_package(%s) j", (AID,)).fetchone()["j"]
    c.execute("reset role")
    run_one(CFG, HANDLERS, jid)
    j = c.execute("select status, message, result from processing_jobs where id=%s", (jid,)).fetchone()
    check("Surveyor meminta paket QField; worker membuatnya", j["status"] == "done", j["message"])
    res = j["result"]
    f = c.execute("select * from survey_files where id=%s", (res["file_id"],)).fetchone()
    zbytes = open(os.path.join(CFG.local_dir, f["bucket"], f["storage_path"]), "rb").read()
    zn = zipfile.ZipFile(io.BytesIO(zbytes)).namelist()
    check("Paket berisi proyek .qgs, GeoPackage, panduan", {"lgip_lapangan.qgs", "lgip_lapangan.gpkg", "BACA_SAYA.txt"} <= set(zn), str(zn))
    check("Paket memuat titik kontrol BM/CP tervalidasi & alat laik dari register", res["titik_kontrol"] == 2 and res["alat_laik"] >= 8,
          f"kontrol {res['titik_kontrol']}, alat {res['alat_laik']}")

    # ---------- 4. Kerja lapangan di QField (disimulasikan dengan mesin QGIS) ----------
    work = tempfile.mkdtemp()
    zipfile.ZipFile(io.BytesIO(zbytes)).extractall(work)
    p = subprocess.run(["/usr/bin/python3.12", os.path.join(HERE, "qfield_simulate.py"), work, "INS-KWC-GNSS-01"],
                       capture_output=True, text=True, env=os.environ | {"QT_QPA_PLATFORM": "offscreen"})
    sim = json.loads([ln for ln in p.stdout.splitlines() if ln.startswith("{")][-1])
    check("QGIS/QField membuka proyek, CRS EPSG:32748", sim["proyek_terbaca"] and sim["crs"] == "EPSG:32748", sim["judul"])
    check("Semua layer valid (path relatif ke GeoPackage)", all(v["valid"] for v in sim["layer"].values()), json.dumps(sim["layer"])[:200])
    w = sim["widget"]
    check("Formulir: kode & alat = daftar pilihan, foto = lampiran, waktu = tanggal",
          w["kode"] == "ValueRelation" and w["alat"] == "ValueRelation" and w["foto"] == "ExternalResource" and w["waktu"] == "DateTime", json.dumps(w))
    dv = sim["nilai_otomatis"]
    check("Nilai otomatis: uuid, no. titik berurutan, metode, waktu", dv["uuid"] and dv["no_titik"] == "1" and dv["metode"] == "GNSS RTK" and dv["waktu"],
          json.dumps(dv))
    check("Extent peta = area penugasan (+margin)", 670000 < sim["extent"][0] < 670050 and sim["extent"][2] > 670200, str(sim["extent"]))
    check("Titik kontrol hanya-baca", sim["ro_titik_kontrol_tidak_bisa_edit"])
    check("Input lapangan tersimpan (3 titik, 1 garis, 1 area)", sim["simpan_titik"] and sim["simpan_garis"] and sim["simpan_area"])

    # ---------- 5. Kirim balik: ZIP folder → unggah sebagai surveyor → impor otomatis ----------
    zpath = shutil.make_archive(os.path.join(tempfile.mkdtemp(), "hasil_qfield"), "zip", work)
    data = open(zpath, "rb").read()
    path = f"{PID}/qfield/{uuid.uuid4()}_hasil_qfield.zip"
    os.makedirs(os.path.dirname(os.path.join(CFG.local_dir, "raw-survey", path)), exist_ok=True)
    open(os.path.join(CFG.local_dir, "raw-survey", path), "wb").write(data)
    as_user(c, SV)
    up = c.execute("""insert into survey_files (project_id, assignment_id, handover_id, file_name, format, storage_path, size_bytes, stage, metadata)
                      values (%s,%s,%s,'hasil_qfield.zip','ZIP',%s,%s,'raw', %s) returning id""",
                   (PID, AID, new_handover(c), path, len(data), json.dumps({"source": "qfield", "package_id": res["package_id"]}))).fetchone()["id"]
    c.execute("reset role")
    q = c.execute("select id, kind, status from processing_jobs where %s = any(input_file_ids)", (up,)).fetchone()
    check("Unggahan bertanda QField otomatis menjadi pekerjaan impor", q and q["kind"] == "qfield_import" and q["status"] == "queued")
    run_queued(c)
    q = c.execute("select status, message, result from processing_jobs where id=%s", (q["id"],)).fetchone()
    check("Impor QField selesai", q["status"] == "done", q["message"])
    pts = c.execute("select point_no, code, elevation, ext_id, stage from survey_points where file_id=%s order by point_no", (up,)).fetchall()
    check("3 titik RAW masuk dengan Z dari GNSS & uuid QField", len(pts) == 3 and all(p["ext_id"] and p["stage"] == "raw" for p in pts)
          and abs(pts[0]["elevation"] - 31.25) < 1e-6, json.dumps(pts, default=str)[:180])
    fr = c.execute("select equipment_id, survey_date, metadata from survey_files where id=%s", (up,)).fetchone()
    check("Instrumen & tanggal ukur terisi otomatis dari formulir QField", fr["equipment_id"] == gn and fr["survey_date"] is not None,
          f"{fr['survey_date']}")
    check("Foto lapangan ikut terunggah", fr["metadata"]["qfield"]["foto"] == 1 and fr["metadata"]["qfield"]["foto_titik"][0]["path"])
    lay = c.execute("select feature_count from spatial_layers where source_file_id=%s", (up,)).fetchone()
    check("Garis & area masuk sebagai layer spasial", lay and lay["feature_count"] == 2)
    qr = c.execute("select result from qaqc_runs where file_id=%s", (up,)).fetchone()
    check("QA/QC otomatis dijalankan setelah impor", qr is not None, qr and qr["result"])
    imp = c.execute("select * from qfield_imports where file_id=%s", (up,)).fetchone()
    check("Jejak impor terhubung ke paket asal", str(imp["package_id"]) == res["package_id"])

    # ---------- 6. Unggah ulang (duplikat) ----------
    path2 = path.replace("hasil_qfield", "hasil_qfield_ulang")
    open(os.path.join(CFG.local_dir, "raw-survey", path2), "wb").write(data)
    up2 = c.execute("""insert into survey_files (project_id, file_name, format, storage_path, stage, metadata, uploaded_by)
                       values (%s,'hasil_qfield_ulang.zip','ZIP',%s,'raw',%s,%s) returning id""",
                    (PID, path2, json.dumps({"source": "qfield"}), SV)).fetchone()["id"]
    run_queued(c)
    r2 = c.execute("select result from processing_jobs where %s = any(input_file_ids)", (up2,)).fetchone()["result"]
    check("Unggah ulang tidak menggandakan titik maupun garis/area", r2["titik_baru"] == 0 and r2["titik_dilewati_duplikat"] == 3
          and r2["garis_area"] == 0, r2["ringkasan"])

    # ---------- 7. QA/QC Q12: data dari instrumen tidak laik ----------
    c.execute("update survey_files set equipment_id = %s, survey_date = current_date where id=%s", (ldr, up))
    c.execute("select run_qaqc_system(%s) r", (up,))
    rr = c.execute("select result, summary from qaqc_runs where file_id=%s order by run_at desc limit 1", (up,)).fetchone()
    check("QA/QC Q12: data dari instrumen tanpa kalibrasi berlaku → FAIL", rr["result"] == "fail" and "Q12_INSTRUMENT_CAL" in rr["summary"],
          json.dumps(rr["summary"]))

    # ---------- 8. paket dari proyek lain ditolak ----------
    PID2 = str(uuid.uuid4())
    c.execute("""insert into projects (id, code, name, region_id, status, utm_epsg) values (%s,'KWC-2026-902','Proyek lain',%s,'active',32748)""", (PID2, kwc))
    path3 = f"{PID2}/qfield/x.zip"
    os.makedirs(os.path.dirname(os.path.join(CFG.local_dir, "raw-survey", path3)), exist_ok=True)
    open(os.path.join(CFG.local_dir, "raw-survey", path3), "wb").write(data)
    up3 = c.execute("""insert into survey_files (project_id, file_name, format, storage_path, stage, metadata, uploaded_by)
                       values (%s,'salah_proyek.zip','ZIP',%s,'raw',%s,%s) returning id""", (PID2, path3, json.dumps({"source": "qfield"}), SV)).fetchone()["id"]
    run_queued(c)
    r3 = c.execute("select status, message from processing_jobs where %s = any(input_file_ids)", (up3,)).fetchone()
    check("Paket QField yang diunggah ke proyek lain ditolak dengan pesan jelas", r3["status"] == "failed" and "KWC-2026-901" in r3["message"], r3["message"])

    ok = sum(o for _, o, _ in R)
    print(f"\nHASIL v0.3.0: {ok}/{len(R)} uji lulus")
    json.dump([{"uji": n, "lulus": o, "rincian": d} for n, o, d in R], open(os.environ.get("LGIP_TEST_REPORT", "/tmp/lgip_v030.json"), "w"),
              indent=1, ensure_ascii=False)
    sys.exit(0 if ok == len(R) else 1)


if __name__ == "__main__":
    main()
