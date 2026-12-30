"""Uji v1.9.0: mesin terrain dan DXF di HP dibandingkan dengan worker server (sop_surface, TIN.build, contours, anomalies, read_dxf)."""
import os, sys, json, math, random, subprocess, io, re
import numpy as np
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))
from lgip_worker import jobs as J, terrain as T, civil3d as C
from shapely.geometry import Polygon
import ezdxf
H = []
def cek(n, ok, x=''): H.append(bool(ok)); print('OK ' if ok else 'XX ', n, '' if ok else str(x)[:600])
src = open(os.path.join(os.path.dirname(__file__), '../../supabase/16_v050.sql')).read().split('$k$')[1]
DIC = {c[0]: {'s': {'S': 'spot', 'B': 'breakline'}.get(c[3], 'none'), 'l': c[4], 'g': {'T': 'point', 'G': 'line'}.get(c[2], 'polygon')} for c in (l.split('|') for l in src.strip().split('\n') if l and l[0] != '#')}
for _c, _l, _a in re.findall(r"^  \('([a-z]+)', '([A-Z0-9-]+)', (null|'[A-Z0-9-]+')\)", open(os.path.join(os.path.dirname(__file__), '../../supabase/52_v272.sql')).read(), re.M):   # layer induk Standar Drawing v1.1
    if _c in DIC: DIC[_c]['l'] = _l; DIC[_c]['la'] = None if _a == 'null' else _a.strip("'")
R = random.Random(19); E0, N0 = 680123.4, 9300456.7
tanah = lambda x, y: 20 + 2.5*math.sin(x/37) + 1.8*math.cos(y/29) + .01*x
def titik(n, w=200, h=150, saluran=2, silang=False, kode='x', spike=0, grid=False, jalan=True):
    P = []; k = 0
    def t(x, y, z, c, line=None, ctrl=None):
        nonlocal k; k += 1; P.append({'no': str(k), 'e': round(E0+x, 3), 'n': round(N0+y, 3), 'z': round(z, 3), 'code': c, 'line': line, 'ctrl': ctrl, 'desc': c})
    if grid:
        s = int(math.sqrt(n)); [t(i*w/s, j*h/s, tanah(i*w/s, j*h/s), kode) for i in range(s) for j in range(s)]
    else: [t(*(p := (R.uniform(0, w), R.uniform(0, h))), tanah(*p) + R.gauss(0, .02), kode) for _ in range(n)]
    for a in range(saluran):
        x0 = w*(a+1)/(saluran+1)
        for c, dx, dz in (('sa', -1, 0), ('sb', 0, -1.1), ('sa', 1, 0)):
            m = 12; ln = a*2+1+(dx > 0)
            for i in range(m): t(x0+dx+2*math.sin(i), 4+i*(h-8)/(m-1), tanah(x0, i*h/m)+dz, c, ln, 'b' if i == 0 else 'e' if i == m-1 else None)
    if silang:
        for i in range(8): t(3+i*(w-6)/7, h*.5+3*math.sin(i*2), tanah(3+i*w/7, h/2)+.4, 'tj', 9, 'b' if i == 0 else 'e' if i == 7 else None)
    if jalan:
        for i in range(6): t(*(q := (w*.1+w*.06*math.cos(i*math.pi/3), h*.2+w*.06*math.sin(i*math.pi/3))), tanah(*q), 'stp', 1, 'b' if i == 0 else 'c' if i == 5 else None)
        for i in range(4): t(w*.7+[0, 9, 9, 0][i], h*.7+[0, 0, 7, 7][i], tanah(w*.7, h*.7), 'bg', 1, 'c' if i == 3 else 'b' if i == 0 else None)
        t(w*.5, h*.4, 21, 'phn'); t(w*.52, h*.4, 21, 'zzz'); t(w*.53, h*.4, 90, 'xx'); t(w*.54, h*.4, 0, 'x')
    for _ in range(spike): x, y = R.uniform(20, w-20), R.uniform(15, h-15); t(x, y, tanah(x, y)+R.choice([-1, 1])*R.uniform(4, 9), 'x')
    return P
def ring(*p): return [[list(q) for q in p]]
KS = [('acak 300', titik(300), None, .5, 2.5), ('acak 2.000', titik(2000, 500, 400, 4), None, .5, 2.5), ('breakline bersilangan', titik(400, silang=True), None, .25, 1), ('titik salah', titik(500, spike=6), None, .5, 2.5), ('tanpa breakline', titik(250, saluran=0, jalan=False), None, 1, 5), ('batas proyek', titik(600), [ring((E0+20, N0+15), (E0+170, N0+25), (E0+150, N0+130), (E0+30, N0+120))], .5, 2.5), ('tanpa kode', titik(200, saluran=0, jalan=False, kode=''), None, .5, 2.5), ('sedikit', titik(5, saluran=0, jalan=False), None, .5, 2.5), ('grid', titik(900, saluran=0, jalan=False, grid=True), None, .5, 2.5), ('acak 20.000', titik(20000, 1500, 1200, 12), None, .5, 2.5), ('acak 48.000', titik(48000, 2500, 2000, 12), None, 1, 5)]
O = json.loads(subprocess.run(['node', os.path.join(os.path.dirname(__file__), 'tools/t.js')], input=json.dumps([{'P': p, 'dict': DIC, 'batas': b, 'minor': a, 'mayor': m, 'dxf': f'/tmp/hp{i}.dxf'} for i, (_, p, b, a, m) in enumerate(KS)]), capture_output=True, text=True, check=True).stdout)
class Job:                                            # pengganti Job: hanya menyediakan data yang dibaca sop_surface
    def __init__(s, P): s.P = P
    def q(s, sql, a=()): return [{'code': k, 'surface': v['s']} for k, v in DIC.items()] if 'survey_code_dictionary' in sql else [{'easting': p['e'], 'northing': p['n'], 'elevation': p['z'], 'code': p['code'], 'line_no': p['line'], 'ctrl': p['ctrl']} for p in s.P if p['z']]
for (nm, P, b, mn, my), o in zip(KS, O):
    dic, base, bl, _ = J.sop_surface(Job(P), ['x']); Q = [p for p in P if p['z'] and p['code'] != 'xx']; st = [dic.get(base(p['code'])) for p in Q]
    if any(st): Q = [p for p, s in zip(Q, st) if s in ('spot', 'breakline')]
    else: bl = []
    t = T.TIN.build(np.array([(p['e'], p['n'], p['z']) for p in Q], float), bl, Polygon(b[0][0]) if b else None); a2, a3, sl, _, _ = t.tri_geom(); K = T.contours(t, mn, my); an, thr = T.anomalies(t, None); per = {}
    for z, _, ln in K: per[z] = per.get(z, 0) + float(np.linalg.norm(np.diff(ln, axis=0), axis=1).sum())
    dk = max([abs(per.get(float(z), 0) - v) / max(v, 1) for z, v in o['per'].items()] + [abs(len(per) - len(o['per']))]); sp = sum(a['kind'] == 'spike_vertex' for a in an); cu = len(an) - sp
    key = lambda xyz, tr: {tuple(sorted((round(xyz[i][0]*1000), round(xyz[i][1]*1000)) for i in f)) for f in tr}; A = key(t.xyz, t.tris); B = key(o['xyz'], np.array(o['tris']).reshape(-1, 3)); mirip = len(A & B) / len(A)
    print(f"  {nm}: simpul {len(t.xyz)}/{o['n']} segitiga {len(t.tris)}/{o['f']} sama {mirip:.2%} luas {a2.sum():.3f}/{o['a2']:.3f} 3D {a3.sum():.3f}/{o['a3']:.3f} kontur beda {dk:.1e} garis {len(K)}/{o['nk']} spike {sp}/{o['spike']} curam {cu}/{o['curam']} silang {o['hitung']['steiner']} gagal {o['gagal']} ms {o['ms']}")
    tol = 2e-3 if nm == 'grid' else 1e-6                # pada grid beraturan, diagonal kotak boleh berbeda karena titiknya selingkaran
    if b:                                               # sejak v3.4.1 server memotong tepi tepat di garis batas; HP masih memangkas per segitiga sampai APK berikutnya
        L = Polygon(b[0][0]).area; cek(f'{nm}: server tepat di garis batas, HP dalam 0,5%', abs(a2.sum() - L) < .1 and abs(o['a2'] / L - 1) < 5e-3 and o['gagal'] == 0, (a2.sum(), o['a2'], L)); continue
    # sejak build 51 penilai titik janggal di HP sama dengan server
    cek(f'{nm}: titik janggal dan segitiga curam sama dengan server', sp == o['spike'] and cu == o['curam'] and abs(thr - o['ambang']) < 1e-6, (sp, o['spike'], cu, o['curam'], thr, o['ambang']))
    cek(f'{nm}: bentuk surface sama dengan server', len(t.xyz) == o['n'] and len(t.tris) == o['f'] and abs(a2.sum()-o['a2']) < 1e-3*max(1, a2.sum()*1e-3) and abs(a3.sum()/o['a3']-1) < tol and dk < (5e-2 if nm == 'grid' else 1e-4) and (mirip > (.99 if 'bersilangan' in nm else .999) or nm == 'grid') and o['gagal'] == 0 and len(bl) == o['bl'])
# DXF dibaca ezdxf (audit) dan pembaca server
for i, (nm, P, b, mn, my) in enumerate(KS):
    d = ezdxf.readfile(f'/tmp/hp{i}.dxf'); au = d.audit(); m = d.modelspace(); n = lambda t, l=None: len(m.query(f'{t}' + (f'[layer=="{l}"]' if l else ''))); r = C.read_dxf(open(f'/tmp/hp{i}.dxf', 'rb').read()); j = O[i]['jml']
    ok = not au.errors and n('POINT') == j['titik'] and n('3DFACE') == j['segitiga'] == O[i]['f'] and n('POLYLINE', 'V-SM02-CNTR-MAJ-LN-EXST') + n('POLYLINE', 'V-SM02-CNTR-MIN-LN-EXST') == j['kontur'] and n('POLYLINE', 'V-SM02-BRK-GEN-LN-EXST') == j['breakline'] and len(r['faces']) == O[i]['f']
    if ok and i == 0: k = m.query('POLYLINE[layer=="V-SM02-CNTR-MAJ-LN-EXST"]')[0]; ok = k.is_2d_polyline and k.dxf.elevation.z % my == 0 and all(l in d.layers for l in ('V-SM02-BRK-DRAIN-TOP-LN-EXST', 'V-SM02-BRK-DRAIN-INV-LN-EXST', 'V-SM02-BLDG-PG-EXST', 'V-SM02-TREE-PT-EXST')) and n('POLYLINE', 'V-SM02-BLDG-PG-EXST') == 1; x = [e for e in m.query('POINT[layer=="V-SM02-PNT-TOPO-PT-EXST"]')][0]; ok = ok and abs(x.dxf.location.x - E0) < 300
    cek(f'DXF {nm}: {os.path.getsize(f"/tmp/hp{i}.dxf")/1e6:.1f} MB', ok, (au.errors[:3], j, n('POINT'), n('3DFACE'), len(r['faces'])))
print(f'HASIL {sum(H)}/{len(H)}')
