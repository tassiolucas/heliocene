class_name Industry extends RefCounted
## O jogo completo: leilão de patentes, mercado, prospecção, fábricas, produção,
## entrega, glórias, colônias, disputa de território, ciclo do Sol e pontos.
## Mesmo desenho de GameRules: check_* devolve Verdict; a outra aplica e narra.

const KINDS := ["propulsor", "robo", "refinaria", "gerador", "reator", "radiador"]
const MATERIALS := ["carbono", "silicato", "metal", "basalto"]
const STYLES := ["industrial", "negociante", "explorador", "corsario", "prudente"]


static func on(state: GameState) -> bool:
	return state.scenario == "industria"


static func num(db: ContentDB, key: String) -> int:
	return int(db.pack["industry"][key])


static func faction(db: ContentDB, id: String) -> Dictionary:
	for f: Dictionary in db.pack.get("factions", []):
		if str(f["id"]) == id:
			return f
	return {}


static func perk(db: ContentDB, state: GameState, who: int) -> String:
	return str(faction(db, state.players[who].faction).get("perk", ""))


static func _log(state: GameState, ev: Dictionary) -> Array[Dictionary]:
	state.history.append(ev)
	var out: Array[Dictionary] = [ev]
	return out


# ------------------------------------------------------------------ partida nova
## cfg: {"water", "limit", "players": [{"name", "kind", "level", "style", "faction"}]}
static func new_match(db: ContentDB, cfg: Dictionary, seed_value: int) -> GameState:
	var state := GameState.new()
	state.seed_value = seed_value
	state.scenario = "industria"
	state.limit = int(cfg.get("limit", 24))
	var sc: Dictionary = db.pack["scenarios"]["industria"]
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([seed_value, "baralhos"])
	var free: Array = (db.pack["factions"] as Array).map(func(f: Dictionary) -> String: return str(f["id"]))
	for spec: Dictionary in cfg["players"]:
		free.erase(str(spec.get("faction", "")))
	_shuffle(free, dice)
	var styles: Array = STYLES.duplicate()
	_shuffle(styles, dice)
	for spec: Dictionary in cfg["players"]:
		var p: PlayerState = GameRules.new_player(db, sc, state.players.size())
		p.name = str(spec["name"])
		p.kind = str(spec.get("kind", "humano"))
		p.level = int(spec.get("level", 1))
		p.style = str(spec.get("style", ""))
		if p.style == "" and p.kind == "robo":
			p.style = styles.pop_back() if not styles.is_empty() else STYLES[dice.randi() % STYLES.size()]
		p.faction = str(spec.get("faction", ""))
		if p.faction == "" and p.style == "corsario" and free.has("rasante"):
			p.faction = "rasante"
			free.erase("rasante")
		p.water = int(cfg.get("water", sc.get("water", 10)))
		state.players.append(p)
	for i in state.players.size():
		var p: PlayerState = state.players[i]
		if p.faction == "" and not free.is_empty():
			p.faction = free.pop_back()
		if perk(db, state, i) == "feixe":
			p.ship().push = 1
	# Mesa cheia disputa duas licenças de cada patente; com um ou dois jogadores, só uma.
	var copies: int = 1 if state.players.size() < 3 else 2
	for kind: String in KINDS:
		var deck: Array = []
		for id: String in db.techs:
			if str(db.tech(id).get("kind", "")) == kind:
				for c in copies:
					deck.append(id)
		_shuffle(deck, dice)
		state.decks[kind] = deck
	return state


static func _shuffle(list: Array, dice: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j: int = dice.randi() % (i + 1)
		var keep: Variant = list[i]
		list[i] = list[j]
		list[j] = keep


# ------------------------------------------------------------------ Sol e zonas
## Estação do ciclo do Sol: 4 anos azul, 4 amarela e 4 vermelha.
static func season(state: GameState) -> String:
	if not on(state):
		return ""
	return ["azul", "amarela", "vermelha"][((state.year - 1) % 12) / 4]


static func zone_of(db: ContentDB, node: String) -> String:
	var n: Dictionary = db.map.nodes[node]
	var body: String = str(n["body"])
	if body in ["mercurio", "venus", "marte"]:
		return body
	if body in ["fobos", "deimos"]:
		return "marte"
	return "cinturao" if int(n["solar"]) <= -2 else ("mercurio" if int(n["solar"]) >= 2 else ("venus" if int(n["solar"]) == 1 else "terra"))


static func zone_name(db: ContentDB, zone: String) -> String:
	return str(db.pack["industry"]["zones"][zone][0])


static func safety_cost(db: ContentDB, state: GameState, who: int) -> int:
	var cost: int = int(db.rules.get("safety_cost", 4))
	return cost / 2 if on(state) and perk(db, state, who) == "seguro" else cost


# ------------------------------------------------------------------ peças que funcionam
static func has_crew(stack: StackState) -> bool:
	return stack.modules.any(func(m: ModuleState) -> bool: return m.tech_id == "capsula_criogenica")


static func crew_at(state: GameState, who: int, node: String) -> bool:
	for s in state.players[who].stacks:
		if s.kind != "base" and s.node == node and has_crew(s):
			return true
	var site: Dictionary = state.sites.get(node, {})
	return bool(site.get("colony", false)) and int(site["owner"]) == who


## Todas as peças do jogador num lugar, na nave ou em posto.
static func parts_at(state: GameState, who: int, node: String) -> Array[ModuleState]:
	var out: Array[ModuleState] = []
	for s in state.players[who].stacks:
		if s.kind != "base" and s.node == node:
			out.append_array(s.modules)
	return out


## A peça tem a energia e o Sol de que precisa naquele lugar?
static func works(db: ContentDB, parts: Array[ModuleState], m: ModuleState, node: String) -> bool:
	var t: Dictionary = db.of(m)
	if bool(t.get("near_sun", false)) and int(db.map.nodes[node]["solar"]) < -1:
		return false
	if (t.get("needs", []) as Array).has("energia"):
		var ok := false
		for o in parts:
			ok = ok or str(db.of(o).get("provides", "")) != ""
		return ok
	return true


static func working(db: ContentDB, parts: Array[ModuleState], kind: String, node: String) -> ModuleState:
	var best: ModuleState = null
	for m in parts:
		if str(db.of(m).get("kind", "")) == kind and works(db, parts, m, node) \
				and (best == null or int(db.of(m).get("isru", 9)) < int(db.of(best).get("isru", 9))):
			best = m
	return best


# ------------------------------------------------------------------ leilão
static func top(state: GameState, kind: String) -> String:
	var deck: Array = state.decks.get(kind, [])
	return "" if deck.is_empty() else str(deck[0])


## Suportes que vêm de brinde com a patente: o de cima de cada baralho pedido.
static func bonus_kinds(db: ContentDB, id: String) -> Array[String]:
	var out: Array[String] = []
	var t: Dictionary = db.tech(id)
	if (t.get("requires", []) as Array).has("gerador") or (t.get("needs", []) as Array).has("energia"):
		out.append("gerador")
	if str(t.get("provides", "")) == "reator":
		out.append("radiador")
	return out


static func can_bid(db: ContentDB, state: GameState, who: int) -> bool:
	return state.players[who].hand.size() < num(db, "hand_limit")


static func check_auction(db: ContentDB, state: GameState, kind: String) -> Verdict:
	var v: Verdict = GameRules.check_income(state)
	if top(state, kind) == "":
		v.add("baralho_vazio")
	if not can_bid(db, state, state.current):
		v.add("mao_cheia", {"max": num(db, "hand_limit")})
	return v


## Abre o leilão da carta de cima. Quem abre já entra com lance zero.
static func start_auction(db: ContentDB, state: GameState, kind: String) -> Array[Dictionary]:
	var who: int = state.current
	state.players[who].operation_done = true
	var id: String = top(state, kind)
	(state.decks[kind] as Array).pop_front()
	var inside: Array = []
	for k in state.players.size():
		var i: int = (who + 1 + k) % state.players.size()
		if can_bid(db, state, i):
			inside.append(i)
	state.auction = {"card": id, "kind": kind, "starter": who, "high": 0, "leader": who, "inside": inside, "at": 0}
	var out: Array[Dictionary] = _log(state, {"t": "leilao", "quem": state.players[who].name, "nome": db.tech_name(id)})
	_seek(state)
	return out


## Quem empata com o lance maior leva: quem abriu, ou a Liga Meridiano.
static func ties(db: ContentDB, state: GameState, who: int) -> bool:
	var leader: int = int(state.auction["leader"])
	if perk(db, state, leader) == "desempate":
		return false
	return perk(db, state, who) == "desempate" or (who == int(state.auction["starter"]) and leader != who)


static func min_bid(db: ContentDB, state: GameState, who: int) -> int:
	return int(state.auction["high"]) + (0 if ties(db, state, who) else 1)


## Pula quem já está ganhando: ele não precisa cobrir o próprio lance.
static func _seek(state: GameState) -> void:
	var a: Dictionary = state.auction
	var inside: Array = a["inside"]
	if inside.size() > 1:
		a["at"] = int(a["at"]) % inside.size()
		if int(inside[a["at"]]) == int(a["leader"]):
			a["at"] = (int(a["at"]) + 1) % inside.size()


## Jogador que deve dar lance agora; -1 se o leilão já pode fechar.
static func bidder(state: GameState) -> int:
	if state.auction.is_empty():
		return -1
	var inside: Array = state.auction["inside"]
	if inside.is_empty() or (inside.size() == 1 and int(inside[0]) == int(state.auction["leader"])):
		return -1
	return int(inside[int(state.auction["at"]) % inside.size()])


static func check_bid(db: ContentDB, state: GameState, who: int, value: int) -> Verdict:
	var v := Verdict.new()
	if bidder(state) != who:
		return v.add("nao_e_sua_vez")
	if value < min_bid(db, state, who):
		v.add("lance_baixo", {"min": min_bid(db, state, who)})
	if value > state.players[who].water:
		v.add("agua_insuficiente", {"custo": value, "tem": state.players[who].water})
	return v


static func bid(db: ContentDB, state: GameState, who: int, value: int) -> Array[Dictionary]:
	var a: Dictionary = state.auction
	a["high"] = value
	a["leader"] = who
	var out: Array[Dictionary] = _log(state, {"t": "lance", "quem": state.players[who].name, "valor": value})
	a["at"] = int(a["at"]) + 1
	_seek(state)
	if bidder(state) < 0:
		out.append_array(_close(db, state))
	return out


static func pass_bid(db: ContentDB, state: GameState, who: int) -> Array[Dictionary]:
	var a: Dictionary = state.auction
	var out: Array[Dictionary] = _log(state, {"t": "passa", "quem": state.players[who].name})
	(a["inside"] as Array).erase(who)
	_seek(state)
	if bidder(state) < 0:
		out.append_array(_close(db, state))
	return out


## Fecha o leilão sem adversário capaz de dar lance.
static func close_if_done(db: ContentDB, state: GameState) -> Array[Dictionary]:
	if state.auction.is_empty() or bidder(state) >= 0:
		return []
	return _close(db, state)


static func _close(db: ContentDB, state: GameState) -> Array[Dictionary]:
	var a: Dictionary = state.auction
	var who: int = int(a["leader"])
	var starter: int = int(a["starter"])
	var price: int = int(a["high"])
	state.auction = {}
	state.players[who].water -= price
	if who != starter:
		state.players[starter].water += price
	var got: Array[String] = [str(a["card"])]
	for kind in bonus_kinds(db, str(a["card"])):
		if top(state, kind) != "":
			got.append(str((state.decks[kind] as Array).pop_front()))
	state.players[who].hand.append_array(got)
	return _log(state, {"t": "arremata", "quem": state.players[who].name, "nome": db.tech_name(got[0]), "valor": price,
		"para": "" if who == starter else state.players[starter].name,
		"brinde": got.slice(1).map(func(id: String) -> String: return db.tech_name(id))})


# ------------------------------------------------------------------ mercado
static func to_deck(db: ContentDB, state: GameState, id: String) -> void:
	(state.decks[str(db.tech(id)["kind"])] as Array).append(id)


static func card_price(db: ContentDB, state: GameState, who: int) -> int:
	return num(db, "card_price") + (1 if perk(db, state, who) == "mercado" else 0)


static func check_sell(state: GameState, id: String) -> Verdict:
	var v: Verdict = GameRules.check_income(state)
	if not state.players[state.current].hand.has(id):
		v.add("nao_esta_na_mao")
	return v


static func sell(db: ContentDB, state: GameState, id: String) -> Array[Dictionary]:
	var p: PlayerState = state.players[state.current]
	var gain: int = card_price(db, state, state.current)
	p.hand.erase(id)
	to_deck(db, state, id)
	p.water += gain
	p.operation_done = true
	return _log(state, {"t": "vende", "quem": p.name, "nome": db.tech_name(id), "valor": gain})


static func factories(db: ContentDB, state: GameState, material: String) -> int:
	var n := 0
	for id: String in state.sites:
		if bool(state.sites[id].get("factory", false)) and str(db.map.nodes[id]["site"]["class"]) == material:
			n += 1
	return n


## Preço de um produto: cai conforme mais fábricas do mesmo material existem.
static func price(db: ContentDB, state: GameState, material: String, more: int = 0) -> int:
	var list: Array = db.pack["industry"]["prices"]
	return int(list[mini(factories(db, state, material) + more, list.size() - 1)])


static func check_sell_product(state: GameState, index: int) -> Verdict:
	var v: Verdict = GameRules.check_income(state)
	var base: StackState = state.players[state.current].base()
	if index < 0 or index >= base.modules.size() or base.modules[index].built != "espaco":
		v.add("nao_e_produto")
	return v


## Vende um produto do espaço que está na órbita da Terra. A patente volta para a mão.
static func sell_product(db: ContentDB, state: GameState, index: int) -> Array[Dictionary]:
	var p: PlayerState = state.players[state.current]
	var m: ModuleState = p.base().modules[index]
	var gain: int = price(db, state, str(db.of(m)["material"]))
	p.base().modules.remove_at(index)
	p.hand.append(m.tech_id)
	tidy(db, state, state.current)
	p.water += gain
	p.operation_done = true
	return _log(state, {"t": "vende_produto", "quem": p.name, "nome": db.tech_name(m.tech_id), "valor": gain})


# ------------------------------------------------------------------ lançamento
static func check_boost(db: ContentDB, state: GameState, ids: Array) -> Verdict:
	var v: Verdict = GameRules.check_income(state)
	var p: PlayerState = state.players[state.current]
	var left: Array = p.hand.duplicate()
	for id: String in ids:
		if not left.has(id):
			return v.add("nao_esta_na_mao")
		left.erase(id)
	var cost: int = boost_cost(db, ids)
	if p.water < cost:
		v.add("agua_insuficiente", {"custo": cost, "tem": p.water})
	return v


static func boost_cost(db: ContentDB, ids: Array) -> int:
	var cost := 0
	for id: String in ids:
		cost += int(db.tech(id).get("mass", 0))
	return cost


## Um lançamento leva quantas peças a água pagar.
static func boost(db: ContentDB, state: GameState, ids: Array) -> Array[Dictionary]:
	var p: PlayerState = state.players[state.current]
	var cost: int = boost_cost(db, ids)
	for id: String in ids:
		p.hand.erase(id)
		p.base().modules.append(ModuleState.new(id))
	p.water -= cost
	p.operation_done = true
	tidy(db, state, state.current)
	var out: Array[Dictionary] = _log(state, {"t": "lanca_varias", "quem": p.name, "nomes": ids.map(func(id: String) -> String: return db.tech_name(id)), "custo": cost})
	for i in state.players.size():
		if i != state.current and perk(db, state, i) == "taxa":
			state.players[i].water += 1
			out.append_array(_log(state, {"t": "taxa", "quem": state.players[i].name}))
	return out


# ------------------------------------------------------------------ prospecção
## Sítios que uma busca deste lugar alcança com esta peça.
static func search_sites(db: ContentDB, node: String, tool: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var way: String = str(tool.get("search", ""))
	if way == "laser":   # alcança os vizinhos sem atmosfera, sem pousar
		var open: Array[String] = [node]
		var seen: Dictionary = {node: true}
		while not open.is_empty():
			var cur: String = open.pop_front()
			if db.map.is_site(cur) and not bool(db.map.nodes[cur]["site"].get("atmosphere", false)):
				out.append(cur)
			if cur != node and not str(db.map.nodes[cur]["kind"]) in ["queima", "pouso"]:
				continue
			for ex: Dictionary in db.map.exits[cur]:
				if not seen.has(ex["to"]) and str(db.map.nodes[ex["to"]]["kind"]) in ["queima", "pouso", "sitio"]:
					seen[ex["to"]] = true
					open.append(ex["to"])
	elif db.map.is_site(node):
		out.append(node)
		if way == "estrada":   # o rover segue por terra até os outros sítios do mesmo mundo
			for id in db.map.site_ids():
				if id != node and str(db.map.nodes[id]["body"]) == str(db.map.nodes[node]["body"]):
					out.append(id)
	return out


static func can_dig(db: ContentDB, tool: Dictionary, site: String) -> bool:
	return tool.has("isru") and int(tool["isru"]) <= int(db.map.nodes[site]["site"]["water"])


## Chance, em sextos, de achar recursos. O robô saltador rende mais em mundos minúsculos.
static func odds(db: ContentDB, tool: Dictionary, site: String) -> int:
	var size: int = int(db.map.nodes[site]["site"]["size"])
	if str(tool.get("search", "")) == "salto" and size <= 2:
		size += 2
	return clampi(size, 0, 6)


static func open_site(state: GameState, site: String) -> bool:
	return not state.sites.has(site)


## Melhor busca possível daqui: {"tool": ModuleState, "sites": [...]}.
static func best_search(db: ContentDB, state: GameState, who: int, node: String) -> Dictionary:
	var parts: Array[ModuleState] = parts_at(state, who, node)
	var best := {}
	var best_sum := 0.0
	for m in parts:
		var t: Dictionary = db.of(m)
		if not t.has("isru") or not works(db, parts, m, node):
			continue
		var list: Array = search_sites(db, node, t).filter(func(s: String) -> bool: return open_site(state, s) and can_dig(db, t, s))
		var sum := 0.0
		for s: String in list:
			sum += odds(db, t, s) / 6.0
		if sum > best_sum:
			best_sum = sum
			best = {"tool": m, "sites": list}
	return best


static func claims(state: GameState, who: int) -> int:
	return state.sites.values().filter(func(s: Dictionary) -> bool: return int(s["owner"]) == who).size()


static func check_prospect(db: ContentDB, state: GameState, node: String) -> Verdict:
	var v: Verdict = GameRules.check_income(state)
	var who: int = state.current
	if best_search(db, state, who, node).is_empty():
		if db.map.is_site(node) and not open_site(state, node):
			v.add("sitio_esgotado" if int(state.sites[node]["owner"]) < 0 else "sitio_tem_dono")
		else:
			v.add("sem_prospeccao")
	if claims(state, who) >= num(db, "claim_limit"):
		v.add("limite_territorios", {"max": num(db, "claim_limit")})
	return v


static func prospect(db: ContentDB, state: GameState, node: String, rng: SeededRng) -> Array[Dictionary]:
	var who: int = state.current
	var p: PlayerState = state.players[who]
	p.operation_done = true
	var out: Array[Dictionary] = glitch_roll(db, state, who, node, rng)
	var found: Dictionary = best_search(db, state, who, node)
	if found.is_empty():
		return out
	var t: Dictionary = db.of(found["tool"])
	for site: String in found["sites"]:
		if claims(state, who) >= num(db, "claim_limit"):
			break
		var need: int = odds(db, t, site)
		var roll: int = rng.d6() if need < 6 else 0
		var ok: bool = need >= 6 or roll <= need
		if not ok and str(t.get("search", "")) == "estrada":   # anda mais um pouco e tenta de novo
			roll = rng.d6()
			ok = roll <= need
		state.sites[site] = {"owner": who if ok else -1, "factory": false, "colony": false}
		out.append_array(_log(state, {"t": "prospecta", "quem": p.name, "em": db.map.nodes[site]["name"], "dado": roll, "precisa": need, "achou": ok}))
	return out


# ------------------------------------------------------------------ fábrica
static func check_factory(db: ContentDB, state: GameState, node: String) -> Verdict:
	var v: Verdict = GameRules.check_income(state)
	var who: int = state.current
	var site: Dictionary = state.sites.get(node, {})
	if site.is_empty() or int(site["owner"]) != who:
		return v.add("sem_territorio")
	if bool(site["factory"]):
		return v.add("ja_tem_fabrica")
	var parts: Array[ModuleState] = parts_at(state, who, node)
	if working(db, parts, "robo", node) == null:
		v.add("falta_robo")
	if working(db, parts, "refinaria", node) == null:
		v.add("falta_refinaria")
	return v


## Robô e refinaria viram fábrica; as patentes deles voltam para a mão.
static func build_factory(db: ContentDB, state: GameState, node: String, rng: SeededRng) -> Array[Dictionary]:
	var who: int = state.current
	var p: PlayerState = state.players[who]
	p.operation_done = true
	var out: Array[Dictionary] = glitch_roll(db, state, who, node, rng)
	var parts: Array[ModuleState] = parts_at(state, who, node)
	var robot: ModuleState = working(db, parts, "robo", node)
	var refinery: ModuleState = working(db, parts, "refinaria", node)
	if robot == null or refinery == null:
		return out
	for m: ModuleState in [robot, refinery]:
		for s in p.stacks:
			if s.modules.has(m):
				_remove(db, state, s, m)
	state.sites[node]["factory"] = true
	var mat: String = str(db.map.nodes[node]["site"]["class"])
	out.append_array(_log(state, {"t": "fabrica", "quem": p.name, "em": db.map.nodes[node]["name"], "material": mat, "preco": price(db, state, mat)}))
	tidy(db, state, who)
	return out


## Tira uma peça de uma pilha: a patente volta para a mão e a água a bordo fica.
static func _remove(db: ContentDB, state: GameState, s: StackState, m: ModuleState) -> void:
	var water: float = Flight.fuel_mass(db, s)
	s.modules.erase(m)
	state.players[s.owner].hand.append(m.tech_id)
	Flight.rebalance(db, s, 0.0 if s.kind != "nave" else water)


## Arruma as pilhas: posto vazio some, nave vazia volta a esperar na Terra e
## tripulação perdida é substituída por outra equipe na órbita da Terra.
static func tidy(db: ContentDB, state: GameState, who: int) -> void:
	var p: PlayerState = state.players[who]
	for i in range(p.stacks.size() - 1, -1, -1):
		var s: StackState = p.stacks[i]
		if s.kind == "posto" and s.modules.is_empty() and s.cargo_tanks <= 0:
			p.stacks.remove_at(i)
	var ship: StackState = p.ship()
	if ship.modules.is_empty():
		ship.node = db.map.home
		ship.cargo_tanks = 0
		ship.glitch = false
		Flight.rebalance(db, ship, 0.0)
	while p.hand.has("capsula_criogenica"):
		p.hand.erase("capsula_criogenica")
		p.base().modules.append(ModuleState.new("capsula_criogenica"))
		if p.glory_aboard != "":   # a glória de quem não voltou fica valendo 1
			p.glories[p.glory_aboard] = 1
			p.glory_aboard = ""
	for s in p.stacks:
		if s.kind != "nave":
			Flight.rebalance(db, s, 0.0)


## Pilha do jogador num lugar que pode receber peças ou tanques: a nave ou um posto.
static func stack_at(state: GameState, who: int, node: String) -> StackState:
	for s in state.players[who].stacks:
		if s.kind == "posto" and s.node == node:
			return s
	return null


static func _post(db: ContentDB, state: GameState, who: int, node: String) -> StackState:
	var s: StackState = stack_at(state, who, node)
	if s == null:
		s = StackState.new()
		s.owner = who
		s.kind = "posto"
		s.node = node
		Flight.rebalance(db, s, 0.0)
		state.players[who].stacks.append(s)
	return s


static func can_post(db: ContentDB, state: GameState, who: int, node: String) -> bool:
	return stack_at(state, who, node) != null or state.players[who].posts().size() < num(db, "post_limit")


# ------------------------------------------------------------------ produção e entrega
## Pode trabalhar na fábrica deste sítio: é minha, tenho licença paga ou posso tomar à força.
static func can_use(db: ContentDB, state: GameState, who: int, node: String) -> bool:
	var site: Dictionary = state.sites.get(node, {})
	if not bool(site.get("factory", false)):
		return false
	var owner: int = int(site["owner"])
	if owner == who or int(state.players[who].passes.get(str(owner), 0)) >= state.year:
		return true
	return outlaw(db, state, who) and crew_at(state, who, node) and not crew_at(state, owner, node)


static func outlaw(db: ContentDB, state: GameState, who: int) -> bool:
	return state.anarchy or perk(db, state, who) == "corsario"


static func check_produce(db: ContentDB, state: GameState, node: String, id: String) -> Verdict:
	var v: Verdict = GameRules.check_income(state)
	var who: int = state.current
	if not can_use(db, state, who, node):
		return v.add("sem_fabrica")
	if not state.players[who].hand.has(id):
		return v.add("nao_esta_na_mao")
	var mat: String = str(db.map.nodes[node]["site"]["class"])
	if str(db.tech(id).get("material", "")) != mat:
		v.add("material_errado", {"material": material_name(str(db.tech(id).get("material", ""))), "sitio": material_name(mat)})
	if not can_post(db, state, who, node):
		v.add("limite_postos", {"max": num(db, "post_limit")})
	return v


static func material_name(id: String) -> String:
	return id


static func produce(db: ContentDB, state: GameState, node: String, id: String) -> Array[Dictionary]:
	var who: int = state.current
	var p: PlayerState = state.players[who]
	p.operation_done = true
	p.hand.erase(id)
	var s: StackState = _post(db, state, who, node)
	s.modules.append(ModuleState.new(id, "espaco"))
	Flight.rebalance(db, s, 0.0)
	_trespass(db, state, who, node)
	return _log(state, {"t": "produz", "quem": p.name, "nome": db.tech_name(id), "em": db.map.nodes[node]["name"]})


## Usar a fábrica de um rival sem licença deixa mágoa.
static func _trespass(db: ContentDB, state: GameState, who: int, node: String) -> void:
	var owner: int = int(state.sites[node]["owner"])
	if owner != who and int(state.players[who].passes.get(str(owner), 0)) < state.year:
		offend(state, owner, who, 2)


static func offend(state: GameState, victim: int, by: int, much: int) -> void:
	var g: Dictionary = state.players[victim].grudge
	g[str(by)] = int(g.get(str(by), 0)) + much


static func check_refuel(db: ContentDB, state: GameState, node: String) -> Verdict:
	var v: Verdict = GameRules.check_income(state)
	if not can_use(db, state, state.current, node):
		v.add("sem_fabrica")
	elif state.players[state.current].ship().node != node and not can_post(db, state, state.current, node):
		v.add("limite_postos", {"max": num(db, "post_limit")})
	return v


## A fábrica faz 7 tanques: enche a nave que estiver ali e guarda o resto num posto.
static func refuel(db: ContentDB, state: GameState, node: String) -> Array[Dictionary]:
	var who: int = state.current
	var p: PlayerState = state.players[who]
	p.operation_done = true
	var made: int = num(db, "factory_tanks")
	var ship: StackState = p.ship()
	var aboard := 0
	if ship.node == node and not ship.modules.is_empty():
		aboard = clampi(int(floor(float(db.strip.max_wet) - Flight.wet_mass(db, ship) + 0.0001)), 0, made)
		ship.wet_pos = db.strip.pos_of_mass(Flight.wet_mass(db, ship) + float(aboard))
	if made > aboard and can_post(db, state, who, node):
		var s: StackState = _post(db, state, who, node)
		s.cargo_tanks += made - aboard
		Flight.rebalance(db, s, 0.0)
	_trespass(db, state, who, node)
	return _log(state, {"t": "reabastece", "quem": p.name, "em": db.map.nodes[node]["name"], "tanques": made})


## Frete até a órbita da Terra, em tanques tirados do próprio sítio.
static func freight(db: ContentDB, node: String) -> int:
	var far: int = int(db.pack["industry"]["zones"][zone_of(db, node)][1])
	return far * num(db, "freight") + (1 if int(db.map.nodes[node]["site"]["size"]) > 7 else 0)


static func check_deliver(db: ContentDB, state: GameState, node: String, index: int) -> Verdict:
	var v: Verdict = GameRules.check_income(state)
	var who: int = state.current
	var s: StackState = stack_at(state, who, node)
	if not can_use(db, state, who, node):
		return v.add("sem_fabrica")
	if s == null or index < 0 or index >= s.modules.size() or s.modules[index].built != "espaco":
		return v.add("nao_e_produto")
	if s.cargo_tanks < freight(db, node):
		v.add("falta_frete", {"custo": freight(db, node), "tem": s.cargo_tanks})
	return v


static func deliver(db: ContentDB, state: GameState, node: String, index: int, rng: SeededRng) -> Array[Dictionary]:
	var who: int = state.current
	var p: PlayerState = state.players[who]
	p.operation_done = true
	var s: StackState = stack_at(state, who, node)
	var m: ModuleState = s.modules[index]
	var out: Array[Dictionary] = glitch_roll(db, state, who, node, rng)
	if not s.modules.has(m):
		return out
	s.modules.erase(m)
	s.cargo_tanks -= freight(db, node)
	Flight.rebalance(db, s, 0.0)
	p.base().modules.append(m)
	tidy(db, state, who)
	out.append_array(_log(state, {"t": "despacha", "quem": p.name, "nome": db.tech_name(m.tech_id), "em": db.map.nodes[node]["name"], "custo": freight(db, node)}))
	return out


# ------------------------------------------------------------------ ações livres
## Deixa uma peça num posto deste lugar.
static func check_drop(db: ContentDB, state: GameState, ship: StackState, index: int) -> Verdict:
	var v := Verdict.new()
	if index < 0 or index >= ship.modules.size():
		return v.add("modulo_invalido")
	if ship.node == db.map.home:
		return v.add("use_a_base")
	if not can_post(db, state, ship.owner, ship.node):
		v.add("limite_postos", {"max": num(db, "post_limit")})
	return v


static func drop(db: ContentDB, state: GameState, ship: StackState, index: int, rng: SeededRng) -> Array[Dictionary]:
	var m: ModuleState = ship.modules[index]
	var out: Array[Dictionary] = glitch_roll(db, state, ship.owner, ship.node, rng)
	if not ship.modules.has(m):
		return out
	var s: StackState = _post(db, state, ship.owner, ship.node)
	GameRules.transfer(db, state, ship, s, ship.modules.find(m))
	out.append_array(_log(state, {"t": "posto", "nome": db.tech_name(m.tech_id), "em": db.map.nodes[s.node]["name"]}))
	tidy(db, state, ship.owner)
	return out


## Passa tanques entre a nave e o posto: n > 0 enche a nave, n < 0 enche o posto.
static func check_tanks(db: ContentDB, state: GameState, ship: StackState, n: int) -> Verdict:
	var v := Verdict.new()
	var s: StackState = stack_at(state, ship.owner, ship.node)
	if ship.modules.is_empty() or (n > 0 and (s == null or s.cargo_tanks < n)):
		return v.add("sem_tanques")
	if n > 0 and Flight.wet_mass(db, ship) + float(n) > float(db.strip.max_wet) + 0.0001:
		v.add("massa_umida_maxima", {"max": db.strip.max_wet})
	if n < 0 and Flight.fuel_mass(db, ship) + 0.0001 < float(-n):
		v.add("sem_combustivel")
	if n < 0 and not can_post(db, state, ship.owner, ship.node):
		v.add("limite_postos", {"max": num(db, "post_limit")})
	return v


static func move_tanks(db: ContentDB, state: GameState, ship: StackState, n: int) -> Array[Dictionary]:
	var s: StackState = _post(db, state, ship.owner, ship.node)
	s.cargo_tanks -= n
	Flight.rebalance(db, s, 0.0)
	ship.wet_pos = maxi(db.strip.dry_pos(Flight.dry_mass(db, ship)), db.strip.pos_of_mass(Flight.wet_mass(db, ship) + float(n)))
	tidy(db, state, ship.owner)
	return _log(state, {"t": "tanques", "tanques": absi(n), "destino": "a nave" if n > 0 else "o posto"})


## Desmonta a nave ou o posto: as patentes voltam para a mão e a água se perde.
## Gente a bordo não pode ser abandonada.
static func check_recall(stack: StackState) -> Verdict:
	var v := Verdict.new()
	if stack.modules.is_empty() and stack.cargo_tanks <= 0:
		v.add("nave_vazia")
	elif has_crew(stack):
		v.add("gente_a_bordo")
	return v


static func recall(db: ContentDB, state: GameState, stack: StackState) -> Array[Dictionary]:
	var where: String = str(db.map.nodes[stack.node]["name"])
	for m in stack.modules:
		state.players[stack.owner].hand.append(m.tech_id)
	stack.modules.clear()
	stack.cargo_tanks = 0
	tidy(db, state, stack.owner)
	return _log(state, {"t": "desmonta", "quem": state.players[stack.owner].name, "em": where})


static func discard(db: ContentDB, state: GameState, who: int, id: String) -> Array[Dictionary]:
	state.players[who].hand.erase(id)
	to_deck(db, state, id)
	state.cuts.erase(who)
	return _log(state, {"t": "descarta", "quem": state.players[who].name, "nome": db.tech_name(id)})


static func check_colony(db: ContentDB, state: GameState, node: String) -> Verdict:
	var v := Verdict.new()
	var who: int = state.current
	var site: Dictionary = state.sites.get(node, {})
	if site.is_empty() or int(site["owner"]) != who or not bool(site["factory"]):
		return v.add("sem_fabrica")
	if bool(site["colony"]):
		return v.add("ja_tem_colonia")
	if not has_crew(state.players[who].ship()) or state.players[who].ship().node != node:
		v.add("sem_gente")
	return v


## A tripulação fica morando na fábrica. Outra equipe assume na órbita da Terra.
static func colony(db: ContentDB, state: GameState, node: String) -> Array[Dictionary]:
	var who: int = state.current
	var ship: StackState = state.players[who].ship()
	for m in ship.modules:
		if m.tech_id == "capsula_criogenica":
			_remove(db, state, ship, m)
			break
	state.sites[node]["colony"] = true
	tidy(db, state, who)
	return _log(state, {"t": "colonia", "quem": state.players[who].name, "em": db.map.nodes[node]["name"]})


static func check_jump(db: ContentDB, state: GameState, node: String) -> Verdict:
	var v := Verdict.new()
	var who: int = state.current
	var site: Dictionary = state.sites.get(node, {})
	if site.is_empty() or int(site["owner"]) < 0 or int(site["owner"]) == who:
		return v.add("nada_a_tomar")
	if not outlaw(db, state, who):
		v.add("so_na_anarquia")
	if bool(site["factory"]):
		v.add("fabrica_protege")
	if not crew_at(state, who, node):
		v.add("sem_gente")
	if crew_at(state, int(site["owner"]), node):
		v.add("dono_defende")
	if claims(state, who) >= num(db, "claim_limit"):
		v.add("limite_territorios", {"max": num(db, "claim_limit")})
	return v


static func jump(db: ContentDB, state: GameState, node: String) -> Array[Dictionary]:
	var who: int = state.current
	var owner: int = int(state.sites[node]["owner"])
	state.sites[node]["owner"] = who
	offend(state, owner, who, 4)
	return _log(state, {"t": "toma", "quem": state.players[who].name, "de": state.players[owner].name, "em": db.map.nodes[node]["name"]})


static func check_repair(state: GameState, stack: StackState) -> Verdict:
	var v := Verdict.new()
	if not stack.glitch:
		v.add("sem_defeito")
	elif not crew_at(state, stack.owner, stack.node):
		v.add("sem_gente")
	return v


static func repair(db: ContentDB, state: GameState, stack: StackState) -> Array[Dictionary]:
	stack.glitch = false
	return _log(state, {"t": "conserta", "quem": state.players[stack.owner].name, "em": db.map.nodes[stack.node]["name"]})


## Defeito escondido: numa manobra delicada, o dado quebra as peças com aquela resistência.
static func glitch_roll(db: ContentDB, state: GameState, who: int, node: String, rng: SeededRng) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in state.players[who].stacks.duplicate():
		if s.node != node or not s.glitch:
			continue
		s.glitch = false
		var roll: int = rng.d6()
		var names: Array = []
		for m in s.modules.duplicate():
			if int(db.of(m).get("rad", 0)) == roll:
				names.append(db.tech_name(m.tech_id))
				_remove(db, state, s, m)
		out.append_array(_log(state, {"t": "defeito", "quem": state.players[who].name, "dado": roll, "perdidos": names}))
	tidy(db, state, who)
	return out


# ------------------------------------------------------------------ trocas
## oferta: {"from", "to", "give": {"water", "cards", "pass"}, "take": {...}}; "pass" é o
## número de anos de licença para usar as fábricas de quem dá.
static func check_trade(state: GameState, offer: Dictionary) -> Verdict:
	var v := Verdict.new()
	var empty := true
	for side: Array in [["from", "give"], ["to", "take"]]:
		var p: PlayerState = state.players[int(offer[side[0]])]
		var g: Dictionary = offer[side[1]]
		if int(g.get("water", 0)) > p.water:
			v.add("troca_sem_agua", {"quem": p.name})
		var left: Array = p.hand.duplicate()
		for id: String in g.get("cards", []):
			if not left.has(id):
				v.add("troca_sem_carta", {"quem": p.name})
			left.erase(id)
		if int(g.get("pass", 0)) > 0 and not state.sites.values().any(func(s: Dictionary) -> bool: return bool(s["factory"]) and int(s["owner"]) == state.players.find(p)):
			v.add("troca_sem_fabrica", {"quem": p.name})
		empty = empty and int(g.get("water", 0)) == 0 and (g.get("cards", []) as Array).is_empty() and int(g.get("pass", 0)) == 0
	if empty:
		v.add("troca_vazia")
	return v


static func trade(db: ContentDB, state: GameState, offer: Dictionary) -> Array[Dictionary]:
	var ends: Array[int] = [int(offer["from"]), int(offer["to"])]
	for k in 2:
		var p: PlayerState = state.players[ends[k]]
		var q: PlayerState = state.players[ends[1 - k]]
		var g: Dictionary = offer[["give", "take"][k]]
		p.water -= int(g.get("water", 0))
		q.water += int(g.get("water", 0))
		for id: String in g.get("cards", []):
			p.hand.erase(id)
			q.hand.append(id)
		if int(g.get("pass", 0)) > 0:
			q.passes[str(ends[k])] = state.year + int(g["pass"]) - 1
	return _log(state, {"t": "troca", "quem": state.players[ends[0]].name, "com": state.players[ends[1]].name,
		"da": trade_text(db, offer["give"]), "recebe": trade_text(db, offer["take"])})


static func trade_text(db: ContentDB, side: Dictionary) -> String:
	var parts: PackedStringArray = []
	if int(side.get("water", 0)) > 0:
		parts.append("%d de água" % int(side["water"]))
	for id: String in side.get("cards", []):
		parts.append(db.tech_name(id))
	if int(side.get("pass", 0)) > 0:
		parts.append("uso das fábricas por %s" % Texts.plural(side["pass"], "ano", "anos"))
	return "nada" if parts.is_empty() else ", ".join(parts)


# ------------------------------------------------------------------ depois de cada voo
## Glória no primeiro pouso com gente; a volta à órbita da Terra dobra o valor.
static func after_flight(db: ContentDB, state: GameState, who: int, events: Array[Dictionary], rng: SeededRng) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not on(state):
		return out
	var p: PlayerState = state.players[who]
	var ship: StackState = p.ship()
	if events.any(func(e: Dictionary) -> bool: return str(e["t"]) == "sobrevoo") and ship.glitch:
		out.append_array(glitch_roll(db, state, who, ship.node, rng))
	tidy(db, state, who)
	if ship.modules.is_empty() or not has_crew(ship):
		return out
	if db.map.is_site(ship.node):
		var zone: String = zone_of(db, ship.node)
		if not state.visited.has(ship.node):
			state.visited.append(ship.node)
			if not state.glories.has(zone) and p.glory_aboard == "":
				state.glories[zone] = who
				p.glory_aboard = zone
				p.glories[zone] = 1
				out.append_array(_log(state, {"t": "gloria", "quem": p.name, "zona": zone_name(db, zone)}))
	elif ship.node == db.map.home and p.glory_aboard != "":
		p.glories[p.glory_aboard] = 2
		out.append_array(_log(state, {"t": "desfile", "quem": p.name, "zona": zone_name(db, p.glory_aboard)}))
		p.glory_aboard = ""
	return out


# ------------------------------------------------------------------ passagem do ano
static func end_turn(db: ContentDB, state: GameState, rng: SeededRng) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state.current < state.players.size() - 1:
		state.current += 1
		return _log(state, {"t": "vez", "quem": state.players[state.current].name})
	if state.year >= state.limit:
		state.over = true
		state.current = 0
		return _log(state, {"t": "fim_industria"})
	var old: String = season(state)
	if (db.pack["industry"]["event_years"] as Array).any(func(y: Variant) -> bool: return int(y) == (state.year - 1) % 12 + 1):
		out.append_array(_event(db, state, rng))
	state.current = 0
	state.year += 1
	for p in state.players:
		p.operation_done = false
		for s in p.stacks:
			s.moved = false
		for k: String in p.grudge.keys():   # a mágoa passa devagar
			if state.year % 4 == 0:
				p.grudge[k] = maxi(0, int(p.grudge[k]) - 1)
	if season(state) != old:
		state.anarchy = false
		out.append_array(_log(state, {"t": "estacao", "cor": season(state)}))
	out.append_array(_log(state, {"t": "ano", "ano": state.year}))
	return out


static func _event(db: ContentDB, state: GameState, rng: SeededRng) -> Array[Dictionary]:
	var roll: int = rng.d6()
	if roll <= 2:
		for kind: String in state.decks:
			var deck: Array = state.decks[kind]
			if deck.size() > 1:
				deck.append(deck.pop_front())
		return _log(state, {"t": "evento", "qual": "inspiracao"})
	if roll == 3:
		var hit: Array = []
		for p in state.players:
			var worst: StackState = null
			for s in p.stacks:
				if s.kind != "base" and not s.modules.is_empty() and not s.glitch and not has_crew(s) and (worst == null or s.modules.size() > worst.modules.size()):
					worst = s
			if worst != null:
				worst.glitch = true
				hit.append(p.name)
		return _log(state, {"t": "evento", "qual": "defeito", "quem": hit})
	if roll == 4:
		var lost: Array = []
		for p in state.players:
			var big: ModuleState = null
			for s in [p.base(), p.ship()]:
				if s.node != db.map.home:
					continue
				for m: ModuleState in s.modules:
					if m.tech_id != "capsula_criogenica" and m.built == "terra" and (big == null or int(db.of(m)["mass"]) > int(db.of(big)["mass"])):
						big = m
			if big != null:
				for s in [p.base(), p.ship()]:
					if s.modules.has(big):
						_remove(db, state, s, big)
				lost.append("%s (%s)" % [db.tech_name(big.tech_id), p.name])
		return _log(state, {"t": "evento", "qual": "explosao", "perdidos": lost})
	match season(state):
		"azul":
			state.anarchy = true
			return _log(state, {"t": "evento", "qual": "anarquia"})
		"amarela":
			for i in state.players.size():
				if not state.players[i].hand.is_empty() and not state.cuts.has(i):
					state.cuts.append(i)
			return _log(state, {"t": "evento", "qual": "cortes"})
	var sun: int = rng.d6()
	var burned: Array = []
	for who in state.players.size():
		var p: PlayerState = state.players[who]
		for s in p.stacks.duplicate():
			if s.kind == "base" or s.node == db.map.home or db.map.is_site(s.node) or bool(db.map.nodes[s.node]["radiation"]):
				continue
			var level: int = sun + int(db.pack["industry"]["zones"][zone_of(db, s.node)][2])
			for m in s.modules.duplicate():
				if int(db.of(m).get("rad", 0)) < level:
					burned.append("%s (%s)" % [db.tech_name(m.tech_id), p.name])
					_remove(db, state, s, m)
		tidy(db, state, who)
	return _log(state, {"t": "evento", "qual": "tempestade", "dado": sun, "perdidos": burned})


# ------------------------------------------------------------------ pontos
## Pontos de um jogador, por origem.
static func score(db: ContentDB, state: GameState, who: int) -> Dictionary:
	var out := {"territorios": 0, "fabricas": 0, "colonias": 0, "glorias": 0, "naves": 0, "total": 0}
	for id: String in state.sites:
		var s: Dictionary = state.sites[id]
		if int(s["owner"]) != who:
			continue
		out["territorios"] += 1
		if bool(s["factory"]):
			out["fabricas"] += 1 + price(db, state, str(db.map.nodes[id]["site"]["class"]))
		if bool(s["colony"]):
			out["colonias"] += 2 if (db.pack["industry"]["life"] as Array).has(id) else 1
	var p: PlayerState = state.players[who]
	for z: String in p.glories:
		out["glorias"] += int(p.glories[z])
	for s in p.stacks:
		if s.kind != "base" and not s.modules.is_empty() and s.node != db.map.home:
			out["naves"] += 1
	out["total"] = out["territorios"] + out["fabricas"] + out["colonias"] + out["glorias"] + out["naves"]
	return out


static func ranking(db: ContentDB, state: GameState) -> Array[int]:
	var order: Array[int] = []
	var key: Array = []
	for i in state.players.size():
		order.append(i)
		key.append(int(score(db, state, i)["total"]) * 1000 + state.players[i].water)
	order.sort_custom(func(a: int, b: int) -> bool: return key[a] > key[b] if key[a] != key[b] else a < b)
	return order


static func winners(db: ContentDB, state: GameState) -> Array[int]:
	var order: Array[int] = ranking(db, state)
	var best: Array = [score(db, state, order[0])["total"], state.players[order[0]].water]
	return order.filter(func(i: int) -> bool: return [score(db, state, i)["total"], state.players[i].water] == best)
