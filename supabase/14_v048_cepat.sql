-- =====================================================================
-- LGIP v0.4.8 (susulan) — PAPAN JOB CEPAT
--   Ringkasan tiap job (job_facts) dihitung satu kali per job, bukan berulang per kolom.
--   Jalankan setelah 13_v048.sql. Aman dijalankan ulang; tidak mengubah data.
-- =====================================================================
create or replace view v_job_board with (security_invoker = true) as
with b as (
  select a.*, j.stage_code, j.stage_name, j.progress_pct as stage_pct, x.f, coalesce(t.needs_data, true) as needs_data, t.name as type_name, t.short as type_short
  from assignments a join v_job_stage j on j.id = a.id left join ref_job_type t on t.key = a.job_type
  cross join lateral (select job_facts(a.id) as f offset 0) x),
s as (select b.*, case
    when status = 'cancelled' or job_approval = 'rejected' then 'batal'
    when status = 'approved' then 'selesai'
    when job_approval = 'pending' then 'sh_usulan'
    when on_hold then 'pic_hold'
    when status = 'submitted' then 'sh_selesai'
    when accepted_at is null then case when category = 'studio' then 'dp_terima_job' else 'pic_terima' end
    when category = 'studio' then case when (f->>'harian_dp')::int > 0 then 'dp_ajukan' else 'dp_kerja' end
    when f->>'ho_dikirim' is not null then 'dp_terima'
    when f->>'ho_kembali' is not null then 'pic_ulang'
    when f->>'olah_status' = 'submitted' then 'sh_olah'
    when f->>'olah_status' = 'returned' then 'dp_perbaiki'
    when f->>'ho_diterima' is not null then 'dp_olah'
    when (f->>'laporan')::int = 0 then 'pic_ukur'
    when needs_data and not (f->>'ada_data')::boolean then 'pic_kirim'
    else 'pic_ajukan' end as step from b)
select s.id, s.job_code, s.title, s.object_name, s.job_type, s.type_name, s.type_short, s.category, s.sow_code, s.needs_data, rg.code as region_code, p.code as project_code, s.project_id,
  l.code as location_code, coalesce(l.name, s.location_text) as location_name, l.status as location_status, w.code as wo_code, s.work_order_id, s.assigned_to, pf.full_name as pic_name,
  s.team_member_ids, s.priority, s.work_date, s.due_date, s.status, s.job_approval, s.on_hold, s.hold_reason, s.proposal_note, s.submit_note, s.stage_code, s.stage_name, s.stage_pct, s.progress_pct as pic_pct,
  s.created_at, s.accepted_at, s.submitted_at, s.f as facts, s.step,
  case split_part(s.step, '_', 1) when 'sh' then 'Section Head' when 'dp' then 'Data Processing' when 'pic' then 'Surveyor' else 'Selesai' end as giliran,
  case split_part(s.step, '_', 1) when 'sh' then 'Section Head' when 'dp' then case when s.category = 'studio' then pf.full_name else coalesce(s.f->>'dp', 'Data Processing') end when 'pic' then pf.full_name end as giliran_nama,
  case s.step when 'sh_usulan' then 'Setujui atau tolak usulan job' when 'sh_selesai' then 'Periksa & setujui penyelesaian job' when 'sh_olah' then 'Tinjau laporan hasil olah'
    when 'pic_hold' then 'Ditahan — lanjutkan bila kendala selesai' when 'pic_terima' then 'Terima job' when 'pic_ukur' then 'Check-in, ukur, isi laporan harian' when 'pic_kirim' then 'Kirim berkas data ukur'
    when 'pic_ulang' then 'Kirim ulang data yang dikembalikan' when 'pic_ajukan' then 'Ajukan job selesai' when 'dp_terima_job' then 'Terima job studio' when 'dp_kerja' then 'Kerjakan & isi laporan harian'
    when 'dp_ajukan' then 'Ajukan job studio selesai' when 'dp_terima' then 'Terima atau kembalikan data' when 'dp_olah' then 'Olah data, QA/QC, kirim laporan hasil' when 'dp_perbaiki' then 'Perbaiki hasil olah'
    when 'selesai' then 'Selesai' else 'Dibatalkan' end as langkah,
  coalesce(case s.step when 'sh_usulan' then s.created_at when 'sh_selesai' then s.submitted_at when 'pic_hold' then s.hold_at when 'dp_terima' then (s.f->>'ho_dikirim')::timestamptz when 'pic_ulang' then (s.f->>'ho_kembali')::timestamptz
    when 'sh_olah' then (s.f->>'olah_at')::timestamptz when 'dp_perbaiki' then (s.f->>'olah_at')::timestamptz when 'dp_olah' then (s.f->>'ho_diterima')::timestamptz when 'pic_kirim' then (s.f->>'laporan_at')::timestamptz
    when 'pic_ajukan' then coalesce((s.f->>'olah_at')::timestamptz, (s.f->>'laporan_at')::timestamptz) else s.accepted_at end, s.created_at) as sejak,
  (s.due_date < region_today(p.region_id) and s.step not in ('selesai','batal','sh_selesai','pic_hold')) as terlambat
from s join projects p on p.id = s.project_id left join regions rg on rg.id = p.region_id left join ref_location l on l.id = s.location_id
left join work_orders w on w.id = s.work_order_id left join profiles pf on pf.id = s.assigned_to;
create index if not exists checkins_as_idx on field_checkins (assignment_id, kind);
create index if not exists reports_as_idx on field_reports (assignment_id, created_at);
create index if not exists files_as_idx on survey_files (assignment_id, stage);
create index if not exists files_ho_idx on survey_files (handover_id) where handover_id is not null;
create index if not exists preports_as_idx on processing_reports (assignment_id, submitted_at desc);
create index if not exists qaqc_file_idx on qaqc_runs (file_id, run_at desc);
analyze assignments, field_checkins, field_reports, survey_files, data_handovers, processing_reports, qaqc_runs;
