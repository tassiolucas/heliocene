class_name Carta extends RefCounted
## A carta ilustrada: a mesma figura no hangar, na coleção e no guia.

## Nome e arquivo de cada arte, na ordem de Style.SKINS.
const STYLES := [
	["Guache", "res://assets/ilustracoes/%s.webp"],
	["Neon", "res://assets/ilustracoes/neon/%s.webp"],
	["Gravura", "res://assets/ilustracoes/gravura/%s.webp"],
]
const SHAPE := 4.0 / 3.0         # guache; os desenhos técnicos são quadrados
const ICON := {"tripulacao": "tripulacao", "propulsor": "queima", "robo": "robo", "refinaria": "refinaria", "gerador": "raio", "reator": "radiacao", "radiador": "radiador"}


static func color(kind: String) -> Color:
	return Style.TYPE_COLORS.get(kind, Style.DIM)


## Ilustração que preenche a largura, com os cantos arredondados.
## Sem dizer a arte, vale a escolhida nas opções.
static func art(id: String, radius: float = 10.0, shape: float = 0.0, style: int = -1) -> Control:
	style = Style.skin if style < 0 else style
	if shape <= 0.0:
		shape = SHAPE if style == Style.GUACHE else 1.15
	var hold := AspectRatioContainer.new()
	hold.ratio = shape
	hold.stretch_mode = AspectRatioContainer.STRETCH_WIDTH_CONTROLS_HEIGHT
	hold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# O contêiner de proporção não pede altura: ela acompanha a largura aqui.
	hold.resized.connect(func() -> void:
		var h: float = floorf(hold.size.x / shape)
		if absf(hold.custom_minimum_size.y - h) > 0.5:
			hold.set_deferred("custom_minimum_size", Vector2(hold.custom_minimum_size.x, h)))
	var mask := PanelContainer.new()
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.add_theme_stylebox_override("panel", Style.box(Color.WHITE, int(radius), Color.TRANSPARENT, 0))
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hold.add_child(mask)
	var pic := TextureRect.new()
	var path: String = STYLES[style][1] % id
	if ResourceLoader.exists(path):
		pic.texture = load(path)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.add_child(pic)
	return hold


## Figura da carta grande: inteira e, nos desenhos técnicos, com as chamadas.
static func big(db: ContentDB, id: String, width: float) -> Control:
	if not Style.technical():
		return art(id, 14.0)
	var hold: Control = art(id, 6.0, 1.0)
	hold.custom_minimum_size = Vector2(width, width)
	hold.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var over := Control.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tint: Color = color(db.kind_of(id))
	var marks: Array = db.calls.get(id, {}).get("neon" if Style.skin == Style.NEON else "gravura", [])
	over.draw.connect(func() -> void: _draw_calls(over, marks, tint))
	hold.add_child(over)
	return hold


## Cada chamada: o texto num canto, um fio até a peça e um ponto nela.
static func _draw_calls(c: Control, marks: Array, tint: Color) -> void:
	var k: float = c.size.x / 626.0
	var f: Font = Style.tag_font()
	var size: int = maxi(12, roundi(21.0 * k))
	for m: Array in marks:
		var corner: String = m[3]
		var to := Vector2(float(m[1]), float(m[2])) * c.size
		var at: Vector2 = {"a": Vector2(22, 44), "b": Vector2(604, 44), "c": Vector2(22, 606), "d": Vector2(604, 606), "l": Vector2(22, 170)}[corner] * k
		var wide: float = f.get_string_size(m[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var right: bool = corner in ["b", "d"]
		var y: float = at.y + (-float(size) - 4.0 * k if corner in ["c", "d"] else 9.0 * k)
		var line := PackedVector2Array([Vector2(at.x, y), Vector2(at.x + (-wide if right else wide), y), to])
		c.draw_polyline(line, Style.RAISED, 5.0, true)
		c.draw_polyline(line, tint, 1.6, true)
		c.draw_circle(to, 6.5, Style.RAISED, true, -1.0, true)
		c.draw_circle(to, 4.5, tint, true, -1.0, true)
		var start := Vector2(at.x - (wide if right else 0.0), at.y)
		c.draw_string_outline(f, start, m[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Style.RAISED)
		c.draw_string(f, start, m[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Style.INK)


## Alto da carta técnica: símbolo e nome do tipo, e o número da patente.
static func header(db: ContentDB, c: Dictionary) -> Control:
	var tint: Color = color(str(c["kind"]))
	var h: HBoxContainer = Style.row(10)
	var seal := PanelContainer.new()
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal.add_theme_stylebox_override("panel", Style.box(Color.TRANSPARENT, 10, tint, 6, 2))
	seal.add_child(Style.pic(str(ICON.get(str(c["kind"]), "info")), 24, tint))
	h.add_child(seal)
	h.add_child(Style.tag(db.kind_name(str(c["kind"])).to_upper(), 19, tint))
	h.add_child(Style.spacer())
	var n := 1
	for other: Dictionary in db.cards:
		if other["id"] == c["id"]:
			break
		n += 1
	h.add_child(Style.tag("PATENTE HC-%03d" % n, 15))
	return h


## Os números da carta, com ícone.
static func stats(c: Dictionary, size: int = 14) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 7)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if c.has("thruster"):
		f.add_child(Style.stat("empuxo", str(int(c["thruster"]["thrust"])), Style.WARN, size))
		f.add_child(Style.stat("queima", Game.num(float(c["thruster"]["consumption"])), Style.WATER, size))
	f.add_child(Style.stat("massa", str(int(c.get("mass", 0))), Style.DIM, size))
	f.add_child(Style.stat("radiacao", str(int(c.get("rad", 0))), Style.RAD, size))
	return f


## Carta da coleção. Tocar abre a carta grande.
static func small(db: ContentDB, c: Dictionary, action: Callable) -> PanelContainer:
	var tint: Color = color(str(c["kind"]))
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var look: StyleBoxFlat = Style.box(Style.RAISED, 14, Color(tint, 0.6), 8)
	look.border_width_top = 4
	card.add_theme_stylebox_override("panel", look)
	var v: VBoxContainer = Style.col(5)
	card.add_child(v)
	v.add_child(art(str(c["id"])))
	v.add_child(Style.tag(db.kind_name(str(c["kind"])), 12, tint))
	var name_: Label = Style.para(str(c["name"]), 15, Style.INK, 700)
	name_.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(name_)
	v.add_child(stats(c))
	card.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var at: Vector2 = (e as InputEventMouseButton).global_position
			if (e as InputEventMouseButton).pressed:
				card.set_meta("toque", at)
			elif at.distance_to(card.get_meta("toque", Vector2(-99, -99))) < 10.0:   # arrastar só rola
				action.call())
	return card
