"""Validasi baca berkas (v3.1.0): skema, CRS, geometri, metadata.

Dijalankan di dalam pembacaan berkas, sebelum QA/QC. Hasilnya satu laporan baca berkas yang disimpan
di survey_files.metadata -> validasi. Modul ini tidak mengubah titik yang terbaca.
"""
from __future__ import annotations

import json
import math
import re

import numpy as np

BAWAAN = {"baris_lewat_persen": 1.0, "jarak_blok_km": 25.0, "contoh_baris": 20}
_KOMA = re.compile(r"^-?\d+,\d+$")


def _angka(x, d=3):
    return f"{x:,.{d}f}".replace(",", " ").replace(".", ",").replace(" ", ".")


class Laporan:
    """Laporan baca satu berkas. tingkat: berat (bisa menahan berkas) atau ringan (catatan)."""

    def __init__(self, batas: dict | None = None):
        self.batas = {**BAWAAN, **(batas or {})}
        self.terbaca = 0
        self.judul = False
        self.kolom = None
        self.baris_kosong = 0
        self._lewat: dict[str, list] = {}
        self._catat: dict[str, list] = {}
        self.temuan: list[dict] = []

    # ---- pencatatan ----
    def _tambah(self, wadah, sebab, baris):
        w = wadah.setdefault(sebab, [0, []])
        w[0] += 1
        if len(w[1]) < int(self.batas["contoh_baris"]):
            w[1].append(int(baris))

    def lewati(self, sebab: str, baris: int):
        self._tambah(self._lewat, sebab, baris)

    def catat(self, sebab: str, baris: int):
        self._tambah(self._catat, sebab, baris)

    def tambah(self, kelompok: str, kode: str, tingkat: str, pesan: str, saran: str | None = None, **angka):
        t = {"kelompok": kelompok, "kode": kode, "tingkat": tingkat, "pesan": pesan}
        if saran:
            t["saran"] = saran
        if angka:
            t["angka"] = angka
        self.temuan.append(t)

    def punya(self, kode: str) -> bool:
        return any(t["kode"] == kode for t in self.temuan)

    @property
    def dilewati(self) -> int:
        return sum(v[0] for v in self._lewat.values())

    # ---- hasil ----
    def tutup(self):
        """Menurunkan temuan skema dari baris yang dilewati dan dicatat."""
        n, lw = self.terbaca, self.dilewati
        if lw:
            pct = 100.0 * lw / (n + lw)
            berat = pct > float(self.batas["baris_lewat_persen"])
            self.tambah("skema", "BARIS_DILEWATI", "berat" if berat else "ringan",
                        f"{lw} dari {n + lw} baris tidak terbaca ({_angka(pct, 2)}%). Batas {_angka(float(self.batas['baris_lewat_persen']), 2)}%.",
                        "Periksa baris yang disebut pada rincian, perbaiki berkas, lalu unggah ulang.", dilewati=lw, persen=round(pct, 3))
        for sebab, (c, _) in self._catat.items():
            self.tambah("skema", "BARIS_DICATAT", "ringan", f"{c} baris terbaca dengan catatan: {sebab}.", None, jumlah=c)
        if n == 0 and not self.punya("KOMA_DESIMAL"):
            self.tambah("skema", "TANPA_TITIK", "berat", "Tidak ada titik yang terbaca dari berkas ini.",
                        "Periksa format berkas, urutan kolom, dan pemisah kolom.")

    def dict(self) -> dict:
        d = {"versi": 1, "terbaca": self.terbaca, "dilewati": self.dilewati, "baris_judul": self.judul, "baris_kosong": self.baris_kosong,
             "kolom": self.kolom, "rincian_lewat": [{"sebab": s, "jumlah": c, "baris": b} for s, (c, b) in self._lewat.items()],
             "rincian_catat": [{"sebab": s, "jumlah": c, "baris": b} for s, (c, b) in self._catat.items()],
             "batas": {k: float(v) for k, v in self.batas.items()}, "temuan": self.temuan}
        return d


def batas(job) -> dict:
    """Angka batas dari data induk; bawaan bila tabelnya belum ada (database sebelum skrip 62)."""
    try:
        with job.conn.transaction():
            if job.q1("select to_regclass('public.ref_batas_validasi') t")["t"]:
                return {r["kode"]: float(r["nilai"]) for r in job.q("select kode, nilai from ref_batas_validasi")}
    except Exception:  # noqa: BLE001
        pass
    return {}


def periksa_teks(lap: Laporan, txt: str):
    """Pemeriksaan pada teks mentah CSV/TXT: huruf rusak, baris kosong, tanda koma desimal."""
    rusak = txt.count("\ufffd")
    if rusak:
        lap.tambah("skema", "HURUF_RUSAK", "ringan", f"{rusak} huruf tidak terbaca dan diganti tanda pengganti.",
                   "Simpan ulang berkas sebagai UTF-8 bila nama atau keterangan titik penting.", jumlah=rusak)
    baris = txt.splitlines()
    lap.baris_kosong = sum(1 for b in baris if not b.strip())
    contoh = [b for b in baris if b.strip()][:200]
    if contoh:
        kena = sum(1 for b in contoh if sum(1 for t in re.split(r"[;\s]+", b.strip()) if _KOMA.match(t)) >= 2)
        if kena * 2 >= len(contoh):
            lap.tambah("skema", "KOMA_DESIMAL", "berat",
                       f"Angka di berkas ini memakai koma sebagai tanda desimal ({kena} dari {len(contoh)} baris contoh). Berkas seperti ini terbaca keliru.",
                       "Ekspor ulang dengan titik sebagai tanda desimal dan koma sebagai pemisah kolom.", baris_contoh=len(contoh), baris_kena=kena)


def periksa_titik(lap: Laporan, job, f: dict, pts: list, src_epsg: int, tabel: bool):
    """CRS, geometri titik, dan metadata. pts dalam CRS sumber: (no, e, n, z, kode)."""
    from pyproj import CRS, Transformer

    # ---- metadata ----
    if not (f.get("crs_horizontal") or "").strip():
        lap.tambah("metadata", "CRS_KOSONG", "berat", "CRS horizontal berkas belum diisi.", "Isi CRS berkas saat unggah, lalu unggah ulang.")
    kurang = [n for n, ada in (("alat ukur", f.get("equipment_id") or f.get("instrument")), ("tanggal ukur", f.get("survey_date")),
                               ("CRS vertikal", f.get("crs_vertical")), ("urutan kolom", f.get("column_order") if tabel else True),
                               ("sidik berkas", f.get("sha256"))) if not ada]
    if kurang:
        lap.tambah("metadata", "METADATA_KURANG", "ringan", "Keterangan berkas belum lengkap: " + ", ".join(kurang) + ".", None, kurang=kurang)

    if not pts:
        return
    e = np.array([p[1] for p in pts], dtype=float)
    n = np.array([p[2] for p in pts], dtype=float)
    z = np.array([np.nan if p[3] is None else p[3] for p in pts], dtype=float)

    # ---- geometri titik ----
    try:
        import pandas as pd
        kembar = int(pd.DataFrame({"e": e, "n": n, "z": z}).duplicated().sum())
    except Exception:  # noqa: BLE001
        kembar = 0
    if kembar:
        lap.tambah("geometri", "TITIK_KEMBAR", "ringan", f"{kembar} titik tepat sama dengan titik lain (E, N, dan Z).", None, jumlah=kembar)

    # ---- CRS ----
    ok = np.isfinite(e) & np.isfinite(n)
    if not ok.any():
        return
    me, mn = float(np.median(e[ok])), float(np.median(n[ok]))
    try:
        crs = CRS.from_epsg(int(src_epsg))
    except Exception:  # noqa: BLE001
        lap.tambah("crs", "CRS_TAK_DIKENAL", "berat", f"EPSG:{src_epsg} tidak dikenali.", "Periksa kode EPSG proyek atau parameter source_epsg.")
        return
    lap.kolom = {**(lap.kolom or {}), "epsg_sumber": int(src_epsg), "pusat_e": round(me, 3), "pusat_n": round(mn, 3)}
    tukar = False
    if crs.is_geographic:
        if abs(mn) > 90 and abs(me) <= 90:
            tukar = True
        elif abs(me) > 180 or abs(mn) > 90:
            lap.tambah("crs", "DI_LUAR_RENTANG", "berat", f"Nilai tengah koordinat ({_angka(me, 6)}; {_angka(mn, 6)}) bukan bujur dan lintang yang sah untuk EPSG:{src_epsg}.",
                       "Periksa CRS berkas; kemungkinan koordinatnya dalam meter.", e=me, n=mn)
    elif crs.utm_zone:
        if me > 1_000_000 and 100_000 <= mn <= 900_000:
            tukar = True
        elif not (100_000 <= me <= 900_000 and 0 <= mn <= 10_000_000):
            lap.tambah("crs", "DI_LUAR_RENTANG", "berat",
                       f"Nilai tengah koordinat (E {_angka(me)}; N {_angka(mn)}) di luar rentang wajar zona UTM {crs.utm_zone}: E 100.000 sampai 900.000, N 0 sampai 10.000.000.",
                       "Periksa CRS berkas dan urutan kolom.", e=me, n=mn)
    if tukar:
        lap.tambah("crs", "EN_TERTUKAR", "berat", f"Easting dan northing tampaknya tertukar: nilai tengah E {_angka(me)} dan N {_angka(mn)}.",
                   "Periksa urutan kolom saat unggah (misalnya PNEZD atau PENZD).", e=me, n=mn)
        return
    if lap.punya("DI_LUAR_RENTANG"):
        return
    # ---- jarak pusat data ke blok ----
    try:
        with job.conn.transaction():  # savepoint: galat di sini tidak membatalkan pembacaan
            acuan = job.q("""select st_y(st_centroid(boundary)) lat, st_x(st_centroid(boundary)) lon, 'batas proyek' nama from projects where id = %s and boundary is not null
                             union all select lat, lon, name from ref_location where project_id = %s and kind <> 'umum' and lat is not null and lon is not null""",
                          (job.project["id"], job.project["id"]))
        if not acuan:
            lap.kolom["jarak_blok_km"] = None
            return
        lon, lat = (me, mn) if crs.is_geographic else Transformer.from_crs(crs, "EPSG:4326", always_xy=True).transform(me, mn)
        if not (math.isfinite(lon) and math.isfinite(lat)):
            return

        def km(a):
            p1, p2, dl = math.radians(lat), math.radians(float(a["lat"])), math.radians(float(a["lon"]) - lon)
            h = math.sin((p2 - p1) / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
            return 6371.0088 * 2 * math.asin(min(1.0, math.sqrt(h)))
        dekat = min(acuan, key=km)
        j = km(dekat)
        lap.kolom["jarak_blok_km"] = round(j, 2)
        if j > float(lap.batas["jarak_blok_km"]):
            lap.tambah("crs", "JAUH_DARI_BLOK", "berat",
                       f"Pusat data berjarak {_angka(j, 1)} km dari {dekat['nama']}. Batas {_angka(float(lap.batas['jarak_blok_km']), 0)} km.",
                       "Periksa zona UTM dan CRS berkas, atau apakah berkas diunggah ke proyek yang benar.", km=round(j, 2))
    except Exception as ex:  # noqa: BLE001 — pemeriksaan jarak tidak boleh menggagalkan pembacaan
        lap.kolom["jarak_blok_km"] = None
        lap.kolom["jarak_catatan"] = f"tidak terhitung: {type(ex).__name__}"


def periksa_layer(lap: Laporan, f: dict, fitur: int, hitung: dict, kosong: int = 0, crs_dianggap: int | None = None):
    """Geometri dan metadata berkas layer (SHP, GeoJSON, KML, GPKG, DXF)."""
    lap.terbaca = fitur
    lap.kolom = {"jenis": "layer", "fitur": fitur, "geometri_kosong": kosong, **{k: int(v) for k, v in hitung.items()}}
    ts, baik, tetap = hitung.get("tidak_sah", 0), hitung.get("diperbaiki", 0), hitung.get("tetap_tidak_sah", 0)
    if kosong:
        lap.tambah("geometri", "GEOMETRI_KOSONG", "ringan", f"{kosong} fitur tanpa geometri dilewati.", None, jumlah=kosong)
    if ts:
        semua = fitur > 0 and ts >= fitur
        lap.tambah("geometri", "GEOMETRI_TIDAK_SAH", "berat" if semua else "ringan",
                   f"{ts} dari {fitur} geometri tidak sah (misalnya memotong diri); {baik} diperbaiki otomatis, {tetap} tetap tidak sah.",
                   "Perbaiki geometri di perangkat GIS atau CAD, lalu unggah ulang." if semua or tetap else None, tidak_sah=ts, diperbaiki=baik, tetap=tetap)
    if crs_dianggap:
        lap.tambah("crs", "CRS_TAK_TERCANTUM", "ringan", f"Berkas tidak mencantumkan CRS; dianggap EPSG:{crs_dianggap}.",
                   "Pastikan anggapan itu benar; bila tidak, isi parameter source_epsg.", epsg=crs_dianggap)
    if fitur == 0:
        lap.tambah("skema", "TANPA_FITUR", "berat", "Tidak ada fitur yang terbaca dari berkas ini.", "Periksa isi dan format berkas.")


def simpan(job, file_id, lap: Laporan) -> str | None:
    """Menyimpan laporan; mengembalikan status validasi, atau None di database sebelum skrip 62."""
    d = json.dumps(lap.dict(), default=str)
    if job.q1("select to_regprocedure('public.validasi_simpan(uuid,jsonb)') f")["f"]:
        return job.q1("select validasi_simpan(%s, %s::jsonb) s", (file_id, d))["s"]
    job.exec("update survey_files set metadata = coalesce(metadata, '{}'::jsonb) || jsonb_build_object('validasi', %s::jsonb) where id = %s", (d, file_id))
    return None
