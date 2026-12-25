-- =====================================================================
-- LGIP v1.3.0 — jalankan setelah 33_v121.sql. Aman dijalankan ulang.
-- Dasar: keputusan Section Head pada "Kajian Input dan Output Job terhadap LGIP" (25 Des 2026)
--   1. Data kerja per job: batas area, gambar rencana, titik rencana, data existing, spesifikasi. Disiapkan Data Processing wilayah atau Section Head.
--   2. Job Mulai saat data wajib belum lengkap: diperingatkan, alasannya tercatat, tidak dikunci.
--   3. Berita acara wajib untuk semua pekerjaan lapangan, dengan kode unik per pekerjaan.
--   4. Lima object baru. Engineering design (DED) tidak dibuat sebagai job; datanya disediakan lewat Infrastruktur Existing.
--   5. Hasil wajib Data Processing per object, termasuk volume cut & fill untuk MC (Opname).
--   6. As Built dan Bouwplank tetap dipakai. Ditambah: isu lapangan, luas area dispute, pembaruan data landbank.
-- =====================================================================
create or replace function ganti_fungsi(f text, dari text[], ke text[]) returns void language plpgsql as $$ declare s text; i int; begin
  select pg_get_functiondef(oid) into s from pg_proc where proname = f and pronamespace = 'public'::regnamespace; s := regexp_replace(s, '\n[ \t]+', E'\n', 'g');   -- inden tiap baris diabaikan
  for i in 1..array_length(dari, 1) loop dari[i] := regexp_replace(dari[i], '\n[ \t]+', E'\n', 'g'); ke[i] := regexp_replace(ke[i], '\n[ \t]+', E'\n', 'g'); if position(ke[i] in s) > 0 then continue; end if; if position(dari[i] in s) = 0 then raise exception 'Fungsi % berbeda dari versi yang diharapkan (bagian %).', f, i; end if; s := replace(s, dari[i], ke[i]); end loop; execute s; end $$;

-- ---------- 1. object baru, syarat per object, berita acara ----------
insert into ref_job_opsi (grup, kode, nama, sort, aturan_ukur, aturan_stakeout) values
  ('object','RKL','Rekonsiliasi Landbank',9,'batas','stake_out'), ('object','TPO','Topografi Original',10,'topografi','stake_out'), ('object','IEX','Infrastruktur Existing',11,'utilitas','stake_out'),
  ('object','STR','Serah Terima Lahan Residensial / Microcell',12,'as_built','stake_out'), ('object','STM','Serah Terima Lahan Macro Grading',13,'volume','stake_out') on conflict do nothing;

-- berita acara wajib untuk semua pekerjaan lapangan; kontur dan DTM dibuat Data Processing, jadi gambar dari PIC tidak lagi wajib
update ref_job_bagian set syarat = 'wajib', ket = case when bagian = 'berita_acara' and (ket is null or ket like 'Bila diukur%') then 'Berita acara pekerjaan' else ket end where bagian = 'berita_acara' and syarat <> 'wajib' and job_type <> 'reduksi_data';
update ref_job_bagian set syarat = 'opsional', ket = 'Sketsa atau gambar lapangan bila ada. Kontur dan peta dibuat Data Processing' where job_type = 'topografi' and bagian = 'gambar' and syarat = 'wajib';
update ref_job_bagian set syarat = 'opsional', ket = 'Gambar as-built bila sudah ada. Peta dibuat Data Processing' where job_type = 'as_built' and bagian = 'gambar' and syarat = 'wajib';
update ref_job_bagian set ket = 'Hasil stake out' where job_type = 'stake_out' and bagian = 'raw' and ket = 'Hasil stake out dan titik rencana';
update ref_job_type set data_required = 'CSV hasil stake out, foto patok, berita acara' where key = 'stake_out' and data_required = 'CSV titik rencana & hasil SO';
update ref_job_type set data_required = 'CSV titik cek, foto, berita acara' where key = 'verifikasi' and data_required = 'CSV titik cek + DWG acuan';

create table if not exists ref_job_syarat (objek text not null, sifat text not null check (sifat in ('ukur','stakeout')), arah text not null check (arah in ('input','hasil')), k text not null, nama text not null, wajib boolean not null default true, ket text, sort int not null default 1, primary key (objek, sifat, arah, k));
insert into ref_job_syarat (objek, sifat, arah, k, nama, wajib, ket, sort) values
  -- data kerja yang diterima PIC sebelum mengukur. '*' = object lain
  ('*','ukur','input','batas','Batas area',true,'Boundary atau area of interest',1), ('*','ukur','input','gambar','Gambar rencana',false,null,2), ('*','ukur','input','titik','Titik rencana',false,null,3), ('*','ukur','input','existing','Data existing',false,null,4), ('*','ukur','input','spesifikasi','Spesifikasi',false,null,5),
  ('*','stakeout','input','batas','Batas area',true,'Boundary atau area of interest',1), ('*','stakeout','input','gambar','Gambar rencana',false,null,2), ('*','stakeout','input','titik','Titik rencana',true,'Koordinat yang disetujui (CSV P,N,E,Z,D)',3), ('*','stakeout','input','existing','Data existing',false,null,4), ('*','stakeout','input','spesifikasi','Spesifikasi',false,null,5),
  ('LBD','ukur','input','batas','Batas area',true,'Delineasi lahan dari LAC',1), ('LBD','ukur','input','existing','Data existing',true,'Sertifikat, peta bidang atau peta lama',4),
  ('RKL','ukur','input','batas','Batas area',true,'Batas landbank dari database',1), ('RKL','ukur','input','titik','Titik rencana',true,'Koordinat patok menurut data landbank',3), ('RKL','ukur','input','existing','Data existing',true,'Data landbank dan hasil ukur sebelumnya',4),
  ('TPO','ukur','input','spesifikasi','Spesifikasi',true,'Interval kontur dan skala',5), ('SBP','ukur','input','gambar','Gambar rencana',true,'Site plan yang diverifikasi',2), ('SBP','ukur','input','spesifikasi','Spesifikasi',true,'Area prioritas verifikasi',5),
  ('MC0','ukur','input','existing','Data existing',false,'Topografi original',4), ('IEX','ukur','input','existing','Data existing',true,'Peta infrastruktur terakhir',4), ('IEX','ukur','input','spesifikasi','Spesifikasi',true,'Daftar yang diperbarui',5),
  ('MCO','ukur','input','gambar','Gambar rencana',true,'Grading plan',2), ('MCO','ukur','input','existing','Data existing',true,'Surface acuan: MC(0) atau opname sebelumnya',4),
  ('STR','ukur','input','gambar','Gambar rencana',true,'Site plan kavling',2), ('STR','ukur','input','titik','Titik rencana',true,'Koordinat batas kavling',3), ('STM','ukur','input','gambar','Gambar rencana',true,'Grading plan',2), ('STM','ukur','input','existing','Data existing',true,'Surface desain (LandXML atau DWG)',4),
  ('ASB','ukur','input','gambar','Gambar rencana',true,'Gambar kerja',2), ('BWP','ukur','input','gambar','Gambar rencana',true,'Denah unit',2), ('BWP','stakeout','input','gambar','Gambar rencana',true,'Denah unit',2),
  -- hasil Data Processing sebelum dilaporkan
  ('*','ukur','hasil','peta','Peta hasil',true,'DWG, DXF atau PDF',1), ('*','stakeout','hasil','data','Daftar koordinat terpasang',true,'CSV',1),
  ('LBD','ukur','hasil','peta','Peta situasi batas',true,'DWG atau PDF',1), ('LBD','ukur','hasil','data','Daftar koordinat patok',true,'CSV',2), ('LBD','stakeout','hasil','peta','Peta as-built batas',true,'DWG atau PDF',1), ('LBD','stakeout','hasil','data','Daftar koordinat terpasang',true,'CSV',2),
  ('RKL','ukur','hasil','peta','Peta rekonsiliasi',true,'DWG atau PDF',1), ('RKL','ukur','hasil','dispute','Selisih luas terhadap landbank',true,'Dihitung LGIP',2), ('RKL','ukur','hasil','landbank','Data landbank terkini',true,'Perbarui dari poligon hasil ukur, atau unggah CSV/SHP',3),
  ('TPO','ukur','hasil','peta','Peta topografi',true,'DWG atau PDF',1), ('TPO','ukur','hasil','kontur','Kontur',true,'Dari surface atau gambar Topography',2), ('TPO','ukur','hasil','dtm','DTM',true,'Surface server atau LandXML',3),
  ('SBP','ukur','hasil','peta','Peta overlay site plan',true,'DWG atau PDF',1), ('SBP','ukur','hasil','dispute','Luas area dispute',true,'Dihitung LGIP',2),
  ('MC0','ukur','hasil','kontur','Kontur',true,'Dari surface atau gambar Topography',1), ('MC0','ukur','hasil','dtm','DTM',true,'Surface server atau LandXML',2), ('MC0','ukur','hasil','isu','Analisis isu lapangan',true,'Tanggapan untuk tiap isu dari PIC',3),
  ('IEX','ukur','hasil','data','Data jalan, drainase dan utilitas',true,'CSV atau SHP',1), ('IEX','ukur','hasil','peta','Peta kondisi existing',true,'DWG atau PDF',2),
  ('MCO','ukur','hasil','kontur','Peta kontur dan elevasi',true,'Dari surface atau gambar Topography',1), ('MCO','ukur','hasil','volume','Volume cut & fill',true,'Hitungan surface atau gambar Opname Volume',2),
  ('STR','ukur','hasil','peta','Peta situasi aktual',true,'DWG atau PDF',1), ('STM','ukur','hasil','kontur','Peta kontur aktual',true,'Dari surface atau gambar Topography',1), ('STM','ukur','hasil','volume','Selisih terhadap surface desain',true,'Bandingkan surface aktual dan desain',2),
  ('ASB','ukur','hasil','peta','Peta as-built',true,'DWG atau PDF',1), ('UTL','ukur','hasil','peta','Peta utilitas',true,'DWG atau PDF',1), ('UTL','ukur','hasil','data','Data utilitas',true,'CSV atau SHP',2), ('BWP','stakeout','hasil','data','Daftar titik dan elevasi bouwplank',true,'CSV',1), ('BWP','ukur','hasil','data','Daftar titik dan elevasi bouwplank',true,'CSV',1) on conflict do nothing;
delete from ref_job_syarat where (objek, sifat, arah, k) = ('BWP','ukur','hasil','peta');

create table if not exists ref_ba (objek text not null, sifat text not null, kode text not null, nama text not null, templat text not null, primary key (objek, sifat));
insert into ref_ba (objek, sifat, kode, nama, templat) values
  ('LBD','ukur','BA-LAQ-01','Pelaksanaan Pengukuran','Validasi Landbank bersama LAC'), ('LBD','stakeout','BA-LAQ-02','Stakeout Batas','Stake Out'), ('RKL','ukur','BA-LAQ-03','Rekonsiliasi Data Pertanahan','Rekonsiliasi Data Pertanahan'),
  ('TPO','ukur','BA-TOP-01','Pelaksanaan Pengukuran Topografi','Pengukuran Topografi'), ('SBP','ukur','BA-MPS-01','Verifikasi Rencana Site Plan','Verifikasi Lapangan'), ('MC0','ukur','BA-ENG-01','Topografi Update dan Mutual Check 0','Topografi Update dan Mutual Check 0'),
  ('IEX','ukur','BA-ENG-02','Update Infrastruktur Eksisting','Update Infrastruktur Eksisting'), ('UTL','ukur','BA-ENG-02','Update Infrastruktur Eksisting','Update Infrastruktur Eksisting'), ('IRD','ukur','BA-ENG-02','Update Infrastruktur Eksisting','Update Infrastruktur Eksisting'),
  ('MCO','ukur','BA-CON-01','Opnam Grading Cut & Fill','Joint Opname Grading'), ('STR','ukur','BA-CON-02','Serah Terima Lahan (Residential / Microcell)','Serah Terima Lahan Residensial / Microcell'), ('STM','ukur','BA-CON-03','Serah Terima Lahan (Macro Grading)','Serah Terima Lahan Macro Grading'),
  ('BWP','stakeout','BA-CON-04','Bouwplank Unit','Bouwplank Unit'), ('BWP','ukur','BA-CON-04','Bouwplank Unit','Bouwplank Unit'), ('ASB','ukur','BA-CON-05','Pengukuran As Built','Pengukuran As Built'), ('*','stakeout','BA-CON-06','Stake Out','Stake Out'), ('*','ukur','BA-SVY-01','Pekerjaan Lapangan','Lainnya') on conflict do nothing;

create table if not exists job_input (id uuid primary key default gen_random_uuid(), assignment_id uuid not null references assignments(id) on delete cascade, jenis text not null check (jenis in ('batas','gambar','titik','existing')), urut int not null default 1, versi int not null default 1, aktif boolean not null default true,
  nama_asli text not null, format text, ukuran bigint, bucket text not null, path text not null, file_id uuid references survey_files(id) on delete set null, asal_job uuid references assignments(id) on delete set null, sumber text not null default 'unggah' check (sumber in ('unggah','repository','otomatis')), catatan text, geom geometry(MultiPolygon, 4326), oleh uuid default auth.uid(), at timestamptz not null default now(), unique (assignment_id, jenis, urut, versi));
create index if not exists job_input_job on job_input (assignment_id) where aktif; create index if not exists job_input_path on job_input (path);
create table if not exists job_isu (id uuid primary key, assignment_id uuid not null references assignments(id) on delete cascade, kategori text not null, uraian text not null check (length(trim(uraian)) >= 5), lat float8, lon float8, oleh uuid not null default auth.uid(), at timestamptz not null default now(), tanggapan text, ditanggapi_oleh uuid, ditanggapi_at timestamptz);
create index if not exists job_isu_job on job_isu (assignment_id);
alter table assignments add column if not exists spek jsonb, add column if not exists lanjutan_dari uuid references assignments(id) on delete set null;
alter table processing_reports add column if not exists kurang text[], add column if not exists alasan_kurang text;
do $$ declare t text; c text; begin
  foreach t in array array['ref_job_syarat','ref_ba','job_input','job_isu'] loop execute format('alter table %I enable row level security; revoke all on %I from anon, authenticated; grant select on %I to authenticated', t, t, t); execute format('drop policy if exists %I on %I', t || '_read', t); end loop;
  foreach t in array array['ref_job_syarat','ref_ba'] loop execute format('grant insert, update, delete on %I to authenticated; create policy %I on %I for select to authenticated using ((select my_role()) is not null); drop policy if exists %I on %I; create policy %I on %I for all to authenticated using ((select is_section_head())) with check (is_section_head())', t, t || '_read', t, t || '_write', t, t || '_write', t); end loop;
  foreach t in array array['job_input','job_isu'] loop execute format('create policy %I on %I for select to authenticated using (assignment_id in (select visible_jobs()))', t || '_read', t); if not exists (select 1 from pg_trigger where tgrelid = t::regclass and tgname = 'trg_audit') then execute format('create trigger trg_audit after insert or update or delete on %I for each row execute function audit_trigger()', t); end if; end loop;
  select conname into c from pg_constraint where conrelid = 'survey_files'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%rencana%' and pg_get_constraintdef(oid) not like '%rencana_lama%';
  if c is not null then execute format('alter table survey_files drop constraint %I', c); alter table survey_files add constraint survey_files_peran_check check (peran in ('ukur','rencana','rencana_lama','gambar','berita_acara')); end if; end $$;

-- titik rencana adalah acuan, bukan bagian dari kiriman data ukur PIC
create or replace function bagian_berkas(p_peran text, p_format text, p_name text) returns text language sql immutable set search_path = public as $$
  select case when p_peran in ('gambar','berita_acara') then p_peran when p_peran in ('rencana','rencana_lama') then 'rencana' when is_doc_file(p_name) then 'foto' when p_format in ('DWG','DXF','LANDXML','SHP') then 'gambar' when p_format in ('PDF','DOC','DOCX') then 'berita_acara' else 'raw' end $$;
select ganti_fungsi('kategori_berkas', array[$a$case when p_meta->>'kategori' is not null$a$], array[$a$case when p_meta ? 'input' then 'data_kerja' when p_meta->>'kategori' is not null$a$]);

-- ---------- 2. data kerja ----------
create or replace function syarat_job(a assignments, p_arah text) returns setof ref_job_syarat language sql stable security definer set search_path = public as $$
  select distinct on (x.k) x.* from ref_job_syarat x, lateral (select coalesce((select sifat from ref_job_opsi where grup = 'type' and kode = a.tipe), case when a.tipe = 'SO' then 'stakeout' else 'ukur' end) as s) t
    where x.arah = p_arah and x.sifat = t.s and (x.objek = a.objek or x.objek = '*' and (p_arah = 'input' or not exists (select 1 from ref_job_syarat y where y.arah = 'hasil' and y.sifat = t.s and y.objek = a.objek))) order by x.k, x.objek = '*' $$;
create or replace function ba_job(a assignments) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('kode', b.kode, 'nama', b.nama, 'templat', b.templat) from ref_ba b where b.sifat = coalesce((select sifat from ref_job_opsi where grup = 'type' and kode = a.tipe), case when a.tipe = 'SO' then 'stakeout' else 'ukur' end) and b.objek in (a.objek, '*') order by b.objek = '*' limit 1 $$;
create or replace function nama_input(i job_input, p_kode text) returns text language sql immutable set search_path = public as $$
  select 'I.' || array_position(array['batas','gambar','titik','existing'], i.jenis) || '_' || coalesce(p_kode, 'JOB') || case when i.urut > 1 then '-' || lpad(i.urut::text, 2, '0') else '' end || '_v' || lpad(i.versi::text, 2, '0') || coalesce(lower(substring(i.nama_asli from '\.[A-Za-z0-9]{1,8}$')), '') $$;
create or replace function daftar_input(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare a assignments%rowtype; b geometry; e int; o jsonb := '[]'; r record; it jsonb; ada boolean; sp boolean; begin
  select * into a from assignments where id = p; if not found or a.category <> 'lapangan' then return o; end if; select boundary, utm_epsg into b, e from projects where id = a.project_id;
  sp := exists (select 1 from jsonb_each_text(coalesce(a.spek, '{}')) where nullif(trim(value), '') is not null);
  for r in select * from syarat_job(a, 'input') order by sort loop
    select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'nama', nama_input(i, a.job_code), 'asli', i.nama_asli, 'format', i.format, 'ukuran', i.ukuran, 'bucket', i.bucket, 'path', i.path, 'versi', i.versi, 'sumber', i.sumber, 'catatan', i.catatan, 'asal', (select job_code from assignments where id = i.asal_job), 'oleh', (select full_name from profiles where id = i.oleh), 'at', i.at, 'titik', case when i.file_id is not null then (select count(*) from survey_points s where s.file_id = i.file_id) end, 'luas_ha', case when i.geom is not null then round((st_area(i.geom::geography) / 1e4)::numeric, 3) end) order by i.urut), '[]') into it from job_input i where i.assignment_id = p and i.jenis = r.k and i.aktif;
    if r.k = 'batas' and it = '[]' and b is not null then it := jsonb_build_array(jsonb_build_object('nama', 'I.1_' || a.job_code || '_BATAS-PROYEK.kml', 'format', 'KML', 'sumber', 'proyek', 'geojson', st_asgeojson(b, 7)::jsonb, 'luas_ha', round((st_area(b::geography) / 1e4)::numeric, 3))); end if;
    if r.k = 'titik' and it = '[]' then select coalesce(jsonb_agg(jsonb_build_object('nama', coalesce(f.std_name, f.file_name), 'asli', f.file_name, 'format', f.format, 'bucket', f.bucket, 'path', f.storage_path, 'sumber', 'pic', 'oleh', (select full_name from profiles where id = f.uploaded_by), 'at', f.uploaded_at) order by f.uploaded_at), '[]') into it from survey_files f where f.assignment_id = p and f.peran = 'rencana' and f.stage = 'raw'; end if;
    ada := case when r.k = 'spesifikasi' then sp else jsonb_array_length(it) > 0 end;
    if r.wajib or ada or r.k <> 'x' then o := o || jsonb_build_object('k', r.k, 'nama', r.nama, 'wajib', r.wajib, 'ket', r.ket, 'ada', ada, 'item', it); end if; end loop; return o; end $$;
create or replace function input_kurang(p uuid) returns text[] language sql stable security definer set search_path = public as $$ select coalesce(array_agg(x->>'nama'), '{}') from jsonb_array_elements(daftar_input(p)) x where (x->>'wajib')::boolean and not (x->>'ada')::boolean $$;
create or replace function data_kerja(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$ declare a assignments%rowtype; begin
  if not can_see_assignment(p) then raise exception 'Job tidak ditemukan atau di luar wilayah kerja Anda.'; end if; select * into a from assignments where id = p;
  return jsonb_build_object('id', p, 'kode', a.job_code, 'daftar', daftar_input(p), 'kurang', to_jsonb(input_kurang(p)), 'spek', coalesce(a.spek, '{}'), 'alasan', a.kerja->'data_kerja', 'ba', case when a.category = 'lapangan' then ba_job(a) end, 'lanjutan', (select jsonb_build_object('id', z.id, 'kode', z.job_code, 'judul', z.title) from assignments z where z.id = a.lanjutan_dari),
    'isu', (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'kategori', i.kategori, 'uraian', i.uraian, 'lat', i.lat, 'lon', i.lon, 'oleh', (select full_name from profiles where id = i.oleh), 'at', i.at, 'tanggapan', i.tanggapan, 'ditanggapi', (select full_name from profiles where id = i.ditanggapi_oleh)) order by i.at), '[]') from job_isu i where i.assignment_id = p)); end $$;

create or replace function boleh_input(p uuid) returns assignments language plpgsql stable security definer set search_path = public as $$ declare a assignments%rowtype; begin
  select * into a from assignments where id = p; if not found or not can_see_assignment(p) or not (is_section_head() or has_role('data_processor')) then raise exception 'Data kerja disiapkan Data Processing di wilayahnya atau Section Head.'; end if;
  if a.category <> 'lapangan' then raise exception 'Data kerja hanya untuk job lapangan.'; end if; if a.status in ('approved','cancelled') then raise exception 'Job ini sudah ditutup.'; end if; return a; end $$;
create or replace function kabari_input(p uuid, p_teks text) returns void language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; k text[] := input_kurang(p); begin select * into a from assignments where id = p;
  if a.job_approval = 'approved' and (cardinality(k) = 0 or a.kerja #>> '{lapangan,mulai}' is not null) then perform notify_users(a.team_member_ids || a.assigned_to, 'data_kerja', case when cardinality(k) = 0 then 'Data kerja lengkap ' else 'Data kerja ditambah ' end || a.job_code, p_teks, p); end if; end $$;
-- p: {assignment_id, jenis, nama_asli, format, ukuran, bucket, path, file_id?, ganti?, catatan?, geojson?, epsg?}
create or replace function input_tambah(p jsonb) returns uuid language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; l job_input%rowtype; v job_input%rowtype; g geometry; f survey_files%rowtype; begin
  a := boleh_input((p->>'assignment_id')::uuid); perform pg_advisory_xact_lock(hashtext('input' || a.id));
  if coalesce(p->>'path', '') !~ ('^' || a.project_id || '/') then raise exception 'Berkas harus tersimpan di folder proyek job ini.'; end if;
  if p->>'geojson' is not null then g := geo_poly(p->'geojson', coalesce((p->>'epsg')::int, 4326)); end if;
  if p->>'ganti' is not null then select * into l from job_input where id = (p->>'ganti')::uuid and assignment_id = a.id and aktif; if not found or l.jenis <> p->>'jenis' then raise exception 'Berkas yang diganti tidak ditemukan.'; end if;
    update job_input set aktif = false where id = l.id; update survey_files set peran = 'rencana_lama' where id = l.file_id; end if;
  if p->>'file_id' is not null then select * into f from survey_files where id = (p->>'file_id')::uuid and assignment_id = a.id and peran = 'rencana'; if not found then raise exception 'Berkas titik rencana tidak ditemukan.'; end if; end if;
  insert into job_input (assignment_id, jenis, urut, versi, nama_asli, format, ukuran, bucket, path, file_id, sumber, catatan, geom) values (a.id, p->>'jenis', coalesce(l.urut, (select coalesce(max(urut), 0) + 1 from job_input where assignment_id = a.id and jenis = p->>'jenis')), coalesce(l.versi, 0) + 1, p->>'nama_asli', p->>'format', (p->>'ukuran')::bigint, coalesce(p->>'bucket', 'processed'), p->>'path', f.id, 'unggah', nullif(trim(p->>'catatan'), ''), g) returning * into v;
  if f.id is not null then update survey_files set std_name = nama_input(v, a.job_code) where id = f.id; end if; perform kabari_input(a.id, nama_input(v, a.job_code)); return v.id; end $$;
create or replace function input_lepas(p_id uuid) returns void language plpgsql security definer set search_path = public as $$ declare i job_input%rowtype; a assignments%rowtype; begin
  select * into i from job_input where id = p_id; if not found then raise exception 'Berkas data kerja tidak ditemukan.'; end if; a := boleh_input(i.assignment_id); update job_input set aktif = false where id = p_id; update survey_files set peran = 'rencana_lama' where id = i.file_id and peran = 'rencana'; end $$;
create or replace function set_spek(p uuid, p_spek jsonb) returns void language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; begin a := boleh_input(p);
  update assignments set spek = (select coalesce(jsonb_object_agg(key, trim(value)), '{}') from jsonb_each_text(coalesce(p_spek, '{}')) where key in ('interval_kontur','skala','prioritas') and nullif(trim(value), '') is not null), updated_at = now() where id = p; perform kabari_input(p, 'Spesifikasi diperbarui'); end $$;

-- hasil final di Repository yang bisa dipakai lagi sebagai data kerja
create or replace function hasil_final(p_job uuid) returns setof survey_files language sql stable security definer set search_path = public as $$
  select f.* from survey_files f join assignments a on a.id = f.assignment_id where f.assignment_id = p_job and a.status = 'approved' and f.stage <> 'raw' and f.peran = 'ukur' and f.metadata->>'product' is distinct from 'qfield_package' and f.metadata->>'product' is distinct from 'laporan' and kategori_berkas(f.stage::text, f.peran, f.format, f.file_name, f.metadata) in ('data','gambar')
    and not exists (select 1 from survey_files g where g.parent_file_id = f.parent_file_id and g.assignment_id = f.assignment_id and f.parent_file_id is not null and g.uploaded_at > f.uploaded_at) $$;
create or replace function cari_input(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$ declare a assignments%rowtype; begin a := boleh_input(p);
  return (select coalesce(jsonb_agg(to_jsonb(q) order by q.dekat, q.at desc), '[]') from (select f.id, coalesce(f.std_name, f.file_name) as nama, f.format, f.metadata->>'jenis' as jenis, f.uploaded_at as at, z.job_code as kode, z.title as judul, case when z.id = a.lanjutan_dari then 0 when z.location_id = a.location_id then 1 else 2 end as dekat, exists (select 1 from job_input i where i.assignment_id = p and i.aktif and i.path = f.storage_path) as terpasang,
    exists (select 1 from survey_points s where s.file_id = f.id) as bertitik from assignments z cross join lateral hasil_final(z.id) f where z.status = 'approved' and z.id <> p and z.project_id = a.project_id and (is_section_head() or z.id in (select visible_jobs())) order by dekat, f.uploaded_at desc limit 60) q); end $$;
create or replace function pasang_input(a assignments, f survey_files, p_jenis text, p_sumber text) returns uuid language plpgsql security definer set search_path = public as $$ declare v job_input%rowtype; n uuid; begin
  if exists (select 1 from job_input where assignment_id = a.id and jenis = p_jenis and path = f.storage_path and aktif) then return null; end if;
  if p_jenis = 'titik' then if not exists (select 1 from survey_points where file_id = f.id) then raise exception 'Berkas ini tidak berisi titik yang terbaca.'; end if; n := gen_random_uuid();
    insert into survey_files (id, project_id, assignment_id, file_name, format, bucket, storage_path, size_bytes, stage, peran, survey_date, metadata, uploaded_by) values (n, a.project_id, a.id, f.file_name, f.format, f.bucket, f.storage_path, f.size_bytes, 'raw', 'rencana', f.survey_date, jsonb_build_object('input', 'titik', 'asal', f.id), auth.uid());
    insert into survey_points (project_id, file_id, stage, point_no, easting, northing, elevation, code, description) select a.project_id, n, 'raw', point_no, easting, northing, elevation, code, description from survey_points where file_id = f.id order by id; end if;
  insert into job_input (assignment_id, jenis, urut, nama_asli, format, ukuran, bucket, path, file_id, asal_job, sumber) values (a.id, p_jenis, (select coalesce(max(urut), 0) + 1 from job_input where assignment_id = a.id and jenis = p_jenis), coalesce(f.std_name, f.file_name), f.format, f.size_bytes, f.bucket, f.storage_path, n, f.assignment_id, p_sumber) returning * into v;
  if n is not null then update survey_files set std_name = nama_input(v, a.job_code) where id = n; end if; return v.id; end $$;
create or replace function input_tautkan(p uuid, p_file uuid, p_jenis text) returns uuid language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; f survey_files%rowtype; v uuid; begin a := boleh_input(p);
  if p_jenis not in ('gambar','titik','existing') then raise exception 'Jenis data kerja tidak dikenal.'; end if; select h.* into f from survey_files s cross join lateral hasil_final(s.assignment_id) h where s.id = p_file and h.id = p_file and s.project_id = a.project_id; if not found or not (is_section_head() or f.assignment_id in (select visible_jobs())) then raise exception 'Berkas tidak ada di Repository blok ini.'; end if;
  v := pasang_input(a, f, p_jenis, 'repository'); perform kabari_input(p, coalesce(f.std_name, f.file_name)); return v; end $$;

-- job lapangan baru: hasil job sebelumnya dilampirkan sendiri; kekurangannya menjadi tugas Data Processing
create or replace function siapkan_input() returns trigger language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; z uuid; f survey_files%rowtype; n int := 0; k text[]; tk boolean; begin
  if new.category <> 'lapangan' or new.job_approval <> 'approved' then return new; end if; if tg_op = 'UPDATE' and old.job_approval = 'approved' and new.lanjutan_dari is not distinct from old.lanjutan_dari then return new; end if;
  select * into a from assignments where id = new.id; z := coalesce(a.lanjutan_dari, (select id from assignments q where q.location_id = a.location_id and q.status = 'approved' and q.id <> a.id and exists (select 1 from hasil_final(q.id)) order by q.updated_at desc limit 1));
  tk := exists (select 1 from syarat_job(a, 'input') x where x.k = 'titik' and x.wajib);
  if z is not null then for f in select * from hasil_final(z) order by (exists (select 1 from survey_points s where s.file_id = hasil_final.id)) desc, uploaded_at desc limit 6 loop
    perform pasang_input(a, f, 'existing', 'otomatis');
    if a.lanjutan_dari is not null and tk and n = 0 and exists (select 1 from survey_points where file_id = f.id) and not exists (select 1 from job_input where assignment_id = a.id and jenis = 'titik' and aktif) then perform pasang_input(a, f, 'titik', 'otomatis'); n := 1; end if; end loop; end if;
  k := input_kurang(a.id); if cardinality(k) > 0 and (tg_op = 'INSERT' or old.job_approval is distinct from 'approved') then perform notify_users(dp_wilayah(a.id), 'data_kerja', 'Siapkan data kerja ' || a.job_code, 'Belum ada: ' || array_to_string(k, ', '), a.id); end if; return new; end $$;
drop trigger if exists trg_zzz_siapkan_input on assignments; create trigger trg_zzz_siapkan_input after insert or update of job_approval, lanjutan_dari on assignments for each row execute function siapkan_input();

-- daftar tugas: job lapangan yang belum selesai diukur dan data wajibnya belum lengkap
create or replace function tugas_data_kerja() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(q) order by q.mulai desc, q.tgl), '[]') from (select a.id, a.job_code as kode, a.title as judul, pf.full_name as pic, a.work_date as tgl, a.due_date as tenggat, k.kurang, a.kerja #>> '{lapangan,mulai}' is not null as mulai, a.kerja #>> '{data_kerja,alasan}' as alasan from assignments a left join profiles pf on pf.id = a.assigned_to cross join lateral (select input_kurang(a.id) as kurang) k
    where (is_section_head() or has_role('data_processor')) and a.category = 'lapangan' and a.job_approval = 'approved' and a.status in ('planned','in_progress','returned') and a.kerja #>> '{lapangan,selesai}' is null and cardinality(k.kurang) > 0 and a.id in (select visible_jobs())) q $$;

-- Job Mulai mencatat kekurangan data kerja beserta alasannya
select ganti_fungsi('catat_aktivitas', array[$a$update assignments set kerja = k, accepted_at$a$],
  array[$a$if j = 'mulai' and t = 'lapangan' and cardinality(input_kurang(v_job)) > 0 then k := k || jsonb_build_object('data_kerja', jsonb_build_object('kurang', to_jsonb(input_kurang(v_job)), 'alasan', coalesce(nullif(trim(p->>'alasan_data'), ''), k #>> '{data_kerja,alasan}'), 'at', v_at));
perform notify_users(dp_wilayah(v_job) || array(select id from profiles where role in ('team_leader','admin') and active), 'data_kerja', 'Mulai tanpa data lengkap ' || a.job_code, 'Belum ada: ' || array_to_string(input_kurang(v_job), ', ') || coalesce('. Alasan: ' || nullif(trim(p->>'alasan_data'), ''), ''), v_job); end if;
update assignments set kerja = k, accepted_at$a$]);

-- PIC membaca berkas data kerja jobnya, termasuk yang diambil dari Repository
select ganti_fungsi('storage_foreign', array[$a$p_name = any(h.photo_paths) and h.from_user = auth.uid()) then false else$a$], array[$a$p_name = any(h.photo_paths) and h.from_user = auth.uid()) or exists (select 1 from job_input i where i.path = p_name and i.aktif and can_see_assignment(i.assignment_id)) then false else$a$]);

-- ---------- 3. isu lapangan ----------
create or replace function catat_isu(p jsonb) returns uuid language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; i uuid := (p->>'id')::uuid; begin
  if i is null then raise exception 'Nomor isu kosong.'; end if; if exists (select 1 from job_isu where id = i) then return i; end if; select * into a from assignments where id = (p->>'assignment_id')::uuid; if not found or not can_see_assignment(a.id) then raise exception 'Job tidak ditemukan atau bukan tugas Anda.'; end if;
  if length(trim(coalesce(p->>'uraian', ''))) < 5 then raise exception 'Jelaskan isunya, minimal 5 huruf.'; end if;
  insert into job_isu (id, assignment_id, kategori, uraian, lat, lon, at) values (i, a.id, coalesce(nullif(trim(p->>'kategori'), ''), 'Lainnya'), trim(p->>'uraian'), nullif(p->>'lat', '')::float8, nullif(p->>'lon', '')::float8, least(coalesce(nullif(p->>'at', '')::timestamptz, now()), now()));
  perform notify_users(dp_wilayah(a.id) || array(select id from profiles where role in ('team_leader','admin') and active) || a.assigned_to, 'isu', 'Isu lapangan ' || a.job_code, coalesce(p->>'kategori', 'Lainnya') || ': ' || trim(p->>'uraian'), a.id); return i; end $$;
create or replace function tanggapi_isu(p uuid, p_teks text) returns void language plpgsql security definer set search_path = public as $$ declare i job_isu%rowtype; begin select * into i from job_isu where id = p; if not found or not can_see_assignment(i.assignment_id) or not (is_section_head() or has_role('data_processor')) then raise exception 'Isu ditanggapi Data Processing atau Section Head.'; end if;
  if length(trim(coalesce(p_teks, ''))) < 5 then raise exception 'Tulis tanggapannya, minimal 5 huruf.'; end if; update job_isu set tanggapan = trim(p_teks), ditanggapi_oleh = auth.uid(), ditanggapi_at = now() where id = p;
  perform notify_users(array[i.oleh], 'isu', 'Isu ditanggapi ' || (select job_code from assignments where id = i.assignment_id), trim(p_teks), i.assignment_id); end $$;

-- ---------- 4. luas area dispute dan data landbank ----------
create or replace function poligon_ukur(p uuid) returns geometry language plpgsql stable security definer set search_path = public as $$ declare ids uuid[]; e int; g geometry; begin
  select p2.utm_epsg into e from assignments a join projects p2 on p2.id = a.project_id where a.id = p; select array_agg(id) into ids from job_point_files(p) f where qa_ok(f.id);
  with q as (select id, point_no no, easting x, northing y, coalesce(code_base(code), '') k from survey_points where file_id = any(ids) and easting is not null and northing is not null),
    b as (select x, y, row_number() over (order by coalesce(substring(no from '\d+')::numeric, 0), no, id) i from q where k in ('pbe','pbn','pbr','bt','pbk') or not exists (select 1 from q where k in ('pbe','pbn','pbr','bt','pbk')) and k not in ('bm','bmc','tbm','cp','gcp'))
  select case when count(*) >= 3 then st_makepolygon(st_addpoint(st_makeline(st_makepoint(x, y) order by i), (array_agg(st_makepoint(x, y) order by i))[1])) end into g from b;
  if g is null then return null; end if; g := st_setsrid(g, e); if not st_isvalid(g) then return null; end if; return st_multi(st_transform(g, 4326)); end $$;
create or replace function banding_area(p uuid, p_geojson jsonb default null, p_epsg int default 4326) returns jsonb language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; r geometry; u geometry; e int; ru geometry; uu geometry; kr geometry; lb geometry; o jsonb; begin
  select * into a from assignments where id = p; if not found or not can_see_assignment(p) or not (is_section_head() or has_role('data_processor')) then raise exception 'Hitungan ini untuk Data Processing dan Section Head.'; end if;
  select st_union(geom) into r from job_input where assignment_id = p and jenis = 'batas' and aktif and geom is not null; if r is null then select boundary into r from projects where id = a.project_id; end if; if r is null then raise exception 'Batas acuan belum ada. Unggah Batas area di Data kerja (KML, SHP atau DXF).'; end if;
  u := case when p_geojson is not null then geo_poly(p_geojson, p_epsg) else poligon_ukur(p) end; if u is null then raise exception 'Poligon hasil ukur belum terbentuk. Pastikan titik lolos QA/QC dan bernomor urut keliling, atau unggah poligonnya (KML, SHP, DXF).'; end if;
  select utm_epsg into e from projects where id = a.project_id; ru := st_makevalid(st_transform(r, e)); uu := st_makevalid(st_transform(u, e)); kr := st_collectionextract(st_difference(ru, uu), 3); lb := st_collectionextract(st_difference(uu, ru), 3);
  o := jsonb_build_object('luas_acuan_m2', round(st_area(ru)::numeric, 2), 'luas_ukur_m2', round(st_area(uu)::numeric, 2), 'irisan_m2', round(st_area(st_intersection(ru, uu))::numeric, 2), 'kurang_m2', round(st_area(kr)::numeric, 2), 'lebih_m2', round(st_area(lb)::numeric, 2), 'dispute_m2', round((st_area(kr) + st_area(lb))::numeric, 2), 'sumber', case when p_geojson is null then 'titik ukur' else 'berkas poligon' end);
  insert into analysis_runs (project_id, assignment_id, kind, params, result, result_geojson, run_by) values (a.project_id, p, 'area_dispute', '{}', o, jsonb_build_object('type', 'FeatureCollection', 'features', (select coalesce(jsonb_agg(jsonb_build_object('type', 'Feature', 'properties', jsonb_build_object('k', x.k), 'geometry', st_asgeojson(st_transform(x.g, 4326), 7)::jsonb)), '[]') from (values ('acuan', ru), ('ukur', uu), ('kurang', kr), ('lebih', lb)) x(k, g) where not st_isempty(x.g))), auth.uid());
  return o; end $$;
create or replace function perbarui_landbank(p uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; g geometry; l uuid; rg smallint; nm text; n int; begin
  select * into a from assignments where id = p; if not found or not can_see_assignment(p) or not (is_section_head() or has_role('data_processor')) then raise exception 'Data landbank diperbarui Data Processing atau Section Head.'; end if; if a.klas <> 'LAQ' then raise exception 'Hanya untuk job Land Acquisition / Landbank.'; end if;
  select st_multi(st_collectionextract(st_union(st_setsrid(st_geomfromgeojson(x->>'geometry'), 4326)), 3)) into g from (select result_geojson from analysis_runs where assignment_id = p and kind = 'area_dispute' order by run_at desc limit 1) z, jsonb_array_elements(z.result_geojson->'features') x where x #>> '{properties,k}' = 'ukur';
  g := coalesce(g, poligon_ukur(p)); if g is null then raise exception 'Poligon hasil ukur belum terbentuk. Hitung selisih luas dulu, atau pastikan titik lolos QA/QC dan bernomor urut keliling.'; end if;
  select region_id into rg from projects where id = a.project_id; nm := coalesce((select name from ref_location where id = a.location_id), a.location_text, 'Tanpa blok'); perform pg_advisory_xact_lock(hashtext('landbank' || rg));
  select id into l from spatial_layers where region_id = rg and category = 'landbank' and style->>'sumber' = 'job' limit 1;
  if l is null then insert into spatial_layers (region_id, name, category, attr_fields, style, stage, created_by) values (rg, 'Landbank hasil ukur ' || (select name from regions where id = rg), 'landbank', array['blok','kode_job','luas_m2','tanggal'], '{"sumber":"job"}', 'processed', auth.uid()) returning id into l; end if;
  delete from spatial_features where layer_id = l and (attrs->>'job' = p::text or attrs->>'lokasi' = a.location_id::text and coalesce(attrs->>'bagian', '') = coalesce(a.bagian, ''));
  insert into spatial_features (layer_id, name, category, geom, attrs) values (l, nm, 'landbank', g, jsonb_build_object('blok', nm, 'bagian', a.bagian, 'lokasi', a.location_id, 'job', p, 'kode_job', a.job_code, 'luas_m2', round(st_area(g::geography)::numeric, 2), 'tanggal', to_char(now(), 'YYYY-MM-DD')));
  select count(*) into n from spatial_features where layer_id = l; update spatial_layers set feature_count = n where id = l; update assignments set kerja = coalesce(kerja, '{}') || jsonb_build_object('landbank', jsonb_build_object('at', now(), 'oleh', (select full_name from profiles where id = auth.uid()), 'layer', l)) where id = p;
  return jsonb_build_object('layer', l, 'luas_m2', round(st_area(g::geography)::numeric, 2), 'bidang', n); end $$;

-- ---------- 5. hasil wajib Data Processing ----------
create or replace function daftar_hasil(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare a assignments%rowtype; r record; o jsonb := '[]'; ada boolean; i text; v record; F jsonb; sf int; begin
  select * into a from assignments where id = p; if not found or a.category <> 'lapangan' then return o; end if;
  select coalesce(jsonb_agg(jsonb_build_object('l', metadata->>'luaran', 'k', kategori_berkas(stage::text, peran, format, file_name, metadata), 'j', metadata->>'jenis', 'f', format, 'n', coalesce(std_name, file_name))), '[]') into F from survey_files where assignment_id = p and stage <> 'raw' and peran = 'ukur' and metadata->>'product' is distinct from 'qfield_package' and metadata->>'product' is distinct from 'laporan';
  select count(*) into sf from surfaces where assignment_id = p;
  for r in select * from syarat_job(a, 'hasil') order by sort loop i := null;
    select string_agg(x->>'n', ', ') into i from jsonb_array_elements(F) x where x->>'l' = r.k or x->>'l' is null and case r.k when 'peta' then x->>'k' = 'gambar' and coalesce(x->>'j', '') not in ('Cross Section','Long Section') when 'data' then x->>'k' = 'data' when 'kontur' then x->>'j' = 'Topography' when 'dtm' then x->>'f' = 'LANDXML' when 'volume' then x->>'j' = 'Opname Volume' else false end; ada := i is not null;
    if r.k in ('kontur','dtm') and sf > 0 then ada := true; i := sf || ' surface di LGIP'; end if;
    if r.k = 'volume' then select cut_m3, fill_m3 into v from surface_comparisons where assignment_id = p order by created_at desc limit 1; if found then ada := true; i := 'Galian ' || round(v.cut_m3) || ' m³, timbunan ' || round(v.fill_m3) || ' m³'; end if; end if;
    if r.k = 'dispute' then select result->>'dispute_m2' as m into v from analysis_runs where assignment_id = p and kind = 'area_dispute' order by run_at desc limit 1; if found then ada := true; i := 'Selisih ' || replace(v.m, '.', ',') || ' m²'; end if; end if;
    if r.k = 'landbank' and a.kerja ? 'landbank' then ada := true; i := 'Data landbank diperbarui ' || coalesce(a.kerja #>> '{landbank,oleh}', ''); end if;
    if r.k = 'isu' then select count(*) as n, count(*) filter (where tanggapan is null) as b into v from job_isu where assignment_id = p; ada := v.b = 0; i := case when v.n = 0 then 'Tidak ada isu dari PIC' when v.b = 0 then v.n || ' isu sudah ditanggapi' else v.b || ' isu belum ditanggapi' end; end if;
    o := o || jsonb_build_object('k', r.k, 'nama', r.nama, 'wajib', r.wajib, 'ket', r.ket, 'ada', ada, 'isi', i); end loop; return o; end $$;
create or replace function hasil_kurang(p uuid) returns text[] language sql stable security definer set search_path = public as $$ select coalesce(array_agg(x->>'nama'), '{}') from jsonb_array_elements(daftar_hasil(p)) x where (x->>'wajib')::boolean and not (x->>'ada')::boolean $$;
create or replace function hasil_job(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$ begin if not can_see_assignment(p) then raise exception 'Job tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  return jsonb_build_object('daftar', daftar_hasil(p), 'kurang', to_jsonb(hasil_kurang(p)), 'dispute', (select jsonb_build_object('hasil', result, 'peta', result_geojson, 'at', run_at) from analysis_runs where assignment_id = p and kind = 'area_dispute' order by run_at desc limit 1)); end $$;
-- laporan tetap boleh dikirim; kekurangannya tercatat dan terbaca Section Head
create or replace function laporan_kurang() returns trigger language plpgsql security definer set search_path = public as $$ begin new.kurang := nullif(hasil_kurang(new.assignment_id), '{}'); if new.kurang is null then new.alasan_kurang := null; else new.issues := concat_ws(E'\n', nullif(trim(new.issues), ''), 'Belum ada: ' || array_to_string(new.kurang, ', ') || coalesce('. Alasan: ' || nullif(trim(new.alasan_kurang), ''), '')); end if; return new; end $$;
drop trigger if exists trg_y_laporan_kurang on processing_reports; create trigger trg_y_laporan_kurang before insert on processing_reports for each row execute function laporan_kurang();
select ganti_fungsi('job_room', array[$a$'issues', z.issues, 'oleh'$a$], array[$a$'issues', z.issues, 'kurang', to_jsonb(z.kurang), 'alasan_kurang', z.alasan_kurang, 'oleh'$a$]);

-- ---------- 6. Repository memuat data kerja ----------
select ganti_fungsi('repository_berkas', array[$a$is distinct from 'qfield_package'
union all select '0.3$a$], array[$a$is distinct from 'qfield_package' and not (f.metadata ? 'input')
union all select 'I Data kerja', nama_input(i, (select job_code from assignments where id = p)), i.nama_asli, i.bucket, i.path, i.ukuran, i.format, i.at, (select full_name from profiles where id = i.oleh), case when i.aktif then null else 'versi lama' end from job_input i where i.assignment_id = p
union all select '0.3$a$]);

-- ---------- 7. titik terkini ----------
-- kiriman lokasi terakhir tiap petugas (14 hari), menurut wilayah yang boleh dilihat
create or replace function titik_terkini() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(q) order by q.at desc), '[]') from (select distinct on (c.user_id) c.user_id as id, pf.full_name as nama, pf.role as peran, c.lat, c.lon, c.at, c.accuracy_m as akurasi, a.job_code as kode, a.id as job, a.title as judul from (select user_id, lat, lon, at, accuracy_m, assignment_id from field_checkins where at > now() - interval '14 days' union all select user_id, lat, lon, at, akurasi, assignment_id from aktivitas where at > now() - interval '14 days' and lat is not null) c
    join profiles pf on pf.id = c.user_id and pf.active left join assignments a on a.id = c.assignment_id where c.lat is not null and not is_field_role() and my_role() is not null and c.assignment_id in (select visible_jobs()) order by c.user_id, c.at desc) q $$;

do $$ declare f text; begin
  foreach f in array array['syarat_job(assignments,text)','ba_job(assignments)','nama_input(job_input,text)','daftar_input(uuid)','input_kurang(uuid)','boleh_input(uuid)','kabari_input(uuid,text)','hasil_final(uuid)','pasang_input(assignments,survey_files,text,text)','siapkan_input()','poligon_ukur(uuid)','daftar_hasil(uuid)','hasil_kurang(uuid)','laporan_kurang()'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['data_kerja(uuid)','input_tambah(jsonb)','input_lepas(uuid)','set_spek(uuid,jsonb)','cari_input(uuid)','input_tautkan(uuid,uuid,text)','tugas_data_kerja()','catat_isu(jsonb)','tanggapi_isu(uuid,text)','banding_area(uuid,jsonb,int)','perbarui_landbank(uuid)','hasil_job(uuid)','titik_terkini()'] loop execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop; end $$;
drop function ganti_fungsi(text, text[], text[]);
insert into app_setting (key, value) values ('versi', '"1.3.0"') on conflict (key) do update set value = excluded.value, updated_at = now();
notify pgrst, 'reload schema';
