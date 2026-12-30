"""Uji v1.3.1: matriks hak akses peran x wilayah untuk fungsi dan tabel v1.3.x, dan QA/QC Q14 Q15 (rollback)."""
import os
src = open(os.path.join(os.path.dirname(__file__), "arsip", "test_v061.py")).read(); exec(compile(src[:src.index('S1 = lambda')], 'h', 'exec'))
H = []
def cek(n, x): H.append(x); print('LULUS' if x else 'GAGAL', n)
def coba(u, s, a=()):
    as_user(U[u]); q("savepoint z")
    try: r = q(s, a); q("release savepoint z"); return r
    except Exception as e: q("rollback to savepoint z"); return None
def bikin(u, blok):
    as_user(U['sh']); i = uuid.uuid4(); q("insert into assignments(id,title,object_name,job_type,category,assigned_to,location_id,target_area_ha,work_date,due_date) values (%s,'Uji akses','Uji','topografi','lapangan',%s,%s,1,'2026-12-20','2026-12-30')", (i, U[u], L[blok])); return i
J = {'svk': bikin('svk', 'CRESTWD'), 'svc': bikin('svc', 'HWBPWK')}
WIL = {'svk': {'sh', 'hm', 'dpk1', 'svk'}, 'svc': {'sh', 'hm', 'khafidin', 'svc'}}; ALL = ['sh', 'hm', 'dpk1', 'khafidin', 'andreas', 'svk', 'svk2', 'svc', 'ask', 'ask2']
for p, j in J.items():
    for f in ('data_kerja', 'hasil_job', 'job_room', 'job_result'):
        o = {u for u in ALL if coba(u, f"select {f}(%s)", (j,)) is not None}; cek(f"{f} job {p}: hanya {sorted(WIL[p])}", o == WIL[p])
    dp = {'svk': 'dpk1', 'svc': 'khafidin'}[p]
    def tulis(s, a): 
        o = set()
        for u in ALL:
            sup(); q("savepoint y")
            if coba(u, s, a) is not None: o.add(u)
            sup(); q("rollback to savepoint y")
        return o
    cek(f"spesifikasi job {p}: Section Head dan Data Processing wilayahnya", tulis("select set_spek(%s,'{\"skala\":\"1:500\"}')", (j,)) == {'sh', dp})
    cek(f"tahan job {p}: PIC dan Section Head", tulis("select hold_job(%s,true,'uji akses')", (j,)) == {'sh', p})
    for t, k in (('assignments', 'id'), ('job_input', 'assignment_id'), ('job_isu', 'assignment_id')):
        o = {u for u in ALL if coba(u, f"select 1 from {t} where {k}=%s", (j,))}; cek(f"tabel {t} job {p}: tidak bocor", o <= WIL[p])
    cek(f"tulis langsung job_input {p} ditolak", tulis("insert into job_input(assignment_id,jenis,nama_asli,bucket,path) values (%s,'gambar','x.dwg','processed','x')", (j,)) == set())
for u in ALL:
    n = coba(u, "select jsonb_array_length(tugas_data_kerja()) n"); cek(f"daftar data kerja {u}", (n[0]['n'] > 0) == (u in ('sh', 'dpk1', 'khafidin')))
for f, ok in (("kesehatan_sistem()", {'sh'}), ("opsi_baru('object','Uji akses',null,'ukur')", {'sh'}), ("rekap_data()", {'sh', 'hm', 'dpk1', 'khafidin', 'andreas', 'dpk2'})): cek(f"{f} hanya {sorted(ok & set(ALL))}", tulis(f"select {f}", ()) == ok & set(ALL))
cek("KPI asisten hanya untuk penilai", {u for u in ALL if (coba(u, "select kpi_asisten('2026-12-01') x") or [{'x': None}])[0]['x']} <= {'sh', 'hm'})
sup(); cek("anon tidak bisa menjalankan fungsi", q("select count(*) n from pg_proc p join pg_namespace n on n.oid=p.pronamespace where nspname='public' and has_function_privilege('anon',p.oid,'execute') and prosecdef and p.proname not in ('permintaan_buka','kirim_permintaan','cek_permintaan','jaga_versi','versi_android','kendali_buka') and prorettype<>'trigger'::regtype and not exists(select 1 from pg_depend d where d.objid=p.oid and d.deptype='e')")[0]['n'] == 0)
d = q("select pg_get_functiondef('run_qaqc(uuid)'::regprocedure) x")[0]['x']; cek("Q14, Q15 dan penyaring xx aktif", all(x in d for x in ('Q14_LINE_CONTROL', 'Q15_ATTR_MISSING', 'ab-xx')))
c.rollback(); print(f"HASIL {sum(H)}/{len(H)}")
