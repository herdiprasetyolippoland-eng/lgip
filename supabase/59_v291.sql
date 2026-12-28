-- =====================================================================
-- LGIP v2.9.1 — wilayah kerja Regional, Kawasan, Blok dan klasifikasi blok
--   Sumber: berkas "LGIP Wilayah Kerja - Usulan ID Lokasi.xlsx" (disetujui Section Head 29 Des 2026).
--   1. ref_regional  : 8 regional (kode 3 huruf).
--   2. ref_area      : menjadi tabel Kawasan. 23 kawasan baru, masing-masing di bawah satu regional.
--                      Kawasan lama yang tidak lagi dipakai blok mana pun dihapus.
--   3. ref_klas_blok : 14 klasifikasi (EX-01 sampai EX-04, LB-01 sampai LB-04, FD-01 sampai FD-05, AD).
--   4. ref_location  : lewat petakan_blok(), tiap blok mendapat kawasan baru, klasifikasi, dan ID lokasi REGIONAL-KAWASAN-BLOK.
--                      ID lokasi terisi sendiri dan ikut berubah bila blok dipindah kawasan.
--                      Kode blok TIDAK berubah, jadi kode job dan nama berkas tetap sama.
--                      Kawasan sebelum perubahan disimpan di kolom area_lama.
--   Klasifikasi adalah atribut terpisah yang bisa diubah di Portal, Data induk, Blok atau proyek.
--   Bila dijalankan ulang: klasifikasi yang sudah diubah tangan tidak ditimpa.
-- =====================================================================

create table if not exists ref_regional (kode text primary key check (kode ~ '^[A-Z]{3}$'), nama text not null unique, urut int not null default 99, region_id smallint references regions(id), aktif boolean not null default true);
alter table ref_regional enable row level security;
drop policy if exists ref_regional_baca on ref_regional; create policy ref_regional_baca on ref_regional for select using ((select my_role()) is not null);
drop policy if exists ref_regional_tulis on ref_regional; create policy ref_regional_tulis on ref_regional for all using ((select is_section_head())) with check ((select is_section_head()));
revoke all on ref_regional from anon;
create index if not exists ix_ref_regional_region_id on ref_regional (region_id);
insert into ref_regional (kode, nama, urut, region_id) values
  ('LKR', 'Lippo Karawaci', 1, (select id from regions where code = 'LKC')),
  ('LCK', 'Lippo Cikarang', 2, (select id from regions where code = 'CKR')),
  ('GMT', 'GMTD', 3, (select id from regions where code = 'GMTD')),
  ('GJK', 'Greater Jakarta', 4, (select id from regions where code = 'LKC')),
  ('RWS', 'Regional West', 5, (select id from regions where code = 'LKC')),
  ('RES', 'Regional East', 6, (select id from regions where code = 'LKC')),
  ('SPR', 'Special Project', 7, (select id from regions where code = 'LKC')),
  ('SDH', 'San Diego Hills', 8, (select id from regions where code = 'CKR'))
on conflict (kode) do nothing;

create table if not exists ref_klas_blok (kode text primary key, nama text not null, kelompok text not null, urut int not null default 99, aktif boolean not null default true);
alter table ref_klas_blok enable row level security;
drop policy if exists ref_klas_blok_baca on ref_klas_blok; create policy ref_klas_blok_baca on ref_klas_blok for select using ((select my_role()) is not null);
drop policy if exists ref_klas_blok_tulis on ref_klas_blok; create policy ref_klas_blok_tulis on ref_klas_blok for all using ((select is_section_head())) with check ((select is_section_head()));
revoke all on ref_klas_blok from anon;
insert into ref_klas_blok (kode, nama, kelompok, urut) values
  ('EX-01', 'Existing Cluster', 'Existing Area', 1),
  ('EX-02', 'Cluster Infill / Remaining Lots', 'Existing Area', 2),
  ('EX-03', 'Cluster Expansion Area', 'Existing Area', 3),
  ('EX-04', 'Existing Estate Facility', 'Existing Area', 4),
  ('LB-01', 'Undeveloped Landbank', 'Landbank Area', 5),
  ('LB-02', 'Landbank Reserved', 'Landbank Area', 6),
  ('LB-03', 'Landbank Under Planning', 'Landbank Area', 7),
  ('LB-04', 'Landbank Expansion Reserve', 'Landbank Area', 8),
  ('FD-01', 'Planned Residential', 'Future Development Area', 9),
  ('FD-02', 'Planned Commercial', 'Future Development Area', 10),
  ('FD-03', 'Planned Mixed Use', 'Future Development Area', 11),
  ('FD-04', 'Planned Facility', 'Future Development Area', 12),
  ('FD-05', 'Planned Infrastructure', 'Future Development Area', 13),
  ('AD', 'Active Development Project', 'Active Development Project', 14)
on conflict (kode) do nothing;

alter table ref_area add column if not exists regional_kode text references ref_regional(kode), add column if not exists kode3 text;
alter table ref_location add column if not exists klas text references ref_klas_blok(kode), add column if not exists id_lokasi text, add column if not exists area_lama text;
create index if not exists ix_ref_area_regional_kode on ref_area (regional_kode);
create index if not exists ix_ref_location_klas on ref_location (klas);

-- kawasan baru: kode = kode regional + kode kawasan
insert into ref_area (code, name, region_id, sort, lat, lon, regional_kode, kode3) values
  ('LKRCEN', 'Lippo Karawaci Central', (select region_id from ref_regional where kode = 'LKR'), 10, -6.23541, 106.59795, 'LKR', 'CEN'),
  ('LKRWES', 'Lippo Karawaci West', (select region_id from ref_regional where kode = 'LKR'), 20, -6.22558, 106.58993, 'LKR', 'WES'),
  ('LKRNOR', 'Lippo Karawaci North', (select region_id from ref_regional where kode = 'LKR'), 30, -6.21915, 106.62222, 'LKR', 'NOR'),
  ('LKRPSG', 'Park Serpong', (select region_id from ref_regional where kode = 'LKR'), 40, -6.26614, 106.58313, 'LKR', 'PSG'),
  ('LCKCKG', 'Lippo Cikarang', (select region_id from ref_regional where kode = 'LCK'), 50, -6.33911, 107.15769, 'LCK', 'CKG'),
  ('LCKKIE', 'LKIE Karawang', (select region_id from ref_regional where kode = 'LCK'), 60, -6.35684, 107.2668, 'LCK', 'KIE'),
  ('GMTMKS', 'GMTD Makassar', (select region_id from ref_regional where kode = 'GMT'), 70, -5.18882, 119.39184, 'GMT', 'MKS'),
  ('GJKTJB', 'Tanjung Burung', (select region_id from ref_regional where kode = 'GJK'), 80, -6.0481, 106.63755, 'GJK', 'TJB'),
  ('GJKPLM', 'Pulo Mas', (select region_id from ref_regional where kode = 'GJK'), 90, -6.16814, 106.88032, 'GJK', 'PLM'),
  ('GJKRPN', 'Rumpin', (select region_id from ref_regional where kode = 'GJK'), 100, -6.46734, 106.64412, 'GJK', 'RPN'),
  ('GJKSTL', 'Sentul', (select region_id from ref_regional where kode = 'GJK'), 110, -6.56262, 106.84702, 'GJK', 'STL'),
  ('GJKPCK', 'Puncak', (select region_id from ref_regional where kode = 'GJK'), 120, -6.7119, 107.03647, 'GJK', 'PCK'),
  ('RWSLAB', 'Labersa Development', (select region_id from ref_regional where kode = 'RWS'), 130, 0.44745, 101.48233, 'RWS', 'LAB'),
  ('RWSLPG', 'Lampung', (select region_id from ref_regional where kode = 'RWS'), 140, -5.43382, 105.26388, 'RWS', 'LPG'),
  ('RWSSRG', 'Serang', (select region_id from ref_regional where kode = 'RWS'), 150, -6.14544, 106.2842, 'RWS', 'SRG'),
  ('RWSPWK', 'Purwakarta', (select region_id from ref_regional where kode = 'RWS'), 160, -6.43318, 107.50573, 'RWS', 'PWK'),
  ('RESSMG', 'Semarang', (select region_id from ref_regional where kode = 'RES'), 170, -6.95209, 110.38477, 'RES', 'SMG'),
  ('RESSDA', 'Sidoarjo', (select region_id from ref_regional where kode = 'RES'), 180, -7.35593, 112.70486, 'RES', 'SDA'),
  ('RESMDO', 'Manado', (select region_id from ref_regional where kode = 'RES'), 190, 1.49014, 124.90096, 'RES', 'MDO'),
  ('RESTTE', 'Ternate', (select region_id from ref_regional where kode = 'RES'), 200, 0.7825, 127.3627, 'RES', 'TTE'),
  ('RESSTN', 'Sentani', (select region_id from ref_regional where kode = 'RES'), 210, -2.55485, 140.5181, 'RES', 'STN'),
  ('SDHKRW', 'San Diego Hills Karawang', (select region_id from ref_regional where kode = 'SDH'), 220, null, null, 'SDH', 'KRW'),
  ('SDHSNT', 'San Diego Hills Sentul', (select region_id from ref_regional where kode = 'SDH'), 230, -6.55968, 106.87737, 'SDH', 'SNT')
on conflict (code) do update set regional_kode = excluded.regional_kode, kode3 = excluded.kode3;

-- ID lokasi terisi sendiri
create or replace function id_lokasi_isi() returns trigger language plpgsql set search_path = public as $$
begin
  new.id_lokasi := (select a.regional_kode || '-' || a.kode3 || '-' || new.code from ref_area a where a.code = new.area_code and a.regional_kode is not null and a.kode3 is not null);
  return new;
end $$;
revoke all on function id_lokasi_isi() from public, anon, authenticated;
drop trigger if exists trg_id_lokasi on ref_location;
create trigger trg_id_lokasi before insert or update on ref_location for each row execute function id_lokasi_isi();
create or replace function id_lokasi_kawasan() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.regional_kode is distinct from old.regional_kode or new.kode3 is distinct from old.kode3 then update ref_location set code = code where area_code = new.code; end if;
  return new;
end $$;
revoke all on function id_lokasi_kawasan() from public, anon, authenticated;
drop trigger if exists trg_id_lokasi_kawasan on ref_area;
create trigger trg_id_lokasi_kawasan after update on ref_area for each row execute function id_lokasi_kawasan();

-- Pemetaan blok ke kawasan dan klasifikasi. Daftar bloknya data internal dan tidak disimpan di repo;
-- dijalankan sekali oleh admin database: select petakan_blok('[{"kode":"...","kawasan":"...","klas":"..."}]'::jsonb);
-- Kawasan hanya dipindah bila blok masih di kawasan lama; klasifikasi hanya diisi bila masih kosong.
create or replace function petakan_blok(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare n int; h int;
begin
  with v as (select x->>'kode' kode, x->>'kawasan' kawasan, x->>'klas' klas from jsonb_array_elements(p) x)
  update ref_location l set area_lama = case when a.regional_kode is null then l.area_code else l.area_lama end, area_code = case when a.regional_kode is null or l.area_code is null then v.kawasan else l.area_code end, klas = coalesce(l.klas, v.klas)
  from v left join ref_location x on x.code = v.kode left join ref_area a on a.code = x.area_code where l.code = v.kode and l.id = x.id;
  get diagnostics n = row_count;
  update ref_location set code = code where id_lokasi is null and area_code in (select code from ref_area where regional_kode is not null);
  delete from ref_area a where a.regional_kode is null and not exists (select 1 from ref_location l where l.area_code = a.code);
  get diagnostics h = row_count;
  return jsonb_build_object('blok_dipetakan', n, 'kawasan_lama_dihapus', h, 'blok_tanpa_id', (select count(*) from ref_location where id_lokasi is null));
end $$;
revoke all on function petakan_blok(jsonb) from public, anon, authenticated;
update ref_location set code = code where id_lokasi is null and area_code in (select code from ref_area where regional_kode is not null);
create unique index if not exists ux_ref_location_id_lokasi on ref_location (id_lokasi) where id_lokasi is not null;

-- kawasan lama yang tidak lagi dipakai
delete from ref_area a where a.regional_kode is null and not exists (select 1 from ref_location l where l.area_code = a.code);

comment on table ref_regional is 'Data induk regional (v2.9.1): tingkat teratas wilayah kerja';
comment on table ref_klas_blok is 'Data induk klasifikasi blok (v2.9.1): Existing, Landbank, Future Development, Active Development';
comment on table ref_area is 'Data induk kawasan: satu kawasan berada di bawah satu regional';
comment on column ref_area.regional_kode is 'Regional induk kawasan';
comment on column ref_area.kode3 is 'Kode kawasan tiga huruf, bagian tengah ID lokasi';
comment on column ref_location.klas is 'Klasifikasi blok; atribut terpisah dari ID lokasi, diubah di Portal';
comment on column ref_location.id_lokasi is 'ID lokasi REGIONAL-KAWASAN-BLOK; terisi sendiri dari kawasan dan kode blok';
comment on column ref_location.area_lama is 'Kawasan sebelum susunan Regional, Kawasan, Blok (v2.9.1)';
select catat_migrasi(59, '59_v291.sql', null, 'wilayah kerja Regional, Kawasan, Blok dan klasifikasi blok');
notify pgrst, 'reload schema';
