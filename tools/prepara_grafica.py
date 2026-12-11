#!/usr/bin/env python3
"""Prepara la grafica di Junta a partire dal materiale originale (cartella Desktop/Ludoteca/Junta).

Uso:  python3 tools/prepara_grafica.py <cartella materiale> <cartella immagini del modulo TTS> <Mappa_Junta.pdf>

Produce in assets/img:
  mappa.webp              il tabellone italiano (PDF di Stefano, testi sopra la mappa originale)
  carte/<id>.webp         le 64 carte politiche italiane, ritagliate da «Carte Junta.pdf»
  ruoli/<id>.webp         le carte degli incarichi tradotte in italiano (fronte e lato «Ribelle»)
  pedine/<id>.webp        le pedine originali con il nome in italiano
  famiglie/<n>.webp       gli stemmi delle sette famiglie
  soldi/<1|2|3>.webp      le banconote
  luoghi/<id>.webp        le carte locazione (Banca, Quartier Generale, Casa, Amante, Night Club)
"""
import json
import os
import subprocess
import sys
import tempfile

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

Image.MAX_IMAGE_PIXELS = None
RADICE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(RADICE, 'assets', 'img')
FONT = os.path.join(RADICE, 'assets', 'font')

# ordine delle carte nel PDF italiano: pagina -> 10 carte (due righe da cinque)
ORDINE = [
    ['ass_straniero', 'ass_ministro', 'ass_monarchico', 'ass_paparazzo', 'ass_professionista',
     'ass_psicotico', 'ass_scassinatore', 'cor_assassino', 'cor_conflitto', 'cor_brigata1'],
    ['cor_polizia', 'cor_brigata2', 'cor_brigata3', 'gol_milizia', 'gol_dimostranti',
     'gol_portuali', 'gol_generale', 'gol_elicottero', 'gol_lega', 'gol_banca'],
    ['gol_baraccopoli', 'gol_festival', 'gol_studenti', 'gol_onu', 'ev_budget',
     'ev_festa', 'ev_coalizione', 'ev_riforme', 'ev_chiesa', 'ev_agricoltori'],
    ['ev_armamenti', 'ev_corrente', 'ev_competenza', 'ev_erede', 'ev_riconteggio',
     'ev_spia', 'ev_volantinaggio', 'ev_recesso', 'inf_banchieri', 'inf_cristiani'],
    ['inf_conservatori', 'inf_contadini', 'inf_sindacato', 'inf_monarchici', 'inf_radicali',
     'inf_voto_truccato', 'inf_socialisti', 'inf_studenti', 'inf_chiesa', 'inf_professori'],
    ['don_1', 'don_2', 'don_3', 'don_4', 'voto_anarchici',
     'voto_comunisti', 'voto_agricoltori', 'voto_cimiteri', 'voto_multipli', 'voto_rifugiati'],
    ['voto_generali', 'voto_mercato', 'voto_classe_media', 'ass_dilettante', None,
     None, None, None, None, None],
]


def font(nome, dim):
    return ImageFont.truetype(os.path.join(FONT, nome), dim)


def salva(im, percorso, q=86):
    os.makedirs(os.path.dirname(percorso), exist_ok=True)
    im.save(percorso, 'WEBP', quality=q, method=4)


# ------------------------------------------------------------------ mappa
def mappa(pdf):
    with tempfile.TemporaryDirectory() as t:
        subprocess.run(['pdftoppm', '-r', '110', '-png', '-singlefile', pdf, os.path.join(t, 'm')], check=True)
        im = Image.open(os.path.join(t, 'm.png')).convert('RGB')
    print('mappa', im.size)
    salva(im, os.path.join(OUT, 'mappa.webp'), 88)
    piccola = im.resize((im.width // 3, im.height // 3), Image.LANCZOS)
    salva(piccola, os.path.join(OUT, 'mappa_piccola.webp'), 82)
    # posizioni delle etichette (servono per sistemare le aree)
    with tempfile.TemporaryDirectory() as t:
        h = os.path.join(t, 'b.html')
        subprocess.run(['pdftotext', '-bbox-layout', pdf, h], check=True)
        testo = open(h, encoding='utf-8').read()
    import re
    sc = 110 / 72
    righe = []
    for m in re.finditer(r'<line xMin="([\d.]+)" yMin="([\d.]+)" xMax="([\d.]+)" yMax="([\d.]+)">(.*?)</line>', testo, re.S):
        parole = ' '.join(re.findall(r'>([^<]+)</word>', m.group(5)))
        x0, y0, x1, y1 = (float(m.group(i)) * sc for i in range(1, 5))
        righe.append({'t': parole, 'x': round((x0 + x1) / 2), 'y': round((y0 + y1) / 2)})
    json.dump(righe, open(os.path.join(RADICE, 'sorgenti', 'etichette_mappa.json'), 'w'), ensure_ascii=False, indent=0)


# ------------------------------------------------------------------ carte politiche
def carte(pdf):
    with tempfile.TemporaryDirectory() as t:
        subprocess.run(['pdftoppm', '-r', '200', '-png', pdf, os.path.join(t, 'p')], check=True)
        pagine = sorted(f for f in os.listdir(t) if f.endswith('.png'))
        for np_, f in enumerate(pagine):
            im = Image.open(os.path.join(t, f)).convert('RGB')
            sx = im.width / 2924
            x0, x1, y0, y1 = 85 * sx, 2842 * sx, 177 * sx, 1890 * sx
            w, h = (x1 - x0) / 5, (y1 - y0) / 2
            for k, cid in enumerate(ORDINE[np_]):
                if not cid:
                    continue
                r, c = divmod(k, 5)
                cr = im.crop((round(x0 + c * w) + 2, round(y0 + r * h) + 2, round(x0 + (c + 1) * w) - 2, round(y0 + (r + 1) * h) - 2))
                cr = cr.resize((420, round(420 * cr.height / cr.width)), Image.LANCZOS)
                salva(arrotonda(cr), os.path.join(OUT, 'carte', cid + '.webp'))
    print('carte fatte')


def arrotonda(im, r=26):
    m = Image.new('L', im.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, im.width - 1, im.height - 1), r, fill=255)
    o = im.convert('RGBA')
    o.putalpha(m)
    return o


# ------------------------------------------------------------------ ruoli (traduzione delle carte inglesi)
RUOLI = [
    ('presidente', 'Presidente', ['Controlla la Guardia Presidenziale.', 'Riceve gli aiuti allo sviluppo.', 'Assegna gli incarichi.', 'Propone il Bilancio.']),
    ('ministro', 'Ministro degli Interni', ['Controlla la Polizia.', 'Può far occupare il Parlamento dalla Polizia per imporre il Bilancio.', 'Nella fase 6 può ordinare alla Squadra della Morte un assassinio.']),
    ('ammiraglio', 'Ammiraglio', ['Controlla i Marines e può sparare con la Cannoniera.']),
    ('aviazione', 'Comandante dell’Aviazione', ['Controlla i Paracadutisti e può ordinare gli Attacchi aerei.']),
    ('generale1', 'Generale della Prima Brigata', ['Controlla la Prima Brigata dell’Esercito.']),
    ('generale2', 'Generale della Seconda Brigata', ['Controlla la Seconda Brigata dell’Esercito.']),
    ('generale3', 'Generale della Terza Brigata', ['Controlla la Terza Brigata dell’Esercito.']),
    ('primo_ribelle', 'Leader dei Ribelli', []),
]


def cancella_testo(arr, box, cond):
    """Toglie le scritte dentro box (x0,y0,x1,y1) ricostruendo lo sfondo (inpainting)."""
    x0, y0, x1, y1 = box
    zona = arr[y0:y1, x0:x1]
    mask = cond(zona).astype(np.uint8) * 255
    mask = cv2.dilate(mask, np.ones((5, 5), np.uint8), iterations=2)
    arr[y0:y1, x0:x1] = cv2.inpaint(zona, mask, 7, cv2.INPAINT_TELEA)


def testo_adattato(d, box, righe_testo, fnome, dim, colore, bordo=None, centro=True, interl=1.12):
    x0, y0, x1, y1 = box
    while dim > 10:
        f = font(fnome, dim)
        righe = []
        for par in righe_testo:
            parole = par.split()
            r = ''
            for p in parole:
                prova = (r + ' ' + p).strip()
                if d.textlength(prova, font=f) <= (x1 - x0):
                    r = prova
                else:
                    if r:
                        righe.append(r)
                    r = p
            righe.append(r)
        alt = len(righe) * dim * interl
        if alt <= (y1 - y0) and all(d.textlength(r, font=f) <= (x1 - x0) for r in righe):
            break
        dim -= 2
    y = y0 + ((y1 - y0) - alt) / 2 if centro else y0
    for r in righe:
        w = d.textlength(r, font=f)
        x = x0 + ((x1 - x0) - w) / 2 if centro else x0
        if bordo:
            d.text((x, y), r, font=f, fill=colore, stroke_width=max(2, dim // 9), stroke_fill=bordo)
        else:
            d.text((x, y), r, font=f, fill=colore)
        y += dim * interl


def carta_di_carta(im, box, alfa=238):
    """Un foglietto color pergamena (come il fondo delle carte) sopra il testo inglese."""
    over = Image.new('RGBA', im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(over)
    d.rounded_rectangle(box, 10, fill=(238, 230, 212, alfa), outline=(150, 130, 105, 200), width=2)
    over = over.filter(ImageFilter.GaussianBlur(0.6))
    return Image.alpha_composite(im.convert('RGBA'), over)


ZONE = {'presidente': (18, 160, 350, 425), 'ministro': (18, 160, 318, 600), 'primo_ribelle': (18, 150, 482, 240)}


def ruoli(tts):
    fronte = Image.open(os.path.join(tts, 'httpimgurcomLcPZJ8Mpng.jpg')).convert('RGB')
    retro = Image.open(os.path.join(tts, 'httpimgurcomkoP2x6hpng.jpg')).convert('RGB')
    W, H = 500, 778
    for i, (rid, titolo, testo) in enumerate(RUOLI):
        for lato, foglio in (('', fronte), ('_ribelle', retro)):
            c = np.array(foglio.crop((i * W, 0, (i + 1) * W, H)))
            cancella_testo(c, (118, 20, 488, 175), lambda z: ((z[..., 0] > 150) & (z[..., 1] > 140) & (z[..., 2] < 120)) | (z.sum(-1) < 170))
            im = Image.fromarray(c).convert('RGBA')
            ribelle = lato == '_ribelle'
            zona = ZONE.get(rid, (18, 160, 482, 280 if ribelle else 238))
            if rid == 'primo_ribelle':
                testo = ['Va al giocatore che dà inizio al Golpe nel round in corso.']
            im = carta_di_carta(im, zona)
            d = ImageDraw.Draw(im)
            testo_adattato(d, (150, 28, 480, 160), [titolo], 'AlfaSlabOne-Regular.ttf', 40, (250, 228, 60), (40, 30, 20))
            x0, y0, x1, y1 = zona
            if ribelle:
                testo_adattato(d, (x0 + 10, y0 + 6, x1 - 10, y0 + 44), ['RIBELLE'], 'AlfaSlabOne-Regular.ttf', 32, (200, 30, 25), (250, 240, 220))
                y0 += 44
            righe = ['\u2022 ' + t for t in testo] if len(testo) > 1 else testo
            testo_adattato(d, (x0 + 14, y0 + 10, x1 - 12, y1 - 8), righe, 'SourceSans3.ttf', 30, (45, 40, 36), centro=False, interl=1.16)
            im = im.convert('RGB').resize((420, round(420 * H / W)), Image.LANCZOS)
            salva(arrotonda(im), os.path.join(OUT, 'ruoli', rid + lato + '.webp'))
            if rid in ('presidente', 'primo_ribelle'):
                break
    print('ruoli fatti')


# ------------------------------------------------------------------ pedine
PEDINE = [
    ('brigata1', 'httpiimgurcomCCqdVlNpng.png', 'Prima Brigata'),
    ('brigata2', 'httpsimgurcomiaO2tCSpng.png', 'Seconda Brigata'),
    ('brigata3', 'httpsimgurcomEobNmNEpng.png', 'Terza Brigata'),
    ('polizia', 'httpsimgurcomsBRSViCpng.png', 'Polizia'),
    ('guardia', 'httpsimgurcomxNw6KYwpng.png', 'Guardia Pres.'),
    ('paracadutisti', 'httpsimgurcomFeslnc6png.png', 'Paracadutisti'),
    ('marines', 'httpsimgurcomSdRDHLQpng.png', 'Marines'),
    ('attacco_aereo', 'httpsimgurcomrxxAnwepng.png', 'Attacco aereo'),
    ('studenti', 'httpsimgurcomHYb07lFpng.png', 'Studenti'),
    ('rivoltosi', 'httpsimgurcomWmorMSHpng.png', 'Rivoltosi'),
    ('dimostranti', 'httpsimgurcomisPhZUNpng.png', 'Dimostranti'),
    ('guardie_banca', 'httpsimgurcomgUs7ySEpng.png', 'Guardie Banca'),
    ('milizia', 'httpsimgurcomrApZMgbpng.png', 'Milizia Cristiana'),
    ('lega', 'httpsimgurcom806hi2Dpng.png', 'Lega di Difesa'),
]


def pedina_tradotta(src, nome, tinta=None):
    im = Image.open(src).convert('RGBA')
    im = im.resize((400, 400), Image.LANCZOS)
    a = np.array(im)
    rgb = np.ascontiguousarray(a[..., :3])
    # fascia colorata in basso: le scritte sono bianche
    cancella_testo(rgb, (30, 256, 370, 345), lambda z: (z.mean(-1) > np.median(z.mean(-1)) + 35))
    if tinta is not None:
        hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV)
        band = np.zeros(hsv.shape[:2], bool)
        band[256:400] = True
        sat = hsv[..., 1] > 60
        hsv[band & sat, 0] = tinta
        rgb = cv2.cvtColor(hsv, cv2.COLOR_HSV2RGB)
    a[..., :3] = rgb
    out = Image.fromarray(a)
    d = ImageDraw.Draw(out)
    testo_adattato(d, (62, 262, 338, 336), [nome], 'Oswald.ttf', 46, (255, 255, 255), (30, 30, 30), interl=1.0)
    return out


def pedine(tts):
    for pid, f, nome in PEDINE:
        salva(pedina_tradotta(os.path.join(tts, f), nome), os.path.join(OUT, 'pedine', pid + '.webp'))
    # scioperanti: i rivoltosi con la fascia arancione
    salva(pedina_tradotta(os.path.join(tts, 'httpsimgurcomWmorMSHpng.png'), 'Scioperanti', tinta=14), os.path.join(OUT, 'pedine', 'scioperanti.webp'))
    # cannoniera ed elicottero: disegnati nello stesso stile (fondo crema, fascia e cerchio del valore)
    for pid, nome, val, col in (('cannoniera', 'Cannoniera', '3', (70, 90, 110)), ('elicottero', 'Elicottero', '1', (80, 110, 70))):
        im = Image.open(os.path.join(tts, 'httpsimgurcomrxxAnwepng.png')).convert('RGBA').resize((400, 400), Image.LANCZOS)
        a = np.array(im)
        rgb = np.ascontiguousarray(a[..., :3])
        cancella_testo(rgb, (30, 256, 370, 345), lambda z: (z.mean(-1) > np.median(z.mean(-1)) + 35))
        # via il razzo: copro con il colore crema dello sfondo
        crema = tuple(int(x) for x in rgb[60, 200])
        cv2.rectangle(rgb, (20, 20), (380, 254), crema, -1)
        a[..., :3] = rgb
        out = Image.fromarray(a)
        d = ImageDraw.Draw(out)
        disegna_mezzo(d, pid)
        d.ellipse((246, 150, 330, 234), fill=(250, 248, 240), outline=(60, 60, 60), width=5)
        f = font('Oswald.ttf', 52)
        d.text((288, 190), val, font=f, fill=(40, 40, 40), anchor='mm')
        testo_adattato(d, (62, 262, 338, 336), [nome], 'Oswald.ttf', 46, (255, 255, 255), (30, 30, 30), interl=1.0)
        m = Image.new('L', out.size, 0)
        ImageDraw.Draw(m).ellipse((6, 6, 394, 394), fill=255)
        out.putalpha(Image.fromarray(np.minimum(np.array(m), np.array(out.split()[3]))))
        salva(out, os.path.join(OUT, 'pedine', pid + '.webp'))
    # stemmi delle famiglie
    stemmi = [('sigaro', 'httpimgurcomQFfmHUFpng.png'), ('automobile', 'httpimgurcomzGzE3S8png.png'), ('orologio', 'httpimgurcomwBtaMdepng.png'),
              ('bicchiere', 'httpimgurcomO4707ripng.png'), ('diamante', 'httpimgurcomwsIU3Vypng.png'), ('occhiali', 'httpimgurcomqUfnWRVpng.png'),
              ('piume', 'httpimgurcom472JvNDpng.png')]
    for n, f in stemmi:
        im = Image.open(os.path.join(tts, f)).convert('RGBA').resize((256, 256), Image.LANCZOS)
        salva(im, os.path.join(OUT, 'famiglie', n + '.webp'))
    print('pedine fatte')


def disegna_mezzo(d, pid):
    g = (70, 70, 70)
    if pid == 'cannoniera':
        d.polygon([(70, 200), (330, 200), (300, 240), (100, 240)], fill=(95, 105, 115), outline=g)
        d.rectangle((150, 160, 240, 200), fill=(120, 130, 140), outline=g)
        d.rectangle((180, 130, 215, 160), fill=(110, 120, 130), outline=g)
        d.line((240, 175, 320, 160), fill=g, width=9)
        d.line((150, 180, 85, 170), fill=g, width=7)
        d.line((60, 248, 340, 248), fill=(90, 140, 170), width=6)
    else:
        d.ellipse((110, 150, 250, 220), fill=(95, 120, 80), outline=g, width=3)
        d.rectangle((240, 175, 330, 190), fill=(95, 120, 80), outline=g)
        d.line((330, 160, 330, 205), fill=g, width=6)
        d.line((90, 128, 280, 128), fill=g, width=7)
        d.line((180, 128, 180, 150), fill=g, width=7)
        d.ellipse((130, 160, 175, 195), fill=(170, 210, 230), outline=g, width=2)
        d.line((140, 222, 120, 240), fill=g, width=5)
        d.line((220, 222, 240, 240), fill=g, width=5)
        d.line((100, 240, 260, 240), fill=g, width=5)


# ------------------------------------------------------------------ banconote e carte locazione
def soldi(tts):
    a = Image.open(os.path.join(tts, 'httpsimgurcombylB6bGpng.png')).convert('RGB')
    b = Image.open(os.path.join(tts, 'httpsimgurcomnsaizIupng.png')).convert('RGB')
    W, H = 300, 583
    for n, foglio, k in ((1, a, 0), (2, b, 0), (3, b, 32)):
        r, c = divmod(k, 10)
        cr = foglio.crop((c * W, r * H, (c + 1) * W, (r + 1) * H)).rotate(90, expand=True)
        cr = cr.resize((360, round(360 * cr.height / cr.width)), Image.LANCZOS)
        salva(arrotonda(cr, 14), os.path.join(OUT, 'soldi', '%d.webp' % n))
    print('banconote fatte')


LUOGHI = [('banca', 'Banca', (1790, 1000, 2110, 1400)), ('qg', 'Quartier Generale', (600, 1500, 1060, 2020)),
          ('casa', 'Casa', (2330, 1080, 2740, 1500)), ('amante', 'Amante', (3180, 880, 3600, 1220)),
          ('nightclub', 'Night Club', (3270, 140, 3840, 660)), ('esilio', 'Esilio', (2110, 590, 2440, 880))]


def luoghi():
    m = Image.open(os.path.join(OUT, 'mappa.webp')).convert('RGB')
    for lid, nome, box in LUOGHI:
        W, H = 420, 600
        fondo = Image.new('RGB', (W, H), (236, 226, 200))
        cr = m.crop(box)
        s = max(W / cr.width, H / cr.height)
        cr = cr.resize((round(cr.width * s) + 1, round(cr.height * s) + 1), Image.LANCZOS)
        cr = cr.crop(((cr.width - W) // 2, (cr.height - H) // 2, (cr.width - W) // 2 + W, (cr.height - H) // 2 + H))
        fondo.paste(cr, (0, 0))
        d = ImageDraw.Draw(fondo)
        # cartellino di carta come quelli del tabellone
        d.rectangle((30, H - 170, W - 30, H - 70), fill=(250, 248, 240), outline=(180, 170, 150), width=2)
        d.rectangle((W // 2 - 50, H - 182, W // 2 + 50, H - 160), fill=(235, 230, 200))
        testo_adattato(d, (44, H - 160, W - 44, H - 80), [nome], 'SpecialElite-Regular.ttf', 54, (30, 30, 30))
        d.rectangle((0, 0, W - 1, H - 1), outline=(60, 45, 30), width=10)
        salva(arrotonda(fondo, 24), os.path.join(OUT, 'luoghi', lid + '.webp'))
    print('luoghi fatti')


if __name__ == '__main__':
    materiale, tts, pdf_mappa = sys.argv[1:4]
    mappa(pdf_mappa)
    carte(os.path.join(materiale, 'Carte Junta.pdf'))
    ruoli(tts)
    pedine(tts)
    soldi(tts)
    luoghi()
