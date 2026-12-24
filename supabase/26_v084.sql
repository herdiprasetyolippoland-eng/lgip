-- LGIP v0.8.4 — keadaan cadangan berkas dan foto di Kesehatan sistem. Aman dijalankan ulang.
do $$ declare s text := pg_get_functiondef('kesehatan_sistem()'::regprocedure); t text; begin if s like '%cadangan_berkas%' then return; end if;
  t := replace(s, $a$'jadwal', c,$a$, $a$'cadangan_berkas', (select value from app_setting where key = 'cadangan_berkas'), 'jadwal', c,$a$);
  if t = s then raise exception 'Fungsi kesehatan_sistem berbeda dari versi yang diharapkan.'; end if; execute t; end $$;
