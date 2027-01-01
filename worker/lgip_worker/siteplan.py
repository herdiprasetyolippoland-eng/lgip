"""Pembaca siteplan (v3.33.0): mengubah DXF Masterplanning menjadi usulan boundary kavling, jalan, dan fasilitas.

Luas yang tertulis di gambar dipakai sebagai pemeriksa: kavling hanya dianggap pas bila luas garisnya sama dengan luas tertulisnya.
Kavling yang digambar berkelompok tanpa sekat dibagi menurut luas tertulis, dan ditandai supaya diperiksa orang. Yang tidak cocok dilaporkan, bukan ditebak.
"""
from __future__ import annotations

import io
import math
import re
from collections import Counter, defaultdict

import ezdxf
from ezdxf.path import from_hatch, make_path
from shapely import STRtree
from shapely.affinity import rotate
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import polygonize, unary_union

TOL = 0.5            # m2, beda luas garis terhadap luas tertulis
PERAN = ("luas", "nomor", "kavling", "as_jalan", "tepi_jalan", "nama_jalan", "tapak", "hijau")
POLA = {"as_jalan": r"(road|jalan|jln|street).*(cl|center|centre|[-_ ]as)\b|center ?line|[-_ ]cl$", "tepi_jalan": r"row[-_ ]?line|(^|[-_ ])row($|[-_ ])|rumija|damija|blok[-_ ]?line", "hijau": r"hijau|green|(^|[-_ ])rth|taman"}
ANGKA = re.compile(r"^(?:l(?:uas)?\s*[=:]?\s*)?(\d{1,3}(?:[.,]\d{3})*(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)\s*(?:m2|m²)?$", re.I)
NOMOR = re.compile(r"^[A-Z]{0,4}[-./ ]?\d{1,4}[A-Z]?$", re.I)


def _angka(s: str):
    m = ANGKA.match(s.strip())
    if not m:
        return None
    t = m[1]
    if re.search(r"[.,]\d{1,2}$", t):
        t = re.sub(r"[.,](?=\d{3}(\D|$))", "", t[:-3] if t[-3] in ".," else t[:-2]) + "." + re.split(r"[.,]", t)[-1]
    else:
        t = re.sub(r"[.,]", "", t)
    return float(t)


def _nama(la: str) -> str:
    return la.split("$0$")[-1]


def _isi(ent, layer0=None, dalam=0):
    """Isi blok dan xref dikeluarkan satu per satu, sehingga satu objek yang rusak tidak menghilangkan seluruh blok."""
    for e in ent:
        la = e.dxf.layer if e.dxf.hasattr("layer") else "0"
        la = layer0 if la == "0" and layer0 else la
        if e.dxftype() != "INSERT":
            yield e, la
            continue
        b = e.block()
        if b is None or dalam > 4:
            continue
        M = e.matrix44()
        diam = all(abs(x - y) < 1e-12 for x, y in zip(M, (1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)))
        anak = []
        for v in b:
            if v.dxftype() in ("ATTDEF", "DIMENSION", "VIEWPORT", "IMAGE"):
                continue
            try:
                w = v if diam else v.copy()
                if not diam:
                    w.transform(M)
                anak.append(w)
            except Exception:
                continue
        yield from _isi(anak, la, dalam + 1)


def kumpulkan(data: bytes) -> dict:
    if data[:4] == b"AC10" or data[:22].startswith(b"AutoCAD Binary DXF"):
        raise ValueError("Berkas ini DWG atau DXF biner. Di AutoCAD atau Civil 3D pakai SAVEAS, lalu pilih DXF.")
    s = data.decode("utf-8", errors="replace").replace("\r\n", "\n").replace("\r", "\n")
    try:
        doc = ezdxf.read(io.StringIO(s))
    except Exception:
        try:
            from ezdxf import recover
            doc, _ = recover.read(io.BytesIO(data))
        except Exception as x:
            raise ValueError("DXF tidak bisa dibaca. Simpan ulang dari AutoCAD atau Civil 3D sebagai DXF.") from x
    g, h, t = defaultdict(list), defaultdict(list), defaultdict(list)
    bukan = re.compile(r"^(defpoints|aecobjexplode.*)$", re.I)      # layer yang tidak ikut dicetak
    for e, la in _isi(doc.modelspace()):
        k, la = e.dxftype(), _nama(la)
        if bukan.match(la):
            continue
        try:
            if k in ("LWPOLYLINE", "POLYLINE", "LINE", "ARC"):
                P = [(v.x, v.y) for v in make_path(e).flattening(0.02)]
                if len(P) < 2:
                    continue
                if k in ("LWPOLYLINE", "POLYLINE") and len(P) > 3 and math.dist(P[0], P[-1]) < 0.01:
                    P[-1] = P[0]
                g[la].append(LineString(P))
            elif k == "HATCH":
                for p in from_hatch(e):
                    P = [(v.x, v.y) for v in p.flattening(0.02)]
                    if len(P) > 3:
                        h[la].append(Polygon(P))
            elif k in ("TEXT", "MTEXT"):
                x = " ".join((e.plain_text() if k == "MTEXT" else e.dxf.text).split())[:80]
                p = e.dxf.align_point if k == "TEXT" and (e.dxf.halign or e.dxf.valign) and e.dxf.hasattr("align_point") else e.dxf.insert
                if k == "TEXT":
                    p = e.ocs().to_wcs(p)
                if x:
                    t[la].append((x, Point(p[0], p[1])))
        except Exception:
            continue
    if not g:
        raise ValueError("Tidak ada garis yang terbaca di model space.")
    return {"garis": g, "arsir": h, "teks": t}


def _rapi(p):
    p = p if p.is_valid else p.buffer(0)
    return max(p.geoms, key=lambda x: x.area) if p.geom_type == "MultiPolygon" else p


def _licin(g):
    """Membuang leher setebal kurang dari 2 mm yang membuat bidang menyentuh dirinya sendiri."""
    return _rapi(g.buffer(-0.002, join_style=2).buffer(0.002, join_style=2))


def _tertutup(L):
    return [q for q in (_rapi(Polygon(x.coords)) for x in L if x.is_ring and len(x.coords) > 3) if q.geom_type == "Polygon" and q.area > 1]


def _cocok(poli, teks):
    """Untuk tiap teks luas: poligon terkecil yang memuatnya dan luasnya sama dengan yang tertulis."""
    T = STRtree(poli) if poli else None
    o = {}
    for i, (a, p) in enumerate(teks):
        q = [j for j in (T.query(p) if T is not None else []) if poli[j].contains(p) and abs(poli[j].area - a) <= TOL]
        if q:
            o[i] = min(q, key=lambda j: abs(poli[j].area - a))
    return o


def tebak_peran(B: dict) -> dict:
    G, T = B["garis"], B["teks"]
    poli, asal = [], []
    for la, L in G.items():
        for q in _tertutup(L):
            poli.append(q); asal.append(la)
    P = {k: [] for k in PERAN}
    nilai = []
    for la, L in T.items():
        x = [(a, p) for a, p in ((_angka(s), p) for s, p in L) if a and 15 <= a <= 50000]
        if len(x) < 3:
            continue
        c = _cocok(poli, x)
        if len(c) >= 3:
            nilai.append((len(c), la, Counter(asal[j] for j in c.values())))
    if nilai:
        _, la, k = max(nilai, key=lambda v: v[0]); P["luas"] = [la]; P["kavling"] = [n for n, m in k.items() if m >= max(2, 0.05 * sum(k.values()))]
    else:
        P["kavling"] = [la for la in G if re.search(r"kav|persil|(^|[-_ ])lot|plot", la, re.I) and _tertutup(G[la])]
    isi = [q for q, la in zip(poli, asal) if la in P["kavling"]]
    wakil = [q.representative_point() for q in isi]      # batas tapak: garis tertutup yang melingkari beberapa kavling; menutup ujung jalan
    P["tapak"] = sorted({la for q, la in zip(poli, asal) if la not in P["kavling"] and q.area > 300 and len(G[la]) <= 300 and sum(q.contains(w) for w in wakil) >= 3})
    S = STRtree(isi) if isi else None
    k = []
    for la, L in T.items():
        x = [(s, p) for s, p in L if NOMOR.match(s)]
        if la in P["luas"] or len(x) < 3:
            continue
        kena = {j for s, p in x for j in (S.query(p) if S is not None else []) if isi[j].contains(p)}
        if kena:
            k.append((len(kena), len(x), la))
    if k:
        P["nomor"] = [max(k, key=lambda v: (v[0], v[1], -len(v[2])))[2]]
    for n, pola in POLA.items():
        P[n] = [la for la in G if re.search(pola, la, re.I)]
    P["tepi_jalan"] = [la for la in P["tepi_jalan"] if la not in P["as_jalan"]]
    P["nama_jalan"] = [la for la, L in T.items() if any(re.match(r"(jl|jln|jalan)\b", s, re.I) for s, _ in L)]
    return P


def _bagi(g, L):
    """Membagi satu kelompok kavling menurut luas tertulis, dipotong tegak lurus sisi panjang atau pendeknya."""
    if len(L) == 1:
        return [(g, L[0][2])] if g.geom_type == "Polygon" and g.buffer(0.01).contains(L[0][1]) else None
    r = g.minimum_rotated_rectangle
    if r.geom_type != "Polygon":
        return None
    v, c = list(r.exterior.coords), g.centroid
    for i in (0, 1):
        a = math.degrees(math.atan2(v[i + 1][1] - v[i][1], v[i + 1][0] - v[i][0]))
        u = rotate(g, -a, origin=c); Q = sorted(((rotate(p, -a, origin=c).x, n) for n, (_, p, _) in enumerate(L))); x0, y0, x1, y1 = u.bounds; total = sum(x[0] for x in L)
        for lebar, k in sorted(((Q[m + 1][0] - Q[m][0], m) for m in range(len(Q) - 1)), reverse=True)[:3]:
            if lebar < 1.5:
                break
            kiri = [L[n] for _, n in Q[:k + 1]]; kanan = [L[n] for _, n in Q[k + 1:]]; t = u.area * sum(x[0] for x in kiri) / total; lo, hi = x0, x1
            for _ in range(48):
                m = (lo + hi) / 2
                lo, hi = (m, hi) if u.intersection(box(x0 - 1, y0 - 1, m, y1 + 1)).area < t else (lo, m)
            if not Q[k][0] < m < Q[k + 1][0]:
                continue
            p = [_rapi(rotate(u.intersection(b), a, origin=c)) for b in (box(x0 - 1, y0 - 1, m, y1 + 1), box(m, y0 - 1, x1 + 1, y1 + 1))]
            if any(x.geom_type != "Polygon" for x in p):
                continue
            s = _bagi(p[0], kiri)
            q = s and _bagi(p[1], kanan)
            if q:
                return s + q
    return None


def _awalan(nama: str) -> str:
    """Awalan kode kavling dari nama jalan: 'JL. MAWAR 2 @ TAMAN' menjadi TAMAN2."""
    s = re.sub(r"^(jl|jln|jalan)\b\.?\s*", "", nama, flags=re.I).strip()
    dpn, _, blk = s.partition("@"); no = re.findall(r"\b(\d{1,3})\b", dpn); k = re.sub(r"[^A-Z0-9]", "", (blk or re.sub(r"\b\d{1,3}\b", "", dpn)).upper())[:9]
    return (k or "J") + (no[-1] if no else "")


def baca_siteplan(data: bytes, peran: dict | None = None) -> dict:
    B = kumpulkan(data); G, H, T = B["garis"], B["arsir"], B["teks"]
    P = tebak_peran(B)
    for k, v in (peran or {}).items():
        if k in P:
            P[k] = [x for x in v if x in G or x in H or x in T]
    if not P["kavling"]:
        raise ValueError("Layer batas kavling tidak dikenali. Pilih layernya di daftar layer, atau minta gambar dengan garis kavling tertutup.")
    poli = [q for la in P["kavling"] for q in _tertutup(G.get(la, []))]
    luas = [(a, p) for la in P["luas"] for a, p in ((_angka(s), p) for s, p in T.get(la, [])) if a and a >= 15]
    nomor = [(s.upper().replace(" ", ""), p) for la in P["nomor"] for s, p in T.get(la, []) if NOMOR.match(s)]
    K, tanpa = [], []
    if luas:
        c = _cocok(poli, luas); pakai = set()
        for i, j in c.items():
            if j not in pakai:
                pakai.add(j); K.append({"g": poli[j], "tulis": luas[i][0], "p": luas[i][1], "cara": "garis"})
        sisa = [(a, p, i) for i, (a, p) in enumerate(luas) if i not in c]
        milik = unary_union([k["g"] for k in K]) if K else Polygon()
        kel = sorted([q for la, L in H.items() if la not in P["hijau"] for q in map(_rapi, L) if q.area > 15] + poli + [q for la in P["tapak"] for q in _tertutup(G[la])], key=lambda q: q.area)
        for q in kel:
            if not sisa or not any(q.contains(p) for _, p, _ in sisa):
                continue
            d = q.difference(milik).buffer(-0.02, join_style=2).buffer(0.02, join_style=2)   # serpihan tipis di tepi kavling tetangga dibuang
            for b in (d.geoms if hasattr(d, "geoms") else [d]):
                L = [x for x in sisa if b.contains(x[1])]; n = sum(x[0] for x in L)
                if not L or abs(b.area - n) > max(TOL, 0.005 * n):
                    continue
                b = b.buffer(0) if not b.is_valid else b
                for g, i in _bagi(b, L) or []:
                    K.append({"g": g, "tulis": luas[i][0], "p": luas[i][1], "cara": "dibagi" if len(L) > 1 else "garis"}); sisa = [x for x in sisa if x[2] != i]
        tanpa = [{"luas": a, "x": round(p.x, 3), "y": round(p.y, 3)} for a, p, _ in sisa]
    else:
        S = STRtree(poli)
        for s, p in nomor:
            q = [j for j in S.query(p) if poli[j].contains(p)]
            if q and sum(poli[min(q, key=lambda j: poli[j].area)].contains(r) for _, r in nomor) == 1:
                K.append({"g": poli[min(q, key=lambda j: poli[j].area)], "tulis": None, "p": p, "cara": "garis"})
    if not K:
        raise ValueError("Tidak ada kavling yang bisa dipastikan. Periksa layer batas kavling dan layer luasnya.")
    for k in K:
        k["no"] = next((s for s, p in sorted(nomor, key=lambda x: x[1].distance(k["p"])) if k["g"].buffer(0.05).contains(p)), None)
    # jalan: bidang yang dilalui as jalan, dibentuk oleh garis tepi jalan dan tepi kavling
    AS = [x for la in P["as_jalan"] for x in G[la] if x.length > 1]; NM = [(s, p) for la in P["nama_jalan"] for s, p in T[la] if re.match(r"(jl|jln|jalan)\b", s, re.I)]
    J, tutup, lintas = [], unary_union([k["g"] for k in K]), 0.0
    if AS:
        tepi = [x for la in dict.fromkeys(P["tepi_jalan"] + P["tapak"] + P["kavling"]) for x in G.get(la, [])] + [k["g"].exterior for k in K]
        for f in polygonize(unary_union(tepi)):
            n = sum(f.intersection(a).length for a in AS)
            if n > 1 and f.intersection(tutup).area < 0.02 * f.area:
                lintas += n; J.append(_licin(f.difference(tutup)))
    def milik_as(a):
        return min(NM, key=lambda x: x[1].distance(a))[0] if NM else None
    nama_as = [milik_as(a) for a in AS]
    jalan = [{"g": g, "nama": [n for n in dict.fromkeys(nama_as[i] for i, a in enumerate(AS) if a.intersection(g).length > 1) if n]} for g in sorted(J, key=lambda g: -g.area)]
    for k in K:
        k["jalan"] = nama_as[min(range(len(AS)), key=lambda i: AS[i].distance(k["g"]))] if AS else None
    # fasilitas: bidang hijau yang tertutup dan tidak menindih kavling atau jalan
    blok = unary_union([tutup] + [j["g"] for j in jalan]).buffer(0.002); F = []
    for g in sorted([q for la in P["hijau"] for q in _tertutup(G.get(la, [])) + [_rapi(x) for x in H.get(la, [])]], key=lambda q: -q.area):
        d = g.difference(blok)
        for b in (d.geoms if hasattr(d, "geoms") else [d]):
            if b.geom_type == "Polygon" and b.area >= 20:
                b = _licin(b); F.append(b); blok = blok.union(b.buffer(0.002))
    # kode: awalan jalan dan nomor; nomor ganda di jalan yang sama diberi akhiran dan dilaporkan
    hit, ganda, O = Counter(), [], []
    for k in sorted(K, key=lambda k: (k["jalan"] or "", int(re.sub(r"\D", "", k["no"] or "") or 0))):
        d = (_awalan(k["jalan"]) + "-" if k["jalan"] else "KAV-") + re.sub(r"[^A-Z0-9]", "", k["no"] or "") if k["no"] else "TANPA-NO"
        hit[d] += 1
        if hit[d] > 1:
            ganda.append(d)
        O.append({"kode": d + (f".{hit[d]}" if hit[d] > 1 or not k["no"] else ""), "jenis": "kavling", "no": k["no"], "jalan": k["jalan"], "luas": round(k["g"].area, 2), "tulis": k["tulis"], "cara": k["cara"], "g": k["g"]})
    O += [{"kode": f"JLN-{i:02d}", "jenis": "jalan", "nama": ", ".join(j["nama"])[:120] or None, "luas": round(j["g"].area, 2), "cara": "garis", "g": j["g"]} for i, j in enumerate(jalan, 1)]
    O += [{"kode": f"FAS-{i:02d}", "jenis": "fasilitas", "luas": round(g.area, 2), "cara": "garis", "g": g} for i, g in enumerate(F, 1)]
    n = lambda x: sum(1 for o in O if o["jenis"] == x)
    return {"peran": P, "layer": [{"nama": la, "garis": len(G.get(la, [])), "tertutup": len(_tertutup(G.get(la, []))), "arsir": len(H.get(la, [])), "teks": len(T.get(la, [])), "contoh": [s for s, _ in T.get(la, [])[:3]]} for la in sorted(set(G) | set(H) | set(T))],
            "petak": O, "tanpa_batas": tanpa, "ganda": sorted(set(ganda)), "ringkas": {"kavling": n("kavling"), "jalan": n("jalan"), "fasilitas": n("fasilitas"), "label_luas": len(luas), "dibagi": sum(o["cara"] == "dibagi" for o in O), "tanpa_nomor": sum(o["jenis"] == "kavling" and not o["no"] for o in O),
            "luas_kavling": round(sum(o["luas"] for o in O if o["jenis"] == "kavling"), 2), "luas_tulis": round(sum(a for a, _ in luas), 2) if luas else None, "luas_jalan": round(sum(o["luas"] for o in O if o["jenis"] == "jalan"), 2), "as_jalan": round(sum(a.length for a in AS), 1), "as_tercakup": round(lintas, 1)}}
