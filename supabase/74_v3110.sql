-- =====================================================================
-- LGIP v3.11.0 — paket 2.4 kode regional dan bekal aturan untuk APK build 51 (paket 2.3b). Jalankan setelah 73. Aman dijalankan ulang.
--   Job dan proyek BARU memakai kode regional resmi (LKR, LCK, GMT, GJK, RWS, RES, SPR, SDH), sama dengan awalan ID lokasi. Kode lama tidak berubah.
-- =====================================================================
create or replace function kode_regional(p_loc uuid, p_region smallint) returns text language sql stable security definer set search_path = public as $$
  select coalesce((select a.regional_kode from ref_location l join ref_area a on a.code = l.area_code where l.id = p_loc and l.kind <> 'umum'),
    (select g.kode from ref_regional g where g.kode = case (select r.code from regions r where r.id = p_region) when 'LKC' then 'LKR' when 'CKR' then 'LCK' when 'GMTD' then 'GMT' end), (select r.code from regions r where r.id = p_region)) $$;
comment on function kode_regional(uuid, smallint) is 'Kode regional tiga huruf untuk job dan proyek baru: dari kawasan bloknya, atau dari tim bila job lintas blok';

create or replace function job_make_code(a assignments, p_old text default null) returns text language plpgsql security definer set search_path = public as $$
declare v_reg smallint; v_rc text; v_lama text; v_loc text; v_t text; v_d text; v_no int; begin
  select p.region_id, r.code into v_reg, v_lama from projects p join regions r on r.id = p.region_id where p.id = a.project_id; v_rc := coalesce(kode_regional(a.location_id, v_reg), 'LGIP');
  select code into v_loc from ref_location where id = a.location_id; select short into v_t from ref_job_type where key = a.job_type;
  v_d := to_char(coalesce(a.work_date, region_today(v_reg)), 'YYMMDD');
  if p_old like v_rc || '-%-' || v_d || '-%' or p_old like v_lama || '-%-' || v_d || '-%' then v_no := substring(p_old from '\d+$')::int;   -- wilayah dan tanggal sama: nomor urut tetap
  else insert into job_counter as j (region_id, ym, last_no) values (coalesce(v_reg, 0), v_d, 1) on conflict (region_id, ym) do update set last_no = j.last_no + 1 returning last_no into v_no; end if;
  return concat_ws('-', v_rc, coalesce(v_loc, 'LINTAS'), coalesce(a.klas, v_t, 'TOP'), coalesce(a.tipe, 'SM'), coalesce(a.objek, job_object_code(a.object_name)), v_d, lpad(v_no::text, greatest(2, length(v_no::text)), '0')); end $$;

create or replace function location_project(p_loc uuid) returns uuid language plpgsql security definer set search_path = public as $$
declare l ref_location%rowtype; t text; e int; v uuid; begin
  select * into l from ref_location where id = p_loc for update; if l.project_id is not null then return l.project_id; end if;
  if l.status <> 'baku' then return (select p.id from projects p join regions r on r.id = p.region_id where r.id = l.region_id and p.code = r.code || '-LINTAS'); end if;
  select code, utm_epsg into t, e from regions where id = l.region_id; e := coalesce(l.utm_epsg, e, 32748);
  -- proyek berkode lama untuk blok yang sama dipakai lagi, bukan dibuat ganda
  select p.id into v from projects p where p.code = t || '-' || l.code and p.region_id = l.region_id;
  if v is null then insert into projects (code, name, region_id, status, utm_epsg, crs_horizontal, start_date, created_by) values (kode_regional(l.id, l.region_id) || '-' || l.code, l.name, l.region_id, 'active', e, crs_label(e), wib_today(), null)
    on conflict (code) do update set name = excluded.name returning id into v; end if;
  update ref_location set project_id = v where id = p_loc; return v; end $$;

-- bekal HP: batas kerja, angka perimeter, dan batas jarak supaya bisa diperiksa tanpa sinyal
do $$ declare d text := pg_get_functiondef('aturan_qa()'::regprocedure); begin
  if d !~ 'perimeter_kali' then
    d := replace(d, 'jsonb_build_object(''at'', now(),', 'jsonb_build_object(''at'', now(), ''perimeter'', jsonb_build_object(''kali'', batas_angka(''perimeter_kali'', 3), ''min'', batas_angka(''perimeter_min_m'', 5), ''dalam'', batas_angka(''perimeter_dalam_m'', 50)), ''jarak'', jsonb_build_object(''batas'', batas_angka(''jarak_proyek_km'', .5), ''titik'', batas_angka(''jarak_blok_titik_km'', 5)),');
    d := replace(d, '''alat'', (select coalesce(jsonb_agg(jsonb_build_object(''code'', e.code,', '''kerja'', (select jsonb_build_object(''geom'', st_asgeojson(k.geom, 7)::jsonb, ''sumber'', k.sumber, ''pasti'', k.pasti) from batas_kerja(p.id) k), ''alat'', (select coalesce(jsonb_agg(jsonb_build_object(''id'', e.id, ''code'', e.code,');
    if d !~ 'perimeter_kali' or d !~ 'batas_kerja' or d !~ '''id'', e\.id' then raise exception 'aturan_qa tidak dikenali; skrip dihentikan'; end if; execute d; end if; end $$;

revoke all on function kode_regional(uuid, smallint), job_make_code(assignments, text), location_project(uuid) from public, anon, authenticated;
select catat_migrasi(74, '74_v3110.sql', null, 'Paket 2.4 kode regional job dan proyek baru; bekal perimeter dan jarak untuk APK build 51');
notify pgrst, 'reload schema';
