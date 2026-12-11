#!/usr/bin/env python3
"""Dai disegni delle unità (Immagini 2D) ai meeple 3D: scontorna ogni figura (rembg), tiene il pezzo più grande,
allarga i colori oltre il bordo (così lo spessore non mostra il bianco dello sfondo), salva la texture e la sagoma
(poligono semplificato) che Godot estrude in un meeple spesso.
Uso: tools/prepara_meeple.py <cartella Immagini 2D>"""
import glob, json, os, sys
import cv2
import numpy as np
from PIL import Image
from rembg import remove, new_session

SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'img', 'meeple')
os.makedirs(OUT, exist_ok=True)
TIPI = {'01': 'brigata1', '02': 'brigata2', '03': 'brigata3', '04': 'polizia', '05': 'guardia', '06': 'paracadutisti',
        '07': 'marines', '08': 'studenti', '09': 'rivoltosi', '10': 'dimostranti', '11': 'scioperanti', '12': 'milizia',
        '13': 'lega', '14': 'guardie_banca'}
ALTEZZA = 384
s = new_session('u2net')
sagome = {}
for k, (sotto, suff) in enumerate([('', 'a'), ('Varianti', 'b'), ('Prime versioni', 'c')]):
    for f in sorted(glob.glob(os.path.join(SRC, sotto, '*.png'))):
        num = os.path.basename(f)[:2]
        if num not in TIPI:
            continue
        nome = '%s_%s' % (TIPI[num], suff)
        im = Image.open(f).convert('RGB')
        o = np.array(remove(im, session=s))
        al = (o[..., 3] > 128).astype(np.uint8)
        n, lab, st, _ = cv2.connectedComponentsWithStats(al, 8)
        if n > 1:
            kk = 1 + np.argmax(st[1:, cv2.CC_STAT_AREA])
            al = (lab == kk).astype(np.uint8)
        # niente buchi interni (lo spessore deve essere pieno)
        cs, _ = cv2.findContours(al, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
        c = max(cs, key=cv2.contourArea)
        piena = np.zeros_like(al)
        cv2.drawContours(piena, [c], -1, 1, -1)
        x, y, w, h = cv2.boundingRect(c)
        rgb = np.array(im)[y:y + h, x:x + w].copy()
        m = piena[y:y + h, x:x + w]
        # i colori sconfinano fuori dalla sagoma (per i bordi del poligono semplificato e per lo spessore)
        fuori = (m == 0).astype(np.uint8) * 255
        rgb = cv2.inpaint(rgb, fuori, 9, cv2.INPAINT_TELEA)
        sc = ALTEZZA / h
        W2 = max(8, round(w * sc))
        tex = Image.fromarray(rgb).resize((W2, ALTEZZA), Image.LANCZOS)
        tex.save(os.path.join(OUT, nome + '.webp'), 'WEBP', quality=86, method=4)
        # sagoma: contorno un filo più interno, semplificato
        mm = cv2.erode(m, np.ones((3, 3), np.uint8))
        cs2, _ = cv2.findContours(mm, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
        c2 = max(cs2, key=cv2.contourArea)
        ap = cv2.approxPolyDP(c2, 0.006 * h, True)[:, 0, :]
        poli = [[round(float(px) / w, 4), round(float(py) / h, 4)] for px, py in ap]
        sagome[nome] = {'r': round(w / h, 4), 'p': poli}
        print(nome, len(poli), 'punti', W2, 'x', ALTEZZA)
json.dump(sagome, open(os.path.join(OUT, 'sagome.json'), 'w'), separators=(',', ':'))
print(len(sagome), 'meeple')
