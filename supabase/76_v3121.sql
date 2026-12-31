-- LGIP v3.12.1 — pemicu langsung worker dengan izin paling sempit. Aman dijalankan ulang; tidak menyentuh data.
-- Kuncinya fine-grained token GitHub untuk satu repo dengan izin "Actions: Read and write" saja: bisa menyalakan worker,
-- tidak bisa mengubah isi repo. Disimpan di Supabase › Integrations › Vault dengan nama lgip_github_token, tidak lewat SQL.
-- Tanpa kunci itu worker tetap jalan terjadwal; GitHub sering menunda jadwalnya sampai satu jam.
begin;
create or replace function dispatch_job() returns trigger language plpgsql security definer set search_path = public, lgip_private as $$
declare v_repo text; v_tok text; begin
  if new.status <> 'queued' or to_regnamespace('net') is null then return new; end if;
  if tg_op = 'UPDATE' and old.status = 'queued' then return new; end if;
  if to_regclass('vault.decrypted_secrets') is not null then execute 'select decrypted_secret from vault.decrypted_secrets where name = $1 limit 1' into v_tok using 'lgip_github_token'; end if;
  if v_tok is null then select value into v_tok from lgip_private.settings where key = 'github_token'; end if; if v_tok is null then return new; end if;
  select value into v_repo from lgip_private.settings where key = 'github_repo'; v_repo := coalesce(v_repo, 'herdiprasetyolippoland-eng/lgip');
  perform net.http_post(url := 'https://api.github.com/repos/' || v_repo || '/actions/workflows/worker.yml/dispatches', body := jsonb_build_object('ref', 'main'),
    headers := jsonb_build_object('Authorization', 'Bearer ' || trim(v_tok), 'Accept', 'application/vnd.github+json', 'User-Agent', 'lgip-supabase', 'Content-Type', 'application/json'));
  return new;
exception when others then raise warning 'Pemicu worker gagal: %', sqlerrm; return new; end $$;
-- job yang diulang (retry) juga langsung dipicu, bukan hanya job baru
drop trigger if exists trg_dispatch_job on processing_jobs; create trigger trg_dispatch_job after insert or update of status on processing_jobs for each row execute function dispatch_job();
revoke all on function dispatch_job() from public, anon, authenticated;
select catat_migrasi(76, '76_v3121.sql', null, 'Pemicu langsung worker dengan izin Actions saja; kunci di Vault');
commit;
