-- =====================================================================
-- LGIP v3.24.0 — susunan folder Repository, kesehatan server yang jujur, peringatan dan eskalasi.
--   1. Repository: enam folder tetap per job (00 Data kerja, 01 RAW, 02 Hasil olah, 03 Drawing, 04 Berita acara dan laporan, 05 Dokumentasi). Berkas dan namanya tidak dipindah atau diubah.
--   2. Kesehatan sistem: berkas yang ditolak karena isinya tidak lagi dihitung sebagai gangguan server; kegagalan jadwal yang sudah pulih tidak lagi dilaporkan bermasalah.
--   3. Peringatan: selalu punya penanggung jawab, dieskalasi hanya ke orang yang akunnya aktif, dibuka lagi bila ditandai ditangani tetapi kondisinya tetap ada, salah alarm dikurangi.
--   Aman dijalankan ulang.
-- =====================================================================
begin;
insert into app_setting (key, value) values ('peringatan_mulai', '"2027-01-04"'), ('peringatan_galat', '[]') on conflict (key) do nothing;
create or replace function peringatan_mulai() returns date language sql stable security definer set search_path = public as $$ select coalesce((select (value #>> '{}')::date from app_setting where key = 'peringatan_mulai'), date '2000-01-01') $$;
create or replace function kepala_survei() returns uuid language sql stable security definer set search_path = public as $$ select id from profiles where active and role in ('team_leader', 'admin') order by (role = 'team_leader') desc, created_at limit 1 $$;
create or replace function catat_galat_peringatan(p_modul text, p_pesan text) returns void language sql security definer set search_path = public as $$
  insert into app_setting (key, value) values ('peringatan_galat', jsonb_build_array(jsonb_build_object('modul', p_modul, 'pesan', left(p_pesan, 300), 'pada', now()))) on conflict (key) do update set updated_at = now(),
    value = (select coalesce(jsonb_agg(x), '[]') from jsonb_array_elements(app_setting.value) x where x->>'modul' <> p_modul) || excluded.value $$;
create or replace function gagal_server(j processing_jobs) returns boolean language sql stable security definer set search_path = public as $$   -- gagal bukan karena isi berkas, belum ditutup, dan belum berhasil sesudahnya
  select j.status = 'failed' and j.golongan_galat is distinct from 'data' and j.tinjau is distinct from 'ditutup' and not exists (select 1 from processing_jobs k where k.project_id is not distinct from j.project_id and k.kind = j.kind and k.status = 'done' and k.requested_at > j.requested_at) $$;
create or replace function tujuan_eskalasi(p_jalur app_role[], p_tingkat int, p_penanggung uuid, out tingkat int, out peran app_role, out orang uuid[]) language plpgsql stable security definer set search_path = public as $$ begin   -- tingkat berikutnya yang benar-benar punya orang aktif selain penanggung jawabnya
  for i in coalesce(p_tingkat, 0) + 1 .. coalesce(array_length(p_jalur, 1), 0) loop
    orang := array(select id from profiles where active and id is distinct from p_penanggung and (role = p_jalur[i] or p_jalur[i] = 'team_leader' and role = 'admin'));
    if cardinality(orang) > 0 then tingkat := i; peran := p_jalur[i]; return; end if; end loop; orang := null; end $$;
create or replace function kabar_peringatan(p_orang uuid[], p_awalan text, p_judul text, p_isi text, p_jenis text, p_entitas uuid) returns void language plpgsql security definer set search_path = public as $$ declare j uuid; w uuid[] := array_remove(p_orang, null); begin
  -- sebelum tanggal mulai pemakaian tim, kabar peringatan hanya untuk Section Head
  if (now() at time zone 'Asia/Jakarta')::date < peringatan_mulai() then w := array(select id from profiles where id = any(w) and role in ('team_leader', 'admin')); end if;
  j := case p_jenis when 'assignment' then (select id from assignments where id = p_entitas) when 'equipment_usage' then (select assignment_id from equipment_usage where id = p_entitas) when 'data_handover' then (select assignment_id from data_handovers where id = p_entitas) when 'survey_file' then (select assignment_id from survey_files where id = p_entitas) when 'processing_job' then (select assignment_id from processing_jobs where id = p_entitas) end;
  perform notify_users(w, 'peringatan', p_awalan || p_judul, p_isi, j); end $$;
alter table alert_actions drop constraint if exists alert_actions_action_check; alter table alert_actions add constraint alert_actions_action_check check (action in ('acknowledge', 'comment', 'escalate', 'resolve', 'reopen', 'auto_escalate', 'auto_resolve', 'auto_buka', 'auto_ingat'));
update alert_rules set params = coalesce(params, '{}') || '{"ditangani_hari": 14}' where code = 'A08_CALIBRATION_DUE' and not coalesce(params, '{}') ? 'ditangani_hari';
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
  -- penanggung jawab kosong atau akunnya sudah tidak aktif: jatuh ke Section Head, supaya tidak ada peringatan tanpa pemilik
  if p_resp is null or not exists (select 1 from profiles where id = p_resp and active) then p_resp := kepala_survei(); end if;
  insert into alerts (rule_code, severity, dedup_key, entity_type, entity_id, project_id, region_id,
                      responsible_id, title, detail, recommendation)
  values (p_rule, v_sev, p_key, p_entity_type, p_entity, p_project, p_region, p_resp, p_title, p_detail, p_reco)
  on conflict (dedup_key) where status <> 'resolved'
  do update set last_seen_at = now(), detail = excluded.detail, title = excluded.title,
                responsible_id = coalesce(excluded.responsible_id, alerts.responsible_id);
end $function$;
CREATE OR REPLACE FUNCTION public.generate_alerts_ext()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r record; prm jsonb; begin
  -- A10: gangguan server dan berkas yang ditolak dibedakan. Ditutup sendiri bila pekerjaan sejenis di proyek itu sudah berhasil sesudahnya.
  select params into prm from alert_rules where code = 'A10_JOB_FAILED';
  for r in select j.id, j.project_id, j.message, j.requested_by, j.golongan_galat, p.region_id, p.code pcode, coalesce(o.nama, j.kind) nama, g.saran from processing_jobs j join projects p on p.id = j.project_id left join ref_jenis_olah o on o.jenis = j.kind
             left join lateral (select kode from olah_galat x where x.job_id = j.id order by terjadi_pada desc limit 1) e on true left join ref_galat g on g.kode = e.kode
            where j.status = 'failed' and j.tinjau is distinct from 'ditutup' and j.finished_at > now() - make_interval(days => coalesce((prm->>'days')::int, 7))
              and not exists (select 1 from processing_jobs k where k.project_id = j.project_id and k.kind = j.kind and k.requested_at > j.requested_at and (k.status = 'done' or k.input_file_ids = j.input_file_ids and k.status in ('queued', 'running')))
              and not exists (select 1 from assignments a where a.id = j.assignment_id and a.status in ('approved', 'cancelled')) loop
    perform upsert_alert('A10_JOB_FAILED', 'A10:' || r.id, 'processing_job', r.id, r.project_id, r.region_id, case when r.golongan_galat = 'data' then r.requested_by end,
      case when r.golongan_galat = 'data' then format('[%s] %s: berkas ditolak', r.pcode, r.nama) else format('[%s] %s gagal di server', r.pcode, r.nama) end, left(coalesce(r.message, ''), 300),
      coalesce(r.saran, 'Buka Olah data, Antrean server, untuk membaca pesannya.')); end loop;
  -- A11: surface tanah yang belum ditinjau. DSM memuat atap dan pohon, jadi lonjakannya wajar dan tidak diperingatkan.
  select params into prm from alert_rules where code = 'A11_TERRAIN_ANOMALY';
  for r in select s.id, s.name, s.project_id, p.region_id, p.code pcode, s.created_by, (select count(*) from terrain_anomalies a where a.surface_id = s.id) n from surfaces s join projects p on p.id = s.project_id left join assignments a on a.id = s.assignment_id
            where s.stage = 'processed' and s.kind is distinct from 'DSM' and coalesce(a.status not in ('approved', 'cancelled'), true) and not exists (select 1 from surfaces b where b.project_id = s.project_id and b.kind = s.kind and b.assignment_id is not distinct from s.assignment_id and b.name = s.name and b.created_at > s.created_at) loop
    if r.n >= coalesce((prm->>'min_anomalies')::int, 10) then perform upsert_alert('A11_TERRAIN_ANOMALY', 'A11:' || r.id, 'surface', r.id, r.project_id, r.region_id, r.created_by, format('[%s] Surface %s: %s anomali', r.pcode, r.name, r.n), null,
      'Tinjau titik janggal dan segitiga curam di Terrain, perbaiki datanya, lalu bangun ulang surface.'); end if; end loop; end $function$;
CREATE OR REPLACE FUNCTION public.generate_alerts_ext_v040()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r record; sh uuid;
begin
  sh := kepala_survei();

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

  -- hari kerja tanpa laporan harian Data Processing, tujuh hari terakhir: satu peringatan per orang, tertutup sendiri setelah semua terisi
  for r in select pf.id, pf.full_name, pf.region_id, array_agg(d::date order by d) hari from profiles pf cross join generate_series(region_today(pf.region_id) - 7, region_today(pf.region_id) - 1, interval '1 day') d
            where pf.active and pf.role = 'data_processor' and d::date >= peringatan_mulai() and hari_libur(d::date) is null and not on_leave(pf.id, d::date) and (pf.created_at at time zone 'Asia/Jakarta')::date < d::date
              and not exists (select 1 from dp_daily_reports k where k.user_id = pf.id and k.report_date = d::date)
              and not exists (select 1 from sesi_kerja s where (s.mulai at time zone 'Asia/Jakarta')::date <= d::date and coalesce((s.selesai at time zone 'Asia/Jakarta')::date, region_today(pf.region_id)) >= d::date and pf.id = any(orang_sesi(s, d::date)))
            group by 1, 2, 3 loop
    perform upsert_alert('A16_DP_DAILY_MISSING', 'A16:' || r.id, 'profile', r.id, null, r.region_id, r.id, format('%s belum membuat laporan harian %s hari kerja', r.full_name, cardinality(r.hari)), 'Tanggal ' || (select string_agg(to_char(h, 'DD/MM'), ', ' order by h) from unnest(r.hari) h),
      'Isi laporan harian di aplikasi Android atau Portal.');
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
  v_n int; v_galat boolean := false; v_mulai date := peringatan_mulai();
begin
  -- A01 penugasan lewat tenggat
  for r in select a.*, p.region_id, p.code pcode, pf.full_name
             from assignments a join projects p on p.id = a.project_id join profiles pf on pf.id = a.assigned_to
            where a.status in ('planned','in_progress','returned') and coalesce(a.job_approval, 'approved') = 'approved' and a.due_date < v_today loop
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
     where a.status = 'in_progress' and d::date >= v_mulai and d::date >= a.work_date and d::date <= a.due_date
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
    -- hanya berkas yang masih menentukan: belum lolos, belum digantikan versi baru, dan jobnya belum ditutup
    if r.result = 'fail' and not qa_ok(r.file_id) and not exists (select 1 from survey_files b join survey_files n on n.uploaded_at > b.uploaded_at and n.id <> b.id and (n.parent_file_id = b.id or n.parent_file_id = b.parent_file_id) where b.id = r.file_id)
       and not exists (select 1 from survey_files b join assignments a on a.id = b.assignment_id where b.id = r.file_id and a.status in ('approved', 'cancelled')) then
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
      case when r.calibration_due < v_today then format('Kalibrasi %s (%s) lewat %s hari', r.code, r.brand_model, v_today - r.calibration_due) else format('Kalibrasi %s (%s) habis dalam %s hari', r.code, r.brand_model, r.calibration_due - v_today) end,
      'Berlaku sampai ' || to_char(r.calibration_due, 'DD/MM/YYYY'), case when r.calibration_due < v_today then 'Alat ini tidak boleh dipakai untuk pengukuran resmi. Kalibrasikan, lalu catat sertifikat barunya.' else 'Jadwalkan kalibrasi sebelum masa berlakunya habis.' end);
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
    -- satu modul yang galat tidak menghentikan modul lain, dan tidak membuat peringatannya tertutup sendiri
    begin execute format('select public.%I()', prm #>> '{}'); exception when others then v_galat := true; perform catat_galat_peringatan(prm #>> '{}', sqlerrm); end;
  end loop;

  -- Auto-resolve: kondisi sudah tidak terdeteksi pada putaran ini
  with z as (
    update alerts set status = 'resolved', resolved_at = now(), resolution_note = 'Otomatis: kondisi sudah tidak terdeteksi'
     where status <> 'resolved' and last_seen_at < v_t0 and not v_galat
       and (rule_code <> 'A02_NO_DAILY_REPORT'
            or exists (select 1 from field_reports fr
                        where fr.assignment_id = alerts.entity_id
                          and fr.report_date = split_part(alerts.dedup_key, ':', 3)::date)
            or exists (select 1 from sesi_kerja s where s.assignment_id = alerts.entity_id and s.tahap = 'lapangan' and (s.mulai at time zone 'Asia/Jakarta')::date <= split_part(alerts.dedup_key, ':', 3)::date)
            or exists (select 1 from assignments a where a.id = alerts.entity_id and a.status in ('approved','cancelled')))
    returning id)
  insert into alert_actions (alert_id, actor, action, note)
  select id, null, 'auto_resolve', 'Kondisi selesai' from z;

  if not v_galat then update app_setting set value = '[]', updated_at = now() where key = 'peringatan_galat' and value <> '[]'; end if;
  select count(*) into v_n from alerts where status <> 'resolved';
  return v_n;
end $function$;
CREATE OR REPLACE FUNCTION public.alert_notify()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare w uuid[] := array[new.responsible_id]; begin
  -- aturan lain sudah punya kabar sendiri saat kejadiannya (olah gagal, QA/QC, usulan, Work Order); kabar peringatannya baru dikirim saat dieskalasi
  if new.rule_code not in ('A01_ASSIGN_OVERDUE','A06_DELIV_UNAPPROVED','A07_PROJECT_RISK','A08_CALIBRATION_DUE','A12_EQUIP_UNUSABLE_USED','A14_HANDOVER_WAITING','A15_PROCESSING_OVERDUE','A20_EST_LEWAT','A21_ALAT_BELUM_KEMBALI','A22_OLAH_BELUM_MULAI') then return null; end if;
  if new.rule_code in ('A08_CALIBRATION_DUE','A21_ALAT_BELUM_KEMBALI') then w := w || array(select id from profiles where active and role = 'data_processor' and region_id = new.region_id); end if;
  if new.severity = 'critical' then w := w || kepala_survei(); end if;
  perform kabar_peringatan(w, 'Peringatan: ', new.title, coalesce(new.recommendation, new.detail), new.entity_type, new.entity_id); return null; end $function$;
drop trigger if exists trg_alert_notify on alerts; create trigger trg_alert_notify after insert on alerts for each row execute function alert_notify();
CREATE OR REPLACE FUNCTION public.escalate_alerts()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record; t record; n int := 0; kini timestamptz := now(); begin
  -- ditandai sedang ditangani tetapi kondisinya tetap ada: dibuka lagi
  for a in select x.*, r.params from alerts x join alert_rules r on r.code = x.rule_code where x.status = 'acknowledged' and coalesce(x.acknowledged_at, x.created_at) < mundur_kerja(days => coalesce((r.params->>'ditangani_hari')::int, 3)) for update of x loop
    update alerts set status = case when a.escalation_level > 0 then 'escalated' else 'open' end::alert_status, escalated_at = kini where id = a.id; insert into alert_actions (alert_id, actor, action, note) values (a.id, null, 'auto_buka', 'Ditandai ditangani, tetapi kondisinya masih ada');
    perform kabar_peringatan(array[a.acknowledged_by, a.responsible_id], 'Belum selesai: ', a.title, 'Sudah ditandai ditangani, tetapi kondisinya masih ada. ' || coalesce(a.recommendation, ''), a.entity_type, a.entity_id); end loop;
  for a in select x.*, r.escalation_path p from alerts x join alert_rules r on r.code = x.rule_code where x.status in ('open', 'escalated')
      and coalesce(x.escalated_at, x.created_at) < case when x.severity = 'critical' then kini - make_interval(secs => (r.escalate_after_hours * 3600)::int) else mundur_kerja(secs => (r.escalate_after_hours * 3600)::int) end for update of x loop
    select * into t from tujuan_eskalasi(a.p, a.escalation_level, a.responsible_id);
    if t.tingkat is not null then
      update alerts set status = 'escalated', escalation_level = t.tingkat, escalated_to = t.peran, escalated_at = kini where id = a.id; insert into alert_actions (alert_id, actor, action, note) values (a.id, null, 'auto_escalate', 'Dinaikkan ke ' || t.peran);
      perform kabar_peringatan(t.orang, 'Belum ditangani: ', a.title, coalesce(a.detail, a.recommendation), a.entity_type, a.entity_id); n := n + 1;
    elsif a.severity <> 'info' and (select count(*) from alert_actions where alert_id = a.id and action = 'auto_ingat') < 5 then   -- tidak ada lagi yang di atasnya: penanggung jawab diingatkan, paling banyak lima kali
      update alerts set escalated_at = kini where id = a.id; insert into alert_actions (alert_id, actor, action, note) values (a.id, null, 'auto_ingat', 'Diingatkan lagi, tidak ada tingkat di atasnya');
      perform kabar_peringatan(array[a.responsible_id, kepala_survei()], 'Masih terbuka: ', a.title, coalesce(a.recommendation, a.detail), a.entity_type, a.entity_id); end if; end loop; return n; end $function$;
CREATE OR REPLACE FUNCTION public.alert_act(p_alert uuid, p_action text, p_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a alerts; t record;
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
    select * into t from tujuan_eskalasi((select r.escalation_path from alert_rules r where r.code = a.rule_code), a.escalation_level, a.responsible_id);
    if t.tingkat is null then raise exception 'Tidak ada penerima di atas penanggung jawab sekarang. Akun atasannya belum aktif atau sudah tingkat tertinggi.'; end if;
    update alerts set status = 'escalated', escalation_level = t.tingkat, escalated_at = now(), escalated_to = t.peran where id = p_alert;
    perform kabar_peringatan(t.orang, 'Dieskalasi: ', a.title, coalesce(nullif(trim(p_note), ''), a.detail, a.recommendation), a.entity_type, a.entity_id);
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
  begin execute $q$select jsonb_build_object('at', max(d.start_time) filter (where j.jobname = 'lgip_monitoring'), 'gagal', count(*) filter (where d.status = 'failed' and d.start_time > now() - interval '1 day'), 'aktif', (select count(*) from cron.job where active),
      'masih', coalesce((select jsonb_agg(z.jobname) from (select distinct on (d2.jobid) j2.jobname, d2.status from cron.job_run_details d2 join cron.job j2 using (jobid) where j2.active and d2.status in ('failed', 'succeeded') order by d2.jobid, d2.start_time desc) z where z.status = 'failed'), '[]'))
      from cron.job_run_details d join cron.job j using (jobid) where d.start_time > now() - interval '2 days'$q$ into c; exception when others then c := null; end;
  return jsonb_build_object('sekarang', now(), 'worker', (select value #>> '{}' from app_setting where key = 'worker_terakhir'), 'cadangan', (select value #>> '{}' from app_setting where key = 'cadangan_terakhir'), 'cadangan_berkas', (select value from app_setting where key = 'cadangan_berkas'), 'jadwal', c,
    'antre', (select count(*) from processing_jobs where status = 'queued'), 'antre_sejak', (select min(requested_at) from processing_jobs where status = 'queued'), 'jalan', (select count(*) from processing_jobs where status = 'running'), 'gagal7', (select count(*) from processing_jobs j where gagal_server(j) and requested_at > now() - interval '7 days'), 'ditolak7', (select count(*) from processing_jobs where status = 'failed' and golongan_galat = 'data' and requested_at > now() - interval '7 days'),
    'olah', (select jsonb_agg(jsonb_build_object('nama', o.nama, 'jenis', o.jenis, 'selesai', x.s, 'ditolak', x.d, 'gagal', x.g, 'detik', x.r, 'terakhir', x.t) order by x.t desc nulls last) from ref_jenis_olah o cross join lateral (select count(*) filter (where status = 'done') s, count(*) filter (where status = 'failed' and golongan_galat = 'data') d, count(*) filter (where gagal_server(j)) g, round(avg(extract(epoch from finished_at - started_at)) filter (where status = 'done')) r, max(finished_at) filter (where status = 'done') t from processing_jobs j where j.kind = o.jenis and j.requested_at > now() - interval '90 days') x),
    'peringatan', jsonb_build_object('aktif', (select count(*) from alerts where status <> 'resolved'), 'eskalasi', (select count(*) from alerts where status = 'escalated'), 'galat', coalesce((select value from app_setting where key = 'peringatan_galat'), '[]'), 'mulai', peringatan_mulai(), 'atasan', (select count(*) from profiles where active and role = 'head_geodetic')),
    'tunggu_menit', (select round(avg(extract(epoch from finished_at - requested_at) / 60)::numeric, 1) from processing_jobs where status = 'done' and requested_at > now() - interval '30 days'),
    'db_mb', round(pg_database_size(current_database()) / 1048576.0, 1), 'simpan', isi_penyimpanan(), 'batas', (select value from app_setting where key = 'batas_mb'), 'berkas', (select count(*) from storage.objects), 'berkas_mb', (select round((isi_penyimpanan()->>'bita')::numeric / 1048576, 1)), 'titik', (select coalesce(sum(n), 0) from titik_berkas),
    'job_aktif', (select count(*) from assignments where status in ('planned','in_progress','returned','submitted')), 'tanpa_dp', (select count(*) from ref_location l where l.active and l.status = 'baku' and l.kind <> 'umum' and not exists (select 1 from location_scope s where s.location_id = l.id and s.duty = 'dp')), 'tanpa_pic', (select count(*) from ref_location l where l.active and l.status = 'baku' and l.kind <> 'umum' and not exists (select 1 from location_scope s where s.location_id = l.id and s.duty = 'pic')),
    'proyek_tanpa_batas', (select count(*) from projects p where p.boundary is null and exists (select 1 from assignments a where a.project_id = p.id and a.status in ('planned','in_progress','returned','submitted'))),
    'tim', (select coalesce(jsonb_agg(jsonb_build_object('nama', p.full_name, 'peran', p.role, 'at', greatest((select max(k.at) from field_checkins k where k.user_id = p.id), (select max(r.created_at) from field_reports r where r.user_id = p.id), (select max(d.created_at) from dp_daily_reports d where d.user_id = p.id), (select max(h.received_at) from data_handovers h where h.received_by = p.id), (select max(z.submitted_at) from processing_reports z where z.submitted_by = p.id), (select max(c.created_at) from chat_messages c where c.user_id = p.id))) order by p.full_name), '[]') from profiles p where p.active and p.role in ('surveyor','data_processor'))); end $function$;

-- Repository
create or replace function folder_repo(p_kode text) returns text language sql immutable set search_path = public as $$   -- kode pada nama berkas (0.0 sampai 1.3) menentukan foldernya
  select case p_kode when 'I' then '00 Data kerja' when '0.0' then '01 RAW' when '1.0' then '02 Hasil olah' when '1.3' then '02 Hasil olah' when '0.1' then '03 Drawing/Lapangan' when '1.1' then '03 Drawing/Hasil' when '0.2' then '04 Berita acara dan laporan/Berita acara' when '1.2' then '04 Berita acara dan laporan/Laporan' when '0.3' then '05 Dokumentasi' else '02 Hasil olah' end $$;
create or replace function kode_kategori(p text) returns text language sql immutable set search_path = public as $$ select case p when 'raw' then '0.0' when 'berita_acara' then '0.2' when 'dokumentasi' then '0.3' when 'data' then '1.0' when 'gambar' then '1.1' when 'laporan' then '1.2' end $$;
create or replace function repository_inti(p uuid) returns table (folder text, kode text, nama text, asli text, bucket text, path text, ukuran bigint, format text, at timestamptz, oleh text, jenis text) language sql stable security definer set search_path = public as $$
  select folder_repo(q.kode), q.* from (
    select coalesce(kode_kategori(b.kategori), '1.2') kode, b.nama, b.nama_asli, b.bucket, b.path, b.ukuran, b.format, d.at, (select full_name from profiles where id = d.oleh), b.nama_asli from data_lama_berkas b join data_lama d on d.id = b.data_id where d.id = p
    union all select coalesce(kode_kategori(f.metadata->>'kategori'), case when f.stage <> 'raw' and f.metadata ? 'product' and is_doc_file(f.file_name) then '1.3' else left(folder_berkas(f.stage::text, f.peran, f.format, f.file_name, f.metadata->>'product'), 3) end), coalesce(f.std_name, f.file_name), f.file_name, f.bucket, f.storage_path, f.size_bytes, f.format, f.uploaded_at, (select full_name from profiles where id = f.uploaded_by), f.metadata->>'jenis'
      from survey_files f left join data_handovers h on h.id = f.handover_id where f.assignment_id = p and h.status is distinct from 'dikembalikan' and f.metadata->>'product' is distinct from 'qfield_package' and not (f.metadata ? 'input')
    union all select 'I', nama_input(i, (select job_code from assignments where id = p)), i.nama_asli, i.bucket, i.path, i.ukuran, i.format, i.at, (select full_name from profiles where id = i.oleh), case when i.aktif then null else 'versi lama' end from job_input i where i.assignment_id = p
    union all select '0.3', h.photo_names[i], h.photo_names[i], 'field-photos', h.photo_paths[i], null, 'JPG', h.sent_at, 'Kiriman data', null from data_handovers h, generate_subscripts(h.photo_paths, 1) i where h.assignment_id = p and h.status <> 'dikembalikan'
    union all select '0.3', z.std_name, z.std_name, 'field-photos', z.storage_path, null, 'JPG', r.created_at, 'Laporan harian', null from field_photos z join field_reports r on r.id = z.report_id where r.assignment_id = p) q $$;
CREATE OR REPLACE FUNCTION public.repository_berkas(p uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ begin
  if exists (select 1 from data_lama where id = p) then if not lihat_lama(p) then raise exception 'Data ini di luar wilayah kerja Anda.'; end if; elsif not can_see_assignment(p) then raise exception 'Job ini di luar wilayah kerja Anda.'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(q) order by left(q.folder, 2), q.kode, q.nama), '[]') from repository_inti(p) q); end $function$;
create or replace function repository_hitung(p uuid) returns jsonb language sql stable security definer set search_path = public as $$   -- jumlah berkas per folder, dan folder wajib yang masih kosong
  with h as (select left(folder, 2) k, count(*) n from repository_inti(p) group by 1), w as (select case b.bagian when 'raw' then '01' when 'gambar' then '03' when 'berita_acara' then '04' when 'foto' then '05' end k from assignments a join ref_job_bagian b on b.job_type = a.job_type and b.syarat = 'wajib' where a.id = p and a.category = 'lapangan')
  select jsonb_build_object('n', coalesce((select jsonb_object_agg(k, n) from h), '{}'), 'kurang', coalesce((select jsonb_agg(k order by k) from w where k is not null and k not in (select k from h)), '[]')) $$;
alter table arsip_job add column if not exists isi jsonb; comment on column arsip_job.isi is 'Jumlah berkas per folder Repository dan folder wajib yang kosong, dihitung saat job diarsipkan';
create or replace function arsip_isi() returns trigger language plpgsql security definer set search_path = public as $$ begin new.isi := repository_hitung(new.assignment_id); return new; end $$;
drop trigger if exists trg_arsip_isi on arsip_job; create trigger trg_arsip_isi before insert or update on arsip_job for each row execute function arsip_isi();
create or replace function repository_daftar(p_ids uuid[], p_folder text) returns jsonb language sql stable security definer set search_path = public as $$   -- semua berkas satu folder dari banyak job sekaligus, hanya job yang boleh dilihat
  select coalesce(jsonb_agg(to_jsonb(q) order by q.at desc), '[]') from (select r.*, k.kode as job, k.judul, k.blok, k.assignment_id as job_id from arsip_job k cross join lateral repository_inti(k.assignment_id) r
    where k.assignment_id = any(p_ids[1:300]) and left(r.folder, 2) = left(p_folder, 2) and case when k.lama then lihat_lama(k.assignment_id) else can_see_assignment(k.assignment_id) end order by r.at desc limit 1000) q $$;
revoke all on function peringatan_mulai(), kepala_survei(), catat_galat_peringatan(text, text), gagal_server(processing_jobs), tujuan_eskalasi(app_role[], int, uuid), kabar_peringatan(uuid[], text, text, text, text, uuid), folder_repo(text), kode_kategori(text), repository_inti(uuid), repository_hitung(uuid), arsip_isi(), repository_daftar(uuid[], text) from public, anon, authenticated;
grant execute on function repository_daftar(uuid[], text) to authenticated;
update arsip_job set blok = blok;   -- mengisi hitungan folder untuk job yang sudah diarsipkan
select catat_migrasi(91, '91_v3240.sql', null, 'Folder Repository, kesehatan server, peringatan dan eskalasi');
notify pgrst, 'reload schema';
commit;
