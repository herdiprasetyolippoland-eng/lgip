"""Raster acuan, foto udara, dan saringan lahan (v2.6.0).

raster_acuan : GeoTIFF, atau PNG/JPG dengan berkas dunia di dalam ZIP, menjadi gambar peta Web Mercator
dsm          : DSM foto udara -> titik TIN beraturan, dan beda tinggi terhadap titik cek pada resolusi asli
saring       : nilai kesesuaian tiap sel dari beberapa kriteria berbobot dan daerah larangan
"""
from __future__ import annotations

import io
import math
import os
import re
import zipfile

import numpy as np
import rasterio
from rasterio import features
from rasterio.transform import Affine, from_origin
from rasterio.warp import Resampling, reproject, transform_bounds
from shapely.geometry import mapping, shape
from shapely.ops import unary_union

from . import terrain as T

GAMBAR = (".tif", ".tiff", ".png", ".jpg", ".jpeg")
DUNIA = {".tif": (".tfw", ".tifw"), ".tiff": (".tfw", ".tiffw"), ".png": (".pgw", ".pngw"), ".jpg": (".jgw", ".jpgw"), ".jpeg": (".jgw", ".jpegw")}


def buka(data: bytes, nama: str):
    """Kembalikan (bytes gambar, transform dari berkas dunia atau None, epsg dari .prj atau None)."""
    if not zipfile.is_zipfile(io.BytesIO(data)):
        return data, None, None
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        isi = {os.path.basename(n).lower(): n for n in z.namelist() if not n.endswith("/") and "__macosx" not in n.lower()}
        g = [n for n in isi if n.endswith(GAMBAR)]
        if len(g) != 1:
            raise ValueError(f"{nama}: ZIP harus berisi tepat satu gambar (TIF, PNG, atau JPG); ada {len(g)}.")
        akar, eks = os.path.splitext(g[0])
        tf = ep = None
        for e in DUNIA[eks] + (".wld",):
            if akar + e in isi:
                v = [float(x.replace(",", ".")) for x in z.read(isi[akar + e]).decode("ascii", "replace").split()[:6]]
                if len(v) != 6:
                    raise ValueError(f"{nama}: berkas dunia {akar + e} harus berisi enam angka.")
                a, d, b, e_, c, f = v
                tf = Affine(a, b, c - a / 2 - b / 2, d, e_, f - d / 2 - e_ / 2)      # berkas dunia menunjuk pusat piksel
                break
        if akar + ".prj" in isi:
            from pyproj import CRS
            try:
                ep = CRS.from_wkt(z.read(isi[akar + ".prj"]).decode("utf-8", "replace")).to_epsg()
            except Exception:  # noqa: BLE001
                ep = None
        return z.read(isi[g[0]]), tf, ep


def raster_acuan(data: bytes, nama: str, epsg_bawaan: int, maks_px: int = 4096):
    """Kembalikan (png, batas [[S,W],[N,E]], keterangan)."""
    isi, tf, ep = buka(data, nama)
    try:
        ds = rasterio.open(io.BytesIO(isi))
    except rasterio.errors.RasterioIOError as e:
        raise ValueError(f"{nama}: gambar tidak bisa dibaca. Simpan ulang sebagai GeoTIFF. ({e})") from e
    with ds:
        t = tf or (ds.transform if not ds.transform.is_identity else None)
        if t is None:
            raise ValueError(f"{nama}: gambar tidak bergeoreferensi. Pakai GeoTIFF, atau ZIP berisi gambar dan berkas dunianya (PGW, JGW, TFW).")
        crs = ds.crs.to_epsg() if ds.crs else None
        asal = "gambar" if crs else ("berkas PRJ" if ep else "anggapan")
        src = crs or ep or int(epsg_bawaan)
        W, S, E, N = transform_bounds(f"EPSG:{src}", "EPSG:4326", *rasterio.transform.array_bounds(ds.height, ds.width, t))
        if not (90 <= (W + E) / 2 <= 145 and -15 <= (S + N) / 2 <= 10):
            raise ValueError(f"{nama}: gambar jatuh di bujur {(W + E) / 2:.3f}, lintang {(S + N) / 2:.3f}, di luar Indonesia. Periksa CRS atau berkas dunianya.")
        # langkah baca memakai penjarangan supaya gambar besar tidak memenuhi memori
        k = max(1, math.ceil(max(ds.width, ds.height) / (maks_px * 1.5)))
        h, w = max(1, ds.height // k), max(1, ds.width // k)
        n = min(ds.count, 4)
        A = ds.read(list(range(1, n + 1)), out_shape=(n, h, w), resampling=Resampling.average if k > 1 else Resampling.nearest)
        M = ds.dataset_mask(out_shape=(h, w)) > 0
        tk = t * Affine.scale(ds.width / w, ds.height / h)
        if n == 1 and ds.colorinterp[0].name == "palette":
            P = np.zeros((256, 4), np.uint8)
            for i, v in ds.colormap(1).items():
                P[i] = v
            rgba = P[A[0].astype(np.uint8)]
        else:
            if A.dtype != np.uint8:                           # citra 16 bit: rentang 2 sampai 98 persen
                B = A.astype(float)
                lo, hi = np.percentile(B[:3][:, M], [2, 98]) if M.any() else (0, 1)
                A = np.clip((B - lo) / ((hi - lo) or 1) * 255, 0, 255).astype(np.uint8)
            r = A[:3] if n >= 3 else np.repeat(A[:1], 3, 0)
            rgba = np.dstack([*r, A[3] if n == 4 else np.full((h, w), 255, np.uint8)])
        rgba[~M, 3] = 0
        png, batas = T.rgba_overlay(rgba, tk, src, maks_px)
        return png, batas, {"epsg": src, "sumber_crs": asal, "piksel": [ds.width, ds.height], "resolusi": [abs(t.a), abs(t.e)], "pita": ds.count}


def dsm(data: bytes, nama: str, epsg: int, batas=None, sel: float | None = None, maks_titik: int = 120_000):
    """DSM -> (titik xyz beraturan dalam epsg, fungsi tinggi(E, N) pada resolusi asli, keterangan)."""
    isi, tf, ep = buka(data, nama)
    with rasterio.open(io.BytesIO(isi)) as ds:
        if ds.count != 1:
            raise ValueError(f"{nama}: DSM harus satu pita elevasi; berkas ini punya {ds.count} pita. Mungkin ini orthofoto.")
        src = (ds.crs.to_epsg() if ds.crs else None) or ep or epsg
        A = ds.read(1).astype(float)
        A[~(ds.read_masks(1) > 0)] = np.nan
        t = tf or ds.transform
    A[(A < -500) | (A > 6000)] = np.nan
    if src != epsg:                                       # disamakan ke zona proyek pada resolusi yang setara
        dt, dw, dh = rasterio.warp.calculate_default_transform(f"EPSG:{src}", f"EPSG:{epsg}", A.shape[1], A.shape[0], *rasterio.transform.array_bounds(*A.shape, t))
        B = np.full((dh, dw), np.nan)
        reproject(A, B, src_transform=t, src_crs=f"EPSG:{src}", dst_transform=dt, dst_crs=f"EPSG:{epsg}", resampling=Resampling.bilinear, src_nodata=np.nan, dst_nodata=np.nan)
        A, t = B, dt
    if abs(t.b) > 1e-9 or abs(t.d) > 1e-9:
        raise ValueError(f"{nama}: DSM terputar. Ekspor ulang dengan utara di atas.")
    ny, nx = A.shape
    res = abs(t.a)

    def tinggi(E, N):
        c, r = ~t * (np.asarray(E, float), np.asarray(N, float))
        c, r = c - .5, r - .5
        c0, r0 = np.floor(c).astype(int), np.floor(r).astype(int)
        d = (c0 >= 0) & (r0 >= 0) & (c0 + 1 < nx) & (r0 + 1 < ny)
        z = np.full(c0.shape, np.nan)
        c1, r1, u, v = c0[d], r0[d], (c - c0)[d], (r - r0)[d]
        z[d] = A[r1, c1] * (1 - u) * (1 - v) + A[r1, c1 + 1] * u * (1 - v) + A[r1 + 1, c1] * (1 - u) * v + A[r1 + 1, c1 + 1] * u * v
        return z
    ok = np.isfinite(A)
    if not ok.any():
        raise ValueError(f"{nama}: DSM tidak berisi elevasi.")
    if batas is not None:
        ok &= features.geometry_mask([mapping(batas)], A.shape, t, invert=True)
        if not ok.any():
            raise ValueError("DSM tidak menyentuh batas proyek. Periksa CRS berkas dan batas proyeknya.")
    luas = ok.sum() * res * abs(t.e)
    s = max(float(sel or 0), res, math.sqrt(luas / maks_titik))
    s = math.ceil(s * 20) / 20
    luar = batas.buffer(2 * s) if batas is not None else None     # titik sedikit di luar batas, supaya surface terpotong tepat di garis batas
    r, c = np.where(np.isfinite(A) & features.geometry_mask([mapping(luar)], A.shape, t, invert=True) if luar is not None else ok)
    x0, x1, y0, y1 = t.c + c.min() * t.a, t.c + (c.max() + 1) * t.a, t.f + (r.max() + 1) * t.e, t.f + r.min() * t.e
    X, Y = np.meshgrid(np.arange(math.ceil(x0 / s) * s, x1, s), np.arange(math.ceil(y0 / s) * s, y1, s))
    Z = tinggi(X, Y)
    m = np.isfinite(Z)
    if batas is not None:
        from shapely import contains_xy
        m &= contains_xy(luar, X, Y)
    return np.column_stack([X[m], Y[m], Z[m]]), tinggi, {"resolusi_asli_m": round(res, 4), "sel_m": s, "epsg_berkas": src, "luas_m2": round(float(luas), 1)}


def uji_cek(tinggi, titik: list[dict]) -> dict:
    """titik: no, e, n, z, dan bila ada de, dn (selisih planimetrik orthofoto terhadap ukuran, m)."""
    Q = [q | {"zs": float(v)} for q, v in zip(titik, tinggi([q["e"] for q in titik], [q["n"] for q in titik]))]
    di = [q for q in Q if math.isfinite(q["zs"])]
    h = {"jumlah": len(di), "di_luar": len(Q) - len(di), "titik": di}
    if di:
        d = np.array([q["zs"] - q["z"] for q in di])
        h |= {"rata_m": float(d.mean()), "rmse_m": float(np.sqrt((d ** 2).mean())), "maks_m": float(np.abs(d).max())}
        h["le90_m"] = 1.6499 * h["rmse_m"]
    P = [q for q in Q if q.get("de") is not None and q.get("dn") is not None]
    if P:
        r = float(np.sqrt(np.mean([q["de"] ** 2 + q["dn"] ** 2 for q in P])))
        h |= {"jumlah_h": len(P), "rmse_r_m": r, "ce90_m": 1.5175 * r}
    return h


def baca_cek(teks: str) -> list[dict]:
    """Baris: nomor, E, N, Z[, dE, dN]. Urutan N, E dikenali dari besarnya; baris judul dilewati."""
    O = []
    for b in teks.splitlines():
        v = [x for x in re.split(r"[;,\t]+|\s{1,}", b.strip()) if x]
        try:
            a = [float(x) for x in v[1:]]
        except ValueError:
            continue
        if len(a) < 3:
            continue
        e, n = (a[1], a[0]) if a[0] > 1e6 > a[1] else (a[0], a[1])
        O.append({"no": v[0], "e": e, "n": n, "z": a[2], **({"de": a[3], "dn": a[4]} if len(a) >= 5 else {})})
    return O


KELAS = [(80, "Sangat sesuai", "#1E7B4F"), (60, "Sesuai", "#7FB069"), (40, "Sesuai bersyarat", "#F2C14E"), (0, "Kurang sesuai", "#D9682B")]


def nilai(v, batas):
    """Pemetaan linear sepotong-sepotong: batas = [[ukuran, nilai], ...] menaik; di luar ujung memakai nilai ujung."""
    b = np.array(sorted(batas), float)
    return np.interp(v, b[:, 0], b[:, 1])


def saring(tin: T.TIN, kriteria: list[dict], larangan: list[dict], area=None, sel: float | None = None, maks_sel: int = 1_500_000):
    """kriteria: {nama, jenis: lereng|elevasi|jarak, bobot, batas, geom?}; larangan: {nama, geom, jarak} atau {nama, lereng}.
    Nilai akhir = jumlah(bobot x nilai) / jumlah(bobot), 0 sampai 100. Sel yang kena larangan dikeluarkan."""
    from scipy import ndimage
    luas = float(tin.tri_geom()[0].sum())
    s = max(float(sel or 2.0), math.sqrt(luas / maks_sel))
    Z, tf, s = T.grid_from_tin(tin, s)
    lereng, _ = T.horn(Z, s)
    ok = np.isfinite(Z)
    kosong = ok & ~np.isfinite(lereng)                    # sel paling tepi tidak punya tetangga lengkap: memakai lereng sel terdekat
    if kosong.any() and np.isfinite(lereng).any():
        i = ndimage.distance_transform_edt(~np.isfinite(lereng), return_distances=False, return_indices=True)
        lereng = np.where(kosong, lereng[tuple(i)], lereng)
    if area is not None:
        ok &= features.geometry_mask([mapping(area)], Z.shape, tf, invert=True)
    if not ok.any():
        raise ValueError("Area yang dipilih tidak tertutup surface.")
    pad = 1

    def jarak(g):
        """Jarak ke objek, termasuk objek di luar grid: grid diperluas sampai objek terdekat ikut terhitung."""
        from shapely import distance, points
        if g is None or g.is_empty:
            return None
        m = features.rasterize([(mapping(g), 1)], Z.shape, 0, transform=tf, all_touched=True).astype(bool)
        r, c = np.where(ok)
        D = np.full(Z.shape, np.nan)
        if m.any() and g.within(shape({"type": "Polygon", "coordinates": [_kotak(Z.shape, tf)]})):
            return ndimage.distance_transform_edt(~m) * s
        x, y = tf * (c + .5, r + .5)
        D[r, c] = distance(points(x, y), g)
        return D
    total, bobot, rinci = np.zeros(Z.shape), 0.0, []
    for k in kriteria:
        v = lereng if k["jenis"] == "lereng" else Z if k["jenis"] == "elevasi" else jarak(k.get("geom"))
        if v is None:
            raise ValueError(f"Kriteria {k['nama']}: layer tidak berisi objek di sekitar area.")
        q = nilai(np.where(np.isfinite(v), v, 0), k["batas"])
        total += float(k["bobot"]) * q
        bobot += float(k["bobot"])
        rinci.append({"nama": k["nama"], "bobot": float(k["bobot"]), "rata": float(np.nanmean(v[ok])), "nilai_rata": float(q[ok].mean())})
    if bobot <= 0:
        raise ValueError("Jumlah bobot kriteria harus lebih dari nol.")
    total /= bobot
    larang, lr = np.zeros(Z.shape, bool), []
    for k in larangan:
        if k.get("lereng") is not None:
            m = lereng > float(k["lereng"])
        else:
            g = k.get("geom")
            if g is None or g.is_empty:
                lr.append({"nama": k["nama"], "luas_m2": 0.0, "catatan": "tidak ada objek di sekitar area"})
                continue
            g = g.buffer(float(k.get("jarak") or 0)) if float(k.get("jarak") or 0) > 0 else g
            m = features.rasterize([(mapping(g), 1)], Z.shape, 0, transform=tf, all_touched=g.area == 0).astype(bool)
        m &= ok
        lr.append({"nama": k["nama"], "luas_m2": float(m.sum() * s * s)})
        larang |= m
    baik = ok & ~larang
    kls = np.zeros(Z.shape, np.uint8)
    for i, (b, _, _) in enumerate(KELAS, 1):
        kls[baik & (kls == 0) & (total >= b)] = i
    kls[ok & larang] = 9
    L = lambda m: float(m.sum() * s * s)
    kelas = [{"kelas": n, "luas_m2": L(kls == i), "persen": 100 * L(kls == i) / L(ok)} for i, (_, n, _) in enumerate(KELAS, 1)] + [{"kelas": "Dikeluarkan", "luas_m2": L(kls == 9), "persen": 100 * L(kls == 9) / L(ok)}]
    # poligon tiap kelas, bercak kecil diserap tetangganya
    kecil = max(4, int(200 / (s * s)))
    try:
        K = features.sieve(kls, kecil, mask=ok, connectivity=4)
    except ValueError:
        K = kls
    G = {}
    for g, v in features.shapes(K, mask=ok, transform=tf):
        G.setdefault(int(v), []).append(shape(g))
    pol = [(i, unary_union(v).simplify(s * .6)) for i, v in sorted(G.items())]
    return {"sel_m": s, "luas_m2": L(ok), "efektif_m2": L(baik), "nilai_rata": float(total[baik].mean()) if baik.any() else None, "kelas": kelas, "kriteria": rinci, "larangan": lr,
            "poligon": pol, "nilai": np.where(baik, total, np.nan), "transform": tf, "ok": ok}


def _kotak(sh, tf):
    p = [tf * q for q in ((0, 0), (sh[1], 0), (sh[1], sh[0]), (0, sh[0]))]
    return p + [p[0]]
