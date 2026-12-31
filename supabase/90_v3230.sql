-- =====================================================================
-- LGIP v3.23.0 — kesehatan dan kecepatan sistem. Isi jawaban setiap fungsi tidak berubah; yang berubah hanya cara menghitungnya.
--   1. Riwayat tahap job dibaca lewat daftar job yang terlihat (dihitung sekali), bukan diperiksa per baris. Hasil aksesnya sama.
--   2. Prakiraan: daftar disusun sekali jalan; job yang sudah selesai memakai hasil hitung semalam (realisasi_beku) selama datanya tidak berubah.
--   3. Daftar lokasi blok: wilayah kerja Data Processing dihitung sekali, bukan per blok.
--   4. Tiga cacat yang ditemukan pemeriksaan statis atas seluruh fungsi: tombol Sesuai pada kelengkapan kiriman memanggil fungsi yang sudah dihapus;
--      pengingat Job Selesai berhenti bila ada sesi olah data yang terbuka; pesan "Belum lengkap" pada pengajuan desain berubah menjadi galat.
--   Aman dijalankan ulang.
-- =====================================================================
begin;
drop policy if exists job_peristiwa_baca on job_peristiwa;
create policy job_peristiwa_baca on job_peristiwa for select using ((select my_role()) is not null and assignment_id in (select visible_jobs()));
do $$ begin if to_regtype('public.baris_harian') is null then create type baris_harian as (tgl date, titik_kirim int, titik_ketik int, luas_ketik numeric, cuaca text, hujan boolean, dari_catatan boolean); end if; end $$;
create table if not exists realisasi_beku (assignment_id uuid primary key references assignments(id) on delete cascade, jejak text not null, inti jsonb not null, harian jsonb not null, dibuat_pada timestamptz not null default now());
comment on table realisasi_beku is 'Hasil hitung realisasi job yang sudah selesai, disimpan tiap malam agar Prakiraan cepat. Turunan: boleh dikosongkan kapan saja, dihitung ulang sendiri.';
comment on column realisasi_beku.jejak is 'Sidik keadaan data job saat dihitung. Bila data berubah, sidik tidak cocok dan hasil dihitung ulang.';
alter table realisasi_beku enable row level security; revoke all on realisasi_beku from public, anon, authenticated;
create or replace function realisasi_jejak(p uuid) returns text language sql stable security definer set search_path = public as $$
  select md5(concat_ws('|', a.updated_at, a.status, a.job_type, a.assigned_to, (select concat_ws(',', updated_at, md5(boundary::text)) from projects where id = a.project_id), (select target_unit from ref_job_type where key = a.job_type),
    (select concat_ws(',', count(*), max(uploaded_at), string_agg(concat_ws(':', id, stage, version, survey_date, peran, handover_id, (select count(*) from survey_points s where s.file_id = f.id)), ';' order by id)) from survey_files f where assignment_id = p),
    (select concat_ws(',', count(*), max(run_at)) from qaqc_runs where file_id in (select id from survey_files where assignment_id = p)),
    (select string_agg(concat_ws(':', id, status, survey_date), ';' order by id) from data_handovers where assignment_id = p),
    (select string_agg(concat_ws(':', id, status, points_processed, area_ha, reviewed_at), ';' order by id) from processing_reports where assignment_id = p),
    (select md5(string_agg(r::text, ';' order by r.id)) from field_reports r where assignment_id = p), (select md5(string_agg(k::text, ';' order by k.id)) from aktivitas k where assignment_id = p),
    (select string_agg(concat_ws(':', id, area_2d_m2), ';' order by id) from surfaces where assignment_id = p), (select string_agg(concat_ws(':', id, status, luas_m2), ';' order by id) from blok_batas where job_id = p))) from assignments a where a.id = p $$;
create or replace function realisasi_bekukan(p_maks int default 400) returns int language plpgsql security definer set search_path = public as $$ declare r record; n int := 0; begin
  for r in select z.id, z.j from (select a.id, realisasi_jejak(a.id) j from assignments a where a.status = 'approved' and a.created_at > now() - interval '18 months') z left join realisasi_beku b on b.assignment_id = z.id where b.jejak is distinct from z.j limit p_maks loop
    insert into realisasi_beku(assignment_id, jejak, inti, harian) values (r.id, r.j, realisasi_inti(r.id), (select coalesce(jsonb_agg(to_jsonb(h) order by h.tgl), '[]') from realisasi_harian(r.id) h))
      on conflict (assignment_id) do update set jejak = excluded.jejak, inti = excluded.inti, harian = excluded.harian, dibuat_pada = now(); n := n + 1; end loop; return n; end $$;
revoke all on function realisasi_jejak(uuid), realisasi_bekukan(int) from public, anon, authenticated;
CREATE OR REPLACE FUNCTION public.prakiraan()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r record; x jsonb; hr record; hari date := (now() at time zone 'Asia/Jakarta')::date; v_job jsonb := '[]'; v_hari jsonb := '[]'; aj jsonb[] := '{}'; ah jsonb[] := '{}'; hx jsonb; bk realisasi_beku%rowtype; aktif boolean; sat text; target numeric; nyata numeric;
  hk int; hh int; hc int; laju numeric; sisa numeric; sh int; dasar text; mulai date; selesai date; cepat date; lambat date; fr numeric; risiko text; sebab text[]; perlu numeric; hs int; n_selesai int := 0; hujan14 int; begin
  if auth.uid() is null or not is_section_head() then raise exception 'Prakiraan hanya untuk Section Head.'; end if;
  for r in select a.*, jt.name jenis, jt.short jsing, jt.default_days, jt.target_unit, rg.code tim, pr.full_name pic, w.code wo_kode, w.title wo_judul, w.due_date wo_tenggat
             from assignments a join ref_job_type jt on jt.key = a.job_type left join projects p on p.id = a.project_id left join regions rg on rg.id = p.region_id
             left join profiles pr on pr.id = a.assigned_to left join work_orders w on w.id = a.work_order_id
            where a.status <> 'cancelled' and a.created_at > now() - interval '18 months' and can_see_assignment(a.id) order by a.due_date nulls last, a.created_at loop
    aktif := r.status <> 'approved'; if not aktif then n_selesai := n_selesai + 1; end if;
    bk := null; if not aktif then select * into bk from realisasi_beku where assignment_id = r.id and jejak = realisasi_jejak(r.id); end if;   -- job selesai: pakai hasil hitung semalam bila datanya tidak berubah
    if bk.assignment_id is not null then x := bk.inti; hx := bk.harian; else x := realisasi_inti(r.id); select coalesce(jsonb_agg(to_jsonb(h) order by h.tgl), '[]') into hx from realisasi_harian(r.id) h; end if; sat := r.target_unit; nyata := (x->>'nilai')::numeric;
    target := case sat when 'ha' then r.target_area_ha when 'titik' then r.target_points end;
    select count(*) filter (where h.titik_kirim > 0 or h.titik_ketik > 0 or h.luas_ketik > 0), count(*) filter (where h.hujan), count(*) into hk, hh, hc from jsonb_populate_recordset(null::baris_harian, hx) h;
    laju := case when hk > 0 and nyata > 0 then round(nyata / hk, 2) end; sebab := '{}'; selesai := null; cepat := null; lambat := null; risiko := null; sh := null; dasar := null; sisa := null;
    if aktif then
      hs := coalesce(r.durasi_hari, r.default_days, 2);
      if r.status = 'submitted' then sh := 0; dasar := 'diajukan';
      elsif laju > 0 and target > 0 then sisa := greatest(target - nyata, 0); sh := ceil(sisa / laju)::int; dasar := 'laju';
      else sh := greatest(hs - hk, 1); dasar := 'standar'; end if;
      mulai := greatest(hari, coalesce(r.work_date, hari)); fr := case when hc > 0 then least(greatest(hh::numeric / hc, 0.25), 0.75) else 0.25 end;   -- cadangan waktu: bagian hari yang hujan, antara 25% dan 75%
      if sh = 0 then selesai := hari; cepat := hari; lambat := hari;
      else selesai := tambah_hari_kerja(mulai, sh - 1); cepat := tambah_hari_kerja(mulai, greatest(ceil(sh * 0.8)::int, 1) - 1); lambat := tambah_hari_kerja(mulai, ceil(sh * (1 + fr))::int - 1); end if;
      risiko := case when r.due_date is null then 'tanpa_tenggat' when selesai > r.due_date or (r.due_date < hari and sh > 0) then 'telat' when lambat > r.due_date then 'rawan' else 'aman' end;
      if r.on_hold and risiko = 'aman' then risiko := 'rawan'; end if;   -- job ditahan tidak berjalan, jadi tidak pernah 'aman'
      if r.on_hold then sebab := sebab || ('Job ditahan' || coalesce(': ' || nullif(trim(r.hold_reason), ''), '')); end if;
      if r.accepted_at is null and r.category = 'lapangan' then sebab := sebab || 'Belum diterima PIC'::text; end if;
      if hk = 0 and r.category = 'lapangan' and coalesce(r.work_date, hari) <= hari and r.accepted_at is not null then sebab := sebab || 'Belum ada pengukuran tercatat'::text; end if;
      if dasar = 'laju' and r.due_date is not null and sisa > 0 then
        select count(*) into hs from generate_series(mulai, greatest(r.due_date, mulai), interval '1 day') g where hari_libur(g::date) is null; perlu := round(sisa / greatest(hs, 1), 2);
        if perlu > laju then sebab := sebab || format('Laju %s %s per hari, perlu %s', replace(laju::text, '.', ','), sat, replace(perlu::text, '.', ',')); end if; end if;
      if hh > 0 then sebab := sebab || format('%s hari hujan', hh); end if;
      if r.category = 'lapangan' and r.progress_pct >= 100 and (x#>>'{kirim,berkas}')::int = 0 and r.status = 'in_progress' then sebab := sebab || 'Data belum dikirim'::text; end if;
    end if;
    if r.category = 'lapangan' then select ah || coalesce(array_agg(jsonb_build_object('jenis', r.jenis, 'tgl', h.tgl, 'hujan', h.hujan, 'n', case when sat = 'ha' then h.luas_ketik else greatest(h.titik_kirim, h.titik_ketik) end)), '{}') into ah from jsonb_populate_recordset(null::baris_harian, hx) h; end if;
    aj := aj || jsonb_build_object('id', r.id, 'kode', r.job_code, 'judul', coalesce(r.object_name, r.title), 'jenis', r.jenis, 'jenis_kode', r.job_type, 'kategori', r.category, 'tim', r.tim, 'pic', r.pic,
      'status', r.status, 'aktif', aktif, 'ditahan', r.on_hold, 'progres', r.progress_pct, 'wo', r.wo_kode, 'wo_judul', r.wo_judul, 'wo_tenggat', r.wo_tenggat, 'tenggat', r.due_date, 'mulai', r.work_date,
      'satuan', sat, 'target', target, 'realisasi', x, 'hari_kerja', hk, 'hari_hujan', hh, 'laju', laju, 'sisa', sisa, 'sisa_hari', sh, 'dasar', dasar,
      'selesai', selesai, 'cepat', cepat, 'lambat', lambat, 'risiko', risiko, 'telat_hari', case when risiko = 'telat' then greatest(selesai, hari) - r.due_date end, 'sebab', to_jsonb(sebab));
  end loop; v_job := to_jsonb(aj); v_hari := to_jsonb(ah);
  select count(distinct h->>'tgl') into hujan14 from jsonb_array_elements(v_hari) h where (h->>'hujan')::boolean and (h->>'tgl')::date > hari - 14;
  return jsonb_build_object('hari_ini', hari, 'dibuat', now(), 'job_selesai', n_selesai,
    'ringkas', (select jsonb_build_object('aktif', count(*) filter (where (j->>'aktif')::boolean), 'telat', count(*) filter (where j->>'risiko' = 'telat'), 'rawan', count(*) filter (where j->>'risiko' = 'rawan'),
                  'aman', count(*) filter (where j->>'risiko' = 'aman'), 'tanpa_tenggat', count(*) filter (where j->>'risiko' = 'tanpa_tenggat'), 'hujan14', hujan14) from jsonb_array_elements(v_job) j),
    'job', (select coalesce(jsonb_agg(j order by case j->>'risiko' when 'telat' then 0 when 'rawan' then 1 when 'tanpa_tenggat' then 2 else 3 end, j->>'tenggat'), '[]'::jsonb) from jsonb_array_elements(v_job) j where (j->>'aktif')::boolean),
    'wo', (select coalesce(jsonb_agg(w order by w->>'risiko' desc, w->>'tenggat'), '[]'::jsonb) from (
             select jsonb_build_object('kode', j->>'wo', 'judul', max(j->>'wo_judul'), 'tenggat', max(j->>'wo_tenggat'), 'job', count(*), 'job_aktif', count(*) filter (where (j->>'aktif')::boolean),
                      'selesai', max(j->>'selesai'), 'lambat', max(j->>'lambat'),
                      'risiko', case when bool_or(j->>'risiko' = 'telat') or max(j->>'selesai') > max(j->>'wo_tenggat') then 'telat' when bool_or(j->>'risiko' = 'rawan') or max(j->>'lambat') > max(j->>'wo_tenggat') then 'rawan' else 'aman' end) w
               from jsonb_array_elements(v_job) j where j->>'wo' is not null group by j->>'wo' having count(*) filter (where (j->>'aktif')::boolean) > 0) q),
    'produktivitas', (select coalesce(jsonb_agg(jsonb_build_object('jenis', g.jenis, 'satuan', g.satuan, 'job', g.n, 'job_selesai', g.n_selesai, 'hari_kerja', g.hk, 'hari_hujan', g.hh,
                        'laju', case when g.hk > 0 then round(g.nyata / g.hk, 2) end,
                        'laju_kering', (select round(avg((h->>'n')::numeric), 2) from jsonb_array_elements(v_hari) h where h->>'jenis' = g.jenis and (h->>'n')::numeric > 0 and not (h->>'hujan')::boolean),
                        'laju_hujan',  (select round(avg((h->>'n')::numeric), 2) from jsonb_array_elements(v_hari) h where h->>'jenis' = g.jenis and (h->>'n')::numeric > 0 and (h->>'hujan')::boolean),
                        'dasar', case when g.n_selesai >= 20 then 'riwayat' else 'standar' end) order by g.jenis), '[]'::jsonb)
                      from (select j->>'jenis' jenis, max(j->>'satuan') satuan, count(*) n, count(*) filter (where not (j->>'aktif')::boolean) n_selesai, sum((j->>'hari_kerja')::int) hk, sum((j->>'hari_hujan')::int) hh,
                                   sum((j#>>'{realisasi,nilai}')::numeric) nyata from jsonb_array_elements(v_job) j where j->>'kategori' = 'lapangan' group by 1) g)); end $function$;
CREATE OR REPLACE FUNCTION public.blok_lokasi()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(to_jsonb(q) order by q.urut, q.sort, q.nama), '[]') from (
    select l.id, l.code as kode, l.name as nama, l.region_id, l.area_code as kaw, coalesce(a.name, 'Lainnya') as kawasan, coalesce(a.sort, 99) as urut, l.sort, l.lat, l.lon, l.titik_sumber as sumber, l.utm_epsg as epsg, l.crs_manual, l.crs_alasan, p.utm_epsg as epsg_proyek, o.full_name as oleh, l.titik_at as at, a.lat as klat, a.lon as klon,
      p.id as proyek, p.planned_area_ha as luas_ha, case when p.boundary is not null then st_asgeojson(st_simplifypreservetopology(p.boundary, .000005), 6)::jsonb end as batas,
      (select count(*) from assignments j where j.location_id = l.id and j.status in ('planned','in_progress','returned','submitted')) as job,
      (select jsonb_build_object('lat', u.la, 'lon', u.lo, 'n', u.n, 'akurasi', u.ak, 'sebar', u.sb) from (select percentile_cont(.5) within group (order by c.lat) la, percentile_cont(.5) within group (order by c.lon) lo, count(*) n, round(avg(c.accuracy_m)) ak, round(((max(c.lat) - min(c.lat)) + (max(c.lon) - min(c.lon)))::numeric * 111000) sb
         from field_checkins c join assignments j on j.id = c.assignment_id where j.location_id = l.id and c.kind <> 'check_out' and c.accuracy_m <= 50 and c.lat is not null and not coalesce((jarak_blok(l.id, c.lat, c.lon)->>'jauh')::boolean, false)) u where u.n > 0 and u.sb < 3000) as usulan
    from ref_location l left join ref_area a on a.code = l.area_code left join projects p on p.id = l.project_id left join profiles o on o.id = l.titik_oleh
    where l.kind <> 'umum' and l.status = 'baku' and l.active and ((select is_section_head()) or (select has_role('data_processor')) and l.id in (select visible_locations()))) q $function$;
do $$ declare d text; n text; begin
  d := pg_get_functiondef('bagian_cek(uuid,text,boolean,text)'::regprocedure); if d ~ 'job_tutup' then n := replace(d, ' else perform job_tutup(p_job); end if;', ' end if;'); if n = d or n ~ 'job_tutup' then raise exception 'bagian_cek berbeda dari yang diperkirakan'; end if; execute n; end if;
  d := pg_get_functiondef('ingatkan_selesai(timestamptz)'::regprocedure); if d ~ 'max\(created_at\) into kirim' then n := replace(d, 'select max(created_at) into kirim from processing_reports where assignment_id = r.jid and created_at > r.mulai', 'select max(submitted_at) into kirim from processing_reports where assignment_id = r.jid and submitted_at > r.mulai'); if n = d then raise exception 'ingatkan_selesai berbeda dari yang diperkirakan'; end if; execute n; end if;
  d := pg_get_functiondef('desain_ajukan(jsonb)'::regprocedure); n := regexp_replace(d, 'kr := kr \|\| (''[^'']*'');', 'kr := array_append(kr, \1);', 'g'); if n <> d then execute n; end if; if n ~ 'kr := kr \|\| ''' then raise exception 'desain_ajukan berbeda dari yang diperkirakan'; end if; end $$;
do $$ begin if exists (select 1 from pg_extension where extname = 'pg_cron') then
  perform cron.unschedule(jobid) from cron.job where jobname = 'lgip_beku'; perform cron.schedule('lgip_beku', '50 18 * * *', 'select public.realisasi_bekukan();'); end if; end $$;
select realisasi_bekukan();
select catat_migrasi(90, '90_v3230.sql', null, 'Kecepatan: riwayat tahap, Prakiraan, lokasi blok; perbaikan bagian_cek, ingatkan_selesai, desain_ajukan');
notify pgrst, 'reload schema';
commit;
