#!/usr/bin/env python3
"""Menyusun docs/API.md dari database LGIP yang berjalan, supaya dokumennya tidak pernah tertinggal.
  LGIP_DB_URL=postgresql://... python3 migrasi/daftar_api.py > docs/API.md"""
import os, re, pathlib, psycopg
c = psycopg.connect(os.environ["LGIP_DB_URL"]); A = pathlib.Path(__file__).resolve().parent.parent
kode = {n: "\n".join(p.read_text(encoding="utf-8", errors="ignore") for p in f if "vendor" not in str(p) and "min." not in p.name) for n, f in {"Portal": [*(A / "web").glob("*.js"), *(A / "web").glob("*.html")], "HP": [*(A / "field" / "www").glob("*.js"), *(A / "field" / "www").glob("*.html")]}.items()}
pakai = lambda n: ", ".join(k for k, t in kode.items() if re.search(rf"['\"`/]{n}['\"`]", t)) or "server"
F = c.execute("""select p.proname, pg_get_function_identity_arguments(p.oid), pg_get_function_result(p.oid), has_function_privilege('anon',p.oid,'execute'), p.provolatile <> 'v', coalesce(obj_description(p.oid,'pg_proc'),'')
  from pg_proc p where pronamespace='public'::regnamespace and prorettype <> 'trigger'::regtype and has_function_privilege('authenticated',p.oid,'execute') and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e') order by 1""").fetchall()
T = c.execute("""select k.relname, k.relkind, (select string_agg(h, ', ') from unnest(array['select','insert','update','delete']) h where has_table_privilege('authenticated',k.oid,h)), coalesce(obj_description(k.oid,'pg_class'),'')
  from pg_class k where relnamespace='public'::regnamespace and relkind in ('r','v') and relname not in ('spatial_ref_sys','geography_columns','geometry_columns') and has_table_privilege('authenticated',k.oid,'select') order by 1""").fetchall()
v = c.execute("select max(nomor) from skema_migrasi").fetchone()[0]; s = lambda t: re.sub(r"\s+", " ", t).replace("|", "\\|").strip()
print(f"""# API LGIP

Disusun otomatis oleh `migrasi/daftar_api.py` dari database dengan skrip sampai {v}. Jangan disunting tangan.

- **Alamat:** `<SUPABASE_URL>/rest/v1`. Tabel: `GET|POST|PATCH|DELETE /<nama>`. Fungsi: `POST /rpc/<nama>` dengan isi JSON.
- **Kepala permintaan:** `apikey` (kunci anon) dan `Authorization: Bearer <token pengguna>`. Token didapat dari `<SUPABASE_URL>/auth/v1/token?grant_type=password`.
- **Hak:** daftar ini hanya menunjukkan apa yang boleh dipanggil. Baris yang terlihat dan perubahan yang diterima tetap ditentukan peran dan wilayah kerja pengguna.
- **Galat:** `P0001` pesan aturan LGIP dalam bahasa Indonesia, `42501` tidak berhak, `22P02` format isian salah, HTTP 401 token tidak sah.
- **Versi:** belum ada nomor versi API. Nama dan masukan fungsi yang sudah dipakai aplikasi tidak diubah; perubahan dibuat sebagai fungsi baru.

## Fungsi ({len(F)})

| Fungsi | Masukan | Hasil | Sifat | Dipakai | Keterangan |
|---|---|---|---|---|---|""")
for n, a, r, anon, baca, k in F: print(f"| `{n}` | {s(a) or '–'} | {s(r)[:90]} | {'baca' if baca else 'ubah'}{', tanpa login' if anon else ''} | {pakai(n)} | {s(k)} |")
print(f"\n## Tabel dan tampilan ({len(T)})\n\n| Nama | Jenis | Hak lewat API | Keterangan |\n|---|---|---|---|")
for n, j, h, k in T: print(f"| `{n}` | {'tabel' if j == 'r' else 'tampilan'} | {h} | {s(k)} |")
