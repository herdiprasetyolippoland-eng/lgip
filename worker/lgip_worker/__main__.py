"""Jalankan worker:
    python -m lgip_worker                 # proses semua antrean lalu berhenti (dipakai GitHub Actions)
    python -m lgip_worker --job <uuid>    # proses satu pekerjaan tertentu
    python -m lgip_worker --loop          # terus berjalan (server kantor), cek antrean tiap 20 detik
"""
import argparse
import time

import psycopg

from .core import Config, connect, lewat_waktu, run_one
from .jobs import HANDLERS


def hidup(cfg):
    """Tanda bahwa mesin olah masih berjalan; dibaca halaman Kesehatan sistem di Portal."""
    with connect(cfg) as c:
        c.execute("insert into app_setting (key, value) values ('worker_terakhir', to_jsonb(now()::text)) on conflict (key) do update set value = excluded.value, updated_at = now()")


def main():
    ap = argparse.ArgumentParser(prog="lgip_worker")
    ap.add_argument("--job")
    ap.add_argument("--loop", action="store_true")
    ap.add_argument("--max-minutes", type=float, default=50)
    a = ap.parse_args()
    cfg = Config()
    t0 = time.time()
    try:
        lewat_waktu(cfg)                                  # pekerjaan yang macet melewati batas waktunya
    except psycopg.Error:
        pass
    if a.job:
        run_one(cfg, HANDLERS, a.job)
    if a.loop:                                            # server kantor: tidak berhenti, dan menunggu bila database sedang dimatikan
        tanda = 0
        while True:
            try:
                if time.time() - tanda > 300:
                    hidup(cfg)
                    tanda = time.time()
                if run_one(cfg, HANDLERS):
                    continue
            except psycopg.OperationalError as e:
                print(f"Database belum terjangkau: {type(e).__name__}", flush=True)
            time.sleep(20)
    while (time.time() - t0) / 60 < a.max_minutes:
        if not run_one(cfg, HANDLERS):
            break
    print("Worker selesai.")


if __name__ == "__main__":
    main()
