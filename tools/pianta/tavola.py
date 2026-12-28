# Il tabellone 3D della città nuova: sopra la mappa originale (che resta per tracciati, carte e mare)
# dipinge la città ricucita: terreno per tipo d'area, strade sui confini, bordi colorati come nel gioco,
# cartellini coi nomi; poi calcola dove vanno edifici e monumenti (fascia lungo le strade, lontano dai posti).
import json, math, random, numpy as np, cv2
from PIL import Image, ImageDraw, ImageFont, ImageFilter

random.seed(7); np.random.seed(7)
d = json.load(open('tools/pianta/partenza.json')); nomi = d['nomi']; tipi = d['tipi']
P = json.load(open('assets/pianta3d.json')); P.pop('_edifici', None)
L = np.load('tools/pianta/etichette.npy')     # 1 px = 4 px della mappa
S = 4
MW, MH = 3861, 2599
nomi_lunghi = {}
import re
src = open('scripts/dati.gd').read()
for k, n in re.findall(r'"(\w+)": \{"n": "([^"]+)"', src):
    nomi_lunghi[k] = n

# etichette a piena risoluzione (bordi morbidi a maggioranza già fatti a 1/4)
Lf = cv2.resize(L.astype(np.uint8), (L.shape[1] * S, L.shape[0] * S), interpolation=cv2.INTER_NEAREST)[:MH, :MW]
citta = Lf < 32

base = np.array(Image.open('assets/img/mappa.webp').convert('RGB')).astype(np.float32)
H0, W0 = base.shape[:2]
assert (W0, H0) == (MW, MH), (W0, H0)

# terreno per tipo (toni caldi, non saturi)
TERRA = {
    'pc': (205, 192, 168), 'quartiere': (196, 178, 150), 'classe': (205, 184, 140), 'baraccopoli': (168, 140, 108),
    'sobborgo': (150, 160, 105), 'caserma': (158, 150, 112), 'porto': (150, 152, 150), 'ambasciata': (130, 160, 100),
    'polizia': (180, 175, 165)}
BORDO = {
    'pc': (196, 40, 32), 'quartiere': (70, 160, 60), 'classe': (235, 200, 40), 'baraccopoli': (130, 70, 170),
    'sobborgo': (235, 140, 50), 'caserma': (20, 110, 80), 'porto': (30, 140, 140), 'ambasciata': (60, 190, 230),
    'polizia': (40, 70, 200)}
rumore = cv2.GaussianBlur(np.random.rand(MH // 2, MW // 2).astype(np.float32), (0, 0), 1.2)
rumore = cv2.resize(rumore, (MW, MH))
rumore2 = cv2.resize(cv2.GaussianBlur(np.random.rand(MH // 16, MW // 16).astype(np.float32), (0, 0), 1.0), (MW, MH))
img = base.copy()
for i, k in enumerate(nomi):
    m = Lf == i
    c = np.array(TERRA[tipi[k]], np.float32)
    img[m] = c * (0.88 + 0.16 * rumore[m, None] + 0.08 * rumore2[m, None])

# strade: i confini fra aree diverse (e col resto) diventano vie lastricate
conf = np.zeros((MH, MW), np.uint8)
conf[:, 1:] |= (Lf[:, 1:] != Lf[:, :-1]).astype(np.uint8)
conf[1:, :] |= (Lf[1:, :] != Lf[:-1, :]).astype(np.uint8)
conf &= cv2.dilate(citta.astype(np.uint8), np.ones((3, 3), np.uint8))
dist_conf = cv2.distanceTransform((1 - conf).astype(np.uint8), cv2.DIST_L2, 5)
strada = (dist_conf < 15) & cv2.dilate(citta.astype(np.uint8), np.ones((5, 5), np.uint8)).astype(bool)
marciapiede = (dist_conf >= 15) & (dist_conf < 22) & citta
asf = np.array((112, 106, 98), np.float32)
img[strada] = asf * (0.9 + 0.15 * rumore[strada, None])
img[marciapiede] = np.array((188, 180, 166), np.float32) * (0.95 + 0.08 * rumore[marciapiede, None])
# mezzeria tratteggiata
mezz = (dist_conf < 1.6) & strada
yy, xx = np.nonzero(mezz)
tratto = ((xx + yy) // 28) % 2 == 0
img[yy[tratto], xx[tratto]] = (210, 200, 170)

# bordo colorato dentro ogni area, come i confini del tabellone originale
for i, k in enumerate(nomi):
    m = (Lf == i).astype(np.uint8)
    di = cv2.distanceTransform(m, cv2.DIST_L2, 5)
    b = (di >= 22) & (di < 31)
    c = np.array(BORDO[tipi[k]], np.float32)
    img[b] = img[b] * 0.25 + c * 0.75

# ombra morbida della città sul tabellone e cornice
img = np.clip(img, 0, 255).astype(np.uint8)
im = Image.fromarray(img)
dr = ImageDraw.Draw(im)
font = ImageFont.truetype('assets/font/SpecialElite-Regular.ttf', 30)
font2 = ImageFont.truetype('assets/font/SpecialElite-Regular.ttf', 25)

def a_capo(testo, f, larg):
    parole = testo.split(); righe = []; r = ''
    for p in parole:
        t = (r + ' ' + p).strip()
        if dr.textlength(t, font=f) > larg and r:
            righe.append(r); r = p
        else:
            r = t
    righe.append(r)
    return righe

cartellini = {}
for i, k in enumerate(nomi):
    a = P[k]
    m = (Lf == i).astype(np.uint8)
    di = cv2.distanceTransform(m, cv2.DIST_L2, 5)
    # posto del cartellino: lontano dai posti delle pedine e dai bordi
    cand = np.zeros_like(di)
    f = font if a['area'] > 110000 else font2
    righe = a_capo(nomi_lunghi[k], f, 230)
    lw = max(dr.textlength(r, font=f) for r in righe) + 24
    lh = len(righe) * (f.size + 6) + 16
    best = None; bv = -1e9
    cx0, cy0 = a['c']
    for marg in (30, 16, 4):
        hx, hy = int(lw / 2) + marg, int(lh / 2) + marg
        for y in range(hy, MH - hy, 8):
            for x in range(hx, MW - hx, 8):
                if Lf[y, x] != i:
                    continue
                if not all(Lf[yy, xx] == i for yy in (y - hy, y, y + hy) for xx in (x - hx, x, x + hx)):
                    continue
                # il cartellino verso il bordo: il centro resta alle pedine
                v = math.hypot(x - cx0, y - cy0) - abs(y - cy0) * 0.3
                if v > bv:
                    bv = v; best = (x, y)
        if best is not None:
            break
    if best is None:
        best = tuple(a['c'])
    x0, y0 = best[0] - lw / 2, best[1] - lh / 2
    # foglietto di carta con l'ombra
    dr.rectangle([x0 + 6, y0 + 6, x0 + lw + 6, y0 + lh + 6], fill=(60, 50, 40))
    dr.rectangle([x0, y0, x0 + lw, y0 + lh], fill=(244, 238, 222), outline=(120, 105, 85), width=2)
    for j, r in enumerate(righe):
        tw = dr.textlength(r, font=f)
        dr.text((best[0] - tw / 2, y0 + 10 + j * (f.size + 6)), r, font=f, fill=(40, 32, 26))
    cartellini[k] = [int(x0), int(y0), int(lw), int(lh)]
im.save('assets/img/tavola3d.webp', 'WEBP', quality=90)
for i, k in enumerate(nomi):
    m = (L == i).astype(np.uint8)
    cx, cy, cw, ch = cartellini[k]
    m[max(0, (cy - 50) // S):(cy + ch + 50) // S, max(0, (cx - 50) // S):(cx + cw + 50) // S] = 0
    dist = cv2.distanceTransform(np.pad(m, 1), cv2.DIST_L2, 5)[1:-1, 1:-1] * S
    posti = []; dd = dist.copy()
    yy, xx = np.ogrid[:dd.shape[0], :dd.shape[1]]
    for n in range(9):
        y, x = np.unravel_index(dd.argmax(), dd.shape)
        if dd[y, x] < 46: break
        posti.append([int(x * S), int(y * S)])
        dd[((yy - y) ** 2 + (xx - x) ** 2) * S * S < 108.0 ** 2] = 0
    if posti:
        P[k]['posti'] = posti
        P[k]['c'] = posti[0]
im.resize((MW // 3, MH // 3)).save('/tmp/f/tavola3d.jpg', quality=85)

# ------------------------------------------------------------------ edifici: fascia lungo le strade
def libero_da_pedine(k, x, y, r):
    marg = 42 if tipi[k] == 'baraccopoli' else 64
    for q in P[k]['posti'][:4]:
        if math.hypot(x - q[0], y - q[1]) < marg + r:
            return False
    cx, cy, cw, ch = cartellini[k]
    if cx - r - 10 < x < cx + cw + r + 10 and cy - r - 10 < y < cy + ch + r + 10:
        return False
    return True

edifici = []
gx, gy = np.gradient(dist_conf)
for i, k in enumerate(nomi):
    t = tipi[k]
    m = (Lf == i).astype(np.uint8)
    di = cv2.distanceTransform(m, cv2.DIST_L2, 5)
    passo = {'baraccopoli': 30, 'classe': 40, 'sobborgo': 52, 'quartiere': 44, 'pc': 46, 'caserma': 52, 'porto': 52, 'ambasciata': 50, 'polizia': 44}[t]
    fila = (38, 9999)
    ys, xs = np.nonzero(((di > fila[0]) & (di < fila[1]))[::passo // 2, ::passo // 2])
    usati = []
    pts = list(zip(xs * (passo // 2), ys * (passo // 2)))
    random.shuffle(pts)
    for x, y in pts:
        if any(math.hypot(x - u[0], y - u[1]) < passo for u in usati):
            continue
        r = passo * 0.45
        if not libero_da_pedine(k, x, y, r):
            continue
        usati.append((x, y))
        # la facciata guarda la strada più vicina
        ang = math.atan2(gy[y, x], gx[y, x])
        edifici.append([k, int(x), int(y), round(ang, 3)])
print('edifici', len(edifici))
json.dump({'edifici': edifici, 'cartellini': cartellini}, open('tools/pianta/edifici.json', 'w'))
P2 = P
for k in P2:
    P2[k]['cart'] = cartellini[k]
P2['_edifici'] = edifici
json.dump(P2, open('assets/pianta3d.json', 'w'))
