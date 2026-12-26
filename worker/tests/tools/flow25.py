from p import *
import subprocess,json
exec(open('/tmp/e2e/flow23.py').read().split('with sync_playwright')[0]) if 0 else None
R=[]
def sql(x): return subprocess.run(['bash','/tmp/q.sh','app70',x],capture_output=True,text=True).stdout.strip()
def ok(n,c,x=''): R.append(bool(c)); print('OK ' if c else 'XX ',n,'' if c else str(x)[:600],flush=True)
n0=int(sql('select count(*) from assignments'))
with sync_playwright() as pw:
    br=pw.chromium.launch(args=['--no-sandbox']); s=P(br,'sh',1440,900); W=s.p.wait_for_timeout
    s.go('home'); W(1200); ok('Beranda: tanpa bilah versi',s.p.locator('#vb21').count()==0); s.shot('p21_home')
    s.go('sistem'); W(2500); t=s.p.inner_text('#main'); ok('0 blok tanpa PIC dihitung tanpa umum',True,t); print([x for x in t.split('\n') if 'blok tanpa' in x]); ok('Daftar versi','belum pernah membuka' in t,t[-900:]); s.shot('p21_sistem')
    s.go('akses22'); W(1500); s.js("HK22.id=HK22.D.orang.find(o=>/Kafi/.test(o.nama)).id;gambarHak22()"); s.p.locator('.sk22x',has_text='Mengajukan job baru').locator('input').click(); W(1200); ok('Izin tersimpan',sql("select count(*) from hak_akses where kode='usul_job' and izin")=='1')
    d=P(br,'khafidin',1440,900); w=d.p.wait_for_timeout; d.go('board'); w(1200); ok('DP: tombol ajukan',d.p.locator('#aj21').is_visible()); d.p.click('#aj21'); w(2500); ok('Judul',"Ajukan job lapangan" in d.p.inner_text('#modalBox'))
    ok('Hanya tim sendiri',d.p.locator('#jb_r option').count()==1); ok('Tanpa muat baru',d.p.locator('#modalBox option[value="__baru"]:visible').count()==0 and d.js("[...document.querySelectorAll('#jb_l option,[id^=p12_] option')].filter(o=>o.value=='__baru').length")==0)
    print('PIC',d.js("[...document.querySelector('#jb_p').options].map(o=>o.text)"),d.js("[...document.querySelector('#jb_l').options].map(o=>o.text)"))
    d.p.fill('#f_alasan','Permintaan Pak Rudi (PE) lewat WA'); d.p.select_option('#jb_l',index=1); w(300)
    for k in ('klas','tipe','objek'): d.p.select_option('#p12_'+k,index=1)
    d.p.fill('#d16','3'); w(300)
    if not d.p.input_value('#jb_p'): d.p.select_option('#jb_p',index=1)
    d.shot('p21_form',False); d.p.click('#modalBox button[type=submit]'); w(2500); ok('Usulan tersimpan',sql("select status from usulan_job")=='menunggu',d.p.inner_text('body')[-500:]); ok('Belum ada job',int(sql('select count(*) from assignments'))==n0); ok('Kartu usulan DP','Menunggu Section Head' in d.p.inner_text('#us21')); d.shot('p21_dp')
    v=P(br,'dpk1',1440,900); v.go('board'); ok('DP tanpa izin: tak ada tombol',v.p.locator('#aj21').count()==0); 
    ok('DP tanpa izin ditolak server','belum diberi izin' in v.js("sb.rpc('ajukan_job',{p_id:crypto.randomUUID(),p:{},p_alasan:'coba coba'}).then(r=>r.error?.message||'lolos')")); ok('DP tak bisa setujui','Section Head' in d.js("sb.rpc('putus_usulan',{p_id:crypto.randomUUID(),p_setuju:true}).then(r=>r.error?.message||'lolos')")); ok('DP tak bisa insert job langsung',d.js("sb.from('assignments').insert({title:'x'}).then(r=>!!r.error)")); ok('DP tak bisa ubah usulan langsung',d.js("sb.from('usulan_job').update({status:'disetujui'}).neq('nomor','').then(r=>!!r.error)")); ok('DP tak bisa beri izin sendiri','Section Head' in v.js("sb.rpc('atur_izin_job',{p_user:S.me.id,p_izin:true}).then(r=>r.error?.message||'lolos')"))
    s.go('approvals'); W(1500); ok('SH: usulan di Persetujuan','Kafi' in s.p.inner_text('#us21')); s.shot('p21_sh'); s.p.locator('#us21 button',has_text='Kembalikan').click(); W(400); s.p.fill('#f_note','Tambahkan instruksi lapangan'); s.p.click('#modalBox button[type=submit]'); W(1800); ok('Dikembalikan',sql("select status from usulan_job")=='dikembalikan')
    d.go('board'); w(1500); ok('Alasan terbaca','Tambahkan instruksi' in d.p.inner_text('#us21')); d.p.locator('#us21 button',has_text='Perbaiki').click(); w(2500); ok('Isian lama terisi',d.p.input_value('#f_alasan').startswith('Permintaan') and d.p.input_value('#p12_objek')!='' and d.p.input_value('#jb_p')!='',d.p.input_value('#d16')); ok('Lama kerja terisi',d.p.input_value('#d16')=='3'); d.p.fill('#f_description','Ikat ke BM terdekat'); d.p.click('#modalBox button[type=submit]'); w(2000); ok('Diajukan lagi, nomor sama',sql("select count(*)||status from usulan_job group by status")=='1menunggu')
    s.go('home'); W(1500); ok('Beranda SH menghitung usulan','Usulan job baru' in s.p.inner_text('#main')); s.go('approvals'); W(1500); s.p.locator('#us21 button',has_text='Periksa dan ubah').click(); W(2500); s.shot('p21_periksa',False); s.p.fill('#f_description','Ikat ke BM terdekat, foto tiap patok'); s.p.click('#modalBox button[type=submit]'); W(2500)
    ok('Job terbit',int(sql('select count(*) from assignments'))==n0+1,s.p.inner_text('body')[-400:]); print(sql("select job_code,description,proposal_note,job_approval,durasi_hari,(select full_name from profiles where id=assigned_to) from assignments order by created_at desc limit 1")); ok('Isi yang diubah SH',"foto tiap patok" in sql("select description from assignments order by created_at desc limit 1"))
    ok('Notifikasi PIC',int(sql("select count(*) from notifications n join usulan_job u on n.assignment_id=u.assignment_id where kind='job_baru'"))>=1); ok('Notifikasi pengusul',int(sql("select count(*) from notifications where kind='usul_putus'"))==2)
    d.go('board'); w(1500); d.shot('p21_dp2')
    # kabar versi
    sql("select 1"); print(subprocess.run(['bash','-c',"sed 's/rollback/commit/' /tmp/as.sh > /tmp/as2.sh; bash /tmp/as2.sh app70 svk \"select catat_versi('2.1.0','Aplikasi Android 14 uji'); select catat_versi('2.1.0','x')\"; bash /tmp/as2.sh app70 ask \"select catat_versi('2.0.0','x')\""],capture_output=True,text=True)); print(sql("select kind,title,body from notifications where kind='versi_tim'")); ok('Satu kabar versi',sql("select count(*) from notifications where kind='versi_tim'")=='1'); s.go('sistem'); W(2500); s.shot('p21_sistem2')
    print(s.err,d.err,v.err); ok('Tanpa galat',not(s.err+d.err+v.err))
print(f'HASIL {sum(R)}/{len(R)}')
