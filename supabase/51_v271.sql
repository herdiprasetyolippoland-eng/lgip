-- =====================================================================
-- LGIP v2.7.1 — perapian keamanan database (tanpa perubahan data dan tanpa perubahan perilaku)
--   1. Tiga tampilan KPI kembali tunduk pada RLS pemanggilnya (security_invoker).
--      Pilihan ini hilang saat tampilan dibuat ulang di 44_v220.sql.
--   2. Dua belas fungsi bantu diberi search_path tetap, sama seperti fungsi lain.
-- Aman dijalankan berulang.
-- =====================================================================
do $$ declare v text; begin
  foreach v in array array['v_approval_latency', 'v_kpi_person_month', 'v_kpi_section_head'] loop
    if exists (select 1 from pg_class where relnamespace = 'public'::regnamespace and relkind = 'v' and relname = v) then execute format('alter view public.%I set (security_invoker = true)', v); end if;
  end loop; end $$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.prosecdef
      and p.proname in ('is_doc_file', 'code_base', 'crs_label', 'role_sow', 'pt_key', 'dist2d', 'storage_project', 'di_indonesia', 'epsg_utm', 'epsg_srgi', 'epsg_tm3', 'versi_angka')
      and (p.proconfig is null or not exists (select 1 from unnest(p.proconfig) x where x like 'search_path=%'))
      and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e') loop
    execute format('alter function %s set search_path = public', f);
  end loop; end $$;

