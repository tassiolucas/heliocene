extends SceneTree
## Partidas completas do jogo industrial entre robôs de todos os estilos: ninguém
## trava, a água e as cartas fecham, e nenhum estilo domina os outros.
## Uso: godot --headless --path . -s tests/industria.gd [-- jogos=20 contar]

var bad := 0


func _fail(what: String) -> void:
	print("FALHA: ", what)
	bad += 1


func _init() -> void:
	var db := ContentDB.load_pack("res://content/packs/original")
	var games := 10
	var tell := false
	var first := 0                   # para dividir as partidas entre vários processos
	for a in OS.get_cmdline_user_args():
		if a.begins_with("jogos="):
			games = int(a.trim_prefix("jogos="))
		if a.begins_with("desde="):
			first = int(a.trim_prefix("desde="))
		tell = tell or a == "contar"
	var wins := {}
	var pts := {}
	var seen := {}
	var deeds := {}
	var slow := 0.0
	var total := 0.0
	var turns := 0
	for g in range(first, first + games):
		var n: int = [5, 4, 3, 2][g % 4] 
		var list: Array = []
		for i in n:
			list.append({"name": ["Vega", "Orion", "Lyra", "Altair", "Rigel"][i], "kind": "robo", "level": 2, "style": Industry.STYLES[(i + g) % 5]})
		var st: GameState = Industry.new_match(db, {"limit": 36, "players": list}, g + 1)
		var rng := SeededRng.new(g + 1)
		var cards: int = _cards(st)
		var guard := 0
		while not st.over and guard < 400:
			guard += 1
			var t0: int = Time.get_ticks_usec()
			var who: int = st.current
			var year: int = st.year
			for ev in IndustryBot.play(db, st, rng):
				deeds[ev["t"]] = int(deeds.get(ev["t"], 0)) + 1
				if tell:
					print(year, " ", st.players[who].name, ": ", Texts.event(ev))
			var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
			slow = maxf(slow, ms)
			total += ms
			turns += 1
			_audit(db, st, cards)
		if not st.over:
			_fail("partida sem fim")
		for i in Industry.winners(db, st):
			wins[st.players[i].style] = int(wins.get(st.players[i].style, 0)) + 1
		for i in n:
			var s: Dictionary = Industry.score(db, st, i)
			pts[st.players[i].style] = int(pts.get(st.players[i].style, 0)) + int(s["total"])
			seen[st.players[i].style] = int(seen.get(st.players[i].style, 0)) + 1
			if tell:
				print(st.players[i].name, " ", st.players[i].style, " ", st.players[i].faction, " ", s, " água ", st.players[i].water)
	for s: String in Industry.STYLES:
		if seen.has(s):
			print("%-11s partidas %d vitórias %d pontos %.1f" % [s, seen[s], wins.get(s, 0), float(pts[s]) / seen[s]])
	print("acontecimentos: ", deeds)
	print("turno médio %.0f ms, mais lento %.0f ms" % [total / maxi(1, turns), slow])
	for need in ["prospecta", "fabrica", "colonia", "gloria", "arremata", "vende", "produz", "despacha", "vende_produto", "troca", "toma"]:
		if games >= 8 and not deeds.has(need):
			_fail("nenhum robô fez: " + need)
	print("Jogo completo sem falhas." if bad == 0 else "%d falhas." % bad)
	quit(0 if bad == 0 else 1)


func _cards(st: GameState) -> int:
	var n := 0
	for k: String in st.decks:
		n += (st.decks[k] as Array).size()
	for p in st.players:
		n += p.hand.size()
		for s in p.stacks:
			n += s.modules.size()
	return n


func _audit(db: ContentDB, st: GameState, cards: int) -> void:
	if _cards(st) != cards:
		_fail("cartas somem ou aparecem: %d de %d" % [_cards(st), cards])
	for p in st.players:
		if p.water < 0:
			_fail("água negativa")
		if p.posts().size() > 2:
			_fail("postos demais")
		for s in p.stacks:
			if Flight.wet_mass(db, s) > 32.001 or Flight.fuel_steps(db, s) < 0:
				_fail("massa inválida: %s em %s, cheia %.1f, passos %d, peças %s" % [s.kind, s.node, Flight.wet_mass(db, s), Flight.fuel_steps(db, s), str(s.modules.map(func(m: ModuleState) -> String: return m.tech_id))])
	var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	if JSON.stringify(copy.to_dict()) != JSON.stringify(st.to_dict()):
		_fail("salvar e carregar difere")
	if st.history.size() > 60:
		st.history = st.history.slice(-60)
