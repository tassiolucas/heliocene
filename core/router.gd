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
	var s: Search = begin(db, stack)
	while s.step():
		pass
	return s.out


## Começa uma busca que pode ser feita aos poucos, para a tela não travar.
static func begin(db: ContentDB, stack: StackState) -> Search:
	var s := Search.new()
	s.db = db
	s.key = _key(stack)
	if _cache.has(s.key):
		s.out = _cache[s.key]
		s.ready = true
		return s
	s.ship = StackState.new()
	s.ship.kind = "nave"
	s.ship.push = stack.push
	s.ship.modules = stack.modules.duplicate()
	s.engines = Flight.thruster_indices(db, s.ship)
	var start := Spot.new()
	start.node = stack.node
	start.wet = stack.wet_pos
	s.open = [start]
	return s


class Search:
	var db: ContentDB
	var key := ""
	var ship: StackState
	var engines: Array[int] = []
	var out := {}
	var ready := false
	var open: Array[Spot] = []
	var _next := {}
	var _year := 1
	var _at := 0
	var _engine := 0

	## Calcula os voos de um motor a partir de uma escala. Devolve false quando acabou.
	func step() -> bool:
		if ready:
			return false
		if _at < open.size() and _engine < engines.size():
			_fly(open[_at], engines[_engine])
			_engine += 1
			if _engine >= engines.size():
				_engine = 0
				_at += 1
			return true
		var list: Array = _next.values()
		list.sort_custom(func(a: Spot, b: Spot) -> bool: return Router._ahead(db, a) > Router._ahead(db, b))
		open.assign(list.slice(0, BEAM))
		_next = {}
		_at = 0
		_year += 1
		if _year <= DEPTH and not open.is_empty() and not engines.is_empty():
			return true
		ready = true
		if Router._cache.size() > 6000:
			Router._cache.clear()
		Router._cache[key] = out
		return false

	func _fly(at: Spot, e: int) -> void:
		ship.node = at.node
		ship.wet_pos = at.wet
		var stops: Dictionary = Flight.plan(db, ship, e, false)["stops"]
		for dest: String in stops:
			for leg: Flight.Leg in Flight.choose(stops[dest]):
				var s := Spot.new()
				s.node = dest
				s.wet = at.wet - leg.spent()
				s.years = _year
				s.risks = at.risks + leg.risks
				s.rads = at.rads + leg.rads
				s.first = at.first if not at.first.is_empty() else {"motor": ship.modules[e].tech_id, "dest": dest, "risks": leg.risks, "wet": at.wet}
				var old: Dictionary = out.get(dest, {})
				if old.is_empty() or Router._cost(s) < float(old["cost"]):
					out[dest] = {"years": s.years, "risks": s.risks, "rads": s.rads, "wet": s.wet, "first": s.first, "cost": Router._cost(s)}
				# Pousado, a viagem acaba; dos outros lugares ela pode seguir no ano seguinte.
				if not db.map.is_site(dest) and str(db.map.nodes[dest]["kind"]) in ["orbita", "lagrange", "polo", "hohmann"] \
						and (not _next.has(dest) or s.wet - 6 * s.risks > _next[dest].wet - 6 * _next[dest].risks):
					_next[dest] = s


static func _cost(s: Spot) -> float:
	return float(s.years) + 1.5 * s.risks + 0.4 * s.rads - 0.01 * s.wet


## Lugares mais longe de casa e com mais água no tanque valem mais como escala.
static func _ahead(db: ContentDB, s: Spot) -> float:
	return float(s.wet) + 3.0 * absf(float(db.map.nodes[s.node]["solar"])) - 6.0 * s.risks
