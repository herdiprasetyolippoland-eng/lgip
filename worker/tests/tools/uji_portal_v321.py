"""Uji lokal Portal v3.2.1 (perlu Playwright; tidak dijalankan oleh jalankan.sh): baca KML, LandXML, DXF, GeoJSON menjadi draf batas blok (Chromium, tanpa server)."""
import json, math, sys
from playwright.sync_api import sync_playwright
import os, tempfile
W = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'web') + os.sep
H = []
def cek(n, ok, x=''): H.append(bool(ok)); print(('OK ' if ok else 'XX ') + n + ('' if ok else ' :: ' + str(x)[:600]), flush=True)
lat0, lon0 = -6.24054, 106.60068; d = 0.0009   # kira-kira 200 m
def kotak(la, lo, h): return f"{lo-h},{la-h},0 {lo+h},{la-h},0 {lo+h},{la+h},0 {lo-h},{la+h},0 {lo-h},{la-h},0"
KML = f"""<?xml version="1.0" encoding="UTF-8"?><kml xmlns="http://www.opengis.net/kml/2.2"><Document><Folder><name>Batas</name>
<Placemark><name>LKR-CEN-BELMONT</name><Polygon><outerBoundaryIs><LinearRing><coordinates>{kotak(lat0, lon0, d)}</coordinates></LinearRing></outerBoundaryIs>
<innerBoundaryIs><LinearRing><coordinates>{kotak(lat0, lon0, d/4)}</coordinates></LinearRing></innerBoundaryIs></Polygon></Placemark>
<Placemark><name>Bentley Palm Court</name><Polygon><outerBoundaryIs><LinearRing><coordinates>{kotak(-6.22946, 106.59636, d)}</coordinates></LinearRing></outerBoundaryIs></Polygon></Placemark>
<Placemark><name>btlpalm</name><Polygon><outerBoundaryIs><LinearRing><coordinates>{kotak(-6.22946, 106.59936, d/2)}</coordinates></LinearRing></outerBoundaryIs></Polygon></Placemark>
<Placemark><name>Lahan tak dikenal</name><Polygon><outerBoundaryIs><LinearRing><coordinates>{kotak(-6.3, 106.7, d)}</coordinates></LinearRing></outerBoundaryIs></Polygon></Placemark>
<Placemark><name>Titik saja</name><Point><coordinates>106.6,-6.2,0</coordinates></Point></Placemark></Folder></Document></kml>"""
E0, N0 = 676900.0, 9310000.0
LX = f"""<?xml version="1.0"?><LandXML xmlns="http://www.landxml.org/schema/LandXML-1.2" version="1.2"><CoordinateSystem epsgCode="32748"/>
<CgPoints><CgPoint name="1">{N0} {E0} 20.0</CgPoint><CgPoint name="2">{N0} {E0+200} 20.0</CgPoint></CgPoints>
<Parcels><Parcel name="BELMONT"><CoordGeom>
<Line><Start pntRef="1"/><End pntRef="2"/></Line>
<Line><Start>{N0} {E0+200}</Start><End>{N0+200} {E0+200}</End></Line>
<Line><Start>{N0+200} {E0+200}</Start><End>{N0+200} {E0}</End></Line>
<Line><Start>{N0+200} {E0}</Start><End>{N0} {E0}</End></Line></CoordGeom></Parcel>
<Parcel name="Setengah lingkaran"><CoordGeom>
<Line><Start>{N0} {E0+1000}</Start><End>{N0} {E0+1200}</End></Line>
<Curve rot="ccw" radius="100"><Start>{N0} {E0+1200}</Start><Center>{N0} {E0+1100}</Center><End>{N0} {E0+1000}</End></Curve></CoordGeom></Parcel>
<Parcel name="Terbuka"><CoordGeom><Line><Start>{N0} {E0}</Start><End>{N0} {E0+50}</End></Line><Line><Start>{N0} {E0+50}</Start><End>{N0+50} {E0+50}</End></Line><Line><Start>{N0+50} {E0+50}</Start><End>{N0+70} {E0+20}</End></Line></CoordGeom></Parcel>
<Parcel name="Induk"><Parcels><Parcel name="ref" pclRef="BELMONT"/></Parcels></Parcel></Parcels></LandXML>"""
LX2 = f"""<?xml version="1.0"?><LandXML xmlns="http://www.landxml.org/schema/LandXML-1.2"><CgPoints>
<CgPoint name="P1">{N0} {E0}</CgPoint><CgPoint name="P2">{N0} {E0+100}</CgPoint><CgPoint name="P3">{N0+100} {E0+100}</CgPoint><CgPoint name="P4">{N0+100} {E0}</CgPoint></CgPoints></LandXML>"""
def dxfpl(pts, layer): return "0\nLWPOLYLINE\n8\n%s\n90\n%d\n70\n1\n" % (layer, len(pts)) + "".join("10\n%s\n20\n%s\n" % p for p in pts)
DXF = "0\nSECTION\n2\nENTITIES\n" + dxfpl([(E0, N0), (E0+300, N0), (E0+300, N0+300), (E0, N0+300)], "V-PROP-BNDY") + "0\nTEXT\n8\nV-ANNO\n10\n%s\n20\n%s\n1\nBELMONT\n" % (E0+150, N0+150) + "0\nENDSEC\n0\nEOF\n"
STUB = """
const $ = s => document.querySelector(s), esc = s => String(s ?? '').replace(/[&<>"]/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const num = (v,d=0) => Number(v).toLocaleString('id-ID',{maximumFractionDigits:d});
function table(rows, cols){ return '<table><tbody>' + rows.map(r => '<tr>' + cols.map(c => '<td>' + c.f(r) + '</td>').join('') + '</tr>').join('') + '</tbody></table>'; }
function closeModal(){ $('#modal').style.display='none'; } let PERGI = []; const go = async p => { PERGI.push(p); };
const S = {loc:[{id:'a1', id_lokasi:'LKR-CEN-BELMONT', code:'BELMONT', name:'Belmont Homes', area_code:'CEN', active:true, utm_epsg:32748}, {id:'a2', id_lokasi:'LKR-CEN-BTLPALM', code:'BTLPALM', name:'Bentley Palm Court', area_code:'CEN', active:true}, {id:'a3', id_lokasi:'LCK-ORG-BELMONT2', code:'BELMONT2', name:'Belmont Dua', area_code:'ORG', active:true}, {id:'a4', code:'TANPA', name:'Tanpa kawasan', active:true}]};
const B292 = {K:[{kode:'A', nama:'Terukur dan disahkan', aktif:true},{kode:'B', nama:'Terukur', aktif:true},{kode:'D', nama:'Indikatif', aktif:true},{kode:'S', nama:'Sintetis', aktif:true}]}, MT292 = [['gnss_rtk','GNSS RTK'],['digitasi_peta','Digitasi peta atau gambar']];
const boleh292 = () => window.BOLEH !== false, ha292 = m2 => (Number(m2) / 10000).toFixed(2); let PANGGIL = [];
const sb = {rpc: async (n, a) => { PANGGIL.push([n, a]); return a.p.blok === 'LKR-CEN-BTLPALM' && window.TOLAK ? {error:{message:'Garis batas memotong dirinya sendiri'}} : {data:{versi:1, luas_m2:40000, jumlah_titik:4, temuan:[{tingkat:'peringatan'},{tingkat:'catatan'}]}}; }};
const PAGES = {batas292: async m => { m.innerHTML = '<div class="toolbar"><button>Masukkan batas</button><button class="ghost">Templat</button></div>'; }};
"""
with sync_playwright() as pw:
    br = pw.chromium.launch(args=['--no-sandbox']); p = br.new_page(); err = []; p.on('pageerror', lambda e: err.append(str(e)))
    p.set_content('<div id="hal"></div><div id="modal" style="display:none"><div id="modalBox"></div></div>')
    p.add_script_tag(content=STUB); p.add_script_tag(path=W + 'geo.js'); p.add_script_tag(path=W + 'v321.js')
    baca = lambda files: p.evaluate("""async F => { try { const h = await BATAS321.baca(F.map(([n, t]) => new File([t], n))); return {ok:true, lewat:h.lewat, P:h.poligon.map(f => ({name:f.name, layer:f.layer, epsg:f.epsg, sudut:f.sudut, kira:f.kira, to:BATAS321.cocok(f.name, S.loc.filter(l => l.area_code)), geom:f.geom}))}; } catch (e) { return {ok:false, pesan:e.message}; } }""", files)
    r = baca([['batas.kml', KML]]); P = r.get('P', [])
    cek('KML: empat poligon terbaca, Placemark titik diabaikan', r['ok'] and len(P) == 4, r)
    cek('KML: sistem koordinat lintang bujur dikenali dari berkas', all(x['epsg'] == 4326 for x in P), [x['epsg'] for x in P])
    cek('KML: lubang di dalam poligon ikut terbaca', len(P[0]['geom']['coordinates']) == 2, P[0]['geom'])
    cek('KML: luas kira-kira poligon berlubang mendekati 3,7 ha', abs(P[0]['kira'] - (199*200.4 - 199*200.4/16)) / 37000 < 0.05, P[0]['kira'])
    cek('Cocok lewat ID lokasi, nama blok, dan kode huruf kecil', [x['to'] for x in P[:3]] == ['a1', 'a2', 'a2'], [x['to'] for x in P])
    cek('Nama yang tidak dikenal tidak dicocokkan ke blok mana pun', P[3]['to'] == '', P[3])
    cek('Nama yang termuat di dua blok tidak ditebak', p.evaluate("BATAS321.cocok('ELMONT', S.loc)") == '' and p.evaluate("BATAS321.cocok('BELMONT', S.loc)") == 'a1')
    g = p.evaluate("""P => BATAS321.gabung(P.map(x => ({...x})), 32748)""", P)
    cek('Dua poligon untuk satu blok digabung menjadi satu batas dua bidang', len(g) == 2 and [q for q in g if q['id'] == 'a2'][0]['geojson']['type'] == 'MultiPolygon' and [q for q in g if q['id'] == 'a1'][0]['geojson']['type'] == 'Polygon', g)
    keluar = {'kml': g}
    r = baca([['parcel.xml', LX]]); P = r.get('P', [])
    cek('LandXML: dua Parcel terbaca, yang terbuka dan yang tanpa geometri dilewati dengan alasan', r['ok'] and len(P) == 2 and len(r['lewat']) == 1 and 'tidak tertutup' in r['lewat'][0], r)
    c = P[0]['geom']['coordinates'][0] if P else []
    cek('LandXML: utara-timur dibalik menjadi timur-utara, pntRef ke CgPoint dipakai', len(c) == 5 and c[0] == [E0, N0] and c[1] == [E0 + 200, N0] and c[2] == [E0 + 200, N0 + 200], c)
    cek('LandXML: kode EPSG dari berkas dan luas 4 ha', P[0]['epsg'] == 32748 and abs(P[0]['kira'] - 40000) < 1, P[0])
    cek('LandXML: lengkung dipecah menjadi ruas; luas setengah lingkaran mendekati 1,571 ha', abs(P[1]['kira'] - math.pi * 100 * 100 / 2) < 60 and P[1]['sudut'] > 20, (P[1]['kira'], P[1]['sudut']))
    ys = [q[1] for q in P[1]['geom']['coordinates'][0]]
    cek('LandXML: arah lengkung ccw benar (melengkung ke utara)', max(ys) > N0 + 99 and min(ys) >= N0 - 0.01, (min(ys), max(ys)))
    keluar['landxml'] = p.evaluate("""P => BATAS321.gabung(P.map(x => ({...x})), 32748)""", P[:1])
    r = baca([['titik.landxml', LX2]]); P = r.get('P', [])
    cek('LandXML tanpa Parcel: CgPoint berurutan menjadi satu poligon 1 ha, EPSG diminta dari pengguna', r['ok'] and len(P) == 1 and P[0]['sudut'] == 4 and abs(P[0]['kira'] - 10000) < 1 and P[0]['epsg'] is None, r)
    r = baca([['gambar.dxf', DXF]]); P = r.get('P', [])
    cek('DXF: polyline tertutup terbaca, nama dari teks di dalamnya, cocok ke blok', r['ok'] and len(P) == 1 and P[0]['name'] == 'BELMONT' and P[0]['to'] == 'a1' and abs(P[0]['kira'] - 90000) < 1 and P[0]['epsg'] is None, r)
    keluar['dxf'] = p.evaluate("""P => BATAS321.gabung(P.map(x => ({...x})), 32748)""", P)
    r = baca([['a.geojson', json.dumps({"type": "Feature", "properties": {"name": "BTLPALM"}, "geometry": {"type": "Polygon", "coordinates": [[[106.59, -6.23], [106.592, -6.23], [106.592, -6.228], [106.59, -6.23]]]}})]])
    cek('GeoJSON: tetap terbaca lewat jalur yang sama', r['ok'] and r['P'][0]['to'] == 'a2', r)
    r = baca([['gambar.dwg', 'AC1032']]); cek('DWG ditolak dengan petunjuk simpan sebagai DXF', not r['ok'] and 'DXF' in r['pesan'], r)
    r = baca([['rusak.xml', '<LandXML><CgPoints>']]); cek('LandXML rusak ditolak dengan pesan jelas', not r['ok'] and 'LandXML' in r['pesan'], r)
    r = baca([['kosong.kml', '<kml><Document></Document></kml>']]); cek('Berkas tanpa poligon ditolak', not r['ok'], r)
    r = baca([['parcel.xml', LX], ['batas.kml', KML]]); cek('Beberapa berkas berbeda jenis dibaca sekaligus', r['ok'] and len(r['P']) == 6, r)
    # ---------- tampilan ----------
    p.evaluate("PAGES.batas292(document.querySelector('#hal'))"); p.wait_for_timeout(100)
    cek('Tombol unggah muncul di halaman Batas blok, sekali saja', p.locator('#hal .b321').count() == 1 and (p.evaluate("PAGES.batas292(document.querySelector('#hal'))"), p.wait_for_timeout(100), p.locator('#hal .b321').count())[2] == 1)
    p.evaluate("window.BOLEH = false; PAGES.batas292(document.querySelector('#hal'))"); p.wait_for_timeout(100)
    cek('Peran yang tidak boleh memasukkan batas tidak melihat tombol', p.locator('#hal .b321').count() == 0); p.evaluate("window.BOLEH = true")
    p.evaluate("unggah321()"); p.set_input_files('#u321_f', files=[{'name': 'batas.kml', 'mimeType': 'application/vnd.google-earth.kml+xml', 'buffer': KML.encode()}]); p.wait_for_timeout(300)
    cek('Pratinjau: empat baris, kelas bawaan D, cara bawaan digitasi, EPSG dari berkas', p.locator('.tb321 tr').count() == 4 and p.input_value('#u321_k') == 'D' and p.input_value('#u321_m') == 'digitasi_peta' and p.locator('#u321_e').count() == 0, p.inner_html('#u321_b')[:400])
    cek('Pratinjau: ringkasan 2 blok dari 3 poligon, 1 tidak dipakai; tombol simpan aktif', '2 blok' in p.inner_text('#u321_i') and '3 poligon' in p.inner_text('#u321_i') and '1 poligon tidak dipakai' in p.inner_text('#u321_i') and p.is_enabled('#u321_s'), p.inner_text('#u321_i'))
    p.select_option('#u321_k', 'A'); p.click('#u321_s'); p.wait_for_timeout(100)
    cek('Kelas A tanpa tanggal ukur ditolak sebelum dikirim', 'tanggal ukur' in p.inner_text('#u321_i') and p.evaluate('PANGGIL.length') == 0, p.inner_text('#u321_i'))
    p.fill('#u321_t', '2027-01-05'); p.click('#u321_s'); p.wait_for_timeout(100)
    cek('Kelas A dengan cara digitasi ditolak sebelum dikirim', 'GNSS' in p.inner_text('#u321_i') and p.evaluate('PANGGIL.length') == 0, p.inner_text('#u321_i'))
    p.select_option('#u321_k', 'D'); p.fill('#u321_c', 'MP rev C'); p.evaluate("window.TOLAK = true"); p.click('#u321_s'); p.wait_for_timeout(300)
    c = p.evaluate('PANGGIL')
    cek('Simpan: satu panggilan batas_masuk per blok dengan ID lokasi, kelas, EPSG, catatan, nama berkas', len(c) == 2 and all(x[0] == 'batas_masuk' for x in c) and c[0][1]['p']['blok'] == 'LKR-CEN-BELMONT' and c[0][1]['p']['kelas'] == 'D' and c[0][1]['p']['epsg'] == 4326 and c[0][1]['p']['catatan'] == 'MP rev C' and c[0][1]['p']['berkas'] == 'batas.kml' and c[1][1]['p']['geojson']['type'] == 'MultiPolygon', c)
    t = p.inner_text('#modalBox')
    cek('Hasil: satu tersimpan, satu ditolak dengan alasan dari server; temuan catatan tidak dihitung', '1 dari 2 blok' in t and 'Ditolak: Garis batas memotong' in t and 'Draf versi 1' in t, t)
    p.click('#modalBox button'); cek('Tutup membawa ke halaman Batas blok', p.evaluate('PERGI') == ['batas292'])
    p.evaluate("unggah321()"); p.set_input_files('#u321_f', files=[{'name': 'gambar.dxf', 'mimeType': 'application/dxf', 'buffer': DXF.encode()}]); p.wait_for_timeout(300)
    cek('DXF tanpa sistem koordinat: pilihan EPSG muncul, bawaan UTM 48S', p.locator('#u321_e').count() == 1 and p.input_value('#u321_e') == '32748')
    cek('Tidak ada galat skrip', not err, err[:3]); br.close()
json.dump(keluar, open(os.path.join(tempfile.gettempdir(), 'g321.json'), 'w'))
print(f"HASIL {sum(H)}/{len(H)}"); sys.exit(0 if all(H) else 1)
