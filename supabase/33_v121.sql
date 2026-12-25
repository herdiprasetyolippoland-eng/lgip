-- LGIP v1.2.1 — jalankan setelah 32_v120.sql. Aman dijalankan ulang.
-- Pilihan baru (Klasifikasi, Type, Object) hanya dibuat Section Head.
create or replace function opsi_baru(p_grup text, p_nama text, p_kode text default null, p_sifat text default null) returns text language plpgsql security definer set search_path = public as $$
declare n text := regexp_replace(trim(coalesce(p_nama, '')), '\s+', ' ', 'g'); k text; b text; w text[]; i int := 1; begin
  if not is_section_head() then raise exception 'Pilihan baru ditambahkan oleh Section Head.'; end if;
  if p_grup not in ('klasifikasi','type','object') then raise exception 'Kelompok pilihan tidak dikenal.'; end if; if length(n) < 2 then raise exception 'Isi nama pilihan baru.'; end if;
  select kode into k from ref_job_opsi where grup = p_grup and lower(nama) = lower(n); if k is not null then update ref_job_opsi set active = true where grup = p_grup and kode = k and not active; return k; end if;
  k := upper(regexp_replace(coalesce(p_kode, ''), '[^A-Za-z0-9]', '', 'g'));
  if k <> '' then if k !~ '^[A-Z0-9]{2,4}$' then raise exception 'Kode singkat 2 sampai 4 huruf atau angka.'; end if; if exists (select 1 from ref_job_opsi where grup = p_grup and kode = k) then raise exception 'Kode % sudah dipakai %.', k, opsi_nama(p_grup, k); end if;
  else w := regexp_split_to_array(trim(regexp_replace(upper(n), '[^A-Z0-9]+', ' ', 'g')), ' '); b := case when cardinality(w) >= 3 then left(w[1],1)||left(w[2],1)||left(w[3],1) when cardinality(w) = 2 then left(w[1],2)||left(w[2],1) else left(w[1],3) end; if length(b) < 2 then b := rpad(b, 3, 'X'); end if; k := b;
    while exists (select 1 from ref_job_opsi where grup = p_grup and kode = k) loop i := i + 1; k := left(b, 3) || i; if i > 9 then k := 'X' || lpad(((select count(*) from ref_job_opsi))::text, 3, '0'); exit; end if; end loop; end if;
  insert into ref_job_opsi (grup, kode, nama, sort, sifat, aturan_ukur, aturan_stakeout) values (p_grup, k, n, 60, case when p_grup = 'type' then case when p_sifat = 'stakeout' then 'stakeout' else 'ukur' end end, case when p_grup = 'object' then 'topografi' end, case when p_grup = 'object' then 'stake_out' end); return k; end $$;
insert into app_setting (key, value) values ('versi', '"1.2.1"') on conflict (key) do update set value = excluded.value, updated_at = now();
notify pgrst, 'reload schema';
