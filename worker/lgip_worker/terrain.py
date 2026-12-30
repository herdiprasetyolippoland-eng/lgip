"""Terrain Intelligence — TIN, DTM, kontur, lereng, aspek, hillshade, klasifikasi,
anomali, kesesuaian lahan, statistik elevasi.

Prinsip agar hasil sebanding dengan Civil 3D:
* Surface = TIN Delaunay terbatas (constrained) dengan breakline; tidak ada
  penghalusan. Elevasi di mana pun = interpolasi linear pada segitiga.
* Kontur ditarik langsung dari segitiga TIN (bukan dari raster).
* Luas, kelas lereng & aspek dihitung eksak per segitiga.
* Raster (DTM, slope, aspect, hillshade) adalah turunan untuk GIS/peta.
"""
from __future__ import annotations

import io
import json
import math
import re

import matplotlib
matplotlib.use("Agg")
import matplotlib.tri as mtri  # noqa: E402
import numpy as np  # noqa: E402
import rasterio  # noqa: E402
import pythoncdt as cdt  # noqa: E402  (CDT, MPL-2.0; pengganti Shewchuk Triangle yang tidak bebas untuk produk komersial)
from matplotlib import colormaps  # noqa: E402
from PIL import Image  # noqa: E402
from rasterio.transform import from_origin  # noqa: E402
from rasterio.warp import Resampling, calculate_default_transform, reproject, transform_bounds  # noqa: E402
from scipy import ndimage  # noqa: E402
import shapely  # noqa: E402
from shapely import contains_xy  # noqa: E402
from shapely.geometry import Polygon  # noqa: E402

SLOPE_CLASSES = [(0, 2, "Datar (0–2%)"), (2, 8, "Landai (2–8%)"), (8, 15, "Agak curam (8–15%)"),
                 (15, 25, "Curam (15–25%)"), (25, 40, "Sangat curam (25–40%)"), (40, 1e9, "Terjal (>40%)")]
ASPECT_NAMES = ["Utara", "Timur Laut", "Timur", "Tenggara", "Selatan", "Barat Daya", "Barat", "Barat Laut"]


# ---------------------------------------------------------------------------
# Delaunay terbatas
# ---------------------------------------------------------------------------
DESIMAL = 4        # angka di belakang titik untuk koordinat simpul, sama dengan penulis LandXML (0,1 mm)


def pecah_breakline(v: np.ndarray, seg: np.ndarray, tol: float = 1.5e-4, rapat: float = 0.001):
    """Menyiapkan breakline agar tidak ada yang bersilangan, sama dengan `pecah` di mesin terrain HP
    (field/www/tin.js): breakline yang melewati titik lain dipecah di titik itu, dan dua breakline yang
    bersilangan dipecah di titik potongnya. Tinggi titik potong diambil dari breakline yang lebih dulu
    ada di daftar. Titik potong yang jatuh pada titik yang sudah ada (≤ `rapat`) memakai titik itu.
    v: n×3 dalam koordinat lokal. Mengembalikan (v baru, seg baru, jumlah titik potong baru,
    jumlah persilangan yang tingginya berbeda > 5 cm)."""
    seg = np.asarray(seg, int).reshape(-1, 2)
    if not len(seg):
        return v, seg, 0, 0
    m, n0 = len(seg), len(v)
    A, B = v[seg[:, 0]], v[seg[:, 1]]
    d = B[:, :2] - A[:, :2]
    L2 = (d ** 2).sum(1)
    L = np.sqrt(L2)
    garis = shapely.linestrings(np.stack([A[:, :2], B[:, :2]], axis=1))
    potong = [[] for _ in range(m)]                       # per segmen: (t, indeks simpul)
    # 1. titik lain yang tepat berada pada segmen
    q, i = shapely.STRtree(shapely.points(v[:, :2])).query(garis, predicate="dwithin", distance=tol)
    if len(q):
        w = v[i, :2] - A[q, :2]
        t = (w * d[q]).sum(1) / L2[q]
        jarak = np.abs(w[:, 0] * d[q, 1] - w[:, 1] * d[q, 0]) / L[q]
        ok = (i != seg[q, 0]) & (i != seg[q, 1]) & (t > 0) & (t < 1) & (jarak < tol)
        for qq, tt, ii in zip(q[ok].tolist(), t[ok].tolist(), i[ok].tolist()):
            potong[qq].append((tt, ii))
    # 2. segmen yang bersilangan: r lebih dulu daripada q
    q, r = shapely.STRtree(garis).query(garis, predicate="intersects")
    ok = r < q
    q, r = q[ok], r[ok]
    ok = (seg[q, 0] != seg[r, 0]) & (seg[q, 0] != seg[r, 1]) & (seg[q, 1] != seg[r, 0]) & (seg[q, 1] != seg[r, 1])
    q, r = q[ok], r[ok]
    baru, beda, tambah = 0, 0, []
    if len(q):
        urut = np.lexsort((r, q))
        q, r = q[urut], r[urut]
        u, w_ = d[q], d[r]
        den = u[:, 0] * w_[:, 1] - u[:, 1] * w_[:, 0]
        ea = A[r, :2] - A[q, :2]
        with np.errstate(divide="ignore", invalid="ignore"):
            t = (ea[:, 0] * w_[:, 1] - ea[:, 1] * w_[:, 0]) / den
            k = (ea[:, 0] * u[:, 1] - ea[:, 1] * u[:, 0]) / den
        ok = (den != 0) & (t > 1e-9) & (t < 1 - 1e-9) & (k > 1e-9) & (k < 1 - 1e-9)
        q, r, t, k = q[ok], r[ok], t[ok], k[ok]
        px = A[q, 0] + t * d[q, 0]
        py = A[q, 1] + t * d[q, 1]
        z1 = A[q, 2] + t * (B[q, 2] - A[q, 2])
        z2 = A[r, 2] + k * (B[r, 2] - A[r, 2])
        kunci = {(a, b): idx for idx, (a, b) in enumerate(np.round(v[:, :2] / rapat).astype(np.int64).tolist())}
        for qq, rr, tt, kk, x, y, za, zb in zip(q.tolist(), r.tolist(), t.tolist(), k.tolist(), px.tolist(), py.tolist(), z1.tolist(), z2.tolist()):
            key = (round(x / rapat), round(y / rapat))
            idx = kunci.get(key)
            if idx is None:                               # simpul yang jaraknya ≤ `rapat` bisa berada di kotak pembulatan sebelahnya
                for kx in (-1, 0, 1):
                    for ky in (-1, 0, 1):
                        c = kunci.get((key[0] + kx, key[1] + ky))
                        if idx is None and c is not None:
                            cx, cy = v[c, :2] if c < n0 else tambah[c - n0][:2]
                            if (cx - x) ** 2 + (cy - y) ** 2 <= rapat ** 2:
                                idx = c
            if idx is None:
                idx = n0 + len(tambah)
                kunci[key] = idx
                tambah.append((round(x, DESIMAL), round(y, DESIMAL), zb))
                baru += 1
            if abs(za - zb) > 0.05:
                beda += 1
            if idx not in (seg[qq, 0], seg[qq, 1]):
                potong[qq].append((tt, idx))
            if idx not in (seg[rr, 0], seg[rr, 1]):
                potong[rr].append((kk, idx))
    if tambah:
        v = np.vstack([v, np.array(tambah, float)])
    out, sudah = [], set()
    for (a, b), pt in zip(seg.tolist(), potong):
        p = a
        for _, ii in sorted(pt):
            if ii != p:
                e = (p, ii) if p < ii else (ii, p)
                if e not in sudah:
                    sudah.add(e)
                    out.append((p, ii))
            p = ii
        if p != b:
            e = (p, b) if p < b else (b, p)
            if e not in sudah:
                sudah.add(e)
                out.append((p, b))
    return v, np.array(out, int).reshape(-1, 2), baru, beda


def delaunay_terbatas(v: np.ndarray, seg: np.ndarray, info: dict | None = None):
    """Triangulasi Delaunay terbatas atas titik v (n×3: E, N, Z) dengan sisi wajib seg (m×2 indeks).

    Memakai CDT (github.com/artem-ogre/CDT, MPL-2.0) lewat pythoncdt; hasilnya menutup convex hull.
    Breakline lebih dulu disiapkan `pecah_breakline`, sehingga hasilnya sama dengan mesin terrain HP.
    Mengembalikan (V, F): simpul k×3 (k ≥ n, n simpul pertama = v) dan segitiga j×3.
    """
    v = np.asarray(v, float)
    seg = np.asarray(seg, int).reshape(-1, 2)
    n = len(v)
    asal = np.floor(v[0, :2]) if n else np.zeros(2)
    lok = v.copy()
    lok[:, :2] -= asal                                    # koordinat lokal: hitungan lebih teliti daripada di angka UTM
    if n < 3 or np.linalg.matrix_rank(lok[:, :2] - lok[0, :2], tol=1e-9) < 2:
        raise ValueError("Semua titik berada pada satu garis, jadi surface belum bisa dibentuk")
    lok, seg2, baru, beda = pecah_breakline(lok, seg)
    for _ in range(4):                                    # titik potong yang dibulatkan bisa menggeser garis sepersepuluh mm: ulangi sampai tidak ada yang bersilangan
        lok, seg3, b2, _b = pecah_breakline(lok, seg2)
        tetap = b2 == 0 and len(seg3) == len(seg2)
        seg2 = seg3
        if tetap:
            break
    gagal = 0
    while True:
        t = cdt.Triangulation(cdt.VertexInsertionOrder.AUTO, cdt.IntersectingConstraintEdges.TRY_RESOLVE, 0.0)
        t.insert_vertices(np.ascontiguousarray(lok[:, :2], dtype=np.float64))
        try:
            if len(seg2):
                t.insert_edges(np.ascontiguousarray(seg2, dtype=np.uint32))
            break
        except RuntimeError as e:                         # breakline yang tidak bisa dipasang dilewati, seperti di HP
            m = re.search(r"edges \((\d+), (\d+)\) and \((\d+), (\d+)\)", str(e))
            if not m or gagal >= 50:
                raise ValueError("Breakline tidak bisa dipasang ke surface. Periksa breakline yang bertumpuk atau bersilangan sangat rapat.") from e
            a, b = sorted((int(m.group(1)), int(m.group(2))))
            buang = (np.minimum(seg2[:, 0], seg2[:, 1]) == a) & (np.maximum(seg2[:, 0], seg2[:, 1]) == b)
            if not buang.any():
                raise ValueError("Breakline tidak bisa dipasang ke surface. Periksa breakline yang bertumpuk atau bersilangan sangat rapat.") from e
            seg2 = seg2[~buang]
            gagal += 1
    t.erase_super_triangle()
    va = t.vertices_array()
    F = np.array(t.triangles_array()["vertices"], dtype=int).reshape(-1, 3)
    if not len(F):
        raise ValueError("Surface belum bisa dibentuk dari titik yang ada")
    if len(va) < len(lok) or not (np.array_equal(va["x"][:len(lok)], lok[:, 0]) and np.array_equal(va["y"][:len(lok)], lok[:, 1])):
        raise RuntimeError("Urutan simpul hasil triangulasi berubah")
    V = np.empty((len(va), 3))
    V[:, 0], V[:, 1] = np.round(va["x"] + asal[0], DESIMAL), np.round(va["y"] + asal[1], DESIMAL)
    V[:len(lok), 2] = lok[:, 2]
    V[:n, :2] = v[:, :2]                                  # titik masukan dikembalikan persis
    if len(V) > len(lok):                                 # titik potong yang masih ditambahkan pustaka: tinggi dari breakline terdekat yang lebih dulu
        A, B = lok[seg[:, 0]], lok[seg[:, 1]]
        d = B[:, :2] - A[:, :2]
        L2 = np.maximum((d ** 2).sum(1), 1e-300)
        for i in range(len(lok), len(V)):
            w = np.array([va["x"][i], va["y"][i]]) - A[:, :2]
            u = np.clip((w * d).sum(1) / L2, 0.0, 1.0)
            jarak = np.linalg.norm(w - u[:, None] * d, axis=1)
            dekat = np.flatnonzero(jarak <= 1e-6)
            k = int(dekat[0]) if len(dekat) else int(jarak.argmin())
            V[i, 2] = A[k, 2] + u[k] * (B[k, 2] - A[k, 2])
    if len(V) > n:
        # titik tambahan yang setelah dibulatkan jatuh di simpul yang sudah ada digabung ke simpul itu
        kunci = {t: i for i, t in reversed(list(enumerate(map(tuple, np.round(V[:, :2] * 10 ** DESIMAL).astype(np.int64).tolist()))))}
        ke = np.arange(len(V))
        for i in range(n, len(V)):
            ke[i] = kunci[tuple(np.round(V[i, :2] * 10 ** DESIMAL).astype(np.int64).tolist())]
        F = ke[F]
        F = F[(F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 2] != F[:, 0])]
    if info is not None:
        info["silang_beda_tinggi"] = int(beda)
        info["breakline_dilewati"] = int(gagal)
        info["_sisi"] = seg2
    return V, F


def _tajamkan_batas(V, F, sisi, boundary):
    """Menyisipkan garis batas ke TIN. Simpul baru hanya di perpotongan batas dengan sisi TIN dan di sudut batas,
    tingginya diambil dari segitiga yang dilewati, jadi bentuk permukaannya tidak berubah."""
    e = np.unique(np.sort(np.vstack([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0)
    garis = shapely.linestrings(np.stack([V[e[:, 0], :2], V[e[:, 1], :2]], axis=1))
    pohon = shapely.STRtree(garis)
    cincin = [r for g in getattr(boundary, "geoms", [boundary]) for r in (g.exterior, *g.interiors)]
    ruas = np.vstack([np.stack([np.asarray(r.coords)[:-1, :2], np.asarray(r.coords)[1:, :2]], axis=1) for r in cincin])
    dalam = mtri.LinearTriInterpolator(mtri.Triangulation(V[:, 0], V[:, 1], F), V[:, 2])
    baru, seg, n = [], [], len(V)
    for a, b in ruas:
        d = b - a
        L2 = float(d @ d)
        if L2 < 1e-6:
            continue
        i = pohon.query(shapely.linestrings([a, b]), predicate="intersects")
        p, q = V[e[i, 0]], V[e[i, 1]]
        w = q[:, :2] - p[:, :2]
        den = d[0] * w[:, 1] - d[1] * w[:, 0]
        ok = np.abs(den) > 1e-9
        p, q, w, den = p[ok], q[ok], w[ok], den[ok]
        ap = p[:, :2] - a
        t = (ap[:, 0] * w[:, 1] - ap[:, 1] * w[:, 0]) / den
        k = np.clip((ap[:, 0] * d[1] - ap[:, 1] * d[0]) / den, 0, 1)
        titik = np.column_stack([a + np.outer(t, d), p[:, 2] + k * (q[:, 2] - p[:, 2]), t])
        ujung = np.array([[*a, 0, 0.0], [*b, 0, 1.0]])
        ujung[:, 2] = np.ma.filled(dalam(ujung[:, 0], ujung[:, 1]).astype(float), np.nan)
        titik = np.vstack([titik, ujung[np.isfinite(ujung[:, 2])]])
        titik = titik[np.argsort(titik[:, 3])]
        if len(titik) < 2:
            continue
        titik = titik[np.r_[True, np.diff(titik[:, 3]) * np.sqrt(L2) > 0.002]]      # lebih rapat dari 2 mm dianggap satu titik
        m = n + sum(map(len, baru))
        baru.append(titik[:, :3])
        seg += [(m + j, m + j + 1) for j in range(len(titik) - 1)]
    if not baru:
        raise ValueError("Batas tidak memotong surface")
    semua = np.vstack([V, *baru])
    semua[:, :2] = np.round(semua[:, :2], DESIMAL)
    _, dulu, balik = np.unique(np.round(semua[:, :2] / 0.001).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    s = balik.ravel()[np.vstack([np.asarray(sisi, int).reshape(-1, 2), np.array(seg, int).reshape(-1, 2)])]
    info = {}
    V2, F2 = delaunay_terbatas(semua[dulu], s[s[:, 0] != s[:, 1]], info)
    if info["breakline_dilewati"]:
        raise ValueError("Batas tidak bisa dipasang")
    mtri.Triangulation(V2[:, 0], V2[:, 1], F2).get_trifinder()      # RuntimeError bila ada segitiga tumpang: pemanggil kembali ke cara lama
    asli = balik.ravel()[np.asarray(sisi, int).reshape(-1, 2)]       # hanya breakline asli yang dilaporkan sebagai garis
    return V2, F2, asli[asli[:, 0] != asli[:, 1]]


# ---------------------------------------------------------------------------
# TIN
# ---------------------------------------------------------------------------
class TIN:
    def __init__(self, xyz: np.ndarray, tris: np.ndarray):
        self.xyz = np.asarray(xyz, float)
        self.tris = np.asarray(tris, int)
        self.dibuang = 0                                  # segitiga cacat yang dibuang (hanya terjadi pada berkas dari luar)
        self.garis = np.empty((0, 2), int)                # sisi breakline, indeks simpul
        try:
            self._pasang()
        except RuntimeError:                              # segitiga terbalik atau tanpa luas: buang, lalu coba sekali lagi
            p = self.xyz[self.tris][:, :, :2]
            a = (p[:, 1, 0] - p[:, 0, 0]) * (p[:, 2, 1] - p[:, 0, 1]) - (p[:, 1, 1] - p[:, 0, 1]) * (p[:, 2, 0] - p[:, 0, 0])
            baik = a * (np.sign(np.median(a)) or 1) > 1e-9
            self.dibuang = int((~baik).sum())
            if self.dibuang > 0.02 * len(baik) or not baik.any():
                raise ValueError(f"Surface cacat: {self.dibuang} dari {len(baik)} segitiga terbalik atau tanpa luas. Bangun ulang surface-nya.") from None
            self.tris = self.tris[baik]
            try:
                self._pasang()
            except RuntimeError as e:
                raise ValueError("Surface memuat segitiga yang saling tumpang. Bangun ulang surface-nya.") from e

    def _pasang(self):
        self._tri = mtri.Triangulation(self.xyz[:, 0], self.xyz[:, 1], self.tris)
        self._interp = mtri.LinearTriInterpolator(self._tri, self.xyz[:, 2])

    # -- konstruksi --
    @classmethod
    def build(cls, xyz: np.ndarray, breaklines: list[np.ndarray] | None = None, boundary: Polygon | None = None,
              max_edge: float | None = None, dedupe_tol: float = 0.001, tepi_sisi: float | None = None, tepi_sudut: float | None = None):
        """Delaunay terbatas (pustaka CDT): breakline menjadi sisi TIN, tanpa titik tambahan kecuali
        di perpotongan breakline. Titik dengan XY sama (≤ 1 mm) diambil yang pertama."""
        info = {}
        pts = [np.asarray(xyz, float)]
        segs = []
        off = len(xyz)
        for line in breaklines or []:
            line = np.asarray(line, float)
            if len(line) < 2:
                continue
            pts.append(line)
            segs += [(off + i, off + i + 1) for i in range(len(line) - 1)]
            off += len(line)
        allp = np.vstack(pts)
        allp[:, :2] = np.round(allp[:, :2], DESIMAL)      # sama dengan ketelitian LandXML: yang disimpan = yang dihitung
        key = np.round(allp[:, :2] / dedupe_tol).astype(np.int64)
        _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
        info["titik_masuk"] = int(len(allp))
        info["titik_duplikat_xy"] = int(len(allp) - len(first))
        beda = np.abs(allp[:, 2] - allp[first][inv.ravel(), 2])
        info["duplikat_beda_tinggi"] = int((beda > 0.05).sum())      # titik kembar yang tingginya berbeda > 5 cm; yang dipakai titik pertama
        v = allp[first]
        s = np.array([(inv[a], inv[b]) for a, b in segs if inv[a] != inv[b]], int).reshape(-1, 2)
        if len(v) < 3:
            raise ValueError("Titik terlalu sedikit untuk membentuk surface")
        V, F = delaunay_terbatas(v, s, info)
        info["titik_steiner"] = int(len(V) - len(v))
        info["batas_tajam"] = False
        if boundary is not None:                          # titik potong batas dengan sisi TIN dijadikan simpul, supaya tepi surface tepat di garis batas
            try:
                V2, F2, S2 = _tajamkan_batas(V, F, info.pop("_sisi"), boundary)
                info["_sisi"], info["batas_tajam"], info["titik_batas"] = S2, True, int(len(V2) - len(V))
                V, F = V2, F2
            except (ValueError, RuntimeError):            # gagal: kembali ke pemangkasan menurut titik berat segitiga
                V, F = delaunay_terbatas(v, s, info)
        # pangkas segitiga di luar batas / sisi terlalu panjang (tepi cembung)
        keep = np.ones(len(F), bool)
        if boundary is not None:
            c = V[F][:, :, :2].mean(axis=1)
            keep &= contains_xy(boundary, c[:, 0], c[:, 1])
        if max_edge:
            e = np.stack([np.linalg.norm(V[F[:, i], :2] - V[F[:, (i + 1) % 3], :2], axis=1) for i in range(3)], 1)
            keep &= e.max(1) <= max_edge
        info["segitiga_dipangkas"] = int((~keep).sum())
        F = F[keep]
        if (tepi_sisi or tepi_sudut) and len(F):
            buang = kupas_tepi(V, F, tepi_sisi, tepi_sudut)
            info["segitiga_tepi_dibuang"] = int(buang.sum())
            F = F[~buang]
        used = np.unique(F)
        remap = -np.ones(len(V), int)
        remap[used] = np.arange(len(used))
        sisi = info.pop("_sisi")
        tin = cls(V[used], remap[F])
        tin.garis = remap[sisi][(remap[sisi] >= 0).all(1)] if len(sisi) else sisi
        tin.info = info
        tin.n_breaklines = len(breaklines or [])
        return tin

    # -- interpolasi --
    def z_at(self, x, y) -> np.ndarray:
        z = self._interp(x, y)
        return np.ma.filled(z.astype(float), np.nan)

    # -- geometri per segitiga --
    def tri_geom(self):
        P = self.xyz[self.tris]
        u, w = P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]
        n = np.cross(u, w)
        n[n[:, 2] < 0] *= -1
        a2 = 0.5 * np.abs(u[:, 0] * w[:, 1] - u[:, 1] * w[:, 0])
        a3 = 0.5 * np.linalg.norm(n, axis=1)
        with np.errstate(divide="ignore", invalid="ignore"):
            gx, gy = -n[:, 0] / n[:, 2], -n[:, 1] / n[:, 2]       # dz/dx, dz/dy
        slope = 100 * np.hypot(gx, gy)
        aspect = (np.degrees(np.arctan2(-gx, -gy)) + 360) % 360  # arah turun, searah jarum jam dari utara
        return a2, a3, slope, aspect, P

    def outline(self) -> list[np.ndarray]:
        """Tepi luar TIN (ring) — untuk extent & boundary LandXML."""
        e = np.sort(np.vstack([self.tris[:, [0, 1]], self.tris[:, [1, 2]], self.tris[:, [2, 0]]]), axis=1)
        u, c = np.unique(e, axis=0, return_counts=True)
        b = u[c == 1]
        adj = {}
        for a, d in b:
            adj.setdefault(a, []).append(d)
            adj.setdefault(d, []).append(a)
        rings, seen = [], set()
        for start in adj:
            if start in seen:
                continue
            ring, prev, cur = [start], None, start
            seen.add(start)
            while True:
                nxt = [n for n in adj[cur] if n != prev and (n not in seen or n == start)]
                if not nxt or nxt[0] == start:
                    break
                prev, cur = cur, nxt[0]
                ring.append(cur)
                seen.add(cur)
            if len(ring) >= 3:
                rings.append(self.xyz[ring + [ring[0]]])
        rings.sort(key=lambda r: -abs(_ring_area(r)))
        return rings


def _ring_area(r):
    x, y = r[:, 0], r[:, 1]
    return 0.5 * np.sum(x[:-1] * y[1:] - x[1:] * y[:-1])


# ---------------------------------------------------------------------------
# Raster
# ---------------------------------------------------------------------------
def kupas_tepi(V: np.ndarray, F: np.ndarray, sisi_maks: float | None = None, sudut_maks: float | None = None) -> np.ndarray:
    """Segitiga tepi yang dibuang, dikupas dari luar ke dalam (v3.8.0). Sudut di depan sisi tepi diperiksa dulu, lalu sisi terpanjang.
    Celah di tengah lahan tidak pernah berlubang karena hanya tepi luar yang dikupas. Aturan yang sama ada di web/vt_mesin.js."""
    buang = np.zeros(len(F), bool)
    P = V[:, :2]
    d = [np.linalg.norm(P[F[:, k]] - P[F[:, (k + 1) % 3]], axis=1) for k in range(3)]        # sisi k = simpul k ke k+1
    maks = np.max(d, axis=0)
    tetangga: dict = {}
    for i, t in enumerate(F.tolist()):
        for k in range(3):
            tetangga.setdefault((min(t[k], t[(k + 1) % 3]), max(t[k], t[(k + 1) % 3])), []).append(i)
    jumlah = {q: len(s) for q, s in tetangga.items()}
    FL = F.tolist()
    kunci = lambda i, k: (min(FL[i][k], FL[i][(k + 1) % 3]), max(FL[i][k], FL[i][(k + 1) % 3]))
    for sudut in (True, False):
        if not (sudut_maks if sudut else sisi_maks):
            continue
        T_ = [i for q, s in tetangga.items() if jumlah[q] == 1 for i in s if not buang[i]]
        while T_:
            i = T_.pop()
            if buang[i]:
                continue
            for k in range(3):
                if jumlah[kunci(i, k)] != 1:
                    continue
                if sudut:
                    t, p, r = d[k][i], d[(k + 1) % 3][i], d[(k + 2) % 3][i]
                    if math.degrees(math.acos(max(-1.0, min(1.0, (p * p + r * r - t * t) / (2 * p * r or 1e-12))))) > sudut_maks:
                        break
                elif maks[i] > sisi_maks:
                    break
            else:
                continue
            buang[i] = True
            for k in range(3):
                q = kunci(i, k)
                jumlah[q] -= 1
                T_ += [j for j in tetangga[q] if not buang[j]]
    return buang


def auto_cell(tin: TIN) -> float:
    a2 = tin.tri_geom()[0].sum()
    s = math.sqrt(a2 / max(len(tin.xyz), 1)) / 2
    for c in (0.25, 0.5, 1.0, 2.0, 5.0, 10.0):
        if s <= c:
            return c
    return 10.0


def grid_from_tin(tin: TIN, cell: float, max_cells: int = 9_000_000):
    x0, y0 = np.floor(tin.xyz[:, :2].min(0) / cell) * cell
    x1, y1 = np.ceil(tin.xyz[:, :2].max(0) / cell) * cell
    nx, ny = int(round((x1 - x0) / cell)), int(round((y1 - y0) / cell))
    while nx * ny > max_cells:
        cell *= 2
        nx, ny = int(math.ceil((x1 - x0) / cell)), int(math.ceil((y1 - y0) / cell))
    xs = x0 + (np.arange(nx) + 0.5) * cell
    ys = y1 - (np.arange(ny) + 0.5) * cell            # baris 0 = utara
    Z = np.full((ny, nx), np.nan)
    step = max(1, 2_000_000 // nx)
    for r in range(0, ny, step):
        X, Y = np.meshgrid(xs, ys[r:r + step])
        Z[r:r + step] = tin.z_at(X, Y)
    return Z, from_origin(x0, y1, cell, cell), cell


def horn(Z: np.ndarray, cell: float):
    """Lereng (%), aspek (° searah jarum jam dari utara, arah turun) — metode Horn 3x3."""
    p = np.pad(Z, 1, constant_values=np.nan)
    a, b, c = p[:-2, :-2], p[:-2, 1:-1], p[:-2, 2:]
    d, f = p[1:-1, :-2], p[1:-1, 2:]
    g, h, i = p[2:, :-2], p[2:, 1:-1], p[2:, 2:]
    dzdx = ((c + 2 * f + i) - (a + 2 * d + g)) / (8 * cell)
    dzdy = ((a + 2 * b + c) - (g + 2 * h + i)) / (8 * cell)   # positif = naik ke utara
    slope = 100 * np.hypot(dzdx, dzdy)
    aspect = (np.degrees(np.arctan2(-dzdx, -dzdy)) + 360) % 360
    flat = np.hypot(dzdx, dzdy) < 1e-9
    aspect[flat] = np.nan
    return slope, aspect


def hillshade(slope_pct, aspect_deg, az=315.0, alt=45.0):
    s = np.arctan(slope_pct / 100)
    a = np.radians(np.nan_to_num(aspect_deg, nan=0.0))
    zen = np.radians(90 - alt)
    hs = np.cos(zen) * np.cos(s) + np.sin(zen) * np.sin(s) * np.cos(np.radians(az) - a)
    return np.clip(hs, 0, 1)


def tpi_landform(Z, cell, radius_m=25.0):
    """Klasifikasi bentuk lahan dari Topographic Position Index (Weiss 2001, disederhanakan)."""
    r = max(1, int(round(radius_m / cell)))
    m = np.isfinite(Z)
    z0 = np.where(m, Z, 0.0)
    k = np.ones((2 * r + 1, 2 * r + 1))
    s = ndimage.convolve(z0, k, mode="constant")
    n = ndimage.convolve(m.astype(float), k, mode="constant")
    with np.errstate(invalid="ignore", divide="ignore"):
        tpi = Z - s / n
    # sel di tepi data (jendela tetangga < 95 % terisi) tidak dinilai TPI-nya → diklasifikasi dari lereng saja
    tpi[(n / k.size) < 0.95] = 0.0
    tpi[~m] = np.nan
    sd = np.nanstd(tpi) or 1.0
    return tpi, sd


def landform_classes(tpi, sd, slope):
    cls = np.full(tpi.shape, 0, np.uint8)  # 0 nodata
    v = np.isfinite(tpi)
    cls[v & (tpi <= -sd)] = 1                                     # lembah / cekungan
    cls[v & (tpi > -sd) & (tpi <= -0.5 * sd)] = 2                  # lereng bawah
    cls[v & (np.abs(tpi) < 0.5 * sd) & (slope <= 5)] = 3           # datar
    cls[v & (np.abs(tpi) < 0.5 * sd) & (slope > 5)] = 4            # lereng tengah
    cls[v & (tpi >= 0.5 * sd) & (tpi < sd)] = 5                    # lereng atas
    cls[v & (tpi >= sd)] = 6                                       # punggungan
    return cls


LANDFORM_NAMES = {1: "Lembah / cekungan", 2: "Lereng bawah", 3: "Datar", 4: "Lereng tengah", 5: "Lereng atas", 6: "Punggungan"}
SUIT_NAMES = {1: "S1 Sangat sesuai", 2: "S2 Sesuai", 3: "S3 Bersyarat", 4: "N Tidak sesuai"}


def suitability(Z, slope, landform, p: dict):
    """Kesesuaian lahan pengembangan kawasan (aturan transparan, parameter dapat diubah):
    S1 lereng ≤ s1 & tidak rawan genangan; S2 ≤ s2; S3 ≤ s3 atau lembah; N > s3 atau di bawah elevasi banjir."""
    s1, s2, s3 = p.get("s1_max_slope", 8), p.get("s2_max_slope", 15), p.get("s3_max_slope", 25)
    flood = p.get("flood_elevation")
    c = np.zeros(Z.shape, np.uint8)
    v = np.isfinite(Z) & np.isfinite(slope)
    c[v] = 4
    c[v & (slope <= s3)] = 3
    c[v & (slope <= s2)] = 2
    c[v & (slope <= s1)] = 1
    c[v & (landform == 1) & (c < 3)] = 3
    if flood is not None:
        c[v & (Z < float(flood))] = 4
    return c


# ---------------------------------------------------------------------------
# Kontur dari TIN
# ---------------------------------------------------------------------------
def contours(tin: TIN, minor: float, major: float):
    z = tin.xyz[:, 2]
    lo, hi = math.floor(z.min() / minor) * minor, math.ceil(z.max() / minor) * minor
    levels = np.round(np.arange(lo, hi + minor / 2, minor), 6)
    levels = levels[(levels > z.min()) & (levels < z.max())]
    if not len(levels):
        return []
    import matplotlib.pyplot as plt
    fig = plt.figure()
    cs = plt.tricontour(tin._tri, z, levels=levels)
    from shapely.geometry import LineString, MultiLineString
    from shapely.ops import linemerge
    out = []
    for lv, segs in zip(cs.levels, cs.allsegs):
        is_major = abs((lv / major) - round(lv / major)) < 1e-6
        parts = [LineString(np.round(sg, 6)) for sg in segs if len(sg) >= 2 and np.ptp(sg, axis=0).max() > 0]
        if not parts:
            continue
        merged = linemerge(MultiLineString(parts))           # sambung potongan yang bertemu di simpul TIN
        for ln in getattr(merged, "geoms", [merged]):
            ln = ln.simplify(0)                              # buang simpul kolinear (garis tetap persis)
            if ln.length > 0:
                out.append((float(lv), bool(is_major), np.asarray(ln.coords)))
    plt.close(fig)
    return out


# ---------------------------------------------------------------------------
# Anomali TIN
# ---------------------------------------------------------------------------
LENGKUNG = 4.0     # titik janggal harus menyimpang sekian kali simpangan yang wajar menurut jarak tetangga dan kelengkungan umum surface-nya


def _janggal(tin: TIN):
    """Selisih tinggi tiap simpul terhadap tetangganya, tanpa menuduh lereng dan dinding.
    Titik biasa dibandingkan dengan bidang yang paling cocok melalui tetangganya (yang dekat berbobot lebih besar); karena sisi TIN tidak menyeberangi breakline,
    tetangga itu berada di sisi lereng yang sama. Simpul breakline dibandingkan dengan garisnya sendiri (simpul sebelum dan sesudah).
    Hasil: fungsi hitung(z, simpul) -> (selisih, selisih terbobot), daftar tetangga, dan simpul yang dinilai."""
    n = len(tin.xyz)
    e = np.sort(np.vstack([tin.tris[:, [0, 1]], tin.tris[:, [1, 2]], tin.tris[:, [2, 0]]]), 1)
    e, c = np.unique(e, axis=0, return_counts=True)
    tepi = np.zeros(n, bool)
    tepi[e[c == 1].ravel()] = True
    p, q = np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]]
    urut = np.argsort(p, kind="stable")
    p, q = p[urut], q[urut]
    awal = np.searchsorted(p, np.arange(n + 1))
    xy = tin.xyz[:, :2]
    lg = np.zeros(n, bool)
    if len(tin.garis):
        lg[tin.garis.ravel()] = True
    sblh = {}
    for a, b in tin.garis.tolist():
        sblh.setdefault(a, set()).add(b)
        sblh.setdefault(b, set()).add(a)
    lurus = {}                                            # simpul breakline yang punya tepat dua tetangga segaris (belok < 45 derajat)
    for i, t in sblh.items():
        if len(t) == 2:
            a, b = t
            u, w = xy[i] - xy[a], xy[b] - xy[i]
            la, lb = np.hypot(*u), np.hypot(*w)
            if la > 0 and lb > 0 and (u @ w) / (la * lb) > 0.707:
                lurus[i] = (a, b, la / (la + lb))
    d = xy[q] - xy[p]
    w = 1 / np.maximum((d ** 2).sum(1), 1e-4)             # tetangga dekat lebih menentukan daripada yang jauh
    M = np.zeros((n, 3, 3))
    for a, b, v in ((0, 0, np.ones(len(p))), (0, 1, d[:, 0]), (0, 2, d[:, 1]), (1, 1, d[:, 0] ** 2), (1, 2, d[:, 0] * d[:, 1]), (2, 2, d[:, 1] ** 2)):
        M[:, a, b] = M[:, b, a] = np.bincount(p, v * w, n)
    derajat = np.diff(awal)
    skala = np.sqrt(np.maximum(M[:, [0, 1, 2], [0, 1, 2]], 1e-12))
    nilai = ~tepi & ~lg & (derajat >= 4) & (np.linalg.cond(np.where(np.isfinite(M), M, 0) / skala[:, :, None] / skala[:, None, :]) < 1e6)
    inv = np.zeros_like(M)
    inv[nilai] = np.linalg.inv(M[nilai])
    koef = w * (inv[p, 0, 0] + inv[p, 0, 1] * d[:, 0] + inv[p, 0, 2] * d[:, 1])
    ragam = np.sqrt(1 + np.bincount(p, koef ** 2, n))     # makin timpang letak tetangga, makin longgar penilaiannya
    lengkung = np.bincount(p, np.abs(koef) / w, n)        # besar simpangan yang wajar bila tanahnya melengkung: koefisien kali jarak kuadrat
    for i, (a, b, _w) in lurus.items():
        ragam[i] = 1.0
        lengkung[i] = np.hypot(*(xy[i] - xy[a])) * np.hypot(*(xy[i] - xy[b]))

    def semua(z):
        k = np.stack([np.bincount(p, z[q] * w * v, n) for v in (np.ones(len(p)), d[:, 0], d[:, 1])], 1)
        dev = np.where(nilai, z - np.einsum("ij,ij->i", inv[:, 0, :], k), 0.0)
        for i, (a, b, u) in lurus.items():
            dev[i] = z[i] - (z[a] * (1 - u) + z[b] * u)
        return dev

    def satu(z, i):
        if i in lurus:
            a, b, u = lurus[i]
            return z[i] - (z[a] * (1 - u) + z[b] * u)
        if not nilai[i]:
            return 0.0
        s_ = slice(awal[i], awal[i + 1])
        zq = z[q[s_]] * w[s_]
        return z[i] - inv[i, 0] @ np.array([zq.sum(), (zq * d[s_, 0]).sum(), (zq * d[s_, 1]).sum()])

    terkait = lambda i: set(q[awal[i]:awal[i + 1]].tolist()) | sblh.get(i, set())
    return semua, satu, terkait, ragam, lengkung, nilai | np.isin(np.arange(n), list(lurus)), lg


def anomalies(tin: TIN, names: list[str] | None, k: float = 4.0, min_abs: float = 0.3, steep_pct: float = 100.0):
    """Titik janggal ditandai satu per satu dari yang paling menyimpang; sesudah satu ditandai, tetangganya dinilai ulang
    tanpa titik itu, sehingga satu titik salah tidak menyeret tetangganya."""
    out = []
    z = tin.xyz[:, 2].copy()
    semua, satu, terkait, ragam, lengkung, dinilai, lg = _janggal(tin)
    dev = semua(z)
    mad = (1.4826 * np.median(np.abs(dev[dinilai] - np.median(dev[dinilai]))) if dinilai.any() else 0.0) or 0.01
    thr = max(k * mad, min_abs)
    # kelengkungan tanah yang umum di surface ini; simpangan sampai LENGKUNG kali itu dianggap bentuk tanah
    for g in (dinilai & ~lg, dinilai & lg):
        if g.any():
            ragam = np.where(g, np.maximum(ragam, LENGKUNG * np.median(np.abs(dev[g]) / np.maximum(lengkung[g], 1e-9)) * lengkung / thr), ragam)
    bobot = np.where(dinilai, np.abs(dev) / ragam, 0.0)
    for _ in range(5000):
        i = int(bobot.argmax())
        if bobot[i] <= thr:
            break
        dv = float(satu(z, i))
        out.append({"kind": "spike_vertex", "severity": "warning", "x": tin.xyz[i, 0], "y": tin.xyz[i, 1], "z": tin.xyz[i, 2],
                    "value": dv, "point_no": names[i] if names and i < len(names) else None,
                    "message": f"{'Titik breakline' if lg[i] else 'Titik'} {'naik' if dv > 0 else 'turun'} {abs(dv):.2f} m dari {'garisnya' if lg[i] else 'permukaan di sekitarnya'} (ambang {thr:.2f} m)"})
        z[i] -= dv
        bobot[i] = 0.0
        dinilai[i] = False
        for j in terkait(i):
            if dinilai[j]:
                bobot[j] = abs(satu(z, j)) / ragam[j]
    a2, a3, slope, asp, P = tin.tri_geom()
    # segitiga yang menyentuh tepi luar TIN (sliver di batas) bukan indikasi kesalahan data → dilewati
    e_all = np.sort(np.stack([tin.tris[:, [0, 1]], tin.tris[:, [1, 2]], tin.tris[:, [2, 0]]], 1), axis=2)
    _, inv, cnt = np.unique(e_all.reshape(-1, 2), axis=0, return_inverse=True, return_counts=True)
    on_hull = (cnt[inv.ravel()] == 1).reshape(-1, 3).any(1)
    antar_garis = lg[tin.tris].all(1)                     # lereng, dinding, dan tebing yang dibatasi breakline memang curam
    for j in np.where((slope > steep_pct) & ~on_hull & ~antar_garis)[0]:
        c = P[j].mean(0)
        out.append({"kind": "steep_triangle", "severity": "info", "x": c[0], "y": c[1], "z": c[2], "value": float(slope[j]),
                    "point_no": None, "message": f"Segitiga lereng {slope[j]:.0f}% (> {steep_pct:.0f}%) dan tidak dibatasi breakline — cek breakline / titik salah"})
    return out, float(thr)


# ---------------------------------------------------------------------------
# Statistik
# ---------------------------------------------------------------------------
def statistics(tin: TIN, Z: np.ndarray, cell: float):
    a2, a3, slope, aspect, _ = tin.tri_geom()
    A = a2.sum()
    zc = Z[np.isfinite(Z)]
    st = {
        "luas_2d_m2": float(A), "luas_3d_m2": float(a3.sum()),
        "rasio_3d_2d": float(a3.sum() / A) if A else None,
        "z_min": float(tin.xyz[:, 2].min()), "z_max": float(tin.xyz[:, 2].max()),
        "relief_m": float(np.ptp(tin.xyz[:, 2])),
        "z_rata": float(zc.mean()), "z_std": float(zc.std()),
        "persentil": {f"p{q}": float(np.percentile(zc, q)) for q in (5, 25, 50, 75, 95)},
        "lereng_rata_pct": float(np.average(slope, weights=a2)),
        "kelas_lereng": [], "kelas_aspek": [], "hipsometri": [],
    }
    for lo, hi, nm in SLOPE_CLASSES:
        m = (slope >= lo) & (slope < hi)
        st["kelas_lereng"].append({"kelas": nm, "luas_m2": float(a2[m].sum()), "persen": float(100 * a2[m].sum() / A)})
    flat = slope < 2
    st["kelas_aspek"].append({"kelas": "Datar (<2%)", "luas_m2": float(a2[flat].sum()), "persen": float(100 * a2[flat].sum() / A)})
    sec = ((aspect + 22.5) // 45).astype(int) % 8
    for i, nm in enumerate(ASPECT_NAMES):
        m = (~flat) & (sec == i)
        st["kelas_aspek"].append({"kelas": nm, "luas_m2": float(a2[m].sum()), "persen": float(100 * a2[m].sum() / A)})
    edges = np.linspace(zc.min(), zc.max(), 11)
    h, _ = np.histogram(zc, bins=edges)
    for i in range(10):
        st["hipsometri"].append({"dari": float(edges[i]), "sampai": float(edges[i + 1]), "luas_m2": float(h[i] * cell * cell),
                                 "persen": float(100 * h[i] / len(zc))})
    return st


def class_areas(cls: np.ndarray, names: dict, cell: float):
    n = (cls > 0).sum()
    return [{"kelas": nm, "luas_m2": float((cls == k).sum() * cell * cell), "persen": float(100 * (cls == k).sum() / n) if n else 0}
            for k, nm in names.items()]


# ---------------------------------------------------------------------------
# Keluaran berkas
# ---------------------------------------------------------------------------
def geotiff(arr, transform, epsg, dtype="float32", nodata=-9999.0) -> bytes:
    a = np.where(np.isfinite(arr), arr, nodata).astype(dtype) if dtype.startswith("float") else arr.astype(dtype)
    buf = io.BytesIO()
    with rasterio.MemoryFile() as mf:
        with mf.open(driver="GTiff", height=a.shape[0], width=a.shape[1], count=1, dtype=dtype, crs=f"EPSG:{epsg}",
                     transform=transform, nodata=nodata if dtype.startswith("float") else 0, compress="deflate", tiled=True) as ds:
            ds.write(a, 1)
        buf.write(mf.read())
    return buf.getvalue()


def rgba_overlay(rgba: np.ndarray, transform, epsg, max_px: int = 2048):
    """Proyeksikan RGBA (UTM) ke Web Mercator agar pas di peta Leaflet. Return (png_bytes, [[S,W],[N,E]])."""
    h, w = rgba.shape[:2]
    left, top = transform.c, transform.f
    right, bottom = left + w * transform.a, top + h * transform.e
    src_crs, dst_crs = f"EPSG:{epsg}", "EPSG:3857"
    dt, dw, dh = calculate_default_transform(src_crs, dst_crs, w, h, left, bottom, right, top)
    sc = min(1.0, max_px / max(dw, dh))
    dw2, dh2 = max(1, int(dw * sc)), max(1, int(dh * sc))
    dt2 = dt * dt.scale(dw / dw2, dh / dh2)
    out = np.zeros((4, dh2, dw2), np.uint8)
    for b in range(4):
        reproject(rgba[..., b], out[b], src_transform=transform, src_crs=src_crs, dst_transform=dt2, dst_crs=dst_crs,
                  resampling=Resampling.nearest if b == 3 else Resampling.bilinear, src_nodata=None)
    W, S, E, N = transform_bounds(dst_crs, "EPSG:4326", dt2.c, dt2.f + dh2 * dt2.e, dt2.c + dw2 * dt2.a, dt2.f)
    buf = io.BytesIO()
    Image.fromarray(np.moveaxis(out, 0, -1), "RGBA").save(buf, "PNG")
    return buf.getvalue(), [[S, W], [N, E]]


def colorize(values, vmin, vmax, cmap="terrain", shade=None):
    norm = np.clip((values - vmin) / ((vmax - vmin) or 1), 0, 1)
    rgba = (colormaps[cmap](np.nan_to_num(norm)) * 255).astype(np.uint8)
    if shade is not None:
        f = (0.55 + 0.45 * np.nan_to_num(shade))[..., None]
        rgba[..., :3] = np.clip(rgba[..., :3] * f, 0, 255).astype(np.uint8)
    rgba[..., 3] = np.where(np.isfinite(values), 215, 0)
    return rgba


def classed(cls, colors: dict):
    rgba = np.zeros(cls.shape + (4,), np.uint8)
    for k, hexc in colors.items():
        m = cls == k
        rgba[m] = [int(hexc[1:3], 16), int(hexc[3:5], 16), int(hexc[5:7], 16), 200]
    return rgba


SLOPE_COLORS = {1: "#2f9e6b", 2: "#9cc95a", 3: "#f2d24b", 4: "#f2a33a", 5: "#d9682b", 6: "#b3243a"}
LANDFORM_COLORS = {1: "#2b6cb0", 2: "#63a4d8", 3: "#e8e3c8", 4: "#c9a86a", 5: "#a5703c", 6: "#6b3d1f"}
SUIT_COLORS = {1: "#2f9e6b", 2: "#a6c94f", 3: "#f2b632", 4: "#c8404a"}


def slope_class_grid(slope):
    c = np.zeros(slope.shape, np.uint8)
    for k, (lo, hi, _) in enumerate(SLOPE_CLASSES, 1):
        c[(slope >= lo) & (slope < hi)] = k
    return c


def grid3d_json(Z, transform, epsg, max_n=220) -> bytes:
    f = max(1, int(math.ceil(max(Z.shape) / max_n)))
    z = Z[::f, ::f]
    return json.dumps({"nx": z.shape[1], "ny": z.shape[0], "dx": transform.a * f, "dy": -transform.e * f,
                       "x0": transform.c, "y0": transform.f, "epsg": epsg,
                       "zmin": float(np.nanmin(z)), "zmax": float(np.nanmax(z)),
                       "z": [None if not np.isfinite(v) else round(float(v), 2) for v in z.ravel()]}).encode()


# ---------------------------------------------------------------------------
# Volume
# ---------------------------------------------------------------------------
def volume_vs_plane_exact(tin: TIN, h: float):
    """Volume galian/timbunan EKSAK TIN terhadap bidang datar z=h (integrasi linear per segitiga
    setelah dipotong bidang) — identik dengan metode TIN volume Civil 3D untuk desain datar."""
    cut = fill = 0.0
    for tri in tin.xyz[tin.tris]:
        d = tri[:, 2] - h
        for sign in (1, -1):
            poly = _clip(tri, d * sign)
            if len(poly) < 3:
                continue
            for i in range(1, len(poly) - 1):
                p0, p1, p2 = poly[0], poly[i], poly[i + 1]
                a = 0.5 * abs((p1[0] - p0[0]) * (p2[1] - p0[1]) - (p2[0] - p0[0]) * (p1[1] - p0[1]))
                v = a * (p0[3] + p1[3] + p2[3]) / 3
                if sign > 0:
                    cut += v
                else:
                    fill += v
    return cut, fill


def _clip(tri, d):
    """Potong segitiga pada d>=0; kembalikan poligon (x, y, z, d)."""
    pts = [np.array([*tri[i], d[i]]) for i in range(3)]
    out = []
    for i in range(3):
        a, b = pts[i], pts[(i + 1) % 3]
        if a[3] >= 0:
            out.append(a)
        if (a[3] >= 0) != (b[3] >= 0):
            t = a[3] / (a[3] - b[3])
            out.append(a + t * (b - a))
    return out
