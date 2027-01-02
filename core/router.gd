class_name Router extends RefCounted
## Viagens de vários anos: dada uma nave, aonde ela chega, em quantos anos e com
## que risco. O resultado não depende da partida, por isso fica guardado.

const DEPTH := 4
const BEAM := 5

class Spot:
	var node := ""
	var wet := 0
	var years := 0
	var risks := 0
	var rads := 0
	var first := {}

static var _cache: Dictionary = {}


static func clear() -> void:
	_cache.clear()


static func _key(s: StackState) -> String:
	var ids: PackedStringArray = []
	for m in s.modules:
		ids.append(m.tech_id + ("*" if m.built == "espaco" else ""))
	ids.sort()
	return "%s|%s|%d|%d" % [",".join(ids), s.node, s.wet_pos, s.push]


## {espaço: {"years", "risks", "rads", "wet", "first"}}: o melhor jeito de parar em cada um.
static func reach(db: ContentDB, stack: StackState) -> Dictionary:
	var key: String = _key(stack)
	if _cache.has(key):
		return _cache[key]
	var ship := StackState.new()
	ship.kind = "nave"
	ship.push = stack.push
	ship.modules = stack.modules
	var start := Spot.new()
	start.node = stack.node
	start.wet = stack.wet_pos
	var out := {}
	var open: Array[Spot] = [start]
	for year in range(1, DEPTH + 1):
		var next := {}
		for at in open:
			ship.node = at.node
			ship.wet_pos = at.wet
			for e: int in Flight.thruster_indices(db, ship):
				var stops: Dictionary = Flight.plan(db, ship, e, false)["stops"]
				for dest: String in stops:
					for leg: Flight.Leg in Flight.choose(stops[dest]):
						var s := Spot.new()
						s.node = dest
						s.wet = at.wet - leg.spent()
						s.years = year
						s.risks = at.risks + leg.risks
						s.rads = at.rads + leg.rads
						s.first = at.first if not at.first.is_empty() else {"motor": ship.modules[e].tech_id, "dest": dest, "risks": leg.risks, "wet": at.wet}
						var old: Dictionary = out.get(dest, {})
						if old.is_empty() or _cost(s) < float(old["cost"]):
							out[dest] = {"years": s.years, "risks": s.risks, "rads": s.rads, "wet": s.wet, "first": s.first, "cost": _cost(s)}
						# Pousado, a viagem acaba; dos outros lugares ela pode seguir no ano seguinte.
						if not db.map.is_site(dest) and str(db.map.nodes[dest]["kind"]) in ["orbita", "lagrange", "polo", "hohmann"] \
								and (not next.has(dest) or s.wet - 6 * s.risks > next[dest].wet - 6 * next[dest].risks):
							next[dest] = s
		var list: Array = next.values()
		list.sort_custom(func(a: Spot, b: Spot) -> bool: return _ahead(db, a) > _ahead(db, b))
		open.assign(list.slice(0, BEAM))
	if _cache.size() > 6000:
		_cache.clear()
	_cache[key] = out
	return out


static func _cost(s: Spot) -> float:
	return float(s.years) + 1.5 * s.risks + 0.4 * s.rads - 0.01 * s.wet


## Lugares mais longe de casa e com mais água no tanque valem mais como escala.
static func _ahead(db: ContentDB, s: Spot) -> float:
	return float(s.wet) + 3.0 * absf(float(db.map.nodes[s.node]["solar"])) - 6.0 * s.risks
