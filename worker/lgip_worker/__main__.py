"""Jalankan worker:
    python -m lgip_worker                 # proses semua antrean lalu berhenti (dipakai GitHub Actions)
    python -m lgip_worker --job <uuid>    # proses satu pekerjaan tertentu
    python -m lgip_worker --loop          # terus berjalan (server kantor), cek antrean tiap 20 detik
"""
import argparse
import time

from .core import Config, run_one
from .jobs import HANDLERS


def main():
    ap = argparse.ArgumentParser(prog="lgip_worker")
    ap.add_argument("--job")
    ap.add_argument("--loop", action="store_true")
    ap.add_argument("--max-minutes", type=float, default=50)
    a = ap.parse_args()
    cfg = Config()
    t0 = time.time()
    if a.job:
        run_one(cfg, HANDLERS, a.job)
    while (time.time() - t0) / 60 < a.max_minutes:
        if not run_one(cfg, HANDLERS):
            if not a.loop:
                break
            time.sleep(20)
    print("Worker selesai.")


if __name__ == "__main__":
    main()
