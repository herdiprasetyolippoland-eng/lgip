"""Uji v3.1.0 — Tahap 1 paket 1.5: validasi baca berkas (skema, CRS, geometri, metadata), gerbang QA/QC, pelepasan.

    LGIP_DB_URL=... LGIP_STORAGE=local LGIP_LOCAL_STORAGE=/tmp/lgipstore python tests/test_v310.py
Database uji dibuang setelah selesai; uji ini menjalankan worker sungguhan (run_one) dengan modul olah asli.
"""
import hashlib
import json
import os
import sys
import uuid

import psycopg
from psycopg.rows import dict_row

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from lgip_worker import core  # noqa: E402
from lgip_worker.core import Config, run_one  # noqa: E402
from lgip_worker.jobs import HANDLERS  # noqa: E402

CFG = Config()
U_TL, U_DP, U_SV, PID = (str(uuid.uuid4()) for _ in range(4))
E0, N0 = 655000.0, 9309000.0
R = []


def check(name, ok, detail=""):
    R.append(bool(ok))
    print(("  LULUS " if ok else "  GAGAL ") + name + (f" — {str(detail)[:500]}" if not ok and detail != "" else ""), flush=True)


c = psycopg.connect(CFG.db_url, autocommit=True, row_factory=dict_row, options="-c lgip.bypass_guard=on")
def q(s, a=None):
    k = c.execute(s, a); return k.fetchall() if k.description else []
def one(s, a=None):
    r = q(s, a); return list(r[0].values())[0] if r else None
def sup(): c.execute("reset role"); c.execute("select set_config('request.jwt.claim.sub', '', false)")
def sebagai(u): sup(); c.execute("select set_config('request.jwt.claim.sub', %s, false)", (u,)); c.execute("set role authenticated")
def anon(): sup(); c.execute("set role anon")
def gagal(s, a=None):
    try: c.execute(s, a); return ""
    except psycopg.Error as e: return str(e).split("\n")[0]


def berkas(nama, fmt, data, urutan="PNEZD", crs="SRGI2013 / UTM 48S", lengkap=True):
    sup(); fid = str(uuid.uuid4()); path = f"{PID}/{nama}"
    full = os.path.join(CFG.local_dir, "raw-survey", path); os.makedirs(os.path.dirname(full), exist_ok=True); open(full, "wb").write(data)
    c.execute("""insert into survey_files (id, project_id, file_name, format, storage_path, crs_horizontal, crs_vertical, instrument, column_order, uploaded_by, survey_date, sha256)
                 values (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)""",
              (fid, PID, nama, fmt, path, crs, "INAGeoid2020 v1" if lengkap else None, "Uji" if lengkap else None, urutan, U_SV,
               "2026-12-20" if lengkap else None, hashlib.sha256(data).hexdigest() if lengkap else None))
    return fid


def olah(kind, fid, params=None):
    sebagai(U_DP); j = one("select enqueue_job(%s,%s,%s::uuid[],%s::jsonb)", (PID, kind, [fid], json.dumps(params or {}))); sup()
    run_one(CFG, HANDLERS, j)
    r = q("select status, message, result, log from processing_jobs where id=%s", (j,))[0]
    f = q("select validasi, metadata from survey_files where id=%s", (fid,))[0]
    return r, f["validasi"], (f["metadata"] or {}).get("validasi") or {}


def kode(v): return sorted(t["kode"] + ":" + t["tingkat"] for t in v.get("temuan", []))
def titik(fid): return q("select point_no, easting, northing, elevation, code from survey_points where file_id=%s order by point_no::int", (fid,))
def baris(n=1000, rusak=(), z_rusak=(), judul=True, pisah=",", urut="PNEZD", e0=E0, n0=N0):
    L = ["P,N,E,Z,D".replace(",", pisah)] if judul else []
    for i in range(1, n + 1):
        d = {"P": str(i), "N": f"{n0 + (i % 40) * 10:.3f}", "E": f"{e0 + (i // 40) * 10:.3f}", "Z": f"{30 + i * 0.01:.3f}", "D": "BM" if i == 7 else "PT"}
        if i in rusak: d["E"] = "abc"
        if i in z_rusak: d["Z"] = "-"
        L.append(pisah.join(d[k] for k in urut))
    return ("\n".join(L) + "\n").encode()


c.execute("""insert into auth.users (id,email,raw_user_meta_data) values (%s,'tl@uji','{"full_name":"TL Uji"}'),(%s,'dp@uji','{"full_name":"DP Uji"}'),(%s,'sv@uji','{"full_name":"SV Uji"}')""", (U_TL, U_DP, U_SV))
c.execute("update profiles set active=true, role='team_leader' where id=%s", (U_TL,)); c.execute("update profiles set active=true, role='data_processor', region_id=1 where id=%s", (U_DP,))
c.execute("update profiles set active=true, role='surveyor', region_id=1 where id=%s", (U_SV,))
c.execute("update profiles set active=false where id not in (%s,%s,%s)", (U_TL, U_DP, U_SV))
c.execute("""insert into projects (id, code, name, region_id, status, utm_epsg, boundary, start_date, due_date) values (%s,'UJI-310','Uji validasi',1,'active',32748,
             st_multi(st_transform(st_makeenvelope(%s,%s,%s,%s,32748),4326)), current_date-5, current_date+20)""", (PID, E0, N0, E0 + 400, N0 + 400))

print("== Struktur dan hak ==")
check("Tiga angka batas, mode awal catat, kolom validasi boleh kosong", one("select count(*) from ref_batas_validasi where urut < 10") == 3 and one("select value #>> '{}' from app_setting where key='validasi_mode'") == "catat"
      and one("select is_nullable from information_schema.columns where table_name='survey_files' and column_name='validasi'") == "YES")
check("Berkas lama tidak tersentuh: status validasi kosong", one("select count(*) from survey_files where validasi is not null") == 0)
anon(); x = [gagal("select count(*) from ref_batas_validasi"), gagal(f"select validasi_lepas('{uuid.uuid4()}','x')"), gagal(f"select validasi_ditahan('{uuid.uuid4()}')"), gagal(f"select validasi_simpan('{uuid.uuid4()}','{{}}')")]
check("Tanpa login: tabel dan fungsi baru tidak bisa dipakai", all(x), x)
sebagai(U_DP); x = [gagal("update ref_batas_validasi set nilai = 50 where kode='baris_lewat_persen' returning kode"), gagal(f"select validasi_simpan('{uuid.uuid4()}','{{}}')")]
sup(); check("Data Processing membaca angka batas tetapi tidak mengubahnya, dan tidak bisa memanggil fungsi worker", one("select nilai from ref_batas_validasi where kode='baris_lewat_persen'") == 1 and x[1] != "", x)

print("== Berkas bersih ==")
f1 = berkas("bersih.csv", "CSV", baris())
r, st, v = olah("ingest", f1)
p = titik(f1)
check("Berkas bersih: selesai, 1.000 titik, status lolos, 0 dilewati, tanpa temuan", r["status"] == "done" and len(p) == 1000 and st == "lolos" and v.get("dilewati") == 0 and v.get("temuan") == [], (r["message"], st, v))
check("Titik yang terbaca sama persis dengan isi berkas", all(abs(float(a["easting"]) - (E0 + (i // 40) * 10)) < 1e-9 and abs(float(a["northing"]) - (N0 + (i % 40) * 10)) < 1e-9 and abs(float(a["elevation"]) - (30 + i * 0.01)) < 1e-9
                                                             for i, a in enumerate(p, 1)) and p[6]["code"].lower() == "bm")
check("Laporan mencatat baris judul, kolom yang dipakai, pusat data, dan jarak ke blok", v.get("baris_judul") is True and v["kolom"].get("cara") == "urutan kolom PNEZD" and v["kolom"].get("E") == 3 and v["kolom"].get("N") == 2
      and v["kolom"].get("jarak_blok_km") is not None and v["kolom"]["jarak_blok_km"] < 1, v.get("kolom"))
check("Hasil pekerjaan menyebut status validasi", r["result"]["berkas"][0].get("validasi") == "lolos" and r["result"]["berkas"][0].get("dilewati") == 0, r["result"])

print("== Baris rusak ==")
f2 = berkas("lima-rusak.csv", "CSV", baris(rusak=(101, 202, 303, 404, 505)))
r, st, v = olah("ingest", f2)
check("Lima baris rusak dari 1.000: 995 titik, 5 dilewati dengan nomor baris dan sebabnya", r["status"] == "done" and len(titik(f2)) == 995 and v.get("dilewati") == 5
      and v["rincian_lewat"] == [{"sebab": "E atau N bukan angka", "jumlah": 5, "baris": [102, 203, 304, 405, 506]}], v.get("rincian_lewat"))
check("0,5% di bawah batas 1%: temuan ringan, status catatan", st == "catatan" and kode(v) == ["BARIS_DILEWATI:ringan"], (st, kode(v)))
f3 = berkas("duapersen.csv", "CSV", baris(rusak=tuple(range(50, 1000, 50)) + (7,)))
r, st, v = olah("ingest", f3)
check("2% di atas batas: temuan berat, tetapi mode catat tidak menahan", st == "catatan" and kode(v) == ["BARIS_DILEWATI:berat"] and v.get("berat") == 1 and v.get("mode") == "catat", (st, kode(v), v.get("mode")))
check("Contoh nomor baris dibatasi 20 per sebab", v["dilewati"] == 20 and len(v["rincian_lewat"][0]["baris"]) == 20, v["rincian_lewat"])
sebagai(U_DP); x = gagal("select run_qaqc(%s)", (f3,)); sup()
check("Mode catat: berkas dengan temuan berat tetap bisa masuk QA/QC", x == "", x)
f4 = berkas("elevasi.csv", "CSV", baris(n=200, z_rusak=(10, 20)))
r, st, v = olah("ingest", f4)
check("Elevasi bukan angka tidak lagi menghentikan pekerjaan: 200 titik, dua tanpa elevasi, barisnya dicatat", r["status"] == "done" and len(titik(f4)) == 200 and one("select count(*) from survey_points where file_id=%s and elevation is null", (f4,)) == 2
      and v["rincian_catat"] == [{"sebab": "elevasi bukan angka, disimpan tanpa elevasi", "jumlah": 2, "baris": [11, 21]}], (r["message"], v.get("rincian_catat")))
f5 = berkas("huruf.csv", "CSV", baris(n=50).replace(b"PT\n", b"PT\xff\n", 3))
r, st, v = olah("ingest", f5)
check("Huruf rusak dicatat sebagai temuan ringan", r["status"] == "done" and "HURUF_RUSAK:ringan" in kode(v), kode(v))

print("== Angka batas bisa diubah Section Head ==")
sebagai(U_TL); x = gagal("update ref_batas_validasi set nilai = 5 where kode='baris_lewat_persen'"); sup()
f6 = berkas("duapersen-b.csv", "CSV", baris(rusak=tuple(range(50, 1000, 50)) + (7,)))
r, st, v = olah("ingest", f6)
check("Batas dinaikkan ke 5%: berkas 2% menjadi temuan ringan", x == "" and kode(v) == ["BARIS_DILEWATI:ringan"], (x, kode(v)))
c.execute("update ref_batas_validasi set nilai = 1 where kode='baris_lewat_persen'")

print("== Mode tahan ==")
c.execute("update app_setting set value='\"tahan\"' where key='validasi_mode'"); c.execute("delete from notifications")
f7 = berkas("koma.csv", "CSV", baris(n=300, pisah=";").replace(b".", b","))
r, st, v = olah("ingest", f7)
check("Berkas berkoma desimal: ditahan dengan sebabnya", r["status"] == "done" and st == "ditahan" and "KOMA_DESIMAL:berat" in kode(v) and "koma sebagai tanda desimal" in json.dumps(v, ensure_ascii=False), (st, kode(v)))
n = q("select user_id::text u, kind, title, body from notifications where kind='validasi_tahan'")
check("Notifikasi berkas ditahan ke pengunggah dan Section Head, menyebut sebabnya", sorted(x["u"] for x in n) == sorted([U_SV, U_TL]) and "koma.csv" in n[0]["title"] and "koma" in n[0]["body"], n)
check("Ringkasan pekerjaan menyebut berkas ditahan", "ditahan validasi" in (r["result"].get("ringkasan") or ""), r["result"].get("ringkasan"))
f8 = berkas("tertukar.csv", "CSV", baris(n=300, urut="PENZD"))
r, st, v = olah("ingest", f8)
check("E dan N tertukar: ditahan, menyebut nilai tengahnya", st == "ditahan" and "EN_TERTUKAR:berat" in kode(v) and "JAUH_DARI_BLOK:berat" not in kode(v), (st, kode(v)))
f9 = berkas("zona.csv", "CSV", baris(n=300, e0=255000.0))
r, st, v = olah("ingest", f9)
t = [x for x in v.get("temuan", []) if x["kode"] == "JAUH_DARI_BLOK"]
check("Zona keliru: ditahan, menyebut jarak ke blok dan batasnya", st == "ditahan" and len(t) == 1 and 390 < t[0]["angka"]["km"] < 410 and "Batas 25 km" in t[0]["pesan"], (st, v.get("temuan")))
f10 = berkas("tanpacrs.csv", "CSV", baris(n=100), crs=None, lengkap=False)
r, st, v = olah("ingest", f10)
check("CRS kosong: ditahan; keterangan lain yang kurang menjadi catatan", st == "ditahan" and "CRS_KOSONG:berat" in kode(v) and "METADATA_KURANG:ringan" in kode(v)
      and [x for x in v["temuan"] if x["kode"] == "METADATA_KURANG"][0]["angka"]["kurang"] == ["alat ukur", "tanggal ukur", "CRS vertikal", "sidik berkas"], (st, v.get("temuan")))
f11 = berkas("kosong.csv", "CSV", b"P,N,E,Z,D\nA,x,y,z,PT\nB,x,y,z,PT\n")
r, st, v = olah("ingest", f11)
check("Tidak ada titik terbaca: ditahan", r["status"] == "done" and st == "ditahan" and "TANPA_TITIK:berat" in kode(v), (r["message"], st, kode(v)))

print("== Gerbang dan pelepasan ==")
sebagai(U_DP); x = gagal("select run_qaqc(%s)", (f7,)); y = gagal("select create_processed_version(%s, '{}'::jsonb)", (f7,)); z = gagal("update survey_files set validasi='lolos' where id=%s", (f7,)); sup()
check("Berkas ditahan tidak bisa masuk QA/QC dan tidak bisa dibuat versi olahnya", "ditahan oleh validasi" in x and "ditahan oleh validasi" in y, (x, y))
check("Status validasi tidak bisa diubah langsung oleh pengguna", "hanya diubah oleh worker" in z and one("select validasi from survey_files where id=%s", (f7,)) == "ditahan", z)
check("Tidak ada catatan QA/QC yang tertinggal dari percobaan yang ditolak", one("select count(*) from qaqc_runs where file_id=%s", (f7,)) == 0)
sebagai(U_DP); x = gagal("select validasi_lepas(%s,'coba')", (f8,)); sebagai(U_TL); y = gagal("select validasi_lepas(%s,' ')", (f8,)); z = gagal("select validasi_lepas(%s,'x')", (f1,)); sup()
check("Pelepasan: hanya Section Head, catatan wajib, hanya untuk berkas yang ditahan", "Hanya Section Head" in x and "Catatan wajib" in y and "tidak sedang ditahan" in z, (x, y, z))
c.execute("delete from notifications")
sebagai(U_TL); x = gagal("select validasi_lepas(%s,'Urutan kolom sudah dicek, berkas dari alat lama')", (f9,)); sup()
f = q("select validasi, metadata from survey_files where id=%s", (f9,))[0]
check("Section Head melepas dengan catatan: status dilepas, pelepas dan catatan tercatat, temuan tetap ada", x == "" and f["validasi"] == "dilepas" and f["metadata"]["validasi"]["lepas"]["oleh"] == U_TL
      and "alat lama" in f["metadata"]["validasi"]["lepas"]["catatan"] and len(f["metadata"]["validasi"]["temuan"]) >= 1, (x, f))
n = q("select user_id::text u, kind, body from notifications where kind='validasi_lepas'")
check("Notifikasi pelepasan ke pengunggah", [x["u"] for x in n] == [U_SV] and "alat lama" in n[0]["body"], n)
sebagai(U_DP); x = gagal("select run_qaqc(%s)", (f9,)); sup()
check("Setelah dilepas, berkas bisa masuk QA/QC", x == "" and one("select count(*) from qaqc_runs where file_id=%s", (f9,)) == 1, x)
check("Pelepasan tercatat di riwayat perubahan", one("select count(*) from audit_log where table_name='survey_files' and row_id=%s", (f9,)) >= 1)

print("== Layer ==")
gj = lambda feats: json.dumps({"type": "FeatureCollection", "features": [{"type": "Feature", "properties": {"nama": f"F{i}"}, "geometry": g} for i, g in enumerate(feats)]}).encode()
kupu = {"type": "Polygon", "coordinates": [[[106.60, -6.25], [106.61, -6.24], [106.61, -6.25], [106.60, -6.24], [106.60, -6.25]]]}
kotak = {"type": "Polygon", "coordinates": [[[106.60, -6.25], [106.61, -6.25], [106.61, -6.24], [106.60, -6.24], [106.60, -6.25]]]}
f12 = berkas("campur.geojson", "GEOJSON", gj([kotak, kupu, None]))
r, st, v = olah("layer_import", f12, {"name": "Uji campur"})
check("Layer dengan satu geometri memotong diri dan satu tanpa geometri: jumlahnya tercatat, tidak ditahan", r["status"] == "done" and st == "catatan" and v["kolom"].get("tidak_sah") == 1 and v["kolom"].get("diperbaiki") == 1
      and v["kolom"].get("geometri_kosong") == 1 and kode(v) == ["GEOMETRI_KOSONG:ringan", "GEOMETRI_TIDAK_SAH:ringan"], (r["message"], st, v))
f13 = berkas("rusak.geojson", "GEOJSON", gj([kupu, kupu]))
r, st, v = olah("layer_import", f13, {"name": "Uji rusak"})
check("Layer yang semua geometrinya tidak sah: ditahan", r["status"] == "done" and st == "ditahan" and "GEOMETRI_TIDAK_SAH:berat" in kode(v), (r["message"], st, kode(v)))
check("Fitur layer tetap tersimpan seperti sebelumnya", one("select count(*) from spatial_features sf join spatial_layers l on l.id = sf.layer_id where l.source_file_id=%s", (f12,)) == 2)

print("== Laporan ==")
check("Setiap laporan memuat angka batas yang dipakai dan waktu", all(k in v for k in ("batas", "pada", "status", "mode")) and v["batas"]["jarak_blok_km"] == 25, v)
check("Ukuran laporan terbesar di bawah 4 kB", one("select max(octet_length((metadata -> 'validasi')::text)) from survey_files where project_id=%s", (PID,)) < 4096)
check("Versi worker 2.6.1", core.VERSION == "2.6.1")

print(f"HASIL: {sum(R)}/{len(R)} lulus")
sys.exit(0 if all(R) else 1)
