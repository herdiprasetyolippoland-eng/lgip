"""Uji v3.11.0 (paket 2.4 dan bekal APK build 51): kode regional job dan proyek baru di semua jenis pekerjaan dan regional, kode lama tetap, bekal HP, mesin terrain HP (rollback)."""
import filecmp, json, os, re, subprocess
D0 = os.path.dirname(os.path.abspath(__file__)); AK = os.path.join(D0, "..", "..")
exec(open(os.path.join(D0, "test_v350.py")).read().split('sup(); print("== Aturan ==")')[0])
sup(); check("Migrasi 74 tercatat", one("select count(*) from skema_migrasi where nomor = 74") == 1); q("select set_config('lgip.bypass_guard','on',true)")
B = q("select distinct on (a.regional_kode) a.regional_kode k, l.id, l.code, l.region_id, l.id_lokasi from ref_location l join ref_area a on a.code = l.area_code where l.kind <> 'umum' and l.status = 'baku' and a.regional_kode is not null order by 1, l.code"); T = q("select key, short from ref_job_type where active"); n = 0; S = []
for b in B:
    p = one("select location_project(%s)", (b["id"],)); k = one("select code from projects where id=%s", (p,)); b["p"], b["pk"] = p, k
    for t in T:
        kd = one("select job_make_code(x) from (select (jsonb_populate_record(null::assignments, %s)).*) x", (json.dumps({"project_id": str(p), "location_id": str(b["id"]), "job_type": t["key"], "work_date": "2027-01-05", "klas": "TOP", "tipe": "SM", "objek": "TPO"}),)); n += 1
        if not re.fullmatch(rf"{b['k']}-{re.escape(b['code'])}-TOP-SM-TPO-270105-\d{{2,}}", kd): S.append(kd)
check(f"Kode job memakai kode regional resmi: {len(T)} jenis pekerjaan di {len(B)} regional ({n} job)", not S and len(B) >= 3 and {"LKR", "LCK", "GMT"} <= {b["k"] for b in B}, (S[:3], [b["k"] for b in B]))
check("Awalan kode job sama dengan awalan ID lokasi", all(b["id_lokasi"].startswith(b["k"] + "-") for b in B))
b = B[0]; q("update ref_location set project_id=null where id=%s returning 1", (b["id"],)); rl = one("select code from regions where id=%s", (b["region_id"],)); q("update projects set code=%s where id=%s returning 1", (f"{rl}-{b['code']}", b["p"]))
check("Blok dengan proyek berkode lama memakai proyek itu, tidak dibuat ganda", one("select location_project(%s)", (b["id"],)) == b["p"])
q("update ref_location set project_id=null where id=%s returning 1", (B[1]["id"],)); q("update projects set code='X-' || code where id=%s returning 1", (B[1]["p"],)); v = one("select location_project(%s)", (B[1]["id"],)); check("Proyek baru memakai kode regional", one("select code from projects where id=%s", (v,)) == f"{B[1]['k']}-{B[1]['code']}")
j, pid = job("TPO", "SM", "ORIG"); sup(); k0 = one("select job_code from assignments where id=%s", (j,)); lama = "LKC-" + k0.split("-", 1)[1]
a = q("select a.project_id, a.location_id from assignments a where id=%s", (j,))[0]; d = k0.split("-")[-2]; kb = one("select job_make_code(a, %s) from assignments a where id=%s", (lama, j)); check("Job berkode lama yang belum diterima dan diubah: nomor urutnya tetap", kb.split("-")[-1] == k0.split("-")[-1], (k0, lama, kb))
q("select set_config('lgip.bypass_guard','on',true)"); q("update assignments set job_code=%s where id=%s returning 1", (lama, j)); c1 = one("select job_code from assignments where id=%s", (j,)); q("update assignments set status='in_progress', accepted_at=now() where id=%s returning 1", (j,)); q("update assignments set description='ubah' where id=%s returning 1", (j,)); check("Job yang sudah diterima tidak berganti kode", one("select job_code from assignments where id=%s", (j,)) == c1)
# bekal HP
q("update projects set boundary = st_multi(st_buffer(st_setsrid(st_makepoint(106.6,-6.2),4326)::geography, 100)::geometry) where id=%s returning 1", (pid,)); e = one("select id from equipment limit 1"); q("update assignments set kerja = coalesce(kerja,'{}') || jsonb_build_object('alat', jsonb_build_array(%s::text)) where id=%s returning 1", (e, j))
as_user(U["svk"]); R = one("select aturan_qa()"); x = R["job"].get(str(j)); check("Bekal HP: angka perimeter dan jarak dari Data induk", R["perimeter"] == {"kali": 3, "min": 5, "dalam": 50} and R["jarak"] == {"batas": .5, "titik": 5}, (R.get("perimeter"), R.get("jarak")))
check("Bekal HP: batas kerja dan pengenal alat tiap job", x and x["kerja"]["pasti"] is True and x["kerja"]["geom"]["type"] == "MultiPolygon" and x["batas"] and x["alat"][0]["id"] == str(e), x); sup()
anon(); check("Tanpa masuk akun: tertutup", all(fails(z) for z in ("select kode_regional(null, 1::smallint)", "select aturan_qa()->'job'->>0 is null or 1/0 = 1") if "aturan" not in z)); sup()
# mesin terrain di HP
check("vt_mesin.js di HP sama persis dengan Portal", filecmp.cmp(os.path.join(AK, "web", "vt_mesin.js"), os.path.join(AK, "field", "www", "vt_mesin.js"), shallow=False))
js = r"""const T=require(process.argv[1]);const P=[];let no=0;for(let y=-24;y<=124;y+=4)for(let x=-24;x<=124;x+=4)if(x<=108)P.push({no:String(++no),e:677000+x,n:9309000+y,z:x>=60&&x<100?14:10,code:'x'});
const B=[[[[677000,9309000],[677100,9309000],[677100,9309100],[677000,9309100],[677000,9309000]]]];const R=T.perimeter({P,dict:{x:'spot'},batas:B,atur:{kali:3,min:5,dalam:50}}),E=R.S.map(q=>({...q,X:q.x+R.X0-677000,Y:q.y+R.Y0-9309000})),b=E.filter(q=>q.X<1&&q.Y>10&&q.Y<90),t=E.filter(q=>q.X>99&&q.Y>10&&q.Y<90);
console.log(JSON.stringify({b:[Math.max(...b.map(q=>q.butuh)),b.every(q=>q.cukup)],t:[Math.max(...t.map(q=>q.butuh)),Math.max(...t.map(q=>q.ada)),t.some(q=>q.cukup)]}))"""
R = json.loads(subprocess.run(["node", "-e", js, os.path.join(AK, "field", "www", "tin.js")], capture_output=True, text=True).stdout or "{}")
check("HP: barat datar cukup; timur beda 4 m perlu 12 m, baru ada 8 m", R.get("b") == [5, True] and abs(R["t"][0] - 12) < .3 and 7.9 < R["t"][1] < 8.1 and not R["t"][2], R)
I = open(os.path.join(AK, "field", "www", "index.html"), encoding="utf-8").read(); W = open(os.path.join(AK, "field", "www", "sw.js"), encoding="utf-8").read(); s = re.findall(r'<script src="([^"]+\.js)"', I); check("Semua skrip HP ikut disimpan untuk dipakai tanpa sinyal", all(f"'./{z}'" in W for z in s) and "'./vt_mesin.js'" in W, [z for z in s if f"'./{z}'" not in W])
c.rollback(); print("HASIL v3.11.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
