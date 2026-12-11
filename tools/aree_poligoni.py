"""Ricava i contorni delle aree dalla mappa (watershed a partire dai punti delle aree in dati.gd)
e scrive assets/aree_poligoni.json. Uso: python3 tools/aree_poligoni.py"""
import os
Q = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
import re, json, cv2, numpy as np
s=open(os.path.join(Q, 'scripts', 'dati.gd')).read()
aree={}
for m in re.finditer(r'"(\w+)": \{"n": "([^"]+)", "t": "(\w+)", "p": \[(\d+), (\d+)\], "s": (\[\[.*?\]\])\}', s):
    aree[m.group(1)]={'p':(int(m.group(4)),int(m.group(5))),'s':json.loads(m.group(6))}
print(len(aree))
im=cv2.imread(os.path.join(Q, 'assets', 'img', 'mappa.webp'))
K=0.5
sm=cv2.resize(im,None,fx=K,fy=K,interpolation=cv2.INTER_AREA)
h,w=sm.shape[:2]
mk=np.zeros((h,w),np.int32)
nomi=list(aree)
for i,a in enumerate(nomi):
    for x,y in [aree[a]['p']]+aree[a]['s']:
        cv2.circle(mk,(int(x*K),int(y*K)),6,i+2,-1)
# fuori: bordo immagine e mare
hsv=cv2.cvtColor(sm,cv2.COLOR_BGR2HSV)
mare=((hsv[...,0]>80)&(hsv[...,0]<110)&(hsv[...,1]>70)).astype(np.uint8)
mare=cv2.erode(mare,np.ones((15,15),np.uint8))
mk[(mare>0)&(mk==0)]=1
for x,y in [(3500,700),(3600,1300),(3300,2400),(3550,2000),(3700,400),(3150,280),(3400,1000),(3350,1700),(600,1200),(500,600),(700,2200),(300,1800),(2600,2560),(900,300),(400,2400),(3000,2500)]:
    cv2.circle(mk,(int(x*K),int(y*K)),10,1,-1)
mk[:12,:]=1;mk[-12:,:]=1;mk[:,:12]=1;mk[:,-12:]=1
sm2=cv2.bilateralFilter(sm,9,60,9)
cv2.watershed(sm2,mk)

out = {}
for i, a in enumerate(nomi):
    m = (mk == i + 2).astype(np.uint8)
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
    cs, _ = cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    c = max(cs, key=cv2.contourArea)
    ap = cv2.approxPolyDP(c, 2.5, True)[:, 0, :]
    out[a] = [[int(x / K), int(y / K)] for x, y in ap]
json.dump(out, open(os.path.join(Q, 'assets', 'aree_poligoni.json'), 'w'), separators=(',', ':'))
print(len(out), 'aree')
