class_name Carta extends RefCounted
## A carta ilustrada: a mesma figura no hangar, na coleção e no guia.

const ART := "res://assets/ilustracoes/%s.webp"
const SHAPE := 4.0 / 3.0


static func color(kind: String) -> Color:
	return Style.TYPE_COLORS.get(kind, Style.DIM)


## Ilustração que preenche a largura, com os cantos arredondados.
static func art(id: String, radius: float = 10.0) -> Control:
	var hold := AspectRatioContainer.new()
	hold.ratio = SHAPE
	hold.stretch_mode = AspectRatioContainer.STRETCH_WIDTH_CONTROLS_HEIGHT
	hold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# O contêiner de proporção não pede altura: ela acompanha a largura aqui.
	hold.resized.connect(func() -> void:
		var h: float = floorf(hold.size.x / SHAPE)
		if absf(hold.custom_minimum_size.y - h) > 0.5:
			hold.set_deferred("custom_minimum_size", Vector2(0, h)))
	var mask := PanelContainer.new()
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.add_theme_stylebox_override("panel", Style.box(Color.WHITE, int(radius), Color.TRANSPARENT, 0))
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hold.add_child(mask)
	var pic := TextureRect.new()
	if ResourceLoader.exists(ART % id):
		pic.texture = load(ART % id)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.add_child(pic)
	return hold


## Os números da carta, com ícone.
static func stats(c: Dictionary, size: int = 14) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 7)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if c.has("thruster"):
		f.add_child(Style.stat("empuxo", str(int(c["thruster"]["thrust"])), Style.WARN, size))
		f.add_child(Style.stat("queima", Game.num(float(c["thruster"]["consumption"])), Style.WATER, size))
	f.add_child(Style.stat("massa", str(int(c.get("mass", 0))), Style.DIM, size))
	f.add_child(Style.stat("radiacao", str(int(c.get("rad", 0))), Color("c4a5ff"), size))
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
	v.add_child(Style.label(db.kind_name(str(c["kind"])), 12, tint, 700))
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
