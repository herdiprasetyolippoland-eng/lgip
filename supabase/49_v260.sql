-- =====================================================================
-- LGIP v2.6.0 — PRAKIRAAN (langkah 1 dan 2)
--   1. Realisasi otomatis: titik dan luas dihitung dari berkas ukur yang dikirim PIC dan dari hasil olah
--      Data Processing. Angka ketikan di laporan harian tetap disimpan sebagai pembanding.
--   2. Cuaca dibaca dari laporan harian dan catatan aktivitas (PIC maupun Data Processing).
--   3. Prakiraan selesai tiap job dan Work Order, potensi terlambat beserta sebabnya, dan
--      produktivitas per jenis pekerjaan.
-- Hanya Section Head (dan admin) yang boleh memanggil prakiraan() dan realisasi_job().
-- Semua fungsi di sini HANYA MEMBACA. Tidak ada tabel baru dan tidak ada data yang diubah.
-- Aman dijalankan ulang.
-- =====================================================================

-- hari kerja ke-n setelah d (n = 0: d sendiri bila hari kerja, kalau libur hari kerja berikutnya)
create or replace function tambah_hari_kerja(d date, n int) returns date language plpgsql stable security definer set search_path = public as $$
declare x date := d; k int := greatest(coalesce(n, 0), 0); batas int := 0; begin
  while hari_libur(x) is not null and batas < 60 loop x := x + 1; batas := batas + 1; end loop;
  while k > 0 loop x := x + 1; if hari_libur(x) is null then k := k - 1; end if; end loop; return x; end $$;

-- realisasi dan cuaca per hari untuk satu job (dipakai fungsi lain; tidak bisa dipanggil langsung)
create or replace function realisasi_harian(p uuid) returns table (tgl date, titik_kirim int, titik_ketik int, luas_ketik numeric, cuaca text, hujan boolean, dari_catatan boolean)
language sql stable security definer set search_path = public as $$
  with a as (select assigned_to from assignments where id = p),
  kirim as (select coalesce(f.survey_date, h.survey_date, (f.uploaded_at at time zone 'Asia/Jakarta')::date) tgl, count(sp.id)::int n
              from survey_files f left join data_handovers h on h.id = f.handover_id join survey_points sp on sp.file_id = f.id
             where f.assignment_id = p and f.stage = 'raw' and coalesce(h.status, '') <> 'dikembalikan' group by 1),
  ketik as (select r.report_date tgl, sum(coalesce(r.points_collected, 0))::int n, sum(coalesce(r.area_ha, 0)) ha
              from field_reports r, a where r.assignment_id = p and r.user_id = a.assigned_to group by 1),
  cu as (select x.tgl, max(x.r) r, bool_or(x.kat) kat, bool_or(x.teks) teks from (
           select report_date tgl, case lower(trim(weather)) when 'hujan' then 4 when 'gerimis' then 3 when 'berawan' then 2 when 'cerah' then 1 end r,
                  coalesce(obstacle_category = 'cuaca', false) kat, (coalesce(obstacles, '') || ' ' || coalesce(activities, '')) ~* '(hujan|gerimis|badai|banjir|petir)' teks
             from field_reports where assignment_id = p
           union all
           select tanggal, case lower(trim(cuaca)) when 'hujan' then 4 when 'gerimis' then 3 when 'berawan' then 2 when 'cerah' then 1 end,
                  coalesce(kendala_kategori = 'cuaca', false), (coalesce(kendala, '') || ' ' || coalesce(kegiatan, '')) ~* '(hujan|gerimis|badai|banjir|petir)'
             from aktivitas where assignment_id = p) x group by 1),
  h as (select tgl from kirim union select tgl from ketik union select tgl from cu)
  select h.tgl, coalesce(k.n, 0), coalesce(t.n, 0), coalesce(t.ha, 0),
         case c.r when 4 then 'Hujan' when 3 then 'Gerimis' when 2 then 'Berawan' when 1 then 'Cerah' end,
         coalesce(c.r >= 3, false) or coalesce(c.kat, false) or coalesce(c.teks, false),
         coalesce(c.teks, false) and not (coalesce(c.r >= 3, false) or coalesce(c.kat, false))
    from h left join kirim k using (tgl) left join ketik t using (tgl) left join cu c using (tgl) where h.tgl is not null order by 1 $$;

-- realisasi satu job: terkirim PIC, hasil olah, ketikan laporan harian, dan laporan hasil akhir (tanpa pemeriksaan akses; dipakai fungsi lain).
-- Job yang SUDAH SELESAI memakai angka laporan hasil akhir yang disetujui; job berjalan memakai hasil olah, kiriman PIC, lalu ketikan.
-- Target luas atau titik pada job tidak wajib: tanpa target, perkiraan selesai memakai durasi baku jenis pekerjaannya.
create or replace function realisasi_inti(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare a assignments%rowtype; sat text; k_t int; k_ha numeric; k_b int; o_t int; o_ha numeric; o_b int; o_qa text; t_t int; t_ha numeric; l_t int; l_ha numeric; l_at timestamptz; nilai numeric; sumber text; begin
  select * into a from assignments where id = p; if not found then return null; end if;
  select target_unit into sat from ref_job_type where key = a.job_type;
  -- terkirim PIC: berkas mentah yang tidak dikembalikan
  select count(sp.id), count(distinct f.id), coalesce(st_area(st_convexhull(st_collect(st_makepoint(sp.easting, sp.northing)))) / 10000, 0)
    into k_t, k_b, k_ha from survey_files f left join data_handovers h on h.id = f.handover_id join survey_points sp on sp.file_id = f.id
   where f.assignment_id = p and f.stage = 'raw' and coalesce(h.status, '') <> 'dikembalikan' and sp.easting is not null and sp.northing is not null;
  -- hasil olah: versi terakhir tiap berkas
  with v as (select distinct on (coalesce(f.parent_file_id, f.id)) f.id from survey_files f where f.assignment_id = p and f.stage <> 'raw' order by coalesce(f.parent_file_id, f.id), f.version desc, f.uploaded_at desc)
  select count(sp.id), count(distinct v.id), coalesce(st_area(st_convexhull(st_collect(st_makepoint(sp.easting, sp.northing)))) / 10000, 0)
    into o_t, o_b, o_ha from v join survey_points sp on sp.file_id = v.id where sp.easting is not null and sp.northing is not null;
  select case when bool_or(x.result = 'fail') then 'gagal' when bool_or(x.result = 'conditional') then 'bersyarat' when bool_or(x.result = 'pass') then 'lolos' end into o_qa
    from (select distinct on (q.file_id) q.result from qaqc_runs q join survey_files f on f.id = q.file_id where f.assignment_id = p and f.stage <> 'raw' order by q.file_id, q.run_at desc) x;
  select coalesce(sum(points_collected), 0), coalesce(sum(area_ha), 0) into t_t, t_ha from field_reports where assignment_id = p and user_id = a.assigned_to;
  -- laporan hasil akhir: laporan olah terakhir yang disetujui Section Head
  select points_processed, area_ha, reviewed_at into l_t, l_ha, l_at from processing_reports where assignment_id = p and status = 'approved' order by reviewed_at desc nulls last, submitted_at desc limit 1;
  if a.status = 'approved' and sat = 'ha' and l_ha > 0 then nilai := l_ha; sumber := 'laporan';
  elsif a.status = 'approved' and coalesce(sat, 'titik') <> 'ha' and l_t > 0 then nilai := l_t; sumber := 'laporan';
  elsif sat = 'ha' then
    if o_t >= 3 then nilai := o_ha; sumber := 'olah'; elsif k_t >= 3 then nilai := k_ha; sumber := 'kirim'; else nilai := t_ha; sumber := 'ketik'; end if;
  else
    if o_t > 0 then nilai := o_t; sumber := 'olah'; elsif k_t > 0 then nilai := k_t; sumber := 'kirim'; else nilai := t_t; sumber := 'ketik'; end if;
  end if;
  return jsonb_build_object('satuan', sat, 'nilai', round(coalesce(nilai, 0), 2), 'sumber', sumber,
    'kirim', jsonb_build_object('titik', k_t, 'luas_ha', round(k_ha, 2), 'berkas', k_b),
    'olah',  jsonb_build_object('titik', o_t, 'luas_ha', round(o_ha, 2), 'berkas', o_b, 'qa', o_qa),
    'ketik', jsonb_build_object('titik', t_t, 'luas_ha', round(t_ha, 2)),
    'laporan', jsonb_build_object('titik', l_t, 'luas_ha', l_ha, 'disetujui', l_at)); end $$;

-- realisasi satu job, dengan rincian harian dan cuaca (Portal: rincian job)
create or replace function realisasi_job(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if auth.uid() is null or not is_section_head() then raise exception 'Prakiraan hanya untuk Section Head.'; end if;
  if not can_see_assignment(p) then raise exception 'Job tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  return realisasi_inti(p) || jsonb_build_object('harian', coalesce((select jsonb_agg(to_jsonb(h) order by h.tgl) from realisasi_harian(p) h), '[]'::jsonb)); end $$;

-- prakiraan semua job; hanya untuk Section Head
create or replace function prakiraan() returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r record; x jsonb; hr record; hari date := (now() at time zone 'Asia/Jakarta')::date; v_job jsonb := '[]'; v_hari jsonb := '[]'; aktif boolean; sat text; target numeric; nyata numeric;
  hk int; hh int; hc int; laju numeric; sisa numeric; sh int; dasar text; mulai date; selesai date; cepat date; lambat date; fr numeric; risiko text; sebab text[]; perlu numeric; hs int; n_selesai int := 0; hujan14 int; begin
  if auth.uid() is null or not is_section_head() then raise exception 'Prakiraan hanya untuk Section Head.'; end if;
  for r in select a.*, jt.name jenis, jt.short jsing, jt.default_days, jt.target_unit, rg.code tim, pr.full_name pic, w.code wo_kode, w.title wo_judul, w.due_date wo_tenggat
             from assignments a join ref_job_type jt on jt.key = a.job_type left join projects p on p.id = a.project_id left join regions rg on rg.id = p.region_id
             left join profiles pr on pr.id = a.assigned_to left join work_orders w on w.id = a.work_order_id
            where a.status <> 'cancelled' and a.created_at > now() - interval '18 months' and can_see_assignment(a.id) order by a.due_date nulls last, a.created_at loop
    aktif := r.status <> 'approved'; if not aktif then n_selesai := n_selesai + 1; end if;
    x := realisasi_inti(r.id); sat := r.target_unit; nyata := (x->>'nilai')::numeric;
    target := case sat when 'ha' then r.target_area_ha when 'titik' then r.target_points end;
    select count(*) filter (where h.titik_kirim > 0 or h.titik_ketik > 0 or h.luas_ketik > 0), count(*) filter (where h.hujan), count(*) into hk, hh, hc from realisasi_harian(r.id) h;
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
    if r.category = 'lapangan' then v_hari := v_hari || coalesce((select jsonb_agg(jsonb_build_object('jenis', r.jenis, 'tgl', h.tgl, 'hujan', h.hujan, 'n', case when sat = 'ha' then h.luas_ketik else greatest(h.titik_kirim, h.titik_ketik) end)) from realisasi_harian(r.id) h), '[]'::jsonb); end if;
    v_job := v_job || jsonb_build_object('id', r.id, 'kode', r.job_code, 'judul', coalesce(r.object_name, r.title), 'jenis', r.jenis, 'jenis_kode', r.job_type, 'kategori', r.category, 'tim', r.tim, 'pic', r.pic,
      'status', r.status, 'aktif', aktif, 'ditahan', r.on_hold, 'progres', r.progress_pct, 'wo', r.wo_kode, 'wo_judul', r.wo_judul, 'wo_tenggat', r.wo_tenggat, 'tenggat', r.due_date, 'mulai', r.work_date,
      'satuan', sat, 'target', target, 'realisasi', x, 'hari_kerja', hk, 'hari_hujan', hh, 'laju', laju, 'sisa', sisa, 'sisa_hari', sh, 'dasar', dasar,
      'selesai', selesai, 'cepat', cepat, 'lambat', lambat, 'risiko', risiko, 'telat_hari', case when risiko = 'telat' then greatest(selesai, hari) - r.due_date end, 'sebab', to_jsonb(sebab));
  end loop;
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
                                   sum((j#>>'{realisasi,nilai}')::numeric) nyata from jsonb_array_elements(v_job) j where j->>'kategori' = 'lapangan' group by 1) g)); end $$;

do $$ declare f text; begin
  foreach f in array array['tambah_hari_kerja(date,int)', 'realisasi_harian(uuid)', 'realisasi_inti(uuid)'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['realisasi_job(uuid)', 'prakiraan()'] loop execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop; end $$;
notify pgrst, 'reload schema';
