-- =====================================================================
-- LGIP v1.0.0 — jalankan setelah 29_uji.sql. Aman dijalankan ulang.
--   1. Check-in/Check-out dihapus. Gantinya satu tindakan "Kirim lokasi" yang memberi tahu Section Head bahwa pekerjaan dimulai.
--      Peta Command Center memakai titik blok dari database, bukan GPS petugas.
--   2. Instruksi untuk Asisten Surveyor dari PIC atau langsung dari Section Head, dan KPI-nya (hanya Section Head).
--   3. Data Processing menyetujui data lapangan; saat itu job PIC otomatis selesai.
--   4. Laporan Data Processing berisi RAW, berita acara, dokumentasi dan gambar menurut jenisnya. Section Head menyetujui, Data Processing mempublikasikan.
--   5. Work Order dari Head of Masterplanning maupun lintas divisi dicatat Section Head.
-- =====================================================================
create or replace function ganti_fungsi(f text, dari text[], ke text[]) returns void language plpgsql as $$ declare s text; i int; begin
  select pg_get_functiondef(oid) into s from pg_proc where proname = f and pronamespace = 'public'::regnamespace; s := regexp_replace(s, '\n[ \t]+', E'\n', 'g');   -- inden tiap baris diabaikan
  for i in 1..array_length(dari, 1) loop dari[i] := regexp_replace(dari[i], '\n[ \t]+', E'\n', 'g'); ke[i] := regexp_replace(ke[i], '\n[ \t]+', E'\n', 'g'); if position(ke[i] in s) > 0 then continue; end if; if position(dari[i] in s) = 0 then raise exception 'Fungsi % berbeda dari versi yang diharapkan (bagian %).', f, i; end if; s := replace(s, dari[i], ke[i]); end loop; execute s; end $$;
create or replace function ganti_view(v text, dari text[], ke text[]) returns void language plpgsql as $$ declare s text; i int; o text[]; begin
  s := regexp_replace(pg_get_viewdef(v::regclass, true), '\s+', ' ', 'g'); select reloptions into o from pg_class where oid = v::regclass;
  for i in 1..array_length(dari, 1) loop if position(ke[i] in s) > 0 then continue; end if; if position(dari[i] in s) = 0 then raise exception 'Tampilan % berbeda dari versi yang diharapkan (bagian %).', v, i; end if; s := replace(s, dari[i], ke[i]); end loop;
  execute 'create or replace view ' || quote_ident(v) || case when o is null then '' else ' with (' || array_to_string(o, ', ') || ')' end || ' as ' || s; end $$;

-- ---------- 1. kirim lokasi ----------
create or replace function lokasi_masuk() returns trigger language plpgsql security definer set search_path = public as $$ begin   -- aplikasi versi lama masih mengirim check-in: dicatat sebagai kiriman lokasi
  if new.kind = 'check_out' then return null; end if; new.kind := 'position'; new.equipment_ids := '{}'; new.equipment_other := null; return new; end $$;
drop trigger if exists trg_a_lokasi on field_checkins;
create trigger trg_a_lokasi before insert on field_checkins for each row execute function lokasi_masuk();
create or replace function on_checkin() returns trigger language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; j jsonb; nm text; begin
  if new.assignment_id is null then return new; end if; select * into a from assignments where id = new.assignment_id; if not found or a.status not in ('planned','in_progress','returned') then return new; end if;
  if a.assigned_to = new.user_id and a.status = 'planned' and a.accepted_at is not null then update assignments set status = 'in_progress' where id = a.id; end if;
  if exists (select 1 from field_checkins c where c.user_id = new.user_id and c.assignment_id = new.assignment_id and c.id <> new.id and c.at > new.at - interval '30 minutes' and c.at <= new.at) then return new; end if;
  select full_name into nm from profiles where id = new.user_id; j := jarak_blok(a.location_id, st_y(new.geom::geometry), st_x(new.geom::geometry));
  perform notify_users(array(select id from profiles where role in ('team_leader','admin') and active), 'lokasi', 'Pekerjaan dimulai di lokasi ' || a.job_code,
    nm || ' · ' || a.title || case when new.geom is null then '. Tanpa titik GPS' when (j->>'jauh')::boolean then '. Lokasi terkirim ' || replace(j->>'km', '.', ',') || ' km dari blok, periksa' else '' end, a.id);
  return new; end $$;
select ganti_fungsi('bind_job', array[$a$new.equipment_id := (select (array_agg(distinct x))[1] from field_checkins c, unnest(c.equipment_ids) x where c.assignment_id = new.assignment_id and c.kind = 'check_in' having count(distinct x) = 1)$a$],
  array[$a$new.equipment_id := (select (kerja->'alat'->>0)::uuid from assignments where id = new.assignment_id and jsonb_array_length(coalesce(kerja->'alat', '[]')) = 1)$a$]);
select ganti_fungsi('kegiatan_hari', array[$a$select c.at, c.kind, case c.kind when 'check_in' then 'Check-in di lokasi' else 'Check-out' end,$a$, $a$c.kind <> 'position' and$a$], array[$a$select c.at, 'lokasi', 'Mengirim lokasi kerja',$a$, $a$c.assignment_id is not null and$a$]);
select ganti_fungsi('job_facts', array[$a$where assignment_id = p_assignment and kind = 'check_in')$a$], array[$a$where assignment_id = p_assignment)$a$]);
update alert_rules set active = false where code = 'A03_NO_CHECKOUT';
update alerts set status = 'resolved' where rule_code = 'A03_NO_CHECKOUT' and status <> 'resolved';

-- orang disebut di lapangan bila job lapangannya sedang berjalan; letaknya titik blok job itu
create or replace view v_field_status with (security_invoker = true) as
  select pf.id as user_id, pf.full_name, pf.role, pf.region_id, rg.name as region_name, k.at as last_at, j.lat, j.lon, null::numeric as accuracy_m, case when j.id is not null then 'job' end as last_kind, j.id is not null as in_field,
    (select count(*) from field_reports fr where fr.user_id = pf.id and fr.report_date = (now() at time zone 'Asia/Jakarta')::date) as reports_today,
    (select string_agg(a.title, '; ') from assignments a where (a.assigned_to = pf.id or pf.id = any(a.team_member_ids)) and a.status = 'in_progress' and a.kerja #>> '{setuju,at}' is null) as active_assignments
  from profiles pf left join regions rg on rg.id = pf.region_id
    left join lateral (select a.id, coalesce(l.lat, z.lat) as lat, coalesce(l.lon, z.lon) as lon from assignments a left join ref_location l on l.id = a.location_id left join ref_area z on z.code = l.area_code
      where (a.assigned_to = pf.id or pf.id = any(a.team_member_ids)) and a.category = 'lapangan' and a.status in ('planned','in_progress','returned') and not a.on_hold and a.kerja #>> '{lapangan,mulai}' is not null and a.kerja #>> '{lapangan,selesai}' is null order by a.kerja #>> '{lapangan,mulai}' desc limit 1) j on true
    left join lateral (select max(x.at) as at from (select max(at) as at from field_checkins where user_id = pf.id union all select max(at) from aktivitas where user_id = pf.id) x) k on true
  where pf.active and pf.role in ('surveyor','asisten_surveyor','data_processor');
select ganti_view('v_cc_overview', array[$a$( SELECT count(DISTINCT field_checkins.user_id) AS count FROM field_checkins WHERE field_checkins.kind = 'check_in'::text AND field_checkins.at > (now() - '14:00:00'::interval) AND NOT (EXISTS ( SELECT 1 FROM field_checkins o WHERE o.user_id = field_checkins.user_id AND o.kind = 'check_out'::text AND o.at > field_checkins.at))) AS surveyors_in_field$a$], array[$a$( SELECT count(*) AS count FROM v_field_status f WHERE f.in_field) AS surveyors_in_field$a$]);
do $$ begin if pg_get_viewdef('v_kpi_person_month'::regclass) like '%kpi_ast(%' then return; end if;
  perform ganti_view('v_kpi_person_month', array[$a$( SELECT count(DISTINCT (c.at AT TIME ZONE 'Asia/Jakarta'::text)::date) AS count FROM field_checkins c WHERE c.user_id = u_1.user_id AND c.kind = 'check_in'::text AND (c.at AT TIME ZONE 'Asia/Jakarta'::text)::date >= u_1.bulan AND (c.at AT TIME ZONE 'Asia/Jakarta'::text)::date <= u_1.akhir) AS hari_hadir$a$],
    array[$a$( SELECT count(DISTINCT c.d) AS count FROM (SELECT (z.at AT TIME ZONE 'Asia/Jakarta')::date AS d FROM field_checkins z WHERE z.user_id = u_1.user_id AND z.assignment_id IS NOT NULL UNION SELECT z.tanggal FROM aktivitas z WHERE z.user_id = u_1.user_id AND z.tahap = 'lapangan') c WHERE c.d >= u_1.bulan AND c.d <= u_1.akhir) AS hari_hadir$a$]); end $$;

-- semua job berjalan di peta: letaknya dari titik blok, lalu pusat kawasan
create or replace function job_aktif() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(q) order by q.urut, q.est->>'tgl'), '[]') from (
    select a.id, a.job_code as kode, a.title as judul, a.category as kategori, rg.code as wilayah, coalesce(l.name, a.location_text) as lokasi, a.due_date as tenggat, t.k as tahap, array_position(array['lapangan','olah','studio','terbit','menunggu'], t.k) as urut, a.kerja->t.k as status, perkiraan(a.kerja->t.k, a.due_date) as est, pf.full_name as pic,
      case when t.k = 'lapangan' then alat_teks(array(select x::uuid from jsonb_array_elements_text(coalesce(a.kerja->'alat', '[]')) x), a.kerja->>'alat_lain') end as alat,
      (select coalesce(jsonb_agg(jsonb_build_object('nama', o.full_name, 'peran', o.role) order by o.id = a.assigned_to desc, o.full_name), '[]') from profiles o where o.id = a.assigned_to or o.id = any(a.team_member_ids)) as tim,
      (select jsonb_build_object('nama', o.full_name, 'at', c.at, 'km', case when (z.j->>'jauh')::boolean then (z.j->>'km')::numeric end) from field_checkins c join profiles o on o.id = c.user_id left join lateral (select jarak_blok(a.location_id, c.lat, c.lon) j) z on true where c.assignment_id = a.id order by c.at desc limit 1) as kiriman_lokasi,
      coalesce(l.lat, ar.lat) as lat, coalesce(l.lon, ar.lon) as lon, case when l.lat is not null then case when l.titik_sumber = 'perkiraan' then 'perkiraan' else 'blok' end when ar.lat is not null then 'kawasan' end as titik,
      perkiraan(a.kerja->t.k, a.due_date)->>'dari' = 'pic' and a.kerja->t.k->>'selesai' is null and (a.kerja->t.k->>'est')::date < region_today(p.region_id) as lewat
    from assignments a join projects p on p.id = a.project_id left join regions rg on rg.id = p.region_id left join ref_location l on l.id = a.location_id left join ref_area ar on ar.code = l.area_code left join profiles pf on pf.id = a.assigned_to
      cross join lateral (select case when a.kerja #>> '{sh_setuju,at}' is not null or (select r.status = 'approved' from processing_reports r where r.assignment_id = a.id order by r.submitted_at desc limit 1) then 'terbit' when a.category = 'studio' then case when a.kerja #>> '{studio,mulai}' is not null then 'studio' else 'menunggu' end
        when a.kerja #>> '{setuju,at}' is not null or a.kerja #>> '{lapangan,selesai}' is not null then 'olah' when a.kerja #>> '{lapangan,mulai}' is not null then 'lapangan' else 'menunggu' end as k) t
    where a.status in ('planned','in_progress','returned','submitted') and a.job_approval = 'approved' and not a.on_hold and a.id in (select visible_jobs())) q $$;

-- ---------- 2. instruksi untuk Asisten Surveyor ----------
create table if not exists instruksi (id uuid primary key default gen_random_uuid(), assignment_id uuid not null references assignments(id) on delete cascade, dari uuid not null references profiles(id), untuk uuid not null references profiles(id), isi text not null, tenggat date,
  status text not null default 'baru' check (status in ('baru','dikerjakan','selesai','dipastikan','batal')), at timestamptz not null default now(), terima_at timestamptz, selesai_at timestamptz, pasti_at timestamptz, pasti_oleh uuid references profiles(id), hasil text, ulang int not null default 0, catatan text);
create index if not exists instruksi_untuk on instruksi (untuk, status); create index if not exists instruksi_job on instruksi (assignment_id); create index if not exists instruksi_dari on instruksi (dari);
alter table instruksi enable row level security;
drop policy if exists instruksi_read on instruksi;
create policy instruksi_read on instruksi for select to authenticated using ((select my_role()) is not null and (untuk = (select auth.uid()) or dari = (select auth.uid()) or (select is_all_region()) or exists (select 1 from assignments a where a.id = assignment_id and a.assigned_to = (select auth.uid()))));
revoke all on instruksi from anon; revoke insert, update, delete, truncate on instruksi from authenticated; grant select on instruksi to authenticated;

create or replace function kirim_instruksi(p jsonb) returns uuid language plpgsql security definer set search_path = public as $$
declare v uuid := coalesce(nullif(p->>'id', '')::uuid, gen_random_uuid()); a assignments%rowtype; w uuid := nullif(p->>'untuk', '')::uuid; t text := nullif(trim(p->>'isi'), ''); d date := nullif(p->>'tenggat', '')::date; u uuid := auth.uid(); o profiles%rowtype; begin
  if my_role() is null then raise exception 'Akun belum aktif.'; end if; if exists (select 1 from instruksi where id = v) then return v; end if;
  select * into a from assignments where id = nullif(p->>'assignment_id', '')::uuid; if not found or not can_see_assignment(a.id) then raise exception 'Job tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  if not (is_section_head() or a.assigned_to = u and has_role('surveyor')) then raise exception 'Instruksi dikirim oleh PIC Surveyor job ini atau Section Head.'; end if;
  if a.status in ('approved','cancelled') then raise exception 'Job % sudah ditutup.', a.job_code; end if; if t is null or length(t) < 5 then raise exception 'Tulis instruksinya.'; end if;
  select * into o from profiles where id = w and active and role = 'asisten_surveyor'; if not found then raise exception 'Pilih Asisten Surveyor.'; end if;
  if not w = any(a.team_member_ids) then if not is_section_head() then raise exception '% bukan anggota tim job ini.', o.full_name; end if; update assignments set team_member_ids = array_append(team_member_ids, w), updated_at = now() where id = a.id; end if;
  insert into instruksi (id, assignment_id, dari, untuk, isi, tenggat) values (v, a.id, u, w, t, d);
  perform notify_users(array[w], 'instruksi', 'Instruksi baru ' || a.job_code, (select full_name from profiles where id = u) || ': ' || left(t, 160) || coalesce(' · paling lambat ' || to_char(d, 'DD-MM-YYYY'), ''), a.id);
  if a.assigned_to <> u then perform notify_users(array[a.assigned_to], 'instruksi_info', 'Instruksi Section Head untuk asisten ' || a.job_code, o.full_name || ': ' || left(t, 160), a.id); end if; return v; end $$;

create or replace function jawab_instruksi(p jsonb) returns text language plpgsql security definer set search_path = public as $$
declare i instruksi%rowtype; a assignments%rowtype; k text := p->>'aksi'; n text := nullif(trim(p->>'catatan'), ''); u uuid := auth.uid(); nm text; v_at timestamptz := least(coalesce(nullif(p->>'at', '')::timestamptz, now()), now()); atas boolean; begin
  select * into i from instruksi where id = (p->>'id')::uuid for update; if not found or my_role() is null then raise exception 'Instruksi tidak ditemukan.'; end if; select * into a from assignments where id = i.assignment_id; select full_name into nm from profiles where id = u; atas := is_section_head() or i.dari = u or a.assigned_to = u;
  if k in ('terima','selesai') then if i.untuk <> u then raise exception 'Instruksi ini untuk anggota lain.'; end if;
    if k = 'terima' then if i.status <> 'baru' then return i.status; end if; update instruksi set status = 'dikerjakan', terima_at = coalesce(terima_at, v_at) where id = i.id; perform notify_users(array[i.dari], 'instruksi_info', 'Instruksi diterima ' || a.job_code, nm || ': ' || left(i.isi, 160), a.id); return 'dikerjakan'; end if;
    if i.status in ('selesai','dipastikan') then return i.status; end if; if i.status = 'batal' then raise exception 'Instruksi ini dibatalkan.'; end if; if n is null or length(n) < 3 then raise exception 'Tulis hasil pekerjaannya.'; end if;
    update instruksi set status = 'selesai', terima_at = coalesce(terima_at, v_at), selesai_at = v_at, hasil = n where id = i.id;
    perform catat_aktivitas(jsonb_build_object('id', gen_random_uuid(), 'assignment_id', a.id, 'jenis', 'kegiatan', 'at', v_at, 'kegiatan', left(i.isi, 200) || '. Hasil: ' || n));
    perform notify_users(array[i.dari, a.assigned_to], 'instruksi_hasil', 'Instruksi selesai, perlu dipastikan ' || a.job_code, nm || ': ' || left(n, 160), a.id); return 'selesai';
  elsif k in ('pastikan','ulang') then if not atas then raise exception 'Hasil instruksi dipastikan oleh PIC Surveyor atau Section Head.'; end if;
    if k = 'pastikan' then if i.status = 'dipastikan' then return i.status; end if; if i.status <> 'selesai' then raise exception 'Instruksi ini belum dinyatakan selesai.'; end if; update instruksi set status = 'dipastikan', pasti_at = now(), pasti_oleh = u, catatan = n where id = i.id; perform notify_users(array[i.untuk], 'instruksi_ok', 'Hasil instruksi diterima ' || a.job_code, coalesce(n, left(i.isi, 160)), a.id); return 'dipastikan'; end if;
    if i.status <> 'selesai' then raise exception 'Instruksi ini belum dinyatakan selesai.'; end if; if n is null or length(n) < 5 then raise exception 'Tulis yang harus dikerjakan ulang.'; end if;
    update instruksi set status = 'baru', ulang = ulang + 1, catatan = n, selesai_at = null, terima_at = null where id = i.id; perform notify_users(array[i.untuk], 'instruksi', 'Instruksi dikerjakan ulang ' || a.job_code, n, a.id); return 'baru';
  elsif k = 'batal' then if not atas then raise exception 'Instruksi dibatalkan oleh PIC Surveyor atau Section Head.'; end if; if i.status in ('dipastikan','batal') then return i.status; end if; update instruksi set status = 'batal', catatan = n where id = i.id; perform notify_users(array[i.untuk], 'instruksi_info', 'Instruksi dibatalkan ' || a.job_code, left(i.isi, 160), a.id); return 'batal'; end if;
  raise exception 'Tindakan tidak dikenal.'; end $$;
create or replace view v_instruksi with (security_invoker = true) as select i.*, a.job_code, a.title as job_title, a.status as job_status, d.full_name as dari_nama, d.role as dari_peran, u.full_name as untuk_nama, i.status in ('baru','dikerjakan') and i.tenggat < (now() at time zone 'Asia/Jakarta')::date as terlambat
  from instruksi i join assignments a on a.id = i.assignment_id left join profiles d on d.id = i.dari left join profiles u on u.id = i.untuk;
revoke all on v_instruksi from anon; grant select on v_instruksi to authenticated;

-- asisten tahu setiap perpindahan tahap job yang ia ikuti
create or replace function kabar_asisten(p_job uuid, k text, t text, b text) returns void language sql security definer set search_path = public as $$
  select notify_users(array(select o.id from assignments a join profiles o on o.id = any(a.team_member_ids) and o.role = 'asisten_surveyor' where a.id = p_job and o.id <> a.assigned_to), k, t || ' ' || (select job_code from assignments where id = p_job), b, p_job) $$;
create or replace function asisten_kiriman() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if tg_op = 'INSERT' then perform kabar_asisten(new.assignment_id, 'tahap', 'Data dikirim ke Data Processing', 'Menunggu diterima dan diperiksa.');
  elsif new.status = 'diterima' and old.status = 'dikirim' then perform kabar_asisten(new.assignment_id, 'tahap', 'Data diterima Data Processing', 'Sedang diperiksa QA/QC.');
  elsif new.status = 'dikembalikan' and old.status <> 'dikembalikan' then perform kabar_asisten(new.assignment_id, 'tahap', 'Data dikembalikan', new.returned_note); end if; return null; end $$;
create or replace function asisten_aktivitas() returns trigger language plpgsql security definer set search_path = public as $$ begin
  perform kabar_asisten(new.assignment_id, 'tahap', case new.tahap when 'olah' then case new.jenis when 'mulai' then 'Data mulai diolah' else 'Pengolahan data selesai' end else case new.jenis when 'mulai' then 'Pengukuran dimulai' else 'Pengukuran selesai' end end, (select full_name from profiles where id = new.user_id) || coalesce(' · ' || left(new.kegiatan, 140), '')); return null; end $$;
create or replace function asisten_laporan() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if tg_op = 'INSERT' then perform kabar_asisten(new.assignment_id, 'tahap', 'Hasil olah dilaporkan ke Section Head', 'Menunggu persetujuan.'); elsif new.status = 'approved' and old.status <> 'approved' then perform kabar_asisten(new.assignment_id, 'tahap', 'Hasil olah disetujui Section Head', 'Menunggu dipublikasikan ke Repository.'); end if; return null; end $$;
drop trigger if exists trg_zz_asisten on data_handovers; create trigger trg_zz_asisten after insert or update of status on data_handovers for each row execute function asisten_kiriman();
drop trigger if exists trg_zz_asisten on aktivitas; create trigger trg_zz_asisten after insert on aktivitas for each row when (new.assignment_id is not null and new.jenis in ('mulai','selesai') and new.tahap in ('lapangan','olah')) execute function asisten_aktivitas();
drop trigger if exists trg_zz_asisten on processing_reports; create trigger trg_zz_asisten after insert or update of status on processing_reports for each row when (new.assignment_id is not null) execute function asisten_laporan();

-- KPI asisten: hanya untuk Section Head dan pimpinan
insert into kpi_targets (key, label, target, unit, applies) values ('ast_tepat', 'Instruksi selesai tepat waktu', 90, '%', 'lapangan'), ('ast_ok_pertama', 'Instruksi diterima tanpa pengulangan', 90, '%', 'lapangan') on conflict (key) do nothing;
create or replace function kpi_ast(p_user uuid, p_bulan date, k text) returns numeric language sql stable security definer set search_path = public as $$
  select case when not kpi_role_ok() then null when k = 'n' then count(*) when k = 'selesai' then count(*) filter (where status in ('selesai','dipastikan')) when k = 'respon' then round(avg(extract(epoch from terima_at - at) / 3600)::numeric, 1)
    when k = 'tepat' then round(100.0 * count(*) filter (where status in ('selesai','dipastikan') and (tenggat is null or (selesai_at at time zone 'Asia/Jakarta')::date <= tenggat)) / nullif(count(*) filter (where status in ('selesai','dipastikan') or tenggat < (now() at time zone 'Asia/Jakarta')::date), 0), 1)
    when k = 'ok' then round(100.0 * count(*) filter (where status = 'dipastikan' and ulang = 0) / nullif(count(*) filter (where status = 'dipastikan' or ulang > 0), 0), 1) end
  from instruksi where untuk = p_user and status <> 'batal' and date_trunc('month', at at time zone 'Asia/Jakarta')::date = p_bulan $$;
create or replace function kpi_asisten(p_bulan date) returns jsonb language sql stable security definer set search_path = public as $$
  select case when kpi_role_ok() and auth.uid() is not null then (select coalesce(jsonb_agg(jsonb_build_object('user_id', p.id, 'nama', p.full_name, 'n', kpi_ast(p.id, p_bulan, 'n'), 'selesai', kpi_ast(p.id, p_bulan, 'selesai'), 'respon', kpi_ast(p.id, p_bulan, 'respon'), 'tepat', kpi_ast(p.id, p_bulan, 'tepat'), 'ok', kpi_ast(p.id, p_bulan, 'ok')) order by p.full_name), '[]') from profiles p where p.active and p.role = 'asisten_surveyor') else '[]' end $$;
select ganti_view('v_kpi_person_month', array[$a$kpi_lag(l.terima_wo_jam, kpi_t('lap_terima_wo_jam'::text))] END$a$], array[$a$kpi_lag(l.terima_wo_jam, kpi_t('lap_terima_wo_jam'::text)), CASE WHEN u.role = 'asisten_surveyor'::app_role THEN kpi_pct(kpi_ast(u.user_id, u.bulan, 'tepat'::text), kpi_t('ast_tepat'::text)) ELSE NULL::numeric END, CASE WHEN u.role = 'asisten_surveyor'::app_role THEN kpi_pct(kpi_ast(u.user_id, u.bulan, 'ok'::text), kpi_t('ast_ok_pertama'::text)) ELSE NULL::numeric END] END$a$]) where pg_get_viewdef('v_kpi_person_month'::regclass) not like '%kpi_ast(%';
-- job PIC dihitung selesai sejak datanya disetujui Data Processing
do $$ declare s text := regexp_replace(pg_get_viewdef('v_kpi_person_month'::regclass, true), '\s+', ' ', 'g'); begin if s like '%? ''setuju''%' then return; end if; s := replace(s, $a$(a.status = ANY (ARRAY['submitted'::assignment_status, 'approved'::assignment_status]))$a$, $a$(a.status = ANY (ARRAY['submitted'::assignment_status, 'approved'::assignment_status]) OR a.kerja ? 'setuju')$a$);
  if s not like '%? ''setuju''%' then raise exception 'Tampilan KPI berbeda dari versi yang diharapkan.'; end if; execute 'create or replace view v_kpi_person_month with (security_invoker = true) as ' || s; end $$;

-- ---------- 3. Data Processing menyetujui data; job PIC selesai ----------
create or replace function setujui_data(p_job uuid, p_hasil text default 'lolos', p_note text default null) returns void language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; n text := nullif(trim(p_note), ''); k jsonb; nm text; kr text[]; g boolean; begin
  select * into a from assignments where id = p_job for update; if not found or not can_see_assignment(p_job) or not (is_section_head() or has_role('data_processor')) then raise exception 'Persetujuan data lapangan: wewenang Data Processing di wilayah kerjanya.'; end if;
  if a.category <> 'lapangan' then raise exception 'Job studio tidak memakai kiriman lapangan.'; end if; if a.status in ('approved','cancelled') then raise exception 'Job sudah ditutup.'; end if; if p_hasil not in ('lolos','bersyarat') then raise exception 'Pilih hasil pemeriksaan QA/QC.'; end if;
  if not exists (select 1 from data_handovers where assignment_id = p_job and status <> 'dikembalikan') then raise exception 'Belum ada kiriman data dari PIC Surveyor.'; end if; if p_hasil = 'bersyarat' and (n is null or length(n) < 5) then raise exception 'Tulis catatan pemeriksaannya.'; end if;
  update data_handovers set status = 'diterima', received_at = now(), received_by = auth.uid() where assignment_id = p_job and status = 'dikirim';
  kr := job_kurang(p_job); g := exists (select 1 from jsonb_array_elements(coalesce(job_bagian(p_job), '[]')) x where x->>'st' = 'gagal');
  if (cardinality(kr) > 0 or g) and (n is null or length(n) < 5) then raise exception '%. Minta PIC melengkapi, atau tulis catatan mengapa tetap disetujui.', case when cardinality(kr) > 0 then 'Belum lengkap: ' || array_to_string(kr, ', ') else 'Data ukur belum lolos QA/QC' end; end if;
  insert into job_bagian_cek (assignment_id, bagian, hasil, note, by_user) select p_job, x->>'k', 'sesuai', n, auth.uid() from jsonb_array_elements(coalesce(job_bagian(p_job), '[]')) x where x->>'st' = 'diterima';
  select full_name into nm from profiles where id = auth.uid(); k := coalesce(a.kerja, '{}'); k := k || jsonb_build_object('setuju', jsonb_strip_nulls(jsonb_build_object('at', now(), 'oleh', nm, 'oleh_id', auth.uid(), 'hasil', p_hasil, 'catatan', n)));
  if k #>> '{lapangan,selesai}' is null then k := k || jsonb_build_object('lapangan', coalesce(k->'lapangan', jsonb_build_object('mulai', coalesce(a.accepted_at, now()))) || jsonb_build_object('selesai', now(), 'pct', 100)); end if;
  update assignments set kerja = k, submitted_at = coalesce(submitted_at, now()), progress_pct = 100, status = case when status in ('planned','returned') then 'in_progress' else status end, updated_at = now() where id = p_job;
  perform notify_users(array[a.assigned_to], 'data_ok', 'Job selesai, data disetujui ' || a.job_code, nm || case p_hasil when 'lolos' then ': lolos QA/QC' else ': lolos dengan catatan. ' || n end, p_job);
  perform kabar_asisten(p_job, 'data_ok', 'Job lapangan selesai, data disetujui', nm); perform notify_users(array(select id from profiles where role in ('team_leader','admin') and active), 'data_ok', 'Data lapangan disetujui ' || a.job_code, nm || ' melanjutkan pengolahan data.', p_job); end $$;
create or replace function batal_setuju() returns trigger language plpgsql security definer set search_path = public as $$ begin update assignments set kerja = kerja - 'setuju', submitted_at = null where id = new.assignment_id and kerja ? 'setuju'; return null; end $$;
drop trigger if exists trg_zz_batal_setuju on data_handovers; create trigger trg_zz_batal_setuju after update of status on data_handovers for each row when (new.status = 'dikembalikan' and old.status <> 'dikembalikan') execute function batal_setuju();
drop trigger if exists trg_zz_batal_setuju on job_bagian_cek; create trigger trg_zz_batal_setuju after insert on job_bagian_cek for each row when (new.hasil = 'perbaiki') execute function batal_setuju();
select ganti_fungsi('bagian_cek', array[$a$ else perform job_tutup(p_job); end if; end $a$], array[$a$ end if; end $a$]);
-- pengolahan data: Data Processing, atau Section Head yang mengerjakannya sendiri
select ganti_fungsi('catat_aktivitas', array[$a$when v_role = 'data_processor' then 'olah' else 'lapangan' end;$a$, $a$when t = 'olah' then v_role = 'data_processor' else$a$,
    $a$if t = 'olah' and not exists (select 1 from data_handovers where assignment_id = v_job and status not in ('dikirim','dikembalikan')) then raise exception 'Terima dulu kiriman data dari PIC Surveyor.'; end if;$a$],
  array[$a$when v_role = 'data_processor' or is_section_head() and a.assigned_to <> u then 'olah' else 'lapangan' end;$a$, $a$when t = 'olah' then v_role = 'data_processor' or is_section_head() else$a$,
    $a$if t = 'olah' and k #>> '{setuju,at}' is null then raise exception 'Periksa dan setujui dulu data dari PIC Surveyor.'; end if;$a$]);

-- ---------- 4. laporan ke Section Head, persetujuan, publikasi ----------
create or replace function laporan_syarat() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if auth.uid() is not null and exists (select 1 from assignments where id = new.assignment_id and category = 'lapangan' and kerja #>> '{setuju,at}' is null) then raise exception 'Setujui dulu data dari PIC Surveyor, lalu laporkan hasilnya.'; end if; return new; end $$;
drop trigger if exists trg_z_syarat on processing_reports; create trigger trg_z_syarat before insert on processing_reports for each row execute function laporan_syarat();
select ganti_fungsi('decide', array[$a$
    update assignments set status = case when p_decision = 'approved' then 'approved' else 'returned' end::assignment_status,
           progress_pct = case when p_decision = 'approved' then 100 else progress_pct end
     where id = p_id;$a$, $a$if p_decision = 'approved' then perform job_tutup((select assignment_id from processing_reports where id = p_id)); end if;$a$],
  array[$a$
    if p_decision = 'approved' then perform setuju_akhir(p_id, p_note);
    else update assignments set status = 'returned', kerja = kerja - 'sh_setuju' where id = p_id; end if;$a$, $a$if p_decision = 'approved' then perform siap_publikasi((select assignment_id from processing_reports where id = p_id)); end if;$a$]);
create or replace function siap_publikasi(p uuid) returns void language sql security definer set search_path = public as $$ select notify_users(dp_wilayah(p), 'siap_publikasi', 'Disetujui, publikasikan ke Repository ' || job_code, title, id) from assignments where id = p $$;
create or replace function setuju_akhir(p uuid, p_note text) returns void language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; begin   -- job studio, atau job lapangan tanpa data ukur
  select * into a from assignments where id = p for update; if not found or a.status in ('approved','cancelled') then raise exception 'Job tidak ditemukan atau sudah ditutup.'; end if;
  if a.category = 'lapangan' and coalesce((select needs_data from ref_job_type where key = a.job_type), true) then
    if job_has_data(p) then if not exists (select 1 from processing_reports where assignment_id = p and status = 'approved') then raise exception 'Data job % belum selesai diolah. Setujui dulu laporan dari Data Processing.', a.job_code; end if;
    elsif coalesce(trim(a.submit_note), '') = '' then raise exception 'Job % belum punya data ukur. Kembalikan ke PIC, atau minta PIC mengajukan selesai dengan alasan tanpa data.', a.job_code; end if; end if;
  update assignments set kerja = coalesce(kerja, '{}') || jsonb_build_object('sh_setuju', jsonb_strip_nulls(jsonb_build_object('at', now(), 'oleh', (select full_name from profiles where id = auth.uid()), 'oleh_id', auth.uid(), 'catatan', nullif(trim(p_note), '')))), updated_at = now() where id = p;
  perform notify_users(array[a.assigned_to] || a.team_member_ids, 'job_disetujui', 'Hasil disetujui Section Head ' || a.job_code, a.title, p); perform siap_publikasi(p); end $$;
create or replace function publikasikan(p uuid) returns void language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; r processing_reports%rowtype; nm text; begin
  select * into a from assignments where id = p for update; if not found or not can_see_assignment(p) or not (is_section_head() or has_role('data_processor')) then raise exception 'Publikasi ke Repository: wewenang Data Processing di wilayah kerjanya.'; end if;
  if a.status = 'approved' then return; end if; if a.status = 'cancelled' then raise exception 'Job ini dibatalkan.'; end if; select * into r from processing_reports where assignment_id = p order by submitted_at desc limit 1;
  if a.kerja #>> '{sh_setuju,at}' is null and r.status is distinct from 'approved' then raise exception 'Belum disetujui Section Head.'; end if;
  if exists (select 1 from data_handovers where assignment_id = p and status = 'dikirim') then raise exception 'Ada kiriman data baru dari PIC. Periksa dulu kiriman itu.'; end if;
  select full_name into nm from profiles where id = auth.uid();
  update assignments set kerja = coalesce(kerja, '{}') || jsonb_build_object('publik', jsonb_build_object('at', now(), 'oleh', nm, 'oleh_id', auth.uid())), status = 'approved', progress_pct = 100, submitted_at = coalesce(submitted_at, now()), updated_at = now() where id = p;
  insert into approvals (entity_type, entity_id, decision, note, decided_role) values ('assignment', p, 'approved', 'Dipublikasikan ke Repository', my_role());
  perform notify_users(array(select id from profiles where role in ('team_leader','admin') and active), 'publik', 'Dipublikasikan ke Repository ' || a.job_code, nm || ' · ' || a.title, p); end $$;
drop function if exists job_tutup(uuid);
select ganti_fungsi('job_notify', array[$a$'Job disetujui selesai ' || new.job_code$a$], array[$a$'Masuk Repository ' || new.job_code$a$]);
select ganti_fungsi('arsip_susun', array[$a$'setuju', now()),$a$, $a$order by reviewed_at desc limit 1), auth.uid())), now())$a$], array[$a$'data_setuju', a.kerja #>> '{setuju,at}', 'setuju', coalesce((a.kerja #>> '{sh_setuju,at}')::timestamptz, (select max(reviewed_at) from processing_reports where assignment_id = p and status = 'approved'), now()), 'publik', now()),$a$, $a$order by reviewed_at desc limit 1), (a.kerja #>> '{sh_setuju,oleh_id}')::uuid, auth.uid())), now())$a$]);
select ganti_view('v_review_queue', array[$a$WHERE a.status = 'submitted'::assignment_status$a$], array[$a$WHERE a.status = 'submitted'::assignment_status AND NOT COALESCE(a.kerja ? 'sh_setuju'::text, false)$a$]);

-- isi laporan per kategori: RAW, berita acara, dokumentasi, gambar menurut jenisnya
create or replace function kategori_berkas(p_stage text, p_peran text, p_format text, p_name text, p_meta jsonb) returns text language sql immutable set search_path = public as $$
  select case when p_meta->>'kategori' is not null then p_meta->>'kategori' when p_stage = 'raw' then case bagian_berkas(p_peran, p_format, p_name) when 'gambar' then 'gambar_lapangan' when 'berita_acara' then 'berita_acara' when 'foto' then 'dokumentasi' else 'raw' end
    when p_format in ('DWG','DXF','SHP') then 'gambar' when p_format in ('PDF','DOC','DOCX') then 'laporan' else 'data' end $$;
select ganti_fungsi('repository_berkas', array[$a$select folder_berkas(f.stage::text, f.peran, f.format, f.file_name, f.metadata->>'product') as folder,$a$, $a$'field-photos', x->>'path', null, 'JPG',$a$, $a$(select full_name from profiles where id = f.uploaded_by) as oleh from$a$, $a$(x->>'at')::timestamptz, x->>'sumber' from$a$],
  array[$a$select case f.metadata->>'kategori' when 'raw' then '0.0 Data mentah' when 'berita_acara' then '0.2 Berita acara' when 'dokumentasi' then '0.3 Dokumentasi lapangan' when 'data' then '1.0 Data hasil olah' when 'gambar' then '1.1 Gambar hasil' when 'laporan' then '1.2 Laporan' else folder_berkas(f.stage::text, f.peran, f.format, f.file_name, f.metadata->>'product') end as folder,$a$, $a$'field-photos', x->>'path', null, 'JPG',$a$, $a$(select full_name from profiles where id = f.uploaded_by) as oleh, f.metadata->>'jenis' as jenis from$a$, $a$(x->>'at')::timestamptz, x->>'sumber', null from$a$]);
select ganti_fungsi('job_room', array[$a$'harian', (select count(*) from field_reports where assignment_id = a.id)$a$, $a$'produk', f.metadata->>'product', 'induk'$a$], array[$a$'foto_harian', (select count(*) from field_photos z join field_reports q on q.id = z.report_id where q.assignment_id = a.id), 'harian', (select count(*) from field_reports where assignment_id = a.id)$a$, $a$'produk', f.metadata->>'product', 'jenis', f.metadata->>'jenis', 'kategori', kategori_berkas(f.stage::text, f.peran, f.format, f.file_name, f.metadata), 'induk'$a$]);
create or replace function rekap_data() returns jsonb language plpgsql stable security definer set search_path = public as $$ begin   -- keadaan laporan data tiap job: Section Head semua wilayah, Data Processing wilayahnya
  if not (is_section_head() or has_role('data_processor','head_geodetic')) then raise exception 'Rekap data untuk Section Head dan Data Processing.'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(q) order by q.selesai, q.tenggat), '[]') from (
    select a.id, a.job_code as kode, a.title as judul, a.category as kategori, rg.code as wilayah, coalesce(l.name, a.location_text) as lokasi, pf.full_name as pic, a.due_date as tenggat, a.status = 'approved' as selesai, a.kerja->'setuju' as setuju, a.kerja->'sh_setuju' as sh_setuju, a.kerja->'publik' as publik,
      coalesce(b.raw, 0) as raw, coalesce(b.ba, 0) as ba, coalesce(b.dok, 0) + coalesce((select sum(cardinality(photo_paths)) from data_handovers where assignment_id = a.id and status <> 'dikembalikan'), 0) + (select count(*) from field_photos z join field_reports q on q.id = z.report_id where q.assignment_id = a.id) as dok, coalesce(b.gambar, 0) as gambar, coalesce(b.jenis, '{}') as jenis, coalesce(b.data, 0) as data,
      (select jsonb_build_object('status', r.status, 'at', r.submitted_at, 'oleh', (select full_name from profiles where id = r.submitted_by), 'tinjau_at', r.reviewed_at) from processing_reports r where r.assignment_id = a.id order by r.submitted_at desc limit 1) as laporan
    from assignments a join projects p on p.id = a.project_id left join regions rg on rg.id = p.region_id left join ref_location l on l.id = a.location_id left join profiles pf on pf.id = a.assigned_to
      left join lateral (select count(*) filter (where k = 'raw') raw, count(*) filter (where k = 'berita_acara') ba, count(*) filter (where k = 'dokumentasi') dok, count(*) filter (where k = 'gambar') gambar, count(*) filter (where k in ('data','laporan')) as data, array_agg(distinct coalesce(jn, 'Lainnya')) filter (where k = 'gambar') jenis
        from (select kategori_berkas(f.stage::text, f.peran, f.format, f.file_name, f.metadata) k, f.metadata->>'jenis' jn from survey_files f left join data_handovers h on h.id = f.handover_id where f.assignment_id = a.id and h.status is distinct from 'dikembalikan' and f.metadata->>'product' is distinct from 'qfield_package') x) b on true
    where a.job_approval = 'approved' and a.status <> 'cancelled' and (a.status <> 'approved' or a.updated_at > now() - interval '60 days') and a.id in (select visible_jobs())) q); end $$;

-- ---------- tahap job ----------
select ganti_view('v_job_board', array[
  $a$WHEN b.status = 'submitted'::assignment_status THEN 'sh_selesai'::text$a$,
  $a$WHEN (b.f ->> 'ho_diterima'::text) IS NOT NULL AND (NOT b.needs_data OR ((b.f ->> 'punya_raw'::text)::boolean)) THEN 'dp_olah'::text$a$,
  $a$WHEN s.category = 'studio'::text AND pf.role = 'surveyor'::app_role THEN 'Surveyor'::text$a$, $a$WHEN s.category = 'studio'::text THEN pf.full_name$a$,
  $a$WHEN 'dp_perbaiki'::text THEN 'Perbaiki hasil olah'::text$a$, $a$ELSE 'Kirim hasil ke Section Head'::text END$a$,
  $a$WHEN 'dp_olah'::text THEN (s.f ->> 'ho_diterima'::text)::timestamp with time zone$a$, $a$'sh_selesai'::text, 'pic_hold'::text$a$], array[
  $a$WHEN (b.f #>> '{kerja,sh_setuju,at}'::text[]) IS NOT NULL THEN 'dp_publish'::text WHEN b.status = 'submitted'::assignment_status THEN 'sh_selesai'::text$a$,
  $a$WHEN (b.f ->> 'olah_status'::text) = 'approved'::text THEN 'dp_publish'::text WHEN (b.f #>> '{kerja,setuju,at}'::text[]) IS NOT NULL THEN 'dp_olah'::text WHEN (b.f ->> 'ho_diterima'::text) IS NOT NULL AND (NOT b.needs_data OR ((b.f ->> 'ada_data'::text)::boolean)) AND NOT (EXISTS (SELECT 1 FROM jsonb_array_elements(COALESCE(b.f -> 'bagian'::text, '[]'::jsonb)) x(x) WHERE (x.x ->> 'st'::text) = 'perbaiki'::text)) THEN 'dp_cek'::text WHEN (b.f ->> 'ho_diterima'::text) IS NOT NULL THEN 'pic_kirim'::text$a$,
  $a$WHEN s.category = 'studio'::text AND pf.role = 'surveyor'::app_role AND s.step <> 'dp_publish'::text THEN 'Surveyor'::text$a$, $a$WHEN s.category = 'studio'::text AND (s.step <> 'dp_publish'::text OR pf.role = 'data_processor'::app_role) THEN pf.full_name$a$,
  $a$WHEN 'dp_cek'::text THEN 'Periksa QA/QC, lalu setujui data'::text WHEN 'dp_publish'::text THEN 'Publikasikan ke Repository'::text WHEN 'dp_perbaiki'::text THEN 'Perbaiki hasil olah'::text$a$, $a$ELSE 'Laporkan ke Section Head'::text END$a$,
  $a$WHEN 'dp_cek'::text THEN (s.f ->> 'ho_diterima'::text)::timestamp with time zone WHEN 'dp_publish'::text THEN COALESCE((s.f #>> '{kerja,sh_setuju,at}'::text[])::timestamp with time zone, (s.f ->> 'olah_at'::text)::timestamp with time zone) WHEN 'dp_olah'::text THEN COALESCE((s.f #>> '{kerja,setuju,at}'::text[])::timestamp with time zone, (s.f ->> 'ho_diterima'::text)::timestamp with time zone)$a$, $a$'sh_selesai'::text, 'dp_publish'::text, 'pic_hold'::text$a$]) where pg_get_viewdef('v_job_board'::regclass) not like '%dp_publish%';
select ganti_fungsi('job_pct', array[$a$when step = 'sh_selesai' then 95$a$], array[$a$when step = 'dp_publish' then 95 when step = 'sh_selesai' then 92 when step = 'dp_cek' then 48$a$]);
select ganti_fungsi('job_steps', array[$a$else 'Hasil disetujui, tinggal ditutup' end$a$, $a$elsif a.status = 'submitted' then i := 'Menunggu Section Head menutup job'$a$], array[$a$else 'Disetujui, tinggal dipublikasikan' end$a$, $a$elsif a.kerja ? 'sh_setuju' then i := 'Disetujui, tinggal dipublikasikan'; elsif a.status = 'submitted' then i := 'Menunggu persetujuan Section Head'$a$]);

-- ---------- 5. Work Order lintas divisi dicatat Section Head ----------
create or replace function wo_can_create() returns boolean language sql stable security definer set search_path = public as $$ select has_role('head_geodetic') or is_section_head() $$;
select ganti_fungsi('wo_location', array[$a$if tg_op = 'INSERT' then new.source := 'masterplanning'; end if;$a$], array[$a$if tg_op = 'INSERT' and (has_role('head_geodetic') or new.source is null) then new.source := 'masterplanning'; end if;$a$]);

do $$ declare f text; begin
  foreach f in array array['kabar_asisten(uuid,text,text,text)','siap_publikasi(uuid)','setuju_akhir(uuid,text)','lokasi_masuk()','on_checkin()','asisten_kiriman()','asisten_aktivitas()','asisten_laporan()','batal_setuju()','laporan_syarat()'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['job_aktif()','kirim_instruksi(jsonb)','jawab_instruksi(jsonb)','kpi_ast(uuid,date,text)','kpi_asisten(date)','setujui_data(uuid,text,text)','publikasikan(uuid)','kategori_berkas(text,text,text,text,jsonb)','rekap_data()','wo_can_create()'] loop execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop;
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'instruksi') then alter publication supabase_realtime add table instruksi; end if; end $$;
drop function ganti_fungsi(text, text[], text[]); drop function ganti_view(text, text[], text[]);
insert into app_setting (key, value) values ('versi', '"1.0.0"') on conflict (key) do update set value = excluded.value, updated_at = now();
notify pgrst, 'reload schema';
