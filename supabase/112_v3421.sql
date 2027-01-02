-- =====================================================================
-- LINTANG v3.42.1 — Koordinat ganda: satu titik dipakai, yang lain tidak ikut hasil olah, dengan kabar dan pilihan (keputusan Section Head 2 Januari 2027)
--   1. Titik berkode sama yang berjarak paling jauh 2 cm (batas aturan QA/QC Q03) dianggap ganda. Bawaannya titik yang diukur lebih dulu dipakai.
--   2. Titik mentah tidak pernah dihapus. Yang berkurang hanya versi hasil olah.
--   3. Titik kontrol, kode garis, dan titik yang nomornya ada di titik rencana tidak pernah dihapus otomatis.
--   4. Data Processing dan Section Head dikabari, lalu bisa memilih titik lain atau memakai semuanya.
--   Aman dijalankan ulang.
-- =====================================================================
begin;
create function pg_temp.tambal(p_fungsi text, p text[]) returns void language plpgsql as $f$ declare d text := pg_get_functiondef(p_fungsi::regprocedure); i int; begin
  for i in 1 .. cardinality(p) by 2 loop if position(p[i + 1] in d) > 0 then continue; end if; if position(p[i] in d) = 0 then raise exception '% berbeda dari yang diperkirakan: %', p_fungsi, left(p[i], 90); end if; d := replace(d, p[i], p[i + 1]); end loop; execute d; end $f$;
create table if not exists titik_ganda_pilih (point_id bigint primary key references survey_points(id) on delete cascade, file_id uuid not null references survey_files(id) on delete cascade, pakai boolean not null, oleh uuid references profiles(id) on delete set null, pada timestamptz not null default now());
comment on table titik_ganda_pilih is 'Pilihan orang atas titik ganda di berkas mentah: dipakai atau tidak di hasil olah (v3.42.1). Tanpa baris berarti mengikuti bawaan: yang diukur lebih dulu dipakai';
create index if not exists ix_titik_ganda_pilih_file on titik_ganda_pilih (file_id); create index if not exists ix_titik_ganda_pilih_oleh on titik_ganda_pilih (oleh);
alter table titik_ganda_pilih enable row level security; revoke all on titik_ganda_pilih from anon, authenticated;
do $$ begin if not exists (select 1 from pg_trigger where tgrelid = 'titik_ganda_pilih'::regclass and tgname = 'trg_audit') then create trigger trg_audit after insert or update or delete on titik_ganda_pilih for each row execute function audit_trigger(); end if; end $$;

create or replace function titik_ganda(p_file uuid) returns table (id bigint, grup int, urut int, no text, kode text, e double precision, n double precision, z double precision, pakai boolean) language sql stable security definer set search_path = public as $f$
  with t as (select coalesce((select (params->>'tol_m')::float8 from qaqc_rules where code = 'Q03_DUP_COORD'), 0.02) tol), f as (select assignment_id from survey_files where survey_files.id = p_file),
    ren as (select distinct pt_key(s.point_no) k from survey_points s join survey_files r on r.id = s.file_id where r.assignment_id = (select assignment_id from f) and r.peran = 'rencana' and pt_key(s.point_no) <> ''),
    a as (select s.id, s.point_no, lower(coalesce(s.code, '')) kd, s.easting, s.northing, s.elevation, row_number() over (partition by s.point_no, s.easting, s.northing, s.elevation, s.code order by s.id) kembar from survey_points s left join survey_code_dictionary d on d.code = code_base(s.code)
      where s.file_id = p_file and s.easting is not null and s.northing is not null and coalesce(code_base(s.code), '') not in ('bm', 'bmc', 'tbm', 'cp', 'gcp', 'chk') and coalesce(d.geom_type, 'point') = 'point' and coalesce(d.surface, '') <> 'breakline' and not exists (select 1 from ren where k = pt_key(s.point_no))),
    c as (select a.*, st_clusterdbscan(st_makepoint(a.easting, a.northing), (select tol from t), 2) over (partition by a.kd) cl from a where kembar = 1),
    g as (select c.*, dense_rank() over (order by kd, cl) gr, row_number() over (partition by kd, cl order by c.id) ur from c where cl is not null)
  select g.id, g.gr::int, g.ur::int, g.point_no, g.kd, g.easting, g.northing, g.elevation, coalesce(p.pakai, g.ur = 1) from g left join titik_ganda_pilih p on p.point_id = g.id order by 2, 3 $f$;
comment on function titik_ganda(uuid) is 'Kelompok titik ganda satu berkas mentah beserta titik yang dipakai (v3.42.1)';
-- ringkasan untuk mesin olah: jumlah yang tidak dipakai, yang tingginya berbeda lebih dari 5 cm, dan sidik pilihannya
create or replace function titik_ganda_ringkas(p_file uuid) returns jsonb language sql stable security definer set search_path = public as $f$
  with g as (select * from titik_ganda(p_file)) select jsonb_build_object('ada', count(*), 'buang', count(*) filter (where not pakai), 'beda', (select count(*) from (select 1 from g group by grup having max(z) - min(z) > 0.05 and bool_or(not pakai)) x), 'sidik', coalesce(md5(string_agg(id::text, ',' order by id) filter (where not pakai)), '-')) from g $f$;
select pg_temp.tambal('create_processed_version(uuid,jsonb)', array[$a$from survey_points p where p.file_id = f.id
) s$a$, $b$from survey_points p where p.file_id = f.id and (not coalesce((p_opts->>'drop_near')::boolean, false) or p.id not in (select x.id from titik_ganda(f.id) x where not x.pakai))
) s$b$]);

create or replace function rantai_kabar_ganda(p_rantai uuid, p_buang int, p_beda int) returns void language plpgsql security definer set search_path = public as $f$ declare a assignments%rowtype; begin select x.* into a from assignments x join rantai r on r.assignment_id = x.id where r.id = p_rantai;
  perform notify_users(dp_wilayah(a.id) || array(select id from profiles where active and role in ('team_leader', 'admin')), 'jalur_ganda', 'Titik ganda tidak dipakai ' || a.job_code, p_buang || ' titik menempati tempat yang sama dengan titik lain berkode sama, jadi tidak ikut hasil olah. Yang diukur lebih dulu dipakai.' || case when p_beda > 0 then ' Di ' || p_beda || ' tempat tingginya berbeda lebih dari 5 cm, sebaiknya diperiksa.' else '' end || ' Buka job ini untuk memilih titik lain. Data mentah tidak berubah.', a.id); end $f$;
create or replace function titik_ganda_daftar(p_job uuid) returns jsonb language plpgsql stable security definer set search_path = public as $f$ begin if not can_see_assignment(p_job) then raise exception 'Job tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('berkas', b.file_name, 'grup', g.grup, 'titik', g.t) order by b.uploaded_at, g.grup), '[]') from rantai_berkas(p_job) b cross join lateral (select q.grup, jsonb_agg(jsonb_build_object('id', q.id, 'no', q.no, 'kode', q.kode, 'e', q.e, 'n', q.n, 'z', q.z, 'pakai', q.pakai) order by q.urut) t from titik_ganda(b.id) q group by q.grup) g); end $f$;
-- p_pilih: [{"id": titik, "pakai": true}]. Titik yang tidak disebut tetap seperti sebelumnya
create or replace function titik_ganda_atur(p_job uuid, p_pilih jsonb) returns uuid language plpgsql security definer set search_path = public as $f$ declare n int; begin perform wajib_hak('olah_data');
  if not can_see_assignment(p_job) or not (is_section_head() or has_role('data_processor')) then raise exception 'Titik ganda diatur Data Processing di wilayah kerjanya atau Section Head.'; end if; if jsonb_typeof(p_pilih) is distinct from 'array' or jsonb_array_length(p_pilih) = 0 then raise exception 'Belum ada pilihan.'; end if;
  if exists (select 1 from processing_reports where assignment_id = p_job and status in ('submitted', 'approved')) then raise exception 'Laporan job ini sudah dikirim. Minta Section Head mengembalikannya dulu.'; end if;
  insert into titik_ganda_pilih (point_id, file_id, pakai, oleh, pada) select g.id, b.id, (x->>'pakai')::boolean, auth.uid(), now() from jsonb_array_elements(p_pilih) x join survey_points s on s.id = (x->>'id')::bigint join rantai_berkas(p_job) b on b.id = s.file_id join lateral titik_ganda(b.id) g on g.id = s.id where g.pakai is distinct from (x->>'pakai')::boolean
    on conflict (point_id) do update set pakai = excluded.pakai, oleh = excluded.oleh, pada = excluded.pada ; get diagnostics n = row_count;
  if exists (select 1 from rantai_berkas(p_job) b cross join lateral titik_ganda(b.id) g group by b.id, g.grup having not bool_or(g.pakai)) then raise exception 'Setiap tempat harus menyisakan paling sedikit satu titik.'; end if; if n = 0 then raise exception 'Tidak ada yang berubah.'; end if;
  return rantai_ulang(p_job, 'qaqc', case when exists (select 1 from rantai r join rantai_langkah l on l.rantai_id = r.id where r.assignment_id = p_job and r.status = 'berhenti' and l.jenis = 'baca' and l.status = 'gagal') then '{"alasan": "Titik ganda dipilih"}'::jsonb else '{}'::jsonb end); end $f$;
do $$ declare f text; begin
  foreach f in array array['titik_ganda(uuid)', 'titik_ganda_ringkas(uuid)', 'rantai_kabar_ganda(uuid,int,int)'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['titik_ganda_daftar(uuid)', 'titik_ganda_atur(uuid,jsonb)'] loop execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop; end $$;
select catat_migrasi(112, '112_v3421.sql', null, 'Titik ganda: satu dipakai, dengan kabar dan pilihan');
notify pgrst, 'reload schema';
commit;
