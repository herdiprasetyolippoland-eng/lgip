-- =====================================================================
-- LINTANG v3.44.0 — Paket 5 langkah 3: banding permukaan otomatis (rancangan disetujui Section Head 2 Januari 2027)
--   1. Topografi dibandingkan dengan topo asli terakhir dan rencana grading yang berlaku. Opname dengan Owner Estimate yang disetujui. Serah terima lahan dengan permukaan rencana di tiap petak.
--   2. Semuanya pratinjau: opname resmi dan serah terima resmi tetap dibuat Data Processing di menu Konstruksi.
--   3. Hasil tersimpan berversi di banding_hasil. Bila acuannya berganti versi, job yang belum ditutup ditandai perlu ditinjau dan dikabarkan; hasilnya tidak diubah.
--   4. Berkas ukur yang salah bisa dikeluarkan dari hitungan dengan alasan. Berkasnya tetap tersimpan dan bisa dipakai lagi.
--   5. Titik ganda yang sudah dipilih orang tidak lagi ditandai berbeda tinggi.
--   Aman dijalankan ulang.
-- =====================================================================
begin;
create function pg_temp.tambal(p_fungsi text, p text[]) returns void language plpgsql as $f$ declare d text := pg_get_functiondef(p_fungsi::regprocedure); i int; begin
  for i in 1 .. cardinality(p) by 2 loop if position(p[i + 1] in d) > 0 then continue; end if; if position(p[i] in d) = 0 then raise exception '% berbeda dari yang diperkirakan: %', p_fungsi, left(p[i], 90); end if; d := replace(d, p[i], p[i + 1]); end loop; execute d; end $f$;

-- ---------- 1. aturan dan jenis ----------
alter table banding_hasil drop constraint if exists banding_hasil_jenis_check; alter table banding_hasil add constraint banding_hasil_jenis_check check (jenis in ('titik_rencana', 'petak_elevasi', 'batas_blok', 'petak_siteplan', 'unit', 'jaringan', 'topo_perubahan', 'rencana_grading', 'opname', 'serah'));
comment on column banding_hasil.acuan_id is 'design_version, blok_batas, volume_oe, atau surfaces yang dipakai, menurut jenisnya';
comment on column ref_rantai.banding is 'Jenis banding otomatis: titik_rencana, petak_elevasi, batas_blok, petak_siteplan, unit, jaringan (v3.43.0); topo_perubahan, rencana_grading, opname, serah (v3.44.0). Kosong berarti belum otomatis';
update ref_rantai set banding = case when objek in ('TPO', 'MC0', 'INR') then array['topo_perubahan', 'rencana_grading'] when objek in ('MCO', 'GRD') then array['opname'] else array['serah'] end where sifat = 'ukur' and objek in ('TPO', 'MC0', 'INR', 'MCO', 'GRD', 'STR', 'STM') and coalesce(cardinality(banding), 0) = 0;

-- ---------- 2. bahan banding permukaan ----------
-- acuan yang berlaku untuk tiap jenis. {kerja: [{jenis, ...}], kosong: [teks], gagal: {pesan, saran, pilihan}}
create or replace function banding_bahan(p_job uuid, p_surface uuid, p_acuan uuid default null) returns jsonb language plpgsql stable security definer set search_path = public as $f$
declare a assignments%rowtype; s surfaces%rowtype; jn text[] := banding_jenis(p_job); v record; n int; pl jsonb; k jsonb := '[]'; ks text[] := '{}'; b text; al text; kt uuid; uv numeric; tl record; begin
  select * into a from assignments where id = p_job; select * into s from surfaces where id = p_surface; if s.id is null then return jsonb_build_object('kerja', k, 'kosong', jsonb_build_array('Permukaan hasil ukur belum ada')); end if;
  if 'topo_perubahan' = any(jn) then
    select x.id, x.name nama, x.created_at into v from surfaces x join assignments q on q.id = x.assignment_id where q.location_id = a.location_id and q.id <> a.id and q.status = 'approved' and q.objek in ('TPO', 'MC0') and x.kind = 'EG' and x.created_at < s.created_at and (x.extent is null or s.extent is null or st_intersects(x.extent, s.extent)) order by q.updated_at desc, x.created_at desc limit 1;
    if v.id is null then ks := ks || 'Belum ada topo terdahulu yang disetujui di blok ini'::text; else b := nullif(permukaan_beda(v.id, s.id), ''); if b is not null then return jsonb_build_object('gagal', jsonb_build_object('pesan', b, 'saran', 'Konfirmasi datum tinggi topo terdahulu, lalu ulangi dari Banding.')); end if;
      k := k || jsonb_build_object('jenis', 'topo_perubahan', 'dasar', v.id, 'acuan_id', v.id, 'acuan_nama', v.nama); end if; end if;
  if jn && array['rencana_grading', 'serah'] then
    select count(*), jsonb_agg(jsonb_build_object('id', x.id, 'nama', d.kode || ' ' || d.nama || ' versi ' || x.versi) order by d.kode) into n, pl from engineering_design d join design_version x on x.design_id = d.id and x.status = 'berlaku' where d.location_id = a.location_id and d.unsur = 'GRD' and x.surface_id is not null and (x.id = p_acuan or not exists (select 1 from design_version z where z.id = p_acuan and z.status = 'berlaku'));
    if n > 1 then return jsonb_build_object('gagal', jsonb_build_object('pesan', n || ' rencana grading berlaku di blok ini.', 'saran', 'Pilih rencana yang menjadi acuan job ini.', 'pilihan', pl)); end if;
    if n = 0 then ks := ks || 'Permukaan rencana grading yang berlaku belum ada di blok ini'::text; else
      select x.id, d.kode || ' ' || d.nama nama, x.versi, x.surface_id into v from design_version x join engineering_design d on d.id = x.design_id where x.id = (pl->0->>'id')::uuid; b := nullif(permukaan_beda(v.surface_id, s.id), ''); if b is not null then return jsonb_build_object('gagal', jsonb_build_object('pesan', b, 'saran', 'Konfirmasi datum tinggi gambar ke Engineering, lalu ulangi dari Banding.')); end if;
      if 'rencana_grading' = any(jn) then k := k || jsonb_build_object('jenis', 'rencana_grading', 'rencana', v.surface_id, 'acuan_id', v.id, 'acuan_nama', v.nama, 'acuan_versi', v.versi); end if;
      if 'serah' = any(jn) then if not exists (select 1 from petak_lahan where location_id = a.location_id and status = 'aktif') then ks := ks || 'Petak siteplan belum ada di blok ini'::text; else
        select string_agg(distinct e.kind, ',') into al from job_point_files(p_job) f cross join lateral unnest(coalesce(nullif(f.equipment_ids, '{}'), array[f.equipment_id])) i join equipment e on e.id = i; select x::uuid into kt from jsonb_array_elements_text(coalesce(a.kerja #> '{kontrol,ids}', '[]')) x limit 1; select max(u.v) into uv from regexp_split_to_table(coalesce(al, ''), ',') z cross join lateral serah_u(z, kt) u;
        select naik_mm, turun_mm, no_ba into tl from toleransi_ba where assignment_id = p_job and aktif limit 1;
        k := k || jsonb_build_object('jenis', 'serah', 'rencana', v.surface_id, 'acuan_id', v.id, 'acuan_nama', v.nama, 'acuan_versi', v.versi, 'naik', tl.naik_mm, 'turun', coalesce(tl.turun_mm, tl.naik_mm), 'u', uv, 'aturan', (select jsonb_object_agg(kunci, nilai) from ref_serah_aturan), 'petak', (select jsonb_agg(jsonb_build_object('id', id, 'kode', kode) order by length(kode), kode) from petak_lahan where location_id = a.location_id and status = 'aktif')); end if; end if; end if; end if;
  if 'opname' = any(jn) then
    select count(*), jsonb_agg(jsonb_build_object('id', o.id, 'nama', o.kode || ' versi ' || o.versi || ', ' || o.nama) order by o.kode) into n, pl from volume_oe o where o.project_id = a.project_id and o.status = 'disetujui' and (o.location_id is null or o.location_id = a.location_id) and (s.extent is null or st_intersects(o.batas, s.extent)) and (o.id = p_acuan or not exists (select 1 from volume_oe z where z.id = p_acuan and z.status = 'disetujui'));
    if n > 1 then return jsonb_build_object('gagal', jsonb_build_object('pesan', n || ' Owner Estimate yang disetujui mencakup area ini.', 'saran', 'Pilih Owner Estimate yang menjadi acuan opname ini.', 'pilihan', pl)); end if;
    if n = 0 then ks := ks || 'Owner Estimate yang disetujui belum ada untuk area ini'::text; else select o.* into v from volume_oe o where o.id = (pl->0->>'id')::uuid; b := nullif(permukaan_beda(v.topo_id, s.id), ''); if b is not null then return jsonb_build_object('gagal', jsonb_build_object('pesan', b, 'saran', 'Samakan datum tinggi data ukur dengan Owner Estimate, lalu ulangi.')); end if;
      k := k || jsonb_build_object('jenis', 'opname', 'acuan_id', v.id, 'acuan_nama', v.kode || ' ' || v.nama, 'acuan_versi', v.versi, 'urut', (select count(*) + 1 from volume_opname where oe_id = v.id)); end if; end if;
  return jsonb_build_object('kerja', k, 'kosong', to_jsonb(ks)); end $f$;
comment on function banding_bahan(uuid, uuid, uuid) is 'Acuan yang berlaku untuk banding permukaan satu job, atau sebab tidak bisa dibandingkan (v3.44.0)';

-- ---------- 3. jalur ----------
-- permukaan selesai dan masih ada banding yang menunggu: mesin olah dipanggil lagi untuk jalur yang sama
create or replace function rantai_lanjut_banding(p_rantai uuid) returns void language plpgsql security definer set search_path = public as $f$ declare r rantai%rowtype; k uuid; b jsonb; lama text := coalesce(current_setting('lgip.system', true), ''); begin
  select * into r from rantai where id = p_rantai; if r.status is distinct from 'jalan' or not exists (select 1 from rantai_langkah where rantai_id = p_rantai and jenis = 'banding' and status = 'tunggu') then return; end if;
  b := banding_bahan(r.assignment_id, (select hasil_id[cardinality(hasil_id)] from rantai_langkah where rantai_id = p_rantai and jenis = 'permukaan'), (r.params->>'acuan')::uuid);
  if not b ? 'gagal' and jsonb_array_length(b->'kerja') = 0 then perform rantai_catat(p_rantai, 'banding', 'lewati', (select string_agg(x, '. ') from jsonb_array_elements_text(b->'kosong') x)); return; end if;   -- belum ada acuannya: tidak perlu memanggil mesin olah
  perform set_config('lgip.system', 'on', true); insert into processing_jobs (project_id, kind, params, requested_by, assignment_id) select a.project_id, 'rantai_olah', jsonb_build_object('rantai_id', r.id), null, a.id from assignments a where a.id = r.assignment_id returning id into k; perform set_config('lgip.system', lama, true); update rantai set job_id = k where id = r.id; end $f$;
select pg_temp.tambal('rantai_kerja_selesai()', array[$a$'job_id', new.id)); end if; return null; end if;
  if new.status = 'running'$a$, $b$'job_id', new.id)); perform rantai_lanjut_banding(z.id); end if; return null; end if;
  if new.status = 'running'$b$, $a$'rincian', new.result - 'ringkasan'));
  else$a$, $b$'rincian', new.result - 'ringkasan')); perform rantai_lanjut_banding(z.id);
  else$b$]);
select pg_temp.tambal('rantai_ulang(uuid,text,jsonb)', array[$a$and x.status = 'berlaku') then raise exception 'Acuan yang dipilih$a$, $b$and x.status = 'berlaku') and not exists (select 1 from volume_oe o join assignments a on a.project_id = o.project_id where a.id = p_job and o.id::text = p_params->>'acuan' and o.status = 'disetujui') then raise exception 'Acuan yang dipilih$b$,
  $a$  if p_dari = 'banding' and cardinality$a$, $b$  if p_dari = 'banding' and banding_jenis(p_job) && array['topo_perubahan', 'rencana_grading', 'opname', 'serah'] and not exists (select 1 from rantai_langkah where rantai_id = l.id and jenis = 'permukaan' and status = 'selesai') then raise exception 'Permukaannya belum selesai. Ulangi dari Permukaan.'; end if;
  if p_dari = 'banding' and cardinality$b$]);
-- toleransi menyusul pada serah terima: dinilai ulang mesin olah
select pg_temp.tambal('banding_toleransi()', array[$a$status = 'draf') then return null; end if; h :=$a$, $b$status = 'draf') then return null; end if; if 'serah' = any(banding_jenis(new.assignment_id)) then perform rantai_mulai(new.assignment_id, 'toleransi', 'banding'); return null; end if; h :=$b$]);

-- ---------- 4. acuan berganti versi ----------
create or replace function banding_usang(b banding_hasil) returns boolean language sql stable security definer set search_path = public as $f$ select case b.jenis when 'batas_blok' then (select status <> 'berlaku' from blok_batas where id = b.acuan_id) when 'opname' then (select status <> 'disetujui' from volume_oe where id = b.acuan_id) when 'topo_perubahan' then false else (select status <> 'berlaku' from design_version where id = b.acuan_id) end $f$;
create or replace function banding_acuan_ganti() returns trigger language plpgsql security definer set search_path = public as $f$ declare r record; begin
  for r in select distinct a.id, a.job_code from banding_hasil b join assignments a on a.id = b.assignment_id where b.acuan_id = new.id and b.status in ('draf', 'sah') and a.status not in ('approved', 'cancelled') loop
    perform notify_users(dp_wilayah(r.id) || array(select id from profiles where active and role in ('team_leader', 'admin')), 'jalur_tinjau', 'Perlu ditinjau ' || r.job_code, 'Gambar atau data acuannya sudah berganti versi. Hasil bandingnya masih memakai versi lama dan tidak diubah. Ulangi dari Banding bila job ini harus memakai versi baru.', r.id); end loop; return null;
exception when others then raise warning 'Kabar acuan berganti tidak terkirim: %', sqlerrm; return null; end $f$;
do $$ begin
  if not exists (select 1 from pg_trigger where tgrelid = 'design_version'::regclass and tgname = 'trg_zzz_banding_tinjau') then create trigger trg_zzz_banding_tinjau after update of status on design_version for each row when (old.status = 'berlaku' and new.status <> 'berlaku') execute function banding_acuan_ganti(); end if;
  if not exists (select 1 from pg_trigger where tgrelid = 'blok_batas'::regclass and tgname = 'trg_zzz_banding_tinjau') then create trigger trg_zzz_banding_tinjau after update of status on blok_batas for each row when (old.status = 'berlaku' and new.status <> 'berlaku') execute function banding_acuan_ganti(); end if;
  if not exists (select 1 from pg_trigger where tgrelid = 'volume_oe'::regclass and tgname = 'trg_zzz_banding_tinjau') then create trigger trg_zzz_banding_tinjau after update of status on volume_oe for each row when (old.status = 'disetujui' and new.status <> 'disetujui') execute function banding_acuan_ganti(); end if; end $$;
create index if not exists ix_banding_hasil_acuan on banding_hasil (acuan_id);
-- banding diulang dan suatu acuan tidak ada lagi: hasil draf yang tidak dihitung lagi menjadi lama, yang sudah sah tetap
create or replace function banding_rapikan() returns trigger language plpgsql security definer set search_path = public as $f$ begin update banding_hasil set status = 'lama' where assignment_id = (select assignment_id from rantai where id = new.rantai_id) and status = 'draf' and id <> all(new.hasil_id); return null; end $f$;
do $$ begin if not exists (select 1 from pg_trigger where tgrelid = 'rantai_langkah'::regclass and tgname = 'trg_banding_rapikan') then create trigger trg_banding_rapikan after update of status on rantai_langkah for each row when (new.jenis = 'banding' and new.status in ('selesai', 'bersyarat', 'lewati') and old.status in ('tunggu', 'jalan')) execute function banding_rapikan(); end if; end $$;
select pg_temp.tambal('rantai_rinci(uuid)', array[$a$'hp', count(*) filter (where handover_id is not null)) from rantai_berkas(p_job)),$a$, $b$'hp', count(*) filter (where handover_id is not null)) from rantai_berkas(p_job)), 'loc', (select location_id from assignments where id = p_job), 'lain', (select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'nama', coalesce(f.std_name, f.file_name)) || (f.metadata->'pakai') order by f.uploaded_at), '[]') from survey_files f where f.assignment_id = p_job and f.stage = 'raw' and f.peran = 'diabaikan'),$b$,
  $a$case when b.jenis = 'batas_blok' then (select x.status <> 'berlaku' from blok_batas x where x.id = b.acuan_id) else (select x.status <> 'berlaku' from design_version x where x.id = b.acuan_id) end)$a$, $b$banding_usang(b))$b$,
  $a$'batas_blok', 'petak_siteplan'], b.jenis)), '[]') from (select distinct on (jenis) * from banding_hasil where assignment_id = p_job order by jenis, versi desc) b)$a$, $b$'batas_blok', 'petak_siteplan', 'opname', 'serah', 'topo_perubahan', 'rencana_grading'], b.jenis)), '[]') from banding_hasil b where b.assignment_id = p_job and b.versi = (select max(y.versi) from banding_hasil y where y.assignment_id = p_job and y.jenis = b.jenis and y.status <> 'lama'))$b$]);
select pg_temp.tambal('rantai_daftar()', array[$a$'bs', r.bersyarat,$a$, $b$'bs', r.bersyarat, 'usang', exists (select 1 from banding_hasil b where b.assignment_id = r.assignment_id and b.status <> 'lama' and banding_usang(b)),$b$]);

-- ---------- 5. berkas yang tidak dipakai ----------
alter table survey_files drop constraint if exists survey_files_peran_check; alter table survey_files add constraint survey_files_peran_check check (peran in ('ukur', 'rencana', 'rencana_lama', 'gambar', 'berita_acara', 'desain', 'diabaikan'));
do $$ begin if position('diabaikan' in pg_get_functiondef('bagian_berkas(text,text,text)'::regprocedure)) = 0 then execute replace(pg_get_functiondef('bagian_berkas(text,text,text)'::regprocedure), $a$when is_doc_file(p_name) then 'foto'$a$, $b$when p_peran = 'diabaikan' then 'lain' when is_doc_file(p_name) then 'foto'$b$); end if; end $$;
select pg_temp.tambal('data_tertahan(uuid)', array[$a$f.stage = 'raw' and f.metadata #>> '{qa_hp,hasil}' = 'fail'$a$, $b$f.stage = 'raw' and f.peran <> 'diabaikan' and f.metadata #>> '{qa_hp,hasil}' = 'fail'$b$]);
create or replace function berkas_pakai(p_file uuid, p_pakai boolean, p_alasan text default null) returns void language plpgsql security definer set search_path = public as $f$ declare f survey_files%rowtype; a assignments%rowtype; begin perform wajib_hak('olah_data');
  select * into f from survey_files where id = p_file for update; select * into a from assignments where id = f.assignment_id; if f.id is null or a.id is null or not can_see_assignment(a.id) or not (is_section_head() or has_role('data_processor')) then raise exception 'Berkas tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  if a.status in ('approved', 'cancelled') then raise exception 'Job ini sudah ditutup.'; end if; if exists (select 1 from processing_reports where assignment_id = a.id and status in ('submitted', 'approved')) then raise exception 'Laporan job ini sudah dikirim. Minta Section Head mengembalikannya dulu.'; end if;
  if f.stage <> 'raw' or f.peran is distinct from (case when p_pakai then 'diabaikan' else 'ukur' end) then raise exception '%', case when p_pakai then 'Berkas ini sedang dipakai.' else 'Hanya berkas data ukur mentah yang bisa dikeluarkan dari hitungan.' end; end if;
  if not p_pakai and length(trim(coalesce(p_alasan, ''))) < 5 then raise exception 'Tulis alasannya.'; end if;
  update survey_files set peran = case when p_pakai then 'ukur' else 'diabaikan' end where parent_file_id = f.id and stage <> 'raw' and peran in ('ukur', 'diabaikan');
  update survey_files set metadata = metadata || jsonb_build_object('pakai', jsonb_build_object('dipakai', p_pakai, 'alasan', trim(p_alasan), 'oleh', (select full_name from profiles where id = auth.uid()), 'pada', now())), peran = case when p_pakai then 'ukur' else 'diabaikan' end where id = f.id; end $f$;
comment on function berkas_pakai(uuid, boolean, text) is 'Mengeluarkan berkas ukur yang salah dari hitungan job, atau memakainya lagi. Berkas dan titiknya tetap tersimpan (v3.44.0)';
-- pilihan orang atas titik ganda sudah menjawab beda tingginya
select pg_temp.tambal('titik_ganda_ringkas(uuid)', array[$a$and bool_or(not pakai)) x$a$, $b$and bool_or(not pakai) and not bool_or(exists (select 1 from titik_ganda_pilih c where c.point_id = g.id))) x$b$]);
do $$ declare f text; begin
  foreach f in array array['banding_bahan(uuid,uuid,uuid)', 'rantai_lanjut_banding(uuid)', 'banding_usang(banding_hasil)', 'banding_acuan_ganti()', 'banding_rapikan()'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  revoke all on function berkas_pakai(uuid, boolean, text) from public, anon; grant execute on function berkas_pakai(uuid, boolean, text) to authenticated; end $$;
select catat_migrasi(114, '114_v3440.sql', null, 'Banding permukaan otomatis, tanda perlu ditinjau, dan berkas yang tidak dipakai');
notify pgrst, 'reload schema';
commit;
