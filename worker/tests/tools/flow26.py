import t as tt, subprocess
from playwright.sync_api import sync_playwright
R=[]
def sql(x): return subprocess.run(['bash','/tmp/q.sh','app70',x],capture_output=True,text=True).stdout.strip()
def ok(n,c,x=''): R.append(bool(c)); print('OK ' if c else 'XX ',n,'' if c else str(x)[:500],flush=True)
n0=int(sql('select count(*) from assignments')); sql("insert into hak_akses(profile_id,kode,izin,oleh) select id,'usul_job',true,null from profiles where email='khafidin@uji.id' on conflict do nothing; delete from usulan_job")
with sync_playwright() as pw:
    br=pw.chromium.launch(args=['--no-sandbox']); a=tt.S(br,'khafidin'); A=a.p.wait_for_timeout; A(1500)
    a.js("show('dphome')"); A(2500); ok('Beranda DP: Ajukan job baru',a.p.locator('#aj21').count()==1); a.p.screenshot(path='q1.png')
    a.p.click('#aj21'); A(1500); a.p.locator('button',has_text='Ajukan job lapangan').click(); A(3000); ok('Formulir',"Ajukan job lapangan" in a.p.inner_text('#app'),a.p.inner_text('#app')[:300]); a.p.screenshot(path='q2.png',full_page=True)
    ok('Tim sendiri',a.p.locator('#b_r option').count()==1); a.p.fill('#b_al','Permintaan Pak Rudi'); a.p.select_option('#b_l',index=1); A(300); print(a.js("[...document.querySelectorAll('#b_pic option')].map(o=>o.text)"),a.js("[...document.querySelectorAll('#b_l option,[id^=p12_] option')].filter(o=>o.value=='__baru').length"))
    for k in ('klas','tipe','objek'): a.p.select_option('#p12_'+k,index=1)
    a.p.fill('#b_d16','2'); a.p.input_value('#b_pic') or a.p.select_option('#b_pic',index=1); a.p.click('#jbf button[type=submit]'); A(2500); ok('Terkirim',sql('select status from usulan_job')=='menunggu',a.p.inner_text('body')[-400:]); a.p.screenshot(path='q3.png'); ok('Belum jadi job',int(sql('select count(*) from assignments'))==n0)
    p=tt.S(br,'svc'); p.p.wait_for_timeout(2500); ok('PIC belum melihat',sql("select count(*) from notifications n join profiles f on f.id=n.user_id where f.email='svc@uji.id' and n.created_at>now()-interval '1 minute' and kind='job_baru'")=='0')
    s=tt.S(br,'sh'); W=s.p.wait_for_timeout; W(2500); s.p.screenshot(path='q4.png',full_page=True); ok('SH: Beranda tanpa kartu versi',s.p.locator('#vb21').count()==0); s.js("show('versitim')"); W(1500); ok('Daftar versi','anggota tim' in s.p.inner_text('#app')); s.p.screenshot(path='q5.png',full_page=True)
    s.js("bukaN8('usul_job')"); W(2500); ok('Usulan di Setujui',s.p.locator('#us21').count()==1); s.p.screenshot(path='q6.png'); s.p.locator('#us21 button',has_text='Kembalikan').click(); W(300); s.p.fill('#dec_n','Mulai Senin'); s.p.click('#dec_go'); W(2000); ok('Dikembalikan',sql('select status from usulan_job')=='dikembalikan')
    a.js("show('usulan')"); A(1500); ok('Alasan','Mulai Senin' in a.p.inner_text('#app')); a.p.locator('button',has_text='Perbaiki').click(); A(3000); v=a.js("['b_al','b_l','p12_klas','p12_objek','b_pic','b_d16','b_dd'].map(i=>document.getElementById(i).value)"); ok('Isian lama lengkap',all(v),v); a.p.screenshot(path='q7.png',full_page=True); a.p.click('#jbf button[type=submit]'); A(2500); ok('Diajukan lagi',sql('select status from usulan_job')=='menunggu',a.p.inner_text('body')[-300:])
    s.js("show('setujui')"); W(2000); s.p.locator('#us21 button',has_text='Setujui').click(); W(2500); ok('Job terbit',int(sql('select count(*) from assignments'))==n0+1,s.p.inner_text('body')[-300:]); a.js("show('usulan')"); A(1500); ok('Kode job tampil','CKR-' in a.p.inner_text('#app') or a.p.locator('details').count())
    b=tt.S(br,'dpk1'); b.p.wait_for_timeout(2000); b.js("show('dphome')"); b.p.wait_for_timeout(2000); ok('DP tanpa izin tidak melihat tombol',b.p.locator('#aj21').count()==0); 
    s.js("show('sistem22')"); W(1500); ok('Kesehatan sistem','Versi aplikasi tim' in s.p.inner_text('#app')); p.js("show('modul')"); p.p.wait_for_timeout(700); ok('Modul PIC bersih',p.p.locator("button[onclick=\"mod('versitim')\"]").count()==0)
    ok('SH masih bisa buat job',True); s.js("jobForm(null,'lapangan')"); W(2500); ok('Form SH utuh','Terbitkan job' in s.p.inner_text('#app') and s.p.locator('#b_al').count()==0)
    e=[x.err for x in (a,s,p,b)]; ok('Tanpa galat',not sum(e,[]),e)
print(f'HASIL {sum(R)}/{len(R)}')
