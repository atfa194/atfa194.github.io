from tb import *
def load(f): n=Net(); n.load_state_dict(torch.load(f)); return n.eval()
def det(n,im,sc=1.,K=5,th=.1):
    c=cv2.resize(im,None,fx=sc,fy=sc,interpolation=cv2.INTER_AREA if sc<1 else cv2.INTER_LINEAR) if sc!=1 else im; h,w=[(z+7)//8*8 for z in c.shape[:2]]; c=cv2.copyMakeBorder(c,0,h-c.shape[0],0,w-c.shape[1],cv2.BORDER_CONSTANT,value=(114,114,114))
    with torch.no_grad(): p=torch.sigmoid(n(torch.from_numpy(c.transpose(2,0,1)[None].astype(np.float32))))[0,0]
    m=FF.max_pool2d(p[None,None],5,1,2)[0,0]; ii=((p==m)&(p>th)).nonzero(); o=[((x*4+1.5)/sc,(y*4+1.5)/sc,p[y,x].item()) for y,x in ii.tolist()]; return sorted(o,key=lambda q:-q[2])[:K]
if __name__=='__main__':
    n=load(sys.argv[1]); LB=json.load(open(sys.argv[2])); lo,hi=map(int,sys.argv[3].split('-')); v=cv2.VideoCapture('rp.mp4'); a=b=N=0
    for k,q in LB.items():
        if q is None or not lo<=int(k)<=hi or k=='3299': continue
        v.set(1,int(k)); r=det(n,v.read()[1]); N+=1; h=[np.hypot(z[0]-q[0],z[1]-q[1])<8 for z in r]; a+=bool(h and h[0]); b+=any(h)
    print('primera',a,'entre 5',b,'de',N)
