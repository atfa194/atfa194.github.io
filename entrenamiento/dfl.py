import glob,cv2,numpy as np
HOLD=('4b770a','54745b','2e57b9','a9f16c')
def items(uniq=True):
    o=[];seen=set()
    for f in sorted(glob.glob('/home/claude/timamamu/ugo-soccer-analytics/training/**/images/*.jpg',recursive=True)):
        n=f.split('/')[-1].split('_png')[0]
        if uniq and n in seen: continue
        seen.add(n); L=[[float(v) for v in l.split()] for l in open(f.replace('/images/','/labels/')[:-4]+'.txt')]
        o.append((n.split('_')[0],f,[(int(c),x*1920,y*1080,w*1920,h*1080) for c,x,y,w,h in L]))
    return o
