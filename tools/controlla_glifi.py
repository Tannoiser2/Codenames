#!/usr/bin/env python3
"""Controlla che ogni carattere usato nei testi del gioco esista nei font (niente quadratini).

Uso: python3 tools/controlla_glifi.py
Legge le stringhe di scripts/*.gd, della pagina del telefono e delle parole delle carte e le confronta con
Special Elite (titoli), Oswald (interfaccia) e DejaVu Sans Bold (parole sulle carte). Esce con errore se manca qualcosa.
"""
import glob, json, os, re, sys
from fontTools.ttLib import TTFont

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
testi = []
for f in glob.glob(R + '/scripts/*.gd'):
    src = open(f, encoding='utf-8').read()
    src = '\n'.join(l for l in src.splitlines() if not l.strip().startswith('#'))
    testi += re.findall(r'"((?:[^"\\]|\\.)*)"', src)
for f in [R + '/web/js/telefono.js', R + '/web/shell.html', R + '/web/telefono.html']:
    src = open(f, encoding='utf-8').read()
    src = re.sub(r'//[^\n]*', '', src)
    testi += re.findall(r"'((?:[^'\\]|\\.)*)'", src)
    testi += re.findall(r'`([^`]*)`', src, re.S)
    testi += re.findall(r'>([^<>{}]+)<', src)
parole = json.load(open(R + '/assets/parole.json', encoding='utf-8'))
carte = set(''.join(parole['classico'] + parole['duet'])) | set('ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789')
caratteri = set(''.join(testi)) - set('\n\t\r')
errori = 0
for font, insieme in [('SpecialElite.ttf', caratteri | carte), ('Oswald-Regular.ttf', caratteri | carte), ('Oswald-Bold.ttf', caratteri | carte), ('DejaVuSans-Bold.ttf', carte)]:
    cmap = TTFont(R + '/assets/font/' + font).getBestCmap()
    manca = sorted(ch for ch in insieme if ord(ch) not in cmap and ord(ch) > 31)
    if manca:
        print(f'{font}: mancano {"".join(manca)!r} ' + ' '.join(f'U+{ord(c):04X}' for c in manca))
        errori += 1
    else:
        print(f'{font}: tutti i {len(insieme)} caratteri presenti')
sys.exit(1 if errori else 0)
