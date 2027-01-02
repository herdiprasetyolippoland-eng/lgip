"""Inti worker LINTANG: konfigurasi, koneksi database, storage, konteks pekerjaan.

Worker terhubung langsung ke PostgreSQL (Supabase atau server kantor) dan ke
storage berkas (Supabase Storage atau folder lokal). Logika yang sama berjalan
di GitHub Actions, di server kantor, maupun di laptop IT.
"""
from __future__ import annotations

import hashlib
import json
import os
import socket
import time
import traceback
import uuid
from dataclasses import dataclass, field

import psycopg
import requests
from psycopg.rows import dict_row

VERSION = "2.6.1"
SIDIK = (os.environ.get("GITHUB_SHA") or os.environ.get("LGIP_SIDIK") or "")[:12]      # sidik versi kode, dicatat di metadata hasil
# Log GitHub Actions pada repo publik bisa dibaca siapa saja: rincian (nama berkas, jumlah titik) hanya ditulis ke database.
PUBLIC_LOG = os.environ.get("GITHUB_ACTIONS") == "true"


# ---------------------------------------------------------------------------
# Konfigurasi (variabel lingkungan)
# ---------------------------------------------------------------------------
@dataclass
class Config:
    db_url: str = os.environ.get("LGIP_DB_URL", "")
    storage: str = os.environ.get("LGIP_STORAGE", "supabase")          # supabase | local
    supabase_url: str = os.environ.get("SUPABASE_URL", "").rstrip("/")
    service_key: str = os.environ.get("SUPABASE_SERVICE_KEY", "")
    local_dir: str = os.environ.get("LGIP_LOCAL_STORAGE", "./storage")
    worker_name: str = os.environ.get("LGIP_WORKER_NAME", f"worker@{socket.gethostname()}")


# ---------------------------------------------------------------------------
# Storage
# ---------------------------------------------------------------------------
class Storage:
    def __init__(self, cfg: Config):
        self.cfg = cfg

    def _h(self):
        return {"Authorization": f"Bearer {self.cfg.service_key}", "apikey": self.cfg.service_key}

    def download(self, bucket: str, path: str) -> bytes:
        if self.cfg.storage == "local":
            with open(os.path.join(self.cfg.local_dir, bucket, path), "rb") as f:
                return f.read()
        r = requests.get(f"{self.cfg.supabase_url}/storage/v1/object/{bucket}/{path}", headers=self._h(), timeout=300)
        r.raise_for_status()
        return r.content

    def upload(self, bucket: str, path: str, data: bytes, content_type: str = "application/octet-stream"):
        if self.cfg.storage == "local":
            full = os.path.join(self.cfg.local_dir, bucket, path)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            with open(full, "wb") as f:
                f.write(data)
            return
        h = self._h() | {"Content-Type": content_type, "x-upsert": "true"}
        r = requests.post(f"{self.cfg.supabase_url}/storage/v1/object/{bucket}/{path}", headers=h, data=data, timeout=600)
        r.raise_for_status()


# ---------------------------------------------------------------------------
# Konteks pekerjaan
# ---------------------------------------------------------------------------
CONTENT_TYPES = {"LANDXML": "application/xml", "GEOTIFF": "image/tiff", "DXF": "application/dxf", "GEOJSON": "application/geo+json",
                 "ZIP": "application/zip", "PNG": "image/png", "JSON": "application/json", "CSV": "text/csv"}


class JobError(Exception):
    """Kesalahan yang pesannya layak ditampilkan ke pengguna."""


@dataclass
class Job:
    conn: psycopg.Connection
    store: Storage
    row: dict
    project: dict
    lconn: psycopg.Connection | None = None      # koneksi terpisah untuk log/progres (autocommit)
    logs: list = field(default_factory=list)
    outputs: list = field(default_factory=list)

    @property
    def id(self):
        return self.row["id"]

    @property
    def params(self) -> dict:
        return self.row.get("params") or {}

    @property
    def epsg(self) -> int:
        return int(self.project["utm_epsg"])

    # ---- log & progres (langsung terlihat di Portal) ----
    def log(self, msg: str, pesan: bool = True):
        """pesan=False: hanya menambah log, ringkasan yang tampil di Portal dibiarkan."""
        self.logs.append(msg)
        if not PUBLIC_LOG:
            print(f"[{self.row['kind']}] {msg}", flush=True)
        with (self.lconn or self.conn).cursor() as c:
            c.execute("update processing_jobs set log=%s, message=coalesce(%s, message) where id=%s", ("\n".join(self.logs), msg[:300] if pesan else None, self.id))

    def progress(self, pct: int, msg: str | None = None):
        with (self.lconn or self.conn).cursor() as c:
            c.execute("update processing_jobs set progress=%s, message=coalesce(%s, message) where id=%s", (int(pct), msg, self.id))
        if msg:
            print(f"  {pct}%" + ("" if PUBLIC_LOG else f" {msg}"), flush=True)

    # ---- query bantu ----
    def q(self, sql: str, args=None) -> list[dict]:
        with self.conn.cursor(row_factory=dict_row) as c:
            c.execute(sql, args)
            return c.fetchall() if c.description else []

    def q1(self, sql: str, args=None) -> dict | None:
        r = self.q(sql, args)
        return r[0] if r else None

    def banyak(self, sql: str, baris: list, paket: int = 2000) -> int:
        """Simpan banyak baris sekaligus. sql membaca baris dari jsonb_to_recordset(%s::jsonb), jadi satu perjalanan ke
        database per paket, bukan satu per baris (ribuan garis kontur dulu perlu ribuan perjalanan)."""
        for i in range(0, len(baris), paket):
            self.exec(sql, (json.dumps(baris[i:i + paket], default=str),))
        return len(baris)

    def exec(self, sql: str, args=None):
        with self.conn.cursor() as c:
            c.execute(sql, args)

    # ---- berkas ----
    def file(self, file_id) -> dict:
        f = self.q1("select * from survey_files where id=%s", (file_id,))
        if not f:
            raise JobError(f"Berkas {file_id} tidak ditemukan")
        return f

    def read_file(self, file_id) -> tuple[dict, bytes]:
        f = self.file(file_id)
        if f["storage_path"].startswith("db://"):
            raise JobError(f"{f['file_name']} adalah versi olahan di database (tanpa berkas fisik)")
        return f, self.store.download(f["bucket"], f["storage_path"])

    def put(self, bucket: str, path: str, data: bytes, fmt: str = "") -> dict:
        self.store.upload(bucket, path, data, CONTENT_TYPES.get(fmt, "application/octet-stream"))
        return {"bucket": bucket, "path": path, "size": len(data)}

    def register_file(self, *, name: str, fmt: str, data: bytes, product: str, sources: list, bucket: str = "processed",
                      subdir: str = "", stage: str = "processed", crs_h: str | None = None, crs_v: str | None = None,
                      extra_meta: dict | None = None) -> str:
        """Unggah produk dan catat sebagai survey_files (tahap processed, lineage ke sumber)."""
        fid = str(uuid.uuid4())
        path = f"{self.project['id']}/{subdir.strip('/') + '/' if subdir else ''}{name}"
        self.put(bucket, path, data, fmt)
        meta = {"product": product, "source_file_ids": [str(s) for s in sources], "job_id": str(self.id),
                "worker": VERSION, "sidik_kode": SIDIK} | (extra_meta or {})
        lineage = [{"step": product, "job_id": str(self.id), "kind": self.row["kind"], "params": self.params}]
        self.exec("""insert into survey_files (id, project_id, file_name, format, bucket, storage_path, size_bytes, sha256, stage,
                       version, parent_file_id, crs_horizontal, crs_vertical, instrument, column_order, metadata, lineage, uploaded_by)
                     values (%s,%s,%s,%s,%s,%s,%s,%s,%s,1,%s,%s,%s,'LINTANG worker','-',%s,%s,%s)""",
                  (fid, self.project["id"], name, fmt, bucket, path, len(data), hashlib.sha256(data).hexdigest(), stage,
                   sources[0] if sources else None, crs_h or self.project["crs_horizontal"], crs_v or self.project["crs_vertical"],
                   json.dumps(meta), json.dumps(lineage), self.row.get("requested_by")))
        self.outputs.append(fid)
        return fid


def connect(cfg: Config) -> psycopg.Connection:
    if not cfg.db_url:
        raise SystemExit("LGIP_DB_URL belum diisi")
    return psycopg.connect(cfg.db_url, autocommit=False, prepare_threshold=None)


# ---------------------------------------------------------------------------
# Penggolongan galat (v2.1.0)
# ---------------------------------------------------------------------------
def golongkan(e: BaseException) -> tuple[str, str]:
    """(golongan, kode): data = diperbaiki pengguna; sementara = layak diulang; program = tak terduga."""
    if isinstance(e, JobError):
        return "data", ("BERKAS" if "tidak ditemukan" in str(e).lower() else "DATA")
    if isinstance(e, MemoryError):
        return "data", "UKURAN"
    if isinstance(e, psycopg.OperationalError):
        return "sementara", "DATABASE"
    if isinstance(e, requests.exceptions.HTTPError):
        st = getattr(e.response, "status_code", 0) or 0
        if st in (404, 410):
            return "data", "BERKAS"
        if st >= 500 or st in (408, 429):
            return "sementara", "PENYIMPANAN"
        return "program", "TAK_TERDUGA"
    if isinstance(e, (requests.exceptions.ConnectionError, requests.exceptions.Timeout)):
        return "sementara", "PENYIMPANAN"
    if isinstance(e, (ConnectionError, TimeoutError)):
        return "sementara", "JARINGAN"
    return "program", "TAK_TERDUGA"


def _coba(conn: psycopg.Connection, sql: str, args=None):
    """Jalankan satu perintah yang boleh tidak tersedia di database lama; None bila fungsinya belum ada."""
    lama = (psycopg.errors.UndefinedFunction, psycopg.errors.UndefinedTable, psycopg.errors.UndefinedColumn)
    if conn.autocommit:
        try:
            with conn.cursor(row_factory=dict_row) as c:
                c.execute(sql, args)
                return c.fetchone() if c.description else {}
        except lama:
            return None
    try:
        with conn.cursor(row_factory=dict_row) as c:
            c.execute("savepoint lgip_coba")
            c.execute(sql, args)
            r = c.fetchone() if c.description else {}
            c.execute("release savepoint lgip_coba")
            return r
    except lama:
        with conn.cursor() as c:
            c.execute("rollback to savepoint lgip_coba")
        return None


def lewat_waktu(cfg: Config) -> int:
    """Hentikan pekerjaan yang berjalan melewati batas waktunya (dipanggil saat worker mulai)."""
    with connect(cfg) as conn:
        r = _coba(conn, "select olah_lewat_waktu() n")
        conn.commit()
        return int(r["n"]) if r else 0


def _catat_gagal(job: Job, conn: psycopg.Connection, e: BaseException, gol: str | None = None, kode: str | None = None, pesan: str | None = None):
    g, k = (gol, kode) if gol else golongkan(e)
    msg = pesan or (str(e) if isinstance(e, JobError) else f"{type(e).__name__}: {e}")
    job.logs.append(traceback.format_exc() if e is not None and not pesan else msg)
    rinci = "\n".join(job.logs)
    r = None
    for sasaran in ([conn] if g != "sementara" or k != "DATABASE" else [job.lconn or conn]):       # sambungan utama mungkin sudah putus
        try:
            r = _coba(sasaran, "select olah_gagal(%s,%s,%s,%s,%s,%s,%s,%s) v", (job.id, g, k, msg[:1000], rinci[-20000:], job.row.get("worker"), VERSION, SIDIK))
            if r is not None:
                with sasaran.cursor() as c:
                    c.execute("update processing_jobs set log=%s where id=%s", (rinci, job.id))
            if not sasaran.autocommit:
                sasaran.commit()
        except psycopg.Error:
            r = None
    if r is None:                                       # database lama (belum v3.0.0) atau sambungan putus: perilaku 2.0.0
        try:
            with conn.cursor() as c:
                c.execute("update processing_jobs set status='failed', finished_at=clock_timestamp(), message=%s, log=%s where id=%s", (msg[:500], rinci, job.id))
            conn.commit()
            tindakan = "gagal"
        except psycopg.Error:                           # tidak bisa mencatat sama sekali; olah_lewat_waktu yang akan menanganinya
            tindakan = "tidak tercatat"
    else:
        tindakan = (r["v"] or {}).get("tindakan", "gagal")
    print(("GAGAL — rincian di Portal › Antrean Pemrosesan" if PUBLIC_LOG else f"GAGAL [{g}/{k}] {msg}") + f" ({tindakan})", flush=True)
    return tindakan


def run_one(cfg: Config, handlers: dict, job_id: str | None = None) -> bool:
    """Ambil satu pekerjaan antre lalu jalankan. Return False bila antrean kosong."""
    conn = connect(cfg)
    lconn = connect(cfg)
    lconn.autocommit = True
    try:
        with conn.cursor(row_factory=dict_row) as c:
            c.execute("select * from claim_job(%s, %s)", (cfg.worker_name, job_id))
            row = c.fetchone()
        conn.commit()
        if not row:
            return False
        proj = Job(conn, Storage(cfg), row, {}).q1(
            "select *, st_astext(st_transform(boundary, utm_epsg)) boundary_utm from projects where id=%s", (row["project_id"],))
        job = Job(conn, Storage(cfg), row, proj, lconn)
        job.log(f"Mulai {row['kind']} — worker {cfg.worker_name} v{VERSION}")
        t0 = time.time()
        try:
            # 1) parameter diperiksa ulang; pada mode tolak pekerjaan tidak sah langsung gagal dan tidak diulang
            cek = _coba(conn, "select param_periksa(%s, %s::jsonb) v", (row["kind"], json.dumps(job.params)))
            conn.commit()
            cek = (cek or {}).get("v") or {}
            if cek and not cek.get("sah", True):
                teks = "Parameter tidak sah: " + "; ".join(f"{m['nama']} {m['pesan']}" for m in cek.get("masalah", []))
                if cek.get("mode") == "tolak":
                    _catat_gagal(job, conn, None, "data", "PARAMETER", teks)
                    return True
                job.log("Peringatan. " + teks)
            if row["kind"] not in handlers:
                _catat_gagal(job, conn, None, "program", "TAK_TERDUGA", f"Jenis pekerjaan {row['kind']} tidak dikenal worker v{VERSION}")
                return True
            # 2) hasil kembar: pekerjaan yang sama sudah pernah menghasilkan berkas (percobaan sebelumnya selesai menulis)
            lama = job.q("select id from survey_files where metadata->>'job_id' = %s order by uploaded_at", (str(job.id),))
            if lama and int(row.get("attempts") or 1) > 1:
                job.exec("update processing_jobs set status='done', progress=100, finished_at=clock_timestamp(), output_file_ids=%s, message=%s where id=%s",
                         ([r["id"] for r in lama], f"Selesai (memakai {len(lama)} hasil dari percobaan sebelumnya)", job.id))
                conn.commit()
                job.log("Selesai tanpa mengolah ulang: hasil percobaan sebelumnya dipakai")
                return True
            result = handlers[row["kind"]](job) or {}
            lama_detik = round(time.time() - t0, 1)
            if job.outputs:
                job.exec("update survey_files set metadata = metadata || %s::jsonb where id = any(%s::uuid[])",
                         (json.dumps({"lama_detik": lama_detik} | ({"params_lengkap": cek["lengkap"]} if cek.get("lengkap") else {})), job.outputs))
            job.exec("update processing_jobs set status='done', progress=100, finished_at=clock_timestamp(), result=%s, "
                     "output_file_ids=%s, message=%s where id=%s",
                     (json.dumps(result, default=float), job.outputs, result.get("ringkasan", "Selesai"), job.id))
            conn.commit()
            job.log("Selesai", pesan=False)
        except Exception as e:  # noqa: BLE001 — semua kegagalan dicatat ke job
            try:
                conn.rollback()
            except psycopg.Error:
                pass
            _catat_gagal(job, conn, e)
        return True
    finally:
        conn.close()
        lconn.close()
