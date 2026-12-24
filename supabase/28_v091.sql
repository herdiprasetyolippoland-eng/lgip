-- =====================================================================
-- LGIP v0.9.1 — lokasi blok dan peringatan otomatis. Jalankan setelah 27. Aman dijalankan ulang.
--   ref_location.titik_sumber : asal titik blok (batas, peta, checkin, perkiraan)
--   ref_area.lat/lon          : pusat kawasan, dipakai hanya bila blok belum punya titik
--   A20 lewat perkiraan selesai, A21 alat belum kembali, A22 data belum diolah + notifikasi ke penanggung jawab
-- =====================================================================
alter table ref_location add column if not exists titik_sumber text, add column if not exists titik_oleh uuid references profiles(id), add column if not exists titik_at timestamptz;
do $$ begin if not exists (select 1 from pg_constraint where conname = 'ref_location_titik_sumber') then alter table ref_location add constraint ref_location_titik_sumber check (titik_sumber in ('batas','peta','checkin','perkiraan')); end if; end $$;
alter table ref_area add column if not exists lat float8, add column if not exists lon float8;

-- titik awal dari OpenStreetMap (© kontributor OpenStreetMap): perkiraan, untuk letak di peta, bukan koordinat ukur
update ref_area a set lat = v.lat, lon = v.lon from (values ('LKCT',-6.2273,106.6069),('LKW',-6.2320,106.5980),('LKN',-6.1979,106.6364),('LVS',-6.2668,106.5809),('LCK',-6.3389,107.1519),('GMTD',-5.1696,119.3907)) v(code, lat, lon) where a.code = v.code and a.lat is null;
update ref_location l set lat = v.lat, lon = v.lon, titik_sumber = 'perkiraan', titik_at = now() from (values ('CESSENCE',-6.22383,106.58533),('CPRIVE',-6.27078,106.58875),('METROPLS',-6.19790,106.63640),('TRIVIUM',-6.33137,107.12892),('HIVEMTR',-6.34582,107.16643),('HIVEMJP',-6.34325,107.15450),
  ('PUNCAK',-6.70721,107.04743),('SICC',-6.55905,106.84808),('TJBURUNG',-6.03355,106.63496),('HVMANADO',1.50884,124.90952),('LABERSA',0.45647,101.48023),('TNS',-6.94932,110.37984)) v(code, lat, lon) where l.code = v.code and l.kind <> 'umum' and l.lat is null and l.titik_sumber is null;

-- ---------- siapa boleh mengisi lokasi blok ----------
create or replace function boleh_blok(p uuid) returns boolean language sql stable security definer set search_path = public as $$
  select is_section_head() or has_role('data_processor') and p in (select visible_locations()) $$;
create or replace function di_indonesia(p_lat float8, p_lon float8) returns boolean language sql immutable as $$ select coalesce(p_lat between -11.5 and 6.5 and p_lon between 94.5 and 141.5, false) $$;

-- p: [{id, lat, lon}]
create or replace function set_titik(p jsonb, p_sumber text default 'peta') returns jsonb language plpgsql security definer set search_path = public as $$
declare x jsonb; l ref_location%rowtype; la float8; lo float8; n int := 0; b geometry; begin
  if not (is_section_head() or has_role('data_processor')) then raise exception 'Lokasi blok diisi Section Head atau Data Processing.'; end if;
  if p_sumber not in ('peta','checkin') then raise exception 'Asal titik tidak dikenal.'; end if;
  for x in select * from jsonb_array_elements(p) loop
    select * into l from ref_location where id = (x->>'id')::uuid and kind <> 'umum' for update; if not found or not boleh_blok(l.id) then raise exception 'Blok tidak ditemukan atau di luar wilayah kerja Anda.'; end if;
    la := (x->>'lat')::float8; lo := (x->>'lon')::float8; if not di_indonesia(la, lo) then raise exception 'Koordinat % di luar Indonesia. Urutannya lintang lalu bujur, contoh -6.2273, 106.6069.', l.name; end if;
    if l.titik_sumber in ('peta','batas','checkin') and not is_section_head() then raise exception 'Titik % sudah dipastikan. Perubahan hanya oleh Section Head.', l.name; end if;
    select boundary into b from projects where id = l.project_id; if b is not null and not st_dwithin(b::geography, st_setsrid(st_makepoint(lo, la), 4326)::geography, 50) then raise exception 'Titik % berada di luar batas proyeknya.', l.name; end if;
    update ref_location set lat = la, lon = lo, titik_sumber = p_sumber, titik_oleh = auth.uid(), titik_at = now() where id = l.id; n := n + 1; end loop;
  return jsonb_build_object('n', n); end $$;

-- batas proyek ikut menentukan titik bloknya
create or replace function batas_ke_titik() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if new.boundary is not null then update ref_location l set lat = st_y(q.g), lon = st_x(q.g), titik_sumber = 'batas', titik_oleh = auth.uid(), titik_at = now() from (select st_pointonsurface(new.boundary) g) q
    where l.project_id = new.id and l.kind <> 'umum' and (l.lat is null or l.titik_sumber is distinct from 'peta' or not st_covers(new.boundary, st_setsrid(st_makepoint(l.lon, l.lat), 4326))); end if; return null; end $$;
drop trigger if exists trg_batas_titik on projects; create trigger trg_batas_titik after insert or update of boundary on projects for each row execute function batas_ke_titik();

-- jarak posisi ke blok. jauh: > 500 m dari batas, > 5 km dari titik blok, > 15 km dari pusat kawasan
create or replace function jarak_blok(p_loc uuid, p_lat float8, p_lon float8) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('km', round(d::numeric, 1), 'jauh', d > lim) from (select case when p.boundary is not null then st_distance(p.boundary::geography, t) else st_distance(st_setsrid(st_makepoint(coalesce(l.lon, a.lon), coalesce(l.lat, a.lat)), 4326)::geography, t) end / 1000 d,
      case when p.boundary is not null then .5 when l.lat is not null then 5 else 15 end lim
    from ref_location l left join projects p on p.id = l.project_id left join ref_area a on a.code = l.area_code cross join lateral (select st_setsrid(st_makepoint(p_lon, p_lat), 4326)::geography t) z where l.id = p_loc and l.kind <> 'umum' and p_lat is not null) q where d is not null $$;

-- daftar blok untuk halaman Lokasi Blok: titik, batas, job berjalan, dan usulan dari check-in yang teliti dan tidak jauh
create or replace function blok_lokasi() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(q) order by q.urut, q.sort, q.nama), '[]') from (
    select l.id, l.code as kode, l.name as nama, l.region_id, l.area_code as kaw, coalesce(a.name, 'Lainnya') as kawasan, coalesce(a.sort, 99) as urut, l.sort, l.lat, l.lon, l.titik_sumber as sumber, o.full_name as oleh, l.titik_at as at, a.lat as klat, a.lon as klon,
      p.id as proyek, p.planned_area_ha as luas_ha, case when p.boundary is not null then st_asgeojson(st_simplifypreservetopology(p.boundary, .000005), 6)::jsonb end as batas,
      (select count(*) from assignments j where j.location_id = l.id and j.status in ('planned','in_progress','returned','submitted')) as job,
      (select jsonb_build_object('lat', u.la, 'lon', u.lo, 'n', u.n, 'akurasi', u.ak, 'sebar', u.sb) from (select percentile_cont(.5) within group (order by c.lat) la, percentile_cont(.5) within group (order by c.lon) lo, count(*) n, round(avg(c.accuracy_m)) ak, round(((max(c.lat) - min(c.lat)) + (max(c.lon) - min(c.lon)))::numeric * 111000) sb
         from field_checkins c join assignments j on j.id = c.assignment_id where j.location_id = l.id and c.kind <> 'check_out' and c.accuracy_m <= 50 and c.lat is not null and not coalesce((jarak_blok(l.id, c.lat, c.lon)->>'jauh')::boolean, false)) u where u.n > 0 and u.sb < 3000) as usulan
    from ref_location l left join ref_area a on a.code = l.area_code left join projects p on p.id = l.project_id left join profiles o on o.id = l.titik_oleh
    where l.kind <> 'umum' and l.status = 'baku' and l.active and boleh_blok(l.id)) q $$;

-- ---------- job aktif di peta: posisi check-in, lalu blok, lalu kawasan ----------
create or replace function job_aktif() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(q) order by q.di_lokasi desc, q.est->>'tgl'), '[]') from (
    select a.id, a.job_code as kode, a.title as judul, a.category as kategori, rg.code as wilayah, coalesce(l.name, a.location_text) as lokasi, a.due_date as tenggat, t.k as tahap, a.kerja->t.k as status, perkiraan(a.kerja->t.k, a.due_date) as est, pf.full_name as pic,
      case when t.k = 'lapangan' then alat_teks(array(select x::uuid from jsonb_array_elements_text(coalesce(a.kerja->'alat', '[]')) x), a.kerja->>'alat_lain') end as alat, coalesce(tm.tim, '[]') as tim, coalesce(tm.n, 0) as di_lokasi,
      coalesce(tm.lat, l.lat, ar.lat) as lat, coalesce(tm.lon, l.lon, ar.lon) as lon, case when tm.lat is not null then 'check-in' when l.lat is not null then case when l.titik_sumber = 'perkiraan' then 'perkiraan' else 'blok' end when ar.lat is not null then 'kawasan' end as titik,
      tm.jauh as jauh_km, perkiraan(a.kerja->t.k, a.due_date)->>'dari' = 'pic' and (a.kerja->t.k->>'est')::date < region_today(p.region_id) as lewat
    from assignments a join projects p on p.id = a.project_id left join regions rg on rg.id = p.region_id left join ref_location l on l.id = a.location_id left join ref_area ar on ar.code = l.area_code left join profiles pf on pf.id = a.assigned_to
      cross join lateral (select case when a.kerja #>> '{lapangan,mulai}' is not null and a.kerja #>> '{lapangan,selesai}' is null then 'lapangan' when a.kerja #>> '{olah,mulai}' is not null and a.kerja #>> '{olah,selesai}' is null then 'olah' when a.kerja #>> '{studio,mulai}' is not null and a.kerja #>> '{studio,selesai}' is null then 'studio' end as k) t
      left join lateral (select jsonb_agg(jsonb_build_object('nama', o.full_name, 'peran', o.role, 'at', c.at, 'di_lokasi', c.sini and not c.jh, 'km', case when c.jh then c.km end) order by c.sini and not c.jh desc, o.id = a.assigned_to desc) as tim, count(*) filter (where c.sini and not c.jh) as n, max(c.km) filter (where c.jh) as jauh,
          (array_agg(c.lat order by c.sini desc, o.id = a.assigned_to desc, c.at desc) filter (where c.lat is not null and not c.jh))[1] as lat, (array_agg(c.lon order by c.sini desc, o.id = a.assigned_to desc, c.at desc) filter (where c.lat is not null and not c.jh))[1] as lon
        from profiles o join lateral (select c.at, c.lat, c.lon, coalesce((z.j->>'jauh')::boolean, false) as jh, (z.j->>'km')::numeric as km, c.kind in ('check_in','position') and c.at > now() - interval '14 hours' and not exists (select 1 from field_checkins n where n.user_id = o.id and n.at > c.at and (n.kind = 'check_out' or n.assignment_id is distinct from a.id)) as sini
            from field_checkins c left join lateral (select jarak_blok(a.location_id, c.lat, c.lon) j) z on true where c.user_id = o.id and c.assignment_id = a.id order by c.at desc limit 1) c on true
        where t.k = 'lapangan' and (o.id = a.assigned_to or o.id = any(a.team_member_ids))) tm on true
    where t.k is not null and a.status in ('planned','in_progress','returned','submitted') and not a.on_hold and a.id in (select visible_jobs())) q $$;

-- ---------- peringatan otomatis ----------
insert into alert_rules (code, name, severity, escalate_after_hours, escalation_path, params) values
  ('A20_EST_LEWAT', 'Job lewat perkiraan selesai', 'warning', 24, '{team_leader,head_geodetic}', '{"days": 0}'),
  ('A21_ALAT_BELUM_KEMBALI', 'Alat belum dikembalikan setelah pengukuran selesai', 'warning', 24, '{team_leader}', '{"hours": 24}'),
  ('A22_OLAH_BELUM_MULAI', 'Data sudah diterima tetapi belum mulai diolah', 'warning', 24, '{team_leader,head_geodetic}', '{"hours": 24}') on conflict (code) do nothing;

create or replace function generate_alerts_ext_v091() returns void language plpgsql security definer set search_path = public as $$
declare r record; h int; d int; begin
  -- A20: perkiraan selesai yang diisi petugas sendiri sudah lewat. Tahap lapangan/studio yang juga lewat tenggat cukup diwakili A01.
  select coalesce((params->>'days')::int, 0) into d from alert_rules where code = 'A20_EST_LEWAT';
  for r in select a.id, a.job_code, a.title, a.project_id, p.region_id, a.assigned_to, t.k, t.l, a.kerja->t.k as s, region_today(p.region_id) - (a.kerja->t.k->>'est')::date as telat
      from assignments a join projects p on p.id = a.project_id cross join (values ('lapangan','Pengukuran'),('olah','Olah data'),('studio','Job studio')) t(k, l)
      where a.status in ('planned','in_progress','returned','submitted') and not a.on_hold and a.kerja->t.k->>'mulai' is not null and a.kerja->t.k->>'selesai' is null and (a.kerja->t.k->>'est')::date + d < region_today(p.region_id) and (t.k = 'olah' or a.due_date >= region_today(p.region_id)) loop
    perform upsert_alert('A20_EST_LEWAT', 'A20:' || r.id || ':' || r.k, 'assignment', r.id, r.project_id, r.region_id, coalesce((r.s->>'oleh_id')::uuid, r.assigned_to), format('%s lewat perkiraan %s hari: %s', r.l, r.telat, r.job_code),
      format('%s. Perkiraan selesai %s, progres %s%%, oleh %s', r.title, to_char((r.s->>'est')::date, 'DD-MM-YYYY'), coalesce(r.s->>'pct', '0'), coalesce(r.s->>'oleh', '-')), 'Tekan Job Selesai bila sudah selesai, atau perbarui status dengan perkiraan baru dan kendalanya.'); end loop;

  -- A21: pemakaian alat masih terbuka padahal job-nya sudah tidak memakai alat itu
  select coalesce((params->>'hours')::int, 24) into h from alert_rules where code = 'A21_ALAT_BELUM_KEMBALI';
  for r in select u.id, e.code, e.brand_model, e.region_id, q.full_name, q.profile_id, a.id as job, a.job_code, a.project_id, z.sejak from equipment_usage u join equipment e on e.id = u.equipment_id join personnel q on q.id = u.personnel_id left join assignments a on a.id = u.assignment_id
      cross join lateral (select case when a.id is null then u.out_at + interval '2 days' when a.kerja #>> '{lapangan,mulai}' is not null and a.kerja #>> '{lapangan,selesai}' is null and a.status in ('planned','in_progress','returned') then null when a.kerja #>> '{lapangan,selesai}' is not null then (a.kerja #>> '{lapangan,selesai}')::timestamptz when a.status in ('approved','cancelled') then a.updated_at end as sejak) z
      where u.in_at is null and z.sejak < now() - make_interval(hours => h)
        and not exists (select 1 from assignments b where b.assigned_to = q.profile_id and b.id is distinct from a.id and b.status in ('planned','in_progress','returned') and b.kerja->'alat' ? e.id::text and b.kerja #>> '{lapangan,mulai}' is not null and b.kerja #>> '{lapangan,selesai}' is null) loop
    perform upsert_alert('A21_ALAT_BELUM_KEMBALI', 'A21:' || r.id, 'equipment_usage', r.id, r.project_id, r.region_id, r.profile_id, format('%s belum dikembalikan', r.code), concat_ws('. ', r.brand_model, 'Dibawa ' || r.full_name, 'Job ' || r.job_code, 'Selesai dipakai ' || to_char(r.sejak at time zone 'Asia/Jakarta', 'DD-MM-YYYY')),
      'Serahkan alat ke Data Processing wilayah. Data Processing mencatat alat kembali di Pemakaian alat.'); end loop;

  -- A22: kiriman diterima, tetapi Job Mulai olah data belum ditekan
  select coalesce((params->>'hours')::int, 24) into h from alert_rules where code = 'A22_OLAH_BELUM_MULAI';
  for r in select a.id, a.job_code, a.title, a.project_id, p.region_id, min(x.received_at) as sejak, (array_agg(x.received_by order by x.received_at desc))[1] as oleh from data_handovers x join assignments a on a.id = x.assignment_id join projects p on p.id = a.project_id
      where x.status = 'diterima' and a.kerja #>> '{olah,mulai}' is null and a.category <> 'studio' and a.status in ('planned','in_progress','returned','submitted') and not a.on_hold and not exists (select 1 from processing_reports k where k.assignment_id = a.id and k.status in ('submitted','approved')) group by 1, 2, 3, 4, 5 having min(x.received_at) < now() - make_interval(hours => h) loop
    perform upsert_alert('A22_OLAH_BELUM_MULAI', 'A22:' || r.id, 'assignment', r.id, r.project_id, r.region_id, coalesce(r.oleh, location_processor(r.id)), format('Data belum diolah: %s', r.job_code), format('%s. Diterima %s', r.title, to_char(r.sejak at time zone 'Asia/Jakarta', 'DD-MM-YYYY HH24:MI')),
      'Unduh data di Ruang Olah lalu tekan Job Mulai. Bila datanya kurang, kembalikan ke PIC dengan catatan.'); end loop; end $$;
revoke all on function generate_alerts_ext_v091() from public, anon, authenticated;

-- A15 hanya untuk data yang sudah diolah tetapi hasilnya belum dikirim; belum mulai = A22, lewat perkiraan = A20
do $$ declare s text := pg_get_functiondef('generate_alerts_ext_v040()'::regprocedure); t text := s; begin if s like '%{olah,selesai}%' then return; end if;
  s := replace(s, 'where h.status = ''diterima''', 'where h.status = ''diterima'' and exists (select 1 from assignments ja where ja.id = h.assignment_id and (ja.kerja #>> ''{olah,selesai}'' is not null or ja.kerja #>> ''{olah,mulai}'' is not null and ja.kerja #>> ''{olah,est}'' is null))');
  if s = t then raise exception 'Fungsi A15 tidak dikenali'; end if; execute s; end $$;

-- Data Processing ikut melihat ketiga peringatan ini di wilayahnya
do $$ declare q text; begin select pg_get_expr(polqual, polrelid) into q from pg_policy where polrelid = 'alerts'::regclass and polname = 'alerts_read'; if q like '%A21_ALAT%' then return; end if;
  if q not like '%''A15_PROCESSING_OVERDUE''::text%' then raise exception 'Aturan baca peringatan tidak dikenali'; end if;
  execute 'alter policy alerts_read on alerts using (' || replace(q, '''A15_PROCESSING_OVERDUE''::text', '''A15_PROCESSING_OVERDUE''::text, ''A20_EST_LEWAT''::text, ''A21_ALAT_BELUM_KEMBALI''::text, ''A22_OLAH_BELUM_MULAI''::text') || ')'; end $$;

-- satu notifikasi saat peringatan muncul (penanggung jawab), satu lagi ke Section Head bila belum ditangani
create or replace function alert_notify() returns trigger language plpgsql security definer set search_path = public as $$ declare j uuid; w uuid[]; begin
  if new.rule_code not in ('A01_ASSIGN_OVERDUE','A14_HANDOVER_WAITING','A15_PROCESSING_OVERDUE','A20_EST_LEWAT','A21_ALAT_BELUM_KEMBALI','A22_OLAH_BELUM_MULAI') then return null; end if;
  j := case new.entity_type when 'assignment' then new.entity_id when 'equipment_usage' then (select assignment_id from equipment_usage where id = new.entity_id) when 'data_handover' then (select assignment_id from data_handovers where id = new.entity_id) end;
  if tg_op = 'INSERT' then w := array[new.responsible_id]; if new.rule_code = 'A21_ALAT_BELUM_KEMBALI' then w := w || array(select id from profiles where active and role = 'data_processor' and region_id = new.region_id); end if;
  elsif new.status = 'escalated' and old.status <> 'escalated' then w := array(select id from profiles where active and role in ('team_leader','admin')); else return null; end if;
  perform notify_users(array_remove(w, null), 'peringatan', case when tg_op = 'INSERT' then 'Peringatan: ' else 'Belum ditangani: ' end || new.title, coalesce(case when tg_op = 'INSERT' then new.recommendation end, new.detail), j); return null; end $$;
revoke all on function alert_notify(), batas_ke_titik() from public, anon, authenticated;
drop trigger if exists trg_alert_notify on alerts; create trigger trg_alert_notify after insert or update of status on alerts for each row execute function alert_notify();

create or replace function set_alert_rule(p_code text, p_active boolean, p_batas numeric default null) returns void language plpgsql security definer set search_path = public as $$ declare k text; begin
  if not is_section_head() then raise exception 'Batas peringatan diatur Section Head.'; end if; if p_batas < 0 or p_batas > 720 then raise exception 'Isi batas antara 0 dan 720.'; end if;
  select x into k from alert_rules, jsonb_object_keys(params) x where code = p_code and x in ('hours','days','days_before','days_before_due') limit 1;
  update alert_rules set active = p_active, params = case when k is null or p_batas is null then params else params || jsonb_build_object(k, p_batas::int) end where code = p_code; if not found then raise exception 'Aturan tidak ditemukan.'; end if; end $$;

do $$ declare f text; begin foreach f in array array['boleh_blok(uuid)','di_indonesia(float8,float8)','set_titik(jsonb,text)','jarak_blok(uuid,float8,float8)','blok_lokasi()','job_aktif()','set_alert_rule(text,boolean,numeric)'] loop execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop; end $$;
