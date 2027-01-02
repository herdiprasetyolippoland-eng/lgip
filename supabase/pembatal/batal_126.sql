-- Pembatal skrip 126: fungsi kembali memakai cara lama. Hasilnya sama, hanya lebih lambat.
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 126) then raise exception 'Batalkan dulu skrip yang lebih baru dari 126.'; end if; end $$;

CREATE OR REPLACE FUNCTION public.dp_projects()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with me as (select my_personnel() p, my_region() r)
  select l.project_id from ref_location l join location_scope s on s.location_id = l.id and s.duty = 'dp' join me on s.personnel_id = me.p where l.project_id is not null
  union select l.project_id from ref_location l join me on l.region_id = me.r where l.kind = 'umum' and l.project_id is not null
  union select project_id from assignments where assigned_to = auth.uid() or auth.uid() = any(team_member_ids)
  union select project_id from data_handovers where to_user = auth.uid()
  union select x.id from projects x join me on x.region_id = me.r   -- proyek lama timnya yang tidak punya blok
    where not exists (select 1 from ref_location l where l.project_id = x.id) $function$
;
CREATE OR REPLACE FUNCTION public.field_projects()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select id from projects where region_id = my_region()
  union select l.project_id from ref_location l join location_scope s on s.location_id = l.id where s.personnel_id = my_personnel() and l.project_id is not null
  union select project_id from assignments where assigned_to = auth.uid() or auth.uid() = any(team_member_ids) $function$
;
CREATE OR REPLACE FUNCTION public.job_has_data(p_assignment uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from survey_files f left join data_handovers h on h.id = f.handover_id join assignments a on a.id = coalesce(h.assignment_id, f.assignment_id)
    where a.id = p_assignment and h.status is distinct from 'dikembalikan' and not (f.metadata ? 'product') and f.stage = 'raw' and (bagian_berkas(f.peran, f.format, f.file_name) = 'raw' or a.job_type = 'reduksi_data' and not is_doc_file(f.file_name))) $function$
;
CREATE OR REPLACE FUNCTION public.job_point_files(p uuid)
 RETURNS SETOF survey_files
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select distinct on (coalesce(f.parent_file_id, f.id)) f.* from survey_files f where f.assignment_id = p and f.stage <> 'raw' and f.peran = 'ukur' and not (f.metadata ? 'product') and exists (select 1 from survey_points s where s.file_id = f.id)
    and not exists (select 1 from data_handovers h join survey_files r on r.handover_id = h.id where r.id = f.parent_file_id and h.status = 'dikembalikan') order by coalesce(f.parent_file_id, f.id), f.uploaded_at desc $function$
;
CREATE OR REPLACE FUNCTION public.konstruksi_ringkas(p_loc uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ begin
  if coalesce(my_role()::text, '') not in ('data_processor', 'team_leader', 'head_geodetic', 'executive', 'admin') then raise exception 'Ringkasan konstruksi belum dibuka untuk peran Anda.'; end if;
  return (with l as (select x.id, x.name, x.code, x.project_id, a.name kawasan, r.name tim from ref_location x left join ref_area a on a.code = x.area_code left join regions r on r.id = x.region_id where x.kind <> 'umum' and x.status = 'baku' and x.active and (p_loc is null or x.id = p_loc) and x.project_id in (select visible_projects())),
    o as (select location_id, count(*) n, sum(coalesce((select volume from volume_oe_item i where i.oe_id = e.id and i.item = 'GAL'), 0) + coalesce((select volume from volume_oe_item i where i.oe_id = e.id and i.item = 'TIM'), 0)) oe, sum(coalesce((select sum(coalesce(i.disepakati, i.sah)) from volume_opname_item i where i.item in ('GAL', 'TIM') and i.opname_id = (select id from volume_opname n where n.oe_id = e.id and n.status = 'disepakati' order by urut desc limit 1)), 0)) sah from volume_oe e where e.status = 'disetujui' and e.location_id is not null group by 1),
    t as (select p.location_id, count(*) n, count(*) filter (where exists (select 1 from serah_petak s where s.petak_id = p.id and s.status = 'diterima')) ok from petak_lahan p where p.status = 'aktif' group by 1),
    u as (select b.location_id, count(*) n, sum((select count(distinct k.tahap) from kesesuaian_unit k where k.unit_id = b.id and k.terbaru and k.hasil = 'sesuai')) ok from unit_bangunan b where b.status = 'aktif' group by 1), nc as (select b.location_id, count(*) n from ketidaksesuaian c join unit_bangunan b on b.id = c.unit_id where c.status <> 'ditutup' group by 1),
    r as (select location_id, count(*) n, sum(panjang_m) m, sum(panjang_m * ruas_total(id)) mp, count(*) filter (where target < wib_today() and ruas_total(id) < 100) telat, (select count(*) from ruas_maju g join ruas z on z.id = g.ruas_id where z.location_id = ruas.location_id and g.status = 'diajukan') tunggu from ruas where status = 'aktif' group by 1),
    ab as (select x.location_id, count(*) n, count(*) filter (where exists (select 1 from asbuilt_revisi q where q.objek_id = x.id and q.status = 'berlaku')) ok from asbuilt_objek x where x.status = 'aktif' group by 1), s as (select location_id, count(*) n, count(*) filter (where status = 'diserahkan') ok from aset where status <> 'nonaktif' group by 1)
    select jsonb_build_object('tahap_unit', (select count(*) from ref_tahap_unit), 'blok', coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'nama', l.name, 'kawasan', l.kawasan, 'tim', l.tim, 'volume', case when o.n > 0 then jsonb_build_object('oe', round(o.oe), 'sah', round(o.sah), 'persen', round(100 * o.sah / nullif(o.oe, 0), 1)) end, 'lahan', case when t.n > 0 then jsonb_build_object('n', t.n, 'ok', t.ok, 'persen', round(100.0 * t.ok / t.n, 1)) end,
        'unit', case when u.n > 0 then jsonb_build_object('n', u.n, 'persen', round(100.0 * u.ok / (u.n * (select count(*) from ref_tahap_unit)), 1), 'nc', coalesce(nc.n, 0)) end, 'ruas', case when r.n > 0 then jsonb_build_object('n', r.n, 'meter', r.m, 'persen', round(r.mp / r.m, 1), 'telat', r.telat, 'tunggu', r.tunggu) end, 'asbuilt', case when ab.n > 0 then jsonb_build_object('n', ab.n, 'ok', ab.ok, 'persen', round(100.0 * ab.ok / ab.n, 1)) end, 'aset', case when s.n > 0 then jsonb_build_object('n', s.n, 'ok', s.ok, 'persen', round(100.0 * s.ok / s.n, 1)) end) order by l.kawasan, l.name) filter (where coalesce(o.n, t.n, u.n, r.n, ab.n, s.n) is not null), '[]'))
    from l left join o on o.location_id = l.id left join t on t.location_id = l.id left join u on u.location_id = l.id left join nc on nc.location_id = l.id left join r on r.location_id = l.id left join ab on ab.location_id = l.id left join s on s.location_id = l.id); end $function$
;
CREATE OR REPLACE FUNCTION public.kpi_tampil(p_bulan date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u uuid := auth.uid(); r text := my_role()::text; b date := date_trunc('month', coalesce(p_bulan, wib_today()))::date; siapa uuid[]; hasil jsonb; sh jsonb; begin
  if u is null or r is null then raise exception 'Masuk dulu.'; end if; if b > wib_today() then b := date_trunc('month', wib_today())::date; end if;
  if r in ('team_leader','admin','head_geodetic','executive') then select array_agg(id) into siapa from profiles where active; sh := kpi_sh(b);
  elsif r = 'data_processor' then siapa := array[u]; elsif r = 'surveyor' then siapa := u || asisten_pic(u, b); else raise exception 'Skor KPI tidak ditampilkan untuk peran ini.'; end if;
  perform set_config('lgip.kpi', 'ya', true);
  select coalesce(jsonb_agg(to_jsonb(k) || jsonb_build_object('lalu', l.skor, 'tim', g.name, 'kode_tim', g.code, 'ast_tepat', case when k.role = 'asisten_surveyor' then kpi_ast(k.user_id, b, 'tepat') end, 'ast_ok', case when k.role = 'asisten_surveyor' then kpi_ast(k.user_id, b, 'ok') end) order by k.region_id, array_position(array['data_processor','surveyor','asisten_surveyor'], k.role::text), k.full_name), '[]') into hasil
    from v_kpi_person_month k left join v_kpi_person_month l on l.user_id = k.user_id and l.bulan = (b - interval '1 month')::date left join regions g on g.id = k.region_id where k.bulan = b and k.user_id = any(siapa);
  perform set_config('lgip.kpi', '', true);
  return jsonb_build_object('bulan', b, 'peran', r, 'sh', sh, 'orang', hasil, 'target', (select jsonb_object_agg(key, target) from kpi_targets)); end $function$
;
CREATE OR REPLACE FUNCTION public.realisasi_harian(p uuid)
 RETURNS TABLE(tgl date, titik_kirim integer, titik_ketik integer, luas_ketik numeric, cuaca text, hujan boolean, dari_catatan boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    from h left join kirim k using (tgl) left join ketik t using (tgl) left join cu c using (tgl) where h.tgl is not null order by 1 $function$
;
CREATE OR REPLACE FUNCTION public.ruas_persen(p uuid)
 RETURNS TABLE(tahap text, nama text, urut integer, bobot numeric, meter numeric, persen numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select t.kode, t.nama, t.urut, t.bobot, q.m, round(100 * q.m / r.panjang_m, 1) from ruas r join ref_tahap_ruas t on t.jenis = ruas_kelompok(r.jenis)
    cross join lateral (select coalesce((select sum(upper(x) - lower(x)) from unnest((select range_agg(numrange(least(g.dari_m, r.panjang_m), least(g.sampai_m, r.panjang_m))) from ruas_maju g where g.ruas_id = r.id and g.tahap = t.kode and g.status = 'sah')) x), 0) m) q where r.id = p order by t.urut $function$
;
CREATE OR REPLACE FUNCTION public.sumber_berkas(p uuid)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select distinct u from survey_files f cross join lateral unnest(coalesce((select array_agg(z::uuid) from jsonb_array_elements_text(case jsonb_typeof(f.metadata->'source_file_ids') when 'array' then f.metadata->'source_file_ids' else '[]' end) z), array[f.parent_file_id])) u where f.id = p and u is not null $function$
;
CREATE OR REPLACE FUNCTION public.syarat_job(a assignments, p_arah text)
 RETURNS SETOF ref_job_syarat
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select distinct on (x.k) x.* from ref_job_syarat x, lateral (select coalesce((select sifat from ref_job_opsi where grup = 'type' and kode = a.tipe), case when a.tipe = 'SO' then 'stakeout' else 'ukur' end) as s) t
    where x.arah = p_arah and x.sifat = t.s and (x.objek = a.objek or x.objek = '*' and (p_arah = 'input' or not exists (select 1 from ref_job_syarat y where y.arah = 'hasil' and y.sifat = t.s and y.objek = a.objek))) order by x.k, x.objek = '*' $function$
;
CREATE OR REPLACE FUNCTION public.visible_jobs()
 RETURNS SETOF uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare r text := my_role()::text; u uuid := auth.uid(); begin   -- isinya sama dengan can_see_assignment()
  if r = 'data_processor' then return query select a.id from assignments a where a.assigned_to = u or a.team_member_ids @> array[u] or a.project_id in (select dp_projects());
  elsif r is null or r in ('surveyor','asisten_surveyor') then return query select a.id from assignments a where a.assigned_to = u or a.team_member_ids @> array[u];
  else return query select a.id from assignments a where a.assigned_to = u or a.team_member_ids @> array[u] or exists (select 1 from projects p where p.id = a.project_id and can_see_region(p.region_id)); end if; end $function$
;
CREATE OR REPLACE FUNCTION public.visible_projects()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select dp_projects() where my_role() = 'data_processor'
  union all select field_projects() where my_role() in ('surveyor','asisten_surveyor')
  union all select id from projects where not is_scoped() and can_see_region(region_id) $function$
;

delete from skema_migrasi where nomor = 126;
notify pgrst, 'reload schema';
commit;
