"""Legge le carte chiave originali (scansioni del modulo TTS) e ricava la griglia dei colori.
R = rosso, B = blu, N = passante (neutro), A = assassino. Primo = la squadra che inizia (quella con una carta in più)."""
import numpy as np
from PIL import Image

def classifica(px):
    r, g, b = [float(x) for x in px]
    if max(r, g, b) < 90:
        return 'A'
    if r > 140 and r > g + 50 and r > b + 50:
        return 'R'
    if b > 120 and b > r + 30:
        return 'B'
    if r > 170 and g > 160:
        return 'N'
    return '?'

def leggi(cella, colonne, righe):
    a = np.asarray(cella.convert('RGB')).astype(int)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    piastra = ((r > 140) & (r > g + 50) & (r > b + 50)) | ((b > 120) & (b > r + 30)) | ((r > 190) & (g > 180) & (b > 130) & (r - b < 90))
    # le luci sul bordo sono piccole: si tengono solo righe e colonne con tante piastrelle
    cx_ = piastra.sum(0); cy_ = piastra.sum(1)
    xs = np.nonzero(cx_ > cx_.max() * .3)[0]; ys = np.nonzero(cy_ > cy_.max() * .3)[0]
    x0, x1 = xs[0], xs[-1]; y0, y1 = ys[0], ys[-1]
    pw, ph = (x1 - x0) / colonne, (y1 - y0) / righe
    griglia = []
    for j in range(righe):
        for i in range(colonne):
            cx, cy = int(x0 + pw * (i + .5)), int(y0 + ph * (j + .5))
            dx, dy = int(pw * .22), int(ph * .22)
            patch = a[cy - dy:cy + dy, cx - dx:cx + dx].reshape(-1, 3)
            voti = {}
            for p in patch[::3]:
                c = classifica(p)
                voti[c] = voti.get(c, 0) + 1
            voti.pop('?', None)
            griglia.append(max(voti, key=voti.get) if voti else '?')
    return ''.join(griglia), (x0, y0, x1, y1)
