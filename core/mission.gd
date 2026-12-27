class_name Mission extends RefCounted
## Missão guiada de um cenário: passos em ordem, cada um com uma condição
## verificada sobre o estado do jogo. Os textos e condições vêm do pacote.


static func data(db: ContentDB, scenario: String) -> Dictionary:
	var sc: Dictionary = (db.pack["scenarios"] as Dictionary).get(scenario, {})
	return sc.get("mission", {})


static func steps(db: ContentDB, scenario: String) -> Array:
	return data(db, scenario).get("steps", [])


static func done(db: ContentDB, state: GameState, cond: Dictionary, selected: String) -> bool:
	var ship: StackState = state.players[0].ship()
	var alive: bool = ship != null and not ship.modules.is_empty()
	match str(cond.get("type", "")):
		"fuel":
			return alive and Flight.fuel_steps(db, ship) >= int(cond["min"])
		"select":
			var wanted: Array = cond["nodes"]
			return wanted.has(selected) or (alive and wanted.has(ship.node))
		"at":
			return alive and (cond["nodes"] as Array).has(ship.node)
		"year":
			return state.year >= int(cond["min"])
		"ready":
			return alive and not ship.moved
		"return":   # a volta à Terra já cabe na nave, neste ano ou no próximo
			return alive and Guide.to(db, ship, db.map.home)["estado"] == "voar"
		"home":   # de volta à órbita da Terra depois de pousar no mundo da missão
			return alive and ship.node == db.map.home and state.history.any(
					func(h: Dictionary) -> bool: return str(h.get("t", "")) == "chegada" and _site_of(db, str(h.get("em", ""))) == str(cond["body"]))
		"site":
			return alive and db.map.is_site(ship.node) \
					and str(db.map.nodes[ship.node]["site"].get("body", "")) == str(cond["body"])
	return false


## Mundo de um sítio, pelo nome que aparece nos acontecimentos.
static func _site_of(db: ContentDB, title: String) -> String:
	for id: String in db.map.nodes:
		if str(db.map.nodes[id]["name"]) == title and db.map.is_site(id):
			return str(db.map.nodes[id]["site"].get("body", ""))
	return ""


## Avança state.mission_step enquanto o passo atual estiver cumprido.
## Cumprir o último passo encerra a missão, mesmo pulando os do meio.
static func advance(db: ContentDB, state: GameState, selected: String) -> void:
	var list: Array = steps(db, state.scenario)
	if list.is_empty():
		return
	if done(db, state, list[list.size() - 1]["done"], selected):
		state.mission_step = list.size()
	while state.mission_step < list.size() and done(db, state, list[state.mission_step]["done"], selected):
		state.mission_step += 1


static func lost(state: GameState) -> bool:
	var ship: StackState = state.players[0].ship()
	if ship != null and not ship.modules.is_empty():
		return false
	# Desmontar a nave no hangar não é perdê-la: só conta se o último voo a destruiu.
	return state.history.any(func(h: Dictionary) -> bool: return str(h.get("t", "")) == "nave_perdida")
