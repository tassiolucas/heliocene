extends SceneTree
## Regras do jogo completo, uma a uma, com dados marcados.
## Uso: godot --headless --path . -s tests/regras_industria.gd

var _n := 0
var _bad := 0
var db: ContentDB


class Dice extends SeededRng:
	var queue: Array[int] = []

	func d6() -> int:
		return 6 if queue.is_empty() else queue.pop_front()


func check(ok: bool, what: String) -> void:
	_n += 1
	if not ok:
		_bad += 1
		print("  FALHOU ", what)


func eq(got: Variant, want: Variant, what: String) -> void:
	check(got == want, "%s: esperado %s, veio %s" % [what, want, got])


func fresh(n: int = 3, factions: Array = ["aurora", "zenite", "halo"]) -> GameState:
	var list: Array = []
	for i in n:
		list.append({"name": "J%d" % i, "kind": "humano", "faction": factions[i % factions.size()]})
	return Industry.new_match(db, {"limit": 36, "water": 20, "players": list}, 7)


func put(st: GameState, who: int, techs: Array, node: String, tanks: float = 0.0) -> StackState:
	var s: StackState = st.players[who].ship()
	s.modules.clear()
	for t: String in techs:
		s.modules.append(ModuleState.new(t))
	s.node = node
	Flight.rebalance(db, s, tanks)
	return s


func dice(list: Array) -> Dice:
	var d := Dice.new()
	d.queue.assign(list)
	return d


func _init() -> void:
	db = ContentDB.load_pack("res://content/packs/original")
	_content()
	_auction()
	_market()
	_prospect()
	_factory()
	_people()
	_dispute()
	_supports()
	_sun()
	_trade()
	_bots()
	print("%d verificações do jogo completo, %d falhas" % [_n, _bad])
	quit(1 if _bad > 0 else 0)


func _content() -> void:
	for kind: String in Industry.KINDS:
		var mats := {}
		for id: String in db.techs:
			if str(db.tech(id)["kind"]) == kind:
				mats[db.tech(id)["material"]] = true
				check(db.tech(id).has("space"), "%s tem versão do espaço" % id)
		eq(mats.size(), 4, "%s cobre os quatro materiais" % kind)
	var classes := {}
	for id in db.map.site_ids():
		classes[db.map.nodes[id]["site"]["class"]] = true
		check(Industry.zone_of(db, id) in db.pack["industry"]["zones"], "zona de %s" % id)
	for m: String in Industry.MATERIALS:
		check(classes.has(m), "há sítio de %s" % m)
	eq(Industry.zone_of(db, "fobos"), "marte", "zona de Fobos")
	eq(Industry.zone_of(db, "lua_shackleton"), "terra", "zona da Lua")
	eq(Industry.zone_of(db, "ceres"), "cinturao", "zona de Ceres")
	eq(Industry.zone_of(db, "bennu"), "terra", "zona de Bennu")


func _auction() -> void:
	var st: GameState = fresh()
	var card: String = Industry.top(st, "robo")
	Industry.start_auction(db, st, "robo")
	eq(Industry.bidder(st), 1, "o segundo jogador fala primeiro")
	check(not Industry.check_bid(db, st, 1, 0).ok, "rival não empata com zero")
	Industry.bid(db, st, 1, 2)
	eq(Industry.bidder(st), 2, "depois o terceiro")
	Industry.pass_bid(db, st, 2)
	eq(Industry.min_bid(db, st, 0), 2, "quem abriu vence o empate")
	Industry.pass_bid(db, st, 0)
	check(st.auction.is_empty(), "o leilão fecha")
	check(st.players[1].hand.has(card), "a carta foi para quem venceu")
	eq(st.players[1].water, 18, "vencedor paga")
	eq(st.players[0].water, 22, "quem abriu recebe")
	check(st.players[0].operation_done, "leilão é a operação do ano")
	st = fresh()
	(st.decks["propulsor"] as Array).erase("motor_ionico")
	(st.decks["propulsor"] as Array).push_front("motor_ionico")
	Industry.start_auction(db, st, "propulsor")
	Industry.pass_bid(db, st, 1)
	Industry.pass_bid(db, st, 2)
	eq(st.players[0].hand.size(), 2, "motor elétrico traz um gerador de brinde")
	eq(st.players[0].water, 20, "sem rival, sai por zero")
	st = fresh()
	for i in 4:
		st.players[1].hand.append("vela_fotonica")
	Industry.start_auction(db, st, "robo")
	eq(Industry.bidder(st), 2, "mão cheia não dá lance")
	st = fresh(3, ["aurora", "meridiano", "halo"])
	Industry.start_auction(db, st, "robo")
	eq(Industry.min_bid(db, st, 1), 0, "Liga Meridiano vence o empate")


func _market() -> void:
	var st: GameState = fresh()
	st.players[0].hand.append("vela_fotonica")
	var deep: int = (st.decks["propulsor"] as Array).size()
	Industry.sell(db, st, "vela_fotonica")
	eq(st.players[0].water, 23, "patente vale 3")
	eq((st.decks["propulsor"] as Array).size(), deep + 1, "e volta para o baralho")
	check(not Industry.check_sell(st, "vela_fotonica").ok, "uma operação por ano")
	eq(Industry.price(db, st, "metal"), 10, "sem fábrica vale 10")
	for k in 4:
		var id: String = ["mercurio_caloris", "nereu", "lutecia", "psique"][k]
		st.sites[id] = {"owner": 1, "factory": true, "colony": false}
		eq(Industry.price(db, st, "metal"), [8, 5, 4, 4][k], "preço com %d fábricas" % (k + 1))
	st = fresh(3, ["zenite", "aurora", "halo"])
	st.players[0].hand.append_array(["vela_fotonica", "robo_minerador"])
	Industry.boost(db, st, ["vela_fotonica", "robo_minerador"])
	eq(st.players[0].water, 17, "lançar custa a massa")
	eq(st.players[1].water, 21, "Consórcio Aurora recebe a taxa")
	eq(st.players[0].base().modules.size(), 2, "as duas peças chegam juntas")


func _prospect() -> void:
	var st: GameState = fresh()
	put(st, 0, ["capsula_criogenica"], "lua_tranquilidade")
	check(not Industry.check_prospect(db, st, "lua_tranquilidade").ok, "tripulação não prospecta em solo seco")
	put(st, 0, ["capsula_criogenica", "robo_minerador"], "lua_tranquilidade")
	Industry.prospect(db, st, "lua_tranquilidade", dice([]))
	eq(int(st.sites["lua_tranquilidade"]["owner"]), 0, "mundo grande é certo")
	st = fresh()
	put(st, 0, ["robo_minerador", "vela_fotonica"], "bennu")
	Industry.prospect(db, st, "bennu", dice([2]))
	eq(int(st.sites["bennu"]["owner"]), -1, "dado 2 em mundo de tamanho 1 esgota o sítio")
	st.players[0].operation_done = false
	check(Industry.check_prospect(db, st, "bennu").has("sitio_esgotado"), "sítio esgotado não se procura de novo")
	check(GameRules.yield_at(db, st.players[0].ship(), "bennu") > 0, "mas ainda dá água")
	st = fresh()
	put(st, 0, ["robo_saltador", "vela_fotonica"], "bennu")
	Industry.prospect(db, st, "bennu", dice([3]))
	eq(int(st.sites["bennu"]["owner"]), 0, "saltador rende mais em mundo minúsculo")
	st = fresh()
	put(st, 0, ["rover_escavador", "vela_fotonica"], "marte_boreal")
	Industry.prospect(db, st, "marte_boreal", dice([]))
	eq(Industry.claims(st, 0), 3, "rover leva os três sítios de Marte")
	st = fresh()
	put(st, 0, ["laser_prospeccao", "painel_fotovoltaico", "vela_fotonica"], "cinturao_med")
	var near: Array = Industry.best_search(db, st, 0, "cinturao_med").get("sites", [])
	check(near.has("ceres") and near.size() >= 2 and not near.has("lutecia"), "laser alcança vizinhos com água, sem pousar: %s" % [near])
	put(st, 0, ["laser_prospeccao", "vela_fotonica"], "cinturao_med")
	check(Industry.best_search(db, st, 0, "cinturao_med").is_empty(), "laser sem energia não funciona")


func _factory() -> void:
	var st: GameState = fresh()
	var s: StackState = put(st, 0, ["capsula_criogenica", "robo_minerador", "refinaria_isru"], "ceres", 3.0)
	check(Industry.check_factory(db, st, "ceres").has("sem_territorio"), "fábrica pede território")
	st.sites["ceres"] = {"owner": 0, "factory": false, "colony": false}
	Industry.build_factory(db, st, "ceres", dice([]))
	check(bool(st.sites["ceres"]["factory"]), "fábrica erguida")
	eq(st.players[0].hand.size(), 2, "robô e refinaria voltam como patentes")
	check(absf(Flight.fuel_mass(db, s) - 3.0) < 0.35, "a água a bordo fica")
	eq(int(Industry.score(db, st, 0)["total"]), 11, "território 1, fábrica 1 + 8, nave 1")
	st.players[0].operation_done = false
	st.players[0].hand.append("motor_nuclear_termico")
	check(Industry.check_produce(db, st, "ceres", "motor_nuclear_termico").has("material_errado"), "a peça é de outro material")
	Industry.produce(db, st, "ceres", "robo_minerador")
	var post: StackState = Industry.stack_at(st, 0, "ceres")
	eq(post.modules[0].built, "espaco", "sai a versão do espaço")
	eq(int(db.of(post.modules[0])["mass"]), 1, "mais leve que a da Terra")
	st.players[0].operation_done = false
	check(Industry.check_deliver(db, st, "ceres", 0).has("falta_frete"), "entrega pede frete")
	s.wet_pos = db.strip.pos_of_mass(30.0)
	Industry.refuel(db, st, "ceres")
	eq(post.cargo_tanks, 5, "a fábrica faz 7: 2 na nave cheia, 5 no posto")
	st.players[0].operation_done = false
	Industry.deliver(db, st, "ceres", 0, dice([]))
	eq(post.cargo_tanks, 1, "frete do cinturão: 4")
	eq(st.players[0].base().modules.size(), 1, "produto na órbita da Terra")
	st.players[0].operation_done = false
	Industry.sell_product(db, st, 0)
	eq(st.players[0].water, 28, "vendido por 8")
	check(st.players[0].hand.has("robo_minerador"), "a patente continua com o dono")
	st = fresh()
	put(st, 0, ["robo_minerador", "forno_solar", "vela_fotonica"], "ceres")
	st.sites["ceres"] = {"owner": 0, "factory": false, "colony": false}
	check(Industry.check_factory(db, st, "ceres").has("falta_refinaria"), "forno solar não serve no cinturão")
	put(st, 0, ["capsula_criogenica", "robo_minerador"], "ceres", 2.0)
	check(Industry.check_recall(st.players[0].ship()).has("gente_a_bordo"), "gente não se abandona")
	Industry.drop(db, st, st.players[0].ship(), 1, dice([]))
	eq(st.players[0].posts().size(), 1, "peça largada vira posto")
	Industry.move_tanks(db, st, st.players[0].ship(), -1)
	eq(st.players[0].posts()[0].cargo_tanks, 1, "tanque guardado no posto")
	check(Industry.check_recall(st.players[0].posts()[0]).ok, "posto sem gente desmonta")
	Industry.recall(db, st, st.players[0].posts()[0])
	eq(st.players[0].posts().size(), 0, "posto some")


func _people() -> void:
	var st: GameState = fresh()
	var s: StackState = put(st, 0, ["capsula_criogenica"], "marte_boreal", 2.0)
	Industry.after_flight(db, st, 0, [], dice([]))
	eq(int(st.players[0].glories["marte"]), 1, "primeira tripulação em Marte leva a glória")
	s.node = db.map.home
	Industry.after_flight(db, st, 0, [], dice([]))
	eq(int(st.players[0].glories["marte"]), 2, "voltou: vale 2")
	put(st, 1, ["capsula_criogenica"], "marte_arcadia")
	Industry.after_flight(db, st, 1, [], dice([]))
	check(not st.players[1].glories.has("marte"), "a glória é só do primeiro")
	st = fresh()
	s = put(st, 0, ["capsula_criogenica"], "ceres", 2.0)
	Industry.after_flight(db, st, 0, [], dice([]))
	st.sites["ceres"] = {"owner": 0, "factory": true, "colony": false}
	Industry.colony(db, st, "ceres")
	check(st.players[0].base().modules.any(func(m: ModuleState) -> bool: return m.tech_id == "capsula_criogenica"), "outra equipe assume na Terra")
	eq(int(st.players[0].glories["cinturao"]), 1, "a glória de quem ficou vale 1")
	eq(int(Industry.score(db, st, 0)["colonias"]), 2, "Ceres tem gelo: colônia vale 2")
	eq(s.node, db.map.home, "a nave vazia recomeça na Terra")


func _dispute() -> void:
	var st: GameState = fresh(3, ["aurora", "rasante", "halo"])
	st.sites["ceres"] = {"owner": 0, "factory": false, "colony": false}
	st.current = 1
	put(st, 1, ["robo_minerador", "vela_fotonica"], "ceres")
	check(Industry.check_jump(db, st, "ceres").has("sem_gente"), "robô não toma território")
	put(st, 1, ["capsula_criogenica"], "ceres")
	check(Industry.check_jump(db, st, "ceres").ok, "a Frota Rasante pode")
	put(st, 0, ["capsula_criogenica"], "ceres")
	check(Industry.check_jump(db, st, "ceres").has("dono_defende"), "gente do dono defende")
	put(st, 0, ["capsula_criogenica"], "terra_leo")
	Industry.jump(db, st, "ceres")
	eq(int(st.sites["ceres"]["owner"]), 1, "o território troca de mãos")
	check(int(st.players[0].grudge["1"]) > 0, "e a vítima guarda mágoa")
	st.current = 2
	put(st, 2, ["capsula_criogenica"], "ceres")
	put(st, 1, ["capsula_criogenica"], "terra_leo")
	check(Industry.check_jump(db, st, "ceres").has("so_na_anarquia"), "os outros não podem")
	st.anarchy = true
	check(Industry.check_jump(db, st, "ceres").ok, "na anarquia, podem")
	st.sites["ceres"]["factory"] = true
	check(Industry.check_jump(db, st, "ceres").has("fabrica_protege"), "fábrica protege o território")
	check(Industry.can_use(db, st, 2, "ceres"), "mas na anarquia dá para usar a fábrica sem gente")
	st.anarchy = false
	check(not Industry.can_use(db, st, 2, "ceres"), "sem licença não usa")
	st.players[2].passes["1"] = st.year
	check(Industry.can_use(db, st, 2, "ceres"), "com licença usa")


func _supports() -> void:
	var st: GameState = fresh()
	var s: StackState = put(st, 0, ["motor_nuclear_termico", "reator_sal_fundido"], "terra_leo")
	var plain: int = Flight.thrust_report(db, put(st, 0, ["motor_nuclear_termico", "gerador_nuclear"], "terra_leo"), 0, false)["net"]
	eq(int(Flight.thrust_report(db, put(st, 0, ["motor_nuclear_termico", "reator_sal_fundido"], "terra_leo"), 0, false)["net"]), plain, "reator sem radiador não reforça")
	s = put(st, 0, ["motor_nuclear_termico", "reator_sal_fundido", "radiador_gotas"], "terra_leo")
	eq(int(Flight.thrust_report(db, s, 0, false)["net"]), plain + 3, "com radiador, reforça 3")
	s = put(st, 2, ["motor_ionico", "gerador_nuclear"], "terra_leo")
	var halo: int = Flight.thrust_report(db, s, 0, false)["net"]
	s.push = 0
	eq(halo, int(Flight.thrust_report(db, s, 0, false)["net"]) + 1, "feixe da Rede Halo")
	eq(Industry.safety_cost(db, st, 1), 2, "Instituto Zênite paga 2")
	eq(Industry.safety_cost(db, st, 0), 4, "os outros pagam 4")


func _turn_year(st: GameState, d: Dice) -> void:
	for i in st.players.size():
		Industry.end_turn(db, st, d)


func _sun() -> void:
	var st: GameState = fresh()
	eq(Industry.season(st), "azul", "começa na estação azul")
	st.year = 3
	_turn_year(st, dice([5]))
	check(st.anarchy, "5 na estação azul é anarquia")
	_turn_year(st, dice([]))
	check(not st.anarchy and Industry.season(st) == "amarela", "a anarquia acaba com a estação")
	st.players[0].hand.append("vela_fotonica")
	st.year = 6
	_turn_year(st, dice([6]))
	eq(st.cuts, [0] as Array[int], "só quem tem patente descarta")
	Industry.discard(db, st, 0, "vela_fotonica")
	check(st.cuts.is_empty() and st.players[0].hand.is_empty(), "descartou")
	st.year = 6
	st.players[0].base().modules.append_array([ModuleState.new("refinaria_isru"), ModuleState.new("vela_fotonica"), ModuleState.new("reator_fusao", "espaco")])
	_turn_year(st, dice([4]))
	check(st.players[0].hand.has("refinaria_isru"), "explosão leva a peça mais pesada feita na Terra")
	st.year = 9
	put(st, 1, ["motor_ionico", "gerador_nuclear"], "cinturao_med")
	put(st, 2, ["motor_ionico", "gerador_nuclear"], "ceres")
	_turn_year(st, dice([5, 6]))
	check(st.players[1].hand.has("motor_ionico") and not st.players[1].hand.has("gerador_nuclear"), "tempestade queima o que voa: 6 menos 2 da distância")
	eq(st.players[2].ship().modules.size(), 2, "pousado, escapa")
	st.year = 3
	put(st, 2, ["motor_ionico", "gerador_nuclear"], "ceres")
	_turn_year(st, dice([3]))
	check(st.players[2].ship().glitch, "defeito escondido")
	Industry.drop(db, st, st.players[2].ship(), 1, dice([3]))
	check(st.players[2].hand.has("motor_ionico"), "o dado 3 quebra a peça de resistência 3")
	st.year = 36
	_turn_year(st, dice([]))
	check(st.over, "a partida acaba no ano limite")


func _trade() -> void:
	var st: GameState = fresh()
	st.players[0].hand.append("vela_fotonica")
	var o := {"from": 0, "to": 1, "give": {"cards": ["vela_fotonica"]}, "take": {"water": 5}}
	check(Industry.check_trade(st, o).ok, "troca possível")
	Industry.trade(db, st, o)
	eq([st.players[0].water, st.players[1].water, st.players[1].hand.size()], [25, 15, 1], "água e carta trocam de mãos")
	check(not Industry.check_trade(st, o).ok, "não se vende o que não se tem")
	check(not Industry.check_trade(st, {"from": 0, "to": 1, "give": {"pass": 2}, "take": {"water": 1}}).ok, "licença pede fábrica")


func _bots() -> void:
	var st: GameState = fresh()
	for p in st.players:
		p.kind = "robo"
		p.level = 2
		p.style = "industrial"
	st.players[0].hand.append("robo_minerador")
	var bot := IndustryBot.new(db, st, 1)
	check(bool(bot.answer({"from": 0, "to": 1, "give": {"cards": ["robo_minerador"]}, "take": {"water": 2}})["ok"]), "robô aceita bom negócio")
	var r: Dictionary = bot.answer({"from": 0, "to": 1, "give": {"cards": ["robo_minerador"]}, "take": {"water": 12}})
	check(not bool(r["ok"]) and not (r["counter"] as Dictionary).is_empty(), "no caro, faz contraproposta")
	if not (r["counter"] as Dictionary).is_empty():
		check(bool(bot.answer(r["counter"])["ok"]), "e aceita a própria contraproposta")
	check(not bool(bot.answer({"from": 0, "to": 1, "give": {}, "take": {"water": 1}})["ok"]), "não dá nada de graça")
	Industry.offend(st, 1, 0, 8)
	r = IndustryBot.new(db, st, 1).answer({"from": 0, "to": 1, "give": {"cards": ["robo_minerador"]}, "take": {"water": 1}})
	check(not bool(r["ok"]) and (r["counter"] as Dictionary).is_empty(), "ofendido, não negocia")
	for s: String in Industry.STYLES:
		check(IndustryBot.LOOKS.has(s), "estilo %s" % s)
