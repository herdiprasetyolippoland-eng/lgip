-- Pembatal skrip 85 (v3.20.0, desain). Hanya membuang tabel, fungsi, dan pemicu desain; data survey tidak disentuh.
-- Berhenti sendiri bila sudah ada versi desain. Ekspor dulu isinya, lalu jalankan dengan: set lgip.buang_desain = 'ya';
begin;
do $$ begin if to_regclass('design_version') is not null and exists (select 1 from design_version) and coalesce(current_setting('lgip.buang_desain', true), '') <> 'ya' then raise exception 'Masih ada % versi desain. Ekspor dulu, lalu jalankan dengan: set lgip.buang_desain = ''ya'';', (select count(*) from design_version); end if; end $$;
do $$ declare t text := pg_get_viewdef('v_review_queue'::regclass); begin if t ~ 'design_version' then t := regexp_replace(rtrim(trim(t), ';'), '\s*UNION ALL\s+SELECT ''design_version''::text.*$', ''); t := regexp_replace(t, '\(NOT \(COALESCE\(f\.metadata, ''\{\}''::jsonb\) \? ''desain''::text\)\) AND ', ''); if t ~ 'desain|design_' then raise exception 'v_review_queue berbeda dari yang diperkirakan'; end if; execute 'create or replace view v_review_queue with (security_invoker=on) as ' || t; end if; end $$;
do $$ declare d text := pg_get_functiondef('decide(text,uuid,text,text)'::regprocedure); begin execute regexp_replace(d, 'elsif p_entity = ''design_version'' then perform desain_putus\(p_id, p_decision, p_note\);\n', ''); d := pg_get_functiondef('cek_satu(text,uuid)'::regprocedure); execute regexp_replace(d, '  elsif p_t = ''design_version'' then.*?(  elsif p_t = ''deliverable'' then)', '\1'); end $$;
do $$ declare t text; begin foreach t in array array['processing_jobs', 'survey_files', 'surfaces', 'surface_comparisons'] loop execute format('drop trigger if exists trg_ab_desain on %I', t); end loop; end $$;
drop trigger if exists trg_zzz_desain on processing_jobs; drop trigger if exists trg_desain_acuan on produk_versi;
drop table if exists eg_acuan, design_comparison, design_parameter, design_file, design_version, engineering_design, ref_design_param, ref_design_element cascade;
drop function if exists design_kunci(), design_pisah(), design_hasil(), design_acuan_lama(), design_antre(uuid, text, uuid[], jsonb), design_beda_param(uuid, uuid), design_banding_buat(uuid, uuid, uuid), design_volume(uuid), design_eg(uuid), eg_acuan_pilih(jsonb), desain_batal(uuid), desain_putus(uuid, text, text), desain_buka(jsonb), desain_ajukan(jsonb), desain_tarik(uuid, text), desain_banding(uuid, uuid), desain_param_atur(jsonb), desain_daftar(), desain_rinci(uuid);
do $$ begin execute regexp_replace(pg_get_functiondef('processing_gate()'::regprocedure), '  if new\.kind = ''civil3d_import'' and coalesce\(new\.params->>''kind''[^\n]*\n', ''); end $$;
delete from ref_param_olah where (jenis, nama) in (('*', 'desain'), ('civil3d_import', 'datum')); delete from skema_migrasi where nomor = 85;
-- divisi Civil Engineering, datum INAGeoid2020 v2, berkas unggahan, dan jejak keputusan tetap disimpan
notify pgrst, 'reload schema';
commit;
