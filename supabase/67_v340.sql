-- =====================================================================
-- LGIP v3.4.0 — Aturan retensi catatan (menutup paket 0.5 Tahap 0)
--   Angka disetujui Section Head 30 Desember 2026.
--   1. ref_retensi      : masa simpan tiap jenis catatan, bisa diubah Section Head
--   2. app_setting.retensi_mode : "hitung" (bawaan, hanya menghitung) atau "hapus"
--   3. retensi_jalankan(): dijalankan tiap Minggu malam; hasilnya dicatat di retensi_jalan
--      retensi_lihat()   : keadaan sekarang untuk Portal (Section Head)
--   Cara: "hapus" membuang baris; "kosongkan" membuang isi yang sensitif atau besar, barisnya tetap ada
--   supaya hitungan KPI dan riwayat job tidak berubah.
--   Catatan audit baru boleh dihapus sampai tanggal yang sudah diarsipkan (kolom arsip_sampai).
--   Berkas ukur, foto, dan hasil TIDAK punya aturan di sini: tidak pernah dihapus otomatis.
-- Aman dijalankan ulang; angka yang sudah diubah Section Head tidak ditimpa.
-- =====================================================================
create table if not exists ref_retensi (
  kode text primary key, nama text not null, hari int not null check (hari between 30 and 3650), cara text not null check (cara in ('hapus', 'kosongkan')),
  arsip boolean not null default false, arsip_sampai date, uraian text, aktif boolean not null default true, urut int not null default 99,
  constraint ref_retensi_audit_check check (kode <> 'audit' or hari >= 365));
insert into ref_retensi (kode, nama, hari, cara, arsip, uraian, urut) values
  ('kabar', 'Kabar yang sudah dibaca', 90, 'hapus', false, 'Dihitung dari waktu dibaca. Kabar yang belum dibaca tidak pernah dihapus.', 1),
  ('posisi', 'Posisi petugas di lapangan', 365, 'kosongkan', false, 'Koordinat, ketelitian, dan nama perangkat dikosongkan. Waktu kirim posisi tetap ada untuk riwayat dan KPI.', 2),
  ('audit', 'Catatan audit', 730, 'hapus', true, 'Hanya sampai tanggal yang sudah diarsipkan di luar database.', 3),
  ('olah', 'Catatan pekerjaan server', 180, 'kosongkan', false, 'Isi log dikosongkan. Jenis pekerjaan, status, dan hasilnya tetap ada.', 4),
  ('jadwal', 'Catatan pekerjaan terjadwal', 180, 'hapus', false, 'Riwayat jalan jadwal harian dan mingguan di server.', 5)
on conflict (kode) do nothing;
alter table ref_retensi enable row level security;
drop policy if exists ref_retensi_baca on ref_retensi; create policy ref_retensi_baca on ref_retensi for select using ((select is_section_head()));
drop policy if exists ref_retensi_tulis on ref_retensi; create policy ref_retensi_tulis on ref_retensi for update using ((select is_section_head())) with check ((select is_section_head()));
revoke all on ref_retensi from anon;

create table if not exists retensi_jalan (id bigint generated always as identity primary key, at timestamptz not null default now(), kode text not null references ref_retensi(kode), mode text not null, kena bigint not null default 0, diproses bigint not null default 0, galat text);
create index if not exists ix_retensi_jalan_kode on retensi_jalan (kode, id desc);
alter table retensi_jalan enable row level security;
drop policy if exists retensi_jalan_baca on retensi_jalan; create policy retensi_jalan_baca on retensi_jalan for select using ((select is_section_head()));
revoke all on retensi_jalan from anon;

insert into app_setting (key, value) values ('retensi_mode', '"hitung"'::jsonb) on conflict (key) do nothing;

-- p_proses = false: hanya menghitung yang lewat masa simpan. true: memproses, dibatasi tanggal arsip bila aturannya menuntut arsip.
create or replace function retensi_olah(p_kode text, p_proses boolean) returns bigint language plpgsql security definer set search_path = public as $$
declare r ref_retensi; b timestamptz; n bigint := 0; begin
  select * into r from ref_retensi where kode = p_kode; if not found then raise exception 'Aturan retensi % tidak ada', p_kode; end if;
  b := now() - make_interval(days => r.hari);
  if p_proses and r.arsip then b := least(b, coalesce(r.arsip_sampai::timestamptz, '-infinity'::timestamptz)); end if;
  case p_kode
  when 'kabar' then
    if p_proses then delete from notifications where read_at < b; get diagnostics n = row_count; else select count(*) into n from notifications where read_at < b; end if;
  when 'posisi' then   -- lat dan lon dihitung otomatis dari geom, jadi ikut kosong
    if p_proses then update field_checkins set geom = null, accuracy_m = null, device_info = null where at < b and (geom is not null or accuracy_m is not null or device_info is not null); get diagnostics n = row_count;
    else select count(*) into n from field_checkins where at < b and (geom is not null or accuracy_m is not null or device_info is not null); end if;
  when 'audit' then
    if p_proses then delete from audit_log where at < b; get diagnostics n = row_count; else select count(*) into n from audit_log where at < b; end if;
  when 'olah' then
    if p_proses then update processing_jobs set log = null where finished_at < b and log is not null and status not in ('queued', 'running'); get diagnostics n = row_count;
    else select count(*) into n from processing_jobs where finished_at < b and log is not null and status not in ('queued', 'running'); end if;
  when 'jadwal' then
    if to_regclass('cron.job_run_details') is not null then
      if p_proses then execute 'delete from cron.job_run_details where start_time < $1' using b; get diagnostics n = row_count;
      else execute 'select count(*) from cron.job_run_details where start_time < $1' into n using b; end if; end if;
  else raise exception 'Aturan retensi % belum punya cara kerja', p_kode; end case;
  return n; end $$;
revoke all on function retensi_olah(text, boolean) from public, anon, authenticated;

create or replace function retensi_jalankan() returns jsonb language plpgsql security definer set search_path = public as $$
declare v_mode text := coalesce((select value #>> '{}' from app_setting where key = 'retensi_mode'), 'hitung'); r record; n bigint; h bigint; g text; o jsonb := '[]'; begin
  if v_mode not in ('hitung', 'hapus') then v_mode := 'hitung'; end if;
  for r in select kode from ref_retensi where aktif order by urut loop
    n := 0; h := 0; g := null;
    begin n := retensi_olah(r.kode, false); if v_mode = 'hapus' and n > 0 then h := retensi_olah(r.kode, true); end if;
    exception when others then g := left(sqlerrm, 300); h := 0; end;
    insert into retensi_jalan (kode, mode, kena, diproses, galat) values (r.kode, v_mode, n, h, g);
    o := o || jsonb_build_object('kode', r.kode, 'kena', n, 'diproses', h, 'galat', g);
  end loop;
  return jsonb_build_object('mode', v_mode, 'pada', now(), 'aturan', o); end $$;
revoke all on function retensi_jalankan() from public, anon, authenticated;

create or replace function retensi_lihat() returns jsonb language plpgsql stable security definer set search_path = public as $$ begin
  if not is_section_head() then raise exception 'Hanya Section Head yang bisa melihat aturan retensi.'; end if;
  return jsonb_build_object('mode', coalesce((select value #>> '{}' from app_setting where key = 'retensi_mode'), 'hitung'),
    'aturan', (select coalesce(jsonb_agg(jsonb_build_object('kode', r.kode, 'nama', r.nama, 'hari', r.hari, 'cara', r.cara, 'arsip', r.arsip, 'arsip_sampai', r.arsip_sampai, 'uraian', r.uraian, 'aktif', r.aktif,
        'kena', case when r.aktif then retensi_olah(r.kode, false) end,
        'terakhir', (select jsonb_build_object('at', j.at, 'mode', j.mode, 'kena', j.kena, 'diproses', j.diproses, 'galat', j.galat) from retensi_jalan j where j.kode = r.kode order by j.id desc limit 1)) order by r.urut), '[]') from ref_retensi r)); end $$;
revoke all on function retensi_lihat() from public, anon;
grant execute on function retensi_lihat() to authenticated;

do $$ begin if exists (select 1 from pg_extension where extname = 'pg_cron') then
  perform cron.unschedule(jobid) from cron.job where jobname = 'lgip_retensi';
  perform cron.schedule('lgip_retensi', '10 19 * * 0', 'select public.retensi_jalankan();'); end if; end $$;

comment on table ref_retensi is 'Masa simpan tiap jenis catatan. Berkas ukur, foto, dan hasil tidak pernah dihapus otomatis (v3.4.0)';
comment on table retensi_jalan is 'Hasil tiap jalan retensi: berapa yang lewat masa simpan dan berapa yang diproses (v3.4.0)';
select catat_migrasi(67, '67_v340.sql', null, 'Aturan retensi catatan: ref_retensi, retensi_jalankan mingguan, mode awal hanya menghitung');
notify pgrst, 'reload schema';
