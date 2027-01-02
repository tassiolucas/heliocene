class_name Style extends RefCounted
## Aparência da interface: cores, fontes, ícones e peças prontas.
## Tudo é pensado para o dedo: alvo mínimo de 44 pontos.

const TOUCH := 48.0
# No espaço o fundo é sempre escuro: textos soltos sobre ele usam estas.
const SKY_INK := Color("eaf1fb")
const SKY_DIM := Color("93a3bf")
const SKY_WATER := Color("6cc4ff")

## Artes das cartas, na ordem das opções. Cada uma traz o visual dos menus.
enum {GUACHE, NEON, GRAVURA}
const SKINS := [
	{   # pôster pintado: azul-noite e cantos redondos
		"INK": "eaf1fb", "SOFT": "cfd9ea", "DIM": "93a3bf", "PANEL": "0b1120f5", "RAISED": "16213a", "LINE": "2b3a59",
		"CARD": "0f1729eb", "BACK": "0a1020", "SHADE": "050912", "NOTE": "14233f", "NOTE_LINE": "36507f", "NOTE_WARN": "3b2414",
		"TEAL": "5ee0c0", "GOLD": "ffe08a", "WARN": "f8b26a", "WATER": "6cc4ff", "DANGER": "ff8d8d", "RAD": "c4a5ff",
		"ON": "12352f", "ON_GOLD": "3a3216", "ON_WATER": "0b2036", "FAINT": "ffffff1c", "SIGNAL": "ffe08a", "GRID": "00000000",
		"TITLE": "ffffff", "TITLE_SHADOW": "00000099",
		"strong": ["5ee0c0", "04231c", "00000000"], "golden": ["ffe08a", "2b2104", "00000000"],
		"types": {"tripulacao": "6cc4ff", "propulsor": "f8b26a", "gerador": "7be08f", "carga": "b3bfd2", "robo": "ff9a8a", "refinaria": "f3d35e", "reator": "d59bff", "radiador": "6fe3e1"},
		"players": ["ffe08a", "5ec8ff", "ff8fb0", "a5e86b", "c9a2ff"],
	},
	{   # esquema em neon: preto e traço de luz
		"INK": "eef4ff", "SOFT": "c6d6f2", "DIM": "8ea3c9", "PANEL": "000000f2", "RAISED": "000000", "LINE": "2f5b93",
		"CARD": "000000e6", "BACK": "000000", "SHADE": "000000", "NOTE": "000000", "NOTE_LINE": "3f8fe0", "NOTE_WARN": "1c0d02",
		"TEAL": "4fe9c4", "GOLD": "ffd84d", "WARN": "ff9d4d", "WATER": "6cc4ff", "DANGER": "ff7f9c", "RAD": "d58bff",
		"ON": "04261f", "ON_GOLD": "2a2204", "ON_WATER": "001020", "FAINT": "6cc4ff2b", "SIGNAL": "ffd84d", "GRID": "6cc4ff17",
		"TITLE": "ffffff", "TITLE_SHADOW": "3aa0ff73",
		"strong": ["04261f", "4fe9c4", "4fe9c4"], "golden": ["2a2204", "ffd84d", "ffd84d"],
		"types": {"tripulacao": "6cc4ff", "propulsor": "ff9d4d", "gerador": "6df08c", "carga": "b3bfd2", "robo": "ff7f9c", "refinaria": "ffd84d", "reator": "d58bff", "radiador": "4fe9e4"},
		"players": ["ffd84d", "5ec8ff", "ff7fb0", "9df05a", "c58bff"],
	},
	{   # gravura de patente: papel e tinta
		"INK": "1b1a17", "SOFT": "3b372d", "DIM": "625b4b", "PANEL": "efe8d6fa", "RAISED": "efe8d6", "LINE": "1b1a1799",
		"CARD": "f5efe0", "BACK": "e7dfca", "SHADE": "0a0906", "NOTE": "efe8d6", "NOTE_LINE": "1b1a17", "NOTE_WARN": "f6dcc4",
		"TEAL": "1f7438", "GOLD": "8a3a10", "WARN": "a8480c", "WATER": "1d5f94", "DANGER": "a82546", "RAD": "7a2bb0",
		"ON": "dbe6cd", "ON_GOLD": "f3dcc0", "ON_WATER": "efe8d6", "FAINT": "1b1a1724", "SIGNAL": "f0a53a", "GRID": "1b1a1712",
		"TITLE": "1b1a17", "TITLE_SHADOW": "00000000",
		"strong": ["1b1a17", "efe8d6", "00000000"], "golden": ["8a3a10", "fff6e4", "00000000"],
		"types": {"tripulacao": "1d5f94", "propulsor": "a8480c", "gerador": "1f7438", "carga": "5d5647", "robo": "a82546", "refinaria": "806000", "reator": "7a2bb0", "radiador": "0c7673"},
		"players": ["8a5a00", "1d5f94", "a82546", "1f7438", "7a2bb0"],
	},
]

static var skin := GUACHE
static var INK: Color            # texto
static var SOFT: Color           # texto corrido
static var DIM: Color            # texto secundário
static var PANEL: Color
static var RAISED: Color
static var LINE: Color
static var CARD: Color           # botões grandes do menu
static var BACK: Color           # fundo do hangar
static var SHADE: Color          # véu sobre o mapa atrás do menu
static var NOTE: Color           # avisos e guia
static var NOTE_LINE: Color
static var NOTE_WARN: Color
static var TEAL: Color
static var GOLD: Color
static var WARN: Color
static var WATER: Color
static var DANGER: Color
static var RAD: Color
static var ON: Color             # fundo do que está escolhido
static var ON_GOLD: Color
static var ON_WATER: Color
static var FAINT: Color          # parte apagada de medidores
static var SIGNAL: Color         # seta do guia e contorno do próximo passo
static var GRID: Color           # quadriculado de prancheta
static var TITLE: Color
static var TITLE_SHADOW: Color
static var TYPE_COLORS: Dictionary = {}
static var PLAYERS: Array[Color] = []


static func _static_init() -> void:
	use(GUACHE)


## Troca o visual. Quem já está na tela precisa ser montado de novo.
static func use(id: int) -> void:
	skin = clampi(id, 0, SKINS.size() - 1)
	var s: Dictionary = SKINS[skin]
	INK = Color(s["INK"])
	SOFT = Color(s["SOFT"])
	DIM = Color(s["DIM"])
	PANEL = Color(s["PANEL"])
	RAISED = Color(s["RAISED"])
	LINE = Color(s["LINE"])
	CARD = Color(s["CARD"])
	BACK = Color(s["BACK"])
	SHADE = Color(s["SHADE"])
	NOTE = Color(s["NOTE"])
	NOTE_LINE = Color(s["NOTE_LINE"])
	NOTE_WARN = Color(s["NOTE_WARN"])
	TEAL = Color(s["TEAL"])
	GOLD = Color(s["GOLD"])
	WARN = Color(s["WARN"])
	WATER = Color(s["WATER"])
	DANGER = Color(s["DANGER"])
	RAD = Color(s["RAD"])
	ON = Color(s["ON"])
	ON_GOLD = Color(s["ON_GOLD"])
	ON_WATER = Color(s["ON_WATER"])
	FAINT = Color(s["FAINT"])
	SIGNAL = Color(s["SIGNAL"])
	GRID = Color(s["GRID"])
	TITLE = Color(s["TITLE"])
	TITLE_SHADOW = Color(s["TITLE_SHADOW"])
	TYPE_COLORS = {}
	for k: String in s["types"]:
		TYPE_COLORS[k] = Color(s["types"][k])
	PLAYERS.clear()
	for c: String in s["players"]:
		PLAYERS.append(Color(c))


## Neon e gravura são desenhos técnicos: têm chamadas, letra de prancheta e cantos retos.
static func technical() -> bool:
	return skin != GUACHE


const ICONS := {
	"agua": "<path d='M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z'/>",
	"queima": "<path d='M12 2c1 4 6 7 6 12a6 6 0 0 1-12 0c0-2 1-4 2.500-5 0 2 1 3 2 3 1-3 0-6 1.500-10z'/>",
	"dado": "<rect x='4' y='4' width='16' height='16' rx='3'/><circle cx='9' cy='9' r='1.200'/><circle cx='15' cy='15' r='1.200'/><circle cx='15' cy='9' r='1.200'/><circle cx='9' cy='15' r='1.200'/>",
	"radiacao": "<circle cx='12' cy='12' r='2'/><path d='M9.500 7.700L7 3.400a10 10 0 0 0-5 8.600h5a5 5 0 0 1 2.500-4.300zM14.500 7.700L17 3.400a10 10 0 0 1 5 8.600h-5a5 5 0 0 0-2.500-4.300zM9.500 16.300L7 20.600a10 10 0 0 0 10 0l-2.500-4.300a5 5 0 0 1-5 0z'/>",
	"hangar": "<path d='M15 6a4.500 4.500 0 0 0-6 5.500L3 17.500 6.500 21l6-6A4.500 4.500 0 0 0 18 9l-3 3-3-3z'/>",
	"renda": "<path d='M9 4c3 4 5 6.500 5 9a5 5 0 0 1-10 0c0-2.500 2-5 5-9zM19 5v6M16 8h6'/>",
	"ano": "<path d='M5 5l9 7-9 7zM18 5v14'/>",
	"menu": "<path d='M4 7h16M4 12h16M4 17h16'/>",
	"extrair": "<path d='M12 13v8M8 21h8M9 13h6l-3-4zM5 5c2-2 12-2 14 0M12 3v6'/>",
	"fechar": "<path d='M6 6l12 12M18 6L6 18'/>",
	"mapa": "<path d='M12 21s-7-6-7-11a7 7 0 0 1 14 0c0 5-7 11-7 11z'/><circle cx='12' cy='10' r='2.500'/>",
	"massa": "<circle cx='12' cy='6' r='2.500'/><path d='M7 9h10l3 11H4z'/>",
	"empuxo": "<path d='M6 12l6-7 6 7M6 19l6-7 6 7'/>",
	"gravidade": "<path d='M12 3v11M7 10l5 5 5-5M4 20h16'/>",
	"escudo": "<path d='M12 3l8 3v6c0 5-4 8-8 9-4-1-8-4-8-9V6z'/>",
	"raio": "<path d='M13 2L5 14h6l-1 8 9-12h-6z'/>",
	"salvar": "<path d='M12 3v11M7 10l5 5 5-5M4 16v4h16v-4'/>",
	"carregar": "<path d='M12 15V4M7 8l5-5 5 5M4 16v4h16v-4'/>",
	"recomecar": "<path d='M5 12a7 7 0 1 0 2.500-5.400M4 3l3.500 3.600L4 10'/>",
	"livro": "<path d='M5 4h11a3 3 0 0 1 3 3v13H8a3 3 0 0 1-3-3zM5 17a3 3 0 0 1 3-3h11M9 8h6'/>",
	"foguete": "<path d='M12 2c4 3 5 7 5 11l-2 4H9l-2-4c0-4 1-8 5-11zM8 16l-3 5M16 16l3 5M12 18v4'/><circle cx='12' cy='10' r='1.800'/>",
	"menos": "<path d='M5 12h14'/>",
	"mais": "<path d='M12 5v14M5 12h14'/>",
	"voltar": "<path d='M15 5l-7 7 7 7'/>",
	"trofeu": "<path d='M7 4h10v5a5 5 0 0 1-10 0zM7 6H4c0 3 1 4 3 4M17 6h3c0 3-1 4-3 4M12 14v4M8 20h8'/>",
	"certo": "<path d='M4 13l5 5L20 6'/>",
	"aviso": "<path d='M12 3l10 18H2zM12 10v5M12 17.500v.500'/>",
	"info": "<circle cx='12' cy='12' r='9'/><path d='M12 11v6M12 7v.500'/>",
	"mira": "<circle cx='12' cy='12' r='7'/><path d='M12 2v6M12 16v6M2 12h6M16 12h6'/>",
	"tripulacao": "<circle cx='12' cy='8' r='4'/><path d='M4 21c0-5 4-7 8-7s8 2 8 7'/>",
	"cartas": "<rect x='3' y='6' width='11' height='15' rx='2'/><path d='M8 3h10a3 3 0 0 1 3 3v12'/><path d='M8.500 10l2.500 3.500-2.500 3.500L6 13.500z'/>",
	"refinaria": "<path d='M9 3h6M10 3v6l-5 9a2 2 0 0 0 2 3h10a2 2 0 0 0 2-3l-5-9V3M7.500 15h9'/>",
	"radiador": "<path d='M6 4c-3 4 3 6 0 10M12 4c-3 4 3 6 0 10M18 4c-3 4 3 6 0 10M3 19h18'/>",
	"robo": "<rect x='5' y='8' width='14' height='10' rx='2'/><path d='M12 8V4M9 13h.010M15 13h.010M8 18v3M16 18v3M2 12v3M22 12v3'/>",
	"trocar": "<path d='M4 8h14l-4-4M20 16H6l4 4'/>",
}

static var _icons: Dictionary = {}
static var _fonts: Dictionary = {}


static func font(weight: int) -> Font:
	if not _fonts.has(weight):
		var f := FontVariation.new()
		f.base_font = load("res://assets/fontes/Exo2.ttf")
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[weight] = f
	return _fonts[weight]


## Letra de botões e etiquetas: a de prancheta nos desenhos técnicos.
static func tag_font(weight: int = 700) -> Font:
	if not technical():
		return font(weight)
	if not _fonts.has("mono"):
		var f := FontVariation.new()
		f.base_font = load("res://assets/fontes/ShareTechMono.woff2")
		f.fallbacks = [load("res://assets/fontes/Exo2.ttf")]
		_fonts["mono"] = f
	return _fonts["mono"]


static func icon(id: String) -> Texture2D:
	if not _icons.has(id):
		var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24' fill='none' stroke='#ffffff' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'>%s</svg>" % ICONS[id]
		var img := Image.new()
		img.load_svg_from_string(svg, 4.0)
		img.generate_mipmaps()
		_icons[id] = ImageTexture.create_from_image(img)
	return _icons[id]


static func box(fill: Color, radius: int = 12, border: Color = Color.TRANSPARENT, pad: float = 12.0, width: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.set_corner_radius_all(roundi(radius * [1.0, 0.55, 0.2][skin]))
	s.set_content_margin_all(pad)
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(width)
		if skin == NEON and border.a > 0.5 and width > 1 and fill.a > 0.5:   # o traço grosso acende
			s.shadow_color = Color(border, 0.28)
			s.shadow_size = 7
	return s


## Quadriculado de prancheta sobre o fundo de um controle; com moldura, o filete da folha.
static func draft(c: Control, frame: bool = false) -> void:
	if not technical():
		return
	c.draw.connect(func() -> void:
		var step := 24.0
		for i in range(1, int(c.size.x / step) + 1):
			c.draw_line(Vector2(i * step, 0), Vector2(i * step, c.size.y), GRID, 1.0)
		for i in range(1, int(c.size.y / step) + 1):
			c.draw_line(Vector2(0, i * step), Vector2(c.size.x, i * step), GRID, 1.0)
		if frame:
			c.draw_rect(Rect2(Vector2.ZERO, c.size).grow(-6.0), LINE, false, 1.0))


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font(500)
	t.default_font_size = 15
	t.set_color("font_color", "Label", INK)
	t.set_font("normal_font", "RichTextLabel", font(500))
	t.set_font("bold_font", "RichTextLabel", font(750))
	t.set_color("default_color", "RichTextLabel", INK)
	t.set_font_size("normal_font_size", "RichTextLabel", 15)
	t.set_font_size("bold_font_size", "RichTextLabel", 15)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 16, LINE))
	_button_type(t, "Button", RAISED, INK, LINE)
	for kind: Array in [["Forte", SKINS[skin]["strong"]], ["Ouro", SKINS[skin]["golden"]]]:
		t.set_type_variation(kind[0], "Button")
		_button_type(t, kind[0], Color(kind[1][0]), Color(kind[1][1]), Color(kind[1][2]))
	t.set_type_variation("Doca", "Button")
	_button_type(t, "Doca", Color(1, 1, 1, 0.0), INK, Color.TRANSPARENT)
	t.set_font_size("font_size", "Doca", 13)
	t.set_constant("h_separation", "Doca", 2)
	var slim := StyleBoxFlat.new()
	slim.bg_color = Color(INK, 0.25)
	slim.set_corner_radius_all(3)
	slim.content_margin_left = 3
	slim.content_margin_right = 3
	for part in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(part, "VScrollBar", slim)
	t.set_stylebox("scroll", "VScrollBar", StyleBoxEmpty.new())
	return t


static func _button_type(t: Theme, kind: String, fill: Color, ink: Color, border: Color) -> void:
	t.set_stylebox("normal", kind, box(fill, 12, border, 10))
	t.set_stylebox("hover", kind, box(fill.lightened(0.1) if fill.a > 0.0 else Color(INK, 0.08), 12, border, 10))
	t.set_stylebox("pressed", kind, box(fill.darkened(0.2) if fill.a > 0.0 else Color(INK, 0.16), 12, border, 10))
	t.set_stylebox("disabled", kind, box(Color(fill, fill.a * 0.35), 12, Color(border, border.a * 0.5), 10))
	t.set_stylebox("focus", kind, StyleBoxEmpty.new())
	t.set_font("font", kind, tag_font(650))
	t.set_font_size("font_size", kind, 16)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		t.set_color(c, kind, ink)
	for c in ["font_disabled_color", "icon_disabled_color"]:
		t.set_color(c, kind, Color(ink, 0.4))
	t.set_constant("icon_max_width", kind, 22)


# ------------------------------------------------------------------ peças prontas
static func label(text: String, size: int = 15, color: Color = INK, weight: int = 500) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_font_override("font", font(weight))
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Etiqueta curta: tipo da carta, título de seção.
static func tag(text: String, size: int = 14, color: Color = DIM) -> Label:
	var l: Label = label(text, size, color, 700)
	l.add_theme_font_override("font", tag_font(700))
	return l


## Texto que quebra linha na largura do pai.
static func para(text: String, size: int = 15, color: Color = INK, weight: int = 500) -> Label:
	var l: Label = label(text, size, color, weight)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func pic(id: String, size: float = 20.0, color: Color = INK) -> TextureRect:
	var r := TextureRect.new()
	r.texture = icon(id)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.custom_minimum_size = Vector2(size, size)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.modulate = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func button(text: String, icon_id: String, action: Callable, kind: String = "") -> Button:
	var b := Button.new()
	b.text = text
	if icon_id != "":
		b.icon = icon(icon_id)
	b.theme_type_variation = kind
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.custom_minimum_size = Vector2(TOUCH, TOUCH)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	if text == "":
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if kind == "Doca":
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	if action.is_valid():
		b.pressed.connect(action)
	b.pressed.connect(Som.toca.bind("toque"))
	b.button_down.connect(squeeze.bind(b, 0.95))
	b.button_up.connect(squeeze.bind(b, 1.0))
	return b


## Resposta ao toque: o botão afunda e volta.
static func squeeze(c: Control, to: float) -> void:
	if not c.is_inside_tree():
		return
	c.pivot_offset = c.size * 0.5
	c.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(c, "scale", Vector2(to, to), 0.12)


static func row(gap: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


static func col(gap: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Número com ícone: a unidade básica de leitura do jogo.
static func stat(icon_id: String, text: String, color: Color = INK, size: int = 16) -> HBoxContainer:
	var h: HBoxContainer = row(3)
	h.add_child(pic(icon_id, size + 3.0, color))
	h.add_child(label(text, size, INK, 700))
	return h


static func clear(c: Node) -> void:
	for child in c.get_children():
		c.remove_child(child)
		child.queue_free()
