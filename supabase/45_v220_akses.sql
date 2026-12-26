-- =====================================================================
-- LGIP v2.2.0, bagian kedua. Jalankan setelah 44_v220.sql
--   1. Hak akses per orang, terpisah dari peran. Diatur Section Head, ditegakkan database, berlaku langsung di Portal dan Android
--   2. Data lama: data ukur sebelum LGIP diperiksa, kodenya disesuaikan, lalu masuk Repository oleh Data Processing
-- Aman dijalankan ulang.
-- =====================================================================
create or replace function ganti_fungsi(f regprocedure, dari text[], ke text[]) returns void language plpgsql as $$ declare s text := pg_get_functiondef(f); i int; begin
  for i in 1..cardinality(dari) loop if position(ke[i] in s) > 0 then continue; end if; if position(dari[i] in s) = 0 then raise exception 'Fungsi % berbeda dari versi yang diharapkan: %', f, left(dari[i], 60); end if; s := replace(s, dari[i], ke[i]); end loop; execute s; end $$;

-- ---------- 1. hak akses ----------
create table if not exists ref_hak (kode text primary key, nama text not null, ket text not null, peran text[] not null, bawaan jsonb not null, urut int not null);
create table if not exists hak_akses (profile_id uuid not null references profiles(id) on delete cascade, kode text not null references ref_hak(kode) on delete cascade, izin boolean not null, oleh uuid references profiles(id) default auth.uid(), at timestamptz not null default now(), primary key (profile_id, kode));
comment on table hak_akses is 'Hanya berisi yang berbeda dari bawaan peran. Tidak ada baris = mengikuti ref_hak.bawaan';
insert into ref_hak (kode, nama, ket, peran, bawaan, urut) values
  ('job','Mulai dan selesaikan job','Menekan Job Mulai, memperbarui status, dan Job Selesai.','{surveyor}','{"surveyor":true}',10),
  ('kegiatan','Mencatat kegiatan','Kegiatan harian yang menyusun laporan harian.','{surveyor,asisten_surveyor,data_processor}','{"surveyor":true,"asisten_surveyor":true,"data_processor":true}',20),
  ('kirim_data','Mengirim data ukur','Mengirim RAW, gambar, berita acara dan foto ke Data Processing.','{surveyor,asisten_surveyor}','{"surveyor":true,"asisten_surveyor":true}',30),
  ('instruksi','Memberi instruksi ke asisten','Membuat instruksi kerja untuk Asisten Surveyor.','{surveyor}','{"surveyor":true}',40),
  ('berita_acara','Menerbitkan berita acara','Berita acara dengan kode QR dari BA Generator.','{surveyor,asisten_surveyor,data_processor}','{"surveyor":true,"asisten_surveyor":true,"data_processor":true}',50),
  ('usul_job','Mengajukan job baru','Usulan job di wilayahnya. Job terbit setelah disetujui Section Head.','{data_processor}','{"data_processor":false}',60),
  ('data_kerja','Menyiapkan data kerja','Mengunggah batas, gambar dan titik rencana untuk job.','{data_processor}','{"data_processor":true}',70),
  ('terima_data','Menerima dan menyetujui data','Menerima, mengembalikan, dan menyetujui kiriman PIC.','{data_processor}','{"data_processor":true}',80),
  ('olah_data','Mengolah dan melaporkan','Menjalankan olah server dan mengirim laporan hasil olah.','{data_processor}','{"data_processor":true}',90),
  ('publikasi','Publikasi ke Repository','Memublikasikan job yang sudah disetujui.','{data_processor}','{"data_processor":true}',100),
  ('data_lama','Memasukkan data lama','Memeriksa data sebelum LGIP dan menyimpannya di Repository.','{data_processor}','{"data_processor":true}',110),
  ('titik_kontrol','Mengubah titik kontrol','Menambah dan mengubah BM, CP dan CK di server.','{data_processor}','{"data_processor":true}',120),
  ('alat','Mencatat pemakaian alat','Alat keluar, kembali, status dan kalibrasi.','{data_processor}','{"data_processor":true}',130),
  ('ekspor','Mengekspor koordinat','Unduhan CSV dan DXF berisi koordinat.','{surveyor,data_processor}','{"surveyor":true,"data_processor":true}',140)
on conflict (kode) do update set nama = excluded.nama, ket = excluded.ket, peran = excluded.peran, urut = excluded.urut, bawaan = excluded.bawaan || ref_hak.bawaan;
alter table ref_hak enable row level security; alter table hak_akses enable row level security; revoke all on ref_hak, hak_akses from anon, authenticated; grant select on ref_hak, hak_akses to authenticated;
drop policy if exists ref_hak_read on ref_hak; create policy ref_hak_read on ref_hak for select to authenticated using ((select my_role()) is not null);
drop policy if exists hak_read on hak_akses; create policy hak_read on hak_akses for select to authenticated using ((select my_role()) is not null and (profile_id = (select auth.uid()) or (select is_section_head())));

-- hak yang berlaku untuk seseorang. Section Head selalu boleh; hak yang bukan milik perannya diatur aturan peran seperti biasa
create or replace function hak_orang(p_user uuid, p_kode text) returns boolean language sql stable security definer set search_path = public as $$
  select case when h.kode is null or not p.role::text = any(h.peran) then true else coalesce((select a.izin from hak_akses a where a.profile_id = p.id and a.kode = p_kode), (h.bawaan->>p.role::text)::boolean, true) end from profiles p left join ref_hak h on h.kode = p_kode where p.id = p_user $$;
create or replace function hak(p_kode text) returns boolean language sql stable security definer set search_path = public as $$ select auth.uid() is null or coalesce(hak_orang(auth.uid(), p_kode), false) $$;
create or replace function wajib_hak(p_kode text) returns void language plpgsql stable security definer set search_path = public as $$ begin
  if not hak(p_kode) then raise exception 'Hak akses "%" dimatikan Section Head untuk akun Anda.', (select nama from ref_hak where kode = p_kode); end if; end $$;
create or replace function hak_saya() returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('peran', p.role, 'wilayah', p.region_id, 'aktif', p.active, 'hak', (select jsonb_object_agg(h.kode, hak_orang(p.id, h.kode)) from ref_hak h where p.role::text = any(h.peran))) from profiles p where p.id = auth.uid() $$;
create or replace function daftar_hak() returns jsonb language plpgsql stable security definer set search_path = public as $$ begin
  if not is_section_head() then raise exception 'Hak akses diatur Section Head.'; end if;
  return jsonb_build_object('hak', (select jsonb_agg(to_jsonb(h) order by h.urut) from ref_hak h), 'orang', (select jsonb_agg(jsonb_build_object('id', p.id, 'nama', p.full_name, 'email', p.email, 'peran', p.role, 'wilayah', p.region_id, 'aktif', p.active, 'masuk', to_jsonb(u)->>'last_sign_in_at',
    'hak', (select jsonb_object_agg(h.kode, hak_orang(p.id, h.kode)) from ref_hak h where p.role::text = any(h.peran)), 'beda', (select coalesce(jsonb_agg(a.kode), '[]') from hak_akses a join ref_hak h on h.kode = a.kode where a.profile_id = p.id and p.role::text = any(h.peran))) order by p.full_name)
    from profiles p left join auth.users u on u.id = p.id)); end $$;
-- p_izin kosong = kembali ke bawaan peran
create or replace function atur_hak(p_user uuid, p_kode text, p_izin boolean) returns void language plpgsql security definer set search_path = public as $$
declare h ref_hak%rowtype; r text; b boolean; lama boolean; begin
  if not is_section_head() then raise exception 'Hak akses diatur Section Head.'; end if; select * into h from ref_hak where kode = p_kode; select role::text into r from profiles where id = p_user and active;
  if h.kode is null or r is null then raise exception 'Akun aktif atau hak akses tidak ditemukan.'; end if; if not r = any(h.peran) then raise exception 'Hak "%" tidak berlaku untuk peran ini.', h.nama; end if;
  if p_kode = 'usul_job' and p_izin and (select region_id from profiles where id = p_user) is null then raise exception 'Tetapkan dulu tim akun ini.'; end if;
  lama := hak_orang(p_user, p_kode); b := coalesce((h.bawaan->>r)::boolean, true);
  if p_izin is null or p_izin = b then delete from hak_akses where profile_id = p_user and kode = p_kode; else insert into hak_akses (profile_id, kode, izin, oleh, at) values (p_user, p_kode, p_izin, auth.uid(), now()) on conflict (profile_id, kode) do update set izin = excluded.izin, oleh = excluded.oleh, at = excluded.at; end if;
  if hak_orang(p_user, p_kode) is distinct from lama then insert into audit_log (actor, table_name, row_id, action, old_data, new_data) values (auth.uid(), 'hak_akses', p_user::text, 'UPDATE', jsonb_build_object(p_kode, lama), jsonb_build_object(p_kode, not lama));
    perform notify_users(array[p_user], 'hak_akses', 'Hak akses Anda diperbarui', h.nama || case when lama then ' dimatikan.' else ' diaktifkan.' end, null); end if; end $$;
create or replace function atur_bawaan_hak(p_peran text, p_kode text, p_izin boolean) returns void language plpgsql security definer set search_path = public as $$ begin
  if not is_section_head() then raise exception 'Hak akses diatur Section Head.'; end if; update ref_hak set bawaan = bawaan || jsonb_build_object(p_peran, p_izin) where kode = p_kode and p_peran = any(peran); if not found then raise exception 'Hak ini tidak berlaku untuk peran itu.'; end if;
  delete from hak_akses a using profiles p where p.id = a.profile_id and p.role::text = p_peran and a.kode = p_kode and a.izin = p_izin;
  insert into audit_log (actor, table_name, row_id, action, new_data) values (auth.uid(), 'hak_bawaan', p_peran, 'UPDATE', jsonb_build_object(p_kode, p_izin)); end $$;

-- penjaga di tabel: berlaku untuk semua jalan masuk, Portal maupun Android. Kiriman dari antrean HP dinilai saat diterima server
create or replace function jaga_hak() returns trigger language plpgsql security definer set search_path = public as $$ declare k text := tg_argv[0]; r text := my_role()::text; begin
  if auth.uid() is null or r is null or r in ('team_leader','admin') then return new; end if;
  if tg_table_name = 'aktivitas' then if new.user_id <> auth.uid() then return new; end if; k := case when new.jenis = 'kegiatan' then 'kegiatan' when new.tahap = 'olah' then 'olah_data' when new.tahap = 'lapangan' then 'job' end; if k is null then return new; end if; end if;
  -- alat keluar otomatis saat PIC menekan Job Mulai bukan pencatatan alat
  if tg_table_name = 'equipment_usage' and r <> 'data_processor' then return new; end if;
  perform wajib_hak(k); return new; end $$;
do $$ declare x text[]; begin foreach x slice 1 in array array[['aktivitas','kegiatan','insert'],['data_handovers','kirim_data','insert'],['instruksi','instruksi','insert'],['ba_terbit','berita_acara','insert'],['usulan_job','usul_job','insert'],['job_input','data_kerja','insert'],['processing_reports','olah_data','insert'],['processing_jobs','olah_data','insert'],
    ['titik_kontrol','titik_kontrol','insert or update'],['equipment_usage','alat','insert or update'],['equipment_calibrations','alat','insert'],['ekspor_koordinat','ekspor','insert']] loop
    execute format('drop trigger if exists trg_00_hak on %I', x[1]); execute format('create trigger trg_00_hak before %s on %I for each row execute function jaga_hak(%L)', x[3], x[1], x[2]); end loop; end $$;
-- fungsi yang hanya mengubah keadaan
do $$ declare x text[]; f regprocedure; s text; begin foreach x slice 1 in array array[['handover_receive','terima_data'],['handover_return','terima_data'],['bagian_cek','terima_data'],['setujui_data','terima_data'],['publikasikan','publikasi'],['set_status_alat','alat']] loop
    select p.oid::regprocedure into f from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x[1]; s := pg_get_functiondef(f); if position('wajib_hak(' in s) > 0 then continue; end if;
    s := regexp_replace(s, '(\mbegin\M)', '\1 perform wajib_hak(''' || x[2] || ''');', 'i'); if position('wajib_hak(' in s) = 0 then raise exception 'Fungsi % tidak bisa dijaga', x[1]; end if; execute s; end loop; end $$;

-- izin mengajukan job (v2.1.0) pindah ke hak akses
insert into hak_akses (profile_id, kode, izin, oleh) select i.profile_id, 'usul_job', true, null from izin_job i join profiles p on p.id = i.profile_id where p.role = 'data_processor' on conflict do nothing;
create or replace function boleh_ajukan_job() returns boolean language sql stable security definer set search_path = public as $$ select exists (select 1 from profiles p where p.id = auth.uid() and p.active and p.role = 'data_processor' and p.region_id is not null and hak_orang(p.id, 'usul_job')) $$;
create or replace function atur_izin_job(p_user uuid, p_izin boolean) returns void language plpgsql security definer set search_path = public as $$ begin perform atur_hak(p_user, 'usul_job', p_izin); end $$;
delete from izin_job;
do $$ declare t text; begin if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then foreach t in array array['hak_akses','ref_hak','profiles'] loop if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then execute format('alter publication supabase_realtime add table %I', t); end if; end loop; end if; end $$;
alter table hak_akses replica identity full;

-- ---------- 2. data lama ----------
create table if not exists data_lama (id uuid primary key, kode text unique not null, region_id smallint not null references regions(id), location_id uuid not null references ref_location(id), project_id uuid not null references projects(id), judul text not null check (length(trim(judul)) between 3 and 200), klas text, tipe text, objek text, tgl_ukur date not null, pelaksana text, sumber text, catatan text, titik int not null default 0, epsg int, qa jsonb, ubah_kode jsonb not null default '[]', oleh uuid not null references profiles(id), at timestamptz not null default now(), ditarik_at timestamptz, ditarik_oleh uuid references profiles(id), ditarik_alasan text);
create table if not exists data_lama_berkas (id uuid primary key default gen_random_uuid(), data_id uuid not null references data_lama(id) on delete cascade, kategori text not null check (kategori in ('raw','data','gambar','berita_acara','dokumentasi','laporan')), nama text not null, nama_asli text not null, bucket text not null default 'processed', path text not null unique, ukuran bigint, format text, sidik text);
create index if not exists data_lama_berkas_data on data_lama_berkas (data_id); create index if not exists data_lama_berkas_sidik on data_lama_berkas (sidik); create index if not exists data_lama_lokasi on data_lama (location_id);
create table if not exists kode_lama (asal text primary key, kode text not null, kali int not null default 1, oleh uuid references profiles(id), at timestamptz not null default now());
comment on table kode_lama is 'Kode lapangan lama dan padanannya di MPD-SVY-STD-01, dipelajari dari penyesuaian sebelumnya sebagai saran';
alter table data_lama enable row level security; alter table data_lama_berkas enable row level security; alter table kode_lama enable row level security; revoke all on data_lama, data_lama_berkas, kode_lama from anon, authenticated; grant select on data_lama, data_lama_berkas, kode_lama to authenticated;
create or replace function lihat_lama(p uuid) returns boolean language sql stable security definer set search_path = public as $$ select my_role() is not null and exists (select 1 from data_lama d where d.id = p and (not is_scoped() or d.oleh = auth.uid() or boleh_blok(d.location_id))) $$;
drop policy if exists data_lama_read on data_lama; create policy data_lama_read on data_lama for select to authenticated using (lihat_lama(id));
drop policy if exists data_lama_berkas_read on data_lama_berkas; create policy data_lama_berkas_read on data_lama_berkas for select to authenticated using (lihat_lama(data_id));
drop policy if exists kode_lama_read on kode_lama; create policy kode_lama_read on kode_lama for select to authenticated using ((select my_role()) is not null);

-- Repository memuat job dan data lama dalam satu susunan
alter table arsip_job drop constraint if exists arsip_job_assignment_id_fkey; alter table arsip_job add column if not exists lama boolean not null default false;
create or replace function arsip_ikut_job() returns trigger language plpgsql security definer set search_path = public as $$ begin delete from arsip_job where assignment_id = old.id and not lama; return null; end $$;
drop trigger if exists trg_arsip_ikut on assignments; create trigger trg_arsip_ikut after delete on assignments for each row execute function arsip_ikut_job();
drop policy if exists arsip_lama_read on arsip_job; create policy arsip_lama_read on arsip_job for select to authenticated using (lama and lihat_lama(assignment_id));

-- keterangan blok untuk pemeriksaan QA/QC: zona, letak, batas
create or replace function aturan_blok(p_blok uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$ begin
  if my_role() is null or is_scoped() and not boleh_blok(p_blok) then raise exception 'Blok ini di luar wilayah kerja Anda.'; end if;
  return (select jsonb_build_object('epsg', coalesce(p.utm_epsg, l.utm_epsg, r.utm_epsg, 32748), 'crs', true, 'blok', l.name, 'zona', l.lat is not null, 'lat', coalesce(st_y(st_centroid(p.boundary)), l.lat), 'lon', coalesce(st_x(st_centroid(p.boundary)), l.lon), 'batas', case when p.boundary is not null then st_asgeojson(p.boundary, 8)::jsonb end, 'alat', '[]'::jsonb,
    'kode_lama', (select coalesce(jsonb_object_agg(k.asal, k.kode), '{}') from kode_lama k join survey_code_dictionary c on c.code = k.kode and c.active)) from ref_location l join regions r on r.id = l.region_id left join projects p on p.id = l.project_id where l.id = p_blok); end $$;

-- langkah 1: proyek tempat berkas disimpan, dan berkas yang sudah pernah masuk
create or replace function siap_data_lama(p_blok uuid, p_sidik text[] default '{}') returns jsonb language plpgsql security definer set search_path = public as $$ declare v uuid; begin
  if my_role()::text not in ('data_processor','team_leader','admin') or my_role() is null then raise exception 'Data lama dimasukkan oleh Data Processing.'; end if; perform wajib_hak('data_lama'); if is_scoped() and not boleh_blok(p_blok) then raise exception 'Blok ini di luar wilayah kerja Anda.'; end if;
  v := location_project(p_blok); if v is null then raise exception 'Blok ini belum punya proyek. Minta Section Head memeriksanya.'; end if;
  return jsonb_build_object('proyek', v, 'ganda', (select coalesce(jsonb_agg(distinct jsonb_build_object('nama', b.nama_asli, 'kode', d.kode)), '[]') from data_lama_berkas b join data_lama d on d.id = b.data_id and d.ditarik_at is null where b.sidik = any(p_sidik))); end $$;
-- langkah 2: catat isi, beri kode dan nama baku, masukkan ke Repository
create or replace function simpan_data_lama(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare v uuid := (p->>'id')::uuid; l ref_location%rowtype; rg regions%rowtype; pr uuid; k text; ar text; b jsonb; n int := 0; f int := 0; uk bigint := 0; nm text; x record; no jsonb := '{}'; kk text; i int; tg date := (p->>'tgl_ukur')::date; begin
  if my_role() is null or my_role()::text not in ('data_processor','team_leader','admin') then raise exception 'Data lama dimasukkan oleh Data Processing.'; end if; perform wajib_hak('data_lama');
  if exists (select 1 from data_lama where id = v) then return (select jsonb_build_object('id', id, 'kode', kode) from data_lama where id = v and oleh = auth.uid()); end if;
  select * into l from ref_location where id = (p->>'location_id')::uuid; if not found or is_scoped() and not boleh_blok(l.id) then raise exception 'Blok ini di luar wilayah kerja Anda.'; end if; select * into rg from regions where id = l.region_id; pr := location_project(l.id);
  if tg is null or tg > region_today(l.region_id) or tg < date '1980-01-01' then raise exception 'Tanggal ukur tidak wajar.'; end if;
  if nullif(p->>'klas', '') is null or nullif(p->>'tipe', '') is null or nullif(p->>'objek', '') is null then raise exception 'Klasifikasi, type dan object wajib dipilih.'; end if;
  if jsonb_array_length(coalesce(p->'berkas', '[]')) = 0 then raise exception 'Belum ada berkas.'; end if; if jsonb_array_length(p->'berkas') > 60 then raise exception 'Paling banyak 60 berkas sekali simpan.'; end if;
  k := job_make_code(jsonb_populate_record(null::assignments, jsonb_build_object('project_id', pr, 'location_id', l.id, 'klas', p->>'klas', 'tipe', p->>'tipe', 'objek', p->>'objek', 'work_date', tg)));
  insert into data_lama (id, kode, region_id, location_id, project_id, judul, klas, tipe, objek, tgl_ukur, pelaksana, sumber, catatan, titik, epsg, qa, ubah_kode, oleh) values (v, k, l.region_id, l.id, pr, trim(p->>'judul'), p->>'klas', p->>'tipe', p->>'objek', tg, nullif(trim(p->>'pelaksana'), ''), nullif(trim(p->>'sumber'), ''), nullif(trim(p->>'catatan'), ''), coalesce((p->>'titik')::int, 0), (p->>'epsg')::int, p->'qa', coalesce(p->'ubah_kode', '[]'), auth.uid());
  for b in select * from jsonb_array_elements(p->'berkas') loop
    if split_part(b->>'path', '/', 1) <> pr::text or split_part(b->>'path', '/', 3) <> v::text or split_part(b->>'path', '/', 2) <> 'lama' then raise exception 'Letak berkas % tidak sah.', b->>'nama'; end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'processed' and o.name = b->>'path') then raise exception 'Berkas % belum terunggah.', b->>'nama'; end if;
    kk := b->>'kategori'; i := coalesce((no->>kk)::int, 0) + 1; no := no || jsonb_build_object(kk, i);
    nm := case kk when 'raw' then '0.0' when 'berita_acara' then '0.2' when 'dokumentasi' then '0.3' when 'data' then '1.0' when 'gambar' then '1.1' else '1.2' end || '_' || k || case when i > 1 then '_' || lpad(i::text, 2, '0') else '' end || lower(coalesce('.' || nullif(substring(b->>'nama' from '\.([A-Za-z0-9]{1,8})$'), ''), ''));
    insert into data_lama_berkas (data_id, kategori, nama, nama_asli, path, ukuran, format, sidik) values (v, kk, nm, left(b->>'nama', 200), b->>'path', (b->>'ukuran')::bigint, upper(coalesce(substring(b->>'nama' from '\.([A-Za-z0-9]{1,8})$'), '')), b->>'sidik');
    if kk = 'dokumentasi' then f := f + 1; else n := n + 1; end if; uk := uk + coalesce((b->>'ukuran')::bigint, 0); end loop;
  for x in select upper(trim(e->>'dari')) asal, e->>'ke' ke from jsonb_array_elements(coalesce(p->'ubah_kode', '[]')) e where e->>'ke' is not null and trim(coalesce(e->>'dari', '')) <> '' loop
    if exists (select 1 from survey_code_dictionary c where c.code = x.ke and c.active) and length(x.asal) <= 60 then insert into kode_lama (asal, kode, oleh) values (x.asal, x.ke, auth.uid()) on conflict (asal) do update set kali = case when kode_lama.kode = excluded.kode then kode_lama.kali + 1 else 1 end, kode = excluded.kode, oleh = excluded.oleh, at = now(); end if; end loop;
  select name into ar from ref_area where code = l.area_code; ar := coalesce(ar, 'Kawasan lain');
  insert into arsip_job (assignment_id, region_id, wilayah, kawasan, blok, tahun, kode, judul, klasifikasi, kategori, pic, olah, berkas, foto, ukuran, jalur, tahap, disetujui, selesai_at, tipe, objek, lama)
    values (v, l.region_id, rg.name, ar, l.name, extract(year from tg)::int, k, trim(p->>'judul'), coalesce(opsi_nama('klasifikasi', p->>'klas'), 'Lainnya'), 'lapangan', nullif(trim(p->>'pelaksana'), ''), (select full_name from profiles where id = auth.uid()), n, f, uk, concat_ws(' / ', rg.name, ar, l.name, coalesce(opsi_nama('klasifikasi', p->>'klas'), 'Lainnya'), extract(year from tg)::text, k), jsonb_build_object('ukur', tg, 'publik', now()), null, now(), opsi_nama('type', p->>'tipe'), opsi_nama('object', p->>'objek'), true);
  perform notify_users(array(select id from profiles where role in ('team_leader','admin') and active and id <> auth.uid()), 'data_lama', 'Data lama masuk Repository ' || k, (select full_name from profiles where id = auth.uid()) || ': ' || trim(p->>'judul') || ', ' || (n + f) || ' berkas', null);
  return jsonb_build_object('id', v, 'kode', k); end $$;
create or replace function tarik_data_lama(p_id uuid, p_alasan text) returns void language plpgsql security definer set search_path = public as $$ declare d data_lama%rowtype; begin
  if not is_section_head() then raise exception 'Data di Repository ditarik oleh Section Head.'; end if; if length(trim(coalesce(p_alasan, ''))) < 5 then raise exception 'Tulis alasannya.'; end if;
  update data_lama set ditarik_at = now(), ditarik_oleh = auth.uid(), ditarik_alasan = trim(p_alasan) where id = p_id and ditarik_at is null returning * into d; if not found then raise exception 'Data lama tidak ditemukan.'; end if; delete from arsip_job where assignment_id = p_id and lama;
  perform notify_users(array[d.oleh], 'data_lama', 'Data lama ditarik dari Repository ' || d.kode, trim(p_alasan), null); end $$;

select ganti_fungsi('repository_berkas(uuid)', array['if not can_see_assignment(p) then'], array[$q$if exists (select 1 from data_lama where id = p) then if not lihat_lama(p) then raise exception 'Data ini di luar wilayah kerja Anda.'; end if;
return (select coalesce(jsonb_agg(jsonb_build_object('folder', case b.kategori when 'raw' then '0.0 Data mentah' when 'berita_acara' then '0.2 Berita acara' when 'dokumentasi' then '0.3 Dokumentasi lapangan' when 'data' then '1.0 Data hasil olah' when 'gambar' then '1.1 Gambar hasil' else '1.2 Laporan' end, 'nama', b.nama, 'asli', b.nama_asli, 'bucket', b.bucket, 'path', b.path, 'ukuran', b.ukuran, 'format', b.format, 'at', d.at, 'oleh', (select full_name from profiles where id = d.oleh), 'jenis', b.nama_asli) order by b.nama), '[]') from data_lama_berkas b join data_lama d on d.id = b.data_id where d.id = p); end if;
if not can_see_assignment(p) then$q$]);
select ganti_fungsi('storage_foreign(text)', array['select case when exists'], array['select case when split_part(p_name, ''/'', 2) = ''lama'' and exists (select 1 from data_lama_berkas b where b.path = p_name) then not exists (select 1 from data_lama_berkas b where b.path = p_name and lihat_lama(b.data_id)) when exists']);
drop function ganti_fungsi(regprocedure, text[], text[]);

do $$ declare f text; sr boolean := exists (select 1 from pg_roles where rolname = 'service_role'); begin
  foreach f in array array['hak_orang(uuid,text)','jaga_hak()','arsip_ikut_job()'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['hak(text)','wajib_hak(text)','hak_saya()','daftar_hak()','atur_hak(uuid,text,boolean)','atur_bawaan_hak(text,text,boolean)','boleh_ajukan_job()','atur_izin_job(uuid,boolean)','lihat_lama(uuid)','aturan_blok(uuid)','siap_data_lama(uuid,text[])','simpan_data_lama(jsonb)','tarik_data_lama(uuid,text)','handover_receive(uuid)','setujui_data(uuid,text,text)','publikasikan(uuid)'] loop execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; if sr then execute 'grant execute on function ' || f || ' to service_role'; end if; end loop;
  if sr then execute 'grant all on ref_hak, hak_akses, data_lama, data_lama_berkas, kode_lama to service_role'; end if; end $$;
insert into app_setting (key, value) values ('versi_android', '{"versi":"2.2.0","url":"https://github.com/herdiprasetyolippoland-eng/lgip/releases/download/field-build-37/LGIP-Field-37.apk","aktif":true}') on conflict (key) do update set value = app_setting.value || (excluded.value - 'aktif'), updated_at = now();
insert into app_setting (key, value) values ('versi', '"2.2.0"') on conflict (key) do update set value = excluded.value, updated_at = now();
notify pgrst, 'reload schema';
