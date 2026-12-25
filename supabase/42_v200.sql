-- =====================================================================
-- LGIP v2.0.0 — versi uji coba 4 Januari 2027
--   1. Catatan ekspor koordinat: siapa, job mana, kapan, lewat HP atau Portal. Hanya Section Head yang membacanya
--   2. Kerapatan titik per klasifikasi job, diatur Section Head, dipakai HP untuk menandai celah data
--   3. Ringkasan terrain dari HP (metadata.terrain_hp) tampil di Kontrol mutu dan Ruang Olah
--   4. job_info(): isi kartu informasi saat titik job di Command Center didekati
-- Aman dijalankan ulang.
-- =====================================================================
create or replace function ganti_fungsi(f text, dari text[], ke text[]) returns void language plpgsql as $$ declare s text; i int; begin
  select pg_get_functiondef(oid) into s from pg_proc where proname = f and pronamespace = 'public'::regnamespace; s := regexp_replace(s, '\n[ \t]+', E'\n', 'g');
  for i in 1..array_length(dari, 1) loop if position(ke[i] in s) > 0 then continue; end if; if position(dari[i] in s) = 0 then raise exception 'Fungsi % berbeda dari versi yang diharapkan (bagian %).', f, i; end if; s := replace(s, dari[i], ke[i]); end loop; execute s; end $$;

-- ---------- 1. catatan ekspor koordinat ----------
create table if not exists ekspor_koordinat (id uuid primary key, assignment_id uuid references assignments(id) on delete set null, job_code text, berkas text not null, isi jsonb not null default '{}', cara text not null check (cara in ('hp_simpan','hp_lampir','portal')), oleh uuid not null references profiles(id), dibuat timestamptz not null, at timestamptz not null default now());
create index if not exists ekspor_koordinat_at on ekspor_koordinat (dibuat desc); create index if not exists ekspor_koordinat_job on ekspor_koordinat (assignment_id); create index if not exists ekspor_koordinat_oleh on ekspor_koordinat (oleh);
alter table ekspor_koordinat enable row level security; revoke all on ekspor_koordinat from anon, authenticated; grant select on ekspor_koordinat to authenticated;
drop policy if exists ekspor_read on ekspor_koordinat; create policy ekspor_read on ekspor_koordinat for select to authenticated using ((select is_section_head()));
-- p = {id, job, berkas, isi:{format, titik, garis, kontur, ...}, cara, at}. HP boleh mengirimnya belakangan setelah ada sinyal, jadi waktu di HP ikut disimpan
create or replace function catat_ekspor(p jsonb) returns void language plpgsql security definer set search_path = public as $$ declare j uuid := nullif(p->>'job', '')::uuid; w timestamptz := coalesce((p->>'at')::timestamptz, now()); begin
  if my_role() is null then raise exception 'Akun tidak aktif.'; end if; if p->>'id' is null or coalesce(trim(p->>'berkas'), '') = '' then raise exception 'Catatan ekspor tidak lengkap.'; end if;
  if j is not null and not can_see_assignment(j) then j := null; end if; if w > now() + interval '5 minutes' or w < now() - interval '90 days' then w := now(); end if;
  insert into ekspor_koordinat (id, assignment_id, job_code, berkas, isi, cara, oleh, dibuat) values ((p->>'id')::uuid, j, (select job_code from assignments where id = j), left(p->>'berkas', 200), case when length(coalesce(p->>'isi', '')) < 1000 then coalesce(p->'isi', '{}') else '{}' end, coalesce(p->>'cara', 'hp_simpan'), auth.uid(), w) on conflict (id) do nothing; end $$;

-- ---------- 2. kerapatan titik ----------
do $$ begin if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'ref_job_type' and column_name = 'kerapatan_m') then
  alter table ref_job_type add column kerapatan_m numeric check (kerapatan_m between 1 and 500); update ref_job_type set kerapatan_m = 10 where key = 'topografi'; end if; end $$;
comment on column ref_job_type.kerapatan_m is 'Jarak grid titik yang diminta (m). HP menandai celah bila sisi segitiga lebih dari 1,5 kalinya. Kosong: 4 kali jarak rata-rata berkas itu.';
do $$ declare s text; a text := '''blok'', l.name,'; begin select pg_get_functiondef(oid) into s from pg_proc where proname = 'aturan_qa' and pronamespace = 'public'::regnamespace;
  if position('kerapatan_m' in s) = 0 then if position(a in s) = 0 then raise exception 'Fungsi aturan_qa berbeda dari versi yang diharapkan.'; end if;
    execute replace(s, a, '''jarak'', (select t.kerapatan_m from ref_job_type t where t.key = a.job_type), ' || a); end if; end $$;
select ganti_fungsi('job_room', array[$a$'minta', t.data_required,$a$, $a$'qa_hp', f.metadata->'qa_hp',$a$], array[$a$'minta', t.data_required, 'kerapatan', t.kerapatan_m,$a$, $a$'qa_hp', f.metadata->'qa_hp', 'terrain_hp', f.metadata->'terrain_hp',$a$]);

-- ---------- 3. ringkasan terrain di kontrol mutu ----------
select ganti_fungsi('kontrol_qa', array[$a$f.metadata->'qa_hp' as hp,$a$], array[$a$f.metadata->'qa_hp' as hp, f.metadata->'terrain_hp' as terrain,$a$]);

-- ---------- 4. informasi job untuk Command Center ----------
create or replace function job_info(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare a assignments%rowtype; rg smallint; h date; m date; sd boolean; r jsonb; begin
  if is_field_role() then raise exception 'Halaman ini untuk Portal.'; end if; if not can_see_assignment(p) then raise exception 'Job tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  select * into a from assignments where id = p; select region_id into rg from projects where id = a.project_id; h := region_today(rg);
  select (min((v->>'mulai')::timestamptz) at time zone coalesce((select timezone from regions where id = rg), 'Asia/Jakarta'))::date into m from jsonb_each(a.kerja) e(k, v) where jsonb_typeof(v) = 'object' and v->>'mulai' is not null; sd := m is not null; m := coalesce(m, a.work_date);
  select jsonb_build_object('id', a.id, 'at', now(),
    'wo', (select jsonb_build_object('kode', w.code, 'judul', w.title, 'dari', coalesce(nullif(w.requesting_division, ''), w.requester_name), 'tenggat', w.due_date, 'jobs', (select count(*) from assignments x where x.work_order_id = w.id and x.status <> 'cancelled'), 'selesai', (select count(*) from assignments x where x.work_order_id = w.id and x.status = 'approved')) from work_orders w where w.id = a.work_order_id),
    'jadwal', jsonb_build_object('mulai', m, 'sudah', sd, 'rencana', a.work_date, 'tenggat', a.due_date, 'kini', h, 'total', greatest(a.due_date - m + 1, 1), 'ke', greatest(h - m + 1, 0), 'sisa', a.due_date - h),
    'langkah', job_steps(a.id), 'kurang', to_jsonb(job_kurang(a.id)), 'target', jsonb_build_object('ha', a.target_area_ha, 'titik', a.target_points),
    'lapangan', (select jsonb_build_object('laporan', count(*), 'titik', coalesce(sum(points_collected), 0), 'ha', coalesce(sum(area_ha), 0), 'akhir', max(report_date), 'kendala', (select left(z.obstacles, 160) from field_reports z where z.assignment_id = a.id and coalesce(trim(z.obstacles), '') <> '' order by z.report_date desc, z.created_at desc limit 1)) from field_reports where assignment_id = a.id),
    'data', (select count(*) from survey_files f where f.assignment_id = a.id and f.stage = 'raw'),
    'hp', (select (f.metadata->'qa_hp') - array['temuan','ringkas'] from survey_files f where f.assignment_id = a.id and f.stage = 'raw' and f.metadata ? 'qa_hp' order by f.uploaded_at desc limit 1),
    'terrain', (select f.metadata->'terrain_hp' from survey_files f where f.assignment_id = a.id and f.stage = 'raw' and f.metadata ? 'terrain_hp' order by f.uploaded_at desc limit 1),
    'server', (select jsonb_build_object('hasil', q.result, 'skor', q.score, 'at', q.run_at) from qaqc_runs q join survey_files f on f.id = q.file_id where f.assignment_id = a.id order by q.run_at desc limit 1),
    'surface', (select s.name from surfaces s where s.assignment_id = a.id order by s.created_at desc limit 1),
    'ingat', (select coalesce(jsonb_agg(jsonb_build_object('t', z.title, 's', z.severity)), '[]') from (select title, severity from alerts where entity_id = a.id and status <> 'resolved' order by array_position(array['critical','warning','info'], severity::text) limit 3) z),
    'wilayah', (select jsonb_build_object('aktif', count(*) filter (where x.status in ('planned','in_progress','returned','submitted')), 'telat', count(*) filter (where x.status in ('planned','in_progress','returned','submitted') and x.due_date < h), 'selesai', count(*) filter (where x.status = 'approved' and x.updated_at > now() - interval '30 days')) from assignments x join projects q on q.id = x.project_id where q.region_id = rg and x.job_approval = 'approved' and x.id in (select visible_jobs()))) into r; return r; end $$;

do $$ declare f text; begin foreach f in array array['catat_ekspor(jsonb)','job_info(uuid)'] loop execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop; end $$;
drop function ganti_fungsi(text, text[], text[]);
insert into app_setting (key, value) values ('versi_android', '{"versi":"2.0.0","url":"https://github.com/herdiprasetyolippoland-eng/lgip/releases/download/field-build-35/LGIP-Field-35.apk","aktif":true}') on conflict (key) do update set value = app_setting.value || (excluded.value - 'aktif'), updated_at = now();
insert into app_setting (key, value) values ('versi', '"2.0.0"') on conflict (key) do update set value = excluded.value, updated_at = now();
notify pgrst, 'reload schema';
