-- =====================================================================
-- LGIP v3.10.0 — paket 2.6a integritas dan 2.5a data induk geodesi. Jalankan setelah 72. Aman dijalankan ulang.
--   Menutup temuan audit I-04, I-05, I-06, I-07, I-08, I-09, I-10, I-20, I-21, I-23, N-02, D-01 sampai D-05.
--   Tidak ada kolom, tabel, atau baris data yang dihapus. Fungsi dan view yang dibuang tidak punya pemakai; pembatalnya disimpan di luar repo.
-- =====================================================================

-- 1. Satu pemulihan pekerjaan olah: olah_lewat_waktu(). Fungsi peringatan tidak lagi mengubah processing_jobs (I-04, D-04)
create or replace function generate_alerts_ext_v043() returns void language plpgsql security definer set search_path = public as $$ begin
  if to_regclass('cron.job_run_details') is not null then
    begin execute 'delete from cron.job_run_details where end_time < now() - interval ''14 days'''; exception when others then null; end;
  end if; end $$;
revoke all on function generate_alerts_ext_v043() from public, anon, authenticated;

-- 2. Proyek yang masih punya data hasil tidak bisa dihapus (I-07). Anggota, tahapan, peringatan, dan catatan galat tetap ikut terhapus
do $$ declare r record; begin
  for r in select k.conname, k.conrelid::regclass t, a.attname from pg_constraint k join pg_attribute a on a.attrelid = k.conrelid and a.attnum = k.conkey[1]
    where k.confrelid = 'projects'::regclass and k.contype = 'f' and k.confdeltype = 'c' and k.conrelid::regclass::text not in ('project_members', 'milestones', 'alerts', 'olah_galat') loop
    execute format('alter table %s drop constraint %I, add constraint %I foreign key (%I) references projects(id)', r.t, r.conname, r.conname, r.attname); end loop; end $$;

-- 3. Kode blok (I-08): sudah dijaga aturan unik (region_id, code) yang ada; tidak perlu indeks baru

-- 4. Indeks spasial (I-10)
create index if not exists gx_assignments_area on assignments using gist (area);
create index if not exists gx_work_orders_area on work_orders using gist (area);
create index if not exists gx_field_checkins_geom on field_checkins using gist (geom);
create index if not exists gx_field_photos_geom on field_photos using gist (geom);
create index if not exists gx_field_reports_geom on field_reports using gist (geom);
create index if not exists gx_job_input_geom on job_input using gist (geom);
create index if not exists gx_surfaces_extent on surfaces using gist (extent);
create index if not exists gx_terrain_anomalies_geom on terrain_anomalies using gist (geom);

-- 5. Fungsi dan view tanpa pemakai (D-01, D-02, D-03, I-23, D-05)
drop function if exists equipment_holder_sync();
drop function if exists personnel_from_profile();
drop function if exists surface_project(uuid);
drop function if exists epsg_tm3(double precision);
drop function if exists equipment_in(uuid, text, text);
drop function if exists kosongkan_uji();
drop policy if exists lgip_obj_delete_uji on storage.objects;
drop function if exists berkas_uji(text);
drop view if exists v_job_lama_tahap;

-- 6. Hak panggil dicabut dari fungsi yang hanya dipakai di dalam database (I-20)
--    jaga_versi() dan versi_angka() TIDAK termasuk: gerbang API (pgrst.db_pre_request) memanggilnya sebagai pengguna pada tiap permintaan
do $$ declare n text; r record; begin
  foreach n in array array['batas_angka','batas_periksa','berkas_ukur_asli','boleh_blok','can_manage_equipment','cr_columns','cr_key_col','crs_label','di_indonesia','dist2d','dp_projects','dp_sees_job','duga_crs','epsg_srgi','epsg_utm','field_projects','file_qa','folder_berkas','jarak_blok','job_data_kerja','job_has_data','job_kurang','kategori_berkas','kode_gambar','my_job','my_sow','on_project_team','param_pesan','project_region','pt_key','qa_ok','region_processor','setting_on','status_alat_teks','studio_job_type','tahap_dari_langkah','user_region','validasi_ditahan','wajib_hak'] loop
    for r in select p.oid::regprocedure f from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = n loop execute format('revoke all on function %s from public, anon, authenticated', r.f); end loop; end loop; end $$;

-- 7. Data induk CRS dan datum tinggi (I-09)
create table if not exists ref_crs (epsg int primary key, nama text not null unique, jenis text not null check (jenis in ('UTM', 'TM-3', 'geografis')), zona text, datum text not null, epsg_resmi int, epoch_acuan numeric, aktif boolean not null default true, uraian text);
comment on table ref_crs is 'Sistem koordinat horizontal yang diterima LGIP. epsg: kode hitung yang dipakai PostGIS; epsg_resmi: kode SRGI2013 yang setara';
create table if not exists ref_datum_tinggi (kode text primary key, nama text not null unique, geoid text, jenis text not null check (jenis in ('ortometrik', 'elipsoid', 'lokal')), aktif boolean not null default true, uraian text);
comment on table ref_datum_tinggi is 'Datum tinggi yang diterima LGIP beserta model geoidnya';
insert into ref_crs (epsg, nama, jenis, zona, datum, epsg_resmi, epoch_acuan) select e, crs_label(e), 'UTM', (e % 100) || case when e > 32700 then 'S' else 'N' end, 'SRGI2013', epsg_srgi(e), 2012.0
  from (select generate_series(32646, 32652) e union select generate_series(32747, 32754)) q on conflict do nothing;
insert into ref_crs (epsg, nama, jenis, zona, datum, uraian) select e, 'DGN95 / TM-3 ' || z, 'TM-3', z, 'DGN95', 'Zona kadastral BPN' from (select e, (46 + (e - 23829) / 2) || '.' || (1 + (e - 23829) % 2) z from generate_series(23830, 23845) e) q on conflict do nothing;
insert into ref_crs (epsg, nama, jenis, datum, uraian) values (4326, 'WGS 84 geografis', 'geografis', 'WGS84', 'Lintang dan bujur, dipakai KML, KMZ, dan GeoJSON') on conflict do nothing;
insert into ref_datum_tinggi (kode, nama, geoid, jenis, uraian) values
  ('INAGEOID2020_V1', 'INAGeoid2020 v1', 'INAGeoid2020 v1', 'ortometrik', 'Bawaan LGIP'),
  ('ELIPSOID', 'Tinggi elipsoid', null, 'elipsoid', 'Belum dikurangi undulasi geoid; tidak untuk desain'),
  ('EGM2008', 'EGM2008', 'EGM2008', 'ortometrik', 'Geoid global; pakai hanya bila data asal memang memakainya'),
  ('LOKAL', 'Datum lokal', null, 'lokal', 'Mengikuti BM proyek; tulis BM acuannya di catatan') on conflict do nothing;
alter table survey_files add column if not exists epsg int references ref_crs(epsg);
alter table survey_files add column if not exists datum_tinggi text references ref_datum_tinggi(kode);
alter table survey_files add column if not exists epoch numeric;
alter table surfaces add column if not exists datum_tinggi text references ref_datum_tinggi(kode);
create index if not exists ix_survey_files_epsg on survey_files (epsg);
create index if not exists ix_survey_files_datum on survey_files (datum_tinggi);
create index if not exists ix_surfaces_datum on surfaces (datum_tinggi);
comment on column survey_files.epsg is 'CRS menurut ref_crs, dikenali dari crs_horizontal; kosong berarti tidak dikenal';
comment on column survey_files.datum_tinggi is 'Datum tinggi menurut ref_datum_tinggi, dikenali dari crs_vertical';
comment on column survey_files.epoch is 'Epoch pengamatan (tahun desimal), bila dicatat';

create or replace function kunci_crs(p text) returns text language sql immutable set search_path = public as $$ select upper(regexp_replace(regexp_replace(coalesce(p, ''), '(zone|zona|wgs ?84|srgi ?2013|dgn ?95|indonesia)', '', 'gi'), '[^A-Za-z0-9]', '', 'g')) $$;
create or replace function crs_kenal(p text) returns int language sql stable set search_path = public as $$
  select coalesce((select c.epsg from ref_crs c where c.aktif and c.epsg::text = (regexp_match(p, 'EPSG[: ]*(\d+)', 'i'))[1]), (select c.epsg from ref_crs c where c.aktif and c.epsg_resmi::text = (regexp_match(p, 'EPSG[: ]*(\d+)', 'i'))[1]),
    (select c.epsg from ref_crs c where c.aktif and c.jenis <> 'geografis' and kunci_crs(c.nama) = kunci_crs(p) limit 1), (select 4326 where p ~* '^\s*wgs ?84( geografis)?\s*$')) $$;
create or replace function datum_kenal(p text) returns text language sql stable set search_path = public as $$
  select kode from ref_datum_tinggi where aktif and (upper(regexp_replace(nama, '[^A-Za-z0-9]', '', 'g')) = upper(regexp_replace(coalesce(p, ''), '[^A-Za-z0-9]', '', 'g')) or kode = upper(btrim(p))) limit 1 $$;
create or replace function berkas_crs() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if tg_op = 'INSERT' or new.crs_horizontal is distinct from old.crs_horizontal then new.epsg := crs_kenal(new.crs_horizontal); end if;
  if tg_op = 'INSERT' or new.crs_vertical is distinct from old.crs_vertical then new.datum_tinggi := datum_kenal(new.crs_vertical); end if;
  return new; end $$;
drop trigger if exists trg_b_crs on survey_files; create trigger trg_b_crs before insert or update of crs_horizontal, crs_vertical on survey_files for each row execute function berkas_crs();
create or replace function surface_datum() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if new.datum_tinggi is null then new.datum_tinggi := coalesce((select f.datum_tinggi from survey_files f where f.id = any(new.source_file_ids) and f.datum_tinggi is not null limit 1), (select datum_kenal(p.crs_vertical) from projects p where p.id = new.project_id)); end if;
  return new; end $$;
drop trigger if exists trg_b_datum on surfaces; create trigger trg_b_datum before insert on surfaces for each row execute function surface_datum();
alter table survey_files disable trigger user;
update survey_files set epsg = crs_kenal(crs_horizontal), datum_tinggi = datum_kenal(crs_vertical) where epsg is null and datum_tinggi is null;
alter table survey_files enable trigger user;
alter table surfaces disable trigger user;
update surfaces s set datum_tinggi = coalesce((select f.datum_tinggi from survey_files f where f.id = any(s.source_file_ids) and f.datum_tinggi is not null limit 1), (select datum_kenal(p.crs_vertical) from projects p where p.id = s.project_id)) where s.datum_tinggi is null;
alter table surfaces enable trigger user;

-- 8. Batas kerja: batas blok kelas A sampai C, lalu batas proyek, lalu batas blok kelas D dan S (N-02)
create or replace function batas_kerja(p_project uuid) returns table (geom geometry, sumber text, pasti boolean) language sql stable security definer set search_path = public as $$
  with b as (select st_multi(st_union(b.geom) filter (where b.kelas in ('A', 'B', 'C'))) kuat, st_multi(st_union(b.geom)) semua, string_agg(distinct b.kelas, ', ') kelas from blok_batas b join ref_location l on l.id = b.location_id where l.project_id = p_project and l.kind <> 'umum' and b.status = 'berlaku')
  select * from (select b.kuat, 'batas blok kelas A sampai C', true from b where b.kuat is not null
    union all select p.boundary, 'batas proyek', true from projects p, b where p.id = p_project and p.boundary is not null and b.kuat is null
    union all select b.semua, 'batas blok sementara kelas ' || b.kelas, false from b, projects p where p.id = p_project and b.kuat is null and p.boundary is null and b.semua is not null) z limit 1 $$;
create or replace function jarak_blok(p_loc uuid, p_lat double precision, p_lon double precision) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('km', round(d::numeric, 1), 'jauh', d > lim) from (select case when k.geom is not null then st_distance(k.geom::geography, t) else st_distance(st_setsrid(st_makepoint(coalesce(l.lon, a.lon), coalesce(l.lat, a.lat)), 4326)::geography, t) end / 1000 d,
      case when k.pasti then batas_angka('jarak_proyek_km', .5) when k.geom is not null or l.lat is not null then batas_angka('jarak_blok_titik_km', 5) else batas_angka('jarak_kawasan_km', 15) end lim
    from ref_location l left join lateral batas_kerja(l.project_id) k on true left join ref_area a on a.code = l.area_code cross join lateral (select st_setsrid(st_makepoint(p_lon, p_lat), 4326)::geography t) z where l.id = p_loc and l.kind <> 'umum' and p_lat is not null) q where d is not null $$;
revoke all on function jarak_blok(uuid, double precision, double precision) from public, anon, authenticated;
do $$ declare d text := pg_get_functiondef('run_qaqc(uuid)'::regprocedure); a text; begin
  if d !~ 'batas_kerja' then a := d;
    d := replace(d, 'elsif r.code = ''Q08_OUTSIDE_BOUNDARY'' and pr.boundary is not null then', 'elsif r.code = ''Q08_OUTSIDE_BOUNDARY'' and exists (select 1 from batas_kerja(pr.id)) then');
    d := replace(d, 'format(''Titik %s di luar batas proyek + %s m'', point_no, coalesce(p->>''buffer_m'',''200''))', 'format(''Titik %s di luar %s + %s m'', point_no, k.sumber, coalesce(p->>''buffer_m'',''200''))');
    d := regexp_replace(d, 'from _q\s+where g is not null\s+and not st_dwithin\(st_transform\(pr\.boundary, pr\.utm_epsg\)', 'from _q cross join batas_kerja(pr.id) k where g is not null and not st_dwithin(st_transform(k.geom, pr.utm_epsg)');
    d := regexp_replace(d, '(belum diisi'', r\.recommendation\);)\s+end if;', E'\\1\n      end if;');   -- indentasi di produksi berbeda dari repo
    d := replace(d, '''CRS horizontal / vertikal berkas belum diisi'', r.recommendation);
      end if;', '''CRS horizontal / vertikal berkas belum diisi'', r.recommendation);
      elsif f.epsg is null or f.datum_tinggi is null then
        insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
        values (v_run, r.code, r.severity, concat_ws(''. '', case when f.epsg is null then ''CRS '' || f.crs_horizontal || '' tidak ada di data induk'' end, case when f.datum_tinggi is null then ''Datum tinggi '' || f.crs_vertical || '' tidak ada di data induk'' end), ''Pilih CRS dan datum dari daftar, atau minta Section Head menambahkannya di Data induk.'');
      end if;');
    if d !~ 'k\.sumber' or d !~ 'st_transform\(k\.geom' or d !~ 'f\.epsg is null' then raise exception 'run_qaqc tidak dikenali; skrip dihentikan'; end if; execute d; end if; end $$;

-- 9. Pemeriksaan integritas harian untuk pengenal yang tidak bisa dijaga relasi (I-06)
create table if not exists integritas_jalan (id bigint generated always as identity primary key, pada timestamptz not null default now(), masalah int not null, rincian jsonb not null);
comment on table integritas_jalan is 'Hasil pemeriksaan pengenal yang menunjuk baris yang sudah tidak ada';
create or replace function integritas_periksa() returns jsonb language plpgsql security definer set search_path = public as $$
declare r record; n int; o jsonb := '[]'; t int := 0; lama int; begin
  if auth.uid() is not null and not coalesce((select is_section_head()), false) then raise exception 'Hanya Section Head.'; end if;
  for r in select * from (values ('survey_files', 'equipment_ids', 'equipment', true), ('field_checkins', 'equipment_ids', 'equipment', true), ('field_reports', 'equipment_ids', 'equipment', true), ('aktivitas', 'alat', 'equipment', true),
      ('assignments', 'team_member_ids', 'profiles', true), ('surfaces', 'source_file_ids', 'survey_files', true), ('processing_jobs', 'input_file_ids', 'survey_files', true), ('processing_jobs', 'output_file_ids', 'survey_files', true),
      ('processing_reports', 'handover_ids', 'data_handovers', true), ('processing_reports', 'file_ids', 'survey_files', true), ('dp_daily_reports', 'assignment_ids', 'assignments', true), ('dp_daily_reports', 'handover_ids', 'data_handovers', true), ('dp_daily_reports', 'work_order_ids', 'work_orders', true),
      ('assignment_rotations', 'old_team', 'profiles', true), ('assignment_rotations', 'new_team', 'profiles', true),
      ('aktivitas', 'report_id', 'field_reports', false), ('data_handovers', 'report_id', 'field_reports', false), ('job_input', 'oleh', 'profiles', false), ('job_isu', 'oleh', 'profiles', false), ('job_isu', 'ditanggapi_oleh', 'profiles', false), ('job_peristiwa', 'oleh', 'profiles', false)) v(tabel, kolom, tujuan, daftar) loop
    execute format(case when r.daftar then 'select count(*) from %I x, unnest(x.%I) i where i is not null and not exists (select 1 from %I y where y.id = i)' else 'select count(*) from %I x where x.%I is not null and not exists (select 1 from %3$I y where y.id = x.%2$I)' end, r.tabel, r.kolom, r.tujuan) into n;
    if n > 0 then t := t + n; o := o || jsonb_build_object('tabel', r.tabel, 'kolom', r.kolom, 'tujuan', r.tujuan, 'jumlah', n); end if; end loop;
  select masalah into lama from integritas_jalan order by id desc limit 1; insert into integritas_jalan (masalah, rincian) values (t, o);
  delete from integritas_jalan where pada < now() - interval '180 days';
  if t > coalesce(lama, 0) then perform notify_users(array(select id from profiles where active and role in ('team_leader', 'admin')), 'integritas', format('%s pengenal menunjuk data yang tidak ada', t), 'Rinciannya di Portal, Kesehatan sistem.', null); end if;
  return jsonb_build_object('masalah', t, 'rincian', o, 'pada', now()); end $$;
do $$ begin if exists (select 1 from pg_extension where extname = 'pg_cron') then
  perform cron.unschedule(jobid) from cron.job where jobname = 'lgip_integritas'; perform cron.schedule('lgip_integritas', '30 19 * * *', 'select public.integritas_periksa();'); end if; end $$;

-- 10. Kamus data: peran tabel dan tabel yang sengaja hanya lewat fungsi (I-05, I-21)
comment on table processing_jobs is 'Antrean pekerjaan worker Python beserta parameter, status dan pesan galat. Sumber resmi status pekerjaan olah';
comment on table processing_runs is 'Asal-usul hasil olah: satu baris per versi berkas yang lahir dari olahan, berisi masukan, parameter, dan log. Bukan sumber status; status dibaca dari processing_jobs';
do $$ declare n text; k text; begin foreach n in array array['cc_tautan', 'chat_reads', 'titik_berkas', 'wo_tautan'] loop k := obj_description(n::regclass);
  if coalesce(k, '') !~ 'Tanpa kebijakan' then execute format('comment on table %I is %L', n, concat_ws('. ', k, 'Tanpa kebijakan akses dengan sengaja: hanya terjangkau lewat fungsi server')); end if; end loop; end $$;

alter table ref_crs enable row level security; alter table ref_datum_tinggi enable row level security; alter table integritas_jalan enable row level security;
revoke all on ref_crs, ref_datum_tinggi, integritas_jalan from public, anon, authenticated;
grant select, insert, update on ref_crs, ref_datum_tinggi to authenticated; grant select on integritas_jalan to authenticated;
do $$ declare n text; begin foreach n in array array['ref_crs', 'ref_datum_tinggi'] loop
  execute format('drop policy if exists %I_baca on %1$I; create policy %1$I_baca on %1$I for select to authenticated using ((select my_role()) is not null)', n);
  execute format('drop policy if exists %I_tambah on %1$I; create policy %1$I_tambah on %1$I for insert to authenticated with check ((select is_section_head()))', n);
  execute format('drop policy if exists %I_ubah on %1$I; create policy %1$I_ubah on %1$I for update to authenticated using ((select is_section_head())) with check ((select is_section_head()))', n);
  execute format('drop trigger if exists trg_audit on %I; create trigger trg_audit after insert or update or delete on %1$I for each row execute function audit_trigger()', n); end loop; end $$;
drop policy if exists integritas_jalan_baca on integritas_jalan; create policy integritas_jalan_baca on integritas_jalan for select to authenticated using ((select is_section_head()));
revoke all on function kunci_crs(text), crs_kenal(text), datum_kenal(text), berkas_crs(), surface_datum(), batas_kerja(uuid), integritas_periksa() from public, anon, authenticated;
grant execute on function integritas_periksa() to authenticated;

select catat_migrasi(73, '73_v3100.sql', null, 'Paket 2.6a dan 2.5a: integritas, satu pemulihan pekerjaan, hak fungsi, indeks spasial, data induk CRS dan datum, batas kerja');
notify pgrst, 'reload schema';
