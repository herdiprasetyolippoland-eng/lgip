"""Jalur otomatis (v3.42.0): data ukur yang tiba dibaca, diperiksa QA/QC, lalu dibuat permukaannya.

Modul ini hanya merangkai mesin yang sudah ada. Membaca memakai handle_ingest, versi olah memakai create_processed_version,
penilaian memakai run_qaqc, dan permukaan dikirim sebagai pekerjaan terrain biasa, jadi hasilnya sama dengan yang dijalankan manual.
Keadaannya dicatat lewat rantai_catat() di database; kembaliannya False bila jalur sudah diganti kiriman yang lebih baru atau dijeda.
"""
from __future__ import annotations

import dataclasses
import hashlib
import io
import json
import time

from . import validasi as V
from .core import Job, JobError

NAMA = {"baca": "Baca titik", "qaqc": "QA/QC", "permukaan": "Permukaan", "banding": "Banding"}
MUKA = ("topo_perubahan", "rencana_grading", "opname", "serah")
TEKS = ("CSV", "TXT", "PNT")
# bawaan yang sama dengan formulir Buat surface di Portal
TERRAIN = {"kind": "EG", "contour_minor": 0.5, "contour_major": 2.5, "boundary_buffer": 0, "exclude_codes": ["PHN", "TL", "BGN"],
           "suitability": {"s1_max_slope": 8, "s2_max_slope": 15, "s3_max_slope": 25, "flood_elevation": None}, "anomaly_min_abs": 0.3, "steep_pct": 100}


class Berhenti(Exception):
    """Jalur berhenti di satu langkah: sebab dan saran untuk Data Processing."""

    def __init__(self, sebab: str, saran: str | None = None, rincian: dict | None = None):
        super().__init__(sebab)
        self.sebab, self.saran, self.rincian = sebab, saran, rincian or {}


class Usang(Exception):
    """Jalur ini sudah diganti atau dijeda."""


kecil = lambda t: t if t[:3].isupper() else t[:1].lower() + t[1:]                  # CRS, BM, dan singkatan lain tetap huruf besar
angka = lambda x, d=0: f"{float(x):,.{d}f}".replace(",", " ").replace(".", ",").replace(" ", ".")


def duga_urutan(teks: str) -> str | None:
    """PNEZD atau PENZD dari besaran kolom kedua dan ketiga; aturan yang sama dipakai Portal dan HP (colOrder)."""
    from statistics import median
    a, b = [], []
    for baris in teks.splitlines():
        k = [x.strip() for x in (baris.split(",") if "," in baris else baris.split(";") if ";" in baris else baris.split())]
        try:
            if len(k) >= 4:
                u, v = float(k[1]), float(k[2])
                a.append(abs(u))
                b.append(abs(v))
        except ValueError:
            continue
        if len(a) >= 50:
            break
    if not a:
        return None
    u, v = median(a), median(b)
    return "PNEZD" if u > 1e6 > v else "PENZD" if v > 1e6 > u else None


def _baca_teks(data: bytes, f: dict, lap):
    import pandas as pd
    from .jobs import _points_from_table
    txt = data.decode("utf-8", errors="replace")
    V.periksa_teks(lap, txt)
    if lap.punya("KOMA_DESIMAL"):
        return []
    sep = "," if "," in txt[:2000] else (";" if ";" in txt[:2000] else r"\s+")
    df = pd.read_csv(io.StringIO(txt), sep=sep, header=None, engine="python", dtype=str)
    df.columns = [str(i) for i in range(df.shape[1])]
    return _points_from_table(df, f.get("column_order") or "PNEZD", lap)


def _tunggu_titik(job: Job, fid, harap: int, baru: bool) -> int:
    """Titik yang sedang dikirim browser atau HP ditunggu sampai lengkap, paling lama satu menit."""
    hitung = lambda: job.q1("select count(*) n from survey_points where file_id = %s", (fid,))["n"]
    n = hitung()
    for _ in range(12 if baru else 0):
        if n >= harap:
            break
        job.conn.commit()
        time.sleep(5)
        n = hitung()
    return n


def baca(job: Job, B: dict, F: list) -> dict:
    """Membaca titik berkas yang belum terbaca, dan memeriksa berkas yang titiknya sudah dibaca browser atau HP."""
    from .jobs import handle_ingest
    total, rinci = 0, []
    for f in F:
        nama = f["file_name"]
        di = f"{nama}: " if len(F) > 1 else ""                                                 # nama berkas disebut hanya bila ada pilihannya
        job.q("select id from survey_files where id = %s for update", (f["id"],))                # browser yang membaca bersamaan menunggu di sini
        ada = job.q1("select count(*) n from survey_points where file_id = %s", (f["id"],))["n"]
        data = None
        if f["format"] in TEKS and (not ada or not f["validasi"] or B["pemicu"] == "ulang" and f["validasi"] != "dilepas"):
            try:
                data = job.store.download(f["bucket"], f["storage_path"])
            except Exception as e:  # noqa: BLE001
                if not ada:
                    raise
                job.log(f"{nama}: berkas asli tidak terjangkau, hanya titik di database yang diperiksa ({type(e).__name__})")
        if data is not None and not f.get("column_order"):
            o = duga_urutan(data.decode("utf-8", errors="replace"))
            if o:
                job.exec("update survey_files set column_order = %s where id = %s", (o, f["id"]))
                f["column_order"] = o
        if not ada:
            p = {"source_epsg": int(f["epsg"])} if f.get("epsg") and int(f["epsg"]) != job.epsg else {}
            try:
                handle_ingest(dataclasses.replace(job, row={**job.row, "input_file_ids": [f["id"]], "params": p}))
            except JobError as e:
                raise Berhenti(f"{nama} tidak bisa dibaca. " + str(e).removeprefix(nama + ": "), "Periksa berkasnya, lalu minta PIC mengirim ulang.", {"berkas": str(f["id"])}) from e
            job.conn.commit()                                                                   # titik dan laporan bacanya disimpan walau jalurnya berhenti
        elif data is not None:
            lap = V.Laporan(V.batas(job))
            try:
                pts = _baca_teks(data, f, lap)
            except Exception as e:  # noqa: BLE001 — titiknya sudah ada di database, jadi berkas yang sulit diurai hanya dicatat
                job.log(f"{nama}: pemeriksaan ulang dilewati ({type(e).__name__})")
                pts = None
            if pts is not None:
                n = _tunggu_titik(job, f["id"], len(pts), f["baru"])
                if n < len(pts):
                    raise Berhenti(f"{di}Baru {angka(n)} dari {angka(len(pts))} titik yang masuk.", "Pengiriman titiknya terputus. Kembalikan kiriman ini, lalu minta PIC mengirim ulang.", {"berkas": str(f["id"])})
                lap.terbaca = len(pts)
                V.periksa_titik(lap, job, f, pts, int(f.get("epsg") or job.epsg), True)
                lap.tutup()
                V.simpan(job, f["id"], lap)
                job.conn.commit()
        r = job.q1("""select f.validasi, f.metadata #> '{validasi,temuan}' temuan, (select count(*) from survey_points s where s.file_id = f.id) n,
                        coalesce((select k.datum_tinggi from survey_files k where k.parent_file_id = f.id and k.stage <> 'raw' and not (k.metadata ? 'product') order by k.uploaded_at desc limit 1), f.datum_tinggi) datum,
                        (select nama from ref_datum_tinggi d where d.kode = f.datum_tinggi) datum_nama from survey_files f where f.id = %s""", (f["id"],))
        berat = [t for t in (r["temuan"] or []) if t.get("tingkat") == "berat"]
        if r["validasi"] != "dilepas" and berat:
            raise Berhenti(di + " ".join(t["pesan"] for t in berat[:2]), berat[0].get("saran"), {"berkas": str(f["id"]), "temuan": berat})
        if not r["n"]:
            raise Berhenti(f"{nama} tidak berisi titik yang bisa dibaca.", "Periksa pemisah dan urutan kolomnya, lalu minta PIC mengirim ulang.", {"berkas": str(f["id"])})
        if B["datum"] and r["datum"] and r["datum"] != B["datum"]:
            raise Berhenti(f"{nama} memakai datum tinggi {r['datum_nama'] or r['datum']}, proyek memakai {B['datum_nama']}.",
                           "Koreksi tingginya lewat Transformasi CRS dan geoid, atau minta PIC mengirim ulang dengan datum proyek.", {"berkas": str(f["id"]), "datum": r["datum"]})
        total += r["n"]
        rinci.append({"berkas": nama, "titik": r["n"], "validasi": r["validasi"]})
        job.conn.commit()
    asing = job.q("""select distinct code_base(s.code) k from survey_points s where s.file_id = any(%s::uuid[]) and coalesce(s.code, '') <> ''
                     and not exists (select 1 from survey_code_dictionary d where d.code = code_base(s.code) and d.active) and not exists (select 1 from survey_code_alias a where upper(a.alias) = upper(trim(s.code))) order by 1 limit 6""", ([str(f["id"]) for f in F],))
    kabur = [x["k"] for x in asing]
    return {"pesan": f"{angka(total)} titik dari {len(F)} berkas" + (f", kode asing: {', '.join(kabur)}" if kabur else ", semua kode dikenal"), "rincian": {"berkas": rinci, "kode_asing": kabur}}


def _olahan(job: Job, fid):
    return job.q1("select id, file_qa(id) qa, qa_ok(id) ok, lineage from survey_files where parent_file_id = %s and stage <> 'raw' and not (metadata ? 'product') order by uploaded_at desc, version desc limit 1", (fid,))


def qaqc(job: Job, B: dict, F: list) -> dict:
    """Satu versi olah dan satu penilaian QA/QC per berkas. Versi yang sudah dinilai dipakai lagi, kecuali diminta diulang."""
    alias = {r["alias"]: r["code"] for r in job.q("select alias, code from survey_code_alias order by alias")}
    opsi = {"uppercase_code": True, "drop_exact_duplicates": True, "drop_missing_coord": False, "code_map": alias, "z_offset": 0}
    paksa, olah_baru = B["pemicu"] == "ulang" and B["dari"] in ("baca", "qaqc"), B["pemicu"] == "ulang" and B["dari"] == "baca"
    hasil, ids, ada, buang, beda = [], [], 0, 0, 0
    bisa = bool(job.q1("select to_regprocedure('public.titik_ganda_ringkas(uuid)') f")["f"])
    for f in F:
        job.exec("select set_config('lgip.system', 'on', true)")                                # berlaku sampai commit: dicatat oleh sistem, bukan atas nama orang
        nama, k = f["file_name"], _olahan(job, f["id"])
        lama = next((x.get("params") or {} for x in reversed((k or {}).get("lineage") or []) if x.get("step") == "processed"), {})
        peta = lama.get("code_map")
        gd = job.q1("select titik_ganda_ringkas(%s) v", (f["id"],))["v"] if bisa else {"buang": 0, "beda": 0, "sidik": None}      # v3.42.1
        ganti = bool(k) and bisa and (lama["ganda"] != gd["sidik"] if "ganda" in lama else gd["buang"] > 0 and B["pemicu"] == "ulang")
        gabung = {**(peta or {}), **alias}                                                       # perbaikan kode yang pernah dibuat orang tetap ikut
        if not k or ganti or (olah_baru and peta is not None and gabung != peta):
            k = {"id": job.q1("select create_processed_version(%s, %s::jsonb) i", (f["id"], json.dumps({**opsi, **lama, "code_map": gabung, **({"drop_near": True, "ganda": gd["sidik"]} if bisa else {})})))["i"], "qa": None, "ok": False}
            if gd["buang"] and B["pemicu"] != "ulang":
                job.exec("select rantai_kabar_ganda(%s, %s, %s)", (job.params["rantai_id"], gd["buang"], gd["beda"]))
        lama_dipakai = "ganda" in lama or k["qa"] is None
        ada += gd.get("ada", 0) if lama_dipakai else 0
        buang += gd["buang"] if lama_dipakai else 0
        beda += gd["beda"] if lama_dipakai else 0
        if k["qa"] is None or (paksa and not k["ok"]) or (paksa and B["dari"] == "qaqc"):
            job.exec("select run_qaqc(%s)", (k["id"],))
        job.conn.commit()
        r = job.q1("select q.id, q.score, q.result::text, q.n_critical, q.n_warning, q.total_points, qa_ok(q.file_id) ok from qaqc_runs q where q.file_id = %s order by q.run_at desc, q.id limit 1", (k["id"],))
        t = job.q("""select u.name, i.severity::text, count(*) n, min(i.recommendation) saran from qaqc_issues i join qaqc_rules u on u.code = i.rule_code where i.run_id = %s and i.severity <> 'info' group by u.code, u.name, i.severity, u.weight
                     order by i.severity = 'critical' desc, count(*) * u.weight desc limit 6""", (r["id"],))
        hasil.append({"berkas": nama, "file_id": str(k["id"]), "run": str(r["id"]), "skor": float(r["score"] or 0), "hasil": r["result"], "ok": r["ok"], "kritis": r["n_critical"], "peringatan": r["n_warning"], "temuan": [{**x, "n": int(x["n"])} for x in t]})
        ids.append(str(k["id"]))
    isi = lambda h: "; ".join(f"{kecil(x['name'])} ({angka(x['n'])})" if x["n"] > 1 else kecil(x["name"]) for x in h["temuan"][:3])
    gagal = [h for h in hasil if not h["ok"]]
    if gagal:
        h = gagal[0]
        raise Berhenti((f"{h['berkas']}: " if len(F) > 1 else "") + f"Belum lolos, skor {angka(h['skor'])}. Temuan: {isi(h) or 'tidak ada titik'}." + (f" {len(gagal) - 1} berkas lain juga belum lolos." if len(gagal) > 1 else ""),
                       (h["temuan"][0]["saran"] if h["temuan"] else None), {"berkas": hasil, "ganda": {"ada": ada, "buang": buang, "beda": beda}})
    skor, syarat = min(h["skor"] for h in hasil), [h for h in hasil if h["hasil"] != "pass"]
    ganda = f". {angka(buang)} titik ganda tidak dipakai" + (f", di {angka(beda)} tempat tingginya berbeda" if beda else "") if buang else ""
    syarat = syarat or ([{"peringatan": 0, "temuan": []}] if beda else [])                      # tinggi yang berbeda perlu dilihat orang
    terberat = max(syarat, key=lambda h: h["peringatan"]) if syarat else None
    return {"status": "bersyarat" if syarat else "selesai", "pesan": f"Lolos{' bersyarat' if syarat else ''}, skor {angka(skor)}" + (f". {isi(terberat)[:1].upper()}{isi(terberat)[1:]}" if terberat and terberat["temuan"] else "") + ganda,
            "rincian": {"berkas": hasil, "ganda": {"ada": ada, "buang": buang, "beda": beda}}, "hasil": ids}


def permukaan(job: Job, B: dict, ids: list) -> dict | None:
    """Mengantrekan pekerjaan terrain biasa. Bila permukaan dari masukan dan pengaturan yang sama sudah ada, itu yang dipakai."""
    p = {**TERRAIN, "boundary": "project" if B["berbatas"] else "none", **((B["params"] or {}).get("terrain") or {})}
    sidik = hashlib.md5(json.dumps([sorted(ids), p], sort_keys=True).encode()).hexdigest()
    lama = job.q1("""select s.id, s.name, permukaan_ringkas(j.result) r from rantai_langkah l join rantai t on t.id = l.rantai_id join surfaces s on s.id = any(l.hasil_id) left join processing_jobs j on j.id = s.job_id
                     where t.assignment_id = %s and l.jenis = 'permukaan' and l.status = 'selesai' and l.sidik = %s order by s.created_at desc limit 1""", (B["job"], sidik))
    if lama:
        return {"pesan": lama["r"] or f"Memakai {lama['name']}", "hasil": [str(lama["id"])], "sidik": sidik, "rincian": {"dipakai_lagi": True}}
    nama = f"EG {job.project['code']} {B['objek'] or ''}".strip() + f" r{B['revisi']}"
    k = job.q1("insert into processing_jobs (project_id, kind, input_file_ids, params, assignment_id, requested_by) values (%s, 'terrain', %s::uuid[], %s::jsonb, %s, null) returning id",
               (job.project["id"], ids, json.dumps({"name": nama, **p}), B["job"]))["id"]
    _catat(job, "permukaan", "jalan", "Menunggu mesin olah", sidik=sidik, job_id=str(k))
    job.conn.commit()
    return None


def _png(job: Job, D, x0, y1, sel, nama: str) -> dict:
    import numpy as np
    from rasterio.transform import from_origin
    from . import terrain as T
    m = max(float(np.nanpercentile(np.abs(D), 99)), 0.1)                                       # satu titik ekstrem tidak menghapus warna selebihnya
    png, batas = T.rgba_overlay(T.colorize(np.clip(D, -m, m), -m, m, "RdBu"), from_origin(x0, y1, sel, sel), job.epsg)
    return job.put("processed", f"{job.project['id']}/banding/{nama}.png", png, "PNG") | {"bounds": batas, "range": [-m, m]}


bulat = lambda v, d=1: None if v is None else round(float(v), d)


def _beda(job: Job, tb, tc, bnd, acuan, nama: str) -> dict:
    """Volume tc terhadap tb pada kisi 0,5 m. Selisih di bawah 0,10 m dipisahkan sebagai derau ukur. acuan: permukaan yang menjadi ukuran cakupan."""
    import numpy as np
    from shapely import contains_xy
    from .jobs import kisi_beda
    D, X, Y, x0, y1, sel, _, _ = kisi_beda(job, tb, tc, bnd, 0.5)
    v, A, am = np.isfinite(D), sel * sel, 0.10
    lo, hi = acuan.xyz[:, :2].min(0), acuan.xyz[:, :2].max(0)                                  # luas acuan di dalam batas, untuk cakupan
    if bnd is not None:
        q = bnd.bounds
        lo, hi = np.maximum(lo, q[:2]), np.minimum(hi, q[2:])
    g = max(sel, float(np.sqrt(np.prod(hi - lo) / 250_000)))
    GX, GY = np.meshgrid(np.arange(lo[0] + g / 2, hi[0], g), np.arange(lo[1] + g / 2, hi[1], g))
    m = np.isfinite(acuan.z_at(GX, GY)) & (contains_xy(bnd, GX, GY) if bnd is not None else True)
    lain = tc if acuan is tb else tb
    cak = 100.0 * float((np.isfinite(lain.z_at(GX, GY)) & m).sum()) / max(int(m.sum()), 1)
    jml = lambda k: bulat(abs(D[k].sum()) * A)
    return {"naik_m3": jml(v & (D > 0)), "turun_m3": jml(v & (D < 0)), "naik_ambang_m3": jml(v & (D > am)), "turun_ambang_m3": jml(v & (D < -am)), "luas_m2": bulat(v.sum() * A), "berubah_m2": bulat((v & (np.abs(D) > am)).sum() * A),
            "rata_m": bulat(np.nanmean(D), 3), "min_m": bulat(np.nanmin(D), 3), "maks_m": bulat(np.nanmax(D), 3), "sel_m": sel, "ambang_m": am, "cakupan_pct": bulat(cak)}, _png(job, D, x0, y1, sel, nama)


def banding_permukaan(job: Job, B: dict, sid):
    """Topo terdahulu, rencana grading, Owner Estimate, atau petak serah terima (v3.44.0). Hasilnya pratinjau; opname dan serah terima resmi tetap dibuat di menu Konstruksi."""
    from shapely import wkt as swkt
    from . import serah as H, volume as VL
    from .jobs import load_surface, resolve_boundary
    _catat(job, "banding", "jalan", "Sedang dibandingkan")
    job.progress(85, "Membandingkan permukaan")
    b = job.q1("select banding_bahan(%s, %s, %s) v", (B["job"], sid, (B["params"] or {}).get("acuan")))["v"]
    if b.get("gagal"):
        g = b["gagal"]
        raise Berhenti(g["pesan"], g.get("saran"), {"pilihan": g.get("pilihan")} if g.get("pilihan") else {})
    ids, ps, kurang = [], [], False
    ukur = load_surface(job, sid)[1] if b["kerja"] else None
    bnd = resolve_boundary(job, "project")[0]
    poli = lambda sql, a: (lambda r: swkt.loads(r["g"]) if r and r["g"] else None)(job.q1(sql, a))
    for k in b["kerja"]:
        o = {"jenis": k["jenis"], "acuan_id": k["acuan_id"], "acuan_nama": k["acuan_nama"], "acuan_versi": k.get("acuan_versi"), "hasil": "selisih", "jumlah": 1, "terukur": 1}
        try:
            if k["jenis"] in ("topo_perubahan", "rencana_grading"):
                topo = k["jenis"] == "topo_perubahan"
                lain = load_surface(job, k["dasar"] if topo else k["rencana"])[1]
                r, png = _beda(job, lain if topo else ukur, ukur if topo else lain, bnd, lain, f"{sid}_{k['acuan_id']}")
                o |= {"ringkas": r, "peta": {"png": png}}
                naik, turun = ("naik", "turun") if topo else ("timbunan", "galian")
                ps.append(f"{'Perubahan dari' if topo else 'Terhadap'} {k['acuan_nama']}: {naik} {angka(r['naik_ambang_m3'])} m³, {turun} {angka(r['turun_ambang_m3'])} m³")
            elif k["jenis"] == "opname":
                oe = job.q1("select * from volume_oe where id = %s", (k["acuan_id"],))
                P = job.q("select id, kode, nama, st_astext(st_transform(geom, %s)) g from volume_oe_petak where oe_id = %s order by length(kode), kode", (oe["epsg"], oe["id"]))
                a = oe["aturan"]
                h = VL.hitung(load_surface(job, oe["topo_id"])[1], load_surface(job, oe["rencana_id"])[1], poli("select st_astext(st_transform(batas, %s)) g from volume_oe where id = %s", (oe["epsg"], oe["id"])),
                              poli("select st_astext(st_transform(st_union(geom), %s)) g from volume_basah where dipastikan and oe_id = %s", (oe["epsg"], oe["id"])), ukur, None, None, kd=float(a["kupas_darat_m"]), rb=float(a["replacement_basah_m"]),
                              ambang=float(a["ambang_m"]), sel=float(a["sel_m"]), petak=[swkt.loads(x["g"]) for x in P] or None)
                if h["cakupan_pct"] <= 0:
                    raise JobError("Hasil ukur tidak menutup area Owner Estimate")
                nama = {r["kode"]: r for r in job.q("select kode, nama, satuan from ref_item_volume order by urut")}
                I = [{"item": c, "nama": nama[c]["nama"], "satuan": nama[c]["satuan"], "oe": bulat(v["oe"]), "sah": bulat(v["sah"]), "lewat": bulat(v["lewat"]), "pct": bulat(100 * v["sah"] / v["oe"]) if v["oe"] > 0 else None} for c, v in h["item"].items() if c in nama and (v["oe"] or v["sah"])]
                R = [{"petak": (P[i]["kode"] if i < len(P) else "Di luar boundary"), "luas": bulat(x["luas"]), **{c.lower(): bulat(x["item"][c]["sah"]) for c in ("GAL", "TIM")}, **{c.lower() + "_oe": bulat(x["item"][c]["oe"]) for c in ("GAL", "TIM")}} for i, x in enumerate(h.get("petak") or []) if x["luas"] > 0]
                o |= {"ringkas": {"item": I, "cakupan_pct": bulat(h["cakupan_pct"]), "luas_m2": bulat(h["luas_m2"]), "urut": k["urut"]}, "rincian": R, "jumlah": len(R), "terukur": len(R)}
                ps.append(f"Pratinjau opname {k['urut']} {k['acuan_nama']}: galian {angka(h['item']['GAL']['sah'])} m³, timbunan {angka(h['item']['TIM']['sah'])} m³")
            else:
                renc, a, R, tol = load_surface(job, k["rencana"])[1], k["aturan"], [], k.get("naik") is not None
                G = {str(r["id"]): r["g"] for r in job.q("select id, st_astext(st_transform(geom, %s)) g from petak_lahan where id = any(%s::uuid[])", (job.epsg, [x["id"] for x in k["petak"]]))}
                for x in k["petak"]:
                    h = H.nilai(renc, ukur.xyz, swkt.loads(G[x["id"]]), float(k["naik"]) if tol else 1e9, float(k["turun"]) if tol else 1e9, k.get("u"), dalam=float(a["dalam_pct"]), cakupan=float(a["cakupan_pct"]), jarak=float(a["jarak_m"]), curam=float(a["lereng_pct"]), tepi=float(a["tepi_m"]))
                    if h["n"]:
                        R.append({"petak": x["kode"], **{c: h[c] for c in ("n", "rata_mm", "min_mm", "maks_mm", "cakupan_pct", "peil_m")}, "dalam_pct": h["dalam_pct"] if tol else None, "hasil": h["hasil"] if tol else None, "sebab": h["sebab"] if tol else []})
                if not R:
                    raise JobError("Tidak ada titik ukur yang jatuh di petak siteplan")
                n = {c: sum(x["hasil"] == c for x in R) for c in ("siap", "perbaikan", "belum")}
                c = [x["cakupan_pct"] for x in R]
                o |= {"rincian": R, "jumlah": len(k["petak"]), "terukur": len(R), "di_luar": n["perbaikan"], "tol": [k.get("naik"), k.get("turun")], "hasil": ("tidak" if n["perbaikan"] else "belum" if n["belum"] else "sesuai") if tol else "selisih",
                      "ringkas": {**(n if tol else {}), "petak": len(R), "dari": len(k["petak"]), "cakupan_pct": bulat(sum(c) / len(c)), "maks_mm": bulat(max(max(abs(x["min_mm"]), abs(x["maks_mm"])) for x in R), 0)}}
                ps.append(f"{len(R)} dari {len(k['petak'])} petak terukur" + (f": {n['siap']} siap, {n['perbaikan']} perlu perbaikan, {n['belum']} belum pasti" if tol else f", selisih terbesar {angka(o['ringkas']['maks_mm'])} mm"))
        except JobError as e:                                                                   # acuan yang tidak bertumpang tindih bukan kesalahan data ukur
            b["kosong"].append(f"{k['acuan_nama']}: {e}")
            continue
        if k["jenis"] != "serah" and o["ringkas"]["cakupan_pct"] < 95:
            kurang = True
            ps[-1] += f". Hasil ukur baru menutup {angka(o['ringkas']['cakupan_pct'])}% acuan"
        ids.append(str(job.q1("select banding_simpan(%s, %s, %s::jsonb) i", (B["job"], job.params["rantai_id"], json.dumps({x: y for x, y in o.items() if y is not None}, default=float)))["i"]))
    _catat(job, "banding", "lewati" if not ids else "bersyarat" if kurang else "selesai", ". ".join(ps + b["kosong"]), hasil=ids)
    job.log(". ".join(ps + b["kosong"]) or "Banding dilewati")


def _catat(job: Job, jenis: str, status: str, pesan: str | None = None, **isi):
    ok = job.q1("select rantai_catat(%s, %s, %s, %s, %s::jsonb) o", (job.params["rantai_id"], jenis, status, pesan, json.dumps({k: v for k, v in isi.items() if v is not None}, default=str)))["o"]
    job.conn.commit()
    if not ok:
        raise Usang


def jalan(job: Job) -> dict:
    B = job.q1("select rantai_ambil(%s, %s) v", (job.params["rantai_id"], job.id))["v"]
    job.conn.commit()
    if not B:
        return {"ringkasan": "Dilewati: jalur ini sudah diganti kiriman yang lebih baru"}
    kini = "baca"
    try:
        F = job.q("select f.*, f.uploaded_at > now() - interval '10 minutes' baru from rantai_berkas(%s) f", (B["job"],))
        if not F:
            raise Berhenti("Tidak ada berkas ukur yang bisa diolah.", "Kirim data ukur berformat CSV, TXT, atau Excel.")
        job.progress(10, "Membaca titik")
        if "baca" not in B["selesai"]:
            _catat(job, "baca", "jalan", "Sedang dibaca")
            h = baca(job, B, F)
            _catat(job, "baca", "selesai", h["pesan"], rincian=h["rincian"])
            job.log(h["pesan"])
        kini = "qaqc"
        job.progress(45, "Menjalankan QA/QC")
        if "qaqc" not in B["selesai"]:
            _catat(job, "qaqc", "jalan", "Sedang diperiksa")
            h = qaqc(job, B, F)
            _catat(job, "qaqc", h["status"], h["pesan"], rincian=h["rincian"], hasil=h["hasil"])
            job.log(h["pesan"])
            ids = h["hasil"]
        else:
            ids = [str(r["id"]) for r in (_olahan(job, f["id"]) for f in F) if r and r["ok"]]
        kini = "banding"                                                                         # banding titik (v3.43.0) tidak menunggu permukaan
        menunggu = B["langkah"].get("banding", {}).get("status") not in ("nanti", "selesai", "lewati")
        jn = (job.q1("select banding_jenis(%s) j", (B["job"],))["j"] or []) if menunggu and job.q1("select to_regprocedure('public.banding_hitung(uuid,uuid,uuid)') f")["f"] else []
        muka = [j for j in jn if j in MUKA]
        if jn and not muka:
            job.progress(70, "Membandingkan dengan acuan")
            _catat(job, "banding", "jalan", "Sedang dibandingkan")
            h = job.q1("select banding_hitung(%s, %s, %s) v", (B["job"], job.params["rantai_id"], (B["params"] or {}).get("acuan")))["v"]
            if h["status"] == "gagal":
                raise Berhenti(h["pesan"], h.get("saran"), {"pilihan": h.get("pilihan")})
            _catat(job, "banding", h["status"], h.get("pesan"), hasil=h.get("hasil"))
            job.log(h.get("pesan") or "Banding dilewati")
        kini = "permukaan"
        if not B["permukaan"] or "permukaan" in B["selesai"]:
            if muka:
                kini = "banding"
                banding_permukaan(job, B, (B["langkah"]["permukaan"]["hasil"] or [None])[-1])
            return {"ringkasan": "Siap ditinjau: " + (job.logs[-1] if job.logs else "selesai"), "rantai": job.params["rantai_id"]}
        job.progress(80, "Mengirim pekerjaan permukaan")
        h = permukaan(job, B, ids)
        if h:
            _catat(job, "permukaan", "selesai", h["pesan"], hasil=h["hasil"], sidik=h["sidik"], rincian=h["rincian"])
            if muka:
                kini = "banding"
                banding_permukaan(job, B, h["hasil"][-1])
            return {"ringkasan": "Siap ditinjau. Permukaan yang sama sudah ada, jadi dipakai lagi", "rantai": job.params["rantai_id"]}
        return {"ringkasan": "QA/QC selesai, permukaan diantrekan", "rantai": job.params["rantai_id"]}
    except Berhenti as e:
        job.conn.rollback()
        try:
            _catat(job, kini, "gagal", e.sebab[:600], saran=e.saran, rincian=e.rincian)
        except Usang:
            return {"ringkasan": "Dihentikan: jalur ini sudah diganti atau dijeda"}
        return {"ringkasan": f"Berhenti di {NAMA[kini]}: {e.sebab}"[:480], "rantai": job.params["rantai_id"], "berhenti": kini}
    except Usang:
        job.conn.rollback()
        return {"ringkasan": "Dihentikan: jalur ini sudah diganti atau dijeda"}
