extends SceneTree
## Joga o jogo completo pela interface de verdade, apertando botões ao acaso nos
## painéis, janelas e hangar, contra robôs. Confere que nada trava, que peças e
## patentes não somem nem se multiplicam e que a partida chega ao fim.
## Uso: godot --headless --path . -s tests/completo.gd [-- semente=N anos=N robos=N pessoas=N]

var falhas := 0
var apertos: Dictionary = {}


func _check(ok: bool, what: String) -> void:
	if not ok:
		falhas += 1
		if falhas < 12:
			print("FALHA: ", what)


## Quantas cópias de cada patente existem em baralhos, mãos e pilhas.
func _census(st: GameState) -> Dictionary:
	var n := {}
	var add := func(id: String) -> void: n[id] = int(n.get(id, 0)) + 1
	for k: String in st.decks:
		for id: String in st.decks[k]:
			add.call(id)
	if not st.auction.is_empty():
		add.call(str(st.auction["card"]))
	for p in st.players:
		for id in p.hand:
			add.call(id)
		for s in p.stacks:
			for m in s.modules:
				if m.tech_id != "capsula_criogenica":
					add.call(m.tech_id)
	return n


func _buttons(under: Node) -> Array:
	return under.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return (b as Button).is_visible_in_tree() and not (b as Button).disabled and not b.is_queued_for_deletion())


func _name(b: Button) -> String:
	if b.text != "":
		return b.text
	for l in b.find_children("*", "Label", true, false):
		return (l as Label).text
	return "(ícone)"


func _init() -> void:
	var opt := {"semente": 1, "anos": 12, "robos": 3, "pessoas": 1}
	for arg in OS.get_cmdline_user_args():
		if arg.contains("="):
			opt[arg.get_slice("=", 0)] = int(arg.get_slice("=", 1))
	var game: Game = (load("res://ui/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	for i in 3:
		await process_frame
	var r := RandomNumberGenerator.new()
	r.seed = opt["semente"]
	game.coach.enabled = false
	Partidas.opcoes["cenas"] = 2
	Partidas.opcoes["ritmo"] = 2
	game.menu.table["people"] = opt["pessoas"]
	game.menu.table["rivals"] = range(opt["robos"]).map(func(i: int) -> Dictionary: return {"level": i % 3, "style": ""})
	game.menu.table["limit"] = opt["anos"]
	game.start_complete(game.menu.complete_config())
	game.rng = SeededRng.new(opt["semente"])
	var copies: Dictionary = _census(game.state)
	var presses := 0
	var last := Time.get_ticks_msec()
	var mark := ""
	var in_year := 0
	var frames := 0
	while not game.state.over:
		await process_frame
		frames += 1
		if game.state.over:
			break
		var now: String = "%d|%d|%d|%d" % [game.state.year, game.state.current, presses, game.state.history.size()]
		if now != mark:
			mark = now
			last = Time.get_ticks_msec()
		if Time.get_ticks_msec() - last > 15000:
			_check(false, "parou no ano %d, vez de %s, janela %s, ocupado %s" % [game.state.year, game.state.players[game.state.current].name, game.mesa.visible, game.busy])
			break
		for c: Cine in [game.space, game.ground]:
			if c.visible:
				c.clock = 999.0
		if game.transfer.visible and game.transfer.clock < 900.0:
			game.transfer.clock = 999.0
		var list: Array = []
		if game.menu.visible:
			list = _buttons(game.menu)
		elif game.mesa.visible:
			list = _buttons(game.mesa)
		elif not game.can_act() or frames % 2 != 0:
			continue
		elif game.hangar.visible:
			list = _buttons(game.hangar)
		else:
			in_year += 1
			if in_year > 45:
				in_year = 0
				game.on_end_year()
				continue
			if r.randf() < 0.2 and not game.map_view.reach.is_empty():   # escolhe um destino no mapa
				var goals: Array = game.map_view.reach.keys()
				game._on_node_clicked(goals[r.randi() % goals.size()])
				continue
			list = _buttons(game.hud)
		list = list.filter(func(b: Button) -> bool: return not _name(b) in ["Menu", "Sair para o menu", "Recomeçar", "Opções", "Menu inicial"])
		if list.is_empty():
			continue
		var b: Button = list[r.randi() % list.size()]
		if r.randf() < 0.5:   # puxa para o que faz a partida andar
			for x: Button in list:
				if x.theme_type_variation in ["Forte", "Ouro"]:
					b = x
		presses += 1
		var label: String = _name(b).rstrip("0123456789 ·+−").left(18)
		apertos[label] = int(apertos.get(label, 0)) + 1
		b.pressed.emit()
		var st: GameState = game.state
		_check(_census(st) == copies, "as patentes mudaram depois de '%s'" % label)
		for p in st.players:
			_check(p.water >= 0, "%s ficou com água negativa depois de '%s'" % [p.name, label])
			_check(p.ship() != null and p.base() != null, "%s perdeu a base ou a nave" % p.name)
		if presses % 40 == 0:   # salvar e abrir devolve a mesma partida
			var text: String = JSON.stringify(st.to_dict())
			var back: GameState = game.safe_state(JSON.parse_string(text))
			_check(back != null and JSON.stringify(back.to_dict()) == text, "a partida salva não voltou igual no ano %d" % st.year)
	await process_frame
	await process_frame
	_check(not game.state.over or game.menu.visible and game.menu.page == "fim", "o resultado não abriu")
	print("completo: semente %d, %d apertos, ano %d, pontos %s" % [opt["semente"], presses, game.state.year, range(game.state.players.size()).map(func(i: int) -> int: return int(Industry.score(game.db, game.state, i)["total"]))])
	if OS.get_cmdline_user_args().has("contar"):
		print(apertos)
	print("Jogo completo sem falhas." if falhas == 0 else "%d falhas" % falhas)
	quit(0 if falhas == 0 else 1)
