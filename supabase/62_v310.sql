-- =====================================================================
-- LGIP v3.1.0 — Tahap 1 paket 1.5: validasi baca berkas (skema, CRS, geometri, metadata)
--   1. ref_batas_validasi : angka batas validasi (persen baris dilewati, jarak ke blok, contoh baris)
--      app_setting.validasi_mode : "catat" (bawaan) atau "tahan"
--   2. survey_files.validasi : lolos, catatan, ditahan, dilepas (boleh kosong untuk berkas lama)
--      laporan baca berkas disimpan di survey_files.metadata -> validasi
--   3. validasi_simpan() : dipanggil worker setelah membaca berkas
--      validasi_lepas()  : Section Head melepas berkas yang ditahan, dengan catatan
--   4. Gerbang: berkas yang ditahan tidak bisa dibuat versi olahnya dan tidak bisa masuk QA/QC
--   5. Notifikasi saat berkas ditahan dan saat dilepas
-- run_qaqc dan 17 aturan QA/QC tidak diubah. Aman dijalankan ulang.
-- =====================================================================

create table if not exists ref_batas_validasi (kode text primary key, nama text not null, nilai numeric not null check (nilai >= 0), satuan text, uraian text, urut int not null default 99);
insert into ref_batas_validasi (kode, nama, nilai, satuan, uraian, urut) values
  ('baris_lewat_persen', 'Baris dilewati paling banyak', 1, '%', 'Bila baris yang tidak terbaca melebihi angka ini, temuan menjadi berat', 1),
  ('jarak_blok_km', 'Jarak pusat data ke blok paling jauh', 25, 'km', 'Bila pusat data lebih jauh dari angka ini, temuan menjadi berat. Sama dengan aturan QA/QC Q16', 2),
  ('contoh_baris', 'Contoh nomor baris per sebab', 20, 'baris', 'Banyaknya nomor baris yang dicatat di laporan untuk tiap sebab', 3)
on conflict (kode) do nothing;
alter table ref_batas_validasi enable row level security;
drop policy if exists ref_batas_validasi_baca on ref_batas_validasi; create policy ref_batas_validasi_baca on ref_batas_validasi for select using ((select my_role()) is not null);
drop policy if exists ref_batas_validasi_tulis on ref_batas_validasi; create policy ref_batas_validasi_tulis on ref_batas_validasi for all using ((select is_section_head())) with check ((select is_section_head()));
revoke all on ref_batas_validasi from anon;

insert into app_setting (key, value) values ('validasi_mode', '"catat"'::jsonb) on conflict (key) do nothing;

alter table survey_files add column if not exists validasi text;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'survey_files_validasi_check') then
    alter table survey_files add constraint survey_files_validasi_check check (validasi is null or validasi in ('lolos', 'catatan', 'ditahan', 'dilepas'));
  end if; end $$;
create index if not exists ix_survey_files_validasi on survey_files (validasi) where validasi = 'ditahan';

-- status validasi hanya diubah lewat fungsi di bawah atau oleh worker
create or replace function validasi_jaga() returns trigger language plpgsql set search_path = public as $$
begin
  if new.validasi is distinct from old.validasi and current_user in ('authenticated', 'anon') then
    raise exception 'Status validasi berkas hanya diubah oleh worker atau lewat pelepasan oleh Section Head'; end if;
  return new; end $$;
drop trigger if exists trg_validasi_jaga on survey_files;
create trigger trg_validasi_jaga before update of validasi on survey_files for each row execute function validasi_jaga();

create or replace function validasi_simpan(p_file uuid, p_laporan jsonb) returns text language plpgsql security definer set search_path = public as $$
declare v_mode text; v_berat int; v_ringan int; v_status text;
begin
  if jsonb_typeof(p_laporan) is distinct from 'object' then raise exception 'Laporan baca harus berupa objek'; end if;
  v_mode := coalesce((select value #>> '{}' from app_setting where key = 'validasi_mode'), 'catat');
  select count(*) filter (where t ->> 'tingkat' = 'berat'), count(*) filter (where t ->> 'tingkat' = 'ringan') into v_berat, v_ringan
    from jsonb_array_elements(case when jsonb_typeof(p_laporan -> 'temuan') = 'array' then p_laporan -> 'temuan' else '[]'::jsonb end) t;
  v_status := case when v_berat > 0 and v_mode = 'tahan' then 'ditahan' when v_berat > 0 or v_ringan > 0 then 'catatan' else 'lolos' end;
  update survey_files set validasi = v_status,
    metadata = coalesce(metadata, '{}'::jsonb) || jsonb_build_object('validasi', p_laporan || jsonb_build_object('status', v_status, 'mode', v_mode, 'berat', v_berat, 'ringan', v_ringan, 'pada', now()))
    where id = p_file;
  if not found then raise exception 'Berkas tidak ditemukan'; end if;
  return v_status; end $$;
revoke all on function validasi_simpan(uuid, jsonb) from public, anon, authenticated;

create or replace function validasi_lepas(p_file uuid, p_catatan text) returns jsonb language plpgsql security definer set search_path = public as $$
declare f survey_files; v_lepas jsonb;
begin
  if not coalesce((select is_section_head()), false) then raise exception 'Hanya Section Head yang melepas berkas yang ditahan'; end if;
  if coalesce(btrim(p_catatan), '') = '' then raise exception 'Catatan wajib diisi saat melepas berkas'; end if;
  select * into f from survey_files where id = p_file for update; if not found then raise exception 'Berkas tidak ditemukan'; end if;
  if f.validasi is distinct from 'ditahan' then raise exception 'Berkas ini tidak sedang ditahan'; end if;
  v_lepas := jsonb_build_object('oleh', auth.uid(), 'pada', now(), 'catatan', btrim(p_catatan));
  update survey_files set validasi = 'dilepas', metadata = jsonb_set(coalesce(metadata, '{}'::jsonb), '{validasi,lepas}', v_lepas, true) where id = p_file;
  return jsonb_build_object('berkas', f.file_name, 'status', 'dilepas'); end $$;
revoke all on function validasi_lepas(uuid, text) from public, anon;
grant execute on function validasi_lepas(uuid, text) to authenticated;

-- gerbang: berkas yang ditahan tidak lanjut ke versi olah dan QA/QC
create or replace function validasi_ditahan(p_file uuid) returns boolean language sql stable security definer set search_path = public as $$
  with recursive r as (select id, parent_file_id, validasi, 1 as d from survey_files where id = p_file
    union all select s.id, s.parent_file_id, s.validasi, r.d + 1 from survey_files s join r on s.id = r.parent_file_id where r.d < 20)
  select exists (select 1 from r where validasi = 'ditahan') $$;
revoke all on function validasi_ditahan(uuid) from public, anon;
grant execute on function validasi_ditahan(uuid) to authenticated;

create or replace function validasi_gerbang() returns trigger language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if tg_table_name = 'qaqc_runs' then v_id := new.file_id; else v_id := new.parent_file_id; end if;
  if v_id is not null and validasi_ditahan(v_id) then
    raise exception 'Berkas ini ditahan oleh validasi baca berkas. Buka Laporan baca untuk melihat sebabnya, lalu unggah berkas yang sudah diperbaiki atau minta Section Head melepasnya.'; end if;
  return new; end $$;
drop trigger if exists trg_validasi_gerbang on qaqc_runs;
create trigger trg_validasi_gerbang before insert on qaqc_runs for each row execute function validasi_gerbang();
drop trigger if exists trg_validasi_gerbang on survey_files;
create trigger trg_validasi_gerbang before insert on survey_files for each row when (new.parent_file_id is not null) execute function validasi_gerbang();

-- notifikasi: ditahan -> pengunggah dan Section Head; dilepas -> pengunggah
create or replace function validasi_kabar() returns trigger language plpgsql security definer set search_path = public as $$
declare v_sh uuid[]; v_isi text;
begin
  if new.validasi = 'ditahan' and old.validasi is distinct from 'ditahan' then
    select array_agg(id) into v_sh from profiles where active and role in ('team_leader', 'admin');
    select string_agg(t ->> 'pesan', ' ') into v_isi from (select t from jsonb_array_elements(coalesce(new.metadata #> '{validasi,temuan}', '[]'::jsonb)) t where t ->> 'tingkat' = 'berat' limit 2) x;
    perform notify_users(array_append(coalesce(v_sh, '{}'), new.uploaded_by), 'validasi_tahan', 'Berkas ditahan: ' || new.file_name, left(coalesce(v_isi, 'Lihat Laporan baca.'), 500), new.assignment_id);
  elsif new.validasi = 'dilepas' and old.validasi = 'ditahan' then
    perform notify_users(array[new.uploaded_by], 'validasi_lepas', 'Berkas dilepas Section Head: ' || new.file_name, new.metadata #>> '{validasi,lepas,catatan}', new.assignment_id);
  end if;
  return new; end $$;
drop trigger if exists trg_zz_validasi_kabar on survey_files;
create trigger trg_zz_validasi_kabar after update of validasi on survey_files for each row execute function validasi_kabar();

revoke all on function validasi_jaga() from public, anon, authenticated;
revoke all on function validasi_gerbang() from public, anon, authenticated;
revoke all on function validasi_kabar() from public, anon, authenticated;

comment on table ref_batas_validasi is 'Data induk angka batas validasi baca berkas (v3.1.0)';
comment on column survey_files.validasi is 'Status validasi baca berkas: lolos, catatan, ditahan, dilepas; kosong untuk berkas sebelum v3.1.0. Laporannya di metadata -> validasi';
select catat_migrasi(62, '62_v310.sql', null, 'Tahap 1 paket 1.5: validasi baca berkas, gerbang sebelum QA/QC, pelepasan oleh Section Head');
notify pgrst, 'reload schema';
