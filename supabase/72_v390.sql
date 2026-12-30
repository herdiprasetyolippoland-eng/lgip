-- =====================================================================
-- LGIP v3.9.0 — Fase 2 paket 2.3: alat, posisi, titik resmi, dan perimeter lahan (keputusan Section Head 31 Desember 2026)
--   1. ref_batas_validasi : batas jarak posisi ke blok dan aturan perimeter (kali beda tinggi, lebar terkecil, lajur dalam) di Data induk
--   2. field_checkins     : alat terisi dari job, jarak ke blok tersimpan, alasan boleh diisi. Posisi jauh hanya peringatan
--   3. survey_files       : equipment_ids, semua alat yang dipakai job saat berkas dikirim; ikut ke versi olah; bisa dikoreksi
--   4. job_titik          : titik resmi per job untuk PIC job, dihitung dari berkas yang disetujui, masuk bulan persetujuan
--   5. v_kpi_person_month : kolom titik = titik resmi; angka laporan pindah ke titik_lapor. Skor tidak berubah (titik tidak ikut skor)
--   6. catatan_terrain    : jenis perimeter; batas lebar surface dinaikkan dari 100 m ke 500 m
-- Tidak ada kolom atau data lama yang dihapus. Aman dijalankan ulang.
-- =====================================================================

-- ---------- 1. Data induk ----------
insert into ref_batas_validasi (kode, nama, nilai, satuan, uraian, urut) values
  ('jarak_proyek_km', 'Posisi jauh, proyek berbatas', 0.5, 'km', 'Peringatan bila posisi petugas lebih jauh dari ini di luar batas proyek. Hanya peringatan; pengukuran perimeter memang di luar batas', 11),
  ('jarak_blok_titik_km', 'Posisi jauh, blok bertitik', 5, 'km', 'Dipakai bila proyek belum punya batas dan blok hanya punya titik koordinat', 12),
  ('jarak_kawasan_km', 'Posisi jauh, kawasan', 15, 'km', 'Dipakai bila blok belum punya titik; jarak dihitung ke pusat kawasan', 13),
  ('perimeter_kali', 'Lebar perimeter, kali beda tinggi', 3, 'kali', 'Data topografi harus melewati batas lahan sejauh sekian kali beda tinggi antara batas dan lahan di dalamnya, untuk desain grading, dinding perimeter, dinding penahan, dan saluran perimeter', 21),
  ('perimeter_min_m', 'Lebar perimeter paling kecil', 5, 'm', 'Berlaku di sisi yang hampir datar, supaya saluran dan pagar perimeter tetap punya data', 22),
  ('perimeter_dalam_m', 'Lajur dalam untuk beda tinggi', 50, 'm', 'Elevasi lahan di dalam dibaca sampai sejauh ini dari batas; yang dipakai beda tinggi terbesar', 23)
on conflict (kode) do nothing;
create or replace function batas_angka(p text, p_bawaan numeric) returns numeric language sql stable security definer set search_path = public as $$ select coalesce((select nilai from ref_batas_validasi where kode = p), p_bawaan) $$;

create or replace function jarak_blok(p_loc uuid, p_lat double precision, p_lon double precision) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('km', round(d::numeric, 1), 'jauh', d > lim) from (select case when p.boundary is not null then st_distance(p.boundary::geography, t) else st_distance(st_setsrid(st_makepoint(coalesce(l.lon, a.lon), coalesce(l.lat, a.lat)), 4326)::geography, t) end / 1000 d,
      case when p.boundary is not null then batas_angka('jarak_proyek_km', .5) when l.lat is not null then batas_angka('jarak_blok_titik_km', 5) else batas_angka('jarak_kawasan_km', 15) end lim
    from ref_location l left join projects p on p.id = l.project_id left join ref_area a on a.code = l.area_code cross join lateral (select st_setsrid(st_makepoint(p_lon, p_lat), 4326)::geography t) z where l.id = p_loc and l.kind <> 'umum' and p_lat is not null) q where d is not null $$;

-- ---------- 2. posisi petugas ----------
alter table field_checkins add column if not exists jarak_km numeric, add column if not exists jauh boolean, add column if not exists alasan_jauh text;
comment on column field_checkins.jarak_km is 'Jarak posisi ke batas proyek, titik blok, atau pusat kawasan saat dikirim (v3.9.0)';
comment on column field_checkins.jauh is 'Melewati batas jarak di Data induk; hanya peringatan, job tidak tertahan (v3.9.0)';
comment on column field_checkins.alasan_jauh is 'Alasan petugas bila posisi jauh, boleh kosong (v3.9.0)';
comment on column field_checkins.equipment_ids is 'Alat yang dipakai job saat posisi dikirim, diisi database (v3.9.0)';
create or replace function lokasi_masuk() returns trigger language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; j jsonb; begin   -- aplikasi versi lama masih mengirim check-in: dicatat sebagai kiriman lokasi
  if new.kind = 'check_out' then return null; end if; new.kind := 'position'; new.equipment_ids := '{}'; new.equipment_other := null; new.alasan_jauh := nullif(left(trim(new.alasan_jauh), 300), '');
  if new.assignment_id is not null then select * into a from assignments where id = new.assignment_id; if found then
    new.equipment_ids := array(select x::uuid from jsonb_array_elements_text(coalesce(a.kerja->'alat', '[]')) x); new.equipment_other := nullif(a.kerja->>'alat_lain', '');
    if new.geom is not null then j := jarak_blok(a.location_id, st_y(new.geom::geometry), st_x(new.geom::geometry)); new.jarak_km := (j->>'km')::numeric; new.jauh := (j->>'jauh')::boolean; end if; end if; end if; return new; end $$;
update field_checkins c set jarak_km = (q.j->>'km')::numeric, jauh = (q.j->>'jauh')::boolean, equipment_ids = q.al
  from (select c2.id, jarak_blok(a.location_id, st_y(c2.geom::geometry), st_x(c2.geom::geometry)) j, array(select x::uuid from jsonb_array_elements_text(coalesce(a.kerja->'alat', '[]')) x) al from field_checkins c2 join assignments a on a.id = c2.assignment_id where c2.geom is not null) q where q.id = c.id and c.jarak_km is null;

-- ---------- 3. alat pada berkas ----------
alter table survey_files add column if not exists equipment_ids uuid[] not null default '{}';
comment on column survey_files.equipment_ids is 'Semua alat yang dipakai mengukur isi berkas ini; diisi dari alat job, ikut ke versi olah, bisa dikoreksi (v3.9.0)';
create or replace function berkas_ukur_asli(f survey_files) returns boolean language sql immutable as $$ select f.peran = 'ukur' and f.metadata->>'product' is null $$;
create or replace function berkas_alat() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if cardinality(new.equipment_ids) = 0 then
    if new.parent_file_id is not null then new.equipment_ids := coalesce((select equipment_ids from survey_files where id = new.parent_file_id), '{}');
    elsif new.assignment_id is not null and new.stage = 'raw' and berkas_ukur_asli(new) then new.equipment_ids := array(select x::uuid from assignments a, jsonb_array_elements_text(coalesce(a.kerja->'alat', '[]')) x where a.id = new.assignment_id); end if;
    if cardinality(new.equipment_ids) = 0 and new.equipment_id is not null then new.equipment_ids := array[new.equipment_id]; end if; end if;
  if new.equipment_id is null and cardinality(new.equipment_ids) = 1 then new.equipment_id := new.equipment_ids[1]; end if; return new; end $$;
drop trigger if exists trg_b_alat on survey_files;
create trigger trg_b_alat before insert on survey_files for each row execute function berkas_alat();      -- sesudah trg_a_bind_job, yang mengikat berkas ke job
create or replace function berkas_alat_ubah(p_file uuid, p_alat uuid[]) returns int language plpgsql security definer set search_path = public as $$
declare f survey_files%rowtype; r uuid; k int; al uuid[] := array(select distinct x from unnest(coalesce(p_alat, '{}')) x where x is not null); begin
  select * into f from survey_files where id = p_file; if not found or not can_see_project(f.project_id) then raise exception 'Berkas tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  if not (can_process() or f.uploaded_by = auth.uid() or exists (select 1 from assignments where id = f.assignment_id and assigned_to = auth.uid())) then raise exception 'Alat berkas dikoreksi oleh PIC job, Data Processing, atau Section Head.'; end if;
  if not berkas_ukur_asli(f) then raise exception 'Alat hanya dicatat pada berkas ukur.'; end if; if exists (select 1 from unnest(al) x where not exists (select 1 from equipment where id = x)) then raise exception 'Alat tidak terdaftar.'; end if;
  if (select status from assignments where id = f.assignment_id) = 'approved' and not is_section_head() then raise exception 'Job sudah disetujui. Koreksi alat lewat Section Head.'; end if;
  with recursive naik as (select id, parent_file_id from survey_files where id = p_file union all select s.id, s.parent_file_id from survey_files s join naik n on s.id = n.parent_file_id) select id into r from naik where parent_file_id is null limit 1;
  with recursive turun as (select id from survey_files where id = r union all select s.id from survey_files s join turun t on s.parent_file_id = t.id) update survey_files set equipment_ids = al, equipment_id = case when cardinality(al) = 1 then al[1] end where id in (select id from turun); get diagnostics k = row_count; return k; end $$;
-- berkas lama: dari alat job
update survey_files f set equipment_ids = q.al, equipment_id = coalesce(f.equipment_id, case when cardinality(q.al) = 1 then q.al[1] end)
  from (select f2.id, array(select x::uuid from jsonb_array_elements_text(coalesce(a.kerja->'alat', '[]')) x) al from survey_files f2 join assignments a on a.id = f2.assignment_id where berkas_ukur_asli(f2)) q where q.id = f.id and cardinality(f.equipment_ids) = 0 and cardinality(q.al) > 0;

-- ---------- 4. titik resmi ----------
create table if not exists job_titik (assignment_id uuid primary key references assignments(id) on delete cascade, pic uuid references profiles(id), titik int not null default 0, titik_lapor int not null default 0, berkas jsonb not null default '[]', disetujui_at timestamptz not null, bulan date not null, dihitung_at timestamptz not null default now());
create index if not exists job_titik_pic on job_titik (pic, bulan);
comment on table job_titik is 'Titik resmi per job yang disetujui, milik PIC job, dihitung dari versi akhir berkas ukur; dasar angka titik di KPI (v3.9.0)';
comment on column job_titik.titik is 'Titik ukur berbeda (E, N, Z sampai 1 mm) di versi akhir berkas ukur yang disetujui';
comment on column job_titik.titik_lapor is 'Jumlah titik yang diketik PIC di laporan harian, sebagai pembanding';
alter table job_titik enable row level security;
drop policy if exists akun_aktif on job_titik; create policy akun_aktif on job_titik as restrictive for all to authenticated using ((select my_role()) is not null) with check ((select my_role()) is not null);
drop policy if exists job_titik_baca on job_titik; create policy job_titik_baca on job_titik for select to authenticated using (assignment_id in (select visible_jobs()));
revoke all on job_titik from anon; revoke insert, update, delete, truncate on job_titik from authenticated; grant select on job_titik to authenticated;

create or replace function job_titik_hitung(p uuid, p_at timestamptz default null) returns int language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; jml int; b jsonb; t timestamptz; z text; begin
  select * into a from assignments where id = p; if not found then return null; end if; if a.status <> 'approved' then delete from job_titik where assignment_id = p; return null; end if;
  if a.category is distinct from 'lapangan' then return null; end if; t := coalesce(p_at, (select disetujui_at from job_titik where assignment_id = p), (a.kerja #>> '{publik,at}')::timestamptz, a.updated_at);
  select coalesce(r.timezone, 'Asia/Jakarta') into z from projects pr left join regions r on r.id = pr.region_id where pr.id = a.project_id;
  with v as (select f.id, coalesce(f.std_name, f.file_name) nama from survey_files f where f.assignment_id = p and f.stage = 'approved' and berkas_ukur_asli(f) and not exists (select 1 from survey_files c where c.parent_file_id = f.id and c.stage = 'approved' and berkas_ukur_asli(c))),
    pt as (select v.id, round(s.easting::numeric, 3) e, round(s.northing::numeric, 3) n, round(s.elevation::numeric, 3) h from v join survey_points s on s.file_id = v.id where s.easting is not null and s.northing is not null)
  select (select count(*) from (select distinct e, n, h from pt) q), coalesce((select jsonb_agg(jsonb_build_object('id', v.id, 'nama', v.nama, 'titik', (select count(*) from pt where pt.id = v.id)) order by v.nama) from v where exists (select 1 from pt where pt.id = v.id)), '[]') into jml, b;
  insert into job_titik (assignment_id, pic, titik, titik_lapor, berkas, disetujui_at, bulan) values (p, a.assigned_to, jml, (select coalesce(sum(points_collected), 0) from field_reports where assignment_id = p and user_id = a.assigned_to), b, t, date_trunc('month', t at time zone coalesce(z, 'Asia/Jakarta'))::date)
    on conflict (assignment_id) do update set pic = excluded.pic, titik = excluded.titik, titik_lapor = excluded.titik_lapor, berkas = excluded.berkas, disetujui_at = excluded.disetujui_at, bulan = excluded.bulan, dihitung_at = now(); return jml; end $$;
create or replace function job_titik_ikut() returns trigger language plpgsql security definer set search_path = public as $$ begin perform job_titik_hitung(new.id, case when new.status = 'approved' and old.status is distinct from new.status then now() end); return null; end $$;
drop trigger if exists trg_zzz_titik on assignments;
create trigger trg_zzz_titik after update of status, assigned_to on assignments for each row when (new.status = 'approved' or old.status = 'approved') execute function job_titik_ikut();      -- sesudah trg_job_finalize, yang menyetujui berkasnya
select job_titik_hitung(id) from assignments where status = 'approved' and category = 'lapangan' and id not in (select assignment_id from job_titik);

-- ---------- 5. KPI memakai titik resmi ----------
do $$ declare d text := pg_get_viewdef('v_kpi_person_month'::regclass); r text; begin
  if d ~ 'titik_lapor' then return; end if;
  r := regexp_replace(d, E'\n\\s+skor\n\\s+FROM \\( WITH', E'\n    skor,\n    titik_lapor\n   FROM ( WITH');
  r := regexp_replace(r, E'\n(\\s+)l\\.titik,\n', E'\n\\1CASE WHEN l.user_id IS NULL THEN NULL::bigint ELSE (SELECT COALESCE(sum(jt.titik), 0::bigint) FROM job_titik jt WHERE jt.pic = u.user_id AND jt.bulan = u.bulan) END AS titik,\n');
  r := regexp_replace(r, E'v\\(v\\)\\) AS skor\n', E'v(v)) AS skor,\n            l.titik AS titik_lapor\n');
  if r !~ 'job_titik' or (length(r) - length(replace(r, 'titik_lapor', ''))) / length('titik_lapor') <> 2 then raise exception 'Bentuk v_kpi_person_month tidak dikenali; tidak ada yang diubah.'; end if;
  execute 'create or replace view v_kpi_person_month with (security_invoker = true) as ' || r;      -- pengaman akses harus ditulis lagi, bila tidak akan hilang
  end $$;
do $$ declare d text := pg_get_functiondef('laporan_bulanan(date)'::regprocedure); r text; begin
  if d ~ 'titik_lapor' then return; end if;
  r := replace(d, '''titik'', (select coalesce(sum(f.points_collected), 0) from field_reports f', '''titik'', (select coalesce(sum(jt.titik), 0) from job_titik jt join j on j.id = jt.assignment_id where j.rid = t.id and jt.bulan = date_trunc(''month'', p_bulan)::date), ''titik_lapor'', (select coalesce(sum(f.points_collected), 0) from field_reports f');
  if r = d then raise exception 'Bentuk laporan_bulanan tidak dikenali; tidak ada yang diubah.'; end if; execute r; end $$;

-- ---------- 6. perimeter ----------
alter table catatan_terrain drop constraint if exists catatan_terrain_jenis_check;
alter table catatan_terrain add constraint catatan_terrain_jenis_check check (jenis in ('titik', 'celah', 'kode', 'cek', 'perimeter'));
update ref_param_olah set maksimum = 500, uraian = 'Pelebaran batas; dipakai supaya data perimeter di luar batas lahan ikut masuk surface' where jenis = 'terrain' and nama = 'boundary_buffer' and maksimum = 100;
do $$ declare d text := pg_get_functiondef('catatan_terrain_kirim(uuid,uuid)'::regprocedure); begin if d !~ 'perimeter' then
  execute replace(d, 'when ''kode'' then ''Periksa kode''', 'when ''perimeter'' then ''Tambah data luar batas'' when ''kode'' then ''Periksa kode'''); end if; end $$;

revoke all on function batas_angka(text, numeric), berkas_alat(), berkas_ukur_asli(survey_files), berkas_alat_ubah(uuid, uuid[]), job_titik_hitung(uuid, timestamptz), job_titik_ikut() from public, anon, authenticated;
grant execute on function batas_angka(text, numeric), berkas_ukur_asli(survey_files), berkas_alat_ubah(uuid, uuid[]) to authenticated;
revoke all on function lokasi_masuk() from public, anon, authenticated;

select catat_migrasi(72, '72_v390.sql', null, 'Paket 2.3: alat pada posisi dan berkas, jarak posisi, titik resmi KPI, aturan perimeter');
notify pgrst, 'reload schema';
