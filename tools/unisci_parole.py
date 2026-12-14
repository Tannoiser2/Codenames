"""Legge i mazzi di parole (txt) e li scrive in assets/parole.json, controllando doppioni e conteggi."""
import json, os, sys
FRASI = ["FERRO DI CAVALLO","LOCH NESS","NEW YORK","CAMPO DA GIOCO","PUPAZZO DI NEVE","CHIODO DA ROCCIA",
 "SAN VALENTINO","BIG BANG","CARRO ARMATO","RE ARTÙ","BIG BEN","TUBO DA GIARDINO","LUPO MANNARO","PANE TOSTATO",
 "BANCO DI CHIESA","OROLOGIO A MURO","PAESE DELLE MERAVIGLIE","KUNG FU","BUCO NERO","NOTRE DAME","MONNA LISA",
 "DISCO VOLANTE","ERA GLACIALE","BOLLA D'ARIA","SEDIA A ROTELLE","GIOVANNA D'ARCO","BABBO NATALE","GOMMA DA MASTICARE",
 "RICCIOLI D'ORO","GENIO DELLA LAMPADA","SAN PATRIZIO"]
def leggi(f):
    out = []
    for riga in open(f, encoding='utf-8'):
        if riga.startswith('#') or not riga.strip(): continue
        r = riga.strip()
        for fr in sorted(FRASI, key=len, reverse=True):
            r = r.replace(fr, fr.replace(' ', '_'))
        out += [w.replace('_', ' ') for w in r.split()]
    return out
d = os.path.dirname(os.path.abspath(__file__))
c = leggi(os.path.join(d, 'parole_classico.txt'))
u = leggi(os.path.join(d, 'parole_duet.txt'))
def doppi(l): return sorted({w for w in l if l.count(w) > 1})
print('classico', len(c), 'doppi', doppi(c))
print('duet', len(u), 'doppi', doppi(u))
print('in comune', sorted(set(c) & set(u)))
lunghe = [w for w in c + u if len(w) > 13]
print('lunghe', lunghe)
if '--scrivi' in sys.argv:
    json.dump({'classico': sorted(set(c)), 'duet': sorted(set(u) - set(c))}, open(os.path.join(d, '..', 'assets', 'parole.json'), 'w'), ensure_ascii=False, indent=0)
