-- =====================================================================
-- LGIP v3.2.0 — Gelombang 1 prioritas 4, fase 1: satu sumber tahap job (lengkapi dan sejajarkan)
--   1. ref_tahap       : + kolom persen; tahap baru "siap" (siap ukur) di antara terima dan ukur
--   2. job_facts       : terbaca juga dalam mode sistem (worker, jadwal), supaya langkah yang dicatat sistem benar
--      tahap_hitung()  : langkah dan tahap sebuah job, dihitung dari fakta yang sama dengan papan job
--      catat_peristiwa : memakai tahap_hitung; mencatat juga bila tahap berubah tanpa langkah berubah
--   3. Pemicu peristiwa tambahan pada survey_files, field_checkins, dp_daily_reports
--   4. tahap_selisih() : jumlah job yang catatan tahapnya tertinggal (untuk pemantau)
--      tahap_selaras() : memperbaiki yang tertinggal; dijadwalkan harian
--   5. v_job_stage dan v_job_board : + kolom tahap_kode, tahap_nama, tahap_persen di ujung.
--      Kolom lama (stage_code, stage_name, progress_pct, stage_pct, step) tidak diubah.
-- Tidak ada perubahan pada Portal, Android, atau worker. Aman dijalankan ulang.
-- =====================================================================

alter table ref_tahap add column if not exists persen numeric check (persen is null or persen between 0 and 100);
insert into ref_tahap (kode, urut, nama, pelaku, langkah, status_kode)
  select 'siap', 0, 'Siap ukur', 'PIC Surveyor', '{}', '20' where not exists (select 1 from ref_tahap where kode = 'siap');
-- urutan: usul, terima, siap, ukur, kirim, masuk, olah, tinjau, tutup, terbit, selesai; tahan (90) dan batal (99) tetap
update ref_tahap t set urut = x.u from (values ('usul', 1), ('terima', 2), ('siap', 3), ('ukur', 4), ('kirim', 5), ('masuk', 6), ('olah', 7), ('tinjau', 8), ('tutup', 9), ('terbit', 10), ('selesai', 11)) x(k, u)
  where t.kode = x.k and t.urut is distinct from x.u;
update ref_tahap set nama = 'Sedang ukur' where kode = 'ukur' and nama = 'Pengukuran di lapangan';
update ref_tahap t set persen = x.p from (values ('usul', 0), ('terima', 0), ('siap', 10), ('ukur', 25), ('kirim', 45), ('masuk', 60), ('olah', 75), ('tinjau', 85), ('tutup', 95), ('terbit', 100), ('selesai', 100)) x(k, p)
  where t.kode = x.k and t.persen is null;
comment on column ref_tahap.persen is 'Persen kemajuan job pada tahap ini; kosong untuk tahan (memakai persen tahap sebelumnya) dan batal';

create index if not exists ix_job_peristiwa_job_id on job_peristiwa (assignment_id, id);

-- Fakta job harus terbaca sama siapa pun pemicunya. Sebelum v3.2.0 job_facts mengembalikan kosong bila tidak ada
-- pengguna login (worker, jadwal, admin database), sehingga langkah yang dicatat sistem bisa keliru.
do $$ declare d text := pg_get_functiondef('job_facts(uuid)'::regprocedure);
  a text := 'if not can_see_assignment(p_assignment) then return null; end if;';
  b text := 'if not (can_see_assignment(p_assignment) or current_setting(''lgip.system'', true) is not distinct from ''on'') then return null; end if;';
begin
  if position(b in d) > 0 then return; end if;
  if position(a in d) = 0 then raise exception 'job_facts: baris pemeriksaan akses tidak ditemukan; skrip 63 perlu disesuaikan'; end if;
  execute replace(d, a, b); end $$;

-- langkah dan tahap sebuah job. Langkah pic_ukur terbagi dua: siap ukur (belum mulai) dan sedang ukur.
-- Dihitung dalam mode sistem agar hasilnya tidak bergantung pada siapa yang memicu; mode dikembalikan sesudahnya.
create or replace function tahap_hitung(p_job uuid) returns table (langkah text, tahap text) language plpgsql security definer set search_path = public as $$
declare v_mode text := current_setting('lgip.system', true);
begin
  perform set_config('lgip.system', 'on', true);
  begin
    return query
    select x.l,
           case when x.l = 'pic_ukur' and not (x.status in ('in_progress', 'returned', 'submitted', 'approved') or exists (select 1 from field_reports f where f.assignment_id = x.id)) then 'siap'
                else tahap_dari_langkah(x.l) end
    from (select a.id, a.status::text status,
                 coalesce(b.step, case when a.status::text = 'cancelled' or a.job_approval::text = 'rejected' then 'batal' when a.status::text = 'approved' then 'selesai' end) l
          from assignments a left join v_job_board b on b.id = a.id where a.id = p_job) x
    where x.l is not null;
  exception when others then perform set_config('lgip.system', coalesce(v_mode, ''), true); raise; end;
  perform set_config('lgip.system', coalesce(v_mode, ''), true);
end $$;
revoke all on function tahap_hitung(uuid) from public, anon, authenticated;

create or replace function catat_peristiwa(p_job uuid, p_sumber text default 'sistem') returns void language plpgsql security definer set search_path = public as $$
declare v record; v_lama record;
begin
  if p_job is null then return; end if;
  select langkah, tahap into v from tahap_hitung(p_job);
  if v.langkah is null then return; end if;
  select ke_langkah, ke_tahap into v_lama from job_peristiwa where assignment_id = p_job order by id desc limit 1;
  if v_lama.ke_langkah is not distinct from v.langkah and v_lama.ke_tahap is not distinct from v.tahap then return; end if;
  insert into job_peristiwa (assignment_id, oleh, dari_tahap, ke_tahap, dari_langkah, ke_langkah, sumber)
  values (p_job, auth.uid(), v_lama.ke_tahap, v.tahap, v_lama.ke_langkah, v.langkah, p_sumber);
exception when others then
  raise warning 'catat_peristiwa(%) dilewati: %', p_job, sqlerrm;
end $$;
revoke all on function catat_peristiwa(uuid, text) from public, anon, authenticated;

-- pemicu untuk tabel yang memuat daftar job (dp_daily_reports.assignment_ids)
create or replace function trg_peristiwa_banyak() returns trigger language plpgsql security definer set search_path = public as $$
declare j uuid;
begin
  begin
    for j in select distinct x from unnest(coalesce(case when tg_op <> 'DELETE' then new.assignment_ids end, '{}') || coalesce(case when tg_op <> 'INSERT' then old.assignment_ids end, '{}')) x loop
      perform catat_peristiwa(j, tg_table_name);
    end loop;
  exception when others then raise warning 'trg_peristiwa_banyak pada % dilewati: %', tg_table_name, sqlerrm; end;
  if tg_op = 'DELETE' then return old; end if; return new; end $$;
revoke all on function trg_peristiwa_banyak() from public, anon, authenticated;

drop trigger if exists trg_zzzzz_peristiwa on survey_files;
create trigger trg_zzzzz_peristiwa after insert or delete or update of assignment_id, stage, handover_id, peran on survey_files for each row execute function trg_peristiwa();
drop trigger if exists trg_zzzzz_peristiwa on field_checkins;
create trigger trg_zzzzz_peristiwa after insert or delete or update of assignment_id on field_checkins for each row execute function trg_peristiwa();
drop trigger if exists trg_zzzzz_peristiwa on dp_daily_reports;
create trigger trg_zzzzz_peristiwa after insert or delete or update of assignment_ids, status on dp_daily_reports for each row execute function trg_peristiwa_banyak();

-- jumlah job yang catatan tahapnya berbeda dari hitungan sekarang
create or replace function tahap_selisih() returns int language sql security definer set search_path = public as $$
  select count(*)::int from assignments a cross join lateral tahap_hitung(a.id) h
    left join lateral (select ke_langkah, ke_tahap from job_peristiwa p where p.assignment_id = a.id order by p.id desc limit 1) p on true
  where p.ke_langkah is distinct from h.langkah or p.ke_tahap is distinct from h.tahap $$;
revoke all on function tahap_selisih() from public, anon, authenticated;

create or replace function tahap_selaras() returns jsonb language plpgsql security definer set search_path = public as $$
declare j uuid; n int := 0; v_awal int;
begin
  v_awal := tahap_selisih();
  for j in select a.id from assignments a cross join lateral tahap_hitung(a.id) h
             left join lateral (select ke_langkah, ke_tahap from job_peristiwa p where p.assignment_id = a.id order by p.id desc limit 1) p on true
           where p.ke_langkah is distinct from h.langkah or p.ke_tahap is distinct from h.tahap loop
    perform catat_peristiwa(j, 'selaras'); n := n + 1;
  end loop;
  return jsonb_build_object('tertinggal', v_awal, 'diperbaiki', n, 'sisa', tahap_selisih(), 'pada', now()); end $$;
revoke all on function tahap_selaras() from public, anon, authenticated;

do $$ begin if exists (select 1 from pg_extension where extname = 'pg_cron') then
  perform cron.unschedule(jobid) from cron.job where jobname = 'lgip_tahap';
  perform cron.schedule('lgip_tahap', '40 18 * * *', 'select public.tahap_selaras();'); end if; end $$;

-- kolom tahap di ujung kedua view; kolom lama tidak berubah
do $$ declare v text; d text; begin
  foreach v in array array['v_job_stage', 'v_job_board'] loop
    if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = v and column_name = 'tahap_kode') then
      d := regexp_replace(pg_get_viewdef(v::regclass), ';\s*$', '');
      execute format($f$create or replace view %I with (security_invoker = on) as
        select x.*, t.kode as tahap_kode, t.nama as tahap_nama,
               coalesce(t.persen, case when pk.ke_tahap = 'tahan' then (select r.persen from job_peristiwa q join ref_tahap r on r.kode = q.ke_tahap
                                                                          where q.assignment_id = x.id and q.ke_tahap <> 'tahan' order by q.id desc limit 1) end) as tahap_persen
        from (%s) x
        left join lateral (select p.ke_tahap from job_peristiwa p where p.assignment_id = x.id order by p.id desc limit 1) pk on true
        left join ref_tahap t on t.kode = pk.ke_tahap$f$, v, d);
    end if;
  end loop; end $$;

-- job yang sudah ada disejajarkan sekali
select tahap_selaras();

comment on function tahap_hitung(uuid) is 'Langkah dan tahap job sekarang, dihitung dari fakta job (v3.2.0)';
comment on function tahap_selisih() is 'Jumlah job yang catatan tahap terakhirnya berbeda dari hitungan sekarang; dipakai pemantau (v3.2.0)';
comment on function tahap_selaras() is 'Mencatat ulang tahap job yang tertinggal; dijadwalkan harian (v3.2.0)';
select catat_migrasi(63, '63_v320.sql', null, 'Satu sumber tahap job, fase 1: persen per tahap, tahap siap ukur, pemicu peristiwa dilengkapi, penyelaras harian, kolom tahap di v_job_stage dan v_job_board');
notify pgrst, 'reload schema';
