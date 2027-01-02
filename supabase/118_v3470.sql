-- =====================================================================
-- LINTANG v3.47.0 — Paket 6 langkah 3 (rancangan disetujui Section Head 2 Januari 2027) dan berita acara di Repository pusat
--   1. Berita acara dari pihak lain didaftarkan dengan nomor aslinya, diperiksa Section Head, lalu dihitung sebagai syarat job.
--   2. Tiap berita acara tahu bloknya, jadi tampil di rak Repository pusat bersama pindaiannya. Kelengkapan rak tidak berubah karenanya.
--   3. Daftar bisa disaring per bulan. Angka di laporan bulanan dihitung dengan aturan yang sama dengan daftar.
--   Aman dijalankan ulang.
-- =====================================================================
begin;
create function pg_temp.tambal(p_fungsi text, p text[]) returns void language plpgsql as $f$ declare d text := pg_get_functiondef(p_fungsi::regprocedure); i int; begin
  for i in 1 .. cardinality(p) by 2 loop if position(p[i + 1] in d) > 0 then continue; end if; if position(p[i] in d) = 0 then raise exception '% berbeda dari yang diperkirakan: %', p_fungsi, left(p[i], 90); end if; d := replace(d, p[i], p[i + 1]); end loop; execute d; end $f$;

-- ---------- 1. blok tiap berita acara ----------
alter table ba_terbit add column if not exists location_id uuid references ref_location(id) on delete set null, add column if not exists penerbit text;
comment on column ba_terbit.location_id is 'Blok, diisi sendiri dari job, Owner Estimate, atau serah terimanya (v3.47.0)'; comment on column ba_terbit.penerbit is 'Instansi penerbit, untuk berita acara dari pihak lain'; create index if not exists ix_ba_terbit_location on ba_terbit (location_id);
create or replace function ba_tempat() returns trigger language plpgsql security definer set search_path = public as $f$ begin
  new.location_id := coalesce(new.location_id, (select location_id from assignments where id = new.assignment_id), case new.sumber when 'opname' then (select e.location_id from volume_opname o join volume_oe e on e.id = o.oe_id where o.id = new.sumber_id) when 'serah' then (select location_id from serah_ukur where id = new.sumber_id) end);
  new.project_id := coalesce(new.project_id, (select project_id from assignments where id = new.assignment_id)); return new; end $f$;
do $$ begin if not exists (select 1 from pg_trigger where tgrelid = 'ba_terbit'::regclass and tgname = 'trg_a_ba_tempat') then create trigger trg_a_ba_tempat before insert on ba_terbit for each row execute function ba_tempat(); end if; end $$;
update ba_terbit b set location_id = coalesce((select location_id from assignments where id = b.assignment_id), case b.sumber when 'opname' then (select e.location_id from volume_opname o join volume_oe e on e.id = o.oe_id where o.id = b.sumber_id) when 'serah' then (select location_id from serah_ukur where id = b.sumber_id) end), project_id = coalesce(project_id, (select project_id from assignments where id = b.assignment_id)) where location_id is null;

-- ---------- 2. dari pihak lain ----------
create or replace function ba_luar(p jsonb) returns text language plpgsql security definer set search_path = public as $f$ declare a assignments%rowtype; l ref_location%rowtype; f survey_files%rowtype; r ref_ba%rowtype; k text; n text := nullif(trim(p->>'nomor'), ''); d date := nullif(p->>'tanggal', '')::date; g uuid; ph jsonb; j uuid := nullif(p->>'job', '')::uuid; begin perform wajib_hak('olah_data');
  if not (is_section_head() or has_role('data_processor')) then raise exception 'Berita acara dari pihak lain didaftarkan Data Processing atau Section Head.'; end if;
  if j is not null then select * into a from assignments where id = j; if a.id is null or not can_see_assignment(j) then raise exception 'Job tidak ditemukan atau di luar wilayah kerja Anda.'; end if; if a.status = 'cancelled' then raise exception 'Job ini sudah dibatalkan.'; end if; end if;
  select * into l from ref_location where id = coalesce(a.location_id, nullif(p->>'lokasi', '')::uuid); if l.id is null then raise exception 'Pilih job atau bloknya.'; end if;
  select * into f from survey_files where id = nullif(p->>'file_id', '')::uuid; if f.id is null or f.uploaded_by is distinct from auth.uid() or f.assignment_id is distinct from a.id or f.metadata->>'ba_luar' is distinct from 'ya' then raise exception 'Berkasnya tidak ditemukan. Unggah lagi.'; end if; if f.file_name !~* '\.(pdf|png|jpe?g)$' then raise exception 'Berkas berupa PDF, JPG, atau PNG.'; end if; g := coalesce(a.project_id, f.project_id); if not can_see_project(g) then raise exception 'Blok ini di luar wilayah kerja Anda.'; end if;
  if length(n) < 3 or n is null then raise exception 'Isi nomor seperti tertulis di dokumennya.'; end if; if length(trim(coalesce(p->>'penerbit', ''))) < 3 then raise exception 'Isi instansi yang menerbitkannya.'; end if; if d is null or d > wib_today() then raise exception 'Tanggal dokumen kosong atau di masa depan.'; end if;
  if exists (select 1 from ba_terbit where nomor = n and keadaan in ('disusun', 'tanda_tangan', 'siap', 'berlaku')) then raise exception 'Nomor % sudah ada di daftar berita acara.', n; end if; select * into r from ref_ba where kode = nullif(p->>'ref', '') limit 1;
  select coalesce(jsonb_agg(jsonb_build_object('n', left(trim(x), 120), 'j', '', 'ttd', true)) filter (where trim(x) <> ''), '[]') into ph from unnest(string_to_array(coalesce(p->>'pihak', ''), ';')) x; if jsonb_array_length(ph) = 0 then raise exception 'Isi nama yang menandatangani.'; end if; k := ba_kode_baru();
  insert into ba_terbit (kode, sidik, nomor, jenis, tanggal, pekerjaan, lokasi, assignment_id, pihak, oleh, macam, ref_kode, keadaan, catatan, penerbit, project_id, location_id, pindaian) values (k, encode(sha256(convert_to(concat_ws('|', n, p->>'penerbit', d, f.storage_path), 'utf8')), 'hex'), n, coalesce(nullif(trim(p->>'judul'), ''), r.nama, 'Berita acara'), d, coalesce(a.title, nullif(trim(p->>'judul'), '')), l.name, a.id, ph, auth.uid(), 'luar', r.kode, 'siap', nullif(trim(p->>'catatan'), ''), trim(p->>'penerbit'), g, l.id,
    jsonb_build_object('file_id', f.id, 'nama', f.file_name, 'bucket', f.bucket, 'path', f.storage_path, 'cara', 'luar', 'tgl', d, 'oleh', (select full_name from profiles where id = auth.uid()), 'pada', now()));
  perform notify_users(array(select id from profiles where active and role in ('team_leader', 'admin')), 'ba_siap', 'Periksa berita acara dari luar ' || n, 'Dari ' || trim(p->>'penerbit') || '. Cocokkan dengan berkasnya sebelum disahkan.', a.id); return k; end $f$;
comment on function ba_luar(jsonb) is 'Mendaftarkan berita acara dari pihak lain dengan nomor aslinya (v3.47.0)';
select pg_temp.tambal('ba_beda(ba_terbit)', array[$a$select (b.isi->'hasil'$a$, $b$select b.macam = 'hasil' and (b.isi->'hasil'$b$]);
select pg_temp.tambal('ba_ambil(text,text[])', array[$a$if b.macam <> 'hasil' then$a$, $b$if b.macam = 'lapangan' then$b$]);
select pg_temp.tambal('ba_buka(text,text)', array[$a$then raise exception 'Tulis alasannya.'; end if;$a$, $b$then raise exception 'Tulis alasannya.'; end if;
  if b.macam = 'luar' then update ba_terbit set keadaan = 'ditarik', ditarik_at = now(), ditarik_oleh = auth.uid(), ditarik_alasan = 'Dikembalikan: ' || trim(p_alasan) where kode = p_kode; perform notify_users(array[b.oleh], 'ba_kembali', 'Berita acara dari luar dikembalikan ' || b.nomor, trim(p_alasan), b.assignment_id); return; end if;$b$]);
select pg_temp.tambal('ba_lihat(ba_terbit)', array[$a$or b.sumber <> 'job' and$a$, $b$or (b.sumber <> 'job' or b.assignment_id is null) and$b$]);
select pg_temp.tambal('keputusan_daftar()', array[$a$_cek('Isinya sama dengan hasil yang disetujui', not ba_beda(b), 'hasilnya berubah, susun ulang dulu')$a$, $b$case b.macam when 'luar' then _cek('Berkas aslinya terlampir', b.pindaian is not null) else _cek('Isinya sama dengan hasil yang disetujui', not ba_beda(b), 'hasilnya berubah, susun ulang dulu') end$b$,
  $a$_baris('Pihak', (select string_agg(p.nama || ' (' || p.peran || ')', ', ' order by p.urut) from ba_pihak p where p.kode = b.kode))$a$, $b$_baris('Penerbit', b.penerbit), _baris('Pihak', coalesce((select string_agg(p.nama || ' (' || p.peran || ')', ', ' order by p.urut) from ba_pihak p where p.kode = b.kode), (select string_agg(x->>'n', ', ') from jsonb_array_elements(b.pihak) x)))$b$,
  $a$where b.macam = 'hasil' and b.keadaan = 'siap'$a$, $b$where b.macam in ('hasil', 'luar') and b.keadaan = 'siap'$b$]);

-- ---------- 3. saringan bulan dan laporan ----------
select pg_temp.tambal('ba_daftar(jsonb)', array[$a$or b.sumber <> 'job' and (select$a$, $b$or (b.sumber <> 'job' or b.assignment_id is null) and (select$b$, $a$where (j is null or b.assignment_id = j) and$a$, $b$where (j is null or b.assignment_id = j) and (p->>'bulan' is null or to_char(coalesce(b.disahkan_pada, b.at) at time zone 'Asia/Jakarta', 'YYYY-MM') = p->>'bulan') and$b$,
  $a$'daftar', (select$a$, $b$'lama', (select count(*) from l where keadaan in ('tanda_tangan', 'siap') and at < now() - interval '7 days'), 'daftar', (select$b$, $a$'sumber', sumber,$a$, $b$'sumber', sumber, 'penerbit', penerbit,$b$]);
select pg_temp.tambal('laporan_bulanan(date)', array[$a$'ba', (select count(*) from ba_terbit where at >= a and at < b and keadaan = 'berlaku'),$a$, $b$'ba', (select count(*) from ba_terbit where coalesce(disahkan_pada, at) >= a and coalesce(disahkan_pada, at) < b and keadaan = 'berlaku'),
    'ba_rinci', jsonb_build_object('macam', (select coalesce(jsonb_object_agg(macam, n), '{}') from (select macam, count(*) n from ba_terbit where coalesce(disahkan_pada, at) >= a and coalesce(disahkan_pada, at) < b and keadaan = 'berlaku' group by 1) z), 'jenis', (select coalesce(jsonb_agg(jsonb_build_object('nama', nama, 'n', n) order by n desc, nama), '[]') from (select coalesce((select r.nama from ref_ba r where r.kode = t.ref_kode limit 1), t.jenis) nama, count(*) n from ba_terbit t where coalesce(disahkan_pada, at) >= a and coalesce(disahkan_pada, at) < b and keadaan = 'berlaku' group by 1) z), 'tunggu', (select count(*) from ba_terbit where at < b and keadaan in ('disusun', 'tanda_tangan', 'siap')), 'ditarik', (select count(*) from ba_terbit where ditarik_at >= a and ditarik_at < b)),$b$]);

-- ---------- 4. Repository pusat ----------
-- berkas satu BA: pindaian atau dokumen luar; untuk BA dari HP, PDF berita acara di job-nya
create or replace function ba_berkas(b ba_terbit) returns uuid[] language sql stable security definer set search_path = public as $f$ select case when b.pindaian is not null then array[(b.pindaian->>'file_id')::uuid] when b.macam = 'lapangan' then (select array_agg(id) from survey_files where assignment_id = b.assignment_id and peran = 'berita_acara') end $f$;
do $$ declare d text := pg_get_functiondef('katalog_isi(uuid[])'::regprocedure); begin
  if position('ba_terbit' in d) = 0 then
    d := regexp_replace(d, '\s*\$function\$\s*$', $b$
  union all select b.loc, case when x.ref_kode like 'BA-LAC-%' then 'landbank' when x.ref_kode like 'BA-MPL-%' then 'masterplan' when x.ref_kode like 'BA-PROJ-%' or x.ref_kode = 'BA-ENG-01' then 'konstruksi' else 'survey' end, 'ba:' || x.kode, x.jenis, concat_ws(', ', x.nomor, x.penerbit), case x.macam when 'luar' then 'Dokumen pihak lain' when 'lapangan' then 'BA Generator di HP' else coalesce('Job ' || (select job_code from assignments where id = x.assignment_id), x.pekerjaan) end, (select full_name from profiles where id = coalesce(x.disahkan_oleh, x.oleh)), x.versi, case x.keadaan when 'berlaku' then 'berlaku' when 'digantikan' then 'lama' else 'tunggu' end, coalesce(x.disahkan_pada, x.at), x.catatan, ba_berkas(x), 'ba_terbit', null::uuid
    from b join ba_terbit x on x.location_id = b.loc and x.keadaan <> 'ditarik' $function$
$b$);
    d := replace(d, $a$n.no_berita_acara, null, 'volume_opname', n.id$a$, $b$n.no_berita_acara, (select ba_berkas(x) from ba_terbit x where x.kode = n.ba_kode), 'volume_opname', n.id$b$);
    d := replace(d, $a$'Section Head', null, 'berlaku', q.at, null, null, 'serah_petak', null$a$, $b$'Section Head', null, 'berlaku', q.at, null, (select array_agg(distinct f.id) from serah_petak z join petak_lahan t on t.id = z.petak_id join ba_terbit x on x.kode = z.ba_kode cross join lateral unnest(ba_berkas(x)) f(id) where t.location_id = b.loc and z.status = 'diterima'), 'serah_petak', null$b$);
    execute d; if position('''ba_terbit''' in d) = 0 or position('ba_berkas(x) from ba_terbit x where x.kode = n.ba_kode' in d) = 0 or position('unnest(ba_berkas(x))' in d) = 0 then raise exception 'katalog_isi berbeda dari yang diperkirakan.'; end if; end if; end $$;
select pg_temp.tambal('katalog_daftar()', array[$a$from katalog_isi(ids) group by 1, 2)$a$, $b$from katalog_isi(ids) where sumber <> 'ba_terbit' group by 1, 2)$b$]);

do $$ declare f text; begin
  foreach f in array array['ba_tempat()', 'ba_berkas(ba_terbit)'] loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  revoke all on function ba_luar(jsonb) from public, anon; grant execute on function ba_luar(jsonb) to authenticated; end $$;
select catat_migrasi(118, '118_v3470.sql', null, 'Berita acara dari pihak lain, saringan dan ringkasan bulanan, serta berita acara di Repository pusat');
notify pgrst, 'reload schema';
commit;
