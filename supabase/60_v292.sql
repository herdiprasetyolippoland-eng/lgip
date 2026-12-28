-- =====================================================================
-- LGIP v2.9.2 — batas poligon blok berkelas
--   1. ref_kelas_batas : kelas mutu batas (A terukur dan disahkan, B terukur, C dari foto udara,
--                        D indikatif, S sintetis). Angka ketelitian adalah acuan awal dan bisa diubah.
--   2. blok_batas      : batas tiap blok sebagai poligon berversi. Satu blok hanya punya satu batas
--                        berstatus "berlaku"; versi lama disimpan sebagai "diganti".
--   3. blok_batas_titik: daftar sudut batas (patok) dengan koordinat asal.
--   4. batas_masuk()   : satu pintu masuk data, dari daftar sudut atau dari GeoJSON. Hasilnya draf.
--      batas_periksa() : pemeriksaan otomatis (tumpang tindih, titik pusat blok, perubahan luas).
--      batas_sahkan()  : Section Head mengesahkan atau menolak draf.
--      batas_geojson() : batas untuk peta.
--   5. batas_sintetis_buat() dan batas_sintetis_hapus(): data contoh kelas S untuk menguji alur.
--      Hanya bisa dijalankan admin database.
-- Aman dijalankan ulang.
-- =====================================================================

create table if not exists ref_kelas_batas (kode text primary key check (kode ~ '^[A-Z]$'), nama text not null, uraian text, ketelitian_m numeric check (ketelitian_m > 0), urut int not null default 99, aktif boolean not null default true);
alter table ref_kelas_batas enable row level security;
drop policy if exists ref_kelas_batas_baca on ref_kelas_batas; create policy ref_kelas_batas_baca on ref_kelas_batas for select using ((select my_role()) is not null);
drop policy if exists ref_kelas_batas_tulis on ref_kelas_batas; create policy ref_kelas_batas_tulis on ref_kelas_batas for all using ((select is_section_head())) with check ((select is_section_head()));
revoke all on ref_kelas_batas from anon;
insert into ref_kelas_batas (kode, nama, uraian, ketelitian_m, urut) values
  ('A', 'Terukur dan disahkan', 'Sudut batas diukur GNSS atau total station terikat titik kontrol, dan ada berita acara penetapan batas', 0.05, 1),
  ('B', 'Terukur', 'Sudut batas diukur GNSS atau total station terikat titik kontrol, belum ada berita acara batas', 0.10, 2),
  ('C', 'Dari foto udara', 'Digitasi di atas orthofoto hasil ukur sendiri', 0.50, 3),
  ('D', 'Indikatif', 'Digitasi dari peta, gambar rencana, sertipikat, atau BHUMI; belum diukur di lapangan', 5.00, 4),
  ('S', 'Sintetis', 'Data contoh buatan untuk menguji alur; bukan hasil ukur dan tidak boleh dipakai untuk keputusan', null, 9)
on conflict (kode) do nothing;

create table if not exists blok_batas (
  id uuid primary key default gen_random_uuid(),
  location_id uuid not null references ref_location(id),
  versi int not null,
  geom geometry(MultiPolygon, 4326) not null,
  kelas text not null references ref_kelas_batas(kode),
  metode text not null check (metode in ('gnss_rtk', 'gnss_statik', 'total_station', 'foto_udara', 'digitasi_peta', 'bhumi', 'sintetis', 'lain')),
  tanggal_ukur date,
  epsg_asal int,
  job_id uuid references assignments(id) on delete set null,
  berkas text,
  ketelitian_m numeric check (ketelitian_m > 0),
  catatan text,
  status text not null default 'draf' check (status in ('draf', 'berlaku', 'diganti', 'ditolak')),
  jumlah_titik int, luas_m2 numeric, keliling_m numeric, temuan jsonb not null default '[]',
  dibuat_oleh uuid references profiles(id) default auth.uid(), dibuat_pada timestamptz not null default now(),
  disahkan_oleh uuid references profiles(id), disahkan_pada timestamptz, alasan text,
  unique (location_id, versi),
  check (kelas <> 'S' or metode = 'sintetis'), check (metode <> 'sintetis' or kelas = 'S'),
  check (kelas not in ('A', 'B') or (tanggal_ukur is not null and metode in ('gnss_rtk', 'gnss_statik', 'total_station')))
);
create unique index if not exists ux_blok_batas_berlaku on blok_batas (location_id) where status = 'berlaku';
create index if not exists ix_blok_batas_geom on blok_batas using gist (geom);
create index if not exists ix_blok_batas_kelas on blok_batas (kelas);
create index if not exists ix_blok_batas_job_id on blok_batas (job_id);
create index if not exists ix_blok_batas_dibuat_oleh on blok_batas (dibuat_oleh);
create index if not exists ix_blok_batas_disahkan_oleh on blok_batas (disahkan_oleh);
create table if not exists blok_batas_titik (batas_id uuid not null references blok_batas(id) on delete cascade, nomor int not null, nama text, x double precision not null, y double precision not null, z double precision, lat double precision not null, lon double precision not null, primary key (batas_id, nomor));
alter table blok_batas enable row level security; alter table blok_batas_titik enable row level security;
drop policy if exists blok_batas_baca on blok_batas; create policy blok_batas_baca on blok_batas for select using ((select my_role()) is not null);
drop policy if exists blok_batas_titik_baca on blok_batas_titik; create policy blok_batas_titik_baca on blok_batas_titik for select using ((select my_role()) is not null);
revoke all on blok_batas, blok_batas_titik from anon;
revoke insert, update, delete, truncate on blok_batas, blok_batas_titik from authenticated;

-- luas, keliling, jumlah titik dan nomor versi terisi sendiri
create or replace function blok_batas_isi() returns trigger language plpgsql set search_path = public as $$
begin
  new.geom := st_multi(st_collectionextract(st_makevalid(new.geom), 3));
  if st_isempty(new.geom) then raise exception 'Batas tidak membentuk bidang'; end if;
  new.luas_m2 := round(st_area(new.geom::geography)::numeric, 2);
  new.keliling_m := round(st_perimeter(new.geom::geography)::numeric, 2);
  new.jumlah_titik := st_npoints(new.geom) - st_nrings(new.geom);
  if tg_op = 'INSERT' then new.versi := coalesce((select max(versi) from blok_batas where location_id = new.location_id), 0) + 1; end if;
  return new;
end $$;
revoke all on function blok_batas_isi() from public, anon, authenticated;
drop trigger if exists trg_blok_batas_isi on blok_batas;
create trigger trg_blok_batas_isi before insert or update of geom on blok_batas for each row execute function blok_batas_isi();

-- pemeriksaan otomatis; hasilnya disimpan di kolom temuan
create or replace function batas_periksa(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare b blok_batas; l ref_location; t jsonb := '[]'; r record; lama numeric;
begin
  if (select my_role()) is null and current_user not in ('postgres', 'supabase_admin') then raise exception 'Tidak berhak'; end if;
  select * into b from blok_batas where id = p_id; if not found then raise exception 'Batas tidak ditemukan'; end if;
  select * into l from ref_location where id = b.location_id;
  for r in select coalesce(x.id_lokasi, x.code) blok, round(st_area(st_intersection(o.geom, b.geom)::geography)::numeric, 1) m2
           from blok_batas o join ref_location x on x.id = o.location_id
           where o.status = 'berlaku' and o.location_id <> b.location_id and o.geom && b.geom and st_intersects(o.geom, b.geom) loop
    if r.m2 >= 1 then t := t || jsonb_build_object('kode', 'tumpang', 'tingkat', 'peringatan', 'pesan', format('Tumpang tindih %s m2 dengan %s', r.m2, r.blok)); end if;
  end loop;
  if l.lat is not null and l.lon is not null and not st_contains(b.geom, st_setsrid(st_makepoint(l.lon, l.lat), 4326)) then
    t := t || jsonb_build_object('kode', 'pusat', 'tingkat', 'peringatan', 'pesan', format('Titik pusat blok berada %s m di luar batas', round(st_distance(b.geom::geography, st_setsrid(st_makepoint(l.lon, l.lat), 4326)::geography)::numeric)));
  end if;
  select luas_m2 into lama from blok_batas where location_id = b.location_id and status = 'berlaku' and id <> b.id;
  if lama > 0 and abs(b.luas_m2 - lama) / lama > 0.20 then
    t := t || jsonb_build_object('kode', 'luas_ubah', 'tingkat', 'peringatan', 'pesan', format('Luas berubah %s%% dari batas yang berlaku (%s m2 menjadi %s m2)', round((b.luas_m2 - lama) / lama * 100), lama, b.luas_m2));
  end if;
  if b.luas_m2 < 100 then t := t || jsonb_build_object('kode', 'luas_kecil', 'tingkat', 'peringatan', 'pesan', format('Luas hanya %s m2; periksa sistem koordinat dan urutan sudut', b.luas_m2)); end if;
  if b.luas_m2 > 20000000 then t := t || jsonb_build_object('kode', 'luas_besar', 'tingkat', 'peringatan', 'pesan', format('Luas %s ha; periksa sistem koordinat', round(b.luas_m2 / 10000))); end if;
  if st_numgeometries(b.geom) > 1 then t := t || jsonb_build_object('kode', 'banyak_bidang', 'tingkat', 'peringatan', 'pesan', format('Batas terdiri dari %s bidang terpisah', st_numgeometries(b.geom))); end if;
  if b.kelas = 'S' then t := t || jsonb_build_object('kode', 'sintetis', 'tingkat', 'catatan', 'pesan', 'Data sintetis, bukan hasil ukur'); end if;
  update blok_batas set temuan = t where id = p_id;
  return t;
end $$;
revoke all on function batas_periksa(uuid) from public, anon; grant execute on function batas_periksa(uuid) to authenticated;

-- satu pintu masuk batas: daftar sudut (titik) atau GeoJSON. Hasilnya selalu draf.
create or replace function batas_masuk(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare v_loc uuid; v_n int; v_epsg int := coalesce((p->>'epsg')::int, 4326); g geometry; v_id uuid; v_job uuid; r blok_batas; v_kelas text := upper(coalesce(p->>'kelas', '')); v_blok text := btrim(coalesce(p->>'blok', ''));
begin
  if not (coalesce((select is_section_head()), false) or (select my_role()::text) in ('data_processor', 'head_geodetic')) then raise exception 'Hanya Section Head, Head Geodetic, atau Data Processing yang memasukkan batas'; end if;
  select count(*), min(id::text)::uuid into v_n, v_loc from ref_location where id_lokasi = v_blok or code = v_blok;
  if v_n = 0 then raise exception 'Blok % tidak ditemukan; isi ID lokasi atau kode blok', v_blok; end if;
  if v_n > 1 then raise exception 'Kode % dipakai lebih dari satu blok; pakai ID lokasi', v_blok; end if;
  if not exists (select 1 from ref_kelas_batas where kode = v_kelas and aktif) then raise exception 'Kelas batas % tidak dikenal', v_kelas; end if;
  if not exists (select 1 from spatial_ref_sys where srid = v_epsg) then raise exception 'Sistem koordinat EPSG:% tidak dikenal', v_epsg; end if;
  if p ? 'geojson' then
    g := st_geomfromgeojson(coalesce(p->'geojson'->'geometry', p->'geojson')::text);
    if geometrytype(g) not in ('POLYGON', 'MULTIPOLYGON') then raise exception 'GeoJSON harus berisi Polygon atau MultiPolygon'; end if;
  else
    if jsonb_typeof(p->'titik') <> 'array' or jsonb_array_length(p->'titik') < 3 then raise exception 'Batas memerlukan minimal 3 sudut'; end if;
    if exists (select 1 from jsonb_array_elements(p->'titik') t where (t->>'x') is null or (t->>'y') is null) then raise exception 'Setiap sudut memerlukan x dan y'; end if;
    select st_makepolygon(st_addpoint(st_makeline(pt order by no), (array_agg(pt order by no))[1])) into g
    from (select st_makepoint((t->>'x')::float8, (t->>'y')::float8) pt, coalesce((t->>'no')::int, o::int) no from jsonb_array_elements(p->'titik') with ordinality q(t, o)) s;
  end if;
  g := st_force2d(st_setsrid(g, v_epsg));
  if not st_isvalid(g) then raise exception 'Garis batas memotong dirinya sendiri (%); periksa urutan sudut', st_isvalidreason(g); end if;
  if v_epsg <> 4326 then g := st_transform(g, 4326); end if;
  if st_xmin(g) < 94 or st_xmax(g) > 142 or st_ymin(g) < -12 or st_ymax(g) > 7 then raise exception 'Koordinat jatuh di luar Indonesia; periksa EPSG dan urutan x, y (x = timur atau bujur, y = utara atau lintang)'; end if;
  if nullif(p->>'job', '') is not null then select id into v_job from assignments where job_code = p->>'job'; if v_job is null then raise exception 'Job % tidak ditemukan', p->>'job'; end if; end if;
  insert into blok_batas (location_id, versi, geom, kelas, metode, tanggal_ukur, epsg_asal, job_id, berkas, ketelitian_m, catatan, dibuat_oleh)
  values (v_loc, 0, st_multi(g), v_kelas, coalesce(nullif(p->>'metode', ''), 'lain'), nullif(p->>'tanggal_ukur', '')::date, v_epsg, v_job, nullif(p->>'berkas', ''),
          coalesce(nullif(p->>'ketelitian_m', '')::numeric, (select ketelitian_m from ref_kelas_batas where kode = v_kelas)), nullif(p->>'catatan', ''), auth.uid())
  returning id into v_id;
  if not (p ? 'geojson') then
    insert into blok_batas_titik (batas_id, nomor, nama, x, y, z, lat, lon)
    select v_id, no, nama, x, y, z, st_y(w), st_x(w) from (select coalesce((t->>'no')::int, o::int) no, nullif(t->>'nama', '') nama, (t->>'x')::float8 x, (t->>'y')::float8 y, nullif(t->>'z', '')::float8 z,
      st_transform(st_setsrid(st_makepoint((t->>'x')::float8, (t->>'y')::float8), v_epsg), 4326) w from jsonb_array_elements(p->'titik') with ordinality q(t, o)) s;
  end if;
  perform batas_periksa(v_id);
  select * into r from blok_batas where id = v_id;
  return jsonb_build_object('id', r.id, 'versi', r.versi, 'luas_m2', r.luas_m2, 'keliling_m', r.keliling_m, 'jumlah_titik', r.jumlah_titik, 'status', r.status, 'temuan', r.temuan);
end $$;
revoke all on function batas_masuk(jsonb) from public, anon; grant execute on function batas_masuk(jsonb) to authenticated;

-- Section Head mengesahkan atau menolak draf
create or replace function batas_sahkan(p_id uuid, p_setuju boolean, p_alasan text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare b blok_batas;
begin
  if not coalesce((select is_section_head()), false) then raise exception 'Hanya Section Head yang mengesahkan batas'; end if;
  select * into b from blok_batas where id = p_id for update; if not found then raise exception 'Batas tidak ditemukan'; end if;
  if b.status <> 'draf' then raise exception 'Hanya draf yang bisa disahkan atau ditolak'; end if;
  if not p_setuju then
    if coalesce(btrim(p_alasan), '') = '' then raise exception 'Alasan penolakan wajib diisi'; end if;
    update blok_batas set status = 'ditolak', alasan = p_alasan, disahkan_oleh = auth.uid(), disahkan_pada = now() where id = p_id;
  else
    perform batas_periksa(p_id);
    update blok_batas set status = 'diganti' where location_id = b.location_id and status = 'berlaku';
    update blok_batas set status = 'berlaku', alasan = nullif(btrim(p_alasan), ''), disahkan_oleh = auth.uid(), disahkan_pada = now() where id = p_id;
  end if;
  insert into audit_log (actor, table_name, row_id, action, new_data) values (auth.uid(), 'blok_batas', p_id::text, case when p_setuju then 'batas_sahkan' else 'batas_tolak' end,
    jsonb_build_object('location_id', b.location_id, 'versi', b.versi, 'kelas', b.kelas, 'luas_m2', b.luas_m2, 'alasan', p_alasan));
  return (select jsonb_build_object('id', id, 'status', status, 'versi', versi) from blok_batas where id = p_id);
end $$;
revoke all on function batas_sahkan(uuid, boolean, text) from public, anon; grant execute on function batas_sahkan(uuid, boolean, text) to authenticated;

-- batas untuk peta: yang berlaku, dan draf bila diminta
create or replace function batas_geojson(p_draf boolean default false) returns jsonb language sql stable security definer set search_path = public as $$
  select case when (select my_role()) is null then null else jsonb_build_object('type', 'FeatureCollection', 'features', coalesce(jsonb_agg(jsonb_build_object('type', 'Feature', 'geometry', st_asgeojson(b.geom, 7)::jsonb,
    'properties', jsonb_build_object('id', b.id, 'location_id', b.location_id, 'kode', l.code, 'nama', l.name, 'id_lokasi', l.id_lokasi, 'kawasan', a.name, 'regional', a.regional_kode, 'klas', l.klas, 'kelas', b.kelas, 'metode', b.metode,
      'tanggal_ukur', b.tanggal_ukur, 'epsg_asal', b.epsg_asal, 'ketelitian_m', b.ketelitian_m, 'luas_m2', b.luas_m2, 'keliling_m', b.keliling_m, 'jumlah_titik', b.jumlah_titik, 'versi', b.versi, 'status', b.status, 'temuan', b.temuan,
      'catatan', b.catatan, 'dibuat_pada', b.dibuat_pada, 'disahkan_pada', b.disahkan_pada, 'job', (select job_code from assignments j where j.id = b.job_id))) order by l.code), '[]'::jsonb)) end
  from blok_batas b join ref_location l on l.id = b.location_id left join ref_area a on a.code = l.area_code
  where b.status = 'berlaku' or (p_draf and b.status = 'draf');
$$;
revoke all on function batas_geojson(boolean) from public, anon; grant execute on function batas_geojson(boolean) to authenticated;

-- data contoh kelas S: satu poligon tak beraturan di sekitar titik pusat tiap blok yang belum punya batas.
-- Bentuk dan ukurannya ditentukan dari kode blok, jadi hasilnya sama setiap kali dijalankan.
create or replace function batas_sintetis_buat() returns jsonb language plpgsql security definer set search_path = public as $$
declare l record; n int; i int; r0 float8; d float8; az float8; pts geometry[]; g geometry; v_id uuid; jml int := 0; h bigint;
begin
  for l in select x.* from ref_location x where x.lat is not null and x.lon is not null and x.area_code is not null and not exists (select 1 from blok_batas b where b.location_id = x.id) order by x.code loop
    h := abs(hashtext(l.code)::bigint);
    r0 := case l.kind when 'landbank' then 260 when 'macroinfra' then 90 when 'komersial' then 80 when 'tmd' then 60 else 150 end * (0.8 + (h % 50) / 100.0);
    n := 7 + (h % 5)::int; pts := '{}';
    for i in 0 .. n - 1 loop
      az := (2 * pi() * i / n) + ((abs(hashtext(l.code || ':a' || i)::bigint) % 30) - 15) * pi() / 180 / 2;
      d := r0 * (0.72 + (abs(hashtext(l.code || ':r' || i)::bigint) % 56) / 100.0);
      pts := pts || st_project(st_setsrid(st_makepoint(l.lon, l.lat), 4326)::geography, d, az)::geometry;
    end loop;
    g := st_makepolygon(st_makeline(pts || pts[1]));
    insert into blok_batas (location_id, versi, geom, kelas, metode, epsg_asal, catatan, status, disahkan_pada, alasan)
    values (l.id, 0, st_multi(g), 'S', 'sintetis', 4326, 'DATA SINTETIS untuk uji alur. Bukan hasil ukur.', 'berlaku', now(), 'dibuat oleh batas_sintetis_buat()') returning id into v_id;
    insert into blok_batas_titik (batas_id, nomor, nama, x, y, lat, lon) select v_id, o, 'S' || o, st_x(pt), st_y(pt), st_y(pt), st_x(pt) from unnest(pts) with ordinality q(pt, o);
    jml := jml + 1;
  end loop;
  perform batas_periksa(id) from blok_batas where kelas = 'S' and status = 'berlaku';
  return jsonb_build_object('dibuat', jml, 'sintetis_total', (select count(*) from blok_batas where kelas = 'S'), 'blok_tanpa_batas', (select count(*) from ref_location x where not exists (select 1 from blok_batas b where b.location_id = x.id and b.status = 'berlaku')));
end $$;
create or replace function batas_sintetis_hapus() returns int language plpgsql security definer set search_path = public as $$
declare n int; begin delete from blok_batas where kelas = 'S'; get diagnostics n = row_count; return n; end $$;
revoke all on function batas_sintetis_buat() from public, anon, authenticated;
revoke all on function batas_sintetis_hapus() from public, anon, authenticated;

comment on table ref_kelas_batas is 'Data induk kelas mutu batas blok (v2.9.2); angka ketelitian adalah acuan dan bisa diubah';
comment on table blok_batas is 'Batas blok sebagai poligon berversi (v2.9.2); satu blok satu batas berstatus berlaku';
comment on column blok_batas.geom is 'Poligon batas dalam WGS84 (EPSG:4326); koordinat asal disimpan di blok_batas_titik';
comment on column blok_batas.kelas is 'Kelas mutu batas: A, B, C, D, atau S (sintetis)';
comment on column blok_batas.metode is 'Cara batas diperoleh: gnss_rtk, gnss_statik, total_station, foto_udara, digitasi_peta, bhumi, sintetis, lain';
comment on column blok_batas.epsg_asal is 'Kode EPSG sistem koordinat data saat dimasukkan';
comment on column blok_batas.status is 'draf, berlaku, diganti, atau ditolak';
comment on column blok_batas.temuan is 'Hasil pemeriksaan otomatis: tumpang tindih, titik pusat di luar batas, perubahan luas';
comment on column blok_batas.luas_m2 is 'Luas elipsoid dalam meter persegi, dihitung sendiri dari poligon';
comment on table blok_batas_titik is 'Sudut batas (patok) tiap versi batas, dengan koordinat asal dan lintang bujur';
select catat_migrasi(60, '60_v292.sql', null, 'batas poligon blok berkelas, pemeriksaan otomatis, pengesahan, data sintetis');
notify pgrst, 'reload schema';
