-- =====================================================================
-- LGIP v3.4.0 — Gelombang 1 prioritas 4, fase 2 sampai 4: satu hitungan tahap job di semua layar
--   Sebelumnya ada tiga angka kemajuan untuk satu job:
--     job_base_stage -> v_job_stage.progress_pct, job_pct() -> v_job_board.stage_pct, dan ref_tahap.persen.
--   1. v_job_stage : stage_code, stage_name, progress_pct kini DITURUNKAN dari tahap (ref_tahap).
--      v_job_board : stage_pct mengikuti v_job_stage. Nama dan urutan kolom tidak berubah, sehingga
--      Portal, tautan, dan HP dengan APK lama langsung menampilkan tahap yang sama tanpa APK baru.
--   2. v_sow_summary : hitungan job aktif, selesai, ditahan, terlambat memakai tahap. Arti "terlambat" sama
--      dengan v_job_board.
--   3. job_aktif()    : + tahap_nama, tahap_persen (Command Center). Kelompok warna peta tidak berubah.
--      kendali_buka() : kolom "tahap" di Ruang kendali berisi nama tahap; sebelumnya terisi nama orang.
--   4. job_base_stage() dan job_pct() dihapus: tidak ada lagi yang memanggilnya.
--      ref_job_status tetap ada sebagai daftar kode lama yang dirujuk ref_tahap.status_kode.
-- Tidak ada data yang diubah. Aman dijalankan ulang.
-- =====================================================================

create or replace view v_job_stage with (security_invoker = on) as
select a.id, a.project_id, a.work_order_id, a.sow_code, a.category, a.assigned_to, a.status, a.due_date, a.on_hold, a.hold_reason,
       coalesce(t.status_kode, '00') as stage_code,
       coalesce(t.nama, 'Belum tercatat') as stage_name,
       coalesce(k.persen, 0) as progress_pct,
       t.kode as tahap_kode, t.nama as tahap_nama, k.persen as tahap_persen
from assignments a
left join lateral (select p.ke_tahap from job_peristiwa p where p.assignment_id = a.id order by p.id desc limit 1) pk on true
left join ref_tahap t on t.kode = pk.ke_tahap
left join lateral (select coalesce(t.persen, case when pk.ke_tahap = 'tahan' then
         (select r.persen from job_peristiwa q join ref_tahap r on r.kode = q.ke_tahap where q.assignment_id = a.id and q.ke_tahap <> 'tahan' order by q.id desc limit 1) end) as persen) k on true;

-- v_job_board: satu perubahan saja, sumber stage_pct
do $$ declare d text := regexp_replace(pg_get_viewdef('v_job_board'::regclass), ';\s*$', ''); n text; begin
  if d like '%job_pct(%' then
    n := regexp_replace(d, 'job_pct\(s\.step, s\.category, s\.f\)', 's.stage_pct');
    if n like '%job_pct(%' or n = d then raise exception 'Bentuk v_job_board tidak seperti yang diharapkan; tidak diubah'; end if;
    execute 'create or replace view v_job_board with (security_invoker = on) as ' || n;
  end if; end $$;

create or replace view v_sow_summary with (security_invoker = on) as
select s.code, s.name, s.domain, s.module, s.frequency, s.raci_sh, s.raci_dp, s.raci_svy, s.raci_ast,
       (select count(*) from work_orders w where w.sow_code = s.code and w.status in ('baru', 'diproses')) as wo_aktif,
       count(j.id) filter (where coalesce(j.tahap_kode, '') not in ('selesai', 'batal', 'tahan')) as job_aktif,
       count(j.id) filter (where j.tahap_kode = 'selesai') as job_selesai,
       count(j.id) filter (where j.tahap_kode = 'tahan') as job_hold,
       count(j.id) filter (where coalesce(j.tahap_kode, '') not in ('terbit', 'selesai', 'batal', 'tahan') and j.status <> 'submitted' and j.due_date < region_today()) as job_terlambat,
       round(avg(j.progress_pct) filter (where coalesce(j.tahap_kode, '') not in ('selesai', 'batal')), 0) as progres_aktif
from ref_sow s left join v_job_stage j on j.sow_code = s.code
where s.active group by s.code;

do $$ declare d text; n text; begin
  d := pg_get_functiondef('job_aktif()'::regprocedure);
  if d not like '%tahap_persen%' then
    n := replace(d, 'a.kerja->t.k as status,', 'a.kerja->t.k as status, vs.tahap_nama, vs.tahap_persen,');
    n := replace(n, 'left join profiles pf on pf.id = a.assigned_to', 'left join profiles pf on pf.id = a.assigned_to left join v_job_stage vs on vs.id = a.id');
    if n not like '%vs.tahap_nama%' or n not like '%v_job_stage vs%' then raise exception 'Bentuk job_aktif tidak seperti yang diharapkan; tidak diubah'; end if;
    execute n;
  end if;
  d := pg_get_functiondef('kendali_buka(text)'::regprocedure);
  if d like '%coalesce(b.giliran_nama, b.stage_name) as tahap%' then
    execute replace(d, 'coalesce(b.giliran_nama, b.stage_name) as tahap', 'b.stage_name as tahap');
  end if; end $$;

drop function if exists job_base_stage(uuid);
drop function if exists job_pct(text, text, jsonb);

comment on view v_job_stage is 'Tahap job dari satu sumber (job_peristiwa dan ref_tahap). stage_code, stage_name, progress_pct dipertahankan untuk HP dengan APK lama (v3.4.0)';
comment on table ref_job_status is 'Daftar kode status lama; hanya dirujuk ref_tahap.status_kode. Nama dan persen tahap ada di ref_tahap (v3.4.0)';
select catat_migrasi(66, '66_v340.sql', null, 'Satu sumber tahap job, fase 2 sampai 4: kolom tahap lama diturunkan dari ref_tahap, job_base_stage dan job_pct dihapus');
notify pgrst, 'reload schema';
