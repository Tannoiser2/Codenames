class_name Motore
extends RefCounted
## Le regole di Nome in Codice, Nome in Codice Immagini e Nome in Codice Duet.
## Lo stato è un Dictionary semplice (si manda così com'è ai telefoni e si salva).
##
## Classico e Immagini: carte[i] = {p, id, s}
##   p = parola (classico) o numero dell'immagine; id = identità segreta R/B/N/A
##   (Rosso, Blu, passante Neutro, Assassino); s = "" coperta, altrimenti l'identità scoperta.
## Duet: carte[i] = {p, a, b, s, na, nb}
##   a, b = identità sulla chiave del lato A e del lato B: V (agente verde), N (passante), A (assassino)
##   s = "V" se l'agente è stato trovato; na / nb = passante già toccato su indizio di A / di B.

const PAROLE_FILE := "res://assets/parole.json"
const N_IMMAGINI := 277

static var _parole := {}

static func parole(mazzo: String) -> Array:
	if _parole.is_empty():
		var f := FileAccess.open(PAROLE_FILE, FileAccess.READ)
		if f:
			_parole = JSON.parse_string(f.get_as_text())
	return _parole.get(mazzo, [])

static func altra(sq: String) -> String:
	return "B" if sq == "R" else "R"

static func nome_squadra(sq: String) -> String:
	match sq:
		"R": return "Rossi"
		"B": return "Blu"
		"A": return "Lato A"
		"Z": return "Lato B"
	return ""

## Crea una partita nuova.
## opz: modo (classico/immagini/duet), fantasma ("" / "R" / "B": squadra senza agenti, gioca da sola),
##      turni e errori (Duet), seme (per le prove)
static func nuova(opz: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	if opz.has("seme"):
		rng.seed = int(opz.seme)
	else:
		rng.randomize()
	var modo: String = opz.get("modo", "classico")
	var col := 5
	var rig := 4 if modo == "immagini" else 5
	var n := col * rig
	var st := {
		"modo": modo, "col": col, "rig": rig, "carte": [], "fase": "indizio", "indizio": {},
		"tentativi": 0, "vincitore": "", "motivo": "", "log": [], "mosse": 0,
	}
	# le carte del tavolo
	var pesca: Array = []
	if modo == "immagini":
		for k in N_IMMAGINI:
			pesca.append(k)
	else:
		pesca = parole("duet" if modo == "duet" else "classico").duplicate()
	_mescola(pesca, rng)
	if opz.has("tavolo"):
		pesca = opz.tavolo.duplicate()
	if modo == "duet":
		var chiave := chiave_duet(rng)
		for i in n:
			st.carte.append({"p": pesca[i], "a": chiave[i][0], "b": chiave[i][1], "s": "", "na": false, "nb": false})
		st.turni = int(opz.get("turni", 9))
		st.turni_max = st.turni
		st.errori = int(opz.get("errori", 9))
		st.errori_max = st.errori
		st.trovati = 0
		st.datore = "A" if rng.randi() % 2 == 0 else "Z"
		st.morte = false
		_log(st, "Nuova missione Duet: %d agenti da trovare in %d turni." % [15, st.turni])
		return st
	var inizia := "R" if rng.randi() % 2 == 0 else "B"
	var ids: Array = []
	var tanti := 9 if modo == "classico" else 8
	var neutri := 7 if modo == "classico" else 4
	for k in tanti:
		ids.append(inizia)
	for k in tanti - 1:
		ids.append(altra(inizia))
	for k in neutri:
		ids.append("N")
	ids.append("A")
	_mescola(ids, rng)
	for i in n:
		st.carte.append({"p": pesca[i], "id": ids[i], "s": ""})
	st.inizia = inizia
	st.turno = inizia
	st.rimasti = {"R": ids.count("R"), "B": ids.count("B")}
	st.fantasma = opz.get("fantasma", "")
	_log(st, "Inizia la squadra dei %s: ha un agente in più da trovare." % nome_squadra(inizia))
	if st.fantasma == inizia:
		_turno_fantasma(st, rng)
	return st

## Chiave di Duet: per ogni carta [lato A, lato B]. Distribuzione della scatola originale:
## 3 verdi per entrambi, 5 V/N, 1 V/A, 5 N/V, 1 A/V, 1 A/A, 1 A/N, 1 N/A, 7 N/N
static func chiave_duet(rng: RandomNumberGenerator) -> Array:
	var k: Array = []
	for x in 3: k.append(["V", "V"])
	for x in 5: k.append(["V", "N"])
	k.append(["V", "A"])
	for x in 5: k.append(["N", "V"])
	k.append(["A", "V"])
	k.append(["A", "A"])
	k.append(["A", "N"])
	k.append(["N", "A"])
	for x in 7: k.append(["N", "N"])
	_mescola(k, rng)
	return k

static func _mescola(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t

static func _log(st: Dictionary, s: String) -> void:
	st.log.append(s)
	while st.log.size() > 40:
		st.log.pop_front()

## La parola dell'indizio è valida? Risponde "" se va bene, altrimenti il motivo.
static func indizio_valido(st: Dictionary, parola: String, numero: int) -> String:
	var w := parola.strip_edges().to_upper()
	if w == "":
		return "Scrivi una parola."
	if w.length() > 24:
		return "La parola è troppo lunga."
	if numero < -1 or numero > 9:
		return "Il numero va da 0 a 9 (oppure infinito)."
	if st.modo != "immagini":
		for c in st.carte:
			var p: String = str(c.p).to_upper()
			if c.s == "" or st.modo == "duet":
				if p == w:
					return "%s è una parola sul tavolo: non si può usare." % w
				if w.length() >= 4 and p.length() >= 4 and (p.begins_with(w) or w.begins_with(p)):
					return "%s somiglia troppo a %s, che è sul tavolo." % [w, p]
	return ""

## Il capo spia (o in Duet chi dà l'indizio) dice l'indizio.
static func dai_indizio(st: Dictionary, parola: String, numero: int) -> String:
	if st.vincitore != "" or st.fase != "indizio":
		return "Non è il momento dell'indizio."
	var e := indizio_valido(st, parola, numero)
	if e != "":
		return e
	st.indizio = {"parola": parola.strip_edges().to_upper(), "numero": numero}
	st.tentativi = 0
	st.fase = "ricerca"
	st.mosse += 1
	var chi: String = nome_squadra(st.datore) if st.modo == "duet" else nome_squadra(st.turno)
	_log(st, "%s: indizio «%s %s»." % [chi, st.indizio.parola, testo_numero(numero)])
	return ""

static func testo_numero(n: int) -> String:
	return "infinito" if n < 0 else str(n)

## Quante carte si possono ancora toccare in questo turno (-1 = senza limite)
static func tocchi_rimasti(st: Dictionary) -> int:
	if st.modo == "duet":
		return -1
	var n: int = st.indizio.get("numero", 0)
	if n <= 0:
		return -1
	return n + 1 - st.tentativi

## Si può toccare la carta i? (in Duet "lato" è il lato di chi tocca)
static func toccabile(st: Dictionary, i: int) -> bool:
	if st.vincitore != "" or i < 0 or i >= st.carte.size():
		return false
	var c: Dictionary = st.carte[i]
	if st.modo == "duet":
		if c.s == "V":
			return false
		if st.morte:
			return true
		if st.fase != "ricerca":
			return false
		return not (c.na if st.datore == "A" else c.nb)
	return st.fase == "ricerca" and c.s == ""

## Un agente tocca una carta. Risponde l'esito: R, B, N, A (classico) o V, N, A (Duet); "" se non valido.
static func tocca(st: Dictionary, i: int, rng: RandomNumberGenerator = null) -> String:
	if not toccabile(st, i):
		return ""
	st.mosse += 1
	var c: Dictionary = st.carte[i]
	var nome: String = str(c.p) if st.modo != "immagini" else "l'immagine %d" % (i + 1)
	if st.modo == "duet":
		return _tocca_duet(st, i, nome)
	var id: String = c.id
	c.s = id
	st.tentativi += 1
	var sq: String = st.turno
	match id:
		"A":
			st.vincitore = altra(sq)
			st.motivo = "assassino"
			st.fase = "fine"
			_log(st, "%s toccano %s: è l'ASSASSINO! Vincono i %s." % [nome_squadra(sq), nome, nome_squadra(altra(sq))])
		"N":
			_log(st, "%s toccano %s: un passante innocente. Il turno passa." % [nome_squadra(sq), nome])
			_fine_turno(st, rng)
		_:
			st.rimasti[id] -= 1
			if id == sq:
				_log(st, "%s toccano %s: è un loro agente!" % [nome_squadra(sq), nome])
			else:
				_log(st, "%s toccano %s: è un agente dei %s. Il turno passa." % [nome_squadra(sq), nome, nome_squadra(id)])
			if st.rimasti[id] == 0:
				st.vincitore = id
				st.motivo = "agenti"
				st.fase = "fine"
				_log(st, "I %s hanno contattato tutti i loro agenti: vittoria!" % nome_squadra(id))
			elif id != sq:
				_fine_turno(st, rng)
			elif tocchi_rimasti(st) == 0:
				_log(st, "Tentativi finiti per questo indizio.")
				_fine_turno(st, rng)
	return id

static func _tocca_duet(st: Dictionary, i: int, nome: String) -> String:
	var c: Dictionary = st.carte[i]
	var dat: String = st.datore
	var id: String = c.a if dat == "A" else c.b
	var chi := nome_squadra("Z" if dat == "A" else "A")
	st.tentativi += 1
	if id == "V":
		c.s = "V"
		st.trovati += 1
		_log(st, "%s tocca %s: agente trovato! (%d su 15)" % [chi, nome, st.trovati])
		if st.trovati >= 15:
			st.vincitore = "V"
			st.motivo = "agenti"
			st.fase = "fine"
			_log(st, "Tutti i 15 agenti sono stati contattati: missione compiuta!")
		elif not st.morte and _verdi_da_trovare(st, dat) == 0:
			_log(st, "Sulla chiave di %s non restano agenti: il turno finisce." % nome_squadra(dat))
			_fine_turno_duet(st)
		return "V"
	if id == "A" or st.morte:
		if id == "A":
			c.s = "X"
		elif dat == "A":
			c.na = true
		else:
			c.nb = true
		st.vincitore = "X"
		st.motivo = "assassino" if id == "A" else "morte"
		st.fase = "fine"
		if id == "A":
			_log(st, "%s tocca %s: è un ASSASSINO! Missione fallita." % [chi, nome])
		else:
			_log(st, "%s tocca %s: un passante, e in morte improvvisa non si sbaglia. Missione fallita." % [chi, nome])
		return id
	# passante
	if dat == "A":
		c.na = true
	else:
		c.nb = true
	st.errori -= 1
	_log(st, "%s tocca %s: un passante innocente. Il turno finisce." % [chi, nome])
	if st.errori < 0:
		st.vincitore = "X"
		st.motivo = "errori"
		st.fase = "fine"
		_log(st, "Troppi errori: missione fallita.")
		return "N"
	_fine_turno_duet(st)
	return "N"

static func _verdi_da_trovare(st: Dictionary, lato: String) -> int:
	var n := 0
	for c in st.carte:
		if c.s != "V" and (c.a if lato == "A" else c.b) == "V":
			n += 1
	return n

## La squadra (o in Duet chi indovina) decide di fermarsi.
static func passa(st: Dictionary, rng: RandomNumberGenerator = null) -> String:
	if st.vincitore != "" or st.fase != "ricerca":
		return "Non si può passare adesso."
	if st.tentativi == 0:
		return "Bisogna toccare almeno una carta prima di fermarsi."
	st.mosse += 1
	if st.modo == "duet":
		_log(st, "%s si ferma." % nome_squadra("Z" if st.datore == "A" else "A"))
		_fine_turno_duet(st)
	else:
		_log(st, "%s si fermano." % nome_squadra(st.turno))
		_fine_turno(st, rng)
	return ""

## Clessidra: il tempo della squadra è finito, il turno passa comunque.
static func tempo_scaduto(st: Dictionary, rng: RandomNumberGenerator = null) -> void:
	if st.vincitore != "" or st.fase != "ricerca":
		return
	st.mosse += 1
	if st.modo == "duet":
		if st.morte:
			return
		_log(st, "Tempo scaduto!")
		_fine_turno_duet(st)
	else:
		_log(st, "Tempo scaduto per i %s!" % nome_squadra(st.turno))
		_fine_turno(st, rng)

## Indizio non valido: il turno della squadra finisce e, come penalità, l'altra squadra
## copre uno dei propri agenti (qui scelto a caso).
static func penalita(st: Dictionary, rng: RandomNumberGenerator = null) -> void:
	if st.modo == "duet" or st.vincitore != "" or st.fase != "ricerca":
		return
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	st.mosse += 1
	var sq: String = st.turno
	var avv := altra(sq)
	_log(st, "Indizio non valido dei %s: il turno finisce e i %s coprono un loro agente." % [nome_squadra(sq), nome_squadra(avv)])
	var liberi: Array = []
	for i in st.carte.size():
		if st.carte[i].s == "" and st.carte[i].id == avv:
			liberi.append(i)
	if not liberi.is_empty():
		var i: int = liberi[rng.randi_range(0, liberi.size() - 1)]
		st.carte[i].s = avv
		st.rimasti[avv] -= 1
		st.ultimo_fantasma = i
		if st.rimasti[avv] == 0:
			st.vincitore = avv
			st.motivo = "agenti"
			st.fase = "fine"
			return
	_fine_turno(st, rng)

static func _fine_turno(st: Dictionary, rng: RandomNumberGenerator) -> void:
	st.turno = altra(st.turno)
	st.fase = "indizio"
	st.indizio = {}
	st.tentativi = 0
	if st.fantasma == st.turno and st.vincitore == "":
		_turno_fantasma(st, rng)

## Variante per 2-3 giocatori: la squadra fantasma non ha agenti al tavolo e a ogni turno
## scopre da sola uno dei suoi agenti (scelto a caso).
static func _turno_fantasma(st: Dictionary, rng: RandomNumberGenerator) -> void:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var sq: String = st.turno
	var liberi: Array = []
	for i in st.carte.size():
		if st.carte[i].s == "" and st.carte[i].id == sq:
			liberi.append(i)
	if liberi.is_empty():
		return
	var i: int = liberi[rng.randi_range(0, liberi.size() - 1)]
	st.carte[i].s = sq
	st.rimasti[sq] -= 1
	st.ultimo_fantasma = i
	var nome: String = str(st.carte[i].p) if st.modo != "immagini" else "un'immagine"
	_log(st, "La squadra fantasma dei %s copre %s." % [nome_squadra(sq), nome])
	if st.rimasti[sq] == 0:
		st.vincitore = sq
		st.motivo = "fantasma"
		st.fase = "fine"
		_log(st, "La squadra fantasma ha finito i suoi agenti: avete perso la corsa contro il tempo.")
		return
	st.turno = altra(sq)
	st.fase = "indizio"

static func _fine_turno_duet(st: Dictionary) -> void:
	st.indizio = {}
	st.tentativi = 0
	st.turni -= 1
	if st.vincitore != "":
		return
	if st.turni <= 0:
		st.morte = true
		st.fase = "ricerca"
		_log(st, "Il tempo è finito: MORTE IMPROVVISA. Niente più indizi, ogni carta toccata deve essere un agente.")
		return
	# di solito si alterna; se uno dei due non ha più agenti sulla sua chiave, gli indizi li dà l'altro
	var prossimo: String = "Z" if st.datore == "A" else "A"
	if _verdi_da_trovare(st, prossimo) == 0:
		prossimo = st.datore
	st.datore = prossimo
	st.fase = "indizio"
	_log(st, "Turni rimasti: %d. Ora dà l'indizio %s." % [st.turni, nome_squadra(prossimo)])

## Chi indovina in Duet (il lato opposto a chi dà l'indizio)
static func indovina(st: Dictionary) -> String:
	return "Z" if st.datore == "A" else "A"

## Identità della carta per la chiave di un lato (Duet) o la chiave unica (altri modi)
static func chiave(st: Dictionary, i: int, lato := "") -> String:
	var c: Dictionary = st.carte[i]
	if st.modo == "duet":
		return c.a if lato == "A" else c.b
	return c.id
