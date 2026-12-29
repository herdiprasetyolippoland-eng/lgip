"""Uji v2.9.0: buku migrasi, sidik skema, tahap baku, peristiwa job (pencatatan, lama tahap, akses, tidak menggagalkan pekerjaan), indeks kunci asing, kamus data (rollback)."""
import os, uuid, sys, json
import psycopg
src = open(os.path.join(os.path.dirname(__file__), "test_v051.py")).read().split('J = {}; as_user(U["sh"])')[0].replace('"KWC"', '"LKC"')
exec(src)
def anon(): q("reset role"); q("select set_config('request.jwt.claim.sub','',true)"); q("set local role anon")
# ---- buku migrasi dan sidik ----
sup(); n = one("select count(*) from skema_migrasi"); check("Buku migrasi memuat skrip lama dan skrip 58", n >= 55 and one("select dijalankan_at is not null from skema_migrasi where nomor = 58") and one("select count(*) from skema_migrasi where nomor < 58 and sha256 ~ '^[0-9a-f]{64}$'") == one("select count(*) from skema_migrasi where nomor < 58") >= 54, n)
as_user(U["sh"]); a = one("select count(*) from skema_migrasi"); x = fails("insert into skema_migrasi(nomor, berkas) values (999,'x')"); y = fails("update skema_migrasi set catatan='x' where nomor=58 returning nomor"); z = fails("select catat_migrasi(999,'x','y')")
check("Section Head membaca buku migrasi, tetapi tidak bisa mengubahnya dari aplikasi", a == n and x != "" and z != "", (a, x, y, z))
as_user(U["dpk1"]); a = one("select count(*) from skema_migrasi"); anon(); x = fails("select count(*) from skema_migrasi"); sup(); check("Peran lain dan tamu tidak membaca buku migrasi", a == 0 and x != "", (a, x))
s1 = one("select skema_sidik()"); s2 = one("select skema_sidik()"); as_user(U["sh"]); x = fails("select skema_sidik()"); sup()
check("Sidik skema tetap untuk skema yang sama, semua tabel ber-RLS, dan tidak bisa dipanggil dari aplikasi", s1 == s2 and s1["tabel_tanpa_rls"] == 0 and len(s1["sidik_fungsi"]) == 32 and x != "", (s1, x))
q("savepoint k"); q("create table uji_sidik (id int)"); s3 = one("select skema_sidik()"); q("rollback to savepoint k"); check("Sidik berubah bila skema berubah, dan tabel tanpa RLS terhitung", s3["sidik_kolom"] != s1["sidik_kolom"] and s3["tabel_tanpa_rls"] == 1, s3)
# ---- tahap baku ----
L7 = ['sh_usulan','pic_terima','pic_ukur','pic_hold','pic_kirim','pic_ulang','dp_terima','dp_cek','dp_olah','dp_perbaiki','dp_kerja','dp_ajukan','sh_olah','pic_ajukan','sh_selesai','dp_publish','selesai','batal']
tanpa = [l for l in L7 if one("select tahap_dari_langkah(%s)", (l,)) is None]; ganda = one("select count(*) from (select unnest(langkah) l from ref_tahap group by 1 having count(*) > 1) x")
check("Setiap langkah aplikasi masuk tepat satu tahap baku, dan tiap tahap punya padanan kode status", not tanpa and ganda == 0 and one("select count(*) from ref_tahap where status_kode is null") == 0 and one("select count(*) from ref_tahap") == 13, (tanpa, ganda))
# ---- peristiwa job ----
as_user(U["sh"])
wo = one("insert into work_orders(title,requesting_division,requester_name,reference_no,location_id) values ('wo peristiwa','LAC','B','WP',%s) returning id", (L["CRESTWD"],))
j = uuid.uuid4(); q("insert into assignments(id,title,object_name,job_type,assigned_to,location_id,target_area_ha,due_date,work_order_id) values (%s,'job peristiwa','x','topografi',%s,%s,1,'2030-12-30',%s)", (j, U["svk"], L["CRESTWD"], wo))
E1 = q("select ke_langkah, ke_tahap, dari_langkah, oleh, sumber from job_peristiwa where assignment_id=%s order by id", (j,)); l1 = one("select step from v_job_board where id=%s", (j,))
check("Job baru menghasilkan satu peristiwa dengan langkah, tahap dan pelakunya", len(E1) == 1 and E1[0]["ke_langkah"] == l1 and E1[0]["ke_tahap"] == one("select tahap_dari_langkah(%s)", (l1,)) and E1[0]["oleh"] == U["sh"] and E1[0]["dari_langkah"] is None, (E1, l1))
q("update assignments set description='ubah yang tidak memindah tahap' where id=%s", (j,)); check("Perubahan yang tidak memindah tahap tidak menambah peristiwa", one("select count(*) from job_peristiwa where assignment_id=%s", (j,)) == 1)
terima(); as_user(U["sh"]); l2 = one("select step from v_job_board where id=%s", (j,)); sup(); E2 = q("select ke_langkah, dari_langkah, dari_tahap, ke_tahap from job_peristiwa where assignment_id=%s order by id", (j,))
check("Perpindahan langkah tercatat berurutan dari langkah sebelumnya", l2 != l1 and len(E2) == 2 and E2[1]["ke_langkah"] == l2 and E2[1]["dari_langkah"] == l1 and E2[1]["dari_tahap"] == E2[0]["ke_tahap"], (l1, l2, E2))
D = q("select tahap, jam, sedang_berjalan from v_job_lama_tahap where assignment_id=%s order by mulai", (j,)); as_user(U["svk"]); R = one("select riwayat_tahap(%s)", (j,)); as_user(U["svc"]); R2 = one("select riwayat_tahap(%s)", (j,)); n2 = one("select count(*) from job_peristiwa where assignment_id=%s", (j,))
check("Lama tiap tahap terhitung; PIC job membaca riwayatnya; petugas tim lain tidak", len(D) == 2 and D[0]["sedang_berjalan"] is False and D[1]["sedang_berjalan"] is True and len(R) == 2 and R[0]["nama"] and R2 is None and n2 == 0, (D, R, R2, n2))
as_user(U["svk"]); x = fails("insert into job_peristiwa(assignment_id, ke_langkah) values (%s,'selesai')", (j,)); y = fails("update job_peristiwa set ke_langkah='selesai' where assignment_id=%s returning id", (j,)); z = fails("delete from job_peristiwa where assignment_id=%s returning id", (j,))
as_user(U["sh"]); x2 = fails("insert into job_peristiwa(assignment_id, ke_langkah) values (%s,'selesai')", (j,)); z2 = fails("delete from job_peristiwa where assignment_id=%s returning id", (j,)); anon(); x3 = fails("select count(*) from job_peristiwa"); sup()
check("Peristiwa tidak bisa ditulis, diubah atau dihapus dari aplikasi oleh siapa pun; tamu tidak membaca", all([x, y, z, x2, z2, x3]) and one("select count(*) from job_peristiwa where assignment_id=%s", (j,)) == 2, (x, y, z, x2, z2, x3))
as_user(U["sh"]); q("select batal_job(%s,'uji peristiwa batal')", (j,)); sup(); e = q("select ke_langkah, ke_tahap from job_peristiwa where assignment_id=%s order by id desc limit 1", (j,))[0]
check("Membatalkan job tercatat sebagai tahap batal", e["ke_langkah"] == "batal" and e["ke_tahap"] == "batal", e)
as_user(U["sh"]); q("select pulih_job(%s)", (j,)); sup(); e = q("select ke_langkah, dari_langkah from job_peristiwa where assignment_id=%s order by id desc limit 1", (j,))[0]; check("Memulihkan job tercatat kembali ke langkahnya", e["dari_langkah"] == "batal" and e["ke_langkah"] != "batal", e)
# pencatatan yang rusak tidak menggagalkan pekerjaan
q("savepoint r"); q("alter table job_peristiwa add constraint uji_rusak check (ke_langkah = 'tidak mungkin') not valid"); as_user(U["sh"])
j2 = uuid.uuid4(); x = fails("insert into assignments(id,title,object_name,job_type,assigned_to,location_id,target_area_ha,due_date,work_order_id) values (%s,'job saat pencatatan rusak','x','topografi',%s,%s,1,'2030-12-30',%s)", (j2, U["svk"], L["CRESTWD"], wo))
ada = one("select count(*) from assignments where id=%s", (j2,)); sup(); np = one("select count(*) from job_peristiwa where assignment_id=%s", (j2,)); q("rollback to savepoint r")
check("Bila pencatatan peristiwa gagal, job tetap tersimpan", x == "" and ada == 1 and np == 0, (x, ada, np))
as_user(U["sh"]); j3 = uuid.uuid4(); q("insert into assignments(id,title,object_name,job_type,assigned_to,location_id,target_area_ha,due_date,work_order_id) values (%s,'job dihapus','x','topografi',%s,%s,1,'2030-12-30',%s)", (j3, U["svk"], L["CRESTWD"], wo))
q("select batal_job(%s,'uji hapus peristiwa')", (j3,)); x = fails("select hapus_job(%s,'uji hapus peristiwa')", (j3,)); sup(); check("Job yang dihapus membawa serta peristiwanya", x == "" and one("select count(*) from job_peristiwa where assignment_id=%s", (j3,)) == 0, x)
check("Tidak ada job tanpa peristiwa awal", one("select count(*) from assignments a where not exists (select 1 from job_peristiwa p where p.assignment_id = a.id) and exists (select 1 from v_job_board b where b.id = a.id)") == 0)
# ---- indeks kunci asing ----
tanpa = q("select c.conrelid::regclass::text t, c.conname from pg_constraint c where c.contype='f' and c.connamespace='public'::regnamespace and not exists (select 1 from pg_index i where i.indrelid=c.conrelid and i.indkey[0] = c.conkey[1])")
check("Semua kunci asing punya indeks yang diawali kolomnya", not tanpa, tanpa)
# ---- kamus data ----
as_user(U["sh"]); K = one("select kamus_data()"); as_user(U["svk"]); K2 = one("select kamus_data()"); anon(); x = fails("select kamus_data()"); sup()
kosong = [t["tabel"] for t in K if not t["arti"]]; kol = sum(len(t["kolom"]) for t in K); berarti = sum(1 for t in K for c in t["kolom"] if c["arti"])
check("Kamus data: semua tabel punya arti; kolom berikut tipe, wajib dan rujukannya; hanya untuk SH, Head, DP", len(K) >= 95 and not kosong and kol > 1000 and berarti > 480 and any(c["rujuk"] == "assignments" for t in K if t["tabel"] == "job_peristiwa" for c in t["kolom"]) and K2 == [] and x != "", (len(K), kosong, kol, berarti, K2, x))
print("  kolom berarti: %d dari %d" % (berarti, kol))
c.rollback(); print("HASIL v2.9.0: %d/%d uji lulus" % (N[0], sum(N))); sys.exit(N[1] > 0)
