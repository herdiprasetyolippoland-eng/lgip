-- =====================================================================
-- LGIP v2.3.0. Jalankan setelah 45_v220_akses.sql
--   1. Sabtu dan Minggu hari libur; cuti bersama pemerintah berlaku; kerja di akhir pekan diingatkan tukar day-off
--   2. Skor KPI di Android menurut peran: Section Head semua tim, Data Processing dirinya, PIC dirinya dan asistennya,
--      Head of Masterplanning semua tim dan Section Head
-- Aman dijalankan ulang.
-- =====================================================================
-- ---------- 1. libur ----------
create or replace function hari_libur(d date) returns text language sql stable security definer set search_path = public as $$
  select coalesce((select nama from ref_libur where tanggal = d and aktif), case extract(isodow from d) when 6 then 'Sabtu' when 7 then 'Minggu' end) $$;
-- lama dalam jam, tanpa jam pada hari libur dan akhir pekan (WIB)
create or replace function jam_tanpa_libur(a timestamptz, b timestamptz) returns numeric language sql stable security definer set search_path = public as $$
  select case when a is null or b is null then null else greatest(0, extract(epoch from b - a) / 3600.0 - coalesce((select sum(greatest(0, extract(epoch from least(b, (g::date + 1)::timestamp at time zone 'Asia/Jakarta') - greatest(a, g::date::timestamp at time zone 'Asia/Jakarta')) / 3600.0))
    from generate_series((a at time zone 'Asia/Jakarta')::date, (b at time zone 'Asia/Jakarta')::date, interval '1 day') g where hari_libur(g::date) is not null), 0))::numeric end $$;
-- waktu sekarang dikurangi sejumlah jam kerja. Dipakai batas peringatan, supaya jam libur tidak ikut dihitung
create or replace function mundur_kerja(hours int default 0, days int default 0, secs int default 0) returns timestamptz language plpgsql stable security definer set search_path = public as $$
declare sisa numeric := hours * 3600.0 + days * 86400.0 + secs; t timestamptz := now(); a timestamptz; n int := 0; begin
  while n < 400 loop n := n + 1; a := date_trunc('day', (t - interval '1 microsecond') at time zone 'Asia/Jakarta') at time zone 'Asia/Jakarta';
    if hari_libur((a at time zone 'Asia/Jakarta')::date) is null then if extract(epoch from t - a) >= sisa then return t - make_interval(secs => sisa); end if; sisa := sisa - extract(epoch from t - a); end if; t := a; end loop; return t; end $$;
do $$ declare s text; f text; n int; begin
  foreach f in array array['generate_alerts_ext_v040()','generate_alerts_ext_v091()'] loop s := pg_get_functiondef(f::regprocedure);
    if position('mundur_kerja(' in s) = 0 then if position('now() - make_interval(' in s) = 0 then raise exception 'Fungsi % berbeda dari versi yang diharapkan.', f; end if; execute replace(s, 'now() - make_interval(', 'mundur_kerja('); end if; end loop;
  s := pg_get_functiondef('generate_alerts()'::regprocedure);
  if position('mundur_kerja(' in s) = 0 then if position('fr.created_at < now() - make_interval(' in s) = 0 then raise exception 'Fungsi generate_alerts berbeda dari versi yang diharapkan.'; end if; execute replace(s, 'fr.created_at < now() - make_interval(', 'fr.created_at < mundur_kerja('); end if;
  s := pg_get_functiondef('escalate_alerts()'::regprocedure);   -- peringatan kritis tetap diteruskan pada hari libur
  if position('mundur_kerja(' in s) = 0 then if position('now() - make_interval(secs => (r.escalate_after_hours * 3600)::int)' in s) = 0 then raise exception 'Fungsi escalate_alerts berbeda dari versi yang diharapkan.'; end if;
    execute replace(s, 'now() - make_interval(secs => (r.escalate_after_hours * 3600)::int)', 'case when a.severity::text = ''critical'' then now() - make_interval(secs => (r.escalate_after_hours * 3600)::int) else mundur_kerja(secs => (r.escalate_after_hours * 3600)::int) end'); end if; end $$;
-- pengingat akhir pekan mengikuti pilihan Section Head; libur di kalender selalu diingatkan
do $$ declare s text := pg_get_functiondef('catat_kerja_libur(uuid,date,uuid,boolean)'::regprocedure); a text := 'if nm is null and extract(isodow from p_tgl) >= 6 and setting_on(''tukar_akhir_pekan'') then nm := case extract(isodow from p_tgl) when 6 then ''Sabtu'' else ''Minggu'' end; end if; if nm is null then return; end if;'; begin
  if position('not exists (select 1 from ref_libur' in s) = 0 then if position(a in s) = 0 then raise exception 'Fungsi catat_kerja_libur berbeda dari versi yang diharapkan.'; end if;
    execute replace(s, a, 'if nm is null then return; end if; if extract(isodow from p_tgl) >= 6 and not setting_on(''tukar_akhir_pekan'') and not exists (select 1 from ref_libur where tanggal = p_tgl and aktif) then return; end if;'); end if; end $$;
-- keputusan Section Head 26 Desember 2026: cuti bersama pemerintah berlaku, akhir pekan diingatkan. Sekali saja, sesudah itu mengikuti Portal
do $$ begin if not exists (select 1 from app_setting where key = 'libur_v230') then
  update ref_libur set aktif = true, diubah_at = now() where jenis = 'cuti_bersama' and not aktif;
  insert into app_setting (key, value) values ('tukar_akhir_pekan', 'true') on conflict (key) do update set value = 'true', updated_at = now();
  insert into app_setting (key, value) values ('libur_v230', 'true'); end if; end $$;
comment on table ref_libur is 'Sumber 2027: SKB 3 Menteri 1205/3/2 Tahun 2026. Cuti bersama berlaku menurut keputusan Section Head 26 Desember 2026. Sabtu dan Minggu libur tanpa dicatat di sini.';
update alerts set status = 'resolved', resolved_at = now(), resolution_note = 'Hari libur, tidak wajib lapor' where status <> 'resolved' and split_part(dedup_key, ':', 1) in ('A02','A16') and split_part(dedup_key, ':', 3) ~ '^\d{4}-\d\d-\d\d' and hari_libur(left(split_part(dedup_key, ':', 3), 10)::date) is not null;

-- ---------- 2. KPI menurut peran ----------
-- lgip.kpi hanya dipasang kpi_tampil() selama ia menghitung, lalu dilepas lagi. Klien tidak bisa memasangnya
create or replace function kpi_role_ok() returns boolean language sql stable set search_path = public as $$ select auth.uid() is null or coalesce(my_role() in ('team_leader','head_geodetic','executive','admin'), false) or coalesce(current_setting('lgip.kpi', true), '') = 'ya' $$;
do $$ declare s text := pg_get_functiondef('kpi_visible(uuid)'::regprocedure); a text := 'select coalesce(my_role() in (''team_leader'',''head_geodetic'',''executive'',''admin''), false)'; begin
  if position('lgip.kpi' in s) = 0 then if position(a in s) = 0 then raise exception 'Fungsi kpi_visible berbeda dari versi yang diharapkan.'; end if; execute replace(s, a, a || ' or coalesce(current_setting(''lgip.kpi'', true), '''') = ''ya'''); end if; end $$;
-- asisten seorang PIC pada satu bulan: yang ada di tim jobnya
create or replace function asisten_pic(p_pic uuid, p_bulan date) returns uuid[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct p.id), '{}') from assignments a cross join lateral unnest(a.team_member_ids) m join profiles p on p.id = m and p.active and p.role = 'asisten_surveyor'
  where a.assigned_to = p_pic and a.status <> 'cancelled' and a.work_date < p_bulan + interval '1 month' and coalesce(a.due_date, a.work_date) >= p_bulan $$;
create or replace function kpi_tampil(p_bulan date default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare u uuid := auth.uid(); r text := my_role()::text; b date := date_trunc('month', coalesce(p_bulan, wib_today()))::date; siapa uuid[]; hasil jsonb; sh jsonb; begin
  if u is null or r is null then raise exception 'Masuk dulu.'; end if; if b > wib_today() then b := date_trunc('month', wib_today())::date; end if;
  if r in ('team_leader','admin','head_geodetic','executive') then select array_agg(id) into siapa from profiles where active; sh := kpi_sh(b);
  elsif r = 'data_processor' then siapa := array[u]; elsif r = 'surveyor' then siapa := u || asisten_pic(u, b); else raise exception 'Skor KPI tidak ditampilkan untuk peran ini.'; end if;
  perform set_config('lgip.kpi', 'ya', true);
  select coalesce(jsonb_agg(to_jsonb(k) || jsonb_build_object('lalu', l.skor, 'tim', g.name, 'kode_tim', g.code, 'ast_tepat', case when k.role = 'asisten_surveyor' then kpi_ast(k.user_id, b, 'tepat') end, 'ast_ok', case when k.role = 'asisten_surveyor' then kpi_ast(k.user_id, b, 'ok') end) order by k.region_id, array_position(array['data_processor','surveyor','asisten_surveyor'], k.role::text), k.full_name), '[]') into hasil
    from v_kpi_person_month k left join v_kpi_person_month l on l.user_id = k.user_id and l.bulan = (b - interval '1 month')::date left join regions g on g.id = k.region_id where k.bulan = b and k.user_id = any(siapa);
  perform set_config('lgip.kpi', '', true);
  return jsonb_build_object('bulan', b, 'peran', r, 'sh', sh, 'orang', hasil, 'target', (select jsonb_object_agg(key, target) from kpi_targets)); end $$;

do $$ declare f text; sr boolean := exists (select 1 from pg_roles where rolname = 'service_role'); begin
  foreach f in array array['asisten_pic(uuid,date)','mundur_kerja(int,int,int)'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['kpi_tampil(date)','kpi_role_ok()','hari_libur(date)','jam_tanpa_libur(timestamptz,timestamptz)'] loop execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; if sr then execute 'grant execute on function ' || f || ' to service_role'; end if; end loop; end $$;
insert into app_setting (key, value) values ('versi_android', '{"versi":"2.3.0","url":"https://github.com/herdiprasetyolippoland-eng/lgip/releases/download/field-build-38/LGIP-Field-38.apk","aktif":true}') on conflict (key) do update set value = app_setting.value || (excluded.value - 'aktif'), updated_at = now();
insert into app_setting (key, value) values ('versi', '"2.3.0"') on conflict (key) do update set value = excluded.value, updated_at = now();
notify pgrst, 'reload schema';
