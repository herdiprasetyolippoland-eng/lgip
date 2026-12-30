"""Analisis aliran air dari TIN (v3.7.0): cekungan, arah aliran, alur air, dan daerah tangkapan air (DTA).

Cara hitung: grid dari TIN; cekungan diisi sampai titik limpas (priority flood); arah tiap sel dengan D8-LTD
(Orlandini dkk. 2003), yaitu arah D-tak hingga yang dipilih ke salah satu dari dua sel terdekat dengan simpangan melintang
diakumulasi dari hulu, sehingga aliran tidak condong ke kelipatan 45 derajat. Cekungan yang memenuhi batas dalam dan luas menjadi
tujuan akhir; yang lebih kecil dianggap terisi lalu melimpas. DTA hanya mencakup lahan di dalam batas surface."""
from __future__ import annotations

import heapq
import math

import numpy as np
from rasterio import features
from scipy import ndimage
from shapely.geometry import LineString, MultiPolygon, shape
from shapely.ops import unary_union

from . import terrain as T

NB = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]
SISI8 = [((0, 1), (-1, 1), 1), ((-1, 0), (-1, 1), -1), ((-1, 0), (-1, -1), 1), ((0, -1), (-1, -1), -1),
         ((0, -1), (1, -1), 1), ((1, 0), (1, -1), -1), ((1, 0), (1, 1), 1), ((0, 1), (1, 1), -1)]
MAKS_SEL = 400_000          # batas jumlah sel, supaya waktu olah tetap pendek; lahan luas memakai sel lebih besar


def tembus(Z, tf, sel, gorong) -> int:
    """Gorong-gorong: sepanjang garis hulu ke hilir, sel yang lebih tinggi diturunkan ke dasar saluran (linear dari elevasi kedua ujungnya).
    Sama dengan hidro({gorong}) di web/vt_mesin.js. Garis yang ujungnya di luar surface dilewati."""
    ny, nx = Z.shape
    n = 0
    for x1, y1, x2, y2 in gorong or []:
        L = math.hypot(x2 - x1, y2 - y1)
        m = max(1, math.ceil(L / (sel / 4)))
        P = []
        for i in range(m + 1):
            k, r = math.floor((x1 + (x2 - x1) * i / m - tf.c) / sel), math.floor((tf.f - (y1 + (y2 - y1) * i / m)) / sel)
            P.append((r, k, i / m))
        a, b = P[0], P[-1]
        if not all(0 <= r < ny and 0 <= k < nx and math.isfinite(Z[r, k]) for r, k, _ in (a, b)):
            continue
        za, zb = float(Z[a[0], a[1]]), float(Z[b[0], b[1]])
        for r, k, t in P:
            if 0 <= r < ny and 0 <= k < nx and math.isfinite(Z[r, k]):
                Z[r, k] = min(Z[r, k], za + (zb - za) * t)
        n += 1
    return n


def hitung(tin: T.TIN, sel: float | None = None, alur_min: float = 500.0, cek_dalam: float = 0.10, cek_luas: float = 25.0, gorong: list | None = None) -> dict:
    luas_tin = float(tin.tri_geom()[0].sum())
    sel = max(float(sel or 0.5), math.ceil(math.sqrt(luas_tin / MAKS_SEL) * 10) / 10)
    Z, tf, sel = T.grid_from_tin(tin, sel)
    ny, nx = Z.shape
    n_gorong = tembus(Z, tf, sel, gorong)
    ok = np.isfinite(Z)
    n = ny * nx
    zz, okl = np.where(ok, Z, 1e9).ravel().tolist(), ok.ravel().tolist()
    tepi = ok & ~ndimage.binary_erosion(ok, np.ones((3, 3)), border_value=0)
    geser = [a * nx + b for a, b in NB]                   # aman: sel tepi larik selalu termasuk `tepi` atau kosong
    # 1. isi cekungan
    w, dr, sudah = zz[:], [-1] * n, [not o for o in okl]
    tumpuk = [(zz[k], k) for k in np.flatnonzero(tepi.ravel()).tolist()]
    for _, k in tumpuk:
        sudah[k] = True
    heapq.heapify(tumpuk)
    while tumpuk:
        z, k = heapq.heappop(tumpuk)
        j = k % nx
        for q, (a, b) in enumerate(NB):
            if (b < 0 and j == 0) or (b > 0 and j == nx - 1):
                continue
            u = k + geser[q]
            if 0 <= u < n and not sudah[u]:
                sudah[u] = True
                w[u] = zz[u] if zz[u] > z + 1e-5 else z + 1e-5
                dr[u] = 7 - q
                heapq.heappush(tumpuk, (w[u], u))
    W = np.array(w).reshape(ny, nx)
    dalam = np.where(ok, W - Z, 0.0)
    lab, m = ndimage.label(dalam > cek_dalam)
    cek = []
    for k in range(1, m + 1):
        a = lab == k
        if a.sum() * sel * sel >= cek_luas:
            cek.append({"k": k, "luas_m2": float(a.sum() * sel * sel), "dalam_m": float(dalam[a].max()),
                        "volume_m3": float(dalam[a].sum() * sel * sel), "elevasi_limpas_m": float(np.median(W[a])), "sel": a})
    tujuan = np.isin(lab, [c["k"] for c in cek]) if cek else np.zeros_like(ok)
    tj = tujuan.ravel().tolist()
    # 2. arah aliran D8-LTD dan akumulasi, dari sel tertinggi
    acc, dev, besar = [1.0 if o else 0.0 for o in okl], [0.0] * n, [0.0] * n
    urut = np.argsort(-np.where(ok, W, -1e9), axis=None, kind="stable")[: int(ok.sum())].tolist()
    r2, c1, c2 = math.sqrt(2), sel, sel * math.sqrt(2)
    fc = [(a1 * nx + b1, a2 * nx + b2, sg, NB.index((a1, b1)), NB.index((a2, b2)), max(b1, b2) > 0, min(b1, b2) < 0) for (a1, b1), (a2, b2), sg in SISI8]
    for k in urut:
        j, z, best, pil = k % nx, w[k], 1e-4, None
        for d1, d2, sg, q1, q2, kanan, kiri in fc:
            u1, u2 = k + d1, k + d2
            if (kanan and j == nx - 1) or (kiri and j == 0) or u1 < 0 or u2 < 0 or u1 >= n or u2 >= n or not okl[u1] or not okl[u2]:
                continue
            s1, s2 = (z - w[u1]) / c1, (w[u1] - w[u2]) / c1
            if s2 < 0:
                r, s = 0.0, s1
            elif s2 > s1:
                r, s = math.pi / 4, (z - w[u2]) / c2
            else:
                r, s = math.atan2(s2, s1), math.hypot(s1, s2)
            if s > best:
                best, pil = s, (u1, u2, sg, q1, q2, r)
        e = 0.0
        if pil:
            u1, u2, sg, q1, q2, r = pil
            e1, e2 = sg * c1 * math.sin(r) + dev[k], -sg * c2 * math.sin(math.pi / 4 - r) + dev[k]
            t1, t2 = z > w[u1], z > w[u2]
            if t1 and (abs(e1) <= abs(e2) or not t2):
                dr[k], e = q1, e1
            elif t2:
                dr[k], e = q2, e2
        q = dr[k]
        if q >= 0 and not tj[k]:
            u = k + geser[q]
            acc[u] += acc[k]
            if acc[k] > besar[u]:
                besar[u], dev[u] = acc[k], e
    ACC = np.array(acc).reshape(ny, nx) * sel * sel
    # 3. DTA: titik keluar di tepi digabung bila berdekatan; cekungan menjadi tujuan akhir
    das = [0] * n
    keluar = []
    for a, k in sorted(((acc[k], k) for k in urut if dr[k] < 0), reverse=True):
        i, j = divmod(k, nx)
        for o in keluar:
            if (o["i"] - i) ** 2 + (o["j"] - j) ** 2 < (12 / sel) ** 2:
                das[k] = o["no"]
                break
        else:
            keluar.append({"no": len(keluar) + 1, "i": i, "j": j})
            das[k] = len(keluar)
    for c in cek:
        c["no"] = len(keluar) + 1 + cek.index(c)
        for k in np.flatnonzero(c["sel"].ravel()).tolist():
            das[k] = c["no"]
    for k in reversed(urut):
        if das[k] == 0 and dr[k] >= 0:
            das[k] = das[k + geser[dr[k]]]
    DAS = np.array(das).reshape(ny, nx)
    xy = lambda i, j: (tf.c + (j + .5) * sel, tf.f - (i + .5) * sel)
    no, cn = np.unique(DAS[ok], return_counts=True)
    skala = luas_tin / (ok.sum() * sel * sel)             # sel di tepi tidak pas dengan batas: luas disesuaikan supaya jumlahnya sama dengan luas surface
    luas = {int(a): float(b * sel * sel * skala) for a, b in zip(no, cn)}
    bentuk = {}
    for g, v in features.shapes(DAS.astype("int32"), mask=ok, transform=tf):
        bentuk.setdefault(int(v), []).append(shape(g))
    out = []
    for urutan, v in enumerate(sorted(luas, key=lambda q: -luas[q]), 1):
        c = next((x for x in cek if x["no"] == v), None)
        g = unary_union(bentuk[v]).simplify(sel * 1.2)
        g = MultiPolygon([p for p in getattr(g, "geoms", [g]) if p.area > 4 * sel * sel] or [max(getattr(g, "geoms", [g]), key=lambda p: p.area)])
        if c:
            i, j = np.argwhere(c["sel"])[np.argmax(dalam[c["sel"]])]
        else:
            i, j = next((o["i"], o["j"]) for o in keluar if o["no"] == v)
        out.append({"nomor": urutan, "akhir": "cekungan" if c else "batas", "luas_m2": luas[v], "geom": g, "titik": xy(i, j),
                    "genangan_m2": c and c["luas_m2"], "dalam_m": c and c["dalam_m"], "volume_m3": c and c["volume_m3"],
                    "elevasi_limpas_m": c and c["elevasi_limpas_m"]})
    genangan = []
    for c in cek:
        for g, v in features.shapes(c["sel"].astype("uint8"), mask=c["sel"], transform=tf):
            if shape(g).area >= cek_luas / 3:
                genangan.append(shape(g).simplify(sel))
    # 4. alur air: sel yang tangkapannya melewati ambang, di luar cekungan dan tidak menyusuri tepi
    S = (ACC >= alur_min) & ok & ~tujuan & (ndimage.distance_transform_edt(ok) * sel > 1.2)
    sl, hulu = S.ravel().tolist(), [0] * n
    for k in np.flatnonzero(S.ravel()).tolist():
        if dr[k] >= 0:
            hulu[k + geser[dr[k]]] += 1
    alur = []
    for k in np.flatnonzero(S.ravel()).tolist():
        if hulu[k] == 1:
            continue
        P, a, t = [k], k, acc[k]
        while dr[a] >= 0:
            a += geser[dr[a]]
            P.append(a)
            if not sl[a]:
                break
            t = max(t, acc[a])
            if hulu[a] != 1:
                break
        g = LineString([xy(*divmod(q, nx)) for q in P]) if len(P) > 1 else None
        if g is not None and g.length >= 3 * sel:
            alur.append({"tangkapan_m2": t * sel * sel, "geom": g.simplify(sel * .9)})
    return {"dta": out, "genangan": genangan, "alur": alur, "akumulasi": np.where(ok, ACC, np.nan), "transform": tf,
            "param": {"sel_m": sel, "alur_min_m2": alur_min, "cekungan_dalam_m": cek_dalam, "cekungan_luas_m2": cek_luas},
            "ringkas": {"jumlah_dta": len(out), "jumlah_cekungan": len(cek), "volume_genangan_m3": sum(c["volume_m3"] for c in cek),
                        "luas_dta_m2": sum(luas.values()), "selisih_luas_pct": 100 * (sum(luas.values()) / luas_tin - 1), "sel_m": sel}}
