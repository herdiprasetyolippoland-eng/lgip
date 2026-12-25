-- =====================================================================
-- LGIP v1.3.1 — aturan QA/QC Q14 (kontrol garis) dan Q15 (atribut nama) dipastikan aktif, titik buangan xx tidak diperiksa
--   Perbaikan 16_v050 bergantung pada spasi di teks fungsi, sehingga bisa terlewat di server yang fungsinya ditempel tanpa indentasi.
--   Aman dijalankan berulang.
-- =====================================================================
do $$ declare s text; m text; begin
  s := pg_get_functiondef('run_qaqc(uuid)'::regprocedure);
  if s not like '%ab-xx%' then
    m := substring(s from 'from survey_points where file_id = f\.id;\s*create index'); if m is null then raise exception 'run_qaqc: sumber titik tidak ditemukan'; end if;
    s := replace(s, m, 'from survey_points where file_id = f.id and coalesce(code, '''') not in (''xx'',''ab-xx'');' || E'\n  create index'); end if;
  if s not like '%Q14_LINE_CONTROL%' then
    m := substring(s from 'elsif r\.code = ''Q11_BM_MISSING'' then'); if m is null then raise exception 'run_qaqc: aturan Q11 tidak ditemukan'; end if;
    s := replace(s, m, 'elsif r.code = ''Q14_LINE_CONTROL'' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, min(q.id), r.code, r.severity, format(''%s%s: %s titik, %s'', q.code, coalesce(q.line_no::text, ''''), count(*),
               case when not bool_or(coalesce(q.ctrl, '''') ~ ''\mb\M'' or coalesce(q.ctrl, '''') ~ ''\mc\M'') then ''tanpa kontrol b (mulai)'' else ''tidak diakhiri e atau c'' end), r.recommendation
      from _q q join survey_code_dictionary d on d.code = code_base(q.code) and d.geom_type <> ''point''
      group by q.code, q.line_no having count(*) > 1 and (not bool_or(coalesce(q.ctrl, '''') ~ ''\m(b|c)\M'') or not bool_or(coalesce(q.ctrl, '''') ~ ''\m(e|c)\M''));
    elsif r.code = ''Q15_ATTR_MISSING'' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, q.id, r.code, r.severity, format(''Titik %s kode %s tanpa nm='', q.point_no, q.code), r.recommendation
      from _q q join survey_code_dictionary d on d.code = code_base(q.code) and d.attrs like ''nm=%'' where not coalesce(q.attrs, ''{}'') ? ''nm'';
    ' || m); end if;
  execute s; end $$;
insert into app_setting (key, value) values ('versi', '"1.3.1"') on conflict (key) do update set value = excluded.value, updated_at = now();
notify pgrst, 'reload schema';
