-- =====================================================================
-- LGIP v2.2.0
--   1. Kalender libur (libur nasional, cuti bersama, libur perusahaan) untuk tenggat, peringatan dan KPI
--   2. PIC dan asisten yang bekerja di hari libur diingatkan menukar hari day-off di Proint HRIS
--   3. Skor KPI Section Head, terbaca Section Head dan Head of Masterplanning
-- Aman dijalankan ulang.
-- =====================================================================
-- ---------- 1. kalender libur ----------
create table if not exists ref_libur (tanggal date primary key, nama text not null check (length(trim(nama)) between 3 and 120), jenis text not null default 'nasional' check (jenis in ('nasional','cuti_bersama','perusahaan')), aktif boolean not null default true, diubah_oleh uuid references profiles(id) default auth.uid(), diubah_at timestamptz not null default now());
comment on table ref_libur is 'Sumber 2027: SKB 3 Menteri 1205/3/2 Tahun 2026. Cuti bersama untuk swasta mengikuti kebijakan perusahaan, jadi bawaannya tidak aktif.';
alter table ref_libur enable row level security; revoke all on ref_libur from anon, authenticated; grant select, insert, update, delete on ref_libur to authenticated;
drop policy if exists ref_libur_read on ref_libur; create policy ref_libur_read on ref_libur for select to authenticated using ((select my_role()) is not null);
drop policy if exists ref_libur_tambah on ref_libur; create policy ref_libur_tambah on ref_libur for insert to authenticated with check ((select is_section_head()));
drop policy if exists ref_libur_ubah on ref_libur; create policy ref_libur_ubah on ref_libur for update to authenticated using ((select is_section_head())) with check ((select is_section_head()));
drop policy if exists ref_libur_hapus on ref_libur; create policy ref_libur_hapus on ref_libur for delete to authenticated using ((select is_section_head()));
insert into ref_libur (tanggal, nama, jenis, aktif, diubah_oleh) values
  ('2026-12-25','Hari Raya Natal','nasional',true,null), ('2027-01-01','Tahun Baru 2027','nasional',true,null), ('2027-01-05','Isra Mikraj 1448 H','nasional',true,null), ('2027-02-05','Cuti bersama Imlek','cuti_bersama',false,null), ('2027-02-06','Tahun Baru Imlek 2578','nasional',true,null),
  ('2027-03-08','Hari Suci Nyepi','nasional',true,null), ('2027-03-09','Cuti bersama Idulfitri','cuti_bersama',false,null), ('2027-03-10','Idulfitri 1448 H','nasional',true,null), ('2027-03-11','Idulfitri 1448 H, hari kedua','nasional',true,null), ('2027-03-12','Cuti bersama Idulfitri','cuti_bersama',false,null), ('2027-03-15','Cuti bersama Idulfitri','cuti_bersama',false,null),
  ('2027-03-25','Cuti bersama Wafat Yesus Kristus','cuti_bersama',false,null), ('2027-03-26','Wafat Yesus Kristus','nasional',true,null), ('2027-03-28','Paskah','nasional',true,null), ('2027-05-01','Hari Buruh Internasional','nasional',true,null), ('2027-05-06','Kenaikan Yesus Kristus','nasional',true,null), ('2027-05-17','Iduladha 1448 H','nasional',true,null), ('2027-05-18','Cuti bersama Iduladha','cuti_bersama',false,null), ('2027-05-19','Cuti bersama Waisak','cuti_bersama',false,null), ('2027-05-20','Hari Raya Waisak 2571','nasional',true,null),
  ('2027-06-01','Hari Lahir Pancasila','nasional',true,null), ('2027-06-06','Tahun Baru Islam 1449 H','nasional',true,null), ('2027-08-15','Maulid Nabi Muhammad SAW','nasional',true,null), ('2027-08-17','Hari Kemerdekaan','nasional',true,null), ('2027-12-24','Cuti bersama Natal','cuti_bersama',false,null), ('2027-12-25','Hari Raya Natal','nasional',true,null), ('2027-12-26','Isra Mikraj 1449 H','nasional',true,null)
on conflict (tanggal) do nothing;

create or replace function hari_libur(d date) returns text language sql stable security definer set search_path = public as $$ select nama from ref_libur where tanggal = d and aktif $$;
-- hari kerja ke-n: Senin sampai Jumat, tanpa hari libur. p_penuh: semua hari dihitung, termasuk libur
create or replace function hari_kerja_ke(p_mulai date, p_hari int, p_penuh boolean default false) returns date language sql stable security definer set search_path = public as $$
  select case when p_penuh then p_mulai + p_hari - 1 else (select d from (select g::date as d, row_number() over (order by g) as n from generate_series(p_mulai, p_mulai + p_hari * 2 + 60, interval '1 day') g where extract(isodow from g) < 6 and not exists (select 1 from ref_libur l where l.tanggal = g::date and l.aktif)) x where n = p_hari) end $$;
-- batas kirim data H+1; bila H+1 hari libur, mundur ke hari kerja berikutnya
create or replace function batas_serah(d date) returns date language sql stable security definer set search_path = public as $$ select case when hari_libur(d + 1) is null then d + 1 else hari_kerja_ke(d + 1, 1) end $$;
-- lama dalam jam, tanpa jam pada hari libur (WIB)
create or replace function jam_tanpa_libur(a timestamptz, b timestamptz) returns numeric language sql stable security definer set search_path = public as $$
  select case when a is null or b is null then null else greatest(0, extract(epoch from b - a) / 3600.0 - coalesce((select sum(greatest(0, extract(epoch from least(b, (l.tanggal + 1)::timestamp at time zone 'Asia/Jakarta') - greatest(a, l.tanggal::timestamp at time zone 'Asia/Jakarta')) / 3600.0)) from ref_libur l where l.aktif and l.tanggal between (a at time zone 'Asia/Jakarta')::date and (b at time zone 'Asia/Jakarta')::date), 0))::numeric end $$;

-- peringatan laporan harian: tidak untuk hari libur
do $$ declare s text; a text := 'and extract(isodow from d) < 7'; begin s := pg_get_functiondef('generate_alerts()'::regprocedure);
  if position('hari_libur(' in s) = 0 then if position(a in s) = 0 then raise exception 'Fungsi generate_alerts berbeda dari versi yang diharapkan.'; end if;
    execute replace(s, a, a || ' and hari_libur(d::date) is null'); end if;
  s := pg_get_functiondef('generate_alerts_ext_v040()'::regprocedure); a := 'and extract(isodow from region_today(pf.region_id) - 1) < 6';
  if position('hari_libur(' in s) = 0 then if position(a in s) = 0 then raise exception 'Fungsi generate_alerts_ext_v040 berbeda dari versi yang diharapkan.'; end if;
    execute replace(s, a, a || ' and hari_libur(region_today(pf.region_id) - 1) is null'); end if; end $$;
-- peringatan "belum lapor" yang terlanjur terbit untuk hari libur ditutup
update alerts set status = 'resolved', resolved_at = now(), resolution_note = 'Hari libur, tidak wajib lapor' where status <> 'resolved' and split_part(dedup_key, ':', 1) in ('A02','A16') and split_part(dedup_key, ':', 3) ~ '^\d{4}-\d\d-\d\d' and hari_libur(left(split_part(dedup_key, ':', 3), 10)::date) is not null;

-- KPI: hari libur bukan hari wajib lapor, dan jamnya tidak dihitung sebagai keterlambatan
do $$ declare s text; n int; begin s := pg_get_viewdef('v_kpi_person_month'::regclass);
  if position('hari_libur(' in s) = 0 then
    s := regexp_replace(s, '\(EXTRACT\(isodow FROM g\.g\) < \(6\)::numeric\) AND', '\& (hari_libur((g.g)::date) IS NULL) AND');
    s := replace(s, '<= (fr.report_date + 1)', '<= batas_serah(fr.report_date)');
    s := regexp_replace(s, '\(EXTRACT\(epoch FROM \((\w+\.\w+) - (\w+\.\w+)\)\) / \(3600\)::numeric\)', 'jam_tanpa_libur(\2, \1)', 'g');
    s := regexp_replace(s, '\(EXTRACT\(epoch FROM \((\w+\.\w+) - (\w+\.\w+)\)\) / \(86400\)::numeric\)', '(jam_tanpa_libur(\2, \1) / (24)::numeric)', 'g');
    if position('hari_libur(' in s) = 0 or position('batas_serah(' in s) = 0 or position('jam_tanpa_libur(' in s) = 0 or position('(3600)' in s) > 0 or position('(86400)' in s) > 0 then raise exception 'View v_kpi_person_month berbeda dari versi yang diharapkan.'; end if;
    execute 'create or replace view v_kpi_person_month as ' || s; end if;
  s := pg_get_viewdef('v_approval_latency'::regclass);
  if position('usulan_job' in s) = 0 then if position('WHERE (c.decided_at IS NOT NULL)' in s) = 0 then raise exception 'View v_approval_latency berbeda dari versi yang diharapkan.'; end if;
    execute 'create or replace view v_approval_latency as ' || replace(s, 'WHERE (c.decided_at IS NOT NULL)', 'WHERE (c.decided_at IS NOT NULL) UNION ALL SELECT ''usulan_job''::text, u.kirim_at, u.diputus_at, u.diputus_oleh, u.region_id FROM usulan_job u WHERE (u.diputus_oleh IS NOT NULL)'); end if; end $$;
create or replace view v_kpi_section_head as select q.bulan, q.entity_type, q.keputusan, q.rata_jam, q.tepat_pct from (select date_trunc('month', l.decided_at at time zone 'Asia/Jakarta')::date as bulan, l.entity_type, count(*) as keputusan, round(avg(jam_tanpa_libur(l.submitted_at, l.decided_at)), 1) as rata_jam,
    round(100.0 * count(*) filter (where jam_tanpa_libur(l.submitted_at, l.decided_at) <= kpi_t('sh_respon_jam')) / count(*), 1) as tepat_pct from v_approval_latency l where my_role() in ('team_leader','head_geodetic','executive','admin') group by 1, 2) q where kpi_role_ok();

-- skor Section Head: persen keputusan dalam batas waktu. Yang masih menunggu dan sudah lewat batas dihitung terlambat
create or replace function kpi_sh(p_bulan date) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t numeric := kpi_t('sh_respon_jam'); b date := date_trunc('month', p_bulan)::date; n int; k int; r numeric; w int := 0; m int := 0; begin
  if auth.uid() is null or not kpi_role_ok() then raise exception 'KPI hanya untuk Section Head dan Head of Masterplanning.'; end if;
  select count(*), count(*) filter (where jam_tanpa_libur(submitted_at, decided_at) <= t), round(avg(jam_tanpa_libur(submitted_at, decided_at)), 1) into n, k, r from v_approval_latency where date_trunc('month', decided_at at time zone 'Asia/Jakarta')::date = b;
  if b = date_trunc('month', now() at time zone 'Asia/Jakarta')::date then
    select count(*), count(*) filter (where jam_tanpa_libur(submitted_at, now()) > t) into m, w from v_review_queue where approver = 'team_leader' and entity_type in ('field_report','job_proposal','usulan_job','processing_report','dp_daily_report','change_request'); end if;
  return jsonb_build_object('nama', coalesce((select string_agg(full_name, ', ' order by full_name) from profiles where active and role = 'team_leader'), (select string_agg(full_name, ', ' order by full_name) from profiles where active and role = 'admin')), 'skor', case when n + w > 0 then round(100.0 * k / (n + w), 1) end, 'keputusan', n, 'tepat', k, 'rata_jam', r, 'menunggu', m, 'lewat', w, 'target_jam', t,
    'skor_tim', (select round(avg(skor), 1) from v_kpi_person_month where bulan = b and skor is not null), 'anggota', (select count(*) from v_kpi_person_month where bulan = b and skor is not null)); end $$;

-- ---------- 2. bekerja di hari libur ----------
create table if not exists kerja_libur (user_id uuid not null references profiles(id) on delete cascade, tanggal date not null, libur text not null, assignment_id uuid references assignments(id) on delete set null, tercatat boolean not null default true, at timestamptz not null default now(), primary key (user_id, tanggal));
comment on column kerja_libur.tercatat is 'true: orang itu sendiri mencatat kegiatan. false: anggota tim job yang dikerjakan PIC pada hari libur';
create index if not exists kerja_libur_tgl on kerja_libur (tanggal desc); create index if not exists kerja_libur_job on kerja_libur (assignment_id);
alter table kerja_libur enable row level security; revoke all on kerja_libur from anon, authenticated; grant select on kerja_libur to authenticated;
drop policy if exists kerja_libur_read on kerja_libur; create policy kerja_libur_read on kerja_libur for select to authenticated using ((select my_role()) is not null and (user_id = (select auth.uid()) or (select is_section_head())));
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then execute 'grant all on ref_libur, kerja_libur to service_role'; end if; end $$;
insert into app_setting (key, value) values ('tukar_akhir_pekan', 'false') on conflict (key) do nothing;

create or replace function catat_kerja_libur(p_user uuid, p_tgl date, p_job uuid, p_catat boolean) returns void language plpgsql security definer set search_path = public as $$
declare nm text := hari_libur(p_tgl); kd text; n int; begin
  if nm is null and extract(isodow from p_tgl) >= 6 and setting_on('tukar_akhir_pekan') then nm := case extract(isodow from p_tgl) when 6 then 'Sabtu' else 'Minggu' end; end if; if nm is null then return; end if;
  if not exists (select 1 from profiles where id = p_user and active and role in ('surveyor','asisten_surveyor')) then return; end if;
  if not p_catat and exists (select 1 from leaves where profile_id = p_user and p_tgl between start_date and end_date) then return; end if;
  insert into kerja_libur (user_id, tanggal, libur, assignment_id, tercatat) values (p_user, p_tgl, nm, p_job, p_catat) on conflict (user_id, tanggal) do nothing; get diagnostics n = row_count;
  if n = 0 then if p_catat then update kerja_libur set tercatat = true where user_id = p_user and tanggal = p_tgl and not tercatat; end if; return; end if;
  select job_code into kd from assignments where id = p_job;
  insert into notifications (user_id, kind, title, body, assignment_id) values (p_user, 'tukar_libur', 'Tukar hari day-off untuk ' || to_char(p_tgl, 'DD/MM/YYYY'),
    case when p_catat then 'Anda bekerja pada hari libur ' || nm else 'Tim ' || coalesce(kd, 'job Anda') || ' bekerja pada hari libur ' || nm || '. Bila Anda ikut bekerja' end || case when p_catat then '. A' else ', a' end || 'jukan tukar hari day-off di Proint HRIS.', p_job); end $$;
create or replace function kerja_libur_catat() returns trigger language plpgsql security definer set search_path = public as $$
declare z text; d date; u uuid; m uuid; begin
  begin
    if tg_table_name = 'aktivitas' then perform catat_kerja_libur(new.user_id, new.tanggal, new.assignment_id, true);
      if new.tahap = 'lapangan' and new.jenis in ('mulai','status','selesai') then for m in select unnest(team_member_ids) from assignments where id = new.assignment_id loop perform catat_kerja_libur(m, new.tanggal, new.assignment_id, false); end loop; end if;
    else u := case when tg_table_name = 'field_checkins' then (to_jsonb(new)->>'user_id')::uuid else (to_jsonb(new)->>'from_user')::uuid end; select r.timezone into z from profiles p join regions r on r.id = p.region_id where p.id = u;
      d := (coalesce((to_jsonb(new)->>'at')::timestamptz, (to_jsonb(new)->>'sent_at')::timestamptz, now()) at time zone coalesce(z, 'Asia/Jakarta'))::date; perform catat_kerja_libur(u, d, new.assignment_id, true); end if;
  exception when others then raise warning 'catat kerja libur: %', sqlerrm; end; return null; end $$;   -- pengingat tidak boleh menggagalkan catatan lapangan
do $$ declare t text; begin foreach t in array array['aktivitas','field_checkins','data_handovers'] loop execute format('drop trigger if exists trg_zzz_kerja_libur on %I', t); execute format('create trigger trg_zzz_kerja_libur after insert on %I for each row execute function kerja_libur_catat()', t); end loop; end $$;

do $$ declare f text; begin
  foreach f in array array['catat_kerja_libur(uuid,date,uuid,boolean)','kerja_libur_catat()'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['hari_libur(date)','hari_kerja_ke(date,int,boolean)','batas_serah(date)','jam_tanpa_libur(timestamptz,timestamptz)','kpi_sh(date)'] loop execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; if exists (select 1 from pg_roles where rolname = 'service_role') then execute 'grant execute on function ' || f || ' to service_role'; end if; end loop; end $$;
notify pgrst, 'reload schema';
