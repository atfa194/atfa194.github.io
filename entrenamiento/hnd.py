from te import *; from dfl import *
n=load('/tmp/n4.pt'); O=[]
for g,f,L in items():
    if g in HOLD: continue
    B=[l for l in L if l[0]==0]
    for q in det(n,cv2.imread(f),1,14,.3):
        if all(np.hypot(q[0]-b[1],q[1]-b[2])>25 for b in B): O.append([f,q[0],q[1]])
json.dump(O,open('/tmp/hnd.json','w')); print(len(O))
