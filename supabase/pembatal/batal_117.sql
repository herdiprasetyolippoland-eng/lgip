-- Pembatal skrip 117: kembali ke keadaan skrip 116. BA opname, serah terima, dan MC 0 dihapus dari daftar,
-- karena itu skrip ini berhenti bila sudah ada yang dipindai. Unduh dulu PDF dan pindaiannya, lalu jalankan: set lgip.batal_ba = 'ya'; sebelum skrip ini pada sesi yang sama.
-- Opname yang sudah disepakati dan lahan yang sudah diterima tetap, beserta nomor berita acaranya.
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 117) then raise exception 'Batalkan dulu skrip yang lebih baru dari 117.'; end if;
  if coalesce(current_setting('lgip.batal_ba', true), '') <> 'ya' and exists (select 1 from ba_terbit where pindaian is not null) then raise exception 'Ada berita acara yang sudah dipindai. Unduh berkasnya dulu, lihat petunjuk di awal skrip ini.'; end if; end $$;
alter table serah_petak drop column if exists ba_kode; delete from ba_terbit where macam = 'hasil' and (sumber <> 'job' or ref_kode = 'BA-ENG-01');
delete from ref_ba where kode = 'BA-PROJ-05' and objek in ('PCG', 'SLF', 'KLM', 'PLT'); update ref_job_syarat set ket = 'PDF bertanda tangan' where k = 'ba' and ket = 'Terdaftar di LINTANG dan ditandatangani';
CREATE OR REPLACE FUNCTION public.ba_beda(b ba_terbit)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select (b.isi->'hasil', b.isi->'toleransi') is distinct from (select (x->'hasil', x->'toleransi') from (select ba_isi(b.assignment_id) x) z) $function$
;
CREATE OR REPLACE FUNCTION public.ba_buka(p_kode text, p_alasan text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare b ba_terbit%rowtype; begin
  if not (is_section_head() or has_role('data_processor')) then raise exception 'Isi berita acara dibuka Data Processing atau Section Head.'; end if; b := ba_ambil(p_kode, array['tanda_tangan', 'siap']); if length(trim(coalesce(p_alasan, ''))) < 5 then raise exception 'Tulis alasannya.'; end if;
  update ba_pihak set ttd = null, pada = null, catatan = null, dicatat_oleh = null where kode = p_kode; update ba_terbit set keadaan = 'disusun', diperiksa_oleh = null, diperiksa_pada = null, pihak = ba_pihak_ringkas(p_kode) where kode = p_kode;
  perform notify_users(dp_wilayah(b.assignment_id), 'ba_kembali', 'Berita acara dibuka lagi ' || b.nomor, trim(p_alasan), b.assignment_id); end $function$
;
CREATE OR REPLACE FUNCTION public.ba_daftar(p jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare j uuid := nullif(p->>'job', '')::uuid; q text := '%' || lower(trim(coalesce(p->>'q', ''))) || '%'; begin if my_role() is null then raise exception 'Akun tidak aktif.'; end if;
  return (with l as (select b.*, a.job_code from ba_terbit b left join assignments a on a.id = b.assignment_id where (j is null or b.assignment_id = j) and ((select is_section_head()) or b.oleh = (select auth.uid()) or b.assignment_id in (select visible_jobs())) and (q = '%%' or lower(concat_ws(' ', b.nomor, b.jenis, b.pekerjaan, b.lokasi, b.kode, a.job_code)) like q))
    select jsonb_build_object('hitung', (select coalesce(jsonb_object_agg(keadaan, n), '{}') from (select keadaan, count(*) n from l group by 1) z), 'daftar', (select coalesce(jsonb_agg(jsonb_build_object('kode', kode, 'nomor', nomor, 'jenis', jenis, 'macam', macam, 'keadaan', keadaan, 'versi', versi, 'tanggal', tanggal, 'pekerjaan', pekerjaan, 'lokasi', lokasi, 'job', assignment_id, 'job_code', job_code, 'pihak', (select count(*) from jsonb_array_elements(pihak)), 'ttd', (select count(*) from jsonb_array_elements(pihak) x where (x->>'ttd')::boolean), 'titik', titik, 'oleh', (select full_name from profiles where id = l.oleh), 'at', at, 'sah', disahkan_pada, 'alasan', ditarik_alasan, 'catatan', case when macam = 'lapangan' then catatan end) order by at desc), '[]') from (select * from l where p->>'keadaan' is null or keadaan = any(string_to_array(p->>'keadaan', ',')) order by at desc limit 300) l))); end $function$
;
CREATE OR REPLACE FUNCTION public.ba_isi(p_job uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare a assignments%rowtype; r ref_ba%rowtype; h jsonb; t jsonb; begin
  select * into a from assignments where id = p_job; select * into r from ref_ba x where x.kode = ba_job(a)->>'kode' limit 1; if r.kode is null or not r.hasil then return null; end if;
  select jsonb_agg(jsonb_build_object('jenis', b.jenis, 'acuan', b.acuan_nama, 'acuan_versi', b.acuan_versi, 'versi', b.versi, 'jumlah', b.jumlah, 'terukur', b.terukur, 'di_luar', b.di_luar, 'hasil', b.hasil, 'ringkas', b.ringkas, 'rincian', b.rincian, 'id', b.id) order by array_position(array['titik_rencana', 'petak_elevasi', 'unit', 'batas_blok', 'petak_siteplan', 'jaringan'], b.jenis)) into h from banding_hasil b where b.assignment_id = p_job and b.status = 'sah' and b.jenis in ('titik_rencana', 'petak_elevasi', 'unit', 'batas_blok', 'petak_siteplan', 'jaringan');
  if h is null then return null; end if; select jsonb_build_object('posisi_mm', posisi_mm, 'naik_mm', naik_mm, 'turun_mm', turun_mm, 'no_ba', no_ba, 'wakil', wakil, 'tgl', tgl) into t from toleransi_ba where assignment_id = p_job and aktif;
  return ba_teks(r.kode) || jsonb_build_object('ref', r.kode, 'pekerjaan', a.title, 'lokasi', (select name from ref_location where id = a.location_id), 'kode_job', a.job_code, 'pic', (select full_name from profiles where id = a.assigned_to), 'tgl_ukur', coalesce((select max(f.survey_date) from job_point_files(p_job) f), a.work_date), 'titik', (select count(*) from survey_points s where s.file_id in (select f.id from job_point_files(p_job) f where qa_ok(f.id))),
    'alat', (select string_agg(distinct concat_ws(' ', e.brand, e.model, e.code), ', ') from job_point_files(p_job) f cross join lateral unnest(coalesce(nullif(f.equipment_ids, '{}'), array[f.equipment_id])) i join equipment e on e.id = i), 'crs', (select crs_horizontal from projects where id = a.project_id), 'datum', (select crs_vertical from projects where id = a.project_id), 'toleransi', t, 'hasil', h); end $function$
;
CREATE OR REPLACE FUNCTION public.ba_lihat(b ba_terbit)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select coalesce(is_section_head(), false) or b.oleh = auth.uid() or b.assignment_id in (select visible_jobs()) $function$
;
CREATE OR REPLACE FUNCTION public.ba_rinci(p_kode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare b ba_terbit%rowtype; dp boolean := coalesce(is_section_head(), false) or coalesce(has_role('data_processor'), false); begin select * into b from ba_terbit where kode = p_kode; if b.kode is null or not coalesce(ba_lihat(b), false) then raise exception 'Berita acara tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
  return to_jsonb(b) - 'oleh' - 'diperiksa_oleh' - 'disahkan_oleh' - 'ditarik_oleh' || jsonb_build_object('job_code', (select job_code from assignments where id = b.assignment_id), 'oleh', (select full_name from profiles where id = b.oleh), 'diperiksa', (select full_name from profiles where id = b.diperiksa_oleh), 'pengesah', (select full_name from profiles where id = b.disahkan_oleh), 'boleh', dp and hak('olah_data'), 'bisa_ttd', dp or exists (select 1 from assignments where id = b.assignment_id and assigned_to = auth.uid()),
    'usang', b.macam = 'hasil' and b.keadaan in ('disusun', 'tanda_tangan', 'siap', 'berlaku') and ba_beda(b), 'pihak_rinci', (select coalesce(jsonb_agg(to_jsonb(p) - 'kode' - 'dicatat_oleh' || jsonb_build_object('dicatat', (select full_name from profiles where id = p.dicatat_oleh)) order by urut), '[]') from ba_pihak p where p.kode = b.kode), 'versi_lain', (select coalesce(jsonb_agg(jsonb_build_object('kode', y.kode, 'nomor', y.nomor, 'keadaan', y.keadaan, 'at', y.at) order by y.versi desc), '[]') from ba_terbit y where y.assignment_id = b.assignment_id and y.ref_kode = b.ref_kode and y.macam = b.macam and y.kode <> b.kode)); end $function$
;
CREATE OR REPLACE FUNCTION public.ba_sahkan(p_kode text, p_ya boolean, p_alasan text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare b ba_terbit%rowtype; begin
  if not coalesce(is_section_head(), false) then raise exception 'Berita acara hasil disahkan Section Head.'; end if; if not p_ya then perform ba_buka(p_kode, p_alasan); return; end if; b := ba_ambil(p_kode, array['siap']);
  update ba_terbit set keadaan = 'digantikan' where assignment_id = b.assignment_id and macam = 'hasil' and ref_kode = b.ref_kode and keadaan = 'berlaku'; update ba_terbit set keadaan = 'berlaku', disahkan_oleh = auth.uid(), disahkan_pada = now() where kode = p_kode;
  insert into approvals (entity_type, entity_id, decision, note, decided_role) values ('ba', b.assignment_id, 'approved', b.nomor, my_role()); perform notify_users(dp_wilayah(b.assignment_id) || array(select assigned_to from assignments where id = b.assignment_id), 'ba_sah', 'Berlaku ' || b.nomor, 'Berita acaranya sudah disahkan dan bisa diunduh.', b.assignment_id); end $function$
;
CREATE OR REPLACE FUNCTION public.ba_susun(p_job uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare k text; begin perform wajib_hak('olah_data');
  if not can_see_assignment(p_job) or not (is_section_head() or has_role('data_processor')) then raise exception 'Berita acara hasil disusun Data Processing di wilayah kerjanya atau Section Head.'; end if; if exists (select 1 from assignments where id = p_job and status = 'cancelled') then raise exception 'Job ini sudah dibatalkan.'; end if;
  k := ba_susun_dalam(p_job, auth.uid()); if k is null then raise exception '%', case when exists (select 1 from assignments a join ref_ba r on r.kode = ba_job(a)->>'kode' where a.id = p_job and not r.hasil) then 'Jenis pekerjaan ini cukup dengan berita acara lapangan.' when exists (select 1 from assignments a join ref_ba r on r.kode = ba_job(a)->>'kode' where a.id = p_job and r.cara = 'kertas') then 'Berita acara jenis ini masih dibuat dari menu Konstruksi.' else 'Belum ada hasil banding yang disetujui Section Head.' end; end if; return k; end $function$
;
CREATE OR REPLACE FUNCTION public.ba_susun_dalam(p_job uuid, p_oleh uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a assignments%rowtype; r ref_ba%rowtype; l ba_terbit%rowtype; s jsonb; k text; v int; t date; begin
  perform pg_advisory_xact_lock(hashtext('ba:' || p_job)); select * into a from assignments where id = p_job; select * into r from ref_ba x where x.kode = ba_job(a)->>'kode' limit 1; if r.cara is distinct from 'layar' then return null; end if; s := ba_isi(p_job); if s is null then return null; end if;
  select * into l from ba_terbit where assignment_id = p_job and macam = 'hasil' and ref_kode = r.kode order by versi desc limit 1; if l.kode is not null and l.keadaan not in ('ditarik', 'disusun') and not ba_beda(l) then return l.kode; end if; t := (s->>'tgl_ukur')::date;
  if l.keadaan = 'disusun' then update ba_terbit set isi = s, tanggal = t, pekerjaan = s->>'pekerjaan', titik = (s->>'titik')::int where kode = l.kode; return l.kode; end if;
  if l.keadaan in ('tanda_tangan', 'siap') then update ba_terbit set keadaan = 'digantikan' where kode = l.kode; end if; k := ba_kode_baru(); v := coalesce(l.versi, 0) + 1;
  insert into ba_terbit (kode, sidik, nomor, jenis, tanggal, pekerjaan, lokasi, assignment_id, titik, oleh, macam, ref_kode, versi, keadaan, menggantikan, isi, catatan) values (k, encode(sha256(convert_to(s::text, 'utf8')), 'hex'), r.kode || '/' || a.job_code || '/H' || v, s->>'judul', t, s->>'pekerjaan', s->>'lokasi', p_job, (s->>'titik')::int, p_oleh, 'hasil', r.kode, v, 'disusun', l.kode, s, s->>'sepakat');
  insert into ba_pihak (kode, urut, peran, nama, jabatan, cara) select k, o, trim(p), coalesce(q.nama, case trim(p) when 'PIC surveyor' then s->>'pic' when 'Section Head' then (select full_name from profiles where active and role in ('team_leader', 'admin') order by role = 'admin', created_at limit 1) when 'Project' then s #>> '{toleransi,wakil}' end), coalesce(q.jabatan, case trim(p) when 'PIC surveyor' then 'Surveyor PT Lippoland' when 'Section Head' then 'Section Head Land Surveyor' when 'Project' then (select jabatan from toleransi_ba where assignment_id = p_job and aktif) end), r.cara
    from unnest(string_to_array(r.pihak, ';')) with ordinality x(p, o) left join ba_pihak q on q.kode = l.kode and q.peran = trim(x.p) where trim(p) <> '';
  perform notify_users(dp_wilayah(p_job), 'ba_susun', 'Periksa ' || r.kode || ' ' || a.job_code, 'Berita acaranya sudah tersusun dari hasil yang disetujui. Periksa isi dan nama pihaknya, lalu kunci untuk tanda tangan.', p_job); return k; end $function$
;
CREATE OR REPLACE FUNCTION public.ba_teks(p_kode text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$ select case p_kode
  when 'BA-LAC-01' then '{"judul":"Berita Acara Hasil Pengukuran Batas Lahan","uraian":"Patok batas lahan diukur bersama di lapangan. Hasil ukurnya dibandingkan dengan batas blok yang berlaku.","sepakat":"Letak dan luas pada berita acara ini menjadi dasar pembaruan batas lahan."}'
  when 'BA-LAC-02' then '{"judul":"Berita Acara Stake Out Batas","uraian":"Titik batas telah dipasang di lapangan, lalu diukur kembali dan dibandingkan dengan titik rencana.","sepakat":"Patok yang hilang atau bergeser dilaporkan sebelum pekerjaan dilanjutkan."}'
  when 'BA-LAC-03' then '{"judul":"Berita Acara Rekonsiliasi Data Pertanahan","uraian":"Data landbank dicocokkan dengan hasil ukur patok di lapangan.","sepakat":"Selisih letak dan luas pada berita acara ini menjadi dasar pembaruan data landbank."}'
  when 'BA-MPL-01' then '{"judul":"Berita Acara Verifikasi Rencana Siteplan","uraian":"Sudut petak diukur di lapangan dan dibandingkan dengan siteplan yang berlaku.","sepakat":"Temuan pada berita acara ini menjadi dasar tindak lanjut masing-masing pihak."}'
  when 'BA-PROJ-04' then '{"judul":"Berita Acara Bouwplank Unit","uraian":"Posisi dan elevasi bouwplank telah diukur dan dibandingkan dengan gambar rencana.","sepakat":"Pelaksana menjaga bouwplank dan titik acuan. Bila bergeser atau hilang, pengukuran ulang diminta sebelum pekerjaan dilanjutkan."}'
  when 'BA-PROJ-05' then '{"judul":"Berita Acara Pengukuran As-built","uraian":"Posisi dan elevasi pekerjaan yang telah terbangun diukur dan dibandingkan dengan rencana.","sepakat":"Hasil ukur ini menjadi dasar gambar as-built. Perubahan setelah tanggal ini memerlukan pengukuran ulang."}'
  else '{"judul":"Berita Acara Stake Out","uraian":"Titik rencana telah dipasang di lapangan, lalu diukur kembali dan dibandingkan dengan koordinat rencana.","sepakat":"Pelaksana menjaga patok yang telah diserahkan. Patok yang hilang atau bergeser dilaporkan sebelum pekerjaan dilanjutkan."}' end::jsonb $function$
;
CREATE OR REPLACE FUNCTION public.ba_ttd(p_kode text, p_urut integer, p_ttd text, p_catatan text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare b ba_terbit%rowtype; begin b := ba_ambil(p_kode, array['tanda_tangan']);
  if not (is_section_head() or has_role('data_processor') or exists (select 1 from assignments where id = b.assignment_id and assigned_to = auth.uid())) then raise exception 'Tanda tangan diambil PIC job, Data Processing, atau Section Head.'; end if;
  if coalesce(p_ttd, '') !~ '^data:image/png;base64,[A-Za-z0-9+/]+=*$' or length(p_ttd) not between 300 and 300000 then raise exception 'Tanda tangannya belum terbaca. Ulangi di layar.'; end if;
  update ba_pihak set ttd = p_ttd, pada = now(), catatan = left(nullif(trim(p_catatan), ''), 120), dicatat_oleh = auth.uid() where kode = p_kode and urut = p_urut and pada is null; if not found then raise exception 'Pihak ini sudah bertanda tangan.'; end if;
  update ba_terbit set pihak = ba_pihak_ringkas(p_kode), keadaan = case when exists (select 1 from ba_pihak where kode = p_kode and pada is null) then 'tanda_tangan' else 'siap' end where kode = p_kode returning * into b;
  if b.keadaan = 'siap' then perform notify_users(array(select id from profiles where active and role in ('team_leader', 'admin')), 'ba_siap', 'Siap disahkan ' || b.nomor, 'Semua pihak sudah bertanda tangan.', b.assignment_id); end if; return b.keadaan; end $function$
;
CREATE OR REPLACE FUNCTION public.daftar_hasil(p uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a assignments%rowtype; r record; o jsonb := '[]'; ada boolean; i text; v record; F jsonb; sf int; ids uuid[]; begin
  select * into a from assignments where id = p; if not found or a.category <> 'lapangan' then return o; end if;
  select coalesce(jsonb_agg(jsonb_build_object('l', metadata->>'luaran', 'k', kategori_berkas(stage::text, peran, format, file_name, metadata), 'j', metadata->>'jenis', 'f', format, 'n', coalesce(std_name, file_name), 't', metadata ? 'product' or parent_file_id is not null or exists (select 1 from survey_points s where s.file_id = survey_files.id))), '[]') into F from survey_files where assignment_id = p and stage <> 'raw' and peran = 'ukur' and metadata->>'product' is distinct from 'qfield_package' and metadata->>'product' is distinct from 'laporan';
  select count(*) into sf from surfaces where assignment_id = p; select array_agg(q.id) into ids from job_point_files(p) q where qa_ok(q.id);
  for r in select * from syarat_job(a, 'hasil') order by sort loop i := null;
    select string_agg(x->>'n', ', ') into i from jsonb_array_elements(F) x where x->>'l' = r.k or x->>'l' is null and case r.k when 'peta' then x->>'k' = 'gambar' and not (x->>'t')::boolean and coalesce(x->>'j', '') not in ('Cross Section','Long Section') when 'data' then x->>'k' = 'data' and not (x->>'t')::boolean when 'kontur' then x->>'j' = 'Topography' when 'dtm' then x->>'f' = 'LANDXML' when 'volume' then x->>'j' = 'Opname Volume' else false end; ada := i is not null;
    if r.k = 'data' and r.cara = 'hitung' then
      select count(*) filter (where a.job_type <> 'batas' and coalesce(code_base(s.code), '') not in ('bm','bmc','tbm','cp','gcp') or k.batas = 'patok') as n into v from survey_points s left join survey_code_dictionary k on k.code = code_base(s.code) where s.file_id = any(ids) and s.easting is not null;
      if v.n >= (case when a.job_type = 'batas' then 3 else 1 end) then ada := true; i := v.n || case when a.job_type = 'batas' then ' patok dari titik ukur' else ' titik dari data ukur' end;
      elsif not ada and a.job_type = 'batas' and ids is not null then i := 'Baru ' || v.n || ' titik berkode patok (pbe, pbn, pbr, pbk, bt)'; end if; end if;
    if r.k = 'selisih' then select count(*) as n, count(dh) as u, count(*) filter (where ok = false) as x, max(dh) as m into v from pasangan_rencana(p); ada := v.n > 0 and v.u = v.n;
      i := case when v.n = 0 then 'Titik rencana belum ada' else v.u || ' dari ' || v.n || ' titik terpasang' || coalesce(', selisih terbesar ' || replace(v.m::text, '.', ',') || ' cm', '') || case when v.x > 0 then ', ' || v.x || ' di luar toleransi' else '' end end; end if;
    if r.k = 'ba' then select count(*) as n into v from survey_files where assignment_id = p and kategori_berkas(stage::text, peran, format, file_name, metadata) = 'berita_acara'; if v.n > 0 then ada := true; i := v.n || ' berkas dari surveyor'; end if; end if;
    if r.k = 'kontrol' then select count(*) as n, string_agg(nama, ', ' order by nama) as s into v from titik_kontrol where id::text in (select jsonb_array_elements_text(coalesce(a.kerja #> '{kontrol,ids}', '[]'))); ada := v.n > 0; i := case when ada then v.n || ' titik: ' || v.s end; end if;
    if r.k = 'batas_draf' then select status, versi, luas_m2 into v from blok_batas where job_id = p order by dibuat_pada desc limit 1; if found then ada := true; i := case v.status when 'draf' then 'Draf' when 'berlaku' then 'Disahkan' when 'ditolak' then 'Ditolak' else 'Diganti' end || ', ' || replace(round((v.luas_m2 / 1e4)::numeric, 3)::text, '.', ',') || ' ha'; end if; end if;
    if r.k in ('kontur','dtm') and sf > 0 then ada := true; i := sf || ' surface di LINTANG'; end if;
    if r.k = 'volume' then select cut_m3, fill_m3 into v from surface_comparisons where assignment_id = p order by created_at desc limit 1; if found then ada := true; i := 'Galian ' || round(v.cut_m3) || ' m³, timbunan ' || round(v.fill_m3) || ' m³'; end if; end if;
    if r.k = 'dispute' then select result->>'dispute_m2' as m into v from analysis_runs where assignment_id = p and kind = 'area_dispute' order by run_at desc limit 1; if found then ada := true; i := 'Selisih ' || replace(v.m, '.', ',') || ' m²'; end if; end if;
    if r.k = 'landbank' and a.kerja ? 'landbank' then ada := true; i := 'Data landbank diperbarui ' || coalesce(a.kerja #>> '{landbank,oleh}', ''); end if;
    if r.k = 'isu' then select count(*) as n, count(*) filter (where tanggapan is null) as b into v from job_isu where assignment_id = p; ada := v.b = 0; i := case when v.n = 0 then 'Tidak ada isu dari PIC' when v.b = 0 then v.n || ' isu sudah ditanggapi' else v.b || ' isu belum ditanggapi' end; end if;
    o := o || jsonb_build_object('k', r.k, 'nama', r.nama, 'wajib', r.wajib, 'ket', r.ket, 'cara', r.cara, 'ada', ada, 'isi', i); end loop; return o; end $function$
;
CREATE OR REPLACE FUNCTION public.keputusan_daftar()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare u uuid := auth.uid(); begin
  if not coalesce(is_section_head(), false) then raise exception 'Daftar ini untuk Section Head.'; end if;
  return (with d as (
    select x->>'t' t, x->>'id' id, x->>'judul' judul, (x->>'at')::timestamptz at, x->>'wilayah' wilayah, x->>'kode' kode, x->>'job_judul' job_judul, x->>'job' job, x->'cek' cek, x->'rinci' rinci, case when x->>'t' = 'design_version' then (select l.name from design_version v join engineering_design g on g.id = v.design_id join ref_location l on l.id = g.location_id where v.id = (x->>'id')::uuid) else (select l.name from assignments a join ref_location l on l.id = a.location_id where a.id = (x->>'job')::uuid) end blok, null::text hal from jsonb_array_elements(cek_setuju()) x
    union all select 'batas', b.id::text, 'Batas blok versi ' || b.versi, b.dibuat_pada, g.code, null, null, b.job_id::text, jsonb_build_array(_cek('Tidak ada temuan pemeriksaan batas', coalesce(jsonb_array_length(case jsonb_typeof(b.temuan) when 'array' then b.temuan end), 0) = 0, (select string_agg(q->>'pesan', '; ') from jsonb_array_elements(case jsonb_typeof(b.temuan) when 'array' then b.temuan else '[]' end) q)), _cek('Luas berubah tidak lebih dari 5%', o.luas_m2 is null or abs(b.luas_m2 - o.luas_m2) <= o.luas_m2 * .05, 'sebelumnya ' || round(o.luas_m2 / 10000, 3) || ' ha'), _cek('Bukan masukan Anda sendiri', b.dibuat_oleh is distinct from u)),
      jsonb_build_array(_baris('Luas', replace(round(b.luas_m2 / 10000, 3)::text, '.', ',') || ' ha'), _baris('Kelas mutu', b.kelas), _baris('Cara', b.metode), _baris('Berkas', b.berkas), _baris('Diinput', (select full_name from profiles where id = b.dibuat_oleh))), l.name, 'batas292' from blok_batas b join ref_location l on l.id = b.location_id left join regions g on g.id = l.region_id left join blok_batas o on o.location_id = b.location_id and o.status = 'berlaku' where b.status = 'draf'
    union all select 'batas', e.id::text, landbank_nama(e.jenis) || ' landbank versi ' || e.versi || ', ' || e.jumlah || ' objek', e.dibuat_pada, g.code, null, null, null, jsonb_build_array(_cek('Tidak ada temuan pemeriksaan', not exists (select 1 from jsonb_array_elements(e.temuan) q where q->>'tingkat' = 'periksa'), (select string_agg(q->>'pesan', ' ') from jsonb_array_elements(e.temuan) q where q->>'tingkat' = 'periksa')), _cek('Berkas sumber tersimpan', e.file_id is not null), _cek('Bukan masukan Anda sendiri', e.dibuat_oleh is distinct from u)),
      jsonb_build_array(_baris('Luas', case when e.luas_m2 is not null then replace(round(e.luas_m2 / 10000, 3)::text, '.', ',') || ' ha' end), _baris('Panjang', case when e.panjang_m is not null then angka_id(e.panjang_m, 0) || ' m' end), _baris('Kelas mutu', e.kelas), _baris('Sumber', e.penerbit), _baris('Berkas', e.berkas), _baris('Sistem koordinat', 'EPSG:' || e.epsg_asal), _baris('Diinput', (select full_name from profiles where id = e.dibuat_oleh))), coalesce(l.name, a.name, r.nama), 'landbank3400' from landbank_data e left join ref_location l on l.id = e.location_id left join ref_area a on a.code = e.area_code left join ref_regional r on r.kode = e.regional_kode left join regions g on g.id = coalesce(l.region_id, a.region_id, r.region_id) where e.status = 'draf'
    union all select 'oe', o.id::text, 'Owner Estimate ' || coalesce(o.nama, o.kode) || ' versi ' || o.versi, coalesce(o.diajukan_pada, o.dibuat_pada), g.code, null, null, null, jsonb_build_array(_cek('Volume sudah dihitung', exists (select 1 from volume_oe_item i where i.oe_id = o.id)), _cek('Datum tinggi BM bukan sintetis', not volume_datum_sintetis(o.id)), _cek('Opname versi sebelumnya sudah disepakati', not exists (select 1 from volume_oe e join volume_opname n on n.oe_id = e.id where e.kode = o.kode and e.status = 'disetujui' and n.status = 'draf')), _cek('Bukan pengajuan Anda sendiri', o.dibuat_oleh is distinct from u)),
      (select coalesce(jsonb_agg(_baris(r.nama, to_char(i.volume, 'FM999G999G990') || ' ' || r.satuan) order by r.urut), '[]') from volume_oe_item i join ref_item_volume r on r.kode = i.item where i.oe_id = o.id), l.name, 'volume3280' from volume_oe o join projects j on j.id = o.project_id left join regions g on g.id = j.region_id left join ref_location l on l.id = o.location_id where o.status = 'diajukan'
    union all select 'opname', n.id::text, 'Opname ke-' || n.urut || ', ' || coalesce(o.nama, o.kode), n.dibuat_pada, g.code, null, null, null, jsonb_build_array(_cek('Volume sudah dihitung', (select count(*) from volume_opname_item i where i.opname_id = n.id) >= 6), _cek('Pengukuran menutup area Owner Estimate', coalesce(n.cakupan_pct, 0) >= (o.aturan->>'cakupan_pct')::numeric, round(n.cakupan_pct, 1) || '%'), _cek('Klaim dan volume disepakati terisi', not exists (select 1 from volume_opname_item i where i.opname_id = n.id and i.disepakati is null)), _cek('Selisih di luar batas sudah beralasan', not exists (select 1 from volume_opname_item i where i.opname_id = n.id and i.alasan is null and (abs(coalesce(i.klaim, i.sah) - i.sah) > volume_batas_beda(n.id, i.item) or i.disepakati <> round(i.sah)))), _cek('Datum tinggi BM bukan sintetis', not volume_datum_sintetis(o.id))),
      (select coalesce(jsonb_agg(_baris(r.nama, to_char(coalesce(i.disepakati, i.sah), 'FM999G999G990') || ' ' || r.satuan) order by r.urut), '[]') from volume_opname_item i join ref_item_volume r on r.kode = i.item where i.opname_id = n.id), l.name, 'volume3280' from volume_opname n join volume_oe o on o.id = n.oe_id and o.status = 'disetujui' join projects j on j.id = o.project_id left join regions g on g.id = j.region_id left join ref_location l on l.id = o.location_id where n.status = 'draf'
    union all select 'serah', s.id || ':' || z.status, case z.status when 'siap' then 'Penerimaan lahan, ' else 'Kesiapan lahan, ' end || z.n || ' boundary', s.dibuat_pada, g.code, null, null, s.job_id::text, jsonb_build_array(_cek('Semua boundary memenuhi syarat', true), _cek('Batas elevasi dari berita acara', s.aturan->>'status' is not distinct from 'ba'), _cek('Datum tinggi titik kontrol bukan sintetis', not serah_datum_sintetis(s.kontrol_id))),
      jsonb_build_array(_baris('Diukur', to_char(s.tgl_ukur, 'DD/MM/YYYY')), _baris('Boundary', z.kd), _baris('Batas elevasi', '+' || (s.aturan->>'naik_mm') || ' mm, -' || (s.aturan->>'turun_mm') || ' mm')), l.name, 'serah3290' from serah_ukur s join ref_location l on l.id = s.location_id left join regions g on g.id = l.region_id join lateral (select y.status, count(*) n, string_agg(t.kode, ', ' order by t.kode) kd from serah_petak y join petak_lahan t on t.id = y.petak_id where y.ukur_id = s.id and y.hasil = 'siap' and y.status in ('dinilai', 'siap') and not exists (select 1 from serah_petak q join serah_ukur v on v.id = q.ukur_id where q.petak_id = y.petak_id and v.dibuat_pada > s.dibuat_pada) group by 1) z on true
    union all select 'asbuilt', r.id::text, 'As-built ' || j.nama || ' revisi ' || r.revisi, r.dibuat_pada, g.code, null, null, r.assignment_id::text, jsonb_build_array(_cek('Selisih dalam batas berita acara', r.hasil in ('sesuai', 'aktual'), array_to_string(r.sebab, '; ')), _cek('Datum tinggi titik kontrol bukan sintetis', not serah_datum_sintetis(r.kontrol_id)), _cek('Gambar as-built terlampir', r.file_id is not null), _cek('Bukan kiriman Anda sendiri', r.dibuat_oleh is distinct from u)),
      jsonb_build_array(_baris('Jenis', initcap(j.jenis)), _baris('Diukur', to_char(r.tgl_ukur, 'DD/MM/YYYY')), _baris('Selisih posisi terbesar', round(r.dh_maks_mm) || ' mm'), _baris('Nomor gambar', r.no_gambar)), l.name, 'serah3290' from asbuilt_revisi r join asbuilt_objek j on j.id = r.objek_id and j.status <> 'nonaktif' join ref_location l on l.id = j.location_id left join regions g on g.id = l.region_id where r.status = 'draf'
    union all select 'unit', a.id::text, 'Kesesuaian unit, ' || k.nama, q.at, g.code, a.job_code, a.title, a.id::text, jsonb_build_array(_cek('Data ukur lolos QA/QC', true), _cek('Toleransi dari berita acara tercatat', exists (select 1 from toleransi_ba b where b.assignment_id = a.id and b.aktif))), jsonb_build_array(_baris('Titik terukur', q.n::text)), l.name, 'unit3210' from assignments a join ref_tahap_unit k on k.objek = a.objek join ref_location l on l.id = a.location_id left join regions g on g.id = l.region_id join lateral (select count(*) n, max(f.uploaded_at) at from survey_files f join survey_points p on p.file_id = f.id where f.assignment_id = a.id and f.stage <> 'raw' and f.peran = 'ukur' and qa_ok(f.id)) q on q.n > 0
      where a.status <> 'cancelled' and exists (select 1 from survey_files f where f.assignment_id = a.id and f.peran = 'rencana' and f.metadata ? 'design_version') and not exists (select 1 from kesesuaian_unit z where z.assignment_id = a.id and z.disahkan_pada >= q.at)
    union all select 'ba', b.kode, b.jenis, b.at, g.code, b.nomor, null, b.assignment_id::text, jsonb_build_array(_cek('Semua pihak sudah bertanda tangan', true), _cek('Isinya sama dengan hasil yang disetujui', not ba_beda(b), 'hasilnya berubah, susun ulang dulu')), jsonb_build_array(_baris('Pekerjaan', b.pekerjaan), _baris('Tanggal ukur', to_char(b.tanggal, 'DD/MM/YYYY')), _baris('Pihak', (select string_agg(p.nama || ' (' || p.peran || ')', ', ' order by p.urut) from ba_pihak p where p.kode = b.kode))), b.lokasi, 'ba14' from ba_terbit b left join assignments a on a.id = b.assignment_id left join ref_location l on l.id = a.location_id left join regions g on g.id = l.region_id where b.macam = 'hasil' and b.keadaan = 'siap'
    union all select 'nc', x.id::text, x.kode || ', unit ' || b.kode, x.dibuat_pada, g.code, null, null, null, jsonb_build_array(_cek('Keputusan Engineering sudah ada', false, 'catat di Papan unit')), jsonb_build_array(_baris('Di luar toleransi', x.uraian)), l.name, 'unit3210' from ketidaksesuaian x join unit_bangunan b on b.id = x.unit_id join ref_location l on l.id = b.location_id left join regions g on g.id = l.region_id where x.status = 'terbuka')
    select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('t', d.t, 'id', d.id, 'judul', d.judul, 'at', d.at, 'wilayah', d.wilayah, 'kode', d.kode, 'job_judul', d.job_judul, 'job', d.job, 'blok', d.blok, 'hal', d.hal, 'cek', d.cek, 'rinci', (select coalesce(jsonb_agg(q), '[]') from jsonb_array_elements(d.rinci) q where q <> 'null'), 'siap', jsonb_array_length(d.cek) > 0 and not exists (select 1 from jsonb_array_elements(d.cek) q where not (q->>'ok')::boolean),
      'butir', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 't', c.butir, 'ya', exists (select 1 from ceklis_isi i where i.jenis = d.t and i.entitas = d.id and i.butir_id = c.id)) order by c.urut, c.id), '[]') from ref_ceklis c where c.jenis = case when d.hal = 'landbank3400' then 'landbank' else d.t end and c.aktif))) order by d.at), '[]') from d); end $function$
;
CREATE OR REPLACE FUNCTION public.opname_klaim(p uuid, p_item text, p_klaim numeric, p_disepakati numeric DEFAULT NULL::numeric, p_alasan text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ begin
  if not (is_section_head() or has_role('data_processor')) then raise exception 'Klaim dicatat Data Processing atau Section Head.'; end if; if not exists (select 1 from volume_opname o join volume_oe e on e.id = o.oe_id where o.id = p and can_see_project(e.project_id)) then raise exception 'Opname tidak ditemukan.'; end if;
  update volume_opname_item set klaim = p_klaim, disepakati = coalesce(p_disepakati, round(sah)), alasan = nullif(trim(p_alasan), '') where opname_id = p and item = p_item; if not found then raise exception 'Item % belum dihitung pada opname ini.', p_item; end if; end $function$
;
CREATE OR REPLACE FUNCTION public.opname_sepakati(p uuid, p_ba text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare o volume_opname%rowtype; e volume_oe%rowtype; k text; begin
  if not is_section_head() then raise exception 'Opname disepakati Section Head bersama QS dan kontraktor.'; end if; select * into o from volume_opname where id = p for update; if not found then raise exception 'Opname tidak ditemukan.'; end if; if o.status = 'disepakati' then raise exception 'Opname ini sudah disepakati.'; end if; select * into e from volume_oe where id = o.oe_id;
  if (select count(*) from volume_opname_item where opname_id = p) < 6 then raise exception 'Volume belum selesai dihitung.'; end if; if o.cakupan_pct < (e.aturan->>'cakupan_pct')::numeric then raise exception 'Pengukuran hanya menutup % persen area Owner Estimate.', round(o.cakupan_pct, 1); end if;
  if volume_datum_sintetis(e.id) then raise exception 'Datum tinggi BM di wilayah ini masih sintetis. Lengkapi nilai asli BM sebelum volume disepakati.'; end if;
  select r.nama into k from volume_opname_item i join ref_item_volume r on r.kode = i.item where i.opname_id = p and i.disepakati is null order by r.urut limit 1; if found then raise exception 'Klaim dan volume disepakati untuk % belum diisi.', lower(k); end if;
  select r.nama into k from volume_opname_item i join ref_item_volume r on r.kode = i.item where i.opname_id = p and i.alasan is null and (abs(coalesce(i.klaim, i.sah) - i.sah) > volume_batas_beda(p, i.item) or i.disepakati <> round(i.sah)) order by r.urut limit 1; if found then raise exception 'Selisih % melewati batas. Isi alasannya.', lower(k); end if;
  if coalesce(trim(p_ba), '') = '' then raise exception 'Nomor berita acara wajib diisi.'; end if; update volume_opname set status = 'disepakati', no_berita_acara = trim(p_ba), disepakati_oleh = auth.uid(), disepakati_pada = now() where id = p; end $function$
;
CREATE OR REPLACE FUNCTION public.serah_data(p_loc uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare l ref_location%rowtype; ep int; kt boolean := coalesce(my_role()::text, '') in ('data_processor', 'team_leader', 'head_geodetic', 'executive', 'admin'); begin
  if my_role() is null then raise exception 'Akun belum aktif.'; end if;
  if p_loc is null then return (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'nama', x.name, 'kode', x.code, 'petak', a, 'diterima', b, 'objek', c) order by x.name), '[]') from (select x0.id, (select count(*) from petak_lahan q where q.location_id = x0.id and q.status <> 'nonaktif' and q.project_id in (select visible_projects())) a, (select count(*) from petak_lahan q join serah_petak z on z.petak_id = q.id and z.status = 'diterima' where q.location_id = x0.id and q.project_id in (select visible_projects())) b, (select count(*) from asbuilt_objek q where q.location_id = x0.id and q.status <> 'nonaktif' and q.project_id in (select visible_projects())) c from ref_location x0) y join ref_location x on x.id = y.id where (kt and a + c > 0) or petak_pic(x.id)); end if;
  select * into l from ref_location where id = p_loc; select utm_epsg into ep from projects where id = l.project_id; if l.id is null or not coalesce(can_see_project(l.project_id), false) or not (kt or petak_pic(l.id)) then return jsonb_build_object('id', p_loc, 'nama', l.name, 'petak', '[]'::jsonb, 'objek', '[]'::jsonb, 'ukur', '[]'::jsonb); end if;
  return jsonb_build_object('kantor', kt, 'pic', petak_pic(l.id), 'id', l.id, 'nama', l.name, 'kode', l.code, 'project_id', l.project_id, 'epsg', ep, 'aturan', (select jsonb_object_agg(kunci, nilai) from ref_serah_aturan), 'batas', (select jsonb_build_object('naik_mm', aturan->'naik_mm', 'turun_mm', aturan->'turun_mm', 'status', 'ba', 'nama', aturan->>'wakil', 'no_dokumen', aturan->>'no_sepakat') from serah_ukur where location_id = p_loc and aturan->>'status' = 'ba' order by dibuat_pada desc limit 1), 
    'petak', (select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'kode', q.kode, 'jenis', q.jenis, 'nama', q.nama, 'status', q.status, 'catatan', q.catatan, 'oleh', (select full_name from profiles where id = q.dibuat_oleh), 'luas_m2', q.luas_m2, 'geom', st_asgeojson(st_transform(q.geom, ep), 2)::jsonb, 'nilai', (select to_jsonb(sp) - '{ukur_id,petak_id}'::text[] || jsonb_build_object('tgl_ukur', u.tgl_ukur, 'alat', a.nama, 'aturan', u.aturan, 'kontrol', k.nama, 'pemutus', pr.full_name, 'ke', (select count(*) from serah_petak y where y.petak_id = q.id)) from serah_petak sp join serah_ukur u on u.id = sp.ukur_id join ketelitian_alat a on a.kind = u.alat left join titik_kontrol k on k.id = u.kontrol_id left join profiles pr on pr.id = sp.diputus_oleh where kt and sp.petak_id = q.id order by (sp.status = 'diterima') desc, u.dibuat_pada desc limit 1)) order by array_position(array['kavling', 'jalan', 'fasilitas'], q.jenis), q.kode), '[]') from petak_lahan q where q.location_id = p_loc and q.status <> 'nonaktif'),
    'ukur', (select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'tgl_ukur', u.tgl_ukur, 'alat', u.alat, 'petak', cardinality(u.petak), 'status', j.status, 'pesan', j.message) order by u.dibuat_pada desc), '[]') from (select * from serah_ukur where kt and location_id = p_loc order by dibuat_pada desc limit 10) u left join processing_jobs j on j.id = u.job_id),
    'objek', (select coalesce(jsonb_agg(to_jsonb(o) - '{geom,location_id,project_id,dibuat_oleh}'::text[] || jsonb_build_object('petak', (select kode from petak_lahan where id = o.petak_id), 'revisi', (select coalesce(jsonb_agg(to_jsonb(r) - '{objek_id,rencana,dibuat_oleh}'::text[] || jsonb_build_object('alat_nama', a.nama, 'kontrol', k.nama) order by r.revisi desc), '[]') from asbuilt_revisi r join ketelitian_alat a on a.kind = r.alat left join titik_kontrol k on k.id = r.kontrol_id where r.objek_id = o.id)) order by o.jenis, o.kode), '[]') from asbuilt_objek o where kt and o.location_id = p_loc and o.status <> 'nonaktif')); end $function$
;
CREATE OR REPLACE FUNCTION public.serah_putus(p jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare z serah_petak%rowtype; u serah_ukur%rowtype; k text := p->>'aksi'; kd text; o toleransi_konstruksi%rowtype; c text := nullif(trim(p->>'catatan'), ''); begin
  if not is_section_head() then raise exception 'Kesiapan dan penerimaan lahan diputuskan Section Head.'; end if; select * into z from serah_petak where id = nullif(p->>'id', '')::uuid for update; if not found then raise exception 'Hasil nilai tidak ditemukan.'; end if; select * into u from serah_ukur where id = z.ukur_id; if not can_see_project(u.project_id) then raise exception 'Hasil nilai tidak ditemukan.'; end if; select kode into kd from petak_lahan where id = z.petak_id;
  if k <> 'batal' and exists (select 1 from serah_petak y join serah_ukur v on v.id = y.ukur_id where y.petak_id = z.petak_id and v.dibuat_pada > u.dibuat_pada) then raise exception 'Boundary % sudah dinilai lagi. Pakai hasil terbaru.', kd; end if;
  if k = 'siap' then if z.status <> 'dinilai' then raise exception 'Boundary % sudah diputuskan.', kd; end if; if z.hasil <> 'siap' then raise exception 'Boundary % belum memenuhi syarat: %.', kd, coalesce(array_to_string(z.sebab, ', '), 'lihat hasil nilai'); end if; update serah_petak set status = 'siap', catatan = c, diputus_oleh = auth.uid(), diputus_pada = now() where id = z.id;
  elsif k = 'kembali' then if z.status not in ('dinilai', 'siap') then raise exception 'Boundary % tidak bisa dikembalikan.', kd; end if; if c is null then raise exception 'Tulis bagian yang perlu diperbaiki.'; end if; update serah_petak set status = 'dikembalikan', catatan = c, diputus_oleh = auth.uid(), diputus_pada = now() where id = z.id;
  elsif k = 'terima' then if z.status <> 'siap' then raise exception 'Boundary % belum dinyatakan siap.', kd; end if; if u.aturan->>'status' is distinct from 'ba' then raise exception 'Hasil ini dinilai sebelum batas elevasi disepakati di berita acara. Nilai ulang lahannya.'; end if;
    if serah_datum_sintetis(u.kontrol_id) then raise exception 'Datum tinggi titik kontrolnya masih sintetis.'; end if; if not coalesce((p->>'patok')::boolean, false) then raise exception 'Pastikan patok batasnya sudah diperiksa bersama.'; end if; if coalesce(trim(p->>'penerima'), '') = '' or coalesce(trim(p->>'no_ba'), '') = '' then raise exception 'Nama penerima dan nomor berita acara wajib diisi.'; end if;
    update serah_petak set status = 'diterima', penerima = trim(p->>'penerima'), jabatan = nullif(trim(p->>'jabatan'), ''), no_ba = trim(p->>'no_ba'), patok_diperiksa = true, batas = jsonb_build_object('status', 'ba', 'nama', u.aturan->>'wakil', 'no_dokumen', u.aturan->>'no_sepakat', 'naik_mm', u.aturan->'naik_mm', 'turun_mm', u.aturan->'turun_mm'), catatan = coalesce(c, catatan), diputus_oleh = auth.uid(), diputus_pada = now() where id = z.id;
  elsif k = 'batal' then if z.status <> 'diterima' then raise exception 'Hanya penerimaan yang bisa dibatalkan.'; end if; if c is null then raise exception 'Tulis alasan pembatalannya.'; end if; update serah_petak set status = 'dibatalkan', catatan = c, diputus_oleh = auth.uid(), diputus_pada = now() where id = z.id;
  else raise exception 'Keputusan tidak dikenal.'; end if; end $function$
;
CREATE OR REPLACE FUNCTION public.tarik_ba(p_kode text, p_alasan text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ begin if not is_section_head() then raise exception 'Berita acara hanya ditarik Section Head.'; end if; if length(trim(coalesce(p_alasan, ''))) < 5 then raise exception 'Tulis alasannya.'; end if; update ba_terbit set keadaan = 'ditarik', ditarik_at = now(), ditarik_oleh = auth.uid(), ditarik_alasan = trim(p_alasan) where kode = p_kode and ditarik_at is null; end $function$
;
drop function if exists ba_cari(text,uuid,text), ba_isi_opname(uuid), ba_isi_serah(uuid,uuid[],text), ba_kepala(uuid,uuid), ba_penerima(ba_terbit), ba_petak(ba_terbit), ba_pilihan(jsonb), ba_pindaian(jsonb), ba_susun_opname(uuid), ba_susun_serah(jsonb), ba_tulis(text,uuid,uuid,uuid,text,jsonb,text,text,jsonb,uuid), opname_periksa(uuid), serah_terima_ba(text,boolean);
drop index if exists ix_ba_terbit_sumber, ix_ba_terbit_project; alter table ba_terbit drop column if exists sumber, drop column if exists sumber_id, drop column if exists project_id, drop column if exists pindaian;
delete from skema_migrasi where nomor = 117;
notify pgrst, 'reload schema';
commit;
