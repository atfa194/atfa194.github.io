from tb import *
import glob,os
LB=json.load(open(sys.argv[1])); IT=int(sys.argv[2]); OUT=sys.argv[3]; lo,hi=map(int,sys.argv[4].split('-')) if len(sys.argv)>4 and sys.argv[4]!='-' else (0,10**9); INIT=sys.argv[5] if len(sys.argv)>5 else None
random.seed(1);np.random.seed(1);torch.manual_seed(1)
v=cv2.VideoCapture('rp.mp4'); I={}
NEG=[int(k) for k,q in LB.items() if q is None and lo<=int(k)<=hi]; POS={int(k):q for k,q in LB.items() if q and lo<=int(k)<=hi and int(k)!=3299}
BG=[k for k in range(20,3600,45) if lo<=k<=hi]

for k in sorted(set(NEG)|set(POS)|set(BG)):
    v.set(1,k); ok,f=v.read()
    if ok: I[k]=f
KN=[k for k in list(POS)+NEG if k in I]; BG=[k for k in BG if k in I]; print('pos',len(POS),'neg',len(NEG),'fondos',len(BG),flush=True)
def proc():
    n=48; y,x=np.mgrid[:n,:n]; X=(x-23.5)/20;Y=(y-23.5)/20; r2=X*X+Y*Y; z=np.sqrt(np.clip(1-r2,0,1)); a=np.clip((1-np.sqrt(r2))*20+.5,0,1)
    base=np.array([random.uniform(200,255)]*3)+np.random.uniform(-15,10,3); 
    if random.random()<.15: base=np.array(random.choice([(60,230,240),(60,140,250),(90,240,200)]),float)
    P=np.stack([X,Y,z],-1); t=np.ones((n,n)); 
    q=np.random.normal(size=(random.randint(4,14),3)); q/=np.linalg.norm(q,axis=1,keepdims=True); t[(P@q.T).max(-1)>random.uniform(.88,.97)]=random.uniform(.15,.75)
    l=np.array([random.uniform(-.6,.6),-random.uniform(.4,1),random.uniform(.1,.6)]);l/=np.linalg.norm(l); sh=random.uniform(.3,.6)+.7*np.clip(P@l,0,1); return np.clip(base[None,None]*(t*sh)[...,None],0,255),a
def cut():
    k=random.choice(list(POS)); x,y=POS[k][:2]; f=I[k]; n=24; x,y=int(x),int(y)
    if not(n<x<1280-n and n<y<720-n): return proc()
    c=cv2.resize(f[y-12:y+12,x-12:x+12],(48,48),interpolation=cv2.INTER_CUBIC).astype(float); yy,xx=np.mgrid[:48,:48]; r=np.hypot(xx-23.5,yy-23.5); return c,np.clip((18-r)/3,0,1)
def paste(c,x,y,d):
    p,a=cut() if random.random()<.45 and POS else proc(); s=max(7,int(d*48/38)); p=cv2.resize(p,(s,s),interpolation=cv2.INTER_AREA);a=cv2.resize(a,(s,s),interpolation=cv2.INTER_AREA)
    if random.random()<.35:
        L=random.randint(2,max(2,int(d*.8))); th=random.uniform(0,3.14); K=np.zeros((2*L+1,)*2,np.float32); cv2.line(K,(int(L-L*np.cos(th)/2),int(L-L*np.sin(th)/2)),(int(L+L*np.cos(th)/2),int(L+L*np.sin(th)/2)),1); K/=K.sum(); m=L+1; p=cv2.copyMakeBorder(p,m,m,m,m,cv2.BORDER_REPLICATE);a=cv2.copyMakeBorder(a,m,m,m,m,cv2.BORDER_CONSTANT,value=0); p=cv2.filter2D(p,-1,K);a=cv2.filter2D(a,-1,K); s=p.shape[0]
    o=c.astype(float).copy()
    if random.random()<.6: # sombra
        m=np.zeros(c.shape[:2],np.float32); cv2.ellipse(m,(int(x-random.uniform(-.8,.8)*d),int(y+random.uniform(.4,1.3)*d)),(max(2,int(d*.6)),max(1,int(d*.17))),random.uniform(-8,8),0,360,1,-1); m=cv2.GaussianBlur(m,(0,0),1); o*=1-m[...,None]*random.uniform(.3,.8)
    x0,y0=int(x-s/2),int(y-s/2); H,W=c.shape[:2]; ax,ay=max(0,x0),max(0,y0);bx,by=min(W,x0+s),min(H,y0+s)
    if bx<=ax or by<=ay: return c
    A=a[ay-y0:by-y0,ax-x0:bx-x0][...,None]; p=p[ay-y0:by-y0,ax-x0:bx-x0]; loc=o[ay:by,ax:bx].mean((0,1)); g=random.uniform(.0,.3); p=p*(1-g)+loc*g; o[ay:by,ax:bx]=o[ay:by,ax:bx]*(1-A)+p*A; return np.clip(o,0,255).astype(np.uint8)
S=128
WL=json.load(open('/tmp/labw2.json')); WI={}; PW={k:v for k,v in WL['pos'].items()}; HN=WL['hn']; cap={}
for k in set(PW)|{h[0] for h in HN}:
    i,f=map(int,k.split(':'))
    if i not in cap: cap[i]=cv2.VideoCapture(f'w/v{i:02d}.mp4')
    cap[i].set(1,f); ok,im=cap[i].read()
    if ok: WI[k]=cv2.imencode('.jpg',im,[1,96])[1]
PK=[k for k in PW if k in WI]; HN=[h for h in HN if h[0] in WI]; print('w',len(PK),len(HN),flush=True)
def witem():
    r=random.random(); pts=[]
    if r<.6: k=random.choice(PK); x,y=PW[k]
    elif r<.85: k,x,y=random.choice(HN)
    else: k=random.choice(PK); x=y=None
    im=cv2.imdecode(WI[k],1); H,W=im.shape[:2]; sc=1920/W*random.uniform(.75,1.3); w=int(S/sc)+1
    if x is None: x0=random.uniform(0,W-w); y0=random.uniform(H*.35,H-w)
    else: x0=x-random.uniform(.05,.95)*w; y0=y-random.uniform(.05,.95)*w
    x0=int(np.clip(x0,0,W-w));y0=int(np.clip(y0,0,H-w)); c=im[y0:y0+w,x0:x0+w].copy()
    if k in PW:
        q=PW[k]
        if -3<q[0]-x0<w+3 and -3<q[1]-y0<w+3: pts.append((q[0]-x0,q[1]-y0))
    if random.random()<.15: d=random.uniform(9,18)/sc; x,y=random.uniform(3,w-3),random.uniform(3,w-3); c=paste(c,x,y,d); pts.append((x,y))
    return fin(c,pts,sc,w)
from dfl import items as _it, HOLD
DF=[(f,[(l[1],l[2]) for l in L if l[0]==0],[(l[1],l[2]+l[4]/2) for l in L if l[0]>0]) for g,f,L in _it(False) if g not in HOLD]; DP=[d for d in DF if d[1]]; HD=json.load(open('/tmp/hnd.json'))+json.load(open('/tmp/hnd2.json'))*2+json.load(open('/tmp/hnd3.json'))*3; DB={d[0]:d[1] for d in DF}; from dfl import SZ; n0=len(HD); HD=[h for h in HD if h[0] in DB and not ('skaczylo' in h[0] and SZ[h[0]][0]!=1080) and all(np.hypot(h[1]-a,h[2]-b)>16 for a,b in DB[h[0]])]; print('negativos dificiles',n0,len(HD)); print('dfl',len(DF),len(DP),len(HD),flush=True)
import collections as _c
_C=_c.OrderedDict()
def _im(f):
    if f in _C: _C.move_to_end(f); return _C[f]
    _C[f]=cv2.imread(f)
    if len(_C)> 200: _C.popitem(last=False)
    return _C[f]
def ditem():
    r=random.random()
    # se reutilizan las fotos en memoria la mayoria de las veces (leer el disco es lento)
    def pick(A,k): 
        for _ in range(6):
            a=random.choice(A)
            if a[0] in _C and random.random()<.93 or random.random()<.15: return a
        return a
    if r<.6: f,B,P=pick(DP,0); x,y=random.choice(B)
    elif r<.85: f,x,y=pick(HD,0)
    else: f,B,P=pick(DF,0); x,y=random.choice(P) if P else (960,540)
    im=_im(f); H,W=im.shape[:2]; sc=1920/W*random.uniform(.8,1.6); w=int(S/sc)+1
    x0=int(np.clip(x-random.uniform(.05,.95)*w,0,W-w)); y0=int(np.clip(y-random.uniform(.05,.95)*w,0,H-w)); c=im[y0:y0+w,x0:x0+w].copy(); pts=[(a-x0,b-y0) for a,b in DB[f] if -3<a-x0<w+3 and -3<b-y0<w+3]
    return fin(c,pts,sc,w)
def oitem():
    return item()
def turf(w):
    b=np.array([random.uniform(20,90),random.uniform(70,170),random.uniform(30,120)]); 
    if random.random()<.2: b=np.array([random.uniform(60,130),random.uniform(90,150),random.uniform(110,170)])
    c=np.ones((w,w,3))*b; g=np.random.normal(0,random.uniform(3,14),(w,w,1)); c+=cv2.GaussianBlur(g,(0,0),random.uniform(.5,2))[...,None]*1.5; g=cv2.resize(np.random.normal(0,8,(6,6)),(w,w)); c+=g[...,None]
    if random.random()<.5: c[:,(np.arange(w)//random.randint(25,60))%2==0]*=random.uniform(.85,.95)
    c=np.clip(c,0,255).astype(np.uint8).copy()
    for _ in range(random.choice([0,1,1,2])): cv2.line(c,(random.randint(-20,w),random.randint(-20,w)),(random.randint(0,w+20),random.randint(0,w+20)),(random.randint(190,255),)*3,random.randint(1,4),cv2.LINE_AA)
    return c
def distr(c):
    w=c.shape[0]; c=np.ascontiguousarray(c)
    for _ in range(random.randint(1,9)):
        col=tuple(random.randint(0,255) for _ in range(3)); 
        if random.random()<.15: col=(random.randint(215,255),)*3
        p=(random.randint(0,w),random.randint(0,w)); r=random.random()
        if r<.5: cv2.circle(c,p,random.randint(3,9),col,-1,cv2.LINE_AA)
        elif r<.8: cv2.putText(c,random.choice(['10','17','8','O','0','UP','3','ID: 6','RE']),p,random.randint(0,3),random.uniform(.3,1.2),col,random.randint(1,3),cv2.LINE_AA)
        elif r<.9: cv2.ellipse(c,p,(random.randint(8,20),random.randint(3,8)),0,0,random.randint(180,360),col,2,cv2.LINE_AA)
        else: cv2.rectangle(c,p,(p[0]+random.randint(4,14),p[1]+random.randint(4,14)),col,-1)
    return c
def item():
    r=random.random(); sc=random.uniform(.65,1.5); w=int(S/sc)+1; pts=[]
    if r<.45 and POS: k=random.choice(list(POS)); x,y=POS[k][:2]; x0=x-random.uniform(.05,.95)*w; y0=y-random.uniform(.05,.95)*w
    else:
        k=random.choice(KN); x0=random.uniform(0,1280-w); y0=random.uniform(230,min(620,720-w)) if random.random()<.75 else random.uniform(0,720-w)
    x0=int(np.clip(x0,0,1280-w));y0=int(np.clip(y0,0,720-w)); c=I[k][y0:y0+w,x0:x0+w].copy()
    if k in POS: q=POS[k]; pts.append((q[0]-x0,q[1]-y0)) if -3<q[0]-x0<w+3 and -3<q[1]-y0<w+3 else 0
    sy=r>.8
    if sy: c=turf(w); pts=[]
    if random.random()<.3: c0=c.copy(); c=distr(c); pts=[] if sy else pts; c=c0 if pts else c
    if (r>=.45 and random.random()<.6):
        d=random.uniform(9,20)/ (sc**.5); x,y=random.uniform(4,w-4),random.uniform(4,w-4); c=paste(c,x,y,d); pts.append((x,y))
    return fin(c,pts,sc,w)
def fin(c,pts,sc,w):
    c=cv2.resize(c,(S,S),interpolation=cv2.INTER_AREA if sc<1 else cv2.INTER_LINEAR); f=S/w; pts=[(x*f,y*f) for x,y in pts]
    if random.random()<.5: c=c[:,::-1]; pts=[(S-x,y) for x,y in pts]
    if random.random()<.25: c=cv2.GaussianBlur(c,(0,0),random.uniform(.4,1.1))
    if random.random()<.4: c=cv2.imdecode(cv2.imencode('.jpg',c,[1,random.randint(35,85)])[1],1)
    h=cv2.cvtColor(c,cv2.COLOR_BGR2HSV).astype(np.float32); h[...,0]=(h[...,0]+(random.uniform(-10,10) if random.random()<.6 else random.uniform(-25,25)))%180; h[...,1]*=random.uniform(.5,2.); h[...,2]=h[...,2]*random.uniform(.4,1.3)+random.uniform(-15,15); c=cv2.cvtColor(np.clip(h,0,[179,255,255]).astype(np.uint8),cv2.COLOR_HSV2BGR)
    yy,xx=np.mgrid[:S//4,:S//4]; t=np.zeros((S//4,S//4),np.float32)
    for x,y in pts: t=np.maximum(t,np.exp(-((xx*4+1.5-x)**2+(yy*4+1.5-y)**2)/(2*4.2**2)))
    return c.transpose(2,0,1).astype(np.float32),t
class DS(torch.utils.data.IterableDataset):
    def __iter__(s):
        w=torch.utils.data.get_worker_info(); random.seed(77*(w.id if w else 0)+IT); np.random.seed(77*(w.id if w else 0)+IT); cv2.setNumThreads(1)
        
        while 1: r=random.random(); yield ditem() if r<.42 else witem() if r<.76 else item()
n=Net()
if INIT and INIT!='-': n.load_state_dict(torch.load(INIT))
import copy; ema=copy.deepcopy(n).eval(); op=torch.optim.AdamW(n.parameters(),1e-3,weight_decay=2e-3); sch=torch.optim.lr_scheduler.OneCycleLR(op,2e-3,total_steps=IT,pct_start=.15); t0=time.time(); al=0
dl=iter(torch.utils.data.DataLoader(DS(),batch_size=32,num_workers=1))
for i in range(IT):
    x,t=next(dl); z=n(x)[:,0]; p=torch.sigmoid(z).clamp(1e-5,1-1e-5); pos=(t>.8).float(); L=-(pos*(1-p)**2*torch.log(p)+(1-pos)*(1-t)**4*p**2*torch.log(1-p)).sum()/max(1,pos.sum()); op.zero_grad(); L.backward(); nn.utils.clip_grad_norm_(n.parameters(),5); op.step(); sch.step()
    with torch.no_grad():
        for a,b in zip(ema.state_dict().values(),n.state_dict().values()): a.lerp_(b,.003) if a.dtype.is_floating_point else a.copy_(b)
    al=.98*al+.02*L.item()
    if i%200==199: print(i+1,round(al,3),round(time.time()-t0),flush=True); torch.save(ema.state_dict(),OUT)
torch.save(ema.state_dict(),OUT)
