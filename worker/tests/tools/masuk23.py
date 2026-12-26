import t as tt
from playwright.sync_api import sync_playwright
with sync_playwright() as pw:
    br=pw.chromium.launch(args=['--no-sandbox']); c=br.new_context(viewport={'width':390,'height':844},device_scale_factor=2,is_mobile=True,has_touch=True,locale='id-ID'); p=c.new_page(); E=[]; p.on('pageerror',lambda e:E.append(str(e)[:200]))
    ok=lambda n,v:print('ok ' if v else 'GAGAL',n)
    p.goto(tt.B); p.wait_for_timeout(1500); p.screenshot(path='/tmp/s23/c_server.png'); ok('langkah server dulu',p.locator('#su23').count()==1 and p.locator('#lf').count()==0)
    asal=p.input_value('#su23')
    p.fill('#su23','https://contoh.com'); p.click('#sf23 [type=submit]'); p.wait_for_timeout(1100); ok('domain lain ditolak','lippoland.id' in p.inner_text('#sr23'))
    p.fill('#su23','https://lgip.lippoland.id'); p.wait_for_timeout(100); ok('kunci diminta',p.is_visible('#sa23')); p.click('#sf23 [type=submit]'); p.wait_for_timeout(1100); ok('kunci wajib','kunci' in p.inner_text('#sr23').lower())
    import base64,json; sr='a.'+base64.b64encode(json.dumps({'role':'service_role'}).encode()).decode().strip('=')+'.b'; p.fill('#sa23',sr); p.click('#sf23 [type=submit]'); p.wait_for_timeout(1100); ok('kunci layanan ditolak','kunci layanan' in p.inner_text('#sr23'))
    p.fill('#sa23','kunci'); p.click('#sf23 [type=submit]'); p.wait_for_timeout(13000); ok('server mati diberi tahu','tidak menjawab' in p.inner_text('#sr23') or 'menjawab' in p.inner_text('#sr23')); print(p.inner_text('#sr23'))
    p.fill('#su23',asal); p.click('#sf23 [type=submit]'); p.wait_for_timeout(1500); ok('ke layar masuk',p.locator('#lf').count()==1); p.wait_for_timeout(4000); p.screenshot(path='/tmp/s23/c_masuk.png'); ok('server terhubung','ok' in p.get_attribute('#ss23','class'))
    p.reload(); p.wait_for_timeout(1200); ok('tidak ditanya lagi',p.locator('#su23').count()==0 and p.locator('#lf').count()==1)
    p.fill('#le','svk@uji.id'); p.fill('#lp','x'); p.click('#lf button[type=submit]'); p.wait_for_timeout(5000); ok('masuk',p.locator('.gm23').count()==1)
    # server lain tersimpan: konfigurasi terganti sebelum aplikasi jalan
    c2=br.new_context(); p2=c2.new_page(); p2.add_init_script("localStorage.setItem('lgip_server',JSON.stringify({url:'https://lgip.lippoland.id',key:'k',nama:'x'}))"); p2.goto(tt.B); p2.wait_for_timeout(1000); ok('alamat terganti',p2.evaluate("CFG.SUPABASE_URL")=='https://lgip.lippoland.id' and p2.locator('text=Kembali ke server bawaan').count()==1)
    c3=br.new_context(); p3=c3.new_page(); p3.add_init_script("localStorage.setItem('lgip_server',JSON.stringify({url:'https://jahat.com',key:'k',nama:'x'}))"); p3.goto(tt.B); p3.wait_for_timeout(1000); ok('alamat asing diabaikan',p3.evaluate("CFG.SUPABASE_URL")==asal)
    print(E)
