class_name Coach extends Control
## Guia na tela. Cartões curtos escurecem o resto e apontam do que se fala;
## depois, uma seta mostra onde tocar enquanto o jogador age.

var game: Game
var enabled := true              # desligado nas capturas de tela
var _cards: Array = []
var _seen_step := -1
var _shade: Control
var _bubble: PanelContainer
var _title: Label
var _text: RichTextLabel
var _art: VBoxContainer          # ilustração da carta de que se fala
var _art_id := ""
var _next: Button
var _skip: Button
var _count: Label
var _total := 0
var _hand: PanelContainer
var _hand_text: Label
var _time := 0.0
var _hole := Rect2()
var _wait := 0.0


func setup(p_game: Game) -> void:
	game = p_game
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade = Control.new()
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.draw.connect(_draw_shade)
	_shade.visible = false
	_shade.gui_input.connect(_on_tap)
	add_child(_shade)
	_bubble = PanelContainer.new()
	_bubble.add_theme_stylebox_override("panel", Style.box(Style.NOTE, 18, Style.GOLD, 16, 2))
	_bubble.visible = false
	_bubble.gui_input.connect(_on_tap)
	add_child(_bubble)
	var v: VBoxContainer = Style.col(8)
	_bubble.add_child(v)
	_art = Style.col(0)
	v.add_child(_art)
	_title = Style.para("", 21, Style.GOLD, 800)
	v.add_child(_title)
	_text = game.hud._rich("", 16)
	v.add_child(_text)
	var h: HBoxContainer = Style.row(8)
	v.add_child(h)
	_skip = Style.button("Pular", "", func() -> void: _cards.clear())
	h.add_child(_skip)
	_count = Style.label("", 13, Style.DIM, 600)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(_count)
	_next = Style.button("Continuar", "", _advance, "Forte")
	h.add_child(_next)
	_hand = PanelContainer.new()
	_hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand.add_theme_stylebox_override("panel", Style.box(Style.SIGNAL, 12, Style.SIGNAL, 8))
	_hand.visible = false
	_hand.draw.connect(_draw_arrow)
	add_child(_hand)
	_hand_text = Style.label("", 15, Color("1c2230"), 750)
	_hand.add_child(_hand_text)


## Tocar em qualquer lugar passa o cartão.
func _on_tap(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and _wait <= 0.0 and not _cards.is_empty():
		_advance()


## Nova partida: os cartões da missão valem de novo.
func reset() -> void:
	_cards.clear()
	_seen_step = -1


func show_cards(list: Array) -> void:
	_cards = list.duplicate()
	_total = _cards.size()
	_wait = 0.35


## Há um cartão aberto?
func busy() -> bool:
	return _shade.visible


func _advance() -> void:
	_cards.pop_front()
	_wait = 0.2


func _process(delta: float) -> void:
	_time += delta
	_wait = maxf(0.0, _wait - delta)
	var calm: bool = enabled and game.hud.visible and not game.busy and not game.menu.visible and not game.map_view.cinema and game.state != null
	if calm and _cards.is_empty() and not game.hangar.visible and bool(Partidas.opcoes["dicas"]):
		_look_for_cards()
	var on: bool = calm and not _cards.is_empty() and not game.hangar.visible
	_shade.visible = on
	_bubble.visible = on
	if on:
		_place_card()
	_place_hand(calm and not on)


## O que há de novo para explicar: o passo da missão ou uma situação inédita.
func _look_for_cards() -> void:
	var st: GameState = game.state
	var list: Array = Mission.steps(game.db, st.scenario)
	if not list.is_empty():
		if st.mission_step != _seen_step and not Mission.lost(st):
			_seen_step = st.mission_step
			if st.mission_step < list.size():
				show_cards(list[st.mission_step].get("intro", []))
		return
	if not game.can_act():
		return
	for tip: Dictionary in game.db.pack.get("tips", []):
		var id: String = tip["id"]
		if str(Partidas.opcoes["vistas"]).split(",").has(id) or not _happens(str(tip["when"])):
			continue
		Partidas.opcoes["vistas"] = (str(Partidas.opcoes["vistas"]) + "," + id).trim_prefix(",")
		Partidas.gravar_opcoes()
		show_cards(tip["cards"])
		return


func _happens(when: String) -> bool:
	var ship: StackState = game.ship()
	var away: bool = not ship.modules.is_empty() and ship.node != game.db.map.home
	match when:
		"corrida":
			return game.state.scenario == "corrida"
		"industria":
			return game.complete()
		"livre":
			return game.state.scenario == "voo_livre"
		"sitio":
			return away and game.db.map.is_site(ship.node)
	return false


func _place_card() -> void:
	var c: Dictionary = _cards[0]
	_title.text = str(c["title"])
	_text.text = str(c["text"])
	var art: String = str(c.get("art", "")) if size.y >= 560.0 else ""
	if art != _art_id:
		_art_id = art
		Style.clear(_art)
		if art != "":
			_art.add_child(Carta.art(art, 12.0))
	_art.visible = art != ""
	_count.text = "%d de %d" % [_total - _cards.size() + 1, _total] if _total > 1 else ""
	_skip.visible = _total > 1 and _cards.size() > 1
	_next.text = "Continuar" if _cards.size() > 1 else "Entendi"
	_hole = game.hud.spot(str(c.get("target", "")))
	_bubble.size = Vector2(minf(size.x - 24.0, 400.0), 0)
	_bubble.size.y = _bubble.get_combined_minimum_size().y
	var s: Vector2 = _bubble.size
	var at := (size - s) * 0.5
	if _hole.has_area():
		_hole = _hole.grow(6.0)
		at.x = clampf(_hole.get_center().x - s.x * 0.5, 12.0, size.x - s.x - 12.0)
		at.y = _hole.end.y + 20.0 if _hole.get_center().y < size.y * 0.5 else _hole.position.y - s.y - 20.0
		at.y = clampf(at.y, 12.0, size.y - s.y - 12.0)
		if Rect2(at, s).intersects(_hole):   # alvo alto demais: o cartão vai para o lado
			at.x = _hole.end.x + 20.0 if _hole.get_center().x < size.x * 0.5 else _hole.position.x - s.x - 20.0
			at.x = clampf(at.x, 12.0, size.x - s.x - 12.0)
	_bubble.position = at
	_shade.queue_redraw()


func _draw_shade() -> void:
	var dark := Color(0.01, 0.02, 0.05, 0.68)
	if not _hole.has_area():
		_shade.draw_rect(Rect2(Vector2.ZERO, size), dark)
		return
	var h: Rect2 = _hole.intersection(Rect2(Vector2.ZERO, size))
	_shade.draw_rect(Rect2(0, 0, size.x, h.position.y), dark)
	_shade.draw_rect(Rect2(0, h.end.y, size.x, size.y - h.end.y), dark)
	_shade.draw_rect(Rect2(0, h.position.y, h.position.x, h.size.y), dark)
	_shade.draw_rect(Rect2(h.end.x, h.position.y, size.x - h.end.x, h.size.y), dark)
	_shade.draw_style_box(Style.box(Color.TRANSPARENT, 14, Color(Style.SIGNAL, 0.7 + 0.3 * sin(_time * 5.0)), 0, 3), h)


# ------------------------------------------------------------------ seta
func _place_hand(calm: bool) -> void:
	var where := Rect2()
	if calm and not game.hangar.visible and bool(Partidas.opcoes["dicas"]) and game.can_act():
		where = game.hud.next_spot()
	_hand.visible = where.has_area() and Rect2(Vector2.ZERO, size).encloses(Rect2(where.get_center(), Vector2.ONE))
	if not _hand.visible:
		return
	_hand_text.text = game.hud.next_word()
	_hand.size = _hand.get_combined_minimum_size()
	var bob: float = 5.0 * sin(_time * 5.0)
	var above: bool = where.position.y > 150.0
	_hand.set_meta("cima", above)
	var x: float = clampf(where.get_center().x - _hand.size.x * 0.5, 8.0, size.x - _hand.size.x - 8.0)
	_hand.set_meta("ponta", where.get_center().x - x)
	_hand.position = Vector2(x, where.position.y - _hand.size.y - 18.0 + bob if above else where.end.y + 18.0 - bob)
	# Botão largo num painel: a seta vem do lado, para não cobrir o botão de cima.
	var beside: bool = where.size.x > 200.0 and where.position.x > _hand.size.x + 30.0
	_hand.set_meta("lado", beside)
	if beside:
		_hand.position = Vector2(where.position.x - _hand.size.x - 20.0 + bob, where.get_center().y - _hand.size.y * 0.5)
	_hand.queue_redraw()


func _draw_arrow() -> void:
	if bool(_hand.get_meta("lado", false)):
		var m := Vector2(_hand.size.x, _hand.size.y * 0.5)
		_hand.draw_colored_polygon(PackedVector2Array([m + Vector2(-1, -10), m + Vector2(-1, 10), m + Vector2(11, 0)]), Style.SIGNAL)
		return
	var x: float = clampf(float(_hand.get_meta("ponta", 20.0)), 16.0, _hand.size.x - 16.0)
	var y: float = _hand.size.y if bool(_hand.get_meta("cima", true)) else 0.0
	var d: float = 11.0 if y > 0.0 else -11.0
	_hand.draw_colored_polygon(PackedVector2Array([Vector2(x - 10, y - signf(d)), Vector2(x + 10, y - signf(d)), Vector2(x, y + d)]), Style.SIGNAL)
