-- =====================================================================
-- LGIP v1.2.0 — jalankan setelah 31_v110.sql. Aman dijalankan ulang.
--   1. Job dinamai dari tiga pilihan: Klasifikasi (6), Type job (2), Object pekerjaan (8). Semua bisa ditambah ("Muat baru").
--      Aturan lama per jenis job (langkah olah, QA/QC, toleransi, syarat kiriman) tetap dipakai; dipilih otomatis dari Object dan Type.
--   2. Job Studio = kelanjutan job lapangan yang sama: kode, klasifikasi, type dan object mengikuti job lapangannya.
--   3. Nama berkas: 0.x kiriman PIC, 1.x hasil olah Data Processing. Repository disusun menurut klasifikasi.
-- =====================================================================
create or replace function ganti_fungsi(f text, dari text[], ke text[]) returns void language plpgsql as $$ declare s text; i int; begin
  select pg_get_functiondef(oid) into s from pg_proc where proname = f and pronamespace = 'public'::regnamespace; s := regexp_replace(s, '\n[ \t]+', E'\n', 'g');   -- inden tiap baris diabaikan
  for i in 1..array_length(dari, 1) loop dari[i] := regexp_replace(dari[i], '\n[ \t]+', E'\n', 'g'); ke[i] := regexp_replace(ke[i], '\n[ \t]+', E'\n', 'g'); if position(ke[i] in s) > 0 then continue; end if; if position(dari[i] in s) = 0 then raise exception 'Fungsi % berbeda dari versi yang diharapkan (bagian %).', f, i; end if; s := replace(s, dari[i], ke[i]); end loop; execute s; end $$;
create or replace function ganti_view(v text, dari text[], ke text[]) returns void language plpgsql as $$ declare s text; i int; o text[]; begin
  s := regexp_replace(pg_get_viewdef(v::regclass, true), '\s+', ' ', 'g'); select reloptions into o from pg_class where oid = v::regclass;
  for i in 1..array_length(dari, 1) loop if position(ke[i] in s) > 0 then continue; end if; if position(dari[i] in s) = 0 then raise exception 'Tampilan % berbeda dari versi yang diharapkan (bagian %).', v, i; end if; s := replace(s, dari[i], ke[i]); end loop;
  execute 'create or replace view ' || quote_ident(v) || case when o is null then '' else ' with (' || array_to_string(o, ', ') || ')' end || ' as ' || s; end $$;

-- ---------- 1. pilihan Klasifikasi, Type, Object ----------
create table if not exists ref_job_opsi (id uuid primary key default gen_random_uuid(), grup text not null check (grup in ('klasifikasi','type','object')), kode text not null check (kode ~ '^[A-Z0-9]{2,4}$'), nama text not null check (length(trim(nama)) between 2 and 60),
  sort int not null default 50, active boolean not null default true, sifat text check (sifat in ('ukur','stakeout')), aturan_ukur text references ref_job_type(key), aturan_stakeout text references ref_job_type(key), ket text, dibuat_oleh uuid default auth.uid(), created_at timestamptz not null default now(), unique (grup, kode));
create unique index if not exists ref_job_opsi_nama on ref_job_opsi (grup, lower(nama));
insert into ref_job_opsi (grup, kode, nama, sort, sifat, aturan_ukur, aturan_stakeout) values
  ('klasifikasi','LAQ','Land Acquisition / Landbank',1,null,null,null), ('klasifikasi','TOP','Topographic Survey',2,null,null,null), ('klasifikasi','MPS','Masterplanning Support',3,null,null,null),
  ('klasifikasi','ENG','Engineering & Infrastructure',4,null,null,null), ('klasifikasi','CON','Construction Monitoring',5,null,null,null), ('klasifikasi','SDB','Survey Database',6,null,null,null),
  ('type','SM','Survey Measurement',1,'ukur',null,null), ('type','SO','Stakeout Measurement',2,'stakeout',null,null),
  ('object','LBD','Land Boundary',1,null,'batas','stake_out'), ('object','SBP','Siteplan / Sellable Boundary Plan',2,null,'verifikasi','stake_out'), ('object','MC0','MC(0)',3,null,'topografi','stake_out'), ('object','MCO','MC (Opname)',4,null,'volume','stake_out'),
  ('object','ASB','As Built',5,null,'as_built','stake_out'), ('object','BWP','Bouwplank',6,null,'bouwplank','bouwplank'), ('object','UTL','Utilitas',7,null,'utilitas','stake_out'), ('object','IRD','Internal Road',8,null,'topografi','stake_out') on conflict do nothing;
alter table ref_job_opsi enable row level security;
drop policy if exists ref_job_opsi_read on ref_job_opsi; create policy ref_job_opsi_read on ref_job_opsi for select to authenticated using ((select my_role()) is not null);
drop policy if exists ref_job_opsi_write on ref_job_opsi; create policy ref_job_opsi_write on ref_job_opsi for all to authenticated using ((select is_section_head())) with check (is_section_head());
revoke all on ref_job_opsi from anon; grant select, insert, update, delete on ref_job_opsi to authenticated;
do $$ begin if not exists (select 1 from pg_trigger where tgrelid = 'ref_job_opsi'::regclass and tgname = 'trg_audit') then create trigger trg_audit after insert or update or delete on ref_job_opsi for each row execute function audit_trigger(); end if; end $$;

alter table assignments add column if not exists klas text, add column if not exists tipe text, add column if not exists objek text, add column if not exists bagian text;

create or replace function opsi_nama(g text, k text) returns text language sql stable security definer set search_path = public as $$ select nama from ref_job_opsi where grup = g and kode = k $$;

-- "Muat baru": nama yang sudah ada dipakai lagi, kode boleh ditentukan sendiri atau dibuat dari namanya
create or replace function opsi_baru(p_grup text, p_nama text, p_kode text default null, p_sifat text default null) returns text language plpgsql security definer set search_path = public as $$
declare n text := regexp_replace(trim(coalesce(p_nama, '')), '\s+', ' ', 'g'); k text; b text; w text[]; i int := 1; begin
  if not (is_section_head() or setting_on('usulan_job') and my_role() in ('surveyor','data_processor')) then raise exception 'Pilihan baru ditambahkan oleh Section Head.'; end if;
  if p_grup not in ('klasifikasi','type','object') then raise exception 'Kelompok pilihan tidak dikenal.'; end if; if length(n) < 2 then raise exception 'Isi nama pilihan baru.'; end if;
  select kode into k from ref_job_opsi where grup = p_grup and lower(nama) = lower(n); if k is not null then update ref_job_opsi set active = true where grup = p_grup and kode = k and not active; return k; end if;
  k := upper(regexp_replace(coalesce(p_kode, ''), '[^A-Za-z0-9]', '', 'g'));
  if k <> '' then if k !~ '^[A-Z0-9]{2,4}$' then raise exception 'Kode singkat 2 sampai 4 huruf atau angka.'; end if; if exists (select 1 from ref_job_opsi where grup = p_grup and kode = k) then raise exception 'Kode % sudah dipakai %.', k, opsi_nama(p_grup, k); end if;
  else w := regexp_split_to_array(trim(regexp_replace(upper(n), '[^A-Z0-9]+', ' ', 'g')), ' '); b := case when cardinality(w) >= 3 then left(w[1],1)||left(w[2],1)||left(w[3],1) when cardinality(w) = 2 then left(w[1],2)||left(w[2],1) else left(w[1],3) end; if length(b) < 2 then b := rpad(b, 3, 'X'); end if; k := b;
    while exists (select 1 from ref_job_opsi where grup = p_grup and kode = k) loop i := i + 1; k := left(b, 3) || i; if i > 9 then k := 'X' || lpad(((select count(*) from ref_job_opsi))::text, 3, '0'); exit; end if; end loop; end if;
  insert into ref_job_opsi (grup, kode, nama, sort, sifat, aturan_ukur, aturan_stakeout) values (p_grup, k, n, 60, case when p_grup = 'type' then case when p_sifat = 'stakeout' then 'stakeout' else 'ukur' end end, case when p_grup = 'object' then 'topografi' end, case when p_grup = 'object' then 'stake_out' end); return k; end $$;

-- mengisi nama, aturan olah dan kode job. Isian aplikasi versi lama (jenis job saja) dipadankan ke pilihan baru
create or replace function job_opsi() returns trigger language plpgsql security definer set search_path = public as $$
declare o ref_job_opsi%rowtype; t ref_job_opsi%rowtype; begin
  new.bagian := nullif(regexp_replace(trim(coalesce(new.bagian, '')), '\s+', ' ', 'g'), '');
  if new.objek is null then
    new.tipe := coalesce(new.tipe, case when new.job_type in ('stake_out','bouwplank') then 'SO' else 'SM' end);
    new.klas := coalesce(new.klas, case when new.job_type = 'batas' then 'LAQ' when new.job_type in ('stake_out','bouwplank','as_built','volume') then 'CON' when new.job_type = 'utilitas' then 'ENG' when new.job_type in ('verifikasi','drafting','peta_layout','analisis') then 'MPS' when new.job_type in ('reduksi_data','olah_data','laporan','update_database','studio_lainnya') then 'SDB' else 'TOP' end);
    return new; end if;
  if tg_op = 'UPDATE' and (new.klas, new.tipe, new.objek, new.bagian, new.category) is not distinct from (old.klas, old.tipe, old.objek, old.bagian, old.category) then new.job_type := old.job_type; new.object_name := old.object_name; return new; end if;
  select * into o from ref_job_opsi where grup = 'object' and kode = new.objek; if not found then raise exception 'Object pekerjaan tidak dikenal.'; end if;
  select * into t from ref_job_opsi where grup = 'type' and kode = new.tipe; if not found then raise exception 'Pilih type job.'; end if;
  if not exists (select 1 from ref_job_opsi where grup = 'klasifikasi' and kode = new.klas) then raise exception 'Pilih klasifikasi job.'; end if;
  new.object_name := concat_ws(' ', o.nama, new.bagian);
  new.job_type := case when new.category = 'studio' then case when studio_job_type(new.job_type) then new.job_type else 'olah_data' end when t.sifat = 'stakeout' then coalesce(o.aturan_stakeout, 'stake_out') else coalesce(o.aturan_ukur, 'topografi') end;
  return new; end $$;
drop trigger if exists trg_0_job_opsi on assignments;
create trigger trg_0_job_opsi before insert or update of klas, tipe, objek, bagian, job_type, object_name, category on assignments for each row execute function job_opsi();
drop trigger if exists trg_zz_job_standard on assignments; create trigger trg_zz_job_standard before insert or update of job_type, location_id, location_text, object_name, project_id, job_code, work_date, klas, tipe, objek, bagian on assignments for each row execute function job_standard();
drop trigger if exists trg_job_category on assignments; create trigger trg_job_category before insert or update of category, assigned_to, team_member_ids, job_type, tipe, objek on assignments for each row execute function job_category_check();
drop trigger if exists trg_zy_job_sow on assignments; create trigger trg_zy_job_sow before insert or update of job_type, assigned_to, tipe, objek on assignments for each row execute function job_sow_guard();
select ganti_fungsi('job_standard', array[$a$concat_ws(' · ', split_part(coalesce(t.name, 'Job'), ' / ', 1), v_loc, new.object_name)$a$, $a$(new.project_id, new.location_id, new.job_type, new.object_name, new.work_date) is distinct from (old.project_id, old.location_id, old.job_type, old.object_name, old.work_date)$a$],
  array[$a$concat_ws(' · ', coalesce(opsi_nama('type', new.tipe), split_part(coalesce(t.name, 'Job'), ' / ', 1)), v_loc, new.object_name)$a$, $a$(new.project_id, new.location_id, new.job_type, new.object_name, new.work_date, new.klas, new.tipe, new.objek) is distinct from (old.project_id, old.location_id, old.job_type, old.object_name, old.work_date, old.klas, old.tipe, old.objek)$a$]);
-- WILAYAH-BLOK-KLASIFIKASI-TYPE-OBJECT-TANGGAL-URUT
select ganti_fungsi('job_make_code', array[$a$coalesce(v_t, case when a.category = 'studio' then 'LLS' else 'LLP' end), job_object_code(a.object_name), v_d$a$], array[$a$coalesce(a.klas, v_t, 'TOP'), coalesce(a.tipe, 'SM'), coalesce(a.objek, job_object_code(a.object_name)), v_d$a$]);
-- aturan SOW tidak menghalangi job yang ditugaskan sendiri oleh Section Head; usulan dari tim tetap mengikuti SOW
select ganti_fungsi('job_sow_guard', array[$a$or auth.uid() is null or$a$], array[$a$or auth.uid() is null or is_section_head() or$a$]);
select ganti_fungsi('job_room', array[$a$'type_name', t.name,$a$], array[$a$'type_name', coalesce(nullif(concat_ws(' · ', opsi_nama('klasifikasi', a.klas), opsi_nama('type', a.tipe)), ''), t.name), 'opsi', jsonb_build_object('klas', a.klas, 'tipe', a.tipe, 'objek', a.objek, 'bagian', a.bagian),$a$]);
select ganti_fungsi('job_rooms', array[$a$'type_name', t.name,$a$], array[$a$'type_name', coalesce(nullif(concat_ws(' · ', opsi_nama('klasifikasi', a.klas), opsi_nama('type', a.tipe)), ''), t.name),$a$]);
-- job lama yang belum ditutup mendapat klasifikasi dan type; kodenya tidak berubah
update assignments set job_type = job_type where klas is null;

drop function if exists propose_job(uuid, uuid, text, text, text, date, date, uuid[], int, uuid, text, text, text);
create or replace function propose_job(p_id uuid, p_project uuid, p_title text, p_description text default null, p_job_type text default null, p_work_date date default null, p_due_date date default null, p_team uuid[] default '{}', p_target_points int default null, p_work_order uuid default null, p_reason text default null, p_location text default null, p_object text default null, p_opsi jsonb default null)
returns uuid language plpgsql security definer set search_path = public as $function$
declare v_wd date := coalesce(p_work_date, region_today(my_region())); v_days int; v_due date := p_due_date; v_obj text := coalesce(nullif(trim(p_object), ''), opsi_nama('object', p_opsi->>'objek')); begin
  if my_role() not in ('surveyor','asisten_surveyor','data_processor') then raise exception 'Job usulan dibuat oleh PIC Surveyor / Asisten atau Data Processing. Section Head membuat job langsung.'; end if;
  if my_role() = 'data_processor' and p_job_type is not null and not studio_job_type(p_job_type) then raise exception 'Data Processing mengusulkan job studio (olah data, gambar, laporan, pemutakhiran database).'; end if;
  if exists (select 1 from assignments where id = p_id) then return p_id; end if;   -- kiriman ulang dari HP
  if not setting_on('usulan_job') then raise exception 'Job diterbitkan oleh Section Head. Hubungi Section Head untuk pekerjaan baru.'; end if;
  if not can_see_project(p_project) and not on_project_team(p_project) then raise exception 'Proyek di luar regional Anda.'; end if;
  if v_obj is null and coalesce(trim(p_title), '') = '' then raise exception 'Objek / judul job wajib diisi.'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Alasan / dasar pekerjaan wajib diisi (mis. permintaan lisan dari siapa).'; end if;
  if p_work_order is not null and not exists (select 1 from work_orders where id = p_work_order and status in ('baru','diproses')) then raise exception 'Work Order tidak aktif.'; end if;
  select default_days into v_days from ref_job_type where key = p_job_type; if v_due is null or (v_obj is null and v_due <= v_wd) then v_due := v_wd + coalesce(v_days, 1); end if;
  insert into assignments (id, client_id, project_id, title, description, job_type, assigned_to, team_member_ids, assigned_by, work_date, due_date, target_points, work_order_id, origin, job_approval, proposal_note, status, accepted_at, accepted_by, location_text, object_name, klas, tipe, objek, bagian)
  values (p_id, p_id, p_project, coalesce(nullif(trim(p_title), ''), v_obj), p_description, p_job_type, auth.uid(), array(select distinct x from unnest(coalesce(p_team, '{}')) x where x <> auth.uid()), auth.uid(), v_wd, greatest(v_due, v_wd), p_target_points, p_work_order, 'surveyor', 'pending', trim(p_reason), 'planned', now(), auth.uid(), nullif(trim(p_location), ''), v_obj, p_opsi->>'klas', p_opsi->>'tipe', p_opsi->>'objek', p_opsi->>'bagian');
  return p_id; end $function$;

-- papan job menampilkan pilihan baru, bukan jenis job lama
do $$ begin if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'v_job_board' and column_name = 'opsi') then perform ganti_view('v_job_board', array[
  $a$t.name AS type_name$a$, $a$'pic_hold'::text])) AS terlambat FROM s$a$],
  array[$a$COALESCE(concat_ws(' · '::text, opsi_nama('klasifikasi'::text, a.klas), opsi_nama('type'::text, a.tipe)), t.name) AS type_name$a$,
  $a$'pic_hold'::text])) AS terlambat, (SELECT jsonb_build_object('klas', z.klas, 'tipe', z.tipe, 'objek', z.objek, 'bagian', z.bagian) FROM assignments z WHERE z.id = s.id) AS opsi FROM s$a$]); end if; end $$;

-- ---------- 2. nama berkas ----------
create or replace function kode_gambar(p text) returns text language sql immutable set search_path = public as $$ select case lower(trim(coalesce(p, ''))) when 'topography' then 'TOPO' when 'peta situasi' then 'SITUASI' when 'cross section' then 'CS' when 'long section' then 'LS' when 'opname volume' then 'VOLUME' when 'as built drawing' then 'ASBUILT' when '' then '' when 'lainnya' then '' else left(upper(regexp_replace(p, '[^A-Za-z0-9]', '', 'g')), 10) end $$;
create or replace function file_std_name() returns trigger language plpgsql security definer set search_path = public as $$
declare v_code text; v_n int; v_base text; v_ext text; k text := new.metadata->>'kategori'; pr text := new.metadata->>'product'; begin
  if tg_op = 'INSERT' then new.std_name := null; end if;
  if new.assignment_id is null and new.parent_file_id is not null then new.assignment_id := (select assignment_id from survey_files where id = new.parent_file_id); end if;
  select job_code into v_code from assignments where id = new.assignment_id; if v_code is null then return new; end if;
  v_ext := coalesce(lower(substring(new.file_name from '\.[A-Za-z0-9]{1,8}$')), ''); perform pg_advisory_xact_lock(hashtext(v_code));
  if new.stage = 'raw' and pr is null then k := case bagian_berkas(new.peran, new.format, new.file_name) when 'gambar' then '0.1' when 'berita_acara' then '0.2' when 'foto' then '0.3' else '0.0' end;
  else k := case k when 'raw' then '0.0' when 'berita_acara' then '0.2' when 'dokumentasi' then '0.3' when 'data' then '1.0' when 'gambar' then '1.1' when 'laporan' then '1.2' else left(folder_berkas(new.stage::text, new.peran, new.format, new.file_name, pr), 3) end; end if;
  if k like '0.%' then   -- kriteria lapangan: nomor urut -02, -03
    v_base := k || '_' || v_code || case when new.peran = 'rencana' then '_RENCANA' else '' end; if nomor_nama(v_base, new.std_name) > 0 then return new; end if;
    new.std_name := rangkai_nama(v_base, nomor_akhir(new.assignment_id, v_base, new.id) + 1, new.file_name); return new; end if;
  -- hasil studio: versi _v01, _v02; gambar memuat jenisnya, produk server memuat nama produknya
  v_base := concat_ws('_', k, v_code, nullif(case when k = '1.1' then coalesce(nullif(kode_gambar(new.metadata->>'jenis'), ''), upper(regexp_replace(pr, '[^A-Za-z0-9]', '', 'g'))) when pr is not null and pr <> 'laporan' then upper(regexp_replace(pr, '[^A-Za-z0-9]', '', 'g')) end, ''));
  if new.std_name is not null and left(new.std_name, length(v_base) + 2) = v_base || '_v' then return new; end if;
  select coalesce(max(substring(substr(std_name, length(v_base) + 1) from '^_v(\d+)')::int), 0) + 1 into v_n from survey_files where assignment_id = new.assignment_id and id <> new.id and left(std_name, length(v_base) + 2) = v_base || '_v';
  new.std_name := v_base || '_v' || lpad(v_n::text, 2, '0') || v_ext; return new; end $$;

-- ---------- 3. Repository menurut klasifikasi ----------
alter table arsip_job add column if not exists tipe text, add column if not exists objek text;
select ganti_fungsi('arsip_susun', array[$a$ar, bl, th::text, a.job_code)$a$, $a$(select name from ref_job_type where key = a.job_type), a.category,$a$, $a$tahap, disetujui, selesai_at)
values$a$, $a$, auth.uid())), now())
on conflict (assignment_id) do update set$a$],
array[$a$ar, bl, coalesce(opsi_nama('klasifikasi', a.klas), 'Lainnya'), th::text, a.job_code)$a$, $a$coalesce(opsi_nama('klasifikasi', a.klas), (select name from ref_job_type where key = a.job_type)), a.category,$a$, $a$tahap, disetujui, selesai_at, tipe, objek)
values$a$, $a$, auth.uid())), now(), opsi_nama('type', a.tipe), coalesce(opsi_nama('object', a.objek), a.object_name))
on conflict (assignment_id) do update set tipe = excluded.tipe, objek = excluded.objek, klasifikasi = excluded.klasifikasi,$a$]);
select ganti_fungsi('rekap_data', array[$a$a.title as judul, a.category as kategori,$a$], array[$a$a.title as judul, opsi_nama('klasifikasi', a.klas) as klas, opsi_nama('type', a.tipe) as tipe, coalesce(opsi_nama('object', a.objek), a.object_name) as objek, a.category as kategori,$a$]);

-- ---------- 4. Command Center: job yang ditahan tetap tampil, dengan keadaan pengukurannya ----------
select ganti_fungsi('job_aktif', array[$a$a.category as kategori, rg.code$a$, $a$and not a.on_hold and a.id in$a$], array[$a$a.category as kategori, a.on_hold as tahan, a.hold_reason as alasan, a.accepted_at is not null as terima, opsi_nama('klasifikasi', a.klas) as klas, opsi_nama('type', a.tipe) as tipe, coalesce(opsi_nama('object', a.objek), a.object_name) as objek, a.kerja->'lapangan' as lap, exists (select 1 from data_handovers h where h.assignment_id = a.id and h.status = 'dikirim') as dikirim, exists (select 1 from data_handovers h where h.assignment_id = a.id and h.status = 'dikembalikan' and not exists (select 1 from data_handovers g where g.assignment_id = a.id and g.sent_at > h.sent_at)) as kembali, (a.kerja #>> '{setuju,at}' is not null or exists (select 1 from data_handovers h where h.assignment_id = a.id and h.status in ('diterima','dilaporkan','selesai'))) as diterima, a.due_date < region_today(p.region_id) as telat, rg.code$a$, $a$and a.on_hold is not null and a.id in$a$]);

do $$ declare f text; begin
  foreach f in array array['job_opsi()','file_std_name()','job_standard()'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['opsi_nama(text,text)','opsi_baru(text,text,text,text)','kode_gambar(text)','propose_job(uuid,uuid,text,text,text,date,date,uuid[],int,uuid,text,text,text,jsonb)'] loop execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop; end $$;
drop function ganti_fungsi(text, text[], text[]); drop function ganti_view(text, text[], text[]);
insert into app_setting (key, value) values ('versi', '"1.2.0"') on conflict (key) do update set value = excluded.value, updated_at = now();
notify pgrst, 'reload schema';
