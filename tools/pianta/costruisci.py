# dalla griglia ricucita alla pianta della città 3D: confini lisci, centri, posti delle pedine, cartellini
import json, numpy as np, cv2
d=json.load(open('tools/pianta/partenza.json')); W,H,C=d['W'],d['H'],d['C']; nomi=d['nomi']; tipi=d['tipi']
req=np.array(d['req'])
g=np.array([list(map(int,l.split())) for l in open('tools/pianta/griglia_finale.txt').read().strip().split('\n')])
S=4  # 1 pixel di lavoro = 4 px della mappa
MW,MH=3861//S+1,2599//S+1
big=cv2.resize(g.astype(np.uint8),(W*C//S,H*C//S),interpolation=cv2.INTER_NEAREST)[:MH,:MW]
big=np.pad(big,((0,max(0,MH-big.shape[0])),(0,max(0,MW-big.shape[1]))),constant_values=33)
# lisciatura a maggioranza
acc=np.zeros((34,MH,MW),np.float32)
for v in range(34):
    acc[v]=cv2.GaussianBlur((big==v).astype(np.float32),(0,0),5)
L=acc.argmax(0).astype(np.int32)
# verifica contatti (lunghezza in px della mappa)
K=np.zeros((34,34),int)
for dy,dx in ((0,1),(1,0)):
    a=L[:MH-dy,:MW-dx]; b=L[dy:,dx:]
    m=a!=b
    np.add.at(K,(a[m],b[m]),1); np.add.at(K,(b[m],a[m]),1)
for i in range(32):
    for j in range(i+1,32):
        if req[i,j] and K[i,j]*S<120: print('CONFINE CORTO',nomi[i],nomi[j],K[i,j]*S)
        if not req[i,j] and K[i,j]>0: print('EXTRA',nomi[i],nomi[j],K[i,j]*S)
np.save('tools/pianta/etichette.npy',L)
out={}
for i,k in enumerate(nomi):
    m=(L==i).astype(np.uint8)
    cs,_=cv2.findContours(m,cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_NONE)
    c=max(cs,key=cv2.contourArea)
    ap=cv2.approxPolyDP(c,1.5,True)[:,0,:]*S
    dist=cv2.distanceTransform(np.pad(m,1),cv2.DIST_L2,5)[1:-1,1:-1]*S
    # posti: massimi della distanza, distanti fra loro
    posti=[]; dd=dist.copy()
    passo=135.0
    for n in range(9):
        y,x=np.unravel_index(dd.argmax(),dd.shape)
        if dd[y,x]<55: break
        posti.append([int(x*S),int(y*S)])
        yy,xx=np.ogrid[:MH,:MW]
        dd[((yy-y)**2+(xx-x)**2)*S*S<passo**2]=0
    cy,cx=np.unravel_index(dist.argmax(),dist.shape)
    out[k]={'poly':ap.tolist(),'c':[int(cx*S),int(cy*S)],'r':float(dist.max()),'posti':posti,'area':int(m.sum()*S*S)}
    print(k, tipi[k], 'raggio',int(dist.max()),'posti',len(posti),'area',int(m.sum()*S*S/1000))
json.dump(out,open('assets/pianta3d.json','w'))
