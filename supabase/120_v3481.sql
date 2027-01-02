-- =====================================================================
-- LINTANG v3.48.1 — Repository sebagai induk data, langkah 2 (disetujui Section Head 2 Januari 2027)
--   1. Asal dan pemakaian: satu data dilacak dua arah, dari titik mentah sampai berita acara dan sebaliknya.
--   2. Layer acuan (KML, SHP, DXF, raster) berversi. Nama dan kategori yang sama di proyek yang sama menjadi versi berikutnya.
--   3. Dokumen persetujuan QS disimpan bersama Owner Estimate dan akun final.
--   Aman dijalankan ulang.
-- =====================================================================
begin;
create function pg_temp.tambal(p_fungsi text, p text[]) returns void language plpgsql as $f$ declare d text := pg_get_functiondef(p_fungsi::regprocedure); i int; begin
  for i in 1 .. cardinality(p) by 2 loop if position(p[i + 1] in d) > 0 then continue; end if; if position(p[i] in d) = 0 then raise exception '% berbeda dari yang diperkirakan: %', p_fungsi, left(p[i], 90); end if; d := replace(d, p[i], p[i + 1]); end loop; execute d; end $f$;

-- ---------- 1. layer acuan berversi ----------
alter table spatial_layers add column if not exists versi int not null default 1, add column if not exists status text not null default 'berlaku';
do $$ begin if not exists (select 1 from pg_constraint where conname = 'spatial_layers_status_check') then alter table spatial_layers add constraint spatial_layers_status_check check (status in ('berlaku', 'diganti')); end if; end $$;
comment on column spatial_layers.versi is 'Versi layer dengan nama dan kategori yang sama di satu proyek (v3.48.1)'; comment on column spatial_layers.status is 'berlaku atau diganti; layer hasil QField tidak diberi versi baru';
create or replace function layer_versi() returns trigger language plpgsql security definer set search_path = public as $f$ declare v int; begin
  if tg_op = 'DELETE' then if old.status = 'berlaku' and old.stage::text <> 'raw' then update spatial_layers x set status = 'berlaku' where x.id = (select y.id from spatial_layers y where y.project_id is not distinct from old.project_id and (old.project_id is not null or y.region_id is not distinct from old.region_id) and y.category = old.category and lower(trim(y.name)) = lower(trim(old.name)) and y.stage::text <> 'raw' order by y.versi desc limit 1); end if; return old; end if;
  if new.stage::text = 'raw' then return new; end if;
  if tg_when = 'BEFORE' then perform pg_advisory_xact_lock(hashtext('layer' || coalesce(new.project_id::text, new.region_id::text, '') || new.category || lower(trim(new.name))));
    select max(versi) into v from spatial_layers x where x.project_id is not distinct from new.project_id and (new.project_id is not null or x.region_id is not distinct from new.region_id) and x.category = new.category and lower(trim(x.name)) = lower(trim(new.name)) and x.stage::text <> 'raw' and (x.source_file_id is distinct from new.source_file_id or new.source_file_id is null);
    new.versi := coalesce(v, 0) + 1; return new; end if;
  update spatial_layers x set status = 'diganti' where x.project_id is not distinct from new.project_id and (new.project_id is not null or x.region_id is not distinct from new.region_id) and x.category = new.category and lower(trim(x.name)) = lower(trim(new.name)) and x.stage::text <> 'raw' and x.versi < new.versi and x.status = 'berlaku'; return new; end $f$;
do $$ begin if not exists (select 1 from pg_trigger where tgrelid = 'spatial_layers'::regclass and tgname = 'trg_layer_versi') then create trigger trg_layer_versi before insert on spatial_layers for each row execute function layer_versi(); create trigger trg_layer_ganti after insert or delete on spatial_layers for each row execute function layer_versi(); end if; end $$;

-- ---------- 2. dokumen QS ----------
alter table volume_oe add column if not exists dokumen_id uuid references survey_files(id) on delete set null; alter table volume_akhir add column if not exists dokumen_id uuid references survey_files(id) on delete set null;
comment on column volume_oe.dokumen_id is 'Pindaian persetujuan QS atas Owner Estimate (v3.48.1)'; comment on column volume_akhir.dokumen_id is 'Pindaian persetujuan QS atas akun final (v3.48.1)';
create index if not exists ix_volume_oe_dokumen on volume_oe (dokumen_id); create index if not exists ix_volume_akhir_dokumen on volume_akhir (dokumen_id);
-- angka tetap terkunci; yang boleh berubah sesudah disetujui hanya lampiran dokumennya
select pg_temp.tambal('volume_kunci()', array[$a$old.status in ('disetujui', 'diganti') and (to_jsonb(new) - '{status,$a$, $b$old.status in ('disetujui', 'diganti') and (to_jsonb(new) - '{dokumen_id,status,$b$, $a$is distinct from (to_jsonb(old) - '{status,job_id,location_id$a$, $b$is distinct from (to_jsonb(old) - '{dokumen_id,status,job_id,location_id$b$]);
select pg_temp.tambal('serah_kunci()', array[$a$if tg_table_name = 'volume_akhir' then raise$a$, $b$if tg_table_name = 'volume_akhir' then if tg_op = 'UPDATE' and to_jsonb(new) - 'dokumen_id' = to_jsonb(old) - 'dokumen_id' then return new; end if; raise$b$]);
create or replace function oe_dokumen(p_oe uuid, p_file uuid, p_akhir boolean default false) returns void language plpgsql security definer set search_path = public as $f$ declare o volume_oe%rowtype; f survey_files%rowtype; begin
  if not (is_section_head() or has_role('data_processor')) then raise exception 'Dokumen QS diunggah Data Processing atau Section Head.'; end if;
  select * into o from volume_oe where id = p_oe and can_see_project(project_id); if not found then raise exception 'Owner Estimate tidak ditemukan.'; end if; if o.status not in ('disetujui', 'diganti') then raise exception 'Dokumen QS diunggah setelah Owner Estimate disetujui.'; end if;
  select * into f from survey_files where id = p_file; if not found or f.uploaded_by is distinct from auth.uid() or f.project_id is distinct from o.project_id then raise exception 'Berkasnya tidak ditemukan. Unggah lagi.'; end if; if f.file_name !~* '\.(pdf|png|jpe?g)$' then raise exception 'Dokumen berupa PDF, JPG, atau PNG.'; end if;
  if p_akhir then update volume_akhir set dokumen_id = p_file where oe_id = p_oe; if not found then raise exception 'Akun final belum dibuat.'; end if; else update volume_oe set dokumen_id = p_file where id = p_oe; end if; end $f$;
comment on function oe_dokumen(uuid, uuid, boolean) is 'Melampirkan dokumen persetujuan QS (v3.48.1)';

-- ---------- 3. Repository pusat: versi layer dan dokumen QS ----------
select pg_temp.tambal('katalog_isi(uuid[])', array[$a$'layer:' || y.id, y.name,$a$, $b$'layer:' || y.category || ':' || lower(trim(y.name)), y.name,$b$, $a$'Layer acuan', (select full_name from profiles where id = y.created_by), null, 'layer', y.created_at$a$, $b$'Layer acuan', (select full_name from profiles where id = y.created_by), y.versi, case y.status when 'berlaku' then 'layer' else 'lama' end, y.created_at$b$,
  $a$o.no_dokumen, null, 'volume_oe', o.id$a$, $b$o.no_dokumen, case when o.dokumen_id is not null then array[o.dokumen_id] end, 'volume_oe', o.id$b$, $a$h.no_dokumen, null, 'volume_akhir', o.id$a$, $b$h.no_dokumen, case when h.dokumen_id is not null then array[h.dokumen_id] end, 'volume_akhir', o.id$b$]);

-- ---------- 4. asal dan pemakaian ----------
-- satu baris = satu kaitan: data di kiri dipakai untuk membuat data di kanan. Berita acara memakai kode, jadi diberi id turunan dari kodenya
create index if not exists ix_ba_terbit_simpul on ba_terbit ((md5(kode)::uuid)); create index if not exists ix_surfaces_sumber on surfaces using gin (source_file_ids);
create or replace view v_rantai_data with (security_invoker = true) as
  select 'wo'::text dari, work_order_id dari_id, 'job'::text ke, id ke_id from assignments where work_order_id is not null
  union all select 'job', assignment_id, 'berkas', id from survey_files where assignment_id is not null and stage::text = 'raw'
  union all select 'berkas', parent_file_id, 'berkas', id from survey_files where parent_file_id is not null
  union all select 'berkas', f, 'permukaan', s.id from surfaces s cross join lateral unnest(s.source_file_ids) f
  union all select 'job', assignment_id, 'permukaan', id from surfaces where assignment_id is not null and cardinality(source_file_ids) = 0
  union all select 'desain', id, 'permukaan', surface_id from design_version where surface_id is not null
  union all select 'berkas', file_id, 'desain', version_id from design_file where file_id is not null
  union all select 'permukaan', topo_id, 'oe', id from volume_oe union all select 'permukaan', rencana_id, 'oe', id from volume_oe
  union all select 'desain', design_version_id, 'oe', id from volume_oe where design_version_id is not null
  union all select 'oe', oe_id, 'opname', id from volume_opname union all select 'permukaan', surface_id, 'opname', id from volume_opname
  union all select 'opname', opname_id, 'akhir', oe_id from volume_akhir
  union all select 'permukaan', rencana_id, 'serah', id from serah_ukur union all select 'permukaan', surface_id, 'serah', id from serah_ukur
  union all select case sumber when 'opname' then 'opname' else 'serah' end, sumber_id, 'ba', md5(kode)::uuid from ba_terbit where sumber in ('opname', 'serah') and sumber_id is not null
  union all select 'job', assignment_id, 'ba', md5(kode)::uuid from ba_terbit where assignment_id is not null
  union all select 'desain', sumber_versi, 'petak', id from petak_lahan where sumber_versi is not null
  union all select 'petak', petak_id, 'unit', id from unit_bangunan where petak_id is not null
  union all select distinct 'desain', version_id, 'unit', unit_id from titik_desain where unit_id is not null
  union all select 'job', assignment_id, 'unit', unit_id from kesesuaian_unit where terbaru
  union all select 'desain', design_version_id, 'asbuilt', id from asbuilt_objek where design_version_id is not null
  union all select distinct 'job', assignment_id, 'asbuilt', objek_id from asbuilt_revisi where assignment_id is not null and status <> 'dikembalikan'
  union all select 'job', assignment_id, 'produk', id from produk_versi
  union all select 'job', assignment_id, 'banding', id from banding_hasil where status = 'sah'
  union all select 'batas', batas_id, 'lembar', id from landbank_lembar union all select 'permukaan', surface_id, 'lembar', id from landbank_lembar where surface_id is not null;
comment on view v_rantai_data is 'Semua kaitan asal dan pemakaian antar-data, dipakai fungsi telusur (v3.48.1)'; revoke all on v_rantai_data from public, anon, authenticated;

create or replace function simpul_rinci(p_jenis text, p_id uuid) returns table(nama text, ket text, status text, loc uuid, pada timestamptz) language plpgsql stable security definer set search_path = public as $f$ begin
  return query select * from (
    select w.code || ' ' || w.title, 'Work Order dari ' || coalesce(w.requesting_division, '-'), w.status::text, w.location_id, w.created_at from work_orders w where p_jenis = 'wo' and w.id = p_id
    union all select coalesce(a.job_code, a.title), a.title, a.status::text, a.location_id, a.created_at from assignments a where p_jenis = 'job' and a.id = p_id
    union all select coalesce(f.std_name, f.file_name), case when f.stage::text = 'raw' then 'Berkas mentah' else 'Berkas olahan' end || coalesce(', ' || nullif((select count(*) from survey_points t where t.file_id = f.id), 0) || ' titik', ''), f.stage::text, (select location_id from assignments where id = f.assignment_id), f.uploaded_at from survey_files f where p_jenis = 'berkas' and f.id = p_id
    union all select s.name, 'Permukaan ' || s.kind || coalesce(', ' || round((s.area_2d_m2 / 10000)::numeric, 2) || ' ha', ''), s.stage::text, (select location_id from assignments where id = s.assignment_id), s.created_at from surfaces s where p_jenis = 'permukaan' and s.id = p_id
    union all select d.nama || ' v' || v.versi, 'Desain dari ' || d.divisi || coalesce(', ' || v.no_dokumen, ''), v.status, d.location_id, v.dibuat_pada from design_version v join engineering_design d on d.id = v.design_id where p_jenis = 'desain' and v.id = p_id
    union all select 'Owner Estimate ' || o.kode || ' v' || o.versi, o.nama, o.status, o.location_id, o.dibuat_pada from volume_oe o where p_jenis = 'oe' and o.id = p_id
    union all select 'Opname ' || n.urut || ', ' || o.kode, 'Diukur ' || to_char(n.tgl_ukur, 'DD-MM-YYYY'), n.status, o.location_id, n.dibuat_pada from volume_opname n join volume_oe o on o.id = n.oe_id where p_jenis = 'opname' and n.id = p_id
    union all select 'Akun final ' || o.kode, 'QS ' || h.penyetuju_qs || ', ' || h.no_dokumen, 'berlaku', o.location_id, h.pada from volume_akhir h join volume_oe o on o.id = h.oe_id where p_jenis = 'akhir' and h.oe_id = p_id
    union all select 'Penilaian lahan ' || to_char(u.tgl_ukur, 'DD-MM-YYYY'), cardinality(u.petak) || ' boundary', null, u.location_id, u.dibuat_pada from serah_ukur u where p_jenis = 'serah' and u.id = p_id
    union all select coalesce(b.nomor, b.jenis), b.jenis, b.keadaan, b.location_id, b.at from ba_terbit b where p_jenis = 'ba' and md5(b.kode)::uuid = p_id
    union all select 'Petak ' || t.kode, initcap(t.jenis) || ', ' || round(t.luas_m2) || ' m2', t.status, t.location_id, t.dibuat_pada from petak_lahan t where p_jenis = 'petak' and t.id = p_id
    union all select 'Unit ' || b.kode, coalesce('Tipe ' || b.tipe, 'Unit rumah'), b.status, b.location_id, b.dibuat_pada from unit_bangunan b where p_jenis = 'unit' and b.id = p_id
    union all select 'As-built ' || o.nama, 'Gambar ' || coalesce(o.gambar, '-'), o.status, o.location_id, o.dibuat_pada from asbuilt_objek o where p_jenis = 'asbuilt' and o.id = p_id
    union all select r.nama || coalesce(' ' || nullif(v.rinci, ''), '') || ' v' || v.versi, 'Hasil yang disetujui', v.status, v.location_id, v.berlaku_pada from produk_versi v join ref_produk r on r.kode = v.jenis where p_jenis = 'produk' and v.id = p_id
    union all select 'Hasil banding ' || replace(h.jenis, '_', ' ') || ' v' || h.versi, h.terukur || ' dari ' || h.jumlah || ' terukur', h.status, (select location_id from assignments where id = h.assignment_id), h.dibuat_pada from banding_hasil h where p_jenis = 'banding' and h.id = p_id
    union all select 'Batas blok v' || x.versi, 'Kelas ' || x.kelas, x.status, x.location_id, x.dibuat_pada from blok_batas x where p_jenis = 'batas' and x.id = p_id
    union all select 'Lembar parameter v' || z.versi, 'Landbank', z.status, z.location_id, z.dihitung_pada from landbank_lembar z where p_jenis = 'lembar' and z.id = p_id) q; end $f$;

-- arah 'asal' menelusur ke kiri, 'pakai' ke kanan. Tiap data muncul sekali pada tingkat terdekatnya
create or replace function telusur(p_jenis text, p_id text) returns jsonb language plpgsql stable security definer set search_path = public as $f$ declare i uuid; r record; h jsonb := '{}'; ar text; t int; c int; n int; J text[]; K uuid[]; Jb text[]; Kb uuid[]; z jsonb; e record; begin
  if coalesce(my_role()::text, '') not in ('data_processor', 'team_leader', 'head_geodetic', 'executive', 'admin') then raise exception 'Halaman ini belum dibuka untuk peran Anda.'; end if;
  i := case when p_jenis = 'ba' and p_id !~ '^[0-9a-f]{8}-' then md5(p_id)::uuid else p_id::uuid end; select * into r from simpul_rinci(p_jenis, i); if not found then raise exception 'Data tidak ditemukan.'; end if;
  if not (case when r.loc is null then is_section_head() or my_role()::text <> 'data_processor' or p_jenis in ('permukaan', 'berkas') and can_see_project((select project_id from surfaces where id = i union all select project_id from survey_files where id = i limit 1)) else katalog_boleh(r.loc) end) then raise exception 'Data ini di luar wilayah kerja Anda.'; end if;
  h := jsonb_build_object('pusat', jsonb_build_object('jenis', p_jenis, 'id', i, 'nama', r.nama, 'ket', r.ket, 'status', r.status, 'pada', r.pada));
  foreach ar in array array['asal', 'pakai'] loop z := '[]'; J := array[p_jenis]; K := array[i]; Jb := J; Kb := K; t := 0; n := 0;
    while cardinality(Jb) > 0 and t < 12 and n < 300 loop t := t + 1; c := cardinality(Jb); declare Jn text[] := '{}'; Kn uuid[] := '{}'; begin
      for e in select distinct on (x.jn, x.kn) x.jn, x.kn, x.dj, x.di, q.nama, q.ket, q.status, q.loc, q.pada from unnest(Jb, Kb) b(j, k) cross join lateral (select case ar when 'asal' then v.dari else v.ke end jn, case ar when 'asal' then v.dari_id else v.ke_id end kn, b.j dj, b.k di from v_rantai_data v where ar = 'asal' and v.ke = b.j and v.ke_id = b.k or ar = 'pakai' and v.dari = b.j and v.dari_id = b.k limit 120) x cross join lateral simpul_rinci(x.jn, x.kn) q loop
        if exists (select 1 from unnest(J, K) s(a, b) where s.a = e.jn and s.b = e.kn) then continue; end if; J := J || e.jn; K := K || e.kn; n := n + 1;
        if e.loc is not null and not katalog_boleh(e.loc) then z := z || jsonb_build_object('jenis', e.jn, 'nama', 'Data di luar wilayah kerja Anda', 'tingkat', t, 'tutup', true); continue; end if;
        Jn := Jn || e.jn; Kn := Kn || e.kn; z := z || jsonb_build_object('jenis', e.jn, 'id', e.kn, 'nama', e.nama, 'ket', e.ket, 'status', e.status, 'pada', e.pada, 'tingkat', t, 'lewat', jsonb_build_object('jenis', e.dj, 'id', e.di)); end loop; Jb := Jn; Kb := Kn; end; end loop;
    h := h || jsonb_build_object(ar, z, ar || '_penuh', n >= 300); end loop; return h; end $f$;
comment on function telusur(text, text) is 'Asal dan pemakaian satu data, dua arah (v3.48.1)'; comment on function simpul_rinci(text, uuid) is 'Nama dan keterangan satu data dalam telusur';

do $$ begin revoke all on function layer_versi() from public, anon, authenticated; revoke all on function simpul_rinci(text, uuid) from public, anon, authenticated;
  revoke all on function telusur(text, text) from public, anon; grant execute on function telusur(text, text) to authenticated; revoke all on function oe_dokumen(uuid, uuid, boolean) from public, anon; grant execute on function oe_dokumen(uuid, uuid, boolean) to authenticated; end $$;
select catat_migrasi(120, '120_v3481.sql', null, 'Asal dan pemakaian data, layer acuan berversi, dan dokumen persetujuan QS');
notify pgrst, 'reload schema';
commit;
