-- =====================================================================
-- LGIP v2.8.1 — Section Head membatalkan atau menghapus job yang salah
--   batal_job(job, alasan)  : job ditandai dibatalkan; catatannya tetap ada (riwayat, jejak audit, berkas). Bisa dipulihkan.
--   pulih_job(job)          : job yang dibatalkan dikembalikan ke papan.
--   hapus_job(job, alasan)  : job dihapus permanen. Hanya untuk job yang belum punya data kerja
--                             (kiriman data, laporan harian, berkas, hasil olah, produk, berita acara, pemakaian alat).
--                             Job yang sudah punya data kerja hanya bisa dibatalkan.
-- Hanya Section Head. Alasan wajib. Job yang sudah selesai tidak bisa dibatalkan atau dihapus.
-- Aman dijalankan berulang.
-- =====================================================================
alter table assignments add column if not exists batal_alasan text, add column if not exists batal_at timestamptz, add column if not exists batal_oleh uuid references profiles(id) on delete set null, add column if not exists batal_dari text;
comment on column assignments.batal_alasan is 'Alasan job dibatalkan (v2.8.1)';
comment on column assignments.batal_dari is 'Status job sebelum dibatalkan, dipakai saat dipulihkan';

-- data kerja yang membuat job tidak boleh dihapus permanen
create or replace function job_data_kerja(p_job uuid) returns text[] language sql stable security definer set search_path = public as $$
  select array_remove(array[
    case when exists (select 1 from data_handovers where assignment_id = p_job) then 'kiriman data' end,
    case when exists (select 1 from field_reports where assignment_id = p_job) then 'laporan harian' end,
    case when exists (select 1 from survey_files where assignment_id = p_job) then 'berkas' end,
    case when exists (select 1 from processing_reports where assignment_id = p_job) then 'laporan hasil olah' end,
    case when exists (select 1 from deliverables where assignment_id = p_job) then 'produk' end,
    case when exists (select 1 from surfaces where assignment_id = p_job) then 'surface' end,
    case when exists (select 1 from titik_cek where assignment_id = p_job) then 'titik cek' end,
    case when exists (select 1 from ba_terbit where assignment_id = p_job) then 'berita acara' end,
    case when exists (select 1 from equipment_usage where assignment_id = p_job) then 'pemakaian alat' end,
    case when exists (select 1 from field_checkins where assignment_id = p_job) then 'lokasi terkirim' end], null);
$$;

create or replace function batal_job(p_job uuid, p_alasan text) returns void language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; v_alasan text := trim(coalesce(p_alasan, ''));
begin
  if auth.uid() is null or not is_section_head() then raise exception 'Membatalkan job: hanya Section Head.'; end if;
  select * into a from assignments where id = p_job for update;
  if not found then raise exception 'Job tidak ditemukan.'; end if;
  if a.status = 'approved' then raise exception 'Job % sudah selesai, tidak bisa dibatalkan.', a.job_code; end if;
  if a.status = 'cancelled' then raise exception 'Job % sudah dibatalkan.', a.job_code; end if;
  if length(v_alasan) < 5 then raise exception 'Alasan pembatalan wajib diisi (minimal 5 huruf).'; end if;
  update assignments set status = 'cancelled', on_hold = false, hold_reason = null, hold_at = null, hold_by = null,
    batal_alasan = v_alasan, batal_at = now(), batal_oleh = auth.uid(), batal_dari = a.status::text where id = p_job;
  update processing_jobs set status = 'cancelled', finished_at = now(), message = 'Job dibatalkan Section Head' where assignment_id = p_job and status = 'queued';
  -- work order kembali ke "baru" bila tidak ada job lain yang masih berjalan atau selesai
  if a.work_order_id is not null then
    update work_orders w set status = 'baru' where w.id = a.work_order_id and w.status = 'diproses'
      and not exists (select 1 from assignments x where x.work_order_id = w.id and x.id <> p_job and x.status <> 'cancelled');
  end if;
  perform notify_users(array_remove(a.team_member_ids || a.assigned_to, auth.uid()), 'job_batal', 'Job ' || a.job_code || ' dibatalkan', a.title || ' · alasan: ' || v_alasan, p_job);
end $$;

create or replace function pulih_job(p_job uuid) returns void language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; v_status assignment_status;
begin
  if auth.uid() is null or not is_section_head() then raise exception 'Memulihkan job: hanya Section Head.'; end if;
  select * into a from assignments where id = p_job for update;
  if not found then raise exception 'Job tidak ditemukan.'; end if;
  if a.status <> 'cancelled' or a.batal_at is null then raise exception 'Job % tidak sedang dibatalkan Section Head.', a.job_code; end if;
  v_status := case when a.batal_dari in ('planned', 'in_progress', 'returned', 'submitted') then a.batal_dari::assignment_status when a.accepted_at is not null then 'in_progress' else 'planned' end;
  update assignments set status = v_status, batal_alasan = null, batal_at = null, batal_oleh = null, batal_dari = null where id = p_job;
  if a.work_order_id is not null then update work_orders set status = 'diproses' where id = a.work_order_id and status = 'baru'; end if;
  perform notify_users(array_remove(a.team_member_ids || a.assigned_to, auth.uid()), 'job_pulih', 'Job ' || a.job_code || ' dilanjutkan lagi', a.title, p_job);
end $$;

create or replace function hapus_job(p_job uuid, p_alasan text) returns void language plpgsql security definer set search_path = public as $$
declare a assignments%rowtype; v_alasan text := trim(coalesce(p_alasan, '')); v_data text[];
begin
  if auth.uid() is null or not is_section_head() then raise exception 'Menghapus job: hanya Section Head.'; end if;
  select * into a from assignments where id = p_job for update;
  if not found then raise exception 'Job tidak ditemukan.'; end if;
  if a.status = 'approved' then raise exception 'Job % sudah selesai, tidak bisa dihapus.', a.job_code; end if;
  if length(v_alasan) < 5 then raise exception 'Alasan penghapusan wajib diisi (minimal 5 huruf).'; end if;
  v_data := job_data_kerja(p_job);
  if cardinality(v_data) > 0 then raise exception 'Job % sudah punya data kerja (%). Batalkan saja supaya riwayatnya tersimpan.', a.job_code, array_to_string(v_data, ', '); end if;
  -- alasan dan pelaku dicatat pada baris terakhir sebelum dihapus, sehingga ikut tersimpan di jejak audit
  update assignments set batal_alasan = 'DIHAPUS: ' || v_alasan, batal_at = now(), batal_oleh = auth.uid() where id = p_job;
  delete from assignments where id = p_job;
  if a.work_order_id is not null then
    update work_orders w set status = 'baru' where w.id = a.work_order_id and w.status = 'diproses' and not exists (select 1 from assignments x where x.work_order_id = w.id and x.status <> 'cancelled');
  end if;
  perform notify_users(array_remove(a.team_member_ids || a.assigned_to, auth.uid()), 'job_batal', 'Job ' || a.job_code || ' dihapus', a.title || ' · alasan: ' || v_alasan, null);
end $$;

revoke execute on function batal_job(uuid, text), pulih_job(uuid), hapus_job(uuid, text), job_data_kerja(uuid) from public, anon;
grant execute on function batal_job(uuid, text), pulih_job(uuid), hapus_job(uuid, text), job_data_kerja(uuid) to authenticated;
notify pgrst, 'reload schema';
