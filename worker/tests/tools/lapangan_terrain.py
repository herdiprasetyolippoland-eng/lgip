"""Lapangan karangan dengan permukaan sebenarnya diketahui. Koordinat lokal a (timur), b (utara)."""
import numpy as np
E0, N0 = 500100.0, 9300100.0
BATAS = [(-130, -105), (135, -110), (140, 115), (-125, 110)]
g = lambda a, b: 30 + .012*a + .008*b + 2.5*np.exp(-((a+75)**2+(b-55)**2)/(2*28**2)) - 1.2*np.exp(-((a-70)**2+(b-70)**2)/(2*25**2))
u = np.array([1, .1])/np.hypot(1, .1); nn = np.array([-u[1], u[0]])
def jalan_ts(a, b): return a*u[0]+(b+35)*u[1], a*nn[0]+(b+35)*nn[1]
zr = lambda t: 32.2+.01*t
def badan(t, s):
    s = np.abs(s); return np.where(s <= 3.5, zr(t)-.02*s, np.where(s <= 5, zr(t)-.07-.04*(s-3.5), zr(t)-.13-(s-5)/1.5))
S0, S1 = np.array([-28., 135.]), np.array([20., -15.]); SL = np.linalg.norm(S1-S0); su = (S1-S0)/SL; sn = np.array([-su[1], su[0]])
zi = lambda t: 29.0-.8*np.clip(t, 0, SL)/SL
def sal(a, b):
    t = (a-S0[0])*su[0]+(b-S0[1])*su[1]; tc = np.clip(t, 0, SL); d = np.hypot(a-S0[0]-tc*su[0], b-S0[1]-tc*su[1]); return zi(tc)+np.maximum(0, d-1)
kotak = lambda a, b, c, h: np.maximum(np.maximum(np.abs(a-c[0])-h[0], np.abs(b-c[1])-h[1]), 0)
KOLAM = ((75, 15), (13, 7), 27.5); STP = ((-70, -5), (5, 4), 34.0, 1.25)
turun = lambda a, b: 2.5*np.clip((-70-b)/.1, 0, 1)*np.clip((a-30)/8, 0, 1)
def z1(a, b):
    a, b = np.asarray(a, float), np.asarray(b, float); t, s = jalan_ts(a, b)
    z = g(a, b)-turun(a, b); z = np.minimum(z, sal(a, b)); z = np.minimum(z, KOLAM[2]+kotak(a, b, *KOLAM[:2]))
    z = np.maximum(z, STP[2]-kotak(a, b, *STP[:2])/STP[3]); return np.maximum(z, badan(t, s))
GAL = ((85, 75), (10, 8), 2.5, 1.0); TIM = ((-100, -80), (10, 8), 1.5, 2.0)
prisma = lambda h, m, p: h/6*(4*h*0+(2*p[0])*(2*p[1])+4*(2*p[0]+m*h)*(2*p[1]+m*h)+(2*p[0]+2*m*h)*(2*p[1]+2*m*h))
V_GAL, V_TIM = prisma(GAL[2], GAL[3], GAL[1]), prisma(TIM[2], TIM[3], TIM[1])
def z2(a, b):
    a, b = np.asarray(a, float), np.asarray(b, float)
    return z1(a, b)-np.maximum(0, GAL[2]-kotak(a, b, *GAL[:2])/GAL[3])+np.maximum(0, TIM[2]-kotak(a, b, *TIM[:2])/TIM[3])
def cari(f, lo, hi):                                     # akar f pada selang, bagi dua
    for _ in range(60):
        m = (lo+hi)/2; lo, hi = (m, hi) if f(m)*f(lo) > 0 else (lo, m)
    return (lo+hi)/2
def di_batas(a, b, tepi=0):
    from shapely import Polygon, contains_xy
    return contains_xy(Polygon(BATAS).buffer(tepi, join_style=2), a, b)
def garis(kedua):
    """breakline: (kode, tertutup, [(a, b)])"""
    L = []; st = np.arange(-142, 150, 6.); P = lambda t, s: (t*u[0]+s*nn[0], -35+t*u[1]+s*nn[1])
    L.append(('jl', 0, [P(t, 0) for t in st]))
    for sg in (1, -1):
        L.append(('tj', 0, [P(t, sg*3.5) for t in st])); L.append(('tma', 0, [P(t, sg*5) for t in st]))
        L.append(('tmb', 0, [P(t, sg*cari(lambda s: float(badan(t, s)-(g(*P(t, sg*s))-turun(*P(t, sg*s)))), 5, 25)) for t in st]))
    ts = np.arange(0, SL+.1, 6.); ts[-1] = SL; Q = lambda t, s: (S0[0]+t*su[0]+s*sn[0], S0[1]+t*su[1]+s*sn[1])
    lebar = lambda t, sg: cari(lambda s: float(g(*Q(t, sg*s))-zi(t)-(s-1)), 1, 12)
    for w, k in ((None, 'sa'), (1., 'sb')):
        kiri = [Q(t, (w or lebar(t, 1))) for t in ts]; kanan = [Q(t, -(w or lebar(t, -1))) for t in ts]; uj = []
        for q in np.radians(np.arange(75, -76, -15)):
            f = lambda r: (S1[0]+r*(np.cos(q)*su[0]+np.sin(q)*sn[0]), S1[1]+r*(np.cos(q)*su[1]+np.sin(q)*sn[1]))
            uj.append(f(w or cari(lambda r: float(g(*f(r))-zi(SL)-(r-1)), 1, 12)))
        L.append((k, 0, kiri+uj+kanan[::-1]))
    def cincin(c, h, fn, n=5):                          # kaki lereng bersudut siku di sekitar persegi
        o = []; X, Y = h
        sisi = [((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))]
        for p, q in sisi:
            for k in range(n):
                w = k/n; vx, vy = (p[0]*(1-w)+q[0]*w), (p[1]*(1-w)+q[1]*w); d = fn(lambda r: (c[0]+vx*(X+r), c[1]+vy*(Y+r))); o.append((c[0]+vx*(X+d), c[1]+vy*(Y+d)))
        return o
    c, h, zb = KOLAM; L.append(('klb', 1, cincin(c, h, lambda f: 0))); L.append(('kla', 1, cincin(c, h, lambda f: cari(lambda r: float(g(*f(r))-zb-r), 0, 9))))
    c, h, zt, m = STP; L.append(('bl', 1, cincin(c, h, lambda f: 0))); L.append(('stp', 1, cincin(c, h, lambda f: cari(lambda r: float(zt-r/m-g(*f(r))), 0, 14))))
    for (c, h, *_), k0, k1 in ((KOLAM, 'klb', 'kla'), (STP, 'bl', 'stp')):      # rusuk miring di keempat sudut
        A = next(p for q, _, p in L if q == k0 and len(p) == 20); B = next(p for q, _, p in L if q == k1)
        L += [('bl', 0, [A[i], B[i]]) for i in (0, 5, 10, 15)]
    aa = [30, 34, 38]+list(range(44, 146, 6)); L.append(('dpa', 0, [(a, -70.) for a in aa])); L.append(('dpb', 0, [(a, -70.1) for a in aa]))
    L.append(('bl', 0, [(30, b) for b in range(-116, -70, 6)]+[(30, -70.)])); L.append(('bl', 0, [(38, b) for b in range(-116, -70, 6)]+[(38, -70.1)]))
    if kedua:
        for (c, h, dz, m), (ka, kb) in ((GAL, ('glb', 'gla')), (TIM, ('tma', 'tmb'))): L.append((ka, 1, cincin(c, h, lambda f: 0))); L.append((kb, 1, cincin(c, h, lambda f: dz*m)))
    return L
def survei(kedua, biji, jarak=6., derau=.02, kotor=True):
    r = np.random.default_rng(biji); f = z2 if kedua else z1; T = []; J = {'spike': {}, 'ganda': [], 'gambar': [], 'asing': []}; n = 1
    def tambah(a, b, kode, dz=0., z=None):
        nonlocal n; zz = float(f(a, b)) if z is None else z; T.append((n, N0+b, E0+a, zz+r.normal(0, derau)+dz, kode)); n += 1; return n-1
    tambah(-125, -95, 'bm nm=BM-UJI-T1'); tambah(130, 105, 'cp nm=CP-UJI-T1'); no = {}
    for k, tutup, P in garis(kedua):
        no[k] = no.get(k, 0)+1; P = [p for p in P if di_batas(*p, 6)]
        for i, p in enumerate(P): tambah(*p, f"{k}{no[k]}"+(' b' if i == 0 and not tutup else ' b' if i == 0 else ' c' if tutup and i == len(P)-1 else ' e' if i == len(P)-1 else ''))
    A, B = np.meshgrid(np.arange(-144, 150, jarak), np.arange(-120, 126, jarak)); A = A.ravel()+r.uniform(-1.8, 1.8, A.size); B = B.ravel()+r.uniform(-1.8, 1.8, B.size)
    m = di_batas(A, B, 6); A, B = A[m], B[m]; x = [tambah(a, b, 'x') for a, b in zip(A, B)]
    for c, h, *_ in (KOLAM, STP)+((GAL, TIM) if kedua else ()): x += [tambah(c[0]+i*h[0]*.6, c[1]+j*h[1]*.6, 'x') for i in (-1, 0, 1) for j in (-1, 0, 1)]
    if kotor:
        ok = [i for i in x if di_batas(T[i-1][2]-E0, T[i-1][1]-N0, -12) and abs(jalan_ts(T[i-1][2]-E0, T[i-1][1]-N0)[1]) > 14]; pil = r.choice(ok, 16, replace=False)
        for i, dz in zip(pil[:6], (4., -3., 1.5, -1.2, .6, -.5)): p = T[i-1]; T[i-1] = (*p[:3], p[3]+dz, p[4]); J['spike'][str(i)] = dz
        i = next(q[0] for q in T if q[4] == 'tj1' and abs(q[2]-E0) < 4); p = T[i-1]; T[i-1] = (*p[:3], p[3]+2., p[4]); J['spike'][str(i)] = 2.
        for i in pil[6:11]: p = T[i-1]; J['ganda'].append((str(i), str(tambah(p[2]-E0, p[1]-N0, 'x', z=p[3]+.3))))
        for i in pil[11:16]: p = T[i-1]; T.append((n, p[1], p[2], p[3], 'x')); n += 1
        for a, b, k, dz in ((-40, 80, 'phn', 6.), (-50, 20, 'phb', 5.), (0, 80, 'ma', -.8), (76, 14, 'ma', 1.9), (100, -20, 'lpj', 7.), (120, 60, 'pbn', .4)): J['gambar'].append(str(tambah(a, b, k, dz)))
        for a, b, k in ((-110, 20, 'zz'), (110, 100, 'qq9')): J['asing'].append(str(tambah(a, b, k, 9.)))
        for i, (a, b) in enumerate(((95, -30), (107, -30), (107, -22), (95, -22))): J['gambar'].append(str(tambah(a, b, 'bg1'+(' b' if i == 0 else ' c' if i == 3 else ''), .5)))
    return T, J
csv = lambda T: "".join(f"{p},{nn_:.3f},{e:.3f},{z:.3f},{d}\n" for p, nn_, e, z, d in T)
if __name__ == '__main__':
    for k in (0, 1): T, J = survei(k, 11+k); print(len(T), {a: len(b) for a, b in J.items()}, J['spike'])
    print('V', V_GAL, V_TIM)
