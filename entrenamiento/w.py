from te import *
def pitch(im):
    h,w=im.shape[:2]; s=cv2.resize(im,(208,117)); q=cv2.cvtColor(s,cv2.COLOR_BGR2HSV); m=((q[...,0]>35)&(q[...,0]<95)&(q[...,2]>95)&(q[...,1]>25)&(q[...,1]<150)).astype(np.uint8); m[:35]=0
    m=cv2.morphologyEx(m,cv2.MORPH_OPEN,np.ones((3,3),np.uint8)); m=cv2.morphologyEx(m,cv2.MORPH_CLOSE,np.ones((9,9),np.uint8)); n,l,st,_=cv2.connectedComponentsWithStats(m)
    if n<2: return np.ones((h,w),np.uint8)
    m=(l==1+st[1:,4].argmax()).astype(np.uint8); m=cv2.morphologyEx(cv2.copyMakeBorder(m,30,30,30,30,0),cv2.MORPH_CLOSE,np.ones((25,25),np.uint8))[30:-30,30:-30]; return cv2.resize(m,(w,h),interpolation=0)
def wdet(n,im,K=3,th=.15,tw=1920):
    m=pitch(im); r=det(n,im,tw/im.shape[1],60,th); return [q for q in r if m[min(im.shape[0]-1,int(q[1])+3),min(im.shape[1]-1,int(q[0]))]][:K]
if __name__=='__main__':
    n=load(sys.argv[1]); tw=int(sys.argv[2]); step=float(sys.argv[3]); O={}; c=[]
    for i in eval(sys.argv[4]):
        f=f'w/v{i:02d}.mp4'; v=cv2.VideoCapture(f); N=int(v.get(7)); fps=v.get(5); k=float(sys.argv[5]) if len(sys.argv)>5 else step/2
        while k*fps<N:
            fr=int(k*fps); v.set(1,fr); ok,im=v.read(); k+=step
            if not ok: continue
            r=wdet(n,im,3,.15,tw); O[f'{i}:{fr}']=r; R=int(14*im.shape[1]/832); b=cv2.copyMakeBorder(im,R,R,R,R,cv2.BORDER_CONSTANT); row=[]
            for j in range(3):
                q=np.zeros((74,74,3),np.uint8)
                if j<len(r): x,y=int(r[j][0]),int(r[j][1]); q=cv2.resize(b[y:y+2*R,x:x+2*R],(74,74),interpolation=cv2.INTER_CUBIC); cv2.putText(q,f'{r[j][2]:.2f}'[1:],(46,72),0,.38,(0,0,255),1)
                if j==0: cv2.putText(q,f'{i}:{fr}',(1,11),0,.38,(0,0,255),1)
                row.append(q)
            c.append(np.hstack(row+[np.full((74,6,3),255,np.uint8)]))
    json.dump(O,open('/tmp/w.json','w'))
    while len(c)%8: c.append(np.zeros_like(c[0]))
    cv2.imwrite('/tmp/w.jpg',np.vstack([np.hstack(c[i:i+8]) for i in range(0,len(c),8)])); print(len(O))
