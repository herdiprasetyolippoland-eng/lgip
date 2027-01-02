"""Mengukur waktu baca layar utama terhadap database uji, per peran, lewat aturan akses yang sama dengan aplikasi. Pakai: uji_beban.py <url> [keluaran.json]"""
import sys, json, time, statistics as st, psycopg
c = psycopg.connect(sys.argv[1], autocommit=True); o = lambda s, *a: c.execute(s, a).fetchone()[0]
U = {"Section Head": o("select id from profiles where role in ('admin','team_leader') and active order by role desc limit 1"), "Data Processing": o("select id from profiles p where role='data_processor' and active order by (select count(*) from processing_reports r where r.submitted_by=p.id) desc limit 1"), "PIC": o("select id from profiles p where role='surveyor' and active order by (select count(*) from assignments a where a.assigned_to=p.id) desc limit 1"), "Head": o("select id from profiles where role='head_geodetic' and active limit 1")}
LOC = o("select location_id from assignments where location_id is not null group by 1 order by count(*) desc limit 1"); JOB = o("select assignment_id from rantai order by assignment_id limit 1"); KT = {"Section Head", "Data Processing", "Head"}; SM = {"Section Head", "Data Processing", "PIC"}
L = [("Beranda Portal: keputusan", "select keputusan_daftar()", {"Section Head"}), ("Job aktif", "select job_aktif()", KT | SM), ("Papan job", "select * from v_job_board where status in ('planned','in_progress','returned','submitted') order by due_date limit 500", KT | SM), ("Ruang job", "select job_rooms()", SM), ("Jalur otomatis satu job", "select rantai_rinci(%(job)s)", SM), ("Kabar, 50 terbaru", "select * from notifications order by created_at desc limit 50", KT | SM), ("Berkas terbaru, 50", "select * from survey_files order by uploaded_at desc limit 50", SM),
  ("Repository: semua blok", "select katalog_daftar()", KT), ("Repository: satu blok", "select katalog_blok(%(loc)s)", KT), ("Telusur satu job", "select telusur('job',%(job)s::text)", KT), ("Dashboard pimpinan", "select dashboard_pimpinan()", {"Section Head", "Head"}), ("Beban kerja empat minggu", "select prakiraan_beban(4)", {"Section Head", "Head"}), ("Laporan triwulan", "select laporan_triwulan(date_trunc('quarter',current_date)::date)", {"Section Head", "Head"}),
  ("Ringkasan konstruksi", "select konstruksi_ringkas()", KT), ("Infrastruktur per ruas", "select ruas_daftar(%(loc)s)", SM), ("Serah terima lahan dan as-built", "select serah_data(%(loc)s)", SM), ("Ringkasan landbank", "select landbank_daftar()", KT), ("Dampak gambar", "select dampak_gambar()", KT), ("Lembar kajian", "select kajian_blok(%(loc)s)", KT), ("Berita acara", "select ba_daftar('{}')", KT | SM), ("HP: daftar blok", "select hp_blok(null)", KT | SM), ("HP: satu blok", "select hp_blok(%(loc)s)", KT | SM), ("KPI bulan ini", "select * from v_kpi_person_month where bulan=date_trunc('month',current_date)::date", {"Section Head", "Head"}), ("Jejak audit, 100", "select * from audit_log order by at desc limit 100", {"Section Head"})]
H = []
for nama, s, peran in L:
    for p in peran:
        v, g = [], None
        for i in range(4):
            c.execute("begin"); c.execute("select set_config('request.jwt.claim.sub',%s,true), set_config('request.jwt.claims',%s,true)", (str(U[p]), json.dumps({"sub": str(U[p]), "role": "authenticated"}))); c.execute("set local role authenticated"); c.execute("set local statement_timeout='30s'"); t = time.perf_counter()
            try: c.execute(s, {"loc": LOC, "job": JOB} if "%(" in s else None).fetchall(); v.append((time.perf_counter() - t) * 1000)
            except Exception as e: g = str(e).split("\n")[0][:120]; c.execute("rollback"); break
            c.execute("rollback")
        H.append({"layar": nama, "peran": p, "ms": round(st.median(v)) if v else None, "galat": g})
t = time.perf_counter(); c.execute("select indikator_hitung()"); H.append({"layar": "Hitung ulang indikator tiap malam", "peran": "sistem", "ms": round((time.perf_counter() - t) * 1000), "galat": None})
H.sort(key=lambda x: -(x["ms"] or 1e9))
for h in H[:int(sys.argv[3]) if len(sys.argv) > 3 else 200]: print(f"{h['ms'] if h['ms'] is not None else '-':>7} ms  {h['layar']}, {h['peran']}" + (f"  GALAT {h['galat']}" if h["galat"] else ""))
if len(sys.argv) > 2 and sys.argv[2] != "-": json.dump(H, open(sys.argv[2], "w"))
