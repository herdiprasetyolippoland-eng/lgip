-- LINTANG v3.27.0, skrip 94: nama LGIP menjadi LINTANG pada teks yang dibaca pengguna.
-- Tidak mengubah tabel, aturan, hak akses, kode job, nama fungsi, atau riwayat. Awalan cadangan kode job tanpa wilayah ikut berganti; kode job yang sudah ada tidak diubah.
-- Pembatal: pembatal/batal_94.sql
begin;
do $$ begin if to_regprocedure('public.titik_asli(uuid)') is null then raise exception 'Jalankan skrip 93 lebih dulu.'; end if; end $$;
set local lgip.bypass_guard = 'on';
update ref_datum_tinggi set uraian = replace(uraian, 'LGIP', 'LINTANG') where uraian ~ '\mLGIP\M';
update survey_code_dictionary set standard = replace(standard, 'LGIP', 'LINTANG') where standard ~ '\mLGIP\M';
update ref_produk set uraian = replace(uraian, 'LGIP', 'LINTANG') where uraian ~ '\mLGIP\M';
update ref_job_syarat set ket = replace(ket, 'LGIP', 'LINTANG') where ket ~ '\mLGIP\M';
update ref_hak set ket = replace(ket, 'LGIP', 'LINTANG') where ket ~ '\mLGIP\M';
CREATE OR REPLACE FUNCTION public.kabar_versi(p text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare u uuid[]; v jsonb := versi_android(); begin
  u := array(select f.id from profiles f left join versi_pakai k on k.user_id = f.id where f.active and f.role in ('surveyor','asisten_surveyor','data_processor','team_leader','admin') and versi_angka(coalesce(k.versi, '0.0.0')) < versi_angka(p));
  delete from notifications where kind = 'versi' and read_at is null and user_id = any(u);
  perform notify_users(u, 'versi', 'Perbarui LINTANG ke versi ' || p, case when v->>'baru' = p then 'Perbarui selagi ada sinyal. Mulai ' || to_char((v->>'wajib')::timestamptz at time zone 'Asia/Jakarta', 'DD/MM/YYYY') || ' aplikasi lama terkunci. Data yang belum terkirim tetap aman di HP.'
    else 'Aplikasi Android terkunci sampai diperbarui. Ketuk untuk mengunduh. Data yang belum terkirim tetap aman di HP.' end, null); return coalesce(array_length(u, 1), 0); end $function$;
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
    o := o || jsonb_build_object('k', r.k, 'nama', r.nama, 'wajib', r.wajib, 'ket', r.ket, 'cara', r.cara, 'ada', ada, 'isi', i); end loop; return o; end $function$;
CREATE OR REPLACE FUNCTION public.jaga_versi()
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare h json; m jsonb; c text; v int; tolak boolean := false; begin
  begin
    if coalesce(current_setting('request.method', true), 'GET') in ('GET','HEAD','OPTIONS') then return; end if;
    h := nullif(current_setting('request.headers', true), '')::json; if h->>'origin' is distinct from 'https://localhost' then return; end if;
    if current_setting('request.path', true) ~ '/rpc/(catat_versi|versi_android)$' then return; end if;
    m := versi_android(); if not coalesce((m->>'aktif')::boolean, false) then return; end if;
    c := coalesce(h->>'x-client-info', ''); v := versi_angka(coalesce(substring(c from 'lgip-android/([0-9.]+)'), '0.0.0'));
    tolak := v < versi_angka(m->>'versi') and not (v > 0 and c like '%;antre%');
  exception when others then return; end;
  if tolak then raise sqlstate 'PT403' using message = 'Aplikasi LINTANG di HP ini belum diperbarui. Unduh versi ' || (m->>'versi') || ' dari pemberitahuan di Beranda, lalu pasang di atas versi lama. Data yang belum terkirim tetap aman.'; end if; end $function$;
CREATE OR REPLACE FUNCTION public.catat_versi(p_versi text, p_perangkat text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare b text; l text; n int; t int; me profiles%rowtype; begin
  if my_role() is null or p_versi is null or p_versi !~ '^\d+\.\d+\.\d+$' then return; end if;
  select versi into l from versi_pakai where user_id = auth.uid(); b := versi_target(); select * into me from profiles where id = auth.uid();
  insert into versi_pakai (user_id, versi, perangkat, at) values (auth.uid(), left(p_versi, 20), left(p_perangkat, 40), now()) on conflict (user_id) do update set versi = excluded.versi, perangkat = excluded.perangkat, at = now();
  if me.role::text in ('surveyor','asisten_surveyor','data_processor') and versi_angka(p_versi) >= versi_angka(b) and versi_angka(coalesce(l, '0.0.0')) < versi_angka(b) then
    select count(*), count(*) filter (where versi_angka(coalesce(v.versi, '0.0.0')) >= versi_angka(b)) into t, n from profiles p left join versi_pakai v on v.user_id = p.id where p.active and p.role in ('surveyor','asisten_surveyor','data_processor');
    perform notify_users(array(select id from profiles where active and role in ('team_leader','admin')), 'versi_tim', me.full_name || ' sudah memakai LINTANG ' || p_versi,
      case when n = t then 'Semua ' || t || ' anggota tim sudah memakai versi terakhir.' else n || ' dari ' || t || ' anggota tim sudah memakai versi terakhir.' end, null); end if; end $function$;
CREATE OR REPLACE FUNCTION public.patok_usul_batas(p uuid, p_metode text DEFAULT 'gnss_rtk'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a assignments%rowtype; h jsonb; l ref_location%rowtype; d date; begin
  select * into a from assignments where id = p; if not found or not can_see_assignment(p) or not (is_section_head() or has_role('data_processor')) then raise exception 'Usulan batas dibuat Data Processing atau Section Head.'; end if;
  if p_metode not in ('gnss_rtk', 'gnss_statik', 'total_station') then raise exception 'Pilih cara ukur: GNSS RTK, GNSS statik, atau total station.'; end if;
  select * into l from ref_location where id = a.location_id; if not found then raise exception 'Job ini belum terikat ke blok.'; end if;
  if exists (select 1 from blok_batas where job_id = p and status = 'draf') then raise exception 'Usulan dari job ini sudah ada. Sahkan atau tolak dulu di Batas blok.'; end if;
  h := job_result(p); if coalesce((h->>'patok')::int, 0) < 3 then raise exception 'Butuh minimal 3 titik berkode patok (pbe, pbn, pbr, pbk, bt) yang lolos QA/QC.'; end if;
  if not (h->>'sah')::boolean then raise exception 'Garis batas berpotongan. Periksa urutan nomor patok dulu.'; end if;
  select max(survey_date) into d from job_point_files(p) f where qa_ok(f.id);
  return batas_masuk(jsonb_build_object('blok', coalesce(l.id_lokasi, l.code), 'kelas', 'B', 'epsg', (h->>'epsg')::int, 'metode', p_metode, 'tanggal_ukur', coalesce(d, a.work_date), 'job', a.job_code, 'berkas', 'Patok job ' || a.job_code, 'catatan', 'Diusulkan LINTANG dari titik berkode patok',
    'titik', (select jsonb_agg(jsonb_build_object('no', o, 'nama', b->>'no', 'x', b->'x', 'y', b->'y', 'z', b->'z') order by o) from jsonb_array_elements(h->'baris') with ordinality q(b, o)))); end $function$;
CREATE OR REPLACE FUNCTION public.atur_rilis(p_aksi text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v jsonb; begin
  if not is_section_head() then raise exception 'Versi aplikasi tim diatur Section Head.'; end if; select value into v from app_setting where key = 'versi_android' for update; if not v ? 'baru' then raise exception 'Tidak ada versi baru yang sedang ditawarkan.'; end if;
  if p_aksi = 'wajibkan' then v := v || jsonb_build_object('wajib', now()); perform notify_users(array(select f.id from profiles f left join versi_pakai k on k.user_id = f.id where f.active and versi_angka(coalesce(k.versi, '0.0.0')) < versi_angka(v->>'baru')), 'versi', 'LINTANG ' || (v->>'baru') || ' wajib dipasang sekarang', 'Aplikasi Android terkunci sampai diperbarui. Data yang belum terkirim tetap aman di HP.', null);
  elsif p_aksi = 'tahan' then delete from notifications where kind = 'versi' and read_at is null; update app_setting set value = v->'versi', updated_at = now() where key = 'versi'; v := v - 'baru' - 'url_baru' - 'wajib';
  else raise exception 'Pilih wajibkan atau tahan.'; end if;
  update app_setting set value = v, updated_at = now() where key = 'versi_android'; return versi_android(); end $function$;
select catat_migrasi(94, '94_v3270.sql', null, 'Nama tampilan LGIP menjadi LINTANG');
notify pgrst, 'reload schema';
do $x$ begin execute replace(pg_get_functiondef((select oid from pg_proc where pronamespace = 'public'::regnamespace and proname = 'job_make_code')), '''LGIP''', '''LINTANG'''); end $x$;
commit;
