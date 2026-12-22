-- =====================================================================
-- LGIP v0.4.6 — PENANGGUNG JAWAB INSTRUMEN = DATA PROCESSING REGIONAL
-- Semua alat ukur (bukan lisensi software) dipegang Data Processing di tim alat itu berada.
-- Jalankan setelah 10_v045.sql (dan 11). Aman dijalankan ulang.
-- =====================================================================
-- pilihan dipertahankan bila Data Processing aktif di tim itu; selain itu diisi Data Processing tim tersebut
create or replace function equipment_dp(p_region smallint, p_holder uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select coalesce(
    (select id from personnel where id = p_holder and position = 'data_processor' and region_id = p_region and active),
    (select id from personnel where position = 'data_processor' and region_id = p_region and active order by code limit 1),
    p_holder)
$$;
create or replace function equipment_dp_guard() returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.holder_personnel_id := equipment_dp(new.region_id, new.holder_personnel_id);
  new.holder_id := (select profile_id from personnel where id = new.holder_personnel_id);
  return new;
end $$;
drop trigger if exists trg_equipment_holder on equipment;
create trigger trg_equipment_holder before insert or update of holder_personnel_id, region_id on equipment
  for each row execute function equipment_dp_guard();

-- riwayat pemindahan mencatat penanggung jawab yang sebenarnya tersimpan
create or replace function transfer_equipment(p_ids uuid[], p_region smallint, p_holder uuid, p_note text) returns int
language plpgsql security definer set search_path = public as $$
declare e record; n int := 0; v_holder uuid;
begin
  if not is_section_head() then raise exception 'Pemindahan instrumen: wewenang Section Head.'; end if;
  if coalesce(trim(p_note), '') = '' then raise exception 'Keterangan pemindahan wajib diisi (mis. no. berita acara).'; end if;
  if p_region is null then raise exception 'Pilih tim tujuan.'; end if;
  v_holder := equipment_dp(p_region, p_holder);
  for e in select id, region_id, holder_personnel_id from equipment where id = any(p_ids) for update loop
    if e.region_id is distinct from p_region or e.holder_personnel_id is distinct from v_holder then
      update equipment set region_id = p_region, holder_personnel_id = v_holder, updated_at = now() where id = e.id;
      insert into equipment_transfers (equipment_id, from_region, to_region, from_holder, to_holder, note)
      values (e.id, e.region_id, p_region, e.holder_personnel_id, v_holder, trim(p_note));
      n := n + 1;
    end if;
  end loop;
  if n = 0 then raise exception 'Tidak ada alat yang berpindah.'; end if;
  return n;
end $$;

create or replace view v_equipment_register with (security_invoker = true) as
select e.id, e.code as id_instrumen, rg.code as tim, e.region_id,
       case e.kind when 'GNSS' then 'Receiver GNSS' when 'TOTAL_STATION' then 'Total station' when 'WATERPASS' then 'Waterpass'
                   when 'DRONE' then 'Drone' when 'LIDAR' then 'LiDAR' else 'Lainnya' end as jenis,
       e.kind, e.brand as merk, e.model as tipe, e.serial_no as nomor_seri, e.serial_verified,
       p.code as pemegang_id, p.full_name as nama_pemegang,
       case e.condition when 'baik' then 'Baik' when 'perlu_servis' then 'Perlu servis' when 'rusak' then 'Rusak' end as kondisi,
       case e.status when 'available' then 'Tersedia' when 'in_use' then 'Dipakai' when 'maintenance' then 'Servis'
                     when 'broken' then 'Rusak' when 'procurement' then 'Belum tersedia' else 'Tidak aktif' end as status_pakai,
       e.status,
       case e.ownership when 'milik_sendiri' then 'Milik sendiri' when 'dalam_pengadaan' then 'Dalam pengadaan' when 'sewa' then 'Sewa' else 'Vendor / konsultan' end as kepemilikan,
       e.calibration_required as wajib_kalibrasi,
       (select max(calibrated_on) from equipment_calibrations k where k.equipment_id = e.id) as kalibrasi_terakhir,
       (select max(valid_until) from equipment_calibrations k where k.equipment_id = e.id) as berlaku_sd,
       equipment_cal_status(e.id) as status_kalibrasi,
       equipment_usable(e.id) as boleh_dipakai,
       e.data_source as sumber_data,
       -- penggunaan hari ini dari Field App (check-in membawa daftar alat)
       (select string_agg(distinct pf.full_name, ', ') from field_checkins c join profiles pf on pf.id = c.user_id
         where e.id = any(c.equipment_ids) and c.kind = 'check_in' and (c.at at time zone 'Asia/Jakarta')::date = wib_today()) as dipakai_hari_ini,
       array_remove(array[
         case when e.serial_no is null then 'nomor seri kosong' end,
         case when e.serial_no is not null and not e.serial_verified then 'nomor seri belum terverifikasi / sintetis' end,
         case when e.condition is null then 'kondisi belum diisi' end,
         case when e.status = 'procurement' and e.condition is not null then 'kondisi diisi padahal alat belum tersedia' end,
         case when e.holder_personnel_id is null then 'pemegang belum ditetapkan' end,
         case when rg.code is not null and e.code !~ ('-' || rg.code || '-') then 'kode tim pada ID tidak sama dengan kolom Tim' end,
         case when e.calibration_required and not exists (select 1 from equipment_calibrations k where k.equipment_id = e.id)
              and e.status <> 'procurement' then 'riwayat kalibrasi kosong' end,
         case when e.calibration_required and (select k.data_source from equipment_calibrations k where k.equipment_id = e.id order by k.valid_until desc limit 1) ilike '%sintetis%'
              then 'sertifikat kalibrasi belum aktual' end,
         case when p.id is not null and (p.position is distinct from 'data_processor' or p.region_id is distinct from e.region_id or not p.active)
              then 'penanggung jawab bukan Data Processing regional' end
       ], null) as temuan_data
from equipment e
left join regions rg on rg.id = e.region_id
left join personnel p on p.id = e.holder_personnel_id
where e.status <> 'retired';

-- selaraskan data yang ada, dengan jejak di riwayat pemindahan
insert into equipment_transfers (equipment_id, from_region, to_region, from_holder, to_holder, note, moved_by)
select id, region_id, region_id, holder_personnel_id, equipment_dp(region_id, holder_personnel_id), 'Ketentuan Section Head: penanggung jawab instrumen = Data Processing regional', null
  from equipment where status <> 'retired' and holder_personnel_id is distinct from equipment_dp(region_id, holder_personnel_id);
update equipment set region_id = region_id where status <> 'retired' and holder_personnel_id is distinct from equipment_dp(region_id, holder_personnel_id);
revoke execute on function equipment_dp(smallint, uuid), equipment_dp_guard() from public, anon, authenticated;
