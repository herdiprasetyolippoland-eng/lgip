-- =====================================================================
-- LGIP v3.6.0 — Fase 2 paket 2.2: satu kolom per makna pada tabel job (langkah 1 dan 2)
--   1. ref_job_opsi.prioritas : prioritas tiap klasifikasi (P1 sampai P4) di Data induk, wajib untuk klasifikasi.
--                               ORIG = P2 (keputusan Section Head 31 Desember 2026)
--   2. assignments.prio       : diisi database dari klasifikasi, bukan lagi dari daftar di dalam kode. Ubah prioritas di Data
--                               induk memperbarui job yang masih berjalan; job selesai tidak berubah
--   3. job_durasi()           : tenggat selalu cocok dengan lama pekerjaan; tenggat yang diganti langsung melepas lama pekerjaan
--   4. v_job_board            : prioritas dibaca dari kolom job
--   5. job_kolom_periksa()    : mencari job yang kolom hitungannya berbeda; job_kolom_samakan() membetulkan job berjalan
-- Belum ada kolom yang dibuang (langkah 3 menunggu persetujuan tersendiri). Aman dijalankan ulang.
-- =====================================================================

alter table ref_job_opsi add column if not exists prioritas smallint;
insert into ref_job_opsi (grup, kode, nama, sort, prioritas) values ('klasifikasi', 'ORIG', 'Topography Original', 2, 2) on conflict do nothing;
update ref_job_opsi set prioritas = case kode when 'LAC' then 1 when 'MPL' then 1 when 'TOP' then 2 when 'DBS' then 2 when 'ORIG' then 2 when 'ENG' then 3 when 'PROJ' then 4 else 2 end where grup = 'klasifikasi' and prioritas is null;
update ref_job_opsi set ket = 'Area yang belum punya data lapangan atau pemutakhiran topografi; dasar untuk masterplanning dan engineering sesudahnya. Bukan untuk MC(0) atau opname pada fase konstruksi.' where grup = 'klasifikasi' and kode = 'ORIG' and ket is null;
alter table ref_job_opsi drop constraint if exists ref_job_opsi_prioritas_check;
alter table ref_job_opsi add constraint ref_job_opsi_prioritas_check check ((grup = 'klasifikasi') = (prioritas is not null) and coalesce(prioritas, 1) between 1 and 4);
comment on column ref_job_opsi.prioritas is 'Prioritas job klasifikasi ini, 1 = paling tinggi sampai 4; wajib untuk klasifikasi (v3.6.0)';

do $$ begin if exists (select 1 from pg_attribute where attrelid = 'assignments'::regclass and attname = 'prio' and attgenerated <> '') then alter table assignments alter column prio drop expression; end if; end $$;
create or replace function prioritas_klas(p text) returns smallint language sql stable set search_path = public as $$ select prioritas from ref_job_opsi where grup = 'klasifikasi' and kode = p $$;
comment on column assignments.prio is 'P1 sampai P4, diisi database dari prioritas klasifikasi di Data induk (v3.6.0)';
comment on column assignments.priority is 'Tidak dipakai lagi sejak v3.6.0; menunggu dibuang. Urgensi permintaan ada di Work Order.';

create or replace function job_prio() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if tg_op = 'INSERT' or new.klas is distinct from old.klas or old.prio is null or current_setting('lgip.hitung_ulang', true) = 'on' then new.prio := prioritas_klas(new.klas); else new.prio := old.prio; end if; return new; end $$;
revoke all on function job_prio() from public, anon, authenticated;
drop trigger if exists trg_0_prio on assignments;
create trigger trg_0_prio before insert or update on assignments for each row execute function job_prio();      -- sesudah trg_0_job_opsi, yang mengisi klasifikasi

create or replace function opsi_prioritas_ikut() returns trigger language plpgsql security definer set search_path = public as $$ begin
  perform set_config('lgip.hitung_ulang', 'on', true);
  update assignments set prio = new.prioritas where klas = new.kode and status in ('planned', 'in_progress', 'returned', 'submitted') and prio is distinct from new.prioritas;
  perform set_config('lgip.hitung_ulang', '', true); return new; end $$;
revoke all on function opsi_prioritas_ikut() from public, anon, authenticated;
drop trigger if exists trg_prioritas_ikut on ref_job_opsi;
create trigger trg_prioritas_ikut after update of prioritas on ref_job_opsi for each row when (new.grup = 'klasifikasi' and new.prioritas is distinct from old.prioritas) execute function opsi_prioritas_ikut();

CREATE OR REPLACE FUNCTION public.job_durasi()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$ begin
  -- tenggat diganti langsung tanpa mengubah lama pekerjaan: tenggat itu yang berlaku, lama pekerjaan dilepas
  if tg_op = 'UPDATE' and new.durasi_hari is not null and new.due_date is distinct from old.due_date and (new.durasi_hari, new.durasi_penuh, new.work_date) is not distinct from (old.durasi_hari, old.durasi_penuh, old.work_date) then new.durasi_hari := null; return new; end if;
  if new.durasi_hari is not null and (tg_op = 'INSERT' or (new.durasi_hari, new.durasi_penuh, new.work_date) is distinct from (old.durasi_hari, old.durasi_penuh, old.work_date)) then new.due_date := hari_kerja_ke(new.work_date, new.durasi_hari, new.durasi_penuh); end if; return new; end $function$;

CREATE OR REPLACE FUNCTION public.job_opsi()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare o ref_job_opsi%rowtype; t ref_job_opsi%rowtype; begin
  new.bagian := nullif(regexp_replace(trim(coalesce(new.bagian, '')), '\s+', ' ', 'g'), '');
  if new.objek is null then
    new.tipe := coalesce(new.tipe, case when new.job_type in ('stake_out','bouwplank') then 'SO' else 'SM' end);
    new.klas := coalesce(new.klas, case when new.job_type = 'batas' then 'LAC' when new.job_type in ('stake_out','bouwplank','as_built','volume') then 'PROJ' when new.job_type = 'utilitas' then 'ENG' when new.job_type in ('verifikasi','drafting','peta_layout','analisis') then 'MPL' when new.job_type in ('reduksi_data','olah_data','laporan','update_database','studio_lainnya') then 'DBS' else 'TOP' end);
    return new; end if;
  if tg_op = 'UPDATE' and coalesce(current_setting('lgip.hitung_ulang', true), '') <> 'on' and (new.klas, new.tipe, new.objek, new.bagian, new.category) is not distinct from (old.klas, old.tipe, old.objek, old.bagian, old.category) then new.job_type := old.job_type; new.object_name := old.object_name; return new; end if;
  select * into o from ref_job_opsi where grup = 'object' and kode = new.objek; if not found then raise exception 'Object pekerjaan tidak dikenal.'; end if;
  select * into t from ref_job_opsi where grup = 'type' and kode = new.tipe; if not found then raise exception 'Pilih type job.'; end if;
  if not exists (select 1 from ref_job_opsi where grup = 'klasifikasi' and kode = new.klas) then raise exception 'Pilih klasifikasi job.'; end if;
  new.object_name := concat_ws(' ', o.nama, new.bagian);
  new.job_type := case when new.category = 'studio' then case when studio_job_type(new.job_type) then new.job_type else 'olah_data' end when t.sifat = 'stakeout' then coalesce(o.aturan_stakeout, 'stake_out') else coalesce(o.aturan_ukur, 'topografi') end;
  return new; end $function$;

CREATE OR REPLACE FUNCTION public.job_standard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_reg smallint; t ref_job_type%rowtype; v_loc text; begin
v_reg := (select region_id from projects where id = new.project_id);
if new.location_id is null and nullif(trim(new.location_text), '') is not null and v_reg is not null then new.location_id := location_get(v_reg, new.location_text); end if;
select name into v_loc from ref_location where id = new.location_id;
if new.location_id is not null then new.location_text := v_loc; end if;
select * into t from ref_job_type where key = new.job_type;
if nullif(trim(new.object_name), '') is not null then
new.object_name := trim(new.object_name); new.title := concat_ws(' · ', coalesce(opsi_nama('type', new.tipe), split_part(coalesce(t.name, 'Job'), ' / ', 1)), v_loc, new.object_name); end if;
if tg_op = 'UPDATE' and old.job_code is not null then
new.job_code := old.job_code;
-- kode mengikuti isian selama job belum diterima; setelah diterima kode tidak berubah lagi
if old.accepted_at is null and old.status = 'planned' and coalesce(current_setting('lgip.hitung_ulang', true), '') <> 'on' and (new.project_id, new.location_id, new.job_type, new.object_name, new.work_date, new.klas, new.tipe, new.objek) is distinct from (old.project_id, old.location_id, old.job_type, old.object_name, old.work_date, old.klas, old.tipe, old.objek)
and not exists (select 1 from survey_files where assignment_id = new.id) then new.job_code := job_make_code(new, old.job_code); end if;
return new; end if;
new.job_code := job_make_code(new); return new; end $function$;

CREATE OR REPLACE FUNCTION public.putus_usulan(p_id uuid, p_setuju boolean, p_catatan text DEFAULT NULL::text, p jsonb DEFAULT NULL::jsonb)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u usulan_job%rowtype; v jsonb; a uuid := gen_random_uuid(); k text; begin
  if not is_section_head() then raise exception 'Usulan job diputuskan Section Head.'; end if;
  select * into u from usulan_job where id = p_id for update; if not found or u.status <> 'menunggu' then raise exception 'Usulan tidak ditemukan atau sudah diputuskan.'; end if;
  if not coalesce(p_setuju, false) then
    if coalesce(trim(p_catatan), '') = '' then raise exception 'Alasan pengembalian wajib diisi.'; end if;
    update usulan_job set status = 'dikembalikan', catatan = left(trim(p_catatan), 1000), diputus_oleh = auth.uid(), diputus_at = now() where id = p_id;
    perform notify_users(array[u.oleh], 'usul_putus', 'Usulan job ' || u.nomor || ' dikembalikan', left(trim(p_catatan), 300), null); return null; end if;
  v := periksa_usulan(coalesce(p, u.isi), null);
  insert into assignments (id, title, category, location_id, klas, tipe, objek, bagian, assigned_to, team_member_ids, work_date, due_date, description, work_order_id, target_points, target_area_ha, durasi_hari, durasi_penuh, spek, lanjutan_dari, proposal_note, job_decided_by, job_decided_at)
  values (a, coalesce(opsi_nama('object', v->>'objek'), 'Job'), v->>'category', (v->>'location_id')::uuid, v->>'klas', v->>'tipe', v->>'objek', v->>'bagian', (v->>'assigned_to')::uuid, array(select x::uuid from jsonb_array_elements_text(coalesce(v->'team_member_ids', '[]')) x), (v->>'work_date')::date, (v->>'due_date')::date, v->>'description', (v->>'work_order_id')::uuid,
    (v->>'target_points')::int, (v->>'target_area_ha')::numeric, (v->>'durasi_hari')::int, coalesce((v->>'durasi_penuh')::boolean, false), v->'spek', (v->>'lanjutan_dari')::uuid, 'Diajukan ' || (select full_name from profiles where id = u.oleh) || ' (' || u.nomor || '): ' || u.alasan, auth.uid(), now());
  select job_code into k from assignments where id = a;
  update usulan_job set status = 'disetujui', isi = v, catatan = nullif(trim(p_catatan), ''), diputus_oleh = auth.uid(), diputus_at = now(), assignment_id = a where id = p_id;
  perform notify_users(array[u.oleh], 'usul_putus', 'Usulan job ' || u.nomor || ' disetujui', 'Terbit sebagai ' || k || '. PIC sudah diberi tahu.', a); return k; end $function$;

drop function if exists opsi_baru(text, text, text, text);
CREATE OR REPLACE FUNCTION public.opsi_baru(p_grup text, p_nama text, p_kode text DEFAULT NULL::text, p_sifat text DEFAULT NULL::text, p_prioritas integer DEFAULT NULL::integer)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n text := regexp_replace(trim(coalesce(p_nama, '')), '\s+', ' ', 'g'); k text; b text; w text[]; i int := 1; begin
  if not is_section_head() then raise exception 'Pilihan baru ditambahkan oleh Section Head.'; end if;
  if p_grup not in ('klasifikasi','type','object') then raise exception 'Kelompok pilihan tidak dikenal.'; end if; if length(n) < 2 then raise exception 'Isi nama pilihan baru.'; end if;
  select kode into k from ref_job_opsi where grup = p_grup and lower(nama) = lower(n); if k is not null then update ref_job_opsi set active = true where grup = p_grup and kode = k and not active; return k; end if;
  if p_grup = 'klasifikasi' and coalesce(p_prioritas, 0) not between 1 and 4 then raise exception 'Klasifikasi baru wajib diberi prioritas P1 sampai P4. Tambahkan dari Portal.'; end if;
  k := upper(regexp_replace(coalesce(p_kode, ''), '[^A-Za-z0-9]', '', 'g'));
  if k <> '' then if k !~ '^[A-Z0-9]{2,4}$' then raise exception 'Kode singkat 2 sampai 4 huruf atau angka.'; end if; if exists (select 1 from ref_job_opsi where grup = p_grup and kode = k) then raise exception 'Kode % sudah dipakai %.', k, opsi_nama(p_grup, k); end if;
  else w := regexp_split_to_array(trim(regexp_replace(upper(n), '[^A-Z0-9]+', ' ', 'g')), ' '); b := case when cardinality(w) >= 3 then left(w[1],1)||left(w[2],1)||left(w[3],1) when cardinality(w) = 2 then left(w[1],2)||left(w[2],1) else left(w[1],3) end; if length(b) < 2 then b := rpad(b, 3, 'X'); end if; k := b;
    while exists (select 1 from ref_job_opsi where grup = p_grup and kode = k) loop i := i + 1; k := left(b, 3) || i; if i > 9 then k := 'X' || lpad(((select count(*) from ref_job_opsi))::text, 3, '0'); exit; end if; end loop; end if;
  insert into ref_job_opsi (grup, kode, nama, sort, prioritas, sifat, aturan_ukur, aturan_stakeout) values (p_grup, k, n, 60, case when p_grup = 'klasifikasi' then p_prioritas end, case when p_grup = 'type' then case when p_sifat = 'stakeout' then 'stakeout' else 'ukur' end end, case when p_grup = 'object' then 'topografi' end, case when p_grup = 'object' then 'stake_out' end); return k; end $function$;
revoke all on function opsi_baru(text, text, text, text, integer) from public, anon; grant execute on function opsi_baru(text, text, text, text, integer) to authenticated;

create or replace view v_job_board with (security_invoker=on) as
 SELECT x.id,
    x.job_code,
    x.title,
    x.object_name,
    x.job_type,
    x.type_name,
    x.type_short,
    x.category,
    x.sow_code,
    x.needs_data,
    x.region_code,
    x.project_code,
    x.project_id,
    x.location_code,
    x.location_name,
    x.location_status,
    x.wo_code,
    x.work_order_id,
    x.assigned_to,
    x.pic_name,
    x.team_member_ids,
    x.priority,
    x.work_date,
    x.due_date,
    x.status,
    x.job_approval,
    x.on_hold,
    x.hold_reason,
    x.proposal_note,
    x.submit_note,
    x.stage_code,
    x.stage_name,
    x.stage_pct,
    x.pic_pct,
    x.created_at,
    x.accepted_at,
    x.submitted_at,
    x.facts,
    x.step,
    x.giliran,
    x.giliran_nama,
    x.langkah,
    x.sejak,
    x.terlambat,
    x.opsi,
    x.prio,
    t.kode AS tahap_kode,
    t.nama AS tahap_nama,
    COALESCE(t.persen,
        CASE
            WHEN (pk.ke_tahap = 'tahan'::text) THEN ( SELECT r.persen
               FROM (job_peristiwa q
                 JOIN ref_tahap r ON ((r.kode = q.ke_tahap)))
              WHERE ((q.assignment_id = x.id) AND (q.ke_tahap <> 'tahan'::text))
              ORDER BY q.id DESC
             LIMIT 1)
            ELSE NULL::numeric
        END) AS tahap_persen
   FROM ((( WITH b AS (
                 SELECT a.id,
                    a.project_id,
                    a.title,
                    a.description,
                    a.assigned_to,
                    a.team_member_ids,
                    a.assigned_by,
                    a.work_date,
                    a.due_date,
                    a.area,
                    a.target_points,
                    a.target_area_ha,
                    a.priority,
                    a.status,
                    a.progress_pct,
                    a.created_at,
                    a.updated_at,
                    a.work_order_id,
                    a.job_type,
                    a.origin,
                    a.job_approval,
                    a.proposal_note,
                    a.job_decided_by,
                    a.job_decided_at,
                    a.accepted_at,
                    a.accepted_by,
                    a.client_id,
                    a.category,
                    a.location_text,
                    a.submitted_at,
                    a.submit_note,
                    a.sow_code,
                    a.on_hold,
                    a.hold_reason,
                    a.hold_at,
                    a.hold_by,
                    a.job_code,
                    a.location_id,
                    a.object_name,
                    j.stage_code,
                    j.stage_name,
                    j.progress_pct AS stage_pct,
                    x_1.f,
                    COALESCE(t_1.needs_data, true) AS needs_data,
                    COALESCE(concat_ws(' · '::text, opsi_nama('klasifikasi'::text, a.klas), opsi_nama('type'::text, a.tipe)), t_1.name) AS type_name,
                    t_1.short AS type_short
                   FROM (((assignments a
                     JOIN v_job_stage j ON ((j.id = a.id)))
                     LEFT JOIN ref_job_type t_1 ON ((t_1.key = a.job_type)))
                     CROSS JOIN LATERAL ( SELECT job_facts(a.id) AS f
                         OFFSET 0) x_1)
                ), s AS (
                 SELECT b.id,
                    b.project_id,
                    b.title,
                    b.description,
                    b.assigned_to,
                    b.team_member_ids,
                    b.assigned_by,
                    b.work_date,
                    b.due_date,
                    b.area,
                    b.target_points,
                    b.target_area_ha,
                    b.priority,
                    b.status,
                    b.progress_pct,
                    b.created_at,
                    b.updated_at,
                    b.work_order_id,
                    b.job_type,
                    b.origin,
                    b.job_approval,
                    b.proposal_note,
                    b.job_decided_by,
                    b.job_decided_at,
                    b.accepted_at,
                    b.accepted_by,
                    b.client_id,
                    b.category,
                    b.location_text,
                    b.submitted_at,
                    b.submit_note,
                    b.sow_code,
                    b.on_hold,
                    b.hold_reason,
                    b.hold_at,
                    b.hold_by,
                    b.job_code,
                    b.location_id,
                    b.object_name,
                    b.stage_code,
                    b.stage_name,
                    b.stage_pct,
                    b.f,
                    b.needs_data,
                    b.type_name,
                    b.type_short,
                        CASE
                            WHEN ((b.status = 'cancelled'::assignment_status) OR (b.job_approval = 'rejected'::text)) THEN 'batal'::text
                            WHEN (b.status = 'approved'::assignment_status) THEN 'selesai'::text
                            WHEN (b.job_approval = 'pending'::text) THEN 'sh_usulan'::text
                            WHEN b.on_hold THEN 'pic_hold'::text
                            WHEN ((b.f #>> '{kerja,sh_setuju,at}'::text[]) IS NOT NULL) THEN 'dp_publish'::text
                            WHEN (b.status = 'submitted'::assignment_status) THEN 'sh_selesai'::text
                            WHEN (b.accepted_at IS NULL) THEN
                            CASE
                                WHEN (b.category = 'studio'::text) THEN 'dp_terima_job'::text
                                ELSE 'pic_terima'::text
                            END
                            WHEN (b.category = 'studio'::text) THEN
                            CASE
                                WHEN (((b.f #>> '{kerja,studio,selesai}'::text[]) IS NOT NULL) OR (((b.f #>> '{kerja,studio,mulai}'::text[]) IS NULL) AND (((b.f ->> 'harian_dp'::text))::integer > 0))) THEN 'dp_ajukan'::text
                                ELSE 'dp_kerja'::text
                            END
                            WHEN ((b.f ->> 'ho_dikirim'::text) IS NOT NULL) THEN 'dp_terima'::text
                            WHEN ((b.f ->> 'ho_kembali'::text) IS NOT NULL) THEN 'pic_ulang'::text
                            WHEN ((b.f ->> 'olah_status'::text) = 'submitted'::text) THEN 'sh_olah'::text
                            WHEN ((b.f ->> 'olah_status'::text) = 'returned'::text) THEN 'dp_perbaiki'::text
                            WHEN ((b.f ->> 'olah_status'::text) = 'approved'::text) THEN 'dp_publish'::text
                            WHEN ((b.f #>> '{kerja,setuju,at}'::text[]) IS NOT NULL) THEN 'dp_olah'::text
                            WHEN (((b.f ->> 'ho_diterima'::text) IS NOT NULL) AND ((NOT b.needs_data) OR ((b.f ->> 'ada_data'::text))::boolean) AND (NOT (EXISTS ( SELECT 1
                               FROM jsonb_array_elements(COALESCE((b.f -> 'bagian'::text), '[]'::jsonb)) x_1(x)
                              WHERE ((x_1.x ->> 'st'::text) = 'perbaiki'::text))))) THEN 'dp_cek'::text
                            WHEN ((b.f ->> 'ho_diterima'::text) IS NOT NULL) THEN 'pic_kirim'::text
                            WHEN ((COALESCE((b.f ->> 'olah_status'::text), ''::text) <> 'approved'::text) AND
                            CASE
                                WHEN ((b.f #>> '{kerja,lapangan,mulai}'::text[]) IS NOT NULL) THEN ((b.f #>> '{kerja,lapangan,selesai}'::text[]) IS NULL)
                                ELSE ((((b.f ->> 'laporan'::text))::integer = 0) AND (NOT ((b.f ->> 'punya_raw'::text))::boolean))
                            END) THEN 'pic_ukur'::text
                            WHEN (b.needs_data AND (NOT ((b.f ->> 'ada_data'::text))::boolean)) THEN 'pic_kirim'::text
                            ELSE 'pic_ajukan'::text
                        END AS step
                   FROM b
                )
         SELECT s.id,
            s.job_code,
            s.title,
            s.object_name,
            s.job_type,
            s.type_name,
            s.type_short,
            s.category,
            s.sow_code,
            s.needs_data,
            rg.code AS region_code,
            p.code AS project_code,
            s.project_id,
            l.code AS location_code,
            COALESCE(l.name, s.location_text) AS location_name,
            l.status AS location_status,
            w.code AS wo_code,
            s.work_order_id,
            s.assigned_to,
            pf.full_name AS pic_name,
            s.team_member_ids,
            s.priority,
            s.work_date,
            s.due_date,
            s.status,
            s.job_approval,
            s.on_hold,
            s.hold_reason,
            s.proposal_note,
            s.submit_note,
            s.stage_code,
            s.stage_name,
            s.stage_pct,
            s.progress_pct AS pic_pct,
            s.created_at,
            s.accepted_at,
            s.submitted_at,
            s.f AS facts,
            s.step,
                CASE split_part(s.step, '_'::text, 1)
                    WHEN 'sh'::text THEN 'Section Head'::text
                    WHEN 'dp'::text THEN
                    CASE
                        WHEN ((s.category = 'studio'::text) AND (pf.role = 'surveyor'::app_role) AND (s.step <> 'dp_publish'::text)) THEN 'Surveyor'::text
                        ELSE 'Data Processing'::text
                    END
                    WHEN 'pic'::text THEN 'Surveyor'::text
                    ELSE 'Selesai'::text
                END AS giliran,
                CASE split_part(s.step, '_'::text, 1)
                    WHEN 'sh'::text THEN 'Section Head'::text
                    WHEN 'dp'::text THEN
                    CASE
                        WHEN ((s.category = 'studio'::text) AND ((s.step <> 'dp_publish'::text) OR (pf.role = 'data_processor'::app_role))) THEN pf.full_name
                        ELSE COALESCE((s.f ->> 'dp'::text), 'Data Processing'::text)
                    END
                    WHEN 'pic'::text THEN pf.full_name
                    ELSE NULL::text
                END AS giliran_nama,
                CASE s.step
                    WHEN 'sh_usulan'::text THEN 'Setujui atau tolak usulan job'::text
                    WHEN 'sh_selesai'::text THEN 'Periksa & setujui penyelesaian job'::text
                    WHEN 'sh_olah'::text THEN 'Tinjau laporan hasil olah'::text
                    WHEN 'pic_hold'::text THEN 'Ditahan — lanjutkan bila kendala selesai'::text
                    WHEN 'pic_terima'::text THEN 'Terima job'::text
                    WHEN 'pic_ukur'::text THEN
                    CASE
                        WHEN ((s.f #>> '{kerja,lapangan,mulai}'::text[]) IS NULL) THEN 'Tekan Job Mulai dan pilih alat'::text
                        ELSE 'Pengukuran berjalan, laporkan status'::text
                    END
                    WHEN 'pic_kirim'::text THEN 'Kirim atau lengkapi data'::text
                    WHEN 'pic_ulang'::text THEN 'Kirim ulang data yang dikembalikan'::text
                    WHEN 'pic_ajukan'::text THEN 'Ajukan job selesai'::text
                    WHEN 'dp_terima_job'::text THEN 'Terima job studio'::text
                    WHEN 'dp_kerja'::text THEN
                    CASE
                        WHEN ((s.f #>> '{kerja,studio,mulai}'::text[]) IS NULL) THEN 'Tekan Job Mulai'::text
                        ELSE 'Sedang dikerjakan, laporkan status'::text
                    END
                    WHEN 'dp_ajukan'::text THEN 'Ajukan job studio selesai'::text
                    WHEN 'dp_terima'::text THEN 'Terima atau kembalikan data'::text
                    WHEN 'dp_olah'::text THEN
                    CASE
                        WHEN ((s.f #>> '{kerja,olah,mulai}'::text[]) IS NULL) THEN 'Unduh data, lalu tekan Job Mulai'::text
                        WHEN ((s.f #>> '{kerja,olah,selesai}'::text[]) IS NULL) THEN 'Data sedang diolah'::text
                        ELSE 'Laporkan ke Section Head'::text
                    END
                    WHEN 'dp_cek'::text THEN 'Periksa QA/QC, lalu setujui data'::text
                    WHEN 'dp_publish'::text THEN 'Publikasikan ke Repository'::text
                    WHEN 'dp_perbaiki'::text THEN 'Perbaiki hasil olah'::text
                    WHEN 'selesai'::text THEN 'Selesai'::text
                    ELSE 'Dibatalkan'::text
                END AS langkah,
            COALESCE(
                CASE s.step
                    WHEN 'sh_usulan'::text THEN s.created_at
                    WHEN 'sh_selesai'::text THEN s.submitted_at
                    WHEN 'pic_hold'::text THEN s.hold_at
                    WHEN 'dp_terima'::text THEN ((s.f ->> 'ho_dikirim'::text))::timestamp with time zone
                    WHEN 'pic_ulang'::text THEN ((s.f ->> 'ho_kembali'::text))::timestamp with time zone
                    WHEN 'sh_olah'::text THEN ((s.f ->> 'olah_at'::text))::timestamp with time zone
                    WHEN 'dp_perbaiki'::text THEN ((s.f ->> 'olah_at'::text))::timestamp with time zone
                    WHEN 'dp_cek'::text THEN ((s.f ->> 'ho_diterima'::text))::timestamp with time zone
                    WHEN 'dp_publish'::text THEN COALESCE(((s.f #>> '{kerja,sh_setuju,at}'::text[]))::timestamp with time zone, ((s.f ->> 'olah_at'::text))::timestamp with time zone)
                    WHEN 'dp_olah'::text THEN COALESCE(((s.f #>> '{kerja,setuju,at}'::text[]))::timestamp with time zone, ((s.f ->> 'ho_diterima'::text))::timestamp with time zone)
                    WHEN 'pic_kirim'::text THEN ((s.f ->> 'laporan_at'::text))::timestamp with time zone
                    WHEN 'pic_ajukan'::text THEN COALESCE(((s.f ->> 'olah_at'::text))::timestamp with time zone, ((s.f ->> 'laporan_at'::text))::timestamp with time zone)
                    ELSE s.accepted_at
                END, s.created_at) AS sejak,
            ((s.due_date < region_today(p.region_id)) AND (s.step <> ALL (ARRAY['selesai'::text, 'batal'::text, 'sh_selesai'::text, 'dp_publish'::text, 'pic_hold'::text]))) AS terlambat,
            ( SELECT jsonb_build_object('klas', z.klas, 'tipe', z.tipe, 'objek', z.objek, 'bagian', z.bagian) AS jsonb_build_object
                   FROM assignments z
                  WHERE (z.id = s.id)) AS opsi,
            ( SELECT z.prio
           FROM assignments z
          WHERE (z.id = s.id)) AS prio
           FROM (((((s
             JOIN projects p ON ((p.id = s.project_id)))
             LEFT JOIN regions rg ON ((rg.id = p.region_id)))
             LEFT JOIN ref_location l ON ((l.id = s.location_id)))
             LEFT JOIN work_orders w ON ((w.id = s.work_order_id)))
             LEFT JOIN profiles pf ON ((pf.id = s.assigned_to)))) x
     LEFT JOIN LATERAL ( SELECT p.ke_tahap
           FROM job_peristiwa p
          WHERE (p.assignment_id = x.id)
          ORDER BY p.id DESC
         LIMIT 1) pk ON (true))
     LEFT JOIN ref_tahap t ON ((t.kode = pk.ke_tahap)));

create or replace function job_kolom_periksa() returns jsonb language plpgsql stable security definer set search_path = public as $$
declare o jsonb; begin
  if auth.uid() is not null and not is_section_head() then raise exception 'Pemeriksaan ini untuk Section Head.'; end if;
  with h as (select a.id, a.job_code, a.status::text st, a.prio, prioritas_klas(a.klas) prio_h, a.object_name, case when a.objek is not null then concat_ws(' ', opsi_nama('object', a.objek), a.bagian) else a.object_name end obj_h,
      a.location_text, coalesce(l.name, a.location_text) lok_h, a.title, a.due_date, case when a.durasi_hari is not null then hari_kerja_ke(a.work_date, a.durasi_hari, a.durasi_penuh) else a.due_date end due_h,
      a.job_type, case when a.objek is null or a.category = 'studio' then a.job_type when t.sifat = 'stakeout' then coalesce(o.aturan_stakeout, 'stake_out') else coalesce(o.aturan_ukur, 'topografi') end jt_h, a.tipe, a.klas, a.objek
    from assignments a left join ref_location l on l.id = a.location_id left join ref_job_opsi o on o.grup = 'object' and o.kode = a.objek left join ref_job_opsi t on t.grup = 'type' and t.kode = a.tipe),
    b as (select h.job_code, h.st, v.kolom, v.isi, v.hitungan from h, lateral (values ('Prioritas', 'P' || h.prio, 'P' || h.prio_h), ('Object', h.object_name, h.obj_h), ('Lokasi', h.location_text, h.lok_h), ('Tenggat', h.due_date::text, h.due_h::text), ('Aturan olah', h.job_type, h.jt_h),
      ('Judul', h.title, case when h.objek is not null then concat_ws(' · ', opsi_nama('type', h.tipe), h.lok_h, h.obj_h) else h.title end)) v(kolom, isi, hitungan) where v.isi is distinct from v.hitungan)
  select jsonb_build_object('job', (select count(*) from h), 'beda', coalesce((select jsonb_agg(jsonb_build_object('kode', job_code, 'kolom', kolom, 'isi', isi, 'hitungan', hitungan, 'berjalan', st not in ('approved', 'cancelled')) order by job_code, kolom) from b), '[]'),
    'tanpa_object', (select count(*) from h where objek is null), 'kolom_lama', jsonb_build_object('area', (select count(*) from assignments where area is not null), 'job_code_lama', (select count(*) from assignments where job_code_lama is not null)),
    'klasifikasi_tanpa_prioritas', (select count(*) from ref_job_opsi where grup = 'klasifikasi' and prioritas is null)) into o; return o; end $$;

create or replace function job_kolom_samakan() returns jsonb language plpgsql security definer set search_path = public as $$
declare n int; begin
  if auth.uid() is not null and not is_section_head() then raise exception 'Hanya Section Head yang menyamakan kolom job.'; end if;
  perform set_config('lgip.hitung_ulang', 'on', true);
  update assignments set klas = klas, object_name = object_name, durasi_penuh = durasi_penuh where status not in ('approved', 'cancelled') and job_code in (select x->>'kode' from jsonb_array_elements(job_kolom_periksa()->'beda') x where x->>'kolom' <> 'Tenggat');
  get diagnostics n = row_count; perform set_config('lgip.hitung_ulang', '', true); return jsonb_build_object('dibetulkan', n, 'sisa', job_kolom_periksa()->'beda'); end $$;
revoke all on function job_kolom_periksa(), job_kolom_samakan() from public, anon;
grant execute on function job_kolom_periksa(), job_kolom_samakan() to authenticated;

-- job berjalan yang belum punya prioritas (klasifikasi ORIG)
update assignments set prio = null where prio is null and prioritas_klas(klas) is not null;

select catat_migrasi(70, '70_v360.sql', null, 'Paket 2.2 langkah 1 dan 2: prioritas di Data induk, kolom hitungan job dijaga, pemeriksaan kolom');
notify pgrst, 'reload schema';
