-- =====================================================================
-- LGIP v3.14.0 — permintaan Section Head 31 Desember 2026:
--   1. nama berkas memuat RAW (kiriman PIC, kelompok 0.x) atau PROCC (hasil Data Processing, kelompok 1.x) sebelum tanggal
--   2. jumlah berkas, titik, dan luas dihitung dari datanya, tidak lagi dari isian; menjadi dasar KPI dan prakiraan
--   3. kode unik P01, P02, ... untuk job dengan blok, klasifikasi, type, dan object yang sama
-- Butuh skrip 79. Kode job yang sudah ada tidak berubah. Isi berkas dan lokasi penyimpanannya tidak disentuh. Aman dijalankan ulang.
-- =====================================================================
begin;
-- ---------- 1. nama berkas ----------
create or replace function kode_tanda(p_kode text, p_tanda text) returns text language sql immutable set search_path = public as $$ select case when p_kode ~ '-\d{6}-\d+$' then regexp_replace(p_kode, '-(\d{6}-\d+)$', '-' || p_tanda || '-\1') else p_kode || '-' || p_tanda end $$;
comment on function kode_tanda(text, text) is 'Kode job dengan RAW atau PROCC sebelum tanggal, untuk nama berkas';
do $$ declare d text; b text; begin
  d := pg_get_functiondef('file_std_name'::regproc);
  if d !~ 'kode_tanda' then
    b := replace(d, $r$v_base := k || '_' || v_code || case when new.peran = 'rencana' then '_RENCANA' else '' end;$r$, $r$v_base := k || '_' || case when new.peran like 'rencana%' then v_code || '_RENCANA' else kode_tanda(v_code, 'RAW') end;$r$);
    b := replace(b, $r$concat_ws('_', k, v_code, nullif($r$, $r$concat_ws('_', k, kode_tanda(v_code, 'PROCC'), nullif($r$); if b = d or b !~ 'PROCC' or b !~ 'RAW' then raise exception 'file_std_name berbeda dari yang diharapkan.'; end if; execute b; end if;
  d := pg_get_functiondef('foto_kiriman_nama'::regproc);
  if d !~ 'kode_tanda' then b := replace(replace(d, $r$'0.3_' || job_code$r$, $r$'0.3_' || kode_tanda(job_code, 'RAW')$r$), 'hashtext(substr(b, 5))', $r$hashtext(replace(substr(b, 5), '-RAW-', '-'))$r$); if b !~ 'kode_tanda' then raise exception 'foto_kiriman_nama berbeda.'; end if; execute b; end if;
  d := pg_get_functiondef('foto_laporan_nama'::regproc);
  if d !~ 'kode_tanda' then b := replace(replace(d, $r$'0.3_' || a.job_code$r$, $r$'0.3_' || kode_tanda(a.job_code, 'RAW')$r$), 'hashtext(substr(b, 5))', $r$hashtext(replace(substr(b, 5), '-RAW-', '-'))$r$); if b !~ 'kode_tanda' then raise exception 'foto_laporan_nama berbeda.'; end if; execute b; end if; end $$;
create or replace function ganti_kode(p_nama text, p_lama text, p_baru text) returns text language sql immutable set search_path = public as $$ select replace(replace(replace(p_nama, kode_tanda(p_lama, 'RAW'), kode_tanda(p_baru, 'RAW')), kode_tanda(p_lama, 'PROCC'), kode_tanda(p_baru, 'PROCC')), p_lama, p_baru) $$;
create or replace function file_rename_job() returns trigger language plpgsql security definer set search_path = public as $$ begin
  update survey_files set std_name = ganti_kode(std_name, old.job_code, new.job_code) where assignment_id = new.id and std_name is distinct from ganti_kode(std_name, old.job_code, new.job_code);
  update data_handovers set photo_names = array(select ganti_kode(x, old.job_code, new.job_code) from unnest(photo_names) with ordinality u(x, i) order by i) where assignment_id = new.id and cardinality(photo_names) > 0;
  update field_photos f set std_name = ganti_kode(f.std_name, old.job_code, new.job_code) from field_reports r where r.id = f.report_id and r.assignment_id = new.id; return null; end $$;
-- nama yang sudah ada disamakan
update survey_files f set std_name = replace(f.std_name, a.job_code, kode_tanda(a.job_code, case when left(f.std_name, 2) = '1.' then 'PROCC' else 'RAW' end)) from assignments a where a.id = f.assignment_id and f.std_name ~ '^[01]\.' and f.std_name !~ '_RENCANA' and position(a.job_code in f.std_name) > 0;
update data_handovers h set photo_names = array(select replace(x, a.job_code, kode_tanda(a.job_code, 'RAW')) from unnest(h.photo_names) with ordinality u(x, i) order by i) from assignments a where a.id = h.assignment_id and exists (select 1 from unnest(h.photo_names) x where position(a.job_code in x) > 0);
update field_photos f set std_name = replace(f.std_name, a.job_code, kode_tanda(a.job_code, 'RAW')) from field_reports r join assignments a on a.id = r.assignment_id where r.id = f.report_id and position(a.job_code in f.std_name) > 0;
update produk_isi i set nama = coalesce(f.std_name, f.file_name) from survey_files f where f.id = i.file_id and i.nama is distinct from coalesce(f.std_name, f.file_name);

-- ---------- 3. kode unik pekerjaan di tempat yang sama ----------
alter table assignments add column if not exists kode_pokok text, add column if not exists urut_ke int;
comment on column assignments.kode_pokok is 'Blok, klasifikasi, type, dan object pada kode job; pengelompok nomor urut_ke'; comment on column assignments.urut_ke is 'Pekerjaan ke berapa untuk blok, klasifikasi, type, dan object yang sama; tertulis P01, P02 di kode job (v3.14.0)';
create or replace function kode_pokok(a assignments) returns text language sql stable security definer set search_path = public as $$ select concat_ws('-', coalesce((select code from ref_location where id = a.location_id), 'LINTAS'), coalesce(a.klas, (select short from ref_job_type where key = a.job_type), 'TOP'), coalesce(a.tipe, 'SM'), coalesce(a.objek, job_object_code(a.object_name))) $$;
create or replace function job_urut(a assignments) returns assignments language plpgsql security definer set search_path = public as $$ declare k text := kode_pokok(a); begin
  if a.urut_ke is not null and a.kode_pokok = k then return a; end if; perform pg_advisory_xact_lock(hashtext('urut' || coalesce(a.location_id, a.project_id)::text || k));
  a.kode_pokok := k; a.urut_ke := (select coalesce(max(x.urut_ke), 0) + 1 from assignments x where coalesce(x.location_id, x.project_id) = coalesce(a.location_id, a.project_id) and x.kode_pokok = k and x.id <> a.id); return a; end $$;
do $$ declare r record; begin perform set_config('lgip.hitung_ulang', 'on', true); perform set_config('lgip.bypass_guard', 'on', true);
  for r in select a.id, kode_pokok(a) k, row_number() over (partition by coalesce(a.location_id, a.project_id), kode_pokok(a) order by a.created_at, a.id) + coalesce((select max(x.urut_ke) from assignments x where coalesce(x.location_id, x.project_id) = coalesce(a.location_id, a.project_id) and x.kode_pokok = kode_pokok(a)), 0) n from assignments a where a.urut_ke is null loop
    update assignments set kode_pokok = r.k, urut_ke = r.n where id = r.id; end loop;
  perform set_config('lgip.hitung_ulang', '', true); perform set_config('lgip.bypass_guard', '', true); end $$;
create index if not exists assignments_urut_ke on assignments (coalesce(location_id, project_id), kode_pokok, urut_ke);   -- tidak unik: job boleh pindah blok; keunikan dijaga kunci di job_urut dan nomor harian kode job
do $$ declare d text; b text; begin
  d := pg_get_functiondef('job_make_code'::regproc);
  if d !~ 'urut_ke' then b := replace(d, 'job_object_code(a.object_name)), v_d,', $r$job_object_code(a.object_name)), 'P' || lpad(a.urut_ke::text, greatest(2, length(a.urut_ke::text)), '0'), v_d,$r$); if b = d then raise exception 'job_make_code berbeda dari yang diharapkan.'; end if; execute b; end if;
  d := pg_get_functiondef('job_standard'::regproc);
  if d !~ 'job_urut' then b := replace(replace(d, 'then new.job_code := job_make_code(new, old.job_code); end if;', 'then new := job_urut(new); new.job_code := job_make_code(new, old.job_code); end if;'), 'new.job_code := job_make_code(new); return new; end', 'new := job_urut(new); new.job_code := job_make_code(new); return new; end');
    if (length(b) - length(d)) <> 2 * length('new := job_urut(new); ') then raise exception 'job_standard berbeda dari yang diharapkan.'; end if; execute b; end if; end $$;

-- ---------- 2. berkas, titik, dan luas dari datanya ----------
alter table dataset_ukur add column if not exists luas_m2 numeric, add column if not exists luas_dari text, add column if not exists berkas_mentah int not null default 0, add column if not exists berkas_olahan int not null default 0;
alter table job_titik add column if not exists luas_m2 numeric, add column if not exists luas_dari text;
comment on column dataset_ukur.titik is 'Titik unik (E, N, Z) dari versi olahan terakhir tiap berkas, atau dari berkas mentah bila belum diolah'; comment on column dataset_ukur.luas_m2 is 'Luas terhitung: dari surface, dari poligon patok, atau dari sebaran titik yang dipotong batas proyek';
comment on column dataset_ukur.luas_dari is 'Asal luas: surface, batas, atau titik'; comment on column dataset_ukur.berkas_mentah is 'Berkas ukur dari PIC yang diterima'; comment on column dataset_ukur.berkas_olahan is 'Berkas hasil olah versi terakhir'; comment on column job_titik.luas_m2 is 'Luas terhitung saat job disetujui'; comment on column job_titik.luas_dari is 'Asal luas: surface, batas, atau titik';

-- luas sebaran titik: selubung yang mengikuti bentuk, dipotong batas proyek karena data ukur memang melebihi batas
create or replace function luas_titik(p_g geometry, p_project uuid) returns numeric language plpgsql stable security definer set search_path = public as $$ declare h geometry; b geometry; begin
  if p_g is null or st_npoints(p_g) < 3 then return 0; end if; h := st_convexhull(p_g); if st_dimension(h) < 2 then return 0; end if; if st_npoints(p_g) >= 12 then h := coalesce(st_concavehull(p_g, .2), h); end if;
  select st_setsrid(st_transform(boundary, utm_epsg), 0) into b from projects where id = p_project and boundary is not null; if b is not null and st_intersects(h, b) then h := st_intersection(h, b); end if; return round(st_area(h)::numeric, 1); end $$;
create or replace function job_hitung(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$ declare a assignments%rowtype; t int; b0 int; b1 int; k int; ft int; g geometry; l numeric; dr text; begin
  select * into a from assignments where id = p; if not found then return null; end if;
  with m as (select f.id from survey_files f left join data_handovers h on h.id = f.handover_id where f.assignment_id = p and f.stage = 'raw' and berkas_ukur_asli(f) and coalesce(h.status, '') <> 'dikembalikan' and exists (select 1 from survey_points s where s.file_id = f.id)),
    o as (select f.id, f.parent_file_id from job_point_files(p) f where berkas_ukur_asli(f)), v as (select id from o union all select m.id from m where not exists (select 1 from o where o.parent_file_id = m.id)),
    q as (select distinct round(s.easting::numeric, 3) e, round(s.northing::numeric, 3) n, round(s.elevation::numeric, 3) z from v join survey_points s on s.file_id = v.id where s.easting is not null and s.northing is not null)
  select (select count(*) from q), (select count(*) from m), (select count(*) from o), (select st_collect(st_makepoint(e, n)) from q) into t, b0, b1, g;
  select count(*) into k from survey_files f left join data_handovers h on h.id = f.handover_id where f.assignment_id = p and f.stage = 'raw' and f.handover_id is not null and h.status <> 'dikembalikan' and not (f.metadata ? 'salinan');
  select coalesce(sum(cardinality(photo_paths)), 0) into ft from data_handovers where assignment_id = p and status <> 'dikembalikan'; ft := ft + (select count(*) from field_photos z join field_reports r on r.id = z.report_id where r.assignment_id = p);
  select area_2d_m2 into l from surfaces where assignment_id = p and area_2d_m2 > 0 order by created_at desc limit 1; dr := case when l is not null then 'surface' end;
  if l is null then select luas_m2 into l from blok_batas where job_id = p and status in ('draf', 'berlaku', 'diganti') order by dibuat_pada desc limit 1; dr := case when l is not null then 'batas' end; end if;
  if l is null and t >= 3 then l := luas_titik(g, a.project_id); dr := 'titik'; end if;
  return jsonb_build_object('titik', t, 'berkas_ukur', b0, 'berkas_olah', b1, 'berkas_kirim', k, 'foto', ft, 'luas_m2', nullif(round(l, 1), 0), 'luas_dari', case when l > 0 then dr end); end $$;
create or replace function job_ukuran(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$ begin if not can_see_assignment(p) then raise exception 'Job tidak ditemukan atau di luar wilayah kerja Anda.'; end if; return job_hitung(p); end $$;

-- laporan harian PIC: angka hari itu dari berkas yang bertanggal ukur hari itu (bila tidak ada laporannya, masuk ke laporan terdekat sebelumnya)
create or replace function laporan_hitung(p uuid) returns void language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; begin
  select * into a from assignments where id = p; if not found or a.category is distinct from 'lapangan' then return; end if; perform set_config('lgip.hitung_angka', 'on', true);
  with f as (select f.id, coalesce(f.survey_date, h.survey_date, (f.uploaded_at at time zone 'Asia/Jakarta')::date) d from survey_files f left join data_handovers h on h.id = f.handover_id where f.assignment_id = p and f.stage = 'raw' and berkas_ukur_asli(f) and coalesce(h.status, '') <> 'dikembalikan'),
    r as (select id, report_date from field_reports where assignment_id = p and user_id = a.assigned_to), rr as (select distinct on (report_date) id, report_date from r order by report_date, id),
    m as (select f.id, coalesce((select rr.id from rr where rr.report_date <= f.d order by rr.report_date desc limit 1), (select rr.id from rr order by rr.report_date limit 1)) rid from f),
    n as (select m.rid, count(*) t, st_collect(st_makepoint(q.e, q.n)) g from (select distinct m.rid, round(s.easting::numeric, 3) e, round(s.northing::numeric, 3) n, round(s.elevation::numeric, 3) z from m join survey_points s on s.file_id = m.id where s.easting is not null and s.northing is not null) q join (select distinct rid from m) m on m.rid = q.rid group by 1)
  update field_reports x set points_collected = coalesce(n.t, 0), area_ha = round(coalesce(luas_titik(n.g, a.project_id), 0) / 10000, 4) from field_reports y left join n on n.rid = y.id where x.id = y.id and x.assignment_id = p and (x.points_collected, x.area_ha) is distinct from (coalesce(n.t, 0)::int, round(coalesce(luas_titik(n.g, a.project_id), 0) / 10000, 4));
  update data_handovers h set points_count = q.t from (select h.id, coalesce(nullif(count(s.id), 0), max((select sum((f.metadata #>> '{qa_hp,n}')::int) from survey_files f where f.handover_id = h.id and f.stage = 'raw' and f.metadata #>> '{qa_hp,n}' ~ '^\d+$')))::int t from data_handovers h left join survey_files f on f.handover_id = h.id and f.stage = 'raw' and berkas_ukur_asli(f) left join survey_points s on s.file_id = f.id where h.assignment_id = p group by h.id) q where q.id = h.id and h.points_count is distinct from q.t;
  perform set_config('lgip.hitung_angka', '', true); end $$;

-- isian lama dari aplikasi diabaikan; angka hanya berasal dari hitungan
create or replace function angka_otomatis() returns trigger language plpgsql security definer set search_path = public as $$ declare h jsonb; begin
  if current_setting('lgip.hitung_angka', true) = 'on' then return new; end if;
  if tg_table_name = 'field_reports' then new.points_collected := case when tg_op = 'UPDATE' then old.points_collected else 0 end; new.area_ha := case when tg_op = 'UPDATE' then old.area_ha else 0 end;
  elsif tg_table_name = 'data_handovers' then new.points_count := case when tg_op = 'UPDATE' then old.points_count end;
  elsif tg_table_name = 'aktivitas' then if new.assignment_id is not null then new.titik := 0; new.luas := 0; new.berkas := 0; end if;
  elsif tg_table_name = 'processing_reports' then h := job_hitung(new.assignment_id); if h is not null then new.points_processed := coalesce((h->>'titik')::int, 0); new.area_ha := round((h->>'luas_m2')::numeric / 10000, 4); end if; end if; return new; end $$;
drop trigger if exists trg_zz_angka on field_reports; create trigger trg_zz_angka before insert or update of points_collected, area_ha on field_reports for each row execute function angka_otomatis();
drop trigger if exists trg_zz_angka on data_handovers; create trigger trg_zz_angka before insert or update of points_count on data_handovers for each row execute function angka_otomatis();
drop trigger if exists trg_zz_angka on aktivitas; create trigger trg_zz_angka before insert on aktivitas for each row execute function angka_otomatis();
drop trigger if exists trg_zz_angka on processing_reports; create trigger trg_zz_angka before insert on processing_reports for each row execute function angka_otomatis();

create or replace function trg_angka() returns trigger language plpgsql security definer set search_path = public as $$ declare j uuid := (to_jsonb(new)->>'assignment_id')::uuid; begin
  if current_setting('lgip.hitung_angka', true) = 'on' or j is null then return null; end if; perform laporan_hitung(j); if tg_table_name = 'processing_jobs' then perform dataset_susun(j); end if; return null;
exception when others then perform set_config('lgip.hitung_angka', '', true); raise warning 'Angka job % tidak terhitung: %', j, sqlerrm; return null; end $$;
drop trigger if exists trg_zzzzzz_angka on field_reports; create trigger trg_zzzzzz_angka after insert on field_reports for each row execute function trg_angka();
drop trigger if exists trg_zzzzzz_angka on survey_files; create trigger trg_zzzzzz_angka after insert or update of handover_id, survey_date on survey_files for each row when (new.stage = 'raw') execute function trg_angka();
drop trigger if exists trg_zzzzzz_angka on data_handovers; create trigger trg_zzzzzz_angka after update of status on data_handovers for each row when (old.status is distinct from new.status) execute function trg_angka();
drop trigger if exists trg_zzzzzz_angka on processing_jobs; create trigger trg_zzzzzz_angka after update of status on processing_jobs for each row when (new.status = 'done' and old.status is distinct from 'done') execute function trg_angka();

do $$ declare d text; b text; begin
  d := pg_get_functiondef('dataset_susun'::regproc);
  if d !~ 'job_hitung' then
    b := replace(d, 'x.id = d.id;' || chr(10) || '  return d.id;', $r$x.id = d.id;
  update dataset_ukur x set titik = coalesce((h->>'titik')::int, 0), luas_m2 = (h->>'luas_m2')::numeric, luas_dari = h->>'luas_dari', berkas_mentah = coalesce((h->>'berkas_ukur')::int, 0), berkas_olahan = coalesce((h->>'berkas_olah')::int, 0) from (select job_hitung(p) h) q where x.id = d.id;
  return d.id;$r$); if b = d then raise exception 'dataset_susun berbeda dari yang diharapkan.'; end if; execute b; end if;
  d := pg_get_functiondef('job_titik_hitung'::regproc);
  if d !~ 'job_hitung' then b := regexp_replace(d, 'dihitung_at = now\(\);\s*return jml;', 'dihitung_at = now();' || chr(10) || $r$  update job_titik x set luas_m2 = (h->>'luas_m2')::numeric, luas_dari = h->>'luas_dari' from (select job_hitung(p) h) q where x.assignment_id = p; return jml;$r$); if b = d then raise exception 'job_titik_hitung berbeda dari yang diharapkan.'; end if; execute b; end if;
  d := pg_get_functiondef('realisasi_inti'::regproc);
  if d !~ 'job_hitung' then b := regexp_replace(d, 'select case when bool_or\(x\.result = ''fail''\)', $r$k_ha := case when k_t >= 3 then coalesce((job_hitung(p)->>'luas_m2')::numeric / 10000, k_ha) else k_ha end; o_ha := case when o_t >= 3 then coalesce((job_hitung(p)->>'luas_m2')::numeric / 10000, o_ha) else o_ha end;
  select case when bool_or(x.result = 'fail')$r$); if b = d then raise exception 'realisasi_inti berbeda dari yang diharapkan.'; end if; execute b; end if;
  d := pg_get_functiondef('asal_usul'::regproc);
  if d !~ 'luas_dari' then b := replace(d, '''titik'', d.titik, ''skor''', '''titik'', d.titik, ''luas_m2'', d.luas_m2, ''luas_dari'', d.luas_dari, ''skor'''); if b = d then raise exception 'asal_usul berbeda.'; end if; execute b; end if; end $$;

revoke all on function kode_tanda(text, text), ganti_kode(text, text, text), kode_pokok(assignments), job_urut(assignments), luas_titik(geometry, uuid), job_hitung(uuid), job_ukuran(uuid), laporan_hitung(uuid), angka_otomatis(), trg_angka(), file_rename_job() from public, anon, authenticated;
grant execute on function job_ukuran(uuid) to authenticated;
-- hitung ulang yang sudah ada
do $$ declare r record; begin for r in select id, status from assignments where category = 'lapangan' loop perform laporan_hitung(r.id); perform dataset_susun(r.id); if r.status = 'approved' then perform job_titik_hitung(r.id, null); end if; end loop; end $$;
select catat_migrasi(80, '80_v3140.sql', null, 'Nama berkas RAW dan PROCC; kode unik P01; berkas, titik, dan luas dihitung dari data');
notify pgrst, 'reload schema';
commit;
