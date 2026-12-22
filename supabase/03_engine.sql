-- =====================================================================
-- LGIP 03_engine.sql — Data Processing, QA/QC, Exception Monitoring,
-- Eskalasi, Decision Support, View Command Center
-- Jalankan setelah 02_security.sql
-- =====================================================================

-- ---------------------------------------------------------------------
-- A. MODULE 04 — DATA PROCESSING: buat versi PROCESSED dari berkas RAW
--    Data raw tetap utuh; hasil = berkas baru (parent_file_id = raw)
--    p_opts (semua opsional):
--      {"uppercase_code":true, "drop_exact_duplicates":true,
--       "code_map":{"JL":"JLN","POHON":"PHN"},
--       "z_offset":0.0,            -- koreksi konstan (mis. N geoid rata-rata) — dicatat di lineage
--       "drop_missing_coord":true}
-- ---------------------------------------------------------------------
create or replace function create_processed_version(p_raw_file uuid, p_opts jsonb default '{}'::jsonb)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  f survey_files;
  v_new uuid;
  v_run uuid;
  v_in int; v_out int;
  v_map jsonb := coalesce(p_opts->'code_map', '{}'::jsonb);
  v_up boolean := coalesce((p_opts->>'uppercase_code')::boolean, true);
  v_dedup boolean := coalesce((p_opts->>'drop_exact_duplicates')::boolean, true);
  v_dropnull boolean := coalesce((p_opts->>'drop_missing_coord')::boolean, false);
  v_dz double precision := coalesce((p_opts->>'z_offset')::double precision, 0);
begin
  if not can_process() then raise exception 'Hanya Data Processing / Section Head.'; end if;
  select * into f from survey_files where id = p_raw_file;
  if f.id is null then raise exception 'Berkas tidak ditemukan'; end if;
  if not can_see_region(project_region(f.project_id)) then raise exception 'Di luar regional Anda'; end if;

  insert into processing_runs (project_id, input_file_id, kind, params, output_stage, status)
  values (f.project_id, f.id, 'code_correction+dedup+z_offset', p_opts, 'processed', 'running')
  returning id into v_run;

  insert into survey_files (project_id, assignment_id, file_name, format, bucket, storage_path, stage, version,
                            parent_file_id, crs_horizontal, crs_vertical, instrument, column_order, metadata, lineage)
  values (f.project_id, f.assignment_id, regexp_replace(f.file_name, '(\.[^.]+)?$', '_processed\1'), f.format,
          'processed', 'db://survey_points/' || v_run, 'processed',
          coalesce((select max(version) from survey_files where parent_file_id = f.id), 1) + 1,
          f.id, f.crs_horizontal, f.crs_vertical, f.instrument, f.column_order, f.metadata,
          f.lineage || jsonb_build_array(jsonb_build_object('run_id', v_run, 'at', now(), 'by', auth.uid(),
                                                           'step', 'processed', 'params', p_opts)))
  returning id into v_new;

  select count(*) into v_in from survey_points where file_id = f.id;

  insert into survey_points (project_id, file_id, stage, point_no, easting, northing, elevation, code, description,
                             source_point_id, run_id)
  select f.project_id, v_new, 'processed', s.point_no, s.easting, s.northing,
         case when s.elevation is null then null else s.elevation + v_dz end,
         s.code2, s.description, s.id, v_run
  from (
    select p.*,
           coalesce(v_map->>(case when v_up then upper(trim(p.code)) else trim(p.code) end),
                    case when v_up then upper(trim(p.code)) else trim(p.code) end) as code2,
           row_number() over (partition by p.point_no, p.easting, p.northing, p.elevation, p.code order by p.id) as rn
    from survey_points p where p.file_id = f.id
  ) s
  where (not v_dedup or s.rn = 1)
    and (not v_dropnull or (s.easting is not null and s.northing is not null));

  get diagnostics v_out = row_count;
  update processing_runs set status = 'done', finished_at = now(),
         log = format('Titik masuk %s, keluar %s, dibuang %s', v_in, v_out, v_in - v_out)
   where id = v_run;
  return v_new;
end $$;

-- ---------------------------------------------------------------------
-- B. MODULE 05 — QA/QC otomatis
-- Skor   = 100 − 100·Σ(bobot·temuan titik)/(3·N) − Σ(bobot·temuan berkas)·2  (min 0)
-- Hasil  = FAIL bila ada temuan kritis level berkas, temuan kritis titik > 1 %,
--          atau skor < 70; CONDITIONAL bila skor < 90 atau ada warning; selain itu PASS.
-- ---------------------------------------------------------------------
create or replace function run_qaqc(p_file uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  f survey_files;
  pr projects;
  v_run uuid;
  n int;
  r record;
  p jsonb;
  v_pen_pt numeric; v_pen_file numeric; v_score numeric;
  v_crit_pt int; v_crit_file int; v_warn int; v_info int; v_result text;
begin
  if current_setting('lgip.system', true) is distinct from 'on' and not can_process() then
    raise exception 'Hanya Data Processing / Section Head.'; end if;
  select * into f from survey_files where id = p_file;
  if f.id is null then raise exception 'Berkas tidak ditemukan'; end if;
  select * into pr from projects where id = f.project_id;
  if current_setting('lgip.system', true) is distinct from 'on' and not can_see_region(pr.region_id) then
    raise exception 'Di luar regional Anda'; end if;

  select count(*) into n from survey_points where file_id = f.id;
  insert into qaqc_runs (project_id, file_id, total_points, result) values (f.project_id, f.id, n, 'fail')
  returning id into v_run;

  -- titik dalam sistem proyeksi asli (meter) untuk uji jarak
  drop table if exists _q;
  create temp table _q on commit drop as
    select id, point_no, easting, northing, elevation, code, description, geom,
           case when easting is not null and northing is not null
                then st_setsrid(st_makepoint(easting, northing), pr.utm_epsg) end as g
    from survey_points where file_id = f.id;
  create index on _q using gist (g);
  analyze _q;

  for r in select * from qaqc_rules where active loop
    p := r.params;
    if r.code = 'Q01_MISSING_COORD' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, id, r.code, r.severity, format('Titik %s tanpa koordinat E/N', coalesce(point_no,'?')), r.recommendation
      from _q where g is null;

    elsif r.code = 'Q02_DUP_POINTNO' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, id, r.code, r.severity, format('Nomor titik %s muncul %s kali', point_no, c), r.recommendation
      from (select id, point_no, count(*) over (partition by point_no) c from _q where point_no is not null) x
      where c > 1;

    elsif r.code = 'Q03_DUP_COORD' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, b.id, r.code, r.severity,
             format('Titik %s berjarak %s m dari titik %s', b.point_no, round(st_distance(a.g,b.g)::numeric,3), a.point_no),
             r.recommendation
      from _q a join _q b on a.id < b.id and st_dwithin(a.g, b.g, coalesce((p->>'tol_m')::numeric, 0.02));

    elsif r.code = 'Q04_INVALID_ELEV' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, id, r.code, r.severity,
             format('Titik %s elevasi %s', coalesce(point_no,'?'), coalesce(elevation::text,'kosong')), r.recommendation
      from _q
      where elevation is null or elevation = 0
         or elevation < coalesce((p->>'min')::numeric, -50) or elevation > coalesce((p->>'max')::numeric, 3500);

    elsif r.code = 'Q05_ELEV_OUTLIER' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, q.id, r.code, r.severity,
             format('Titik %s Z=%s, median tetangga %s (selisih %s m, %s tetangga)',
                    q.point_no, round(q.elevation::numeric,3), round(nb.med::numeric,3),
                    round(abs(q.elevation - nb.med)::numeric,3), nb.cnt),
             r.recommendation
      from _q q
      cross join lateral (
        select count(*) cnt,
               percentile_cont(0.5) within group (order by o.elevation) med
        from _q o
        where o.id <> q.id and o.g is not null and o.elevation is not null and o.elevation <> 0
          and st_dwithin(o.g, q.g, coalesce((p->>'radius_m')::numeric, 30))
      ) nb
      cross join lateral (
        select percentile_cont(0.5) within group (order by abs(o.elevation - nb.med)) mad
        from _q o
        where o.id <> q.id and o.g is not null and o.elevation is not null and o.elevation <> 0
          and st_dwithin(o.g, q.g, coalesce((p->>'radius_m')::numeric, 30))
      ) m
      where q.g is not null and q.elevation is not null and q.elevation <> 0
        and nb.cnt >= coalesce((p->>'min_neighbors')::int, 4)
        and abs(q.elevation - nb.med) > greatest(coalesce((p->>'k')::numeric, 4) * 1.4826 * coalesce(m.mad, 0),
                                                 coalesce((p->>'min_abs_m')::numeric, 1.0));

    elsif r.code = 'Q06_UNKNOWN_CODE' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, q.id, r.code, r.severity, format('Titik %s kode "%s" tidak ada di kamus', q.point_no, coalesce(q.code,'')), r.recommendation
      from _q q left join survey_code_dictionary d on d.code = upper(trim(q.code)) and d.active
      where d.code is null;

    elsif r.code = 'Q07_MISSING_DESC' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, id, r.code, r.severity, format('Titik %s tanpa deskripsi', coalesce(point_no,'?')), r.recommendation
      from _q where coalesce(trim(description),'') = '';

    elsif r.code = 'Q08_OUTSIDE_BOUNDARY' and pr.boundary is not null then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, id, r.code, r.severity, format('Titik %s di luar batas proyek + %s m', point_no, coalesce(p->>'buffer_m','200')), r.recommendation
      from _q
      where g is not null
        and not st_dwithin(st_transform(pr.boundary, pr.utm_epsg), g, coalesce((p->>'buffer_m')::numeric, 200));

    elsif r.code = 'Q09_MISSING_CRS' then
      if coalesce(trim(f.crs_horizontal),'') = '' or coalesce(trim(f.crs_vertical),'') = '' then
        insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
        values (v_run, r.code, r.severity, 'CRS horizontal / vertikal berkas belum diisi', r.recommendation);
      end if;

    elsif r.code = 'Q10_MISSING_META' then
      if coalesce(trim(f.instrument),'') = '' or coalesce(trim(f.column_order),'') = '' then
        insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
        values (v_run, r.code, r.severity, 'Instrumen / urutan kolom belum diisi', r.recommendation);
      end if;

    elsif r.code = 'Q12_INSTRUMENT_CAL' then
      -- instrumen harus laik pakai (kalibrasi berlaku) pada tanggal ukur
      if f.equipment_id is not null and not equipment_usable(f.equipment_id, coalesce(f.survey_date, f.uploaded_at::date)) then
        insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
        values (v_run, r.code, r.severity,
                format('Instrumen %s tidak laik pada %s (%s)', (select code from equipment where id = f.equipment_id),
                       coalesce(f.survey_date, f.uploaded_at::date), equipment_cal_status(f.equipment_id, coalesce(f.survey_date, f.uploaded_at::date))),
                r.recommendation);
      end if;

    elsif r.code = 'Q13_INSTRUMENT_UNSET' then
      if f.equipment_id is null and f.metadata->>'product' is null then
        insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
        values (v_run, r.code, r.severity, 'Instrumen ukur belum dipilih dari register', r.recommendation);
      end if;

    elsif r.code = 'Q11_BM_MISSING' then
      if n > 0 and not exists (select 1 from _q where upper(trim(code)) in ('BM','CP')) then
        insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
        values (v_run, r.code, r.severity, 'Tidak ada titik BM/CP dalam berkas', r.recommendation);
      end if;
    end if;
  end loop;

  select coalesce(sum(qr.weight) filter (where i.point_id is not null), 0),
         coalesce(sum(qr.weight) filter (where i.point_id is null), 0),
         count(*) filter (where i.severity = 'critical' and i.point_id is not null),
         count(*) filter (where i.severity = 'critical' and i.point_id is null),
         count(*) filter (where i.severity = 'warning'),
         count(*) filter (where i.severity = 'info')
    into v_pen_pt, v_pen_file, v_crit_pt, v_crit_file, v_warn, v_info
  from qaqc_issues i join qaqc_rules qr on qr.code = i.rule_code
  where i.run_id = v_run;

  v_score := greatest(0, round(100 - case when n > 0 then 100 * v_pen_pt / (3.0 * n) else 100 end - v_pen_file * 2, 1));
  v_result := case
                when n = 0 or v_crit_file > 0 or v_crit_pt > 0.01 * n or v_score < 70 then 'fail'
                when v_score < 90 or v_warn > 0 then 'conditional'
                else 'pass' end;

  update qaqc_runs set
    score = v_score, result = v_result,
    n_critical = v_crit_pt + v_crit_file, n_warning = v_warn, n_info = v_info,
    summary = (select coalesce(jsonb_object_agg(rule_code, c), '{}'::jsonb)
                 from (select rule_code, count(*) c from qaqc_issues where run_id = v_run group by rule_code) z)
  where id = v_run;

  insert into processing_runs (project_id, input_file_id, kind, params, status, finished_at, log)
  values (f.project_id, f.id, 'qaqc', jsonb_build_object('qaqc_run', v_run), 'done', now(),
          format('Skor %s — %s (kritis %s, warning %s, info %s)', v_score, upper(v_result), v_crit_pt + v_crit_file, v_warn, v_info));
  return v_run;
end $$;
revoke execute on function run_qaqc(uuid) from anon;

-- Dipakai worker (koneksi database langsung) untuk QA/QC otomatis setelah impor
create or replace function run_qaqc_system(p_file uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare v uuid;
begin
  perform set_config('lgip.system', 'on', true);
  v := run_qaqc(p_file);
  perform set_config('lgip.system', 'off', true);
  return v;
end $$;
revoke execute on function run_qaqc_system(uuid) from public, anon, authenticated;
revoke execute on function create_processed_version(uuid, jsonb) from anon;

-- ---------------------------------------------------------------------
-- C. Cakupan survey (Survey Coverage) — sel grid dalam batas proyek
-- ---------------------------------------------------------------------
create or replace function project_coverage(p_project uuid, p_cell_m numeric default 50)
returns table (cells_total int, cells_covered int, cover_pct numeric)
language sql stable security definer set search_path = public as $$
  with pr as (select st_transform(boundary, utm_epsg) b, utm_epsg e from projects where id = p_project and boundary is not null),
  grid as (
    select g.geom from pr, st_squaregrid(p_cell_m, pr.b) g where st_intersects(g.geom, pr.b)
  ),
  pts as (
    select st_setsrid(st_makepoint(sp.easting, sp.northing), pr.e) g
    from survey_points sp, pr
    where sp.project_id = p_project and sp.easting is not null and sp.northing is not null
  )
  select count(*)::int,
         count(*) filter (where exists (select 1 from pts where st_intersects(pts.g, grid.geom)))::int,
         round(100.0 * count(*) filter (where exists (select 1 from pts where st_intersects(pts.g, grid.geom)))
               / nullif(count(*),0), 1)
  from grid
$$;

-- ---------------------------------------------------------------------
-- D. EXCEPTION MONITORING — generate_alerts()
--    Dijalankan pg_cron tiap 15 menit. Satu alert aktif per kondisi
--    (dedup_key). Alert otomatis selesai bila kondisinya sudah hilang.
-- ---------------------------------------------------------------------
create or replace function upsert_alert(p_rule text, p_key text, p_entity_type text, p_entity uuid,
                                        p_project uuid, p_region smallint, p_resp uuid,
                                        p_title text, p_detail text, p_reco text)
returns void language plpgsql security definer set search_path = public as $$
declare v_sev severity;
begin
  select severity into v_sev from alert_rules where code = p_rule and active;
  if v_sev is null then return; end if;
  insert into alerts (rule_code, severity, dedup_key, entity_type, entity_id, project_id, region_id,
                      responsible_id, title, detail, recommendation)
  values (p_rule, v_sev, p_key, p_entity_type, p_entity, p_project, p_region, p_resp, p_title, p_detail, p_reco)
  on conflict (dedup_key) where status <> 'resolved'
  do update set last_seen_at = now(), detail = excluded.detail;
end $$;

create or replace function generate_alerts() returns int
language plpgsql security definer set search_path = public as $$
declare
  v_t0 timestamptz := now();  -- = waktu transaksi; alert yang terlihat putaran ini punya last_seen_at = v_t0
  v_today date := (now() at time zone 'Asia/Jakarta')::date;
  v_hour int := extract(hour from now() at time zone 'Asia/Jakarta');
  r record;
  prm jsonb;
  v_n int;
begin
  -- A01 penugasan lewat tenggat
  for r in select a.*, p.region_id, p.code pcode, pf.full_name
             from assignments a join projects p on p.id = a.project_id join profiles pf on pf.id = a.assigned_to
            where a.status in ('planned','in_progress','returned') and a.due_date < v_today loop
    perform upsert_alert('A01_ASSIGN_OVERDUE', 'A01:'||r.id, 'assignment', r.id, r.project_id, r.region_id, r.assigned_to,
      format('[%s] %s terlambat %s hari', r.pcode, r.title, v_today - r.due_date),
      format('PIC %s, progres %s%%, tenggat %s', r.full_name, r.progress_pct, r.due_date),
      'Konfirmasi kendala ke PIC; tambah personel atau revisi tenggat dengan persetujuan Section Head.');
  end loop;

  -- A02 penugasan berjalan tanpa laporan harian (kemarin, dan hari ini setelah jam cutoff)
  select params into prm from alert_rules where code = 'A02_NO_DAILY_REPORT';
  for r in
    select a.*, p.region_id, p.code pcode, pf.full_name, d::date dd
      from assignments a join projects p on p.id = a.project_id join profiles pf on pf.id = a.assigned_to
      cross join generate_series(v_today - 1,
                                 case when v_hour >= coalesce((prm->>'cutoff_hour_wib')::int, 18) then v_today else v_today - 1 end,
                                 interval '1 day') d
     where a.status = 'in_progress' and d::date >= a.work_date and d::date <= a.due_date
       and extract(isodow from d) < 7
       and coalesce(a.category, 'lapangan') = 'lapangan'          -- job studio dipantau lewat laporan harian Data Processing (A16)
       and not on_leave(a.assigned_to, d::date)                   -- PIC sedang cuti/izin: tidak dianggap lalai
       and not exists (select 1 from field_reports fr where fr.assignment_id = a.id and fr.report_date = d::date) loop
    perform upsert_alert('A02_NO_DAILY_REPORT', 'A02:'||r.id||':'||r.dd, 'assignment', r.id, r.project_id, r.region_id, r.assigned_to,
      format('[%s] Laporan harian %s belum masuk', r.pcode, to_char(r.dd,'DD Mon')),
      format('%s — %s', r.full_name, r.title),
      'Ingatkan PIC mengirim laporan lewat Field App; bila tidak ada kegiatan, catat alasan.');
  end loop;

  -- A03 check-in tanpa check-out
  select params into prm from alert_rules where code = 'A03_NO_CHECKOUT';
  for r in select c.*, pf.full_name, pf.region_id
             from field_checkins c join profiles pf on pf.id = c.user_id
            where c.kind = 'check_in' and c.at > now() - interval '3 days'
              and c.at < now() - make_interval(hours => coalesce((prm->>'hours')::int, 12))
              and not exists (select 1 from field_checkins o where o.user_id = c.user_id and o.kind = 'check_out' and o.at > c.at) loop
    perform upsert_alert('A03_NO_CHECKOUT', 'A03:'||r.id, 'field_checkin', r.id, null, r.region_id, r.user_id,
      format('%s belum check-out sejak %s', r.full_name, to_char(r.at at time zone 'Asia/Jakarta','DD Mon HH24:MI')),
      null, 'Pastikan keselamatan petugas dan minta check-out di Field App.');
  end loop;

  -- A04 QA/QC gagal (run terakhir per berkas)
  for r in select distinct on (q.file_id) q.*, p.region_id, p.code pcode, f.file_name, f.uploaded_by
             from qaqc_runs q join projects p on p.id = q.project_id join survey_files f on f.id = q.file_id
            order by q.file_id, q.run_at desc loop
    if r.result = 'fail' then
      perform upsert_alert('A04_QAQC_FAIL', 'A04:'||r.file_id, 'survey_file', r.file_id, r.project_id, r.region_id, r.uploaded_by,
        format('[%s] QA/QC gagal: %s (skor %s)', r.pcode, r.file_name, r.score),
        format('Kritis %s, warning %s', r.n_critical, r.n_warning),
        'Buka daftar temuan QA/QC, perbaiki pada versi processed, lalu jalankan QA/QC ulang.');
    end if;
  end loop;

  -- A05 review tertunda (laporan lapangan & deliverable diajukan)
  select params into prm from alert_rules where code = 'A05_REVIEW_PENDING';
  for r in select fr.id, fr.report_date, a.project_id, p.region_id, p.code pcode, pf.full_name
             from field_reports fr join assignments a on a.id = fr.assignment_id
             join projects p on p.id = a.project_id join profiles pf on pf.id = fr.user_id
            where fr.status = 'submitted' and fr.created_at < now() - make_interval(days => coalesce((prm->>'days')::int, 2)) loop
    perform upsert_alert('A05_REVIEW_PENDING', 'A05:R:'||r.id, 'field_report', r.id, r.project_id, r.region_id, null,
      format('[%s] Laporan %s (%s) belum direview', r.pcode, r.full_name, to_char(r.report_date,'DD Mon')),
      null, 'Section Head melakukan review di Portal › Review & Approval.');
  end loop;

  -- A06 deliverable belum disetujui mendekati tenggat
  select params into prm from alert_rules where code = 'A06_DELIV_UNAPPROVED';
  for r in select d.*, p.region_id, p.code pcode
             from deliverables d join projects p on p.id = d.project_id
            where d.status <> 'approved' and d.due_date is not null
              and d.due_date - v_today <= coalesce((prm->>'days_before_due')::int, 3) loop
    perform upsert_alert('A06_DELIV_UNAPPROVED', 'A06:'||r.id, 'deliverable', r.id, r.project_id, r.region_id, r.created_by,
      format('[%s] %s %s — status %s, tenggat %s', r.pcode, r.kind, r.title, r.status, r.due_date),
      null, 'Percepat pengajuan dan persetujuan Head of Geodetic Engineering.');
  end loop;

  -- A07 risiko keterlambatan proyek
  select params into prm from alert_rules where code = 'A07_PROJECT_RISK';
  for r in select * from v_project_health where status = 'active' and elapsed_pct is not null
              and elapsed_pct - progress_pct > coalesce((prm->>'gap_pct')::numeric, 20) loop
    perform upsert_alert('A07_PROJECT_RISK', 'A07:'||r.id, 'project', r.id, r.id, r.region_id, r.leader_id,
      format('[%s] Progres %s%% vs waktu berjalan %s%%', r.code, r.progress_pct, r.elapsed_pct),
      format('%s penugasan terlambat, %s alert kritis', r.overdue_assignments, r.open_critical_alerts),
      'Prioritaskan proyek ini, tinjau alokasi personel dan alat, atau ajukan revisi jadwal.');
  end loop;

  -- A08 kalibrasi alat
  select params into prm from alert_rules where code = 'A08_CALIBRATION_DUE';
  for r in select * from equipment where status <> 'retired' and calibration_due is not null
              and calibration_due <= v_today + coalesce((prm->>'days_before')::int, 14) loop
    perform upsert_alert('A08_CALIBRATION_DUE', 'A08:'||r.id, 'equipment', r.id, null, r.region_id, r.holder_id,
      format('Kalibrasi %s (%s) jatuh tempo %s', r.code, r.brand_model, r.calibration_due),
      null, 'Jadwalkan kalibrasi; tandai alat maintenance bila lewat tempo.');
  end loop;

  -- A09 cakupan survey
  select params into prm from alert_rules where code = 'A09_COVERAGE_GAP';
  for r in select p.id, p.code, p.region_id, p.leader_id, c.cover_pct
             from projects p
             cross join lateral project_coverage(p.id, coalesce((prm->>'cell_m')::numeric, 50)) c
            where p.status = 'active' and p.boundary is not null
              and exists (select 1 from survey_points sp where sp.project_id = p.id)
              and c.cover_pct < coalesce((prm->>'min_cover_pct')::numeric, 80) loop
    perform upsert_alert('A09_COVERAGE_GAP', 'A09:'||r.id, 'project', r.id, r.id, r.region_id, r.leader_id,
      format('[%s] Cakupan titik survey %s%% dari batas proyek', r.code, r.cover_pct),
      null, 'Lihat sel kosong di peta Spatial Monitoring; buat penugasan susulan.');
  end loop;

  -- Aturan tambahan dari modul lain (Tahap 3–4: 04_stage34.sql)
  for prm in select to_jsonb(p.proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'public' and p.proname like 'generate\_alerts\_ext%' and p.pronargs = 0 order by p.proname loop
    execute format('select public.%I()', prm #>> '{}');
  end loop;

  -- Auto-resolve: kondisi sudah tidak terdeteksi pada putaran ini
  with z as (
    update alerts set status = 'resolved', resolved_at = now(), resolution_note = 'Otomatis: kondisi sudah tidak terdeteksi'
     where status <> 'resolved' and last_seen_at < v_t0
       and (rule_code <> 'A02_NO_DAILY_REPORT'
            or exists (select 1 from field_reports fr
                        where fr.assignment_id = alerts.entity_id
                          and fr.report_date = split_part(alerts.dedup_key, ':', 3)::date)
            or exists (select 1 from assignments a where a.id = alerts.entity_id and a.status in ('approved','cancelled')))
    returning id)
  insert into alert_actions (alert_id, actor, action, note)
  select id, null, 'auto_resolve', 'Kondisi selesai' from z;

  select count(*) into v_n from alerts where status <> 'resolved';
  return v_n;
end $$;

-- ---------------------------------------------------------------------
-- E. WORKFLOW ESCALATION — escalate_alerts()
--    Alert yang tidak di-acknowledge melewati batas jam dinaikkan ke
--    peran berikutnya di escalation_path aturan.
-- ---------------------------------------------------------------------
create or replace function escalate_alerts() returns int
language plpgsql security definer set search_path = public as $$
declare v_n int;
begin
  with c as (
    select a.id, r.escalation_path, a.escalation_level
      from alerts a join alert_rules r on r.code = a.rule_code
     where a.status in ('open','escalated')
       and a.escalation_level < array_length(r.escalation_path, 1)
       and coalesce(a.escalated_at, a.created_at) < now() - make_interval(secs => (r.escalate_after_hours * 3600)::int)
  ), u as (
    update alerts a set status = 'escalated', escalation_level = c.escalation_level + 1,
           escalated_to = c.escalation_path[c.escalation_level + 1], escalated_at = now()
      from c where a.id = c.id
    returning a.id, a.escalated_to
  )
  insert into alert_actions (alert_id, actor, action, note)
  select id, null, 'auto_escalate', 'Dinaikkan ke ' || escalated_to from u;
  get diagnostics v_n = row_count;
  return v_n;
end $$;

revoke execute on function generate_alerts() from anon, authenticated;
revoke execute on function escalate_alerts() from anon, authenticated;
revoke execute on function upsert_alert(text,text,text,uuid,uuid,smallint,uuid,text,text,text) from anon, authenticated;

-- Team leader bisa memicu pemindaian manual dari Command Center
create or replace function run_monitoring_now() returns jsonb
language plpgsql security definer set search_path = public as $$
declare a int; e int;
begin
  if not has_role('team_leader','head_geodetic','admin') then raise exception 'Tidak berwenang'; end if;
  a := generate_alerts(); e := escalate_alerts();
  return jsonb_build_object('alert_aktif', a, 'dieskalasi', e, 'waktu', now());
end $$;
revoke execute on function run_monitoring_now() from anon;

-- ---------------------------------------------------------------------
-- F. VIEW COMMAND CENTER  (security_invoker: tetap tunduk pada RLS)
-- ---------------------------------------------------------------------
create or replace view v_project_health with (security_invoker = true) as
select p.id, p.code, p.name, p.region_id, rg.name region_name, p.status, p.leader_id,
       p.start_date, p.due_date, p.planned_area_ha,
       coalesce(round(avg(a.progress_pct) filter (where a.status <> 'cancelled'), 1), 0) as progress_pct,
       case when p.start_date is not null and p.due_date is not null and p.due_date > p.start_date
            then least(100, greatest(0, round(100.0 * (region_today(p.region_id) - p.start_date) / (p.due_date - p.start_date), 1))) end as elapsed_pct,
       count(a.id) filter (where a.status <> 'cancelled') as assignments_total,
       count(a.id) filter (where a.status = 'approved') as assignments_done,
       count(a.id) filter (where a.status in ('planned','in_progress','returned') and a.due_date < region_today(p.region_id)) as overdue_assignments,
       (select count(*) from alerts al where al.project_id = p.id and al.status <> 'resolved' and al.severity = 'critical') as open_critical_alerts,
       (select count(*) from alerts al where al.project_id = p.id and al.status <> 'resolved') as open_alerts,
       (select round(avg(score),1) from (select distinct on (q.file_id) q.score from qaqc_runs q
                                          where q.project_id = p.id order by q.file_id, q.run_at desc) s) as quality_index,
       (select count(*) from survey_points sp where sp.project_id = p.id and sp.stage = 'raw') as raw_points,
       st_asgeojson(p.boundary, 7)::jsonb as boundary_geojson
from projects p
join regions rg on rg.id = p.region_id
left join assignments a on a.project_id = p.id
group by p.id, rg.name;

create or replace view v_cc_overview with (security_invoker = true) as
select
  (select count(*) from projects where status = 'active') as active_projects,
  (select count(*) from projects where status = 'completed') as completed_projects,
  (select count(*) from assignments where status in ('planned','in_progress','submitted','returned')) as ongoing_assignments,
  (select count(*) from assignments a join projects pj on pj.id = a.project_id where a.status in ('planned','in_progress','returned') and a.due_date < region_today(pj.region_id)) as delayed_assignments,
  (select round(avg(progress_pct),1) from v_project_health where status = 'active') as overall_progress_pct,
  (select round(avg(score),1) from (select distinct on (file_id) score from qaqc_runs
                                     where run_at > now() - interval '90 days' order by file_id, run_at desc) s) as data_quality_index,
  (select count(*) from alerts where status <> 'resolved' and severity = 'critical') as alerts_critical,
  (select count(*) from alerts where status <> 'resolved' and severity = 'warning') as alerts_warning,
  (select count(*) from alerts where status = 'escalated') as alerts_escalated,
  (select count(*) from field_reports where report_date = (now() at time zone 'Asia/Jakarta')::date) as reports_today,
  (select count(distinct user_id) from field_checkins where kind = 'check_in' and at > now() - interval '14 hours'
      and not exists (select 1 from field_checkins o where o.user_id = field_checkins.user_id and o.kind='check_out' and o.at > field_checkins.at)) as surveyors_in_field,
  now() as generated_at;

create or replace view v_field_status with (security_invoker = true) as
select pf.id user_id, pf.full_name, pf.role, pf.region_id, rg.name region_name,
       lp.at last_at, lp.lat, lp.lon, lp.accuracy_m, lp.kind last_kind,
       (lp.kind in ('check_in','position') and lp.at > now() - interval '14 hours') as in_field,
       (select count(*) from field_reports fr where fr.user_id = pf.id
          and fr.report_date = (now() at time zone 'Asia/Jakarta')::date) as reports_today,
       (select string_agg(a.title, '; ') from assignments a
          where (a.assigned_to = pf.id or pf.id = any(a.team_member_ids)) and a.status = 'in_progress') as active_assignments
from profiles pf
left join regions rg on rg.id = pf.region_id
left join lateral (select c.at, c.lat, c.lon, c.accuracy_m, c.kind from field_checkins c
                    where c.user_id = pf.id order by c.at desc limit 1) lp on true
where pf.active and pf.role in ('surveyor','asisten_surveyor','data_processor');

create or replace view v_quality_files with (security_invoker = true) as
select distinct on (q.file_id) q.file_id, f.file_name, f.stage, f.project_id, p.code project_code, p.region_id,
       q.id run_id, q.run_at, q.score, q.result, q.total_points, q.n_critical, q.n_warning, q.n_info, q.summary
from qaqc_runs q join survey_files f on f.id = q.file_id join projects p on p.id = q.project_id
order by q.file_id, q.run_at desc;

-- Siapa boleh melihat angka kinerja (KPI) seseorang (v0.4.1):
--   Hanya penilai: Section Head, Head, Executive, admin (v0.4.2).
--   PIC Surveyor, Asisten dan Data Processing adalah pihak yang dinilai → tidak melihat KPI.
create or replace function kpi_visible(u uuid) returns boolean
language sql stable as $$
  select coalesce(my_role() in ('team_leader','head_geodetic','executive','admin'), false)
$$;

-- Produktivitas 30 hari (individu). Sumber: laporan lapangan & penugasan
create or replace view v_productivity_30d with (security_invoker = true) as
select pf.id user_id, pf.full_name, pf.role, pf.region_id, rg.name region_name,
       count(distinct fr.id) as reports,
       count(distinct fr.report_date) as field_days,
       coalesce(sum(fr.points_collected),0) as points,
       coalesce(round(sum(fr.area_ha),2),0) as area_ha,
       count(distinct fr.id) filter (where fr.status = 'approved') as reports_approved,
       count(distinct fr.id) filter (where fr.status = 'returned') as reports_returned,
       (select count(*) from assignments a where a.assigned_to = pf.id and a.status = 'approved'
           and a.updated_at > now() - interval '30 days') as assignments_done,
       (select count(*) from assignments a where a.assigned_to = pf.id
           and a.status in ('planned','in_progress','submitted','returned')) as open_workload,
       (select count(*) from assignments a where a.assigned_to = pf.id
           and a.status in ('planned','in_progress','returned') and a.due_date < region_today(pf.region_id)) as overdue
from profiles pf
left join regions rg on rg.id = pf.region_id
left join field_reports fr on fr.user_id = pf.id and fr.report_date > region_today(pf.region_id) - 30
where pf.active and pf.role in ('surveyor','asisten_surveyor','data_processor') and kpi_visible(pf.id)
group by pf.id, rg.name;

-- Produktivitas tim per regional (untuk Executive)
create or replace view v_team_productivity_30d with (security_invoker = true) as
select region_id, region_name, count(*) members, sum(reports) reports, sum(points) points,
       sum(area_ha) area_ha, sum(reports_returned) rework, sum(open_workload) open_workload, sum(overdue) overdue,
       round(100.0 * sum(reports_returned) / nullif(sum(reports),0), 1) rework_pct
from v_productivity_30d group by region_id, region_name;

create or replace view v_review_queue with (security_invoker = true) as
select 'field_report' entity_type, fr.id entity_id, p.code project_code, p.region_id,
       pf.full_name || ' — ' || a.title as title, fr.created_at submitted_at, 'team_leader'::app_role as approver
  from field_reports fr join assignments a on a.id = fr.assignment_id join projects p on p.id = a.project_id
  join profiles pf on pf.id = fr.user_id where fr.status = 'submitted'
union all
select 'assignment', a.id, p.code, p.region_id, a.title, a.updated_at, 'team_leader'
  from assignments a join projects p on p.id = a.project_id where a.status = 'submitted'
union all
select 'survey_file', f.id, p.code, p.region_id, f.file_name || ' (' || f.stage || ')', f.uploaded_at,
       case f.stage when 'processed' then 'team_leader'::app_role else 'head_geodetic'::app_role end
  from survey_files f join projects p on p.id = f.project_id where f.stage in ('processed','validated')
union all
select 'deliverable', d.id, p.code, p.region_id, d.kind || ' — ' || d.title, d.submitted_at, 'head_geodetic'
  from deliverables d join projects p on p.id = d.project_id where d.status = 'submitted';

drop view if exists v_engineering_progress;
create view v_engineering_progress with (security_invoker = true) as
select p.id project_id, p.code, p.name, p.region_id,
       count(d.id) deliverables_total,
       count(d.id) filter (where d.status = 'approved') deliverables_approved,
       bool_or(d.kind = 'DTM' and d.status = 'approved') dtm_ready,
       count(d.id) filter (where d.civil3d_status in ('sent_to_civil3d','design_in_progress')) civil3d_in_progress,
       count(d.id) filter (where d.civil3d_status = 'validated') civil3d_validated,
       (select count(*) from survey_files f where f.project_id = p.id and f.stage = 'approved') approved_datasets
from projects p left join deliverables d on d.project_id = p.id
group by p.id;

-- ---------------------------------------------------------------------
-- G. MANAGEMENT DECISION SUPPORT — rekomendasi berbasis aturan
--    (transparan: setiap rekomendasi menyebut data pemicunya)
-- ---------------------------------------------------------------------
-- Badan fungsi baru diperiksa saat dipanggil: v_equipment_register dibuat di 05_v030.sql
set check_function_bodies = off;
create or replace function cc_recommendations()
returns table (priority int, category text, subject text, finding text, recommendation text)
language sql stable security invoker set search_path = public as $$
  -- 1. Proyek berisiko
  select 1, 'Prioritas proyek', h.code || ' ' || h.name,
         format('Progres %s%% vs waktu %s%%; %s penugasan terlambat; %s alert kritis',
                h.progress_pct, h.elapsed_pct, h.overdue_assignments, h.open_critical_alerts),
         'Jadikan prioritas minggu ini; tinjau ulang alokasi surveyor dan alat.'
  from v_project_health h
  where h.status = 'active' and (coalesce(h.elapsed_pct,0) - h.progress_pct > 20 or h.open_critical_alerts > 0)
  union all
  -- 2. Beban kerja tidak merata
  select 2, 'Distribusi beban', p.full_name || ' (' || coalesce(p.region_name,'-') || ')',
         format('%s penugasan terbuka (rata-rata regional %s), %s terlambat', p.open_workload, round(t.avg_load,1), p.overdue),
         'Alihkan sebagian penugasan ke anggota regional dengan beban lebih rendah.'
  from v_productivity_30d p
  join (select region_id, avg(open_workload) avg_load from v_productivity_30d group by region_id) t using (region_id)
  where p.open_workload >= 3 and p.open_workload > 1.5 * t.avg_load
  union all
  -- 3. Kekurangan sumber daya (regional dengan banyak keterlambatan per orang)
  select 2, 'Kekurangan sumber daya', tp.region_name,
         format('%s penugasan terlambat untuk %s personel', tp.overdue, tp.members),
         'Pertimbangkan dukungan personel lintas regional atau vendor.'
  from v_team_productivity_30d tp where tp.overdue >= greatest(2, tp.members)
  union all
  -- 4. Bottleneck review
  select 2, 'Bottleneck approval', q.approver::text,
         format('%s item menunggu, tertua %s hari', count(*), max(region_today() - q.submitted_at::date)),
         'Jadwalkan sesi review khusus atau delegasikan review.'
  from v_review_queue q group by q.approver having count(*) >= 5 or max(region_today() - q.submitted_at::date) >= 3
  union all
  -- 5. Kualitas data / rework tinggi
  select 3, 'Kualitas data', p.full_name,
         format('%s dari %s laporan dikembalikan (30 hari)', p.reports_returned, p.reports),
         'Coaching teknis / refresh SOP OL-SVY; periksa alat yang dipakai.'
  from v_productivity_30d p where p.reports >= 4 and p.reports_returned::numeric / p.reports > 0.25
  union all
  -- 6. Alat bermasalah
  -- (dibaca dari Register Instrumen agar sama persis dengan status yang tampil di Register)
  select 3, 'Peralatan', r.id_instrumen || ' ' || coalesce(nullif(concat_ws(' ', r.merk, r.tipe), ''), r.jenis),
         format('Tim %s · %s · kalibrasi %s', r.tim, r.status_pakai, r.status_kalibrasi),
         'Siapkan alat cadangan atau sewa sementara; jadwalkan kalibrasi / servis.'
  from v_equipment_register r
  where not r.boleh_dipakai and r.status not in ('procurement','retired')
  order by 1, 2;
$$;
reset check_function_bodies;

-- Ringkasan eksekutif (teks) dari data aktual
create or replace function cc_executive_summary() returns text
language plpgsql stable security invoker set search_path = public as $$
declare o v_cc_overview; t text; r record;
begin
  select * into o from v_cc_overview;
  t := format(E'RINGKASAN EKSEKUTIF — %s\n'
              '• Proyek aktif %s, selesai %s. Progres rata-rata proyek aktif %s%%.\n'
              '• Penugasan berjalan %s, terlambat %s.\n'
              '• Indeks kualitas data (90 hari) %s.\n'
              '• Alert aktif: %s kritis, %s warning, %s tereskalasi.\n'
              '• Laporan lapangan hari ini %s; petugas di lapangan %s.\n',
              to_char(now() at time zone 'Asia/Jakarta', 'DD Mon YYYY HH24:MI'),
              o.active_projects, o.completed_projects, coalesce(o.overall_progress_pct::text,'-'),
              o.ongoing_assignments, o.delayed_assignments, coalesce(o.data_quality_index::text,'belum ada QA/QC'),
              o.alerts_critical, o.alerts_warning, o.alerts_escalated, o.reports_today, o.surveyors_in_field);
  t := t || E'\nTindakan prioritas:\n';
  for r in select * from cc_recommendations() limit 5 loop
    t := t || format(E'%s. [%s] %s — %s → %s\n', r.priority, r.category, r.subject, r.finding, r.recommendation);
  end loop;
  return t;
end $$;

-- ---------------------------------------------------------------------
-- H. JADWAL OTOMATIS (pg_cron) — aktifkan extension pg_cron dulu:
--    Supabase › Database › Extensions › pg_cron › Enable
-- ---------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname in ('lgip_monitoring');
    perform cron.schedule('lgip_monitoring', '*/15 * * * *', 'select public.generate_alerts(); select public.escalate_alerts();');
  else
    raise notice 'pg_cron belum aktif — aktifkan lalu jalankan ulang bagian H.';
  end if;
end $$;

-- Realtime untuk Command Center (alert & posisi lapangan langsung muncul)
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin execute 'alter publication supabase_realtime add table alerts'; exception when duplicate_object then null; end;
    begin execute 'alter publication supabase_realtime add table field_checkins'; exception when duplicate_object then null; end;
    begin execute 'alter publication supabase_realtime add table field_reports'; exception when duplicate_object then null; end;
  end if;
end $$;
