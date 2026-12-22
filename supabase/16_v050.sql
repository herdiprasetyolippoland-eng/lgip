-- =====================================================================
-- LGIP v0.5.0 — KODE TITIK MPD-SVY-STD-01, KODE PROYEK DARI WILAYAH KERJA, WORK ORDER & JOB
--   A. Kamus 122 kode (Lampiran L-1 Manual SOP MPD-SVY-MAN-01 Rev. 07)   B. Pembaca kode [kode][garis] [kontrol] [atribut]
--   C. QA/QC mengikuti standar   D. Kode proyek = blok wilayah kerja (pengganti <TIM>-RUTIN)
--   E. Work Order oleh Head of Masterplanning   F. Job oleh Section Head, target sesuai klasifikasi   G. Notifikasi   H. Hak akses
-- Jalankan setelah 15_v049.sql. Aman dijalankan ulang.
-- =====================================================================
create table if not exists app_setting (key text primary key, value jsonb not null, updated_at timestamptz not null default now());
insert into app_setting (key, value) values ('usulan_job', 'false') on conflict do nothing;
create or replace function setting_on(k text) returns boolean language sql stable security definer set search_path = public as $$ select coalesce((select value = 'true'::jsonb from app_setting where key = k), false) $$;

-- A. Kamus kode --------------------------------------------------------
alter table survey_code_dictionary add column if not exists surface text not null default 'none';
alter table survey_code_dictionary add column if not exists attrs text;
alter table survey_code_dictionary add column if not exists example text;
alter table survey_code_dictionary add column if not exists sort int not null default 999;
alter table survey_code_dictionary add column if not exists standard text;
do $$ begin alter table survey_code_dictionary add constraint dict_surface_ck check (surface in ('none','spot','breakline')); exception when duplicate_object then null; end $$;
do $do$ declare src text := $k$
#Kontrol & referensi
bm|Benchmark (BM) tugu beton permanen|T|-|V-CTRL-BM|nm=ID BM|bm nm=BM-PS-01
bmc|Cek BM awal/akhir hari (uji titik kontrol)|T|-|V-CTRL-CHK|nm=ID BM|bmc nm=BM-PS-01
tbm|Temporary BM (paku/cat pada struktur)|T|-|V-CTRL-TBM|nm=ID|tbm nm=TBM-03
cp|Titik kontrol / poligon sementara|T|-|V-CTRL-CP|nm=ID|cp nm=CP-12
base|Posisi base GNSS RTK|T|-|V-CTRL-BASE|ha=tinggi antena (m)|base ha=1.802
gcp|Ground control point LiDAR (dipakai olah)|T|-|V-CTRL-GCP|nm=ID|gcp nm=GCP-07
chk|Checkpoint independen LiDAR (tidak dipakai olah)|T|-|V-CTRL-CHKP|nm=ID|chk nm=CP-21
tko|Titik take-off / landing drone|T|-|V-CTRL-TKO||tko
rep|Titik ukur ulang (repeat) untuk QA|T|-|V-QA-REP|ref=no. titik asal|rep ref=1045
#Kadastral
pbe|Patok batas eksisting (ditemukan)|T|-|V-CAD-PAT-EX|jns=beton/pipa/kayu; nib=|pbe jns=beton nib=12345
pbn|Patok batas baru dipasang|T|-|V-CAD-PAT-NEW|jns=; nib=|pbn jns=pipa
pbr|Posisi rekonstruksi patok hilang|T|-|V-CAD-PAT-REC|ref=sumber koordinat|pbr ref=SU-221
pbs|Titik batas sengketa (belum disepakati)|T|-|V-CAD-DISP|ket=pihak|pbs ket=sempadan-utara
bt|Batas bidang tanpa patok (pagar/tembok/pematang)|G|-|V-CAD-BDY|jns=|bt1 b jns=tembok
bds|Patok/tugu batas desa|T|-|V-CAD-ADM|nm=desa|bds nm=Legok
pbk|Patok BPN / tugu titik dasar teknik|T|-|V-CAD-TDT|nm=no. TDT|pbk nm=TDT-3601
#Topografi tanah
x|Detail topo / ground (spot tanah asli)|T|S|V-TOPO-SPOT||x
xv|Spot di bawah vegetasi rapat (akurasi rendah)|T|S|V-TOPO-SPOT-VEG||xv
xh|Titik tertinggi (puncak bukit/gundukan)|T|S|V-TOPO-HIGH||xh
xl|Titik terendah (lembah/cekungan)|T|S|V-TOPO-LOW||xl
bl|Breakline umum (perubahan lereng)|G|B|V-TOPO-BRKL||bl1 b
tba|Tebing / talud atas|G|B|V-TOPO-SLP-TOP||tba2
tbb|Tebing / talud bawah (kaki)|G|B|V-TOPO-SLP-TOE||tbb2
tma|Timbunan atas|G|B|V-TOPO-FILL-TOP||tma1
tmb|Timbunan bawah (kaki)|G|B|V-TOPO-FILL-TOE||tmb1
gla|Galian atas|G|B|V-TOPO-CUT-TOP||gla1
glb|Galian bawah (dasar)|G|B|V-TOPO-CUT-BOT||glb1
pmt|Pematang sawah|G|B|V-TOPO-DIKE||pmt3
stp|Stockpile / tumpukan material (batas kaki)|P|B|V-TOPO-STOCK|jns=material|stp1 c jns=tanah
lbg|Lubang / bekas galian (tepi)|P|B|V-TOPO-PIT||lbg1 c
#Jalan & perkerasan
jl|As jalan (centerline)|G|B|V-ROAD-CNTR|lbr=lebar (m); jns=aspal/beton/paving|jl1 b lbr=7 jns=aspal
tj|Tepi perkerasan jalan|G|B|V-ROAD-EDGE|jns=|tj1
bhj|Bahu jalan (tepi luar)|G|B|V-ROAD-SHLD||bhj1
kba|Kerb / kanstin atas|G|B|V-ROAD-CURB-TOP||kba1
kbb|Kerb / kanstin bawah (gutter, flowline)|G|B|V-ROAD-CURB-FL||kbb1
md|Median jalan (tepi)|G|B|V-ROAD-MEDN||md1
tr|Trotoar (tepi luar)|G|B|V-ROAD-WALK||tr1
jt|Jalan tanah / setapak (as)|G|B|V-ROAD-TRAIL|lbr=|jt1 lbr=2
prk|Batas area parkir / perkerasan lain|P|B|V-ROAD-PAVE|jns=|prk1 c
pd|Polisi tidur / speed bump|G|B|V-ROAD-BUMP||pd1
mrk|Marka jalan|G|-|V-ROAD-MARK|jns=|mrk1
rb|Rambu lalu lintas|T|-|V-ROAD-SIGN|jns=|rb jns=stop
jbt|Jembatan (tepi lantai)|G|B|V-ROAD-BRDG||jbt1
jbk|Kepala / abutmen jembatan|T|-|V-ROAD-ABUT||jbk
rel|As rel kereta|G|B|V-ROAD-RAIL||rel1
#Drainase & air
sa|Saluran atas (bibir/tepi atas)|G|B|V-DRN-TOP|lbr=|sa1 b
sb|Saluran bawah (dasar/invert)|G|B|V-DRN-INV||sb1 b
st|Saluran tertutup / U-ditch bertutup (as)|G|-|V-DRN-COVR|lbr=; kd=|st1
grg|Gorong-gorong (ujung, di invert)|T|-|V-DRN-CULV|d=diameter; jns=|grg d=0.80 jns=beton
bx|Box culvert (ujung, di invert)|T|-|V-DRN-BOX|lbr=; tg=tinggi|bx lbr=1.5 tg=1.2
mh|Manhole drainase (tutup)|T|-|V-DRN-MH|inv=; kd=|mh kd=1.65
inl|Inlet / street inlet|T|-|V-DRN-INLT||inl
out|Outfall|T|-|V-DRN-OUTF||out
srp|Sumur resapan|T|-|V-DRN-INFL|d=|srp d=1.0
pa|Pintu air / bangunan bagi|T|-|V-HYD-GATE||pa
sga|Sungai: tebing atas|G|B|V-HYD-RIV-TOP||sga1
sgb|Sungai: dasar / thalweg|G|B|V-HYD-RIV-BED||sgb1
ma|Muka air saat pengukuran|T|-|V-HYD-WL|tgl/jam|ma ket=0930
mab|Bekas / tanda muka air banjir|T|-|V-HYD-FLOOD|sumber=|mab sumber=warga
kla|Kolam / danau: tepi atas|G|B|V-HYD-POND-TOP||kla1
klb|Kolam / danau: dasar|G|B|V-HYD-POND-BED||klb1
tga|Tanggul atas|G|B|V-HYD-LEVEE-TOP||tga1
tgb|Tanggul bawah (kaki)|G|B|V-HYD-LEVEE-TOE||tgb1
rwa|Batas rawa / genangan|P|-|V-HYD-SWMP||rwa1 c
#Bangunan & struktur
bg|Bangunan permanen (sudut)|P|-|V-BLDG|lt=jumlah lantai; fn=fungsi|bg1 c lt=2 fn=rumah
bgs|Bangunan semi / non permanen|P|-|V-BLDG-TEMP|fn=|bgs1 c
bgr|Reruntuhan / pondasi bekas|P|-|V-BLDG-RUIN||bgr1 c
pg|Pagar|G|-|V-STRC-FENC|jns=BRC/bata/kawat|pg1 jns=bata
pw|Perimeter wall (tepi luar)|G|B|V-STRC-PWALL|tg=tinggi|pw1 tg=2.5
dpa|Dinding penahan tanah: atas|G|B|V-STRC-RW-TOP|jns=batu kali/L-shape/secant|dpa1 jns=batukali
dpb|Dinding penahan tanah: bawah (kaki)|G|B|V-STRC-RW-TOE||dpb1
tgg|Tangga|G|B|V-STRC-STAIR||tgg1
gpr|Gapura / gerbang|T|-|V-STRC-GATE||gpr
tug|Tugu / monumen|T|-|V-STRC-MONU||tug
pos|Pos jaga|P|-|V-BLDG-POST||pos1 c
lap|Lapangan olahraga (batas)|P|B|V-SITE-FIELD|jns=|lap1 c
mkm|Makam / kuburan (batas area)|P|-|V-SITE-GRAVE|jml=|mkm1 c
#Utilitas
tl|Tiang listrik (TM/TR)|T|-|V-UTIL-POLE-E|jns=TM/TR; no=|tl jns=TM no=12
tt|Tiang telepon / fiber optik|T|-|V-UTIL-POLE-T||tt
lpj|Lampu jalan / PJU|T|-|V-UTIL-LGHT||lpj
trf|Trafo / gardu distribusi|T|-|V-UTIL-TRAF|kva=|trf kva=200
pnl|Panel listrik|T|-|V-UTIL-PNL||pnl
sut|Tower SUTT / SUTET (as kaki)|T|-|V-UTIL-TWR|no=; kv=|sut no=T45 kv=150
kbu|Jalur kabel udara (as)|G|-|V-UTIL-CBL-OH|kv=|kbu1
kbt|Jalur kabel tanam (as / penanda)|G|-|V-UTIL-CBL-UG|kd=kedalaman|kbt1 kd=0.8
hhf|Handhole fiber optik / telekom|T|-|V-UTIL-HH||hhf
bts|Tower BTS|T|-|V-UTIL-BTS||bts
pda|Pipa air bersih (as / penanda)|G|-|V-UTIL-WTR|d=; kd=|pda1 d=0.15
vla|Valve air|T|-|V-UTIL-WTR-VLV||vla
mta|Meter air|T|-|V-UTIL-WTR-MTR||mta
hdr|Hidran|T|-|V-UTIL-HYDR||hdr
pgs|Pipa gas (as / penanda)|G|-|V-UTIL-GAS|d=|pgs1
vlg|Valve gas|T|-|V-UTIL-GAS-VLV||vlg
msw|Manhole sewer|T|-|V-UTIL-SWR-MH|inv=; kd=|msw kd=2.10
psw|Pipa sewer (as)|G|-|V-UTIL-SWR|d=; inv=|psw1 d=0.25
ipl|IPAL / STP (batas)|P|-|V-UTIL-STP||ipl1 c
cctv|Kamera CCTV|T|-|V-UTIL-CCTV||cctv
#Vegetasi & tutupan lahan
phn|Pohon (batang)|T|-|V-VEG-TREE|d=diameter batang; t=tinggi; jns=|phn d=0.35 t=12 jns=mangga
phb|Pohon besar / dilindungi (d ≥ 0,5 m)|T|-|V-VEG-TREE-L|d=; t=; jns=|phb d=0.80 jns=beringin
rpn|Rumpun bambu / pisang (batas)|P|-|V-VEG-CLMP|jns=|rpn1 c jns=bambu
smk|Batas semak / belukar|P|-|V-VEG-SHRB||smk1 c
kbn|Batas kebun / perkebunan|P|-|V-VEG-ORCH|jns=|kbn1 c jns=sawit
htn|Batas hutan / vegetasi rapat|P|-|V-VEG-FRST||htn1 c
swh|Batas sawah|P|-|V-LC-PADDY||swh1 c
rmp|Batas rumput / taman|P|-|V-LC-LAWN||rmp1 c
lht|Lahan terbuka / tanah kosong (batas)|P|-|V-LC-OPEN||lht1 c
#Konstruksi & validasi
bwi|Bouwplank infrastruktur (as/offset)|T|-|V-CONS-BWP-INF|ref=STA / elemen DED|bwi ref=STA0+250
bwu|Bouwplank unit (as kolom/dinding)|T|-|V-CONS-BWP-UNIT|nm=blok-no unit|bwu nm=C5-12
pl|Peil ±0,00 lantai rencana (cek)|T|-|V-CONS-PEIL|nm=unit|pl nm=C5-12
gsb|Garis sempadan bangunan (titik cek)|T|-|V-CONS-GSB|nm=unit|gsb nm=C5-12
kv|Sudut kavling|T|-|V-CONS-LOT|nm=blok-no|kv nm=C5-12
stk|Titik stake-out umum|T|-|V-CONS-STK|ref=titik desain|stk ref=D-104
fgl|Finish grade level (grading)|T|S|V-CONS-FGL||fgl
sgr|Subgrade / lapis pondasi|T|S|V-CONS-SUBG|lps=lapis|sgr lps=LPA
inv|Invert pipa / saluran (titik cek)|T|-|V-CONS-INV|ref=segmen|inv ref=S12-S13
kdk|Kedalaman kabel / pipa (titik cek)|T|-|V-CONS-DEPTH|kd=|kdk kd=0.85
twl|Top wall / bekisting sebelum cor (cek)|T|-|V-CONS-TOPW|ref=segmen dinding|twl ref=PW-07
#QA & khusus
ft|Titik foto dokumentasi|T|-|V-QA-PHOTO|no=no. foto|ft no=IMG_0231
obs|Lokasi obstruksi sinyal (tidak dapat FIX)|T|-|V-QA-OBST|ket=|obs ket=tajuk rapat
xx|Titik salah / dibatalkan (diabaikan saat olah)|T|-|V-QA-VOID|ket=alasan|xx ket=pole miring
nt|Catatan lapangan pada posisi|T|-|V-QA-NOTE|ket=|nt ket=akses ditutup
$k$; r text; c text[]; kat text; n int := 0; begin
  foreach r in array string_to_array(src, E'\n') loop
    if left(r, 1) = '#' then kat := substr(r, 2); continue; end if; if r = '' then continue; end if;
    c := string_to_array(r, '|'); n := n + 1;
    insert into survey_code_dictionary (code, description, feature_class, geom_type, cad_layer, surface, attrs, example, sort, standard, active)
    values (c[1], c[2], kat, case c[3] when 'T' then 'point' when 'G' then 'line' else 'polygon' end, c[5], case c[4] when 'S' then 'spot' when 'B' then 'breakline' else 'none' end, nullif(c[6], ''), c[7], n, 'MPD-SVY-STD-01', true)
    on conflict (code) do nothing;
  end loop; end $do$;

-- kode lapangan lama → kode standar ("BASE A" = lapis pondasi; "base" saja = posisi base GNSS)
alter table survey_code_alias drop constraint if exists survey_code_alias_code_fkey;
alter table survey_code_alias add column if not exists attrs jsonb not null default '{}';
do $$ begin if exists (select 1 from survey_code_dictionary where code = 'BGN') then
  delete from survey_code_alias; delete from survey_code_dictionary where code = upper(code) and standard is null;
  insert into survey_code_alias (alias, code, attrs) values ('SWG','msw','{}'), ('PHB','pnl','{"ket":"panel hubung"}'), ('PJU','lpj','{}'), ('BASE A','sgr','{"lps":"LPA"}'), ('GATE','gpr','{}'), ('GERBANG','gpr','{}'),
    ('JLN','tj','{}'), ('AS','jl','{}'), ('JALAN','jl','{}'), ('BGN','bg','{}'), ('BANGUNAN','bg','{}'), ('POHON','phn','{}'), ('PGR','pg','{}'), ('PAGAR','pg','{}'), ('PTK','pbe','{}'), ('PATOK','pbe','{}'), ('PT','x','{}'), ('SPOT','x','{}'); end if; end $$;
alter table survey_code_alias add constraint survey_code_alias_code_fkey foreign key (code) references survey_code_dictionary(code) on update cascade on delete cascade;

-- B. Pembaca kode: "sa1 b lbr=0.6" → sa, garis 1, kontrol b, {lbr:0.6}; prefix ab- = as-built --------
create or replace function parse_point_code(p_text text) returns table (code text, line_no int, ctrl text, attrs jsonb, known boolean) language plpgsql stable security definer set search_path = public as $$
declare t text := lower(regexp_replace(trim(coalesce(p_text, '')), '\s+', ' ', 'g')); w text[]; tok text; ab text := ''; m text[]; i int; al survey_code_alias%rowtype; k text;
begin
  code := null; line_no := null; ctrl := null; attrs := '{}'; known := false; if t = '' then return next; return; end if;
  select * into al from survey_code_alias a where a.alias = upper(t); w := string_to_array(t, ' '); tok := w[1];
  if al.alias is not null then code := al.code; attrs := al.attrs; known := true; return next; return; end if;
  if tok like 'ab-%' and length(tok) > 3 then ab := 'ab-'; tok := substr(tok, 4); end if;
  if exists (select 1 from survey_code_dictionary d where d.code = tok and d.active) then code := tok; known := true;
  else m := regexp_match(tok, '^([a-z]+)(\d{1,4})$');
    if m is not null and exists (select 1 from survey_code_dictionary d where d.code = m[1] and d.active) then code := m[1]; line_no := m[2]::int; known := true; end if;
    if not known then select * into al from survey_code_alias a where a.alias = upper(coalesce(m[1], tok)); if al.alias is not null then code := al.code; attrs := al.attrs; line_no := m[2]::int; known := true; end if; end if;
  end if;
  code := ab || coalesce(code, tok);
  for i in 2..coalesce(array_length(w, 1), 1) loop
    if w[i] in ('b','e','c','a','ae','n') then ctrl := concat_ws(' ', ctrl, w[i]);
    elsif w[i] ~ '^[a-z]+=' then k := split_part(w[i], '=', 1); attrs := attrs || jsonb_build_object(k, substr((regexp_split_to_array(trim(p_text), '\s+'))[i], length(k) + 2));
    elsif k is not null then attrs := attrs || jsonb_build_object(k, (attrs->>k) || ' ' || w[i]); end if;
  end loop;
  return next;
end $$;
create or replace function code_base(p text) returns text language sql immutable as $$ select regexp_replace(lower(trim(p)), '^ab-', '') $$;
alter table survey_points add column if not exists line_no int;
alter table survey_points add column if not exists ctrl text;
alter table survey_points add column if not exists attrs jsonb;
create or replace function survey_points_code() returns trigger language plpgsql security definer set search_path = public as $$
declare c record; d record;
begin
  if coalesce(new.code, '') = '' and coalesce(new.description, '') = '' then return new; end if;
  if new.source_point_id is not null and exists (select 1 from survey_code_dictionary x where x.code = code_base(new.code)) then new.code := lower(trim(new.code)); return new; end if;
  select * into d from parse_point_code(new.description); select * into c from parse_point_code(new.code);
  -- deskripsi lengkap lebih rinci daripada kolom kode, kecuali kode baku lain sudah dipilih (mis. dari QField)
  if d.known and (not c.known or d.code = c.code or regexp_replace(upper(split_part(trim(new.description), ' ', 1)), '\d+$', '') = upper(trim(new.code))) then c := d; end if;
  new.code := coalesce(c.code, lower(trim(new.code))); new.line_no := c.line_no; new.ctrl := c.ctrl; new.attrs := nullif(c.attrs, '{}'::jsonb);
  return new;
end $$;
drop trigger if exists trg_points_code on survey_points;
create trigger trg_points_code before insert on survey_points for each row execute function survey_points_code();

-- C. Versi hasil olah & QA/QC ------------------------------------------
do $$ declare s text; begin
  s := pg_get_functiondef('create_processed_version(uuid,jsonb)'::regprocedure);
  if s not like '%line_no%' then
    s := replace(s, 'case when v_up then upper(trim(p.code)) else trim(p.code) end', 'lower(trim(p.code))'); s := replace(s, 'v_map->>(lower(trim(p.code)))', 'v_map->>upper(trim(p.code))');
    s := replace(s, 'source_point_id, run_id)', 'source_point_id, run_id, line_no, ctrl, attrs)'); s := replace(s, 's.code2, s.description, s.id, v_run', 's.code2, s.description, s.id, v_run, s.line_no, s.ctrl, s.attrs');
    execute s; end if;
  s := pg_get_functiondef('run_qaqc(uuid)'::regprocedure);
  if s not like '%code_base%' then
    s := replace(s, 'elevation, code, description, geom,', 'elevation, code, description, geom, line_no, ctrl, attrs,'); s := replace(s, 'from survey_points where file_id = f.id;' || E'\n  create index', 'from survey_points where file_id = f.id and coalesce(code, '''') not in (''xx'',''ab-xx'');' || E'\n  create index');
    s := replace(s, 'd.code = upper(trim(q.code)) and d.active', 'd.code = code_base(q.code) and d.active');
    s := replace(s, 'format(''Titik %s kode "%s" tidak ada di kamus'', q.point_no, coalesce(q.code,''''))', 'format(''Titik %s kode "%s" tidak ada di standar MPD-SVY-STD-01'', q.point_no, coalesce(q.description, q.code, ''''))');
    s := replace(s, 'upper(trim(code)) in (''BM'',''CP'')', 'code_base(code) in (''bm'',''bmc'',''tbm'',''cp'',''gcp'')');
    s := replace(s, '    elsif r.code = ''Q11_BM_MISSING'' then', '    elsif r.code = ''Q14_LINE_CONTROL'' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, min(q.id), r.code, r.severity, format(''%s%s: %s titik, %s'', q.code, coalesce(q.line_no::text, ''''), count(*),
               case when not bool_or(coalesce(q.ctrl, '''') ~ ''\mb\M'' or coalesce(q.ctrl, '''') ~ ''\mc\M'') then ''tanpa kontrol b (mulai)'' else ''tidak diakhiri e atau c'' end), r.recommendation
      from _q q join survey_code_dictionary d on d.code = code_base(q.code) and d.geom_type <> ''point''
      group by q.code, q.line_no having count(*) > 1 and (not bool_or(coalesce(q.ctrl, '''') ~ ''\m(b|c)\M'') or not bool_or(coalesce(q.ctrl, '''') ~ ''\m(e|c)\M''));

    elsif r.code = ''Q15_ATTR_MISSING'' then
      insert into qaqc_issues (run_id, point_id, rule_code, severity, message, recommendation)
      select v_run, q.id, r.code, r.severity, format(''Titik %s kode %s tanpa nm='', q.point_no, q.code), r.recommendation
      from _q q join survey_code_dictionary d on d.code = code_base(q.code) and d.attrs like ''nm=%'' where not coalesce(q.attrs, ''{}'') ? ''nm'';

    elsif r.code = ''Q11_BM_MISSING'' then');
    execute s; end if; end $$;
insert into qaqc_rules (code, name, severity, weight, params, recommendation, active) values
  ('Q14_LINE_CONTROL','Garis/poligon tanpa kontrol mulai atau akhir','info',0.3,'{}','Tambahkan b (mulai) dan e (akhir), atau c (tutup), agar garis dapat disambung dan menjadi breakline.',true),
  ('Q15_ATTR_MISSING','Atribut nama (nm=) kosong','info',0.2,'{}','Isi nm= untuk BM, titik kontrol, dan titik unit/kavling.',true) on conflict (code) do nothing;
update qaqc_rules set recommendation = 'Kode di luar MPD-SVY-STD-01 ditolak. Perbaiki kode, atau ajukan kode baru untuk disetujui Section Head.' where code = 'Q06_UNKNOWN_CODE';

-- D. Kode proyek = blok wilayah kerja -----------------------------------
alter table ref_location add column if not exists utm_epsg int;
alter table ref_location drop constraint if exists ref_location_kind_ck;
alter table ref_location add constraint ref_location_kind_ck check (kind in ('proyek','landbank','macroinfra','tmd','komersial','umum'));
update ref_location l set utm_epsg = v.e from (values ('LABERSA',32647),('TNS',32749),('HVMANADO',32651),('BOTANICA',32651),('TMINAHSA',32651),('TERNATE',32652),('SENTANI',32754),('SIDOARJO',32749)) v(c, e) where l.code = v.c and l.utm_epsg is null;
update ref_location set name = 'XYZ Trail & Charm' where code = 'XYZCT';
update ref_location set region_id = (select id from regions where code = 'CKR') where code in ('SDHILLS','HWBPWK') and status = 'baku';
create or replace function crs_label(e int) returns text language sql immutable as $$ select 'SRGI2013 / UTM ' || case when e > 32700 then (e - 32700) || 'S' else (e - 32600) || 'N' end $$;
-- proyek <TIM>-RUTIN menjadi wadah pekerjaan yang tidak terikat satu blok; riwayat & berkasnya tetap
update projects p set code = replace(p.code, '-RUTIN', '-LINTAS'), name = 'Lintas blok — ' || r.name from regions r where r.id = p.region_id and p.code like '%-RUTIN';
insert into ref_location (region_id, code, name, kind, sort, status, project_id, created_by) select r.id, 'LINTAS', 'Lintas blok ' || r.code, 'umum', 9000, 'baku', p.id, null
  from regions r join projects p on p.code = r.code || '-LINTAS' on conflict do nothing;
do $$ declare s text := pg_get_viewdef('v_cc_overview'::regclass); begin if s like '%RUTIN%' then execute 'create or replace view v_cc_overview with (security_invoker = true) as ' || replace(s, '-RUTIN', '-LINTAS'); end if; end $$;

create or replace function location_project(p_loc uuid) returns uuid language plpgsql security definer set search_path = public as $$
declare l ref_location%rowtype; t text; e int; v uuid; begin
  select * into l from ref_location where id = p_loc for update; if l.project_id is not null then return l.project_id; end if;
  if l.status <> 'baku' then return (select p.id from projects p join regions r on r.id = p.region_id where r.id = l.region_id and p.code = r.code || '-LINTAS'); end if;
  select code, utm_epsg into t, e from regions where id = l.region_id; e := coalesce(l.utm_epsg, e, 32748);
  insert into projects (code, name, region_id, status, utm_epsg, crs_horizontal, start_date, created_by) values (t || '-' || l.code, l.name, l.region_id, 'active', e, crs_label(e), wib_today(), null)
  on conflict (code) do update set name = excluded.name returning id into v;
  update ref_location set project_id = v where id = p_loc; return v; end $$;
create or replace function location_sync() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if new.project_id is not null and new.kind <> 'umum' and (new.name, new.region_id, coalesce(new.utm_epsg, 0)) is distinct from (old.name, old.region_id, coalesce(old.utm_epsg, 0)) then
    update projects set name = new.name, region_id = new.region_id, utm_epsg = coalesce(new.utm_epsg, utm_epsg), crs_horizontal = crs_label(coalesce(new.utm_epsg, utm_epsg)) where id = new.project_id; end if;
  if new.status = 'baku' and old.status = 'usulan' then update assignments set location_id = location_id where location_id = new.id; end if;
  return new; end $$;
drop trigger if exists trg_location_sync on ref_location; create trigger trg_location_sync after update on ref_location for each row execute function location_sync();

create or replace function job_project() returns trigger language plpgsql security definer set search_path = public as $$
declare v_reg smallint := coalesce((select region_id from projects where id = new.project_id), (select region_id from work_orders where id = new.work_order_id), (select region_id from profiles where id = new.assigned_to), 1::smallint);
begin
  if new.location_id is null and nullif(trim(new.location_text), '') is not null then new.location_id := location_get(v_reg, new.location_text); end if;
  if new.location_id is not null then
    if tg_op = 'UPDATE' or new.project_id is null or exists (select 1 from projects where id = new.project_id and code like '%-LINTAS') then new.project_id := location_project(new.location_id); end if;
  elsif new.project_id is null then new.project_id := (select p.id from projects p join regions r on r.id = p.region_id where r.id = v_reg and p.code = r.code || '-LINTAS'); end if;
  return new; end $$;
drop trigger if exists trg_a_job_project on assignments; create trigger trg_a_job_project before insert or update of location_id, location_text on assignments for each row execute function job_project();
-- job pindah blok → kiriman, berkas, titik & laporannya ikut
do $$ declare s text := pg_get_functiondef('protect_raw()'::regprocedure); begin if s not like '%pindah_proyek%' then
  execute replace(s, 'if (tg_op = ''UPDATE'' and old.stage = ''raw'') then', 'if (tg_op = ''UPDATE'' and old.stage = ''raw'' and current_setting(''lgip.pindah_proyek'', true) is distinct from ''on'') then'); end if; end $$;
create or replace function job_move_project() returns trigger language plpgsql security definer set search_path = public as $$ begin
  if new.project_id is distinct from old.project_id then
    perform set_config('lgip.pindah_proyek', 'on', true);
    update data_handovers set project_id = new.project_id where assignment_id = new.id; update survey_files set project_id = new.project_id where assignment_id = new.id;
    update survey_points set project_id = new.project_id, easting = easting where file_id in (select id from survey_files where assignment_id = new.id);
    update qaqc_runs set project_id = new.project_id where file_id in (select id from survey_files where assignment_id = new.id); update processing_reports set project_id = new.project_id where assignment_id = new.id; update qfield_packages set project_id = new.project_id where assignment_id = new.id;
    update processing_jobs set project_id = new.project_id where params->>'assignment_id' = new.id::text and status <> 'running';
    perform set_config('lgip.pindah_proyek', 'off', true); end if;
  return new; end $$;
drop trigger if exists trg_job_move_project on assignments; create trigger trg_job_move_project after update of location_id, location_text on assignments for each row execute function job_move_project();
update assignments a set location_id = (select id from ref_location where code = 'CRESTWD' and status = 'baku') where a.job_code = 'KWC-STK-2612-008' and a.location_id is null;
update assignments a set location_id = a.location_id from projects p where p.id = a.project_id and p.code like '%-LINTAS' and a.location_id is not null;

-- E. Work Order ---------------------------------------------------------
create table if not exists ref_division (name text primary key, sort int not null default 99, active boolean not null default true);
insert into ref_division (name, sort) values ('Masterplanning',1),('LAC',2),('TMD',3),('Legal',4),('PSAS',5),('Product Architect',6),('Project Construction',7),('Customer Service',8),('Sales & Marketing',9) on conflict do nothing;
alter table work_orders add column if not exists location_id uuid references ref_location(id) on delete set null;
create or replace function wo_can_create() returns boolean language sql stable security definer set search_path = public as $$   -- selama belum ada akun Head aktif, Section Head mencatat atas nama Head
  select has_role('head_geodetic') or (is_section_head() and not exists (select 1 from profiles where role = 'head_geodetic' and active)) $$;
create or replace function wo_location() returns trigger language plpgsql security definer set search_path = public as $$ declare l ref_location%rowtype; begin
  if new.location_id is not null then select * into l from ref_location where id = new.location_id; new.region_id := l.region_id; new.location_text := l.name; new.project_id := location_project(l.id); end if;
  if tg_op = 'INSERT' then new.source := 'masterplanning'; end if;
  if nullif(trim(new.requesting_division), '') is not null then insert into ref_division (name) values (trim(new.requesting_division)) on conflict do nothing; end if;
  return new; end $$;
drop trigger if exists trg_a_wo_location on work_orders; create trigger trg_a_wo_location before insert or update of location_id on work_orders for each row execute function wo_location();
create or replace function location_new(p_region smallint, p_name text) returns uuid language plpgsql security definer set search_path = public as $$ begin
  if not is_manager() then raise exception 'Blok baru ditambahkan oleh Head of Masterplanning atau Section Head.'; end if;
  if length(trim(coalesce(p_name, ''))) < 3 then raise exception 'Nama proyek / blok wajib diisi.'; end if; return location_get(p_region, p_name); end $$;

-- F. Job ----------------------------------------------------------------
alter table ref_job_type add column if not exists target_unit text;
do $$ begin if not exists (select 1 from ref_job_type where target_unit is not null) then
  update ref_job_type set target_unit = 'ha' where key in ('topografi','drone','volume'); update ref_job_type set target_unit = 'titik' where category = 'lapangan' and target_unit is null and key <> 'lainnya'; end if; end $$;
do $$ declare s text := pg_get_functiondef('propose_job(uuid,uuid,text,text,text,date,date,uuid[],integer,uuid,text,text,text)'::regprocedure); begin if s not like '%usulan_job%' then
  execute replace(s, 'if exists (select 1 from assignments where id = p_id) then return p_id; end if;', 'if exists (select 1 from assignments where id = p_id) then return p_id; end if;
  if not setting_on(''usulan_job'') then raise exception ''Job diterbitkan oleh Section Head. Hubungi Section Head untuk pekerjaan baru.''; end if;'); end if; end $$;

-- G. Notifikasi ---------------------------------------------------------
create table if not exists notifications (id uuid primary key default gen_random_uuid(), user_id uuid not null references profiles(id) on delete cascade, kind text not null, title text not null, body text,
  assignment_id uuid references assignments(id) on delete cascade, created_at timestamptz not null default now(), read_at timestamptz);
create index if not exists notifications_user_idx on notifications (user_id, created_at desc);
create or replace function notify_users(p_users uuid[], p_kind text, p_title text, p_body text, p_as uuid) returns void language sql security definer set search_path = public as $$
  insert into notifications (user_id, kind, title, body, assignment_id) select distinct p.id, p_kind, p_title, p_body, p_as from profiles p where p.id = any(p_users) and p.active and p.id is distinct from auth.uid() $$;
create or replace function job_notify() returns trigger language plpgsql security definer set search_path = public as $$
declare v_new uuid[]; v_team uuid[] := new.team_member_ids || new.assigned_to; b text := new.title || ' · tenggat ' || to_char(new.due_date, 'DD-MM-YYYY'); begin
  if tg_op = 'INSERT' then if new.job_approval = 'approved' then perform notify_users(v_team, 'job_baru', 'Job baru ' || new.job_code, b, new.id); end if; return new; end if;
  v_new := array(select unnest(v_team) except select unnest(old.team_member_ids || old.assigned_to));
  if cardinality(v_new) > 0 and new.status in ('planned','in_progress','returned') then perform notify_users(v_new, 'job_baru', 'Anda ditugaskan ' || new.job_code, b, new.id); end if;
  if new.status = 'returned' and old.status <> 'returned' then perform notify_users(v_team, 'job_kembali', 'Job dikembalikan ' || new.job_code, new.title, new.id);
  elsif new.status = 'approved' and old.status <> 'approved' then perform notify_users(v_team, 'job_selesai', 'Job disetujui selesai ' || new.job_code, new.title, new.id);
  elsif new.status = 'cancelled' and old.status <> 'cancelled' then perform notify_users(v_team, 'job_batal', 'Job dibatalkan ' || new.job_code, new.title, new.id); end if;
  if new.due_date is distinct from old.due_date and new.status in ('planned','in_progress','returned') then perform notify_users(v_team, 'job_tenggat', 'Tenggat berubah ' || new.job_code, b, new.id); end if;
  return new; end $$;
drop trigger if exists trg_job_notify on assignments; create trigger trg_job_notify after insert or update of assigned_to, team_member_ids, status, due_date on assignments for each row execute function job_notify();
create or replace function handover_notify() returns trigger language plpgsql security definer set search_path = public as $$ declare a assignments%rowtype; begin select * into a from assignments where id = new.assignment_id;
  if tg_op = 'INSERT' then perform notify_users(array[new.to_user], 'data_masuk', 'Data masuk ' || a.job_code, a.title, a.id);
  elsif new.status = 'dikembalikan' and old.status <> 'dikembalikan' then perform notify_users(array[new.from_user, a.assigned_to], 'data_kembali', 'Data dikembalikan ' || a.job_code, new.returned_note, a.id); end if; return new; end $$;
drop trigger if exists trg_handover_notify on data_handovers; create trigger trg_handover_notify after insert or update of status on data_handovers for each row execute function handover_notify();
create or replace function wo_notify() returns trigger language plpgsql security definer set search_path = public as $$ begin
  perform notify_users(array(select id from profiles where role in ('team_leader','admin') and active), 'wo_baru', 'Work Order baru ' || new.code, new.title || coalesce(' · ' || new.requesting_division, ''), null); return new; end $$;
drop trigger if exists trg_wo_notify on work_orders; create trigger trg_wo_notify after insert on work_orders for each row execute function wo_notify();

-- H. Hak akses ----------------------------------------------------------
do $$ declare t text; f text; begin
  foreach t in array array['app_setting','ref_division','notifications'] loop
    execute format('alter table %I enable row level security', t); execute format('revoke all on %I from anon, authenticated', t); execute format('grant select on %I to authenticated', t); execute format('drop policy if exists %I on %I', t || '_read', t); execute format('drop policy if exists %I on %I', t || '_write', t); end loop;
  grant insert, update on app_setting, ref_division to authenticated; grant update (read_at) on notifications to authenticated;
  create policy app_setting_read on app_setting for select to authenticated using (my_role() is not null); create policy app_setting_write on app_setting for all to authenticated using (is_section_head()) with check (is_section_head());
  create policy ref_division_read on ref_division for select to authenticated using (my_role() is not null); create policy ref_division_write on ref_division for all to authenticated using (is_manager()) with check (is_manager());
  create policy notifications_read on notifications for select to authenticated using (user_id = auth.uid()); create policy notifications_write on notifications for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
  drop policy if exists wo_write on work_orders; drop policy if exists wo_insert on work_orders; drop policy if exists wo_update on work_orders;
  create policy wo_insert on work_orders for insert to authenticated with check (wo_can_create()); create policy wo_update on work_orders for update to authenticated using (is_manager()) with check (is_manager());
  drop policy if exists assignments_insert on assignments; create policy assignments_insert on assignments for insert to authenticated with check (is_section_head());
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then begin alter publication supabase_realtime add table notifications; exception when duplicate_object then null; end; end if;
  foreach f in array array['survey_points_code()','location_project(uuid)','location_sync()','job_project()','job_move_project()','wo_location()','notify_users(uuid[],text,text,text,uuid)','job_notify()','handover_notify()','wo_notify()'] loop execute 'revoke execute on function ' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['setting_on(text)','parse_point_code(text)','code_base(text)','crs_label(int)','wo_can_create()','location_new(smallint,text)'] loop execute 'revoke execute on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop;
end $$;
