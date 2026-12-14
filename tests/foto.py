#!/usr/bin/env python3
"""Fotografa nel browser le schermate fisse: menu, tutorial (tutti i passi) e regolamento (tutte le pagine),
anche in formato iPad (4:3). Uso: python3 tests/foto.py. Serve build/web."""
import os, threading, http.server, functools
from playwright.sync_api import sync_playwright
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
FOTO = os.path.join(R, 'build', 'foto')
os.makedirs(FOTO, exist_ok=True)
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
srv = http.server.ThreadingHTTPServer(('127.0.0.1', 8794), functools.partial(H, directory=os.path.join(R, 'build', 'web')))
threading.Thread(target=srv.serve_forever, daemon=True).start()
errori = []
with sync_playwright() as pw:
    br = pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--use-gl=swiftshader', '--enable-unsafe-swiftshader'])
    for nome, vp in [('tv', {'width': 1920, 'height': 1080}), ('ipad', {'width': 1366, 'height': 1024})]:
        ctx = br.new_context(viewport=vp)
        prove = ['menu'] + ['tutorial_%d' % k for k in range(15)] + ['regole_%d' % k for k in range(14)]
        if nome == 'ipad':
            prove = ['menu', 'tutorial_4', 'regole_4', 'sala_classico', 'immagini']
        for p_ in prove:
            p = ctx.new_page()
            p.on('pageerror', lambda e: errori.append(str(e)))
            p.goto(f'http://127.0.0.1:8794/index.html?rete=locale&auto&prova={p_}')
            p.wait_for_timeout(9000 if p_ != 'menu' else 7000)
            p.screenshot(path=os.path.join(FOTO, f'f_{nome}_{p_}.png'))
            p.close()
            print(nome, p_, flush=True)
        ctx.close()
    br.close()
print('ERRORI:', errori)
