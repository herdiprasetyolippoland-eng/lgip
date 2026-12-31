-- =====================================================================
-- LGIP v3.22.1 — toleransi yang ditetapkan Section Head untuk dipakai sebelum Engineering mengesahkan (keputusan Section Head 31 Desember 2026).
--   Tiga keadaan yang tidak boleh tertukar: usulan, ditetapkan Section Head, disahkan Engineering. Berita acara mencetak keadaan yang sebenarnya.
--   Hasil yang sudah disahkan sebelumnya tidak berubah. Aman dijalankan ulang.
-- =====================================================================
begin;
alter table toleransi_konstruksi drop constraint if exists toleransi_konstruksi_status_check; alter table toleransi_konstruksi add constraint toleransi_konstruksi_status_check check (status in ('usulan', 'ditetapkan', 'disahkan', 'diganti'));
alter table toleransi_konstruksi add column if not exists ditetapkan_nama text, add column if not exists ditetapkan_pada timestamptz;
alter table toleransi_konstruksi drop constraint if exists toleransi_ditetapkan; alter table toleransi_konstruksi add constraint toleransi_ditetapkan check (status <> 'ditetapkan' or (ditetapkan_nama is not null and ditetapkan_pada is not null));
comment on column toleransi_konstruksi.ditetapkan_nama is 'Section Head yang menetapkan pemakaian sebelum pengesahan Engineering';
create or replace function toleransi_tetapkan(p_tahap text default null) returns int language plpgsql security definer set search_path = public as $$ declare n int; begin
  if not coalesce(is_section_head(), false) then raise exception 'Menetapkan toleransi adalah wewenang Section Head.'; end if;
  update toleransi_konstruksi set status = 'ditetapkan', ditetapkan_nama = (select full_name from profiles where id = auth.uid()), ditetapkan_pada = now(), oleh = auth.uid() where status = 'usulan' and (p_tahap is null or tahap = p_tahap); get diagnostics n = row_count; return n; end $$;
do $$ declare d text := pg_get_functiondef('kesesuaian_hitung(uuid)'::regprocedure); n text; begin if d !~ 'ditetapkan' then
  n := replace(d, 'if o.status is distinct from ''disahkan'' then als := als || ''"Toleransi masih usulan, belum disahkan Engineering"''; end if;', 'if o.status = ''usulan'' or o.id is null then als := als || ''"Toleransi masih usulan, belum disahkan Engineering"''; end if;'); if n = d then raise exception 'kesesuaian_hitung berbeda dari yang diperkirakan'; end if; execute n; end if;
  d := pg_get_functiondef('unit_hp(uuid)'::regprocedure); if d ~ 'is distinct from ''disahkan''' then n := replace(d, 'o.status is distinct from ''disahkan''', 'coalesce(o.status, ''usulan'') = ''usulan'''); execute n; end if; end $$;
revoke all on function toleransi_tetapkan(text) from public, anon, authenticated; grant execute on function toleransi_tetapkan(text) to authenticated;
select catat_migrasi(89, '89_v3221.sql', null, 'Toleransi ditetapkan Section Head sebelum pengesahan Engineering');
notify pgrst, 'reload schema';
commit;
