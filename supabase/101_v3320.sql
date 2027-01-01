-- =====================================================================
-- LINTANG v3.32.0 — sumber dan waktu terbit setiap acuan, dan semua unsur desain dibuka (disetujui Section Head 1 Januari 2027).
--   1. Gambar terbit pada tanggal berbeda dan itu wajar. Tanggal terbit menjadi tanda pengenal versi, ikut di nama berkas, dan tidak dianggap kesalahan.
--   2. acuan_sumber mencatat penerbit, tanggal dan status terbit, revisi, serta siteplan dan topografi yang dipakai gambar itu.
--   3. Unsur gambar Engineering dan siteplan bisa dikirim berversi lewat Desain acuan. Dinding penahan memakai kode DPT seperti di gambar. Aman dijalankan ulang.
-- =====================================================================
begin;
insert into ref_design_element (kode, nama, bidang, perlu_surface, urut, aktif) values ('DPT', 'Dinding penahan tanah', 'engineering', false, 41, true) on conflict (kode) do nothing;
delete from ref_design_element e where e.kode = 'RTW' and not exists (select 1 from engineering_design d where d.unsur = 'RTW');
do $$ begin if exists (select 1 from ref_job_opsi where grup = 'object' and kode = 'RTW') and not exists (select 1 from ref_job_opsi where grup = 'object' and kode = 'DPT') then
  if exists (select 1 from assignments where objek = 'RTW') then update ref_job_opsi set nama = nama || ' (kode lama)', active = false where grup = 'object' and kode = 'RTW';
    insert into ref_job_opsi (grup, kode, nama, sort, active, aturan_ukur, aturan_stakeout) select 'object', 'DPT', 'Dinding penahan tanah', sort, true, aturan_ukur, aturan_stakeout from ref_job_opsi where grup = 'object' and kode = 'RTW';
    insert into ref_job_syarat (objek, sifat, arah, k, nama, wajib, ket, sort, ingat, cara) select 'DPT', sifat, arah, k, nama, wajib, ket, sort, ingat, cara from ref_job_syarat where objek = 'RTW'; insert into ref_ba (objek, sifat, kode, nama, templat) select 'DPT', sifat, kode, nama, templat from ref_ba where objek = 'RTW';
  else update ref_job_opsi set kode = 'DPT' where grup = 'object' and kode = 'RTW'; update ref_job_syarat set objek = 'DPT' where objek = 'RTW'; update ref_ba set objek = 'DPT' where objek = 'RTW'; end if; end if; end $$;
do $$ begin if not exists (select 1 from skema_migrasi where nomor = 101) then update ref_design_element set aktif = true where kode in ('INR', 'DRN', 'SWG', 'WS', 'ELC', 'PJU', 'TEL', 'LP', 'CCTV', 'PRM', 'DPT', 'SPL'); end if; end $$;

insert into ref_design_param (kode, unsur, nama, satuan, jenis, wajib, minimum, maksimum, urut, aktif) select replace(kode, 'JLN.', 'INR.'), 'INR', nama, satuan, jenis, wajib, minimum, maksimum, urut, aktif from ref_design_param where unsur = 'JLN' on conflict do nothing;
insert into ref_design_param (kode, unsur, nama, satuan, jenis, wajib, minimum, maksimum, urut, aktif) select replace(kode, 'BPN.', 'SPL.'), 'SPL', nama, satuan, jenis, wajib, minimum, maksimum, urut, aktif from ref_design_param where unsur = 'BPN' on conflict do nothing;

create table if not exists acuan_sumber (version_id uuid primary key references design_version(id) on delete cascade, penerbit text not null, tgl_terbit date not null, status_terbit text not null check (status_terbit in ('konsep', 'tender', 'konstruksi', 'as_built', 'lainnya')), revisi text, paket text, acuan_siteplan date, acuan_topografi date, catatan text, dicatat_oleh uuid references profiles(id) on delete set null, dicatat_pada timestamptz not null default now());
comment on table acuan_sumber is 'Sumber dan waktu terbit satu versi acuan: penerbit, tanggal, status, revisi, serta siteplan dan topografi yang dipakainya (v3.32.0)';
create index if not exists acuan_sumber_dicatat_oleh_idx on acuan_sumber (dicatat_oleh);
alter table acuan_sumber enable row level security; revoke all on acuan_sumber from anon, authenticated; grant all on acuan_sumber to service_role;

-- nama berkas memuat tanggal terbit: 12_LKR-BLOK-ENG-SWG-P01-REF-230915-007_v01
create or replace function acuan_namai(p_versi uuid) returns int language plpgsql security definer set search_path = public as $$ declare n int; begin
  with s as (select q.id, q.file_id, d.location_id, e.bidang, d.unsur, d.bagian, v.versi, f.file_name, to_char(t.tgl_terbit, 'YYMMDD') tg, coalesce(lembar_gambar(q.nama), case q.peran when 'surface' then 'SFC' when 'pengesahan' then 'SAH' when 'hasil' then 'HSL' else 'LMP' end) lb, lower(substring(f.file_name from '\.[A-Za-z0-9]{1,8}$')) ext
      from design_file q join design_version v on v.id = q.version_id join engineering_design d on d.id = v.design_id join ref_design_element e on e.kode = d.unsur join survey_files f on f.id = q.file_id left join acuan_sumber t on t.version_id = v.id where q.version_id = p_versi and f.assignment_id is null),
    u as (select s.*, row_number() over (partition by lb, ext order by file_name collate "C", id) no from s)
  update survey_files f set std_name = x.nm from (select u.file_id, nama_acuan(u.location_id, case u.bidang when 'masterplan' then '11' else '12' end, case u.bidang when 'masterplan' then 'MPL' else 'ENG' end, u.unsur, u.bagian, concat_ws('-', u.tg, u.lb || case when u.no > 1 then '.' || u.no else '' end), u.versi, u.file_name) nm from u) x where f.id = x.file_id and x.nm is not null and f.std_name is distinct from x.nm;
  get diagnostics n = row_count; return n; end $$;
create or replace function sumber_simpan(p_versi uuid, p jsonb) returns void language plpgsql security definer set search_path = public as $$ declare t date := nullif(p->>'tgl_terbit', '')::date; kr text[]; h date := (now() at time zone 'Asia/Jakarta')::date; begin
  kr := array_remove(array[case when nullif(trim(p->>'penerbit'), '') is null then 'penerbit gambar' end, case when t is null then 'tanggal terbit' end, case when coalesce(p->>'status_terbit', '') not in ('konsep', 'tender', 'konstruksi', 'as_built', 'lainnya') then 'status terbit' end], null); if cardinality(kr) > 0 then raise exception 'Sumber gambar belum lengkap: %.', array_to_string(kr, ', '); end if;
  if t > h then raise exception 'Tanggal terbit gambar belum terjadi.'; end if; if nullif(p->>'acuan_siteplan', '')::date > h or nullif(p->>'acuan_topografi', '')::date > h then raise exception 'Tanggal siteplan atau topografi yang dipakai belum terjadi.'; end if;
  insert into acuan_sumber as a (version_id, penerbit, tgl_terbit, status_terbit, revisi, paket, acuan_siteplan, acuan_topografi, catatan, dicatat_oleh) values (p_versi, left(trim(p->>'penerbit'), 120), t, p->>'status_terbit', left(nullif(trim(p->>'revisi'), ''), 12), left(nullif(trim(p->>'paket'), ''), 200), nullif(p->>'acuan_siteplan', '')::date, nullif(p->>'acuan_topografi', '')::date, left(nullif(trim(p->>'catatan'), ''), 500), auth.uid())
    on conflict (version_id) do update set penerbit = excluded.penerbit, tgl_terbit = excluded.tgl_terbit, status_terbit = excluded.status_terbit, revisi = excluded.revisi, paket = excluded.paket, acuan_siteplan = excluded.acuan_siteplan, acuan_topografi = excluded.acuan_topografi, catatan = excluded.catatan, dicatat_oleh = excluded.dicatat_oleh, dicatat_pada = now();
  perform acuan_namai(p_versi); end $$;
-- melengkapi atau membetulkan keterangan sumber versi yang sudah ada; isi gambarnya tidak berubah
create or replace function acuan_sumber_isi(p_versi uuid, p jsonb) returns void language plpgsql security definer set search_path = public as $$ declare v design_version%rowtype; begin
  if not coalesce(can_process(), false) then raise exception 'Mengisi sumber gambar hanya untuk Data Processing dan Section Head.'; end if; select * into v from design_version where id = p_versi; if not found or not can_see_project((select project_id from engineering_design where id = v.design_id)) then raise exception 'Versi tidak ditemukan di wilayah Anda.'; end if;
  if v.status not in ('draf', 'diajukan') and not is_section_head() then raise exception 'Sumber versi yang sudah diputuskan hanya bisa dibetulkan Section Head.'; end if; perform sumber_simpan(p_versi, p); end $$;
create or replace function acuan_sumber_baca(p_design uuid default null) returns jsonb language plpgsql stable security definer set search_path = public as $$ begin
  if coalesce(my_role()::text, '') not in ('data_processor', 'team_leader', 'head_geodetic', 'executive', 'admin') then raise exception 'Desain belum dibuka untuk peran Anda.'; end if;
  return (select coalesce(jsonb_object_agg(a.version_id, to_jsonb(a) - '{version_id,dicatat_oleh}'::text[] || jsonb_build_object('oleh', (select full_name from profiles where id = a.dicatat_oleh))), '{}') from acuan_sumber a join design_version v on v.id = a.version_id join engineering_design d on d.id = v.design_id where (p_design is null or d.id = p_design) and d.project_id in (select visible_projects())); end $$;
-- pengajuan: keterangan sumber wajib untuk unsur tanpa surface, dan diperiksa bila dikirim untuk unsur lain
do $$ declare d text := pg_get_functiondef('desain_ajukan(jsonb)'::regprocedure); n text; begin if d !~ 'sumber_simpan' then
  n := replace(d, '  -- kelengkapan', '  if jsonb_typeof(p->''sumber'') = ''object'' and (ajukan or nullif(p #>> ''{sumber,tgl_terbit}'', '''') is not null) then perform sumber_simpan(v.id, p->''sumber''); elsif ajukan and not e.perlu_surface and e.kode <> ''UNT'' and not exists (select 1 from acuan_sumber where version_id = v.id) then raise exception ''Belum lengkap: penerbit, tanggal terbit, dan status terbit gambar.''; end if;' || chr(10) || '  -- kelengkapan');
  if n = d then raise exception 'desain_ajukan berbeda dari yang diperkirakan'; end if;
  -- draf ikut menyimpan keterangannya: pindahkan pulangan draf ke sesudahnya
  n := replace(n, '  if not ajukan then return jsonb_build_object(''id'', v.id, ''versi'', v.versi, ''status'', ''draf''); end if;' || chr(10), ''); n := replace(n, '  -- kelengkapan', '  if not ajukan then return jsonb_build_object(''id'', v.id, ''versi'', v.versi, ''status'', ''draf''); end if;' || chr(10) || '  -- kelengkapan'); if n !~ 'if not ajukan then return' then raise exception 'pulangan draf hilang'; end if; execute n; end if; end $$;

-- pencarian berkas: tiap berkas membawa sumber dan waktunya
do $$ declare d text := pg_get_functiondef('berkas_cari(jsonb)'::regprocedure); n text; begin if d !~ 'acuan_sumber' then
  n := replace(d, '''pada'', z.uploaded_at, ''oleh'', (select full_name from profiles where profiles.id = z.uploaded_by),', '''pada'', z.uploaded_at, ''oleh'', (select full_name from profiles where profiles.id = z.uploaded_by),
      ''terbit'', s.tgl_terbit, ''penerbit'', s.penerbit, ''status_terbit'', s.status_terbit, ''revisi'', s.revisi, ''siteplan'', s.acuan_siteplan, ''topografi'', s.acuan_topografi, ''diukur'', g.survey_date, ''alat'', g.alat,');
  n := replace(n, 'from (select * from d order by uploaded_at desc, nama limit 50 offset lw) z)', 'from (select * from d order by uploaded_at desc, nama limit 50 offset lw) z left join lateral (select a.* from design_file q join acuan_sumber a on a.version_id = q.version_id where q.file_id = z.id order by a.tgl_terbit desc limit 1) s on true left join lateral (select f.survey_date, (select string_agg(concat_ws('' '', e.brand, e.model), '', '') from equipment e where e.id = f.equipment_id) alat from survey_files f where f.id = z.id and f.stage = ''raw'' and z.jenis in (''UKR'', ''STK'')) g on true)');
  if n !~ 'left join lateral \(select a\.\*' or n !~ '''terbit'', s\.tgl_terbit' then raise exception 'berkas_cari berbeda dari yang diperkirakan'; end if; execute n; end if; end $$;
revoke all on function acuan_namai(uuid), sumber_simpan(uuid, jsonb), acuan_sumber_isi(uuid, jsonb), acuan_sumber_baca(uuid) from public, anon, authenticated;
grant execute on function acuan_sumber_isi(uuid, jsonb), acuan_sumber_baca(uuid) to authenticated;
select catat_migrasi(101, '101_v3320.sql', null, 'Sumber dan waktu terbit acuan, unsur desain dibuka');
notify pgrst, 'reload schema';
commit;
