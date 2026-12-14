// Il telefono del giocatore di Nome in Codice: si entra con il QR code (o con il codice di 4 lettere),
// si sceglie squadra e ruolo. Il capo spia vede la carta chiave e scrive l'indizio; gli agenti vedono il tavolo,
// propongono una carta e la votano. In Duet ognuno vede il proprio lato della chiave.
import { creaRete, RADICE } from './rete.js';
import { suona, sbloccaAudio } from './suoni.js';

const q = new URLSearchParams(location.search);
const app = document.getElementById('app');
const MAX = 16;

let rete = null;
let codice = (q.get('s') || '').toUpperCase();
let nome = carica('codenames_nome');
let posto = -1;
let G = null;            // stato pubblicato dalla TV
let errore = '';
let occupato = false;
let stacca = [];
let scelta = -1;         // carta selezionata (agenti)
let vista = '';          // 'chiave' | 'tavolo' (Duet e capo spia)
let lente = -1;          // carta ingrandita
let ultimoAvviso = 0;
let ultimaMossa = -1;
let numero = 1;
let bozza = '';
let geo = null;
fetch('a/chiavi/geometria.json').then((r) => r.json()).then((g) => { geo = g; disegna(); }).catch(() => {});

function carica(k) { try { return localStorage.getItem(k) || ''; } catch (e) { return ''; } }
function salva(k, v) { try { localStorage.setItem(k, v); } catch (e) { /* ok */ } }
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const NOMI = { R: 'Rossi', B: 'Blu', A: 'Lato A', Z: 'Lato B' };
const COLORI = { R: '#d23a2c', B: '#2c7bbf', A: '#3f8f34', Z: '#58b04a', N: '#d9c79a', V: '#4caf3e', X: '#111' };

// ---------------------------------------------------------------- ingresso
function disegnaIngresso() {
  app.innerHTML = `
  <div class="timbro">TOP SECRET</div>
  <div class="logo">Nome in Codice</div>
  <div class="foglio">
    <input id="nome" class="campo" maxlength="14" placeholder="Il tuo nome in codice" value="${esc(nome)}" autocomplete="off">
    <input id="codice" class="campo codice" maxlength="4" placeholder="CODICE" value="${esc(codice)}" autocomplete="off" autocapitalize="characters">
    <button id="entra" class="bottone rosso">Entra al tavolo</button>
    <div class="errore">${esc(errore)}</div>
    <div class="piccolo">Il codice di 4 lettere è scritto sulla TV, sotto il QR code.</div>
  </div>`;
  document.getElementById('nome').oninput = (e) => { nome = e.target.value; };
  document.getElementById('codice').oninput = (e) => { codice = e.target.value.toUpperCase(); e.target.value = codice; };
  document.getElementById('entra').onclick = entra;
}

async function entra() {
  if (occupato) return;
  sbloccaAudio();
  nome = (nome || '').trim().slice(0, 14);
  codice = (codice || '').trim().toUpperCase();
  if (!nome) { errore = 'Scrivi il tuo nome.'; return disegnaIngresso(); }
  if (codice.length !== 4) { errore = 'Scrivi il codice di 4 lettere che vedi sulla TV.'; return disegnaIngresso(); }
  occupato = true;
  errore = '';
  salva('codenames_nome', nome);
  try {
    if (!rete) { rete = creaRete(); await rete.init(); }
    const host = await rete.get(`${RADICE}/${codice}/host`);
    if (!host) throw new Error('Stanza non trovata: controlla il codice.');
    const seats = (await rete.get(`${RADICE}/${codice}/seats`)) || {};
    let mio = -1;
    for (const [k, v] of Object.entries(seats)) if (v && v.uid === rete.uid) mio = Number(k);
    if (mio >= 0) await rete.update(`${RADICE}/${codice}/seats/${mio}`, { uid: rete.uid, name: nome });
    else {
      for (let i = 0; i < MAX && mio < 0; i++) {
        if (seats[i]) continue;
        try { await rete.set(`${RADICE}/${codice}/seats/${i}`, { uid: rete.uid, name: nome, sq: '', ruolo: '' }); mio = i; } catch (e) { /* posto appena preso */ }
      }
      if (mio < 0) throw new Error('Il tavolo è pieno.');
    }
    posto = mio;
    try { const u = new URL(location.href); u.searchParams.set('s', codice); history.replaceState(null, '', u); } catch (e) { /* ok */ }
    ascolta();
    schermoAcceso();
  } catch (e) {
    errore = String(e?.message || e);
    occupato = false;
    disegnaIngresso();
    return;
  }
  occupato = false;
  disegna();
}

function ascolta() {
  for (const f of stacca) { try { f(); } catch (e) { /* ok */ } }
  stacca = [];
  stacca.push(rete.on(`${RADICE}/${codice}/game`, (v) => {
    if (!v) return;
    try { G = typeof v === 'string' ? JSON.parse(v) : v; } catch (e) { return; }
    novita();
    disegna();
  }));
  stacca.push(rete.on(`${RADICE}/${codice}/seats/${posto}`, (v) => {
    if (!v && posto >= 0 && G) { posto = -1; errore = 'Sei stato tolto dal tavolo.'; disegnaIngresso(); }
  }));
}

async function schermoAcceso() {
  try { if ('wakeLock' in navigator) await navigator.wakeLock.request('screen'); } catch (e) { /* ok */ }
}
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible' && posto >= 0) schermoAcceso(); });

function manda(k, v) {
  if (!rete || posto < 0) return;
  rete.push(`${RADICE}/${codice}/acts`, { s: posto, k, v: JSON.stringify(v || {}) })
    .catch((e) => { errore = 'Non riesco a mandare la scelta: ' + e.message; disegna(); });
}

// ---------------------------------------------------------------- chi sono
function io() { return G?.posti?.[String(posto)] || { n: nome, sq: '', r: '' }; }
function mioLato() { return io().sq; }
function sonoCapo() { return io().r === 'capo'; }

function tocca() {
  const st = G?.st;
  if (!st || !st.carte || G.sch !== 'gioco' || st.vincitore) return '';
  const m = mioLato();
  if (G.modo === 'duet') {
    if (st.morte) return 'tocca';
    if (st.fase === 'indizio' && st.datore === m) return 'indizio';
    if (st.fase === 'ricerca' && st.datore !== m) return 'tocca';
    return '';
  }
  if (st.turno !== m) return '';
  if (st.fase === 'indizio' && sonoCapo()) return 'indizio';
  if (st.fase === 'ricerca' && !sonoCapo()) return 'tocca';
  return '';
}

function novita() {
  const a = G?.avviso;
  if (a && a.s === posto && a.n !== ultimoAvviso) {
    ultimoAvviso = a.n;
    errore = a.t;
    suona('sballa');
  }
  const m = G?.st?.mosse ?? -1;
  if (m !== ultimaMossa) {
    const az = tocca();
    if (ultimaMossa >= 0 && az) { suona('tocca'); try { navigator.vibrate?.(120); } catch (e) { /* ok */ } }
    // quando tocca a me indovinare mostro il tavolo, quando devo dare l'indizio la chiave
    if (az === 'tocca') vista = 'tavolo';
    if (az === 'indizio') vista = 'chiave';
    ultimaMossa = m;
    scelta = -1;
    if (G?.st?.fase === 'indizio') errore = errore && a?.s === posto ? errore : '';
  }
}

// ---------------------------------------------------------------- disegno
function disegna() {
  if (posto < 0) return disegnaIngresso();
  if (!G || G.sch === 'menu' || G.sch === 'sala' || !G.st || !G.st.carte) return disegnaSala();
  return disegnaGioco();
}

function lati() { return G?.modo === 'duet' ? ['A', 'Z'] : ['R', 'B']; }

function disegnaSala() {
  const me = io();
  const modo = G?.modo || 'classico';
  const titolo = { classico: 'Nome in Codice', immagini: 'Nome in Codice Immagini', duet: 'Nome in Codice Duet' }[modo];
  const compagni = (sq) => Object.entries(G?.posti || {}).filter(([, g]) => g.sq === sq)
    .map(([, g]) => `<span class="nomina">${esc(g.n)}${g.r === 'capo' && modo !== 'duet' ? ' (capo)' : ''}</span>`).join(' ') || '<span class="vuoto">nessuno</span>';
  let scelte = '';
  if (G?.sch === 'sala') {
    scelte = lati().map((sq) => `
      <div class="squadra s${sq}">
        <div class="nomesq">${NOMI[sq]}</div>
        <div class="membri">${compagni(sq)}</div>
        ${modo === 'duet'
          ? `<button class="bottone ${me.sq === sq ? 'su' : ''}" data-sq="${sq}" data-r="agente">Gioco dal ${NOMI[sq]}</button>`
          : `<div class="due"><button class="bottone ${me.sq === sq && me.r === 'capo' ? 'su' : ''}" data-sq="${sq}" data-r="capo">Capo spia</button>
             <button class="bottone ${me.sq === sq && me.r === 'agente' ? 'su' : ''}" data-sq="${sq}" data-r="agente">Agente</button></div>`}
      </div>`).join('');
  }
  const stato = me.sq ? `Sei nei <b>${NOMI[me.sq]}</b>${modo === 'duet' ? '' : (me.r === 'capo' ? ' come <b>capo spia</b>' : ' come <b>agente</b>')}.` : 'Scegli la tua squadra e il ruolo.';
  app.innerHTML = `
  <div class="barra"><span class="chi">${esc(nome)}</span><span class="cod">${esc(codice)}</span></div>
  <div class="logo piccolo-logo">${titolo}</div>
  <div class="foglio">
    <div class="stato">${G?.sch === 'sala' ? stato : 'Aspetta: la TV sta scegliendo il gioco.'}</div>
    ${scelte}
    <div class="errore">${esc(errore)}</div>
    <div class="piccolo">${modo === 'duet' ? 'Duet è cooperativo: ognuno vede un lato della chiave e dà indizi all\'altro.' : 'Il capo spia vede la carta chiave e dà gli indizi; gli agenti indovinano. Un capo spia per squadra.'}</div>
    <button class="bottone grigio" id="regole">Regole in breve</button>
    <button class="bottone grigio" id="esci">Esci dal tavolo</button>
  </div>`;
  app.querySelectorAll('[data-sq]').forEach((b) => b.onclick = () => scegliRuolo(b.dataset.sq, b.dataset.r));
  document.getElementById('regole').onclick = regoleBrevi;
  document.getElementById('esci').onclick = lascia;
}

function scegliRuolo(sq, r) {
  errore = '';
  if (r === 'capo') {
    const altro = Object.entries(G?.posti || {}).find(([k, g]) => Number(k) !== posto && g.sq === sq && g.r === 'capo');
    if (altro) { errore = `I ${NOMI[sq]} hanno già un capo spia: ${altro[1].n}.`; disegna(); return; }
  }
  suona('click');
  rete.update(`${RADICE}/${codice}/seats/${posto}`, { sq, ruolo: r }).catch((e) => { errore = e.message; disegna(); });
}

async function lascia() {
  const c = codice, i = posto;
  for (const f of stacca) { try { f(); } catch (e) { /* ok */ } }
  stacca = [];
  posto = -1; G = null;
  try { if (i >= 0) await rete.remove(`${RADICE}/${c}/seats/${i}`); } catch (e) { /* ok */ }
  disegnaIngresso();
}

// la carta: parola sulla carta originale, oppure immagine; scoperta = agente sopra
function htmlCarta(i, mostraChiave) {
  const st = G.st, c = st.carte[i], modo = G.modo;
  const me = mioLato();
  let id = '';
  if (mostraChiave) id = modo === 'duet' ? (me === 'A' ? c.a : c.b) : c.id;
  const scop = modo === 'duet' ? ({ V: 'V', X: 'A' }[c.s] || '') : c.s;
  const fine = !!st.vincitore;
  if (fine && !id) id = modo === 'duet' ? (c.a === 'V' || c.b === 'V' ? 'V' : (c.a === 'A' || c.b === 'A' ? 'A' : 'N')) : c.id;
  const cls = ['carta', modo === 'immagini' ? 'img' : 'parola', modo === 'duet' ? 'duet' : ''];
  if (scop) cls.push('scoperta');
  if (id) cls.push('k' + id);
  if (scelta === i) cls.push('scelta');
  const voti = Object.entries(G.voti || {}).filter(([, v]) => v === i).map(([s]) => G.posti?.[s]?.n || '?');
  let dentro = '';
  if (modo === 'immagini') dentro = `<img src="a/immagini/${String(c.p).padStart(3, '0')}.webp" alt="">`;
  else dentro = `<span class="giu">${esc(c.p)}</span><span class="su">${esc(c.p)}</span>`;
  let agente = '';
  if (scop) agente = `<img class="agente" src="${fileAgente(scop, i)}" alt="">${modo !== 'immagini' ? `<span class="striscia">${esc(c.p)}</span>` : ''}`;
  let segni = '';
  if (modo === 'duet') {
    if (c.na) segni += `<span class="segno sa">A</span>`;
    if (c.nb) segni += `<span class="segno sb">B</span>`;
  }
  const v = voti.length ? `<span class="voti">${voti.map(esc).join(', ')}</span>` : '';
  return `<button class="${cls.join(' ')}" data-i="${i}">${dentro}${agente}${segni}${id && !scop ? '<span class="tinta"></span>' : ''}${v}</button>`;
}

function fileAgente(id, k) {
  const m = G.modo;
  if (m === 'immagini') return { R: `a/agenti/immagini/rosso${k % 7 + 1}.webp`, B: `a/agenti/immagini/blu${k % 7 + 1}.webp`, N: `a/agenti/immagini/passante${k % 4 + 1}.webp`, A: 'a/agenti/immagini/assassino.webp' }[id];
  if (m === 'duet') return { V: `a/agenti/duet/verde${k % 15 + 1}.webp`, N: `a/agenti/duet/passante${k % 11 + 1}.webp`, A: 'a/agenti/duet/assassino.webp' }[id];
  return { R: `a/agenti/classico/rosso${k % 2 + 1}.webp`, B: `a/agenti/classico/blu${k % 2 + 1}.webp`, N: `a/agenti/classico/passante${k % 2 + 1}.webp`, A: 'a/agenti/classico/assassino.webp' }[id];
}

// la carta chiave originale (cornice e piastrelle della scatola)
function htmlChiave() {
  if (!geo) return '';
  const st = G.st, modo = G.modo, me = mioLato();
  let nome = 'duet';
  if (modo !== 'duet') nome = (st.inizia === 'R' ? 'rossa' : 'blu') + (modo === 'immagini' ? '_4' : '');
  const g = geo[nome];
  const file = modo === 'duet' ? 'cornice_duet' : `cornice_${nome}`;
  let t = '';
  for (let i = 0; i < st.carte.length; i++) {
    const c = st.carte[i];
    let id = modo === 'duet' ? (me === 'A' ? c.a : c.b) : c.id;
    if (id === 'V') id = 'V';
    const x = (g.x + g.px * (i % g.col) + (g.px - geo.lato) / 2) / g.w * 100;
    const y = (g.y + g.py * Math.floor(i / g.col) + (g.py - geo.lato) / 2) / g.h * 100;
    const fatto = (modo === 'duet' ? c.s === 'V' : !!c.s) ? ' fatto' : '';
    t += `<img class="tess${fatto}" src="a/chiavi/tessera_${id}.webp" style="left:${x}%;top:${y}%;width:${geo.lato / g.w * 100}%;height:${geo.lato / g.h * 100}%" alt="">`;
  }
  return `<div class="chiave" style="aspect-ratio:${g.w}/${g.h}"><img class="cornice" src="a/chiavi/${file}.webp" alt="">${t}</div>`;
}

function intestazione() {
  const st = G.st, modo = G.modo;
  let s = '';
  if (modo === 'duet') {
    s = st.morte ? '<b>MORTE IMPROVVISA</b>: niente indizi, ogni carta deve essere un agente.'
      : (st.fase === 'indizio' ? `Indizio da: <b>${NOMI[st.datore]}</b>` : `Indizio: <b class="ind">${esc(st.indizio.parola)} ${st.indizio.numero < 0 ? 'infinito' : st.indizio.numero}</b>`);
    s += `<div class="info">Trovati ${st.trovati} su 15 · turni rimasti ${st.turni} · errori concessi ${st.errori}</div>`;
  } else {
    s = `Turno dei <b style="color:${COLORI[st.turno]}">${NOMI[st.turno]}</b>`;
    if (st.fase === 'ricerca') s += ` · indizio <b class="ind">${esc(st.indizio.parola)} ${st.indizio.numero < 0 ? 'infinito' : st.indizio.numero}</b>`;
    s += `<div class="info">Rossi: ${st.rimasti.R} da trovare · Blu: ${st.rimasti.B} da trovare</div>`;
  }
  return s;
}

function disegnaGioco() {
  const st = G.st, modo = G.modo;
  const me = io();
  const azione = tocca();
  const capo = modo === 'duet' || sonoCapo();
  if (!vista) vista = capo ? 'chiave' : 'tavolo';
  if (!capo) vista = 'tavolo';
  const mostraChiave = capo && vista === 'chiave';
  const fine = !!st.vincitore;
  let corpo = '';
  if (fine) {
    let esito = '';
    if (modo === 'duet') esito = st.vincitore === 'V' ? 'MISSIONE COMPIUTA!' : 'MISSIONE FALLITA';
    else esito = `Vincono i ${NOMI[st.vincitore]}!` + (st.vincitore === me.sq ? ' Bravissimi!' : '');
    corpo += `<div class="esito">${esito}</div>`;
  }
  corpo += `<div class="griglia c${st.col}">${st.carte.map((_, i) => htmlCarta(i, mostraChiave)).join('')}</div>`;
  // comandi
  let comandi = '';
  if (!fine) {
    if (azione === 'indizio') {
      comandi = `
      <div class="pannello-indizio">
        <div class="cosa">Tocca a te: dai l'indizio!</div>
        <input id="parola" class="campo" maxlength="24" placeholder="una sola parola" value="${esc(bozza)}" autocomplete="off" autocapitalize="characters">
        <div class="numeri">${[0, 1, 2, 3, 4, 5, 6, 7, 8, 9].map((n) => `<button class="num ${numero === n ? 'su' : ''}" data-n="${n}">${n}</button>`).join('')}
          <button class="num largo ${numero === -1 ? 'su' : ''}" data-n="-1">infinito</button></div>
        <button id="manda" class="bottone ${modo === 'duet' ? 'verde' : (me.sq === 'R' ? 'rosso' : 'blu')}">Manda l'indizio</button>
      </div>`;
    } else if (azione === 'tocca') {
      const sel = scelta >= 0 ? st.carte[scelta] : null;
      const miVoto = G.voti?.[String(posto)];
      const nomeSel = sel ? (modo === 'immagini' ? `l'immagine ${scelta + 1}` : sel.p) : '';
      comandi = `
      <div class="pannello-tocca">
        <div class="cosa">${sel ? `Hai scelto: <b>${esc(nomeSel)}</b>` : (modo === 'duet' && st.morte ? 'Tocca una carta che è un agente sulla chiave del compagno.' : 'Tocca una carta per proporla alla squadra.')}</div>
        <div class="due">
          <button id="vota" class="bottone ${modo === 'duet' ? 'verde' : (me.sq === 'R' ? 'rosso' : 'blu')}" ${sel ? '' : 'disabled'}>Vota la carta</button>
          ${modo === 'duet' && st.morte ? '' : `<button id="basta" class="bottone grigio ${miVoto === -2 ? 'su' : ''}" ${st.tentativi === 0 ? 'disabled' : ''}>Ci fermiamo</button>`}
        </div>
        ${miVoto !== undefined && miVoto !== null ? `<button id="ritira" class="link">ritira il mio voto</button>` : ''}
        <div class="piccolo">${G.opz?.voto === 'uno' ? 'Basta un voto per girare la carta.' : 'La carta si gira quando la vota la maggioranza della squadra.'}</div>
      </div>`;
    } else {
      let chi = '';
      if (modo === 'duet') chi = st.fase === 'indizio' ? `${NOMI[st.datore]} sta pensando all'indizio...` : 'Il compagno sta cercando gli agenti...';
      else if (st.turno !== me.sq) chi = `Tocca ai ${NOMI[st.turno]}. Ascolta e aspetta.`;
      else if (st.fase === 'indizio') chi = 'Il vostro capo spia sta pensando all\'indizio...';
      else chi = 'La tua squadra sta cercando: resta impassibile!';
      comandi = `<div class="attesa">${chi}</div>`;
    }
  }
  const schede = capo ? `<div class="schede"><button class="scheda ${vista === 'chiave' ? 'su' : ''}" data-v="chiave">La mia chiave</button><button class="scheda ${vista === 'tavolo' ? 'su' : ''}" data-v="tavolo">Il tavolo</button></div>` : '';
  const scad = G.scad && st.fase === 'ricerca' ? `<div class="tempo" id="tempo"></div>` : '';
  app.innerHTML = `
  <div class="barra s${me.sq}"><span class="chi">${esc(nome)}${me.sq ? ' · ' + NOMI[me.sq] : ''}${me.r === 'capo' && modo !== 'duet' ? ' · capo spia' : ''}</span><span class="cod">${esc(codice)}</span></div>
  <div class="testa">${intestazione()}</div>
  ${scad}
  ${schede}
  ${mostraChiave && !fine ? htmlChiave() : ''}
  ${corpo}
  <div class="errore">${esc(errore)}</div>
  ${comandi}
  <div class="diario">${(st.log || []).slice(-4).map(esc).join('<br>')}</div>
  <div class="piedi"><button class="link" id="regole">Regole in breve</button></div>
  ${lente >= 0 ? `<div class="lente" id="lente">${htmlCarta(lente, mostraChiave)}<div class="piccolo">tocca per chiudere</div></div>` : ''}`;
  // eventi
  app.querySelectorAll('.scheda').forEach((b) => b.onclick = () => { vista = b.dataset.v; suona('click'); disegna(); });
  app.querySelectorAll('.griglia .carta').forEach((b) => b.onclick = () => toccaCarta(Number(b.dataset.i), azione));
  const le = document.getElementById('lente'); if (le) le.onclick = () => { lente = -1; disegna(); };
  const pa = document.getElementById('parola');
  if (pa) pa.oninput = (e) => { bozza = e.target.value; };
  app.querySelectorAll('.num').forEach((b) => b.onclick = () => { numero = Number(b.dataset.n); suona('click'); disegna(); });
  const ma = document.getElementById('manda');
  if (ma) ma.onclick = () => {
    const w = (bozza || '').trim();
    if (!w) { errore = 'Scrivi la parola dell\'indizio.'; disegna(); return; }
    if (/\s/.test(w)) { errore = 'L\'indizio deve essere una parola sola.'; disegna(); return; }
    errore = '';
    manda('indizio', { parola: w, numero });
    bozza = '';
    suona('tocca');
  };
  const vo = document.getElementById('vota');
  if (vo) vo.onclick = () => { if (scelta >= 0) { manda('voto', { i: scelta }); suona('click'); } };
  const ba = document.getElementById('basta');
  if (ba) ba.onclick = () => { manda('voto', { i: -2 }); suona('click'); };
  const ri = document.getElementById('ritira');
  if (ri) ri.onclick = () => { manda('voto', { i: -1 }); };
  document.getElementById('regole').onclick = regoleBrevi;
  aggiornaTempo();
  adattaParole();
}

// ogni parola sta su una riga sola, grande quanto la carta permette
const tela = document.createElement('canvas').getContext('2d');
function adattaParole() {
  app.querySelectorAll('.carta .su, .carta .giu, .carta .striscia').forEach((el) => {
    const w = el.clientWidth * 0.94, h = el.clientHeight || el.parentElement.clientHeight * 0.2;
    if (!w) return;
    const testo = el.textContent;
    tela.font = '100px Carta, sans-serif';
    const larga = tela.measureText(testo).width / 100;
    let fs = Math.min(w / Math.max(larga, 0.1), h * 0.9, el.classList.contains('su') ? 40 : 26);
    el.style.fontSize = Math.max(5, Math.floor(fs)) + 'px';
  });
}
window.addEventListener('resize', () => adattaParole());
document.fonts?.ready?.then(() => adattaParole());

function toccaCarta(i, azione) {
  const st = G.st, c = st.carte[i];
  const duet = G.modo === 'duet';
  const giaFatta = duet ? c.s === 'V' : !!c.s;
  if (azione !== 'tocca' || giaFatta || st.vincitore) {
    // fuori turno la carta si ingrandisce soltanto
    lente = i; disegna(); return;
  }
  if (duet && !st.morte && (st.datore === 'A' ? c.na : c.nb)) {
    errore = 'Questa carta è già un passante per chi ha dato l\'indizio.'; disegna(); return;
  }
  scelta = scelta === i ? -1 : i;
  errore = '';
  suona('click');
  disegna();
}

let timerTempo = null;
function aggiornaTempo() {
  clearTimeout(timerTempo);
  const el = document.getElementById('tempo');
  if (!el || !G?.scad) return;
  const r = Math.max(0, Math.round((G.scad - Date.now()) / 1000));
  el.textContent = `Clessidra: ${Math.floor(r / 60)}:${String(r % 60).padStart(2, '0')}`;
  if (r > 0) timerTempo = setTimeout(aggiornaTempo, 1000);
}

function regoleBrevi() {
  const d = document.createElement('div');
  d.className = 'lente regole';
  d.innerHTML = `<div class="foglio">
    <h2>Regole in breve</h2>
    <p><b>Capo spia:</b> guarda la chiave e dà <b>una parola e un numero</b>, ad esempio MARE 2. Niente gesti né commenti. Non si possono usare parole del tavolo, né loro parti o parenti stretti.</p>
    <p><b>Agenti:</b> discutete, toccate una carta e votatela. Se è vostra continuate (fino al numero dell'indizio più uno); un passante o un agente avversario chiude il turno; l'<b>assassino</b> fa perdere la partita.</p>
    <p><b>Zero e infinito:</b> con 0 o infinito potete toccare quante carte volete, almeno una.</p>
    <p><b>Duet:</b> cooperativo. Ognuno vede il suo lato della chiave e dà indizi all'altro. Trovate 15 agenti verdi entro i turni; un passante chiude il turno, un assassino fa fallire la missione. Finiti i turni: morte improvvisa.</p>
    <button class="bottone grigio">Chiudi</button></div>`;
  d.onclick = () => d.remove();
  document.body.appendChild(d);
}

// ---------------------------------------------------------------- avvio
if (codice && nome) entra(); else disegnaIngresso();
