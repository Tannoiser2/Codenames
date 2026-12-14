#!/usr/bin/env python3
"""Prova completa nel browser: tavolo (Godot web) + quattro telefoni nella stessa finestra del browser
(rete di prova "locale", senza Firebase). Uso: python3 tests/browser.py [classico|immagini|duet]
Serve build/web (tools/costruisci_web.sh). Salva le schermate in build/foto/."""
import os, sys, threading, http.server, functools, json
from playwright.sync_api import sync_playwright

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
FOTO = os.path.join(R, 'build', 'foto')
os.makedirs(FOTO, exist_ok=True)
MODO = sys.argv[1] if len(sys.argv) > 1 else 'classico'
PORTA = 8793

class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
srv = http.server.ThreadingHTTPServer(('127.0.0.1', PORTA), functools.partial(H, directory=os.path.join(R, 'build', 'web')))
threading.Thread(target=srv.serve_forever, daemon=True).start()
B = f'http://127.0.0.1:{PORTA}/'
errori = []

def stato(p):
    return p.evaluate("""() => { const t = document.querySelector('.testa'); return t ? t.innerText : document.body.innerText.slice(0, 200); }""")

with sync_playwright() as pw:
    br = pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--autoplay-policy=no-user-gesture-required'])
    ctx = br.new_context(viewport={'width': 1920, 'height': 1080})
    tv = ctx.new_page()
    tv.on('console', lambda m: errori.append('TV ' + m.text) if m.type == 'error' else None)
    tv.on('pageerror', lambda e: errori.append('TV ' + str(e)))
    tv.goto(B + f'index.html?rete=locale&auto&prova=sala_{MODO}')
    tv.wait_for_timeout(16000)
    codice = tv.evaluate('window.FR && window.FR.codice()')
    print('codice', codice, flush=True)
    tv.screenshot(path=os.path.join(FOTO, f'{MODO}_1_sala_vuota.png'))
    giocatori = [('Anna', 'R', 'capo'), ('Bruno', 'R', 'agente'), ('Carla', 'B', 'capo'), ('Dario', 'B', 'agente')]
    if MODO == 'duet':
        giocatori = [('Anna', 'A', 'agente'), ('Bruno', 'Z', 'agente'), ('Carla', 'A', 'agente'), ('Dario', 'Z', 'agente')]
    tel = {}
    for nome, sq, ruolo in giocatori:
        tv.evaluate("localStorage.removeItem('codenames_nome')")
        p = ctx.new_page()
        p.set_viewport_size({'width': 390, 'height': 844})
        p.on('pageerror', lambda e, n=nome: errori.append(n + ' ' + str(e)))
        p.goto(B + f'telefono.html?rete=locale&s={codice}')
        p.wait_for_timeout(600)
        p.fill('#nome', nome)
        p.click('#entra')
        p.wait_for_timeout(4500)
        p.click(f'[data-sq="{sq}"][data-r="{ruolo}"]')
        p.wait_for_timeout(1200)
        tel[nome] = p
    tel['Anna'].screenshot(path=os.path.join(FOTO, f'{MODO}_2_tel_sala.png'), full_page=True)
    tv.wait_for_timeout(1500)
    tv.screenshot(path=os.path.join(FOTO, f'{MODO}_3_sala_piena.png'))
    tv.wait_for_timeout(4000)
    tv.screenshot(path=os.path.join(FOTO, f'{MODO}_4_partita.png'))
    # chi dà l'indizio?
    G = json.loads(tel['Anna'].evaluate("() => JSON.stringify(window.__G || null)") or 'null') if False else None
    for giro in range(30):
        if tel['Anna'].locator('.esito').count():
            break
        for nome, p in tel.items():
            if p.locator('#manda').count():
                p.fill('#parola', 'SEGRETO')
                p.click('.num[data-n="2"]')
                p.click('#manda')
                p.wait_for_timeout(2500)
                if giro == 0:
                    p.screenshot(path=os.path.join(FOTO, f'{MODO}_5_tel_capo_{nome}.png'), full_page=True)
                    tv.screenshot(path=os.path.join(FOTO, f'{MODO}_6_tv_indizio.png'))
                break
        # chi deve toccare: tutti gli agenti di turno votano la stessa carta coperta
        scelta = None
        for nome, p in tel.items():
            if p.locator('#vota').count():
                if scelta is None:
                    carte = p.locator('.griglia .carta:not(.scoperta)')
                    scelta = carte.nth(giro % max(1, carte.count())).get_attribute('data-i')
                p.click(f'.griglia .carta[data-i="{scelta}"]')
                p.wait_for_timeout(500)
                if giro == 0:
                    p.screenshot(path=os.path.join(FOTO, f'{MODO}_7_tel_agente_{nome}.png'), full_page=True)
                p.click('#vota')
                p.wait_for_timeout(1200)
                if giro == 0:
                    tv.screenshot(path=os.path.join(FOTO, f'{MODO}_8_tv_voto_{nome}.png'))
        tv.wait_for_timeout(2500)
        if giro < 3:
            tv.screenshot(path=os.path.join(FOTO, f'{MODO}_9_tv_giro{giro}.png'))
        print(giro, stato(tel['Anna']).replace('\n', ' | ')[:160], flush=True)
    tv.wait_for_timeout(3000)
    tv.screenshot(path=os.path.join(FOTO, f'{MODO}_fine.png'))
    for nome, p in tel.items():
        p.screenshot(path=os.path.join(FOTO, f'{MODO}_z_tel_{nome}.png'), full_page=True)
    print('ERRORI:', errori[:20])
    br.close()
