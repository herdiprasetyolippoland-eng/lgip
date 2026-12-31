-- =====================================================================
-- LGIP v3.13.0 — paket 3.2: dataset pengukuran dan versi produk. Disetujui Section Head 31 Desember 2026:
--   satu dataset = satu job lapangan (kiriman perbaikan menjadi revisinya); produk berlaku saat dipublikasikan; versi lama disimpan dan ditandai diganti.
-- Tabel yang ada tidak diubah. Penyusunan berjalan di samping pekerjaan: bila gagal, pekerjaan tetap tersimpan. Aman dijalankan ulang.
-- =====================================================================
begin;
create table if not exists ref_produk (kode text primary key, nama text not null, urut int not null default 50, uraian text);
insert into ref_produk (kode, nama, urut, uraian) values ('surface', 'Surface', 10, 'Model permukaan di LGIP; dibedakan menurut jenisnya (EG, FG, DSM)'), ('data', 'Data titik', 20, 'Titik hasil olah yang lolos QA/QC'), ('peta', 'Peta dan gambar', 30, 'Gambar hasil; dibedakan menurut jenis gambarnya'),
  ('kontur', 'Kontur', 40, 'Peta kontur'), ('dtm', 'DTM', 45, 'Berkas model permukaan, misalnya LandXML'), ('volume', 'Volume', 50, 'Galian dan timbunan dari dua surface atau berkas opname'), ('lainnya', 'Hasil lain', 90, 'Luaran khusus, misalnya selisih luas atau data landbank')
  on conflict (kode) do update set nama = excluded.nama, urut = excluded.urut, uraian = excluded.uraian;

create table if not exists dataset_ukur (id uuid primary key default gen_random_uuid(), kode text not null unique, assignment_id uuid not null unique references assignments(id) on delete cascade, project_id uuid not null references projects(id) on delete cascade, location_id uuid references ref_location(id) on delete set null,
  revisi int not null default 1 check (revisi >= 1), status text not null check (status in ('masuk', 'diperiksa', 'resmi', 'batal')), tanggal_awal date, tanggal_akhir date, epsg int references ref_crs(epsg), datum_tinggi text references ref_datum_tinggi(kode), epoch numeric, titik int not null default 0,
  qa_skor numeric, qa_hasil text, dibuat_pada timestamptz not null default now(), diperbarui_pada timestamptz not null default now());
create table if not exists dataset_berkas (dataset_id uuid not null references dataset_ukur(id) on delete cascade, file_id uuid not null references survey_files(id) on delete cascade, peran text not null check (peran in ('mentah', 'olahan')), revisi int not null default 1, primary key (dataset_id, file_id));
create table if not exists produk_versi (id uuid primary key default gen_random_uuid(), project_id uuid not null references projects(id) on delete cascade, location_id uuid references ref_location(id) on delete set null, jenis text not null references ref_produk(kode), rinci text not null default '', objek text not null default '', bagian text not null default '',
  versi int not null check (versi >= 1), status text not null check (status in ('berlaku', 'diganti', 'ditarik')), assignment_id uuid not null references assignments(id) on delete cascade, dataset_id uuid references dataset_ukur(id) on delete set null,
  berlaku_pada timestamptz not null default now(), diganti_pada timestamptz, diganti_oleh uuid references produk_versi(id) on delete set null, ditarik_oleh uuid references profiles(id) on delete set null, ditarik_alasan text, oleh uuid references profiles(id) on delete set null);
create table if not exists produk_isi (id uuid primary key default gen_random_uuid(), produk_id uuid not null references produk_versi(id) on delete cascade, file_id uuid references survey_files(id) on delete set null, surface_id uuid references surfaces(id) on delete set null, banding_id uuid references surface_comparisons(id) on delete set null, nama text not null, sidik text,
  check (num_nonnulls(file_id, surface_id, banding_id) <= 1));
create unique index if not exists produk_satu_berlaku on produk_versi (coalesce(location_id, project_id), jenis, rinci, objek, bagian) where status = 'berlaku';
create unique index if not exists produk_nomor_versi on produk_versi (coalesce(location_id, project_id), jenis, rinci, objek, bagian, versi);
create unique index if not exists produk_satu_per_job on produk_versi (assignment_id, jenis, rinci);
create index if not exists dataset_ukur_p on dataset_ukur (project_id); create index if not exists dataset_ukur_l on dataset_ukur (location_id); create index if not exists dataset_ukur_e on dataset_ukur (epsg); create index if not exists dataset_ukur_d on dataset_ukur (datum_tinggi); create index if not exists dataset_berkas_f on dataset_berkas (file_id);
create index if not exists produk_versi_p on produk_versi (project_id); create index if not exists produk_versi_l on produk_versi (location_id); create index if not exists produk_versi_j on produk_versi (jenis); create index if not exists produk_versi_d on produk_versi (dataset_id); create index if not exists produk_versi_g on produk_versi (diganti_oleh);
create index if not exists produk_versi_t on produk_versi (ditarik_oleh); create index if not exists produk_versi_o on produk_versi (oleh);
create index if not exists produk_isi_p on produk_isi (produk_id); create index if not exists produk_isi_f on produk_isi (file_id); create index if not exists produk_isi_s on produk_isi (surface_id); create index if not exists produk_isi_b on produk_isi (banding_id);
comment on table ref_produk is 'Jenis produk survey yang diberi versi (v3.13.0)';
comment on table dataset_ukur is 'Satu dataset per job lapangan: asal data, sistem koordinat, datum, jumlah titik, dan nilai QA/QC; diisi sistem (v3.13.0)';
comment on column dataset_ukur.revisi is 'Jumlah kiriman lapangan yang diterima; kiriman perbaikan menaikkan revisi';
comment on column dataset_ukur.status is 'masuk: diterima; diperiksa: data disetujui Data Processing; resmi: job dipublikasikan; batal: job dibatalkan';
comment on table dataset_berkas is 'Berkas mentah dan olahan yang membentuk dataset, berikut revisi kirimannya';
comment on table produk_versi is 'Versi produk per blok, jenis, rincian, object, dan bagian. Hanya satu yang berlaku; yang lama ditandai diganti (v3.13.0)';
comment on column produk_versi.rinci is 'Pembeda di dalam jenis: EG, FG, DSM untuk surface; jenis gambar untuk peta';
comment on table produk_isi is 'Isi satu versi produk: berkas, surface, atau perbandingan volume; nama dan sidik tetap ada bila berkasnya kelak dihapus menurut retensi';

-- ---------- dataset ----------
create or replace function dataset_susun(p uuid) returns uuid language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; d dataset_ukur%rowtype; n int; s text; begin
  select * into a from assignments where id = p; if not found or a.category <> 'lapangan' then return null; end if; perform pg_advisory_xact_lock(hashtext('dataset' || p));
  select count(*) into n from data_handovers h where h.assignment_id = p and h.status = 'diterima' and exists (select 1 from survey_files f where f.handover_id = h.id and f.peran = 'ukur' and exists (select 1 from survey_points t where t.file_id = f.id));
  select * into d from dataset_ukur where assignment_id = p; if n = 0 and d.id is null then return null; end if;
  s := case when a.status = 'cancelled' then 'batal' when a.status = 'approved' then 'resmi' when a.kerja #>> '{setuju,at}' is not null then 'diperiksa' else 'masuk' end;
  if d.id is null then insert into dataset_ukur (kode, assignment_id, project_id, location_id, status) values ('DS-' || coalesce(a.job_code, left(p::text, 8)), p, a.project_id, a.location_id, s) on conflict (assignment_id) do nothing; select * into d from dataset_ukur where assignment_id = p; end if;
  delete from dataset_berkas b using survey_files f left join data_handovers h on h.id = f.handover_id where b.dataset_id = d.id and f.id = b.file_id and h.status = 'dikembalikan';
  insert into dataset_berkas (dataset_id, file_id, peran, revisi) select d.id, f.id, 'mentah', dense_rank() over (order by h.received_at, h.sent_at, h.id) from survey_files f join data_handovers h on h.id = f.handover_id and h.status = 'diterima' where f.assignment_id = p and f.stage = 'raw' and f.peran = 'ukur' and exists (select 1 from survey_points t where t.file_id = f.id)
    on conflict (dataset_id, file_id) do update set revisi = excluded.revisi where dataset_berkas.revisi <> excluded.revisi;
  insert into dataset_berkas (dataset_id, file_id, peran, revisi) select d.id, f.id, 'olahan', coalesce((select b.revisi from dataset_berkas b where b.dataset_id = d.id and b.file_id = f.parent_file_id), 1) from job_point_files(p) f on conflict (dataset_id, file_id) do nothing;
  delete from dataset_berkas b where b.dataset_id = d.id and b.peran = 'olahan' and b.file_id not in (select id from job_point_files(p));
  update dataset_ukur x set kode = 'DS-' || coalesce(a.job_code, left(p::text, 8)), project_id = a.project_id, location_id = a.location_id, revisi = greatest(n, 1), status = s, diperbarui_pada = now(), titik = q.titik, tanggal_awal = q.t0, tanggal_akhir = q.t1, epsg = q.e, datum_tinggi = q.dt, epoch = q.ep, qa_skor = q.sk, qa_hasil = q.hs
    from (select coalesce(sum((select count(*) from survey_points t where t.file_id = f.id)) filter (where b.peran = 'olahan'), sum((select count(*) from survey_points t where t.file_id = f.id)) filter (where b.peran = 'mentah'), 0)::int titik, min(coalesce(f.survey_date, h.survey_date)) filter (where b.peran = 'mentah') t0, max(coalesce(f.survey_date, h.survey_date)) filter (where b.peran = 'mentah') t1,
        case when count(distinct f.epsg) = 1 then min(f.epsg) end e, case when count(distinct f.datum_tinggi) = 1 then min(f.datum_tinggi) end dt, case when count(distinct f.epoch) = 1 then min(f.epoch) end ep, min(r.score) sk, case min(case r.result::text when 'fail' then 0 when 'conditional' then 1 else 2 end) when 0 then 'fail' when 1 then 'conditional' when 2 then 'pass' end hs
      from dataset_berkas b join survey_files f on f.id = b.file_id left join data_handovers h on h.id = f.handover_id left join lateral (select score, result from qaqc_runs z where z.file_id = f.id and b.peran = 'olahan' order by run_at desc, id limit 1) r on true where b.dataset_id = d.id) q where x.id = d.id;
  return d.id; end $$;
-- ---------- produk ----------
create or replace function produk_susun(p uuid) returns int language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; ds uuid; r record; v produk_versi%rowtype; l produk_versi%rowtype; k uuid; n int := 0; rp uuid[]; lm uuid[] := '{}'; ob text; bg text; t timestamptz; begin
  select * into a from assignments where id = p; if not found or a.status <> 'approved' then return 0; end if; k := coalesce(a.location_id, a.project_id); perform pg_advisory_xact_lock(hashtext('produk' || k)); if exists (select 1 from produk_versi where assignment_id = p) then return 0; end if;
  ds := dataset_susun(p); ob := coalesce(a.objek, ''); bg := lower(trim(coalesce(case when a.objek is null then a.object_name else a.bagian end, ''))); t := coalesce((a.kerja #>> '{publik,at}')::timestamptz, now());
  select file_ids into rp from processing_reports where assignment_id = p and status = 'approved' order by reviewed_at desc nulls last limit 1;
  for r in with sf as (select distinct on (s.kind) s.* from surfaces s where s.assignment_id = p order by s.kind, coalesce(s.file_id = any(rp), false) desc, s.created_at desc),
      vb as (select distinct on (c.assignment_id) c.* from surface_comparisons c where c.assignment_id = p order by c.assignment_id, c.created_at desc),
      isi as (select 'surface' j, sf.kind rc, null::uuid f, sf.id s, null::uuid b, sf.name nm, (select sha256 from survey_files where id = sf.file_id) sd from sf
        union all select 'volume', '', null, null, vb.id, vb.name, null from vb
        union all select case when f.metadata->>'luaran' in ('peta', 'kontur', 'data', 'dtm', 'volume') then f.metadata->>'luaran' when f.metadata ? 'luaran' then 'lainnya' when f.metadata->>'jenis' = 'Topography' then 'kontur' when f.metadata->>'jenis' = 'Opname Volume' then 'volume' when f.format = 'LANDXML' then 'dtm' when kategori_berkas(f.stage::text, f.peran, f.format, f.file_name, f.metadata) = 'gambar' then 'peta' else 'data' end,
          case when f.metadata->>'luaran' not in ('peta', 'kontur', 'data', 'dtm', 'volume') then f.metadata->>'luaran' when coalesce(f.metadata->>'jenis', '') in ('Topography', 'Opname Volume') then '' when kategori_berkas(f.stage::text, f.peran, f.format, f.file_name, f.metadata) = 'gambar' then coalesce(f.metadata->>'jenis', '') else '' end, f.id, null, null, coalesce(f.std_name, f.file_name), f.sha256
          from hasil_final(p) f where not (f.metadata ? 'product') and not exists (select 1 from surfaces x where x.file_id = f.id))
    select j, coalesce(rc, '') rc, array_agg(f) f, array_agg(s) s, array_agg(b) b, array_agg(nm) nm, array_agg(sd) sd from isi group by 1, 2 order by 1, 2 loop
    select * into l from produk_versi where coalesce(location_id, project_id) = k and jenis = r.j and rinci = r.rc and objek = ob and bagian = bg and status = 'berlaku' for update;
    if l.id is not null then update produk_versi set status = 'diganti', diganti_pada = t where id = l.id; end if;
    insert into produk_versi (project_id, location_id, jenis, rinci, objek, bagian, versi, status, assignment_id, dataset_id, berlaku_pada, oleh) values (a.project_id, a.location_id, r.j, r.rc, ob, bg, (select coalesce(max(versi), 0) + 1 from produk_versi where coalesce(location_id, project_id) = k and jenis = r.j and rinci = r.rc and objek = ob and bagian = bg), 'berlaku', p, ds, t, coalesce((a.kerja #>> '{publik,oleh_id}')::uuid, auth.uid())) returning * into v;
    insert into produk_isi (produk_id, file_id, surface_id, banding_id, nama, sidik) select v.id, f, s, b, nm, sd from unnest(r.f, r.s, r.b, r.nm, r.sd) q(f, s, b, nm, sd); n := n + 1;
    if l.id is not null then update produk_versi set diganti_oleh = v.id where id = l.id; lm := lm || l.id; end if; end loop; perform produk_kabari(lm); return n; end $$;

-- job berjalan yang memakai versi lama diberi tahu
create or replace function produk_kabari(p uuid[]) returns int language plpgsql security definer set search_path = public as $$ declare r record; n int := 0; begin
  for r in select z.id, z.job_code, z.assigned_to, string_agg(distinct i.nama_asli, ', ') nm from produk_isi x join survey_files f on f.id = x.file_id join job_input i on i.path = f.storage_path and i.aktif join assignments z on z.id = i.assignment_id and z.status not in ('approved', 'cancelled') where x.produk_id = any(p) group by 1, 2, 3 loop
    perform notify_users(dp_wilayah(r.id) || r.assigned_to, 'data_kerja', 'Data existing tidak berlaku lagi ' || r.job_code, left(r.nm, 300) || ': versi ini tidak berlaku lagi. Periksa Data kerja job ini.', r.id); n := n + 1; end loop; return n; end $$;

-- versi yang ternyata salah ditarik; versi sebelumnya berlaku lagi
create or replace function produk_tarik(p uuid, p_alasan text) returns jsonb language plpgsql security definer set search_path = public as $$ declare v produk_versi%rowtype; l produk_versi%rowtype; begin
  if auth.uid() is null or not is_section_head() then raise exception 'Menarik versi produk: hanya Section Head.'; end if; if length(trim(coalesce(p_alasan, ''))) < 5 then raise exception 'Alasan wajib diisi (minimal 5 huruf).'; end if;
  select * into v from produk_versi where id = p; if not found then raise exception 'Versi produk tidak ditemukan.'; end if; perform pg_advisory_xact_lock(hashtext('produk' || coalesce(v.location_id, v.project_id))); select * into v from produk_versi where id = p for update;
  if v.status <> 'berlaku' then raise exception 'Hanya versi yang berlaku yang bisa ditarik.'; end if;
  update produk_versi set status = 'ditarik', ditarik_oleh = auth.uid(), ditarik_alasan = left(trim(p_alasan), 400), diganti_pada = now() where id = p;
  select * into l from produk_versi where coalesce(location_id, project_id) = coalesce(v.location_id, v.project_id) and jenis = v.jenis and rinci = v.rinci and objek = v.objek and bagian = v.bagian and status = 'diganti' order by versi desc limit 1 for update;
  if l.id is not null then update produk_versi set status = 'berlaku', diganti_pada = null, diganti_oleh = null where id = l.id; end if; perform produk_kabari(array[p]);
  return jsonb_build_object('ditarik', v.versi, 'berlaku', l.versi); end $$;

-- keterangan versi satu berkas atau surface; kosong bila bukan produk yang diterbitkan
create or replace function produk_status(p_file uuid, p_surface uuid default null) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', v.id, 'versi', v.versi, 'status', v.status, 'pengganti', g.versi) from produk_isi i join produk_versi v on v.id = i.produk_id left join produk_versi g on g.id = v.diganti_oleh
    where (p_file is not null and i.file_id = p_file or p_surface is not null and i.surface_id = p_surface) and v.project_id in (select visible_projects()) order by v.status = 'berlaku' desc, v.versi desc limit 1 $$;

-- asal satu produk, dataset, atau surface dalam satu panggilan
create or replace function asal_usul(p uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$ declare v produk_versi%rowtype; j uuid; d dataset_ukur%rowtype; a assignments%rowtype; begin
  select * into v from produk_versi where id = p; if not found then select x.* into v from produk_isi i join produk_versi x on x.id = i.produk_id where p in (i.surface_id, i.file_id, i.banding_id) order by x.versi desc limit 1; end if;
  j := coalesce(v.assignment_id, (select assignment_id from dataset_ukur where id = p or assignment_id = p), (select assignment_id from surfaces where id = p), (select assignment_id from survey_files where id = p)); select * into a from assignments where id = j; if not found or not can_see_assignment(j) then raise exception 'Asal data tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  select * into d from dataset_ukur where assignment_id = j;
  return jsonb_build_object('produk', case when v.id is not null then jsonb_build_object('id', v.id, 'jenis', (select nama from ref_produk where kode = v.jenis), 'rinci', v.rinci, 'versi', v.versi, 'status', v.status, 'sejak', v.berlaku_pada, 'sampai', v.diganti_pada, 'alasan', v.ditarik_alasan, 'oleh', (select full_name from profiles where id = v.oleh),
      'isi', (select jsonb_agg(jsonb_build_object('nama', i.nama, 'sidik', i.sidik, 'ada', num_nonnulls(i.file_id, i.surface_id, i.banding_id) = 1, 'file_id', i.file_id, 'surface_id', i.surface_id, 'bucket', f.bucket, 'path', f.storage_path, 'surface', case when s.id is not null then jsonb_build_object('kind', s.kind, 'luas_m2', s.area_2d_m2, 'segitiga', s.n_triangles, 'dari', (select jsonb_agg(coalesce(q.std_name, q.file_name)) from survey_files q where q.id = any(s.source_file_ids)), 'metode', s.method) end,
        'banding', case when b.id is not null then jsonb_build_object('galian_m3', b.cut_m3, 'timbunan_m3', b.fill_m3, 'dasar', (select name from surfaces where id = b.base_surface_id), 'dibanding', (select name from surfaces where id = b.compare_surface_id), 'elevasi', b.design_elevation) end) order by i.nama) from produk_isi i left join survey_files f on f.id = i.file_id left join surfaces s on s.id = i.surface_id left join surface_comparisons b on b.id = i.banding_id where i.produk_id = v.id),
      'riwayat', (select jsonb_agg(jsonb_build_object('id', x.id, 'versi', x.versi, 'status', x.status, 'sejak', x.berlaku_pada, 'job', (select job_code from assignments where id = x.assignment_id)) order by x.versi desc) from produk_versi x where coalesce(x.location_id, x.project_id) = coalesce(v.location_id, v.project_id) and x.jenis = v.jenis and x.rinci = v.rinci and x.objek = v.objek and x.bagian = v.bagian),
      'dipakai', (select jsonb_agg(distinct z.job_code) from produk_isi i join survey_files f on f.id = i.file_id join job_input t on t.path = f.storage_path and t.aktif join assignments z on z.id = t.assignment_id where i.produk_id = v.id and can_see_assignment(z.id))) end,
    'produk_job', (select jsonb_agg(jsonb_build_object('id', x.id, 'jenis', y.nama, 'rinci', x.rinci, 'versi', x.versi, 'status', x.status) order by y.urut, x.rinci) from produk_versi x join ref_produk y on y.kode = x.jenis where x.assignment_id = a.id),
    'dataset', case when d.id is not null then jsonb_build_object('id', d.id, 'kode', d.kode, 'revisi', d.revisi, 'status', d.status, 'awal', d.tanggal_awal, 'akhir', d.tanggal_akhir, 'epsg', d.epsg, 'crs', (select nama from ref_crs where epsg = d.epsg), 'datum', (select nama from ref_datum_tinggi where kode = d.datum_tinggi), 'epoch', d.epoch, 'titik', d.titik, 'skor', d.qa_skor, 'hasil', d.qa_hasil,
      'berkas', (select jsonb_agg(jsonb_build_object('nama', coalesce(f.std_name, f.file_name), 'peran', b.peran, 'revisi', b.revisi, 'titik', (select count(*) from survey_points t where t.file_id = f.id), 'sidik', f.sha256, 'bucket', f.bucket, 'path', f.storage_path, 'oleh', (select full_name from profiles where id = f.uploaded_by), 'at', f.uploaded_at) order by b.peran, b.revisi, f.uploaded_at) from dataset_berkas b join survey_files f on f.id = b.file_id where b.dataset_id = d.id),
      'alat', (select jsonb_agg(jsonb_build_object('kode', e.code, 'nama', e.brand_model, 'kalibrasi', equipment_cal_status(e.id)) order by e.code) from equipment e where e.id in (select unnest(coalesce(nullif(f.equipment_ids, '{}'), array[f.equipment_id])) from dataset_berkas b join survey_files f on f.id = b.file_id where b.dataset_id = d.id and b.peran = 'mentah' union select x::uuid from jsonb_array_elements_text(coalesce(a.kerja->'alat', '[]')) x))) end,
    'job', jsonb_build_object('id', a.id, 'kode', a.job_code, 'judul', a.title, 'pic', (select full_name from profiles where id = a.assigned_to), 'status', a.status, 'setuju', a.kerja #>> '{setuju,oleh}', 'tinjau', (select full_name from profiles where id = (select reviewed_by from processing_reports where assignment_id = a.id and status = 'approved' order by reviewed_at desc nulls last limit 1)),
      'wo', (select jsonb_build_object('kode', code, 'judul', title, 'peminta', requesting_division) from work_orders where id = a.work_order_id), 'blok', (select name from ref_location where id = a.location_id))); end $$;

-- ---------- pemicu: tidak pernah menggagalkan pekerjaan ----------
create or replace function trg_dataset() returns trigger language plpgsql security definer set search_path = public as $$ declare j uuid; begin
  j := case tg_table_name when 'assignments' then (to_jsonb(new)->>'id')::uuid when 'qaqc_runs' then (select assignment_id from survey_files where id = (to_jsonb(new)->>'file_id')::uuid) else (to_jsonb(new)->>'assignment_id')::uuid end; if j is null then return null; end if;
  perform dataset_susun(j); if tg_table_name = 'assignments' and to_jsonb(new)->>'status' = 'approved' then perform produk_susun(j); end if; return null;
exception when others then raise warning 'Dataset job % tidak tersusun: %', j, sqlerrm; return null; end $$;
drop trigger if exists trg_zzzzzz_dataset on assignments; create trigger trg_zzzzzz_dataset after update of status, kerja, location_id on assignments for each row when (old.status is distinct from new.status or old.kerja->'setuju' is distinct from new.kerja->'setuju' or old.location_id is distinct from new.location_id) execute function trg_dataset();
drop trigger if exists trg_zzzzzz_dataset on data_handovers; create trigger trg_zzzzzz_dataset after update of status on data_handovers for each row when (old.status is distinct from new.status) execute function trg_dataset();
drop trigger if exists trg_zzzzzz_dataset on qaqc_runs; create trigger trg_zzzzzz_dataset after insert on qaqc_runs for each row execute function trg_dataset();

-- berkas yang menjadi produk berlaku tidak bisa terhapus selama jobnya ada
create or replace function produk_jaga() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if current_setting('lgip.bypass_guard', true) is distinct from 'on' and exists (select 1 from produk_isi i join produk_versi v on v.id = i.produk_id and v.status = 'berlaku' where i.file_id = old.id) then raise exception 'Berkas % adalah produk yang berlaku, jadi tidak bisa dihapus.', coalesce(old.std_name, old.file_name); end if; return old; end $$;
drop trigger if exists trg_produk_jaga on survey_files; create trigger trg_produk_jaga before delete on survey_files for each row execute function produk_jaga();

-- ---------- data existing job berikutnya diambil dari produk yang berlaku ----------
do $$ declare d text; b text; begin
  d := pg_get_functiondef('siapkan_input'::regproc);
  if d !~ 'produk_versi' then
    b := regexp_replace(d, 'z\s*:=\s*coalesce\(a\.lanjutan_dari,', $r$if a.lanjutan_dari is null and exists (select 1 from produk_versi v join produk_isi i on i.produk_id = v.id where v.location_id = a.location_id and v.status = 'berlaku' and i.file_id is not null) then
for f in select s.* from survey_files s join (select i.file_id, min(case when v.objek = coalesce(a.objek, '') then 0 else 1 end) u, max(v.berlaku_pada) b from produk_versi v join produk_isi i on i.produk_id = v.id where v.location_id = a.location_id and v.status = 'berlaku' and i.file_id is not null group by 1) q on q.file_id = s.id order by q.u, q.b desc, s.uploaded_at desc limit 6 loop perform pasang_input(a, f, 'existing', 'otomatis'); end loop;
else z := coalesce(a.lanjutan_dari,$r$);
    if b = d then raise exception 'siapkan_input berbeda dari yang diharapkan.'; end if; d := b;
    b := regexp_replace(d, 'end loop;\s*end if;\s*k\s*:=\s*input_kurang\(a\.id\);', 'end loop; end if; end if;' || chr(10) || 'k := input_kurang(a.id);'); if b = d then raise exception 'siapkan_input berbeda dari yang diharapkan (akhir).'; end if; execute b; end if;
  d := pg_get_functiondef('cari_input'::regproc);
  if d !~ 'produk_status' then b := replace(d, 'as bertitik from', 'as bertitik, produk_status(f.id) as produk from'); if b = d then raise exception 'cari_input berbeda dari yang diharapkan.'; end if; execute b; end if;
  d := pg_get_functiondef('daftar_input'::regproc);
  if d !~ 'produk_status' then b := replace(d, '''catatan'', i.catatan,', '''catatan'', i.catatan, ''produk'', (select produk_status(s.id) from survey_files s where s.storage_path = i.path and s.assignment_id = i.asal_job limit 1),'); if b = d then raise exception 'daftar_input berbeda dari yang diharapkan.'; end if; execute b; end if;
end $$;

-- ---------- akses: dibaca menurut wilayah, ditulis hanya oleh sistem ----------
do $$ declare t text; begin foreach t in array array['ref_produk', 'dataset_ukur', 'dataset_berkas', 'produk_versi', 'produk_isi'] loop execute format('alter table %I enable row level security', t); execute format('revoke all on %I from anon, authenticated', t); execute format('grant select on %I to authenticated', t);
  execute format('drop policy if exists akun_aktif on %I', t); execute format('create policy akun_aktif on %I as restrictive for all using ((select my_role()) is not null) with check ((select my_role()) is not null)', t); execute format('drop policy if exists baca on %I', t); end loop; end $$;
create policy baca on ref_produk for select using (true);
create policy baca on dataset_ukur for select using (project_id in (select visible_projects()) and assignment_id in (select visible_jobs()));
create policy baca on dataset_berkas for select using (dataset_id in (select id from dataset_ukur));
create policy baca on produk_versi for select using (project_id in (select visible_projects()) and (not (select is_field_role()) or assignment_id in (select visible_jobs())));
create policy baca on produk_isi for select using (produk_id in (select id from produk_versi));
create or replace view v_produk with (security_invoker = on) as select v.*, r.nama as jenis_nama, r.urut, l.name as blok, l.id_lokasi, g.name as wilayah, a.job_code, a.title, opsi_nama('object', nullif(v.objek, '')) as objek_nama, d.kode as dataset, d.titik, d.tanggal_akhir, d.qa_skor, x.versi as diganti_versi,
  (select count(*) from produk_isi i where i.produk_id = v.id) as isi, (select string_agg(i.nama, ', ' order by i.nama) from produk_isi i where i.produk_id = v.id) as nama from produk_versi v join ref_produk r on r.kode = v.jenis join assignments a on a.id = v.assignment_id join projects p on p.id = v.project_id left join regions g on g.id = p.region_id left join ref_location l on l.id = v.location_id left join dataset_ukur d on d.id = v.dataset_id left join produk_versi x on x.id = v.diganti_oleh;
revoke all on v_produk from public, anon, authenticated; grant select on v_produk to authenticated, service_role; grant all on ref_produk, dataset_ukur, dataset_berkas, produk_versi, produk_isi to service_role;
comment on view v_produk is 'Daftar versi produk berikut nama blok, object, dataset asal, dan jobnya';
revoke all on function dataset_susun(uuid), produk_susun(uuid), produk_kabari(uuid[]), produk_tarik(uuid, text), produk_status(uuid, uuid), asal_usul(uuid), trg_dataset(), produk_jaga() from public, anon, authenticated;
grant execute on function produk_tarik(uuid, text), asal_usul(uuid) to authenticated;

-- job yang sudah ada, menurut urutan terbitnya
do $$ declare r record; begin for r in select id from assignments where category = 'lapangan' or status = 'approved' order by coalesce((kerja #>> '{publik,at}')::timestamptz, updated_at), created_at loop perform dataset_susun(r.id); perform produk_susun(r.id); end loop; end $$;
select catat_migrasi(79, '79_v3130.sql', null, 'Paket 3.2: dataset pengukuran dan versi produk');
notify pgrst, 'reload schema';
commit;
