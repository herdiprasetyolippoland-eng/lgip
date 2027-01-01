"""Pembaca titik rencana (v3.34.0, diperluas v3.35.0): label E dan N pada gambar Engineering menjadi daftar titik stakeout.

Koordinat diambil dari angka yang tertulis, lalu dicocokkan dengan ujung garis penunjuknya. Simbol sejenis yang tidak berlabel ikut dilaporkan sebagai usulan.
v3.35.1: pada unsur grading, elevasi jalan adalah grading level (subgrade) yang tertulis di gambar grading; elevasi dinding dari typical section adalah estimasi.
v3.35.0: spot elevation centerline jalan (finish dan subgrade), spot elevation sudut blok kavling, laporan stasiun, dan garis boundary dinding perimeter dengan elevasi dari typical section.
"""
from __future__ import annotations

import io
import math
import re
from collections import Counter, defaultdict

import ezdxf

from ezdxf.math import Vec3
from ezdxf.path import make_path
from shapely.geometry import LineString, Point

from .siteplan import _isi, _nama

E_ = re.compile(r"(?<![A-Z0-9])(?:E|X|EASTING|TIMUR)\s*[=:]?\s*\+?(\d{6}(?:[.,]\d+)?)(?!\d)", re.I)
N_ = re.compile(r"(?<![A-Z0-9])(?:N|Y|NORTHING|UTARA)\s*[=:]?\s*\+?(\d{7}(?:[.,]\d+)?)(?!\d)", re.I)
EL = re.compile(r"(?<![A-Z0-9])(TL|RL|GL|FL|TOP|Z|EL(?:EV)?|IL|INV(?:ERT)?)\s*[=:]?\s*([+-]?\d{1,4}(?:[.,]\d+)?)\s*M?(?![\d.])", re.I)
DASAR = ("IL", "INV", "INVERT")


def _bersih(s: str) -> str:
    s = re.sub(r"\\[fF][^;]*;|\\[pHWCQTAS][^;\\]*;|[{}]", "", s)
    return re.sub(r"%<\s*([^<>%]*)\s*>%", r"\1", s).replace("\\P", "\n").replace("\\~", " ")


def _f(x):
    return float(x.replace(",", "."))


def _kode(s: str) -> str:
    s = re.sub(r"\s+", "-", s.strip().upper()); s = re.sub(r"[^A-Z0-9./-]", "", s).replace("/", "-")
    return re.sub(r"-{2,}", "-", s).strip("-.")[:30]


def urai_label(s: str):
    """Satu label: nomor dari baris yang bukan koordinat atau elevasi; elevasi atas dan dasar dipisahkan."""
    a, b = E_.search(s), N_.search(s)
    if not (a and b):
        return None
    z = il = None
    for k, v in EL.findall(s):
        if k.upper() in DASAR:
            il = _f(v) if il is None else il
        elif z is None:
            z = _f(v)
    baris = []
    for x in s.split("\n"):
        y = EL.sub("", N_.sub("", E_.sub("", x))).strip(" \t·,;:=-")
        if y and not re.match(r"^[·•*-]", x.strip()) and not re.search(r"\b(tinggi|height|dia|ø|note|lihat|refer)\b", y, re.I):
            baris.append(y)
    return {"no": _kode(" ".join(baris)), "e": _f(a[1]), "n": _f(b[1]), "z": z, "il": il}


STA = re.compile(r"^\s*(\d+)\+(\d{2,3}(?:\.\d+)?)\s*$")
TINGGI = re.compile(r"^[+±]\s?(\d{1,3}[.,]\d{2,3})\s*M?$", re.I)
LAMA = re.compile(r"(^|[-_ ])eks|exist|(^|[-_ ])EG($|[-_ ])|asli", re.I)


def _meter(x):
    """9,311,973.3298m atau 9311973.3298 menjadi angka; koma hanya pemisah ribuan pada laporan Civil 3D."""
    m = re.match(r"^\s*([+-]?[\d,]*\d(?:\.\d+)?)\s*m?\s*$", x)
    return float(m[1].replace(",", "")) if m else None


def urai_stasiun(s: str, nama: str):
    """Laporan stasiun Civil 3D: tiap baris satu titik as jalan, tepi plot, atau dinding, bernomor nama alignment dan stasiunnya."""
    B = [x.split("\t") for x in s.split("\n")]
    i = next((k for k, b in enumerate(B) if {"station", "northing", "easting"} <= {c.strip().lower() for c in b}), None)
    if i is None:
        return []
    K = [c.strip().lower() for c in B[i]]; ks, kn, ke = (K.index(c) for c in ("station", "northing", "easting")); kz = K.index("elevation") if "elevation" in K else None
    dpn = _kode(re.sub(r"^(JALAN|JL|JLN)\b\.?\s*", "", nama.strip(), flags=re.I)) or "AS"; o = []
    for b in B[i + 1:]:
        if len(b) <= max(ks, kn, ke):
            continue
        m, n, e = STA.match(b[ks]), _meter(b[kn]), _meter(b[ke])
        if not m or n is None or e is None:
            continue
        sta = int(m[1]) * 1000 + float(m[2]); t = f"{int(sta):03d}" + (f"{sta % 1:.2f}"[1:] if sta % 1 >= 0.005 else "")
        o.append({"no": f"{dpn[:22]}-{t}", "e": e, "n": n, "z": _meter(b[kz]) if kz is not None and len(b) > kz else None, "il": None, "sta": round(sta, 3), "label": f"{nama.strip()} STA {b[ks].strip()}"})
    return o[:-1] if len(o) > 2 and math.dist((o[0]["e"], o[0]["n"]), (o[-1]["e"], o[-1]["n"])) < 0.01 else o      # plot tertutup: titik akhir sama dengan titik awal


SGL = re.compile(r"sub.?grade|(^|[-_ ])SGL", re.I)
FLJ = re.compile(r"(^|[-_ ])(RL|FLJ|FRL)($|[-_ ])|finish.?road|road.?level", re.I)
GL_ = re.compile(r"(^|[-_ ])(GL|FGL)($|[-_ ])|plot.?level|grading.?level", re.I)
AS_ = re.compile(r"road.?(cl|center|centre)|(^|[-_ ])(cl|as)[-_ ]?(road|jalan)|center.?line", re.I)
BATAS = re.compile(r"boundary|sell?able|sale?able|salable", re.I)
KOLOM = re.compile(r"^\s*(-?\d+\.\d+)\s+(-?\d+\.\d+)\s+(-?\d+\.\d+)\s*$")


def _singkat(s):
    return (_kode(re.sub(r"^(JALAN|JL|JLN)[. ]+", "", s.strip(), flags=re.I)) or "AS")[:20]


def _pasangan(A, B, maks=8):
    """Tulisan dan simbolnya satu lawan satu. Jaraknya tetap walau diputar mengikuti arah jalan, jadi jarak yang paling sering muncul dipakai sebagai kunci."""
    D = [(math.dist(a, b), i, j) for i, a in enumerate(A) for j, b in enumerate(B) if abs(a[0] - b[0]) <= maks and abs(a[1] - b[1]) <= maks]
    dekat = {}
    for d, i, _ in D:
        dekat[i] = min(d, dekat.get(i, 99))
    if not dekat:
        return {}
    C = Counter(round(d, 1) for d in dekat.values()); k = C.most_common(1)[0][0]; o, pakai = {}, set()
    for _, i, j in sorted((abs(d - k), i, j) for d, i, j in D):
        if _ <= 0.25 and i not in o and j not in pakai:
            o[i] = j; pakai.add(j)
    return o


def spot(tinggi, tanda, unsur):
    """Spot elevation rencana: jalan (finish dan subgrade) dan kavling. Mengembalikan (jalan, kavling, layer yang terpakai, teks tanpa simbol)."""
    jalan, kavling, pakai, lepas = [], [], set(), 0
    sub = [(z, x, y, la) for la, L in tinggi.items() if SGL.search(la) for z, x, y in L]
    for la, L in tinggi.items():
        jl = bool(FLJ.search(la)); kv = bool(GL_.search(la)) and not jl
        if SGL.search(la) or not (jl or kv) or not tanda.get(la) or kv and unsur not in (None, "GRD"):
            continue
        T, P = [(x, y) for _, x, y in L], tanda[la]; q = _pasangan(T, [p[2:] for p in P]); pakai.add(la); lepas += len(L) - len(q)
        r = _pasangan(T, [b[1:3] for b in sub]) if jl else {}
        for i, j in q.items():
            b = sub[r[i]] if i in r else None
            if b:
                pakai.add(b[3])
            (jalan if jl else kavling).append({"e": P[j][0], "n": P[j][1], "z": L[i][0], "il": b[0] if b else None, "layer": la})
    return jalan, kavling, pakai, lepas


def dinding(garis, STAS, SEKSI, sisi):
    """Titik pagar rencana dari sudut garis boundary. Stasiun mengikuti laporan alignment, elevasi dari typical section, di antaranya dihitung lurus."""
    kel = defaultdict(list)
    for t in STAS:
        kel[t["as"]].append(t)
    semua = [(t["e"], t["n"]) for t in STAS]
    R = max(garis, key=lambda g: (sum(g.distance(Point(p)) <= 0.05 for p in semua), g.length), default=None)
    if R is None:
        return None
    V = []
    for p in R.coords[:-1] if R.is_ring else R.coords:
        if not V or math.dist(V[-1], p) > 0.01:
            V.append(p[:2])
    if R.is_ring and len(V) > 1 and math.dist(V[0], V[-1]) <= 0.01:
        V.pop()
    pj, O, tanpa, beda = R.length, [], [], []
    def taruh(e, n, d):
        k = next((o for o in O if math.dist((o["e"], o["n"]), (e, n)) <= 0.03), None)
        if k is None:
            O.append({"e": e, "n": n, **d})
        elif k["z"] is not None and d["z"] is not None and abs(k["z"] - d["z"]) > 0.01:
            beda.append(f"{k['no']} {k['z']:.3f} dan {d['no']} {d['z']:.3f}")
        elif k["z"] is None and d["z"] is not None:
            k.update(z=d["z"], label=d["label"])
    for nama, S in kel.items():
        S = sorted((t for t in S if R.distance(Point(t["e"], t["n"])) <= 0.05), key=lambda t: t["sta"])
        kata = [w for w in re.split(r"[^A-Z]+", nama.upper()) if len(w) > 3]; kunci = next((k for k in SEKSI if k and k in kata), None) or (next(iter(SEKSI)) if len(SEKSI) == 1 and len(kel) == 1 else None)
        Z = SEKSI.get(kunci, {}); kd = _singkat(nama)
        if not Z:
            tanpa.append(nama)
        def elev(st):
            K = sorted(Z); d = next((k for k in K if abs(k - st) <= 0.02), None)
            if d is not None:
                return Z[d][0], f"typical section, tanah asli {Z[d][1]:.3f}"
            a, b = max((k for k in K if k < st), default=None), min((k for k in K if k > st), default=None)
            return (round(Z[a][0] + (Z[b][0] - Z[a][0]) * (st - a) / (b - a), 3), f"antara section {a:.2f} dan {b:.2f}") if a is not None and b is not None else (None, "di luar typical section")
        def nom(st):
            return f"{kd}-{int(st):03d}" + (f"{st % 1:.2f}"[1:] if st % 1 >= 0.005 else "")
        for t in S:
            z, k = elev(t["sta"]); taruh(t["e"], t["n"], {"no": nom(t["sta"]), "z": z, "label": f"{nama} STA {t['sta']:.2f}, {k}", "lembar": t["lembar"]})
        for a, b in zip(S, S[1:]):
            da, db = R.project(Point(a["e"], a["n"])), R.project(Point(b["e"], b["n"])); L = b["sta"] - a["sta"]
            maju = (db - da) % pj if R.is_ring else db - da; arah = 1 if abs(maju - L) <= abs((pj - maju if R.is_ring else -maju) - L) else -1; jauh = (arah * (db - da)) % pj if R.is_ring else abs(db - da)
            if abs(jauh - L) > max(0.5, L * 0.05):
                continue
            for p in V:
                u = arah * (R.project(Point(p)) - da); u = u % pj if R.is_ring else u
                if 0 < u < jauh:
                    st = round(a["sta"] + u / jauh * L, 2); z, k = elev(st); taruh(p[0], p[1], {"no": nom(st), "z": z, "label": f"{nama} STA {st:.2f}, {k}", "lembar": a["lembar"]})
    sisa = [p for p in V if not any(math.dist(p, (o["e"], o["n"])) <= 0.03 for o in O)]
    for i, p in enumerate(sisa, 1):
        O.append({"e": p[0], "n": p[1], "no": f"BATAS-{i:02d}", "z": None, "label": "sudut boundary tanpa stasiun", "lembar": sisi})
    return {"titik": [{**o, "il": None, "layer": "boundary", "cara": "batas"} for o in O], "panjang": round(pj, 2), "sudut": len(V), "tanpa_sta": len(sisa), "tanpa_section": tanpa, "beda": beda}


def baca_titik(berkas: list, unsur: str | None = None) -> dict:
    """berkas: [(nama, isi)] semua DXF pada satu versi. Label yang sama di beberapa lembar digabung."""
    T, S, kosong, geser, elevasi = {}, defaultdict(list), [], [], []
    JL, KV, AS, NM, PL, GR, SEKSI, lepas, GRB = [], [], [], [], [], [], defaultdict(dict), 0, []; sisip = []      # spot jalan, spot kavling, garis as, nama jalan, nama plot, garis boundary, typical section
    pagar = unsur in ("DPT", "PRM")
    for nama, data in berkas:
        if data[:4] == b"AC10" or data[:22].startswith(b"AutoCAD Binary DXF"):
            raise ValueError(f"{nama}: ini DWG atau DXF biner. Di AutoCAD atau Civil 3D pakai SAVEAS, lalu pilih DXF.")
        try:
            doc = ezdxf.read(io.StringIO(data.decode("utf-8", errors="replace").replace("\r\n", "\n").replace("\r", "\n")))
        except Exception:
            try:
                from ezdxf import recover
                doc, _ = recover.read(io.BytesIO(data))
            except Exception as x:
                raise ValueError(f"{nama}: DXF tidak bisa dibaca. Simpan ulang dari AutoCAD atau Civil 3D.") from x
        for b in doc.modelspace().query("INSERT"):
            _simbol(b, S, 0)
        alignment, tinggi, tanda = "", defaultdict(list), defaultdict(list)
        _tanda(doc.modelspace(), tanda)
        kop = " ".join(" ".join(e.plain_text() if e.dxftype() == "MTEXT" else e.dxf.text for e in lay.query("MTEXT TEXT")) for lay in doc.layouts if lay.name != "Model") if pagar else ""
        kop = " ".join(kop.split()); m = re.search(r"\bSISI\s+([A-Z]{4,})", kop, re.I); sisi = m[1].upper() if m else ""; st_, lv = [], []
        for e, la in _isi(doc.modelspace()):
            try:
                k = e.dxftype(); ujung = []
                if k == "MULTILEADER":
                    s = _bersih(e.get_mtext_content()); ujung = [tuple(l.vertices[0])[:2] for q in e.context.leaders for l in q.lines if l.vertices]
                elif k == "MTEXT":
                    s = _bersih(e.plain_text())
                elif k == "TEXT":
                    s = e.dxf.text
                elif k in ("LINE", "LWPOLYLINE", "POLYLINE", "ARC"):
                    n = _nama(la)
                    if AS_.search(n) or pagar and BATAS.search(n):
                        c = [(v.x, v.y) for v in make_path(e).flattening(0.02)]
                        if len(c) > 1 and LineString(c).length > 0.1:
                            (GR if pagar and BATAS.search(n) else AS).append(LineString(c))
                            if GR and nama not in GRB and BATAS.search(n):
                                GRB.append(nama)
                    continue
                else:
                    continue
            except Exception:
                continue
            m = re.search(r"Alignment Name:\s*([^\t\n]+)", s)
            if m:
                alignment = m[1].strip()
            if "northing" in s.lower() and "station" in s.lower():
                for x in urai_stasiun(s, alignment):
                    k2 = (x["no"], round(x["e"], 2), round(x["n"], 2))
                    if k2 in T:
                        T[k2]["lembar"] += [nama] if nama not in T[k2]["lembar"] else []
                    else:
                        T[k2] = {**x, "as": alignment or "AS", "lembar": [nama], "layer": _nama(la), "cara": "stasiun"}
                continue
            t1 = " ".join(s.split())
            if pagar:
                m = re.match(r"^STA\.?\s*(\d+)\+(\d+(?:\.\d+)?)", t1, re.I)
                if m:
                    st_.append((int(m[1]) * 1000 + float(m[2]), e.dxf.insert.x, e.dxf.insert.y)); continue
                m = KOLOM.match(t1)
                if m:
                    lv.append((float(m[1]), float(m[2]), float(m[3]), e.dxf.insert.x, e.dxf.insert.y)); continue
            if re.fullmatch(r"[A-Z]{1,3}(-?\d{1,2}[A-Z]?){0,3}", t1) and re.search(r"plot|road.?name|nama.?jalan|blok.?nam", _nama(la), re.I):
                (PL if re.search("plot|blok", _nama(la), re.I) else NM).append((t1, e.dxf.insert.x, e.dxf.insert.y)); continue
            m = TINGGI.match(" ".join(s.split()))
            if m and k in ("TEXT", "MTEXT"):
                if not LAMA.search(_nama(la)):
                    tinggi[_nama(la)].append((_f(m[1]), e.dxf.insert.x, e.dxf.insert.y))
                continue
            x = urai_label(s)
            if x is None:
                if k == "MULTILEADER" and ujung and s.strip():
                    kosong.append({"no": _kode(" ".join(s.split())), "e": ujung[0][0], "n": ujung[0][1], "lembar": nama, "layer": _nama(la)})
                continue
            jarak = min((math.dist((x["e"], x["n"]), u) for u in ujung), default=None)
            kunci = (x["no"], round(x["e"], 2), round(x["n"], 2))
            sama = next((t for t in T.values() if t["no"] == x["no"] and math.dist((t["e"], t["n"]), (x["e"], x["n"])) <= 0.01), None)
            if sama:
                if nama not in sama["lembar"]:
                    sama["lembar"].append(nama)
                for g in ("z", "il"):
                    if sama[g] is not None and x[g] is not None and abs(sama[g] - x[g]) > 0.001:
                        sama["elevasi_beda"] = True
                    sama[g] = x[g] if sama[g] is None else sama[g]
            else:
                T[kunci] = {**x, "berkas": nama, "lembar": [nama], "layer": _nama(la), "cara": "label", "label": " ".join(s.split())[:160]}
            if jarak is not None and jarak > 0.1:
                geser.append({"no": x["no"], "jarak": round(jarak, 3), "lembar": nama})
        if alignment:      # sudut plot tanpa nomor mengikuti nama alignment pada lembarnya
            A = [t for t in T.values() if not t["no"] and t.get("berkas") == nama]
            for i, t in enumerate(sorted(A, key=lambda t: (-t["n"], t["e"])), 1):
                t["no"] = f"{(_kode(re.sub(r'^(JALAN|JL|JLN)[. ]+', '', alignment, flags=re.I)) or 'AS')[:22]}-S{i:02d}"
        sisip += [p[2:] for la, L in tanda.items() if FLJ.search(la) or GL_.search(la) or SGL.search(la) or LAMA.search(la) for p in L]
        for of, ada, fin, x, y in lv:      # kolom typical section: offset, tanah asli, finish; dipakai offset nol, yaitu garis boundary
            a = min((q for q in st_ if q[1] <= x and q[2] <= y), key=lambda q: math.dist(q[1:], (x, y)), default=None)
            if a and abs(of) < 0.005 and math.dist(a[1:], (x, y)) < 20:
                SEKSI[sisi][round(a[0], 2)] = (fin, ada)
        a, b, terpakai, c = spot(tinggi, tanda, unsur) if not pagar else ([], [], set(), 0); lepas += c
        for asal, tuj in ((a, JL), (b, KV)):
            for t in asal:
                k = next((u for u in tuj if math.dist((u["e"], u["n"]), (t["e"], t["n"])) <= 0.05), None)
                if k is None:
                    tuj.append({**t, "lembar": [nama]})
                else:
                    k["lembar"] += [nama] if nama not in k["lembar"] else []
                    k["elevasi_beda"] = k.get("elevasi_beda") or abs(k["z"] - t["z"]) > 0.001
        for la, L in tinggi.items():      # elevasi rencana tertulis: letaknya pada tanda di layer yang sama, bukan pada teksnya
            if len(L) < 3 or la in terpakai:
                continue
            sisa = [p[:2] for p in tanda.get(la, [])]
            for z, x, y in L:
                d = min(sisa, key=lambda p: math.dist(p, (x, y)), default=None)
                if d and math.dist(d, (x, y)) <= 8:
                    sisa.remove(d)
                else:
                    d = (x, y)
                if 100000 < d[0] < 900000 and not any(u["blok"] == la and math.dist((u["e"], u["n"]), d) < 0.05 for u in elevasi):
                    elevasi.append({"blok": la, "e": round(d[0], 4), "n": round(d[1], 4), "z": z})
    # stasiun dengan elevasi: pada gambar jalan dicocokkan ke spot terdekat supaya jelas finish atau subgrade
    STAS = [t for t in T.values() if t["cara"] == "stasiun"]; arti, tebal = "", None; suara = Counter()
    for t in STAS:
        d = min(JL, key=lambda u: math.dist((u["e"], u["n"]), (t["e"], t["n"])), default=None)
        if t["z"] is not None and d and d["il"] is not None and math.dist((d["e"], d["n"]), (t["e"], t["n"])) <= 5:
            suara["subgrade" if abs(t["z"] - d["il"]) < abs(t["z"] - d["z"]) else "finish"] += 1
    if any(t["z"] is not None for t in STAS):
        arti = suara.most_common(1)[0][0] if suara else "belum pasti"
        D = [u["z"] - u["il"] for u in JL if u["il"] is not None]
        if D and max(D) - min(D) <= 0.015:
            tebal = round(sum(D) / len(D), 3)
        for t in STAS:
            if t["z"] is None:
                continue
            if arti == "subgrade":
                t["z"], t["il"] = None, t["z"]
            if tebal and arti != "belum pasti":
                if t["z"] is None:
                    t["z"] = round(t["il"] + tebal, 3); t["label"] += f", finish dihitung dari subgrade + {tebal:.2f} m"
                else:
                    t["il"] = round(t["z"] - tebal, 3); t["label"] += f", subgrade dihitung dari finish - {tebal:.2f} m"
    for nm in {t["as"] for t in STAS}:
        c = [(t["e"], t["n"]) for t in sorted((t for t in STAS if t["as"] == nm), key=lambda t: t["sta"])]
        if len(c) > 1:
            AS.append(LineString(c))
    for t in list(JL):      # spot yang jatuh di stasiun yang sama cukup satu titik; elevasinya memakai angka yang tertulis
        u = next((u for u in STAS if math.dist((u["e"], u["n"]), (t["e"], t["n"])) <= 0.05), None)
        if u and t["il"] is not None and arti != "belum pasti":
            u.update(z=t["z"], il=t["il"], spot=True, label=u["label"].split(", ")[0] + f", spot elevation finish {t['z']:.3f}, subgrade {t['il']:.3f}"); u["lembar"] += [x for x in t["lembar"] if x not in u["lembar"]]; t["pakai_sta"] = True
    JLS, JL = JL, [t for t in JL if not t.pop("pakai_sta", False)]
    # spot jalan bernomor nama jalannya, spot kavling bernomor nama bloknya
    hitung = Counter()
    for t in sorted(JL, key=lambda t: (t["e"], t["n"])):
        p = (t["e"], t["n"]); a = min(((math.dist((u["e"], u["n"]), p), u["as"]) for u in STAS), default=None); b = min(((math.dist(u[1:], p), u[0]) for u in NM), default=None)
        nm = _singkat(a[1]) if a and a[0] <= 12 else _singkat(b[1]) if b and b[0] <= 40 else _singkat(a[1]) if a and a[0] <= 25 else "JALAN"
        hitung[nm] += 1; t["ke_as"] = round(min((g.distance(Point(p)) for g in AS), default=-1), 3)
        t.update(no=f"{nm}-E{hitung[nm]:02d}", cara="elevasi", label=f"spot elevation centerline, finish {t['z']:.3f}" + (f", subgrade {t['il']:.3f}" if t["il"] is not None else ""))
        T[("spot", t["no"])] = t
    for t in sorted(KV, key=lambda t: (-t["n"], t["e"])):
        b = min(((math.dist(u[1:], (t["e"], t["n"])), u[0]) for u in PL), default=None); nm = _singkat(b[1]) if b and b[0] <= 60 else "GL"
        hitung["#" + nm] += 1; t.update(no=f"{nm}-G{hitung['#' + nm]:02d}", cara="elevasi", label=f"spot elevation kavling {t['z']:.3f}"); T[("spot", t["no"])] = t
    if unsur == "GRD":      # v3.35.1: finish grading hanya dari gambar grading. Jalan memakai grading level (subgrade) yang tertulis, tanpa angka hitungan
        for t in STAS + JL:
            spot_ = t["cara"] == "elevasi" or t.get("spot"); fin = t["z"] if spot_ else None
            gl = t["il"] if spot_ or arti == "subgrade" else t["z"]
            t.update(z=gl, il=None, label=t["label"].split(", ")[0] + (f", grading level jalan {gl:.3f}" if gl is not None else ", grading level tidak tertulis") + (f" (finish jalan {fin:.3f} hanya keterangan)" if fin is not None else ""))
        tebal = None
    W = dinding(GR, STAS, SEKSI, GRB[:1]) if pagar and GR else None
    P = list(T.values())
    if W:      # sudut boundary menggantikan laporan stasiun dan label sudut pada letak yang sama
        P = W["titik"] + [t for t in P if t["cara"] != "stasiun" and not any(math.dist((t["e"], t["n"]), (w["e"], w["n"])) <= 0.03 for w in W["titik"])]
    if not P and not elevasi:      # gambar seperti penangkal petir: nama ditunjuk garis, tanpa angka koordinat
        unik = {}
        for x in kosong:
            unik.setdefault((x["no"], round(x["e"], 1), round(x["n"], 1)), x)
        if not unik or len(unik) > 60:
            raise ValueError("Tidak ada label koordinat (E dan N) yang terbaca. Kirim lembar layout yang memuat koordinat titik.")
        P = [{**x, "z": None, "il": None, "lembar": [x["lembar"]], "cara": "ujung", "label": x["no"]} for x in unik.values()]
    # titik yang sama digambar di dua tempat berdekatan pada lembar berbeda: dipakai satu, yang lain disimpan sebagai pilihan
    urut = {n: i for i, (n, _) in enumerate(berkas)}; Q = []
    for t in sorted(P, key=lambda t: (-len(t["lembar"]), min(urut[x] for x in t["lembar"]))):
        k = next((q for q in Q if t["no"] and q["no"] == t["no"] and math.dist((q["e"], q["n"]), (t["e"], t["n"])) < 2 and not set(q["lembar"]) & set(t["lembar"])), None)
        if k:
            k.setdefault("lain", []).append({"e": round(t["e"], 4), "n": round(t["n"], 4), "z": t["z"], "il": t["il"], "lembar": t["lembar"], "jarak": round(math.dist((k["e"], k["n"]), (t["e"], t["n"])), 3)})
        else:
            Q.append(t)
    P = Q
    # simbol sejenis tanpa label
    usul = []
    for blok, I in S.items():
        if blok.startswith(("Aecc", "_")):
            continue
        unik = []
        for p in I:
            if not any(math.dist(p, q) < 0.05 for q in unik):
                unik.append(p)
        kena = [p for p in unik if any(math.dist(p, (t["e"], t["n"])) <= 0.5 for t in P)]
        if sum(any(math.dist(p, q) < 0.05 for q in sisip) for p in unik) * 2 > len(unik):      # simbol spot elevation sudah dibaca tersendiri
            continue
        if len(kena) >= 2 and len(unik) <= 2000:
            usul += [{"blok": blok, "e": round(p[0], 4), "n": round(p[1], 4)} for p in unik if p not in kena and not any(math.dist(p, (u["e"], u["n"])) < 0.3 for u in usul)]
    nomor = Counter(t["no"] for t in P)
    for i, t in enumerate(sorted((t for t in P if not t["no"]), key=lambda t: (t["e"], t["n"])), 1):
        t["no"] = f"TITIK-{i:02d}"; t["tanpa_nomor"] = True
    hit = Counter()
    for t in sorted(P, key=lambda t: (t["e"], t["n"])):
        if nomor[t["no"]] > 1:
            hit[t["no"]] += 1; t["ganda"] = t["no"]
            t["no"] = f"{t['no']}.{hit[t['ganda']]}"
    for t in P:
        t.pop("berkas", None); t.pop("as", None); t.pop("spot", None)
        t["e"], t["n"] = round(t["e"], 4), round(t["n"], 4)
    kunci = lambda t: [int(x) if x.isdigit() else x for x in re.split(r"(\d+)", t["no"])]
    try:
        P.sort(key=kunci)
    except TypeError:
        P.sort(key=lambda t: t["no"])
    return {"titik": P, "simbol": sorted(usul, key=lambda u: (u["e"], u["n"])) + sorted(elevasi, key=lambda u: (u["blok"], u["e"], u["n"])), "geser": geser[:50], "berkas": [n for n, _ in berkas],
            "ringkas": {"titik": len(P), "elevasi_atas": sum(t["z"] is not None for t in P), "elevasi_dasar": sum(t["il"] is not None for t in P), "simbol": len(usul), "elevasi_rencana": len(elevasi), "stasiun": sum(t["cara"] == "stasiun" for t in P), "jalan": len(JLS), "kavling": len(KV), "subgrade": sum((t["z"] if unsur == "GRD" else t["il"]) is not None for t in JLS), "tebal": tebal, "arti_stasiun": arti, "jauh_as": sorted(t["no"] for t in JL if t["ke_as"] > 0.25), "tanpa_tanda": lepas,
                        "batas": {k: v for k, v in W.items() if k != "titik"} if W else None, "ganda": sorted({t["ganda"] for t in P if t.get("ganda")}), "elevasi_beda": sorted({t["no"] for t in P if t.get("elevasi_beda")}), "dua_letak": sum(bool(t.get("lain")) for t in P), "tanpa_nomor": sum(bool(t.get("tanpa_nomor")) for t in P)}}


def _ujung(b):
    """Titik yang ditunjuk simbol elevasi: ujung bawah segitiga atau pusat lingkaran. Titik sisip blok bisa meleset beberapa desimeter."""
    if b is None or len(b) > 12:
        return None
    c = next((e for e in b if e.dxftype() == "CIRCLE"), None)
    if c is not None:
        return c.dxf.center
    V = []
    for e in b:
        if e.dxftype() == "LWPOLYLINE" and e.closed or e.dxftype() in ("SOLID", "LWPOLYLINE") and 3 <= (4 if e.dxftype() == "SOLID" else len(e)) <= 4:
            V += [Vec3(p) for p in (e.vertices_in_wcs() if e.dxftype() == "LWPOLYLINE" else e.vertices())]
    return min(V, key=lambda v: v.y) if V else None


def _tanda(ruang, O, layer0=None, dalam=0, M=None):
    """Letak semua sisipan blok menurut layernya, termasuk yang berada di dalam xref."""
    for e in ruang:
        if e.dxftype() != "INSERT" or dalam > 3:
            continue
        la = e.dxf.layer; la = layer0 if la == "0" and layer0 else la
        b = e.block(); u = _ujung(b); s = e.ocs().to_wcs(e.dxf.insert)
        p = e.matrix44().transform(u) if u is not None else s; p, s = (M.transform(p), M.transform(s)) if M is not None else (p, s)
        O[_nama(la)].append((p.x, p.y, s.x, s.y))      # letak yang ditunjuk, lalu titik sisip untuk mencocokkan tulisannya
        if b is not None and any(x.dxftype() == "INSERT" for x in b):
            _tanda(b, O, la, dalam + 1, e.matrix44() if M is None else e.matrix44() * M)


def _simbol(e, S, dalam, M=None):
    """Letak simbol kecil (bukan xref) dalam koordinat proyek."""
    b = e.block()
    if b is None or dalam > 3:
        return
    m = e.matrix44() if M is None else e.matrix44() * M
    anak = [x for x in b if x.dxftype() == "INSERT"]
    if len(b) <= 60 and len(anak) < 3:
        p = e.ocs().to_wcs(e.dxf.insert)
        p = M.transform(p) if M is not None else p
        S[_nama(e.dxf.name)].append((p.x, p.y)); return
    for x in anak:
        _simbol(x, S, dalam + 1, m)
