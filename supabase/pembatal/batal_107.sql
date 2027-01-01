-- Pembatal skrip 107: folder, lahan, bilah unggah bersumber, dan checklist kembali seperti skrip 106. Isi fungsi di bawah ini salinan keadaan skrip 106.
-- Yang sudah dicatat pengguna tidak dihapus: tabel berkas_kawasan dan ceklis_isi hanya dibuang bila masih kosong. Kolom pengirim, cara, dan diterima dibiarkan bila sudah terisi.
-- Portal v3.38.0 memerlukan skrip 107. Kembalikan dulu Portal ke v3.37.0, baru jalankan berkas ini.
begin;
drop function if exists ceklis_atur(jsonb), ceklis_tandai(text, text[], bigint, boolean), keputusan_daftar(), lahan_rinci(uuid), lahan_susun(), folder_pohon(), desain_folder(), kawasan_daftar(jsonb), kawasan_simpan(jsonb), kawasan_tarik(uuid, text), kawasan_proyek(uuid);
CREATE OR REPLACE FUNCTION public.berkas_cari(p jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare un boolean := is_section_head() or has_role('data_processor'); sm boolean := is_section_head() or my_role() in ('head_geodetic', 'executive', 'admin'); t text := lower(trim(coalesce(p->>'q', ''))); lw int := greatest(0, coalesce((p->>'lewati')::int, 0)); ka text[]; begin
  if coalesce(my_role()::text, '') not in ('data_processor', 'team_leader', 'head_geodetic', 'executive', 'admin') then raise exception 'Repository pusat belum dibuka untuk peran Anda.'; end if; ka := regexp_split_to_array(t, '\s+');
  return (with b as materialized (select k.*, coalesce(f.std_name, f.file_name) nama, f.file_name asli, f.format, f.size_bytes, f.bucket, f.storage_path, f.uploaded_at, f.uploaded_by, a.job_code, l.name blok, coalesce(kode_regional(l.id, l.region_id), '') reg from berkas_kenal() k join survey_files f on f.id = k.id left join assignments a on a.id = f.assignment_id left join ref_location l on l.id = k.loc
        where (sm or k.loc in (select visible_locations()) or f.uploaded_by = auth.uid()) and (coalesce((p->>'lama')::boolean, false) or k.terkini)),
     c as materialized (select * from b where (coalesce(p->>'loc', '') = '' or b.loc = (p->>'loc')::uuid) and (coalesce(p->>'reg', '') = '' or b.reg = p->>'reg') and (t = '' or not exists (select 1 from unnest(ka) w where position(w in lower(concat_ws(' ', b.nama, b.asli, b.job_code, b.blok, b.rinci))) = 0))),
     d as materialized (select * from c where (coalesce(p->>'jenis', '') = '' and jenis <> 'LLN' or jenis = p->>'jenis') and (coalesce(p->>'unsur', '') = '' or unsur = p->>'unsur'))
   select jsonb_build_object('unduh', un, 'jumlah', (select count(*) from d), 'jenis', (select jsonb_agg(jsonb_build_object('kode', r.kode, 'nama', r.nama, 'ket', r.ket, 'n', (select count(*) from c where c.jenis = r.kode and (coalesce(p->>'unsur', '') = '' or c.unsur = p->>'unsur'))) order by r.urut) from ref_jenis_data r),
     'unsur', (select coalesce(jsonb_agg(jsonb_build_object('kode', e.kode, 'nama', e.nama, 'n', (select count(*) from c where c.unsur = e.kode and (coalesce(p->>'jenis', '') = '' and c.jenis <> 'LLN' or c.jenis = p->>'jenis'))) order by e.urut), '[]') from ref_design_element e where exists (select 1 from b where b.unsur = e.kode)),
     'blok', (select coalesce(jsonb_agg(distinct jsonb_build_object('id', loc, 'nama', blok)), '[]') from b where loc is not null),
     'baris', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', z.id, 'nama', z.nama, 'asli', nullif(z.asli, z.nama), 'jenis', z.jenis, 'rinci', z.rinci, 'unsur', z.unsur, 'blok', z.blok, 'job', z.job_code, 'versi', z.versi, 'lama', case when not z.terkini then true end, 'format', z.format, 'ukuran', z.size_bytes, 'pada', z.uploaded_at, 'oleh', (select full_name from profiles where profiles.id = z.uploaded_by),
      'terbit', s.tgl_terbit, 'penerbit', s.penerbit, 'status_terbit', s.status_terbit, 'revisi', s.revisi, 'siteplan', s.acuan_siteplan, 'topografi', s.acuan_topografi, 'diukur', g.survey_date, 'alat', g.alat, 'bucket', case when un then z.bucket end, 'path', case when un then z.storage_path end)) order by z.uploaded_at desc, z.nama), '[]') from (select * from d order by uploaded_at desc, nama limit 50 offset lw) z left join lateral (select a.* from design_file q join acuan_sumber a on a.version_id = q.version_id where q.file_id = z.id order by a.tgl_terbit desc limit 1) s on true left join lateral (select f.survey_date, (select string_agg(concat_ws(' ', e.brand, e.model), ', ') from equipment e where e.id = f.equipment_id) alat from survey_files f where f.id = z.id and f.stage = 'raw' and z.jenis in ('UKR', 'STK')) g on true))); end $function$
;
CREATE OR REPLACE FUNCTION public.berkas_kenal()
 RETURNS TABLE(id uuid, jenis text, rinci text, unsur text, loc uuid, versi integer, terkini boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with ds as (select distinct on (q.file_id) q.file_id, q.peran, d.unsur, e.bidang, d.location_id, v.versi, v.status from design_file q join design_version v on v.id = q.version_id join engineering_design d on d.id = v.design_id join ref_design_element e on e.kode = d.unsur where q.file_id is not null order by q.file_id, v.versi desc),
   ly as (select distinct on (source_file_id) source_file_id, category from spatial_layers where source_file_id is not null order by source_file_id, created_at desc),
   ab as (select distinct on (r.file_id) r.file_id, j.location_id, r.revisi, r.status from asbuilt_revisi r join asbuilt_objek j on j.id = r.objek_id where r.file_id is not null order by r.file_id, r.revisi desc),
   vo as (select s.file_id, x.loc, x.p from (select topo_id s, location_id loc, 'EXI' p from volume_oe union select rencana_id, location_id, 'DSN' from volume_oe union select n.surface_id, o.location_id, 'UKR' from volume_opname n join volume_oe o on o.id = n.oe_id) x join surfaces s on s.id = x.s where s.file_id is not null),
   f as (select f.id, f.metadata m, f.format, f.stage::text stage, f.peran, f.assignment_id, a.objek, a.tipe, a.location_id, f.metadata->>'product' pr, case when f.std_name ~ '^\d\d' then substring(f.std_name from '^\d\d(?:\.\d)?') else kode_folder(f.stage::text, f.peran, f.format, f.file_name, f.metadata) end k, substring(f.std_name from '_v(\d+)\.?[^_]*$')::int v,
      case a.objek when 'IRD' then 'INR' when 'MC0' then 'GRD' when 'MCO' then 'GRD' when 'STM' then 'GRD' when 'BWP' then 'UNT' when 'PCG' then 'UNT' when 'SLF' then 'UNT' when 'KLM' then 'UNT' when 'PLT' then 'UNT' when 'SBP' then 'SPL' else (select e.kode from ref_design_element e where e.kode = a.objek) end us from survey_files f left join assignments a on a.id = f.assignment_id)
  select f.id, case when ds.file_id is not null then case ds.bidang when 'masterplan' then 'SPL' else 'DSN' end when ab.file_id is not null then 'ASB' when ly.category in ('masterplan', 'tata_guna', 'rencana') then 'SPL' when ly.category = 'batas' then 'BTS'
      when f.pr in ('qfield_package', 'aspect_raster', 'hillshade_raster', 'slope_raster') then 'LLN' when f.pr like 'volume%' or f.k = '03.2' and f.m->>'jenis' = 'Opname Volume' then 'VOL'
      when f.k = '00.1' then 'BTS' when f.k = '00.2' then case when f.objek = 'SBP' then 'SPL' else 'DSN' end when f.k = '00.3' then 'STK' when f.k = '00.4' then 'EXI' when f.k = '04.1' then 'BAC' when f.k = '04.2' then 'LAP' when f.k = '05' then 'DOK'
      when f.assignment_id is null then coalesce((select min(p) from vo where vo.file_id = f.id), case when f.stage = 'raw' and f.peran = 'ukur' and f.format <> 'ZIP' then 'UKR' else 'LLN' end) when f.tipe = 'SO' and f.k in ('01', '02') then 'STK' when f.objek = 'ASB' and f.k in ('02', '03.2') or f.m->>'jenis' = 'As Built Drawing' then 'ASB' when f.k = '01' then 'UKR' when f.k in ('03.1', '03.2') then 'GBR' else 'OLH' end,
    case when ds.file_id is not null then case ds.peran when 'surface' then 'Surface rencana' when 'pengesahan' then 'Pengesahan' when 'hasil' then case when exists (select 1 from titik_jaringan_berkas tj where tj.file_id = f.id) then 'Titik rencana' else 'Hasil pemeriksaan' end else 'Gambar rencana' end when f.k = '00.3' then 'Titik rencana' when f.k = '00.2' then 'Gambar rencana' when f.tipe = 'SO' and f.k = '01' then 'Titik terpasang' when f.tipe = 'SO' and f.k = '02' then 'Hasil olah titik terpasang' when f.assignment_id is null then case when f.format = 'LANDXML' then 'Surface' end when f.k = '03.1' then 'Gambar lapangan' when f.k = '03.2' then coalesce(nullif(f.m->>'jenis', ''), 'Gambar hasil') end,
    coalesce(ds.unsur, f.us), coalesce(ds.location_id, ab.location_id, f.location_id, (select vo.loc from vo where vo.file_id = f.id limit 1)), coalesce(ds.versi, ab.revisi, f.v), case when ds.file_id is not null then ds.status in ('berlaku', 'diajukan') when ab.file_id is not null then ab.status in ('berlaku', 'draf') else true end
  from f left join ds on ds.file_id = f.id left join ab on ab.file_id = f.id left join ly on ly.source_file_id = f.id $function$
;
CREATE OR REPLACE FUNCTION public.acuan_namai(p_versi uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare n int; begin
  with s as (select q.id, q.file_id, d.location_id, e.bidang, d.unsur, d.bagian, v.versi, f.file_name, to_char(t.tgl_terbit, 'YYMMDD') tg, coalesce(lembar_gambar(q.nama), case q.peran when 'surface' then 'SFC' when 'pengesahan' then 'SAH' when 'hasil' then case when exists (select 1 from titik_jaringan_berkas tj where tj.file_id = q.file_id) then 'TTK' else 'HSL' end else 'LMP' end) lb, lower(substring(f.file_name from '\.[A-Za-z0-9]{1,8}$')) ext
      from design_file q join design_version v on v.id = q.version_id join engineering_design d on d.id = v.design_id join ref_design_element e on e.kode = d.unsur join survey_files f on f.id = q.file_id left join acuan_sumber t on t.version_id = v.id where q.version_id = p_versi and f.assignment_id is null),
    u as (select s.*, row_number() over (partition by lb, ext order by file_name collate "C", id) no from s)
  update survey_files f set std_name = x.nm from (select u.file_id, nama_acuan(u.location_id, case u.bidang when 'masterplan' then '11' else '12' end, case u.bidang when 'masterplan' then 'MPL' else 'ENG' end, u.unsur, u.bagian, concat_ws('-', u.tg, u.lb || case when u.no > 1 then '.' || u.no else '' end), u.versi, u.file_name) nm from u) x where f.id = x.file_id and x.nm is not null and f.std_name is distinct from x.nm;
  get diagnostics n = row_count; return n; end $function$
;
CREATE OR REPLACE FUNCTION public.desain_buka(p jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare i uuid := nullif(p->>'id', '')::uuid; l ref_location%rowtype; u text := p->>'unsur'; b text := trim(coalesce(p->>'bagian', '')); pr uuid; aw text; begin
  if not coalesce(is_section_head(), false) then raise exception 'Membuka desain adalah wewenang Section Head.'; end if;
  if i is not null then update engineering_design set nama = coalesce(nullif(trim(p->>'nama'), ''), nama), divisi = coalesce(nullif(p->>'divisi', ''), divisi), status = coalesce(nullif(p->>'status', ''), status) where id = i; if not found then raise exception 'Desain tidak ditemukan.'; end if; return i; end if;
  select * into l from ref_location where id = nullif(p->>'location_id', '')::uuid; if not found or l.kind = 'umum' then raise exception 'Pilih blok lebih dulu.'; end if; if l.status <> 'baku' then raise exception 'Blok % belum dibakukan. Bakukan dulu di Lokasi blok.', l.name; end if; if not exists (select 1 from ref_design_element where kode = u and aktif) then raise exception 'Pilih unsur desain.'; end if;
  if exists (select 1 from engineering_design where location_id = l.id and unsur = u and lower(bagian) = lower(b)) then raise exception 'Desain ini sudah ada: %. Kirim versi baru di sana.', (select kode from engineering_design where location_id = l.id and unsur = u and lower(bagian) = lower(b)); end if;
  pr := location_project(l.id); perform pg_advisory_xact_lock(hashtext('desain' || l.id)); aw := kode_regional(l.id, l.region_id) || '-' || l.code || '-' || u || '-';
  insert into engineering_design (kode, project_id, location_id, unsur, bagian, nama, divisi, dibuat_oleh) values (aw || lpad((select coalesce(max(substr(kode, length(aw) + 1)::int), 0) + 1 from engineering_design where left(kode, length(aw)) = aw)::text, 2, '0'), pr, l.id, u, b, coalesce(nullif(trim(p->>'nama'), ''), (select nama from ref_design_element where kode = u) || ' ' || l.name || case when b <> '' then ' ' || b else '' end), nullif(p->>'divisi', ''), auth.uid()) returning id into i; return i; end $function$
;
CREATE OR REPLACE FUNCTION public.laporan_bulanan(p_bulan date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a timestamptz := date_trunc('month', p_bulan)::timestamp at time zone 'Asia/Jakarta'; b timestamptz := (date_trunc('month', p_bulan) + interval '1 month')::timestamp at time zone 'Asia/Jakarta'; begin
  if not has_role('team_leader','admin','head_geodetic') then raise exception 'Laporan bulanan untuk Section Head.'; end if;
  return (with j as (select x.*, rg.code as tim, rg.id as rid, coalesce((x.kerja #>> '{publik,at}')::timestamptz, case when x.status = 'approved' then x.updated_at end) as tutup from assignments x join projects p on p.id = x.project_id join regions rg on rg.id = p.region_id where x.job_approval = 'approved' and x.status <> 'cancelled' and rg.code <> 'UJI' and x.created_at < b),
   ak as (select * from j where tutup is null or tutup >= a), sl as (select * from j where tutup >= a and tutup < b),
   q as (select distinct on (r.file_id) r.*, rg.code as tim from qaqc_runs r join projects p on p.id = r.project_id join regions rg on rg.id = p.region_id where r.run_at >= a and r.run_at < b order by r.file_id, r.run_at desc)
   select jsonb_build_object('bulan', to_char(p_bulan, 'YYYY-MM'), 'dibuat', now(),
    'tim', (select coalesce(jsonb_agg(jsonb_build_object('kode', t.code, 'nama', t.name, 'terbit', (select count(*) from j where rid = t.id and created_at >= a), 'selesai', (select count(*) from sl where rid = t.id), 'tepat', (select count(*) from sl where rid = t.id and (tutup at time zone 'Asia/Jakarta')::date <= due_date), 'berjalan', (select count(*) from ak where rid = t.id and (tutup is null or tutup >= b)), 'terlambat', (select count(*) from ak where rid = t.id and (tutup is null or tutup >= b) and due_date < least(b, now())::date),
       'titik', (select coalesce(sum(jt.titik), 0) from job_titik jt join j on j.id = jt.assignment_id where j.rid = t.id and jt.bulan = date_trunc('month', p_bulan)::date), 'titik_lapor', (select coalesce(sum(f.points_collected), 0) from field_reports f join j on j.id = f.assignment_id where j.rid = t.id and f.report_date >= p_bulan and f.report_date < p_bulan + interval '1 month'), 'laporan', (select count(*) from field_reports f join j on j.id = f.assignment_id where j.rid = t.id and f.report_date >= p_bulan and f.report_date < p_bulan + interval '1 month'), 'qa', (select round(avg(score)::numeric, 1) from q where q.tim = t.code), 'qa_n', (select count(*) from q where q.tim = t.code)) order by t.id), '[]') from regions t where t.code <> 'UJI'),
    'klas', (select coalesce(jsonb_agg(to_jsonb(z) order by z.terbit desc, z.nama), '[]') from (select coalesce(opsi_nama('klasifikasi', klas), 'Belum diklasifikasikan') as nama, count(*) filter (where created_at >= a) as terbit, count(*) filter (where tutup >= a and tutup < b) as selesai, count(*) filter (where tutup is null or tutup >= b) as berjalan from ak group by 1) z),
    'selesai', (select coalesce(jsonb_agg(jsonb_build_object('kode', s.job_code, 'judul', s.title, 'pic', pf.full_name, 'tutup', s.tutup, 'tenggat', s.due_date) order by s.tutup), '[]') from (select * from sl order by tutup limit 200) s left join profiles pf on pf.id = s.assigned_to),
    'terlambat', (select coalesce(jsonb_agg(jsonb_build_object('kode', s.job_code, 'judul', s.title, 'pic', pf.full_name, 'tenggat', s.due_date) order by s.due_date), '[]') from (select * from ak where (tutup is null or tutup >= b) and due_date < least(b, now())::date order by due_date limit 60) s left join profiles pf on pf.id = s.assigned_to),
    'qa', (select jsonb_build_object('berkas', count(*), 'lolos', count(*) filter (where result::text = 'pass'), 'syarat', count(*) filter (where result::text = 'conditional'), 'gagal', count(*) filter (where result::text = 'fail'), 'skor', round(avg(score)::numeric, 1), 'titik', coalesce(sum(total_points), 0)) from q),
    'volume', (select coalesce(jsonb_agg(jsonb_build_object('nama', c.name, 'kode', s.job_code, 'galian', c.cut_m3, 'timbunan', c.fill_m3) order by c.created_at), '[]') from surface_comparisons c left join assignments s on s.id = c.assignment_id join projects p on p.id = c.project_id join regions rg on rg.id = p.region_id where c.created_at >= a and c.created_at < b and rg.code <> 'UJI'),
    'ba', (select count(*) from ba_terbit where at >= a and at < b and ditarik_at is null), 'isu', (select jsonb_build_object('masuk', count(*), 'terbuka', count(*) filter (where tanggapan is null)) from job_isu where at >= a and at < b),
    'alat', (select coalesce(jsonb_agg(jsonb_build_object('tim', tim, 'total', n, 'siap', s, 'lewat', l) order by tim), '[]') from (select tim, count(*) n, count(*) filter (where bisa_dipilih) s, count(*) filter (where wajib_kalibrasi and (berlaku_sd is null or berlaku_sd < least(b, now())::date)) l from v_equipment_register where tim <> 'UJI' group by tim) e),
    'kalibrasi', (select coalesce(jsonb_agg(jsonb_build_object('kode', id_instrumen, 'nama', concat_ws(' ', merk, tipe), 'sd', berlaku_sd) order by berlaku_sd nulls first), '[]') from v_equipment_register where tim <> 'UJI' and wajib_kalibrasi and (berlaku_sd is null or berlaku_sd < (b + interval '1 month')::date)))); end $function$
;
CREATE OR REPLACE FUNCTION public.sumber_simpan(p_versi uuid, p jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare t date := nullif(p->>'tgl_terbit', '')::date; kr text[]; h date := (now() at time zone 'Asia/Jakarta')::date; begin
  kr := array_remove(array[case when nullif(trim(p->>'penerbit'), '') is null then 'penerbit gambar' end, case when t is null then 'tanggal terbit' end, case when coalesce(p->>'status_terbit', '') not in ('konsep', 'tender', 'konstruksi', 'as_built', 'lainnya') then 'status terbit' end], null); if cardinality(kr) > 0 then raise exception 'Sumber gambar belum lengkap: %.', array_to_string(kr, ', '); end if;
  if t > h then raise exception 'Tanggal terbit gambar belum terjadi.'; end if; if nullif(p->>'acuan_siteplan', '')::date > h or nullif(p->>'acuan_topografi', '')::date > h then raise exception 'Tanggal siteplan atau topografi yang dipakai belum terjadi.'; end if;
  insert into acuan_sumber as a (version_id, penerbit, tgl_terbit, status_terbit, revisi, paket, acuan_siteplan, acuan_topografi, catatan, dicatat_oleh) values (p_versi, left(trim(p->>'penerbit'), 120), t, p->>'status_terbit', left(nullif(trim(p->>'revisi'), ''), 12), left(nullif(trim(p->>'paket'), ''), 200), nullif(p->>'acuan_siteplan', '')::date, nullif(p->>'acuan_topografi', '')::date, left(nullif(trim(p->>'catatan'), ''), 500), auth.uid())
    on conflict (version_id) do update set penerbit = excluded.penerbit, tgl_terbit = excluded.tgl_terbit, status_terbit = excluded.status_terbit, revisi = excluded.revisi, paket = excluded.paket, acuan_siteplan = excluded.acuan_siteplan, acuan_topografi = excluded.acuan_topografi, catatan = excluded.catatan, dicatat_oleh = excluded.dicatat_oleh, dicatat_pada = now();
  perform acuan_namai(p_versi); end $function$
;
drop function if exists folder_kenal(), folder_nama_kerja(text), kawasan_boleh(uuid);
do $$ begin
  if to_regclass('berkas_kawasan') is not null and not exists (select 1 from berkas_kawasan) then drop table berkas_kawasan; end if;
  if to_regclass('ceklis_isi') is not null and not exists (select 1 from ceklis_isi) then drop table ceklis_isi; drop table ref_ceklis; end if;
  if not exists (select 1 from acuan_sumber where pengirim is not null or cara is not null or diterima is not null) then alter table acuan_sumber drop column if exists pengirim, drop column if exists cara, drop column if exists diterima; end if; end $$;
delete from skema_migrasi where nomor = 107;
notify pgrst, 'reload schema';
commit;
