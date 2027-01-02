class_name Game extends Node2D
## Controlador: guarda a partida, faz os pedidos às regras em core/ e avisa a
## interface (Hud, Hangar) e o mapa (MapView) quando algo muda.

const PACK_DIR := "res://content/packs/original"

var db: ContentDB
var state: GameState
var rng: SeededRng
var map_view: MapView
var hud: Hud
var hangar: Hangar
var plan: Dictionary = {}
var options: Array[Flight.Leg] = []
var selected: String = ""
var engine: int = -1             # módulo propulsor em uso
var afterburn := false
var space: SpaceScene
var ground: GroundScene
var transfer: TransferScene
var coach: Coach
var busy := false                # uma cena está passando ou um robô está jogando
var menu: Menu
var mesa: Mesa                   # janelas do jogo completo
var rodada: Rodada               # quem conduz a vez no jogo completo
var rede: Rede
var my_seat := 0                 # meu lugar na sala
var resuming := false            # a sala vai continuar uma partida salva
var save_id := ""
var title := ""
var epoch := 0                   # muda ao sair da partida; tarefas antigas param
var _last_human := 0
var _peers: Dictionary = {}      # aparelho ligado -> lugar
var _away: Dictionary = {}       # lugares sem aparelho; um robô joga por eles
var _inbox: Array[Dictionary] = []
var _pumping := false
var _keys: Dictionary = {}       # lugar -> chave do aparelho, para quem volta depois de cair
var _retry := 0                  # tentativas de voltar sozinho à sala
var _engine_part: ModuleState    # a peça do motor em uso
var safety := false

var _layer: CanvasLayer
var _root: Control
var _dpr := 0.0


func _ready() -> void:
	RenderingServer.set_default_clear_color(MapView.COL_BG)
	db = ContentDB.load_pack(PACK_DIR)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dpr="):
			_dpr = float(arg.trim_prefix("--dpr="))
	_fit_screen()
	map_view = MapView.new()
	map_view.db = db
	add_child(map_view)
	map_view.node_clicked.connect(_on_node_clicked)
	_layer = CanvasLayer.new()
	add_child(_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root = root
	Partidas.ler_opcoes()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--arte="):   # 0 guache, 1 neon, 2 gravura
			Partidas.opcoes["arte"] = int(arg.trim_prefix("--arte="))
	Style.use(int(Partidas.opcoes["arte"]))
	root.theme = Style.theme()
	_layer.add_child(root)
	transfer = TransferScene.new()
	root.add_child(transfer)
	rodada = Rodada.new(self)
	hud = Hud.new()
	root.add_child(hud)
	hud.setup(self)
	hangar = Hangar.new()
	root.add_child(hangar)
	hangar.setup(self)
	space = SpaceScene.new()
	root.add_child(space)
	ground = GroundScene.new()
	root.add_child(ground)
	add_child(Som.new())
	rede = Rede.new()
	add_child(rede)
	rede.sala_aberta.connect(_on_room_open)
	rede.entrou.connect(_on_peer_in)
	rede.saiu.connect(_on_peer_out)
	rede.mensagem.connect(_on_message)
	rede.falhou.connect(_on_net_error)
	coach = Coach.new()
	root.add_child(coach)
	coach.setup(self)
	mesa = Mesa.new()
	root.add_child(mesa)
	mesa.setup(self)
	menu = Menu.new()
	root.add_child(menu)
	menu.setup(self)
	menu.visible = false
	get_window().size_changed.connect(_on_resized)
	_on_resized()
	apply_options()
	map_view.go_to("corrida", false)

	var seed_value: int = randi()
	var scenario := "corrida_marte"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--scenario="):
			scenario = arg.trim_prefix("--scenario=")
	new_game(scenario, seed_value)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or (args.size() == 1 and args[0].begins_with("--dpr=")):
		_open_menu("inicio")
		var code: String = rede.codigo_do_link()
		if code != "":
			menu.typed = code
			menu.show_page("entrar")
	else:
		_apply_cli()
	if OS.has_feature("web"):   # a tela de abertura da página espera o primeiro quadro
		for i in 3:
			await get_tree().process_frame
		JavaScriptBridge.eval("window.jogoPronto && window.jogoPronto()", true)


# ------------------------------------------------------------------ tamanho da tela
## A interface é medida em pontos, como nos aplicativos: um botão de 48 pontos
## tem o mesmo tamanho físico em qualquer celular. Telas grandes ampliam tudo.
func _fit_screen() -> bool:
	var win: Window = get_window()
	var dpr: float = _dpr
	if dpr <= 0.0 and OS.has_feature("web"):
		dpr = float(JavaScriptBridge.eval("window.devicePixelRatio || 1", true))
	if dpr <= 0.0:
		dpr = 1.0
	var css: Vector2 = Vector2(win.size) / dpr
	var small: float = minf(css.x, css.y)
	var k: float = maxf(1.0, 360.0 / maxf(1.0, small)) if small < 620.0 else minf(1.0, 900.0 / small)
	k *= [1.14, 1.0, 0.87][clampi(int(Partidas.opcoes["texto"]), 0, 2)]
	var logical := Vector2i((css * k).round())
	if logical.x < 1 or logical.y < 1 or win.content_scale_size == logical:
		return false
	win.content_scale_size = logical
	return true


func _on_resized() -> void:
	_fit_screen()
	var area: Vector2 = get_viewport_rect().size
	var dense: float = float(get_window().size.x) / maxf(1.0, area.x)
	map_view.compact = minf(area.x, area.y) < 620.0
	map_view.set_density(dense)
	hud.arrange.call_deferred()
	hangar.arrange.call_deferred()
	mesa.arrange.call_deferred()
	menu.arrange.call_deferred()


# ------------------------------------------------------------------ estado
static func num(x: float) -> String:
	if is_equal_approx(x, roundf(x)):
		return str(int(roundf(x)))
	return ("%.1f" % x).replace(".", ",")


## Jogador que está vendo a tela: na sala, sempre o dono do aparelho; no mesmo
## aparelho, a última pessoa que teve a vez.
func seat() -> int:
	if rede.ativa:
		return my_seat
	return state.current if state.players[state.current].kind == "humano" else mini(_last_human, state.players.size() - 1)


func player() -> PlayerState:
	return state.players[seat()]


func can_act() -> bool:
	return not busy and not state.over and state.current == seat() and player().kind == "humano"


## É uma partida do jogo completo, com leilões e fábricas?
func complete() -> bool:
	return state != null and Industry.on(state)


## Este aparelho move os robôs? Sozinho, sim; na sala, só quem a criou.
func is_table() -> bool:
	return not rede.ativa or rede.mesa


func apply_options() -> void:
	if Style.skin != int(Partidas.opcoes["arte"]):
		_restyle()
	map_view.use_quality(int(Partidas.opcoes["qualidade"]))
	Som.volumes()
	_on_resized()


## Outra arte: monta de novo a interface com o visual dela, no mesmo ponto em que estava.
func _restyle() -> void:
	Style.use(int(Partidas.opcoes["arte"]))
	_root.theme = Style.theme()
	var scroll: int = menu._scroll.scroll_vertical
	hud = _swap(hud, Hud.new(), ["visible", "log_lines"])
	hangar = _swap(hangar, Hangar.new(), ["visible", "tab"])
	coach = _swap(coach, Coach.new(), ["enabled", "_cards", "_total", "_seen_step"])
	menu = _swap(menu, Menu.new(), ["visible", "page", "goal", "rivals", "seats", "water", "limit", "typed", "notice", "status", "pass_action", "card", "kind", "table"])
	mesa = _swap(mesa, Mesa.new(), [])
	hud.arrange()
	hangar.arrange()
	mesa.arrange()
	menu.arrange()
	refresh()
	await get_tree().process_frame
	menu._scroll.scroll_vertical = scroll


func _swap(old: Control, new: Control, keep: Array) -> Control:
	_root.add_child(new)
	_root.move_child(new, old.get_index())
	new.call("setup", self)
	for k: String in keep:
		new.set(k, old.get(k))
	_root.remove_child(old)
	old.queue_free()
	return new


func ship() -> StackState:
	return player().ship()


func can_afterburn() -> bool:
	return engine >= 0 and int(db.of(ship().modules[engine])["thruster"].get("afterburn", 0)) > 0


func use_engine(module: int) -> void:
	engine = module
	_engine_part = ship().modules[module]
	hangar.explain_burns(-1, -1, 0.0, true)   # o aviso antigo valia para o outro motor
	refresh()


func new_game(scenario: String, seed_value: int) -> void:
	state = GameRules.new_game(db, scenario, seed_value)
	rng = SeededRng.new(seed_value)
	_reset_table()
	refresh()


func _reset_table() -> void:
	epoch += 1
	busy = false
	selected = ""
	safety = bool(Partidas.opcoes["margem"])
	_last_human = 0
	for i in range(state.players.size() - 1, -1, -1):
		if state.players[i].kind == "humano":
			_last_human = i
	_inbox.clear()
	_pumping = false
	mesa.close()
	hangar.picked.clear()
	rodada.line = ""
	hud.panel_kind = ""
	hud.clear_log()
	coach.reset()
	hangar.visible = false
	map_view.paused = false
	map_view.cinema = false


func restart() -> void:
	if state.scenario == "corrida" or complete():
		rematch()
	else:
		start_guided(state.scenario)


# ------------------------------------------------------------------ menu e partidas
func _open_menu(page: String) -> void:
	hud.visible = false
	hangar.visible = false
	map_view.paused = false
	map_view.drift = true
	map_view.ship_node = ""
	map_view.set_rivals([])
	map_view.go_to("sistema" if page == "inicio" else "corrida")
	menu.show_page(page)
	Som.musica("menu")


func _enter_table() -> void:
	Som.musica("mapa")
	menu.visible = false
	map_view.drift = false
	map_view._owner = -1
	hud.visible = true
	map_view.go_to("corrida")
	hud.arrange()


func go_to_menu() -> void:
	_save()
	epoch += 1
	busy = false
	mesa.close()
	for c: Cine in [space, ground]:
		c.skip_all = true
		c.clock = 999.0
	transfer.clock = 999.0
	leave_room()
	_open_menu("inicio")


func start_guided(scenario: String) -> void:
	leave_room()
	save_id = Partidas.novo_id()
	title = "Missão: Corrida a Marte" if scenario == "corrida_marte" else "Voo livre"
	new_game(scenario, randi())
	_enter_table()


func start_match(cfg: Dictionary) -> void:
	save_id = Partidas.novo_id()
	title = "Corrida: %s" % Race.goals(db)[cfg["goal"]]["name"]
	var seed_value: int = randi()
	state = Race.new_match(db, cfg, seed_value)
	rng = SeededRng.new(seed_value)
	state.rng_state = rng.state
	_begin()


## Partida do jogo completo: leilões, fábricas e rivais com estilo próprio.
func start_complete(cfg: Dictionary) -> void:
	save_id = Partidas.novo_id()
	title = "Jogo completo"
	var seed_value: int = randi()
	state = Industry.new_match(db, cfg, seed_value)
	rng = SeededRng.new(seed_value)
	state.rng_state = rng.state
	_begin()


## Começa ou retoma a partida que está em `state`.
func _begin() -> void:
	_reset_table()
	_enter_table()
	refresh()
	_save()
	_after_turn(true)


func rematch() -> void:
	if complete():
		var seats: Array = state.players.map(func(p: PlayerState) -> Dictionary: return {"name": p.name, "kind": p.kind, "level": p.level, "style": p.style})
		seats.push_back(seats.pop_front())
		start_complete({"water": menu.table["water"], "limit": state.limit, "players": seats})
		return
	var list: Array = state.players.map(func(p: PlayerState) -> Dictionary: return {"name": p.name, "kind": p.kind, "level": p.level})
	list.push_back(list.pop_front())   # quem começou por primeiro agora joga por último
	start_match({"goal": state.goal, "water": menu.water, "limit": state.limit, "players": list})


func _save() -> void:
	if save_id == "" or (rede.ativa and not rede.mesa):
		return
	state.rng_state = rng.state
	Partidas.gravar(save_id, title, state, {"sala": rede.ativa})


func load_game(id: String) -> void:
	var d: Dictionary = Partidas.ler(id)
	var st: GameState = safe_state(d.get("estado", {})) if not d.is_empty() else null
	if st == null:
		menu.notice = "Essa partida não abriu."
		menu.show_page("inicio")
		return
	state = st
	save_id = id
	title = str(d.get("titulo", "Partida"))
	rng = SeededRng.new(state.seed_value)
	if state.rng_state != 0:
		rng.state = state.rng_state
	if bool((d.get("extra", {}) as Dictionary).get("sala", false)) and rede.disponivel() and not state.over:
		open_room(true)
		return
	_begin()


## Confere um estado vindo de arquivo ou de outro aparelho antes de usá-lo.
func safe_state(d: Dictionary) -> GameState:
	if not (d.get("players") is Array) or (d["players"] as Array).is_empty() or (d["players"] as Array).size() > (5 if str(d.get("scenario", "")) == "industria" else 4):
		return null
	for p: Variant in d["players"]:
		if not (p is Dictionary) or not (p.get("stacks") is Array):
			return null
		var kinds: Array = []
		for st: Variant in p["stacks"]:
			if not (st is Dictionary) or not db.map.nodes.has(str(st.get("node", ""))) or not (st.get("modules") is Array):
				return null
			kinds.append(str(st.get("kind", "")))
			for m: Variant in st["modules"]:
				if not (m is Dictionary) or not db.techs.has(str(m.get("tech", ""))):
					return null
		if not kinds.has("base") or not kinds.has("nave"):
			return null
		for t: Variant in p.get("hand", []):
			if not db.techs.has(str(t)):
				return null
	if not (db.pack["scenarios"] as Dictionary).has(str(d.get("scenario", ""))):
		return null
	if str(d["scenario"]) == "corrida" and not Race.goals(db).has(str(d.get("goal", ""))):
		return null
	if str(d["scenario"]) == "industria" and not _safe_industry(d):
		return null
	var out := GameState.from_dict(d)
	out.current = clampi(out.current, 0, out.players.size() - 1)
	for p in out.players:
		p.name = Menu.clean_name(p.name)
		p.ship().wet_pos = clampi(p.ship().wet_pos, 0, db.strip.pos_of_mass(float(db.strip.max_wet)))
	return out


## Os campos do jogo completo só podem falar de sítios, patentes e jogadores que existem.
func _safe_industry(d: Dictionary) -> bool:
	var n: int = (d["players"] as Array).size()
	var seat_ok := func(v: Variant) -> bool: return (v is int or v is float) and int(v) >= 0 and int(v) < n
	if not (d.get("sites") is Dictionary) or not (d.get("decks") is Dictionary) or not (d.get("auction") is Dictionary) or not (d.get("cuts") is Array):
		return false
	for id: Variant in d["sites"]:
		var s: Variant = d["sites"][id]
		if not db.map.nodes.has(str(id)) or not db.map.is_site(str(id)) or not (s is Dictionary) or not (s.has("factory") and s.has("colony")):
			return false
		if not seat_ok.call(s.get("owner")) and int(s.get("owner", -9)) != -1:
			return false
	for kind: Variant in Industry.KINDS:
		if not (d["decks"].get(kind) is Array):
			return false
		for t: Variant in d["decks"][kind]:
			if not db.techs.has(str(t)):
				return false
	if not d["cuts"].all(seat_ok):
		return false
	var a: Dictionary = d["auction"]
	if not a.is_empty():
		if not db.techs.has(str(a.get("card", ""))) or not (a.get("inside") is Array) or not a["inside"].all(seat_ok) \
				or not seat_ok.call(a.get("starter")) or not seat_ok.call(a.get("leader")) or int(a.get("high", -1)) < 0 or int(a.get("at", -1)) < 0:
			return false
	for p: Dictionary in d["players"]:
		if str(p.get("faction", "")) != "" and Industry.faction(db, str(p["faction"])).is_empty():
			return false
		if not IndustryBot.LOOKS.has(str(p.get("style", ""))) and (str(p.get("style", "")) != "" or str(p.get("kind", "")) == "robo"):
			return false
	return true


# ------------------------------------------------------------------ vez de jogar
## Decide o que acontece agora: robô, troca de mãos, fim ou a minha vez.
func _after_turn(first: bool = false) -> void:
	refresh()
	if complete():
		rodada.after_turn(first)
		return
	if state.scenario != "corrida":
		return
	if state.over:
		_save()
		menu.show_page("fim")
		Som.musica("vitoria")
		return
	var who: int = state.current
	var p: PlayerState = state.players[who]
	if p.kind == "robo" or _away.has(who):
		if is_table():
			_bot_turn()
		return
	if rede.ativa:
		if who == my_seat and not first:
			hud.toast("Sua vez: ano %d." % state.year, false, "sua_vez")
		return
	var people: int = state.players.filter(func(q: PlayerState) -> bool: return q.kind == "humano").size()
	if people > 1 and (first or who != _last_human):
		_last_human = who
		refresh()
		menu.ask_pass(who, refresh)
	elif not first:
		_last_human = who
		hud.toast("Sua vez: ano %d." % state.year, false, "sua_vez")


func _bot_turn() -> void:
	var e: int = epoch
	var who: int = state.current
	busy = true
	hud.refresh()
	var bot := Bot.new(db, state, who)
	var t0: int = Time.get_ticks_usec()
	while bot.step():
		if Time.get_ticks_usec() - t0 > 9000:   # pensa um pouco por quadro, sem travar a tela
			await get_tree().process_frame
			if e != epoch:
				return
			t0 = Time.get_ticks_usec()
	await get_tree().create_timer([1.1, 0.5, 0.05][int(Partidas.opcoes["ritmo"])]).timeout
	if e != epoch:
		return
	_commit(who, Turn.prepare(db, state, who, bot.move))
	var leg: Flight.Leg = Turn.route(db, state, who, bot.move)
	if leg != null:
		var stack: StackState = state.players[who].ship()
		await _launch(who, Turn.engine_index(stack, str(bot.move["motor"])), false, leg, bool(bot.move["margem"]))
		if e != epoch:
			return
	match Bot.closing_operation(db, state, who):
		"extrai":
			_commit(who, GameRules.extract(db, state, state.players[who].ship()))
		"renda":
			GameRules.income(db, state)
	GameRules.end_turn(db, state)
	_commit(who, [])
	busy = false
	_after_turn()


## Fecha uma ação: confere a corrida, conta na tela, salva e avisa os outros aparelhos.
func _commit(who: int, events: Array[Dictionary], quiet: bool = false, flight: Dictionary = {}) -> Array[Dictionary]:
	var extra: Array[Dictionary] = Race.after(db, state, who, events)
	state.rng_state = rng.state
	if (state.scenario == "corrida" or complete()) and state.history.size() > 60:
		state.history = state.history.slice(-60)
	if rede.ativa:
		rede.enviar({"t": "jogada", "de": who, "estado": state.to_dict(), "eventos": [] if quiet else events + extra, "voo": flight})
	if flight.is_empty():
		if not quiet:
			_say(events, who)
		_say(extra, who)
	_save()
	return extra


# ------------------------------------------------------------------ sala
func open_room(resume: bool = false) -> void:
	if not rede.disponivel():
		menu.notice = "As salas com código funcionam na versão do navegador."
		menu.show_page("amigos")
		return
	resuming = resume
	my_seat = 0
	_peers.clear()
	_away.clear()
	menu.notice = ""
	menu.status = "abrindo"
	if resume:
		menu.seats = state.players.map(func(p: PlayerState) -> Dictionary: return {"name": p.name, "kind": p.kind, "level": p.level, "id": "", "away": p.kind == "humano"})
		menu.seats[0]["away"] = false
		menu.goal = state.goal
		menu.limit = state.limit
	else:
		menu.seats = [{"name": _room_name(str(Partidas.opcoes["nome"]), 1), "kind": "humano", "level": 1, "id": ""}]
	rede.criar()
	menu.show_page("sala")


## "Você" não diz nada para os outros: na sala vira "Jogador 1", "Jogador 2"…
func _room_name(name_: String, place: int) -> String:
	return "Jogador %d" % place if name_ in ["", "Você", "Jogador"] else name_


## Lugar vazio que pertence a quem chegou: o de mesmo nome, ou o de nome derivado do dele.
func _seat_of(name_: String, names: Array, empty: Array) -> int:
	for i: int in empty:
		if names[i] == name_:
			return i
	for i: int in empty:
		var n: String = names[i]
		if n.begins_with(name_ + " ") or (name_ == "Jogador" and n.begins_with("Jogador")):
			return i
	return -1


func join_room(code: String) -> void:
	if not rede.disponivel():
		menu.notice = "As salas com código funcionam na versão do navegador."
		menu.show_page("entrar")
		return
	menu.notice = ""
	menu.status = "ligando"
	menu.seats = []
	rede.entrar(code)
	menu.show_page("sala")


func leave_room() -> void:
	rede.fechar()
	_peers.clear()
	_away.clear()
	resuming = false
	my_seat = 0


func back_to_room() -> void:
	resuming = false
	menu.seats = []
	for i in state.players.size():
		var p: PlayerState = state.players[i]
		if p.kind == "humano" and _away.has(i):
			continue
		var id: Variant = _peers.find_key(i)
		menu.seats.append({"name": p.name, "kind": p.kind, "level": p.level, "id": id if id != null else "", "key": _keys.get(i, "")})
	_away.clear()
	epoch += 1
	busy = false
	_open_menu("sala")
	room_changed()


func remove_seat(i: int) -> void:
	var id: String = str(menu.seats[i].get("id", ""))
	menu.seats.remove_at(i)
	if id != "":
		rede.enviar({"t": "fora"}, id)
		_peers.erase(id)
		rede.soltar(id)
	room_changed()
	menu.show_page("sala")


## Manda a todos como está a sala. Só a mesa faz isso.
func room_changed() -> void:
	if not (rede.ativa and rede.mesa):
		return
	_peers.clear()
	for i in menu.seats.size():
		var id: String = str(menu.seats[i].get("id", ""))
		if id != "":
			_peers[id] = i
	var list: Array = menu.seats.map(func(s: Dictionary) -> Dictionary: return {"name": s["name"], "kind": s["kind"], "level": s["level"], "away": bool(s.get("away", false))})
	for id: String in _peers:
		rede.enviar({"t": "sala", "lugares": list, "voce": _peers[id], "goal": menu.goal, "water": menu.water, "limit": menu.limit}, id)


func start_room() -> void:
	_away.clear()
	_keys.clear()
	for i in menu.seats.size():
		if str(menu.seats[i].get("key", "")) != "":
			_keys[i] = menu.seats[i]["key"]
	if resuming:
		for i in menu.seats.size():
			if bool(menu.seats[i].get("away", false)):
				_away[i] = true
	else:
		save_id = Partidas.novo_id()
		title = "Sala: %s" % Race.goals(db)[menu.goal]["name"]
		var seed_value: int = randi()
		state = Race.new_match(db, menu.config(menu.seats), seed_value)
		rng = SeededRng.new(seed_value)
		state.rng_state = rng.state
	resuming = false
	for id: String in _peers:
		rede.enviar({"t": "comeca", "estado": state.to_dict(), "voce": _peers[id]}, id)
	_begin()


func _on_room_open(_code: String) -> void:
	menu.status = "aberta"
	if menu.visible and menu.page == "sala":
		menu.show_page("sala")


func _on_net_error(reason: String) -> void:
	if not rede.mesa and _retry_later():
		return
	if menu.visible and menu.page in ["sala", "entrar"]:
		var host: bool = rede.mesa
		menu.typed = rede.codigo if not host else ""
		leave_room()
		menu.notice = reason
		menu.show_page("amigos" if host else "entrar")
	elif not rede.mesa:
		hud.toast(reason, true)


func _on_peer_in(id: String) -> void:
	if not rede.mesa:
		rede.enviar({"t": "oi", "nome": Partidas.opcoes["nome"], "chave": rede.chave(), "versao": _version()}, id)


func _rejoin(code: String) -> void:
	join_room(code)
	menu.notice = "A ligação caiu. Voltando à sala…"
	menu.show_page("sala")


## Não deu para voltar agora: espera um pouco e tenta de novo, enquanto houver tentativas.
func _retry_later() -> bool:
	if _retry <= 0 or not menu.visible or menu.page != "sala":
		return false
	_retry -= 1
	var code: String = rede.codigo
	get_tree().create_timer(4.0).timeout.connect(func() -> void:
		if menu.visible and menu.page == "sala" and menu.status == "ligando" and not rede.mesa:
			_rejoin(code))
	return true


func _version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


func _on_peer_out(id: String) -> void:
	if not rede.mesa:
		var code: String = rede.codigo
		epoch += 1
		busy = false
		_open_menu("sala")
		_retry = 6
		_rejoin(code)
		return
	if not _peers.has(id):
		return
	var seat_: int = _peers[id]
	_peers.erase(id)
	if menu.visible and menu.page == "sala":
		if resuming:
			menu.seats[seat_]["away"] = true
			menu.seats[seat_]["id"] = ""
		else:
			menu.seats.remove_at(seat_)
		room_changed()
		menu.show_page("sala")
	else:
		_away[seat_] = true
		hud.toast("%s saiu da sala. Um robô joga por enquanto." % state.players[seat_].name, true)
		if state.current == seat_ and not busy:
			_after_turn()


func _on_message(id: String, m: Dictionary) -> void:
	var kind: String = str(m.get("t", ""))
	if rede.mesa:
		if kind == "oi":
			_welcome(id, m)
		elif kind == "jogada" and _peers.get(id, -1) == state.current and int(m.get("de", -1)) == state.current:
			for other: String in _peers:
				if other != id:
					rede.enviar(m, other)
			_inbox.append(m)
			_pump()
		return
	match kind:
		"sala":
			menu.status = "dentro"
			menu.notice = ""
			_retry = 0
			my_seat = clampi(int(m.get("voce", 0)), 0, 3)
			menu.seats = []
			for s: Variant in m.get("lugares", []):
				if s is Dictionary and menu.seats.size() < 4:
					menu.seats.append({"name": Menu.clean_name(str(s.get("name", ""))), "kind": "robo" if str(s.get("kind", "")) == "robo" else "humano", "level": clampi(int(s.get("level", 1)), 0, 2), "away": bool(s.get("away", false))})
			menu.goal = str(m.get("goal", "volta")) if Race.goals(db).has(str(m.get("goal", ""))) else "volta"
			menu.water = int(m.get("water", 24))
			menu.limit = int(m.get("limit", 15))
			if not menu.visible or menu.page != "sala":
				epoch += 1
				busy = false
				_open_menu("sala")
			menu.show_page("sala")
		"comeca":
			var raw: Variant = m.get("estado")
			var st: GameState = safe_state(raw) if raw is Dictionary else null
			if st == null:
				return
			state = st
			my_seat = clampi(int(m.get("voce", 0)), 0, st.players.size() - 1)
			rng = SeededRng.new(state.seed_value)
			save_id = ""
			_retry = 0
			_begin()
		"jogada":
			_inbox.append(m)
			_pump()
		"recusa", "fora":
			if kind == "recusa" and str(m.get("motivo", "")) == "andamento" and _retry_later():
				return
			_retry = 0
			var why: String = {"cheia": "A sala está cheia.", "andamento": "Essa partida já começou. Para voltar a ela, use o mesmo nome de antes.",
				"versao": "Os aparelhos estão com versões diferentes. Recarregue a página nos dois."}.get(str(m.get("motivo", "")), "Você saiu da sala.")
			leave_room()
			menu.notice = why
			_open_menu("amigos")


## Alguém chegou à sala: ocupa um lugar novo ou volta para o que era dele.
func _welcome(id: String, m: Dictionary) -> void:
	if str(m.get("versao", "")) != _version():
		rede.enviar({"t": "recusa", "motivo": "versao"}, id)
		return
	var name_: String = Menu.clean_name(str(m.get("nome", "")))
	if name_ in ["", "Você"]:
		name_ = "Jogador"
	var lobby: bool = menu.visible and menu.page == "sala"
	if lobby and not resuming:
		if menu.seats.size() >= 4:
			rede.enviar({"t": "recusa", "motivo": "cheia"}, id)
			return
		name_ = _room_name(name_, menu.seats.size() + 1)
		var used: Array = menu.seats.map(func(s: Dictionary) -> String: return s["name"])
		var base: String = name_
		var n := 2
		while used.has(name_):
			name_ = "%s %d" % [base.left(12), n]
			n += 1
		menu.seats.append({"name": name_, "kind": "humano", "level": 1, "id": id, "key": str(m.get("chave", ""))})
		room_changed()
		menu.show_page("sala")
		return
	if lobby:
		var free: Array = range(menu.seats.size()).filter(func(k: int) -> bool: return bool(menu.seats[k].get("away", false)))
		var i: int = _seat_of(name_, menu.seats.map(func(s: Dictionary) -> String: return s["name"]), free)
		if i >= 0:
			menu.seats[i]["away"] = false
			menu.seats[i]["id"] = id
			menu.seats[i]["key"] = str(m.get("chave", ""))
			room_changed()
			menu.show_page("sala")
			return
	else:
		var key: String = str(m.get("chave", ""))
		var old: Variant = _keys.find_key(key) if key != "" else null
		if old != null and not _away.has(old):   # o mesmo aparelho voltou antes de eu notar a queda
			var link: Variant = _peers.find_key(old)
			if link != null and link != id:
				_peers.erase(link)
				rede.soltar(link)
			_away[old] = true
		var i: int = old if old != null else _seat_of(name_, state.players.map(func(p: PlayerState) -> String: return p.name), _away.keys())
		if i >= 0:
			var e: int = epoch
			while busy and state.current == i:   # o robô termina a jogada dele antes
				await get_tree().process_frame
			if e != epoch or not _away.has(i):
				return
			_away.erase(i)
			_peers[id] = i
			_keys[i] = key
			rede.enviar({"t": "comeca", "estado": state.to_dict(), "voce": i}, id)
			hud.toast("%s voltou." % state.players[i].name)
			return
	rede.enviar({"t": "recusa", "motivo": "andamento"}, id)


## Mostra, em ordem, as jogadas que chegaram dos outros aparelhos.
func _pump() -> void:
	if _pumping:
		return
	_pumping = true
	var e: int = epoch
	while not _inbox.is_empty():
		await _play_remote(_inbox.pop_front())
		if e != epoch:
			return
	_pumping = false


func _play_remote(m: Dictionary) -> void:
	var raw: Variant = m.get("estado")
	var st: GameState = safe_state(raw) if raw is Dictionary else null
	if st == null or st.players.size() != state.players.size():
		return
	var e: int = epoch
	var who: int = clampi(int(m.get("de", 0)), 0, st.players.size() - 1)
	var turn_changed: bool = st.current != state.current or st.year != state.year or st.over
	var events: Array[Dictionary] = []
	for ev: Variant in m.get("eventos", []):
		if ev is Dictionary and ev.has("t"):
			events.append(GameState._whole(ev))
	var flight: Dictionary = m.get("voo", {}) if m.get("voo") is Dictionary else {}
	state = st
	if state.rng_state != 0:
		rng.state = state.rng_state
	if not flight.is_empty() and _valid_flight(flight):
		busy = true
		hud.refresh()
		await _animate(who, flight["path"], events, flight["antes"])
		if e != epoch:
			return
		busy = false
	_say(events, who)
	_save()
	if turn_changed:
		_after_turn()
	else:
		refresh()


func _valid_flight(f: Dictionary) -> bool:
	if not (f.get("path") is Array) or (f["path"] as Array).is_empty() or not (f.get("antes") is Dictionary) or not (f["antes"].get("ids") is Array):
		return false
	for leg: Variant in f["path"]:
		if not (leg is Dictionary) or not db.map.nodes.has(str(leg.get("node", ""))) or not (leg.get("notes") is Array):
			return false
		leg["edge_in"] = clampi(int(leg.get("edge_in", -1)), -1, db.map.edges.size() - 1)
	for t: Variant in f["antes"]["ids"]:
		if not db.techs.has(str(t)):
			return false
	f["antes"]["tanks"] = clampi(int(f["antes"].get("tanks", 0)), 0, ShipModel.MAX_TANKS)
	f["antes"]["engine"] = str(f["antes"].get("engine", ""))
	return true


func refresh() -> void:
	var s: StackState = ship()
	var engines: Array[int] = Flight.thruster_indices(db, s)
	if not engines.has(engine) or s.modules[engine] != _engine_part:
		engine = -1 if engines.is_empty() else engines[0]
		for i in engines:
			if s.modules[i] == _engine_part:
				engine = i
	_engine_part = null if engine < 0 else s.modules[engine]
	afterburn = afterburn and can_afterburn()
	plan = {}
	var reach: Dictionary = {}
	if engine >= 0 and not s.moved:
		plan = Flight.plan(db, s, engine, afterburn)
		var stops: Dictionary = plan["stops"]
		for id: String in stops:
			var opts: Array[Flight.Leg] = Flight.choose(stops[id])
			if not opts.is_empty():
				reach[id] = opts[0]
	options.clear()
	map_view.route.clear()
	if selected != "" and not (selected == s.node and not s.modules.is_empty()) and plan.has("stops") and (plan["stops"] as Dictionary).has(selected):
		options = Flight.choose(plan["stops"][selected])
		for step in options[0].path():
			map_view.route.append(step.node)
	map_view.reach = reach
	map_view.selected = selected
	map_view.base_node = player().base().node
	_mark_sites()
	_show_fleet(seat())
	Mission.advance(db, state, selected)
	hud.refresh()
	if hangar.visible:
		hangar.refresh()
	map_view.refresh()


## Diz ao mapa de quem é cada sítio no jogo completo.
func _mark_sites() -> void:
	map_view.site_marks.clear()
	if not complete():
		return
	for id: String in state.sites:
		var s: Dictionary = state.sites[id]
		var who: int = int(s["owner"])
		map_view.site_marks[id] = {"color": Color.TRANSPARENT if who < 0 else Menu.CORES[who], "factory": bool(s["factory"]), "colony": bool(s["colony"])}


## Põe no mapa a nave de `lead` em destaque e as outras em volta.
func _show_fleet(lead: int) -> void:
	var s: StackState = state.players[lead].ship()
	map_view.ship_node = "" if s.modules.is_empty() else s.node
	map_view.set_ship(s, lead)
	var others: Array = []
	for i in state.players.size():
		var o: StackState = state.players[i].ship()
		if i != lead and not o.modules.is_empty():
			others.append({"ship": o, "node": o.node, "color": Menu.CORES[i], "name": state.players[i].name})
	map_view.set_rivals(others)


# ------------------------------------------------------------------ ações
## Conta os acontecimentos. Dos rivais, só o que importa para a corrida.
func _say(events: Array[Dictionary], who: int = -1) -> void:
	if complete():
		rodada.say(events, who)
		return
	var mine: bool = who < 0 or who == seat()
	for ev in events:
		if mine or str(ev["t"]) in ["amostra", "entrega", "completou"]:
			hud.toast(Texts.event(ev))
		elif str(ev["t"]) == "nave_perdida":
			hud.toast("%s perdeu a nave." % state.players[who].name, true)
		elif str(ev["t"]) == "chegada":
			hud.toast("%s chegou: %s." % [state.players[who].name, ev["em"]])


func _do(v: Verdict, action: Callable, quiet: bool = false) -> void:
	if not can_act():
		if not busy:
			hud.toast("Espere a sua vez.")
		return
	if v.ok:
		var events: Array[Dictionary] = action.call()
		_commit(seat(), events, quiet)
	else:
		hud.toast(v.text(), true)
	refresh()


func toggle_hangar() -> void:
	Som.toca("painel")
	hangar.visible = not hangar.visible
	map_view.paused = hangar.visible
	hud.visible = true
	if hangar.visible:
		hud.panel_kind = ""
		selected = ""
		hangar.modulate.a = 0.0
		create_tween().tween_property(hangar, "modulate:a", 1.0, 0.18)
	refresh()


func _on_node_clicked(id: String) -> void:
	if hangar.visible or busy:
		return
	selected = id
	if id == "":
		hud.panel_kind = ""
	refresh()


func fly(which: int) -> void:
	if which >= options.size() or not can_act():
		return
	var e: int = epoch
	var leg: Flight.Leg = options[which]
	var use_margin: bool = safety and player().water >= Industry.safety_cost(db, state, seat()) * leg.risks
	selected = ""
	busy = true
	await _launch(seat(), engine, afterburn, leg, use_margin)
	if e != epoch:
		return
	busy = false
	safety = bool(Partidas.opcoes["margem"])
	refresh()


## O voo é resolvido na hora pelas regras; depois a tela conta o que aconteceu.
func _launch(who: int, module: int, boost_: bool, leg: Flight.Leg, margin: bool) -> void:
	var e: int = epoch
	var stack: StackState = state.players[who].ship()
	var ids: PackedStringArray = []
	for m in stack.modules:
		ids.append(m.tech_id)
	var before := {"ids": ids, "tanks": ShipModel.tanks_for(Flight.fuel_mass(db, stack)), "engine": stack.modules[module].tech_id}
	var path: Array = leg.path().map(func(l: Flight.Leg) -> Dictionary:
		return {"node": l.node, "edge_in": l.edge_in, "notes": l.notes.map(func(n: Dictionary) -> String: return str(n["t"]))})
	var events: Array[Dictionary] = Flight.fly(db, state, stack, module, boost_, leg, rng, margin)
	events.append_array(Industry.after_flight(db, state, who, events, rng))
	var extra: Array[Dictionary] = _commit(who, events, false, {"path": path, "antes": before})
	await _animate(who, path, events, before)
	if e != epoch:
		return
	_say(events + extra, who)
	refresh()


## Último espaço que a nave alcançou: o destino, ou onde o voo terminou antes.
func _last_node(path: Array, events: Array[Dictionary]) -> String:
	var name_ := ""
	for ev in events:
		if str(ev["t"]) == "chegada" or str(ev["t"]) == "perigo" and bool(ev["falhou"]):
			name_ = str(ev["em"])
	for leg: Dictionary in path:
		if str(db.map.nodes[leg["node"]]["name"]) == name_ and int(leg["edge_in"]) >= 0:
			return leg["node"]
	return path[path.size() - 1]["node"]


## Mostra o voo: a viagem no mapa e, conforme as opções, as cenas em tela cheia.
func _animate(who: int, path: Array, events: Array[Dictionary], before: Dictionary) -> void:
	var scenes: int = int(Partidas.opcoes["cenas"])
	if scenes == 2:
		return
	var mine: bool = who == seat()
	var full: bool = mine or scenes == 0
	if full:
		Som.musica("viagem")
	var e: int = epoch
	map_view.cinema = true
	if full:
		hud.visible = false
	map_view.set_rivals([])
	map_view.selected = ""
	map_view.route.clear()
	map_view.reach = {}
	map_view.show_model(who, PackedStringArray(before["ids"]), int(before["tanks"]), path[0]["node"])
	var kinds: Array = events.map(func(ev: Dictionary) -> String: return str(ev["t"]))
	var last: String = _last_node(path, events)
	var from: Dictionary = db.map.nodes[path[0]["node"]]
	var to: Dictionary = db.map.nodes[last]
	space.skip_all = not full
	ground.skip_all = not full
	if kinds.has("decolagem"):
		await _scene("decolagem", before, from, "Decolagem: %s" % from["name"])
	if e != epoch:
		return
	await _travel(who, path, last, kinds, before, full)
	if e != epoch:
		return
	for leg: Dictionary in path:
		var n: Dictionary = db.map.nodes[leg["node"]]
		if str(n["hazard"]) == "aerofreio" and int(leg["edge_in"]) >= 0:
			await _scene("aerofreio", before, n, "Aerofrenagem: %s" % map_view.body_name(str(n["body"]) if str(n["body"]) != "" else str(to["body"])))
			break
		if leg["node"] == last:
			break
	if e != epoch:
		return
	if kinds.has("nave_perdida"):
		await _scene("perda", before, to, "Nave perdida")
	elif kinds.has("pouso") or kinds.has("pouso_aerofreio"):
		await _scene("pouso", before, to, "Pouso: %s" % to["name"], {"motor": kinds.has("pouso")})
	if e != epoch:
		return
	map_view.cinema = false
	hud.visible = true
	Som.musica("mapa")
	if not mine:   # o mapa volta para a minha nave, ou para casa
		map_view.center_on(ship().node if not ship().modules.is_empty() else db.map.home, 13.0)


## A viagem entre os mundos, trecho a trecho: um sobrevoo divide o caminho em dois.
func _travel(who: int, path: Array, last: String, kinds: Array, before: Dictionary, full: bool) -> void:
	var stops: Array[String] = [path[0]["node"]]
	var aero := false
	for leg: Dictionary in path:
		var n: Dictionary = db.map.nodes[leg["node"]]
		if int(leg["edge_in"]) >= 0:
			aero = aero or str(n["hazard"]) == "aerofreio"
			if leg["node"] == last:
				break
			if str(n["kind"]) == "sobrevoo":
				stops.append(leg["node"])
	stops.append(last)
	var e: int = epoch
	for i in stops.size() - 1:
		var trip: Dictionary = Orbit.between(db, stops[i], stops[i + 1])
		if trip.is_empty():
			continue
		var a: Dictionary = trip["a"]
		var b: Dictionary = trip["b"]
		var burning: bool = kinds.has("queima")
		if full and a["id"] != "" and burning:
			await _scene("partida", before, {"id": stops[i], "body": a["id"]}, "Partida: %s" % map_view.world_name(a["id"]))
			if e != epoch:
				return
		map_view.paused = true
		await transfer.play(db, PackedStringArray(before["ids"]), int(before["tanks"]), before["engine"], trip, {
			"aero": aero and i == stops.size() - 2, "queima": kinds.has("queima"), "curta": not full,
			"quem": "" if who == seat() else state.players[who].name, "abaixo": 0.0 if full else 86.0,
			"ritmo": 1.0 if who == seat() else [0.9, 1.4, 2.6][int(Partidas.opcoes["ritmo"])]})
		map_view.paused = false
		if e != epoch:
			return
		if transfer.clock > 900.0:   # pulou a viagem: pula o resto também
			space.skip_all = true
			ground.skip_all = true
			return
		if full and b["id"] != "" and i == stops.size() - 2:
			await _scene("chegada", before, {"id": last, "body": b["id"]}, "Chegada: %s" % map_view.world_name(b["id"]), {"aero": aero or not burning})
			if e != epoch:
				return


func _scene(kind: String, before: Dictionary, node: Dictionary, caption: String, opts: Dictionary = {}) -> void:
	var stage: Cine = ground if kind in ["pouso", "decolagem"] else space
	if (space if stage == ground else ground).skip_all:   # pular vale para o voo inteiro
		return
	map_view.paused = true
	await stage.play(kind, db, PackedStringArray(before["ids"]), int(before["tanks"]), before["engine"], {"body": node["body"], "node": node["id"]}, caption, opts)
	map_view.paused = false


## Cena de um trabalho no chão, depois que as regras já o resolveram.
func _show_work(kind: String, tanks: int, node: Dictionary, caption: String, opts: Dictionary) -> void:
	if int(Partidas.opcoes["cenas"]) == 2:
		return
	var e: int = epoch
	var ids: PackedStringArray = []
	for m in ship().modules:
		ids.append(m.tech_id)
	opts["pecas"] = ids
	busy = true
	hud.visible = false
	map_view.paused = true
	ground.skip_all = false
	await ground.play(kind, db, ids, tanks, "" if engine < 0 else ship().modules[engine].tech_id, {"body": node["body"], "node": node["id"]}, caption, opts)
	if e != epoch:
		return
	map_view.paused = hangar.visible
	hud.visible = true
	busy = false
	refresh()


func on_income() -> void:
	if can_act() and GameRules.check_income(state).ok:
		Som.toca("ganho")
	_do(GameRules.check_income(state), func() -> Array[Dictionary]: return GameRules.income(db, state))


func on_extract() -> void:
	if not can_act():
		return
	var ok: bool = GameRules.check_extract(db, state, ship()).ok
	var before: float = Flight.fuel_mass(db, ship())
	_do(GameRules.check_extract(db, state, ship()), func() -> Array[Dictionary]: return GameRules.extract(db, state, ship()))
	if ok:
		var after: float = Flight.fuel_mass(db, ship())
		await _show_work("extrair", ShipModel.tanks_for(before), db.map.nodes[ship().node], "Extração: %s" % db.map.nodes[ship().node]["name"], {
			"ganho": roundi(after - before), "depois": ShipModel.tanks_for(after)})
	if engine >= 0 and db.map.is_site(ship().node):
		var size: int = int(db.map.nodes[ship().node]["site"]["size"])
		if int(Flight.thrust_report(db, ship(), engine, afterburn)["net"]) <= size:
			hud.toast("Já está pesada demais para decolar daqui. O cartão da volta mostra quanto soltar.", true)


func on_end_year() -> void:
	if not can_act():
		return
	var who: int = seat()
	if complete():
		hud.panel_kind = ""
		selected = ""
		_commit(who, Industry.end_turn(db, state, rng))
	else:
		_commit(who, GameRules.end_turn(db, state), state.players.size() > 1)
	_after_turn()


# Abastecer não gera aviso: o medidor e a reserva de água já mostram.
func on_load() -> void:
	if can_act() and GameRules.check_load_fuel(db, state, ship(), 1).ok:
		Som.toca("agua")
	_do(GameRules.check_load_fuel(db, state, ship(), 1), func() -> Array[Dictionary]: return GameRules.load_fuel(db, state, ship(), 1), true)


func on_unload() -> void:
	if can_act() and GameRules.check_unload_fuel(db, state, ship(), 1).ok:
		Som.toca("agua")
	_do(GameRules.check_unload_fuel(db, state, ship(), 1), func() -> Array[Dictionary]: return GameRules.unload_fuel(db, state, ship(), 1), true)


func on_lighten(steps: int) -> void:
	_do(GameRules.check_jettison(db, ship(), steps), func() -> Array[Dictionary]: return GameRules.jettison(db, state, ship(), steps), true)


func on_leave(parts: Array) -> void:
	_do(GameRules.check_leave(ship(), parts[0]), func() -> Array[Dictionary]:
		var events: Array[Dictionary] = []
		var order: Array = parts.duplicate()
		order.sort()
		for k in range(order.size() - 1, -1, -1):
			events.append_array(GameRules.leave(db, state, ship(), order[k]))
		return events)


func on_jettison() -> void:
	_do(GameRules.check_jettison(db, ship(), 1), func() -> Array[Dictionary]: return GameRules.jettison(db, state, ship(), 1))


## Trocar peças conserva a água, mas muda quantas queimas ela paga: o hangar diz isso.
func on_transfer(from: StackState, to: StackState, index: int) -> void:
	var before: int = burns_paid(engine)
	var motor: String = engine_name()
	if can_act() and GameRules.check_transfer(db, from, to, index).ok:
		Som.toca("encaixe")
	_do(GameRules.check_transfer(db, from, to, index), func() -> Array[Dictionary]: return GameRules.transfer(db, state, from, to, index), true)
	hangar.explain_burns(before, burns_paid(engine), Flight.fuel_mass(db, ship()), motor == engine_name())


func engine_name() -> String:
	return "" if engine < 0 else db.tech_name(ship().modules[engine].tech_id)


## Queimas que a água a bordo paga com um motor; -1 se ele não funciona ou não gasta.
func burns_paid(module: int) -> int:
	if module < 0:
		return -1
	var rep: Dictionary = Flight.thrust_report(db, ship(), module, false)
	if not rep["ok"] or float(rep["consumption"]) <= 0.0:
		return -1
	return mini(int(floor(float(Flight.fuel_steps(db, ship())) / float(rep["consumption"]))), maxi(0, int(rep["net"])))


func on_boost(tech_id: String) -> void:
	var ok: bool = can_act() and GameRules.check_boost(db, state, tech_id).ok
	_do(GameRules.check_boost(db, state, tech_id), func() -> Array[Dictionary]: return GameRules.boost(db, state, tech_id))
	if hangar.visible and state.players[state.current].hand.find(tech_id) < 0:
		hangar.tab = "base"
		hangar.refresh()
	if ok:
		await _show_work("lancar", 0, {"body": "terra", "id": "terra_leo"}, "Lançamento: %s" % db.tech_name(tech_id), {})


# ------------------------------------------------------------------ linha de comando
## Para capturas: godot --path . -- --fuel=4 --select=marte_orbita --shot=/tmp/a.png
func _apply_cli() -> void:
	var shot := ""
	coach.enabled = OS.get_cmdline_user_args().has("--dicas")
	if Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--shot=")):
		Partidas.opcoes["cenas"] = 2
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fuel="):
			GameRules.load_fuel(db, state, ship(), int(arg.trim_prefix("--fuel=")))
			refresh()
		elif arg.begins_with("--mount="):   # monta a nave para capturas de tela
			for id in arg.trim_prefix("--mount=").split(","):
				ship().modules.append(ModuleState.new(id))
			ship().wet_pos = db.strip.dry_pos(Flight.dry_mass(db, ship()))
			refresh()
		elif arg.begins_with("--em="):   # --em=espaço,água: põe a nave ali
			var c: PackedStringArray = arg.trim_prefix("--em=").split(",")
			ship().node = c[0]
			ship().wet_pos = db.strip.pos_of_mass(float(Flight.dry_mass(db, ship()) + int(c[1])))
			refresh()
			map_view.center_on(c[0], 13.0)
		elif arg.begins_with("--cartao="):   # pula para um cartão do guia
			coach.enabled = true
			coach._look_for_cards()
			for k in int(arg.trim_prefix("--cartao=")):
				coach._advance()
		elif arg.begins_with("--select="):
			selected = arg.trim_prefix("--select=")
			refresh()
		elif arg.begins_with("--fly="):
			fly(int(arg.trim_prefix("--fly=")))
		elif arg == "--safety":
			safety = true
			refresh()
		elif arg == "--extract":
			on_extract()
		elif arg == "--end":
			on_end_year()
		elif arg.begins_with("--view="):
			map_view.go_to(arg.trim_prefix("--view="), false)
		elif arg == "--hangar":
			toggle_hangar()
		elif arg.begins_with("--aba="):
			hangar.tab = arg.trim_prefix("--aba=")
			hangar.picked = player().hand.slice(0, 1)
			hangar.refresh()
		elif arg.begins_with("--cena="):   # --cena=tipo,espaço,segundos[,paraquedas][,aero]
			var c: PackedStringArray = arg.trim_prefix("--cena=").split(",")
			var ids: PackedStringArray = []
			for m in ship().modules:
				ids.append(m.tech_id)
			var n: Dictionary = db.map.nodes[c[1]]
			hud.visible = false
			map_view.paused = true
			var stage: Cine = ground if c[0] in ["pouso", "decolagem", "extrair", "lancar"] else space
			stage.play(c[0], db, ids, ShipModel.tanks_for(Flight.fuel_mass(db, ship())), ship().modules[engine].tech_id, {"body": n["body"], "node": c[1]}, "%s: %s" % [c[0].capitalize(), n["name"]], {"motor": not c.has("paraquedas"), "aero": c.has("aero"), "pecas": ids, "ganho": 6, "depois": 4})
			stage.freeze(float(c[2]))
		elif arg.begins_with("--voo="):   # --voo=segundos,de,para[,aero]: congela a viagem
			var stop: float = float(arg.trim_prefix("--voo="))
			hud.visible = false
			map_view.paused = true
			var ids: PackedStringArray = []
			for m in ship().modules:
				ids.append(m.tech_id)
			var ends: PackedStringArray = arg.trim_prefix("--voo=").split(",")
			transfer.play(db, ids, 4, ship().modules[engine].tech_id, Orbit.between(db, ends[1], ends[2]), {"aero": ends.size() > 3})
			transfer.freeze(stop)
		elif arg.begins_with("--menu="):
			_open_menu(arg.trim_prefix("--menu="))
		elif arg.begins_with("--corrida="):   # --corrida=objetivo,anos: robôs jogam até lá
			var c: PackedStringArray = arg.trim_prefix("--corrida=").split(",")
			start_match({"goal": c[0], "water": 24, "limit": 15, "players": [{"name": "Você", "kind": "robo", "level": 1}, {"name": "Vega", "kind": "robo", "level": 2}, {"name": "Orion", "kind": "robo", "level": 0}]})
			epoch += 1
			busy = false
			while state.year < int(c[1]) and not state.over:
				Turn.play_bot(db, state, rng)
			while state.current != 0 and not state.over:
				Turn.play_bot(db, state, rng)
			state.players[0].kind = "humano"
			_after_turn(true)
		elif arg.begins_with("--completo="):   # --completo=ano,rivais,semente: robôs jogam até lá
			var c: PackedStringArray = arg.trim_prefix("--completo=").split(",")
			menu.table["rivals"] = range(int(c[1])).map(func(_i: int) -> Dictionary: return {"level": 1, "style": ""})
			var cfg: Dictionary = menu.complete_config()
			state = Industry.new_match(db, cfg, int(c[2]))
			rng = SeededRng.new(int(c[2]))
			state.players[0].kind = "robo"
			state.players[0].style = "industrial"
			while state.year < int(c[0]) and not state.over:
				IndustryBot.play(db, state, rng)
			state.players[0].kind = "humano"
			state.players[0].style = ""
			_begin()
		elif arg.begins_with("--janela="):   # leilao, proposta, troca, corte
			match arg.trim_prefix("--janela="):
				"leilao":
					rodada.auction("propulsor")
				"proposta":
					mesa.ask_offer({"from": 1, "to": 0, "give": {"water": 3}, "take": {"cards": player().hand.slice(0, 1)}}, "")
				"troca":
					rodada.negotiate(1)
				"corte":
					mesa.ask_cut(0)
		elif arg.begins_with("--panel="):
			hud.open(arg.trim_prefix("--panel="))
		elif arg.begins_with("--shot="):
			shot = arg.trim_prefix("--shot=")
	if shot != "":
		await get_tree().create_timer(4.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit()
