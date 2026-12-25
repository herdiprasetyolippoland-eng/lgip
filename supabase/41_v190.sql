-- =====================================================================
-- LGIP v1.9.0 — pratinjau terrain dan DXF di HP
--   aturan_qa() membawa status surface (s), layer CAD (l) dan nama (d) tiap kode, supaya HP memakai kamus yang sama dengan server.
-- Aman dijalankan ulang.
-- =====================================================================
do $$ declare s text; a text := '''k'', active)'; begin
  select pg_get_functiondef(oid) into s from pg_proc where proname = 'aturan_qa' and pronamespace = 'public'::regnamespace;
  if position('''s'', surface' in s) = 0 then
    if position(a in s) = 0 then raise exception 'Fungsi aturan_qa berbeda dari versi yang diharapkan.'; end if;
    execute replace(s, a, '''k'', active, ''s'', surface, ''l'', cad_layer, ''d'', description)'); end if; end $$;
insert into app_setting (key, value) values ('versi_android', '{"versi":"1.9.0","url":"https://github.com/herdiprasetyolippoland-eng/lgip/releases/download/field-build-34/LGIP-Field-34.apk","aktif":true}') on conflict (key) do update set value = app_setting.value || (excluded.value - 'aktif'), updated_at = now();
insert into app_setting (key, value) values ('versi', '"1.9.0"') on conflict (key) do update set value = excluded.value, updated_at = now();
notify pgrst, 'reload schema';
