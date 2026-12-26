"""Uji v2.0.0: DXF server dan DXF HP berisi objek yang sama di layer yang sama, kerapatan titik, job_info, catatan ekspor (rollback)."""
import os, sys, json, io, math, subprocess, re, collections
src = open(os.path.join(os.path.dirname(__file__), 'test_v190.py')).read(); src = src[:src.index("O = json.loads(")]; exec(compile(src, 'v190', 'exec'))
DOK = "const T19=require(process.argv[1]),fs=require('fs');const D=JSON.parse(fs.readFileSync(0,'utf8'));const kl=Object.fromEntries(Object.entries(D.dict).map(([k,v])=>[k,v.s]));process.stdout.write(JSON.stringify(D.K.map(d=>{const T=T19.bangun({P:d.P,dict:kl,batas:d.batas}),u=T19.ukur(T,d.jarak),a=T19.anomali(T,u);if(d.dxf){const K=T19.kontur(T,u,d.minor,d.mayor);fs.writeFileSync(d.dxf,T19.dxf({P:d.P,dict:D.dict,layer:Object.fromEntries(Object.entries(D.dict).map(([k,v])=>[k,v.l])),T,u,K,pilih:{titik:1,garis:1,breakline:1,kontur:1,segitiga:1},tinggi:Math.max(.2,Math.min(2,u.sisi/8))}).bagian.join(''))}return T19.ringkas(T,u,a,d.batas)})))"
def hp(K): return json.loads(subprocess.run(['node', '-e', DOK, os.path.abspath(os.path.join(os.path.dirname(__file__), '../../field/www/tin.js'))], input=json.dumps({'dict': DIC, 'K': K}), capture_output=True, text=True, check=True).stdout)
class Job:
    def __init__(s, P): s.P = P
    def q(s, sql, a=()):
        if 'survey_code_dictionary' in sql: return [{'code': k, 'surface': v['s'], 'geom_type': v['g'], 'cad_layer': v['l']} for k, v in DIC.items()]
        r = [{'point_no': p['no'], 'easting': p['e'], 'northing': p['n'], 'elevation': p['z'], 'code': p['code'], 'line_no': p['line'], 'ctrl': p['ctrl'], 'description': p['desc']} for p in s.P]
        return [x for x in r if x['code'] not in ('xx', 'ab-xx')] if 'point_no' in sql else [x for x in r if x['elevation']]
def isi(d):
    H = collections.Counter(); m = d.modelspace(); r3 = lambda p: (round(float(p[0]), 2) + 0., round(float(p[1]), 2) + 0., round(float(p[2]), 2) + 0.)
    for e in m:
        t, l = e.dxftype(), e.dxf.layer
        if l == 'V-ANNO-NOTE': continue
        if t == 'POINT': H[('titik', l, r3(e.dxf.location))] += 1
        elif t == 'TEXT': H[('teks', l, e.dxf.text.strip() if l == 'V-TOPO-PNTS-TXT' else 'angka')] += 1
        elif t == '3DFACE': H[('segitiga', l, tuple(sorted({r3(e.dxf.vtx0), r3(e.dxf.vtx1), r3(e.dxf.vtx2)})))] += 1
        elif t == 'LWPOLYLINE':
            V = [(x, y) for x, y, *_ in e.get_points()]; H[('kontur' if l != 'V-TOPO-BNDY' else 'batas', l, round(e.dxf.elevation, 3) if l != 'V-TOPO-BNDY' else 0)] += 1
        elif t == 'POLYLINE':
            V = [r3(v.dxf.location) for v in e.vertices]
            if e.is_2d_polyline: H[('kontur' if l != 'V-TOPO-BNDY' else 'batas', l, V[0][2] if l != 'V-TOPO-BNDY' else 0)] += 1
            else: H[('garis', l, bool(e.is_closed), tuple(min(V, V[::-1])))] += 1
    return H, {l.dxf.name: l.color for l in d.layers}
for nm, P, b, mn, my in [KS[0], KS[2], KS[5], KS[6]]:
    f = '/tmp/v200_hp.dxf'; hp([{'P': P, 'batas': b, 'minor': mn, 'mayor': my, 'dxf': f}]); j = Job(P); dic, base, bl, _ = J.sop_surface(j, ['x']); Q = [p for p in P if p['z'] and p['code'] != 'xx']; st = [dic.get(base(p['code'])) for p in Q]
    if any(st): Q = [p for p, s in zip(Q, st) if s in ('spot', 'breakline')]
    else: bl = []
    t = T.TIN.build(np.array([(p['e'], p['n'], p['z']) for p in Q], float), bl, Polygon(b[0][0]) if b else None)
    data = C.write_dxf(**J.dxf_objects(j, ['x']), text_height=J.dxf_text_height(t), contours=[(z, m, l) for z, m, l in T.contours(t, mn, my)], boundary=t.outline()[0], tin=(t.xyz, t.tris), breaklines=bl)
    open('/tmp/v200_sv.dxf', 'wb').write(data); S = ezdxf.readfile('/tmp/v200_sv.dxf'); A, la = isi(S); B, lb = isi(ezdxf.readfile(f)); beda = (A - B) + (B - A); lay = {k: (la.get(k), v) for k, v in lb.items() if k not in ('0', 'V-ANNO-NOTE') and la.get(k) != v}
    cek(f'{nm}: isi dan layer DXF server sama dengan HP ({sum(A.values())} objek, {len({k[1] for k in A})} layer)', not beda and not lay and not S.audit().errors, (list(beda.items())[:6], lay))
# kerapatan titik: grid 10 m yang rapi tidak boleh dianggap bercelah
gr = lambda d, w=200, buang=lambda x, y: False: [{'no': str(i*100+k), 'e': E0+i*d, 'n': N0+k*d, 'z': 20+i*.01, 'code': 'x', 'line': None, 'ctrl': None, 'desc': 'x'} for i in range(int(w/d)+1) for k in range(int(w/d)+1) if not buang(i*d, k*d)]
bt = [ring((E0, N0), (E0+200, N0), (E0+200, N0+200), (E0, N0+200))]
r = hp([{'P': gr(10), 'jarak': 10}, {'P': gr(20), 'jarak': 10}, {'P': gr(10, buang=lambda x, y: 60 < x < 120 and 60 < y < 120), 'jarak': 10}, {'P': gr(10, buang=lambda x, y: x > 100 and y > 100), 'jarak': 10}, {'P': gr(10, buang=lambda x, y: x > 100 and y > 100), 'jarak': 10, 'batas': bt}, {'P': gr(10)}, {'P': gr(10, buang=lambda x, y: x > 100), 'jarak': 10, 'batas': bt}])
cek('Grid 10 m pada kerapatan 10 m: tanpa celah', r[0]['celah'] == 0, r[0]); cek('Grid 20 m pada kerapatan 10 m: seluruhnya celah', r[1]['celah'] == 100, r[1]); cek('Lubang 60 m di tengah terbaca (9%)', 8 < r[2]['celah'] <= 9.1, r[2])
cek('Lahan bentuk L tanpa batas proyek: sudut kosong bukan celah', r[3]['celah'] == 0, r[3]); cek('Lahan yang sama dengan batas proyek: sudut kosong terbaca celah', 10 < r[4]['celah'] < 26 and r[4]['tutup'] > 80, r[4]); cek('Tanpa kerapatan klasifikasi memakai jarak rata-rata', r[5]['dari'] == 'rata' and r[5]['celah'] == 0, r[5]); cek('Setengah batas proyek terukur', abs(r[6]['tutup'] - 50) < .5, r[6])
print(f'HASIL {sum(H)}/{len(H)}')
