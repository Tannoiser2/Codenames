class_name Carta
extends Control
## Una carta sul tavolo della TV: parola (dritta e capovolta, sulla carta originale) oppure immagine.
## Quando si scopre si gira e la copre la carta dell'agente (o del passante, o dell'assassino).

signal toccata(i: int)

const ROSSO := Color("d23a2c")
const BLU := Color("2c7bbf")
const VERDE := Color("49a83c")
const BEIGE := Color("e6d6a8")
const SCURO := Color("15181d")

var i := 0
var modo := "classico"
var parola := ""
var scoperta := ""
var _font: Font
var _font_ui: Font
var base: TextureRect
var lab: Label
var lab_giu: Label
var copri: TextureRect
var striscia: Label
var velo: ColorRect
var chips: HBoxContainer
var segni: Array = []      # segni dei passanti (Duet): [lato A, lato B]
var _luce := 0.0
var _colore_luce := Color.WHITE
var _tw: Tween
var attiva := true

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false

func prepara(indice: int, m: String, p, tex_base: Texture2D, font: Font, font_ui: Font) -> void:
	i = indice
	modo = m
	_font = font
	_font_ui = font_ui
	base = TextureRect.new()
	base.texture = tex_base
	base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	base.stretch_mode = TextureRect.STRETCH_SCALE
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	if modo != "immagini":
		parola = str(p)
		lab = _etichetta(Color("111111"))
		lab.text = parola
		lab_giu = _etichetta(Color(0.36, 0.33, 0.26, 0.85))
		lab_giu.text = parola
		add_child(lab_giu)
		add_child(lab)
	copri = TextureRect.new()
	copri.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	copri.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	copri.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copri.visible = false
	copri.clip_contents = true
	add_child(copri)
	striscia = Label.new()
	striscia.add_theme_font_override("font", _font)
	striscia.add_theme_color_override("font_color", Color.WHITE)
	striscia.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	striscia.add_theme_constant_override("outline_size", 6)
	striscia.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	striscia.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	striscia.mouse_filter = Control.MOUSE_FILTER_IGNORE
	striscia.visible = false
	striscia.text = parola
	add_child(striscia)
	for k in 2:
		var s := TextureRect.new()
		s.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		s.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.visible = false
		add_child(s)
		segni.append(s)
	velo = ColorRect.new()
	velo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	velo.color = Color(0, 0, 0, 0)
	add_child(velo)
	chips = HBoxContainer.new()
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chips.alignment = BoxContainer.ALIGNMENT_CENTER
	chips.add_theme_constant_override("separation", 4)
	add_child(chips)
	resized.connect(_adatta)
	_adatta()

func _etichetta(c: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", _font)
	l.add_theme_color_override("font_color", c)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.clip_text = false
	return l

## dimensione del carattere più grande che fa stare il testo in w x h
func _misura(testo: String, w: float, h: float, mx: int) -> int:
	var s := mx
	while s > 8:
		var d := _font.get_string_size(testo, HORIZONTAL_ALIGNMENT_LEFT, -1, s)
		if d.x <= w and d.y <= h:
			break
		s -= 1
	return s

func _adatta() -> void:
	if base == null:
		return
	var w := size.x
	var h := size.y
	pivot_offset = size / 2
	if modo == "immagini":
		# la carta immagine ha il suo bordo chiaro
		base.position = size * 0.05
		base.size = size * 0.9
	else:
		base.position = Vector2.ZERO
		base.size = size
	copri.position = Vector2.ZERO
	copri.size = size
	velo.position = Vector2.ZERO
	velo.size = size
	if lab:
		# zone misurate sulla carta originale (500 x 296)
		var z := Rect2(w * 0.15, h * 0.635, w * 0.71, h * 0.245)
		lab.position = z.position
		lab.size = z.size
		lab.add_theme_font_size_override("font_size", _misura(parola, z.size.x * 0.94, z.size.y * 0.95, int(h * 0.17)))
		var zg := Rect2(w * 0.075, h * 0.32, w * 0.62, h * 0.17)
		lab_giu.position = zg.position
		lab_giu.size = zg.size
		lab_giu.pivot_offset = zg.size / 2
		lab_giu.rotation = PI
		lab_giu.add_theme_font_size_override("font_size", _misura(parola, zg.size.x * 0.94, zg.size.y, int(h * 0.12)))
	striscia.position = Vector2(0, h * 0.74)
	striscia.size = Vector2(w, h * 0.24)
	striscia.add_theme_font_size_override("font_size", _misura(parola, w * 0.9, h * 0.22, int(h * 0.13)) if parola != "" else 10)
	var lato := h * 0.42
	segni[0].position = Vector2(w * 0.03, h - lato - h * 0.03)
	segni[1].position = Vector2(w * 0.97 - lato, h - lato - h * 0.03)
	for s in segni:
		s.size = Vector2(lato, lato)
	chips.position = Vector2(0, -h * 0.13)
	chips.size = Vector2(w, h * 0.22)

## Scopre la carta: si gira e mostra l'agente. col = colore della luce (rosso, blu, beige, nero, verde)
func scopri(id: String, tex: Texture2D, col: Color, anim := true) -> void:
	scoperta = id
	attiva = false
	if not anim:
		copri.texture = tex
		copri.visible = true
		striscia.visible = parola != ""
		return
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "scale", Vector2(1.12, 1.12), 0.18).set_trans(Tween.TRANS_SINE)
	_tw.tween_property(self, "scale", Vector2(0.0, 1.12), 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tw.tween_callback(func():
		copri.texture = tex
		copri.visible = true
		striscia.visible = parola != "")
	_tw.tween_property(self, "scale", Vector2(1.12, 1.12), 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.tween_property(self, "scale", Vector2.ONE, 0.2)
	_colore_luce = col
	var tl := create_tween()
	tl.tween_property(self, "_luce", 1.0, 0.4).set_delay(0.4)
	tl.tween_property(self, "_luce", 0.0, 1.4)

## Duet: un passante toccato su indizio di un lato (0 = A, 1 = B)
func segna_passante(lato: int, tex: Texture2D, anim := true) -> void:
	var s: TextureRect = segni[lato]
	s.texture = tex
	if s.visible:
		return
	s.visible = true
	if anim:
		s.scale = Vector2(0.2, 0.2)
		s.pivot_offset = s.size / 2
		create_tween().tween_property(s, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Fine partita: tinta dell'identità sulle carte rimaste coperte
func rivela(col: Color) -> void:
	if scoperta != "":
		return
	create_tween().tween_property(velo, "color", Color(col.r, col.g, col.b, 0.62), 0.6)

func togli_velo() -> void:
	velo.color = Color(0, 0, 0, 0)

func proposte(nomi: Array, col: Color) -> void:
	for c in chips.get_children():
		c.queue_free()
	for n in nomi:
		var p := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(10)
		sb.border_color = Color.WHITE
		sb.set_border_width_all(2)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		p.add_theme_stylebox_override("panel", sb)
		var l := Label.new()
		l.text = str(n)
		l.add_theme_font_override("font", _font_ui)
		l.add_theme_font_size_override("font_size", int(max(14.0, size.y * 0.11)))
		l.add_theme_color_override("font_color", Color.WHITE)
		p.add_child(l)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chips.add_child(p)
	if nomi.size() > 0:
		_colore_luce = col
		_luce = max(_luce, 0.55)
	elif _tw == null or not _tw.is_running():
		_luce = 0.0
	queue_redraw()

func evidenzia(col: Color) -> void:
	_colore_luce = col
	var t := create_tween().set_loops(3)
	t.tween_property(self, "_luce", 1.0, 0.35)
	t.tween_property(self, "_luce", 0.15, 0.35)

func _process(_d: float) -> void:
	if _luce > 0.01:
		queue_redraw()

func _draw() -> void:
	if _luce > 0.01:
		var r := Rect2(Vector2(-6, -6), size + Vector2(12, 12))
		var c := _colore_luce
		c.a = _luce
		draw_rect(r, c, false, 6.0)
		c.a = _luce * 0.35
		draw_rect(r.grow(5), c, false, 4.0)
	# ombra sotto la carta
	draw_rect(Rect2(Vector2(4, 6), size), Color(0, 0, 0, 0.35), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.95, 0.92, 0.85) if modo == "immagini" else Color(0, 0, 0, 0), true)

func _gui_input(e: InputEvent) -> void:
	if not attiva:
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		toccata.emit(i)
		accept_event()
