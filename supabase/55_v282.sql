-- =====================================================================
-- LGIP v2.8.2 — ID instrumen memakai nomor seri
--   Sebelumnya: INS-<TIM>-<JENIS>-<nomor urut>, mis. INS-LKC-GNSS-01.
--   Sekarang  : INS-<TIM>-<JENIS>-<nomor seri>, mis. INS-LKC-GNSS-S8564A24100285.
--   Nomor seri ditulis huruf besar tanpa spasi dan tanda baca. Instrumen yang belum punya nomor seri
--   tetap memakai nomor urut sampai nomor serinya diisi; saat diisi, ID-nya berganti sendiri.
--   ID lama disimpan di kolom code_lama. Pemakaian, kalibrasi, mutasi dan berkas tidak berubah karena terikat ke
--   kunci dalam (id), bukan ke teks ID. Teks ID di peringatan dan catatan lama dibiarkan apa adanya.
-- Aman dijalankan berulang.
-- =====================================================================
alter table equipment add column if not exists code_lama text;
comment on column equipment.code is 'ID instrumen: INS-TIM-JENIS-nomor seri (nomor urut bila nomor seri belum ada)';
comment on column equipment.code_lama is 'ID instrumen sebelum memakai nomor seri (v2.8.2)';

create or replace function seri_rapi(p text) returns text language sql immutable set search_path = public as $$
  select nullif(upper(regexp_replace(coalesce(p, ''), '[^A-Za-z0-9]', '', 'g')), '') $$;

create or replace function kode_alat() returns trigger language plpgsql set search_path = public as $$
declare v_seri text := case when new.serial_no ~* '^INS-' then null else seri_rapi(new.serial_no) end; v_awal text; v_baru text; v_no int;
begin
  new.code := nullif(trim(new.code), '');
  -- awalan: dari ID yang sudah ada; untuk alat baru dari tim dan jenis
  v_awal := substring(coalesce(new.code, '') from '^(INS-[A-Z0-9]+-[A-Z0-9]+)-');
  if v_awal is null then
    v_awal := 'INS-' || coalesce((select code from regions where id = new.region_id), 'UMUM') || '-' ||
      case new.kind when 'GNSS' then 'GNSS' when 'TOTAL_STATION' then 'TS' when 'WATERPASS' then 'WP' when 'DRONE' then 'UAV' when 'LIDAR' then 'LDR' else 'LAIN' end;
  end if;
  if v_seri is not null and (tg_op = 'INSERT' or new.serial_no is distinct from old.serial_no or new.code is null or new.code ~ '-[0-9]{1,3}$') then
    v_baru := v_awal || '-' || v_seri;
    if not exists (select 1 from equipment where code = v_baru and id is distinct from new.id) then
      if tg_op = 'UPDATE' and old.code is distinct from v_baru and new.code_lama is null then new.code_lama := old.code; end if;
      new.code := v_baru;
    end if;
  end if;
  if new.code is null then   -- alat tanpa nomor seri dan tanpa ID tanpa nomor seri dan tanpa ID: nomor urut berikutnya
    select coalesce(max(substring(code from '-([0-9]{1,3})$')::int), 0) + 1 into v_no from equipment where code ~ ('^' || v_awal || '-[0-9]{1,3}$');
    new.code := v_awal || '-' || lpad(v_no::text, 2, '0');
  end if;
  return new;
end $$;
drop trigger if exists trg_equipment_kode on equipment;
create trigger trg_equipment_kode before insert or update on equipment for each row execute function kode_alat();

-- instrumen yang sudah terdaftar: ID diperbarui lewat pemicu di atas
update equipment set code = code where serial_no is not null and code ~ '-[0-9]{1,3}$';
revoke execute on function kode_alat() from public, anon, authenticated;
revoke execute on function seri_rapi(text) from public, anon; grant execute on function seri_rapi(text) to authenticated;
notify pgrst, 'reload schema';
