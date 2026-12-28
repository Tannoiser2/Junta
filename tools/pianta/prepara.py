# griglia di partenza per ricuci.c: Voronoi dai centri delle aree dentro la città, mare e plancia vietati
import json, re, numpy as np, cv2, sys
C=30; W=(3861+C-1)//C; H=(2599+C-1)//C
src=open('scripts/dati.gd').read()
aree=re.findall(r'"(\w+)": \{"n": "[^"]+", "t": "(\w+)", "p": \[(\d+), (\d+)\]',src)
nomi=[a[0] for a in aree]; tipi={a[0]:a[1] for a in aree}
semi={a[0]:[(int(a[2]),int(a[3]))] for a in aree}
# spostamenti a mano dei semi (px): per dare spazio e forme migliori
sposta=json.load(open('tools/pianta/semi.json')) if len(sys.argv)>1 else {}
for k,v in sposta.items(): semi[k]=[tuple(q) for q in v] if isinstance(v[0],list) else [tuple(v)]
poly=json.load(open('assets/aree_poligoni.json'))
citta=np.zeros((H*C,W*C),np.uint8)
for k in nomi: cv2.fillPoly(citta,[np.array(poly[k],np.int32)],1)
citta=cv2.resize(citta,(W,H),interpolation=cv2.INTER_AREA)
citta=cv2.morphologyEx((citta>0).astype(np.uint8),cv2.MORPH_CLOSE,np.ones((5,5),np.uint8))
im=cv2.imread('assets/img/mappa.webp')
hsv=cv2.cvtColor(cv2.resize(im,(W*4,H*4)),cv2.COLOR_BGR2HSV)
h,s,v=hsv[...,0],hsv[...,1],hsv[...,2]
w=((h>80)&(h<110)&(s>70)&(v>110)).astype(np.uint8)
w=cv2.morphologyEx(w,cv2.MORPH_OPEN,np.ones((5,5),np.uint8)); w=cv2.morphologyEx(w,cv2.MORPH_CLOSE,np.ones((9,9),np.uint8))
mare=cv2.resize(w,(W,H),interpolation=cv2.INTER_AREA)>0
vietato=np.zeros((H,W),bool)
for y in range(H):
    for x in range(W):
        px,py=x*C+C//2,y*C+C//2
        if py<440 or py>2540 or px<130 or px>3760: vietato[y,x]=True
        for qx,qy in [(762,570),(314,640),(682,760),(394,880),(3503,2210),(3370,1420)]:
            if (px-qx)**2+(py-qy)**2<150**2: vietato[y,x]=True
        for (rx,ry,rw,rh) in [(180,980,620,1460),(420,2100,600,500),(300,2150,230,340),(3020,280,760,420),(3330,650,240,200),(3060,2380,320,160)]:
            if rx<=px<rx+rw and ry<=py<ry+rh: vietato[y,x]=True
fascia=cv2.dilate(citta,np.ones((19,19),np.uint8))>0
g=np.full((H,W),33,np.int32)
g[fascia & ~mare & ~vietato]=32
T={'ambasciata':100e3,'polizia':100e3,'pc':150e3,'quartiere':185e3,'classe':230e3,'baraccopoli':140e3,'caserma':150e3,'porto':260e3,'sobborgo':330e3}
tgt=[int(T[tipi[k]]/(C*C)) for k in nomi]
tgt[nomi.index('PAL')]=int(200e3/(C*C))
for k,v in {'WES':420e3,'SSU':420e3,'NHI':360e3,'MSO':330e3,'MCE':430e3,'MNO':380e3,'BIN':290e3}.items(): tgt[nomi.index(k)]=int(v/(C*C))
# Voronoi pesato dentro la città (le caserme e il porto anche nella fascia esterna)
ys,xs=np.nonzero(g==32)
for y,x in zip(ys,xs):
    if not citta[y,x]: continue
    px,py=x*C+C//2,y*C+C//2
    best=None;bd=1e18
    for i,k in enumerate(nomi):
        for sx,sy in semi[k]:
            dd=((px-sx)**2+(py-sy)**2)/max(tgt[i],1)
            if dd<bd: bd=dd;best=i
    g[y,x]=best
# il porto: una banchina lungo tutta la costa
dmare=cv2.distanceTransform((~mare).astype(np.uint8),cv2.DIST_L2,3)
for y in range(H):
    for x in range(W):
        if g[y,x]<33 and dmare[y,x]<=3.2 and x*C>2500 and 15<y<80: g[y,x]=nomi.index('CAN')
coll=re.findall(r'\["(\w+)", "(\w+)"\]', src[src.index('const COLLEGAMENTI'):src.index(']\n',src.index('const COLLEGAMENTI'))+2])
req=np.zeros((32,32),np.int32)
for a,b in coll: req[nomi.index(a),nomi.index(b)]=req[nomi.index(b),nomi.index(a)]=1
json.dump({'W':W,'H':H,'C':C,'nomi':nomi,'tipi':tipi,'req':req.tolist(),'tgt':tgt,'mare':mare.astype(int).tolist()},open('tools/pianta/partenza.json','w'))
with open('/tmp/griglia.txt','w') as f:
    f.write(f"{W} {H}\n"); f.write(' '.join(map(str,g.flatten()))+"\n")
    f.write(' '.join(map(str,req.flatten()))+"\n"); f.write(' '.join(map(str,tgt))+"\n")
print('celle libere',int((g==32).sum()),'citta',int((g<32).sum()),'obiettivo',sum(tgt))
