-- Membatalkan skrip 91: susunan folder lama, perhitungan kesehatan lama, dan eskalasi lama. Berkas, nama berkas, dan peringatan yang tercatat tidak hilang.
begin;
CREATE OR REPLACE FUNCTION public.generate_alerts()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
       and extract(isodow from d) < 7 and hari_libur(d::date) is null
       and coalesce(a.category, 'lapangan') = 'lapangan'          -- job studio dipantau lewat laporan harian Data Processing (A16)
       and not on_leave(a.assigned_to, d::date)                   -- PIC sedang cuti/izin: tidak dianggap lalai
       and not exists (select 1 from field_reports fr where fr.assignment_id = a.id and fr.report_date = d::date)
       and not exists (select 1 from sesi_kerja s where s.assignment_id = a.id and s.tahap = 'lapangan' and (s.mulai at time zone 'Asia/Jakarta')::date <= d::date and coalesce((s.selesai at time zone 'Asia/Jakarta')::date, d::date) >= d::date) loop
    perform upsert_alert('A02_NO_DAILY_REPORT', 'A02:'||r.id||':'||r.dd, 'assignment', r.id, r.project_id, r.region_id, r.assigned_to,
      format('[%s] Laporan harian %s belum masuk', r.pcode, to_char(r.dd,'DD/MM')),
      format('%s — %s', r.full_name, r.title),
      'Ingatkan PIC menekan Job Mulai bila sudah bekerja. Sesudah itu laporan harian tersusun sendiri.');
  end loop;

  -- A03 check-in tanpa check-out
  select params into prm from alert_rules where code = 'A03_NO_CHECKOUT';
  for r in select c.*, pf.full_name, pf.region_id
             from field_checkins c join profiles pf on pf.id = c.user_id
            where c.kind = 'check_in' and c.at > now() - interval '3 days'
              and c.at < now() - make_interval(hours => coalesce((prm->>'hours')::int, 12))
              and not exists (select 1 from field_checkins o where o.user_id = c.user_id and o.kind = 'check_out' and o.at > c.at) loop
    perform upsert_alert('A03_NO_CHECKOUT', 'A03:'||r.id, 'field_checkin', r.id, null, r.region_id, r.user_id,
      format('%s belum check-out sejak %s', r.full_name, to_char(r.at at time zone 'Asia/Jakarta','DD/MM HH24:MI')),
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
            where fr.status = 'submitted' and not fr.otomatis and fr.created_at < mundur_kerja(days => coalesce((prm->>'days')::int, 2)) loop
    perform upsert_alert('A05_REVIEW_PENDING', 'A05:R:'||r.id, 'field_report', r.id, r.project_id, r.region_id, null,
      format('[%s] Laporan %s (%s) belum direview', r.pcode, r.full_name, to_char(r.report_date,'DD/MM')),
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
            or exists (select 1 from sesi_kerja s where s.assignment_id = alerts.entity_id and s.tahap = 'lapangan' and (s.mulai at time zone 'Asia/Jakarta')::date <= split_part(alerts.dedup_key, ':', 3)::date)
            or exists (select 1 from assignments a where a.id = alerts.entity_id and a.status in ('approved','cancelled')))
    returning id)
  insert into alert_actions (alert_id, actor, action, note)
  select id, null, 'auto_resolve', 'Kondisi selesai' from z;

  select count(*) into v_n from alerts where status <> 'resolved';
  return v_n;
end $function$;
CREATE OR REPLACE FUNCTION public.generate_alerts_ext()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r record; prm jsonb;
begin
  select params into prm from alert_rules where code = 'A10_JOB_FAILED';
  for r in select j.*, p.region_id, p.code pcode from processing_jobs j join projects p on p.id = j.project_id
            where j.status = 'failed' and j.finished_at > now() - make_interval(days => coalesce((prm->>'days')::int, 7))
              and not exists (select 1 from processing_jobs k where k.project_id = j.project_id and k.kind = j.kind
                               and k.input_file_ids = j.input_file_ids and k.requested_at > j.requested_at
                               and k.status in ('queued','running','done')) loop
    perform upsert_alert('A10_JOB_FAILED', 'A10:'||r.id, 'processing_job', r.id, r.project_id, r.region_id, r.requested_by,
      format('[%s] Pengolahan %s gagal', r.pcode, r.kind), left(coalesce(r.message,''), 300),
      'Baca log pekerjaan di Portal › Antrean Pemrosesan; perbaiki parameter / data lalu ulangi.');
  end loop;

  select params into prm from alert_rules where code = 'A11_TERRAIN_ANOMALY';
  for r in select s.id, s.name, s.project_id, p.region_id, p.code pcode, s.created_by,
                  (select count(*) from terrain_anomalies a where a.surface_id = s.id) n
             from surfaces s join projects p on p.id = s.project_id
            where s.stage = 'processed' loop
    if r.n >= coalesce((prm->>'min_anomalies')::int, 10) then
      perform upsert_alert('A11_TERRAIN_ANOMALY', 'A11:'||r.id, 'surface', r.id, r.project_id, r.region_id, r.created_by,
        format('[%s] Surface %s: %s anomali', r.pcode, r.name, r.n), null,
        'Tinjau titik spike / segitiga curam di Terrain Intelligence; perbaiki data lalu bangun ulang surface.');
    end if;
  end loop;
end $function$;
CREATE OR REPLACE FUNCTION public.generate_alerts_ext_v040()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r record; sh uuid;
begin
  select id into sh from profiles where active and role = 'team_leader' order by created_at limit 1;

  for r in select a.id, a.title, a.created_at, a.project_id, p.region_id, p.code, pf.full_name from assignments a
             join projects p on p.id = a.project_id join profiles pf on pf.id = a.assigned_to
            where a.job_approval = 'pending'
              and a.created_at < mundur_kerja(hours => coalesce((select (params->>'hours')::int from alert_rules where code='A13_JOB_PROPOSAL_PENDING'),24)) loop
    perform upsert_alert('A13_JOB_PROPOSAL_PENDING', 'A13:' || r.id, 'assignment', r.id, r.project_id, r.region_id, sh,
      format('[%s] Job usulan %s belum diputuskan', r.code, r.full_name), r.title,
      'Section Head: setujui atau tolak di Review & Approval agar KPI kegiatan tercatat.');
  end loop;

  for r in select h.id, h.sent_at, h.project_id, p.region_id, p.code, h.to_user, pf.full_name from data_handovers h
             join projects p on p.id = h.project_id join profiles pf on pf.id = h.from_user
            where h.status = 'dikirim'
              and h.sent_at < mundur_kerja(hours => coalesce((select (params->>'hours')::int from alert_rules where code='A14_HANDOVER_WAITING'),4)) loop
    perform upsert_alert('A14_HANDOVER_WAITING', 'A14:' || r.id, 'data_handover', r.id, r.project_id, r.region_id, coalesce(r.to_user, sh),
      format('[%s] Data dari %s belum diterima Data Processing', r.code, r.full_name),
      'Dikirim ' || to_char(r.sent_at at time zone 'Asia/Jakarta', 'DD/MM HH24:MI'),
      'Data Processing: periksa kelengkapan lalu tekan Terima atau Kembalikan.');
  end loop;

  for r in select h.id, h.received_at, h.project_id, p.region_id, p.code, h.received_by from data_handovers h
             join projects p on p.id = h.project_id
            where h.status = 'diterima' and exists (select 1 from assignments ja where ja.id = h.assignment_id and (ja.kerja #>> '{olah,selesai}' is not null or ja.kerja #>> '{olah,mulai}' is not null and ja.kerja #>> '{olah,est}' is null))
              and h.received_at < mundur_kerja(days => coalesce((select (params->>'days')::int from alert_rules where code='A15_PROCESSING_OVERDUE'),2)) loop
    perform upsert_alert('A15_PROCESSING_OVERDUE', 'A15:' || r.id, 'data_handover', r.id, r.project_id, r.region_id, coalesce(r.received_by, sh),
      format('[%s] Data diterima sejak %s belum dilaporkan', r.code, to_char(r.received_at at time zone 'Asia/Jakarta', 'DD/MM')),
      null, 'Selesaikan pengolahan dan kirim Laporan Olah Data ke Section Head, atau catat kendala di laporan harian.');
  end loop;

  -- hari kerja kemarin (Senin–Jumat) tanpa laporan harian Data Processing
  for r in select pf.id, pf.full_name, pf.region_id, region_today(pf.region_id) - 1 kemarin from profiles pf
            where pf.active and pf.role = 'data_processor'
              and extract(isodow from region_today(pf.region_id) - 1) < 6 and hari_libur(region_today(pf.region_id) - 1) is null
              and not on_leave(pf.id, region_today(pf.region_id) - 1)
              and (pf.created_at at time zone 'Asia/Jakarta')::date < region_today(pf.region_id) - 1
              and not exists (select 1 from dp_daily_reports d where d.user_id = pf.id and d.report_date = region_today(pf.region_id) - 1)
              and not exists (select 1 from sesi_kerja s where (s.mulai at time zone 'Asia/Jakarta')::date <= region_today(pf.region_id) - 1 and coalesce((s.selesai at time zone 'Asia/Jakarta')::date, region_today(pf.region_id)) >= region_today(pf.region_id) - 1 and pf.id = any(orang_sesi(s, region_today(pf.region_id) - 1))) loop
    perform upsert_alert('A16_DP_DAILY_MISSING', 'A16:' || r.id || ':' || r.kemarin, 'profile', r.id, null, r.region_id, r.id,
      format('%s belum membuat laporan harian %s', r.full_name, to_char(r.kemarin, 'DD/MM')), null,
      'Isi laporan harian di Field App / Portal (kepatuhan laporan).');
  end loop;

  for r in select c.id, c.label, c.target_table, c.region_id, pf.full_name from change_requests c join profiles pf on pf.id = c.requested_by
            where c.status = 'pending'
              and c.requested_at < mundur_kerja(hours => coalesce((select (params->>'hours')::int from alert_rules where code='A17_CHANGE_PENDING'),24)) loop
    perform upsert_alert('A17_CHANGE_PENDING', 'A17:' || r.id, 'change_request', r.id, null, r.region_id, sh,
      format('Perubahan %s %s dari %s menunggu approval', r.target_table, coalesce(r.label, ''), r.full_name), null,
      'Section Head: periksa sebelum/sesudah lalu setujui atau tolak.');
  end loop;

  for r in select w.id, w.code, w.title, w.region_id, w.project_id from work_orders w
            where w.status = 'baru'
              and w.created_at < mundur_kerja(days => coalesce((select (params->>'days')::int from alert_rules where code='A18_WO_NO_JOB'),1)) loop
    perform upsert_alert('A18_WO_NO_JOB', 'A18:' || r.id, 'work_order', r.id, r.project_id, r.region_id, sh,
      format('%s belum dibuatkan job', r.code), r.title, 'Buat job dari Work Order dan tetapkan PIC, atau tolak dengan alasan.');
  end loop;

  for r in select a.id, a.title, a.project_id, p.region_id, p.code, a.assigned_to, pf.full_name from assignments a
             join projects p on p.id = a.project_id join profiles pf on pf.id = a.assigned_to
            where a.origin = 'section_head' and a.accepted_at is null and a.status = 'planned'
              and a.created_at < mundur_kerja(hours => coalesce((select (params->>'hours')::int from alert_rules where code='A19_JOB_NOT_ACCEPTED'),8)) loop
    perform upsert_alert('A19_JOB_NOT_ACCEPTED', 'A19:' || r.id, 'assignment', r.id, r.project_id, r.region_id, r.assigned_to,
      format('[%s] %s belum menerima job', r.code, r.full_name), r.title, 'PIC: buka Field App › Tugas › Terima job.');
  end loop;
end $function$;
CREATE OR REPLACE FUNCTION public.upsert_alert(p_rule text, p_key text, p_entity_type text, p_entity uuid, p_project uuid, p_region smallint, p_resp uuid, p_title text, p_detail text, p_reco text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_sev severity;
begin
  select severity into v_sev from alert_rules where code = p_rule and active;
  if v_sev is null then return; end if;
  if p_rule in ('A01_ASSIGN_OVERDUE','A02_NO_DAILY_REPORT','A19_JOB_NOT_ACCEPTED') and exists (select 1 from assignments where id = p_entity and on_hold) then return; end if;
  insert into alerts (rule_code, severity, dedup_key, entity_type, entity_id, project_id, region_id,
                      responsible_id, title, detail, recommendation)
  values (p_rule, v_sev, p_key, p_entity_type, p_entity, p_project, p_region, p_resp, p_title, p_detail, p_reco)
  on conflict (dedup_key) where status <> 'resolved'
  do update set last_seen_at = now(), detail = excluded.detail, title = excluded.title,
                responsible_id = coalesce(excluded.responsible_id, alerts.responsible_id);
end $function$;
CREATE OR REPLACE FUNCTION public.alert_notify()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare j uuid; w uuid[]; begin
  if new.rule_code not in ('A01_ASSIGN_OVERDUE','A14_HANDOVER_WAITING','A15_PROCESSING_OVERDUE','A20_EST_LEWAT','A21_ALAT_BELUM_KEMBALI','A22_OLAH_BELUM_MULAI') then return null; end if;
  j := case new.entity_type when 'assignment' then new.entity_id when 'equipment_usage' then (select assignment_id from equipment_usage where id = new.entity_id) when 'data_handover' then (select assignment_id from data_handovers where id = new.entity_id) end;
  if tg_op = 'INSERT' then w := array[new.responsible_id]; if new.rule_code = 'A21_ALAT_BELUM_KEMBALI' then w := w || array(select id from profiles where active and role = 'data_processor' and region_id = new.region_id); end if;
  elsif new.status = 'escalated' and old.status <> 'escalated' then w := array(select id from profiles where active and role in ('team_leader','admin')); else return null; end if;
  perform notify_users(array_remove(w, null), 'peringatan', case when tg_op = 'INSERT' then 'Peringatan: ' else 'Belum ditangani: ' end || new.title, coalesce(case when tg_op = 'INSERT' then new.recommendation end, new.detail), j); return null; end $function$;
CREATE OR REPLACE FUNCTION public.escalate_alerts()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_n int;
begin
  with c as (
    select a.id, r.escalation_path, a.escalation_level
      from alerts a join alert_rules r on r.code = a.rule_code
     where a.status in ('open','escalated')
       and a.escalation_level < array_length(r.escalation_path, 1)
       and coalesce(a.escalated_at, a.created_at) < case when a.severity::text = 'critical' then now() - make_interval(secs => (r.escalate_after_hours * 3600)::int) else mundur_kerja(secs => (r.escalate_after_hours * 3600)::int) end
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
end $function$;
CREATE OR REPLACE FUNCTION public.alert_act(p_alert uuid, p_action text, p_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a alerts;
begin
  select * into a from alerts where id = p_alert;
  if a.id is null then raise exception 'Alert tidak ditemukan'; end if;
  if not (is_all_region() or a.responsible_id = auth.uid() or case when my_role() = 'data_processor' and a.project_id is not null then a.project_id in (select dp_projects()) else a.region_id = my_region() end) then
    raise exception 'Tidak berwenang atas alert ini';
  end if;
  if my_role() = 'executive' and p_action <> 'comment' then
    raise exception 'Executive hanya dapat memberi komentar.';
  end if;

  if p_action = 'acknowledge' then
    update alerts set status = 'acknowledged', acknowledged_by = auth.uid(), acknowledged_at = now() where id = p_alert;
  elsif p_action = 'escalate' then
    update alerts set status = 'escalated', escalation_level = escalation_level + 1, escalated_at = now(),
           escalated_to = (select r.escalation_path[least(a.escalation_level + 1, array_length(r.escalation_path,1))]
                             from alert_rules r where r.code = a.rule_code)
     where id = p_alert;
  elsif p_action = 'resolve' then
    if coalesce(trim(p_note),'') = '' then raise exception 'Catatan penyelesaian wajib diisi.'; end if;
    update alerts set status = 'resolved', resolved_at = now(), resolution_note = p_note where id = p_alert;
  elsif p_action = 'reopen' then
    update alerts set status = 'open', resolved_at = null where id = p_alert;
  elsif p_action <> 'comment' then
    raise exception 'Aksi tidak dikenal';
  end if;
  insert into alert_actions (alert_id, action, note) values (p_alert, p_action, p_note);
end $function$;
CREATE OR REPLACE FUNCTION public.kesehatan_sistem()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare c jsonb := null; begin
  if not is_section_head() then raise exception 'Hanya Section Head yang bisa melihat kesehatan sistem.'; end if;
  begin execute $q$select jsonb_build_object('at', max(start_time), 'gagal', count(*) filter (where status = 'failed')) from cron.job_run_details where start_time > now() - interval '1 day'$q$ into c; exception when others then c := null; end;
  return jsonb_build_object('sekarang', now(), 'worker', (select value #>> '{}' from app_setting where key = 'worker_terakhir'), 'cadangan', (select value #>> '{}' from app_setting where key = 'cadangan_terakhir'), 'cadangan_berkas', (select value from app_setting where key = 'cadangan_berkas'), 'jadwal', c,
    'antre', (select count(*) from processing_jobs where status = 'queued'), 'antre_sejak', (select min(requested_at) from processing_jobs where status = 'queued'), 'jalan', (select count(*) from processing_jobs where status = 'running'), 'gagal7', (select count(*) from processing_jobs where status = 'failed' and requested_at > now() - interval '7 days'),
    'tunggu_menit', (select round(avg(extract(epoch from finished_at - requested_at) / 60)::numeric, 1) from processing_jobs where status = 'done' and requested_at > now() - interval '30 days'),
    'db_mb', round(pg_database_size(current_database()) / 1048576.0, 1), 'simpan', isi_penyimpanan(), 'batas', (select value from app_setting where key = 'batas_mb'), 'berkas', (select count(*) from storage.objects), 'berkas_mb', (select round((isi_penyimpanan()->>'bita')::numeric / 1048576, 1)), 'titik', (select coalesce(sum(n), 0) from titik_berkas),
    'job_aktif', (select count(*) from assignments where status in ('planned','in_progress','returned','submitted')), 'tanpa_dp', (select count(*) from ref_location l where l.active and l.status = 'baku' and l.kind <> 'umum' and not exists (select 1 from location_scope s where s.location_id = l.id and s.duty = 'dp')), 'tanpa_pic', (select count(*) from ref_location l where l.active and l.status = 'baku' and l.kind <> 'umum' and not exists (select 1 from location_scope s where s.location_id = l.id and s.duty = 'pic')),
    'proyek_tanpa_batas', (select count(*) from projects p where p.boundary is null and exists (select 1 from assignments a where a.project_id = p.id and a.status in ('planned','in_progress','returned','submitted'))),
    'tim', (select coalesce(jsonb_agg(jsonb_build_object('nama', p.full_name, 'peran', p.role, 'at', greatest((select max(k.at) from field_checkins k where k.user_id = p.id), (select max(r.created_at) from field_reports r where r.user_id = p.id), (select max(d.created_at) from dp_daily_reports d where d.user_id = p.id), (select max(h.received_at) from data_handovers h where h.received_by = p.id), (select max(z.submitted_at) from processing_reports z where z.submitted_by = p.id), (select max(c.created_at) from chat_messages c where c.user_id = p.id))) order by p.full_name), '[]') from profiles p where p.active and p.role in ('surveyor','data_processor'))); end $function$;
CREATE OR REPLACE FUNCTION public.repository_berkas(p uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ begin
if exists (select 1 from data_lama where id = p) then if not lihat_lama(p) then raise exception 'Data ini di luar wilayah kerja Anda.'; end if;
return (select coalesce(jsonb_agg(jsonb_build_object('folder', case b.kategori when 'raw' then '0.0 Data mentah' when 'berita_acara' then '0.2 Berita acara' when 'dokumentasi' then '0.3 Dokumentasi lapangan' when 'data' then '1.0 Data hasil olah' when 'gambar' then '1.1 Gambar hasil' else '1.2 Laporan' end, 'nama', b.nama, 'asli', b.nama_asli, 'bucket', b.bucket, 'path', b.path, 'ukuran', b.ukuran, 'format', b.format, 'at', d.at, 'oleh', (select full_name from profiles where id = d.oleh), 'jenis', b.nama_asli) order by b.nama), '[]') from data_lama_berkas b join data_lama d on d.id = b.data_id where d.id = p); end if;
if not can_see_assignment(p) then raise exception 'Job ini di luar wilayah kerja Anda.'; end if;
return (select coalesce(jsonb_agg(to_jsonb(q) order by q.folder, q.nama), '[]') from (
select case f.metadata->>'kategori' when 'raw' then '0.0 Data mentah' when 'berita_acara' then '0.2 Berita acara' when 'dokumentasi' then '0.3 Dokumentasi lapangan' when 'data' then '1.0 Data hasil olah' when 'gambar' then '1.1 Gambar hasil' when 'laporan' then '1.2 Laporan' else folder_berkas(f.stage::text, f.peran, f.format, f.file_name, f.metadata->>'product') end as folder, coalesce(f.std_name, f.file_name) as nama, f.file_name as asli, f.bucket, f.storage_path as path, f.size_bytes as ukuran, f.format, f.uploaded_at as at, (select full_name from profiles where id = f.uploaded_by) as oleh, f.metadata->>'jenis' as jenis from survey_files f left join data_handovers h on h.id = f.handover_id
where f.assignment_id = p and h.status is distinct from 'dikembalikan' and f.metadata->>'product' is distinct from 'qfield_package' and not (f.metadata ? 'input')
union all select 'I Data kerja', nama_input(i, (select job_code from assignments where id = p)), i.nama_asli, i.bucket, i.path, i.ukuran, i.format, i.at, (select full_name from profiles where id = i.oleh), case when i.aktif then null else 'versi lama' end from job_input i where i.assignment_id = p
union all select '0.3 Dokumentasi lapangan', x->>'nama', x->>'nama', 'field-photos', x->>'path', null, 'JPG', (x->>'at')::timestamptz, x->>'sumber', null from jsonb_array_elements(coalesce(foto_job(p), '[]')) x) q); end $function$;
drop trigger if exists trg_alert_notify on alerts; create trigger trg_alert_notify after insert or update of status on alerts for each row execute function alert_notify();
drop trigger if exists trg_arsip_isi on arsip_job; drop function if exists arsip_isi(); alter table arsip_job drop column if exists isi; drop function if exists repository_daftar(uuid[], text); drop function if exists repository_hitung(uuid); drop function if exists repository_inti(uuid); drop function if exists folder_repo(text); drop function if exists kode_kategori(text);
drop function if exists kabar_peringatan(uuid[], text, text, text, text, uuid); drop function if exists tujuan_eskalasi(app_role[], int, uuid); drop function if exists gagal_server(processing_jobs); drop function if exists catat_galat_peringatan(text, text); drop function if exists kepala_survei(); drop function if exists peringatan_mulai();
delete from alert_actions where action in ('auto_buka', 'auto_ingat'); alter table alert_actions drop constraint if exists alert_actions_action_check; alter table alert_actions add constraint alert_actions_action_check check (action in ('acknowledge', 'comment', 'escalate', 'resolve', 'reopen', 'auto_escalate', 'auto_resolve'));
delete from app_setting where key in ('peringatan_mulai', 'peringatan_galat'); delete from skema_migrasi where nomor = 91; notify pgrst, 'reload schema';
commit;
