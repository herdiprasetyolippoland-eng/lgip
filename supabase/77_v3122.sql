-- LGIP v3.12.2 — paket 2.2 langkah 3: hapus kolom lama job (priority, area, job_code_lama). Disetujui Section Head 31 Desember 2026.
-- Penggantinya: prio (dihitung dari klasifikasi) dan spek/luas. Berhenti sendiri bila masih ada isi yang belum ada di penggantinya. Aman dijalankan ulang.
-- Jalankan setelah Portal v3.12.2 terpasang dan kunci versi aplikasi berada di build 52 atau lebih baru.
begin;
do $$ declare n1 int; n2 int; n3 int; d text; ket text; begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'assignments' and column_name in ('priority', 'area', 'job_code_lama')) then raise notice 'Kolom lama sudah tidak ada.'; return; end if;
  select count(*) filter (where area is not null), count(*) filter (where job_code_lama is not null), count(*) filter (where priority is distinct from prio and status not in ('approved', 'cancelled')) into n1, n2, n3 from assignments;
  if current_setting('lgip.lewati_periksa', true) is distinct from 'on' and n1 + n2 + n3 > 0 then raise exception 'Dibatalkan: % area, % kode lama, dan % prioritas belum sama dengan penggantinya.', n1, n2, n3; end if;
  -- papan job ditulis ulang tanpa kedua kolom; isi, urutan kolom lain, hak, dan keterangannya tetap
  d := regexp_replace(pg_get_viewdef('v_job_board'::regclass), '[ \n]+(a|b|s|x)\.(area|priority),', '', 'g'); ket := obj_description('v_job_board'::regclass);
  if d ~ '\.(area|priority)\M' then raise exception 'Papan job masih memakai kolom lama.'; end if;
  drop view v_job_board; execute 'create view v_job_board with (security_invoker = on) as ' || d;
  revoke all on v_job_board from public, anon; grant select on v_job_board to authenticated, service_role; if ket is not null then execute format('comment on view v_job_board is %L', ket); end if;
  alter table assignments drop column priority, drop column area, drop column job_code_lama;
end $$;

-- fungsi yang masih menyebut kolom itu
do $$ declare d text; begin
  d := pg_get_functiondef('periksa_usulan'::regproc);
  if d ~ '''priority''' then d := regexp_replace(d, '''priority'', case when p->>''priority'' in \(''1'',''2'',''3''\) then \(p->>''priority''\)::int else 2 end, ', '');
    if d ~ '''priority''' then raise exception 'periksa_usulan belum bersih.'; end if; execute d; end if;
  d := pg_get_functiondef('request_qfield_package'::regproc);
  if d ~ 'a\.area is null and ' then execute replace(d, 'a.area is null and ', ''); end if;
  d := pg_get_functiondef('job_kolom_periksa'::regproc);
  if d ~ 'job_code_lama' then d := regexp_replace(d, '''kolom_lama'', jsonb_build_object\(''area''.*?\)\),\s*(?=''klasifikasi_tanpa_prioritas'')', ''); if d ~ 'job_code_lama' then raise exception 'job_kolom_periksa belum bersih.'; end if; execute d; end if;
end $$;
select catat_migrasi(77, '77_v3122.sql', null, 'Paket 2.2 langkah 3: kolom lama job dihapus');
notify pgrst, 'reload schema';
commit;
