"""Prepara le immagini del gioco a partire dai tre moduli TTS (Nome in Codice, Duet, Pictures).

Uso: python3 tools/prepara_carte.py <cartella con base/ duet/ pictures/ estratti dai .ttsmod>

Produce in assets/:
  carte/parola.webp, carte/parola_duet.webp  carta parola originale ripulita dal testo inglese
                                             (la parola italiana la scrive il gioco, dritta e capovolta)
  carte/dorso.webp                           dorso giallo delle carte parola
  agenti/classico/*.webp                     agenti rossi e blu, agente doppio, passanti, assassino
  agenti/duet/*.webp                         agenti verdi, passanti e assassino di Duet
  agenti/immagini/*.webp                     agenti, passanti e assassino di Pictures
  immagini/NNN.webp                          le carte di Pictures
  chiavi/*.webp + chiavi/geometria.json      cornici e piastrelle originali per disegnare le carte chiave
  img/copertina_*.webp                       copertine delle tre scatole
"""
import glob
import json
import os
import re
import sys

import cv2
import numpy as np
from PIL import Image

SRC = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/tts'
DST = os.path.join(os.path.dirname(__file__), '..', 'assets')


def img(cartella, pezzo):
    f = [x for x in glob.glob(f'{SRC}/{cartella}/Mods/Images/*') if pezzo in x]
    assert f, pezzo
    return Image.open(f[0]).convert('RGB')


def salva(im, nome, q=86):
    p = os.path.join(DST, nome)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    im.save(p, 'WEBP', quality=q, method=4)


def griglia(im, col, rig, k):
    W, H = im.size
    cw, ch = W / col, H / rig
    c, r = k % col, k // col
    return im.crop((round(c * cw), round(r * ch), round((c + 1) * cw), round((r + 1) * ch)))


def dentro(im, f):
    W, H = im.size
    return im.crop((int(W * f), int(H * f), int(W * (1 - f)), int(H * (1 - f))))


# ------------------------------------------------------------------ carta parola
def carta_parola():
    foglio = img('base', 'wordsafricachest')
    card = np.asarray(foglio.crop((0, 0, 500, 296))).copy()
    lum = card.astype(int).mean(2)
    mask = np.zeros(lum.shape, np.uint8)
    mask[92:150, 35:350] = ((lum[92:150, 35:350] < 212) * 255).astype(np.uint8)
    mask = cv2.dilate(mask, np.ones((5, 5), np.uint8))
    out = cv2.inpaint(card[:, :, ::-1].copy(), mask, 7, cv2.INPAINT_TELEA)[:, :, ::-1].copy()
    # zona della parola capovolta: si ricopre con un velo del beige che la circonda
    zona = out[96:146, 40:345].astype(float)
    sfondo = cv2.GaussianBlur(out, (0, 0), 9)[96:146, 40:345].astype(float)
    out[96:146, 40:345] = (zona * .35 + sfondo * .65).astype(np.uint8)
    for y in range(186, 262):
        row = out[y, 60:450]
        ok = row[row.astype(int).mean(1) > 215]
        if len(ok):
            out[y, 80:430] = np.median(ok, 0)
    base = Image.fromarray(out)
    salva(base, 'carte/parola.webp', 92)
    # Duet: stessa carta, tono più caldo come nelle foto delle carte Duet
    a = np.asarray(base).astype(float)
    bianco = a.mean(2) > 236
    a2 = a * np.array([1.0, .965, .90])
    a2[bianco] = a[bianco]
    salva(Image.fromarray(np.clip(a2, 0, 255).astype(np.uint8)), 'carte/parola_duet.webp', 92)
    dorso = img('base', 'yellowbackside').resize((500, 296))
    salva(dorso, 'carte/dorso.webp')
    # le carte immagine hanno il dorso della scatola Pictures
    salva(img('pictures', 'R5CjJiK').resize((348, 500)), 'carte/dorso_immagini.webp')


# ------------------------------------------------------------------ agenti
def agenti():
    comuni = img('base', 'commons9')
    nomi = ['assassino', 'blu1', 'blu2', 'rosso1', 'rosso2', 'doppio_r', 'doppio_b', 'passante1', 'passante2']
    for k, n in enumerate(nomi):
        salva(griglia(comuni, 10, 7, k).resize((500, 296)), f'agenti/classico/{n}.webp')
    # Duet: 15 agenti verdi + assassino (foto 4x4), 11 passanti (foto 4x3)
    verdi = img('duet', '87452B6E4FE5AF7C36')
    for k in range(16):
        c = dentro(griglia(verdi, 4, 4, k), .035).resize((420, 300))
        salva(c, f'agenti/duet/{"assassino" if k == 15 else "verde%d" % (k + 1)}.webp')
    passanti = img('duet', '2A3DBA113845972CA6')
    for k in range(11):
        salva(dentro(griglia(passanti, 4, 3, k), .035).resize((300, 300)), f'agenti/duet/passante{k + 1}.webp')
    # Pictures: ritratti quadrati
    rossi, blu = 0, 0
    for pezzo in ['1vXpgbT', '3id6686', 'DcEbwy6', 'FQXHAMW', 'TmGPiPv', 'WEJF89f', 'wSN9aTn',
                  '0xfm9SN', 'OeSoVXE', 'SmIqfOU', 'eoqTPXI', 'gQOD0xU', 'm9zLxvR', 'z1YS6uO']:
        im = img('pictures', pezzo)
        a = np.asarray(im).astype(int)
        if a[..., 0].mean() > a[..., 2].mean():
            rossi += 1
            n = f'rosso{rossi}'
        else:
            blu += 1
            n = f'blu{blu}'
        salva(dentro(im, .02).resize((360, 360)), f'agenti/immagini/{n}.webp')
    salva(dentro(img('pictures', 'qnIAiRS'), .02).resize((360, 360)), 'agenti/immagini/doppio.webp')
    salva(dentro(img('pictures', 'KnJykgo'), .02).resize((360, 360)), 'agenti/immagini/assassino.webp')
    for k, pezzo in enumerate(['DNNKNoP', 'oHi6fpX', 'uWazKha', 'uqsPPUq']):
        salva(dentro(img('pictures', pezzo), .02).resize((360, 360)), f'agenti/immagini/passante{k + 1}.webp')
    print('agenti immagini:', rossi, 'rossi', blu, 'blu')


# ------------------------------------------------------------------ carte immagine
def immagini():
    d = json.load(open(glob.glob(f'{SRC}/pictures/Mods/Workshop/*.json')[0]))
    usati = {}

    def ids(o):
        if 'CardID' in o:
            usati.setdefault(o['CardID'] // 100, set()).add(o['CardID'] % 100)
        for c in o.get('ContainedObjects', []) or []:
            ids(c)
    for o in d['ObjectStates']:
        ids(o)
    fogli = {164: 'VDHnKKn', 165: 'gPDYl1X', 166: 'yChZPOC', 167: 'IY7cL4x', 168: 'F4rGFpD', 169: 'Myu8W2T', 170: 'Yiz42eZ'}
    n = 0
    for deck, pezzo in fogli.items():
        im = img('pictures', pezzo)
        for k in sorted(usati[deck]):
            c = griglia(im, 10, 7, k)
            if np.asarray(c).mean() < 40:
                continue
            salva(dentro(c, .03).resize((300, 300)), f'immagini/{n:03d}.webp', 82)
            n += 1
    print('carte immagine:', n)
    return n


# ------------------------------------------------------------------ carte chiave
def chiavi():
    foglio = img('base', 'grids40')
    # carta 1: inizia il blu; carta 3: inizia il rosso. Griglia misurata sulle due scansioni.
    geo = {}
    blu = foglio.crop((500, 0, 1000, 500))
    rossa = foglio.crop((1500, 0, 2000, 500))
    g1 = (81, 77, 433, 417)
    g3 = (71, 67, 428, 422)

    def passo(g):
        return ((g[2] - g[0]) / 5, (g[3] - g[1]) / 5)
    # piastrelle dalla carta 1 (riga, colonna): blu (0,0), rossa (0,3), passante (0,4), assassino (3,4)
    px, py = passo(g1)
    lato = int(min(px, py))

    def piastra(r, c):
        x = g1[0] + px * c + px / 2
        y = g1[1] + py * r + py / 2
        return blu.crop((int(x - lato / 2), int(y - lato / 2), int(x - lato / 2) + lato, int(y - lato / 2) + lato))
    tess = {'B': piastra(0, 0), 'R': piastra(0, 3), 'N': piastra(0, 4), 'A': piastra(3, 4)}
    tess = {k: v.copy() for k, v in tess.items()}
    for k, t in tess.items():
        salva(t, f'chiavi/tessera_{k}.webp', 92)
    # Duet: la piastrella blu diventa verde, le luci blu della cornice diventano verdi
    def verde(im):
        h = cv2.cvtColor(np.asarray(im), cv2.COLOR_RGB2HSV)
        m = (h[..., 0] > 85) & (h[..., 0] < 130) & (h[..., 1] > 60)
        h[..., 0][m] = h[..., 0][m] - 45
        return Image.fromarray(cv2.cvtColor(h, cv2.COLOR_HSV2RGB))
    salva(verde(tess['B']), 'chiavi/tessera_V.webp', 92)
    def vuota(im, g):
        # toglie le piastrelle stampate: resta il pannello nero su cui il gioco posa le sue
        a = np.asarray(im).copy()
        a[int(g[1]) - 4:int(g[3]) + 5, int(g[0]) - 4:int(g[2]) + 5] = (24, 24, 27)
        return Image.fromarray(a)
    blu = vuota(blu, g1)
    rossa = vuota(rossa, g3)
    for nome, im, g in [('blu', blu, g1), ('rossa', rossa, g3)]:
        salva(im, f'chiavi/cornice_{nome}.webp', 90)
        geo[nome] = {'w': 500, 'h': 500, 'x': g[0], 'y': g[1], 'px': passo(g)[0], 'py': passo(g)[1], 'col': 5, 'rig': 5}
        # versione 5x4 per Pictures: si toglie la fascia della seconda riga
        a = np.asarray(im)
        y0 = int(g[1] + passo(g)[1])
        y1 = int(g[1] + 2 * passo(g)[1])
        b = np.concatenate([a[:y0], a[y1:]], 0)
        salva(Image.fromarray(b), f'chiavi/cornice_{nome}_4.webp', 90)
        geo[nome + '_4'] = {'w': 500, 'h': b.shape[0], 'x': g[0], 'y': g[1], 'px': passo(g)[0], 'py': passo(g)[1], 'col': 5, 'rig': 4}
    salva(verde(blu), 'chiavi/cornice_duet.webp', 90)
    geo['duet'] = dict(geo['blu'])
    geo['lato'] = lato
    json.dump(geo, open(os.path.join(DST, 'chiavi/geometria.json'), 'w'), indent=1)


def copertine():
    salva(img('base', 'commons9').crop((0, 0, 5000, 313)).resize((1600, 100)), 'img/striscia_agenti.webp')
    salva(img('pictures', 'L078uYU').crop((0, 0, 1748, 1748)).resize((700, 700)), 'img/copertina_classico.webp')
    salva(img('pictures', 'R5CjJiK'), 'img/copertina_immagini.webp')
    salva(img('duet', '1CCBA52F22DFD3661C').rotate(-90, expand=True).resize((700, 999)), 'img/copertina_duet.webp')  # la foto è di traverso
    salva(img('pictures', 'K0HCxt0'), 'img/mappamondo.webp', 80)


if __name__ == '__main__':
    carta_parola()
    agenti()
    immagini()
    chiavi()
    copertine()
    print('fatto')
