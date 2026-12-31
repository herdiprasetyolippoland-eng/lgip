-- =====================================================================
-- LGIP v3.17.0 — daftar periksa persetujuan Section Head (permintaan 31 Desember 2026)
--   cek_setuju(): setiap hal yang menunggu keputusan diperiksa sistem menurut jenisnya, berikut rincian singkatnya.
--   setujui_banyak(): menyetujui beberapa hal sekaligus. Hanya yang seluruh pemeriksaannya terpenuhi; syaratnya dihitung ulang di server saat disetujui,
--   dan hasil pemeriksaannya tersimpan di riwayat keputusan. Keputusan tetap lewat decide(), jadi semua aturan lama berlaku.
--   Butuh skrip 82. Tidak mengubah tabel. Aman dijalankan ulang.
-- =====================================================================
begin;
create or replace function _cek(t text, ok boolean, k text default null) returns jsonb language sql immutable set search_path = public as $$ select jsonb_strip_nulls(jsonb_build_object('t', t, 'ok', coalesce(ok, false), 'k', nullif(k, ''))) $$;
create or replace function _baris(l text, v text) returns jsonb language sql immutable set search_path = public as $$ select case when coalesce(trim(v), '') <> '' then jsonb_build_array(l, v) end $$;

create or replace function cek_satu(p_t text, p_id uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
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
  elsif p_t = 'deliverable' then select assignment_id into j from deliverables where id = p_id; c := jsonb_build_array(_cek('Berkasnya ada', (select file_id is not null from deliverables where id = p_id)));
  end if;
  return jsonb_build_object('cek', c, 'rinci', (select coalesce(jsonb_agg(q), '[]') from jsonb_array_elements(r) q where q <> 'null'), 'job', j, 'siap', jsonb_array_length(c) > 0 and not exists (select 1 from jsonb_array_elements(c) q where not (q->>'ok')::boolean)); end $$;

create or replace function cek_setuju() returns jsonb language plpgsql stable security definer set search_path = public as $$ begin
  if not is_section_head() then raise exception 'Daftar ini untuk Section Head.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('t', q.entity_type, 'id', q.entity_id, 'judul', q.title, 'at', q.submitted_at, 'wilayah', g.code, 'kode', a.job_code, 'job_judul', a.title) || x order by q.submitted_at), '[]')
    from v_review_queue q cross join lateral cek_satu(q.entity_type, q.entity_id) x left join assignments a on a.id = (x->>'job')::uuid left join regions g on g.id = q.region_id); end $$;

create or replace function setujui_banyak(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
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
  end loop; return o; end $$;
revoke all on function _cek(text, boolean, text), _baris(text, text), cek_satu(text, uuid), cek_setuju(), setujui_banyak(jsonb) from public, anon, authenticated;
grant execute on function cek_setuju(), setujui_banyak(jsonb) to authenticated;
select catat_migrasi(83, '83_v3170.sql', null, 'Daftar periksa persetujuan Section Head');
notify pgrst, 'reload schema';
commit;
