import glob,cv2,numpy as np
HOLD=('4b770a','54745b','2e57b9','a9f16c','sk-val')
SK='/home/claude/skaczylo/football-image-dataset/'
import os,pickle
SZ=pickle.load(open('/tmp/sksz.pkl','rb')) if os.path.exists('/tmp/sksz.pkl') else {}
def items(uniq=True):
    o=[];seen=set()
    for f in sorted(glob.glob('/home/claude/timamamu/ugo-soccer-analytics/training/**/images/*.jpg',recursive=True)):
        n=f.split('/')[-1].split('_png')[0]
        if uniq and n in seen: continue
        seen.add(n); L=[[float(v) for v in l.split()] for l in open(f.replace('/images/','/labels/')[:-4]+'.txt')]
        o.append((n.split('_')[0],f,[(int(c),x*1920,y*1080,w*1920,h*1080) for c,x,y,w,h in L]))
    for sp in('train','val'):
        for f in sorted(glob.glob(SK+f'images/{sp}/*.jpg')):
            try: L=[[float(v) for v in l.split()] for l in open(f.replace('/images/','/labels/')[:-4]+'.txt')]
            except FileNotFoundError: continue
            H_,W_=SZ.get(f) or SZ.setdefault(f,cv2.imread(f).shape[:2])
            o.append((f'sk-{sp}',f,[({0:0,1:2,2:3}[int(c)],x*W_,y*H_,w*W_,h*H_) for c,x,y,w,h in L]))
    pickle.dump(SZ,open('/tmp/sksz.pkl','wb')); return o
