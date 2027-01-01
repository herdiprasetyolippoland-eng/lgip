"""Owner Estimate dan opname pekerjaan tanah (paket 6.2).
Aturan hasil kajian Survey bersama QS yang sudah berjalan di LippoLand:
  rencana galian, darat maupun basah : galian dihitung dari topo asli, tanpa kupasan dan tanpa replacement
  darat, rencana timbunan : dikupas kd (0,10 m) dari topo asli, timbunan dihitung dari dasar kupasan
  basah, rencana timbunan : tanah diganti (replacement) setebal rb (0,50 m) dari topo asli, timbunan dihitung dari topo asli
Tebal kupasan dan replacement adalah angka aturan, bukan hasil ukur, jadi volumenya = luas x tebal.
Dihitung per blok baris supaya memori tidak tumbuh bersama luas lahan."""
from __future__ import annotations
import math
import numpy as np
from shapely import contains_xy, prepare

ITEM = ("PD", "PB", "KD", "RB", "GAL", "TIM")


NIHIL = 65535


def kisi(tin, batas, x0, y0, nx, ny, d, z0=None):
    """Elevasi pada simpul kisi untuk tampilan 3D: uint16, satuan 5 mm di atas z0; 65535 = di luar area atau tidak terukur."""
    X, Y = np.meshgrid(x0 + np.arange(nx) * d, y0 + np.arange(ny) * d)
    z = np.where(contains_xy(batas, X, Y), tin.z_at(X, Y), np.nan)
    if z0 is None:
        z0 = math.floor(np.nanmin(z)) - 30 if np.isfinite(z).any() else 0
    k = np.round((z - z0) * 200)
    return z0, np.where(np.isfinite(k) & (k >= 0) & (k < NIHIL), np.nan_to_num(k), NIHIL).astype("<u2"), z


def _dalam(g, X, Y, kosong):
    return np.full(X.shape, kosong) if g is None else contains_xy(g, X, Y)


def hitung(topo, rencana, batas, basah=None, ukur=None, buka=None, dasar_basah=None, kd=0.10, rb=0.50, ambang=0.05, sel=0.5, ringkas=None, baris=256, petak=None) -> dict:
    """topo, rencana, ukur: TIN. batas, basah, buka, dasar_basah: poligon dalam CRS yang sama. ukur None = Owner Estimate.
    buka = area yang sudah dibersihkan dan dikupas; dasar_basah = area basah yang galian tanah lunaknya sudah diukur.
    petak = daftar poligon boundary (pulau kavling, jalan); tiap sel masuk ke boundary pertama yang memuat pusatnya, jadi jumlah semua boundary dan sisanya tepat sama dengan total."""
    for g in (batas, basah, buka, dasar_basah):
        if g is not None:
            prepare(g)
    x0, y0, x1, y1 = batas.bounds
    x0, y0 = math.floor(x0 / sel) * sel, math.floor(y0 / sel) * sel
    nx, ny = math.ceil((x1 - x0) / sel), math.ceil((y1 - y0) / sel)
    A = sel * sel
    H = {k: dict(oe=0.0, sah=0.0, lewat=0.0, luas=0.0) for k in ITEM}
    np_ = len(petak or [])
    HP = {k: np.zeros((np_ + 1, 4)) for k in ITEM}
    LP = np.zeros(np_ + 1)
    for g in petak or []:
        prepare(g)
    luas = tutup = basah_gali = darat_gali = 0.0
    f = int(round(ringkas / sel)) if ringkas else 0
    if f:
        baris = max(f, baris // f * f)
        L = {k: np.zeros((math.ceil(ny / f), math.ceil(nx / f)), "float32") for k in [i + "o" for i in ITEM] + ([i + "s" for i in ITEM] + ["GALl", "TIMl"] if ukur is not None else [])}
        R, C = np.arange(ny) // f, np.arange(nx) // f
    xs = x0 + (np.arange(nx) + .5) * sel
    for a in range(0, ny, baris):
        ys = y0 + (np.arange(a, min(ny, a + baris)) + .5) * sel
        X, Y = np.meshgrid(xs, ys)
        d = contains_xy(batas, X, Y)
        if not d.any():
            continue
        luas += float(d.sum() * A)
        lab = None
        if petak is not None:
            lab = np.full(X.shape, np_)
            for i, g in enumerate(petak):
                gx0, gy0, gx1, gy1 = g.bounds
                if gy1 < ys[0] or gy0 > ys[-1]:
                    continue
                u0, u1 = np.searchsorted(ys, [gy0, gy1]); v0, v1 = np.searchsorted(xs, [gx0, gx1])
                if u0 == u1 or v0 == v1:
                    continue
                sub = lab[u0:u1, v0:v1]
                sub[(sub == np_) & contains_xy(g, X[u0:u1, v0:v1], Y[u0:u1, v0:v1])] = i
            LP += np.bincount(lab[d], minlength=np_ + 1) * A
            lab = lab.ravel()
        zt, zr = topo.z_at(X, Y), rencana.z_at(X, Y)
        d &= np.isfinite(zt) & np.isfinite(zr)
        zt, zr = np.where(d, zt, 0.0), np.where(d, zr, 0.0)
        w = d & _dalam(basah, X, Y, False)
        rep = w & (zr > zt)                                    # replacement hanya bila rencananya timbunan
        basah_gali += float((w & ~rep).sum() * A)
        kup = d & ~w & (zr > zt)                               # kupasan hanya bila rencananya timbunan
        darat_gali += float((d & ~w & ~kup).sum() * A)
        das = zt - np.where(kup, kd, 0.0)
        r = np.where(d, zr - das, 0.0)
        O = {"PD": d & ~w, "PB": w, "KD": kup * kd, "RB": rep * rb, "GAL": np.clip(-r, 0, None), "TIM": np.clip(r, 0, None)}
        S = Le = None
        if ukur is None:
            tutup += float(d.sum() * A)
        else:
            zu = ukur.z_at(X, Y)
            ada = d & np.isfinite(zu)
            tutup += float(ada.sum() * A)
            b = ada & _dalam(buka, X, Y, True)
            u = np.where(b, np.nan_to_num(zu) - das, 0.0)
            u = np.where(np.abs(u) < ambang, 0.0, u)
            u = np.where(rep, np.clip(u, 0, None), u)          # turun di area replacement = galian tanah lunak, bukan galian biasa
            siap = b & rep & _dalam(dasar_basah, X, Y, False)
            u = np.where(rep & ~siap, 0.0, u)                  # tanpa ukuran dasar galian lunak, replacement dan timbunan di atasnya belum dihitung
            G, Tm = np.clip(-u, 0, None), np.clip(u, 0, None)
            S = {"PD": b & ~w, "PB": b & w, "KD": (b & kup) * kd, "RB": np.where(siap, np.clip(np.nan_to_num(zu) - (zt - rb), 0, rb), 0.0), "GAL": np.minimum(G, O["GAL"]), "TIM": np.minimum(Tm, O["TIM"])}
            Le = {"GAL": G - S["GAL"], "TIM": Tm - S["TIM"]}
        for k in ITEM:
            H[k]["oe"] += float(O[k].sum() * A)
            if S:
                H[k]["sah"] += float(S[k].sum() * A)
                H[k]["luas"] += float((S[k] > 0).sum() * A)
                if k in Le:
                    H[k]["lewat"] += float(Le[k].sum() * A)
            if lab is not None:
                for c, q in ((0, O[k]), (1, S and S[k]), (2, Le and Le.get(k)), (3, S and (S[k] > 0))):
                    if q is not None:
                        HP[k][:, c] += np.bincount(lab, weights=np.asarray(q, "float64").ravel(), minlength=np_ + 1) * A
        if f:
            for k in ITEM:
                for n, q in ((k + "o", O[k]), (k + "s", S and S[k]), (k + "l", Le and Le.get(k))):
                    if q is None or n not in L:
                        continue
                    i0, i1 = a // f, (a + len(ys) - 1) // f
                    t = np.add.reduceat(np.add.reduceat(q.astype("float64"), np.arange(0, len(ys), f), 0), np.arange(0, nx, f), 1)
                    L[n][i0:i1 + 1] += (t * A).astype("float32")
    o = {"item": H, "luas_m2": luas, "cakupan_pct": 100 * tutup / luas if luas else 0.0, "basah_rencana_galian_m2": basah_gali, "darat_rencana_galian_m2": darat_gali, "aturan": {"kupas_darat_m": kd, "replacement_basah_m": rb, "ambang_m": ambang, "sel_m": sel}}
    if petak is not None:
        o["petak"] = [{"luas": float(LP[i]), "item": {k: dict(zip(("oe", "sah", "lewat", "luas"), map(float, HP[k][i]))) for k in ITEM}} for i in range(np_ + 1)]   # yang terakhir: di luar semua boundary
    if f:
        o["ringkas"] = {"sel_m": ringkas, "x0": x0, "y0": y0, "lapis": L}
    return o
