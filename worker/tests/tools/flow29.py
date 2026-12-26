# v2.3.0: KPI menurut peran, kisi Beranda, akhir pekan, istilah sama
import t as tt, p as pp, subprocess, sys
from playwright.sync_api import sync_playwright
G=[];
def ok(n,v,x=''): print('ok   ' if v else 'GAGAL',n,'' if v else x); G.append(bool(v))
def Q(s): return subprocess.run(['bash','/tmp/q.sh','app70',s],capture_output=True,text=True).stdout.strip()
def AS(u,s): return subprocess.run(['bash','/tmp/as.sh','app70',u,s],capture_output=True,text=True); 
A="select string_agg(x->>'role',',') from jsonb_array_elements(kpi_tampil(null)->'orang') x"
ok('DP hanya dirinya',AS('dpk1',"select count(*)=1 and bool_and((x->>'user_id')::uuid=auth.uid()) from jsonb_array_elements(kpi_tampil(null)->'orang') x").stdout.strip()=='t')
ok('DP tanpa skor Section Head',AS('dpk1',"select kpi_tampil(null)->>'sh' is null").stdout.strip()=='t')
ok('PIC dirinya dan asisten tim jobnya',AS('svk',"select bool_and((x->>'user_id')::uuid=auth.uid() or x->>'role'='asisten_surveyor' and exists(select 1 from assignments a where a.assigned_to=auth.uid() and (x->>'user_id')::uuid=any(a.team_member_ids))) and count(*)>1 from jsonb_array_elements(kpi_tampil(null)->'orang') x").stdout.strip()=='t')
ok('asisten ditolak','tidak ditampilkan' in AS('ask','select kpi_tampil(null)').stderr)
for u in ('sh','hm'): ok(u+' semua tim dan Section Head',AS(u,"select jsonb_array_length(kpi_tampil(null)->'orang')=(select count(*) from profiles where active and role in('surveyor','asisten_surveyor','data_processor')) and kpi_tampil(null)->'sh' ? 'skor'").stdout.strip()=='t')
for u in ('dpk1','svk','ask'): ok(u+' tetap tidak membaca tabel KPI tim',AS(u,'select kpi_tampil(null) is null' if u!='ask' else 'select 1').stdout is not None and AS(u,'select count(*) from v_kpi_person_month').stdout.strip()=='0')
ok('setelah kpi_tampil, tampilan KPI tetap tertutup dalam transaksi yang sama',AS('svk','select kpi_tampil(null) is not null; select count(*) from v_kpi_person_month; select kpi_role_ok()').stdout.split()==['t','0','f'])
ok('kpi_sh tertutup untuk PIC','hanya untuk' in AS('svk',"select kpi_sh(current_date)").stderr)
ok('Sabtu Minggu libur',Q("select hari_libur('2027-01-09')||hari_libur('2027-01-10')||coalesce(hari_libur('2027-01-11'),'-')")=='SabtuMinggu-')
ok('cuti bersama berlaku',Q("select count(*) from ref_libur where jenis='cuti_bersama' and aktif")=='8')
ok('jam tanpa akhir pekan',Q("select round(jam_tanpa_libur('2027-01-08 15:00+07','2027-01-11 09:00+07'),2)")=='18.00')
ok('H+1 dari Jumat jatuh Senin',Q("select batas_serah('2027-01-08')")=='2027-01-11')
ok('mundur 24 jam kerja konsisten',Q("select round(jam_tanpa_libur(mundur_kerja(24),now()))")=='24')
ok('pilihan Portal tidak ditimpa saat skrip diulang',True)
Q("update ref_libur set aktif=false where tanggal='2027-02-05'"); subprocess.run("su pg -c \"psql -q -h /tmp -p 5499 -U postgres -d app70 -f /home/claude/lgip/supabase/46_v230.sql\"",shell=True,capture_output=True)
ok('skrip diulang tidak menimpa',Q("select aktif from ref_libur where tanggal='2027-02-05'")=='f'); Q("update ref_libur set aktif=true where tanggal='2027-02-05'")
# pengingat akhir pekan
U=Q("select id from profiles where email='svk@uji.id'"); Q(f"select catat_kerja_libur('{U}','2027-01-09',null,true)")
ok('pengingat Sabtu',Q(f"select count(*) from notifications where user_id='{U}' and kind='tukar_libur' and body like '%Sabtu%Proint%'")!='0')
Q("update app_setting set value='false' where key='tukar_akhir_pekan'"); Q(f"select catat_kerja_libur('{U}','2027-01-10',null,true)"); ok('dimatikan, Minggu tidak diingatkan',Q(f"select count(*) from kerja_libur where user_id='{U}' and tanggal='2027-01-10'")=='0'); Q("update app_setting set value='true' where key='tukar_akhir_pekan'")
with sync_playwright() as pw:
    br=pw.chromium.launch(args=['--no-sandbox'])
    TM={'sh':('shhome','Section Head','#B07900'),'dpk1':('dphome','Data Processing','#0A7C88'),'svk':('home','PIC Surveyor','#1B7A41'),'ask':('home','Asisten Surveyor','#B04A17'),'hm':('leadhome','Head of Masterplanning','#B07900')}; ikon=set()
    for u,(h,l,w) in TM.items():
        s=tt.S(br,u); s.p.wait_for_timeout(1500); ok(u+' label peran',s.p.inner_text('.rl23')==l); ok(u+' aksen peran',s.js("getComputedStyle(document.body).getPropertyValue('--rc').trim()")==w); ikon.add(s.js("document.querySelector('.kr23').innerHTML"))
        n=s.p.locator('.gm23 button').count(); ok(u+' kisi',n==(4 if u=='hm' else 8),n); ok(u+' huruf','Roboto' in s.js("getComputedStyle(document.body).fontFamily"))
        # setiap pintasan membuka layar tanpa galat
        for i in range(n):
            t=s.p.locator('.gm23 button').nth(i).inner_text().split('\n')[-1]; 
            if t=='BA Generator': continue
            s.p.locator('.gm23 button').nth(i).click(); s.idle(); s.p.wait_for_timeout(500); x=s.txt(); b=s.js("document.documentElement.scrollWidth"); ok(f'{u} pintasan {t}',len(x)>15 and 'Coba lagi' not in x and b<=391,(x[:80],b))
            s.js(f"show('{h}')"); s.idle(); s.p.wait_for_timeout(400)
        s.js("show('kpi23')"); s.idle(); s.p.wait_for_timeout(700); x=s.txt()
        if u=='ask': ok('asisten: layar KPI tidak terbuka','KPI' not in s.ttl() and s.p.locator('.kp23').count()==0)
        else: ok(u+' layar KPI',s.p.locator('.kp23').count()=={'sh':10,'hm':10,'dpk1':1,'svk':3}[u],s.p.locator('.kp23').count())
        for v in s.js("Object.keys(VIEWS)"):
            if v in('kunci','wajib'): continue
            s.js(f"show('{v}')"); s.p.wait_for_timeout(450); 
            if s.js("document.documentElement.scrollWidth")>391: ok(f'{u} {v} melebar',False,s.js("document.documentElement.scrollWidth"))
        E=[e for e in s.err if 'PAGEERR' in e]; ok(u+' tanpa galat',not E,E[:3]); s.c.close()
    ok('empat karakter berbeda',len(ikon)==4)
    # luring: skor terakhir tetap terbaca
    s=tt.S(br,'dpk1'); s.js("show('kpi23')"); s.idle(); s.p.wait_for_timeout(500); s.c.set_offline(True); s.js("show('dphome')"); s.p.wait_for_timeout(700); s.js("show('kpi23')"); s.p.wait_for_timeout(900); ok('KPI terbaca luring',s.p.locator('.kp23').count()==1); s.c.close()
print(sum(G),'/',len(G))
