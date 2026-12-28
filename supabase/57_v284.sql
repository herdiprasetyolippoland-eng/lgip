-- LGIP v2.8.4 — tautan Ruang kendali hanya lihat, tanpa akun
--   Untuk pemantau (Head of Masterplanning) selama akunnya belum ada. Pemegang tautan hanya menerima ringkasan
--   yang disusun fungsi kendali_buka: jumlah job, kesiapan tiap tim, dan daftar job aktif (kode, lokasi, tahap,
--   persen, PIC, tenggat). TIDAK termasuk: posisi GPS petugas, nomor telepon, email, berkas ukur, titik kontrol,
--   KPI perorangan, dan tidak ada jalan untuk mengubah apa pun.
--   Tautan lahir dalam keadaan TERTUTUP. Section Head membuka, menutup dan menggantinya (tautan_kendali).
--   Setiap pembukaan dihitung, supaya pemakaian yang tidak wajar terlihat.
-- Tidak mengubah data yang ada. Aman dijalankan berulang.
-- =====================================================================
create table if not exists cc_tautan (id int primary key default 1 check (id = 1), kunci text not null default encode(gen_random_bytes(16), 'hex'), aktif boolean not null default false,
  diubah_at timestamptz not null default now(), oleh uuid, dibuka int not null default 0, dibuka_at timestamptz);
insert into cc_tautan (id) values (1) on conflict do nothing;
alter table cc_tautan enable row level security;
revoke all on cc_tautan from anon, authenticated;

create or replace function tautan_kendali(p_ganti boolean default false, p_aktif boolean default null) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
begin
  if not is_section_head() then raise exception 'Tautan Ruang kendali diatur Section Head.'; end if;
  if p_ganti then update cc_tautan set kunci = encode(gen_random_bytes(16), 'hex'), diubah_at = now(), oleh = auth.uid(), dibuka = 0, dibuka_at = null; end if;
  if p_aktif is not null then update cc_tautan set aktif = p_aktif, diubah_at = now(), oleh = auth.uid(); end if;
  return (select jsonb_build_object('kunci', kunci, 'aktif', aktif, 'diubah_at', diubah_at, 'dibuka', dibuka, 'dibuka_at', dibuka_at) from cc_tautan);
end $$;
revoke all on function tautan_kendali(boolean, boolean) from public, anon;
grant execute on function tautan_kendali(boolean, boolean) to authenticated;

create or replace function kendali_buka(p_kunci text) returns jsonb language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  if p_kunci is null or length(p_kunci) < 32 or not exists (select 1 from cc_tautan where aktif and kunci = p_kunci) then return jsonb_build_object('ok', false); end if;
  update cc_tautan set dibuka = dibuka + 1, dibuka_at = now();
  with j as (
    select b.id, b.job_code, b.title, b.category, b.on_hold, b.due_date, rg.id as rid, b.region_code as tim, coalesce(b.location_name, a.location_text) as lokasi, l.lat, l.lon,
           b.pic_name as pic, b.wo_code as wo, coalesce(b.terlambat, false) as telat, coalesce(b.giliran_nama, b.stage_name) as tahap, b.stage_pct as persen
    from v_job_board b join assignments a on a.id = b.id left join ref_location l on l.id = a.location_id left join regions rg on rg.code = b.region_code
    where b.step not in ('selesai','batal') and b.job_approval = 'approved')
  select jsonb_build_object('ok', true, 'pada', now(),
    'ringkas', jsonb_build_object('job_aktif', (select count(*) from j), 'lapangan', (select count(*) from j where category <> 'studio'), 'studio', (select count(*) from j where category = 'studio'),
      'terlambat', (select count(*) from j where telat), 'ditahan', (select count(*) from j where on_hold),
      'selesai_bulan_ini', (select count(*) from v_job_board where step = 'selesai' and sejak >= date_trunc('month', now())),
      'wo_terbuka', (select count(*) from work_orders where status in ('baru','diproses')), 'permintaan_baru', (select count(*) from wo_permintaan where status = 'baru')),
    'tim', (select coalesce(jsonb_agg(jsonb_build_object('tim', r.code, 'nama', r.name, 'job', (select count(*) from j where rid = r.id), 'terlambat', (select count(*) from j where rid = r.id and telat),
        'personel', (select count(*) from profiles p where p.active and p.region_id = r.id and p.role in ('surveyor','asisten_surveyor','data_processor')),
        'tidak_hadir', (select count(distinct v.profile_id) from leaves v join profiles p on p.id = v.profile_id where p.active and p.region_id = r.id and region_today(r.id) between v.start_date and v.end_date),
        'alat', (select count(*) from equipment e where e.region_id = r.id and e.status not in ('retired','procurement')), 'alat_siap', (select count(*) from equipment e where e.region_id = r.id and equipment_usable(e.id, region_today(r.id)))) order by r.id), '[]')
      from regions r where exists (select 1 from profiles p where p.active and p.region_id = r.id)),
    'job', (select coalesce(jsonb_agg(jsonb_build_object('kode', job_code, 'judul', title, 'tim', tim, 'lokasi', lokasi, 'lat', lat, 'lon', lon, 'kategori', category, 'tahap', tahap,
        'persen', persen, 'pic', pic, 'tenggat', due_date, 'terlambat', telat, 'ditahan', on_hold, 'wo', wo) order by telat desc, due_date, job_code), '[]') from j))
  into v;
  return v;
end $$;
revoke all on function kendali_buka(text) from public;
grant execute on function kendali_buka(text) to anon, authenticated;
