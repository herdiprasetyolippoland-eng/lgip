-- =====================================================================
-- LGIP v2.8.2 — ID instrumen = jenis atau merk, tipe/model, dan nomor seri
--   Sebelumnya: INS-<TIM>-<JENIS>-<nomor urut>, mis. INS-LKC-GNSS-01.
--   Sekarang  : <AWALAN>-<TIPE>-<nomor seri>
--                 GNSS            : awalan GNSS            -> GNSS-S850-S8564A24100285
--                 jenis lain      : awalan merk            -> SOKKIA-CX105-GZ0850, TOPCON-ES105-..., DJI-MAVICAIR2-...
--                 merk kosong     : awalan jenis (TS, WP, UAV, LDR, LAIN); tipe kosong: bagian tipe dilewati
--   Merk, tipe dan nomor seri ditulis huruf besar tanpa spasi dan tanda baca. Instrumen yang belum punya nomor seri
--   tetap memakai ID lamanya sampai nomor serinya diisi; saat diisi, ID-nya berganti sendiri.
--   ID lama disimpan di kolom code_lama. Pemakaian, kalibrasi, mutasi dan berkas tidak berubah karena terikat ke
--   kunci dalam (id), bukan ke teks ID. Teks ID di peringatan dan catatan lama dibiarkan apa adanya.
-- Aman dijalankan berulang.
-- =====================================================================
alter table equipment add column if not exists code_lama text;
comment on column equipment.code is 'ID instrumen: AWALAN-TIPE-nomor seri; awalan GNSS untuk GNSS, merk untuk jenis lain (ID lama atau nomor urut bila nomor seri belum ada)';
comment on column equipment.code_lama is 'ID instrumen sebelum memakai nomor seri (v2.8.2)';

create or replace function seri_rapi(p text) returns text language sql immutable set search_path = public as $$
  select nullif(upper(regexp_replace(coalesce(p, ''), '[^A-Za-z0-9]', '', 'g')), '') $$;

create or replace function kode_alat() returns trigger language plpgsql set search_path = public as $$
declare v_seri text := case when new.serial_no ~* '^INS-' then null else seri_rapi(new.serial_no) end; v_baru text; v_no int;
  v_jenis text := case new.kind when 'GNSS' then 'GNSS' when 'TOTAL_STATION' then 'TS' when 'WATERPASS' then 'WP' when 'DRONE' then 'UAV' when 'LIDAR' then 'LDR' else 'LAIN' end;
  v_awal text := case when new.kind = 'GNSS' then 'GNSS' else coalesce(seri_rapi(new.brand), v_jenis) end;
begin
  new.code := nullif(trim(new.code), '');
  if v_seri is not null and (tg_op = 'INSERT' or new.serial_no is distinct from old.serial_no or new.kind is distinct from old.kind or new.brand is distinct from old.brand or new.model is distinct from old.model
      or new.code is null or new.code ~ '^INS-' or new.code ~ '-[0-9]{1,3}$') then
    v_baru := concat_ws('-', v_awal, seri_rapi(new.model), v_seri);
    if not exists (select 1 from equipment where code = v_baru and id is distinct from new.id) then
      if tg_op = 'UPDATE' and old.code is distinct from v_baru and new.code_lama is null then new.code_lama := old.code; end if;
      new.code := v_baru;
    end if;
  end if;
  if new.code is null then   -- alat tanpa nomor seri dan tanpa ID: nomor urut sementara sampai nomor serinya diisi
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
