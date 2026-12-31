-- Membatalkan skrip 86: aturan antrean berkas hasil olah kembali seperti v3.20.1. Tahap berkas yang sudah disetujui tidak diubah.
begin;
CREATE OR REPLACE FUNCTION public.cek_satu(p_t text, p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c jsonb := '[]'; r jsonb := '[]'; j uuid; u uuid := auth.uid(); a assignments%rowtype; f field_reports%rowtype; o processing_reports%rowtype; d dp_daily_reports%rowtype; h change_requests%rowtype; b survey_files%rowtype; s usulan_job%rowtype; ku text[]; x text; n int; i jsonb; begin
  if p_t = 'field_report' then select * into f from field_reports where id = p_id; j := f.assignment_id; select count(*) into n from field_photos where report_id = p_id;
    c := jsonb_build_array(_cek('Kegiatan diisi', length(trim(coalesce(f.activities, ''))) >= 10), _cek('Ada jejak pada hari itu', exists (select 1 from field_checkins q where q.user_id = f.user_id and q.assignment_id = j and (q.at at time zone 'Asia/Jakarta')::date = f.report_date) or exists (select 1 from aktivitas q where q.user_id = f.user_id and q.assignment_id = j and q.tanggal = f.report_date) or exists (select 1 from survey_files q where q.assignment_id = j and q.uploaded_by = f.user_id and (q.survey_date = f.report_date or (q.uploaded_at at time zone 'Asia/Jakarta')::date = f.report_date)), 'lokasi, kegiatan, atau data'),
      _cek('Tidak ada kendala alat', cardinality(coalesce(f.equipment_issues, '{}')) = 0, array_to_string(f.equipment_issues, '; ')), _cek('Tidak ada kendala lapangan', coalesce(trim(f.obstacles), '') = '', left(f.obstacles, 160)));
    r := jsonb_build_array(_baris('Tanggal', to_char(f.report_date, 'DD/MM/YYYY')), _baris('Kegiatan', f.activities), _baris('Titik dan foto', coalesce(f.points_collected, 0) || ' titik, ' || n || ' foto'));
  elsif p_t = 'processing_report' then select * into o from processing_reports where id = p_id; j := o.assignment_id; ku := case when j is not null then hasil_kurang(j) end;
    c := jsonb_build_array(_cek('Data ukur sudah disetujui Data Processing', j is null or (select category = 'studio' or kerja #>> '{setuju,at}' is not null from assignments where id = j)),
      _cek('QA/QC data ukur lolos', not exists (select 1 from survey_files q where q.assignment_id = j and q.stage = 'raw' and exists (select 1 from survey_points p where p.file_id = q.id) and coalesce((select result from qaqc_runs where file_id = q.id order by run_at desc limit 1), 'none') in ('fail', 'none'))),
      _cek('Tidak bersyarat', coalesce(o.periksa, 'lolos') = 'lolos', left(o.periksa_note, 200)), _cek('Luaran wajib lengkap', cardinality(coalesce(ku, '{}')) = 0, array_to_string(ku, ', ')), _cek('Tidak ada kendala', coalesce(trim(o.issues), '') = '', left(o.issues, 160)), _cek('Bukan hasil kerja Anda sendiri', o.submitted_by is distinct from u));
    r := jsonb_build_array(_baris('Ringkasan', o.summary), _baris('Titik diolah', o.points_processed::text), _baris('Alasan luaran kurang', o.alasan_kurang));
  elsif p_t = 'assignment' then select * into a from assignments where id = p_id; j := p_id; ku := hasil_kurang(p_id);
    c := jsonb_build_array(_cek('Hasil olah sudah disetujui', a.category = 'studio' or exists (select 1 from processing_reports where assignment_id = p_id and status = 'approved')), _cek('Ada berkas hasil', exists (select 1 from survey_files where assignment_id = p_id and stage <> 'raw')), _cek('Luaran wajib lengkap', cardinality(coalesce(ku, '{}')) = 0, array_to_string(ku, ', ')));
    r := jsonb_build_array(_baris('PIC', (select full_name from profiles where id = a.assigned_to)), _baris('Tenggat', to_char(a.due_date, 'DD/MM/YYYY')), _baris('Catatan', a.submit_note));
  elsif p_t in ('job_proposal', 'usulan_job') then
    if p_t = 'job_proposal' then select * into a from assignments where id = p_id; j := p_id; x := a.proposal_note; else select * into s from usulan_job where id = p_id; i := s.isi; x := s.alasan; a.assigned_to := nullif(i->>'assigned_to', '')::uuid; a.work_date := nullif(i->>'work_date', '')::date; a.due_date := nullif(i->>'due_date', '')::date; a.location_id := nullif(i->>'location_id', '')::uuid; a.klas := i->>'klas'; a.tipe := i->>'tipe'; a.objek := i->>'objek'; a.description := i->>'description'; end if;
    c := jsonb_build_array(_cek('PIC aktif', exists (select 1 from profiles where id = a.assigned_to and active)), _cek('PIC tidak cuti pada jadwalnya', not exists (select 1 from leaves l where l.profile_id = a.assigned_to and l.start_date <= coalesce(a.due_date, a.work_date) and l.end_date >= a.work_date)), _cek('Tenggat belum lewat', a.due_date >= (now() at time zone 'Asia/Jakarta')::date),
      _cek('Tidak ada job sejenis yang masih berjalan di blok ini', a.location_id is null or a.objek is null or not exists (select 1 from assignments q where q.id <> p_id and q.location_id = a.location_id and q.klas is not distinct from a.klas and q.tipe is not distinct from a.tipe and q.objek is not distinct from a.objek and q.status not in ('approved', 'cancelled')), (select string_agg(q.job_code, ', ') from assignments q where q.id <> p_id and q.location_id = a.location_id and q.klas is not distinct from a.klas and q.tipe is not distinct from a.tipe and q.objek is not distinct from a.objek and q.status not in ('approved', 'cancelled'))));
    r := jsonb_build_array(_baris('Dasar', x), _baris('PIC', (select full_name from profiles where id = a.assigned_to)), _baris('Lokasi', (select name from ref_location where id = a.location_id)), _baris('Waktu', to_char(a.work_date, 'DD/MM/YYYY') || ' s/d ' || to_char(a.due_date, 'DD/MM/YYYY')), _baris('Instruksi', a.description));
  elsif p_t = 'dp_daily_report' then select * into d from dp_daily_reports where id = p_id;
    c := jsonb_build_array(_cek('Kegiatan diisi', length(trim(coalesce(d.activities, ''))) >= 10), _cek('Jam kerja wajar', coalesce(d.work_hours, 8) between 0 and 12, d.work_hours || ' jam'), _cek('Tidak ada kendala', coalesce(trim(d.obstacles), '') = '', left(d.obstacles, 160)));
    r := jsonb_build_array(_baris('Tanggal', to_char(d.report_date, 'DD/MM/YYYY')), _baris('Kegiatan', d.activities), _baris('Hasil', coalesce(d.files_processed, 0) || ' berkas, ' || coalesce(d.points_processed, 0) || ' titik'));
  elsif p_t = 'change_request' then select * into h from change_requests where id = p_id;
    c := jsonb_build_array(_cek('Bukan pengajuan Anda sendiri', h.requested_by is distinct from u), _cek('Alasan diisi', length(trim(coalesce(h.reason, ''))) >= 5), _cek('Tidak menonaktifkan data', coalesce(h.payload->>'active', 'true') <> 'false' and h.action <> 'delete'));
    r := (select coalesce(jsonb_agg(jsonb_build_array(k, case when h.action = 'update' then coalesce(h.before->>k, 'kosong') || ' menjadi ' else '' end || coalesce(h.payload->>k, 'kosong')) order by k), '[]') from jsonb_object_keys(h.payload) k) || jsonb_build_array(_baris('Alasan', h.reason));
  elsif p_t = 'survey_file' then select * into b from survey_files where id = p_id; j := b.assignment_id; x := coalesce((select result from qaqc_runs where file_id = p_id order by run_at desc limit 1), 'none');
    if b.metadata ? 'product' then c := jsonb_build_array(_cek('Data sumbernya sudah tervalidasi', not exists (select 1 from survey_files q where q.id = any(coalesce((select array_agg(z::uuid) from jsonb_array_elements_text(b.metadata->'source_file_ids') z), array[b.parent_file_id])) and q.stage not in ('validated', 'approved'))));
    else c := jsonb_build_array(_cek('QA/QC lolos', x not in ('fail', 'none'), case x when 'fail' then 'tidak lolos' when 'none' then 'belum dijalankan' end)); end if;
    c := c || _cek('Terikat pada job', j is not null); r := jsonb_build_array(_baris('Berkas asal', b.file_name), _baris('Tahap', b.stage || ' menjadi ' || case b.stage when 'processed' then 'validated' else 'approved' end));
  elsif p_t = 'design_version' then select to_jsonb(v) || jsonb_build_object('acuan_status', (select status from produk_versi where id = v.acuan_produk_id), 'vol', design_volume(v.banding_eg_id), 'perlu', (select perlu_surface from ref_design_element e join engineering_design g on g.unsur = e.kode where g.id = v.design_id), 'berkas', (select string_agg(nama, ', ') from design_file where version_id = v.id and peran <> 'hasil'), 'lama', (select versi from design_version where design_id = v.design_id and status = 'berlaku')) into i from design_version v where v.id = p_id;
    c := jsonb_build_array(_cek('Berkas desain lolos pemeriksaan', i->>'periksa' in ('lolos', 'tanpa_surface'), (select string_agg(q->>'cek' || ' ' || coalesce(q->>'rincian', ''), '; ') from jsonb_array_elements(case jsonb_typeof(i->'periksa_rincian') when 'array' then i->'periksa_rincian' else '[]' end) q where q->>'hasil' not in ('OK', 'GAGAL'))), _cek('Tanah asli acuan masih berlaku', i->>'acuan_status' is not distinct from 'berlaku' or (i->>'acuan_produk_id' is null and not coalesce((i->>'perlu')::boolean, false))), _cek('Bukan pengajuan Anda sendiri', (i->>'dibuat_oleh')::uuid is distinct from u));
    r := jsonb_build_array(_baris('Berkas', i->>'berkas'), _baris('Tahap', replace(i->>'tahap', '_', ' ')), _baris('Mengganti', 'versi ' || (i->>'lama')), _baris('Pengesahan Engineering', coalesce((i->>'pengesah') || ', ' || (i->>'no_dokumen'), 'belum ada; hanya untuk tahap ' || replace(i->>'tahap', '_', ' '))), _baris('Perubahan', i->>'catatan'), _baris('Terhadap tanah asli', case when i->'vol' <> 'null' then 'galian ' || round((i #>> '{vol,galian_m3}')::numeric) || ' m3, timbunan ' || round((i #>> '{vol,timbunan_m3}')::numeric) || ' m3' end));
  elsif p_t = 'deliverable' then select assignment_id into j from deliverables where id = p_id; c := jsonb_build_array(_cek('Berkasnya ada', (select file_id is not null from deliverables where id = p_id)));
  end if;
  return jsonb_build_object('cek', c, 'rinci', (select coalesce(jsonb_agg(q), '[]') from jsonb_array_elements(r) q where q <> 'null'), 'job', j, 'siap', jsonb_array_length(c) > 0 and not exists (select 1 from jsonb_array_elements(c) q where not (q->>'ok')::boolean)); end $function$
;
CREATE OR REPLACE FUNCTION public.decide(p_entity text, p_id uuid, p_decision text, p_note text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
v_role app_role := my_role();
v_id uuid;
v_stage data_stage;
v_sh boolean := v_role in ('team_leader','admin');
begin
if v_role is null then raise exception 'Akun belum aktif.'; end if;
if p_decision not in ('approved','returned') then raise exception 'Keputusan harus approved / returned'; end if;
if p_decision = 'returned' and coalesce(trim(p_note),'') = '' then
raise exception 'Alasan pengembalian wajib diisi.';
end if;

if p_entity = 'field_report' then
if not v_sh then raise exception 'Review laporan harian lapangan: wewenang Section Head.'; end if;
update field_reports set status = p_decision::review_status, reviewed_by = auth.uid(),
reviewed_at = now(), review_note = p_note where id = p_id;

elsif p_entity = 'assignment' then
if not v_sh then raise exception 'Penyelesaian job: wewenang Section Head.'; end if;
if p_decision = 'approved' then perform setuju_akhir(p_id, p_note);
else update assignments set status = 'returned', kerja = kerja - 'sh_setuju' where id = p_id; end if;

elsif p_entity = 'job_proposal' then
if not v_sh then raise exception 'Approval job baru dari surveyor: wewenang Section Head.'; end if;
update assignments set job_approval = case when p_decision = 'approved' then 'approved' else 'rejected' end,
status = case when p_decision = 'approved' then status else 'cancelled'::assignment_status end,
job_decided_by = auth.uid(), job_decided_at = now()
where id = p_id and job_approval = 'pending';
if not found then raise exception 'Job usulan tidak ditemukan / sudah diputuskan.'; end if;

elsif p_entity = 'usulan_job' then
perform putus_usulan(p_id, p_decision = 'approved', p_note);
elsif p_entity = 'processing_report' then
if not v_sh then raise exception 'Review laporan olah data: wewenang Section Head.'; end if;
update processing_reports set status = p_decision::review_status, reviewed_by = auth.uid(), reviewed_at = now(), review_note = p_note
where id = p_id and status = 'submitted';
if not found then raise exception 'Laporan olah tidak ditemukan / sudah diputuskan.'; end if;
update data_handovers set status = case when p_decision = 'approved' then 'selesai' else 'diterima' end
where report_id = p_id and status = 'dilaporkan';
if p_decision = 'approved' then perform siap_publikasi((select assignment_id from processing_reports where id = p_id)); end if;

elsif p_entity = 'dp_daily_report' then
if not v_sh then raise exception 'Review laporan harian Data Processing: wewenang Section Head.'; end if;
update dp_daily_reports set status = p_decision::review_status, reviewed_by = auth.uid(), reviewed_at = now(), review_note = p_note
where id = p_id;

elsif p_entity = 'change_request' then
if not v_sh then raise exception 'Approval perubahan data: wewenang Section Head.'; end if;
if exists (select 1 from change_requests where id = p_id and requested_by = auth.uid() and v_role not in ('admin','team_leader')) then
raise exception 'Pengajuan sendiri tidak dapat disetujui sendiri.';
end if;
if p_decision = 'approved' then perform apply_change(p_id); end if;
update change_requests set status = case when p_decision = 'approved' then 'approved' else 'rejected' end,
decided_by = auth.uid(), decided_at = now(), decision_note = p_note
where id = p_id and status = 'pending';
if not found then raise exception 'Pengajuan tidak ditemukan / sudah diputuskan.'; end if;

elsif p_entity = 'survey_file' then
select stage into v_stage from survey_files where id = p_id;
if v_stage = 'raw' then raise exception 'Berkas RAW tidak dinaikkan tahapnya. Buat berkas processed terlebih dahulu.'; end if;
if p_decision = 'approved' then
if exists (select 1 from survey_files where id = p_id and metadata ? 'product') then
if exists (select 1 from survey_files s
where s.id = any(coalesce((select array_agg(x::uuid) from survey_files f,
jsonb_array_elements_text(f.metadata->'source_file_ids') x where f.id = p_id),
array[(select parent_file_id from survey_files where id = p_id)]))
and s.stage not in ('validated','approved')) then
raise exception 'Produk turunan hanya dapat divalidasi bila semua data sumbernya sudah VALIDATED.';
end if;
elsif coalesce((select result from qaqc_runs where file_id = p_id order by run_at desc limit 1), 'none') in ('fail','none') then
raise exception 'Berkas belum lolos QA/QC (hasil terakhir gagal / belum dijalankan).';
end if;
if v_stage = 'processed' and v_sh then
update survey_files set stage = 'validated' where id = p_id;
update survey_points set stage = 'validated' where file_id = p_id;
elsif v_stage = 'validated' and v_role in ('team_leader','head_geodetic','admin') then
update survey_files set stage = 'approved' where id = p_id;
update survey_points set stage = 'approved' where file_id = p_id;
else
raise exception 'Tahap % membutuhkan wewenang lain (processed→validated: Section Head; validated→approved: Head Geodetic).', v_stage;
end if;
end if;

elsif p_entity = 'qaqc_run' then
if not v_sh then raise exception 'Wewenang QA/QC: Section Head.'; end if;

elsif p_entity = 'deliverable' then
if p_decision = 'approved' and v_role not in ('team_leader','head_geodetic','admin') then
raise exception 'Persetujuan deliverable: Head of Geodetic Engineering.';
end if;
if p_decision = 'returned' and v_role not in ('team_leader','head_geodetic','admin') then
raise exception 'Tidak berwenang.';
end if;
update deliverables set status = p_decision,
approved_by = case when p_decision='approved' then auth.uid() end,
approved_at = case when p_decision='approved' then now() end,
stage = case when p_decision='approved' then 'approved'::data_stage else stage end
where id = p_id;
elsif p_entity = 'design_version' then perform desain_putus(p_id, p_decision, p_note);
else
raise exception 'Entitas tidak dikenal: %', p_entity;
end if;

insert into approvals (entity_type, entity_id, decision, note, decided_role)
values (p_entity, p_id, p_decision, p_note, v_role) returning id into v_id;
return v_id;
end $function$
;
CREATE OR REPLACE FUNCTION public.setujui_banyak(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare i record; x jsonb; o jsonb := '[]'; begin
  if not is_section_head() then raise exception 'Persetujuan ini wewenang Section Head.'; end if;
  if jsonb_typeof(p) <> 'array' or jsonb_array_length(p) not between 1 and 100 then raise exception 'Pilih 1 sampai 100 hal sekaligus.'; end if;
  -- berkas sumber lebih dulu, supaya produk turunannya ikut memenuhi syarat dalam satu kali setuju
  for i in select * from (select distinct q->>'t' t, (q->>'id')::uuid id, coalesce((select metadata ? 'product' from survey_files where id = (q->>'id')::uuid), false) turunan from jsonb_array_elements(p) q) z order by turunan, t, id loop
    begin
      if not exists (select 1 from v_review_queue where entity_type = i.t and entity_id = i.id) then raise exception 'Sudah diputuskan atau tidak lagi menunggu.'; end if;
      x := cek_satu(i.t, i.id); if not (x->>'siap')::boolean then raise exception 'Belum terpenuhi: %. Putuskan satu per satu.', (select string_agg(q->>'t', ', ') from jsonb_array_elements(x->'cek') q where not (q->>'ok')::boolean); end if;
      perform decide(i.t, i.id, 'approved', 'Daftar periksa terpenuhi: ' || (select string_agg(q->>'t', '; ') from jsonb_array_elements(x->'cek') q)); o := o || jsonb_build_object('t', i.t, 'id', i.id, 'ok', true);
    exception when others then o := o || jsonb_build_object('t', i.t, 'id', i.id, 'ok', false, 'pesan', sqlerrm); end;
  end loop; return o; end $function$
;
drop function if exists sumber_sah(uuid, uuid, int), sumber_berkas(uuid), uji_foto(uuid); delete from skema_migrasi where nomor = 86;
notify pgrst, 'reload schema';
commit;
