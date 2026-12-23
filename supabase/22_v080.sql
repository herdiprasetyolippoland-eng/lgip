-- =====================================================================
-- LGIP v0.8.0 — kirim data bertahap (RAW, gambar, berita acara, foto), progres satu rumus, notifikasi hasil QA/QC
-- Jalankan setelah 21_v062.sql. Aman dijalankan ulang.
-- =====================================================================
insert into app_setting (key, value) values ('bagian_mulai', to_jsonb(now()::text)) on conflict do nothing;   -- job lama: hanya data RAW yang wajib

-- 1. syarat kiriman per klasifikasi job (bisa diubah Section Head di Portal, Database, Referensi)
create table if not exists ref_job_bagian (job_type text not null references ref_job_type(key) on delete cascade, bagian text not null check (bagian in ('raw','gambar','berita_acara','foto')),
  syarat text not null default 'opsional' check (syarat in ('wajib','opsional','tidak')), ket text, primary key (job_type, bagian));
insert into ref_job_bagian (job_type, bagian, syarat, ket) select t, b, s, k from (values
 ('topografi','raw','wajib','Titik ukur PNEZD dan BM yang diikat'), ('topografi','gambar','wajib','Civil 3D terrain (DWG) atau LandXML, lengkap peta situasi'), ('topografi','berita_acara','opsional','Bila diukur bersama pihak lain'), ('topografi','foto','wajib','BM, alat berdiri, kondisi lahan'),
 ('bm_kontrol','raw','wajib','Data statik atau RTK'), ('bm_kontrol','gambar','tidak',null), ('bm_kontrol','berita_acara','opsional','Deskripsi BM'), ('bm_kontrol','foto','wajib','Foto BM dekat dan jauh'),
 ('drone','raw','wajib','Folder foto (ZIP) dan GCP CSV'), ('drone','gambar','opsional','Orthophoto atau DTM bila sudah diolah'), ('drone','berita_acara','tidak',null), ('drone','foto','opsional','Titik GCP dan lokasi terbang'),
 ('utilitas','raw','wajib','Titik ukur berkode'), ('utilitas','gambar','opsional','DWG jaringan'), ('utilitas','berita_acara','tidak',null), ('utilitas','foto','wajib','Foto tiap aset'),
 ('reduksi_data','raw','wajib','Hasil rapikan'), ('reduksi_data','gambar','opsional','DWG hasil rapikan'), ('reduksi_data','berita_acara','tidak',null), ('reduksi_data','foto','tidak',null),
 ('batas','raw','wajib','Titik patok'), ('batas','gambar','opsional','DWG atau KML batas'), ('batas','berita_acara','wajib','Validasi Landbank bersama LAC'), ('batas','foto','wajib','Foto tiap patok'),
 ('verifikasi','raw','wajib','Titik cek'), ('verifikasi','gambar','opsional','DWG acuan bertanda'), ('verifikasi','berita_acara','wajib','Berita acara verifikasi'), ('verifikasi','foto','opsional','Kondisi titik cek'),
 ('stake_out','raw','wajib','Hasil stake out dan titik rencana'), ('stake_out','gambar','opsional','Denah titik'), ('stake_out','berita_acara','wajib','Berita acara stake out'), ('stake_out','foto','wajib','Patok terpasang'),
 ('bouwplank','raw','wajib','Titik dan elevasi bouwplank'), ('bouwplank','gambar','opsional','Denah unit'), ('bouwplank','berita_acara','wajib','Berita acara bouwplank unit'), ('bouwplank','foto','wajib','Bouwplank tiap unit'),
 ('as_built','raw','wajib','Titik as-built'), ('as_built','gambar','wajib','Gambar as-built (DWG)'), ('as_built','berita_acara','opsional','Bila diukur bersama kontraktor'), ('as_built','foto','wajib','Kondisi terbangun'),
 ('volume','raw','wajib','Titik permukaan terukur'), ('volume','gambar','opsional','Surface EG/FG (LandXML)'), ('volume','berita_acara','wajib','Joint Opname Grading'), ('volume','foto','wajib','Kondisi galian atau timbunan'),
 ('lainnya','raw','opsional',null), ('lainnya','gambar','opsional',null), ('lainnya','berita_acara','opsional',null), ('lainnya','foto','opsional',null)) v(t, b, s, k)
 where exists (select 1 from ref_job_type where key = v.t) on conflict do nothing;
create table if not exists job_bagian_cek (id uuid primary key default gen_random_uuid(), assignment_id uuid not null references assignments(id) on delete cascade, bagian text not null check (bagian in ('raw','gambar','berita_acara','foto')),
  hasil text not null check (hasil in ('sesuai','perbaiki')), note text, by_user uuid not null default auth.uid() references profiles(id), at timestamptz not null default clock_timestamp());
create index if not exists job_bagian_cek_idx on job_bagian_cek (assignment_id, bagian, at desc);
alter table ref_job_bagian enable row level security; alter table job_bagian_cek enable row level security;
revoke all on ref_job_bagian, job_bagian_cek from anon; grant select, insert, update on ref_job_bagian to authenticated; revoke insert, update, delete on job_bagian_cek from authenticated; grant select on job_bagian_cek to authenticated;
drop policy if exists rjb_read on ref_job_bagian; create policy rjb_read on ref_job_bagian for select to authenticated using (my_role() is not null);
drop policy if exists rjb_write on ref_job_bagian; create policy rjb_write on ref_job_bagian for all to authenticated using (is_section_head()) with check (is_section_head());
drop policy if exists jbc_read on job_bagian_cek; create policy jbc_read on job_bagian_cek for select to authenticated using (my_role() is not null and can_see_assignment(assignment_id));

-- 2. bagian tiap berkas
alter table survey_files drop constraint if exists survey_files_peran_ck; alter table survey_files add constraint survey_files_peran_ck check (peran in ('ukur','rencana','gambar','berita_acara'));
alter table survey_files drop constraint if exists survey_files_format_check; alter table survey_files add constraint survey_files_format_check check (format in ('CSV','XLS','XLSX','TXT','PNT','SHP','GEOJSON','GPKG','GEOTIFF','LAS','LAZ','DXF','DWG','LANDXML','KML','KMZ','PDF','DOC','DOCX','ZIP','PNG','JSON','LAINNYA'));
create or replace function bagian_berkas(p_peran text, p_format text, p_name text) returns text language sql immutable set search_path = public as $$
  select case when p_peran in ('gambar','berita_acara') then p_peran when p_peran = 'rencana' then 'raw' when is_doc_file(p_name) then 'foto' when p_format in ('DWG','DXF','LANDXML') then 'gambar' when p_format in ('PDF','DOC','DOCX') then 'berita_acara' else 'raw' end $$;
create or replace function job_has_data(p_assignment uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from survey_files f join data_handovers h on h.id = f.handover_id join assignments a on a.id = h.assignment_id
    where h.assignment_id = p_assignment and h.status <> 'dikembalikan' and f.stage = 'raw' and (bagian_berkas(f.peran, f.format, f.file_name) = 'raw' or a.job_type = 'reduksi_data' and not is_doc_file(f.file_name))) $$;

-- 3. status tiap bagian: belum → dikirim → diterima → lolos / bersyarat / gagal / perbaiki
create or replace function job_bagian(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare a assignments%rowtype; r record; o jsonb := '[]'; n int; tunggu int; st text; nt text; tgl timestamptz; c job_bagian_cek%rowtype; qg int; qo int; qc int; q0 int; baru boolean; w boolean; h data_handovers%rowtype; begin
  if not can_see_assignment(p) then return null; end if; select * into a from assignments where id = p; if a.category <> 'lapangan' then return o; end if;
  baru := a.created_at >= coalesce((select (value #>> '{}')::timestamptz from app_setting where key = 'bagian_mulai'), now());
  for r in select b.k, coalesce(x.syarat, 'opsional') as syarat, x.ket from (values ('raw',1),('gambar',2),('berita_acara',3),('foto',4)) b(k, i) left join ref_job_bagian x on x.job_type = a.job_type and x.bagian = b.k order by b.i loop
    select count(*), count(*) filter (where y.status = 'dikirim'), max(f.uploaded_at) into n, tunggu, tgl from survey_files f left join data_handovers y on y.id = f.handover_id
      where f.assignment_id = p and f.stage = 'raw' and not (f.metadata ? 'product') and y.status is distinct from 'dikembalikan' and bagian_berkas(f.peran, f.format, f.file_name) = r.k;
    if r.k = 'foto' then n := n + coalesce((select sum(cardinality(photo_paths)) from data_handovers where assignment_id = p and status <> 'dikembalikan'), 0) + (select count(*) from field_photos z join field_reports q on q.id = z.report_id where q.assignment_id = p);
      tunggu := tunggu + (select count(*) from data_handovers where assignment_id = p and status = 'dikirim' and cardinality(photo_paths) > 0); tgl := greatest(tgl, (select max(sent_at) from data_handovers where assignment_id = p and status <> 'dikembalikan' and cardinality(photo_paths) > 0)); end if;
    if r.syarat = 'tidak' and n = 0 then continue; end if;
    st := 'belum'; nt := null; c := null; h := null; select * into c from job_bagian_cek where assignment_id = p and bagian = r.k order by at desc limit 1;
    if n = 0 then select y.* into h from data_handovers y where y.assignment_id = p and y.status = 'dikembalikan' and (exists (select 1 from survey_files f where f.handover_id = y.id and bagian_berkas(f.peran, f.format, f.file_name) = r.k) or r.k = 'foto' and cardinality(y.photo_paths) > 0) order by y.returned_at desc limit 1;
      if h.id is not null then st := 'perbaiki'; nt := h.returned_note; end if;
    elsif tunggu > 0 then st := 'dikirim';
    elsif c.id is not null and c.at >= coalesce(tgl, '-infinity') then st := case c.hasil when 'sesuai' then 'lolos' else 'perbaiki' end; nt := c.note;
    else st := 'diterima'; end if;
    if r.k = 'raw' and st in ('diterima','lolos') then
      select count(*) filter (where not qa_ok(x.id) and file_qa(x.id) = 'fail'), count(*) filter (where qa_ok(x.id)), count(*) filter (where qa_ok(x.id) and file_qa(x.id) = 'conditional'), count(*) into qg, qo, qc, q0 from job_point_files(p) x;
      if qg > 0 then st := 'gagal'; elsif qo > 0 and qo = q0 then st := case when qc > 0 then 'bersyarat' else 'lolos' end; end if; end if;
    if a.status = 'approved' and n > 0 then st := case when st in ('bersyarat') then st else 'lolos' end; end if;
    w := r.syarat = 'wajib' and (baru or r.k = 'raw');
    o := o || jsonb_build_object('k', r.k, 'wajib', w, 'st', st, 'n', n, 'ket', r.ket, 'note', nt, 'at', tgl); end loop;
  return o; end $$;
create or replace function job_kurang(p uuid) returns text[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(case x->>'k' when 'raw' then 'Data ukur (RAW)' when 'gambar' then 'Gambar' when 'berita_acara' then 'Berita acara' else 'Foto lapangan' end), '{}') from jsonb_array_elements(coalesce(job_bagian(p), '[]')) x where (x->>'wajib')::boolean and x->>'st' in ('belum','perbaiki') $$;
create or replace function bagian_cek(p_job uuid, p_bagian text, p_ok boolean, p_note text default null) returns void language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; nm text := case p_bagian when 'raw' then 'Data ukur' when 'gambar' then 'Gambar' when 'berita_acara' then 'Berita acara' else 'Foto lapangan' end; begin
  select * into a from assignments where id = p_job; if not found or not can_see_assignment(p_job) or not (is_section_head() or has_role('data_processor')) then raise exception 'Pemeriksaan kiriman: wewenang Data Processing di wilayah kerjanya.'; end if;
  if a.status in ('approved','cancelled') then raise exception 'Job sudah ditutup.'; end if;
  if not exists (select 1 from jsonb_array_elements(job_bagian(p_job)) x where x->>'k' = p_bagian and (x->>'n')::int > 0) then raise exception '% belum dikirim.', nm; end if;
  if not p_ok and length(trim(coalesce(p_note, ''))) < 5 then raise exception 'Tulis apa yang harus diperbaiki.'; end if;
  insert into job_bagian_cek (assignment_id, bagian, hasil, note, by_user) values (p_job, p_bagian, case when p_ok then 'sesuai' else 'perbaiki' end, nullif(trim(p_note), ''), auth.uid());
  if not p_ok then perform notify_users(array[a.assigned_to], 'data_kembali', nm || ' perlu diperbaiki ' || a.job_code, trim(p_note), a.id); end if; end $$;

-- 4. fungsi alur yang sudah ada: hanya bagian yang berubah
create or replace function ganti_fungsi(f text, dari text[], ke text[]) returns void language plpgsql as $$ declare s text; i int; begin
  select pg_get_functiondef(oid) into s from pg_proc where proname = f and pronamespace = 'public'::regnamespace;
  for i in 1..array_length(dari, 1) loop if position(ke[i] in s) > 0 then continue; end if; if position(dari[i] in s) = 0 then raise exception 'Fungsi % berbeda dari versi yang diharapkan (bagian %).', f, i; end if; s := replace(s, dari[i], ke[i]); end loop; execute s; end $$;
select ganti_fungsi('job_facts', array[$a$'ada_data', job_has_data(p_assignment),$a$, $a$f.handover_id = h.id and not is_doc_file(f.file_name))$a$, $a$stage = 'raw' and not is_doc_file(file_name)),$a$],
  array[$a$'ada_data', job_has_data(p_assignment) and cardinality(job_kurang(p_assignment)) = 0, 'bagian', job_bagian(p_assignment), 'punya_raw', job_has_data(p_assignment),$a$, $a$f.handover_id = h.id and bagian_berkas(f.peran, f.format, f.file_name) in ('raw','gambar'))$a$, $a$stage = 'raw' and bagian_berkas(peran, format, file_name) = 'raw'),$a$]);
select ganti_fungsi('job_steps', array[$a$where stage = 'raw' and not is_doc_file(file_name)), count$a$, $a$'CSV','TXT','XLS','XLSX','LAS','LAZ')) into n_raw$a$, $a$elsif n_raw > 0 or h_in > 0 then$a$, $a$and file_id is null);$a$, $a$elsif r_st = 'approved' then i := 'Hasil disetujui, tinggal ditutup';$a$],
  array[$a$where stage = 'raw' and (bagian_berkas(peran, format, file_name) = 'raw' or a.job_type = 'reduksi_data' and not is_doc_file(file_name))), count$a$, $a$'CSV','TXT','PNT','XLS','XLSX','LAS','LAZ')) into n_raw$a$, $a$elsif n_raw > 0 or h_in > 0 and not coalesce(t.needs_data, true) then$a$,
    $a$and file_id is null) + (select count(*) from jsonb_array_elements(coalesce(job_bagian(p), '[]')) z where z->>'k' = 'gambar' and z->>'st' = 'lolos');$a$, $a$elsif r_st = 'approved' then i := case when cardinality(job_kurang(p)) > 0 and a.category = 'lapangan' then 'Hasil disetujui. Menunggu PIC: ' || array_to_string(job_kurang(p), ', ') else 'Hasil disetujui, tinggal ditutup' end;$a$]);
select ganti_fungsi('submit_job', array[$a$tulis alasan job tanpa data.'; end if;$a$], array[$a$tulis alasan job tanpa data.'; end if;
    if cardinality(job_kurang(p_assignment)) > 0 and coalesce(trim(p_note), '') = '' then raise exception 'Belum lengkap: %. Kirim dulu, atau tulis alasannya.', array_to_string(job_kurang(p_assignment), ', '); end if;$a$]);
select ganti_fungsi('file_std_name', array[$a$when is_doc_file(new.file_name) then 'DOK' when$a$], array[$a$when new.peran = 'gambar' then 'GAMBAR' when new.peran = 'berita_acara' then 'BA' when is_doc_file(new.file_name) then 'DOK' when$a$]);
drop function ganti_fungsi(text, text[], text[]);

-- 5. progres: satu rumus dari langkah nyata, dipakai Portal, Command Center dan Android
create or replace function job_pct(step text, cat text, f jsonb) returns numeric language sql immutable set search_path = public as $$
  select case when step = 'selesai' then 100 when step = 'sh_selesai' then 95 when step in ('batal','sh_usulan') then 0 when step in ('pic_terima','dp_terima_job') then 5
    when cat = 'studio' then case step when 'dp_kerja' then 30 when 'dp_ajukan' then 80 else 20 end
    when step = 'pic_ajukan' then 90 when step = 'sh_olah' then 80 when step = 'dp_perbaiki' then 70
    when step = 'dp_olah' then case when exists (select 1 from jsonb_array_elements(coalesce(f->'bagian', '[]')) x where x->>'k' = 'raw' and x->>'st' in ('lolos','bersyarat')) then 70 else 55 end
    when step = 'dp_terima' then 45 when f->>'olah_status' = 'approved' and step <> 'pic_ulang' then 85 when step = 'pic_ulang' then 35
    when (f->>'laporan')::int > 0 then 25 + coalesce((select round(15.0 * count(*) filter (where x->>'st' not in ('belum','perbaiki')) / nullif(count(*), 0)) from jsonb_array_elements(coalesce(f->'bagian', '[]')) x where (x->>'wajib')::boolean), 0)
    when f->>'checkin' is not null then 15 else 10 end::numeric $$;
do $$ declare d text := pg_get_viewdef('v_job_board'::regclass); begin if position('job_pct(' in d) = 0 then
  if position('s.stage_pct,' in d) = 0 then raise exception 'v_job_board berbeda dari versi yang diharapkan'; end if;
  execute 'create or replace view v_job_board with (security_invoker = true) as ' || replace(replace(replace(d, 's.stage_pct,', 'job_pct(s.step, s.category, s.f) as stage_pct,'),
    $q$WHEN ((b.f ->> 'ho_diterima'::text) IS NOT NULL) THEN 'dp_olah'::text$q$, $q$WHEN ((b.f ->> 'ho_diterima'::text) IS NOT NULL AND (NOT b.needs_data OR (b.f ->> 'punya_raw'::text)::boolean)) THEN 'dp_olah'::text$q$),
    $q$'Kirim berkas data ukur'$q$, $q$'Kirim atau lengkapi data'$q$); end if;
  d := pg_get_viewdef('v_job_board'::regclass); if position('punya_raw' in d) = 0 or position('lengkapi data' in d) = 0 then raise exception 'Urutan langkah v_job_board belum terpasang'; end if; end $$;

-- 6. hak kirim mengikuti tahap job
create or replace function handover_guard() returns trigger language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; begin
  if auth.uid() is null or is_section_head() or current_setting('lgip.bypass_guard', true) = 'on' then return new; end if; select * into a from assignments where id = new.assignment_id;
  if a.status in ('approved','cancelled') then raise exception 'Job % sudah ditutup, data tidak bisa ditambah. Hubungi Section Head.', a.job_code; end if;
  if a.accepted_at is null then raise exception 'Terima job % dulu sebelum mengirim data.', a.job_code; end if;
  if a.on_hold then raise exception 'Job % sedang ditahan. Lanjutkan job dulu.', a.job_code; end if; return new; end $$;
drop trigger if exists trg_a_handover_guard on data_handovers; create trigger trg_a_handover_guard before insert on data_handovers for each row execute function handover_guard();

-- 7. notifikasi: data diterima, hasil QA/QC, pelepasan, laporan olah, pengajuan selesai
create or replace function handover_notify() returns trigger language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; begin select * into a from assignments where id = new.assignment_id;
  if tg_op = 'INSERT' then perform notify_users(array[new.to_user], 'data_masuk', 'Data masuk ' || a.job_code, a.title, a.id);
  elsif new.status = 'diterima' and old.status = 'dikirim' then perform notify_users(array[new.from_user, a.assigned_to], 'data_diterima', 'Data diterima ' || a.job_code, 'Diterima ' || coalesce((select full_name from profiles where id = new.received_by), 'Data Processing') || ', lanjut QA/QC.', a.id);
  elsif new.status = 'dikembalikan' and old.status <> 'dikembalikan' then perform notify_users(array[new.from_user, a.assigned_to], 'data_kembali', 'Data dikembalikan ' || a.job_code, new.returned_note, a.id); end if; return new; end $$;
create or replace function qaqc_notify() returns trigger language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; f survey_files%rowtype; l qaqc_runs%rowtype; begin
  if new.assignment_id is null then return new; end if; select * into f from survey_files where id = new.file_id; if f.stage = 'raw' or f.peran <> 'ukur' then return new; end if;
  select * into a from assignments where id = new.assignment_id; if a.category <> 'lapangan' then return new; end if;
  select * into l from qaqc_runs where file_id = new.file_id and id <> new.id order by run_at desc limit 1; if l.id is not null and l.result = new.result and l.n_critical = new.n_critical and l.n_warning = new.n_warning then return new; end if;
  perform notify_users(array[a.assigned_to], case when new.result = 'fail' then 'qaqc_gagal' else 'qaqc_ok' end, case new.result when 'pass' then 'Lolos QA/QC ' when 'conditional' then 'Lolos QA/QC bersyarat ' else 'Belum lolos QA/QC ' end || a.job_code,
    format('Skor %s dari %s titik, %s temuan kritis, %s peringatan. %s', replace(new.score::text, '.', ','), new.total_points, new.n_critical, new.n_warning, case when new.result = 'fail' then 'Lihat temuan dan tunggu arahan Data Processing.' else 'Data hasil olah sudah bisa dibuka.' end), a.id); return new; end $$;
drop trigger if exists trg_qaqc_notify on qaqc_runs; create trigger trg_qaqc_notify after update of result, score on qaqc_runs for each row execute function qaqc_notify();
create or replace function qa_lepas_notify() returns trigger language plpgsql security definer set search_path = public as $$ begin
  perform notify_users(array[a.assigned_to, location_processor(a.id)], 'qaqc_ok', 'Data dilepas Section Head ' || a.job_code, new.qa_release_note, a.id) from assignments a where a.id = new.assignment_id; return new; end $$;
drop trigger if exists trg_qa_lepas_notify on survey_files; create trigger trg_qa_lepas_notify after update of qa_release_at on survey_files for each row when (new.qa_release_at is not null and old.qa_release_at is null) execute function qa_lepas_notify();
create or replace function preport_notify() returns trigger language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; begin select * into a from assignments where id = new.assignment_id; if not found then return new; end if;
  if tg_op = 'INSERT' then perform notify_users(array(select id from profiles where role in ('team_leader','admin') and active), 'olah_masuk', 'Laporan olah ' || a.job_code, left(new.summary, 160), a.id);
  elsif new.status = 'approved' and old.status <> 'approved' then perform notify_users(array[new.submitted_by, a.assigned_to], 'olah_ok', 'Hasil olah disetujui ' || a.job_code, 'Laporan dan berkas hasil bisa dibuka di job ini.', a.id);
  elsif new.status = 'returned' and old.status <> 'returned' then perform notify_users(array[new.submitted_by], 'olah_kembali', 'Laporan olah dikembalikan ' || a.job_code, new.review_note, a.id); end if; return new; end $$;
drop trigger if exists trg_preport_notify on processing_reports; create trigger trg_preport_notify after insert or update of status on processing_reports for each row execute function preport_notify();
create or replace function ajukan_notify() returns trigger language plpgsql security definer set search_path = public as $$ begin
  perform notify_users(array(select id from profiles where role in ('team_leader','admin') and active), 'job_ajukan', 'Job diajukan selesai ' || new.job_code, new.title || coalesce(' · ' || new.submit_note, ''), new.id); return new; end $$;
drop trigger if exists trg_ajukan_notify on assignments; create trigger trg_ajukan_notify after update of status on assignments for each row when (new.status = 'submitted' and old.status is distinct from new.status) execute function ajukan_notify();

do $$ declare f text; begin
  foreach f in array array['bagian_berkas(text,text,text)','job_has_data(uuid)','job_bagian(uuid)','job_kurang(uuid)','bagian_cek(uuid,text,boolean,text)','job_pct(text,text,jsonb)'] loop execute 'revoke execute on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop;
  foreach f in array array['handover_guard()','handover_notify()','qaqc_notify()','qa_lepas_notify()','preport_notify()','ajukan_notify()'] loop execute 'revoke execute on function ' || f || ' from public, anon, authenticated'; end loop;
  if exists (select 1 from pg_policies where tablename = 'survey_files' and policyname = 'akun_aktif') then execute 'drop policy if exists akun_aktif on ref_job_bagian'; execute 'create policy akun_aktif on ref_job_bagian as restrictive for all to authenticated using ((select my_role()) is not null)'; execute 'drop policy if exists akun_aktif on job_bagian_cek'; execute 'create policy akun_aktif on job_bagian_cek as restrictive for all to authenticated using ((select my_role()) is not null)'; end if; end $$;
notify pgrst, 'reload schema';
