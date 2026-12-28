-- LGIP v2.8.3 — aturan job, tautan permintaan, alat per tim
--   1. Job hanya dapat dibuat dari Work Order yang terbit (status baru atau diproses). Berlaku untuk job yang dibuat
--      Section Head dan untuk usulan job Data Processing. Job lanjutan mewarisi Work Order job asalnya.
--      Penerbitan job tetap hanya oleh Section Head (aturan lama, tidak diubah).
--   2. PIC Surveyor, Asisten Surveyor dan Data Processing boleh membaca tautan permintaan yang sedang dibuka,
--      untuk dibagikan ke divisi lain saat koordinasi di lapangan. Mengatur (buka, tutup, ganti) tetap Section Head.
--   3. Divisi baru di formulir permintaan: Quantity Surveyor, dan Survey & Pemetaan (internal) untuk permintaan
--      pekerjaan studio dari Data Processing dan PIC Surveyor.
--   4. Alat hanya bisa dicatat dipakai oleh personel dari tim pemilik alat itu.
-- Tidak mengubah atau menghapus data yang sudah ada. Aman dijalankan berulang.
-- =====================================================================

-- ---------- 1. job wajib dari Work Order ----------
insert into app_setting (key, value) values ('job_wajib_wo', 'true') on conflict (key) do nothing;

create or replace function job_wajib_wo() returns trigger language plpgsql security definer set search_path = public as $$
declare v_wo uuid; v_st text;
begin
  if coalesce((select value from app_setting where key = 'job_wajib_wo'), 'true') <> 'true'::jsonb then return new; end if;
  if tg_table_name = 'usulan_job' then
    v_wo := nullif(new.isi->>'work_order_id', '')::uuid;
  else
    if new.work_order_id is null and new.lanjutan_dari is not null then
      select work_order_id into new.work_order_id from assignments where id = new.lanjutan_dari;
    end if;
    v_wo := new.work_order_id;
  end if;
  if v_wo is null then raise exception 'Job hanya dapat dibuat dari Work Order yang terbit. Pilih Work Order lebih dulu.'; end if;
  select status into v_st from work_orders where id = v_wo;
  if v_st is null then raise exception 'Work Order tidak ditemukan. Pilih Work Order dari daftar.'; end if;
  if tg_table_name = 'assignments' then
    if new.lanjutan_dari is not null then return new; end if;   -- job lanjutan boleh menyusul Work Order yang sudah selesai
  end if;
  if v_st not in ('baru','diproses') then raise exception 'Work Order ini sudah %. Job hanya dapat dibuat dari Work Order yang masih terbit.', case v_st when 'selesai' then 'selesai' when 'ditolak' then 'ditolak' else 'dibatalkan' end; end if;
  return new;
end $$;
revoke all on function job_wajib_wo() from public, anon, authenticated;

drop trigger if exists trg_000_wajib_wo on assignments;
create trigger trg_000_wajib_wo before insert on assignments for each row execute function job_wajib_wo();
drop trigger if exists trg_000_wajib_wo on usulan_job;
create trigger trg_000_wajib_wo before insert or update of isi on usulan_job for each row execute function job_wajib_wo();

-- ---------- 2. tautan permintaan untuk petugas lapangan ----------
create or replace function tautan_bagikan() returns jsonb language sql stable security definer set search_path = public as $$
  select case when coalesce(my_role() in ('surveyor','asisten_surveyor','data_processor','team_leader','admin'), false)
    then (select jsonb_build_object('aktif', aktif, 'kunci', case when aktif then kunci end) from wo_tautan limit 1)
    else jsonb_build_object('aktif', false, 'kunci', null) end
$$;
revoke all on function tautan_bagikan() from public, anon;
grant execute on function tautan_bagikan() to authenticated;

-- ---------- 3. divisi di formulir permintaan ----------
insert into ref_division (name, sort) values ('Quantity Surveyor', 10), ('Survey & Pemetaan (internal)', 11) on conflict (name) do update set active = true;

-- ---------- 4. alat hanya untuk tim pemiliknya ----------
create or replace function alat_tim() returns trigger language plpgsql security definer set search_path = public as $$
declare e record; p record;
begin
  select q.code, q.region_id, r.code as tim into e from equipment q left join regions r on r.id = q.region_id where q.id = new.equipment_id;
  select q.full_name, q.region_id, r.code as tim into p from personnel q left join regions r on r.id = q.region_id where q.id = new.personnel_id;
  if e.region_id is not null and p.region_id is not null and e.region_id <> p.region_id then
    raise exception 'Alat % milik tim %, sedangkan % dari tim %. Pilih alat tim sendiri, atau minta Section Head memutasi alat itu.', e.code, e.tim, p.full_name, p.tim;
  end if;
  return new;
end $$;
revoke all on function alat_tim() from public, anon, authenticated;
drop trigger if exists trg_0_alat_tim on equipment_usage;
create trigger trg_0_alat_tim before insert on equipment_usage for each row execute function alat_tim();
