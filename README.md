# Nome in Codice (Codenames) — versione digitale

Il gioco di parole delle spie di Vlaada Chvátil per la TV di casa, con i telefoni dei giocatori come carte segrete.
Tre giochi in uno: **Nome in Codice** (parole), **Nome in Codice Immagini** e **Nome in Codice Duet** (cooperativo per due).

Si gioca su https://tannoiser2.github.io/Codenames/

## Come si gioca

- **La TV** (o un iPad collegato alla TV) è il tavolo: carte, indizio di turno, tentativi, punteggio della serie e diario.
  Le carte si girano con un'animazione e la carta dell'agente le copre.
- **Il telefono**: si entra inquadrando il QR code (o con il codice di 4 lettere), si sceglie squadra e ruolo.
  - il **capo spia** vede la carta chiave originale con le parole al loro posto e scrive l'indizio (parola e numero);
  - gli **agenti** toccano una carta per proporla (il nome compare sulla TV) e la votano: con la maggioranza della
    squadra la TV la gira. Allo stesso modo si vota «Ci fermiamo».
  - in **Duet** ognuno vede il proprio lato della chiave, dà gli indizi all'altro e indovina su quelli del compagno.
- Chi non ha il telefono può toccare le carte direttamente sulla TV; i capi spia devono avere il telefono per la chiave.

Opzioni: squadra fantasma (2-3 giocatori), voto a maggioranza o con un solo voto, clessidra (1-3 minuti),
turni (7-11) ed errori concessi (4-9) in Duet. **Tutorial guidato** con una partita di prova e **regolamento** completo
a pagine (senza barre di scorrimento), anche in breve sul telefono.

## Le carte

Tutto viene dai tre moduli di Tabletop Simulator (in `Desktop/Ludoteca/Codenames`), elaborati da `tools/prepara_carte.py`:

- **carte parola in italiano con la grafica originale**: dalla carta originale è stata tolta la parola inglese
  (dritta e capovolta) e il gioco ci scrive la parola italiana con lo stesso carattere. Mazzi in `tools/parole_classico.txt`
  (440 parole) e `tools/parole_duet.txt` (425 parole, nessuna in comune): tradotti dagli originali e, dove la traduzione
  perdeva il doppio senso, sostituiti con parole italiane che ne hanno uno. `tools/unisci_parole.py --scrivi` li controlla
  (doppioni, parole in comune) e scrive `assets/parole.json`;
- **carte chiave**: generate a ogni partita (sempre valide) e disegnate con la cornice e le piastrelle originali
  (luci rosse o blu per chi inizia, versione 5x4 per Immagini, versione verde per Duet con la distribuzione della scatola);
- **agenti**, passanti e assassini delle tre scatole; le **277 carte immagine** di Pictures.

## Struttura

- `scripts/motore.gd` — regole dei tre giochi (stato in un Dictionary, mandato così com'è ai telefoni)
- `scripts/main.gd` — la TV: menu, sala con QR, partita, fine, tutorial, regolamento
- `scripts/carta.gd` — la carta sul tavolo (parola o immagine, giro animato, nomi delle proposte, passanti di Duet)
- `scripts/testi.gd` — regolamento e passi del tutorial
- `scripts/rete.gd` + `web/js/ponte.js` + `web/js/rete.js` — stanza su Firebase (radice `codenames`, regola comune
  della ludoteca), telefoni, suoni, QR
- `web/telefono.html`, `web/js/telefono.js`, `web/css/telefono.css` — la pagina leggera dei telefoni

## Prove

```
godot --headless --path . -s tests/motore.gd        # 4500 partite automatiche nei tre giochi
python3 tools/controlla_glifi.py                     # nessun carattere mancante nei font
tools/costruisci_web.sh godot && python3 tests/browser.py classico   # TV + 4 telefoni nel browser
python3 tests/foto.py                                # menu, tutorial, regolamento, iPad
```

## Pubblicazione

Solo su richiesta: Actions → *Pubblica* → *Run workflow*, oppure un commit con `[pubblica]` nel messaggio.
La ludoteca privata su Cloudflare prende il pacchetto da qui (nessun segreto in questo repository).
