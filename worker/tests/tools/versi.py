"""Pemeriksaan versi: VERSION di config.js harus sama dengan versi tertinggi yang dicatat di README.md."""
import os
import re
import sys

AKAR = os.path.join(os.path.dirname(__file__), "..", "..", "..")
cfg = re.search(r'VERSION:\s*"(\d+\.\d+\.\d+)"', open(os.path.join(AKAR, "config.js"), encoding="utf-8").read())
catatan = re.findall(r"\(v(\d+\.\d+\.\d+)", open(os.path.join(AKAR, "README.md"), encoding="utf-8").read())
tinggi = max(catatan, key=lambda v: tuple(map(int, v.split(".")))) if catatan else None
ok = bool(cfg) and cfg.group(1) == tinggi
print(("  LULUS " if ok else "  GAGAL ") + f"config.js VERSION {cfg.group(1) if cfg else '?'}; versi tertinggi di README {tinggi}")
sys.exit(0 if ok else 1)
