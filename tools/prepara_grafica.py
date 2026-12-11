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


def font(nome, dim, peso=None):
    f = ImageFont.truetype(os.path.join(FONT, nome), dim)
    if nome.startswith('SourceSans') or nome.startswith('Oswald'):
        # sono font variabili: senza dirlo Pillow usa il peso più sottile
        try:
            f.set_variation_by_axes([peso or 500])
        except Exception:
            pass
    return f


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


# ------------------------------------------------------------------ ruoli: italiano scritto sulla grafica originale
# Si parte dai fogli del modulo già ripuliti dal testo inglese (i file «copia» nella cartella del materiale)
# e si scrive il testo italiano nello stesso posto e con lo stesso stile delle carte originali.
RUOLI = [
    ('presidente', 'Presidente', ['Controlla la Guardia Presidenziale.', 'Riceve gli aiuti allo sviluppo.', 'Assegna gli incarichi.', 'Propone il Bilancio.'], (48, 168, 430, 300), 28),
    ('ministro', 'Ministro degli Interni', ['Controlla la Polizia.', 'Può far occupare il Parlamento dalla Polizia per imporre il Bilancio.', 'Nella fase 6 può ordinare alla Squadra della Morte un assassinio.'], (48, 170, 300, 600), 27),
    ('ammiraglio', 'Ammiraglio della Marina', ['Controlla i Marines e può sparare con la Cannoniera.'], (48, 172, 462, 300), 30),
    ('aviazione', 'Comandante dell\u2019Aviazione', ['Controlla i Paracadutisti e può ordinare gli Attacchi aerei.'], (48, 172, 462, 300), 30),
    ('generale1', 'Generale della Prima Brigata', ['Controlla la Prima Brigata dell\u2019Esercito.'], (48, 172, 462, 300), 30),
    ('generale2', 'Generale della Seconda Brigata', ['Controlla la Seconda Brigata dell\u2019Esercito.'], (48, 172, 462, 300), 30),
    ('generale3', 'Generale della Terza Brigata', ['Controlla la Terza Brigata dell\u2019Esercito.'], (48, 172, 462, 300), 30),
    ('primo_ribelle', 'Leader dei Ribelli', ['Va al giocatore che dà inizio al Golpe nel round in corso.'], (48, 172, 462, 300), 30),
]


def cancella_testo(arr, box, cond):
    """Toglie le scritte dentro box (x0,y0,x1,y1) ricostruendo lo sfondo (inpainting)."""
    x0, y0, x1, y1 = box
    zona = arr[y0:y1, x0:x1]
    mask = cond(zona).astype(np.uint8) * 255
    mask = cv2.dilate(mask, np.ones((5, 5), np.uint8), iterations=2)
    arr[y0:y1, x0:x1] = cv2.inpaint(zona, mask, 7, cv2.INPAINT_TELEA)


def righe_a_capo(d, testi, f, larg, puntati):
    righe = []
    for par in testi:
        parole = par.split()
        r = ''
        primo = True
        for p_ in parole:
            prova = (r + ' ' + p_).strip()
            pref = ('\u2022 ' if primo else '   ') if puntati else ''
            if d.textlength(pref + prova, font=f) <= larg:
                r = prova
            else:
                righe.append((pref, r))
                primo = False
                r = p_
        righe.append((('\u2022 ' if primo else '   ') if puntati else '', r))
    return righe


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


def corpo(d, box, testi, dim, colore):
    """Il testo della carta come nell'originale: elenco puntato se le voci sono più d'una."""
    x0, y0, x1, y1 = box
    puntati = len(testi) > 1
    while dim > 14:
        f = font('SourceSans3.ttf', dim)
        righe = righe_a_capo(d, testi, f, x1 - x0, puntati)
        alt = len(righe) * dim * 1.18 + (len(testi) - 1) * dim * 0.35
        if alt <= y1 - y0:
            break
        dim -= 1
    y = y0
    for i, (pref, r) in enumerate(righe):
        if pref.startswith('\u2022') and i > 0:
            y += dim * 0.35
        d.text((x0, y), pref + r, font=f, fill=colore)
        y += dim * 1.18


def ruoli(materiale):
    cart = os.path.join(materiale, 'Nuova cartella con elementi')
    fronte = Image.open(os.path.join(cart, 'httpimgurcomLcPZJ8Mpng copia.jpg')).convert('RGB')
    retro = Image.open(os.path.join(cart, 'httpimgurcomkoP2x6hpng copia.jpg')).convert('RGB')
    W, H = 500, 778
    for i, (rid, titolo, testo, box, dim) in enumerate(RUOLI):
        for lato, foglio in (('', fronte), ('_ribelle', retro)):
            im = foglio.crop((i * W, 0, (i + 1) * W, H)).convert('RGBA')
            d = ImageDraw.Draw(im)
            # titolo giallo con il bordo scuro, accanto alla mano del voto (come in originale)
            testo_adattato(d, (122, 38, 458, 150), [titolo], 'AlfaSlabOne-Regular.ttf', 40, (247, 226, 58), (58, 40, 22), interl=1.02)
            corpo(d, box, testo, dim, (52, 44, 38))
            im = im.convert('RGB').resize((420, round(420 * H / W)), Image.LANCZOS)
            salva(arrotonda(im), os.path.join(OUT, 'ruoli', rid + lato + '.webp'))
            if rid in ('presidente', 'primo_ribelle'):
                break
    print('ruoli fatti')


# ------------------------------------------------------------------ personaggi scontornati dalle carte
def _piu_grande(o):
    a = np.array(o)
    al = (a[..., 3] > 100).astype(np.uint8)
    n, lab, st, _ = cv2.connectedComponentsWithStats(al, 8)
    if n > 1:
        k = 1 + np.argmax(st[1:, cv2.CC_STAT_AREA])
        m = (lab == k).astype(np.uint8) * 255
        m = cv2.dilate(m, np.ones((7, 7), np.uint8))
        a[..., 3] = np.minimum(a[..., 3], m)
    o = Image.fromarray(a)
    return o.crop(o.getbbox())


def personaggi(materiale):
    from rembg import remove, new_session
    s = new_session('u2net')
    cart = os.path.join(materiale, 'Nuova cartella con elementi')
    fronte = Image.open(os.path.join(cart, 'httpimgurcomLcPZJ8Mpng copia.jpg')).convert('RGB')
    retro = Image.open(os.path.join(cart, 'httpimgurcomkoP2x6hpng copia.jpg')).convert('RGB')
    os.makedirs(os.path.join(OUT, 'personaggi'), exist_ok=True)
    # tutti i personaggi dei ruoli sulla stessa tela (stesso ritaglio): così hanno tutti la stessa scala
    tele = {}
    for i, (rid, *_r) in enumerate(RUOLI):
        for lato, foglio in (('', fronte), ('_ribelle', retro)):
            if lato and rid in ('presidente', 'primo_ribelle'):
                continue
            c = foglio.crop((i * 500 + 22, 130, i * 500 + 478, 655))
            a_ = np.array(remove(c, session=s))
            al = (a_[..., 3] > 100).astype(np.uint8)
            n, lab, st, _ = cv2.connectedComponentsWithStats(al, 8)
            if n > 1:
                k = 1 + np.argmax(st[1:, cv2.CC_STAT_AREA])
                m = cv2.dilate((lab == k).astype(np.uint8) * 255, np.ones((7, 7), np.uint8))
                a_[..., 3] = np.minimum(a_[..., 3], m)
            tele[rid + lato] = Image.fromarray(a_)
    box = None
    for im in tele.values():
        b_ = im.getbbox()
        box = b_ if box is None else (min(box[0], b_[0]), min(box[1], b_[1]), max(box[2], b_[2]), max(box[3], b_[3]))
    # stessa tela per tutti, ma ogni figura centrata in orizzontale (alcune nella carta stanno di lato)
    larga = max(im.getbbox()[2] - im.getbbox()[0] for im in tele.values())
    alta = box[3] - box[1]
    for nome, im in tele.items():
        b_ = im.getbbox()
        tela = Image.new('RGBA', (larga, alta), (0, 0, 0, 0))
        fig = im.crop((b_[0], box[1], b_[2], box[3]))
        tela.paste(fig, ((larga - fig.width) // 2, 0), fig)
        im = tela.resize((round(larga * 420 / alta), 420), Image.LANCZOS)
        salva(im, os.path.join(OUT, 'personaggi', nome + '.webp'), 88)
    # la Squadra della Morte: il poliziotto dei disegni delle unità
    pol = os.path.join(os.path.dirname(__file__), '..', 'sorgenti', 'unita', '04_Polizia.png')
    if os.path.exists(pol):
        o = _piu_grande(remove(Image.open(pol).convert('RGB'), session=s))
        o.thumbnail((360, 420), Image.LANCZOS)
        salva(o, os.path.join(OUT, 'personaggi', 'squadra.webp'), 88)
    # gli assassini dalle carte italiane (riquadri scelti a mano sulle illustrazioni)
    box = {'ass_psicotico': (200, 130, 412, 470), 'ass_straniero': (238, 92, 416, 548), 'ass_monarchico': (250, 150, 416, 625)}
    for a in ['ass_straniero', 'ass_ministro', 'ass_monarchico', 'ass_paparazzo', 'ass_professionista', 'ass_psicotico', 'ass_scassinatore', 'ass_dilettante']:
        # gli assassini rifatti tutti nello stesso stile dei personaggi (sorgenti/assassini), se ci sono
        sorg = os.path.join(os.path.dirname(__file__), '..', 'sorgenti', 'assassini', a + '.jpg')
        if os.path.exists(sorg):
            o = _piu_grande(remove(Image.open(sorg).convert('RGB'), session=s))
            o = o.resize((round(o.width * 420 / o.height), 420), Image.LANCZOS)
            salva(o, os.path.join(OUT, 'personaggi', a + '.webp'), 88)
            continue
        im = Image.open(os.path.join(OUT, 'carte', a + '.webp')).convert('RGB')
        w, h = im.size
        c = im.crop(box.get(a, (12, int(h * 0.40), w - 12, h - 14)))
        o = _piu_grande(remove(c, session=s))
        o.thumbnail((360, 420), Image.LANCZOS)
        salva(o, os.path.join(OUT, 'personaggi', a + '.webp'), 88)
    print('personaggi fatti')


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
        # le illustrazioni dei luoghi (fatte apposta nello stile delle carte) se ci sono, altrimenti un pezzo di mappa
        sorg = os.path.join(os.path.dirname(__file__), '..', 'sorgenti', 'luoghi', lid + '.jpg')
        cr = Image.open(sorg).convert('RGB') if os.path.exists(sorg) else m.crop(box)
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
    ruoli(materiale)
    personaggi(materiale)
    pedine(tts)
    soldi(tts)
    luoghi()
