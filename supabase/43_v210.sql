-- =====================================================================
-- LGIP v2.1.0
--   1. Kesehatan sistem: entri umum "Lintas Divisi" bukan blok, tidak dihitung tanpa PIC
--   2. Versi aplikasi: siapa sudah memakai versi terakhir, dan pemberitahuan ke Section Head
--   3. Usulan job dari Data Processing yang diberi izin; job baru ada setelah disetujui Section Head
-- Aman dijalankan ulang.
-- =====================================================================
create or replace function ganti_fungsi(f text, dari text[], ke text[]) returns void language plpgsql as $$ declare s text; i int; begin
  select pg_get_functiondef(oid) into s from pg_proc where proname = f and pronamespace = 'public'::regnamespace; s := regexp_replace(s, '\n[ \t]+', E'\n', 'g');
  for i in 1..array_length(dari, 1) loop if position(ke[i] in s) > 0 then continue; end if; if position(dari[i] in s) = 0 then raise exception 'Fungsi % berbeda dari versi yang diharapkan (bagian %).', f, i; end if; s := replace(s, dari[i], ke[i]); end loop; execute s; end $$;

-- ---------- 1. kesehatan sistem ----------
do $$ declare s text; u text := $q$l.kind <> 'umum'$q$; begin select pg_get_functiondef('kesehatan_sistem()'::regprocedure) into s;
  if position(u in s) = 0 then s := replace(s, $q$l.active and l.status = 'baku' and not exists$q$, $q$l.active and l.status = 'baku' and l.kind <> 'umum' and not exists$q$);
    if position(u in s) = 0 then raise exception 'Fungsi kesehatan_sistem berbeda dari versi yang diharapkan.'; end if; execute s; end if; end $$;

-- ---------- 2. versi aplikasi tim ----------
create or replace function status_versi() returns jsonb language plpgsql stable security definer set search_path = public as $$ declare b text; begin
  if not is_section_head() then raise exception 'Hanya Section Head yang bisa melihat versi aplikasi tim.'; end if; select value->>'versi' into b from app_setting where key = 'versi_android';
  return (select jsonb_build_object('versi', b, 'total', count(*), 'sudah', count(*) filter (where x.st = 'sudah'), 'lama', count(*) filter (where x.st = 'lama'), 'belum', count(*) filter (where x.st = 'belum'),
      'orang', coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'nama', x.full_name, 'peran', x.role, 'tim', x.tim, 'versi', x.versi, 'perangkat', x.perangkat, 'at', x.at, 'masuk', x.masuk, 'st', x.st) order by array_position(array['belum','lama','sudah'], x.st), x.tim, x.full_name), '[]'))
    from (select p.id, p.full_name, p.role::text as role, r.code as tim, v.versi, v.perangkat, v.at, (select to_jsonb(u)->>'last_sign_in_at' from auth.users u where u.id = p.id) as masuk, case when v.versi is null then 'belum' when versi_angka(v.versi) >= versi_angka(b) then 'sudah' else 'lama' end as st
      from profiles p left join regions r on r.id = p.region_id left join versi_pakai v on v.user_id = p.id where p.active and p.role in ('surveyor','asisten_surveyor','data_processor')) x); end $$;
-- pertama kali membuka versi terakhir: Section Head diberi tahu, lengkap dengan jumlah yang sudah
create or replace function catat_versi(p_versi text, p_perangkat text default null) returns void language plpgsql security definer set search_path = public as $$
declare b text; l text; n int; t int; me profiles%rowtype; begin
  if my_role() is null or p_versi is null or p_versi !~ '^\d+\.\d+\.\d+$' then return; end if;
  select versi into l from versi_pakai where user_id = auth.uid(); select value->>'versi' into b from app_setting where key = 'versi_android'; select * into me from profiles where id = auth.uid();
  insert into versi_pakai (user_id, versi, perangkat, at) values (auth.uid(), left(p_versi, 20), left(p_perangkat, 40), now()) on conflict (user_id) do update set versi = excluded.versi, perangkat = excluded.perangkat, at = now();
  if me.role::text in ('surveyor','asisten_surveyor','data_processor') and versi_angka(p_versi) >= versi_angka(b) and versi_angka(coalesce(l, '0.0.0')) < versi_angka(b) then
    select count(*), count(*) filter (where versi_angka(coalesce(v.versi, '0.0.0')) >= versi_angka(b)) into t, n from profiles p left join versi_pakai v on v.user_id = p.id where p.active and p.role in ('surveyor','asisten_surveyor','data_processor');
    perform notify_users(array(select id from profiles where active and role in ('team_leader','admin')), 'versi_tim', me.full_name || ' sudah memakai LGIP ' || p_versi,
      case when n = t then 'Semua ' || t || ' anggota tim sudah memakai versi terakhir.' else n || ' dari ' || t || ' anggota tim sudah memakai versi terakhir.' end, null); end if; end $$;

-- ---------- 3. usulan job ----------
create table if not exists izin_job (profile_id uuid primary key references profiles(id) on delete cascade, oleh uuid references profiles(id) default auth.uid(), at timestamptz not null default now());
comment on table izin_job is 'Data Processing yang boleh mengajukan job baru di wilayahnya. Job tetap menunggu persetujuan Section Head.';
create sequence if not exists usulan_job_seq;
create table if not exists usulan_job (id uuid primary key, nomor text not null unique, region_id smallint not null references regions(id), judul text not null, isi jsonb not null, alasan text not null,
  status text not null default 'menunggu' check (status in ('menunggu','disetujui','dikembalikan','ditarik')), oleh uuid not null references profiles(id), at timestamptz not null default now(), kirim_at timestamptz not null default now(),
  catatan text, diputus_oleh uuid references profiles(id), diputus_at timestamptz, assignment_id uuid references assignments(id) on delete set null);
create index if not exists usulan_job_status_idx on usulan_job (status, kirim_at); create index if not exists usulan_job_oleh_idx on usulan_job (oleh); create index if not exists usulan_job_region_idx on usulan_job (region_id); create index if not exists usulan_job_asg_idx on usulan_job (assignment_id);
alter table izin_job enable row level security; alter table usulan_job enable row level security;
revoke all on izin_job, usulan_job from anon, authenticated; revoke all on sequence usulan_job_seq from anon, authenticated; grant select on izin_job, usulan_job to authenticated;
drop policy if exists izin_job_read on izin_job; create policy izin_job_read on izin_job for select to authenticated using ((select my_role()) is not null and (profile_id = (select auth.uid()) or (select is_section_head())));
drop policy if exists usulan_job_read on usulan_job; create policy usulan_job_read on usulan_job for select to authenticated using ((select my_role()) is not null and (oleh = (select auth.uid()) or (select is_section_head())));
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then execute 'grant all on izin_job, usulan_job to service_role'; end if; end $$;

create or replace function boleh_ajukan_job() returns boolean language sql stable security definer set search_path = public as $$ select exists (select 1 from izin_job i join profiles p on p.id = i.profile_id where p.id = auth.uid() and p.active and p.role = 'data_processor' and p.region_id is not null) $$;
create or replace function atur_izin_job(p_user uuid, p_izin boolean) returns void language plpgsql security definer set search_path = public as $$ begin
  if not is_section_head() then raise exception 'Izin mengajukan job diatur Section Head.'; end if;
  if not p_izin then delete from izin_job where profile_id = p_user; return; end if;
  if not exists (select 1 from profiles where id = p_user and active and role = 'data_processor' and region_id is not null) then raise exception 'Izin ini untuk Data Processing yang aktif dan punya wilayah.'; end if;
  insert into izin_job (profile_id) values (p_user) on conflict do nothing;
  perform notify_users(array[p_user], 'izin_job', 'Anda dapat mengajukan job baru', 'Job yang Anda ajukan berjalan setelah disetujui Section Head.', null); end $$;

-- isi usulan yang diterima: hanya kolom yang dikenal, semuanya diperiksa. p_region kosong: diperiksa untuk Section Head
create or replace function periksa_usulan(p jsonb, p_region smallint) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare k text := p->>'category'; l ref_location%rowtype; w work_orders%rowtype; tm uuid[]; r jsonb; g text; begin
  if coalesce(k, '') not in ('lapangan','studio') then raise exception 'Pilih cara kerja job.'; end if;
  select * into l from ref_location where id = (p->>'location_id')::uuid and active and status = 'baku'; if not found then raise exception 'Pilih blok dari daftar wilayah kerja.'; end if;
  if p_region is not null and l.region_id <> p_region then raise exception 'Blok % di luar wilayah Anda.', l.name; end if;
  foreach g in array array['klasifikasi','type','object'] loop
    if not exists (select 1 from ref_job_opsi o where o.grup = g and o.active and o.kode = p->>(case g when 'klasifikasi' then 'klas' when 'type' then 'tipe' else 'objek' end)) then raise exception 'Pilih % job dari daftar.', g; end if; end loop;
  if not exists (select 1 from profiles where id = (p->>'assigned_to')::uuid and active and (p_region is null or region_id = p_region)
      and (role = 'surveyor' or k = 'studio' and role = 'data_processor' or p_region is null and role = 'asisten_surveyor')) then raise exception 'Pilih PIC dari tim di wilayah ini.'; end if;
  tm := array(select distinct x::uuid from jsonb_array_elements_text(case when jsonb_typeof(p->'team_member_ids') = 'array' then p->'team_member_ids' else '[]' end) x where x <> p->>'assigned_to');
  if exists (select 1 from unnest(tm) t left join profiles q on q.id = t where q.id is null or not q.active or p_region is not null and q.region_id is distinct from p_region) then raise exception 'Anggota tim harus dari wilayah ini.'; end if;
  if nullif(p->>'work_date', '') is null or nullif(p->>'due_date', '') is null then raise exception 'Isi tanggal mulai dan tenggat.'; end if;
  if (p->>'due_date')::date < (p->>'work_date')::date then raise exception 'Tenggat tidak boleh sebelum tanggal mulai.'; end if;
  if nullif(p->>'work_order_id', '') is not null then select * into w from work_orders where id = (p->>'work_order_id')::uuid and status in ('baru','diproses');
    if not found or p_region is not null and w.region_id is not null and w.region_id <> p_region then raise exception 'Work Order tidak aktif atau di luar wilayah Anda.'; end if; end if;
  r := jsonb_build_object('category', k, 'location_id', l.id, 'klas', p->>'klas', 'tipe', p->>'tipe', 'objek', p->>'objek', 'bagian', left(nullif(trim(p->>'bagian'), ''), 80), 'assigned_to', p->>'assigned_to', 'team_member_ids', to_jsonb(tm), 'work_date', p->>'work_date', 'due_date', p->>'due_date',
    'priority', case when p->>'priority' in ('1','2','3') then (p->>'priority')::int else 2 end, 'description', left(nullif(trim(p->>'description'), ''), 4000), 'work_order_id', w.id, 'target_points', nullif(p->>'target_points', '')::int, 'target_area_ha', nullif(p->>'target_area_ha', '')::numeric,
    'durasi_hari', nullif(p->>'durasi_hari', '')::int, 'durasi_penuh', coalesce((p->>'durasi_penuh')::boolean, false), 'spek', case when jsonb_typeof(p->'spek') = 'object' and length((p->'spek')::text) < 4000 then p->'spek' end, 'lanjutan_dari', nullif(p->>'lanjutan_dari', ''));
  return jsonb_strip_nulls(r); end $$;

create or replace function ajukan_job(p_id uuid, p jsonb, p_alasan text) returns text language plpgsql security definer set search_path = public as $$
declare u usulan_job%rowtype; v jsonb; j text; rg smallint := my_region(); begin
  if not boleh_ajukan_job() then raise exception 'Anda belum diberi izin mengajukan job. Hubungi Section Head.'; end if;
  if length(coalesce(trim(p_alasan), '')) < 5 then raise exception 'Isi dasar pekerjaan, misalnya siapa yang meminta.'; end if;
  v := periksa_usulan(p, rg); if not boleh_blok((v->>'location_id')::uuid) then raise exception 'Blok ini di luar wilayah kerja Anda.'; end if;
  if v ? 'lanjutan_dari' and not can_see_assignment((v->>'lanjutan_dari')::uuid) then v := v - 'lanjutan_dari'::text; end if;
  j := concat_ws(' ', opsi_nama('object', v->>'objek'), v->>'bagian') || ' di ' || (select name from ref_location where id = (v->>'location_id')::uuid);
  select * into u from usulan_job where id = p_id for update;
  if found then
    if u.oleh <> auth.uid() then raise exception 'Usulan ini bukan milik Anda.'; end if; if u.status not in ('menunggu','dikembalikan') then raise exception 'Usulan ini sudah diputuskan.'; end if;
    update usulan_job set isi = v, judul = j, alasan = left(trim(p_alasan), 1000), status = 'menunggu', kirim_at = now(), catatan = null, diputus_oleh = null, diputus_at = null where id = p_id;
  else
    insert into usulan_job (id, nomor, region_id, judul, isi, alasan, oleh) values (p_id, 'USL-' || to_char(now() at time zone 'Asia/Jakarta', 'YYMMDD') || '-' || lpad(nextval('usulan_job_seq')::text, 3, '0'), rg, j, v, left(trim(p_alasan), 1000), auth.uid()) returning * into u; end if;
  perform notify_users(array(select id from profiles where active and role in ('team_leader','admin')), 'usul_job', 'Usulan job ' || u.nomor, (select full_name from profiles where id = auth.uid()) || ' mengajukan ' || j || '. Menunggu persetujuan Anda.', null);
  return u.nomor; end $$;

create or replace function tarik_usulan(p_id uuid) returns void language plpgsql security definer set search_path = public as $$ begin
  update usulan_job set status = 'ditarik', diputus_at = now() where id = p_id and oleh = auth.uid() and status in ('menunggu','dikembalikan'); if not found then raise exception 'Usulan tidak ditemukan atau sudah diputuskan.'; end if; end $$;

-- keputusan Section Head. Disetujui: barulah job dibuat, dengan isi usulan atau isi yang sudah diperbaiki Section Head
create or replace function putus_usulan(p_id uuid, p_setuju boolean, p_catatan text default null, p jsonb default null) returns text language plpgsql security definer set search_path = public as $$
declare u usulan_job%rowtype; v jsonb; a uuid := gen_random_uuid(); k text; begin
  if not is_section_head() then raise exception 'Usulan job diputuskan Section Head.'; end if;
  select * into u from usulan_job where id = p_id for update; if not found or u.status <> 'menunggu' then raise exception 'Usulan tidak ditemukan atau sudah diputuskan.'; end if;
  if not coalesce(p_setuju, false) then
    if coalesce(trim(p_catatan), '') = '' then raise exception 'Alasan pengembalian wajib diisi.'; end if;
    update usulan_job set status = 'dikembalikan', catatan = left(trim(p_catatan), 1000), diputus_oleh = auth.uid(), diputus_at = now() where id = p_id;
    perform notify_users(array[u.oleh], 'usul_putus', 'Usulan job ' || u.nomor || ' dikembalikan', left(trim(p_catatan), 300), null); return null; end if;
  v := periksa_usulan(coalesce(p, u.isi), null);
  insert into assignments (id, title, category, location_id, klas, tipe, objek, bagian, assigned_to, team_member_ids, work_date, due_date, priority, description, work_order_id, target_points, target_area_ha, durasi_hari, durasi_penuh, spek, lanjutan_dari, proposal_note, job_decided_by, job_decided_at)
  values (a, coalesce(opsi_nama('object', v->>'objek'), 'Job'), v->>'category', (v->>'location_id')::uuid, v->>'klas', v->>'tipe', v->>'objek', v->>'bagian', (v->>'assigned_to')::uuid, array(select x::uuid from jsonb_array_elements_text(coalesce(v->'team_member_ids', '[]')) x), (v->>'work_date')::date, (v->>'due_date')::date, (v->>'priority')::smallint, v->>'description', (v->>'work_order_id')::uuid,
    (v->>'target_points')::int, (v->>'target_area_ha')::numeric, (v->>'durasi_hari')::int, coalesce((v->>'durasi_penuh')::boolean, false), v->'spek', (v->>'lanjutan_dari')::uuid, 'Diajukan ' || (select full_name from profiles where id = u.oleh) || ' (' || u.nomor || '): ' || u.alasan, auth.uid(), now());
  select job_code into k from assignments where id = a;
  update usulan_job set status = 'disetujui', isi = v, catatan = nullif(trim(p_catatan), ''), diputus_oleh = auth.uid(), diputus_at = now(), assignment_id = a where id = p_id;
  perform notify_users(array[u.oleh], 'usul_putus', 'Usulan job ' || u.nomor || ' disetujui', 'Terbit sebagai ' || k || '. PIC sudah diberi tahu.', a); return k; end $$;

-- daftar untuk layar: Section Head melihat semua, pengusul melihat miliknya
create or replace function daftar_usulan() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(q) order by (q.status = 'menunggu') desc, q.kirim_at desc), '[]') from (select u.id, u.nomor, u.judul, u.isi, u.alasan, u.status, u.catatan, u.at, u.kirim_at, u.diputus_at, u.oleh, o.full_name as pengusul, r.code as tim, l.name as blok, x.full_name as pic,
      (select string_agg(m.full_name, ', ' order by m.full_name) from profiles m where m.id::text in (select jsonb_array_elements_text(coalesce(u.isi->'team_member_ids', '[]')))) as anggota, concat_ws(' · ', opsi_nama('klasifikasi', u.isi->>'klas'), opsi_nama('type', u.isi->>'tipe')) as jenis, w.code as wo, a.job_code, u.assignment_id
    from usulan_job u join profiles o on o.id = u.oleh join regions r on r.id = u.region_id left join ref_location l on l.id = (u.isi->>'location_id')::uuid left join profiles x on x.id = (u.isi->>'assigned_to')::uuid left join work_orders w on w.id = (u.isi->>'work_order_id')::uuid left join assignments a on a.id = u.assignment_id
    where my_role() is not null and (is_section_head() or u.oleh = auth.uid()) and (u.status = 'menunggu' or u.kirim_at > now() - interval '60 days') order by (u.status = 'menunggu') desc, u.kirim_at desc limit 200) q $$;

-- masuk antrean keputusan yang sama dengan hal lain
alter table approvals drop constraint if exists approvals_entity_type_check;
alter table approvals add constraint approvals_entity_type_check check (entity_type in ('field_report','survey_file','qaqc_run','qaqc_release','deliverable','assignment','job_proposal','usulan_job','processing_report','dp_daily_report','change_request'));
do $$ declare s text; begin select replace(pg_get_viewdef('v_review_queue'::regclass), 'DD Mon', 'DD/MM') into s; if position('usulan_job' in s) = 0 then
  execute 'create or replace view v_review_queue with (security_invoker = true) as ' || rtrim(trim(s), ';') || $q$ union all select 'usulan_job'::text, u.id, null::text, u.region_id, (pf.full_name || ' — ') || u.judul, u.kirim_at, 'team_leader'::app_role from usulan_job u join profiles pf on pf.id = u.oleh where u.status = 'menunggu'$q$; end if; end $$;
select ganti_fungsi('decide', array[$a$elsif p_entity = 'processing_report' then$a$], array[$a$elsif p_entity = 'usulan_job' then
perform putus_usulan(p_id, p_decision = 'approved', p_note);
elsif p_entity = 'processing_report' then$a$]);

-- ---------- 4. teks peringatan dan rekomendasi: tanggal dan istilah Indonesia ----------
do $$ declare r record; s text; begin
  for r in select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname in ('generate_alerts','generate_alerts_ext_v030','generate_alerts_ext_v040','cc_executive_summary') loop
    s := pg_get_functiondef(r.oid); if position('DD Mon' in s) > 0 then execute replace(replace(replace(s, 'DD Mon YYYY', 'DD/MM/YYYY'), 'DD Mon', 'DD/MM'), 'Alert aktif: %s kritis, %s warning', 'Peringatan aktif: %s kritis, %s perlu perhatian'); end if; end loop;
  s := pg_get_functiondef('cc_recommendations()'::regprocedure);
  if position('Bottleneck approval' in s) > 0 then
    s := replace(s, $q$'Bottleneck approval', q.approver::text,$q$, $q$'Antrean persetujuan', case q.approver::text when 'team_leader' then 'Section Head' when 'head_geodetic' then 'Head of Masterplanning' else q.approver::text end,$q$);
    s := replace(s, $q$'Progres %s%% vs waktu %s%%; %s penugasan terlambat; %s alert kritis',$q$, $q$'Progres %s%%, waktu terpakai %s; %s penugasan terlambat; %s peringatan kritis',$q$);
    s := replace(s, 'h.progress_pct, h.elapsed_pct, h.overdue_assignments', $q$h.progress_pct, coalesce(h.elapsed_pct || '%', 'belum terbaca'), h.overdue_assignments$q$);
    s := replace(s, 'Coaching teknis / refresh SOP OL-SVY', 'Pembinaan teknis dan ulang SOP OL-SVY'); if position('Bottleneck approval' in s) > 0 then raise exception 'Fungsi cc_recommendations berbeda dari versi yang diharapkan.'; end if; execute s; end if; end $$;

do $$ declare f text; begin
  foreach f in array array['status_versi()','catat_versi(text,text)','boleh_ajukan_job()','atur_izin_job(uuid,boolean)','ajukan_job(uuid,jsonb,text)','tarik_usulan(uuid)','putus_usulan(uuid,boolean,text,jsonb)','daftar_usulan()'] loop execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop;
  execute 'revoke all on function periksa_usulan(jsonb,smallint) from public, anon, authenticated'; end $$;
drop function ganti_fungsi(text, text[], text[]);
insert into app_setting (key, value) values ('versi_android', '{"versi":"2.1.0","url":"https://github.com/herdiprasetyolippoland-eng/lgip/releases/download/field-build-36/LGIP-Field-36.apk","aktif":true}') on conflict (key) do update set value = app_setting.value || (excluded.value - 'aktif'), updated_at = now();
insert into app_setting (key, value) values ('versi', '"2.1.0"') on conflict (key) do update set value = excluded.value, updated_at = now();
notify pgrst, 'reload schema';
