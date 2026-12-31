-- =====================================================================
-- LGIP v3.15.0 — laporan harian otomatis (permintaan Section Head 31 Desember 2026)
--   Saat Job Selesai ditekan, setiap hari kerja sejak Job Mulai menjadi laporan harian PIC, asisten, dan Data Processing. Jam kerja dihitung dari waktu mulai dan selesai.
--   Yang tidak dibuatkan laporan: hari libur, cuti atau sakit, dan hari job ditahan, kecuali ada kegiatan yang tercatat pada hari itu. Laporan yang sudah ada tidak ditimpa.
--   Butuh skrip 80. Penyusunan tidak pernah menggagalkan pekerjaan. Aman dijalankan ulang.
-- =====================================================================
begin;
create table if not exists sesi_kerja (id uuid primary key default gen_random_uuid(), assignment_id uuid not null references assignments(id) on delete cascade, tahap text not null check (tahap in ('lapangan', 'olah', 'studio')), mulai timestamptz not null, selesai timestamptz, oleh uuid references profiles(id) on delete set null, unique (assignment_id, tahap, mulai));
create index if not exists sesi_kerja_o on sesi_kerja (oleh); create index if not exists sesi_kerja_m on sesi_kerja (mulai);
comment on table sesi_kerja is 'Rentang Job Mulai sampai Job Selesai tiap tahap; dasar laporan harian otomatis dan jam kerja (v3.15.0)'; comment on column sesi_kerja.selesai is 'Kosong selama pekerjaan masih berjalan'; comment on column sesi_kerja.oleh is 'Yang menekan Job Mulai';
alter table field_reports add column if not exists otomatis boolean not null default false, add column if not exists jam_kerja numeric, add column if not exists bukti text;
alter table dp_daily_reports add column if not exists otomatis boolean not null default false, add column if not exists bukti text;
comment on column field_reports.otomatis is 'Tersusun sendiri dari Job Mulai sampai Job Selesai'; comment on column field_reports.jam_kerja is 'Jam kerja baku hari itu di dalam rentang job'; comment on column field_reports.bukti is 'Jejak pada hari itu: kegiatan, lokasi, atau data; kosong bila hanya dari rentang waktu';
comment on column dp_daily_reports.otomatis is 'Tersusun sendiri dari Job Mulai sampai Job Selesai'; comment on column dp_daily_reports.bukti is 'Jejak pada hari itu; kosong bila hanya dari rentang waktu';

-- potongan rentang pada satu tanggal di dalam jam kerja, tanpa istirahat
create or replace function rentang_kerja(a timestamptz, b timestamptz, d date, z text) returns tstzmultirange language sql stable security definer set search_path = public as $$
  with j as (select coalesce((select value from app_setting where key = 'jam_kerja'), '{}') v), w as (select tstzmultirange(tstzrange((d + coalesce(v->>'mulai', '08:30')::time) at time zone z, (d + coalesce(v->>'istirahat_mulai', '12:00')::time) at time zone z), tstzrange((d + coalesce(v->>'istirahat_selesai', '13:00')::time) at time zone z, (d + coalesce(v->>'selesai', '17:30')::time) at time zone z)) m from j)
  select case when b > a then w.m * tstzmultirange(tstzrange(a, b)) else '{}'::tstzmultirange end from w $$;
create or replace function jam_rentang(m tstzmultirange) returns numeric language sql immutable set search_path = public as $$ select coalesce(round(sum(extract(epoch from upper(r) - lower(r)) / 3600.0)::numeric, 2), 0) from unnest(m) r $$;

-- anggota yang bekerja pada satu sesi di tanggal tertentu; pergantian tim di tengah job diikuti
create or replace function orang_sesi(s sesi_kerja, d date) returns uuid[] language plpgsql stable security definer set search_path = public as $$ declare a assignments%rowtype; r assignment_rotations%rowtype; o uuid[]; begin
  if s.tahap = 'olah' then return array_remove(array[s.oleh], null); end if; select * into a from assignments where id = s.assignment_id; o := array_remove(a.team_member_ids || a.assigned_to, null);
  select * into r from assignment_rotations where assignment_id = s.assignment_id and (rotated_at at time zone 'Asia/Jakarta')::date > d order by rotated_at limit 1; if r.id is not null then o := array_remove(r.old_team || r.old_pic, null); end if; return array(select distinct x from unnest(o) x); end $$;
create or replace function jam_orang(p_user uuid, d date) returns numeric language sql stable security definer set search_path = public as $$
  select jam_rentang(coalesce(range_agg(r), '{}')) from sesi_kerja s cross join lateral unnest(rentang_kerja(s.mulai, coalesce(s.selesai, now()), d, coalesce((select timezone from regions where id = user_region(p_user)), 'Asia/Jakarta'))) r where s.mulai < (d + 2)::timestamptz and coalesce(s.selesai, now()) > (d - 1)::timestamptz and p_user = any(orang_sesi(s, d)) $$;
create or replace function job_ditahan(p uuid, d date, z text) returns boolean language sql stable security definer set search_path = public as $$   -- ditahan sepanjang jam kerja hari itu
  select exists (select 1 from (select ke_tahap, at a, lead(at) over (order by id) b from job_peristiwa where assignment_id = p) x where ke_tahap = 'tahan' and a <= (d + time '09:00') at time zone z and coalesce(b, now()) >= (d + time '17:00') at time zone z) $$;

create or replace function laporan_otomatis(p_sesi uuid) returns int language plpgsql security definer set search_path = public as $$
declare s sesi_kerja%rowtype; a assignments%rowtype; u record; d date; d0 date; d1 date; z text; m tstzmultirange; h numeric; bk text; tx text; n int := 0; k int; tot int; ada uuid; nm text; begin
  select * into s from sesi_kerja where id = p_sesi; if not found or s.selesai is null then return 0; end if; select * into a from assignments where id = s.assignment_id;
  select coalesce(r.timezone, 'Asia/Jakarta') into z from projects p left join regions r on r.id = p.region_id where p.id = a.project_id; z := coalesce(z, 'Asia/Jakarta'); d0 := greatest((s.mulai at time zone z)::date, (s.selesai at time zone z)::date - 92); d1 := (s.selesai at time zone z)::date;
  nm := case s.tahap when 'lapangan' then 'Pengukuran' when 'olah' then 'Olah data' else 'Pekerjaan studio' end; tot := d1 - d0 + 1;
  for d in select g::date from generate_series(d0, d1, interval '1 day') g loop m := rentang_kerja(s.mulai, s.selesai, d, z); h := jam_rentang(m); k := d - d0 + 1;
    for u in select p.id, p.role::text rl from profiles p where p.id = any(orang_sesi(s, d)) and p.role in ('surveyor', 'asisten_surveyor', 'data_processor') loop
      bk := concat_ws(', ', case when exists (select 1 from aktivitas x where x.user_id = u.id and x.tanggal = d and x.assignment_id = a.id) or d in (d0, d1) and u.id = s.oleh then 'kegiatan' end, case when exists (select 1 from field_checkins x where x.user_id = u.id and x.assignment_id = a.id and (x.at at time zone z)::date = d) then 'lokasi' end,
        case when exists (select 1 from survey_files f where f.assignment_id = a.id and f.uploaded_by = u.id and (f.stage = 'raw' and f.survey_date = d or (f.uploaded_at at time zone z)::date = d)) then 'data' end);
      if bk = '' and (hari_libur(d) is not null or exists (select 1 from leaves l where l.profile_id = u.id and d between l.start_date and l.end_date) or job_ditahan(a.id, d, z) or h = 0 and d1 > d0) then continue; end if;
      tx := format('Otomatis: %s %s. Hari ke-%s dari %s, Job Mulai %s sampai Job Selesai %s.', nm, a.title, k, tot, to_char(s.mulai at time zone z, 'DD/MM HH24.MI'), to_char(s.selesai at time zone z, 'DD/MM HH24.MI')); bk := nullif(bk, '');
      if u.rl in ('surveyor', 'asisten_surveyor') then
        select id into ada from field_reports where assignment_id = a.id and user_id = u.id and report_date = d order by created_at limit 1;
        if ada is not null then update field_reports set jam_kerja = greatest(coalesce(jam_kerja, 0), h), bukti = coalesce(bk, bukti) where id = ada and (jam_kerja is distinct from greatest(coalesce(jam_kerja, 0), h) or bukti is distinct from coalesce(bk, bukti));
        else insert into field_reports (client_id, assignment_id, user_id, report_date, activities, progress_pct, otomatis, jam_kerja, bukti) values (md5('harian' || u.id || d || a.id)::uuid, a.id, u.id, d, tx, null, true, h, bk) on conflict (client_id) do nothing; n := n + 1; end if;
      else
        select id into ada from dp_daily_reports where user_id = u.id and report_date = d order by created_at limit 1;
        if ada is not null then update dp_daily_reports set assignment_ids = array(select distinct x from unnest(assignment_ids || a.id) x), activities = case when a.id = any(assignment_ids) then activities else activities || E'\n' || tx end, bukti = coalesce(bk, bukti), work_hours = null where id = ada;
        else insert into dp_daily_reports (client_id, user_id, report_date, activities, assignment_ids, otomatis, bukti) values (md5('harian' || u.id || d)::uuid, u.id, d, tx, array[a.id], true, bk) on conflict (client_id) do nothing; n := n + 1; end if; end if; end loop; end loop; return n; end $$;

-- jam kerja Data Processing: dari rentang job; ketikan hanya dipakai bila tidak ada job hari itu
create or replace function dp_harian_murni() returns trigger language plpgsql security definer set search_path = public as $$ declare h numeric; begin
  new.points_processed := 0; new.files_processed := 0; h := jam_orang(new.user_id, new.report_date); new.work_hours := coalesce(nullif(h, 0), new.work_hours, (select (value->>'jam')::numeric from app_setting where key = 'jam_kerja'), 8); return new; end $$;

create or replace function trg_sesi() returns trigger language plpgsql security definer set search_path = public as $$ declare t text; m timestamptz; e timestamptz; i uuid; begin
  foreach t in array array['lapangan', 'olah', 'studio'] loop m := (new.kerja #>> array[t, 'mulai'])::timestamptz; e := (new.kerja #>> array[t, 'selesai'])::timestamptz; if m is null or new.kerja->t is not distinct from old.kerja->t then continue; end if;
    insert into sesi_kerja (assignment_id, tahap, mulai, oleh) values (new.id, t, m, coalesce((new.kerja #>> array[t, 'oleh_id'])::uuid, case when t = 'olah' then auth.uid() else new.assigned_to end)) on conflict (assignment_id, tahap, mulai) do nothing;
    if e is not null then update sesi_kerja set selesai = greatest(e, m), oleh = coalesce(oleh, (new.kerja #>> array[t, 'oleh_id'])::uuid) where assignment_id = new.id and tahap = t and mulai = m and selesai is distinct from greatest(e, m) returning id into i; if i is not null then perform laporan_otomatis(i); end if; i := null; end if; end loop; return null;
exception when others then raise warning 'Laporan otomatis job % tidak tersusun: %', new.job_code, sqlerrm; return null; end $$;
drop trigger if exists trg_zzzzzz_sesi on assignments; create trigger trg_zzzzzz_sesi after update of kerja on assignments for each row when (old.kerja is distinct from new.kerja) execute function trg_sesi();

-- daftar laporan otomatis dan pekerjaan yang sedang berjalan pada satu tanggal
create or replace function harian_otomatis(p_tgl date) returns jsonb language plpgsql stable security definer set search_path = public as $$ begin
  if my_role() is null then raise exception 'Akun belum aktif.'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(q) order by q.nama, q.kode), '[]') from (
    select p.id as user_id, p.full_name as nama, p.role::text as peran, a.id as job, a.job_code as kode, a.title as judul, f.jam_kerja as jam, f.bukti, 'tersusun' as keadaan from field_reports f join profiles p on p.id = f.user_id join assignments a on a.id = f.assignment_id where f.report_date = p_tgl and f.otomatis and can_see_assignment(a.id)
    union all select p.id, p.full_name, p.role::text, a.id, a.job_code, a.title, f.work_hours, f.bukti, 'tersusun' from dp_daily_reports f join profiles p on p.id = f.user_id join assignments a on a.id = any(f.assignment_ids) where f.report_date = p_tgl and f.otomatis and can_see_assignment(a.id)
    union all select p.id, p.full_name, p.role::text, a.id, a.job_code, a.title, null, null, 'berjalan' from sesi_kerja s join assignments a on a.id = s.assignment_id and a.status not in ('approved', 'cancelled') cross join lateral unnest(orang_sesi(s, p_tgl)) o(u) join profiles p on p.id = o.u and p.role in ('surveyor', 'asisten_surveyor', 'data_processor')
      where s.selesai is null and (s.mulai at time zone 'Asia/Jakarta')::date <= p_tgl and p_tgl <= wib_today() and can_see_assignment(a.id)) q); end $$;

do $$ declare d text; b text; r text[]; begin
  -- laporan yang disusun dari kegiatan: job dan catatan otomatis pada hari yang sama tetap ikut
  d := pg_get_functiondef('susun_laporan'::regproc);
  if d !~ 'Otomatis: ' then b := replace(d, 'activities = excluded.activities, assignment_ids = excluded.assignment_ids,', $r$activities = excluded.activities || coalesce(E'\n' || (select string_agg(l, E'\n') from regexp_split_to_table(f.activities, E'\n') l where l like 'Otomatis: %'), ''), assignment_ids = array(select distinct x from unnest(f.assignment_ids || excluded.assignment_ids) x),$r$); if b = d then raise exception 'susun_laporan berbeda dari yang diharapkan.'; end if; execute b; end if;
  -- pengingat: job yang sudah dimulai tidak ditagih laporan harian
  d := pg_get_functiondef('generate_alerts'::regproc);
  if d !~ 'sesi_kerja' then
    b := replace(d, 'and not exists (select 1 from field_reports fr where fr.assignment_id = a.id and fr.report_date = d::date) loop', $r$and not exists (select 1 from field_reports fr where fr.assignment_id = a.id and fr.report_date = d::date)
       and not exists (select 1 from sesi_kerja s where s.assignment_id = a.id and s.tahap = 'lapangan' and (s.mulai at time zone 'Asia/Jakarta')::date <= d::date and coalesce((s.selesai at time zone 'Asia/Jakarta')::date, d::date) >= d::date) loop$r$);
    b := replace(b, 'or exists (select 1 from assignments a where a.id = alerts.entity_id and a.status in (''approved'',''cancelled''))', $r$or exists (select 1 from sesi_kerja s where s.assignment_id = alerts.entity_id and s.tahap = 'lapangan' and (s.mulai at time zone 'Asia/Jakarta')::date <= split_part(alerts.dedup_key, ':', 3)::date)
            or exists (select 1 from assignments a where a.id = alerts.entity_id and a.status in ('approved','cancelled'))$r$);
    b := replace(b, 'Ingatkan PIC mengirim laporan lewat Field App; bila tidak ada kegiatan, catat alasan.', 'Ingatkan PIC menekan Job Mulai bila sudah bekerja. Sesudah itu laporan harian tersusun sendiri.');
    b := replace(b, 'where fr.status = ''submitted'' and fr.created_at', 'where fr.status = ''submitted'' and not fr.otomatis and fr.created_at');
    if (length(b) - length(replace(b, 'sesi_kerja', ''))) / 10 <> 2 or b !~ 'not fr\.otomatis' then raise exception 'generate_alerts berbeda dari yang diharapkan.'; end if; execute b; end if;
  d := pg_get_functiondef('generate_alerts_ext_v040'::regproc);
  if d !~ 'sesi_kerja' then b := replace(d, 'and not exists (select 1 from dp_daily_reports d where d.user_id = pf.id and d.report_date = region_today(pf.region_id) - 1) loop', $r$and not exists (select 1 from dp_daily_reports d where d.user_id = pf.id and d.report_date = region_today(pf.region_id) - 1)
              and not exists (select 1 from sesi_kerja s where (s.mulai at time zone 'Asia/Jakarta')::date <= region_today(pf.region_id) - 1 and coalesce((s.selesai at time zone 'Asia/Jakarta')::date, region_today(pf.region_id)) >= region_today(pf.region_id) - 1 and pf.id = any(orang_sesi(s, region_today(pf.region_id) - 1))) loop$r$); if b = d then raise exception 'generate_alerts_ext_v040 berbeda dari yang diharapkan.'; end if; execute b; end if;
  -- laporan otomatis tidak masuk antrean tinjau
  d := pg_get_viewdef('v_review_queue'::regclass);
  if d !~ 'otomatis' then b := regexp_replace(d, '(fr\.status = ''submitted''::review_status)', '(\1 and not fr.otomatis)'); b := regexp_replace(b, '(d\.status = ''submitted''::review_status)', '(\1 and not d.otomatis)'); if (length(b) - length(replace(b, 'otomatis', ''))) / 8 <> 2 then raise exception 'v_review_queue berbeda dari yang diharapkan.'; end if;
    select reloptions into r from pg_class where oid = 'v_review_queue'::regclass; execute 'create or replace view v_review_queue as ' || b; if 'security_invoker=on' = any(r) or 'security_invoker=true' = any(r) then alter view v_review_queue set (security_invoker = on); end if; end if;
  -- laporan harian di HP: tampilkan yang otomatis dan yang sedang berjalan
  d := pg_get_functiondef('kegiatan_hari'::regproc);
  if d !~ 'otomatis' then b := replace(d, 'union all select c.at, ''lokasi''', $r$union all select (p_tgl + time '17:30') at time zone z, 'otomatis', f.activities, f.assignment_id, a.job_code, a.title, 'lapangan', null, f.points_collected, f.area_ha, null, f.jam_kerja, null, true from field_reports f join assignments a on a.id = f.assignment_id where f.user_id = u and f.report_date = p_tgl and f.otomatis and not exists (select 1 from aktivitas x where x.user_id = u and x.tanggal = p_tgl and x.assignment_id = f.assignment_id)
union all select (p_tgl + time '17:30') at time zone z, 'otomatis', f.activities, null, null, null, 'olah', null, null, null, null, f.work_hours, null, true from dp_daily_reports f where f.user_id = u and f.report_date = p_tgl and f.otomatis and not exists (select 1 from aktivitas x where x.user_id = u and x.tanggal = p_tgl)
union all select (p_tgl + time '08:30') at time zone z, 'otomatis', 'Job berjalan. Laporan hari ini tersusun sendiri saat Job Selesai.', a.id, a.job_code, a.title, s.tahap, null, null, null, null, null, null, true from sesi_kerja s join assignments a on a.id = s.assignment_id and a.status not in ('approved', 'cancelled') where s.selesai is null and (s.mulai at time zone z)::date < p_tgl and p_tgl <= (now() at time zone z)::date and hari_libur(p_tgl) is null and u = any(orang_sesi(s, p_tgl))
union all select c.at, 'lokasi'$r$); if b = d then raise exception 'kegiatan_hari berbeda dari yang diharapkan.'; end if; execute b; end if; end $$;

alter table sesi_kerja enable row level security; revoke all on sesi_kerja from anon, authenticated; grant select on sesi_kerja to authenticated; grant all on sesi_kerja to service_role;
drop policy if exists akun_aktif on sesi_kerja; create policy akun_aktif on sesi_kerja as restrictive for all using ((select my_role()) is not null) with check ((select my_role()) is not null);
drop policy if exists baca on sesi_kerja; create policy baca on sesi_kerja for select using (assignment_id in (select visible_jobs()));
revoke all on function rentang_kerja(timestamptz, timestamptz, date, text), jam_rentang(tstzmultirange), orang_sesi(sesi_kerja, date), jam_orang(uuid, date), job_ditahan(uuid, date, text), laporan_otomatis(uuid), trg_sesi(), dp_harian_murni(), harian_otomatis(date) from public, anon, authenticated;
grant execute on function harian_otomatis(date) to authenticated;
-- job yang sudah ada
insert into sesi_kerja (assignment_id, tahap, mulai, selesai, oleh) select a.id, t, (a.kerja #>> array[t, 'mulai'])::timestamptz, greatest((a.kerja #>> array[t, 'selesai'])::timestamptz, (a.kerja #>> array[t, 'mulai'])::timestamptz), coalesce((select id from profiles where id = (a.kerja #>> array[t, 'oleh_id'])::uuid), case when t <> 'olah' then a.assigned_to end)
  from assignments a, unnest(array['lapangan', 'olah', 'studio']) t where a.kerja #>> array[t, 'mulai'] is not null on conflict do nothing;
do $$ declare r record; begin for r in select id from sesi_kerja where selesai is not null loop perform laporan_otomatis(r.id); end loop; end $$;
select catat_migrasi(81, '81_v3150.sql', null, 'Laporan harian otomatis dari Job Mulai sampai Job Selesai');
notify pgrst, 'reload schema';
commit;
