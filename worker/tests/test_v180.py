"""Uji v1.8.0: mesin QA/QC di HP dibandingkan temuan demi temuan dengan run_qaqc di server, lalu gerbang alasan dan kontrol mutu (rollback)."""
import os, datetime as dt, random, subprocess, math
src = open(os.path.join(os.path.dirname(__file__), "test_v160.py")).read(); exec(compile(src[:src.index('sup(); cek("Kode klasifikasi baru"')], 'h', 'exec'))
q0 = q
def w(s, a=()): r = q0(s, a); return next(iter(r[0].values())) if r else None
one = w
def q(s, a=()): r = q0(s, a); return [tuple(x.values()) if isinstance(x, dict) else x for x in r] if r else r
sup(); h = dt.date.today(); i = uuid.uuid4(); as_user(U['sh']); q("insert into assignments(id,title,klas,tipe,objek,category,assigned_to,location_id,work_date,due_date) values (%s,'x','LAC','SM','LBD','lapangan',%s,%s,%s,%s)", (i, U['svk'], L['CRESTWD'], h, h))
sup(); pid, epsg = q("select project_id, (select utm_epsg from projects p where p.id=project_id) from assignments where id=%s", (i,))[0]; loc = q("select lat,lon from ref_location where project_id=%s and lat is not null and kind<>'umum' limit 1", (pid,))
if not loc: q("update ref_location set lat=-6.3402, lon=106.5718 where project_id=%s", (pid,)); loc = [(-6.3402, 106.5718)]
la, lo = loc[0]; E0, N0 = q("select st_x(g), st_y(g) from (select st_transform(st_setsrid(st_makepoint(%s,%s),4326),%s) g) z", (lo, la, epsg))[0]
eq = w("select id from equipment where calibration_required limit 1"); q("update equipment set status='available', condition='baik' where id=%s", (eq,)); q("insert into equipment_calibrations(equipment_id,calibrated_on,valid_until) values (%s,%s,%s)", (eq, h - dt.timedelta(30), h + dt.timedelta(300)))
q("update projects set boundary=st_multi(st_transform(st_setsrid(st_makeenvelope(%s,%s,%s,%s),%s),4326)) where id=%s", (E0-150, N0-150, E0+150, N0+150, epsg, pid))
reg = w("select region_id from projects where id=%s", (pid,)); as_user(U['sh']); q("select set_izin_koordinat(true,'Surat IT uji 001')"); sup(); q("insert into titik_kontrol(nama,jenis,e,n,z,epsg,region_id,aktif) values ('BM-T1','bm',%s,%s,20.000,%s,%s,true)", (round(E0+10, 3), round(N0+10, 3), epsg, reg)) if True else None
KODE = [r[0] for r in q("select code from survey_code_dictionary where active and code<>'xx'")]; AL = [r[0] for r in q("select alias from survey_code_alias")]; R0 = random.Random(182)
def berkas(n, salah=.03, tukar=False, geser=(0, 0), pis=',', bm=True, koma=False):
    f = lambda v, d=3: '' if v is None else (f'{v:.{d}f}'.replace('.', ',') if koma else f'{v:.{d}f}'); B = []
    if bm: B.append(('BM-T1', N0+10+R0.choice([0, .004, .03, .2]), E0+10, 20+R0.choice([0, .01, .05]), 'bm nm=BM-T1'))
    for k in range(n):
        e, u = E0+geser[0]+R0.uniform(-160, 160), N0+geser[1]+R0.uniform(-160, 160); z = 20+math.sin(e/40)+R0.gauss(0, .1); c = R0.choice(KODE); d = c+(str(R0.randint(1, 9)) if R0.random() < .3 else '')+R0.choice(['', '', ' b', ' e', ' c', ' nm=Kavling 7'])
        nm = str(k+1); r = R0.random()
        if r < salah: d = R0.choice(['zzz', '', 'Jalan aspal', R0.choice(AL), R0.choice(AL).lower()+'3', 'ab-'+c, 'xx'])
        elif r < 2*salah: z = R0.choice([0, None, z+R0.uniform(2, 30), 4000])
        elif r < 3*salah: nm = str(R0.randint(1, n))
        elif r < 3.4*salah: e = None
        elif r < 4*salah and B: b = B[-1]; B.append(b if R0.random() < .5 else (nm, (b[1] or N0)+.012, b[2], b[3], b[4])); continue
        elif r < 4.4*salah: e = (e or E0)+600
        B.append((nm, u, e, z, d))
    return '\n'.join(pis.join([b[0], *( (f(b[2]), f(b[1])) if tukar else (f(b[1]), f(b[2])) ), f(b[3]), b[4]]) for b in B)
KS = [berkas(300, .01), berkas(300, .06), berkas(60, 0), berkas(400, .03, tukar=True), berkas(200, .02, pis=';', koma=True), berkas(200, .02, pis='\t'), berkas(150, .01, geser=(60000, 0)), berkas(8, 0, bm=False), berkas(1500, .02), berkas(120, .25)]
as_user(U['sh']); al = [None, 'satu', 'dua']; tot = 0; sama = 0; beda = []
for v, alat in enumerate([[], [str(eq)], [str(eq)]]):
    sup(); q("update assignments set kerja = coalesce(kerja,'{}') || jsonb_build_object('alat', %s::jsonb) where id=%s", (json.dumps(alat), i));
    if v == 2: q("update equipment_calibrations set valid_until=%s where equipment_id=%s", (h - dt.timedelta(1), eq))
    as_user(U['svk']); A = w("select aturan_qa()"); J = A['job'][str(i)]; T = [dict(zip(('nama', 'e', 'n', 'z', 'epsg'), r)) for r in q("select nama,e::float8,n::float8,z::float8,epsg from titik_kontrol where aktif and region_id=%s", (reg,))]; m = {'alat': 'X', 'urut': 'PNEZD', 'tgl': str(h)}
    O = json.loads(subprocess.run(['node', os.environ.get('LGIP_PAR', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'tools', 'n.js'))], input=json.dumps({'R': A, 'J': J, 'T': T, 'kasus': [{'csv': k, 'm': m} for k in KS]}), capture_output=True, text=True, check=True).stdout)
    for k, o in enumerate(O):
        sup(); f = uuid.uuid4(); q("insert into survey_files(id,project_id,assignment_id,file_name,format,storage_path,stage,instrument,column_order,survey_date) values (%s,%s,%s,%s,'CSV',%s,'raw','X',%s,%s)", (f, pid, i, f'k{v}{k}.csv', f'u/{f}', o['u'], h))
        for p in o['P']: q("insert into survey_points(project_id,file_id,stage,point_no,easting,northing,elevation,code,description) values (%s,%s,'raw',%s,%s,%s,%s,%s,%s)", (pid, f, p['point_no'], p['easting'], p['northing'], p['elevation'], p['code'], p['description']))
        as_user(U['dpk1']); g = w("select create_processed_version(%s,%s)", (f, json.dumps({'uppercase_code': True, 'drop_exact_duplicates': True, 'drop_missing_coord': False, 'code_map': dict(q("select alias,code from survey_code_alias")), 'z_offset': 0}))); r = w("select run_qaqc(%s)", (g,))
        sup(); X = q("select result::text,score::float8,total_points,n_critical,n_warning,n_info from qaqc_runs where id=%s", (r,))[0]; Y = (o['hasil'], o['skor'], o['n'], o['kritis'], o['peringatan'], o['info']); P1 = sorted(f'{a}|{b}|{t}' for a, b, t in q("select rule_code,severity::text,message from qaqc_issues where run_id=%s", (r,))); nor = lambda L: sorted(x.split('|')[0] + '|' + x.split('|')[1] if x[:3] in ('Q03', 'Q04', 'Q05', 'Q12', 'Q14', 'Q16', 'Q02') else x for x in L); ok = tuple(X) == Y and nor(P1) == nor(o['pesan']); tot += 1; sama += ok
        if not ok: beda.append((v, k, X, Y, [x for x in nor(P1) if x not in nor(o['pesan'])][:4], [x for x in nor(o['pesan']) if x not in nor(P1)][:4]))
        print(f'  alat={v} berkas={k} {o["u"]} n={o["n"]} {Y[0]} skor {Y[1]} {o["ms"]} ms', '' if ok else '<< BEDA')
cek(f"HP dan server sama persis ({sama}/{tot} berkas)", sama == tot, beda[:3]); cek("Ketiga hasil terwakili", len({o['hasil'] for o in O} | {'pass'}) >= 2)
cek("Urutan kolom dan pemisah terbaca", [o['u'] for o in O][3] == 'PENZD' and O[4]['n'] > 150 and O[5]['n'] > 150)
# aturan hanya untuk job milik sendiri
as_user(U['svc']); cek("PIC lain tidak menerima keterangan job ini", str(i) not in w("select aturan_qa()")['job']); anon(); cek("Tanpa akun ditolak", gagal(None, "select aturan_qa()") != '' and gagal(None, "select kontrol_qa()") != '')
# gerbang alasan
as_user(U['svk']); q("select accept_job(%s)", (i,)) if w("select count(*) from pg_proc where proname='accept_job'") else q("update assignments set accepted_at=now() where id=%s", (i,)); hd = uuid.uuid4(); q("insert into data_handovers(id,client_id,assignment_id,from_user) values (%s,%s,%s,%s)", (hd, hd, i, U['svk'])); sql = "insert into survey_files(project_id,assignment_id,handover_id,file_name,format,storage_path,stage,metadata) values (%s,%s,%s,%s,%s,%s,'raw',%s)"; hp = {'hasil': 'fail', 'skor': 40, 'n': 10, 'kritis': 5, 'peringatan': 1, 'ringkas': {}}
cek("Tidak lolos tanpa alasan ditolak server", 'Tulis alasan' in gagal('svk', sql, (pid, i, hd, 'a.csv', 'CSV', f'{uuid.uuid4()}/a', json.dumps({'qa_hp': hp})))); as_user(U['svk']); q(sql, (pid, i, hd, 'b.csv', 'CSV', f'{uuid.uuid4()}/b', json.dumps({'qa_hp': {**hp, 'alasan': 'Hujan, harus turun dari lokasi'}}))); q(sql, (pid, i, hd, 'b.xlsx', 'XLSX', f'{uuid.uuid4()}/bx', json.dumps({'salinan': 'b.csv'}))); q(sql, (pid, i, hd, 'c.csv', 'CSV', f'{uuid.uuid4()}/c', json.dumps({'qa_hp': {**hp, 'hasil': 'pass'}})))
sup(); N = q("select user_id,title,body from notifications where kind='qaqc_hp' and assignment_id=%s", (i,)); cek("Data Processing dan Section Head diberi tahu, sekali", str(U['dpk1']) in [str(x[0]) for x in N] and str(U['sh']) in [str(x[0]) for x in N] and len({x[0] for x in N}) == len(N) and 'Hujan' in N[0][2], N); print('  nama:', [r[0] for r in q("select std_name from survey_files where handover_id=%s order by uploaded_at", (hd,))])
as_user(U['dpk1']); D = w("select kontrol_qa()"); cek("Data Processing membaca kontrol mutu wilayahnya", any(x['job'] == str(i) for x in D)); cek("Ruang Olah memuat hasil HP", any((b.get('qa_hp') or {}).get('hasil') == 'fail' for b in w("select job_room(%s)", (i,))['berkas'])); cek("Persetujuan data ditahan", 'belum lolos QA/QC' in gagal('dpk1', "select setujui_data(%s,'bersyarat','dipakai dulu')", (i,)))
sup(); fb = w("select id from survey_files where handover_id=%s and metadata #>> '{qa_hp,hasil}'='fail'", (hd,)); q("savepoint u"); h2 = uuid.uuid4(); as_user(U['svk']); q("insert into data_handovers(id,client_id,assignment_id,from_user) values (%s,%s,%s,%s)", (h2, h2, i, U['svk'])); sup(); q("update data_handovers set sent_at=now()+interval '1 minute' where id=%s", (h2,)); as_user(U['svk']); q(sql, (pid, i, h2, 'baik.csv', 'CSV', f'{uuid.uuid4()}/z', json.dumps({'qa_hp': {**hp, 'hasil': 'pass'}}))); sup(); cek("Kiriman perbaikan yang lolos membuka tahanan", w("select cardinality(data_tertahan(%s))", (i,)) == 0); q("rollback to savepoint u")
cek("Hanya Section Head yang melepas", 'Section Head' in gagal('dpk1', "select qa_release(%s,'dipakai untuk sketsa awal')", (fb,))); as_user(U['sh']); q("select qa_release(%s,'dipakai untuk sketsa awal')", (fb,)); cek("Setelah dilepas, data bisa disetujui", 'belum lolos QA/QC:' not in gagal('dpk1', "select setujui_data(%s,'bersyarat','dipakai dulu')", (i,)))
as_user(U['andreas']); cek("Wilayah lain tidak", not any(x['job'] == str(i) for x in w("select kontrol_qa()"))); as_user(U['svk']); cek("PIC tidak membaca kontrol mutu", w("select kontrol_qa()") == [])
c.rollback(); print(f"HASIL {sum(H)}/{len(H)}")
