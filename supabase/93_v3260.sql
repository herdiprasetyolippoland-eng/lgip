-- LGIP v3.26.0, skrip 93: nilai sintetis bertanda dan tidak pernah terbaca sebagai data asli.
-- Hasil yang bersandar pada sertifikat atau titik kontrol sintetis paling tinggi "bersyarat"; hasil unit tetap "sementara".
-- Pembatal: pembatal/batal_93.sql
begin;
do $$ begin if to_regprocedure('public.kode_folder(text,text,text,text,jsonb)') is null then raise exception 'Jalankan skrip 92 lebih dulu.'; end if; end $$;
alter table titik_kontrol add column if not exists sintetis text[] not null default '{}' check (sintetis <@ array['datum_tinggi','sd_h_cm','sd_v_cm']);
comment on column titik_kontrol.sintetis is 'Nama kolom yang nilainya masih sintetis. Kosong sendiri begitu nilainya diganti, atau lewat titik_asli() bila nilai aslinya kebetulan sama';

-- nilai yang diganti berhenti bertanda sintetis
create or replace function titik_sintetis_lepas() returns trigger language plpgsql set search_path = public as $f$ begin
  if new.sintetis = old.sintetis then new.sintetis := array(select k from unnest(old.sintetis) k where to_jsonb(new)->k is not distinct from to_jsonb(old)->k); end if; return new; end $f$;
revoke all on function titik_sintetis_lepas() from public, anon, authenticated;
drop trigger if exists trg_sintetis_lepas on titik_kontrol;
create trigger trg_sintetis_lepas before update on titik_kontrol for each row when (old.sintetis <> '{}') execute function titik_sintetis_lepas();

-- Section Head menyatakan nilainya memang asli
create or replace function titik_asli(p uuid) returns void language plpgsql security definer set search_path = public as $f$ begin
  if not is_section_head() then raise exception 'Nilai titik kontrol dinyatakan asli oleh Section Head.'; end if;
  update titik_kontrol set sintetis = '{}', diubah_at = now() where id = p and aktif and datum_tinggi is not null and sd_h_cm is not null and sd_v_cm is not null; if not found then raise exception 'Isi datum tinggi dan kedua ketelitian lebih dulu.'; end if; end $f$;
revoke all on function titik_asli(uuid) from public, anon; grant execute on function titik_asli(uuid) to authenticated;

-- sertifikat yang menentukan masa berlaku alat pada suatu tanggal
create or replace function kalibrasi_acuan(p_alat uuid, p_on date) returns table (certificate_no text, valid_until date, sintetis boolean) language sql stable security definer set search_path = public as $f$
  select k.certificate_no, k.valid_until, coalesce(k.data_source, '') ~* 'sintetis' or coalesce(k.certificate_no, '') ~* '^SINT' from equipment_calibrations k where k.equipment_id = p_alat and k.calibrated_on <= p_on order by k.valid_until desc nulls last, k.calibrated_on desc limit 1 $f$;
revoke all on function kalibrasi_acuan(uuid, date) from public, anon, authenticated;

insert into qaqc_rules (code, name, severity, weight, params, recommendation, active) values ('Q18_SINTETIS', 'Bersandar pada data sintetis (sertifikat alat atau titik kontrol)', 'warning', 0.5, '{}', 'Hasil bersyarat. Ganti sertifikat atau nilai titik kontrol dengan data asli, lalu jalankan QA/QC lagi.', true) on conflict (code) do nothing;

CREATE OR REPLACE FUNCTION public.run_qaqc(p_file uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  if current_setting('lgip.system', true) is distinct from 'on' and not can_see_project(pr.id) then
    raise exception 'Di luar regional Anda'; end if;

  select count(*) into n from survey_points where file_id = f.id;
  insert into qaqc_runs (project_id, file_id, total_points, result) values (f.project_id, f.id, n, 'fail')
  returning id into v_run;

  -- titik dalam sistem proyeksi asli (meter) untuk uji jarak
  drop table if exists _q;
  create temp table _q on commit drop as
    select id, point_no, easting, northing, elevation, code, description, geom, line_no, ctrl, attrs,
           case when easting is not null and northing is not null
                then st_setsrid(st_makepoint(easting, northing), pr.utm_epsg) end as g
    from survey_points where file_id = f.id and coalesce(code, '') not in ('xx','ab-xx');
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
      select v_run, q.id, r.code, r.severity, format('Titik %s kode "%s" tidak ada di standar MPD-SVY-STD-01', q.point_no, coalesce(q.description, q.code, '')), r.recommendation
      from _q q left join survey_code_dictionary d on d.code = code_base(q.code) and d.active
      where d.code is null;

    elsif r.code = 'Q07_MISSING_DESC' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, id, r.code, r.severity, format('Titik %s tanpa deskripsi', coalesce(point_no,'?')), r.recommendation
      from _q where coalesce(trim(description),'') = '';

    elsif r.code = 'Q08_OUTSIDE_BOUNDARY' and exists (select 1 from batas_kerja(pr.id)) then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, id, r.code, r.severity, format('Titik %s di luar %s + %s m', point_no, k.sumber, coalesce(p->>'buffer_m','200')), r.recommendation
      from _q cross join batas_kerja(pr.id) k where g is not null and not st_dwithin(st_transform(k.geom, pr.utm_epsg), g, coalesce((p->>'buffer_m')::numeric, 200));

    elsif r.code = 'Q09_MISSING_CRS' then
      if coalesce(trim(f.crs_horizontal),'') = '' or coalesce(trim(f.crs_vertical),'') = '' then
        insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
        values (v_run, r.code, r.severity, 'CRS horizontal / vertikal berkas belum diisi', r.recommendation);
      elsif f.epsg is null or f.datum_tinggi is null then
        insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
        values (v_run, r.code, r.severity, concat_ws('. ', case when f.epsg is null then 'CRS ' || f.crs_horizontal || ' tidak ada di data induk' end, case when f.datum_tinggi is null then 'Datum tinggi ' || f.crs_vertical || ' tidak ada di data induk' end), 'Pilih CRS dan datum dari daftar, atau minta Section Head menambahkannya di Data induk.');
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

    elsif r.code = 'Q14_LINE_CONTROL' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, min(q.id), r.code, r.severity, format('%s%s: %s titik, %s', q.code, coalesce(q.line_no::text, ''), count(*),
               case when not bool_or(coalesce(q.ctrl, '') ~ '\mb\M' or coalesce(q.ctrl, '') ~ '\mc\M') then 'tanpa kontrol b (mulai)' else 'tidak diakhiri e atau c' end), r.recommendation
      from _q q join survey_code_dictionary d on d.code = code_base(q.code) and d.geom_type <> 'point'
      group by q.code, q.line_no having count(*) > 1 and (not bool_or(coalesce(q.ctrl, '') ~ '\m(b|c)\M') or not bool_or(coalesce(q.ctrl, '') ~ '\m(e|c)\M'));

    elsif r.code = 'Q15_ATTR_MISSING' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, q.id, r.code, r.severity, format('Titik %s kode %s tanpa nm=', q.point_no, q.code), r.recommendation
      from _q q join survey_code_dictionary d on d.code = code_base(q.code) and d.attrs like 'nm=%' where not coalesce(q.attrs, '{}') ? 'nm';

    elsif r.code = 'Q16_WRONG_ZONE' then
      insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
      select v_run, r.code, r.severity, format('Data ukur jatuh %s km dari blok %s. Zona proyek %s%s', coalesce(d.j->>'km', 'lebih dari 1.000'), l.name, crs_label(pr.utm_epsg), coalesce('. Kemungkinan ' || nullif(d.j->>'sebab', ''), '')), r.recommendation
      from ref_location l cross join lateral (select duga_crs(percentile_cont(.5) within group (order by easting), percentile_cont(.5) within group (order by northing), pr.utm_epsg, coalesce(st_y(st_centroid(pr.boundary)), l.lat), coalesce(st_x(st_centroid(pr.boundary)), l.lon), coalesce((p->>'km')::float8, 25)) j from _q where easting is not null) d
      where l.project_id = pr.id and l.kind <> 'umum' and l.lat is not null and not (d.j->>'ok')::boolean limit 1;
    elsif r.code = 'Q17_BM_DIFF' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, x.id, r.code, case when x.dh > (p->>'h_kritis')::numeric or abs(x.dv) > (p->>'v_kritis')::numeric and x.pasti then 'critical' else 'warning' end::severity, format('Titik kontrol %s berbeda %s cm horizontal%s dari nilai terdaftar', x.nama, x.dh, coalesce(' dan ' || x.dv || ' cm vertikal', '') || case when x.dv is not null and not x.pasti then ' (datum tinggi titik ini belum pasti)' else '' end), r.recommendation
      from (select q.id, t.nama, not 'datum_tinggi' = any(t.sintetis) pasti, round((st_distance(st_makepoint(q.easting, q.northing), st_setsrid(st_transform(st_setsrid(st_makepoint(t.e, t.n), t.epsg), pr.utm_epsg), 0)) * 100)::numeric, 1) dh, case when t.z is not null and q.elevation is not null then round(((q.elevation - t.z) * 100)::numeric, 1) end dv
        from _q q join titik_kontrol t on t.aktif and t.region_id = pr.region_id and pt_key(t.nama) = pt_key(q.point_no) and pt_key(q.point_no) <> '' where q.easting is not null and code_base(q.code) in ('bm','bmc','tbm','cp','gcp','chk')) x where x.dh > (p->>'h_cm')::numeric or abs(x.dv) > (p->>'v_cm')::numeric;
    elsif r.code = 'Q18_SINTETIS' then
      insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
      select v_run, r.code, r.severity, format('Sertifikat kalibrasi %s belum asli (%s)', e.code, coalesce(k.certificate_no, 'tanpa nomor')), r.recommendation
      from equipment e cross join lateral kalibrasi_acuan(e.id, coalesce(f.survey_date, f.uploaded_at::date)) k where e.id = any(coalesce(nullif(f.equipment_ids, '{}'), array[f.equipment_id])) and e.calibration_required and k.sintetis;
      insert into qaqc_issues (run_id, rule_code, severity, message, recommendation)
      select v_run, r.code, r.severity, format('Titik kontrol %s memakai datum tinggi atau ketelitian sintetis', string_agg(distinct t.nama, ', ')), r.recommendation
      from _q q join titik_kontrol t on t.aktif and t.region_id = pr.region_id and pt_key(t.nama) = pt_key(q.point_no) and pt_key(q.point_no) <> '' where code_base(q.code) in ('bm','bmc','tbm','cp','gcp','chk') and t.sintetis <> '{}' having count(*) > 0;
    elsif r.code = 'Q11_BM_MISSING' then
      if n > 0 and not exists (select 1 from _q where code_base(code) in ('bm','bmc','tbm','cp','gcp')) then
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
end $function$;

CREATE OR REPLACE FUNCTION public.kesesuaian_hitung(p uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare jb assignments%rowtype; th ref_tahap_unit%rowtype; o toleransi_konstruksi%rowtype; fs text; v uuid; vs design_version%rowtype; uh numeric; uv numeric; ur numeric; kh numeric; kv numeric; al text; ka boolean; als jsonb := '[]'; hs jsonb; begin
  select * into jb from assignments where id = p; select * into th from ref_tahap_unit where objek = jb.objek; if th.kode is null or jb.category <> 'lapangan' then return null; end if;
  fs := case when coalesce((select sifat from ref_job_opsi where grup = 'type' and kode = jb.tipe), case when jb.tipe = 'SO' then 'stakeout' else 'ukur' end) = 'stakeout' then 'pasang' else 'hasil' end;
  select (metadata->>'design_version')::uuid into v from survey_files where assignment_id = p and peran = 'rencana' and metadata ? 'design_version' order by uploaded_at desc limit 1; if v is null then return null; end if; select * into vs from design_version where id = v; select * into o from toleransi_konstruksi where tahap = th.kode and fase = fs and status <> 'diganti';
  -- alat: bila beberapa dipakai, ketidakpastian terbesar yang dihitung; alat khusus elevasi (waterpass) menentukan elevasinya
  select max(k.u_h_mm), coalesce(max(k.u_v_mm) filter (where k.u_h_mm is null), max(k.u_v_mm)), max(coalesce(k.u_antar_mm, k.u_h_mm * 1.5)) filter (where k.u_h_mm is not null), string_agg(distinct k.nama, ', '), bool_or(k.kind is null) into uh, uv, ur, al, ka from (select distinct unnest(coalesce(nullif(f.equipment_ids, '{}'), array[f.equipment_id])) i from job_point_files(p) f where qa_ok(f.id)) z join equipment e on e.id = z.i left join ketelitian_alat k on k.kind = e.kind; if ka then uh := null; uv := null; ur := null; end if;
  select max(sd_h_cm) * 20, max(sd_v_cm) * 20 into kh, kv from titik_kontrol where id::text in (select jsonb_array_elements_text(coalesce(jb.kerja #> '{kontrol,ids}', '[]')));
  if al is null then als := als || '"Alat ukur belum dipilih"'; end if; if o.status = 'usulan' or o.id is null then als := als || '"Toleransi masih usulan, belum disahkan Engineering"'; end if; if kh is null or kv is null then als := als || '"Ketelitian titik kontrol belum tercatat"'; end if; if exists (select 1 from titik_kontrol where sintetis <> '{}' and id::text in (select jsonb_array_elements_text(coalesce(jb.kerja #> '{kontrol,ids}', '[]')))) then als := als || '"Datum atau ketelitian titik kontrol masih sintetis"'; end if;
  if exists (select 1 from job_point_files(p) f cross join lateral unnest(coalesce(nullif(f.equipment_ids, '{}'), array[f.equipment_id])) i join equipment e on e.id = i and e.calibration_required cross join lateral kalibrasi_acuan(i, coalesce(f.survey_date, f.uploaded_at::date)) z where qa_ok(f.id) and z.sintetis) then als := als || '"Sertifikat kalibrasi alat belum asli"'; end if;
  if vs.status <> 'berlaku' then als := als || '"Versi desain sudah diganti"'; end if; if vs.pengesah is null then als := als || '"Titik rencana belum disahkan Engineering"'; end if;
  uh := sqrt(uh ^ 2 + coalesce(kh, 0) ^ 2); uv := sqrt(uv ^ 2 + coalesce(kv, 0) ^ 2);
  with r as (select q.*, b.kode unit, titik_kunci(q.no) k from titik_desain q join unit_bangunan b on b.id = q.unit_id where q.version_id = v and q.tahap = th.kode),
    m as (select s.id, s.point_no no, titik_kunci(s.point_no) k, s.easting x, s.northing y, s.elevation z, count(*) over (partition by titik_kunci(s.point_no)) kali, row_number() over (partition by titik_kunci(s.point_no) order by s.id desc) i from survey_points s where s.file_id in (select f.id from job_point_files(p) f where qa_ok(f.id)) and s.easting is not null and s.northing is not null and coalesce(code_base(s.code), '') not in ('bm', 'bmc', 'tbm', 'cp', 'gcp')),
    j as (select r.*, m.no ukur, m.x, m.y, m.z uz, m.kali, ((m.x - r.e) * 1000)::numeric de, ((m.y - r.n) * 1000)::numeric dn, (dist2d(m.x - r.e, m.y - r.n) * 1000)::numeric dh, ((m.z - r.z) * 1000)::numeric dz from r left join m on m.k = r.k and r.k <> '' and m.i = 1),
    n as (select j.*, case when o.posisi_mm is null then null when dh is null then 'belum' else nilai_batas(dh, o.posisi_mm, o.posisi_mm, uh) end hh, case when o.naik_mm is null then null when dz is null then 'belum' else nilai_batas(dz, o.naik_mm, o.turun_mm, uv) end hv,
      case when dh is null then coalesce('Belum diukur. Titik ' || (select m2.no from m m2 where m2.i = 1 and not exists (select 1 from r r2 where r2.k = m2.k) and dist2d(m2.x - j.e, m2.y - j.n) <= 1 order by dist2d(m2.x - j.e, m2.y - j.n) limit 1) || ' ada di dekatnya, nomornya berbeda', 'Belum diukur')
        when dh > 500 then coalesce('Kemungkinan tertukar dengan ' || (select r2.no from r r2 where r2.k <> j.k and dist2d(j.x - r2.e, j.y - r2.n) <= 0.5 order by dist2d(j.x - r2.e, j.y - r2.n) limit 1), 'Salah pasang atau salah nomor')
        when o.naik_mm is not null and z is null then 'Elevasi rencana kosong' when o.naik_mm is not null and uz is null then 'Elevasi tidak diukur' when uh is null and o.posisi_mm is not null or uv is null and o.naik_mm is not null then case when al is null then 'Alat belum dipilih' else 'Alat ini tidak mengukur ' || case when uh is null and o.posisi_mm is not null then 'posisi' else 'elevasi' end end end ket from j),
    h as (select n.*, case when 'tidak' in (hh, hv) then 'tidak' when o.id is null or coalesce(hh, hv) is null or 'belum' in (hh, hv) then 'belum' else 'sesuai' end hasil from n),
    w as (select h.*, coalesce(ket, case when hasil = 'belum' then 'Selisih terlalu dekat dengan batas untuk ketelitian alat ini' end) kt from h),
    -- jarak antar-titik dalam satu unit
    s as (select a1.unit_id, a1.no a, b1.no b, ((dist2d(b1.x - a1.x, b1.y - a1.y) - dist2d(b1.e - a1.e, b1.n - a1.n)) * 1000)::numeric d from w a1 join w b1 on b1.unit_id = a1.unit_id and b1.no > a1.no where o.jarak_mm is not null and a1.dh is not null and b1.dh is not null and a1.dh <= 500 and b1.dh <= 500),
    -- ketegakan: titik atas dan bawah pada as yang sama
    g as (select w1.unit_id, w1.no a, w2.no b, (abs(w1.uz - w2.uz) * 1000)::numeric t, dist2d((w1.de - w2.de)::float8, (w1.dn - w2.dn)::float8)::numeric d from w w1 join w w2 on w2.no = w1.pasangan and w2.unit_id = w1.unit_id where o.tegak_permil is not null and w1.dh is not null and w2.dh is not null and abs(w1.uz - w2.uz) > 0.5),
    t as (select unit_id, 'jarak' jenis, a, b, round(d, 1) d, o.jarak_mm batas, nilai_batas(d, o.jarak_mm, o.jarak_mm, ur) hasil from s union all select unit_id, 'tegak', a, b, round(d, 1), round(least(o.tegak_permil * t / 1000, coalesce(o.tegak_maks_mm, 1e9)), 1), nilai_batas(d, least(o.tegak_permil * t / 1000, coalesce(o.tegak_maks_mm, 1e9)), least(o.tegak_permil * t / 1000, coalesce(o.tegak_maks_mm, 1e9)), ur) from g),
    -- pergeseran dan putaran seluruh unit (kuadrat terkecil), sebagai keterangan saja
    c as (select unit_id, avg(e) ce, avg(w.n) cn, avg(x) cx, avg(y) cy, count(*) k from w where dh is not null and dh <= 500 group by 1), q as (select w.unit_id, atan2(sum((w.e - ce) * (y - cy) - (w.n - cn) * (x - cx)), sum((w.e - ce) * (x - cx) + (w.n - cn) * (y - cy))) p from w join c using (unit_id) where w.dh <= 500 group by 1),
    e as (select w.unit_id, max(dist2d(x - cx - ((w.e - ce) * cos(q.p) - (w.n - cn) * sin(q.p)), y - cy - ((w.e - ce) * sin(q.p) + (w.n - cn) * cos(q.p)))) * 1000 sisa from w join c using (unit_id) join q using (unit_id) where w.dh <= 500 group by 1),
    z as (select w.unit_id, w.unit, count(*) titik, count(dh) ukur, count(*) filter (where hasil = 'tidak') luar, count(*) filter (where hasil = 'belum') belum, string_agg(w.no, ', ' order by w.id) filter (where hasil = 'tidak') luar_no, jsonb_agg(jsonb_build_object('no', w.no, 'e', w.e, 'n', w.n, 'z', w.z, 'ue', w.x, 'un', w.y, 'uz', w.uz, 'de', round(de, 1), 'dn', round(dn, 1), 'dh', round(dh, 1), 'dz', round(dz, 1), 'hasil', hasil, 'ket', kt, 'kali', kali) order by w.id) baris from w group by 1, 2 having count(dh) > 0)
  select jsonb_agg(jsonb_build_object('unit_id', z.unit_id, 'unit', z.unit, 'titik', z.titik, 'ukur', z.ukur, 'luar', z.luar, 'belum', z.belum, 'baris', z.baris, 'tambahan', (select jsonb_agg(jsonb_build_object('jenis', jenis, 'a', a, 'b', b, 'd', d, 'batas', batas, 'hasil', t.hasil) order by (t.hasil = 'tidak') desc, abs(d) desc) from t where t.unit_id = z.unit_id),
    'hasil', case when z.luar > 0 or exists (select 1 from t where t.unit_id = z.unit_id and t.hasil = 'tidak') then 'tidak' when z.belum > 0 or exists (select 1 from t where t.unit_id = z.unit_id and t.hasil = 'belum') then 'belum' else 'sesuai' end,
    'pola', case when c.k >= 3 then jsonb_build_object('timur', round(((cx - ce) * 1000)::numeric, 1), 'utara', round(((cy - cn) * 1000)::numeric, 1), 'geser', round((dist2d(cx - ce, cy - cn) * 1000)::numeric, 1), 'putar', round((q.p * 1000)::numeric, 2), 'sisa', round(e.sisa::numeric, 1), 'ket', case when dist2d(cx - ce, cy - cn) * 1000 > greatest(2 * e.sisa, coalesce(uh, 5)) then 'Seluruh unit bergeser bersama, bukan satu titik' when z.luar = 1 and z.ukur >= 4 then 'Hanya ' || z.luar_no || ' yang menyimpang; titik lain dalam unit ini mengikuti rencana' end) end) order by length(z.unit), z.unit) into hs from z left join c using (unit_id) left join q using (unit_id) left join e using (unit_id);
  return jsonb_build_object('tahap', th.kode, 'tahap_nama', th.nama, 'fase', fs, 'version_id', v, 'versi', vs.versi, 'desain', (select kode from engineering_design where id = vs.design_id), 'toleransi', to_jsonb(o) - 'oleh' - 'file_id', 'alat', jsonb_build_object('nama', al, 'u_h_mm', round(uh, 1), 'u_v_mm', round(uv, 1)), 'sementara', jsonb_array_length(als) > 0, 'alasan', als, 'unit', coalesce(hs, '[]')); end $function$;

-- dua indeks unik yang isinya sama: satu cukup
drop index if exists equipment_usage_open_idx;
select catat_migrasi(93, '93_v3260.sql', null, 'Nilai sintetis bertanda; hasil yang bersandar padanya bersyarat');
notify pgrst, 'reload schema';
commit;
