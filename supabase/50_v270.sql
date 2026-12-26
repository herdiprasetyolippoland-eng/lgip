-- =====================================================================
-- LGIP v2.7.0 — TANYA CEPAT
-- Pertanyaan siap pakai untuk manajemen dan Section Head: satu fungsi baca, tanya(kode, saringan),
-- yang mengembalikan kalimat jawaban dan tabel pendukungnya. Tanpa layanan AI dan tanpa biaya;
-- daftar pertanyaan ini kelak menjadi "alat" yang boleh dipanggil asisten AI bila disetujui IT.
-- HANYA MEMBACA. Tidak ada tabel baru, tidak ada data yang diubah. Aman dijalankan ulang.
-- Boleh memanggil: Section Head (dan admin), Head, Executive.
-- Saringan (jsonb, semuanya boleh kosong): tim = kode tim (LKC, CKR, GMTD), bulan = jumlah bulan ke belakang,
--   jenis = kunci jenis pekerjaan (ref_job_type.key).
-- =====================================================================
create or replace function tanya(p_kode text, p jsonb default '{}'::jsonb) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare tim text := nullif(upper(trim(p->>'tim')), ''); bln int := least(greatest(coalesce(nullif(p->>'bulan', '')::int, 0), 0), 36); jns text := nullif(trim(p->>'jenis'), '');
  hari date := (now() at time zone 'Asia/Jakarta')::date; dari date; B jsonb; jwb text; jdl text; K jsonb; hal text; n int; a int; b2 int; c int; d int; nm text; begin
  if auth.uid() is null or not (is_section_head() or has_role('head_geodetic', 'executive')) then raise exception 'Tanya cepat hanya untuk Section Head dan manajemen.'; end if;
  if tim is not null and not exists (select 1 from regions where code = tim) then raise exception 'Tim % tidak dikenal.', tim; end if;
  if jns is not null then select name into nm from ref_job_type where key = jns; if nm is null then raise exception 'Jenis pekerjaan % tidak dikenal.', jns; end if; end if;

  if p_kode = 'job_belum' then
    jdl := 'Pekerjaan survey yang belum selesai'; hal := 'board';
    K := '[["kode","Kode job"],["pekerjaan","Pekerjaan"],["jenis","Jenis"],["tim","Tim"],["pic","PIC"],["status","Status"],["tenggat","Tenggat","tgl"],["lewat_hari","Lewat (hari)","angka"]]';
    select coalesce(jsonb_agg(to_jsonb(x) order by x.tenggat nulls last), '[]'), count(*), count(*) filter (where x.st = 'planned'), count(*) filter (where x.st in ('in_progress', 'returned')), count(*) filter (where x.st = 'submitted'), count(*) filter (where x.lewat_hari > 0)
      into B, n, a, b2, c, d from (
      select s.job_code kode, coalesce(s.object_name, s.title) pekerjaan, jt.name jenis, rg.code tim, pr.full_name pic, s.status::text st,
             case s.status::text when 'planned' then 'Belum mulai' when 'in_progress' then 'Berjalan' when 'submitted' then 'Menunggu tinjauan' when 'returned' then 'Dikembalikan' end || case when s.on_hold then ', ditahan' else '' end status,
             s.due_date tenggat, case when s.due_date < hari then hari - s.due_date end lewat_hari
        from assignments s join ref_job_type jt on jt.key = s.job_type left join projects pj on pj.id = s.project_id left join regions rg on rg.id = pj.region_id left join profiles pr on pr.id = s.assigned_to
       where s.status not in ('approved', 'cancelled') and (tim is null or rg.code = tim) and (jns is null or s.job_type = jns)) x;
    jwb := format('%s pekerjaan belum selesai%s: %s belum mulai, %s berjalan, %s menunggu tinjauan. %s melewati tenggat.', n, coalesce(' di tim ' || tim, ''), a, b2, c, d);

  elsif p_kode = 'job_jenis' then
    if bln = 0 then bln := 6; end if; dari := (hari - make_interval(months => bln))::date; jdl := format('Pekerjaan %s dalam %s bulan terakhir', coalesce(nm, 'semua jenis'), bln); hal := 'arsip';
    K := '[["kode","Kode job"],["pekerjaan","Pekerjaan"],["jenis","Jenis"],["tim","Tim"],["pic","PIC"],["tanggal","Tanggal kerja","tgl"],["status","Status"]]';
    select coalesce(jsonb_agg(to_jsonb(x) order by x.tanggal desc nulls last), '[]'), count(*), count(*) filter (where x.status = 'Selesai') into B, n, a from (
      select s.job_code kode, coalesce(s.object_name, s.title) pekerjaan, jt.name jenis, rg.code tim, pr.full_name pic, coalesce(s.work_date, s.created_at::date) tanggal,
             case s.status::text when 'planned' then 'Belum mulai' when 'in_progress' then 'Berjalan' when 'submitted' then 'Menunggu tinjauan' when 'returned' then 'Dikembalikan' when 'approved' then 'Selesai' end status
        from assignments s join ref_job_type jt on jt.key = s.job_type left join projects pj on pj.id = s.project_id left join regions rg on rg.id = pj.region_id left join profiles pr on pr.id = s.assigned_to
       where s.status <> 'cancelled' and coalesce(s.work_date, s.created_at::date) >= dari and (tim is null or rg.code = tim) and (jns is null or s.job_type = jns)) x;
    jwb := format('%s pekerjaan %s sejak %s%s; %s sudah selesai.', n, coalesce(nm, 'semua jenis'), to_char(dari, 'DD-MM-YYYY'), coalesce(' di tim ' || tim, ''), a);

  elsif p_kode = 'bm_verifikasi' then
    jdl := 'Titik kontrol dan hasil verifikasi terakhir'; hal := 'titik15';
    K := '[["nama","Titik"],["jenis","Jenis"],["tim","Tim"],["blok","Blok"],["tgl_ukur","Diukur","tgl"],["verifikasi","Verifikasi terakhir","tgl"],["hasil","Hasil"],["dh_cm","Selisih datar (cm)","angka"],["dz_cm","Selisih tinggi (cm)","angka"],["kondisi","Kondisi"]]';
    select coalesce(jsonb_agg(to_jsonb(x) order by x.verifikasi desc nulls last, x.nama), '[]'), count(*), count(*) filter (where x.verifikasi is not null), count(*) filter (where x.hasil = 'Di luar toleransi' or x.kondisi <> 'baik') into B, n, a, b2 from (
      select t.nama, upper(t.jenis) jenis, rg.code tim, l.name blok, t.tgl_ukur, (v.at at time zone 'Asia/Jakarta')::date verifikasi,
             case when v.id is null then 'Belum pernah' when v.ok then 'Dalam toleransi' else 'Di luar toleransi' end hasil, v.dh_cm, v.dz_cm, coalesce(v.kondisi, t.kondisi, 'baik') kondisi
        from titik_kontrol t left join regions rg on rg.id = t.region_id left join ref_location l on l.id = t.location_id
        left join lateral (select c2.* from titik_cek c2 where c2.titik_id = t.id order by c2.at desc limit 1) v on true
       where t.aktif and (tim is null or rg.code = tim)) x;
    jwb := format('%s titik kontrol aktif%s: %s sudah diverifikasi, %s belum pernah. %s di luar toleransi atau kondisinya tidak baik.', n, coalesce(' di tim ' || tim, ''), a, n - a, b2);

  elsif p_kode = 'produktivitas' then
    dari := (date_trunc('month', hari) - make_interval(months => bln))::date; jdl := format('Produktivitas tiap PIC Surveyor, %s', to_char(dari, 'MM-YYYY')); hal := 'cc_perf';
    K := '[["pic","PIC Surveyor"],["tim","Tim"],["job","Job","angka"],["job_selesai","Job selesai","angka"],["hari_ukur","Hari ukur","angka"],["titik","Titik terkirim","angka"],["titik_per_hari","Titik per hari","angka"],["luas_ha","Luas dilaporkan (ha)","angka"],["hari_hujan","Hari hujan","angka"]]';
    select coalesce(jsonb_agg(to_jsonb(x) order by x.titik desc, x.pic), '[]'), count(*), coalesce(sum(x.titik), 0), coalesce(sum(x.hari_ukur), 0) into B, n, a, b2 from (
      select pr.full_name pic, rg.code tim, count(distinct s.id) job, count(distinct s.id) filter (where s.status = 'approved') job_selesai,
             count(*) filter (where h.titik_kirim > 0 or h.titik_ketik > 0 or h.luas_ketik > 0) hari_ukur, coalesce(sum(greatest(h.titik_kirim, h.titik_ketik)), 0)::int titik,
             case when count(*) filter (where h.titik_kirim > 0 or h.titik_ketik > 0) > 0 then round(sum(greatest(h.titik_kirim, h.titik_ketik))::numeric / count(*) filter (where h.titik_kirim > 0 or h.titik_ketik > 0), 1) end titik_per_hari,
             round(coalesce(sum(h.luas_ketik), 0), 2) luas_ha, count(*) filter (where h.hujan) hari_hujan
        from profiles pr join regions rg on rg.id = pr.region_id
        left join assignments s on s.assigned_to = pr.id and s.status <> 'cancelled' and s.category = 'lapangan'
        left join lateral (select * from realisasi_harian(s.id) q where q.tgl >= dari and q.tgl < (dari + interval '1 month')::date) h on true
       where pr.role = 'surveyor' and pr.active and (tim is null or rg.code = tim) group by pr.id, pr.full_name, rg.code) x;
    jwb := format('%s PIC Surveyor%s pada %s: %s titik terkirim dalam %s hari ukur.', n, coalesce(' di tim ' || tim, ''), to_char(dari, 'MM-YYYY'), a, b2);

  elsif p_kode = 'banding_permukaan' then
    if bln = 0 then bln := 12; end if; dari := (hari - make_interval(months => bln))::date; jdl := format('Perbandingan permukaan (cut and fill), %s bulan terakhir', bln); hal := 'analisis22';
    K := '[["nama","Perbandingan"],["proyek","Proyek"],["tim","Tim"],["dasar","Permukaan dasar"],["pembanding","Pembanding"],["tanggal","Dihitung","tgl"],["cut_m3","Cut (m3)","angka"],["fill_m3","Fill (m3)","angka"],["net_m3","Selisih (m3)","angka"],["luas_m2","Luas (m2)","angka"]]';
    select coalesce(jsonb_agg(to_jsonb(x) order by x.tanggal desc), '[]'), count(*), coalesce(round(sum(x.cut_m3)), 0), coalesce(round(sum(x.fill_m3)), 0) into B, n, a, b2 from (
      select sc.name nama, pj.code proyek, rg.code tim, s1.name dasar, coalesce(s2.name, case when sc.design_elevation is not null then 'Elevasi rencana ' || sc.design_elevation end) pembanding,
             (sc.created_at at time zone 'Asia/Jakarta')::date tanggal, round(sc.cut_m3, 1) cut_m3, round(sc.fill_m3, 1) fill_m3, round(sc.net_m3, 1) net_m3, round(sc.area_m2) luas_m2
        from surface_comparisons sc join projects pj on pj.id = sc.project_id left join regions rg on rg.id = pj.region_id left join surfaces s1 on s1.id = sc.base_surface_id left join surfaces s2 on s2.id = sc.compare_surface_id
       where sc.created_at >= dari and (tim is null or rg.code = tim)) x;
    jwb := case when n = 0 then format('Belum ada perbandingan permukaan yang dihitung dalam %s bulan terakhir%s. Perbandingan dibuat Data Processing di Olah data, tab Analisis.', bln, coalesce(' di tim ' || tim, ''))
                else format('%s perbandingan permukaan%s: total cut %s m3, fill %s m3.', n, coalesce(' di tim ' || tim, ''), a, b2) end;

  elsif p_kode = 'wo_terbuka' then
    jdl := 'Work Order yang masih terbuka'; hal := 'workorders';
    K := '[["kode","Work Order"],["judul","Judul"],["divisi","Divisi peminta"],["tim","Tim"],["status","Status"],["masuk","Masuk","tgl"],["tenggat","Tenggat","tgl"],["job","Job","angka"],["job_selesai","Job selesai","angka"]]';
    select coalesce(jsonb_agg(to_jsonb(x) order by x.tenggat nulls last, x.masuk), '[]'), count(*), count(*) filter (where x.status = 'Baru'), count(*) filter (where x.tenggat < hari) into B, n, a, b2 from (
      select w.code kode, w.title judul, w.requesting_division divisi, rg.code tim, initcap(w.status) status, coalesce(w.requested_date, w.created_at::date) masuk, w.due_date tenggat,
             (select count(*) from assignments s where s.work_order_id = w.id and s.status <> 'cancelled') job, (select count(*) from assignments s where s.work_order_id = w.id and s.status = 'approved') job_selesai
        from work_orders w left join regions rg on rg.id = w.region_id where w.status in ('baru', 'diproses') and (tim is null or rg.code = tim)) x;
    jwb := format('%s Work Order terbuka%s: %s belum diproses, %s melewati tenggat.', n, coalesce(' di tim ' || tim, ''), a, b2);

  elsif p_kode = 'alat_kalibrasi' then
    jdl := 'Alat yang kalibrasinya jatuh tempo dalam 60 hari'; hal := 'alat22';
    K := '[["kode","Alat"],["jenis","Jenis"],["merek","Merek dan model"],["tim","Tim"],["pemegang","Pemegang"],["jatuh_tempo","Jatuh tempo","tgl"],["sisa_hari","Sisa (hari)","angka"],["status","Status"]]';
    select coalesce(jsonb_agg(to_jsonb(x) order by x.jatuh_tempo), '[]'), count(*), count(*) filter (where x.sisa_hari < 0) into B, n, a from (
      select e.code kode, e.kind jenis, nullif(trim(coalesce(e.brand, '') || ' ' || coalesce(e.model, '')), '') merek, rg.code tim, ps.full_name pemegang, e.calibration_due jatuh_tempo, e.calibration_due - hari sisa_hari, e.status
        from equipment e left join regions rg on rg.id = e.region_id left join personnel ps on ps.id = e.holder_personnel_id
       where coalesce(e.calibration_required, true) and e.calibration_due is not null and e.calibration_due <= hari + 60 and e.status <> 'retired' and (tim is null or rg.code = tim)) x;
    jwb := format('%s alat perlu dikalibrasi dalam 60 hari%s; %s sudah lewat jatuh tempo.', n, coalesce(' di tim ' || tim, ''), a);

  elsif p_kode = 'data_menunggu' then
    jdl := 'Data lapangan yang menunggu Data Processing'; hal := 'room';
    K := '[["kode","Kode job"],["pekerjaan","Pekerjaan"],["tim","Tim"],["pic","Dikirim oleh"],["dikirim","Dikirim","tgl"],["menunggu_jam","Menunggu (jam kerja)","angka"],["berkas","Berkas","angka"]]';
    select coalesce(jsonb_agg(to_jsonb(x) order by x.dikirim), '[]'), count(*), count(*) filter (where x.menunggu_jam > 4) into B, n, a from (
      select s.job_code kode, coalesce(s.object_name, s.title) pekerjaan, rg.code tim, pr.full_name pic, (h.sent_at at time zone 'Asia/Jakarta')::date dikirim, round(jam_tanpa_libur(h.sent_at, now()), 1) menunggu_jam,
             (select count(*) from survey_files f where f.handover_id = h.id) berkas
        from data_handovers h join assignments s on s.id = h.assignment_id left join projects pj on pj.id = s.project_id left join regions rg on rg.id = pj.region_id left join profiles pr on pr.id = h.from_user
       where h.status = 'dikirim' and (tim is null or rg.code = tim)) x;
    jwb := format('%s kiriman data menunggu diterima Data Processing%s; %s sudah lebih dari 4 jam kerja.', n, coalesce(' di tim ' || tim, ''), a);

  else raise exception 'Pertanyaan % tidak dikenal.', p_kode; end if;
  return jsonb_build_object('kode', p_kode, 'judul', jdl, 'jawaban', jwb, 'kolom', K, 'baris', B, 'halaman', hal, 'dibuat', now(), 'saringan', jsonb_build_object('tim', tim, 'bulan', bln, 'jenis', jns)); end $$;

revoke all on function tanya(text, jsonb) from public, anon; grant execute on function tanya(text, jsonb) to authenticated;
notify pgrst, 'reload schema';
