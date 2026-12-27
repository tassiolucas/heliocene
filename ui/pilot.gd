class_name Pilot extends Control
## Instrumentos das manobras. O jogador pode acertar a hora da queima ou segurar o
## motor no pouso e ganha estrelas de pilotagem. Quem não toca fica no piloto
## automático. A sorte da viagem já foi decidida pelas regras: isto não a muda.

const NAMES := ["Fora da hora", "Bom", "Muito bom", "Perfeito!"]

var stars := -1                  # -1 = piloto automático
var holding := false             # o jogador está segurando o motor
var taken := false               # já tocou no comando do pouso
var _mode := ""                  # "" nada, "hora" ou "pouso"
var _left := 99.0                # segundos até a hora certa
var _size := 150.0
var _planet := Color.WHITE
var _button: Button
var _note: Label
var _shown := 0.0
var _height := 0.0
var _speed := 0.0
var _safe := 0.0
var _top := 1.0
var _time := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_button = Style.button("", "queima", Callable(), "Ouro")
	_button.custom_minimum_size = Vector2(190, 64)
	_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_button.add_theme_font_size_override("font_size", 19)
	_button.button_down.connect(_press)
	_button.button_up.connect(func() -> void: holding = false)
	add_child(_button)
	_note = Style.label("", 24, Style.GOLD, 800)
	_note.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_note.add_theme_constant_override("outline_size", 8)
	add_child(_note)
	clear()


func clear() -> void:
	_mode = ""
	stars = -1
	taken = false
	holding = false
	_shown = 0.0
	_note.text = ""
	visible = false


## Acertar a hora: `text` é o que o botão faz.
func ask_time(text: String, planet: Color) -> void:
	_mode = "hora"
	_planet = planet
	_button.text = text
	_button.visible = true
	visible = true


func ask_landing(top: float) -> void:
	_mode = "pouso"
	_top = top
	_button.text = "Segure para frear"
	_button.visible = true
	visible = true


## Segundos que faltam para a hora certa; negativo depois dela.
func tick(left: float, delta: float) -> void:
	_left = left
	_time += delta
	if _shown > 0.0:
		_shown -= delta
		_note.modulate.a = clampf(_shown * 2.0, 0.0, 1.0)
	if _mode == "hora" and left < -0.9:
		_close()
	_place()
	queue_redraw()


func show_descent(height: float, speed: float, safe: float) -> void:
	_height = height
	_speed = speed
	_safe = safe


func _press() -> void:
	if _mode == "pouso":
		holding = true
		taken = true
	elif _mode == "hora" and stars < 0:
		var miss: float = absf(_left)
		stars = 3 if miss < 0.14 else (2 if miss < 0.32 else (1 if miss < 0.7 else 0))
		say(NAMES[stars] if stars > 0 else ("Cedo demais" if _left > 0.0 else "Tarde demais"), stars)
		_close()


## Resultado do pouso manual.
func land(points: int, text: String) -> void:
	if taken:
		stars = points
		say(text, points)
	_close()


func say(text: String, points: int) -> void:
	_note.text = text
	_note.set_meta("estrelas", points)
	_note.add_theme_color_override("font_color", Style.GOLD if points > 0 else Style.WARN)
	_shown = 2.0


func _close() -> void:
	_mode = ""
	_button.visible = false
	holding = false


func _place() -> void:
	var tall: bool = size.x < size.y
	_size = clampf(minf(size.x, size.y) * 0.26, 104.0, 168.0)
	var b: Vector2 = _button.get_combined_minimum_size().max(Vector2(190, 64))
	_button.size = b
	_button.position = Vector2(size.x * 0.5 - b.x * 0.5, size.y - b.y - 118.0) if tall else Vector2(size.x - b.x - 18.0, size.y * 0.5 + _size * 0.5 + 6.0)
	_button.position.y = minf(_button.position.y, size.y - b.y - 84.0)
	_note.size = _note.get_combined_minimum_size()
	_note.position = Vector2((size.x - _note.size.x) * 0.5, size.y * 0.16)


func _center() -> Vector2:
	var x: float = size.x * 0.5 if size.x < size.y else _button.position.x + _button.size.x * 0.5
	return Vector2(x, _button.position.y - _size * 0.5 - 14.0)


func _draw() -> void:
	if _shown > 0.0 and _note.text != "":
		var n: int = int(_note.get_meta("estrelas", 0))
		for i in 3:
			_star(Vector2(size.x * 0.5 + (i - 1) * 36.0, _note.position.y + _note.size.y + 20.0), 14.0, Color(Style.GOLD if i < n else Color(1, 1, 1, 0.22), _note.modulate.a))
	if _mode == "hora":
		_draw_dial()
	elif _mode == "pouso":
		_draw_descent()


func _star(at: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a: float = -PI / 2.0 + TAU * i / 10.0
		pts.append(at + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, color)


## Mostrador: o mundo no centro, a nave dando a volta e o arco certo da queima.
func _draw_dial() -> void:
	var c: Vector2 = _center()
	var r: float = _size * 0.5
	draw_circle(c, r + 8.0, Color(0.02, 0.04, 0.09, 0.78))
	draw_arc(c, r + 8.0, 0.0, TAU, 64, Color(1, 1, 1, 0.14), 1.5, true)
	draw_circle(c, r * 0.42, _planet)
	draw_circle(c + Vector2(r, -r) * 0.09, r * 0.33, Color(1, 1, 1, 0.10))
	var orbit: float = r * 0.78
	draw_arc(c, orbit, 0.0, TAU, 72, Color(0.6, 0.7, 0.9, 0.5), 2.0, true)
	var speed := 1.35                       # radianos por segundo
	var goal := -PI / 2.0
	draw_arc(c, orbit, goal - 0.7 * speed, goal + 0.7 * speed, 40, Color(Style.TEAL, 0.30), 11.0, true)
	draw_arc(c, orbit, goal - 0.32 * speed, goal + 0.32 * speed, 24, Color(Style.TEAL, 0.75), 11.0, true)
	draw_arc(c, orbit, goal - 0.14 * speed, goal + 0.14 * speed, 12, Style.GOLD, 12.0, true)
	var a: float = goal - _left * speed
	var at: Vector2 = c + Vector2(cos(a), sin(a)) * orbit
	draw_circle(at, 8.0, Color.WHITE)
	draw_circle(at, 5.0, Color("ff8a3c"))


## Descida: altura à esquerda, velocidade no meio, verde quando dá para tocar o chão.
func _draw_descent() -> void:
	var c: Vector2 = _center()
	var box := Rect2(c - Vector2(95.0, _size * 0.5), Vector2(190.0, _size))
	draw_style_box(Style.box(Color(0.02, 0.04, 0.09, 0.78), 16, Color(1, 1, 1, 0.14)), box)
	var bar := Rect2(box.position + Vector2(16, 14), Vector2(12, box.size.y - 28))
	draw_style_box(Style.box(Color(1, 1, 1, 0.12), 6), bar)
	var k: float = clampf(_height / _top, 0.0, 1.0)
	draw_circle(Vector2(bar.get_center().x, bar.end.y - bar.size.y * k), 8.0, Color.WHITE)
	var fine: Color = Style.TEAL if _speed <= _safe else (Style.GOLD if _speed <= _safe * 1.45 else Style.DANGER)
	var f: Font = Style.font(800)
	draw_string(f, box.position + Vector2(44, box.size.y * 0.5 - 2.0), "%d m" % roundi(_height * 2.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Style.INK)
	draw_string(f, box.position + Vector2(44, box.size.y * 0.5 + 26.0), "%s m/s" % ("%.1f" % (_speed * 2.0)).replace(".", ","), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, fine)
	if not taken:
		draw_string(Style.font(600), box.position + Vector2(44, 28), "Automático", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Style.DIM)
