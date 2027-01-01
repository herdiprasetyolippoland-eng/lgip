"""Lembar parameter landbank (Paket 2): elevasi, lereng, arah lereng, genangan, dan luas bersih di dalam satu batas blok.
Dihitung pada kisi beraturan dari TIN topo asli. Satu sel masuk bila pusatnya di dalam batas; luas = jumlah sel x luas sel.
Keterbatasan: lereng bergantung pada ukuran sel (ditulis di hasil), dan genangan hanya cekungan permukaan, bukan hasil hujan rencana."""
from __future__ import annotations
import math
import numpy as np
from shapely import contains_xy, prepare
from shapely.geometry import mapping
from shapely.ops import unary_union
from . import hidrologi
from . import terrain as T

MAKS_SEL = 1_500_000


def kisi(tin: T.TIN, batas, sel: float | None = None):
    """Elevasi pada kisi di sekitar batas, dengan dua sel tambahan di tiap sisi supaya lereng di tepi tetap terhitung."""
    x0, y0, x1, y1 = batas.bounds
    bb = math.sqrt((x1 - x0) * (y1 - y0))
    s = max(float(sel or min(T.auto_cell(tin), max(.25, round(bb / 300 * 4) / 4))), math.ceil(bb / math.sqrt(MAKS_SEL) * 20) / 20)   # cukup halus untuk tepi batas yang miring
    x0, y1 = math.floor(x0 / s) * s - 2 * s, math.ceil(y1 / s) * s + 2 * s
    nx, ny = math.ceil((x1 - x0) / s) + 2, math.ceil((y1 - y0) / s) + 2
    xs, ys = x0 + (np.arange(nx) + .5) * s, y1 - (np.arange(ny) + .5) * s
    Z, D = np.full((ny, nx), np.nan), np.zeros((ny, nx), bool)
    prepare(batas)
    for r in range(0, ny, 400):
        X, Y = np.meshgrid(xs, ys[r:r + 400])
        Z[r:r + 400], D[r:r + 400] = tin.z_at(X, Y), contains_xy(batas, X, Y)
    return Z, D, s, xs, ys


def _isi(g, xs, ys):
    M = np.zeros((len(ys), len(xs)), bool)
    if g is None or g.is_empty:
        return M
    prepare(g)
    for r in range(0, len(ys), 400):
        X, Y = np.meshgrid(xs, ys[r:r + 400])
        M[r:r + 400] = contains_xy(g, X, Y)
    return M


def medan(tin: T.TIN, batas, aturan: dict, sempadan=None, sel: float | None = None) -> tuple[dict, dict]:
    """batas, sempadan: poligon dalam CRS permukaan. Mengembalikan (angka, bentuk genangan dan sempadan di dalam batas)."""
    Z, D, s, xs, ys = kisi(tin, batas, sel)
    A, ok = s * s, D & np.isfinite(Z)
    n, nt = int(D.sum()), int(ok.sum())
    if not nt:
        raise ValueError("Permukaan topo tidak menutup batas blok ini.")
    z = Z[ok]
    lr, ar = T.horn(Z, s)
    kl = ok & np.isfinite(lr)
    q, nl = lr[kl], int(kl.sum())
    if not nl:
        raise ValueError("Permukaan topo terlalu sempit untuk menghitung lereng.")
    luas = lambda k: round(k * A, 1)
    pct = lambda a, b: round(100 * a / b, 2) if b else 0.0
    lo, hi = float(z.min()), float(z.max())
    tepi = np.linspace(lo, hi, 6) if hi - lo > 0.01 else np.array([lo, hi + 1e-9])
    jml = np.histogram(z, tepi)[0]
    K = [(nm, int(((q >= a) & (q < b)).sum())) for a, b, nm in T.SLOPE_CLASSES]
    miring = kl & np.isfinite(ar) & (lr >= 2)
    arah = np.bincount((np.floor((ar[miring] + 22.5) / 45).astype(int)) % 8, minlength=8)
    h = hidrologi.hitung(tin, cek_dalam=float(aturan["genangan_dalam_m"]), cek_luas=float(aturan["genangan_luas_m2"]))
    G = [g if g.is_valid else g.buffer(0) for g in h["genangan"]]
    G = [(g, g.intersection(batas)) for g in G if g.intersects(batas)]
    gen = unary_union([b for _, b in G]) if G else None
    cek = [d for d in h["dta"] if d["akhir"] == "cekungan" and any(g.distance(_titik(d["titik"])) <= 2 * s for g, b in G if b.area > 0)]
    smp = None if sempadan is None or sempadan.is_empty else sempadan.intersection(batas)
    bersih = kl & (lr <= float(aturan["lereng_bangun_pct"])) & ~_isi(gen, xs, ys) & ~_isi(smp, xs, ys)
    o = {"sel_m": round(s, 2), "cakupan_pct": pct(nt, n), "luas_terukur_m2": luas(nt), "z": {"min": round(lo, 3), "maks": round(hi, 3), "rata": round(float(z.mean()), 3), "median": round(float(np.median(z)), 3), "sd": round(float(z.std()), 3)},
         "elevasi": [{"dari": round(float(tepi[i]), 2), "sampai": round(float(tepi[i + 1]), 2), "luas_m2": luas(int(c)), "persen": pct(int(c), nt)} for i, c in enumerate(jml)],
         "lereng": {"rata": round(float(q.mean()), 2), "median": round(float(np.median(q)), 2), "p95": round(float(np.percentile(q, 95)), 2), "kelas": [{"nama": nm, "luas_m2": luas(c), "persen": pct(c, nl)} for nm, c in K]},
         "arah": [{"nama": T.ASPECT_NAMES[i], "persen": pct(int(c), int(arah.sum()))} for i, c in enumerate(arah)], "datar_pct": pct(nl - int(miring.sum()), nl),
         "genangan": {"jumlah": len(G), "luas_m2": round(gen.area, 1) if gen is not None else 0.0, "persen": round(100 * gen.area / batas.area, 2) if gen is not None else 0.0, "dalam_m": round(max((d["dalam_m"] for d in cek), default=0.0), 2), "volume_m3": round(sum(d["volume_m3"] for d in cek), 1)},
         "bersih": {"luas_m2": luas(int(bersih.sum())), "persen": pct(int(bersih.sum()), n), "lereng_maks_pct": float(aturan["lereng_bangun_pct"]), "sempadan_m": float(aturan["sempadan_m"]), "sungai": smp is not None}}
    return o, {"genangan": gen, "sempadan": smp if smp is not None and not smp.is_empty else None}


def _titik(p):
    from shapely.geometry import Point
    return Point(p)


def geojson(bentuk: dict, ubah) -> dict:
    from shapely.ops import transform
    F = []
    for k, g in bentuk.items():
        for p in getattr(g, "geoms", [g]) if g is not None else []:
            if p.geom_type == "Polygon" and p.area >= 1:
                F.append({"type": "Feature", "properties": {"jenis": k, "luas_m2": round(p.area, 1)}, "geometry": mapping(transform(ubah, p))})
    return {"type": "FeatureCollection", "features": F[:400]}
