# corre la lógica real del programa sobre tramos del video de River; guarda datos y dibuja
import sys,time,pickle,os,re
sys.path.insert(0,'/home/claude/ia')
from t1 import *
from det import D as Det
import cv2,numpy as np
HT=sys.argv[1]; tag=sys.argv[2]; RG=[tuple(map(float,a.split('-'))) for a in sys.argv[3].split(',')]; STEP=float(sys.argv[4]) if len(sys.argv)>4 else .2
M=Det('/home/claude/ia/yolox_m.onnx'); PC='/tmp/c_'+os.environ['VF'].replace('/','_')+'.pkl'; cache=pickle.load(open(PC,'rb')) if os.path.exists(PC) else {}
from te import load as LN
import torch
SH=[float(x) for x in os.environ.get('SH','').split(',') if x]
BN=LN(sys.argv[5]) if len(sys.argv)>5 else None
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path='/usr/bin/google-chrome',headless=True,args=['--allow-file-access-from-files']); c=await b.new_context(viewport={'width':1340,'height':800}); pg=await c.new_page(); pg.set_default_timeout(1500000); errs=[]; pg.on('pageerror',lambda e:errs.append(str(e))); fr={}
    def tile(a):
        k=(a['t'],a['x'],a['y'],a['w'],a['h'])
        if k not in cache:
            if a['t'] not in fr:
                if a.get('im') is None: return None
                fr.clear(); fr[a['t']]=cv2.imdecode(np.frombuffer(base64.b64decode(a['im'].split(',')[1]),np.uint8),1)
            bx,sp,sb=M.tile(fr[a['t']][a['y']:a['y']+a['h'],a['x']:a['x']+a['w']]); i=np.where((sp>.1)|(sb>.03))[0]; cache[k]=[[float(v) for v in bx[j]]+[float(sp[j]),float(sb[j])] for j in i]
        return cache[k]
    def ball(im):
        f=cv2.imdecode(np.frombuffer(base64.b64decode(im.split(',')[1]),np.uint8),1)
        with torch.no_grad(): return base64.b64encode(BN(torch.from_numpy(f.transpose(2,0,1)[None].astype(np.float32)))[0,0].numpy().tobytes()).decode()
    await pg.expose_function('pyBall',ball); await pg.expose_function('pyTile',tile); await c.route('http://127.0.0.1:8090/**',lambda r:asyncio.ensure_future(api(r))); await pg.goto('file://'+HT); await pg.wait_for_timeout(4500)
    await pg.evaluate("""S=>{SETTINGS.tourDone=true; AI2.STEP_GPU=S; YX.session={};YX.ep='webgpu';YX.S=640; YX.ball={}; ai2BallHeat=async(c,w,h)=>{const s=atob(await pyBall(c.toDataURL('image/png'))),u=new Uint8Array(s.length); for(let i=0;i<s.length;i++)u[i]=s.charCodeAt(i); return new Float32Array(u.buffer)}; yoloLoad=async()=>1; yoloAvailable=async()=>true; const V=document.createElement.bind(document); document.createElement=t=>{const e=V(t); if(t==='video')window.__v=e; return e;}; const b0=ai2Build; ai2Build=function(F,...r){window.__F=F; return b0(F,...r);}; const pm0=ai2Pitch; ai2Pitch=(...z)=>{const r=pm0(...z); (window.__pm=window.__pm||{})[Math.round(__v.currentTime*100)]=r?[r.W,r.H,Array.from(r.m).join('')]:null; return r;};
      ai2Tile=async(cv,x,y,w,h,tp,tb)=>{const a={t:Math.round(__v.currentTime*100),x,y,w,h}; let r=await pyTile(a); if(!r){a.im=cv.toDataURL('image/png'); r=await pyTile(a);} const P=[],B=[],e=4; for(const [X,Y,W2,H2,sp,sb] of r){ if((x>0&&X<e)||(y>0&&Y<e)||(x+w<cv.width-2&&X+W2>w-e)||(y+h<cv.height-2&&Y+H2>h-e))continue; if(sp>tp)P.push([X+x,Y+y,W2,H2,sp]); if(sb>tb)B.push([X+x,Y+y,W2,H2,sb]); } return {P,B};}; }""",STEP)
    t0=time.time()
    R=await pg.evaluate("""async rg=>{const p={id:uid(),name:'x',home:{name:'River',color:'#ffffff',players:[]},away:{name:'Rival',color:'#222222',players:[]},dashboard:deep(APP.dashboards[0]),events:rg.map(([a,b])=>({id:uid(),catId:'x',start:a+1,stop:b-1})),timers:{},cameras:[{id:uid(),name:'C',fileName:'@@V',offset:0}],mode:'file'};VIDEO_URLS[p.cameras[0].id]='file:///home/claude/ia/t/@@V'; const D=await aiAnalyze(p,()=>{},()=>false,{all:false,q:'auto'}); const TT=[...D.tm]; window.D=D; aiPrepare(p,D); return {teams:D.teams,cam:D.camera,W:D.W,H:D.H,fr:[...D.t].map((t,i)=>({t,b:[D.ball[i*2],D.ball[i*2+1]],d:aiDets(D,i)})),raw:__F.map(f=>({t:f.t,cut:f.cut,P:f.P.map(o=>({x:o.x,y:o.y,h:o.h,w:o.w,s:o.s,f:o.f,oc:o.oc,bd:o.bd,eb:o.eb,nb:o.nb,hr:o.hr})),balls:f.balls,pitch:f.pitch})),pm:__pm}}""".replace("@@V",os.environ["VF"]),[list(r) for r in RG])

    pickle.dump(cache,open(PC,'wb'))
    print('analizado',len(R['fr']),round(time.time()-t0),errs[:3])
    r=await pg.evaluate("""async f=>{const p={id:uid(),name:'Prueba',home:{name:'Local',color:'#ffffff',players:[{id:'a',name:'Pérez',number:5},{id:'b',name:'Gómez',number:9}]},away:{name:'Rival',color:'#2563eb',players:[{id:'c',name:'Díaz',number:3}]},dashboard:deep(APP.dashboards[0]),events:[],timers:{},period:'1',cameras:[{id:uid(),name:'C',fileName:f,offset:0}],mode:'file',created:Date.now()};
      for(const k of ['home','away']){p[k].players.forEach(q=>q.pos='')} VIDEO_URLS[p.cameras[0].id]='file:///home/claude/ia/t/'+f; APP.projects.push(p); await openProject(p); await new Promise(r=>setTimeout(r,1500)); D.names={}; await aiSave(p,D); AI.dets=true; p.aiDir={home:1}; return [ST.p===p, aiGame().R.events.length, aiGame().R.touches.length, aiGame().att.length]}""",os.environ['VF']); print(r,errs[:3])
    await pg.wait_for_timeout(1500)
    await pg.evaluate("()=>{for(const b of document.querySelectorAll('button')) if(b.textContent.includes('Explorar por mi cuenta')) b.click()}")
    for k,tt in enumerate(SH):
        await pg.evaluate("t=>{pause();seek(t)}",tt); await pg.wait_for_timeout(1200); await pg.evaluate("t=>aiTick(t)",tt); await pg.screenshot(path=f'/tmp/gm{k}.png')
    await pg.evaluate("()=>{aiStatsDialog()}"); await pg.wait_for_timeout(500); await pg.screenshot(path='/tmp/gmS.png')
    await pg.evaluate("()=>{const c=document.querySelector('[data-nm]'); c.value=c.options[1].value; c.onchange()}"); await pg.wait_for_timeout(300); await pg.evaluate("()=>document.querySelector('#gmMake').click()"); await pg.wait_for_timeout(300)
    await pg.evaluate("()=>{const c=document.querySelector('#gmMake'); c.scrollIntoView()}"); await pg.wait_for_timeout(200); await pg.screenshot(path='/tmp/gmS2.png'); print('eventos',await pg.evaluate("()=>ST.p.events.map(e=>[e.name,e.team,+e.start.toFixed(1),+e.stop.toFixed(1),e.players.length])"),errs[:5])
    # directo simulado
    r=await pg.evaluate("""async a=>{const [f,s,e,st]=a; const v=document.createElement('video'); window.__v=v; v.src='file:///home/claude/ia/t/'+f; v.muted=true; await new Promise(r=>v.onloadeddata=r); const pn=performance.now.bind(performance); let T=0; const real=[]; const sw=ST.p; 
      const ck=window.clockNow; clockNow=()=>T-100+5; ST.p.events=[]; for(const m of document.querySelectorAll('.modal'))m.close&&m.close(true); const B0=ai2Build; let nb=0,tb=0; ai2Build=function(...z){const q=pn(); const r=B0(...z); nb++; tb+=pn()-q; return r}; AIL.on=true; AIL.G=null; AIL.W=640; AIL.H=Math.round(640*v.videoHeight/v.videoWidth); AIL.teams=[]; AIL.ts=[];AIL.off=[0];AIL.det=[];AIL.ball=[]; AIL.lastCl=0; AIL.phase='run'; AIL.mode='yolo'; const log=[];
      performance.now=()=>T*1000; try{ for(let t=s;t<e;t+=st){ v.currentTime=t; await new Promise(r=>v.onseeked=r); T=100+t-s; ST.clock={running:true}; const r=await aiLiveDeep(v); aiLiveMsg({type:'det',rec:null,dets:r.dets,ball:r.ball}); const G=AIL.G; log.push([+t.toFixed(1),G.own,G.ph,G.S?G.S.home.toques+'/'+G.S.away.toques:'']); } } finally{performance.now=pn} ai2Build=B0; const G=AIL.G; return {je:ST.p.events.map(e=>[e.name,e.team,+e.eventTime.toFixed(1)]),S:G.S,ev:G.ev.map(e=>[e.type,e.side,+(e.t-100+s).toFixed(1)]),ms:tb/nb,nb,log:log.filter((x,i)=>i%10==0),h:(ST.p.mode='live',aiHud(0),document.querySelector('#aiGame')||{}).innerText};}""",[os.environ['VF'],RG[0][0],min(RG[0][1],RG[0][0]+20),STEP]); print(json.dumps(r,ensure_ascii=False)); print(errs[:5]); await pg.screenshot(path='/tmp/gmL.png'); await b.close()
asyncio.run(main())
