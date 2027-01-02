class_name IndustryBot extends RefCounted
## Robô do jogo completo. Vê só o que está aberto na mesa e joga pelas mesmas
## regras de uma pessoa. O nível diz quão bem ele pensa; o estilo, o que ele quer.

const LOOKS := {
	"industrial": {"name": "Industrial", "text": "Quer fábricas, de preferência de materiais que ninguém mais tem.",
		"claim": 1.0, "factory": 1.35, "glory": 0.6, "trade": 0.8, "risk": 1.2, "keep": 1, "sell": 1.2},
	"negociante": {"name": "Negociante", "text": "Vive de leilão, revenda e trocas, e manda produtos para a Terra.",
		"claim": 0.9, "factory": 1.25, "glory": 0.6, "trade": 1.5, "risk": 1.1, "keep": 2, "sell": 1.4},
	"explorador": {"name": "Explorador", "text": "Corre atrás de glórias, território novo e colônias.",
		"claim": 1.2, "factory": 1.25, "glory": 1.3, "trade": 0.9, "risk": 0.9, "keep": 1, "sell": 0.8},
	"corsario": {"name": "Corsário", "text": "Toma território sem gente, usa fábrica alheia e derruba o preço dos outros.",
		"claim": 1.1, "factory": 1.0, "glory": 0.8, "trade": 0.7, "risk": 0.7, "keep": 0, "sell": 0.9},
	"prudente": {"name": "Prudente", "text": "Guarda reserva, paga o seguro e só sai com o plano fechado.",
		"claim": 0.9, "factory": 1.1, "glory": 0.8, "trade": 1.0, "risk": 2.0, "keep": 4, "sell": 1.0},
}

var db: ContentDB
var state: GameState
var who := 0
var level := 1
var look: Dictionary = {}
var best: Dictionary = {}        # melhor missão achada

var _p: PlayerState
var _loads: Array = []
var _search: Router.Search
var _settle := 0.0               # chance de a viagem avaliada acabar em colônia
var _dice := RandomNumberGenerator.new()


func _init(p_db: ContentDB, p_state: GameState, p_who: int) -> void:
	db = p_db
	state = p_state
	who = p_who
	_p = state.players[who]
	level = _p.level
	look = LOOKS.get(_p.style, LOOKS["industrial"])
	_dice.seed = hash([state.seed_value, state.year, who, state.history.size()])


func left() -> int:
	return state.limit - state.year


# ------------------------------------------------------------------ quanto vale uma patente
func _count(kind: String, without: String = "") -> int:
	var n := 0
	for id in _p.hand:
		n += 1 if str(db.tech(id)["kind"]) == kind else 0
	for s in _p.stacks:
		for m in s.modules:
			n += 1 if str(db.of(m).get("kind", "")) == kind else 0
	return maxi(0, n - 1) if without != "" and str(db.tech(without)["kind"]) == kind else n


## Água que a patente vale para este robô agora. mine: já é minha, quanto perco sem ela.
func worth(id: String, mine: bool = false) -> float:
	var t: Dictionary = db.tech(id)
	var kind: String = str(t["kind"])
	var have: int = _count(kind, id if mine else "")
	var need: float = {"robo": 6.0, "refinaria": 6.0, "propulsor": 5.0, "gerador": 2.0, "reator": 1.0, "radiador": 0.5}[kind]
	if kind == "gerador" and _wants_power():
		need = 4.5
	if kind == "radiador" and _count("reator") > 0:
		need = 2.5
	if _p.style == "industrial" and kind in ["robo", "refinaria"]:
		need += 1.0
	if have > 0:
		need = 1.2 if kind in ["robo", "refinaria", "propulsor"] else 0.4
	need -= 0.5 * (int(t["mass"]) - 1)
	# Fábrica minha que pode produzir esta peça faz dela uma mercadoria.
	for site: String in state.sites:
		if bool(state.sites[site]["factory"]) and int(state.sites[site]["owner"]) == who and str(db.map.nodes[site]["site"]["class"]) == str(t.get("material", "")):
			need += 2.0 * float(look["sell"])
			break
	if left() < 6:
		need *= 0.3
	return maxf(need, 2.0)   # sempre dá para revender


func _wants_power() -> bool:
	for id in _p.hand:
		if not (db.tech(id).get("needs", []) as Array).is_empty() or not (db.tech(id).get("requires", []) as Array).is_empty():
			return _count("gerador") == 0
	return false


# ------------------------------------------------------------------ leilão
## Lance neste leilão, ou -1 para desistir.
func bid() -> int:
	var a: Dictionary = state.auction
	var value: float = worth(str(a["card"]))
	for kind in Industry.bonus_kinds(db, str(a["card"])):
		value += 1.0 if Industry.top(state, kind) != "" else 0.0
	if who == int(a["starter"]):   # o que o rival oferece entraria no meu bolso
		value = value * 0.85 - 0.5
	value += 0.4 * float(_p.grudge.get(str(a["leader"]), 0))   # quem me fez mal paga mais caro
	value *= [0.6, 0.85, 1.0][level] * (1.0 + 0.15 * (_dice.randf() - 0.5))
	var least: int = Industry.min_bid(db, state, who)
	var purse: int = _p.water - (int(look["keep"]) if value < 6.0 else 0)
	return least if least <= mini(int(floor(value)), purse) else -1


# ------------------------------------------------------------------ plano de missão
## Prepara as naves que dá para montar com o que tem na base e na mão.
func prepare() -> void:
	best = {}
	_loads = []
	_search = null
	var ship: StackState = _p.ship()
	if ship.node != db.map.home and not ship.modules.is_empty():
		return
	var own: Array[ModuleState] = []
	own.append_array(_p.base().modules)
	own.append_array(ship.modules)
	for id in _p.hand:
		own.append(ModuleState.new(id))
	var by := {}
	for m in own:
		var k: String = str(db.of(m).get("kind", ""))
		(by.get_or_add(k, []) as Array).append(m)
	for k: String in by:
		(by[k] as Array).sort_custom(func(a: ModuleState, b: ModuleState) -> bool: return _heft(a) < _heft(b))
	var wide: int = [1, 2, 3][level]
	var crew: Array = (by.get("tripulacao", []) as Array).slice(0, 1)
	var power: Array = (by.get("gerador", []) as Array).slice(0, 1)
	var engines: Array = [[]]
	for m: ModuleState in (by.get("propulsor", []) as Array).slice(0, wide):
		var set_: Array = [m]
		if not (db.of(m).get("requires", []) as Array).is_empty():
			if power.is_empty():
				continue
			set_.append(power[0])
		engines.append(set_)
		if level > 0 and bool(db.of(m).get("boost", false)) and by.has("reator") and by.has("radiador"):
			var hot: Array = set_.duplicate()
			hot.append(by["reator"][0])
			hot.append(by["radiador"][0])
			engines.append(hot)
	var kits: Array = [[]]
	for r: ModuleState in (by.get("robo", []) as Array).slice(0, wide):
		kits.append([r])
		for f: ModuleState in (by.get("refinaria", []) as Array).slice(0, wide):
			kits.append([r, f])
	for f: ModuleState in (by.get("refinaria", []) as Array).slice(0, 1):
		kits.append([f])
	for e: Array in engines:
		for kit: Array in kits:
			for with_crew: bool in [true, false]:
				if with_crew and crew.is_empty() or not with_crew and (e.is_empty() or kit.is_empty()):
					continue
				var mods: Array[ModuleState] = []
				for m: ModuleState in (crew if with_crew else []) + e + kit:
					mods.append(m)
				var hungry: bool = kit.any(func(m: ModuleState) -> bool: return not (db.of(m).get("needs", []) as Array).is_empty())
				if hungry and not mods.any(func(m: ModuleState) -> bool: return str(db.of(m).get("provides", "")) != ""):
					if power.is_empty():
						continue
					mods.append(power[0])
				for tanks: int in [[6, 12], [4, 8, 13], [2, 4, 7, 10, 14, 18]][level]:
					_loads.append([mods, tanks])


	# As naves completas são avaliadas primeiro, caso o tempo de pensar acabe.
	_loads.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Array).size() < (b[0] as Array).size())


func _heft(m: ModuleState) -> float:
	return float(db.of(m).get("mass", 0)) + 0.5 * float(db.of(m).get("isru", 0)) - 0.1 * float((db.of(m).get("thruster", {}) as Dictionary).get("thrust", 0))


## Avalia um carregamento. Devolve true enquanto houver o que pensar.
func step() -> bool:
	if _loads.is_empty():
		return false
	var load_: Array = _loads.pop_back()
	var mods: Array[ModuleState] = load_[0]
	var tanks: int = load_[1]
	var s := StackState.new()
	s.owner = who
	s.node = db.map.home
	s.push = _p.ship().push
	s.modules = mods
	var dry: int = Flight.dry_mass(db, s)
	if dry + tanks > db.strip.max_wet:
		return true
	s.wet_pos = db.strip.pos_of_mass(float(dry + tanks))
	if _search == null:   # a busca de rotas é feita aos poucos; as próximas chamadas continuam
		_search = Router.begin(db, s)
	if _search.step():
		_loads.append(load_)
		return true
	_search = null
	var boost: Array[String] = []
	var cost := 0
	for m in mods:
		if not _p.base().modules.has(m) and not _p.ship().modules.has(m):
			boost.append(m.tech_id)
			cost += int(db.of(m)["mass"])
	var pool: int = _p.water + int(floor(Flight.fuel_mass(db, _p.ship()) + 0.0001))
	var lack: int = maxi(0, cost + tanks - pool)
	var prep: float = float(lack) / 1.4 + (1.0 if not boost.is_empty() else 0.0)
	var go: Dictionary = _judge(s, prep, float(cost + tanks))
	if not go.is_empty() and (best.is_empty() or float(go["rate"]) > float(best["rate"])):
		go["parts"] = mods.map(func(m: ModuleState) -> Array: return [m.tech_id, m.built])
		go["boost"] = boost
		go["tanks"] = tanks
		go["water"] = cost + tanks
		best = go
	return true


## Melhor destino para uma nave pronta: {"rate", "dest", "first", ...} ou vazio.
func _judge(s: StackState, prep: float, spend: float) -> Dictionary:
	var out := {}
	var ways: Dictionary = Router.reach(db, s)
	for node: String in ways:
		var w: Dictionary = ways[node]
		var years: float = prep + float(w["years"])
		if years + 1.0 > float(left()):
			continue
		var gain: float = prize(s, node)
		if gain <= 0.05:
			continue
		var safe: bool = _p.water - spend >= float(Industry.safety_cost(db, state, who) * int(w["risks"]))
		gain *= pow(0.84 if not safe else 0.97, float(w["risks"]) * float(look["risk"]))
		gain -= 0.35 * float(w["rads"])
		var stay := 0.0
		if Industry.has_crew(s) and db.map.is_site(node):   # quem vai precisa voltar, a não ser que funde uma colônia
			var risk: float = 1.0 - _settle
			var back: int = escape(db, node)
			if back > 30:
				gain -= 5.0 * risk
			else:
				stay = back * risk
		var rate: float = (gain - 0.06 * spend) / (years + 2.0 + stay)
		if rate > float(out.get("rate", 0.0)):
			out = {"rate": rate, "dest": node, "first": w["first"], "years": w["years"], "gain": gain}
	return out


static var _escape: Dictionary = {}


## Anos para a tripulação sair sozinha de um sítio, fazendo a água ali; 99 se não sai.
static func escape(db_: ContentDB, node: String) -> int:
	if _escape.has(node):
		return _escape[node]
	var s := StackState.new()
	s.node = node
	s.modules.append(ModuleState.new("capsula_criogenica"))
	var out := 99
	var rate: int = GameRules.yield_at(db_, s, node)
	if rate > 0:
		for tanks in [1, 2, 3, 4, 6, 8, 10, 13, 16]:
			s.wet_pos = db_.strip.pos_of_mass(1.0 + tanks)
			var ways: Dictionary = Router.reach(db_, s)
			if ways.has(db_.map.home):
				out = ceili(float(tanks) / rate) + int(ways[db_.map.home]["years"])
				break
	_escape[node] = out
	return out


## Pontos esperados de chegar a um lugar com estas peças.
func prize(s: StackState, node: String) -> float:
	var parts: Array[ModuleState] = []
	parts.append_array(s.modules)
	parts.append_array(Industry.parts_at(state, who, node) if s.node != node else [])
	var out := 0.0
	var has_crew: bool = Industry.has_crew(s)
	var is_site: bool = db.map.is_site(node)
	var full: bool = Industry.claims(state, who) >= Industry.num(db, "claim_limit")
	_settle = 0.0
	var chance := 0.0          # de o sítio onde pousei ficar meu
	if not full:
		var top := 0.0
		for m in parts:
			var t: Dictionary = db.of(m)
			if not t.has("isru") or not Industry.works(db, parts, m, node):
				continue
			var sum := 0.0
			var here := 0.0
			for site in Industry.search_sites(db, node, t):
				if Industry.open_site(state, site) and Industry.can_dig(db, t, site):
					var odd: float = Industry.odds(db, t, site) / 6.0
					if str(t.get("search", "")) == "estrada":
						odd = 1.0 - (1.0 - odd) * (1.0 - odd)
					sum += odd
					if site == node:
						here = odd
			if sum > top:
				top = sum
				chance = here
		out += top * float(look["claim"])
	if is_site:
		var site: Dictionary = state.sites.get(node, {})
		if not site.is_empty() and int(site["owner"]) == who and not bool(site["factory"]):
			chance = 1.0
		elif not site.is_empty() and int(site["owner"]) >= 0 and int(site["owner"]) != who and has_crew and not bool(site["factory"]) \
				and Industry.outlaw(db, state, who) and not state.anarchy and not Industry.crew_at(state, int(site["owner"]), node):
			chance = 1.0
			out += float(look["claim"]) * (1.3 if int(_p.grudge.get(str(site["owner"]), 0)) > 0 or _p.style == "corsario" else 0.8)
		if chance > 0.0 and Industry.working(db, parts, "robo", node) != null and Industry.working(db, parts, "refinaria", node) != null:
			var mat: String = str(db.map.nodes[node]["site"]["class"])
			var plant: float = 1.0 + Industry.price(db, state, mat, 1)
			for id in _p.hand:
				if str(db.tech(id).get("material", "")) == mat:
					plant += 0.5 * float(look["sell"])
			if _p.style == "corsario" and Industry.factories(db, state, mat) > 0:
				plant += 1.5
			if has_crew:
				_settle = chance
				plant += 2.0 if (db.pack["industry"]["life"] as Array).has(node) else 1.0
			out += chance * plant * float(look["factory"])
		if has_crew and not state.visited.has(node) and not state.glories.has(Industry.zone_of(db, node)) and _p.glory_aboard == "":
			out += 1.3 * float(look["glory"])
	elif node == db.map.home and _p.glory_aboard != "" and has_crew:
		out += 1.0 * float(look["glory"]) + 0.3
	return out


# ------------------------------------------------------------------ o voo do ano
## Nave longe de casa: o que fazer com ela. Devolve um lance de voo, ou vazio.
func flight() -> Dictionary:
	var ship: StackState = _p.ship()
	if ship.moved:
		return {}
	if ship.node == db.map.home:
		return _depart()
	if ship.modules.is_empty():
		return {}
	if level == 0 and _dice.randf() < 0.15:
		return {}
	# Ainda há trabalho aqui? Então fica.
	if not site_job().is_empty():
		return {}
	var go := {}
	var top: int = ship.wet_pos
	for wet: int in _lighter(ship):   # mais leve, a nave decola de onde cheia não sairia
		ship.wet_pos = wet
		var way: Dictionary = _judge(ship, 0.0, 0.0)
		if not way.is_empty() and float(way["rate"]) > float(go.get("rate", 0.0)):
			go = way
			go["cut"] = wet
	if go.is_empty() and Industry.has_crew(ship):   # nada a ganhar: volta para buscar outra missão
		for wet: int in _lighter(ship):
			ship.wet_pos = wet
			var ways: Dictionary = Router.reach(db, ship)
			if ways.has(db.map.home) and (go.is_empty() or int(ways[db.map.home]["years"]) < int(go["years"])):
				go = ways[db.map.home].duplicate()
				go["cut"] = wet
	ship.wet_pos = top
	if go.is_empty() and Industry.has_crew(ship) and ship.modules.size() > 1:   # a cápsula sozinha é leve e sai de quase tudo
		var solo: StackState = _solo(ship)
		var ways: Dictionary = Router.reach(db, solo)
		if ways.has(db.map.home):
			go = ways[db.map.home].duplicate()
			go["solo"] = true
	return go


func _solo(ship: StackState) -> StackState:
	var s := StackState.new()
	s.owner = who
	s.node = ship.node
	s.push = ship.push
	s.modules.append(ModuleState.new("capsula_criogenica"))
	s.wet_pos = db.strip.pos_of_mass(1.0 + Flight.fuel_mass(db, ship))
	return s


func _lighter(ship: StackState) -> Array[int]:
	var out: Array[int] = [ship.wet_pos]
	if level > 0:
		for mass: float in [16.0, 8.0, 4.0]:
			var pos: int = db.strip.pos_of_mass(mass)
			if pos < ship.wet_pos and mass > float(Flight.dry_mass(db, ship)):
				out.append(pos)
	return out


## Em casa: sai se a missão escolhida já está toda na base e com água.
func _depart() -> Dictionary:
	if best.is_empty() or not (best["boost"] as Array).is_empty() or float(best["rate"]) < _bar():
		return {}
	var pool: int = _p.water + int(floor(Flight.fuel_mass(db, _p.ship()) + 0.0001))
	if pool < int(best["tanks"]):
		return {}
	return best


## Só vale partir se a missão render mais do que juntar peças melhores.
func _bar() -> float:
	var full: bool = _count("robo") > 0 and _count("refinaria") > 0
	var bar: float = 0.16 if full else 0.42
	if _p.style == "explorador":
		bar *= 0.95 if full else 1.4   # gastar cedo toda a água numa glória atrasa a primeira fábrica
	elif _p.style == "prudente":
		bar *= 1.15
	return bar * (0.5 if left() < 12 else 1.0)


## Monta a nave do plano com as ações livres de sempre.
func mount(go: Dictionary) -> void:
	var ship: StackState = _p.ship()
	var base: StackState = _p.base()
	for i in range(ship.modules.size() - 1, -1, -1):
		GameRules.transfer(db, state, ship, base, i)
	for part: Array in go["parts"]:
		for i in base.modules.size():
			if base.modules[i].tech_id == str(part[0]) and base.modules[i].built == str(part[1]):
				GameRules.transfer(db, state, base, ship, i)
				break
	GameRules.load_fuel(db, state, ship, int(go["tanks"]))


# ------------------------------------------------------------------ a operação do ano
## Trabalho que só dá para fazer onde há peças minhas: prospectar e construir.
func site_job() -> Dictionary:
	if _p.operation_done:
		return {}
	for s in _p.stacks:
		if s.kind == "base" or s.modules.is_empty():
			continue
		if Industry.check_factory(db, state, s.node).ok:
			return {"op": "fabrica", "node": s.node}
	var ship: StackState = _p.ship()
	if not ship.modules.is_empty() and Industry.check_prospect(db, state, ship.node).ok:
		return {"op": "prospecta", "node": ship.node}
	return {}


## Ações livres antes de tudo: consertar, tomar território, fundar colônia, desmontar.
func free_actions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ship: StackState = _p.ship()
	for s in _p.stacks:
		if Industry.check_repair(state, s).ok:
			out.append_array(Industry.repair(db, state, s))
	if ship.modules.is_empty() or ship.node == db.map.home:
		return out
	if Industry.check_jump(db, state, ship.node).ok and (_p.style == "corsario" or int(_p.grudge.get(str(state.sites[ship.node]["owner"]), 0)) > 0 or _dice.randf() < 0.3):
		out.append_array(Industry.jump(db, state, ship.node))
	if Industry.check_colony(db, state, ship.node).ok:
		out.append_array(Industry.colony(db, state, ship.node))
	# Gente presa num lugar de onde não sai: fica num posto, e outra nave parte da Terra.
	if Industry.has_crew(ship) and not ship.moved and site_job().is_empty() and escape(db, ship.node) > 30 if db.map.is_site(ship.node) else false:
		if flight().is_empty() and Industry.can_post(db, state, who, ship.node):
			while not ship.modules.is_empty() and ship.node != db.map.home:
				var rng := SeededRng.new(0)
				out.append_array(Industry.drop(db, state, ship, 0, rng))
			return out
	# Sem gente e sem ter o que fazer, desmonta: as patentes valem mais na mão.
	if not ship.modules.is_empty() and not Industry.has_crew(ship) and site_job().is_empty() and not ship.moved \
			and _judge(ship, 0.0, 0.0).is_empty() and left() > 2:
		out.append_array(Industry.recall(db, state, ship))
	return out


## Melhor operação disponível: {"op", ...}. Sempre há renda.
func operation() -> Dictionary:
	if _p.operation_done:
		return {}
	var job: Dictionary = site_job()
	if not job.is_empty():
		return job
	# Com a reserva cheia, mais água vale pouco: melhor gastar em peças e missões.
	var thirst: float = clampf(1.25 - _p.water / 32.0, 0.35, 1.0)
	var list: Array = [[thirst, {"op": "renda"}]]
	var keep: int = int(look["keep"])
	# Lançar as peças da missão.
	if not best.is_empty() and not (best["boost"] as Array).is_empty() and float(best["rate"]) >= _bar():
		if Industry.check_boost(db, state, best["boost"]).ok and _p.water + int(floor(Flight.fuel_mass(db, _p.ship()) + 0.0001)) + 1 >= int(best["water"]):
			list.append([9.0, {"op": "lanca", "ids": best["boost"]}])
	# Nave presa num sítio úmido: faz água para sair de lá.
	var ship: StackState = _p.ship()
	if not ship.modules.is_empty() and GameRules.check_extract(db, state, ship).ok and Flight.fuel_mass(db, ship) < 9.0:
		list.append([2.6, {"op": "extrai"}])
	# Vender produto, despachar, encher o posto, fabricar.
	for i in _p.base().modules.size():
		var m: ModuleState = _p.base().modules[i]
		if m.built == "espaco" and not (best.get("parts", []) as Array).has([m.tech_id, m.built]):
			list.append([thirst * float(Industry.price(db, state, str(db.of(m)["material"]))), {"op": "vende_produto", "index": i}])
	for node: String in state.sites:
		if not Industry.can_use(db, state, who, node):
			continue
		var post: StackState = Industry.stack_at(state, who, node)
		var mat: String = str(db.map.nodes[node]["site"]["class"])
		var cash: float = Industry.price(db, state, mat) * float(look["sell"]) * thirst
		if ship.node == node and not ship.modules.is_empty() and Flight.fuel_mass(db, ship) < 6.0 and Industry.check_refuel(db, state, node).ok:
			list.append([3.2, {"op": "abastece", "node": node}])
		if post != null and not post.modules.is_empty():
			for i in post.modules.size():
				if Industry.check_deliver(db, state, node, i).ok:
					list.append([cash * 0.55, {"op": "despacha", "node": node, "index": i}])
			if post.cargo_tanks < Industry.freight(db, node) and left() > 3 and Industry.check_refuel(db, state, node).ok:
				list.append([cash * 0.42, {"op": "abastece", "node": node}])
		elif left() > 4:
			for id in _p.hand:
				if Industry.check_produce(db, state, node, id).ok and worth(id, true) < 5.0:
					list.append([cash * (0.36 if post == null or post.cargo_tanks < Industry.freight(db, node) else 0.42), {"op": "fabrica_peca", "node": node, "id": id}])
	# Vender patente que não faz falta.
	var needed: Array = (best.get("parts", []) as Array).map(func(x: Array) -> String: return str(x[0]))
	for id in _p.hand:
		var miss: float = worth(id, true)
		var gain: float = Industry.card_price(db, state, who) - maxf(0.0, miss - 2.0)
		if needed.has(id) and left() > 5:
			gain -= 3.0
		if _p.hand.size() >= Industry.num(db, "hand_limit"):
			gain += 1.0
		if left() <= 1:
			gain = 0.0
		list.append([gain * 0.75 * thirst * (1.1 if _p.style == "negociante" else 1.0), {"op": "vende", "id": id}])
	# Abrir leilão do que falta.
	if Industry.can_bid(db, state, who) and left() > 4:
		for kind: String in Industry.KINDS:
			var id: String = Industry.top(state, kind)
			if id == "":
				continue
			var value: float = worth(id) - 1.0
			for extra in Industry.bonus_kinds(db, id):
				value += 0.8 if Industry.top(state, extra) != "" else 0.0
			if _p.water < 2:
				value *= 0.5
			list.append([value * 0.8, {"op": "leilao", "kind": kind}])
	var pick: Array = list[0]
	for x: Array in list:
		if float(x[0]) * (1.0 + [0.5, 0.15, 0.0][level] * (_dice.randf() - 0.5)) > float(pick[0]):
			pick = x
	if _p.water < keep and str(pick[1]["op"]) == "leilao" and float(pick[0]) < 2.0:
		return {"op": "renda"}
	return pick[1]


## Faz a operação escolhida. O leilão só começa aqui; os lances vêm depois.
func do(op: Dictionary, rng: SeededRng) -> Array[Dictionary]:
	match str(op.get("op", "")):
		"fabrica": return Industry.build_factory(db, state, op["node"], rng)
		"prospecta": return Industry.prospect(db, state, op["node"], rng)
		"lanca": return Industry.boost(db, state, op["ids"])
		"extrai": return GameRules.extract(db, state, _p.ship())
		"vende_produto": return Industry.sell_product(db, state, op["index"])
		"abastece": return Industry.refuel(db, state, op["node"])
		"despacha": return Industry.deliver(db, state, op["node"], op["index"], rng)
		"fabrica_peca": return Industry.produce(db, state, op["node"], op["id"])
		"vende": return Industry.sell(db, state, op["id"])
		"leilao": return Industry.start_auction(db, state, op["kind"])
		"renda": return GameRules.income(db, state)
	return []


# ------------------------------------------------------------------ corte de verbas e trocas
func cut() -> String:
	var low: String = _p.hand[0]
	for id in _p.hand:
		if worth(id, true) < worth(low, true):
			low = id
	return low


## Quanto um lado da proposta vale para mim. mine: é o que eu entregaria.
func _side(side: Dictionary, mine: bool, other: int) -> float:
	var v: float = float(side.get("water", 0))
	for id: String in side.get("cards", []):
		v += worth(id, mine)
	if int(side.get("pass", 0)) > 0:
		v += float(side["pass"]) * (1.0 if mine else _pass_worth(other))
	return v


## Licença para usar fábricas vale mais quando a nave está lá ou há o que produzir.
func _pass_worth(owner: int) -> float:
	var v := 0.2
	for node: String in state.sites:
		if int(state.sites[node]["owner"]) != owner or not bool(state.sites[node]["factory"]):
			continue
		if _p.ship().node == node:
			v = maxf(v, 2.0)
		for id in _p.hand:
			if str(db.tech(id).get("material", "")) == str(db.map.nodes[node]["site"]["class"]):
				v = maxf(v, 1.1)
	return v


## Responde a uma proposta: {"ok", "why", "counter"}. counter é outra proposta, ou vazio.
func answer(offer: Dictionary) -> Dictionary:
	var from: int = int(offer["from"])
	var hate: float = float(_p.grudge.get(str(from), 0))
	if hate >= 6.0:
		return {"ok": false, "why": "Depois do que você fez, não negocio.", "counter": {}}
	var get_: float = _side(offer["give"], false, from)
	var lose: float = _side(offer["take"], true, from)
	var want: float = lose * (1.1 if _p.style == "negociante" else 1.2) + 0.3 + 0.5 * hate
	if get_ >= want:
		return {"ok": true, "why": "Negócio fechado.", "counter": {}}
	var lack: int = ceili(want - get_)
	var counter: Dictionary = offer.duplicate(true)
	# Primeiro abate do que me pedem em água; o resto, peço em água.
	var cut_: int = mini(lack, int(offer["take"].get("water", 0)))
	counter["take"]["water"] = int(offer["take"].get("water", 0)) - cut_
	counter["give"]["water"] = int(offer["give"].get("water", 0)) + lack - cut_
	var why: String = "Isso vale mais para mim."
	if hate > 0.0:
		why = "Não esqueci o que você fez. Vai custar mais."
	if int(offer.get("round", 0)) >= 2 or lose <= 0.0 or not Industry.check_trade(state, counter).ok or lack > 12:
		return {"ok": false, "why": why, "counter": {}}
	counter["round"] = int(offer.get("round", 0)) + 1
	return {"ok": false, "why": why, "counter": counter}


## Proposta que o robô leva a alguém neste ano, ou vazio.
func proposal() -> Dictionary:
	if left() < 5 or _dice.randf() > 0.3 * float(look["trade"]) * [0.5, 1.0, 1.0][level]:
		return {}
	var pick := {}
	var top := 1.5
	for other in state.players.size():
		if other == who or int(_p.grudge.get(str(other), 0)) >= 4:
			continue
		var them := IndustryBot.new(db, state, other)
		# Compra: patente que me faz mais falta do que ao dono.
		for id in state.players[other].hand:
			var gap: float = worth(id) - them.worth(id, true)
			var pay: int = ceili(them.worth(id, true) * 1.25 + 0.5)
			if gap > top and pay <= _p.water - int(look["keep"]) and _p.hand.size() < 5:
				top = gap
				pick = {"from": who, "to": other, "give": {"water": pay}, "take": {"cards": [id]}}
		# Venda: patente que sobra para mim e falta ao outro.
		for id in _p.hand:
			var gap: float = them.worth(id) - worth(id, true)
			var ask: int = ceili(maxf(worth(id, true) * 1.2, Industry.card_price(db, state, who) + 0.5))
			if gap > top and ask <= state.players[other].water and float(ask) < them.worth(id):
				top = gap
				pick = {"from": who, "to": other, "give": {"cards": [id]}, "take": {"water": ask}}
	if pick.is_empty() or not Industry.check_trade(state, pick).ok:
		return {}
	return pick


# ------------------------------------------------------------------ turno sem tela
## Um ano completo deste jogador, para testes e simulações. Só serve se todos forem robôs.
static func play(db_: ContentDB, st: GameState, rng: SeededRng) -> Array[Dictionary]:
	var me: int = st.current
	var out: Array[Dictionary] = []
	if st.cuts.has(me):
		out.append_array(Industry.discard(db_, st, me, IndustryBot.new(db_, st, me).cut()) if not st.players[me].hand.is_empty() else _no_cut(st, me))
	var bot := IndustryBot.new(db_, st, me)
	out.append_array(bot.free_actions())
	var deal: Dictionary = bot.proposal()
	if not deal.is_empty() and bool(IndustryBot.new(db_, st, int(deal["to"])).answer(deal)["ok"]):
		out.append_array(Industry.trade(db_, st, deal))
	bot.prepare()
	while bot.step():
		pass
	# Trabalho no lugar antes de voar; o resto da economia fica para depois do voo.
	var job: Dictionary = bot.site_job()
	if not job.is_empty():
		out.append_array(bot.do(job, rng))
		out.append_array(bot.free_actions())
	var go: Dictionary = bot.flight()
	if not go.is_empty():
		out.append_array(bot.fly(go, rng))
		out.append_array(bot.free_actions())
	out.append_array(bot.do(bot.operation(), rng))
	out.append_array(Industry.close_if_done(db_, st))
	while not st.auction.is_empty():
		var i: int = Industry.bidder(st)
		var value: int = IndustryBot.new(db_, st, i).bid()
		out.append_array(Industry.pass_bid(db_, st, i) if value < 0 else Industry.bid(db_, st, i, value))
	out.append_array(bot.free_actions())
	out.append_array(Industry.end_turn(db_, st, rng))
	return out


static func _no_cut(st: GameState, me: int) -> Array[Dictionary]:
	st.cuts.erase(me)
	return []


## Apronta a nave para o voo do plano; devolve {"motor", "leg", "safe"} ou vazio se não dá mais.
func ready_flight(go: Dictionary) -> Dictionary:
	var ship: StackState = _p.ship()
	if go.has("parts"):
		mount(go)
	elif go.has("solo"):
		for i in range(ship.modules.size() - 1, -1, -1):
			if ship.modules[i].tech_id != "capsula_criogenica":
				GameRules.leave(db, state, ship, i)
	elif go.has("cut") and int(go["cut"]) < ship.wet_pos:
		GameRules.jettison(db, state, ship, ship.wet_pos - int(go["cut"]))
	var first: Dictionary = go["first"]
	var motor: int = Turn.engine_index(ship, str(first["motor"]))
	if motor < 0:
		return {}
	var stops: Dictionary = Flight.plan(db, ship, motor, false)["stops"]
	if not stops.has(first["dest"]):
		return {}
	var legs: Array[Flight.Leg] = Flight.choose(stops[first["dest"]])
	var leg: Flight.Leg = legs[0]
	for l in legs:
		if l.risks == int(first["risks"]):
			leg = l
	var cost: int = Industry.safety_cost(db, state, who) * leg.risks
	var stake: int = ship.modules.size()
	var safe: bool = leg.risks > 0 and _p.water >= cost + (0 if stake > 2 or _p.style == "prudente" else 3) and (_p.style != "corsario" or stake > 3)
	return {"motor": motor, "leg": leg, "safe": safe}


func fly(go: Dictionary, rng: SeededRng) -> Array[Dictionary]:
	var r: Dictionary = ready_flight(go)
	if r.is_empty():
		return []
	var events: Array[Dictionary] = Flight.fly(db, state, _p.ship(), r["motor"], false, r["leg"], rng, r["safe"])
	events.append_array(Industry.after_flight(db, state, who, events, rng))
	return events
