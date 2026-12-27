class_name Guide extends RefCounted
## Conselheiro: diz o que falta para a nave chegar a um destino e qual é a
## próxima ação. Faz as contas com as mesmas regras do voo, sem mudar a partida.
##
## estado: "voar" (dá agora), "soltar" (água demais), "faltar" (água de menos),
## "parada" (dá com uma escala), "buscar" (há água ao alcance para fazer a volta),
## "largar" (só deixando peças para trás) ou "nada".

const FINE := ["voar", "soltar", "parada"]


static func to(db: ContentDB, ship: StackState, dest: String, prefer: int = -1) -> Dictionary:
	var out: Dictionary = _direct(db, ship, dest, prefer)
	if _works(out):
		return out
	var well: Dictionary = _find_water(db, ship, dest)
	if not well.is_empty():
		out.merge(well, true)
		return out
	var drop: Array[int] = _what_to_leave(db, ship, dest)
	if not drop.is_empty():
		out["estado"] = "largar"
		out["largar"] = drop
	return out


static func _works(plan: Dictionary) -> bool:
	return FINE.has(plan["estado"]) or plan["estado"] == "faltar" and int(plan["tira"]) > 0


## O que o guia diria se a nave já tivesse voado esta rota.
static func after(db: ContentDB, ship: StackState, leg: Flight.Leg, dest: String) -> Dictionary:
	var there := StackState.from_dict(ship.to_dict())
	there.node = leg.node
	there.wet_pos = maxi(ship.wet_pos - leg.spent(), db.strip.dry_pos(Flight.dry_mass(db, ship)))
	return to(db, there, dest)


## Sítio ao alcance em que dá para fazer a água da volta.
static func _find_water(db: ContentDB, ship: StackState, dest: String) -> Dictionary:
	var out := {}
	var best := 0.0
	for i in Flight.thruster_indices(db, ship):
		var stops: Dictionary = Flight.plan(db, ship, i, false)["stops"]
		for id: String in stops:
			var gain: int = GameRules.yield_at(db, ship, id)
			if gain < 1:
				continue
			var leg: Flight.Leg = Flight.choose(stops[id])[0]
			var worth: float = float(gain) * 10.0 - float(leg.spent()) - float(leg.risks)
			if not out.is_empty() and worth <= best:
				continue
			var there := StackState.from_dict(ship.to_dict())
			there.node = id
			there.wet_pos -= leg.spent()
			if _works(_direct(db, there, dest, i)):
				best = worth
				out = {"estado": "buscar", "motor": i, "meio": id}
	return out


## Menor conjunto de peças que, deixado para trás, torna a volta possível.
static func _what_to_leave(db: ContentDB, ship: StackState, dest: String) -> Array[int]:
	var n: int = ship.modules.size()
	var best: Array[int] = []
	var least := 99
	for mask in range(1, 1 << mini(n, 8)):
		var gone: Array[int] = []
		var mass := 0
		for i in n:
			if mask & (1 << i):
				gone.append(i)
				mass += int(db.tech(ship.modules[i].tech_id).get("mass", 0))
		var score: int = gone.size() * 10 + mass
		if gone.size() == n or score >= least:
			continue
		var lean := StackState.from_dict(ship.to_dict())
		var water: float = Flight.fuel_mass(db, ship)
		for k in range(gone.size() - 1, -1, -1):
			lean.modules.remove_at(gone[k])
		Flight.rebalance(db, lean, water)
		if _works(_direct(db, lean, dest, -1)) or not _find_water(db, lean, dest).is_empty():
			best = gone
			least = score
	return best


static func _direct(db: ContentDB, ship: StackState, dest: String, prefer: int) -> Dictionary:
	var out := {"estado": "nada", "motor": -1, "passos": 0, "falta": 0, "meio": "", "tira": GameRules.yield_at(db, ship, ship.node), "voou": ship.moved}
	var engines: Array[int] = Flight.thruster_indices(db, ship)
	if engines.has(prefer):
		engines.erase(prefer)
		engines.push_front(prefer)
	var best: Flight.Leg = null
	for i in engines:
		var leg: Flight.Leg = _reach(db, ship, i, dest)
		if leg != null and (best == null or leg.spent() < best.spent()):
			best = leg
			out["estado"] = "voar"
			out["motor"] = i
			if i == prefer:
				return out
	if best != null:
		return out
	var full: int = ship.wet_pos
	var dry: int = db.strip.dry_pos(Flight.dry_mass(db, ship))
	# Mais leve: o empuxo só muda na troca de classe de peso.
	for i in engines:
		for wc: Dictionary in db.strip.classes:
			var pos: int = db.strip.pos_of_mass(float(wc["max_wet"]))
			if pos >= full or pos <= dry:
				continue
			ship.wet_pos = pos
			var ok: bool = _reach(db, ship, i, dest) != null
			ship.wet_pos = full
			if ok and (out["estado"] != "soltar" or full - pos < int(out["passos"])):
				out["estado"] = "soltar"
				out["motor"] = i
				out["passos"] = full - pos
	if out["estado"] == "soltar":
		return out
	# Mais cheia: quanto de água falta no tanque.
	for i in engines:
		for wc: Dictionary in db.strip.classes:
			var pos: int = db.strip.pos_of_mass(float(wc["max_wet"]))
			if pos <= full:
				continue
			ship.wet_pos = pos
			var leg: Flight.Leg = _reach(db, ship, i, dest)
			ship.wet_pos = full
			if leg == null:
				continue
			var lack: int = maxi(1, int(ceil(db.strip.mass_at(float(dry + leg.spent())) - Flight.wet_mass(db, ship) - 0.0001)))
			if out["estado"] != "faltar" or lack < int(out["falta"]):
				out["estado"] = "faltar"
				out["motor"] = i
				out["falta"] = lack
			break
	if out["estado"] == "faltar" and int(out["tira"]) > 0:
		return out
	var stop: Dictionary = _halfway(db, ship, engines, dest)
	if not stop.is_empty():
		out.merge(stop, true)
	return out


## A rota mais barata até o destino com este motor, ou null.
static func _reach(db: ContentDB, ship: StackState, engine: int, dest: String) -> Flight.Leg:
	var stops: Dictionary = Flight.plan(db, ship, engine, false)["stops"]
	if not stops.has(dest):
		return null
	return Flight.choose(stops[dest])[0]


## Escala: um lugar ao alcance de onde a viagem fecha no ano seguinte.
static func _halfway(db: ContentDB, ship: StackState, engines: Array[int], dest: String) -> Dictionary:
	var node: String = ship.node
	var full: int = ship.wet_pos
	var out := {}
	var cost := 9999
	for i in engines:
		var stops: Dictionary = Flight.plan(db, ship, i, false)["stops"]
		for id: String in stops:
			var leg: Flight.Leg = Flight.choose(stops[id])[0]
			if leg.spent() >= cost:
				continue
			ship.node = id
			ship.wet_pos = full - leg.spent()
			var ok: bool = false
			for j in engines:
				ok = ok or _reach(db, ship, j, dest) != null
			ship.node = node
			ship.wet_pos = full
			if ok:
				cost = leg.spent()
				out = {"estado": "parada", "motor": i, "meio": id, "falta": 0}
	return out
