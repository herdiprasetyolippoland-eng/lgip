"""Pembaca titik rencana jaringan (v3.34.0): label E dan N pada gambar Engineering menjadi daftar titik stakeout.

Koordinat diambil dari angka yang tertulis, lalu dicocokkan dengan ujung garis penunjuknya. Simbol sejenis yang tidak berlabel ikut dilaporkan sebagai usulan.
"""
from __future__ import annotations

import io
import math
import re
from collections import Counter, defaultdict

import ezdxf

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


def baca_titik(berkas: list) -> dict:
    """berkas: [(nama, isi)] semua DXF pada satu versi. Label yang sama di beberapa lembar digabung."""
    T, S, kosong, geser = {}, defaultdict(list), [], []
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
        for e, la in _isi(doc.modelspace()):
            try:
                k = e.dxftype(); ujung = []
                if k == "MULTILEADER":
                    s = _bersih(e.get_mtext_content()); ujung = [tuple(l.vertices[0])[:2] for q in e.context.leaders for l in q.lines if l.vertices]
                elif k == "MTEXT":
                    s = _bersih(e.plain_text())
                elif k == "TEXT":
                    s = e.dxf.text
                else:
                    continue
            except Exception:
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
                T[kunci] = {**x, "lembar": [nama], "layer": _nama(la), "cara": "label", "label": " ".join(s.split())[:160]}
            if jarak is not None and jarak > 0.1:
                geser.append({"no": x["no"], "jarak": round(jarak, 3), "lembar": nama})
    P = list(T.values())
    if not P:      # gambar seperti penangkal petir: nama ditunjuk garis, tanpa angka koordinat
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
        unik = []
        for p in I:
            if not any(math.dist(p, q) < 0.05 for q in unik):
                unik.append(p)
        kena = [p for p in unik if any(math.dist(p, (t["e"], t["n"])) <= 0.5 for t in P)]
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
        t["e"], t["n"] = round(t["e"], 4), round(t["n"], 4)
    kunci = lambda t: [int(x) if x.isdigit() else x for x in re.split(r"(\d+)", t["no"])]
    try:
        P.sort(key=kunci)
    except TypeError:
        P.sort(key=lambda t: t["no"])
    return {"titik": P, "simbol": sorted(usul, key=lambda u: (u["e"], u["n"])), "geser": geser[:50], "berkas": [n for n, _ in berkas],
            "ringkas": {"titik": len(P), "elevasi_atas": sum(t["z"] is not None for t in P), "elevasi_dasar": sum(t["il"] is not None for t in P), "simbol": len(usul), "ganda": sorted({t["ganda"] for t in P if t.get("ganda")}), "elevasi_beda": sorted({t["no"] for t in P if t.get("elevasi_beda")}), "dua_letak": sum(bool(t.get("lain")) for t in P), "tanpa_nomor": sum(bool(t.get("tanpa_nomor")) for t in P)}}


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
