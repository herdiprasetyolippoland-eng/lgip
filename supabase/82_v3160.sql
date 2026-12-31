-- =====================================================================
-- LGIP v3.16.0 — pengingat Job Selesai yang belum ditekan (permintaan Section Head 31 Desember 2026)
--   Job yang masih berjalan padahal pekerjaannya tampak selesai diingatkan ke tim, karena waktu kerjanya terus dihitung dan memengaruhi KPI.
--   Tiga tanda: data sudah dikirim dan tidak ada kegiatan lagi (sekali tiap sesi), tenggat tiba dan jam kerja sudah habis, atau tidak ada kegiatan sejak hari kerja sebelumnya.
--   Paling banyak satu pengingat tiap job tiap hari kerja. Pada pengingat kedua Section Head diberi tahu, satu kali. Job yang ditahan, hari libur, dan orang yang cuti dilewati.
--   Butuh skrip 81. Tidak mengubah waktu kerja atau laporan. Sekaligus menghaluskan lingkaran buffer pada analisis spasial. Aman dijalankan ulang.
-- =====================================================================
begin;
create table if not exists pengingat_selesai (sesi_id uuid not null references sesi_kerja(id) on delete cascade, tanggal date not null, alasan text not null check (alasan in ('kirim', 'tenggat', 'diam')), pada timestamptz not null default now(), primary key (sesi_id, tanggal));
comment on table pengingat_selesai is 'Pengingat Job Selesai yang sudah dikirim, supaya tidak berulang pada hari yang sama (v3.16.0)'; comment on column pengingat_selesai.alasan is 'kirim: data sudah dikirim; tenggat: tenggat tiba; diam: tidak ada kegiatan';
insert into app_setting (key, value) values ('pengingat_selesai', '{"aktif": true, "setelah_kirim_menit": 60}') on conflict (key) do nothing;

create or replace function ingatkan_selesai(p_kini timestamptz default now()) returns int language plpgsql security definer set search_path = public as $$
declare v jsonb := coalesce((select value from app_setting where key = 'pengingat_selesai'), '{}'); jk jsonb := coalesce((select value from app_setting where key = 'jam_kerja'), '{}'); r record; d date; w time; lalu date; al text; akhir timestamptz; kirim timestamptz; o uuid[]; n int := 0; kali int; ker text; isi text; begin
  if not coalesce((v->>'aktif')::boolean, true) then return 0; end if;
  -- pengingat yang jobnya sudah ditutup tidak perlu dibaca lagi
  update notifications x set read_at = p_kini where x.kind = 'job_lupa' and x.read_at is null and not exists (select 1 from sesi_kerja s join assignments a on a.id = s.assignment_id where s.assignment_id = x.assignment_id and s.selesai is null and a.status not in ('approved', 'cancelled'));
  for r in select s, s.id sid, s.tahap, s.mulai, a.id jid, a.job_code, a.due_date, coalesce(g.timezone, 'Asia/Jakarta') z from sesi_kerja s join assignments a on a.id = s.assignment_id left join projects p on p.id = a.project_id left join regions g on g.id = p.region_id
    where s.selesai is null and a.status not in ('approved', 'cancelled') and not coalesce(a.on_hold, false) loop
    d := (p_kini at time zone r.z)::date; w := (p_kini at time zone r.z)::time; if hari_libur(d) is not null or exists (select 1 from pengingat_selesai where sesi_id = r.sid and tanggal = d) then continue; end if;
    if r.tahap = 'lapangan' then select max(sent_at) into kirim from data_handovers where assignment_id = r.jid and sent_at > r.mulai and status <> 'dikembalikan'; else select max(created_at) into kirim from processing_reports where assignment_id = r.jid and created_at > r.mulai; end if;
    akhir := greatest(r.mulai, (select max(at) from aktivitas where assignment_id = r.jid and tahap = r.tahap), case when r.tahap = 'lapangan' then (select max(at) from field_checkins where assignment_id = r.jid) end, (select max(uploaded_at) from survey_files where assignment_id = r.jid and uploaded_at > r.mulai));
    select max(g::date) into lalu from generate_series(d - 21, d - 1, interval '1 day') g where hari_libur(g::date) is null;
    al := case when kirim < p_kini - make_interval(mins => coalesce((v->>'setelah_kirim_menit')::int, 60)) and akhir < kirim + interval '15 minutes' and not exists (select 1 from pengingat_selesai where sesi_id = r.sid and alasan = 'kirim') then 'kirim'
      when r.due_date <= d and w >= coalesce(jk->>'selesai', '17:30')::time then 'tenggat' when w >= coalesce(jk->>'mulai', '08:30')::time and (akhir at time zone r.z)::date < lalu then 'diam' end; if al is null then continue; end if;
    insert into pengingat_selesai (sesi_id, tanggal, alasan, pada) values (r.sid, d, al, p_kini) on conflict do nothing; if not found then continue; end if; n := n + 1;
    o := array(select x from unnest(orang_sesi(r.s, d)) x where not exists (select 1 from leaves l where l.profile_id = x and d between l.start_date and l.end_date)); ker := case r.tahap when 'lapangan' then 'mengukur' when 'olah' then 'mengolah data' else 'mengerjakan' end;
    isi := case al when 'kirim' then 'Data sudah dikirim pukul ' || to_char(kirim at time zone r.z, 'HH24.MI') when 'tenggat' then case when r.due_date = d then 'Tenggat job hari ini' else 'Tenggat job ' || to_char(r.due_date, 'DD/MM/YYYY') || ' sudah lewat' end else 'Tidak ada kegiatan sejak ' || to_char(akhir at time zone r.z, 'DD/MM/YYYY') end;
    perform notify_users(o, 'job_lupa', 'Sudah selesai ' || ker || '? ' || r.job_code, isi || ', tetapi Job Selesai belum ditekan. Waktu kerja masih dihitung dan memengaruhi KPI tim.', r.jid);
    select count(*) into kali from pengingat_selesai where sesi_id = r.sid; if kali = 2 then
      perform notify_users(array(select id from profiles where role in ('team_leader', 'admin') and active), 'job_lupa', 'Job Selesai belum ditekan, 2 kali diingatkan ' || r.job_code, coalesce((select string_agg(full_name, ', ' order by full_name) from profiles where id = any(orang_sesi(r.s, d))), 'Tim') || '. ' || isi || '. Pastikan pekerjaannya memang masih berjalan.', r.jid); end if;
  end loop; return n; end $$;
-- uji penutup Spatial Analysis: lingkaran buffer dari 32 sisi membuat luas buffer titik 0,64% terlalu kecil; kini 128 sisi (0,04%)
do $$ declare d text := pg_get_functiondef('sa_buffer(uuid,uuid,numeric)'::regprocedure); n text; begin if d ~ 'p_distance::float8,\s*32' then return; end if;
  n := regexp_replace(d, 'st_buffer\(st_transform\(f\.geom,\s*e\),\s*p_distance\)', 'st_buffer(st_transform(f.geom, e), p_distance::float8, 32)'); if n = d then raise exception 'Fungsi sa_buffer berbeda dari yang diperkirakan'; end if; execute n; end $$;
alter table pengingat_selesai enable row level security; revoke all on pengingat_selesai from anon, authenticated; grant all on pengingat_selesai to service_role;
drop policy if exists akun_aktif on pengingat_selesai; create policy akun_aktif on pengingat_selesai as restrictive for all using ((select my_role()) is not null) with check ((select my_role()) is not null);
revoke all on function ingatkan_selesai(timestamptz) from public, anon, authenticated;
do $$ begin if exists (select 1 from pg_extension where extname = 'pg_cron') then
  perform cron.unschedule(jobid) from cron.job where jobname = 'lgip_selesai'; perform cron.schedule('lgip_selesai', '7,22,37,52 1-14 * * *', 'select public.ingatkan_selesai();'); end if; end $$;
select catat_migrasi(82, '82_v3160.sql', null, 'Pengingat Job Selesai yang belum ditekan');
notify pgrst, 'reload schema';
commit;
