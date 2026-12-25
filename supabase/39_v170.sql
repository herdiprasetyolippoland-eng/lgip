-- =====================================================================
-- LGIP v1.7.0
--   1. Data kerja tidak wajib: tetap diingatkan, tidak pernah menahan pekerjaan
--   2. Status permintaan lintas divisi mengikuti Job Mulai, bukan terbitnya job
--   3. Kunci versi: aplikasi Android yang belum diperbarui hanya bisa mengunduh versi baru
-- Aman dijalankan ulang.
-- =====================================================================
create or replace function ganti_fungsi(f text, dari text[], ke text[]) returns void language plpgsql as $$ declare s text; i int; begin
  select pg_get_functiondef(oid) into s from pg_proc where proname = f and pronamespace = 'public'::regnamespace; s := regexp_replace(s, '\n[ \t]+', E'\n', 'g');
  for i in 1..array_length(dari, 1) loop if position(ke[i] in s) > 0 then continue; end if; if position(dari[i] in s) = 0 then raise exception 'Fungsi % berbeda dari versi yang diharapkan (bagian %).', f, i; end if; s := replace(s, dari[i], ke[i]); end loop; execute s; end $$;

-- ---------- 1. data kerja: disarankan, tidak wajib ----------
alter table ref_job_syarat add column if not exists ingat boolean not null default false;
comment on column ref_job_syarat.ingat is 'Data kerja yang diingatkan bila belum ada. Tidak menahan Job Mulai.';
update ref_job_syarat set ingat = true, wajib = false where arah = 'input' and wajib;
create or replace function input_kurang(p uuid) returns text[] language sql stable security definer set search_path = public as $$ select coalesce(array_agg(x->>'nama'), '{}') from jsonb_array_elements(daftar_input(p)) x where (x->>'ingat')::boolean and not (x->>'ada')::boolean $$;
select ganti_fungsi('daftar_input', array[$a$'wajib', r.wajib, 'ket'$a$], array[$a$'wajib', r.wajib, 'ingat', r.ingat, 'ket'$a$]);
select ganti_fungsi('siapkan_input', array[$a$x.k = 'titik' and x.wajib)$a$, $a$'Siapkan data kerja ' || a.job_code, 'Belum ada: ' || array_to_string(k, ', '), a.id)$a$], array[$a$x.k = 'titik' and x.ingat)$a$, $a$'Siapkan data kerja ' || a.job_code, 'Belum ada: ' || array_to_string(k, ', ') || '. Kirim bila tersedia, job tetap bisa berjalan tanpa data ini.', a.id)$a$]);
select ganti_fungsi('catat_aktivitas', array[$a$'Mulai tanpa data lengkap ' || a.job_code, 'Belum ada: ' || array_to_string(input_kurang(v_job), ', ')$a$], array[$a$'Job dimulai, data kerja belum ada ' || a.job_code, 'Belum ada: ' || array_to_string(input_kurang(v_job), ', ') || '. Kirim bila tersedia'$a$]);

-- ---------- 2. status permintaan ----------
create or replace function cek_permintaan(p_nomor text, p_lacak text) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_build_object('ada', true, 'nomor', r.nomor, 'judul', r.judul, 'at', r.at, 'status', case when w.status = 'selesai' then 'selesai' when w.status in ('ditolak','dibatalkan') then 'ditolak' when w.id is null then r.status when j.mulai then 'dikerjakan' when j.n > 0 then 'dijadwalkan' else 'jadi_wo' end, 'catatan', coalesce(w.status_note, r.catatan), 'wo', w.code, 'tenggat', w.due_date,
    'mulai', j.tgl, 'progres', case when j.mulai then (select round(avg(least(s.progress_pct, 100))) from v_job_stage s join assignments a on a.id = s.id where a.work_order_id = w.id and a.status <> 'cancelled') end)
    from wo_permintaan r left join work_orders w on w.id = r.work_order_id left join lateral (select count(*) as n, min(a.work_date) as tgl, coalesce(bool_or(a.kerja #>> '{lapangan,mulai}' is not null or a.kerja #>> '{studio,mulai}' is not null or a.kerja #>> '{olah,mulai}' is not null or a.status in ('in_progress','submitted','returned','approved')), false) as mulai from assignments a where a.work_order_id = w.id and a.status <> 'cancelled' and a.job_approval <> 'rejected') j on true
    where r.nomor = upper(trim(p_nomor)) and r.lacak = p_lacak), jsonb_build_object('ada', false)) $$;
revoke all on function cek_permintaan(text, text) from public; grant execute on function cek_permintaan(text, text) to anon, authenticated;

-- ---------- 3. kunci versi ----------
insert into app_setting (key, value) values ('versi_android', '{"versi":"1.6.0","url":"","aktif":true}') on conflict (key) do nothing;
-- dibaca aplikasi sebelum masuk; hanya nomor versi dan tautan unduh
create or replace function versi_android() returns jsonb language sql stable security definer set search_path = public as $$ select value from app_setting where key = 'versi_android' $$;
create or replace function atur_kunci_versi(p_aktif boolean) returns jsonb language plpgsql security definer set search_path = public as $$ begin
  if not is_section_head() then raise exception 'Kunci versi diatur Section Head.'; end if;
  update app_setting set value = jsonb_set(value, '{aktif}', to_jsonb(p_aktif)), updated_at = now() where key = 'versi_android'; return versi_android(); end $$;
-- penjaga di server: menolak penulisan dari APK lama. Portal, halaman permintaan dan mesin server tidak terpengaruh.
-- APK 1.7.0 ke atas mengirim X-Client-Info "lgip-android/<versi>"; tanda ";antre" untuk data yang sudah tersimpan di HP.
create or replace function jaga_versi() returns void language plpgsql stable security definer set search_path = public as $$ declare h json; m jsonb; c text; v int; tolak boolean := false; begin
  begin
    if coalesce(current_setting('request.method', true), 'GET') in ('GET','HEAD','OPTIONS') then return; end if;
    h := nullif(current_setting('request.headers', true), '')::json; if h->>'origin' is distinct from 'https://localhost' then return; end if;
    if current_setting('request.path', true) ~ '/rpc/(catat_versi|versi_android)$' then return; end if;
    select value into m from app_setting where key = 'versi_android'; if not coalesce((m->>'aktif')::boolean, false) then return; end if;
    c := coalesce(h->>'x-client-info', ''); v := versi_angka(coalesce(substring(c from 'lgip-android/([0-9.]+)'), '0.0.0'));
    tolak := v < versi_angka(m->>'versi') and not (v > 0 and c like '%;antre%');
  exception when others then return; end;
  if tolak then raise sqlstate 'PT403' using message = 'Aplikasi LGIP di HP ini belum diperbarui. Unduh versi ' || (m->>'versi') || ' dari pemberitahuan di Beranda, lalu pasang di atas versi lama. Data yang belum terkirim tetap aman.'; end if; end $$;

create or replace function kabar_versi(p text) returns int language plpgsql security definer set search_path = public as $$ declare u uuid[]; begin
  u := array(select f.id from profiles f left join versi_pakai v on v.user_id = f.id where f.active and f.role in ('surveyor','asisten_surveyor','data_processor','team_leader','admin') and versi_angka(coalesce(v.versi, '0.0.0')) < versi_angka(p));
  delete from notifications where kind = 'versi' and read_at is null and user_id = any(u);
  perform notify_users(u, 'versi', 'Perbarui LGIP ke versi ' || p, 'Aplikasi Android terkunci sampai diperbarui. Ketuk untuk mengunduh. Data yang belum terkirim tetap aman di HP.', null); return coalesce(array_length(u, 1), 0); end $$;
-- pengingat pagi (07.00 WIB, Senin sampai Jumat) untuk yang pernah memakai aplikasi tetapi belum memperbarui
create or replace function ingat_versi_harian() returns void language plpgsql security definer set search_path = public as $$ declare p text := (select value #>> '{}' from app_setting where key = 'versi'); u uuid[]; begin
  u := array(select f.id from profiles f join versi_pakai v on v.user_id = f.id where f.active and versi_angka(v.versi) < versi_angka(p)); if cardinality(u) = 0 then return; end if;
  delete from notifications where kind = 'versi' and read_at is null and user_id = any(u);
  perform notify_users(u, 'versi', 'LGIP di HP Anda belum versi ' || p, 'Perbarui sebelum ke lapangan, selagi ada sinyal. Aplikasi terkunci sampai diperbarui.', null); end $$;
do $$ begin if exists (select 1 from pg_extension where extname = 'pg_cron') then perform cron.unschedule(jobid) from cron.job where jobname = 'lgip_versi'; perform cron.schedule('lgip_versi', '0 0 * * 1-5', 'select public.ingat_versi_harian();'); end if; end $$;

do $$ declare f text; begin
  foreach f in array array['input_kurang(uuid)','daftar_input(uuid)','siapkan_input()','kabar_versi(text)','ingat_versi_harian()'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  execute 'revoke all on function atur_kunci_versi(boolean) from public, anon'; execute 'grant execute on function atur_kunci_versi(boolean) to authenticated';
  execute 'grant execute on function versi_android() to anon, authenticated'; execute 'grant execute on function jaga_versi() to anon, authenticated'; if exists (select 1 from pg_roles where rolname = 'service_role') then execute 'grant execute on function jaga_versi() to service_role'; end if; end $$;
drop function ganti_fungsi(text, text[], text[]);

-- PostgREST memanggil penjaga sebelum setiap permintaan. Membatalkan: alter role authenticator reset pgrst.db_pre_request; notify pgrst, 'reload config';
alter role authenticator set pgrst.db_pre_request = 'public.jaga_versi';
insert into app_setting (key, value) values ('versi_android', '{"versi":"1.7.0","url":"https://github.com/herdiprasetyolippoland-eng/lgip/releases/download/field-build-32/LGIP-Field-32.apk","aktif":true}') on conflict (key) do update set value = excluded.value, updated_at = now();
insert into app_setting (key, value) values ('versi', '"1.7.0"') on conflict (key) do update set value = excluded.value, updated_at = now();
notify pgrst, 'reload config';
notify pgrst, 'reload schema';
