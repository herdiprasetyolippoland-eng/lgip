"""Membuat data buatan setahun di database UJI: semua job beserta berkas, titik, laporan, persetujuan, dan kabarnya digandakan
ke blok lain dan ditarik mundur sampai dua belas bulan. Hanya boleh jalan di database lokal. Pakai: setahun.py <url> [kali]"""
import sys, psycopg
from psycopg.rows import dict_row
url = sys.argv[1]; K = int(sys.argv[2]) if len(sys.argv) > 2 else 14
if "127.0.0.1" not in url and "/tmp" not in url: sys.exit("Hanya untuk database uji lokal.")
c = psycopg.connect(url, autocommit=True, row_factory=dict_row); q = lambda s, *a: c.execute(s, a).fetchall(); c.execute("set session_replication_role=replica")
INDUK = {"regions", "profiles", "projects", "personnel", "equipment", "software_licenses", "ref_location", "titik_kontrol", "app_setting", "skema_migrasi", "location_scope", "blok_batas", "equipment_calibrations", "leaves", "holidays", "qaqc_rules", "indikator_bulan", "landbank_lembar", "landbank_data"}
T = {r["t"]: r["n"] for r in q("select c.relname t, (xpath('/row/n/text()', query_to_xml('select count(*) n from public.' || quote_ident(c.relname), false, true, '')))[1]::text::bigint n from pg_class c where relkind='r' and relnamespace='public'::regnamespace")}
T = [t for t, n in T.items() if n and t not in INDUK and not t.startswith("ref_")]
FK = q("select conrelid::regclass::text t, confrelid::regclass::text r, (select attname from pg_attribute where attrelid=conrelid and attnum=conkey[1]) k from pg_constraint where contype='f' and connamespace='public'::regnamespace and cardinality(conkey)=1")
KOL = {t: q("select column_name k, data_type d, is_generated g, column_default v, is_identity i from information_schema.columns where table_schema='public' and table_name=%s order by ordinal_position", t) for t in T}
UN = {t: {x["k"] for x in q("select distinct a.attname k from pg_index i join pg_attribute a on a.attrelid=i.indrelid and a.attnum=any(i.indkey) where i.indrelid=%s::regclass and (i.indisunique) and format_type(a.atttypid,null) in ('text','character varying')", "public." + t)} for t in T}
PKU = {t for t in T if any(k["k"] == "id" and k["d"] == "uuid" for k in KOL[t])}
# blok tujuan: satu project buatan tiap blok supaya beban tersebar seperti keadaan nyata
KJ = ",".join(f'"{r["k"]}"' for r in q("select column_name k from information_schema.columns where table_schema='public' and table_name='projects' and is_generated='NEVER' order by ordinal_position"))
c.execute("insert into projects (" + KJ + ") select " + KJ + """ from (select (jsonb_populate_record(null::projects, to_jsonb(p) || jsonb_build_object('id', md5('prj' || l.id)::uuid, 'code', left('UB-' || l.code, 20), 'name', l.name, 'region_id', l.region_id))).* from ref_location l, (select * from projects where id in (select project_id from assignments) limit 1) p where l.project_id is null and l.kind <> 'umum') z on conflict do nothing""")
c.execute("update ref_location l set project_id=md5('prj' || l.id)::uuid where project_id is null and kind <> 'umum' and exists (select 1 from projects where id=md5('prj' || l.id)::uuid)")
c.execute("create temp table sasaran as select row_number() over (order by md5(id::text)) - 1 no, id loc, project_id prj, count(*) over () n from ref_location where project_id is not null and kind <> 'umum' and active")
c.execute("create temp table asal as select id, project_id prj, location_id loc from assignments")
tot = 0
for t in T:
    isi, kol = [], []
    for k in KOL[t]:
        n, d = k["k"], k["d"]
        if k["g"] == "ALWAYS": continue
        if n == "id" and t not in PKU:
            if k["i"] == "YES" or "nextval" in (k["v"] or ""): continue
        kol.append(f'"{n}"'); r = next((f["r"] for f in FK if f["t"] == t and f["k"] == n), None); x = f'a."{n}"'
        if n == "id" and t in PKU or r in PKU: isi.append(f"md5({x}::text || '/' || g)::uuid")
        elif r == "projects" or n == "project_id": isi.append(f"case when {x} is null then null else s.prj end")
        elif r == "ref_location" or n == "location_id": isi.append(f"case when {x} is null then null else s.loc end")
        elif n in ("entity_id", "ref_id", "sumber_id", "client_id", "assignment_id", "objek_id") and d == "uuid": isi.append(f"md5({x}::text || '/' || g)::uuid")
        elif d == "ARRAY" and any(z in n for z in ("file", "petak", "berkas")) : isi.append(f"case when {x} is null then null else array(select md5(z::text || '/' || g)::uuid from unnest({x}) z) end" if q("select udt_name u from information_schema.columns where table_name=%s and column_name=%s", t, n)[0]["u"] == "_uuid" else x)
        elif n in ("storage_path", "path"): isi.append(f"{x} || '-' || g")
        elif (t, n) == ("ba_terbit", "kode"): isi.append(f"upper(translate(left(md5({x} || g), 12), 'ilou', '1234'))")
        elif n in UN[t] and not any(f["t"] == t and f["k"] == n for f in FK): isi.append(f"{x} || '-' || g" if n not in ("kind", "jenis", "item", "tahap", "fase", "grup", "status", "stage", "fungsi") else x)
        elif d in ("timestamp with time zone", "date"): isi.append(f"({x} - (g * {360 // K} || ' days')::interval)" + ("::date" if d == "date" else ""))
        else: isi.append(x)
    try: n = c.execute(f"insert into public.{t} ({','.join(kol)}) select {','.join(isi)} from public.{t} a cross join generate_series(1,{K}) g join sasaran s on s.no = (g * 7 + {abs(hash('b')) % 1}) % s.n on conflict do nothing").rowcount; tot += n
    except Exception as e: print("lewati", t, str(e).split("\n")[0][:140])
# pekerjaan yang sudah lewat dua bulan dianggap selesai seluruhnya, seperti keadaan nyata
c.execute("update survey_files set stage='approved' where stage in ('processed','validated') and uploaded_at < now() - interval '60 days'")
c.execute("set session_replication_role=origin")
# titik tambahan sampai setengah juta: kerapatan survei topografi setahun
n = q("select count(*) n from survey_points")[0]["n"]
if n < 500000:
    KP = [f'"{k["k"]}"' for k in KOL["survey_points"] if k["g"] != "ALWAYS" and not (k["k"] == "id")]; c.execute("set session_replication_role=replica")
    c.execute(f"insert into survey_points ({','.join(KP)}) select {','.join('p.' + k if k not in (chr(34) + 'point_no' + chr(34),) else 'p.point_no || ' + chr(39) + '/' + chr(39) + ' || g' for k in KP)} from survey_points p cross join generate_series(1,{500000 // max(n, 1)}) g on conflict do nothing"); c.execute("set session_replication_role=origin")
# turunan yang induknya tidak ikut digandakan dibuang, supaya hubungannya utuh seperti data sungguhan
c.execute("set session_replication_role=replica")
for _ in range(5):
    n = 0
    for f in q("select conrelid::regclass::text t, confrelid::regclass::text r, (select attname from pg_attribute where attrelid=conrelid and attnum=conkey[1]) k, (select attname from pg_attribute where attrelid=confrelid and attnum=confkey[1]) p from pg_constraint where contype='f' and connamespace='public'::regnamespace and cardinality(conkey)=1"): n += c.execute(f"delete from {f['t']} a where a.\"{f['k']}\" is not null and not exists (select 1 from {f['r']} b where b.\"{f['p']}\" = a.\"{f['k']}\")").rowcount
    if not n: break
c.execute("set session_replication_role=origin"); c.execute("vacuum analyze"); print("baris ditambah", tot); print({r["t"]: r["n"] for r in q("select relname t, n_live_tup n from pg_stat_user_tables where schemaname='public' and n_live_tup>2000 order by 2 desc")}); print(q("select pg_size_pretty(pg_database_size(current_database())) ukuran, (select count(*) from assignments) job, (select count(distinct location_id) from assignments) blok, (select min(work_date) from assignments) dari")[0])
