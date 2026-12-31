-- =====================================================================
-- LGIP v3.25.0 — angka di awal nama berkas mengikuti nomor folder Repository (permintaan Section Head 31 Desember 2026).
--   00.1 batas, 00.2 gambar, 00.3 titik rencana, 00.4 data yang sudah ada | 01 RAW | 02 Hasil olah | 03.1 gambar lapangan, 03.2 gambar hasil | 04.1 berita acara, 04.2 laporan | 05 dokumentasi.
--   Bagian lain dari nama (kode job, RAW, PROCC, jenis gambar, nomor urut, versi) tidak berubah. Berkas yang sudah ada ikut disesuaikan; isi dan letaknya di penyimpanan tidak disentuh.
--   Aman dijalankan ulang.
-- =====================================================================
begin;
CREATE OR REPLACE FUNCTION public.kode_kategori(p text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$ select case p when 'raw' then '01' when 'data' then '02' when 'gambar' then '03.2' when 'berita_acara' then '04.1' when 'laporan' then '04.2' when 'dokumentasi' then '05' end $function$;
create or replace function kode_folder(p_stage text, p_peran text, p_format text, p_name text, p_meta jsonb) returns text language sql immutable set search_path = public as $$   -- satu-satunya aturan: nomor folder Repository dan angka di awal nama berkas berasal dari sini
  select case when p_stage = 'raw' and not (p_meta ? 'product') then case bagian_berkas(p_peran, p_format, p_name) when 'rencana' then '00.3' when 'gambar' then '03.1' when 'berita_acara' then '04.1' when 'foto' then '05' else '01' end
    when kode_kategori(p_meta->>'kategori') is not null then kode_kategori(p_meta->>'kategori') when p_meta->>'product' = 'laporan' or p_format in ('PDF', 'DOC', 'DOCX') then '04.2' when p_format in ('DWG', 'DXF', 'SHP') then '03.2'
    when is_doc_file(p_name) and not (p_meta ? 'product') then '05' else '02' end $$;
CREATE OR REPLACE FUNCTION public.folder_repo(p_kode text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$   -- angka di awal nama berkas adalah nomor foldernya
  select case left(p_kode, 2) when '00' then '00 Data kerja' when '01' then '01 RAW' when '03' then '03 Drawing/' || case p_kode when '03.1' then '03.1 Lapangan' else '03.2 Hasil' end when '04' then '04 Berita acara dan laporan/' || case p_kode when '04.1' then '04.1 Berita acara' else '04.2 Laporan' end when '05' then '05 Dokumentasi' else '02 Hasil olah' end $function$;
CREATE OR REPLACE FUNCTION public.file_std_name()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_code text; v_n int; v_base text; v_ext text; k text := new.metadata->>'kategori'; pr text := new.metadata->>'product'; begin
  if tg_op = 'INSERT' then new.std_name := null; end if;
  if new.assignment_id is null and new.parent_file_id is not null then new.assignment_id := (select assignment_id from survey_files where id = new.parent_file_id); end if;
  select job_code into v_code from assignments where id = new.assignment_id; if v_code is null then return new; end if;
  v_ext := coalesce(lower(substring(new.file_name from '\.[A-Za-z0-9]{1,8}$')), ''); perform pg_advisory_xact_lock(hashtext(v_code));
  if new.metadata ? 'input' and new.std_name like '00.%' then return new; end if;   -- data kerja: namanya dari nama_input
  k := kode_folder(new.stage::text, new.peran, new.format, new.file_name, new.metadata);
  if k in ('00.3', '01', '03.1', '04.1', '05') then   -- kriteria lapangan: nomor urut -02, -03
    v_base := k || '_' || case when new.peran like 'rencana%' then v_code || '_RENCANA' else kode_tanda(v_code, 'RAW') end; if nomor_nama(v_base, new.std_name) > 0 then return new; end if;
    new.std_name := rangkai_nama(v_base, nomor_akhir(new.assignment_id, v_base, new.id) + 1, new.file_name); return new; end if;
  -- hasil studio: versi _v01, _v02; gambar memuat jenisnya, produk server memuat nama produknya
  v_base := concat_ws('_', k, kode_tanda(v_code, 'PROCC'), nullif(case when k = '03.2' then coalesce(nullif(kode_gambar(new.metadata->>'jenis'), ''), upper(regexp_replace(pr, '[^A-Za-z0-9]', '', 'g'))) when pr is not null and pr <> 'laporan' then upper(regexp_replace(pr, '[^A-Za-z0-9]', '', 'g')) end, ''));
  if new.std_name is not null and left(new.std_name, length(v_base) + 2) = v_base || '_v' then return new; end if;
  select coalesce(max(substring(substr(std_name, length(v_base) + 1) from '^_v(\d+)')::int), 0) + 1 into v_n from survey_files where assignment_id = new.assignment_id and id <> new.id and left(std_name, length(v_base) + 2) = v_base || '_v';
  new.std_name := v_base || '_v' || lpad(v_n::text, 2, '0') || v_ext; return new; end $function$;
CREATE OR REPLACE FUNCTION public.foto_kiriman_nama()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare b text; n int; i int; o text[] := '{}'; k int; begin
  select '05_' || kode_tanda(job_code, 'RAW') into b from assignments where id = new.assignment_id; if b is null then return new; end if; perform pg_advisory_xact_lock(hashtext(replace(substr(b, 4), '-RAW-', '-'))); n := nomor_akhir(new.assignment_id, b, new.id);
  if tg_op = 'UPDATE' then n := greatest(n, coalesce((select max(nomor_nama(b, x)) from unnest(old.photo_names) x), 0)); end if;
  for i in 1..coalesce(cardinality(new.photo_paths), 0) loop k := case when tg_op = 'UPDATE' then array_position(old.photo_paths, new.photo_paths[i]) end;
    if k is not null and old.photo_names[k] is not null then o := o || old.photo_names[k]; else n := n + 1; o := o || rangkai_nama(b, n, new.photo_paths[i]); end if; end loop; new.photo_names := o; return new; end $function$;
CREATE OR REPLACE FUNCTION public.foto_laporan_nama()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare b text; j uuid; begin
  select '05_' || kode_tanda(a.job_code, 'RAW'), a.id into b, j from field_reports r join assignments a on a.id = r.assignment_id where r.id = new.report_id; if b is null then return new; end if; perform pg_advisory_xact_lock(hashtext(replace(substr(b, 4), '-RAW-', '-'))); new.std_name := rangkai_nama(b, nomor_akhir(j, b, new.id) + 1, new.storage_path); return new; end $function$;
CREATE OR REPLACE FUNCTION public.nama_input(i job_input, p_kode text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select '00.' || array_position(array['batas','gambar','titik','existing'], i.jenis) || '_' || coalesce(p_kode, 'JOB') || case when i.urut > 1 then '-' || lpad(i.urut::text, 2, '0') else '' end || '_v' || lpad(i.versi::text, 2, '0') || coalesce(lower(substring(i.nama_asli from '\.[A-Za-z0-9]{1,8}$')), '') $function$;
CREATE OR REPLACE FUNCTION public.simpan_data_lama(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    nm := coalesce(kode_kategori(kk), '04.2') || '_' || k || case when i > 1 then '_' || lpad(i::text, 2, '0') else '' end || lower(coalesce('.' || nullif(substring(b->>'nama' from '\.([A-Za-z0-9]{1,8})$'), ''), ''));
    insert into data_lama_berkas (data_id, kategori, nama, nama_asli, path, ukuran, format, sidik) values (v, kk, nm, left(b->>'nama', 200), b->>'path', (b->>'ukuran')::bigint, upper(coalesce(substring(b->>'nama' from '\.([A-Za-z0-9]{1,8})$'), '')), b->>'sidik');
    if kk = 'dokumentasi' then f := f + 1; else n := n + 1; end if; uk := uk + coalesce((b->>'ukuran')::bigint, 0); end loop;
  for x in select upper(trim(e->>'dari')) asal, e->>'ke' ke from jsonb_array_elements(coalesce(p->'ubah_kode', '[]')) e where e->>'ke' is not null and trim(coalesce(e->>'dari', '')) <> '' loop
    if exists (select 1 from survey_code_dictionary c where c.code = x.ke and c.active) and length(x.asal) <= 60 then insert into kode_lama (asal, kode, oleh) values (x.asal, x.ke, auth.uid()) on conflict (asal) do update set kali = case when kode_lama.kode = excluded.kode then kode_lama.kali + 1 else 1 end, kode = excluded.kode, oleh = excluded.oleh, at = now(); end if; end loop;
  select name into ar from ref_area where code = l.area_code; ar := coalesce(ar, 'Kawasan lain');
  insert into arsip_job (assignment_id, region_id, wilayah, kawasan, blok, tahun, kode, judul, klasifikasi, kategori, pic, olah, berkas, foto, ukuran, jalur, tahap, disetujui, selesai_at, tipe, objek, lama)
    values (v, l.region_id, rg.name, ar, l.name, extract(year from tg)::int, k, trim(p->>'judul'), coalesce(opsi_nama('klasifikasi', p->>'klas'), 'Lainnya'), 'lapangan', nullif(trim(p->>'pelaksana'), ''), (select full_name from profiles where id = auth.uid()), n, f, uk, concat_ws(' / ', rg.name, ar, l.name, coalesce(opsi_nama('klasifikasi', p->>'klas'), 'Lainnya'), extract(year from tg)::text, k), jsonb_build_object('ukur', tg, 'publik', now()), null, now(), opsi_nama('type', p->>'tipe'), opsi_nama('object', p->>'objek'), true);
  perform notify_users(array(select id from profiles where role in ('team_leader','admin') and active and id <> auth.uid()), 'data_lama', 'Data lama masuk Repository ' || k, (select full_name from profiles where id = auth.uid()) || ': ' || trim(p->>'judul') || ', ' || (n + f) || ' berkas', null);
  return jsonb_build_object('id', v, 'kode', k); end $function$;
CREATE OR REPLACE FUNCTION public.repository_inti(p uuid)
 RETURNS TABLE(folder text, kode text, nama text, asli text, bucket text, path text, ukuran bigint, format text, at timestamp with time zone, oleh text, jenis text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select folder_repo(q.kode), q.* from (
    select coalesce(kode_kategori(b.kategori), '04.2') kode, b.nama, b.nama_asli, b.bucket, b.path, b.ukuran, b.format, d.at, (select full_name from profiles where id = d.oleh), b.nama_asli from data_lama_berkas b join data_lama d on d.id = b.data_id where d.id = p
    union all select kode_folder(f.stage::text, f.peran, f.format, f.file_name, f.metadata), coalesce(f.std_name, f.file_name), f.file_name, f.bucket, f.storage_path, f.size_bytes, f.format, f.uploaded_at, (select full_name from profiles where id = f.uploaded_by), f.metadata->>'jenis'
      from survey_files f left join data_handovers h on h.id = f.handover_id where f.assignment_id = p and h.status is distinct from 'dikembalikan' and f.metadata->>'product' is distinct from 'qfield_package' and not (f.metadata ? 'input')
    union all select '00.' || array_position(array['batas','gambar','titik','existing'], i.jenis), nama_input(i, (select job_code from assignments where id = p)), i.nama_asli, i.bucket, i.path, i.ukuran, i.format, i.at, (select full_name from profiles where id = i.oleh), case when i.aktif then null else 'versi lama' end from job_input i where i.assignment_id = p
    union all select '05', h.photo_names[i], h.photo_names[i], 'field-photos', h.photo_paths[i], null, 'JPG', h.sent_at, 'Kiriman data', null from data_handovers h, generate_subscripts(h.photo_paths, 1) i where h.assignment_id = p and h.status <> 'dikembalikan'
    union all select '05', z.std_name, z.std_name, 'field-photos', z.storage_path, null, 'JPG', r.created_at, 'Laporan harian', null from field_photos z join field_reports r on r.id = z.report_id where r.assignment_id = p) q $function$;
revoke all on function kode_folder(text, text, text, text, jsonb) from public, anon, authenticated;
create table if not exists nama_berkas_lama (sumber text not null, id uuid not null, urut int not null default 1, nama_lama text not null, nama_baru text not null, pada timestamptz not null default now(), primary key (sumber, id, urut));
comment on table nama_berkas_lama is 'Nama baku sebelum v3.25.0, untuk menelusuri dokumen yang sudah terlanjur memakai nama lama dan untuk pembatalan';
alter table nama_berkas_lama enable row level security; revoke all on nama_berkas_lama from public, anon, authenticated;
do $$ declare f survey_files%rowtype; b text; ek text; v int; bs text; begin
  -- berkas: awalan diganti; bila hasilnya bentrok dengan versi lain di job yang sama, nomor versinya dinaikkan
  for f in select * from survey_files where std_name ~ '^([01]\.[0-3]|I\.[1-4])_' order by uploaded_at, id loop
    b := case when f.std_name like 'I.%' then '00.' || substr(f.std_name, 3) else kode_folder(f.stage::text, f.peran, f.format, f.file_name, f.metadata) || substr(f.std_name, 4) end; bs := regexp_replace(b, '_v\d+(\.[^.]*)?$', '');
    if b ~ '_v\d+(\.[^.]*)?$' and exists (select 1 from survey_files z where z.assignment_id = f.assignment_id and z.id <> f.id and regexp_replace(z.std_name, '\.[^.]*$', '') = regexp_replace(b, '\.[^.]*$', '')) then
      ek := coalesce(substring(b from '\.[A-Za-z0-9]{1,8}$'), ''); select max(substring(substr(std_name, length(bs) + 1) from '^_v(\d+)')::int) into v from survey_files where assignment_id = f.assignment_id and left(std_name, length(bs) + 2) = bs || '_v'; b := bs || '_v' || lpad((v + 1)::text, 2, '0') || ek; end if;
    insert into nama_berkas_lama (sumber, id, nama_lama, nama_baru) values ('berkas', f.id, f.std_name, b) on conflict do nothing; update survey_files set std_name = b where id = f.id; end loop; end $$;
insert into nama_berkas_lama (sumber, id, urut, nama_lama, nama_baru) select 'foto_kiriman', h.id, x.i, x.n, '05_' || substr(x.n, 5) from data_handovers h, unnest(h.photo_names) with ordinality x(n, i) where x.n like '0.3\_%' on conflict do nothing;
update data_handovers h set photo_names = array(select case when x like '0.3\_%' then '05_' || substr(x, 5) else x end from unnest(h.photo_names) with ordinality u(x, i) order by i) where exists (select 1 from unnest(h.photo_names) x where x like '0.3\_%');
insert into nama_berkas_lama (sumber, id, nama_lama, nama_baru) select 'foto_laporan', id, std_name, '05_' || substr(std_name, 5) from field_photos where std_name like '0.3\_%' on conflict do nothing; update field_photos set std_name = '05_' || substr(std_name, 5) where std_name like '0.3\_%';
insert into nama_berkas_lama (sumber, id, nama_lama, nama_baru) select 'data_lama', id, nama, coalesce(kode_kategori(kategori), '04.2') || substr(nama, 4) from data_lama_berkas where nama ~ '^[01]\.[0-3]_' on conflict do nothing; update data_lama_berkas set nama = coalesce(kode_kategori(kategori), '04.2') || substr(nama, 4) where nama ~ '^[01]\.[0-3]_';
update arsip_job set blok = blok;   -- hitungan per folder disegarkan
select catat_migrasi(92, '92_v3250.sql', null, 'Awalan nama berkas mengikuti nomor folder Repository');
notify pgrst, 'reload schema';
commit;
