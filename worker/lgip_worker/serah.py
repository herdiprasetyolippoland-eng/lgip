"""Serah terima lahan (paket 6.3): titik hasil ukur terhadap permukaan rencana di tiap petak.
Selisih = hasil ukur - rencana. Lereng rencana yang curam dan jalur di dekatnya tidak dinilai, karena geseran posisi kecil langsung mengubah elevasinya.
Keputusan, berurutan:
  perbaikan : bagian titik yang pasti di luar batas melebihi kelonggaran, atau rata-ratanya pasti di luar batas
  belum     : ketidakpastian ukur lebih besar dari setengah lebar batas, titik kontrol belum dipilih, atau titik ukur kurang rapat
  perbaikan : bagian titik di dalam batas kurang dari syarat, atau rata-ratanya di luar batas
  siap      : selain itu"""
from __future__ import annotations
import math
import numpy as np
from shapely import contains_xy, prepare


def lereng(tin, x, y, d=0.5):
    """Kemiringan rencana (bagian satu) di sekitar titik; NaN bila di luar permukaan."""
    gx = (tin.z_at(x + d, y) - tin.z_at(x - d, y)) / (2 * d)
    gy = (tin.z_at(x, y + d) - tin.z_at(x, y - d)) / (2 * d)
    return np.hypot(gx, gy)


def datar(tin, x, y, batas, tepi):
    """Benar bila rencana di titik itu dan di sekelilingnya sejauh tepi tidak lebih curam dari batas."""
    ok = np.ones(len(x), bool)
    arah = [(0.0, 0.0)] + ([(tepi * math.cos(k * math.pi / 4), tepi * math.sin(k * math.pi / 4)) for k in range(8)] if tepi > 0 else [])
    for dx, dy in arah:
        s = lereng(tin, x + dx, y + dy)
        ok &= ~(s > batas) if (dx or dy) else (s <= batas)
    return ok


def nilai(rencana, titik, petak, naik, turun, u, dalam=90.0, cakupan=90.0, jarak=10.0, curam=10.0, tepi=1.5, maks_titik=2000) -> dict:
    """rencana: TIN. titik: larik (n, 3) hasil ukur. petak: poligon dalam CRS yang sama. naik, turun, u dalam mm; u None = belum diketahui."""
    prepare(petak)
    x0, y0, x1, y1 = petak.bounds
    c = curam / 100
    t = titik[(titik[:, 0] >= x0) & (titik[:, 0] <= x1) & (titik[:, 1] >= y0) & (titik[:, 1] <= y1)]
    t = t[contains_xy(petak, t[:, 0], t[:, 1]) & np.isfinite(t[:, 2])] if len(t) else t
    if len(t):
        zr = rencana.z_at(t[:, 0], t[:, 1])
        ok = np.isfinite(zr)
        t, zr = t[ok], zr[ok]
        ok = datar(rencana, t[:, 0], t[:, 1], c, tepi) if len(t) else ok[:0]
        t, zr = t[ok], zr[ok]
    # cakupan: sel berukuran jarak yang pusatnya dinilai dan punya titik ukur paling jauh satu jarak
    s = jarak / 2
    X, Y = np.meshgrid(np.arange(x0 + s / 2, x1, s), np.arange(y0 + s / 2, y1, s))
    X, Y = X.ravel(), Y.ravel()
    m = contains_xy(petak, X, Y)
    X, Y = X[m], Y[m]
    zc = rencana.z_at(X, Y) if len(X) else np.zeros(0)
    d = datar(rencana, X, Y, c, tepi) & np.isfinite(zc) if len(X) else np.zeros(0, bool)
    luar = float(100 * (~np.isfinite(zc)).mean()) if len(zc) else 100.0
    if len(t) and d.any():
        from scipy.spatial import cKDTree
        cak = float(100 * (cKDTree(t[:, :2]).query(np.c_[X[d], Y[d]])[0] <= jarak * 0.75).mean())
    else:
        cak = 0.0
    o = {"n": int(len(t)), "cakupan_pct": round(cak, 1), "u_mm": u, "x0": x0, "y0": y0, "peil_m": round(float(np.median(zc[d])), 3) if d.any() else None, "titik": [], "dalam_pct": None, "rata_mm": None, "sd_mm": None, "min_mm": None, "maks_mm": None}
    if not len(t):
        return {**o, "hasil": "belum", "sebab": ["Permukaan rencana tidak menutup petak" if luar > 50 else "Tidak ada titik ukur di petak ini"]}
    q = (t[:, 2] - zr) * 1000
    di = float(100 * ((q <= naik) & (q >= -turun)).mean())
    rata = float(q.mean())
    pilih = np.arange(len(q)) if len(q) <= maks_titik else np.unique(np.r_[np.linspace(0, len(q) - 1, maks_titik).astype(int), np.flatnonzero((q > naik) | (q < -turun))[:maks_titik]])
    o.update(dalam_pct=round(di, 1), rata_mm=round(rata, 1), sd_mm=round(float(q.std()), 1), min_mm=round(float(q.min()), 0), maks_mm=round(float(q.max()), 0), titik=[[round(float(a - x0), 2), round(float(b - y0), 2), int(round(float(v)))] for (a, b, _), v in zip(t[pilih], q[pilih])])
    sebab, v = [], float(u or 0)
    pasti = float(100 * ((q - v > naik) | (q + v < -turun)).mean())
    if u is not None and (pasti > 100 - dalam or rata - v > naik or rata + v < -turun):
        hasil = "perbaikan"
    else:
        if u is None:
            sebab.append("Titik kontrol belum dipilih atau alat ini tidak mengukur elevasi")
        elif v > (naik + turun) / 2:
            sebab.append(f"Ketidakpastian ukur {v:.0f} mm lebih besar dari setengah lebar batas, {(naik + turun) / 2:.0f} mm")
        if cak < cakupan:
            sebab.append(f"Titik ukur baru mewakili {cak:.0f}% petak")
        if luar > 1:
            sebab.append(f"Permukaan rencana tidak menutup {luar:.0f}% petak")
        hasil = "belum" if sebab else "perbaikan" if di < dalam or not -turun <= rata <= naik else "siap"
    if hasil == "perbaikan":
        sebab = ([f"Hanya {di:.1f}% titik di dalam batas".replace(".", ",")] if di < dalam else []) + ([f"Rata-rata {'di atas' if rata > naik else 'di bawah'} batas"] if not -turun <= rata <= naik else [])
    return {**o, "hasil": hasil, "sebab": sebab}
