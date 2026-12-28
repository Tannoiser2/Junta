import json, numpy as np, sys
from PIL import Image, ImageDraw
d=json.load(open('tools/pianta/partenza.json')); W,H=d['W'],d['H']; nomi=d['nomi']
g=np.array([list(map(int,l.split())) for l in open(sys.argv[1]).read().strip().split('\n')])
cols={'pc':(200,60,50),'quartiere':(90,170,80),'classe':(230,200,70),'baraccopoli':(140,90,170),'sobborgo':(230,150,80),'caserma':(40,120,90),'porto':(60,150,150),'ambasciata':(80,190,220),'polizia':(50,80,200)}
mare=np.array(d['mare'])
im=Image.new('RGB',(W*8,H*8)); dr=ImageDraw.Draw(im)
for y in range(H):
    for x in range(W):
        v=g[y,x]
        c=(70,90,60) if v==32 else ((30,70,140) if mare[y,x] else (25,25,25)) if v==33 else cols[d['tipi'][nomi[v]]]
        if v<32: c=tuple(min(255,int(k*(0.7+0.3*((v*37)%7)/6))) for k in c)
        dr.rectangle([x*8,y*8,x*8+7,y*8+7],fill=c)
for i,k in enumerate(nomi):
    ys,xs=np.nonzero(g==i)
    if len(xs): dr.text((xs.mean()*8-8,ys.mean()*8-4),k,fill=(255,255,255))
    else: print('SPARITA',k)
im.save(sys.argv[2])
