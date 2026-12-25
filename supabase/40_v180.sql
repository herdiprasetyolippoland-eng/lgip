-- =====================================================================
-- LGIP v1.8.0
--   1. Aturan QA/QC untuk diperiksa di HP sebelum data dikirim, hanya untuk job milik PIC yang meminta
--   2. Hasil periksa HP ikut tersimpan pada berkas (metadata.qa_hp). Data yang tidak lolos wajib beralasan
--   3. Kontrol mutu kiriman: hasil di HP disandingkan dengan hasil server
-- Aman dijalankan ulang.
-- =====================================================================
create or replace function ganti_fungsi(f text, dari text[], ke text[]) returns void language plpgsql as $$ declare s text; i int; begin
  select pg_get_functiondef(oid) into s from pg_proc where proname = f and pronamespace = 'public'::regnamespace; s := regexp_replace(s, '\n[ \t]+', E'\n', 'g');
  for i in 1..array_length(dari, 1) loop if position(ke[i] in s) > 0 then continue; end if; if position(dari[i] in s) = 0 then raise exception 'Fungsi % berbeda dari versi yang diharapkan (bagian %).', f, i; end if; s := replace(s, dari[i], ke[i]); end loop; execute s; end $$;

-- ---------- 1. aturan untuk HP ----------
create or replace function aturan_qa() returns jsonb language sql stable security definer set search_path = public as $$
  select case when my_role() is null then null else jsonb_build_object('at', now(),
    'rules', (select jsonb_agg(jsonb_build_object('code', code, 'name', name, 'severity', severity, 'weight', weight, 'params', params, 'saran', recommendation) order by code) from qaqc_rules where active),
    'dict', (select jsonb_agg(jsonb_build_object('c', code, 'g', geom_type, 't', attrs, 'k', active)) from survey_code_dictionary),
    'alias', (select coalesce(jsonb_agg(jsonb_build_object('a', alias, 'c', code, 't', attrs)), '[]') from survey_code_alias),
    'job', (select coalesce(jsonb_object_agg(a.id, jsonb_build_object('epsg', p.utm_epsg, 'crs', coalesce(trim(p.crs_horizontal), '') <> '' and coalesce(trim(p.crs_vertical), '') <> '', 'blok', l.name, 'zona', l.id is not null,
        'lat', coalesce(st_y(st_centroid(p.boundary)), l.lat), 'lon', coalesce(st_x(st_centroid(p.boundary)), l.lon), 'batas', case when p.boundary is not null then st_asgeojson(p.boundary, 8)::jsonb end,
        'alat', (select coalesce(jsonb_agg(jsonb_build_object('code', e.code, 'baik', e.status in ('available','in_use') and coalesce(e.condition, '') = 'baik', 'wajib', e.calibration_required, 'sampai', (select max(k.valid_until) from equipment_calibrations k where k.equipment_id = e.id))), '[]') from jsonb_array_elements_text(coalesce(a.kerja->'alat', '[]')) x join equipment e on e.id::text = x))), '{}')
      from assignments a join projects p on p.id = a.project_id left join lateral (select * from ref_location z where z.project_id = p.id and z.kind <> 'umum' and z.lat is not null limit 1) l on true
      where a.assigned_to = auth.uid() and a.category = 'lapangan' and a.status not in ('approved','cancelled'))) end $$;

-- ---------- 2. hasil periksa HP ikut berkas ----------
-- isi metadata.qa_hp: hasil, skor, n, kritis, peringatan, info, ringkas, temuan (contoh), alasan, at
create or replace function berkas_qa_hp() returns trigger language plpgsql security definer set search_path = public as $$ declare q jsonb := new.metadata->'qa_hp'; a assignments%rowtype; t text; begin
  if q is null or new.stage <> 'raw' then return null; end if; if q->>'hasil' is distinct from 'fail' then return null; end if;
  select * into a from assignments where id = new.assignment_id;
  t := format('%s: %s temuan kritis, %s peringatan. Alasan: %s', new.file_name, coalesce(q->>'kritis', '?'), coalesce(q->>'peringatan', '?'), q->>'alasan');
  perform notify_users(array(select distinct x from (select location_processor(a.id) x union select id from profiles where role in ('team_leader','admin') and active) z where x is not null and x is distinct from auth.uid()), 'qaqc_hp', 'Dikirim tanpa lolos QA/QC ' || a.job_code, t, a.id); return null; end $$;
create or replace function berkas_qa_hp_cek() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if new.stage = 'raw' and new.metadata #>> '{qa_hp,hasil}' = 'fail' and length(trim(coalesce(new.metadata #>> '{qa_hp,alasan}', ''))) < 5 then raise exception 'Data % tidak lolos QA/QC di HP. Tulis alasan mengirimnya.', new.file_name; end if; return new; end $$;
drop trigger if exists trg_qa_hp_cek on survey_files; create trigger trg_qa_hp_cek before insert on survey_files for each row execute function berkas_qa_hp_cek();
drop trigger if exists trg_qa_hp_kabar on survey_files; create trigger trg_qa_hp_kabar after insert on survey_files for each row execute function berkas_qa_hp();
select ganti_fungsi('job_room', array[$a$'lepas', f.qa_release_note) order by$a$], array[$a$'lepas', f.qa_release_note, 'qa_hp', f.metadata->'qa_hp', 'salinan', f.metadata->>'salinan') order by$a$]);
-- berkas yang tidak lolos di HP menahan persetujuan data sampai: diolah dan lolos di server, dilepas Section Head, atau disusul kiriman baru yang lolos
create or replace function data_tertahan(p uuid) returns text[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(coalesce(f.std_name, f.file_name) order by f.uploaded_at), '{}') from survey_files f left join data_handovers h on h.id = f.handover_id
  where f.assignment_id = p and f.stage = 'raw' and f.metadata #>> '{qa_hp,hasil}' = 'fail' and f.qa_release_at is null and coalesce(h.status, '') <> 'dikembalikan'
    and not exists (select 1 from survey_files k where k.parent_file_id = f.id and qa_ok(k.id))
    and not exists (select 1 from survey_files b join data_handovers i on i.id = b.handover_id where b.assignment_id = p and b.stage = 'raw' and b.metadata ? 'qa_hp' and b.metadata #>> '{qa_hp,hasil}' <> 'fail' and i.status <> 'dikembalikan' and i.sent_at > h.sent_at) $$;
select ganti_fungsi('setujui_data', array[$a$kr := job_kurang(p_job); g :=$a$], array[$a$if cardinality(data_tertahan(p_job)) > 0 then raise exception 'Data belum lolos QA/QC: %. Minta PIC mengirim perbaikan, olah sampai lolos, atau minta Section Head melepasnya dengan alasan.', array_to_string(data_tertahan(p_job), ', '); end if; kr := job_kurang(p_job); g :=$a$]);
select ganti_fungsi('qa_release', array[$a$if file_qa(p_file) is distinct from 'fail' then$a$], array[$a$if file_qa(p_file) is distinct from 'fail' and not exists (select 1 from survey_files where id = p_file and stage = 'raw' and metadata #>> '{qa_hp,hasil}' = 'fail') then$a$]);
select ganti_fungsi('job_room', array[$a$'kurang', job_kurang(a.id),$a$], array[$a$'kurang', job_kurang(a.id), 'tertahan', to_jsonb(data_tertahan(a.id)),$a$]);
-- alat dan tanggal ukur ikut ke versi olah, supaya aturan kalibrasi (Q12) benar-benar diperiksa server
select ganti_fungsi('create_processed_version', array['parent_file_id, crs_horizontal, crs_vertical, instrument, column_order, metadata, lineage)', 'f.id, f.crs_horizontal, f.crs_vertical, f.instrument, f.column_order, f.metadata,'],
  array['parent_file_id, crs_horizontal, crs_vertical, instrument, equipment_id, survey_date, column_order, metadata, lineage)', 'f.id, f.crs_horizontal, f.crs_vertical, f.instrument, f.equipment_id, f.survey_date, f.column_order, f.metadata - ''qa_hp'',']);

-- ---------- 3. kontrol mutu kiriman ----------
create or replace function kontrol_qa(p_hari int default 90) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(z) order by z.at desc), '[]') from (select f.id, f.assignment_id as job, a.job_code as kode, coalesce(f.std_name, f.file_name) as berkas, f.uploaded_at as at, pf.full_name as pic, r.code as tim, r.id as region_id, f.metadata->'qa_hp' as hp, s.result as server, s.score as skor_server, coalesce(s.lepas, f.qa_release_note) as lepas
    from survey_files f join assignments a on a.id = f.assignment_id join projects p on p.id = f.project_id join regions r on r.id = p.region_id left join profiles pf on pf.id = f.uploaded_by
    left join lateral (select q.result::text, q.score, k.qa_release_note as lepas from survey_files k join qaqc_runs q on q.file_id = k.id where k.parent_file_id = f.id order by q.run_at desc limit 1) s on true
    where f.stage = 'raw' and f.metadata ? 'qa_hp' and f.uploaded_at > now() - make_interval(days => least(greatest(p_hari, 1), 730)) and (is_section_head() or my_role()::text = 'head_geodetic' or has_role('data_processor') and can_see_project(p.id)) limit 500) z $$;

do $$ declare f text; begin foreach f in array array['aturan_qa()','kontrol_qa(int)'] loop execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop;
  foreach f in array array['berkas_qa_hp()','berkas_qa_hp_cek()','data_tertahan(uuid)'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop; end $$;
drop function ganti_fungsi(text, text[], text[]);

insert into app_setting (key, value) values ('versi_android', '{"versi":"1.8.0","url":"https://github.com/herdiprasetyolippoland-eng/lgip/releases/download/field-build-33/LGIP-Field-33.apk","aktif":true}') on conflict (key) do update set value = excluded.value, updated_at = now();
insert into app_setting (key, value) values ('versi', '"1.8.0"') on conflict (key) do update set value = excluded.value, updated_at = now();
notify pgrst, 'reload schema';
