"""Uji kontrak antar-modul: tiap panggilan rpc, tabel, dan kolom di Portal dan Android harus ada di database, berizin, dan bernama parameter sama."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from lgip_worker.core import Config  # noqa: E402
import glob, re
import psycopg
c=psycopg.connect(Config().db_url); os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")); F={}
for n,a,d,g in c.execute("select proname,coalesce(proargnames[1:pronargs],'{}'::text[]),pronargdefaults,has_function_privilege('authenticated',oid,'execute') or has_function_privilege('anon',oid,'execute') from pg_proc where pronamespace='public'::regnamespace"): F.setdefault(n,[]).append((list(a),d,g))
T={n:set(k) for n,k in c.execute("select table_name,array_agg(column_name::text) from information_schema.columns where table_schema='public' group by 1")}
nr=nt=nk=0; X=[]
for f in glob.glob('web/*.js')+['web/index.html','web/permintaan.html']+glob.glob('field/www/*.js')+['field/www/index.html']:
    t=open(f).read()
    for m in re.finditer(r"\.rpc\(\s*'(\w+)'\s*(,\s*\{([^{}]*)\})?",t):
        nr+=1; n=m[1]
        if n not in F: X.append((f,'fungsi tidak ada',n)); continue
        if not any(z[2] for z in F[n]): X.append((f,'tanpa izin',n))
        if m[3] is not None and '...' not in m[3]:
            k={x.strip().split(':')[0].strip() for x in re.split(r',(?![^(\[]*[)\]])',m[3]) if re.match(r'\s*\w+\s*(:|$)',x)}
            if not any(k<=set(z[0]) for z in F[n]): X.append((f,'parameter',n,k-set(F[n][0][0])))
            elif not any(k<=set(z[0]) and set(z[0][:len(z[0])-z[1]])<=k for z in F[n]): X.append((f,'parameter wajib kurang',n,m[3][:80]))
    for m in re.finditer(r"\.from\(\s*'(\w+)'\s*\)(?:\.select\(\s*'([^'()]*)')?",t):
        if m[1] in('raw-survey','processed','field-photos','deliverables','reference'): continue
        nt+=1
        if m[1] not in T: X.append((f,'tabel tidak ada',m[1])); continue
        for k in (m[2] or '').split(','):
            k=k.strip().split(':')[-1].split('::')[0]
            if re.fullmatch(r'\w+',k): nk+=1; (k in T[m[1]]) or X.append((f,'kolom',m[1],k))
print('rpc',nr,'tabel',nt,'kolom',nk); [print(x) for x in X]
ok = not X and nr > 250 and nt > 450
print(("  LULUS " if ok else "  GAGAL ") + f"Kontrak Portal, Android, dan database cocok: {nr} rpc, {nt} tabel, {nk} kolom")
sys.exit(0 if ok else 1)
