# v2.2.0 bagian kedua: hak akses, data lama, menu, layar HP. Jalankan setelah reset.sh
import subprocess, sys, json, os
sys.path.insert(0,'/tmp/e2e')
from p import *; import t as tt; from hp1 import UKUR
R=[]
def sql(x): return subprocess.run(['bash','/tmp/q.sh','app70',x],capture_output=True,text=True).stdout.strip()
subprocess.run(['bash','-c',"sed 's/rollback/commit/' /tmp/as.sh > /tmp/as2.sh"])
def sebagai(u,x): r=subprocess.run(['bash','/tmp/as2.sh','app70',u,x],capture_output=True,text=True); return (r.stdout+r.stderr).replace('COMMIT','').strip()
def ok(n,c,x=''): R.append(bool(c)); print('OK ' if c else 'XX ',n,'' if c else str(x)[-300:],flush=True)
uid=lambda u: sql(f"select id from profiles where email='{u}@uji.id'")
D={k:uid(k) for k in ('svk','ask','dpk1','khafidin','hm','sh')}
hk=lambda u,k,v: sebagai('sh',f"select atur_hak('{D[u]}','{k}',{v})")
# ---- database: siapa boleh mengatur
for u in ('dpk1','svk','ask','hm'): ok(f'{u}: tidak bisa mengatur hak','diatur Section Head' in sebagai(u,f"select atur_hak('{D['svk']}','job',false)")); ok(f'{u}: tabel hak tertutup untuk ditulis','permission denied' in sebagai(u,f"insert into hak_akses(profile_id,kode,izin) values('{D[u]}','usul_job',true)"))
ok('dpk1 hanya membaca hak sendiri',sebagai('dpk1','select count(*) from hak_akses where profile_id<>auth.uid()')=='0'); ok('Hak di luar peran ditolak','tidak berlaku' in hk('svk','publikasi','false'))
job=sql(f"select id from assignments where assigned_to='{D['svk']}' and category='lapangan' and job_approval='approved' and status in ('planned','in_progress') limit 1"); al=sql("select id from equipment where status='available' limit 1")
cat=lambda u,j: sebagai(u,"select catat_aktivitas(jsonb_build_object('id',gen_random_uuid(),'assignment_id','%s','jenis','%s','kegiatan','uji','alat',jsonb_build_array('%s')))"%(job,j,al))
hk('svk','job','false'); ok('PIC: Job Mulai ditolak','dimatikan Section Head' in cat('svk','mulai')); ok('PIC: kegiatan tetap bisa','report_id' in cat('svk','kegiatan'),cat('svk','kegiatan')); ok('PIC diberi tahu',sql(f"select count(*) from notifications where kind='hak_akses' and user_id='{D['svk']}'")=='1'); ok('Tercatat di jejak audit',sql("select count(*) from audit_log where table_name='hak_akses'")=='1')
hk('svk','job','null'); x=cat('svk','mulai'); ok('PIC: Job Mulai kembali bisa, alat tetap tercatat keluar','lapangan' in x and int(sql('select count(*) from equipment_usage where in_at is null'))>=1,x); ok('Kembali ke bawaan: baris khusus hilang',sql('select count(*) from hak_akses')=='0')
hk('svk','kirim_data','false'); ok('PIC: kirim data ditolak','dimatikan' in sebagai('svk',f"insert into data_handovers(id,client_id,assignment_id,from_user,kind,survey_date) values(gen_random_uuid(),gen_random_uuid(),'{job}','{D['svk']}','lapangan',current_date)")); hk('svk','kirim_data','null')
hk('dpk1','terima_data','false'); ho=sql("select id from data_handovers where status='dikirim' limit 1"); ok('DP: terima data ditolak',ho and 'dimatikan' in sebagai('dpk1',f"select handover_receive('{ho}')"),ho); hk('dpk1','terima_data','null')
hk('dpk1','ekspor','false'); ok('DP: ekspor ditolak','dimatikan' in sebagai('dpk1',"select catat_ekspor(jsonb_build_object('id',gen_random_uuid(),'berkas','a.csv','isi','{}'::jsonb,'cara','portal','at',now()))")); hk('dpk1','ekspor','null')
sebagai('sh',"select atur_bawaan_hak('asisten_surveyor','berita_acara',false)"); ok('Bawaan peran berlaku untuk semua asisten',sql(f"select hak_orang('{D['ask']}','berita_acara')")=='f'); sebagai('sh',"select atur_bawaan_hak('asisten_surveyor','berita_acara',true)")
hk('khafidin','usul_job','true'); ok('Izin usul job lewat hak akses',sebagai('khafidin','select boleh_ajukan_job()')=='t'); hk('khafidin','usul_job','null')
# ---- berkas data lama buatan
import math,random; random.seed(3); kd=['PAGAR 1','TANAH','TIANG LISTRIK','SALURAN BAWAH 2','POHON','x','TEPI JLN 1','CTR-9','BM.01']; blk=sql("select l.id||'|'||l.name||'|'||l.lat||'|'||l.lon from ref_location l join location_scope s on s.location_id=l.id join personnel p on p.id=s.personnel_id where p.profile_id='%s' and s.duty='dp' and l.lat is not null limit 1"%D['dpk1'])
if not blk: blk=sql("select id||'|'||name||'|'||lat||'|'||lon from ref_location where lat is not null and region_id=1 and status='baku' and kind<>'umum' limit 1")
print('blok',blk); bid,bnm,la,lo=blk.split('|')
from math import *; exec(open('/tmp/utm.py').read()) if os.path.exists('/tmp/utm.py') else None
import pyproj; E,N=pyproj.Transformer.from_crs(4326,32748,always_xy=True).transform(float(lo),float(la))
open('/tmp/lama.csv','w').write('\n'.join(f"{i+1},{N+ (i//20)*8:.3f},{E+(i%20)*8:.3f},{20+math.sin(i/9)+random.random()*.05:.3f},{'BM.01' if i==0 else kd[i%8]}" for i in range(400))+'\nselesai\n')
open('/tmp/lama.pdf','wb').write(b'%PDF-1.4 uji')
with sync_playwright() as pw:
    br=pw.chromium.launch(args=['--no-sandbox']); s=P(br,'sh',1440,900); W=s.p.wait_for_timeout
    s.go('home'); W(900); ok('Beranda tanpa pengingat aplikasi',s.p.locator('#vb21').count()==0 and 'anggota tim' not in s.p.inner_text('#main')); s.go('sistem'); W(2200); ok('Pengingat aplikasi di Kesehatan sistem','memakai versi' in s.p.inner_text('#main'))
    tab=lambda: s.js("[...document.querySelectorAll('#main .subtab button')].map(b=>b.textContent.trim()).filter(x=>x!='Lainnya')"); T={}
    for k in ('workorders','board','harian','room','approvals','arsip','team','data11'): s.go(k); W(700); T[k]=tab(); print(k,T[k])
    A=sum(T.values(),[]); ok('Tidak ada tab kembar',len(A)==len(set(A)),A); ok('Database diringkas',T['data11']==['Data induk','Kode titik','Titik kontrol','Riwayat','Kesehatan sistem'],T['data11']); ok('Tidak ada tombol Edit data',s.p.locator('.ex11').count()==0); print(s.js("Object.values(DI11).map(x=>x[1])"))
    s.go('team'); W(700); m=s.p.inner_text('#main'); ok('Anggota: tanpa alat, tanpa buat akun','Instrumen tim' not in m and '+ Akun' not in m,m[:400]); s.shot('v28_team'); s.p.locator('button',has_text='Hak akses').nth(1).click(); W(1500); ok('Ke Hak akses orang itu',s.js('S.page')=='akses22'); s.shot('v28_akses')
    s.js(f"HK22.g='surveyor';HK22.id='{D['svk']}';gambarHak22()"); W(300); s.p.locator('.sk22x',has_text='Mengirim data ukur').locator('input').click(); W(1200); ok('Portal: matikan kirim data PIC',sql(f"select izin from hak_akses where profile_id='{D['svk']}' and kode='kirim_data'")=='f'); ok('Tanda diatur khusus','diatur khusus' in s.p.inner_text('#pr22')); s.shot('v28_akses2')
    a=tt.S(br,'svk'); a.p.wait_for_timeout(2500); a.js("show('tasks')"); a.p.wait_for_timeout(1500); ok('HP PIC: tombol Kirim data hilang',a.p.locator("#app button[onclick^='sendFor(']:visible").count()==0); s.p.locator('button',has_text='Kembalikan ke bawaan').click(); W(1200); a.js("muatHak22()"); a.p.wait_for_timeout(2500); a.js("show('tasks')"); a.p.wait_for_timeout(1500); ok('HP PIC: kembali muncul tanpa masuk ulang',a.p.locator("#app button[onclick^='sendFor(']:visible").count()>=1)
    # data lama oleh DP
    d=P(br,'dpk1',1440,900); w=d.p.wait_for_timeout; d.go('lama22'); w(1500); n=d.p.locator('#d22_b option').count(); ok('DP: blok wilayahnya saja',n>=2,n); d.p.set_input_files('#d22_f','/tmp/lama.csv'); w(2500); d.p.select_option('#d22_b',bid); w(3000); m=d.p.inner_text('#lm22'); ok('RAW terbaca','400 titik' in m,m[:600]); ok('Baris rusak dilaporkan','1 baris bukan titik' in m or '401 titik' in m); print([x for x in m.split('\n') if 'kode lama' in x or 'titik sudah' in x]); ok('Kode CTR belum punya padanan','Pilih kode standar' in m); d.shot('v28_lama')
    d.p.locator('.kb22',has_text='CTR').locator('button').click(); w(400); d.p.fill('.pk22 input','kavling'); w(200); d.shot('v28_pilih',False); d.p.locator('.pl22 button').first.click(); w(2500); m=d.p.inner_text('#lm22'); ok('Semua kode terpilih','semuanya sudah dipilih' in m,m[:900]); print(d.js("[LM22.qa.hasil,LM22.qa.skor,JSON.stringify(LM22.qa.ringkas)]"))
    with d.p.expect_download() as dl: d.p.click('text=Unduh CSV sesuai standar')
    c=open(dl.value.path()).read().splitlines(); print(c[:4]); ok('CSV sesuai standar',c[0].endswith('nm=BM.01') and c[1].endswith(',x') and any(l.endswith(',sb2') for l in c) and len(c)==400,c[:9]); ok('Ekspor tercatat',int(sql("select count(*) from ekspor_koordinat"))>=1)
    d.p.click('text=Simpan ke Repository >> nth=-1'); w(300); ok('Isian wajib diminta','Isi' in d.p.inner_text('#d22_g'),d.p.inner_text('#d22_g'))
    d.p.fill('#d22_judul','Topografi lama Blok uji'); [d.p.select_option('#d22_'+k,index=1) for k in ('klas','tipe','objek')]; d.p.fill('#d22_tgl','2019-08-14'); d.p.fill('#d22_pel','Tim survey 2019'); d.p.fill('#d22_sum','Laptop tim'); d.p.set_input_files('#d22_gambar','/tmp/lama.pdf'); d.p.fill('#d22_cat','Arsip proyek lama'); d.p.click('.ut22'); w(5000); m=d.p.inner_text('#lm22'); ok('Tersimpan','masuk Repository' in m,d.js("document.getElementById('d22_g')?.textContent")); d.shot('v28_simpan')
    print(sql("select kode,tahun,berkas,lama,jalur from arsip_job where lama"),sql("select string_agg(nama,', ') from data_lama_berkas")); ok('Kode memakai tanggal ukur','-190814-' in sql('select kode from data_lama')); ok('4 berkas bernama baku',sql('select count(*) from data_lama_berkas')=='4'); ok('Section Head diberi tahu',sql("select count(*) from notifications where kind='data_lama'")=='1'); ok('Padanan kode dipelajari',sql("select kode from kode_lama where asal='CTR'")=='kv',sql("select * from kode_lama")); ok('Tidak membuat job',sql("select count(*) from assignments where work_date='2019-08-14'")=='0')
    d.p.click('text=Buka di Repository'); w(2500); m=d.p.inner_text('#main'); ok('Repository: rincian data lama','Laptop tim' in m and '0.0_' in m,m[:900]); d.shot('v28_repo'); ok('DP: tanpa tombol tarik','Tarik dari' not in m)
    d.go('lama22'); w(1200); d.p.set_input_files('#d22_f','/tmp/lama.csv'); w(1500); ok('Saran memakai padanan sebelumnya',d.js(f"blok22('{bid}').then(()=>LM22.peta['CTR'])")=='kv')
    s.go('arsip'); W(1200); ok('SH: tanda Data lama','Data lama' in s.p.inner_text('#ar9'),s.p.inner_text('#ar9')[:300]); s.p.locator('.js9 button',has_text='Data lama').first.click(); W(1800); s.p.click('text=Tarik dari Repository'); W(400); s.p.fill('#f_a','Berkas ganda'); s.p.click('#modalBox button[type=submit]'); W(1500); ok('Ditarik',sql("select count(*) from arsip_job where lama")=='0' and sql("select count(*) from data_lama where ditarik_at is not null")=='1')
    lain=P(br,'khafidin',1200,800); ok('DP wilayah lain tidak melihat',sebagai('khafidin','select count(*) from data_lama')=='0'); ok('PIC tidak bisa simpan data lama','oleh Data Processing' in sebagai('svk',f"select siap_data_lama('{bid}')"))
    # HP: Section Head dan tools
    g=tt.S(br,'sh'); G=g.p.wait_for_timeout; G(1800); ok('HP SH: lima tab',g.js("TABS.sh.map(t=>t[2]).join()")=='Beranda,Job,Setujui,Tim,Kelola' and g.p.locator('#tabs a').count()==5); ok('HP SH: tanpa pengingat aplikasi',g.p.locator('#vb21').count()==0); ok('HP SH: Buat job',g.p.locator('text=Buat job lapangan').count()==1); g.p.click('#tabs a[data-t=kelola]'); G(1000); g.p.screenshot(path='/tmp/hp/K1.png',full_page=True)
    for v in ('cc','tautan','room','alat','akses22','wilayah','cuti22','sistem22','lama22','titik15','outbox'): g.js(f"show('{v}')"); G(1100); ok(f'HP SH: {v} terbuka',len(g.txt())>15 and 'Memuat' not in g.txt()[:12],g.txt()[:100])
    g.js(f"orang22('{D['svk']}')"); G(1500); g.p.locator('.sk22x',has_text='Memberi instruksi').locator('input').click(); G(900); ok('HP SH: ubah izin',sql(f"select izin from hak_akses where profile_id='{D['svk']}' and kode='instruksi'")=='f'); g.p.screenshot(path='/tmp/hp/K2.png',full_page=True); g.p.go_back(); G(600)
    g.js("show('cuti22')"); G(1000); g.p.select_option('#c22n',D['ask']); g.p.click('#fc22 button'); G(1200); ok('HP SH: catat cuti',sql("select count(*) from leaves")>='1' and 'Vito' in g.txt(),g.txt()[:200]); g.js("show('tim22')"); G(1200); ok('HP SH: tim menandai cuti','Cuti' in g.txt())
    e=tt.S(br,'dpk1'); X=e.p.wait_for_timeout; X(1500); e.js("show('tools')"); X(800); ok('HP DP: tool QA/QC','QA/QC data RAW' in e.txt()); e.js("show('lama22')"); X(2000); e.p.set_input_files('#d22_f','/tmp/lama.csv'); X(2500); e.js(f"blok22('{bid}')"); X(2500); ok('HP DP: QA dan kode',"2. Kode titik" in e.txt(),e.txt()[:300]); e.p.screenshot(path='/tmp/hp/K3.png',full_page=True); e.p.fill('#d22_judul','Dari HP'); [e.p.select_option('#d22_'+k,index=1) for k in ('klas','tipe','objek')]; e.p.fill('#d22_tgl','2020-02-03'); e.p.fill('#d22_cat','arsip lama'); e.p.click('.ut22'); X(5000); ok('HP DP: tersimpan ke Repository',sql("select count(*) from arsip_job where lama")=='1',e.txt()[:400])
    v=tt.S(br,'svk'); v.p.wait_for_timeout(1500); v.js("show('lama22')"); v.p.wait_for_timeout(1500); ok('HP PIC: periksa saja','Simpan data lama' not in v.txt() and '1. Data RAW' in v.txt()); z=tt.S(br,'ask'); z.p.wait_for_timeout(1500); z.js("show('tools')"); z.p.wait_for_timeout(700); ok('HP asisten: tanpa tool ini','QA/QC data RAW' not in z.txt())
    # layar HP Portal: semua halaman, 4 lebar
    buruk=[]
    for u,L in (('sh',(360,412,768)),('dpk1',(390,)),('hm',(390,))):
        for lb in L:
            q=P(br,u,lb,800,mob=True); K=q.js("Object.keys(PAGES).filter(k=>allowed(k)&&(PAR[k]||document.querySelector(`#nav a[data-k=\"${k}\"]`)))")
            for k in K: q.go(k); q.p.wait_for_timeout(350); r=q.js(UKUR); (r['nl'] or r['sw']>1) and buruk.append((u,lb,k,r['lebar'],r['sw'])); r['nk'] and lb!=768 and buruk.append((u,lb,k,'kecil',r['kecil'][:3]))
            R.append(not q.err) or q.err and print('XX galat',u,lb,q.err)
    for b in buruk: print('  layar',b)
    ok('Tidak ada halaman melebar',not [b for b in buruk if b[3]!='kecil'],''); er=[y.err for y in (s,d,lain,a,g,e,v,z)]; ok('Tanpa galat',not [y for y in sum(er,[]) if 'INTERNET' not in y and 'Failed to fetch' not in y],er)
print(f'HASIL {sum(R)}/{len(R)}')
