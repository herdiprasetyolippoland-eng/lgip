-- Pembatal skrip 125: ringkasan blok HP dihapus dan ruas_catat kembali seperti semula. Foto yang sudah tercatat tetap ada.
begin;
do $$ begin if exists (select 1 from skema_migrasi where nomor > 125) then raise exception 'Batalkan dulu skrip yang lebih baru dari 125.'; end if; end $$;

CREATE OR REPLACE FUNCTION public.ruas_catat(p jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare r ruas%rowtype; i uuid := coalesce(nullif(p->>'id', '')::uuid, gen_random_uuid()); a numeric := nullif(p->>'dari', '')::numeric; z numeric := nullif(p->>'sampai', '')::numeric; d date := coalesce(nullif(p->>'tanggal', '')::date, wib_today()); f uuid := nullif(p->>'file_id', '')::uuid; kt boolean; begin
  if exists (select 1 from ruas_maju where id = i and oleh = auth.uid()) then return i; end if; select * into r from ruas where id = nullif(p->>'ruas', '')::uuid and status = 'aktif'; if not found then raise exception 'Ruas tidak ditemukan.'; end if; perform bangun_lihat(r.location_id); kt := coalesce(is_section_head() or has_role('data_processor'), false);
  if not (kt or coalesce(petak_pic(r.location_id), false)) then raise exception 'Kemajuan dicatat PIC blok, pemegang job di blok ini, atau Data Processing.'; end if; if not exists (select 1 from ref_tahap_ruas where jenis = ruas_kelompok(r.jenis) and kode = p->>'tahap') then raise exception 'Pilih tahapnya.'; end if;
  if a is null or z is null or a < 0 or z <= a then raise exception 'Meter akhir harus lebih besar daripada meter awal.'; end if; if z > r.panjang_m then raise exception 'Ruas ini hanya % m.', r.panjang_m; end if; if d > wib_today() then raise exception 'Tanggalnya di masa depan.'; end if; if f is not null and not exists (select 1 from survey_files where id = f and uploaded_by = auth.uid() and project_id = r.project_id) then raise exception 'Fotonya tidak ditemukan. Unggah lagi.'; end if;
  insert into ruas_maju (id, ruas_id, tahap, dari_m, sampai_m, tanggal, assignment_id, file_id, catatan, lat, lon, oleh) values (i, r.id, p->>'tahap', a, z, d, (select id from assignments where id = nullif(p->>'job', '')::uuid and location_id = r.location_id), f, nullif(trim(p->>'catatan'), ''), nullif(p->>'lat', '')::float8, nullif(p->>'lon', '')::float8, auth.uid());
  perform notify_users(array(select id from profiles where active and role in ('team_leader', 'admin') and id <> auth.uid()), 'data_kerja', 'Kemajuan ruas ' || r.kode, (select nama from ref_tahap_ruas where jenis = ruas_kelompok(r.jenis) and kode = p->>'tahap') || ' meter ' || a || ' sampai ' || z || '. Periksa lalu sahkan.', null); return i; end $function$
;
drop function if exists hp_blok(uuid), ruas_foto(uuid,text,uuid);

delete from skema_migrasi where nomor = 125;
notify pgrst, 'reload schema';
commit;
