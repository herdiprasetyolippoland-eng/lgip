-- =====================================================================
-- LGIP v2.8.2 — ID instrumen = jenis alat dan nomor seri
--   Sebelumnya: INS-<TIM>-<JENIS>-<nomor urut>, mis. INS-LKC-GNSS-01.
--   Sekarang  : <JENIS>-<nomor seri>, mis. GNSS-S8564A24100285, TS-GZ0850, WP-WS172257.
--   Jenis: GNSS, TS (total station), WP (waterpass), UAV (drone), LDR (lidar), LAIN.
--   Nomor seri ditulis huruf besar tanpa spasi dan tanda baca. Instrumen yang belum punya nomor seri
--   tetap memakai ID lamanya sampai nomor serinya diisi; saat diisi, ID-nya berganti sendiri.
--   ID lama disimpan di kolom code_lama. Pemakaian, kalibrasi, mutasi dan berkas tidak berubah karena terikat ke
--   kunci dalam (id), bukan ke teks ID. Teks ID di peringatan dan catatan lama dibiarkan apa adanya.
-- Aman dijalankan berulang.
-- =====================================================================
alter table equipment add column if not exists code_lama text;
comment on column equipment.code is 'ID instrumen: JENIS-nomor seri (ID lama atau nomor urut bila nomor seri belum ada)';
comment on column equipment.code_lama is 'ID instrumen sebelum memakai nomor seri (v2.8.2)';

create or replace function seri_rapi(p text) returns text language sql immutable set search_path = public as $$
  select nullif(upper(regexp_replace(coalesce(p, ''), '[^A-Za-z0-9]', '', 'g')), '') $$;

create or replace function kode_alat() returns trigger language plpgsql set search_path = public as $$
declare v_seri text := case when new.serial_no ~* '^INS-' then null else seri_rapi(new.serial_no) end; v_baru text; v_no int;
  v_jenis text := case new.kind when 'GNSS' then 'GNSS' when 'TOTAL_STATION' then 'TS' when 'WATERPASS' then 'WP' when 'DRONE' then 'UAV' when 'LIDAR' then 'LDR' else 'LAIN' end;
begin
  new.code := nullif(trim(new.code), '');
  if v_seri is not null and (tg_op = 'INSERT' or new.serial_no is distinct from old.serial_no or new.kind is distinct from old.kind or new.code is null or new.code ~ '^INS-' or new.code ~ '-[0-9]{1,3}$') then
    v_baru := v_jenis || '-' || v_seri;
    if not exists (select 1 from equipment where code = v_baru and id is distinct from new.id) then
      if tg_op = 'UPDATE' and old.code is distinct from v_baru and new.code_lama is null then new.code_lama := old.code; end if;
      new.code := v_baru;
    end if;
  end if;
  if new.code is null then   -- alat tanpa nomor seri dan tanpa ID: nomor urut berikutnya untuk jenis itu
    select coalesce(max(substring(code from '-([0-9]{1,3})$')::int), 0) + 1 into v_no from equipment where code ~ ('^' || v_jenis || '-[0-9]{1,3}$');
    new.code := v_jenis || '-' || lpad(v_no::text, 2, '0');
  end if;
  return new;
end $$;
drop trigger if exists trg_equipment_kode on equipment;
create trigger trg_equipment_kode before insert or update on equipment for each row execute function kode_alat();

-- instrumen yang sudah terdaftar: ID diperbarui lewat pemicu di atas
update equipment set code = code where serial_no is not null and code ~ '^INS-';
revoke execute on function kode_alat() from public, anon, authenticated;
revoke execute on function seri_rapi(text) from public, anon; grant execute on function seri_rapi(text) to authenticated;
notify pgrst, 'reload schema';
