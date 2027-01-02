# mide el programa real (ai2Frame) sobre fotos ya marcadas por personas: jugadores y pelota
from t1 import *
import os,sys,pickle,cv2,numpy as np,torch,collections,time
sys.path.insert(0,'/home/claude/ia'); from det import D as Det; from te import load as LN; from dfl import items,HOLD
M=Det('/home/claude/ia/yolox_m.onnx'); BN=LN(sys.argv[2]); which=sys.argv[3]; PC='/tmp/fot.pkl'
try: cache=pickle.load(open(PC,'rb'))
except Exception: cache={}
async def main():
    async with async_playwright() as p:
        b=await p.chromium.launch(executable_path='/usr/bin/google-chrome',headless=True,args=['--allow-file-access-from-files']); pg=await b.new_page(); pg.set_default_timeout(400000); cur={}
        def tile(a):
            k=(cur['f'],a['x'],a['y'],a['w'],a['h'])
            if k not in cache:
                bx,sp,sb=M.tile(cur['im'][a['y']:a['y']+a['h'],a['x']:a['x']+a['w']]); i=np.where((sp>.1)|(sb>.03))[0]; cache[k]=[[float(v) for v in bx[j]]+[float(sp[j]),float(sb[j])] for j in i]
            return cache[k]
        def ball(im):
            f=cv2.imdecode(np.frombuffer(base64.b64decode(im.split(',')[1]),np.uint8),1)
            with torch.no_grad(): return base64.b64encode(BN(torch.from_numpy(f.transpose(2,0,1)[None].astype(np.float32)))[0,0].numpy().tobytes()).decode()
        await pg.expose_function('pyTile',tile); await pg.expose_function('pyBall',ball); await pg.goto('file://'+sys.argv[1]); await pg.wait_for_timeout(3000)
        await pg.evaluate("""()=>{YX.session={};YX.ep='webgpu';YX.S=640;YX.ball={}; ai2BallHeat=async(c,w,h)=>{const s=atob(await pyBall(c.toDataURL('image/png'))),u=new Uint8Array(s.length);for(let i=0;i<s.length;i++)u[i]=s.charCodeAt(i);return new Float32Array(u.buffer)};
          ai2Tile=async(cv,x,y,w,h,tp,tb)=>{const r=await pyTile({x,y,w,h}),P=[],B=[],e=4;for(const [X,Y,W2,H2,sp,sb] of r){if((x>0&&X<e)||(y>0&&Y<e)||(x+w<cv.width-2&&X+W2>w-e)||(y+h<cv.height-2&&Y+H2>h-e))continue;if(sp>tp)P.push([X+x,Y+y,W2,H2,sp]);if(sb>tb)B.push([X+x,Y+y,W2,H2,sb]);}return {P,B};};}""")
        S=collections.defaultdict(lambda:np.zeros(8)); bad=[]; W_=collections.Counter(); EX=[]
        for g,f,L in items():
            if which=='hold' and g not in HOLD: continue
            if which not in('hold','all') and g!=which: continue
            cur.update(f=f,im=cv2.imread(f)); r=await pg.evaluate("""async d=>{const im=new Image();im.src=d;await im.decode();const c=document.createElement('canvas');c.width=im.width;c.height=im.height;c.getContext('2d',{willReadFrequently:true}).drawImage(im,0,0);const r=await ai2Frame(c);return {P:r.P.filter(o=>o.s>.3).map(o=>[o.x,o.y,o.w,o.h,o.s]),B:r.balls.map(o=>[o.x,o.y-o.w/2,o.s]),pitch:r.pitch,d:window.__d}}""",'data:image/png;base64,'+base64.b64encode(cv2.imencode('.png',cur['im'])[1]).decode())
            T=[l for l in L if l[0]>0]; used=set(); s=S[g]; miss=0
            for t in T:
                c=[(np.hypot(o[0]-t[1],o[1]-(t[2]+t[4]/2)),j) for j,o in enumerate(r['P']) if j not in used]
                if c and min(c)[0]<t[4]*.45: used.add(min(c)[1]); s[1]+=1
                else:
                    miss+=1; c=[q for q in r['d'] if np.hypot(q[0]-t[1],q[1]-(t[2]+t[4]/2))<t[4]*.45]; w=[q[5] for q in c if q[5]!='det']; W_[w[0] if w else ('puntaje bajo' if c else 'no detectado')]+=1; EX.append((f,t,w[:1] or c[:1]))
            s[0]+=len(T); s[2]+=len(r['P'])-len(used); B=[l for l in L if l[0]==0]
            if B:
                q=sorted(r['B'],key=lambda z:-z[2]); k=[j for j,z in enumerate(q) if np.hypot(z[0]-B[0][1],z[1]-B[0][2])<14]; s[3]+=1; s[4]+=bool(k and k[0]==0); s[5]+=bool(k); s[6]+=bool(q and q[0][2]>.35 and not(k and k[0]==0))
            s[7]+=1; bad.append((miss,len(r['P'])-len(used),f,round(r['pitch'],2)))
        for g,s in sorted(S.items()): print(g,'*' if g in HOLD else ' ','fotos',int(s[7]),'jugadores %d/%d de más %d'%(s[1],s[0],s[2]),'| pelota 1ra %d/%d, vista %d, falsa segura %d'%(s[4],s[3],s[5],s[6]))
        for nm,c in(('AFUERA',lambda g:g in HOLD),('TODOS',lambda g:1)):
            s=sum([v for g,v in S.items() if c(g)],np.zeros(8)); print(nm,'jugadores %d/%d = %.0f%%, de más %d'%(s[1],s[0],100*s[1]/max(1,s[0]),s[2]),'| pelota 1ra %d/%d, vista %d, falsa segura %d'%(s[4],s[3],s[5],s[6]))
        print(W_); pickle.dump(EX,open('/tmp/ex.pkl','wb')); pickle.dump(cache,open(PC,'wb')); await b.close()
asyncio.run(main())
