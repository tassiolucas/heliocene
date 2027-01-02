class_name Mesa extends Control
## Janelas do jogo completo por cima do mapa: leilão, propostas de troca e corte de
## verbas. Cada uma espera uma resposta e a entrega no sinal `answered`.

signal answered(value: Variant)

var game: Game

var _shade: ColorRect
var _scroll: ScrollContainer
var _frame: PanelContainer
var _box: VBoxContainer
var _wide := 480.0
var _value := 0                  # lance que a pessoa está montando
var _draft: Dictionary = {}      # proposta que a pessoa está montando
var _again := Callable()         # monta de novo a janela quando a tela muda


func setup(p_game: Game) -> void:
	game = p_game
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade = ColorRect.new()
	_shade.color = Color(Style.SHADE, 0.6)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(center)
	_frame = PanelContainer.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_PASS
	_frame.add_theme_stylebox_override("panel", Style.box(Style.PANEL, 18, Style.LINE, 14))
	Style.draft(_frame)
	center.add_child(_frame)
	_box = Style.col(10)
	_frame.add_child(_box)


func arrange() -> void:
	_wide = minf(size.x - 52.0, 520.0)
	_box.custom_minimum_size.x = _wide
	if visible and _again.is_valid():
		_again.call()


## Fecha; quem estava esperando recebe null.
func close() -> void:
	if visible:
		visible = false
		_again = Callable()
		answered.emit(null)


func _reply(value: Variant) -> void:
	visible = false
	_again = Callable()
	answered.emit(value)


func _open(again: Callable) -> void:
	if not visible:
		_scroll.scroll_vertical = 0
	_again = again
	visible = true
	_box.custom_minimum_size.x = _wide
	Style.clear(_box)


func _title(text: String, color: Color = Style.INK) -> void:
	_box.add_child(Style.para(text, 22, color, 800))


func _buttons(list: Array) -> void:
	var h: HBoxContainer = Style.row(8)
	_box.add_child(h)
	for a: Array in list:
		var b: Button = Style.button(a[0], a[1], a[2], a[3])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)


## Carta deitada: figura pequena, nome, números e o que ela faz.
func card_line(id: String, text: bool = true) -> HBoxContainer:
	return Painel.card_line(game.db, id, text)


# ------------------------------------------------------------------ leilão
func show_auction(who: int, note: String) -> void:
	var person: bool = game.state.players[who].kind == "humano"
	_value = Industry.min_bid(game.db, game.state, who)
	_draw_auction(who, note, person)


func _draw_auction(who: int, note: String, person: bool) -> void:
	_open(_draw_auction.bind(who, note, person))
	var st: GameState = game.state
	var a: Dictionary = st.auction
	if a.is_empty():
		return
	var starter: int = int(a["starter"])
	var leader: int = int(a["leader"])
	_title("Leilão", Style.GOLD)
	_box.add_child(card_line(str(a["card"])))
	var gifts: PackedStringArray = []
	for kind in Industry.bonus_kinds(game.db, str(a["card"])):
		if Industry.top(st, kind) != "":
			gifts.append(game.db.tech_name(Industry.top(st, kind)))
	if not gifts.is_empty():
		_box.add_child(Style.para("Vem junto: %s." % ", ".join(gifts), 14, Style.TEAL, 650))
	var h: HBoxContainer = Style.row(8)
	_box.add_child(h)
	h.add_child(Style.pic("agua", 30, Style.WATER))
	h.add_child(Style.label(str(int(a["high"])), 34, Style.INK, 850))
	h.add_child(Style.para("maior lance, de %s" % st.players[leader].name if int(a["high"]) > 0 else "sem lances; por enquanto fica com %s" % st.players[starter].name, 15, Style.PLAYERS[leader], 650))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	_box.add_child(flow)
	for i in st.players.size():
		var inside: bool = (a["inside"] as Array).has(i)
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", Style.box(Style.ON if i == who else Style.RAISED, 10, Color(Style.PLAYERS[i], 1.0 if i == who else 0.45), 7, 2 if i == who else 1))
		chip.modulate.a = 1.0 if inside or i == leader else 0.45
		var r: HBoxContainer = Style.row(6)
		chip.add_child(r)
		r.add_child(Style.label(st.players[i].name, 14, Style.PLAYERS[i], 700))
		r.add_child(Style.stat("agua", str(st.players[i].water), Style.WATER, 13))
		if not inside and i != leader:
			r.add_child(Style.label("fora", 12, Style.DIM))
		flow.add_child(chip)
	_box.add_child(Style.para(note if note != "" else "%s abriu o leilão. O lance vencedor vai para quem abriu." % st.players[starter].name, 14, Style.DIM))
	if not person:
		_box.add_child(Style.para("%s está pensando…" % st.players[who].name, 16, Style.PLAYERS[who], 650))
		return
	var me: PlayerState = st.players[who]
	var least: int = Industry.min_bid(game.db, st, who)
	var people: int = st.players.filter(func(q: PlayerState) -> bool: return q.kind == "humano").size()
	if people > 1:
		_box.add_child(Style.para("%s, é você." % me.name, 17, Style.PLAYERS[who], 750))
	if least > me.water:
		_box.add_child(Style.para("O lance mínimo é %d, e você tem %d de água." % [least, me.water], 15, Style.WARN, 600))
		_buttons([["Sair do leilão", "fechar", _reply.bind(-1), ""]])
		return
	_value = clampi(_value, least, me.water)
	var s: HBoxContainer = Style.row(8)
	s.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.add_child(s)
	var less: Button = Style.button("", "menos", _bump.bind(-1, who, note))
	less.disabled = _value <= least
	s.add_child(less)
	var l: Label = Style.label(str(_value), 30, Style.INK, 800)
	l.custom_minimum_size.x = 64
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.add_child(l)
	var more: Button = Style.button("", "mais", _bump.bind(1, who, note))
	more.disabled = _value >= me.water
	s.add_child(more)
	s.add_child(Style.label("sobram %d" % (me.water - _value if who != starter else me.water - _value), 14, Style.DIM))
	if Industry.ties(game.db, st, who):
		_box.add_child(Style.para("Você vence os empates: basta igualar o maior lance.", 14, Style.DIM))
	_buttons([["Desistir", "fechar", _reply.bind(-1), ""], ["Oferecer %d" % _value, "certo", func() -> void: _reply(_value), "Forte"]])


func _bump(d: int, who: int, note: String) -> void:
	_value += d
	_draw_auction(who, note, true)


func show_sold(ev: Dictionary) -> void:
	_open(Callable())
	_title("Arrematado", Style.GOLD)
	for id: String in game.db.techs:
		if game.db.tech_name(id) == str(ev["nome"]):
			_box.add_child(card_line(id, false))
	_box.add_child(Style.para(Texts.event(ev), 17, Style.INK, 650))


# ------------------------------------------------------------------ corte de verbas
func ask_cut(who: int) -> void:
	_open(ask_cut.bind(who))
	_title("Corte de verbas", Style.WARN)
	_box.add_child(Style.para("%s, escolha uma patente para devolver ao baralho." % game.state.players[who].name, 15, Style.SOFT))
	for id in game.state.players[who].hand:
		_box.add_child(card_line(id, false))
		_buttons([["Descartar %s" % game.db.tech_name(id), "", _reply.bind(id), ""]])


# ------------------------------------------------------------------ propostas
## Alguém propõe a uma pessoa.
func ask_offer(offer: Dictionary, note: String) -> void:
	_open(ask_offer.bind(offer, note))
	var st: GameState = game.state
	var from: PlayerState = st.players[int(offer["from"])]
	var to: PlayerState = st.players[int(offer["to"])]
	_title("%s propõe a %s" % [from.name, to.name] if note != "" or st.players.filter(func(q: PlayerState) -> bool: return q.kind == "humano").size() > 1 else "%s quer negociar" % from.name, Style.PLAYERS[int(offer["from"])])
	if note != "":
		_box.add_child(Style.para(note, 15, Style.DIM))
	_side("%s recebe" % to.name if note != "" else "Você recebe", offer["give"], Style.TEAL)
	_side("%s entrega" % to.name if note != "" else "Você entrega", offer["take"], Style.WARN)
	_box.add_child(Style.para("%s tem %s de água." % [to.name, to.water], 14, Style.DIM))
	var list: Array = [["Recusar", "fechar", _reply.bind("recusa"), ""]]
	if note == "":
		list.append(["Mudar", "trocar", _reply.bind("muda"), ""])
	list.append(["Aceitar", "certo", _reply.bind("aceita"), "Forte"])
	_buttons(list)


func _side(label: String, side: Dictionary, color: Color) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Style.box(Style.RAISED, 14, Color(color, 0.6), 10))
	_box.add_child(p)
	var v: VBoxContainer = Style.col(6)
	p.add_child(v)
	v.add_child(Style.tag(label, 14, color))
	if int(side.get("water", 0)) > 0:
		v.add_child(Style.stat("agua", "%d de água" % int(side["water"]), Style.WATER, 18))
	for id: String in side.get("cards", []):
		v.add_child(card_line(id))
	if int(side.get("pass", 0)) > 0:
		v.add_child(Style.para("Uso das fábricas por %s" % Texts.plural(side["pass"], "ano", "anos"), 16, Style.INK, 650))
	if Industry.trade_text(game.db, side) == "nada":
		v.add_child(Style.para("nada", 15, Style.DIM))


## A pessoa monta uma proposta. counter é o que o outro pediu em resposta, se pediu.
func compose(offer: Dictionary, note: String, counter: Dictionary) -> void:
	_draft = offer.duplicate(true)
	_draft.erase("round")
	for k in ["give", "take"]:
		_draft[k] = {"water": int(_draft[k].get("water", 0)), "cards": (_draft[k].get("cards", []) as Array).duplicate(), "pass": int(_draft[k].get("pass", 0))}
	if not counter.is_empty():
		_draft["round"] = int(counter.get("round", 0))
	_draw_compose(note, counter)


func _draw_compose(note: String, counter: Dictionary) -> void:
	_open(_draw_compose.bind(note, counter))
	var other: int = int(_draft["to"])
	_title("Negociar com %s" % game.state.players[other].name, Style.PLAYERS[other])
	if note != "":
		_box.add_child(Style.para(note, 16, Style.INK, 650))
	if not counter.is_empty():
		_box.add_child(Style.para("Pede assim: você entrega %s e recebe %s." % [Industry.trade_text(game.db, counter["give"]), Industry.trade_text(game.db, counter["take"])], 15, Style.GOLD, 650))
		_buttons([["Aceitar o que foi pedido", "certo", _reply.bind(counter), "Ouro"]])
	_compose_side("Você entrega", "give", int(_draft["from"]), Style.WARN, note, counter)
	_compose_side("Você recebe", "take", other, Style.TEAL, note, counter)
	_buttons([["Fechar", "fechar", _reply.bind(null), ""], ["Propor", "certo", func() -> void: _reply(_draft), "Forte"]])


func _compose_side(label: String, key: String, who: int, color: Color, note: String, counter: Dictionary) -> void:
	var p: PlayerState = game.state.players[who]
	var side: Dictionary = _draft[key]
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", Style.box(Style.RAISED, 14, Color(color, 0.6), 10))
	_box.add_child(frame)
	var v: VBoxContainer = Style.col(6)
	frame.add_child(v)
	v.add_child(Style.tag(label, 14, color))
	var again := func() -> void: _draw_compose(note, counter)
	var h: HBoxContainer = Style.row(8)
	v.add_child(h)
	h.add_child(Style.pic("agua", 22, Style.WATER))
	h.add_child(Style.para("%d de água (tem %d)" % [side["water"], p.water], 15, Style.INK, 600))
	for d: int in [-1, 1]:
		var b: Button = Style.button("", "mais" if d > 0 else "menos", func() -> void:
			side["water"] = clampi(int(side["water"]) + d, 0, p.water)
			again.call())
		b.disabled = (d < 0 and int(side["water"]) <= 0) or (d > 0 and int(side["water"]) >= p.water)
		h.add_child(b)
	var seen: Dictionary = {}
	for id in p.hand:
		seen[id] = int(seen.get(id, 0)) + 1
		var nth: int = seen[id]
		var on: bool = (side["cards"] as Array).count(id) >= nth
		v.add_child(_toggle(game.db.tech_name(id), Painel.short_facts(game.db, id), on, func() -> void:
			if on:
				(side["cards"] as Array).erase(id)
			else:
				(side["cards"] as Array).append(id)
			again.call()))
	if p.hand.is_empty():
		v.add_child(Style.para("Nenhuma patente na mão.", 14, Style.DIM))
	if game.state.sites.values().any(func(s: Dictionary) -> bool: return bool(s["factory"]) and int(s["owner"]) == who):
		var years: int = int(side["pass"])
		v.add_child(_toggle("Uso das fábricas por %s" % Texts.plural(maxi(years, 2), "ano", "anos"), "Toque para mudar: 2, 4 ou nenhum", years > 0, func() -> void:
			side["pass"] = {0: 2, 2: 4}.get(years, 0)
			again.call()))


func _toggle(text: String, sub: String, on: bool, action: Callable) -> Button:
	var b: Button = Style.button("", "", action)
	b.custom_minimum_size = Vector2(0, 52)
	b.add_theme_stylebox_override("normal", Style.box(Style.ON if on else Style.CARD, 12, Style.TEAL if on else Style.LINE, 8, 2 if on else 1))
	var h: HBoxContainer = Style.row(8)
	b.add_child(h)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	var v: VBoxContainer = Style.col(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	for l: Label in [Style.label(text, 15, Style.INK, 650), Style.label(sub, 12, Style.DIM)]:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(l)
	h.add_child(Style.pic("certo" if on else "mais", 20, Style.TEAL if on else Style.DIM))
	return b
