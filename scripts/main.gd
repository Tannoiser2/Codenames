extends Control
## Nome in Codice - il tavolo sulla TV.
## Menu (classico, Immagini, Duet) -> sala con QR code -> partita -> fine; più tutorial e regolamento.
## I telefoni entrano con il QR code: i capi spia vedono la chiave e scrivono l'indizio, gli agenti votano le carte.

const ROSSO := Color("d23a2c")
const BLU := Color("2c7bbf")
const VERDE := Color("4caf3e")
const BEIGE := Color("d9c79a")
const ORO := Color("d9b45a")
const CARTA := Color("f2ead6")
const INCHIOSTRO := Color("1c1a17")
const PANNELLO := Color(0.06, 0.08, 0.11, 0.86)

var rete: Rete
var rng := RandomNumberGenerator.new()
var f_titolo: Font
var f_ui: Font
var f_ui_b: Font
var f_carta: Font
var tex := {}

var schermata := "menu"
var modo := "classico"
var opz := {"fantasma": "", "voto": "maggioranza", "clessidra": 0, "turni": 9, "errori": 9}
var st := {}
var posti := {}          # i -> {uid, nome, sq, ruolo}
var voti := {}           # posto -> carta votata (-2 = ci fermiamo)
var serie := {"R": 0, "B": 0, "duet_vinte": 0, "duet_giocate": 0}
var codice := ""
var url := ""
var qr_mod := ""
var scadenza := 0.0      # clessidra (secondi unix)
var avviso := {}
var _ver := 0
var _sporco := false
var _mosse_viste := -1

var sfondo: TextureRect
var contenuto: Control
var sopra: Control       # finestre di dialogo
var carte_nodi: Array = []
var ui := {}             # riferimenti agli elementi della partita

# tutorial
var tut_passo := 0
var tut_attesa := ""
var auto_inizia := false   # solo per le prove automatiche nel browser

func _ready() -> void:
	rng.randomize()
	f_titolo = load("res://assets/font/SpecialElite.ttf")
	f_ui = load("res://assets/font/Oswald-Regular.ttf")
	f_ui_b = load("res://assets/font/Oswald-Bold.ttf")
	f_carta = load("res://assets/font/DejaVuSans-Bold.ttf")
	var th := Theme.new()
	th.default_font = f_ui
	th.default_font_size = 26
	theme = th
	set_anchors_preset(Control.PRESET_FULL_RECT)
	sfondo = TextureRect.new()
	sfondo.texture = _t("img/mappamondo")
	sfondo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sfondo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	sfondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	sfondo.modulate = Color(0.75, 0.82, 0.95)
	add_child(sfondo)
	var vel := ColorRect.new()
	vel.color = Color(0.02, 0.03, 0.05, 0.3)
	vel.set_anchors_preset(Control.PRESET_FULL_RECT)
	vel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vel)
	contenuto = Control.new()
	contenuto.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(contenuto)
	sopra = Control.new()
	sopra.set_anchors_preset(Control.PRESET_FULL_RECT)
	sopra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sopra)
	rete = Rete.new()
	add_child(rete)
	rete.evento.connect(_evento)
	var s := rete.carica("codenames_serie")
	if s != "":
		var d = JSON.parse_string(s)
		if d is Dictionary:
			serie.merge(d, true)
	var o := rete.carica("codenames_opzioni")
	if o != "":
		var d2 = JSON.parse_string(o)
		if d2 is Dictionary:
			opz.merge(d2, true)
	for k in ["turni", "errori", "clessidra"]:
		opz[k] = int(opz[k])
	var p := rete.parametri()
	_menu()
	rete.avvia()
	# prove automatiche: ?prova=classico|immagini|duet|tutorial|regole
	if p.has("prova"):
		_prova(str(p.prova))

# ------------------------------------------------------------------ risorse
func _t(nome: String) -> Texture2D:
	if not tex.has(nome):
		tex[nome] = load("res://assets/%s.webp" % nome)
	return tex[nome]

func _tex_agente(id: String, k: int) -> Texture2D:
	match modo:
		"immagini":
			match id:
				"R": return _t("agenti/immagini/rosso%d" % (k % 7 + 1))
				"B": return _t("agenti/immagini/blu%d" % (k % 7 + 1))
				"N": return _t("agenti/immagini/passante%d" % (k % 4 + 1))
				_: return _t("agenti/immagini/assassino")
		"duet":
			match id:
				"V": return _t("agenti/duet/verde%d" % (k % 15 + 1))
				"N": return _t("agenti/duet/passante%d" % (k % 11 + 1))
				_: return _t("agenti/duet/assassino")
		_:
			match id:
				"R": return _t("agenti/classico/rosso%d" % (k % 2 + 1))
				"B": return _t("agenti/classico/blu%d" % (k % 2 + 1))
				"N": return _t("agenti/classico/passante%d" % (k % 2 + 1))
				_: return _t("agenti/classico/assassino")

func _col(id: String) -> Color:
	match id:
		"R": return ROSSO
		"B": return BLU
		"V": return VERDE
		"N": return BEIGE
		"A", "X": return Color(0.08, 0.08, 0.08)
	return ORO

# ------------------------------------------------------------------ mattoncini dell'interfaccia
func _box(col: Color, raggio := 14, bordo := 0, col_bordo := ORO) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(raggio)
	sb.set_border_width_all(bordo)
	sb.border_color = col_bordo
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

func _lab(testo: String, dim := 26, col := Color.WHITE, font: Font = null, centro := false) -> Label:
	var l := Label.new()
	l.text = testo
	l.add_theme_font_override("font", font if font else f_ui)
	l.add_theme_font_size_override("font_size", dim)
	l.add_theme_color_override("font_color", col)
	if centro:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _rich(testo: String, dim := 26, col := CARTA) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.add_theme_font_override("normal_font", f_ui)
	r.add_theme_font_override("bold_font", f_ui_b)
	r.add_theme_font_size_override("normal_font_size", dim)
	r.add_theme_font_size_override("bold_font_size", dim)
	r.add_theme_color_override("default_color", col)
	r.add_theme_constant_override("line_separation", 4)
	r.text = testo
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.custom_minimum_size.x = 300
	return r

func _bot(testo: String, cb: Callable, col := ROSSO, dim := 28, larg := 0) -> Button:
	var b := Button.new()
	b.text = testo
	b.add_theme_font_override("font", f_ui_b)
	b.add_theme_font_size_override("font_size", dim)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.45))
	b.add_theme_stylebox_override("normal", _box(col, 12, 3, Color(1, 1, 1, 0.25)))
	b.add_theme_stylebox_override("hover", _box(col.lightened(0.12), 12, 3, ORO))
	b.add_theme_stylebox_override("pressed", _box(col.darkened(0.2), 12, 3, ORO))
	b.add_theme_stylebox_override("disabled", _box(col.darkened(0.45), 12, 3, Color(1, 1, 1, 0.1)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(larg, 0)
	b.pressed.connect(func():
		rete.suono("click")
		cb.call())
	return b

func _pannello(col := PANNELLO, bordo := 2) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _box(col, 18, bordo, Color(ORO.r, ORO.g, ORO.b, 0.55))
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 14
	p.add_theme_stylebox_override("panel", sb)
	return p

func _svuota() -> void:
	for c in contenuto.get_children():
		c.queue_free()
	for c in sopra.get_children():
		c.queue_free()
	carte_nodi.clear()
	ui.clear()

func _margini(m: int) -> MarginContainer:
	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	for k in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + k, m)
	contenuto.add_child(mc)
	return mc

func _titolo(testo: String, dim := 96) -> Label:
	var l := _lab(testo, dim, CARTA, f_titolo, true)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 4)
	l.add_theme_constant_override("shadow_offset_y", 5)
	return l

# ------------------------------------------------------------------ menu
func _menu() -> void:
	schermata = "menu"
	_svuota()
	_pubblica()
	var mc := _margini(30)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	mc.add_child(v)
	var testa := VBoxContainer.new()
	testa.add_theme_constant_override("separation", 0)
	testa.add_child(_titolo("NOME IN CODICE", 92))
	testa.add_child(_lab("CODENAMES  ·  la versione per la TV di casa, con i telefoni come carte segrete", 28, ORO, f_ui, true))
	v.add_child(testa)
	var scatole := HBoxContainer.new()
	scatole.alignment = BoxContainer.ALIGNMENT_CENTER
	scatole.add_theme_constant_override("separation", 40)
	scatole.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scatole)
	for m in [["classico", "img/copertina_classico", "Nome in Codice", "2 squadre · 4-8 giocatori e più\n25 parole, 9 contro 8 agenti"],
			["immagini", "img/copertina_immagini", "Immagini", "2 squadre · 4-8 giocatori e più\n20 immagini, 8 contro 7 agenti"],
			["duet", "img/copertina_duet", "Duet", "cooperativo · 2 giocatori o 2 gruppi\n15 agenti verdi in 9 turni"]]:
		scatole.add_child(_scatola(m[0], m[1], m[2], m[3]))
	var giu := HBoxContainer.new()
	giu.alignment = BoxContainer.ALIGNMENT_CENTER
	giu.add_theme_constant_override("separation", 24)
	giu.add_child(_bot("Tutorial guidato", _tutorial, Color("3a5f7d"), 30, 300))
	giu.add_child(_bot("Regolamento", _regole.bind(0), Color("5b4a2e"), 30, 300))
	giu.add_child(_bot("Schermo intero", func(): rete.schermo_intero(), Color("333a44"), 30, 300))
	v.add_child(giu)
	var pie := _lab("Serie: Rossi %d - Blu %d   ·   Duet: %d missioni compiute su %d" % [serie.R, serie.B, serie.duet_vinte, serie.duet_giocate], 22, Color(1, 1, 1, 0.6), f_ui, true)
	v.add_child(pie)

func _scatola(m: String, img: String, nome: String, desc: String) -> Control:
	var p := _pannello()
	p.custom_minimum_size = Vector2(500, 0)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var t := TextureRect.new()
	t.texture = _t(img)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t.custom_minimum_size = Vector2(0, 200)
	t.mouse_filter = Control.MOUSE_FILTER_STOP
	t.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_scegli(m))
	v.add_child(t)
	v.add_child(_lab(nome, 44, CARTA, f_titolo, true))
	var d := _lab(desc, 24, Color(1, 1, 1, 0.8), f_ui, true)
	v.add_child(d)
	var opzioni := VBoxContainer.new()
	opzioni.add_theme_constant_override("separation", 8)
	v.add_child(opzioni)
	_righe_opzioni(m, opzioni)
	v.add_child(_bot("Gioca", _scegli.bind(m), VERDE.darkened(0.25) if m == "duet" else (ROSSO if m == "classico" else BLU), 34))
	return p

## pulsanti che cambiano valore a ogni tocco (niente menu a tendina)
func _righe_opzioni(m: String, box: VBoxContainer) -> void:
	for c in box.get_children():
		c.queue_free()
	var righe: Array = []
	if m == "duet":
		righe.append(["Turni: %d" % opz.turni, func(): opz.turni = 7 + (opz.turni - 6) % 5])
		righe.append(["Errori concessi: %d" % opz.errori, func(): opz.errori = 4 + (opz.errori - 3) % 6])
	else:
		var f := {"": "nessuna", "R": "i Rossi", "B": "i Blu"}
		righe.append(["Squadra fantasma: %s" % f[opz.fantasma], func(): opz.fantasma = {"": "B", "B": "R", "R": ""}[opz.fantasma]])
	righe.append(["Voto: %s" % ("maggioranza" if opz.voto == "maggioranza" else "basta un voto"), func(): opz.voto = "uno" if opz.voto == "maggioranza" else "maggioranza"])
	righe.append(["Clessidra: %s" % ("no" if opz.clessidra == 0 else "%d min" % (opz.clessidra / 60)), func(): opz.clessidra = (opz.clessidra + 60) % 240])
	for r in righe:
		var b := _bot(r[0], func():
			r[1].call()
			rete.salva("codenames_opzioni", JSON.stringify(opz))
			_righe_opzioni.call_deferred(m, box), Color("2b3440"), 22)
		box.add_child(b)

func _scegli(m: String) -> void:
	modo = m
	voti.clear()
	st = {}
	_sala()

# ------------------------------------------------------------------ sala d'attesa
func _sala() -> void:
	schermata = "sala"
	_svuota()
	_pubblica()
	rete.fase("attesa")
	var mc := _margini(36)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 30)
	mc.add_child(h)
	# a sinistra il QR
	var sx := _pannello(Color(0.95, 0.92, 0.84, 0.97))
	sx.custom_minimum_size = Vector2(560, 0)
	h.add_child(sx)
	var vs := VBoxContainer.new()
	vs.add_theme_constant_override("separation", 10)
	sx.add_child(vs)
	vs.add_child(_lab("Entrate con il telefono", 40, INCHIOSTRO, f_titolo, true))
	var q := Control.new()
	q.custom_minimum_size = Vector2(420, 420)
	q.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	q.draw.connect(_disegna_qr.bind(q))
	ui.qr = q
	vs.add_child(q)
	var cod := _lab("Codice: " + (codice if codice != "" else "..."), 54, INCHIOSTRO, f_ui_b, true)
	ui.codice = cod
	vs.add_child(cod)
	var u := _lab(url, 18, Color(0.25, 0.25, 0.25), f_ui, true)
	u.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	u.custom_minimum_size.x = 500
	ui.url = u
	vs.add_child(u)
	vs.add_child(_lab("Inquadra il QR code, scrivi il tuo nome,\nscegli squadra e ruolo.", 24, INCHIOSTRO, f_ui, true))
	# a destra le squadre
	var dx := VBoxContainer.new()
	dx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dx.add_theme_constant_override("separation", 18)
	h.add_child(dx)
	var nomi := {"classico": "Nome in Codice", "immagini": "Nome in Codice Immagini", "duet": "Nome in Codice Duet"}
	dx.add_child(_titolo(nomi[modo], 64))
	var sq := HBoxContainer.new()
	sq.add_theme_constant_override("separation", 24)
	sq.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dx.add_child(sq)
	ui.squadre = sq
	_aggiorna_sala()
	var info := _lab("", 24, ORO, f_ui, true)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui.info = info
	dx.add_child(info)
	var b := HBoxContainer.new()
	b.alignment = BoxContainer.ALIGNMENT_CENTER
	b.add_theme_constant_override("separation", 20)
	b.add_child(_bot("Menu", _menu, Color("333a44"), 28, 200))
	b.add_child(_bot("Mescola le squadre", _mescola_squadre, Color("5b4a2e"), 28, 320))
	var ini := _bot("Inizia la partita", _inizia, VERDE.darkened(0.2), 34, 380)
	ui.inizia = ini
	b.add_child(ini)
	dx.add_child(b)
	_aggiorna_sala()

func _lati() -> Array:
	return ["A", "Z"] if modo == "duet" else ["R", "B"]

func _aggiorna_sala() -> void:
	if schermata != "sala" or not ui.has("squadre"):
		return
	var box: HBoxContainer = ui.squadre
	for c in box.get_children():
		c.queue_free()
	for lato in _lati():
		var col := _col(lato) if lato in ["R", "B"] else (VERDE.darkened(0.35) if lato == "A" else VERDE.darkened(0.15))
		var p := _pannello(Color(col.r * 0.35, col.g * 0.35, col.b * 0.35, 0.9), 3)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 10)
		p.add_child(v)
		var titolo := Motore.nome_squadra(lato).to_upper()
		if lato == opz.fantasma and modo != "duet":
			titolo += "  (squadra fantasma)"
		v.add_child(_lab(titolo, 40, col.lightened(0.35), f_titolo, true))
		var nessuno := true
		var ord := posti.keys()
		ord.sort()
		for i in ord:
			var g: Dictionary = posti[i]
			if g.sq != lato:
				continue
			nessuno = false
			var riga := HBoxContainer.new()
			riga.add_theme_constant_override("separation", 12)
			var n := _lab(g.nome, 34, CARTA, f_ui_b)
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			n.clip_text = true
			riga.add_child(n)
			var r := "CAPO SPIA" if g.ruolo == "capo" else "AGENTE"
			if modo == "duet":
				r = "SPIA"
			riga.add_child(_lab(r, 24, ORO if g.ruolo == "capo" else Color(1, 1, 1, 0.7), f_ui_b))
			v.add_child(riga)
		if nessuno:
			v.add_child(_lab("nessuno ancora", 26, Color(1, 1, 1, 0.45), f_ui, true))
	var senza := []
	for i in posti:
		if not (posti[i].sq in _lati()):
			senza.append(posti[i].nome)
	var msg := _manca()
	if ui.has("info"):
		var t := ""
		if senza.size() > 0:
			t = "Stanno scegliendo la squadra: " + ", ".join(senza) + ".   "
		ui.info.text = t + (msg if msg != "" else "Tutto pronto!")
	if ui.has("inizia"):
		ui.inizia.disabled = msg != ""
	if auto_inizia and msg == "" and posti.size() >= 4:
		auto_inizia = false
		get_tree().create_timer(1.5).timeout.connect(_inizia)

## Cosa manca per iniziare ("" = si può)
func _manca() -> String:
	if modo == "duet":
		var a := 0
		var z := 0
		for i in posti:
			a += int(posti[i].sq == "A")
			z += int(posti[i].sq == "Z")
		if a == 0 or z == 0:
			return "Serve almeno un giocatore per il lato A e uno per il lato B."
		return ""
	for sq in ["R", "B"]:
		if sq == opz.fantasma:
			continue
		var capo := false
		for i in posti:
			if posti[i].sq == sq and posti[i].ruolo == "capo":
				capo = true
		if not capo:
			return "Manca il capo spia dei %s (deve avere il telefono per vedere la chiave)." % Motore.nome_squadra(sq)
	return ""

func _mescola_squadre() -> void:
	var lista := posti.keys()
	Motore._mescola(lista, rng)
	var lati := _lati()
	if modo != "duet" and opz.fantasma != "":
		lati = ["R" if opz.fantasma == "B" else "B"]
	var visti := {}
	for k in lista.size():
		var i = lista[k]
		var sq: String = lati[k % lati.size()]
		var ruolo := "agente"
		if modo != "duet" and not visti.has(sq):
			ruolo = "capo"
			visti[sq] = true
		posti[i].sq = sq
		posti[i].ruolo = ruolo
		rete.posto(int(i), {"sq": sq, "ruolo": ruolo})
	_aggiorna_sala()
	_pubblica()

func _disegna_qr(c: Control) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color.WHITE)
	if qr_mod == "":
		c.draw_string(f_ui, Vector2(40, c.size.y / 2), "Apro la stanza...", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, INCHIOSTRO)
		return
	var n := int(sqrt(float(qr_mod.length())))
	var lato := c.size.x / float(n + 4)
	for y in n:
		for x in n:
			if qr_mod[y * n + x] == "1":
				c.draw_rect(Rect2((x + 2) * lato, (y + 2) * lato, lato + 0.5, lato + 0.5), Color.BLACK)

# ------------------------------------------------------------------ partita
func _inizia() -> void:
	var o := opz.duplicate()
	o.modo = modo
	if modo == "duet":
		o.fantasma = ""
	st = Motore.nuova(o)
	voti.clear()
	_partita()
	rete.suono("tocca")

func _partita() -> void:
	schermata = "gioco"
	_svuota()
	rete.fase("gioco")
	_mosse_viste = -1
	var radice := HBoxContainer.new()
	radice.set_anchors_preset(Control.PRESET_FULL_RECT)
	radice.add_theme_constant_override("separation", 18)
	var mc := _margini(18)
	mc.add_child(radice)
	var lati := _lati()
	radice.add_child(_pannello_squadra(lati[0]))
	var centro := VBoxContainer.new()
	centro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centro.add_theme_constant_override("separation", 12)
	radice.add_child(centro)
	radice.add_child(_pannello_squadra(lati[1]))
	# in alto: l'indizio
	var testa := _pannello()
	testa.custom_minimum_size.y = 118
	centro.add_child(testa)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 20)
	testa.add_child(th)
	var turno := _lab("", 30, CARTA, f_ui_b)
	turno.custom_minimum_size.x = 270
	turno.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui.turno = turno
	th.add_child(turno)
	var ind := _lab("", 60, CARTA, f_titolo, true)
	ind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ind.clip_text = true
	ui.indizio = ind
	th.add_child(ind)
	var tent := _lab("", 26, ORO, f_ui_b)
	tent.custom_minimum_size.x = 250
	tent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tent.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui.tentativi = tent
	th.add_child(tent)
	# il tavolo
	var tavolo := Control.new()
	tavolo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tavolo.resized.connect(_disponi)
	ui.tavolo = tavolo
	centro.add_child(tavolo)
	var base := _t("carte/parola_duet") if modo == "duet" else _t("carte/parola")
	for i in st.carte.size():
		var c := Carta.new()
		var p = st.carte[i].p
		var tb := base if modo != "immagini" else _t("immagini/%03d" % int(p))
		c.prepara(i, modo, p, tb, f_carta, f_ui_b)
		c.toccata.connect(_tocco_tv)
		tavolo.add_child(c)
		carte_nodi.append(c)
	# in basso: diario e comandi
	var giu := HBoxContainer.new()
	giu.add_theme_constant_override("separation", 14)
	centro.add_child(giu)
	var dp := _pannello()
	dp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dp.custom_minimum_size.y = 96
	giu.add_child(dp)
	var diario := _rich("", 22, Color(1, 1, 1, 0.85))
	ui.diario = diario
	dp.add_child(diario)
	var com := HBoxContainer.new()
	com.add_theme_constant_override("separation", 10)
	giu.add_child(com)
	ui.scrivi = _bot("Scrivi indizio", _indizio_tv, Color("5b4a2e"), 24)
	com.add_child(ui.scrivi)
	ui.ferma = _bot("Ci fermiamo", _ferma_tv, Color("3a5f7d"), 24)
	com.add_child(ui.ferma)
	com.add_child(_bot("Altro", _altro, Color("333a44"), 24))
	_disponi.call_deferred()
	_aggiorna(false)

func _pannello_squadra(lato: String) -> Control:
	var col := _col(lato) if lato in ["R", "B"] else VERDE
	var p := _pannello(Color(col.r * 0.25, col.g * 0.25, col.b * 0.25, 0.9), 3)
	p.custom_minimum_size.x = 290
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	v.add_child(_lab(Motore.nome_squadra(lato).to_upper(), 46, col.lightened(0.4), f_titolo, true))
	var grande := _lab("", 120, CARTA, f_ui_b, true)
	ui["num_" + lato] = grande
	v.add_child(grande)
	var sotto := _lab("", 24, Color(1, 1, 1, 0.75), f_ui, true)
	sotto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui["sotto_" + lato] = sotto
	v.add_child(sotto)
	var gettoni := Control.new()
	gettoni.custom_minimum_size = Vector2(240, 100)
	gettoni.draw.connect(_disegna_gettoni.bind(gettoni, lato))
	ui["gettoni_" + lato] = gettoni
	v.add_child(gettoni)
	var gioc := VBoxContainer.new()
	gioc.add_theme_constant_override("separation", 2)
	gioc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ui["giocatori_" + lato] = gioc
	v.add_child(gioc)
	var qr := Control.new()
	qr.custom_minimum_size = Vector2(150, 150)
	qr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	qr.draw.connect(_disegna_qr.bind(qr))
	v.add_child(qr)
	ui["qr_" + lato] = qr
	v.add_child(_lab("Codice " + codice, 22, Color(1, 1, 1, 0.6), f_ui, true))
	return p

## gettoni: in Duet i turni rimasti (quadratini) e gli errori; altrove le carte agente rimaste
func _disegna_gettoni(c: Control, lato: String) -> void:
	if st.is_empty():
		return
	if modo == "duet":
		if lato == "A":
			var n: int = st.turni_max
			for k in n:
				var x := 6 + (k % 6) * 38
				var y := 6 + (k / 6) * 44
				var pieno: bool = k < st.turni
				c.draw_rect(Rect2(x, y, 32, 38), Color(0.12, 0.12, 0.12) if pieno else Color(1, 1, 1, 0.08), true)
				c.draw_rect(Rect2(x, y, 32, 38), VERDE if pieno else Color(1, 1, 1, 0.2), false, 2.0)
		else:
			var n: int = st.errori_max
			for k in n:
				var x := 6 + (k % 6) * 38
				var y := 6 + (k / 6) * 44
				var pieno: bool = k < st.errori
				c.draw_circle(Vector2(x + 16, y + 19), 15, BEIGE if pieno else Color(1, 1, 1, 0.08))
		return
	var tot := 0
	for cc in st.carte:
		if cc.id == lato:
			tot += 1
	var rest: int = st.rimasti[lato]
	for k in tot:
		var x := 6 + (k % 5) * 46
		var y := 6 + (k / 5) * 46
		var col := _col(lato)
		if k >= rest:
			col = Color(1, 1, 1, 0.1)
		c.draw_rect(Rect2(x, y, 40, 40), col, true)
		c.draw_rect(Rect2(x, y, 40, 40), Color(1, 1, 1, 0.35), false, 2.0)

func _disponi() -> void:
	if not ui.has("tavolo") or carte_nodi.is_empty():
		return
	var area: Vector2 = ui.tavolo.size
	var col: int = st.col
	var rig: int = st.rig
	var asp := 1.0 if modo == "immagini" else 500.0 / 296.0
	var gx := 0.07
	var gy := 0.24 if modo != "immagini" else 0.14
	# larghezza carta: il massimo che sta in orizzontale e in verticale (con lo spazio per i nomi delle proposte)
	var testa := 0.14   # spazio sopra la prima riga per i nomi delle proposte
	var w: float = min(area.x / (col + gx * (col - 1)), area.y / ((rig + gy * (rig - 1) + testa) / asp))
	var h: float = w / asp
	var tot := Vector2(w * col + w * gx * (col - 1), h * rig + h * gy * (rig - 1))
	var o := Vector2((area.x - tot.x) / 2, (area.y - tot.y - h * testa) / 2 + h * testa)
	for i in carte_nodi.size():
		var c: Carta = carte_nodi[i]
		c.position = o + Vector2((i % col) * w * (1 + gx), (i / col) * h * (1 + gy))
		c.size = Vector2(w, h)

## Aggiorna tavolo e pannelli dopo ogni mossa
func _aggiorna(anim := true) -> void:
	if st.is_empty() or carte_nodi.is_empty():
		return
	var nuovo_turno := false
	for i in st.carte.size():
		var c: Dictionary = st.carte[i]
		var n: Carta = carte_nodi[i]
		if modo == "duet":
			if c.s == "V" and n.scoperta == "":
				n.scopri("V", _tex_agente("V", i), VERDE, anim)
				if anim:
					rete.suono("salvo")
			elif c.s == "X" and n.scoperta == "":
				n.scopri("A", _tex_agente("A", i), Color(0.1, 0.1, 0.1), anim)
				if anim:
					rete.suono("sballa")
			if c.na:
				n.segna_passante(0, _tex_agente("N", i), anim)
			if c.nb:
				n.segna_passante(1, _tex_agente("N", i + 5), anim)
		elif c.s != "" and n.scoperta == "":
			n.scopri(c.s, _tex_agente(c.s, i), _col(c.s), anim)
			if anim:
				rete.suono({"A": "sballa", "N": "numero"}.get(c.s, "salvo" if c.s == st.get("turno", "") else "ferma"))
	# testi in alto
	var lato_turno := ""
	if modo == "duet":
		var ind := Motore.indovina(st)
		lato_turno = st.datore
		if st.morte:
			ui.turno.text = "MORTE IMPROVVISA"
			ui.indizio.text = "nessun indizio: solo agenti!"
			ui.tentativi.text = "ogni errore è fatale"
		elif st.fase == "indizio":
			ui.turno.text = "Indizio da: " + Motore.nome_squadra(st.datore)
			ui.indizio.text = "..."
			ui.tentativi.text = "Turni rimasti: %d" % st.turni
		else:
			ui.turno.text = "Indovina: " + Motore.nome_squadra(ind)
			ui.indizio.text = "%s  %s" % [st.indizio.parola, Motore.testo_numero(st.indizio.numero)]
			ui.tentativi.text = "Turni rimasti: %d" % st.turni
		ui.num_A.text = "%d" % (15 - st.trovati)
		ui.sotto_A.text = "agenti ancora da trovare\nturni rimasti:"
		ui.num_Z.text = "%d" % st.trovati
		ui.sotto_Z.text = "agenti trovati su 15\nerrori ancora concessi:"
	else:
		lato_turno = st.turno
		var nome := Motore.nome_squadra(st.turno)
		var col := _col(st.turno)
		ui.turno.add_theme_color_override("font_color", col.lightened(0.3))
		if st.fase == "indizio":
			ui.turno.text = "Turno dei %s" % nome
			ui.indizio.text = "Il capo spia pensa..."
			ui.tentativi.text = ""
		else:
			ui.turno.text = "Turno dei %s" % nome
			ui.indizio.text = "%s  %s" % [st.indizio.parola, Motore.testo_numero(st.indizio.numero)]
			var r := Motore.tocchi_rimasti(st)
			ui.tentativi.text = ("Tentativi: senza limite" if r < 0 else "Tentativi rimasti: %d" % r)
		for sq in ["R", "B"]:
			ui["num_" + sq].text = str(st.rimasti[sq])
			ui["sotto_" + sq].text = "agenti da contattare" + ("\n(squadra fantasma)" if st.fantasma == sq else "")
	if schermata == "gioco" or schermata == "fine":
		ui.indizio.add_theme_font_size_override("font_size", 60 if ui.indizio.text.length() < 22 else 42)
	for k in _lati():
		ui["gettoni_" + k].queue_redraw()
	_aggiorna_giocatori(lato_turno)
	# diario: gli ultimi indizi e le ultime mosse
	var righe: Array = st.log.slice(max(0, st.log.size() - 3))
	ui.diario.text = "\n".join(righe)
	ui.scrivi.visible = st.fase == "indizio" and st.vincitore == "" and schermata != "tutorial"
	ui.ferma.visible = st.fase == "ricerca" and st.vincitore == "" and not st.get("morte", false) and schermata != "tutorial"
	ui.ferma.disabled = st.tentativi == 0
	_aggiorna_voti()
	# clessidra
	if st.mosse != _mosse_viste:
		nuovo_turno = true
		_mosse_viste = st.mosse
	if nuovo_turno and opz.clessidra > 0 and st.fase == "ricerca" and st.vincitore == "":
		if st.tentativi == 0:
			scadenza = Time.get_unix_time_from_system() + opz.clessidra
	elif st.fase != "ricerca":
		scadenza = 0
	if st.vincitore != "" and schermata == "gioco":
		_fine()
	_pubblica()

func _aggiorna_giocatori(lato_turno: String) -> void:
	for lato in _lati():
		if not ui.has("giocatori_" + lato):
			continue
		var box: VBoxContainer = ui["giocatori_" + lato]
		for c in box.get_children():
			c.queue_free()
		for i in posti:
			var g: Dictionary = posti[i]
			if g.sq != lato:
				continue
			var t: String = g.nome
			if g.ruolo == "capo" and modo != "duet":
				t += "  (capo)"
			var l := _lab(t, 26, ORO if lato == lato_turno else Color(1, 1, 1, 0.7), f_ui_b if g.ruolo == "capo" else f_ui, true)
			l.clip_text = true
			l.custom_minimum_size.x = 240
			box.add_child(l)

func _aggiorna_voti() -> void:
	var per: Dictionary = {}
	for s in voti:
		var i: int = voti[s]
		if i >= 0 and posti.has(s):
			if not per.has(i):
				per[i] = []
			per[i].append(posti[s].nome)
	var col := VERDE if modo == "duet" else _col(st.get("turno", "R"))
	for i in carte_nodi.size():
		carte_nodi[i].proposte(per.get(i, []), col)

func _process(_d: float) -> void:
	if _sporco:
		_sporco = false
		_invia()
	if scadenza > 0 and schermata == "gioco" and not st.is_empty():
		var resto := scadenza - Time.get_unix_time_from_system()
		if ui.has("tentativi"):
			var r := Motore.tocchi_rimasti(st)
			var base := ("Tentativi: senza limite" if r < 0 else "Tentativi rimasti: %d" % r) if modo != "duet" else "Turni rimasti: %d" % st.turni
			ui.tentativi.text = base + "\nTempo: %d:%02d" % [int(resto) / 60, int(resto) % 60]
		if resto <= 0:
			scadenza = 0
			rete.suono("sballa")
			Motore.tempo_scaduto(st, rng)
			voti.clear()
			_aggiorna()

# ------------------------------------------------------------------ azioni dalla TV
func _tocco_tv(i: int) -> void:
	if schermata == "tutorial":
		_tut_tocco(i)
		return
	if schermata != "gioco" or st.vincitore != "":
		return
	if modo == "duet" and st.morte:
		if not Motore.toccabile(st, i):
			return
		_conferma("Chi tocca %s?" % _nome_carta(i), [["Lato A", func(): _gira(i, "A")], ["Lato B", func(): _gira(i, "Z")], ["Annulla", func(): pass]])
		return
	if not Motore.toccabile(st, i):
		if st.fase == "indizio":
			_avviso_tv("Prima serve l'indizio del capo spia.")
		return
	_conferma("Toccare %s?" % _nome_carta(i), [["Sì, tocca", func(): _gira(i)], ["No", func(): pass]])

func _abbandona() -> void:
	_conferma("Abbandonare la partita?", [["Sì, torna alla sala", _torna_sala], ["No", func(): pass]])

func _torna_sala() -> void:
	st = {}
	_sala()

func _nome_carta(i: int) -> String:
	return str(st.carte[i].p) if modo != "immagini" else "questa immagine"

func _gira(i: int, lato_morte := "") -> void:
	if modo == "duet" and st.morte and lato_morte != "":
		st.datore = "Z" if lato_morte == "A" else "A"
	var esito := Motore.tocca(st, i, rng)
	if esito == "":
		return
	voti.clear()
	_aggiorna()

func _ferma_tv() -> void:
	var e := Motore.passa(st, rng)
	if e != "":
		_avviso_tv(e)
		return
	voti.clear()
	_aggiorna()

func _altro() -> void:
	var scelte: Array = []
	if modo != "duet" and st.fase == "ricerca" and st.vincitore == "":
		scelte.append(["Indizio non valido (penalità)", func():
			Motore.penalita(st, rng)
			voti.clear()
			_aggiorna()])
	scelte.append(["Regolamento", func(): _regole(0, true)])
	scelte.append(["Schermo intero", func(): rete.schermo_intero()])
	scelte.append(["Abbandona la partita", _abbandona])
	scelte.append(["Continua a giocare", func(): pass])
	_conferma("Menu della partita", scelte)

## indizio scritto sulla TV (per chi dice l'indizio a voce)
func _indizio_tv() -> void:
	var fondo := _velo()
	var p := _pannello(Color(0.95, 0.92, 0.84, 0.98))
	p.set_anchors_preset(Control.PRESET_CENTER)
	fondo.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	v.add_child(_lab("Scrivi l'indizio", 44, INCHIOSTRO, f_titolo, true))
	var le := LineEdit.new()
	le.placeholder_text = "una parola"
	le.add_theme_font_override("font", f_ui_b)
	le.add_theme_font_size_override("font_size", 44)
	le.custom_minimum_size = Vector2(700, 80)
	le.alignment = HORIZONTAL_ALIGNMENT_CENTER
	le.max_length = 24
	v.add_child(le)
	var err := _lab("", 24, ROSSO.darkened(0.2), f_ui_b, true)
	err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	err.custom_minimum_size.x = 700
	v.add_child(err)
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	v.add_child(g)
	for n in [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, -1]:
		var nn: int = n
		g.add_child(_bot("Infinito" if nn < 0 else str(nn), func():
			var e := Motore.dai_indizio(st, le.text, nn)
			if e != "":
				err.text = e
				return
			fondo.queue_free()
			_aggiorna(), Color("2b3440"), 30, 100 if nn >= 0 else 200))
	v.add_child(_bot("Annulla", func(): fondo.queue_free(), Color("555555"), 26))
	p.position = (size - p.get_combined_minimum_size()) / 2
	le.grab_focus.call_deferred()

func _velo() -> ColorRect:
	var fondo := ColorRect.new()
	fondo.color = Color(0, 0, 0, 0.6)
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo.mouse_filter = Control.MOUSE_FILTER_STOP
	sopra.add_child(fondo)
	return fondo

func _conferma(testo: String, scelte: Array) -> void:
	var fondo := _velo()
	var p := _pannello(Color(0.08, 0.1, 0.13, 0.97))
	fondo.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var l := _lab(testo, 40, CARTA, f_titolo, true)
	v.add_child(l)
	for s in scelte:
		var cb: Callable = s[1]
		v.add_child(_bot(s[0], func():
			fondo.queue_free()
			cb.call(), Color("2b3440") if s != scelte[0] else ROSSO.darkened(0.1), 30, 480))
	await get_tree().process_frame
	p.position = (size - p.size) / 2

func _avviso_tv(t: String) -> void:
	var l := _lab(t, 34, Color.WHITE, f_ui_b, true)
	var p := _pannello(Color(0.5, 0.1, 0.08, 0.95))
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sopra.add_child(p)
	await get_tree().process_frame
	p.position = Vector2((size.x - p.size.x) / 2, size.y * 0.12)
	var t2 := create_tween()
	t2.tween_interval(2.2)
	t2.tween_property(p, "modulate:a", 0.0, 0.5)
	t2.tween_callback(p.queue_free)

# ------------------------------------------------------------------ fine partita
func _fine() -> void:
	schermata = "fine"
	rete.fase("fine")
	scadenza = 0
	var vinto := false
	var titolo := ""
	var sotto := ""
	if modo == "duet":
		serie.duet_giocate += 1
		vinto = st.vincitore == "V"
		if vinto:
			serie.duet_vinte += 1
			titolo = "MISSIONE COMPIUTA"
			sotto = "Tutti i 15 agenti contattati con %d turni ancora a disposizione." % st.turni
		else:
			titolo = "MISSIONE FALLITA"
			sotto = {"assassino": "Avete toccato un assassino.", "morte": "Un errore durante la morte improvvisa.", "errori": "Troppi passanti toccati."}.get(st.motivo, "")
		rete.suono("vittoria" if vinto else "sballa")
	else:
		serie[st.vincitore] += 1
		titolo = "VINCONO I %s" % Motore.nome_squadra(st.vincitore).to_upper()
		sotto = {"assassino": "La squadra avversaria ha toccato l'assassino.", "agenti": "Tutti gli agenti sono stati contattati.", "fantasma": "La squadra fantasma ha finito per prima."}.get(st.motivo, "")
		rete.suono("vittoria")
	rete.salva("codenames_serie", JSON.stringify(serie))
	ui.turno.text = "Partita finita"
	ui.tentativi.text = ""
	ui.indizio.text = titolo
	# si scoprono tutte le identità
	for i in st.carte.size():
		var c: Dictionary = st.carte[i]
		if modo == "duet":
			var col := VERDE if (c.a == "V" or c.b == "V") else (Color(0.05, 0.05, 0.05) if (c.a == "A" or c.b == "A") else BEIGE)
			carte_nodi[i].rivela(col)
		else:
			carte_nodi[i].rivela(_col(c.id))
	_pubblica()
	await get_tree().create_timer(1.4).timeout
	if schermata != "fine":
		return
	var fondo := Control.new()
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sopra.add_child(fondo)
	var p := _pannello(Color(0.06, 0.07, 0.09, 0.95), 4)
	fondo.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var col_t := VERDE if modo == "duet" and vinto else (_col(st.vincitore) if modo != "duet" else ROSSO)
	var lt := _titolo(titolo, 76)
	lt.add_theme_color_override("font_color", col_t.lightened(0.3))
	v.add_child(lt)
	v.add_child(_lab(sotto, 30, CARTA, f_ui, true))
	if modo == "duet":
		v.add_child(_lab("Missioni compiute: %d su %d" % [serie.duet_vinte, serie.duet_giocate], 30, ORO, f_ui_b, true))
	else:
		v.add_child(_lab("Serie: Rossi %d  -  Blu %d" % [serie.R, serie.B], 34, ORO, f_ui_b, true))
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 16)
	h.add_child(_bot("Rivincita", _inizia, VERDE.darkened(0.2), 30, 260))
	h.add_child(_bot("Cambia squadre", _sala, Color("5b4a2e"), 30, 260))
	h.add_child(_bot("Guarda il tavolo", _bottone_ritorno.bind(p), Color("2b3440"), 30, 260))
	h.add_child(_bot("Menu", _menu, Color("333a44"), 30, 200))
	v.add_child(h)
	await get_tree().process_frame
	p.position = Vector2((size.x - p.size.x) / 2, size.y * 0.3)
	p.scale = Vector2(0.7, 0.7)
	p.pivot_offset = p.size / 2
	create_tween().tween_property(p, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _bottone_ritorno(p: Control) -> void:
	p.visible = false
	var b := _bot("Mostra il risultato", func(): p.visible = true, ORO.darkened(0.4), 26)
	sopra.add_child(b)
	b.position = Vector2(size.x - 380, 30)
	b.pressed.connect(func(): b.queue_free())

# ------------------------------------------------------------------ rete
func _evento(e: Dictionary) -> void:
	match e.get("e", ""):
		"stanza":
			codice = str(e.codice)
			url = str(e.url)
			qr_mod = rete.qr(url)
			if ui.has("codice"):
				ui.codice.text = "Codice: " + codice
				ui.url.text = url
			for k in ["qr", "qr_R", "qr_B", "qr_A", "qr_Z"]:
				if ui.has(k):
					ui[k].queue_redraw()
			_pubblica()
		"posto":
			var i := int(e.i)
			var vecchio: Dictionary = posti.get(i, {})
			posti[i] = {"uid": str(e.uid), "nome": str(e.nome), "sq": str(e.get("sq", "")), "ruolo": str(e.get("ruolo", ""))}
			if vecchio.is_empty():
				rete.suono("tocca")
			_aggiorna_sala()
			if schermata == "gioco":
				_aggiorna_giocatori(st.get("datore", st.get("turno", "")))
			_pubblica()
		"via":
			posti.erase(int(e.i))
			voti.erase(int(e.i))
			_aggiorna_sala()
			_pubblica()
		"azione":
			_azione(int(e.s), str(e.k), str(e.v))

func _azione(s: int, k: String, v: String) -> void:
	if not posti.has(s):
		return
	var g: Dictionary = posti[s]
	var d = JSON.parse_string(v) if v != "" else {}
	if not d is Dictionary:
		d = {}
	if schermata != "gioco" or st.is_empty() or st.vincitore != "":
		return
	match k:
		"indizio":
			var puo := false
			if modo == "duet":
				puo = g.sq == st.datore
			else:
				puo = g.sq == st.turno and g.ruolo == "capo"
			if not puo:
				_avvisa(s, "Non tocca a te dare l'indizio.")
				return
			var e := Motore.dai_indizio(st, str(d.get("parola", "")), int(d.get("numero", 1)))
			if e != "":
				_avvisa(s, e)
				return
			rete.suono("tocca")
			voti.clear()
			_aggiorna()
		"voto":
			var i := int(d.get("i", -1))
			if not _puo_votare(g):
				_avvisa(s, "Adesso non tocca alla tua squadra.")
				return
			if i == -1:
				voti.erase(s)
			else:
				voti[s] = i
			rete.suono("click")
			_controlla_voti(g)
			_aggiorna_voti()
			_pubblica()

func _puo_votare(g: Dictionary) -> bool:
	if st.fase != "ricerca":
		return false
	if modo == "duet":
		return st.morte or g.sq == Motore.indovina(st)
	return g.sq == st.turno and g.ruolo != "capo"

## quanti voti servono e se una carta (o «ci fermiamo») li ha raggiunti
func _controlla_voti(g: Dictionary) -> void:
	var squadra: Array = []
	for i in posti:
		if _puo_votare(posti[i]) and (modo != "duet" or not st.morte or posti[i].sq == g.sq):
			squadra.append(i)
	var serve := 1 if opz.voto == "uno" else int(squadra.size() / 2) + 1
	var conta := {}
	for s in voti:
		if s in squadra:
			conta[voti[s]] = conta.get(voti[s], 0) + 1
	for scelta in conta:
		if conta[scelta] >= serve:
			voti.clear()
			if scelta == -2:
				var e := Motore.passa(st, rng)
				if e != "":
					_avviso_tv(e)
			else:
				_gira(int(scelta), g.sq if (modo == "duet" and st.morte) else "")
				return
			_aggiorna()
			return

func _avvisa(s: int, t: String) -> void:
	avviso = {"s": s, "t": t, "n": Time.get_ticks_msec()}
	_pubblica()

func _pubblica() -> void:
	_sporco = true

func _invia() -> void:
	_ver += 1
	var pp := {}
	for i in posti:
		pp[str(i)] = {"n": posti[i].nome, "sq": posti[i].sq, "r": posti[i].ruolo}
	var vv := {}
	for s in voti:
		vv[str(s)] = voti[s]
	var s2 := st.duplicate(true)
	if s2.has("log"):
		s2.log = s2.log.slice(max(0, s2.log.size() - 12))
	rete.stato({
		"ver": _ver, "sch": schermata, "modo": modo, "st": s2, "posti": pp, "voti": vv, "opz": opz,
		"serie": serie, "scad": int(scadenza * 1000), "avviso": avviso,
	})

# ------------------------------------------------------------------ regolamento
func _regole(pag: int, da_partita := false) -> void:
	var fondo := _velo()
	fondo.color = Color(0.02, 0.03, 0.05, 0.92)
	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	for k in ["left", "right"]:
		mc.add_theme_constant_override("margin_" + k, 160)
	for k in ["top", "bottom"]:
		mc.add_theme_constant_override("margin_" + k, 40)
	fondo.add_child(mc)
	var p := _pannello(Color(0.95, 0.92, 0.84, 0.99), 4)
	mc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var pg: Array = Testi.REGOLE[pag]
	var testa := HBoxContainer.new()
	var tl := _lab(pg[0], 52, INCHIOSTRO, f_titolo)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	testa.add_child(tl)
	testa.add_child(_lab("pagina %d di %d" % [pag + 1, Testi.REGOLE.size()], 24, Color(0.4, 0.35, 0.3), f_ui))
	v.add_child(testa)
	var r := _rich(pg[1], 33, INCHIOSTRO)
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(r)
	var indice := HFlowContainer.new()
	indice.add_theme_constant_override("h_separation", 8)
	indice.add_theme_constant_override("v_separation", 8)
	for k in Testi.REGOLE.size():
		var kk: int = k
		var b := _bot(str(k + 1), func():
			fondo.queue_free()
			_regole(kk, da_partita), ROSSO if k == pag else Color("6b5d45"), 22, 54)
		indice.add_child(b)
	v.add_child(indice)
	var giu := HBoxContainer.new()
	giu.add_theme_constant_override("separation", 16)
	giu.alignment = BoxContainer.ALIGNMENT_CENTER
	var ind := _bot("Indietro", func():
		fondo.queue_free()
		_regole(pag - 1, da_partita), Color("6b5d45"), 28, 220)
	ind.disabled = pag == 0
	giu.add_child(ind)
	giu.add_child(_bot("Chiudi", func(): fondo.queue_free(), Color("333a44"), 28, 220))
	var av := _bot("Avanti", func():
		fondo.queue_free()
		_regole(pag + 1, da_partita), ROSSO, 28, 220)
	av.disabled = pag >= Testi.REGOLE.size() - 1
	giu.add_child(av)
	v.add_child(giu)

# ------------------------------------------------------------------ tutorial
func _tutorial() -> void:
	modo = "classico"
	var tav: Array = []
	for c in Testi.TUTORIAL_TAVOLO:
		tav.append(c[0])
	st = Motore.nuova({"modo": "classico", "seme": 1, "tavolo": tav})
	for i in 25:
		st.carte[i].id = Testi.TUTORIAL_TAVOLO[i][1]
	st.inizia = "R"
	st.turno = "R"
	st.rimasti = {"R": 9, "B": 8}
	st.fantasma = ""
	st.log = ["Inizia la squadra dei Rossi: ha un agente in più da trovare."]
	voti.clear()
	_partita()
	schermata = "tutorial"
	_aggiorna(false)
	tut_passo = 0
	_tut_mostra()

func _cerca(parola: String) -> int:
	for i in st.carte.size():
		if st.carte[i].p == parola:
			return i
	return -1

func _tut_mostra() -> void:
	for c in sopra.get_children():
		c.queue_free()
	var passo: Array = Testi.TUTORIAL[tut_passo]
	var azioni: PackedStringArray = str(passo[2]).split(";")
	tut_attesa = ""
	for a in azioni:
		if a.begins_with("indizio:"):
			var pz := a.split(":")
			if st.fase == "indizio":
				Motore.dai_indizio(st, pz[1], int(pz[2]))
				_aggiorna()
		elif a == "passa":
			Motore.passa(st, rng)
			_aggiorna()
		elif a.begins_with("tocca:"):
			tut_attesa = a.substr(6)
			var i := _cerca(tut_attesa)
			if i >= 0:
				carte_nodi[i].evidenzia(ORO)
		elif a.begins_with("evidenzia:"):
			var i := _cerca(a.substr(10))
			if i >= 0:
				carte_nodi[i].evidenzia(Color(0.1, 0.1, 0.1))
	# il riquadro del racconto, in basso sopra il tavolo
	var p := _pannello(Color(0.96, 0.93, 0.85, 0.97), 4)
	sopra.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 24)
	p.add_child(h)
	if "chiave" in azioni:
		h.add_child(_chiave_tutorial())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.custom_minimum_size.x = 900
	h.add_child(v)
	var testa := HBoxContainer.new()
	var tl := _lab(passo[0], 44, INCHIOSTRO, f_titolo)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	testa.add_child(tl)
	testa.add_child(_lab("%d / %d" % [tut_passo + 1, Testi.TUTORIAL.size()], 24, Color(0.4, 0.35, 0.3)))
	v.add_child(testa)
	v.add_child(_rich(passo[1], 27, INCHIOSTRO))
	var giu := HBoxContainer.new()
	giu.alignment = BoxContainer.ALIGNMENT_END
	giu.add_theme_constant_override("separation", 14)
	giu.add_child(_bot("Esci", _menu, Color("555555"), 26, 150))
	if tut_attesa != "":
		giu.add_child(_lab("Tocca la carta %s sul tavolo" % tut_attesa, 28, ROSSO.darkened(0.2), f_ui_b))
	elif "fine" in azioni:
		giu.add_child(_bot("Torna al menu", _menu, VERDE.darkened(0.2), 28, 260))
	else:
		giu.add_child(_bot("Avanti", _tut_avanti, ROSSO, 28, 220))
	v.add_child(giu)
	await get_tree().process_frame
	p.position = Vector2((size.x - p.size.x) / 2, size.y - p.size.y - 140)

func _tut_avanti() -> void:
	tut_passo = min(tut_passo + 1, Testi.TUTORIAL.size() - 1)
	_tut_mostra()

func _tut_tocco(i: int) -> void:
	if tut_attesa == "" or st.carte[i].p != tut_attesa:
		return
	Motore.tocca(st, i, rng)
	_aggiorna()
	tut_attesa = ""
	await get_tree().create_timer(1.3).timeout
	_tut_avanti()

## la chiave del tutorial disegnata con la cornice e le piastrelle originali
func _chiave_tutorial() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(330, 330)
	c.draw.connect(func():
		var cornice := _t("chiavi/cornice_rossa")
		c.draw_texture_rect(cornice, Rect2(Vector2.ZERO, c.custom_minimum_size), false)
		var k := 330.0 / 500.0
		var g := {"x": 71, "y": 67, "px": 71.4, "py": 71.0}
		for i in 25:
			var id: String = Testi.TUTORIAL_TAVOLO[i][1]
			var lato := 66.0 * k
			var cx: float = (g.x + g.px * (i % 5 + 0.5)) * k
			var cy: float = (g.y + g.py * (i / 5 + 0.5)) * k
			c.draw_texture_rect(_t("chiavi/tessera_" + id), Rect2(cx - lato / 2, cy - lato / 2, lato, lato), false))
	return c

# ------------------------------------------------------------------ prove automatiche (?prova=...)
func _prova(cosa: String) -> void:
	await get_tree().create_timer(0.5).timeout
	if cosa == "tutorial":
		_tutorial()
	elif cosa.begins_with("sala_"):
		modo = cosa.substr(5)
		auto_inizia = true
		_sala()
	elif cosa == "regole" or cosa.begins_with("regole_"):
		_regole(int(cosa.substr(7)) if cosa.length() > 6 else 0)
	elif cosa.begins_with("tutorial_"):
		_tutorial()
		for k in int(cosa.substr(9)):
			if tut_attesa != "":
				Motore.tocca(st, _cerca(tut_attesa), rng)
				_aggiorna(false)
			tut_passo += 1
			_tut_mostra()
	elif cosa in ["classico", "immagini", "duet"] or cosa.begins_with("fine_"):
		modo = cosa.substr(5) if cosa.begins_with("fine_") else cosa
		var d := modo == "duet"
		posti = {0: {"uid": "a", "nome": "Anna", "sq": "A" if d else "R", "ruolo": "capo"},
			1: {"uid": "b", "nome": "Bruno", "sq": "Z" if d else "R", "ruolo": "agente"},
			2: {"uid": "c", "nome": "Carla", "sq": "A" if d else "B", "ruolo": "capo"},
			3: {"uid": "d", "nome": "Dario", "sq": "Z" if d else "B", "ruolo": "agente"}}
		_sala()
		await get_tree().create_timer(0.5).timeout
		_inizia()
		if cosa.begins_with("fine_"):
			# la partita finisce subito sull'assassino, per fotografare la fine
			await get_tree().create_timer(1.0).timeout
			if st.fase == "indizio":
				Motore.dai_indizio(st, "PROVA", 1)
			for i in st.carte.size():
				if Motore.chiave(st, i, st.get("datore", "A")) == "A":
					_gira(i)
					break
