-- =====================================================================
-- LGIP v2.9.0 — fondasi skema: buku migrasi, tahap baku, peristiwa job, indeks kunci asing, kamus data
--   1. skema_migrasi : buku catatan skrip yang sudah dijalankan, dengan sidik (sha256) tiap skrip.
--   2. skema_sidik() : sidik skema (tabel, kolom, fungsi, aturan akses) untuk mencocokkan produksi dengan repo.
--   3. ref_tahap     : satu daftar tahap baku alur kerja, dipetakan ke langkah aplikasi dan kode ref_job_status.
--   4. job_peristiwa : catatan setiap perpindahan tahap job. Berjalan di samping sistem lama; tidak mengubah cara
--                      Portal dan Android membaca status. Bila pencatatan gagal, pekerjaan tetap berjalan.
--   5. Indeks untuk kunci asing yang belum berindeks.
--   6. Kamus data: arti tiap tabel dan kolom sebagai komentar database, dibaca Portal lewat kamus_data().
-- Tidak mengubah atau menghapus data yang ada. Aman dijalankan berulang.
-- Disusun oleh alat/buat_290.py dari skema hasil skrip 01 sampai 57.
-- =====================================================================

-- ---------- 1. buku migrasi ----------
create table if not exists skema_migrasi (nomor int primary key, berkas text not null unique, sha256 text, dijalankan_at timestamptz, oleh text, catatan text);
alter table skema_migrasi enable row level security;
drop policy if exists skema_migrasi_baca on skema_migrasi; create policy skema_migrasi_baca on skema_migrasi for select using ((select is_section_head()));
revoke all on skema_migrasi from anon; revoke insert, update, delete on skema_migrasi from authenticated;
create or replace function catat_migrasi(p_nomor int, p_berkas text, p_sha256 text, p_catatan text default null) returns void language sql security definer set search_path = public as $$
  insert into skema_migrasi (nomor, berkas, sha256, dijalankan_at, oleh, catatan) values (p_nomor, p_berkas, p_sha256, now(), coalesce(current_setting('request.jwt.claim.email', true), session_user), p_catatan)
  on conflict (nomor) do update set berkas = excluded.berkas, sha256 = excluded.sha256, dijalankan_at = excluded.dijalankan_at, oleh = excluded.oleh, catatan = coalesce(excluded.catatan, skema_migrasi.catatan) $$;
revoke all on function catat_migrasi(int, text, text, text) from public, anon, authenticated;
-- skrip yang dijalankan sebelum buku ini ada: dicatat tanpa waktu, dengan sidik berkas di repo
insert into skema_migrasi (nomor, berkas, sha256, catatan) values
  (1, '01_schema.sql', '56019c2eb811ac567e526161b41b0e0a015cea0e1e4ac37b122d088497118f36', 'dijalankan sebelum buku migrasi ada'),
  (2, '02_security.sql', '995faa51036fac0c29af0d7b907f3a0b5a7770330bca8af51e3503898bce0944', 'dijalankan sebelum buku migrasi ada'),
  (3, '03_engine.sql', '7dd2361d04f1202c563f3526646945c968155bf6bb77bef963511482cfc511aa', 'dijalankan sebelum buku migrasi ada'),
  (4, '04_stage34.sql', 'bb48a8521de7a117fac5ff93eef22d4e2f68fa1db24a0d5e54fde3bbc0a2e1ea', 'dijalankan sebelum buku migrasi ada'),
  (5, '05_v030.sql', 'dac3a0cfc74a9ad7f52983b2411efe451b7008e0cc89d6694453b44a9cdbbedd', 'dijalankan sebelum buku migrasi ada'),
  (7, '07_v040.sql', '9187426c949eb285d8eeaa7436928263392bf9c8946177a465e7b54d331bd3a4', 'dijalankan sebelum buku migrasi ada'),
  (8, '08_v041.sql', '95943da8fe3e002d79d27e09bc935b18372be3a85decc8fa4f9f70bb03035689', 'dijalankan sebelum buku migrasi ada'),
  (9, '09_v043.sql', '2079bcb252aa6fbd76b8af50d2d219292a0f90c59868f65c53a2d6ff5de20daa', 'dijalankan sebelum buku migrasi ada'),
  (10, '10_v045.sql', '0eabef2ac204efca98d28a1edcc189bc062107884ed3417fa92f8b372d17f825', 'dijalankan sebelum buku migrasi ada'),
  (12, '12_v046.sql', '7c6defadfcbb6a86adc5e671223c6848bdf41d003b3fd5b5cb997783f3d877c0', 'dijalankan sebelum buku migrasi ada'),
  (13, '13_v048.sql', 'c0a774aefa630f87e2b476ca29df04d7789b9021a93f46613515822e31ccfc53', 'dijalankan sebelum buku migrasi ada'),
  (14, '14_v048_cepat.sql', 'b9c3ec6bb5c4e0fb299b1d3b5d5ac7c7a494057da9492a8ec1603f63b1adf8f0', 'dijalankan sebelum buku migrasi ada'),
  (15, '15_v049.sql', 'a1d4bacc654e9fa780e2e36d0c414377361b17cb1a35e2cb4e3714dadccb1128', 'dijalankan sebelum buku migrasi ada'),
  (16, '16_v050.sql', '97807adede91524ab53b0bdbd0dff6dc9387abae5dce15b1bd9b6c52a60abf50', 'dijalankan sebelum buku migrasi ada'),
  (17, '17_v051.sql', 'fce98b8953e766b40837610268a29c568f36c32adbdb4d34e9a67c5e4532ef35', 'dijalankan sebelum buku migrasi ada'),
  (18, '18_v052.sql', 'bab2892be5f307ef5fcc6e8c99200fa8682695f46045a13c0edf6ca87ee1382f', 'dijalankan sebelum buku migrasi ada'),
  (19, '19_v060.sql', '587f95aa272b3ceb830342e4533cd1a854e8fa0996055077d5d509f79c6ac9d1', 'dijalankan sebelum buku migrasi ada'),
  (20, '20_v061.sql', 'ba332ec3595f0dc2f5a8b654075d52a0bbfe6de5a2b4af689bf2ed7d52b042c1', 'dijalankan sebelum buku migrasi ada'),
  (21, '21_v062.sql', 'dc0eef51417dec1b8e197fc4e74ad30f29351c186c8b2f2480e72d563f0943ec', 'dijalankan sebelum buku migrasi ada'),
  (22, '22_v080.sql', '4e0e5bc53d3aa28975a2e19653b93972cc30e0ce19144f8d30f752c787c41f40', 'dijalankan sebelum buku migrasi ada'),
  (23, '23_v081.sql', 'd584942a9658dd18c98a9dac428d155ed5b75a4dbaccea00446f4a2b3582e94e', 'dijalankan sebelum buku migrasi ada'),
  (24, '24_v082.sql', 'a6082b8bc3ef7fad435ffe5db1161f7a3785dcfe749efa53fb43ac7ac3c93e8a', 'dijalankan sebelum buku migrasi ada'),
  (25, '25_v083.sql', '66d671aeb5698d29b9dcc02c6ccf9f06dcae08c2facbe06fb414862e6d16b5e4', 'dijalankan sebelum buku migrasi ada'),
  (26, '26_v084.sql', '76ee48edda73c066f6b62482e3b0f94f123cd12fda9f026cf4915f4b6753bb90', 'dijalankan sebelum buku migrasi ada'),
  (27, '27_v090.sql', '797a2c60c8e8257f0c8ec3daa44839a1895a14dc747799191c0d37780ed603df', 'dijalankan sebelum buku migrasi ada'),
  (28, '28_v091.sql', '30cc69f09ba7c7955292c0fbf08c7ecef7f6103ea031dd5cb7566bc459807581', 'dijalankan sebelum buku migrasi ada'),
  (29, '29_uji.sql', '8b0c0d3f13376299b918c68989f7b33101fefea4c6e81cb80b83ed1783296d30', 'dijalankan sebelum buku migrasi ada'),
  (30, '30_v100.sql', '2c6e1e68638c7c801c91365e8b1c3de91e6ca3a238f89f5712ec3a6b8ed37f3c', 'dijalankan sebelum buku migrasi ada'),
  (31, '31_v110.sql', 'b73bb9d24844732b13dd7e3143ecc9744ce50c0861ad27cc7fdd6f329b7d9954', 'dijalankan sebelum buku migrasi ada'),
  (32, '32_v120.sql', '9391c11a6b8866f24e89ccc0e96910e3b576ed2e19776607f8ccf51496b85e2b', 'dijalankan sebelum buku migrasi ada'),
  (33, '33_v121.sql', '3ed816d55c9dcef2804873bfcaa0d78880462ece444d8535ca2bf15eee7f2b71', 'dijalankan sebelum buku migrasi ada'),
  (34, '34_v130.sql', '5c92938448f185e11370e6346b2581a7493488941d413f44fd1e9639271faadd', 'dijalankan sebelum buku migrasi ada'),
  (35, '35_v131.sql', '5757f5f4213ee62b6bd7de7080c6eb4a877cfbc725cfe283ab9fa935394e4e78', 'dijalankan sebelum buku migrasi ada'),
  (36, '36_v140.sql', '538bd364cf2b0c930d1d7dd68063bbd0a969650a865bdb2632772b0e6caa05a1', 'dijalankan sebelum buku migrasi ada'),
  (37, '37_v150.sql', 'ed64545098068b3feb4564b7e0bf69abab276dde8e10626913c2f9f6bd36620b', 'dijalankan sebelum buku migrasi ada'),
  (38, '38_v160.sql', 'ae13ca7f8dee63ad9f007404504cd07dcb7cb6da64410cd811f15fd79a9fe60a', 'dijalankan sebelum buku migrasi ada'),
  (39, '39_v170.sql', 'f96b5f2a43bdcd57ec378175a836327c2930f949b0b8fbaad44814f67d602eaf', 'dijalankan sebelum buku migrasi ada'),
  (40, '40_v180.sql', '90a7ab285ea6b8efc29fc651a4bf4d576db969e16b7f00d70f12f8ffe97fdedf', 'dijalankan sebelum buku migrasi ada'),
  (41, '41_v190.sql', '8344ffb805ab3806b9a81d5ff9db543a821d37c220e3833c6bd4fbd068262c54', 'dijalankan sebelum buku migrasi ada'),
  (42, '42_v200.sql', '40be53c11f706028bfa477ed7b45ed8055574fefc912061429bc4549c3fb7abd', 'dijalankan sebelum buku migrasi ada'),
  (43, '43_v210.sql', 'd3aac16f5920b3fc1d24f00faa2bbe89b408b859736b3394f7b1b042192a99ac', 'dijalankan sebelum buku migrasi ada'),
  (44, '44_v220.sql', '8b5634ffdee27de0b8a00da3a291a346e215f90d8f4b17297d96e70a04d9cac4', 'dijalankan sebelum buku migrasi ada'),
  (45, '45_v220_akses.sql', '8ae4f0a30c2c9a1ffc0b45e40eb5c938654b5c040bec8d62859a7aa6e4085ef7', 'dijalankan sebelum buku migrasi ada'),
  (46, '46_v230.sql', '19ef7b8d2cdf1f7da4a889e932a00a9b7732ebbfe08e7b13fe4bd11721d58e30', 'dijalankan sebelum buku migrasi ada'),
  (47, '47_v240.sql', 'b5b418d7b31a06f6d3c72e62cfb9040fe0a1c3b8972303eff95665582686659a', 'dijalankan sebelum buku migrasi ada'),
  (48, '48_v241.sql', 'fadca6775916aaaeb9f64f4474bf3edbe982bcdfc922397cce844459b48028cb', 'dijalankan sebelum buku migrasi ada'),
  (49, '49_v260.sql', '012d3b5aaae0f0964f5a9e4c38a60f125e6b5b490127d3be83c7354d2e7389c7', 'dijalankan sebelum buku migrasi ada'),
  (50, '50_v270.sql', 'f847936dc847184e0a4d8dc55da9f6f9c90eb90ad7fb4bdd435d32bd94b35983', 'dijalankan sebelum buku migrasi ada'),
  (51, '51_v271.sql', 'e2b26cf02cd40760b10ceef5ebecffe8dd2ca2782ff741f26991a598619246b4', 'dijalankan sebelum buku migrasi ada'),
  (52, '52_v272.sql', 'ee8f6ea2c7a033f2d7a97af19ffbbed7f541705e8d6dc4afd8b050b893a536b0', 'dijalankan sebelum buku migrasi ada'),
  (54, '54_v281.sql', '314614c744a72c0ae3ba791ea01c58736caaa8871a9b66c4dd994e1525c50cfa', 'dijalankan sebelum buku migrasi ada'),
  (55, '55_v282.sql', '03195d391eaa3e116919c0ca300c3ca0979aae940c67da0a4897cd60082edf6f', 'dijalankan sebelum buku migrasi ada'),
  (56, '56_v283.sql', 'b80ffadd528ac501637a44827cf84cd7c8f38213aa92fa90a01f1105c6ee689f', 'dijalankan sebelum buku migrasi ada'),
  (57, '57_v284.sql', 'e1afd4aac3f3143121d67a951ab7aeed461c81daefee2f23061a7666f02b0b88', 'dijalankan sebelum buku migrasi ada')
on conflict (nomor) do nothing;

-- ---------- 2. sidik skema ----------
create or replace function skema_sidik() returns jsonb language sql stable security definer set search_path = public as $$
  with ext as (select objid from pg_depend where deptype = 'e'),
  kol as (select c.table_name || '.' || c.column_name || ':' || c.udt_name || ':' || c.is_nullable as x from information_schema.columns c join pg_tables t on t.schemaname = 'public' and t.tablename = c.table_name where c.table_schema = 'public' and c.table_name <> 'spatial_ref_sys'),
  fn as (select p.proname || '(' || pg_get_function_identity_arguments(p.oid) || '):' || md5(p.prosrc) || ':' || p.prosecdef as x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.oid not in (select objid from ext)),
  pol as (select tablename || '.' || policyname || ':' || cmd || ':' || md5(coalesce(qual, '') || '|' || coalesce(with_check, '')) as x from pg_policies where schemaname = 'public'),
  pem as (select c.relname || '.' || t.tgname as x from pg_trigger t join pg_class c on c.oid = t.tgrelid where not t.tgisinternal and c.relnamespace = 'public'::regnamespace),
  vw as (select viewname || ':' || md5(definition) as x from pg_views where schemaname = 'public' and viewname not in ('geometry_columns','geography_columns','raster_columns','raster_overviews'))
  select jsonb_build_object(
    'tabel', (select count(*) from pg_tables where schemaname = 'public' and tablename <> 'spatial_ref_sys'), 'kolom', (select count(*) from kol), 'sidik_kolom', (select md5(string_agg(x, ',' order by x)) from kol),
    'fungsi', (select count(*) from fn), 'sidik_fungsi', (select md5(string_agg(x, ',' order by x)) from fn),
    'aturan_akses', (select count(*) from pol), 'sidik_aturan_akses', (select md5(string_agg(x, ',' order by x)) from pol),
    'pemicu', (select count(*) from pem), 'sidik_pemicu', (select md5(string_agg(x, ',' order by x)) from pem),
    'view', (select count(*) from vw), 'sidik_view', (select md5(string_agg(x, ',' order by x)) from vw),
    'tabel_tanpa_rls', (select count(*) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and not c.relrowsecurity and c.relname <> 'spatial_ref_sys')) $$;
revoke all on function skema_sidik() from public, anon, authenticated;

-- ---------- 3. tahap baku ----------
create table if not exists ref_tahap (kode text primary key, urut int not null, nama text not null, pelaku text not null, langkah text[] not null default '{}', status_kode text references ref_job_status(code), aktif boolean not null default true);
alter table ref_tahap enable row level security;
drop policy if exists ref_tahap_baca on ref_tahap; create policy ref_tahap_baca on ref_tahap for select using ((select my_role()) is not null);
drop policy if exists ref_tahap_tulis on ref_tahap; create policy ref_tahap_tulis on ref_tahap for all using ((select is_section_head())) with check ((select is_section_head()));
revoke all on ref_tahap from anon;
insert into ref_tahap (kode, urut, nama, pelaku, langkah, status_kode) values
  ('usul', 1, 'Usulan job', 'Section Head', '{sh_usulan}', (select code from ref_job_status where code = '00')),
  ('terima', 2, 'Menunggu diterima PIC', 'PIC Surveyor', '{pic_terima}', (select code from ref_job_status where code = '10')),
  ('ukur', 3, 'Pengukuran di lapangan', 'PIC Surveyor', '{pic_ukur}', (select code from ref_job_status where code = '30')),
  ('kirim', 4, 'Menunggu kiriman data', 'PIC Surveyor', '{pic_kirim,pic_ulang}', (select code from ref_job_status where code = '30')),
  ('masuk', 5, 'Data diterima dan diperiksa', 'Data Processing', '{dp_terima,dp_cek}', (select code from ref_job_status where code = '40')),
  ('olah', 6, 'Olah data dan QA/QC', 'Data Processing', '{dp_olah,dp_perbaiki,dp_kerja}', (select code from ref_job_status where code = '50')),
  ('tinjau', 7, 'Tinjauan hasil', 'Section Head', '{sh_olah,dp_ajukan}', (select code from ref_job_status where code = '60')),
  ('tutup', 8, 'Persetujuan selesai', 'PIC, lalu Section Head', '{pic_ajukan,sh_selesai}', (select code from ref_job_status where code = '60')),
  ('terbit', 9, 'Publikasi ke Repository', 'Data Processing', '{dp_publish}', (select code from ref_job_status where code = '70')),
  ('selesai', 10, 'Selesai dan terarsip', 'Sistem', '{selesai}', (select code from ref_job_status where code = '80')),
  ('tahan', 90, 'Ditahan', 'PIC Surveyor', '{pic_hold}', (select code from ref_job_status where code = '90')),
  ('batal', 99, 'Dibatalkan', 'Section Head', '{batal}', (select code from ref_job_status where code = '99'))
on conflict (kode) do nothing;
create or replace function tahap_dari_langkah(p_langkah text) returns text language sql stable set search_path = public as $$ select kode from ref_tahap where p_langkah = any(langkah) order by urut limit 1 $$;
revoke all on function tahap_dari_langkah(text) from public, anon; grant execute on function tahap_dari_langkah(text) to authenticated;

-- ---------- 4. peristiwa job ----------
create table if not exists job_peristiwa (id bigint generated always as identity primary key, assignment_id uuid not null references assignments(id) on delete cascade,
  at timestamptz not null default now(), oleh uuid, dari_tahap text, ke_tahap text, dari_langkah text, ke_langkah text not null, sumber text not null default 'sistem', catatan text);
create index if not exists ix_job_peristiwa_job on job_peristiwa (assignment_id, at);
create index if not exists ix_job_peristiwa_tahap on job_peristiwa (ke_tahap, at);
alter table job_peristiwa enable row level security;
drop policy if exists job_peristiwa_baca on job_peristiwa; create policy job_peristiwa_baca on job_peristiwa for select using ((select my_role()) is not null and can_see_assignment(assignment_id));
revoke all on job_peristiwa from anon; revoke insert, update, delete on job_peristiwa from authenticated;

-- mencatat perpindahan langkah satu job; tidak pernah menggagalkan pekerjaan yang memicunya
create or replace function catat_peristiwa(p_job uuid, p_sumber text default 'sistem') returns void language plpgsql security definer set search_path = public as $$
declare v_baru text; v_lama record;
begin
  if p_job is null then return; end if;
  select coalesce(b.step, case when a.status::text = 'cancelled' or a.job_approval::text = 'rejected' then 'batal' when a.status::text = 'approved' then 'selesai' end) into v_baru
    from assignments a left join v_job_board b on b.id = a.id where a.id = p_job;
  if v_baru is null then return; end if;
  select ke_langkah, ke_tahap into v_lama from job_peristiwa where assignment_id = p_job order by id desc limit 1;
  if v_lama.ke_langkah is not distinct from v_baru then return; end if;
  insert into job_peristiwa (assignment_id, oleh, dari_tahap, ke_tahap, dari_langkah, ke_langkah, sumber)
  values (p_job, auth.uid(), v_lama.ke_tahap, tahap_dari_langkah(v_baru), v_lama.ke_langkah, v_baru, p_sumber);
exception when others then
  raise warning 'catat_peristiwa(%) dilewati: %', p_job, sqlerrm;
end $$;
revoke all on function catat_peristiwa(uuid, text) from public, anon, authenticated;

create or replace function trg_peristiwa() returns trigger language plpgsql security definer set search_path = public as $$
declare r jsonb := to_jsonb(case when tg_op = 'DELETE' then old else new end);
begin
  begin
    if tg_table_name = 'assignments' then
      if tg_op <> 'DELETE' then perform catat_peristiwa((r->>'id')::uuid, tg_table_name); end if;
    else
      perform catat_peristiwa(nullif(r->>'assignment_id', '')::uuid, tg_table_name);
    end if;
  exception when others then
    raise warning 'trg_peristiwa pada % dilewati: %', tg_table_name, sqlerrm;
  end;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;
revoke all on function trg_peristiwa() from public, anon, authenticated;
do $$ declare t text; begin
  foreach t in array array['assignments','data_handovers','processing_reports','field_reports','approvals'] loop
    if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = t and column_name = case when t = 'assignments' then 'id' else 'assignment_id' end) then
      execute format('drop trigger if exists trg_zzzzz_peristiwa on %I', t);
      execute format('create trigger trg_zzzzz_peristiwa after insert or update or delete on %I for each row execute function trg_peristiwa()', t);
    end if;
  end loop; end $$;

-- keadaan awal: satu peristiwa untuk tiap job yang belum punya catatan
insert into job_peristiwa (assignment_id, at, ke_tahap, ke_langkah, sumber, catatan)
select a.id, now(), tahap_dari_langkah(x.s), x.s, 'awal', 'Keadaan saat pencatatan peristiwa mulai dipasang'
from assignments a left join v_job_board b on b.id = a.id
cross join lateral (select coalesce(b.step, case when a.status::text = 'cancelled' or a.job_approval::text = 'rejected' then 'batal' when a.status::text = 'approved' then 'selesai' end) as s) x
where x.s is not null and not exists (select 1 from job_peristiwa p where p.assignment_id = a.id);

-- lama tiap tahap, dihitung dari peristiwa
create or replace view v_job_lama_tahap with (security_invoker = true) as
select p.assignment_id, p.ke_tahap as tahap, t.nama as nama_tahap, t.urut, p.at as mulai, lead(p.at) over w as selesai,
       round((extract(epoch from coalesce(lead(p.at) over w, now()) - p.at) / 3600)::numeric, 1) as jam, lead(p.at) over w is null as sedang_berjalan, p.sumber
from job_peristiwa p left join ref_tahap t on t.kode = p.ke_tahap window w as (partition by p.assignment_id order by p.id);
revoke all on v_job_lama_tahap from anon;

create or replace function riwayat_tahap(p_job uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select case when can_see_assignment(p_job) then coalesce((select jsonb_agg(to_jsonb(x) - 'id' order by x.id) from (
      select p.id, p.at, p.ke_tahap as tahap, coalesce(t.nama, p.ke_langkah) as nama, t.pelaku, p.ke_langkah as langkah, f.full_name as oleh, p.sumber,
             round((extract(epoch from coalesce(lead(p.at) over (order by p.id), now()) - p.at) / 3600)::numeric, 1) as jam
      from job_peristiwa p left join ref_tahap t on t.kode = p.ke_tahap left join profiles f on f.id = p.oleh where p.assignment_id = p_job) x), '[]') end $$;
revoke all on function riwayat_tahap(uuid) from public, anon; grant execute on function riwayat_tahap(uuid) to authenticated;

-- ---------- 5. indeks untuk 135 kunci asing yang belum berindeks ----------
create index if not exists ix_alert_actions_actor on alert_actions (actor);
create index if not exists ix_alert_actions_alert_id on alert_actions (alert_id);
create index if not exists ix_alerts_acknowledged_by on alerts (acknowledged_by);
create index if not exists ix_alerts_region_id on alerts (region_id);
create index if not exists ix_alerts_responsible_id on alerts (responsible_id);
create index if not exists ix_alerts_rule_code on alerts (rule_code);
create index if not exists ix_analysis_runs_project_id on analysis_runs (project_id);
create index if not exists ix_analysis_runs_run_by on analysis_runs (run_by);
create index if not exists ix_approvals_decided_by on approvals (decided_by);
create index if not exists ix_arsip_job_region_id on arsip_job (region_id);
create index if not exists ix_assignment_rotations_new_pic on assignment_rotations (new_pic);
create index if not exists ix_assignment_rotations_old_pic on assignment_rotations (old_pic);
create index if not exists ix_assignment_rotations_rotated_by on assignment_rotations (rotated_by);
create index if not exists ix_assignments_accepted_by on assignments (accepted_by);
create index if not exists ix_assignments_assigned_by on assignments (assigned_by);
create index if not exists ix_assignments_batal_oleh on assignments (batal_oleh);
create index if not exists ix_assignments_hold_by on assignments (hold_by);
create index if not exists ix_assignments_job_decided_by on assignments (job_decided_by);
create index if not exists ix_assignments_lanjutan_dari on assignments (lanjutan_dari);
create index if not exists ix_assignments_location_id on assignments (location_id);
create index if not exists ix_ba_terbit_ditarik_oleh on ba_terbit (ditarik_oleh);
create index if not exists ix_ba_terbit_oleh on ba_terbit (oleh);
create index if not exists ix_cek_lokal_oleh on cek_lokal (oleh);
create index if not exists ix_change_requests_decided_by on change_requests (decided_by);
create index if not exists ix_change_requests_region_id on change_requests (region_id);
create index if not exists ix_change_requests_requested_by on change_requests (requested_by);
create index if not exists ix_chat_messages_user_id on chat_messages (user_id);
create index if not exists ix_data_handovers_from_user on data_handovers (from_user);
create index if not exists ix_data_handovers_received_by on data_handovers (received_by);
create index if not exists ix_data_lama_ditarik_oleh on data_lama (ditarik_oleh);
create index if not exists ix_data_lama_oleh on data_lama (oleh);
create index if not exists ix_data_lama_project_id on data_lama (project_id);
create index if not exists ix_data_lama_region_id on data_lama (region_id);
create index if not exists ix_deliverables_approved_by on deliverables (approved_by);
create index if not exists ix_deliverables_created_by on deliverables (created_by);
create index if not exists ix_deliverables_file_id on deliverables (file_id);
create index if not exists ix_deliverables_project_id on deliverables (project_id);
create index if not exists ix_dp_daily_reports_reviewed_by on dp_daily_reports (reviewed_by);
create index if not exists ix_equipment_holder_id on equipment (holder_id);
create index if not exists ix_equipment_holder_personnel_id on equipment (holder_personnel_id);
create index if not exists ix_equipment_region_id on equipment (region_id);
create index if not exists ix_equipment_calibrations_created_by on equipment_calibrations (created_by);
create index if not exists ix_equipment_calibrations_file_id on equipment_calibrations (file_id);
create index if not exists ix_equipment_transfers_from_holder on equipment_transfers (from_holder);
create index if not exists ix_equipment_transfers_from_region on equipment_transfers (from_region);
create index if not exists ix_equipment_transfers_moved_by on equipment_transfers (moved_by);
create index if not exists ix_equipment_transfers_to_holder on equipment_transfers (to_holder);
create index if not exists ix_equipment_transfers_to_region on equipment_transfers (to_region);
create index if not exists ix_equipment_usage_assignment_id on equipment_usage (assignment_id);
create index if not exists ix_equipment_usage_in_by on equipment_usage (in_by);
create index if not exists ix_equipment_usage_out_by on equipment_usage (out_by);
create index if not exists ix_equipment_usage_personnel_id on equipment_usage (personnel_id);
create index if not exists ix_field_reports_reviewed_by on field_reports (reviewed_by);
create index if not exists ix_field_reports_user_id on field_reports (user_id);
create index if not exists ix_hak_akses_kode on hak_akses (kode);
create index if not exists ix_hak_akses_oleh on hak_akses (oleh);
create index if not exists ix_instruksi_pasti_oleh on instruksi (pasti_oleh);
create index if not exists ix_izin_job_oleh on izin_job (oleh);
create index if not exists ix_job_bagian_cek_by_user on job_bagian_cek (by_user);
create index if not exists ix_job_input_asal_job on job_input (asal_job);
create index if not exists ix_job_input_file_id on job_input (file_id);
create index if not exists ix_kode_lama_oleh on kode_lama (oleh);
create index if not exists ix_leaves_created_by on leaves (created_by);
create index if not exists ix_location_scope_assigned_by on location_scope (assigned_by);
create index if not exists ix_milestones_project_id on milestones (project_id);
create index if not exists ix_pdp_lewat_oleh on pdp_lewat (oleh);
create index if not exists ix_personnel_region_id on personnel (region_id);
create index if not exists ix_personnel_supervisor_id on personnel (supervisor_id);
create index if not exists ix_processing_jobs_requested_by on processing_jobs (requested_by);
create index if not exists ix_processing_reports_project_id on processing_reports (project_id);
create index if not exists ix_processing_reports_reviewed_by on processing_reports (reviewed_by);
create index if not exists ix_processing_reports_submitted_by on processing_reports (submitted_by);
create index if not exists ix_processing_runs_input_file_id on processing_runs (input_file_id);
create index if not exists ix_processing_runs_project_id on processing_runs (project_id);
create index if not exists ix_processing_runs_run_by on processing_runs (run_by);
create index if not exists ix_profiles_region_id on profiles (region_id);
create index if not exists ix_project_members_user_id on project_members (user_id);
create index if not exists ix_projects_created_by on projects (created_by);
create index if not exists ix_projects_leader_id on projects (leader_id);
create index if not exists ix_projects_region_id on projects (region_id);
create index if not exists ix_qaqc_issues_point_id on qaqc_issues (point_id);
create index if not exists ix_qaqc_issues_rule_code on qaqc_issues (rule_code);
create index if not exists ix_qaqc_runs_run_by on qaqc_runs (run_by);
create index if not exists ix_qfield_imports_file_id on qfield_imports (file_id);
create index if not exists ix_qfield_imports_job_id on qfield_imports (job_id);
create index if not exists ix_qfield_imports_layer_id on qfield_imports (layer_id);
create index if not exists ix_qfield_imports_package_id on qfield_imports (package_id);
create index if not exists ix_qfield_imports_project_id on qfield_imports (project_id);
create index if not exists ix_qfield_packages_assignment_id on qfield_packages (assignment_id);
create index if not exists ix_qfield_packages_created_by on qfield_packages (created_by);
create index if not exists ix_qfield_packages_file_id on qfield_packages (file_id);
create index if not exists ix_qfield_packages_project_id on qfield_packages (project_id);
create index if not exists ix_ref_area_region_id on ref_area (region_id);
create index if not exists ix_ref_job_opsi_aturan_stakeout on ref_job_opsi (aturan_stakeout);
create index if not exists ix_ref_job_opsi_aturan_ukur on ref_job_opsi (aturan_ukur);
create index if not exists ix_ref_job_type_sow_code on ref_job_type (sow_code);
create index if not exists ix_ref_libur_diubah_oleh on ref_libur (diubah_oleh);
create index if not exists ix_ref_location_area_code on ref_location (area_code);
create index if not exists ix_ref_location_created_by on ref_location (created_by);
create index if not exists ix_ref_location_titik_oleh on ref_location (titik_oleh);
create index if not exists ix_software_licenses_holder_personnel_id on software_licenses (holder_personnel_id);
create index if not exists ix_software_licenses_region_id on software_licenses (region_id);
create index if not exists ix_spatial_layers_created_by on spatial_layers (created_by);
create index if not exists ix_spatial_layers_project_id on spatial_layers (project_id);
create index if not exists ix_spatial_layers_region_id on spatial_layers (region_id);
create index if not exists ix_spatial_layers_source_file_id on spatial_layers (source_file_id);
create index if not exists ix_surface_comparisons_base_surface_id on surface_comparisons (base_surface_id);
create index if not exists ix_surface_comparisons_compare_surface_id on surface_comparisons (compare_surface_id);
create index if not exists ix_surface_comparisons_job_id on surface_comparisons (job_id);
create index if not exists ix_surface_comparisons_project_id on surface_comparisons (project_id);
create index if not exists ix_surfaces_created_by on surfaces (created_by);
create index if not exists ix_surfaces_file_id on surfaces (file_id);
create index if not exists ix_surfaces_job_id on surfaces (job_id);
create index if not exists ix_survey_code_alias_code on survey_code_alias (code);
create index if not exists ix_survey_files_equipment_id on survey_files (equipment_id);
create index if not exists ix_survey_files_qa_release_by on survey_files (qa_release_by);
create index if not exists ix_survey_files_uploaded_by on survey_files (uploaded_by);
create index if not exists ix_survey_points_run_id on survey_points (run_id);
create index if not exists ix_survey_points_source_point_id on survey_points (source_point_id);
create index if not exists ix_team_changes_changed_by on team_changes (changed_by);
create index if not exists ix_team_changes_new_region on team_changes (new_region);
create index if not exists ix_team_changes_old_region on team_changes (old_region);
create index if not exists ix_titik_cek_equipment_id on titik_cek (equipment_id);
create index if not exists ix_titik_cek_oleh on titik_cek (oleh);
create index if not exists ix_titik_cek_region_id on titik_cek (region_id);
create index if not exists ix_titik_cek_titik_id on titik_cek (titik_id);
create index if not exists ix_titik_kontrol_oleh on titik_kontrol (oleh);
create index if not exists ix_usulan_job_diputus_oleh on usulan_job (diputus_oleh);
create index if not exists ix_wo_permintaan_work_order_id on wo_permintaan (work_order_id);
create index if not exists ix_work_orders_created_by on work_orders (created_by);
create index if not exists ix_work_orders_location_id on work_orders (location_id);
create index if not exists ix_work_orders_project_id on work_orders (project_id);
create index if not exists ix_work_orders_region_id on work_orders (region_id);
create index if not exists ix_work_orders_sow_code on work_orders (sow_code);
create index if not exists ix_ref_tahap_status_kode on ref_tahap (status_kode);

-- ---------- 6. kamus data: arti tabel dan kolom ----------
comment on table aktivitas is 'Catatan kegiatan harian petugas (mulai, status, selesai, kegiatan di luar job); bahan laporan harian';
comment on table alert_actions is 'Tindak lanjut atas peringatan: siapa menangani, kapan, catatan';
comment on table alert_rules is 'Aturan pembuat peringatan otomatis beserta ambang dan tingkat keparahannya';
comment on table alerts is 'Peringatan yang sedang atau pernah aktif (kalibrasi lewat, job terlambat, dan lain-lain)';
comment on table analysis_runs is 'Riwayat analisis spasial yang dijalankan dari Portal';
comment on table app_setting is 'Pengaturan aplikasi berbentuk kunci dan nilai (versi Android, sakelar aturan, detak worker)';
comment on table approvals is 'Antrean dan keputusan persetujuan Section Head';
comment on table arsip_job is 'Arsip job yang sudah selesai dan diterbitkan ke Repository';
comment on table assignment_rotations is 'Riwayat pergantian PIC atau anggota tim pada sebuah job';
comment on table assignments is 'Job: satu pekerjaan survey atau studio dari terbit sampai selesai; tabel inti alur kerja';
comment on table audit_log is 'Jejak audit: setiap perubahan data penting, nilai lama dan baru, pelaku, waktu';
comment on table ba_terbit is 'Berita acara yang sudah diterbitkan beserta nomor dan pihaknya';
comment on table cc_tautan is 'Tautan Ruang kendali hanya lihat (satu baris): kunci, status buka, jumlah dibuka';
comment on table cek_lokal is 'Hasil pemeriksaan QA/QC awal yang dijalankan di HP sebelum data dikirim';
comment on table change_requests is 'Permintaan perubahan atas data atau job yang butuh keputusan';
comment on table chat_messages is 'Pesan percakapan per job antara PIC, Data Processing dan Section Head';
comment on table chat_reads is 'Penanda pesan terakhir yang sudah dibaca tiap pengguna';
comment on table contours is 'Garis kontur hasil olah worker, per surface';
comment on table data_handovers is 'Kiriman data dari PIC ke Data Processing: dikirim, diterima, dikembalikan';
comment on table data_lama is 'Daftar pekerjaan lama (sebelum LGIP) yang datanya dimasukkan untuk QA/QC';
comment on table data_lama_berkas is 'Berkas milik pekerjaan lama';
comment on table deliverables is 'Produk akhir yang diterbitkan ke Repository (peta, DXF, LandXML, laporan)';
comment on table dp_daily_reports is 'Laporan harian Data Processing';
comment on table ekspor_koordinat is 'Catatan setiap ekspor koordinat: siapa, kapan, data apa';
comment on table equipment is 'Register instrumen survey: ID, jenis, merk, tipe, nomor seri, tim, status';
comment on table equipment_calibrations is 'Riwayat kalibrasi instrumen dan masa berlakunya';
comment on table equipment_transfers is 'Mutasi instrumen antar tim';
comment on table equipment_usage is 'Pemakaian instrumen: keluar, kembali, pemakai, job';
comment on table field_checkins is 'Kiriman lokasi petugas dari lapangan';
comment on table field_photos is 'Foto dokumentasi lapangan';
comment on table field_reports is 'Laporan lapangan per job';
comment on table hak_akses is 'Pengecualian hak akses per orang (menambah atau mencabut hak bawaan peran)';
comment on table instruksi is 'Instruksi PIC kepada asisten dan status pelaksanaannya';
comment on table izin_job is 'Izin khusus per job (mis. mulai sebelum data kerja lengkap)';
comment on table job_bagian_cek is 'Daftar periksa kelengkapan bagian kiriman data per job';
comment on table job_counter is 'Pencacah nomor urut kode job per blok dan tanggal';
comment on table job_input is 'Data kerja yang disiapkan untuk job sebelum pengukuran (batas, titik rencana, acuan)';
comment on table job_isu is 'Isu atau kendala yang dicatat pada job';
comment on table job_peristiwa is 'Peristiwa job: setiap perpindahan tahap, kapan dan oleh siapa (v2.9.0)';
comment on table kerja_libur is 'Izin bekerja pada hari libur atau akhir pekan';
comment on table kode_lama is 'Padanan kode lama ke kode baru (blok, job)';
comment on table kpi_targets is 'Target KPI per peran dan periode';
comment on table leaves is 'Cuti, izin dan sakit anggota tim';
comment on table location_scope is 'Pembagian blok ke PIC dan Data Processing (wilayah kerja)';
comment on table milestones is 'Tonggak jadwal proyek';
comment on table notifications is 'Notifikasi untuk pengguna';
comment on table pdp_lewat is 'Catatan pengecualian aturan perlindungan data pribadi yang disetujui';
comment on table personnel is 'Data personel tim (nama, jabatan, tim, tautan ke akun)';
comment on table personnel_hr is 'Data kepegawaian yang dibatasi (hanya Section Head)';
comment on table processing_jobs is 'Antrean pekerjaan worker Python beserta parameter, status dan pesan galat';
comment on table processing_reports is 'Laporan hasil olah Data Processing yang diajukan untuk ditinjau';
comment on table processing_runs is 'Riwayat tiap kali worker mengolah: masukan, keluaran, lama proses';
comment on table profiles is 'Akun pengguna: nama, peran, tim, aktif atau tidak';
comment on table project_members is 'Anggota proyek';
comment on table projects is 'Proyek: wadah job per blok; menyimpan batas dan sistem koordinat';
comment on table qaqc_issues is 'Temuan QA/QC per titik atau berkas';
comment on table qaqc_rules is 'Aturan QA/QC dan toleransinya';
comment on table qaqc_runs is 'Riwayat pemeriksaan QA/QC dan ringkasan hasilnya';
comment on table qfield_imports is 'Data lapangan QField yang diimpor';
comment on table qfield_packages is 'Paket proyek QField yang dibuat worker';
comment on table ref_area is 'Data induk kawasan';
comment on table ref_ba is 'Data induk templat berita acara per object dan sifat pekerjaan';
comment on table ref_division is 'Data induk divisi peminta pekerjaan';
comment on table ref_hak is 'Data induk hak akses dan bawaan tiap peran';
comment on table ref_job_bagian is 'Data induk bagian kiriman data yang wajib per jenis job';
comment on table ref_job_opsi is 'Data induk pilihan Klasifikasi, Type dan Object job';
comment on table ref_job_status is 'Data induk kode status job (00 sampai 99)';
comment on table ref_job_syarat is 'Data induk syarat data kerja per object dan sifat pekerjaan';
comment on table ref_job_type is 'Data induk aturan olah per jenis job: toleransi, target, keluaran';
comment on table ref_libur is 'Kalender hari libur';
comment on table ref_location is 'Data induk blok atau lokasi kerja: kode, nama, kawasan, titik dan batas';
comment on table ref_role is 'Data induk peran tim dan tanggung jawabnya';
comment on table ref_sow is 'Data induk lingkup kerja (SOW) dan pembagian tanggung jawab';
comment on table ref_tahap is 'Data induk tahap baku alur kerja job (v2.9.0)';
comment on table regions is 'Tim atau wilayah (LKC, CKR, GMTD) beserta zona UTM dan zona waktu';
comment on table skema_migrasi is 'Buku migrasi: daftar skrip database yang sudah dijalankan (v2.9.0)';
comment on table software_licenses is 'Register lisensi perangkat lunak';
comment on table spatial_features is 'Fitur spasial (titik, garis, bidang) milik sebuah layer';
comment on table spatial_layers is 'Layer peta yang diimpor atau dibuat di Portal';
comment on table surface_comparisons is 'Hasil perbandingan dua surface: volume cut dan fill';
comment on table surfaces is 'Surface (TIN) hasil olah: statistik, berkas DEM, LandXML';
comment on table survey_code_alias is 'Kode titik yang setara (ejaan lain) dengan kode baku';
comment on table survey_code_dictionary is 'Kamus kode titik ukur dan layer CAD-nya (Standar Drawing v1.1)';
comment on table survey_files is 'Berkas ukur dan berkas pendukung yang diunggah, per job';
comment on table survey_points is 'Titik ukur hasil ingest: koordinat, tinggi, kode, tahap (raw atau hasil olah)';
comment on table team_changes is 'Riwayat perubahan peran atau tim anggota';
comment on table terrain_anomalies is 'Titik tinggi yang menyimpang, ditandai saat olah terrain';
comment on table titik_berkas is 'Berkas pendukung titik kontrol (deskripsi, foto)';
comment on table titik_cek is 'Hasil pengecekan titik kontrol di lapangan';
comment on table titik_kontrol is 'Titik kontrol: BM, control point, check point beserta koordinat dan kondisinya';
comment on table usulan_job is 'Usulan job dari Data Processing yang menunggu keputusan Section Head';
comment on table versi_pakai is 'Versi aplikasi yang terakhir dipakai tiap pengguna';
comment on table wo_permintaan is 'Permintaan pekerjaan dari divisi lain lewat tautan, sebelum menjadi Work Order';
comment on table wo_tautan is 'Tautan formulir permintaan (satu baris): kunci dan status buka';
comment on table work_orders is 'Work Order: permintaan pekerjaan yang sudah diterima Section Head; induk dari job';
comment on column aktivitas.id is 'Kunci utama baris';
comment on column aktivitas.user_id is 'Akun pelaku; merujuk ke profiles';
comment on column aktivitas.assignment_id is 'Job yang dirujuk';
comment on column aktivitas.at is 'Waktu kejadian';
comment on column aktivitas.lat is 'Lintang WGS84, derajat desimal';
comment on column aktivitas.lon is 'Bujur WGS84, derajat desimal';
comment on column aktivitas.created_at is 'Waktu baris dibuat';
comment on column alert_actions.id is 'Kunci utama baris';
comment on column alert_actions.alert_id is 'merujuk ke alerts';
comment on column alert_actions.actor is 'merujuk ke profiles';
comment on column alert_actions.note is 'Catatan bebas';
comment on column alert_actions.at is 'Waktu kejadian';
comment on column alert_rules.code is 'Kode singkat yang unik';
comment on column alert_rules.name is 'Nama';
comment on column alert_rules.active is 'Masih dipakai (true) atau dinonaktifkan';
comment on column alerts.id is 'Kunci utama baris';
comment on column alerts.rule_code is 'merujuk ke alert_rules';
comment on column alerts.project_id is 'Proyek yang dirujuk';
comment on column alerts.region_id is 'Tim atau wilayah pemilik data';
comment on column alerts.responsible_id is 'merujuk ke profiles';
comment on column alerts.title is 'Judul';
comment on column alerts.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column alerts.created_at is 'Waktu baris dibuat';
comment on column alerts.acknowledged_by is 'merujuk ke profiles';
comment on column analysis_runs.id is 'Kunci utama baris';
comment on column analysis_runs.project_id is 'Proyek yang dirujuk';
comment on column analysis_runs.run_by is 'merujuk ke profiles';
comment on column analysis_runs.assignment_id is 'Job yang dirujuk';
comment on column app_setting.updated_at is 'Waktu baris terakhir diubah';
comment on column approvals.id is 'Kunci utama baris';
comment on column approvals.note is 'Catatan bebas';
comment on column approvals.decided_by is 'merujuk ke profiles';
comment on column arsip_job.assignment_id is 'Job yang dirujuk';
comment on column arsip_job.region_id is 'Tim atau wilayah pemilik data';
comment on column arsip_job.kode is 'Kode singkat yang unik';
comment on column assignment_rotations.id is 'Kunci utama baris';
comment on column assignment_rotations.assignment_id is 'Job yang dirujuk';
comment on column assignment_rotations.old_pic is 'merujuk ke profiles';
comment on column assignment_rotations.new_pic is 'merujuk ke profiles';
comment on column assignment_rotations.rotated_by is 'merujuk ke profiles';
comment on column assignments.id is 'Kunci utama baris';
comment on column assignments.project_id is 'Proyek yang dirujuk';
comment on column assignments.title is 'Judul';
comment on column assignments.assigned_to is 'merujuk ke profiles';
comment on column assignments.assigned_by is 'merujuk ke profiles';
comment on column assignments.work_date is 'Tanggal mulai kerja';
comment on column assignments.due_date is 'Tenggat';
comment on column assignments.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column assignments.created_at is 'Waktu baris dibuat';
comment on column assignments.updated_at is 'Waktu baris terakhir diubah';
comment on column assignments.work_order_id is 'Work Order induk';
comment on column assignments.job_decided_by is 'merujuk ke profiles';
comment on column assignments.accepted_by is 'merujuk ke profiles';
comment on column assignments.sow_code is 'merujuk ke ref_sow';
comment on column assignments.hold_by is 'merujuk ke profiles';
comment on column assignments.location_id is 'Blok atau lokasi kerja';
comment on column assignments.lanjutan_dari is 'merujuk ke assignments';
comment on column assignments.batal_oleh is 'merujuk ke profiles';
comment on column audit_log.id is 'Kunci utama baris';
comment on column audit_log.at is 'Waktu kejadian';
comment on column ba_terbit.kode is 'Kode singkat yang unik';
comment on column ba_terbit.assignment_id is 'Job yang dirujuk';
comment on column ba_terbit.oleh is 'Akun pelaku; merujuk ke profiles';
comment on column ba_terbit.at is 'Waktu kejadian';
comment on column ba_terbit.ditarik_oleh is 'merujuk ke profiles';
comment on column cc_tautan.id is 'Kunci utama baris';
comment on column cc_tautan.aktif is 'Masih dipakai (true) atau dinonaktifkan';
comment on column cc_tautan.oleh is 'Akun pelaku';
comment on column cek_lokal.id is 'Kunci utama baris';
comment on column cek_lokal.assignment_id is 'Job yang dirujuk';
comment on column cek_lokal.catatan is 'Catatan bebas';
comment on column cek_lokal.oleh is 'Akun pelaku; merujuk ke profiles';
comment on column cek_lokal.at is 'Waktu kejadian';
comment on column change_requests.id is 'Kunci utama baris';
comment on column change_requests.region_id is 'Tim atau wilayah pemilik data';
comment on column change_requests.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column change_requests.requested_by is 'merujuk ke profiles';
comment on column change_requests.decided_by is 'merujuk ke profiles';
comment on column chat_messages.id is 'Kunci utama baris';
comment on column chat_messages.assignment_id is 'Job yang dirujuk';
comment on column chat_messages.region_id is 'Tim atau wilayah pemilik data';
comment on column chat_messages.user_id is 'Akun pelaku; merujuk ke profiles';
comment on column chat_messages.created_at is 'Waktu baris dibuat';
comment on column chat_messages.pic_id is 'merujuk ke profiles';
comment on column chat_reads.user_id is 'Akun pelaku; merujuk ke profiles';
comment on column contours.id is 'Kunci utama baris';
comment on column contours.surface_id is 'Surface yang dirujuk';
comment on column contours.geom is 'Geometri PostGIS';
comment on column data_handovers.id is 'Kunci utama baris';
comment on column data_handovers.assignment_id is 'Job yang dirujuk';
comment on column data_handovers.project_id is 'Proyek yang dirujuk';
comment on column data_handovers.from_user is 'merujuk ke profiles';
comment on column data_handovers.to_user is 'merujuk ke profiles';
comment on column data_handovers.note is 'Catatan bebas';
comment on column data_handovers.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column data_handovers.received_by is 'merujuk ke profiles';
comment on column data_handovers.created_at is 'Waktu baris dibuat';
comment on column data_lama.id is 'Kunci utama baris';
comment on column data_lama.kode is 'Kode singkat yang unik';
comment on column data_lama.region_id is 'Tim atau wilayah pemilik data';
comment on column data_lama.location_id is 'Blok atau lokasi kerja';
comment on column data_lama.project_id is 'Proyek yang dirujuk';
comment on column data_lama.catatan is 'Catatan bebas';
comment on column data_lama.epsg is 'Kode EPSG sistem koordinat';
comment on column data_lama.oleh is 'Akun pelaku; merujuk ke profiles';
comment on column data_lama.at is 'Waktu kejadian';
comment on column data_lama.ditarik_oleh is 'merujuk ke profiles';
comment on column data_lama_berkas.id is 'Kunci utama baris';
comment on column data_lama_berkas.data_id is 'merujuk ke data_lama';
comment on column data_lama_berkas.nama is 'Nama';
comment on column deliverables.id is 'Kunci utama baris';
comment on column deliverables.project_id is 'Proyek yang dirujuk';
comment on column deliverables.title is 'Judul';
comment on column deliverables.file_id is 'Berkas ukur yang dirujuk';
comment on column deliverables.due_date is 'Tenggat';
comment on column deliverables.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column deliverables.approved_by is 'merujuk ke profiles';
comment on column deliverables.created_by is 'Akun yang membuat baris; merujuk ke profiles';
comment on column deliverables.created_at is 'Waktu baris dibuat';
comment on column deliverables.assignment_id is 'Job yang dirujuk';
comment on column dp_daily_reports.id is 'Kunci utama baris';
comment on column dp_daily_reports.user_id is 'Akun pelaku; merujuk ke profiles';
comment on column dp_daily_reports.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column dp_daily_reports.reviewed_by is 'merujuk ke profiles';
comment on column dp_daily_reports.created_at is 'Waktu baris dibuat';
comment on column ekspor_koordinat.id is 'Kunci utama baris';
comment on column ekspor_koordinat.assignment_id is 'Job yang dirujuk';
comment on column ekspor_koordinat.oleh is 'Akun pelaku; merujuk ke profiles';
comment on column ekspor_koordinat.at is 'Waktu kejadian';
comment on column equipment.id is 'Kunci utama baris';
comment on column equipment.region_id is 'Tim atau wilayah pemilik data';
comment on column equipment.holder_id is 'merujuk ke profiles';
comment on column equipment.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column equipment.notes is 'Catatan bebas';
comment on column equipment.holder_personnel_id is 'merujuk ke personnel';
comment on column equipment.updated_at is 'Waktu baris terakhir diubah';
comment on column equipment_calibrations.id is 'Kunci utama baris';
comment on column equipment_calibrations.equipment_id is 'Instrumen yang dirujuk';
comment on column equipment_calibrations.file_id is 'Berkas ukur yang dirujuk';
comment on column equipment_calibrations.notes is 'Catatan bebas';
comment on column equipment_calibrations.created_by is 'Akun yang membuat baris; merujuk ke profiles';
comment on column equipment_calibrations.created_at is 'Waktu baris dibuat';
comment on column equipment_transfers.id is 'Kunci utama baris';
comment on column equipment_transfers.equipment_id is 'Instrumen yang dirujuk';
comment on column equipment_transfers.from_region is 'merujuk ke regions';
comment on column equipment_transfers.to_region is 'merujuk ke regions';
comment on column equipment_transfers.from_holder is 'merujuk ke personnel';
comment on column equipment_transfers.to_holder is 'merujuk ke personnel';
comment on column equipment_transfers.note is 'Catatan bebas';
comment on column equipment_transfers.moved_by is 'merujuk ke profiles';
comment on column equipment_usage.id is 'Kunci utama baris';
comment on column equipment_usage.equipment_id is 'Instrumen yang dirujuk';
comment on column equipment_usage.personnel_id is 'Personel yang dirujuk';
comment on column equipment_usage.assignment_id is 'Job yang dirujuk';
comment on column equipment_usage.out_by is 'merujuk ke profiles';
comment on column equipment_usage.in_by is 'merujuk ke profiles';
comment on column field_checkins.id is 'Kunci utama baris';
comment on column field_checkins.assignment_id is 'Job yang dirujuk';
comment on column field_checkins.user_id is 'Akun pelaku; merujuk ke profiles';
comment on column field_checkins.at is 'Waktu kejadian';
comment on column field_checkins.geom is 'Geometri PostGIS';
comment on column field_checkins.lat is 'Lintang WGS84, derajat desimal';
comment on column field_checkins.lon is 'Bujur WGS84, derajat desimal';
comment on column field_photos.id is 'Kunci utama baris';
comment on column field_photos.report_id is 'merujuk ke field_reports';
comment on column field_photos.geom is 'Geometri PostGIS';
comment on column field_photos.created_at is 'Waktu baris dibuat';
comment on column field_reports.id is 'Kunci utama baris';
comment on column field_reports.assignment_id is 'Job yang dirujuk';
comment on column field_reports.user_id is 'Akun pelaku; merujuk ke profiles';
comment on column field_reports.geom is 'Geometri PostGIS';
comment on column field_reports.lat is 'Lintang WGS84, derajat desimal';
comment on column field_reports.lon is 'Bujur WGS84, derajat desimal';
comment on column field_reports.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column field_reports.reviewed_by is 'merujuk ke profiles';
comment on column field_reports.created_at is 'Waktu baris dibuat';
comment on column hak_akses.profile_id is 'Akun pengguna yang dirujuk';
comment on column hak_akses.kode is 'Kode singkat yang unik; merujuk ke ref_hak';
comment on column hak_akses.oleh is 'Akun pelaku; merujuk ke profiles';
comment on column hak_akses.at is 'Waktu kejadian';
comment on column instruksi.id is 'Kunci utama baris';
comment on column instruksi.assignment_id is 'Job yang dirujuk';
comment on column instruksi.dari is 'merujuk ke profiles';
comment on column instruksi.untuk is 'merujuk ke profiles';
comment on column instruksi.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column instruksi.at is 'Waktu kejadian';
comment on column instruksi.pasti_oleh is 'merujuk ke profiles';
comment on column instruksi.catatan is 'Catatan bebas';
comment on column izin_job.profile_id is 'Akun pengguna yang dirujuk';
comment on column izin_job.oleh is 'Akun pelaku; merujuk ke profiles';
comment on column izin_job.at is 'Waktu kejadian';
comment on column job_bagian_cek.id is 'Kunci utama baris';
comment on column job_bagian_cek.assignment_id is 'Job yang dirujuk';
comment on column job_bagian_cek.note is 'Catatan bebas';
comment on column job_bagian_cek.by_user is 'merujuk ke profiles';
comment on column job_bagian_cek.at is 'Waktu kejadian';
comment on column job_counter.region_id is 'Tim atau wilayah pemilik data';
comment on column job_input.id is 'Kunci utama baris';
comment on column job_input.assignment_id is 'Job yang dirujuk';
comment on column job_input.urut is 'Urutan tampil';
comment on column job_input.aktif is 'Masih dipakai (true) atau dinonaktifkan';
comment on column job_input.file_id is 'Berkas ukur yang dirujuk';
comment on column job_input.asal_job is 'merujuk ke assignments';
comment on column job_input.catatan is 'Catatan bebas';
comment on column job_input.geom is 'Geometri PostGIS';
comment on column job_input.oleh is 'Akun pelaku';
comment on column job_input.at is 'Waktu kejadian';
comment on column job_isu.id is 'Kunci utama baris';
comment on column job_isu.assignment_id is 'Job yang dirujuk';
comment on column job_isu.lat is 'Lintang WGS84, derajat desimal';
comment on column job_isu.lon is 'Bujur WGS84, derajat desimal';
comment on column job_isu.oleh is 'Akun pelaku';
comment on column job_isu.at is 'Waktu kejadian';
comment on column kerja_libur.user_id is 'Akun pelaku; merujuk ke profiles';
comment on column kerja_libur.assignment_id is 'Job yang dirujuk';
comment on column kerja_libur.at is 'Waktu kejadian';
comment on column kode_lama.kode is 'Kode singkat yang unik';
comment on column kode_lama.oleh is 'Akun pelaku; merujuk ke profiles';
comment on column kode_lama.at is 'Waktu kejadian';
comment on column leaves.id is 'Kunci utama baris';
comment on column leaves.profile_id is 'Akun pengguna yang dirujuk';
comment on column leaves.note is 'Catatan bebas';
comment on column leaves.created_by is 'Akun yang membuat baris; merujuk ke profiles';
comment on column leaves.created_at is 'Waktu baris dibuat';
comment on column location_scope.id is 'Kunci utama baris';
comment on column location_scope.location_id is 'Blok atau lokasi kerja';
comment on column location_scope.personnel_id is 'Personel yang dirujuk';
comment on column location_scope.assigned_by is 'merujuk ke profiles';
comment on column milestones.id is 'Kunci utama baris';
comment on column milestones.project_id is 'Proyek yang dirujuk';
comment on column milestones.name is 'Nama';
comment on column milestones.due_date is 'Tenggat';
comment on column notifications.id is 'Kunci utama baris';
comment on column notifications.user_id is 'Akun pelaku; merujuk ke profiles';
comment on column notifications.title is 'Judul';
comment on column notifications.assignment_id is 'Job yang dirujuk';
comment on column notifications.created_at is 'Waktu baris dibuat';
comment on column pdp_lewat.id is 'Kunci utama baris';
comment on column pdp_lewat.oleh is 'Akun pelaku; merujuk ke profiles';
comment on column pdp_lewat.at is 'Waktu kejadian';
comment on column personnel.id is 'Kunci utama baris';
comment on column personnel.code is 'Kode singkat yang unik';
comment on column personnel.region_id is 'Tim atau wilayah pemilik data';
comment on column personnel.profile_id is 'Akun pengguna yang dirujuk';
comment on column personnel.active is 'Masih dipakai (true) atau dinonaktifkan';
comment on column personnel.created_at is 'Waktu baris dibuat';
comment on column personnel.supervisor_id is 'merujuk ke personnel';
comment on column personnel_hr.personnel_id is 'Personel yang dirujuk';
comment on column personnel_hr.updated_at is 'Waktu baris terakhir diubah';
comment on column processing_jobs.id is 'Kunci utama baris';
comment on column processing_jobs.project_id is 'Proyek yang dirujuk';
comment on column processing_jobs.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column processing_jobs.requested_by is 'merujuk ke profiles';
comment on column processing_jobs.assignment_id is 'Job yang dirujuk';
comment on column processing_reports.id is 'Kunci utama baris';
comment on column processing_reports.project_id is 'Proyek yang dirujuk';
comment on column processing_reports.assignment_id is 'Job yang dirujuk';
comment on column processing_reports.submitted_by is 'merujuk ke profiles';
comment on column processing_reports.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column processing_reports.reviewed_by is 'merujuk ke profiles';
comment on column processing_runs.id is 'Kunci utama baris';
comment on column processing_runs.project_id is 'Proyek yang dirujuk';
comment on column processing_runs.input_file_id is 'merujuk ke survey_files';
comment on column processing_runs.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column processing_runs.run_by is 'merujuk ke profiles';
comment on column processing_runs.assignment_id is 'Job yang dirujuk';
comment on column profiles.id is 'Kunci utama baris; merujuk ke auth.users';
comment on column profiles.region_id is 'Tim atau wilayah pemilik data';
comment on column profiles.active is 'Masih dipakai (true) atau dinonaktifkan';
comment on column profiles.created_at is 'Waktu baris dibuat';
comment on column profiles.updated_at is 'Waktu baris terakhir diubah';
comment on column project_members.project_id is 'Proyek yang dirujuk';
comment on column project_members.user_id is 'Akun pelaku; merujuk ke profiles';
comment on column projects.id is 'Kunci utama baris';
comment on column projects.code is 'Kode singkat yang unik';
comment on column projects.name is 'Nama';
comment on column projects.region_id is 'Tim atau wilayah pemilik data';
comment on column projects.due_date is 'Tenggat';
comment on column projects.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column projects.leader_id is 'merujuk ke profiles';
comment on column projects.created_by is 'Akun yang membuat baris; merujuk ke profiles';
comment on column projects.created_at is 'Waktu baris dibuat';
comment on column projects.updated_at is 'Waktu baris terakhir diubah';
comment on column qaqc_issues.id is 'Kunci utama baris';
comment on column qaqc_issues.run_id is 'merujuk ke qaqc_runs';
comment on column qaqc_issues.point_id is 'merujuk ke survey_points';
comment on column qaqc_issues.rule_code is 'merujuk ke qaqc_rules';
comment on column qaqc_rules.code is 'Kode singkat yang unik';
comment on column qaqc_rules.name is 'Nama';
comment on column qaqc_rules.active is 'Masih dipakai (true) atau dinonaktifkan';
comment on column qaqc_runs.id is 'Kunci utama baris';
comment on column qaqc_runs.project_id is 'Proyek yang dirujuk';
comment on column qaqc_runs.file_id is 'Berkas ukur yang dirujuk';
comment on column qaqc_runs.run_by is 'merujuk ke profiles';
comment on column qaqc_runs.assignment_id is 'Job yang dirujuk';
comment on column qfield_imports.id is 'Kunci utama baris';
comment on column qfield_imports.package_id is 'merujuk ke qfield_packages';
comment on column qfield_imports.project_id is 'Proyek yang dirujuk';
comment on column qfield_imports.file_id is 'Berkas ukur yang dirujuk';
comment on column qfield_imports.job_id is 'merujuk ke processing_jobs';
comment on column qfield_imports.layer_id is 'merujuk ke spatial_layers';
comment on column qfield_imports.created_at is 'Waktu baris dibuat';
comment on column qfield_packages.id is 'Kunci utama baris';
comment on column qfield_packages.project_id is 'Proyek yang dirujuk';
comment on column qfield_packages.assignment_id is 'Job yang dirujuk';
comment on column qfield_packages.file_id is 'Berkas ukur yang dirujuk';
comment on column qfield_packages.epsg is 'Kode EPSG sistem koordinat';
comment on column qfield_packages.created_by is 'Akun yang membuat baris; merujuk ke profiles';
comment on column qfield_packages.created_at is 'Waktu baris dibuat';
comment on column ref_area.code is 'Kode singkat yang unik';
comment on column ref_area.name is 'Nama';
comment on column ref_area.region_id is 'Tim atau wilayah pemilik data';
comment on column ref_area.sort is 'Urutan tampil';
comment on column ref_area.lat is 'Lintang WGS84, derajat desimal';
comment on column ref_area.lon is 'Bujur WGS84, derajat desimal';
comment on column ref_ba.kode is 'Kode singkat yang unik';
comment on column ref_ba.nama is 'Nama';
comment on column ref_division.name is 'Nama';
comment on column ref_division.sort is 'Urutan tampil';
comment on column ref_division.active is 'Masih dipakai (true) atau dinonaktifkan';
comment on column ref_hak.kode is 'Kode singkat yang unik';
comment on column ref_hak.nama is 'Nama';
comment on column ref_hak.ket is 'Keterangan';
comment on column ref_hak.urut is 'Urutan tampil';
comment on column ref_job_bagian.job_type is 'merujuk ke ref_job_type';
comment on column ref_job_bagian.ket is 'Keterangan';
comment on column ref_job_opsi.id is 'Kunci utama baris';
comment on column ref_job_opsi.kode is 'Kode singkat yang unik';
comment on column ref_job_opsi.nama is 'Nama';
comment on column ref_job_opsi.sort is 'Urutan tampil';
comment on column ref_job_opsi.active is 'Masih dipakai (true) atau dinonaktifkan';
comment on column ref_job_opsi.aturan_ukur is 'merujuk ke ref_job_type';
comment on column ref_job_opsi.aturan_stakeout is 'merujuk ke ref_job_type';
comment on column ref_job_opsi.ket is 'Keterangan';
comment on column ref_job_opsi.created_at is 'Waktu baris dibuat';
comment on column ref_job_status.code is 'Kode singkat yang unik';
comment on column ref_job_status.name is 'Nama';
comment on column ref_job_syarat.nama is 'Nama';
comment on column ref_job_syarat.ket is 'Keterangan';
comment on column ref_job_syarat.sort is 'Urutan tampil';
comment on column ref_job_type.name is 'Nama';
comment on column ref_job_type.sow_code is 'merujuk ke ref_sow';
comment on column ref_job_type.sort is 'Urutan tampil';
comment on column ref_job_type.active is 'Masih dipakai (true) atau dinonaktifkan';
comment on column ref_libur.nama is 'Nama';
comment on column ref_libur.aktif is 'Masih dipakai (true) atau dinonaktifkan';
comment on column ref_libur.diubah_oleh is 'merujuk ke profiles';
comment on column ref_location.id is 'Kunci utama baris';
comment on column ref_location.region_id is 'Tim atau wilayah pemilik data';
comment on column ref_location.code is 'Kode singkat yang unik';
comment on column ref_location.name is 'Nama';
comment on column ref_location.project_id is 'Proyek yang dirujuk';
comment on column ref_location.lat is 'Lintang WGS84, derajat desimal';
comment on column ref_location.lon is 'Bujur WGS84, derajat desimal';
comment on column ref_location.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column ref_location.created_by is 'Akun yang membuat baris; merujuk ke profiles';
comment on column ref_location.created_at is 'Waktu baris dibuat';
comment on column ref_location.area_code is 'merujuk ke ref_area';
comment on column ref_location.sort is 'Urutan tampil';
comment on column ref_location.active is 'Masih dipakai (true) atau dinonaktifkan';
comment on column ref_location.titik_oleh is 'merujuk ke profiles';
comment on column ref_role.code is 'Kode singkat yang unik';
comment on column ref_role.name is 'Nama';
comment on column ref_sow.code is 'Kode singkat yang unik';
comment on column ref_sow.name is 'Nama';
comment on column ref_sow.active is 'Masih dipakai (true) atau dinonaktifkan';
comment on column regions.id is 'Kunci utama baris';
comment on column regions.code is 'Kode singkat yang unik';
comment on column regions.name is 'Nama';
comment on column software_licenses.id is 'Kunci utama baris';
comment on column software_licenses.code is 'Kode singkat yang unik';
comment on column software_licenses.region_id is 'Tim atau wilayah pemilik data';
comment on column software_licenses.holder_personnel_id is 'merujuk ke personnel';
comment on column software_licenses.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column software_licenses.notes is 'Catatan bebas';
comment on column software_licenses.created_at is 'Waktu baris dibuat';
comment on column spatial_features.id is 'Kunci utama baris';
comment on column spatial_features.layer_id is 'merujuk ke spatial_layers';
comment on column spatial_features.name is 'Nama';
comment on column spatial_features.geom is 'Geometri PostGIS';
comment on column spatial_layers.id is 'Kunci utama baris';
comment on column spatial_layers.project_id is 'Proyek yang dirujuk';
comment on column spatial_layers.region_id is 'Tim atau wilayah pemilik data';
comment on column spatial_layers.name is 'Nama';
comment on column spatial_layers.source_file_id is 'merujuk ke survey_files';
comment on column spatial_layers.created_by is 'Akun yang membuat baris; merujuk ke profiles';
comment on column spatial_layers.created_at is 'Waktu baris dibuat';
comment on column surface_comparisons.id is 'Kunci utama baris';
comment on column surface_comparisons.project_id is 'Proyek yang dirujuk';
comment on column surface_comparisons.name is 'Nama';
comment on column surface_comparisons.base_surface_id is 'merujuk ke surfaces';
comment on column surface_comparisons.compare_surface_id is 'merujuk ke surfaces';
comment on column surface_comparisons.job_id is 'merujuk ke processing_jobs';
comment on column surface_comparisons.created_at is 'Waktu baris dibuat';
comment on column surface_comparisons.assignment_id is 'Job yang dirujuk';
comment on column surfaces.id is 'Kunci utama baris';
comment on column surfaces.project_id is 'Proyek yang dirujuk';
comment on column surfaces.name is 'Nama';
comment on column surfaces.file_id is 'Berkas ukur yang dirujuk';
comment on column surfaces.job_id is 'merujuk ke processing_jobs';
comment on column surfaces.created_by is 'Akun yang membuat baris; merujuk ke profiles';
comment on column surfaces.created_at is 'Waktu baris dibuat';
comment on column surfaces.assignment_id is 'Job yang dirujuk';
comment on column survey_code_alias.code is 'Kode singkat yang unik; merujuk ke survey_code_dictionary';
comment on column survey_code_dictionary.code is 'Kode singkat yang unik';
comment on column survey_code_dictionary.active is 'Masih dipakai (true) atau dinonaktifkan';
comment on column survey_code_dictionary.sort is 'Urutan tampil';
comment on column survey_files.id is 'Kunci utama baris';
comment on column survey_files.project_id is 'Proyek yang dirujuk';
comment on column survey_files.assignment_id is 'Job yang dirujuk';
comment on column survey_files.parent_file_id is 'merujuk ke survey_files';
comment on column survey_files.uploaded_by is 'merujuk ke profiles';
comment on column survey_files.equipment_id is 'Instrumen yang dirujuk';
comment on column survey_files.handover_id is 'merujuk ke data_handovers';
comment on column survey_files.qa_release_by is 'merujuk ke profiles';
comment on column survey_points.id is 'Kunci utama baris';
comment on column survey_points.project_id is 'Proyek yang dirujuk';
comment on column survey_points.file_id is 'Berkas ukur yang dirujuk';
comment on column survey_points.code is 'Kode singkat yang unik';
comment on column survey_points.source_point_id is 'merujuk ke survey_points';
comment on column survey_points.run_id is 'merujuk ke processing_runs';
comment on column survey_points.geom is 'Geometri PostGIS';
comment on column survey_points.lat is 'Lintang WGS84, derajat desimal';
comment on column survey_points.lon is 'Bujur WGS84, derajat desimal';
comment on column survey_points.created_at is 'Waktu baris dibuat';
comment on column team_changes.id is 'Kunci utama baris';
comment on column team_changes.profile_id is 'Akun pengguna yang dirujuk';
comment on column team_changes.old_region is 'merujuk ke regions';
comment on column team_changes.new_region is 'merujuk ke regions';
comment on column team_changes.changed_by is 'merujuk ke profiles';
comment on column terrain_anomalies.id is 'Kunci utama baris';
comment on column terrain_anomalies.surface_id is 'Surface yang dirujuk';
comment on column terrain_anomalies.geom is 'Geometri PostGIS';
comment on column terrain_anomalies.lat is 'Lintang WGS84, derajat desimal';
comment on column terrain_anomalies.lon is 'Bujur WGS84, derajat desimal';
comment on column titik_berkas.file_id is 'Berkas ukur yang dirujuk';
comment on column titik_cek.id is 'Kunci utama baris';
comment on column titik_cek.titik_id is 'merujuk ke titik_kontrol';
comment on column titik_cek.nama is 'Nama';
comment on column titik_cek.region_id is 'Tim atau wilayah pemilik data';
comment on column titik_cek.assignment_id is 'Job yang dirujuk';
comment on column titik_cek.equipment_id is 'Instrumen yang dirujuk';
comment on column titik_cek.catatan is 'Catatan bebas';
comment on column titik_cek.oleh is 'Akun pelaku; merujuk ke profiles';
comment on column titik_cek.at is 'Waktu kejadian';
comment on column titik_kontrol.id is 'Kunci utama baris';
comment on column titik_kontrol.region_id is 'Tim atau wilayah pemilik data';
comment on column titik_kontrol.location_id is 'Blok atau lokasi kerja';
comment on column titik_kontrol.nama is 'Nama';
comment on column titik_kontrol.epsg is 'Kode EPSG sistem koordinat';
comment on column titik_kontrol.lat is 'Lintang WGS84, derajat desimal';
comment on column titik_kontrol.lon is 'Bujur WGS84, derajat desimal';
comment on column titik_kontrol.ket is 'Keterangan';
comment on column titik_kontrol.aktif is 'Masih dipakai (true) atau dinonaktifkan';
comment on column titik_kontrol.oleh is 'Akun pelaku; merujuk ke profiles';
comment on column titik_kontrol.at is 'Waktu kejadian';
comment on column usulan_job.id is 'Kunci utama baris';
comment on column usulan_job.region_id is 'Tim atau wilayah pemilik data';
comment on column usulan_job.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column usulan_job.oleh is 'Akun pelaku; merujuk ke profiles';
comment on column usulan_job.at is 'Waktu kejadian';
comment on column usulan_job.catatan is 'Catatan bebas';
comment on column usulan_job.diputus_oleh is 'merujuk ke profiles';
comment on column usulan_job.assignment_id is 'Job yang dirujuk';
comment on column versi_pakai.user_id is 'Akun pelaku; merujuk ke profiles';
comment on column versi_pakai.at is 'Waktu kejadian';
comment on column wo_permintaan.id is 'Kunci utama baris';
comment on column wo_permintaan.nama is 'Nama';
comment on column wo_permintaan.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column wo_permintaan.catatan is 'Catatan bebas';
comment on column wo_permintaan.work_order_id is 'Work Order induk';
comment on column wo_permintaan.at is 'Waktu kejadian';
comment on column wo_tautan.id is 'Kunci utama baris';
comment on column wo_tautan.aktif is 'Masih dipakai (true) atau dinonaktifkan';
comment on column wo_tautan.oleh is 'Akun pelaku';
comment on column work_orders.id is 'Kunci utama baris';
comment on column work_orders.code is 'Kode singkat yang unik';
comment on column work_orders.title is 'Judul';
comment on column work_orders.region_id is 'Tim atau wilayah pemilik data';
comment on column work_orders.project_id is 'Proyek yang dirujuk';
comment on column work_orders.due_date is 'Tenggat';
comment on column work_orders.status is 'Status baris; nilai yang sah dijaga oleh aturan tabel';
comment on column work_orders.created_by is 'Akun yang membuat baris; merujuk ke profiles';
comment on column work_orders.created_at is 'Waktu baris dibuat';
comment on column work_orders.updated_at is 'Waktu baris terakhir diubah';
comment on column work_orders.sow_code is 'merujuk ke ref_sow';
comment on column work_orders.location_id is 'Blok atau lokasi kerja';
comment on column skema_migrasi.nomor is 'Nomor urut skrip';
comment on column skema_migrasi.berkas is 'Nama berkas skrip di folder supabase';
comment on column skema_migrasi.sha256 is 'Sidik isi berkas saat dijalankan';
comment on column skema_migrasi.dijalankan_at is 'Waktu dijalankan; kosong bila sebelum buku migrasi ada';
comment on column skema_migrasi.oleh is 'Akun database yang menjalankan';
comment on column job_peristiwa.assignment_id is 'Job yang berpindah tahap';
comment on column job_peristiwa.at is 'Waktu perpindahan';
comment on column job_peristiwa.oleh is 'Akun pelaku; kosong bila oleh sistem';
comment on column job_peristiwa.dari_tahap is 'Tahap baku sebelumnya (ref_tahap)';
comment on column job_peristiwa.ke_tahap is 'Tahap baku sesudahnya (ref_tahap)';
comment on column job_peristiwa.dari_langkah is 'Langkah aplikasi sebelumnya';
comment on column job_peristiwa.ke_langkah is 'Langkah aplikasi sesudahnya';
comment on column job_peristiwa.sumber is 'Tabel yang perubahannya memicu pencatatan';
comment on column ref_tahap.kode is 'Kode tahap baku';
comment on column ref_tahap.urut is 'Urutan tahap dalam alur';
comment on column ref_tahap.nama is 'Nama tahap';
comment on column ref_tahap.pelaku is 'Peran yang bertindak pada tahap ini';
comment on column ref_tahap.langkah is 'Langkah aplikasi (v_job_board.step) yang termasuk tahap ini';
comment on column ref_tahap.status_kode is 'Padanan di ref_job_status';

-- kamus data untuk Portal: tabel, kolom, tipe, wajib, rujukan, arti
create or replace function kamus_data() returns jsonb language sql stable security definer set search_path = public as $$
  select case when coalesce(my_role() in ('team_leader','admin','head_geodetic','data_processor'), false) then (
    select jsonb_agg(jsonb_build_object('tabel', c.relname, 'arti', obj_description(c.oid, 'pg_class'), 'baris', greatest(c.reltuples, 0)::bigint, 'rls', c.relrowsecurity,
      'kolom', (select jsonb_agg(jsonb_build_object('kolom', a.attname, 'tipe', format_type(a.atttypid, a.atttypmod), 'wajib', a.attnotnull, 'arti', col_description(c.oid, a.attnum),
          'rujuk', (select k.confrelid::regclass::text from pg_constraint k where k.conrelid = c.oid and k.contype = 'f' and k.conkey[1] = a.attnum and cardinality(k.conkey) = 1 limit 1)) order by a.attnum)
        from pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped)) order by c.relname)
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname <> 'spatial_ref_sys') else '[]'::jsonb end $$;
revoke all on function kamus_data() from public, anon; grant execute on function kamus_data() to authenticated;

select catat_migrasi(58, '58_v290.sql', null, 'fondasi skema: buku migrasi, tahap baku, peristiwa job, indeks, kamus data');
notify pgrst, 'reload schema';
