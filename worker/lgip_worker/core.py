"""Inti worker LGIP: konfigurasi, koneksi database, storage, konteks pekerjaan.

Worker terhubung langsung ke PostgreSQL (Supabase atau server kantor) dan ke
storage berkas (Supabase Storage atau folder lokal). Logika yang sama berjalan
di GitHub Actions, di server kantor, maupun di laptop IT.
"""
from __future__ import annotations

import hashlib
import json
import os
import socket
import traceback
import uuid
from dataclasses import dataclass, field

import psycopg
import requests
from psycopg.rows import dict_row

VERSION = "0.5.0"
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
    def log(self, msg: str):
        self.logs.append(msg)
        if not PUBLIC_LOG:
            print(f"[{self.row['kind']}] {msg}", flush=True)
        with (self.lconn or self.conn).cursor() as c:
            c.execute("update processing_jobs set log=%s, message=%s where id=%s", ("\n".join(self.logs), msg[:300], self.id))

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
                "worker": VERSION} | (extra_meta or {})
        lineage = [{"step": product, "job_id": str(self.id), "kind": self.row["kind"], "params": self.params}]
        self.exec("""insert into survey_files (id, project_id, file_name, format, bucket, storage_path, size_bytes, sha256, stage,
                       version, parent_file_id, crs_horizontal, crs_vertical, instrument, column_order, metadata, lineage, uploaded_by)
                     values (%s,%s,%s,%s,%s,%s,%s,%s,%s,1,%s,%s,%s,'LGIP worker','-',%s,%s,%s)""",
                  (fid, self.project["id"], name, fmt, bucket, path, len(data), hashlib.sha256(data).hexdigest(), stage,
                   sources[0] if sources else None, crs_h or self.project["crs_horizontal"], crs_v or self.project["crs_vertical"],
                   json.dumps(meta), json.dumps(lineage), self.row.get("requested_by")))
        self.outputs.append(fid)
        return fid


def connect(cfg: Config) -> psycopg.Connection:
    if not cfg.db_url:
        raise SystemExit("LGIP_DB_URL belum diisi")
    return psycopg.connect(cfg.db_url, autocommit=False, prepare_threshold=None)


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
        try:
            result = handlers[row["kind"]](job) or {}
            job.exec("update processing_jobs set status='done', progress=100, finished_at=now(), result=%s, "
                     "output_file_ids=%s, message=%s where id=%s",
                     (json.dumps(result, default=float), job.outputs, result.get("ringkasan", "Selesai"), job.id))
            conn.commit()
            job.log("Selesai")
        except Exception as e:  # noqa: BLE001 — semua kegagalan dicatat ke job
            conn.rollback()
            msg = str(e) if isinstance(e, JobError) else f"{type(e).__name__}: {e}"
            job.logs.append(traceback.format_exc())
            with conn.cursor() as c:
                c.execute("update processing_jobs set status='failed', finished_at=now(), message=%s, log=%s where id=%s",
                          (msg[:500], "\n".join(job.logs), job.id))
            conn.commit()
            print("GAGAL — rincian di Portal › Antrean Pemrosesan" if PUBLIC_LOG else f"GAGAL: {msg}", flush=True)
        return True
    finally:
        conn.close()
        lconn.close()
