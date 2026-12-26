# ukur setiap halaman Portal pada lebar HP: melebar, teks kecil, tombol kecil
import sys
from p import *
if __name__=='__main__': U=sys.argv[1]; W=int(sys.argv[2]); only=sys.argv[3].split(',') if len(sys.argv)>3 and sys.argv[3] else None
UKUR='''()=>{const vw=document.documentElement.clientWidth,R=[],vis=e=>{const r=e.getBoundingClientRect(),c=getComputedStyle(e);return r.width>0&&r.height>0&&c.visibility!='hidden'&&c.display!='none'&&!e.closest('[hidden]')};
 const sc=e=>{for(let p=e.parentElement;p&&p!==document.body;p=p.parentElement){const c=getComputedStyle(p);if(/auto|scroll|hidden|clip/.test(c.overflowX))return p}return null};
 const M=document.querySelector('#modalBox')?.offsetParent?'#modalBox':'#main';
 const sel=e=>e.tagName.toLowerCase()+(e.id?'#'+e.id:'')+(e.className&&e.className.split?'.'+e.className.split(' ').slice(0,2).join('.'):'')+' "'+(e.textContent||e.value||'').trim().slice(0,28)+'"';
 const lebar=[],kecil=[],tb=[];document.querySelectorAll(M+' *').forEach(e=>{if(!vis(e))return;const r=e.getBoundingClientRect();if(r.right>vw+1&&!sc(e))lebar.push(sel(e)+' '+Math.round(r.right));const c=getComputedStyle(e);if([...e.childNodes].some(n=>n.nodeType==3&&n.data.trim())&&!e.closest('svg,.leaflet-container,.maplibregl-map,.kt14')&&parseFloat(c.fontSize)<12)kecil.push(sel(e)+' '+c.fontSize);if(/^(BUTTON|SELECT|INPUT)$/.test(e.tagName)&&!['checkbox','radio','hidden','range','color'].includes(e.type)&&!e.closest('.leaflet-container,.maplibregl-map')&&r.height<36)tb.push(sel(e)+' '+Math.round(r.height))});
 const geser=[];document.querySelectorAll(M+' .card,'+M+' div').forEach(e=>{if(vis(e)&&/auto|scroll/.test(getComputedStyle(e).overflowX)&&e.scrollWidth>e.clientWidth+4&&!e.closest('.subtab,.leaflet-container'))geser.push(sel(e)+' '+e.scrollWidth)});
 return {sw:document.documentElement.scrollWidth-vw,lebar:lebar.slice(0,5),nl:lebar.length,kecil:[...new Set(kecil)].slice(0,4),nk:kecil.length,tb:tb.slice(0,4),nt:tb.length,geser:geser.slice(0,3),h:document.body.scrollHeight}}'''
if __name__=='__main__':
  with sync_playwright() as pw:
    br=pw.chromium.launch(args=['--no-sandbox']); s=P(br,U,W,800,mob=True)
    K=only or s.js("Object.keys(PAGES).filter(k=>allowed(k)&&(PAR[k]||document.querySelector(`#nav a[data-k=\"${k}\"]`)))"); print(len(K),K)
    for k in K:
        s.go(k); s.p.wait_for_timeout(700); r=s.js(UKUR); print(k,s.js('S.page'),{x:y for x,y in r.items() if y}); s.p.screenshot(path=f'/tmp/hp/{U}_{W}_{k}.png',full_page=r['h']<9000)
    print(s.err)
