-- =====================================================================
-- LINTANG v3.44.1 — perbaikan temuan uji produksi 2 Januari 2027
--   1. Data ukur yang diunggah langsung di Portal bisa disetujui dan dilaporkan. Sebelumnya wajib ada kiriman dari HP, jadi jobnya tidak pernah bisa ditutup.
--   2. Persetujuan data gugur bila data ukurnya berubah sesudah disetujui, termasuk lewat Portal. Laporan yang terlanjur dikirim tidak bisa disetujui sebelum datanya diperiksa lagi.
--   3. Banding berjalan sendiri begitu acuannya tersedia: topo terdahulu disetujui, gambar atau batas berlaku, Owner Estimate disetujui, petak dipakai, atau titik rencana diunggah.
--   4. Topo terdahulu dipilih menurut tanggal ukurnya dan disebut dengan kode jobnya.
--   Aman dijalankan ulang.
-- =====================================================================
begin;
create function pg_temp.tambal(p_fungsi text, p text[]) returns void language plpgsql as $f$ declare d text := pg_get_functiondef(p_fungsi::regprocedure); i int; begin
  for i in 1 .. cardinality(p) by 2 loop if position(p[i + 1] in d) > 0 then continue; end if; if position(p[i] in d) = 0 then raise exception '% berbeda dari yang diperkirakan: %', p_fungsi, left(p[i], 90); end if; d := replace(d, p[i], p[i + 1]); end loop; execute d; end $f$;

-- ---------- 1. data yang diunggah langsung ----------
select pg_temp.tambal('setujui_data(uuid,text,text)', array[$a$if not exists (select 1 from data_handovers where assignment_id = p_job and status <> 'dikembalikan') then raise exception 'Belum ada kiriman data dari PIC Surveyor.'$a$,
  $b$if not exists (select 1 from data_handovers where assignment_id = p_job and status <> 'dikembalikan') and not exists (select 1 from rantai_berkas(p_job)) then raise exception 'Belum ada data ukur di job ini.'$b$]);

-- publikasi menghitung data unggahan langsung sebagai data job
select pg_temp.tambal('job_has_data(uuid)', array[$a$from survey_files f join data_handovers h on h.id = f.handover_id join assignments a on a.id = h.assignment_id
    where h.assignment_id = p_assignment and h.status <> 'dikembalikan' and$a$, $b$from survey_files f left join data_handovers h on h.id = f.handover_id join assignments a on a.id = coalesce(h.assignment_id, f.assignment_id)
    where a.id = p_assignment and h.status is distinct from 'dikembalikan' and not (f.metadata ? 'product') and$b$]);

-- ---------- 2. data berubah sesudah disetujui ----------
create or replace function berkas_batal_setuju() returns trigger language plpgsql security definer set search_path = public as $f$ begin
  if new.stage = 'raw' and new.assignment_id is not null and not (new.metadata ? 'product') and 'raw' in (bagian_berkas(new.peran, new.format, new.file_name), case when tg_op = 'UPDATE' then bagian_berkas(old.peran, old.format, old.file_name) end) and (tg_op = 'INSERT' and new.peran = 'ukur' and new.handover_id is null or tg_op = 'UPDATE' and new.peran is distinct from old.peran and 'ukur' in (new.peran, old.peran)) then
    update assignments set kerja = kerja - 'setuju', submitted_at = null where id = new.assignment_id and kerja ? 'setuju' and status not in ('approved', 'cancelled'); end if; return null; end $f$;
create or replace function laporan_data_sah() returns trigger language plpgsql security definer set search_path = public as $f$ begin
  if auth.uid() is not null and coalesce(current_setting('lgip.bypass_guard', true), '') <> 'on' and exists (select 1 from assignments where id = new.assignment_id and category = 'lapangan' and kerja #>> '{setuju,at}' is null) then raise exception 'Data ukur job ini berubah sesudah laporannya dikirim. Periksa datanya, lalu kembalikan laporan ini supaya dikirim ulang dengan hasil terbaru.'; end if; return new; end $f$;
do $$ begin
  if not exists (select 1 from pg_trigger where tgrelid = 'survey_files'::regclass and tgname = 'trg_zz_batal_setuju') then create trigger trg_zz_batal_setuju after insert or update of peran on survey_files for each row execute function berkas_batal_setuju(); end if;
  if not exists (select 1 from pg_trigger where tgrelid = 'processing_reports'::regclass and tgname = 'trg_z_data_sah') then create trigger trg_z_data_sah before update of status on processing_reports for each row when (new.status = 'approved' and old.status is distinct from 'approved') execute function laporan_data_sah(); end if; end $$;

-- ---------- 3. acuan menyusul ----------
-- mengulang banding pada job terbuka yang belum punya hasil untuk jenis itu. Hasil yang sudah ada, data yang sudah disetujui, dan laporan yang sudah dikirim tidak disentuh.
create or replace function banding_susul(p_loc uuid, p_project uuid, p_jenis text[], p_kecuali uuid default null, p_paksa boolean default false) returns int language plpgsql security definer set search_path = public as $f$ declare r record; n int := 0; begin
  for r in select a.id from assignments a cross join lateral (select * from rantai x where x.assignment_id = a.id order by x.revisi desc limit 1) z where a.category = 'lapangan' and a.status not in ('approved', 'cancelled') and a.id is distinct from p_kecuali and z.status = 'siap' and a.kerja #>> '{setuju,at}' is null
      and case when p_paksa then a.id = p_project when p_loc is not null then a.location_id = p_loc else a.project_id = p_project end and (select aktif from rantai_aturan(a.id)) and banding_jenis(a.id) && p_jenis
      and not exists (select 1 from processing_reports q where q.assignment_id = a.id and q.status in ('submitted', 'approved'))
      and (not banding_jenis(a.id) && array['topo_perubahan', 'rencana_grading', 'opname', 'serah'] or exists (select 1 from rantai_langkah l where l.rantai_id = z.id and l.jenis = 'permukaan' and l.status = 'selesai'))
      and (p_paksa or exists (select 1 from unnest(banding_jenis(a.id)) j where j = any(p_jenis) and not exists (select 1 from banding_hasil b where b.assignment_id = a.id and b.jenis = j and b.status <> 'lama'))) loop
    begin if rantai_mulai(r.id, 'acuan', 'banding') is not null then n := n + 1; end if; exception when others then raise warning 'Banding job % tidak disusulkan: %', r.id, sqlerrm; end; end loop; return n; end $f$;
comment on function banding_susul(uuid, uuid, text[], uuid, boolean) is 'Banding disusulkan saat acuannya baru tersedia (v3.44.1). p_paksa: p_project berisi id job, dan hasil yang sudah ada ikut dihitung ulang';
create or replace function banding_acuan_ada() returns trigger language plpgsql security definer set search_path = public as $f$ declare v record; begin
  case tg_table_name
    when 'design_version' then select location_id, project_id into v from engineering_design where id = new.design_id; perform banding_susul(v.location_id, v.project_id, array['titik_rencana', 'petak_elevasi', 'petak_siteplan', 'unit', 'jaringan', 'rencana_grading', 'serah']);
    when 'blok_batas' then perform banding_susul(new.location_id, null, array['batas_blok']);
    when 'volume_oe' then perform banding_susul(new.location_id, new.project_id, array['opname']);
    when 'assignments' then if exists (select 1 from surfaces where assignment_id = new.id and kind = 'EG') then perform banding_susul(new.location_id, null, array['topo_perubahan'], new.id); end if;
    when 'job_input' then perform banding_susul(null, new.assignment_id, array['titik_rencana', 'petak_elevasi', 'petak_siteplan', 'unit', 'jaringan'], null, true); else null; end case; return null;
exception when others then raise warning 'Banding susulan dari % dilewati: %', tg_table_name, sqlerrm; return null; end $f$;
create or replace function banding_petak_ada() returns trigger language plpgsql security definer set search_path = public as $f$ declare l uuid; begin
  if tg_op = 'INSERT' then for l in select distinct location_id from baru where status = 'aktif' and location_id is not null loop perform banding_susul(l, null, array['petak_elevasi', 'petak_siteplan', 'serah']); end loop;
  else for l in select distinct b.location_id from baru b join dulu d on d.id = b.id where b.status = 'aktif' and d.status <> 'aktif' and b.location_id is not null loop perform banding_susul(l, null, array['petak_elevasi', 'petak_siteplan', 'serah']); end loop; end if; return null;
exception when others then raise warning 'Banding susulan petak dilewati: %', sqlerrm; return null; end $f$;
do $$ begin
  if not exists (select 1 from pg_trigger where tgrelid = 'design_version'::regclass and tgname = 'trg_zzzz_banding_susul') then create trigger trg_zzzz_banding_susul after update of status on design_version for each row when (new.status = 'berlaku' and old.status is distinct from 'berlaku') execute function banding_acuan_ada(); end if;
  if not exists (select 1 from pg_trigger where tgrelid = 'blok_batas'::regclass and tgname = 'trg_zzzz_banding_susul') then create trigger trg_zzzz_banding_susul after update of status on blok_batas for each row when (new.status = 'berlaku' and old.status is distinct from 'berlaku') execute function banding_acuan_ada(); end if;
  if not exists (select 1 from pg_trigger where tgrelid = 'volume_oe'::regclass and tgname = 'trg_zzzz_banding_susul') then create trigger trg_zzzz_banding_susul after update of status on volume_oe for each row when (new.status = 'disetujui' and old.status is distinct from 'disetujui') execute function banding_acuan_ada(); end if;
  if not exists (select 1 from pg_trigger where tgrelid = 'assignments'::regclass and tgname = 'trg_zzzzzzzz_banding_susul') then create trigger trg_zzzzzzzz_banding_susul after update of status on assignments for each row when (new.status = 'approved' and old.status is distinct from 'approved' and new.objek in ('TPO', 'MC0')) execute function banding_acuan_ada(); end if;
  if not exists (select 1 from pg_trigger where tgrelid = 'job_input'::regclass and tgname = 'trg_zzzz_banding_susul') then create trigger trg_zzzz_banding_susul after insert on job_input for each row when (new.jenis = 'titik' and new.aktif) execute function banding_acuan_ada(); end if;
  if not exists (select 1 from pg_trigger where tgrelid = 'petak_lahan'::regclass and tgname = 'trg_zzzz_banding_susul_i') then create trigger trg_zzzz_banding_susul_i after insert on petak_lahan referencing new table as baru for each statement execute function banding_petak_ada(); end if;
  if not exists (select 1 from pg_trigger where tgrelid = 'petak_lahan'::regclass and tgname = 'trg_zzzz_banding_susul_u') then create trigger trg_zzzz_banding_susul_u after update on petak_lahan referencing old table as dulu new table as baru for each statement execute function banding_petak_ada(); end if; end $$;

-- ---------- 4. topo terdahulu ----------
select pg_temp.tambal('banding_bahan(uuid,uuid,uuid)', array[$a$select x.id, x.name nama, x.created_at into v from surfaces x join assignments q on q.id = x.assignment_id where$a$, $b$select x.id, q.job_code nama, x.created_at into v from surfaces x join assignments q on q.id = x.assignment_id cross join lateral (select coalesce((select max(f.survey_date) from job_point_files(q.id) f), q.work_date) tgl) u where$b$,
  $a$and x.created_at < s.created_at and$a$, $b$and (u.tgl < coalesce((select max(f.survey_date) from job_point_files(a.id) f), a.work_date) or u.tgl = coalesce((select max(f.survey_date) from job_point_files(a.id) f), a.work_date) and x.created_at < s.created_at) and$b$, $a$order by q.updated_at desc, x.created_at desc limit 1$a$, $b$order by u.tgl desc, x.created_at desc limit 1$b$]);
do $$ declare f text; begin foreach f in array array['berkas_batal_setuju()', 'laporan_data_sah()', 'banding_susul(uuid,uuid,text[],uuid,boolean)', 'banding_acuan_ada()', 'banding_petak_ada()'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop; end $$;
select catat_migrasi(115, '115_v3441.sql', null, 'Data unggahan langsung bisa disetujui, persetujuan gugur bila data berubah, dan banding menyusul saat acuannya tersedia');
notify pgrst, 'reload schema';
commit;
