"""LGIP v0.9.1 — lokasi blok, posisi job aktif, peringatan otomatis."""
import sys, uuid, json, psycopg
_f = __file__; __file__ = _f.replace("test_v091", "test_v090"); exec(open(__file__).read().split("sup(); al = [")[0]); __file__ = _f
def loc(c): sup(); return q("select lat, lon, titik_sumber s from ref_location where code=%s and kind<>'umum'", (c,))[0]
def titik(u, c, la, lo, s="peta"): as_user(U[u]); return "select set_titik(%s::jsonb,%s)", (json.dumps([{"id": str(L[c]), "lat": la, "lon": lo}]), s)
def alerts(rule): sup(); q("update alerts set last_seen_at=last_seen_at-interval '1 minute' returning 1"); one("select generate_alerts()"); return q("select title, detail, responsible_id r, entity_id e, status::text s from alerts where rule_code=%s and status<>'resolved'", (rule,))
def n_notif(u): sup(); return one("select count(*) from notifications where user_id=%s and kind='peringatan'", (U[u],))
sup(); al = [str(r["id"]) for r in q("select id from equipment where region_id=(select region_id from profiles where id=%s) and equipment_usable(id) order by code limit 2", (U["svk"],))]; akode = one("select code from equipment where id=%s", (al[0],))
q("update alerts set status='resolved' returning 1")
# lokasi blok
check("Perkiraan ditandai", loc("CESSENCE")["s"] == "perkiraan")
as_user(U["svk"]); check("PIC tidak mengisi titik", "Section Head" in fails(*titik("svk", "CRESTWD", -6.27, 106.58)))
check("Koordinat terbalik ditolak", "Indonesia" in fails(*titik("sh", "CRESTWD", 106.58, -6.27)))
as_user(U["dpk1"]); vis = {r["id"] for r in q("select visible_locations() id")}; luar = [c for c, i in L.items() if i not in vis]; dalam = "CRESTWD" if L["CRESTWD"] in vis else None
check("Data uji: CRESTWD wilayah DPK1", dalam, len(vis))
if luar: check("DP di luar wilayah ditolak", "wilayah" in fails(*titik("dpk1", luar[0], -6.27, 106.58)), luar[0])
B = None; as_user(U["dpk1"]); one(*titik("dpk1", "CRESTWD", -6.27, 106.58)); check("DP mengisi titik", loc("CRESTWD") == {"lat": -6.27, "lon": 106.58, "s": "peta"}, loc("CRESTWD"))
check("DP tidak mengganti titik pasti", "Section Head" in fails(*titik("dpk1", "CRESTWD", -6.28, 106.58))); one(*titik("sh", "CRESTWD", -6.271, 106.581)); check("SH mengganti", loc("CRESTWD")["lat"] == -6.271)
as_user(U["dpk1"]); D = one("select blok_lokasi()"); check("DP melihat blok wilayahnya saja", {uuid.UUID(x["id"]) for x in D} <= vis and len(D) > 0, len(D)); as_user(U["svk"]); check("PIC tidak melihat daftar", one("select blok_lokasi()") == [])
as_user(U["sh"]); S = one("select blok_lokasi()"); check("SH melihat semua blok", len(S) == (sup() or one("select count(*) from ref_location where kind<>'umum' and active and status='baku'")), len(S))
# job aktif
j = job("topografi", "lapangan", "svk", ["ask"])
def ci(u, la, lo, kind="check_in", acc=10): sup(); q("insert into field_checkins(client_id,user_id,assignment_id,kind,at,geom,accuracy_m) values (gen_random_uuid(),%s,%s,%s,clock_timestamp(),st_setsrid(st_makepoint(%s,%s),4326),%s) returning 1", (U[u], j, kind, lo, la, acc))
def aktif(): as_user(U["sh"]); return next(x for x in one("select job_aktif()") if x["id"] == str(j))
cat("svk", assignment_id=j, jenis="mulai", alat=[al[0]], estimasi="2030-01-05"); x = aktif(); check("Tanpa check-in: posisi blok", x["titik"] == "blok" and x["lat"] == -6.271, x)
ci("svk", -6.80, 107.5); x = aktif(); check("Check-in jauh: pin tetap di blok, jarak dilaporkan", x["titik"] == "blok" and x["jauh_km"] > 50 and x["di_lokasi"] == 0, x)
ci("ask", -6.2712, 106.5812); x = aktif(); check("Check-in dekat dipakai", x["titik"] == "check-in" and x["di_lokasi"] == 1 and x["lat"] == -6.2712, x)
as_user(U["sh"]); u = next(b for b in one("select blok_lokasi()") if b["kode"] == "CRESTWD")["usulan"]; check("Usulan hanya dari check-in dekat", u and u["n"] == 1 and u["lat"] == -6.2712, u)
sup(); q("update ref_location set lat=null, lon=null, titik_sumber=null where code='CRESTWD' returning 1"); q("delete from field_checkins where assignment_id=%s returning 1", (j,)); x = aktif(); check("Blok kosong: pusat kawasan", x["titik"] == "kawasan" and x["lat"], x)
# batas proyek -> titik
G = {"type": "MultiPolygon", "coordinates": [[[[106.57, -6.28], [106.58, -6.28], [106.58, -6.27], [106.57, -6.27], [106.57, -6.28]]]]}
as_user(U["sh"]); one("select set_boundary(%s,null,%s::jsonb,4326,'uji.kml')", (L["CRESTWD"], json.dumps(G))); t = loc("CRESTWD"); check("Batas mengisi titik", t["s"] == "batas" and -6.28 < t["lat"] < -6.27, t)
check("Titik di luar batas ditolak", "luar batas" in fails(*titik("sh", "CRESTWD", -6.30, 106.58))); one(*titik("sh", "CRESTWD", -6.2745, 106.572)); sup(); q("update projects set boundary=boundary where id=(select project_id from ref_location where code='CRESTWD') returning 1"); check("Titik manual di dalam batas dipertahankan", loc("CRESTWD")["s"] == "peta")
ci("svk", -6.29, 106.575); check("Di luar batas > 500 m = jauh", aktif()["jauh_km"] == 1.1, aktif())
# A20
check("Belum lewat: tidak ada A20", alerts("A20_EST_LEWAT") == []); sup(); q("update assignments set kerja=jsonb_set(kerja,'{lapangan,est}',to_jsonb((current_date-2)::text)) where id=%s returning 1", (j,)); a0 = n_notif("svk"); A = alerts("A20_EST_LEWAT")
check("A20 ke PIC", len(A) == 1 and A[0]["r"] == U["svk"] and "2 hari" in A[0]["title"], A); check("Notifikasi sekali", n_notif("svk") == a0 + 1 and alerts("A20_EST_LEWAT") and n_notif("svk") == a0 + 1); check("Penanda lewat di peta", aktif()["lewat"] is True)
s0 = n_notif("sh"); sup(); q("update alerts set created_at=now()-interval '2 days' where rule_code='A20_EST_LEWAT' and status='open' returning 1"); one("select escalate_alerts()"); check("Naik ke Section Head setelah 24 jam", n_notif("sh") == s0 + 1, n_notif("sh") - s0)
as_user(U["svk"]); check("PIC melihat peringatannya", one("select count(*) from alerts where rule_code='A20_EST_LEWAT' and status<>'resolved'") == 1); as_user(U["dpk1"]); check("DP melihat peringatan wilayahnya", one("select count(*) from alerts where rule_code='A20_EST_LEWAT' and status<>'resolved'") == 1)
as_user(U["svk2"]); check("PIC lain tidak melihat", one("select count(*) from alerts where rule_code='A20_EST_LEWAT'") == 0)
cat("svk", assignment_id=j, jenis="status", kegiatan="Lanjut", progres=60, estimasi="2030-02-01"); check("Perkiraan baru menutup A20", alerts("A20_EST_LEWAT") == [])
# A21
check("Alat masih dipakai: tidak ada A21", alerts("A21_ALAT_BELUM_KEMBALI") == []); cat("svk", assignment_id=j, jenis="selesai", kegiatan="Selesai"); check("Belum 24 jam: tidak ada A21", alerts("A21_ALAT_BELUM_KEMBALI") == [])
sup(); q("update assignments set kerja=jsonb_set(kerja,'{lapangan,selesai}',to_jsonb((now()-interval '30 hours')::text)) where id=%s returning 1", (j,)); d0 = n_notif("dpk1"); A = alerts("A21_ALAT_BELUM_KEMBALI"); check("A21 menyebut alat dan pemegang", len(A) == 1 and akode in A[0]["title"] and A[0]["r"] == U["svk"], A); check("DP wilayah ikut diberi tahu", n_notif("dpk1") == d0 + 1)
j2 = job("topografi", "lapangan", "svk"); cat("svk", assignment_id=j2, jenis="mulai", alat=[al[0]], estimasi="2030-01-05"); check("Alat dipakai job lain: A21 tutup", alerts("A21_ALAT_BELUM_KEMBALI") == []); sup(); q("delete from equipment_usage where equipment_id=%s returning 1", (al[0],))
# A22
sup(); h = uuid.uuid4(); q("insert into data_handovers(id,project_id,assignment_id,from_user,to_user,sent_at,status,received_at,received_by) values (%s,(select project_id from assignments where id=%s),%s,%s,%s,now()-interval '3 days','diterima',now()-interval '50 hours',%s) returning 1", (h, j, j, U["svk"], U["dpk1"], U["dpk1"])); sup(); q("update data_handovers set status='diterima', received_at=now()-interval '50 hours', received_by=%s where id=%s returning 1", (U["dpk1"], h))
A = alerts("A22_OLAH_BELUM_MULAI"); check("A22 ke Data Processing", len(A) == 1 and A[0]["r"] == U["dpk1"], A); check("A15 tidak menggandakan", alerts("A15_PROCESSING_OVERDUE") == [])
cat("dpk1", assignment_id=j, jenis="mulai", estimasi="2030-01-05"); check("Job Mulai olah menutup A22", alerts("A22_OLAH_BELUM_MULAI") == []); cat("dpk1", assignment_id=j, jenis="selesai", kegiatan="ok"); check("A15: selesai diolah belum dikirim", len(alerts("A15_PROCESSING_OVERDUE")) == 1)
# aturan
as_user(U["dpk1"]); check("DP tidak mengubah aturan", "Section Head" in fails("select set_alert_rule('A21_ALAT_BELUM_KEMBALI',true,48)")); as_user(U["sh"]); q("select set_alert_rule('A21_ALAT_BELUM_KEMBALI',false,48)"); sup(); check("Aturan tersimpan", one("select params->>'hours'||active::text from alert_rules where code='A21_ALAT_BELUM_KEMBALI'") == "48false")
as_user(U["svk"]); check("Mesin peringatan tidak bisa dipanggil pengguna", fails("select generate_alerts_ext_v091()") != "")
c.rollback(); print("HASIL v0.9.1: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
