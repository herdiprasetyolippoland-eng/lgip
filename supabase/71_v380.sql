-- =====================================================================
-- LGIP v3.8.0 — alat terrain untuk Data Prosesor (usulan U1, U2, U4; disetujui Section Head 31 Desember 2026)
--   1. ref_param_olah   : dua parameter terrain, tepi_sisi_maks dan tepi_sudut_maks (merapikan segitiga di tepi surface)
--   2. uji_surface      : hasil uji ketelitian vertikal surface dengan titik cek terpisah. Angka ringkas dihitung database dari daftar
--                         titik, bukan diterima dari aplikasi. Tersimpan sebagai riwayat, tidak bisa diubah
--   3. catatan_terrain  : titik atau area yang perlu diukur ulang atau diperiksa, ditandai DP di gambar lalu dikirim ke PIC job lapangan
-- Hanya menambah. Tidak ada kolom, fungsi, atau data lama yang berubah. Aman dijalankan ulang.
-- =====================================================================

insert into ref_param_olah (jenis, nama, jenis_nilai, satuan, wajib, minimum, maksimum, uraian, urut) values
  ('terrain', 'tepi_sisi_maks', 'bilangan', 'm', false, 1, 1000, 'Segitiga di tepi surface dengan sisi lebih panjang dari ini dibuang, dikupas dari luar; bagian tengah tidak berlubang', 20),
  ('terrain', 'tepi_sudut_maks', 'bilangan', 'derajat', false, 91, 179, 'Segitiga di tepi surface yang sudut di depan tepinya melebihi ini dibuang', 20)
on conflict do nothing;

-- ---------- uji ketelitian dengan titik cek ----------
create table if not exists uji_surface (id uuid primary key default gen_random_uuid(), surface_id uuid not null references surfaces(id) on delete cascade, project_id uuid not null references projects(id) on delete cascade,
  interval_m numeric not null check (interval_m > 0 and interval_m <= 50), jumlah int not null check (jumlah > 0), di_luar int not null default 0, rata_m numeric, rmse_m numeric not null, le90_m numeric not null, maks_m numeric, kelas text not null check (kelas in ('1', '2', '3', 'luar')),
  sumber text, catatan text, titik jsonb not null, oleh uuid default auth.uid() references profiles(id), at timestamptz not null default now());
create index if not exists uji_surface_s on uji_surface (surface_id, at desc);
create index if not exists uji_surface_p on uji_surface (project_id); create index if not exists uji_surface_o on uji_surface (oleh);
comment on table uji_surface is 'Uji ketelitian vertikal surface dengan titik cek yang tidak ikut membentuk surface: RMSEz, LE90, dan kelas menurut interval kontur (v3.8.0)';
comment on column uji_surface.titik is 'Daftar titik cek: no, e, n, z ukur, zs elevasi surface, kode';
comment on column uji_surface.kelas is 'Kelas vertikal menurut Peraturan Kepala BIG 15/2014: LE90 sampai 0,5 (kelas 1), 0,75 (kelas 2), atau 1,25 (kelas 3) kali interval kontur; luar = tidak masuk kelas';
alter table uji_surface enable row level security;
drop policy if exists akun_aktif on uji_surface; create policy akun_aktif on uji_surface as restrictive for all using ((select my_role()) is not null) with check ((select my_role()) is not null);
drop policy if exists uji_surface_baca on uji_surface; create policy uji_surface_baca on uji_surface for select using (surface_id in (select id from surfaces));      -- mengikuti hak melihat surface

create or replace function uji_surface_simpan(p jsonb) returns uuid language plpgsql security definer set search_path = public as $$
declare s surfaces%rowtype; v uuid := coalesce(nullif(p->>'id', '')::uuid, gen_random_uuid()); iv numeric := (p->>'interval')::numeric; n int; r numeric; m numeric; x numeric; l numeric; begin
  if not can_process() then raise exception 'Uji titik cek disimpan oleh Data Processing atau Section Head.'; end if; if exists (select 1 from uji_surface where id = v) then return v; end if;
  select * into s from surfaces where id = (p->>'surface_id')::uuid and project_id in (select visible_projects()); if not found then raise exception 'Surface tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  if jsonb_typeof(p->'titik') is distinct from 'array' or jsonb_array_length(p->'titik') not between 1 and 5000 then raise exception 'Titik cek harus 1 sampai 5.000.'; end if;
  select count(*), avg(d), sqrt(avg(d * d)), max(abs(d)) into n, r, m, x from (select (t->>'zs')::numeric - (t->>'z')::numeric d from jsonb_array_elements(p->'titik') t) q where d is not null;
  if n <> jsonb_array_length(p->'titik') then raise exception 'Setiap titik cek perlu elevasi ukur dan elevasi surface.'; end if; l := 1.6499 * m;
  insert into uji_surface (id, surface_id, project_id, interval_m, jumlah, di_luar, rata_m, rmse_m, le90_m, maks_m, kelas, sumber, catatan, titik)
    values (v, s.id, s.project_id, iv, n, coalesce((p->>'di_luar')::int, 0), round(r, 4), round(m, 4), round(l, 4), round(x, 4), case when l <= .5 * iv then '1' when l <= .75 * iv then '2' when l <= 1.25 * iv then '3' else 'luar' end, left(p->>'sumber', 120), nullif(left(trim(p->>'catatan'), 500), ''), p->'titik');
  return v; end $$;

-- ---------- catatan ukur ulang ----------
create table if not exists catatan_terrain (id uuid primary key default gen_random_uuid(), surface_id uuid not null references surfaces(id) on delete cascade, project_id uuid not null references projects(id) on delete cascade, assignment_id uuid references assignments(id) on delete set null,
  nomor int not null, jenis text not null check (jenis in ('titik', 'celah', 'kode', 'cek')), uraian text, bentuk jsonb not null, e numeric not null, n numeric not null, epsg int not null, lat float8, lon float8,
  status text not null default 'draf' check (status in ('draf', 'terkirim', 'selesai', 'batal')), oleh uuid default auth.uid() references profiles(id), at timestamptz not null default now(), kirim_at timestamptz, selesai_oleh uuid references profiles(id), selesai_at timestamptz, hasil text, unique (surface_id, nomor));
create index if not exists catatan_terrain_job on catatan_terrain (assignment_id) where assignment_id is not null;
create index if not exists catatan_terrain_p on catatan_terrain (project_id); create index if not exists catatan_terrain_o on catatan_terrain (oleh); create index if not exists catatan_terrain_so on catatan_terrain (selesai_oleh);
comment on table catatan_terrain is 'Titik atau area di surface yang perlu diukur ulang atau diperiksa; ditandai Data Processing, dikirim ke PIC job lapangan (v3.8.0)';
comment on column catatan_terrain.bentuk is 'Koordinat proyeksi [[e, n], ...]; satu titik, atau tiga ke atas untuk area';
alter table catatan_terrain enable row level security;
drop policy if exists akun_aktif on catatan_terrain; create policy akun_aktif on catatan_terrain as restrictive for all using ((select my_role()) is not null) with check ((select my_role()) is not null);
drop policy if exists catatan_terrain_baca on catatan_terrain; create policy catatan_terrain_baca on catatan_terrain for select using (project_id in (select visible_projects()) and (not (select is_field_role()) or (status <> 'draf' and assignment_id in (select visible_jobs()))));

create or replace function catatan_terrain_simpan(p jsonb) returns uuid language plpgsql security definer set search_path = public as $$
declare s surfaces%rowtype; v uuid := coalesce(nullif(p->>'id', '')::uuid, gen_random_uuid()); c catatan_terrain%rowtype; g geometry; k int := jsonb_array_length(p->'bentuk'); e0 numeric := (p->>'e')::numeric; n0 numeric := (p->>'n')::numeric; begin
  if not can_process() then raise exception 'Catatan terrain dibuat oleh Data Processing atau Section Head.'; end if;
  select * into c from catatan_terrain where id = v; if found then
    if c.project_id not in (select visible_projects()) then raise exception 'Catatan di luar wilayah kerja Anda.'; end if; if c.status <> 'draf' then raise exception 'Catatan nomor % sudah dikirim.', c.nomor; end if;
    update catatan_terrain set jenis = coalesce(p->>'jenis', jenis), uraian = nullif(left(trim(p->>'uraian'), 400), '') where id = v; return v; end if;
  select * into s from surfaces where id = (p->>'surface_id')::uuid and project_id in (select visible_projects()); if not found then raise exception 'Surface tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  if k is null or k = 2 or k not between 1 and 200 then raise exception 'Bentuk catatan harus satu titik atau area paling sedikit tiga sudut.'; end if;
  perform pg_advisory_xact_lock(hashtext('catatan_terrain' || s.id)); g := st_transform(st_setsrid(st_makepoint(e0, n0), s.crs_epsg), 4326);
  insert into catatan_terrain (id, surface_id, project_id, nomor, jenis, uraian, bentuk, e, n, epsg, lat, lon) values (v, s.id, s.project_id, (select coalesce(max(nomor), 0) + 1 from catatan_terrain where surface_id = s.id), p->>'jenis', nullif(left(trim(p->>'uraian'), 400), ''), p->'bentuk', e0, n0, s.crs_epsg, st_y(g), st_x(g)); return v; end $$;

create or replace function catatan_terrain_kirim(p_surface uuid, p_job uuid) returns int language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; s surfaces%rowtype; k int; b text; begin
  if not can_process() then raise exception 'Daftar ukur ulang dikirim oleh Data Processing atau Section Head.'; end if;
  select * into s from surfaces where id = p_surface and project_id in (select visible_projects()); if not found then raise exception 'Surface tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  select * into a from assignments where id = p_job; if not found or a.project_id <> s.project_id or not can_see_assignment(a.id) then raise exception 'Pilih job lapangan di proyek surface ini.'; end if;
  if a.category is distinct from 'lapangan' then raise exception 'Job % bukan job lapangan.', a.job_code; end if; if a.status in ('approved', 'cancelled') then raise exception 'Job % sudah ditutup. Buat job lanjutan dulu.', a.job_code; end if; if a.assigned_to is null then raise exception 'Job % belum punya PIC.', a.job_code; end if;
  update catatan_terrain set status = 'terkirim', kirim_at = now(), assignment_id = a.id where surface_id = s.id and status = 'draf'; get diagnostics k = row_count; if k = 0 then raise exception 'Tidak ada catatan yang belum dikirim.'; end if;
  select string_agg(x, '; ' order by nomor) into b from (select nomor, nomor || '. ' || case jenis when 'titik' then 'Ukur ulang' when 'celah' then 'Celah data' when 'kode' then 'Periksa kode' else 'Cek lapangan' end || ' E ' || round(e, 2) || ' N ' || round(n, 2) || coalesce(' (' || left(uraian, 60) || ')', '') x from catatan_terrain where surface_id = s.id and assignment_id = a.id and kirim_at = now() order by nomor limit 12) q;
  perform notify_users(a.team_member_ids || a.assigned_to, 'ukur_ulang', k || ' titik perlu diukur ulang, ' || a.job_code, b || case when k > 12 then '; dan ' || (k - 12) || ' lainnya' else '' end, a.id); return k; end $$;

create or replace function catatan_terrain_tutup(p_id uuid, p_batal boolean default false, p_hasil text default null) returns text language plpgsql security definer set search_path = public as $$
declare c catatan_terrain%rowtype; begin
  select * into c from catatan_terrain where id = p_id; if not found or c.project_id not in (select visible_projects()) then raise exception 'Catatan tidak ditemukan.'; end if;
  if not (can_process() or c.status = 'terkirim' and not p_batal and exists (select 1 from assignments where id = c.assignment_id and assigned_to = auth.uid())) then raise exception 'Catatan ditutup oleh Data Processing, Section Head, atau PIC job.'; end if;
  if c.status in ('selesai', 'batal') then return c.status; end if;
  update catatan_terrain set status = case when p_batal then 'batal' else 'selesai' end, selesai_oleh = auth.uid(), selesai_at = now(), hasil = nullif(left(trim(p_hasil), 400), '') where id = p_id returning status into c.status; return c.status; end $$;

revoke all on uji_surface, catatan_terrain from anon; revoke insert, update, delete, truncate on uji_surface, catatan_terrain from authenticated; grant select on uji_surface, catatan_terrain to authenticated;
revoke all on function uji_surface_simpan(jsonb), catatan_terrain_simpan(jsonb), catatan_terrain_kirim(uuid, uuid), catatan_terrain_tutup(uuid, boolean, text) from public, anon;
grant execute on function uji_surface_simpan(jsonb), catatan_terrain_simpan(jsonb), catatan_terrain_kirim(uuid, uuid), catatan_terrain_tutup(uuid, boolean, text) to authenticated;

select catat_migrasi(71, '71_v380.sql', null, 'Alat terrain untuk Data Prosesor: tepi surface, uji titik cek, catatan ukur ulang');
notify pgrst, 'reload schema';
