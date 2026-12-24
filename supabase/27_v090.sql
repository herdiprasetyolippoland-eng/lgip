-- =====================================================================
-- LGIP v0.9.0 — satu rangkaian dari Job Mulai sampai Repository. Jalankan setelah 26. Aman dijalankan ulang.
--   aktivitas   : satu catatan untuk Job Mulai, status, Job Selesai dan kegiatan lain. Laporan harian tersusun dari sini.
--   kerja       : keadaan terakhir tiap tahap (lapangan, studio, olah) dan alat, disimpan di job
--   job_aktif   : job yang sedang berjalan, tim di lokasi, progres dan perkiraan selesai untuk peta
--   arsip_job   : job yang tuntas, tersusun menurut wilayah kerja, blok, tahun dan kode job
-- =====================================================================
alter table assignments add column if not exists kerja jsonb not null default '{}';
alter table processing_reports add column if not exists periksa text, add column if not exists periksa_note text;
do $$ begin if not exists (select 1 from pg_constraint where conname = 'preport_periksa_cek') then alter table processing_reports add constraint preport_periksa_cek check (periksa in ('lolos','bersyarat','gagal')); end if; end $$;

create table if not exists aktivitas (
  id uuid primary key, user_id uuid not null references profiles(id), assignment_id uuid references assignments(id) on delete cascade,
  tahap text not null check (tahap in ('lapangan','studio','olah','lain')), jenis text not null check (jenis in ('mulai','status','selesai','kegiatan')),
  tanggal date not null, at timestamptz not null, kegiatan text not null, progres numeric check (progres between 0 and 100), estimasi date,
  titik integer not null default 0 check (titik >= 0), luas numeric not null default 0 check (luas >= 0), berkas integer not null default 0 check (berkas >= 0), jam numeric check (jam between 0 and 24), produk text,
  cuaca text, kendala_kategori text, kendala text, alat uuid[] not null default '{}', alat_lain text, lat double precision, lon double precision, akurasi numeric, report_id uuid, created_at timestamptz not null default now());
create index if not exists aktivitas_user_idx on aktivitas (user_id, tanggal);
create index if not exists aktivitas_job_idx on aktivitas (assignment_id, at);
alter table aktivitas enable row level security;
revoke all on aktivitas from anon, authenticated; grant select on aktivitas to authenticated;
drop policy if exists aktivitas_read on aktivitas;
create policy aktivitas_read on aktivitas for select to authenticated using ((select my_role()) is not null and (user_id = (select auth.uid()) or (select is_all_region())
  or ((select has_role('data_processor')) and tahap = 'lapangan' and assignment_id in (select visible_jobs()))));

create table if not exists arsip_job (assignment_id uuid primary key references assignments(id) on delete cascade, region_id smallint references regions(id), wilayah text not null, kawasan text not null, blok text not null, tahun int not null,
  kode text not null, judul text not null, klasifikasi text, kategori text not null, pic text, olah text, berkas int not null default 0, foto int not null default 0, ukuran bigint not null default 0, jalur text not null, tahap jsonb not null default '{}', disetujui text, selesai_at timestamptz not null default now());
alter table arsip_job enable row level security;
revoke all on arsip_job from anon, authenticated; grant select on arsip_job to authenticated;
drop policy if exists arsip_read on arsip_job;
create policy arsip_read on arsip_job for select to authenticated using ((select my_role()) is not null and assignment_id in (select visible_jobs()));

create or replace function ganti_fungsi(f text, dari text[], ke text[]) returns void language plpgsql as $$ declare s text; i int; begin
  select pg_get_functiondef(oid) into s from pg_proc where proname = f and pronamespace = 'public'::regnamespace;
  for i in 1..array_length(dari, 1) loop if position(ke[i] in s) > 0 then continue; end if; if position(dari[i] in s) = 0 then raise exception 'Fungsi % berbeda dari versi yang diharapkan (bagian %).', f, i; end if; s := replace(s, dari[i], ke[i]); end loop; execute s; end $$;

-- ---------- job studio boleh dikerjakan PIC Surveyor ----------
select ganti_fungsi('job_category_check', array[$a$v_role not in ('data_processor','team_leader','admin')$a$, $a$raise exception 'Job studio dikerjakan Data Processing — pilih PIC Data Processing.'$a$, $a$then p.role <> 'data_processor' else$a$, $a$studio: Data Processing).$a$],
  array[$a$v_role not in ('data_processor','surveyor','team_leader','admin')$a$, $a$raise exception 'Job studio dikerjakan Data Processing atau PIC Surveyor.'$a$, $a$then p.role not in ('data_processor','surveyor','asisten_surveyor') else$a$, $a$studio: Data Processing atau surveyor).$a$]);
select ganti_fungsi('job_sow_guard', array[$a$if tg_op = 'INSERT' or$a$], array[$a$if new.category = 'studio' and is_section_head() and exists (select 1 from profiles where id = new.assigned_to and role = 'surveyor') then return new; end if;   -- penugasan studio ke surveyor: keputusan Section Head
  if tg_op = 'INSERT' or$a$]);
select ganti_fungsi('rotate_assignment', array[$a$then array['data_processor']::app_role[] else$a$, $a$then 'Data Processing' else$a$], array[$a$then array['data_processor','surveyor']::app_role[] else$a$, $a$then 'Data Processing / Surveyor' else$a$]);

-- ---------- berkas SHP adalah gambar ----------
select ganti_fungsi('bagian_berkas', array[$a$('DWG','DXF','LANDXML')$a$], array[$a$('DWG','DXF','LANDXML','SHP')$a$]);
update ref_job_bagian r set ket = v.baru from (values ('topografi','gambar','Civil 3D terrain (DWG) atau LandXML, lengkap peta situasi','Terrain dan peta situasi (DWG, DXF atau SHP)'), ('volume','gambar','Surface EG/FG (LandXML)','Surface EG/FG (DWG)'), ('batas','gambar','DWG atau KML batas','DWG, DXF atau SHP batas'), ('drone','raw','Folder foto (ZIP) dan GCP CSV','Titik GCP (CSV). Folder foto drone diserahkan langsung ke Data Processing'), ('drone','gambar','Orthophoto atau DTM bila sudah diolah','Garis batas area terbang (DWG, DXF atau SHP)')) v(jt, bg, lama, baru)
  where r.job_type = v.jt and r.bagian = v.bg and r.ket = v.lama;

-- ---------- alat: siapa memakai apa, diberitahukan ke Data Processing dan Section Head ----------
create or replace function alat_teks(p uuid[], p_lain text default null) returns text language sql stable security definer set search_path = public as $$
  select nullif(concat_ws('; ', (select string_agg(concat_ws(' ', code, brand_model) || case when equipment_usable(id) then '' else ' (' || lower(coalesce(equipment_cal_status(id), 'periksa kondisi')) || ')' end, '; ' order by code) from equipment where id = any(p)), nullif(trim(p_lain), '') || case when nullif(trim(p_lain), '') is not null then ' (di luar register)' else '' end), '') $$;
create or replace function alat_job(p_job uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select case when can_see_assignment(p_job) then coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'kode', e.code, 'nama', e.brand_model, 'kalibrasi', equipment_cal_status(e.id), 'laik', equipment_usable(e.id)) order by e.code) from assignments a join equipment e on a.kerja->'alat' ? e.id::text where a.id = p_job), '[]') end $$;
create or replace function dp_wilayah(p_job uuid) returns uuid[] language sql stable security definer set search_path = public as $$   -- Data Processing blok itu dan penanggung jawab instrumen di wilayahnya
  select array_remove(array(select id from profiles where active and role = 'data_processor' and region_id = (select project_region(project_id) from assignments where id = p_job)) || location_processor(p_job), null) $$;
revoke all on function dp_wilayah(uuid), alat_teks(uuid[], text) from public, anon, authenticated;

-- ---------- laporan harian tersusun dari aktivitas ----------
create or replace function susun_laporan(p_user uuid, p_tgl date, p_job uuid) returns uuid language plpgsql security definer set search_path = public as $$
declare v_role text; v_id uuid; k text; r record; z text := coalesce((select timezone from regions where id = user_region(p_user)), 'Asia/Jakarta'); begin
  select role::text into v_role from profiles where id = p_user;
  if v_role in ('surveyor','asisten_surveyor') and p_job is not null then
    select string_agg(to_char(x.at at time zone z, 'HH24.MI') || ' ' || x.kegiatan, E'\n' order by x.at) as isi, sum(x.titik)::int as titik, sum(x.luas) as luas, max(x.progres) as pct, (array_agg(x.cuaca order by x.at desc) filter (where x.cuaca is not null))[1] as cuaca,
      (array_agg(x.kendala_kategori order by x.at desc) filter (where x.kendala_kategori is not null))[1] as kk, string_agg(nullif(trim(x.kendala), ''), '; ' order by x.at) as kendala, (array_agg(x.lat order by x.at desc) filter (where x.lat is not null))[1] as lat, (array_agg(x.lon order by x.at desc) filter (where x.lat is not null))[1] as lon, (array_agg(x.akurasi order by x.at desc) filter (where x.lat is not null))[1] as ak, bool_or(x.jenis <> 'mulai') as ada into r
      from aktivitas x where x.user_id = p_user and x.tanggal = p_tgl and x.assignment_id = p_job;
    if not coalesce(r.ada, false) then return null; end if; k := md5('harian' || p_user || p_tgl || p_job);
    insert into field_reports as f (client_id, assignment_id, user_id, report_date, activities, points_collected, area_ha, equipment_ids, equipment_other, progress_pct, obstacle_category, obstacles, weather, geom, accuracy_m)
      select k::uuid, p_job, p_user, p_tgl, r.isi, r.titik, r.luas, array(select x::uuid from jsonb_array_elements_text(coalesce(a.kerja->'alat', '[]')) x), a.kerja->>'alat_lain', r.pct, r.kk, r.kendala, r.cuaca, case when r.lat is not null then st_setsrid(st_makepoint(r.lon, r.lat), 4326) end, r.ak from assignments a where a.id = p_job
      on conflict (client_id) do update set activities = excluded.activities, points_collected = excluded.points_collected, area_ha = excluded.area_ha, equipment_ids = excluded.equipment_ids, equipment_other = excluded.equipment_other, progress_pct = excluded.progress_pct, obstacle_category = excluded.obstacle_category, obstacles = excluded.obstacles, weather = excluded.weather, geom = coalesce(excluded.geom, f.geom), accuracy_m = coalesce(excluded.accuracy_m, f.accuracy_m), status = 'submitted', reviewed_by = null, reviewed_at = null
      returning f.id into v_id; return v_id;
  elsif v_role = 'data_processor' then
    select string_agg(to_char(x.at at time zone z, 'HH24.MI') || coalesce(' [' || a.job_code || ']', '') || ' ' || x.kegiatan, E'\n' order by x.at) as isi, array_remove(array_agg(distinct x.assignment_id), null) as jobs, sum(x.berkas)::int as berkas, sum(x.titik)::int as titik, least(sum(x.jam), 24) as jam, string_agg(nullif(trim(x.produk), ''), '; ' order by x.at) as produk, string_agg(nullif(trim(x.kendala), ''), '; ' order by x.at) as kendala, bool_or(x.jenis <> 'mulai') as ada into r
      from aktivitas x left join assignments a on a.id = x.assignment_id where x.user_id = p_user and x.tanggal = p_tgl;
    if not coalesce(r.ada, false) then return null; end if; k := md5('harian' || p_user || p_tgl);
    insert into dp_daily_reports as f (client_id, user_id, report_date, activities, assignment_ids, handover_ids, files_processed, points_processed, products, obstacles, work_hours)
      values (k::uuid, p_user, p_tgl, r.isi, r.jobs, array(select id from data_handovers where received_by = p_user and (received_at at time zone z)::date = p_tgl), r.berkas, r.titik, r.produk, r.kendala, r.jam)
      on conflict (client_id) do update set activities = excluded.activities, assignment_ids = excluded.assignment_ids, handover_ids = excluded.handover_ids, files_processed = excluded.files_processed, points_processed = excluded.points_processed, products = excluded.products, obstacles = excluded.obstacles, work_hours = excluded.work_hours, status = 'submitted', reviewed_by = null, reviewed_at = null;
  end if; return null; end $$;
revoke all on function susun_laporan(uuid, date, uuid) from public, anon, authenticated;

-- ---------- Job Mulai, status, Job Selesai, dan kegiatan lain ----------
create or replace function catat_aktivitas(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare v_id uuid := (p->>'id')::uuid; u uuid := auth.uid(); v_role text := my_role()::text; a assignments%rowtype; v_job uuid := nullif(p->>'assignment_id', '')::uuid; j text := coalesce(p->>'jenis', 'kegiatan'); t text; ke text := nullif(trim(p->>'kegiatan'), '');
  v_at timestamptz := least(coalesce(nullif(p->>'at', '')::timestamptz, now()), now()); z text; tgl date; al uuid[]; al_lain text := nullif(trim(p->>'alat_lain'), ''); al0 uuid[]; k jsonb; s jsonb; pct numeric := nullif(p->>'progres', '')::numeric; est date := nullif(p->>'estimasi', '')::date; pic boolean; nm text; rep uuid; ganti boolean := false; me uuid; pakai text; begin
  if v_role is null then raise exception 'Akun belum aktif.'; end if; if v_id is null then raise exception 'Nomor catatan kosong.'; end if;
  if exists (select 1 from aktivitas where id = v_id) then return (select jsonb_build_object('report_id', report_id, 'tahap', tahap) from aktivitas where id = v_id and user_id = u); end if;   -- kiriman ulang dari HP
  if v_at < now() - interval '30 days' then raise exception 'Catatan lebih dari 30 hari tidak bisa dikirim lagi.'; end if;
  z := coalesce((select timezone from regions where id = my_region()), 'Asia/Jakarta'); tgl := coalesce(nullif(p->>'tanggal', '')::date, (v_at at time zone z)::date); if tgl > (now() at time zone z)::date then raise exception 'Tanggal laporan belum tiba.'; end if;
  al := array(select distinct x::uuid from jsonb_array_elements_text(coalesce(nullif(p->'alat', 'null'), '[]')) x); select full_name into nm from profiles where id = u;
  if v_job is null then t := 'lain'; if j <> 'kegiatan' then raise exception 'Pilih job untuk mencatat mulai, status atau selesai.'; end if; if ke is null then raise exception 'Isi kegiatan yang dikerjakan.'; end if;
  else
    select * into a from assignments where id = v_job for update; if not found or not can_see_assignment(v_job) then raise exception 'Job tidak ditemukan atau bukan tugas Anda.'; end if;
    t := case when a.category = 'studio' then 'studio' when v_role = 'data_processor' then 'olah' else 'lapangan' end;
    pic := case when t = 'olah' then v_role = 'data_processor' else a.assigned_to = u end;
    if j <> 'kegiatan' then
      if not pic then raise exception 'Status job dicatat oleh PIC job.'; end if;
      if a.status in ('approved','cancelled') then raise exception 'Job % sudah ditutup.', a.job_code; end if; if a.job_approval <> 'approved' then raise exception 'Job ini belum disetujui Section Head.'; end if; if a.on_hold then raise exception 'Job sedang ditahan. Lanjutkan dulu job ini.'; end if; end if;
    k := coalesce(a.kerja, '{}'); s := k->t; al0 := array(select x::uuid from jsonb_array_elements_text(coalesce(k->'alat', '[]')) x);
    if j = 'mulai' then
      if t = 'olah' and not exists (select 1 from data_handovers where assignment_id = v_job and status not in ('dikirim','dikembalikan')) then raise exception 'Terima dulu kiriman data dari PIC Surveyor.'; end if;
      if t = 'lapangan' and a.job_type is distinct from 'reduksi_data' and cardinality(al) = 0 and al_lain is null then raise exception 'Pilih alat yang dipakai untuk job ini.'; end if;
      if s->>'mulai' is not null and s->>'selesai' is null then ke := coalesce(ke, 'Job dilanjutkan'); else s := jsonb_build_object('mulai', v_at, 'pct', case when s is null then 0 else coalesce((s->>'pct')::numeric, 0) end, 'mulai_awal', coalesce(s->>'mulai_awal', s->>'mulai', v_at::text)); end if;
      ke := coalesce(ke, case t when 'olah' then 'Mulai mengolah data' when 'studio' then 'Mulai job studio' else 'Mulai pengukuran' end); ganti := t = 'lapangan' and (al <> al0 or al_lain is distinct from k->>'alat_lain');
    elsif j in ('status','selesai') then
      if s->>'mulai' is null then raise exception 'Catat Job Mulai dulu.'; end if; if j = 'status' and s->>'selesai' is not null then raise exception 'Tahap ini sudah selesai. Tekan Job Mulai bila ada pekerjaan ulang.'; end if; if ke is null then raise exception 'Isi kegiatan yang dikerjakan.'; end if;
      if j = 'selesai' then if s->>'selesai' is not null then return jsonb_build_object('tahap', t); end if; pct := 100; s := s || jsonb_build_object('selesai', v_at); end if;
      ganti := t = 'lapangan' and (cardinality(al) > 0 or al_lain is not null) and (al <> al0 or al_lain is distinct from k->>'alat_lain');
    elsif ke is null then raise exception 'Isi kegiatan yang dikerjakan.'; end if;
    if j <> 'kegiatan' then
      s := s || jsonb_strip_nulls(jsonb_build_object('oleh', nm, 'oleh_id', u, 'at', v_at, 'catatan', left(ke, 200), 'pct', pct, 'est', est)); k := k || jsonb_build_object(t, s);
      if ganti then k := (k - 'alat_lain') || jsonb_build_object('alat', to_jsonb(al), 'alat_oleh', nm, 'alat_at', v_at) || jsonb_strip_nulls(jsonb_build_object('alat_lain', al_lain)); end if;
      update assignments set kerja = k, accepted_at = case when t = 'olah' then accepted_at else coalesce(accepted_at, v_at) end, accepted_by = case when t = 'olah' then accepted_by else coalesce(accepted_by, u) end,
        status = case when t <> 'olah' and status in ('planned','returned') then 'in_progress' else status end, progress_pct = case when t = 'olah' or pct is null then progress_pct else greatest(progress_pct, pct) end, updated_at = now() where id = v_job; end if;
  end if;
  insert into aktivitas (id, user_id, assignment_id, tahap, jenis, tanggal, at, kegiatan, progres, estimasi, titik, luas, berkas, jam, produk, cuaca, kendala_kategori, kendala, alat, alat_lain, lat, lon, akurasi)
    values (v_id, u, v_job, t, j, tgl, v_at, ke, pct, est, coalesce(nullif(p->>'titik', '')::int, 0), coalesce(nullif(p->>'luas', '')::numeric, 0), coalesce(nullif(p->>'berkas', '')::int, 0), nullif(p->>'jam', '')::numeric, nullif(trim(p->>'produk'), ''), nullif(p->>'cuaca', ''), nullif(p->>'kendala_kategori', ''), nullif(trim(p->>'kendala'), ''), case when ganti then al else '{}' end, case when ganti then al_lain end, nullif(p->>'lat', '')::float8, nullif(p->>'lon', '')::float8, nullif(p->>'akurasi', '')::numeric);
  rep := susun_laporan(u, tgl, v_job); if rep is not null then update aktivitas set report_id = rep where user_id = u and tanggal = tgl and assignment_id = v_job; end if;
  -- alat keluar tercatat sendiri; Data Processing tinggal mencatat saat alat kembali
  if ganti then select id into me from personnel where profile_id = u limit 1;
    if me is not null then insert into equipment_usage (equipment_id, personnel_id, assignment_id, out_at, out_by, out_note) select e.id, me, v_job, v_at, u, 'Otomatis dari Job Mulai' from equipment e where e.id = any(al) and not exists (select 1 from equipment_usage x where x.equipment_id = e.id and x.in_at is null);
      update equipment_usage set assignment_id = v_job where equipment_id = any(al) and personnel_id = me and in_at is null; update equipment set status = 'in_use' where id = any(al) and status = 'available'; end if;
    select string_agg(e.code || ' masih tercatat pada ' || q.full_name, '; ') into pakai from equipment_usage x join equipment e on e.id = x.equipment_id join personnel q on q.id = x.personnel_id where x.equipment_id = any(al) and x.in_at is null and x.personnel_id is distinct from me;
    perform notify_users(dp_wilayah(v_job) || array(select id from profiles where role in ('team_leader','admin') and active), 'alat_dipakai', case when cardinality(al0) > 0 and j <> 'mulai' then 'Alat diganti ' else 'Job mulai, alat dipakai ' end || a.job_code, nm || ' memakai ' || coalesce(alat_teks(al, al_lain), '-') || coalesce('. Catatan: ' || pakai, ''), v_job);
  elsif j = 'mulai' and t = 'olah' then perform notify_users(array(select id from profiles where role in ('team_leader','admin') and active) || a.assigned_to, 'olah_mulai', 'Data mulai diolah ' || a.job_code, nm || coalesce(' · perkiraan selesai ' || to_char(est, 'DD-MM-YYYY'), ''), v_job);
  elsif j = 'mulai' then perform notify_users(array(select id from profiles where role in ('team_leader','admin') and active), 'job_mulai', 'Job mulai ' || a.job_code, nm || ' · ' || a.title, v_job); end if;
  if j = 'selesai' and t = 'lapangan' then perform notify_users(dp_wilayah(v_job) || array(select id from profiles where role in ('team_leader','admin') and active), 'ukur_selesai', 'Pengukuran selesai ' || a.job_code, concat_ws('. ', ke, 'Alat siap dikembalikan: ' || alat_teks(array(select x::uuid from jsonb_array_elements_text(coalesce(k->'alat', '[]')) x), k->>'alat_lain')), v_job); end if;
  return jsonb_build_object('report_id', rep, 'tahap', t); end $$;
revoke all on function catat_aktivitas(jsonb) from public, anon; grant execute on function catat_aktivitas(jsonb) to authenticated;

-- kegiatan satu hari milik pengguna: yang dicatat sendiri dan yang tercatat otomatis oleh sistem
create or replace function kegiatan_hari(p_tgl date, p_user uuid default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare u uuid := coalesce(p_user, auth.uid()); z text; begin
  if my_role() is null or u <> auth.uid() and not is_section_head() then raise exception 'Laporan ini milik anggota lain.'; end if; z := coalesce((select timezone from regions where id = user_region(u)), 'Asia/Jakarta');
  return (select coalesce(jsonb_agg(to_jsonb(q) order by q.at), '[]') from (
    select x.at, x.jenis, x.kegiatan as isi, x.assignment_id as job, a.job_code as kode, a.title as judul, x.tahap, x.progres, x.titik, x.luas, x.berkas, x.jam, x.kendala, false as sistem from aktivitas x left join assignments a on a.id = x.assignment_id where x.user_id = u and x.tanggal = p_tgl
    union all select c.at, c.kind, case c.kind when 'check_in' then 'Check-in di lokasi' else 'Check-out' end, c.assignment_id, a.job_code, a.title, 'lapangan', null, null, null, null, null, null, true from field_checkins c left join assignments a on a.id = c.assignment_id where c.user_id = u and c.kind <> 'position' and (c.at at time zone z)::date = p_tgl
    union all select h.sent_at, 'kirim', 'Mengirim data ke Data Processing', h.assignment_id, a.job_code, a.title, 'lapangan', null, h.points_count, null, (select count(*)::int from survey_files f where f.handover_id = h.id), null, null, true from data_handovers h join assignments a on a.id = h.assignment_id where h.from_user = u and (h.sent_at at time zone z)::date = p_tgl
    union all select h.received_at, 'terima', 'Menerima data dari PIC Surveyor', h.assignment_id, a.job_code, a.title, 'olah', null, h.points_count, null, (select count(*)::int from survey_files f where f.handover_id = h.id), null, null, true from data_handovers h join assignments a on a.id = h.assignment_id where h.received_by = u and (h.received_at at time zone z)::date = p_tgl
    union all select r.submitted_at, 'laporan', 'Mengirim hasil ke Section Head', r.assignment_id, a.job_code, a.title, 'olah', null, null, null, cardinality(r.file_ids), null, null, true from processing_reports r join assignments a on a.id = r.assignment_id where r.submitted_by = u and (r.submitted_at at time zone z)::date = p_tgl) q); end $$;
revoke all on function kegiatan_hari(date, uuid) from public, anon; grant execute on function kegiatan_hari(date, uuid) to authenticated;

-- ---------- tahap job mengikuti Job Mulai dan Job Selesai ----------
select ganti_fungsi('job_facts', array[$a$'harian_dp', (select count(*) from dp_daily_reports where assignment_ids @> array[p_assignment])) into o$a$], array[$a$'harian_dp', (select count(*) from dp_daily_reports where assignment_ids @> array[p_assignment]), 'kerja', (select kerja from assignments where id = p_assignment)) into o$a$]);
do $$ declare s text := pg_get_viewdef('v_job_board'::regclass, true); s0 text := s; begin if s like '%{kerja,%' then return; end if;
  s := replace(s, $a$WHEN ((b.f ->> 'harian_dp'::text)::integer) > 0 THEN 'dp_ajukan'::text$a$, $a$WHEN (b.f #>> '{kerja,studio,selesai}'::text[]) IS NOT NULL OR (b.f #>> '{kerja,studio,mulai}'::text[]) IS NULL AND ((b.f ->> 'harian_dp'::text)::integer) > 0 THEN 'dp_ajukan'::text$a$);
  s := replace(s, $a$WHEN ((b.f ->> 'laporan'::text)::integer) = 0 THEN 'pic_ukur'::text$a$, $a$WHEN COALESCE(b.f ->> 'olah_status', '') <> 'approved' AND CASE WHEN (b.f #>> '{kerja,lapangan,mulai}'::text[]) IS NOT NULL THEN (b.f #>> '{kerja,lapangan,selesai}'::text[]) IS NULL ELSE ((b.f ->> 'laporan'::text)::integer) = 0 AND NOT ((b.f ->> 'punya_raw'::text)::boolean) END THEN 'pic_ukur'::text$a$);
  s := replace(s, $a$WHEN 'dp'::text THEN 'Data Processing'::text$a$, $a$WHEN 'dp'::text THEN CASE WHEN s.category = 'studio'::text AND pf.role = 'surveyor'::app_role THEN 'Surveyor'::text ELSE 'Data Processing'::text END$a$);
  s := replace(s, $a$'Check-in, ukur, isi laporan harian'::text$a$, $a$CASE WHEN (s.f #>> '{kerja,lapangan,mulai}'::text[]) IS NULL THEN 'Tekan Job Mulai dan pilih alat'::text ELSE 'Pengukuran berjalan, laporkan status'::text END$a$);
  s := replace(s, $a$'Kerjakan & isi laporan harian'::text$a$, $a$CASE WHEN (s.f #>> '{kerja,studio,mulai}'::text[]) IS NULL THEN 'Tekan Job Mulai'::text ELSE 'Sedang dikerjakan, laporkan status'::text END$a$);
  s := replace(s, $a$'Olah data, QA/QC, kirim laporan hasil'::text$a$, $a$CASE WHEN (s.f #>> '{kerja,olah,mulai}'::text[]) IS NULL THEN 'Unduh data, lalu tekan Job Mulai'::text WHEN (s.f #>> '{kerja,olah,selesai}'::text[]) IS NULL THEN 'Data sedang diolah'::text ELSE 'Kirim hasil ke Section Head'::text END$a$);
  if (length(s) - length(replace(s, 'kerja', ''))) / 5 < 9 or s = s0 then raise exception 'Tampilan v_job_board berbeda dari versi yang diharapkan.'; end if; execute 'create or replace view v_job_board as ' || s; end $$;
alter view v_job_board set (security_invoker = on);
create or replace function job_pct(step text, cat text, f jsonb) returns numeric language sql immutable set search_path = public as $$
  select case when step = 'selesai' then 100 when step = 'sh_selesai' then 95 when step in ('batal','sh_usulan') then 0 when step in ('pic_terima','dp_terima_job') then 5
    when cat = 'studio' then case step when 'dp_kerja' then case when f #>> '{kerja,studio,mulai}' is null then 10 else 15 + round(coalesce((f #>> '{kerja,studio,pct}')::numeric, 0) * 0.65) end when 'dp_ajukan' then 85 else 20 end
    when step = 'pic_ajukan' then 90 when step = 'sh_olah' then 85 when step = 'dp_perbaiki' then 75
    when step = 'dp_olah' then case when f #>> '{kerja,olah,mulai}' is not null then 55 + round(coalesce((f #>> '{kerja,olah,pct}')::numeric, 0) * 0.25) when exists (select 1 from jsonb_array_elements(coalesce(f->'bagian', '[]')) x where x->>'k' = 'raw' and x->>'st' in ('lolos','bersyarat')) then 70 else 50 end
    when step = 'dp_terima' then 45 when f->>'olah_status' = 'approved' and step <> 'pic_ulang' then 88 when step = 'pic_ulang' then 35
    when step = 'pic_ukur' then case when f #>> '{kerja,lapangan,mulai}' is not null then 12 + round(coalesce((f #>> '{kerja,lapangan,pct}')::numeric, 0) * 0.18) when f->>'checkin' is not null then 12 else 10 end
    when (f->>'laporan')::int > 0 or f #>> '{kerja,lapangan,selesai}' is not null then 30 + coalesce((select round(12.0 * count(*) filter (where x->>'st' not in ('belum','perbaiki')) / nullif(count(*), 0)) from jsonb_array_elements(coalesce(f->'bagian', '[]')) x where (x->>'wajib')::boolean), 0) else 12 end::numeric $$;
select ganti_fungsi('submit_job', array[$a$if not exists (select 1 from dp_daily_reports d where p_assignment = any(d.assignment_ids)) then
      raise exception 'Belum ada laporan harian Data Processing yang menyebut job studio ini.'; end if;$a$],
  array[$a$if a.kerja #>> '{studio,mulai}' is not null and a.kerja #>> '{studio,selesai}' is null then raise exception 'Catat Job Selesai dulu, lalu ajukan ke Section Head.'; end if;
    if a.kerja #>> '{studio,mulai}' is null and not exists (select 1 from dp_daily_reports d where p_assignment = any(d.assignment_ids)) then
      raise exception 'Job studio ini belum punya catatan Job Mulai atau laporan harian.'; end if;$a$]);
select ganti_fungsi('job_room', array[$a$'steps', job_steps(a.id),$a$, $a$'tinjau_at', z.reviewed_at, 'note', z.review_note)$a$, $a$union select unnest(equipment_ids) from field_checkins where assignment_id = a.id)$a$],
  array[$a$'kerja', a.kerja, 'alat_job', alat_job(a.id), 'pic_peran', (select role from profiles where id = a.assigned_to), 'kurang', job_kurang(a.id), 'steps', job_steps(a.id),$a$, $a$'tinjau_at', z.reviewed_at, 'periksa', z.periksa, 'periksa_note', z.periksa_note, 'berkas', to_jsonb(z.file_ids), 'note', z.review_note)$a$, $a$union select unnest(equipment_ids) from field_checkins where assignment_id = a.id union select x::uuid from jsonb_array_elements_text(coalesce(a.kerja->'alat', '[]')) x)$a$]);

-- ---------- persetujuan hasil menutup job dan mengarsipkannya ----------
create or replace function job_tutup(p uuid) returns boolean language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; r processing_reports%rowtype; v_sys text; begin
  select * into a from assignments where id = p for update; if not found or a.category <> 'lapangan' or a.status not in ('planned','in_progress','returned','submitted') or a.on_hold then return false; end if;
  select * into r from processing_reports where assignment_id = p order by submitted_at desc limit 1; if r.id is null or r.status <> 'approved' then return false; end if;
  if a.kerja #>> '{lapangan,mulai}' is not null and a.kerja #>> '{lapangan,selesai}' is null then return false; end if;
  if cardinality(job_kurang(p)) > 0 or not job_has_data(p) or exists (select 1 from data_handovers where assignment_id = p and status in ('dikirim','diterima')) then return false; end if;
  if exists (select 1 from data_handovers y where y.assignment_id = p and y.status = 'dikembalikan' and not exists (select 1 from data_handovers n where n.assignment_id = p and n.id <> y.id and n.sent_at >= y.returned_at)) then return false; end if;
  update assignments set status = 'approved', progress_pct = 100, submitted_at = coalesce(submitted_at, now()), updated_at = now() where id = p;
  insert into approvals (entity_type, entity_id, decision, note, decided_by, decided_role) values ('assignment', p, 'approved', 'Ditutup otomatis: hasil olah disetujui dan kiriman lengkap', r.reviewed_by, (select role from profiles where id = r.reviewed_by)); return true; end $$;
revoke all on function job_tutup(uuid) from public, anon, authenticated;
select ganti_fungsi('decide', array[$a$where report_id = p_id and status = 'dilaporkan';$a$], array[$a$where report_id = p_id and status = 'dilaporkan';
    if p_decision = 'approved' then perform job_tutup((select assignment_id from processing_reports where id = p_id)); end if;$a$]);
select ganti_fungsi('bagian_cek', array[$a$trim(p_note), a.id); end if; end $a$], array[$a$trim(p_note), a.id); else perform job_tutup(p_job); end if; end $a$]);

create or replace function folder_berkas(p_stage text, p_peran text, p_format text, p_name text, p_produk text) returns text language sql immutable set search_path = public as $$
  select case when p_stage = 'raw' and p_produk is null then case bagian_berkas(p_peran, p_format, p_name) when 'gambar' then '0.1 Gambar lapangan' when 'berita_acara' then '0.2 Berita acara' when 'foto' then '0.3 Dokumentasi lapangan' else '0.0 Data mentah' end
    when p_produk = 'laporan' or p_format in ('PDF','DOC','DOCX') then '1.2 Laporan' when p_format in ('DWG','DXF','SHP','LANDXML') then '1.1 Gambar hasil' when p_format in ('CSV','TXT','PNT','XLS','XLSX','KML','KMZ','GEOJSON','GPKG') then '1.0 Data hasil olah' when is_doc_file(p_name) then '0.3 Dokumentasi lapangan' else '1.3 Produk lain' end $$;
create or replace function repository_berkas(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$ begin
  if not can_see_assignment(p) then raise exception 'Job ini di luar wilayah kerja Anda.'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(q) order by q.folder, q.nama), '[]') from (
    select folder_berkas(f.stage::text, f.peran, f.format, f.file_name, f.metadata->>'product') as folder, coalesce(f.std_name, f.file_name) as nama, f.file_name as asli, f.bucket, f.storage_path as path, f.size_bytes as ukuran, f.format, f.uploaded_at as at, (select full_name from profiles where id = f.uploaded_by) as oleh from survey_files f left join data_handovers h on h.id = f.handover_id
      where f.assignment_id = p and h.status is distinct from 'dikembalikan' and f.metadata->>'product' is distinct from 'qfield_package'
    union all select '0.3 Dokumentasi lapangan', x->>'nama', x->>'nama', 'field-photos', x->>'path', null, 'JPG', (x->>'at')::timestamptz, x->>'sumber' from jsonb_array_elements(coalesce(foto_job(p), '[]')) x) q); end $$;
revoke all on function repository_berkas(uuid) from public, anon; grant execute on function repository_berkas(uuid) to authenticated;
create or replace function arsip_susun(p uuid) returns void language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; rg regions%rowtype; l ref_location%rowtype; ar text; bl text; th int; j text; n int; f int; uk bigint; begin
  select * into a from assignments where id = p; if not found then return; end if; if a.status <> 'approved' then delete from arsip_job where assignment_id = p; return; end if;
  select r.* into rg from regions r join projects q on q.region_id = r.id where q.id = a.project_id; select * into l from ref_location where id = a.location_id; select name into ar from ref_area where code = l.area_code;
  ar := coalesce(ar, 'Kawasan lain'); bl := coalesce(l.name, nullif(a.location_text, ''), (select name from projects where id = a.project_id), 'Tanpa blok'); th := extract(year from a.work_date); j := concat_ws(' / ', rg.name, ar, bl, th::text, a.job_code);
  select count(*), coalesce(sum(s.size_bytes), 0) into n, uk from survey_files s left join data_handovers h on h.id = s.handover_id where s.assignment_id = p and h.status is distinct from 'dikembalikan' and s.metadata->>'product' is distinct from 'qfield_package';
  f := coalesce((select sum(cardinality(photo_paths)) from data_handovers where assignment_id = p and status <> 'dikembalikan'), 0) + (select count(*) from field_photos z join field_reports q on q.id = z.report_id where q.assignment_id = p);
  insert into arsip_job (assignment_id, region_id, wilayah, kawasan, blok, tahun, kode, judul, klasifikasi, kategori, pic, olah, berkas, foto, ukuran, jalur, tahap, disetujui, selesai_at)
    values (p, rg.id, coalesce(rg.name, 'Tanpa wilayah'), ar, bl, th, coalesce(a.job_code, left(p::text, 8)), a.title, (select name from ref_job_type where key = a.job_type), a.category, (select full_name from profiles where id = a.assigned_to), coalesce(a.kerja #>> '{olah,oleh}', (select z.full_name from processing_reports r join profiles z on z.id = r.submitted_by where r.assignment_id = p order by r.submitted_at desc limit 1)), n, f, uk, j,
      jsonb_build_object('terbit', a.created_at, 'terima', a.accepted_at, 'mulai', coalesce(a.kerja #>> '{lapangan,mulai_awal}', a.kerja #>> '{studio,mulai_awal}'), 'ukur_selesai', a.kerja #>> '{lapangan,selesai}', 'kirim', (select min(sent_at) from data_handovers where assignment_id = p), 'olah_mulai', a.kerja #>> '{olah,mulai_awal}', 'olah_selesai', coalesce(a.kerja #>> '{olah,selesai}', a.kerja #>> '{studio,selesai}'), 'setuju', now()),
      (select full_name from profiles where id = coalesce((select reviewed_by from processing_reports where assignment_id = p and status = 'approved' order by reviewed_at desc limit 1), auth.uid())), now())
    on conflict (assignment_id) do update set wilayah = excluded.wilayah, kawasan = excluded.kawasan, blok = excluded.blok, kode = excluded.kode, judul = excluded.judul, berkas = excluded.berkas, foto = excluded.foto, ukuran = excluded.ukuran, jalur = excluded.jalur, pic = excluded.pic, olah = excluded.olah, tahap = excluded.tahap || jsonb_build_object('setuju', arsip_job.tahap->'setuju'); end $$;
revoke all on function arsip_susun(uuid) from public, anon, authenticated;
create or replace function job_arsip() returns trigger language plpgsql security definer set search_path = public as $$ begin perform arsip_susun(new.id); return null; end $$;
drop trigger if exists trg_zzzz_arsip on assignments;
create trigger trg_zzzz_arsip after update of status on assignments for each row when (new.status is distinct from old.status and (new.status = 'approved' or old.status = 'approved')) execute function job_arsip();
do $$ declare x uuid; begin for x in select id from assignments where status = 'approved' and id not in (select assignment_id from arsip_job) loop perform arsip_susun(x); update arsip_job set selesai_at = coalesce((select updated_at from assignments where id = x), now()) where assignment_id = x; end loop; end $$;

-- ---------- job yang sedang berjalan, untuk peta ----------
create or replace function perkiraan(s jsonb, p_due date) returns jsonb language sql stable set search_path = public as $$   -- dari PIC bila diisi; bila tidak, dihitung dari laju progres; bila belum ada progres, tenggat
  select case when s->>'est' is not null then jsonb_build_object('tgl', s->>'est', 'dari', 'pic') when coalesce((s->>'pct')::numeric, 0) between 10 and 99 and now() - (s->>'mulai')::timestamptz > interval '2 hours'
    then jsonb_build_object('tgl', ((s->>'mulai')::timestamptz + least((coalesce((s->>'at')::timestamptz, now()) - (s->>'mulai')::timestamptz) * (100 / (s->>'pct')::numeric)::float8, interval '365 days'))::date, 'dari', 'laju') else jsonb_build_object('tgl', p_due, 'dari', 'tenggat') end $$;
create or replace function job_aktif() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(q) order by q.di_lokasi desc, q.est->>'tgl'), '[]') from (
    select a.id, a.job_code as kode, a.title as judul, a.category as kategori, rg.code as wilayah, coalesce(l.name, a.location_text) as lokasi, a.due_date as tenggat, t.k as tahap, a.kerja->t.k as status, perkiraan(a.kerja->t.k, a.due_date) as est, pf.full_name as pic,
      case when t.k = 'lapangan' then alat_teks(array(select x::uuid from jsonb_array_elements_text(coalesce(a.kerja->'alat', '[]')) x), a.kerja->>'alat_lain') end as alat, coalesce(tm.tim, '[]') as tim, coalesce(tm.n, 0) as di_lokasi, coalesce(tm.lat, l.lat) as lat, coalesce(tm.lon, l.lon) as lon, case when tm.lat is not null then 'check-in' when l.lat is not null then 'blok' end as titik
    from assignments a join projects p on p.id = a.project_id left join regions rg on rg.id = p.region_id left join ref_location l on l.id = a.location_id left join profiles pf on pf.id = a.assigned_to
      cross join lateral (select case when a.kerja #>> '{lapangan,mulai}' is not null and a.kerja #>> '{lapangan,selesai}' is null then 'lapangan' when a.kerja #>> '{olah,mulai}' is not null and a.kerja #>> '{olah,selesai}' is null then 'olah' when a.kerja #>> '{studio,mulai}' is not null and a.kerja #>> '{studio,selesai}' is null then 'studio' end as k) t
      left join lateral (select jsonb_agg(jsonb_build_object('nama', o.full_name, 'peran', o.role, 'at', c.at, 'di_lokasi', c.sini) order by c.sini desc, o.id = a.assigned_to desc) as tim, count(*) filter (where c.sini) as n, (array_agg(c.lat order by c.sini desc, o.id = a.assigned_to desc, c.at desc) filter (where c.lat is not null))[1] as lat, (array_agg(c.lon order by c.sini desc, o.id = a.assigned_to desc, c.at desc) filter (where c.lat is not null))[1] as lon
        from profiles o join lateral (select c.at, c.lat, c.lon, c.kind in ('check_in','position') and c.at > now() - interval '14 hours' and not exists (select 1 from field_checkins n where n.user_id = o.id and n.at > c.at and (n.kind = 'check_out' or n.assignment_id is distinct from a.id)) as sini from field_checkins c where c.user_id = o.id and c.assignment_id = a.id order by c.at desc limit 1) c on true
        where t.k = 'lapangan' and (o.id = a.assigned_to or o.id = any(a.team_member_ids))) tm on true
    where t.k is not null and a.status in ('planned','in_progress','returned','submitted') and not a.on_hold and a.id in (select visible_jobs())) q $$;
revoke all on function job_aktif() from public, anon; grant execute on function job_aktif() to authenticated;
revoke all on function alat_job(uuid), folder_berkas(text, text, text, text, text), perkiraan(jsonb, date), job_arsip(), job_pct(text, text, jsonb) from public, anon; grant execute on function alat_job(uuid), folder_berkas(text, text, text, text, text), perkiraan(jsonb, date), job_pct(text, text, jsonb) to authenticated;

-- ---------- PIC Surveyor mengunggah hasil job studionya sendiri ----------
create or replace function studio_saya(p text) returns boolean language sql stable security definer set search_path = public as $$
  select p ~ '^[0-9a-f-]{36}$' and exists (select 1 from assignments where id = p::uuid and category = 'studio' and assigned_to = auth.uid() and status in ('planned','in_progress','returned') and has_role('surveyor')) $$;
revoke all on function studio_saya(text) from public, anon; grant execute on function studio_saya(text) to authenticated;
drop policy if exists files_insert_studio on survey_files;
create policy files_insert_studio on survey_files for insert to authenticated with check (stage = 'processed' and bucket = 'processed' and peran = 'ukur' and uploaded_by = auth.uid() and studio_saya(assignment_id::text));
do $$ begin if to_regclass('storage.objects') is null then return; end if; drop policy if exists lgip_obj_insert_studio on storage.objects;
  create policy lgip_obj_insert_studio on storage.objects for insert to authenticated with check (bucket_id = 'processed' and split_part(name, '/', 2) = 'hasil' and studio_saya(split_part(name, '/', 3))); end $$;
drop function ganti_fungsi(text, text[], text[]);
do $$ declare t text; begin foreach t in array array['aktivitas','arsip_job'] loop if exists (select 1 from pg_publication where pubname = 'supabase_realtime') and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = t) then execute format('alter publication supabase_realtime add table %I', t); end if; end loop; end $$;
notify pgrst, 'reload schema';
