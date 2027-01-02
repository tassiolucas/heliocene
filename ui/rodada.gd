class_name Rodada extends RefCounted
## A vez no jogo completo: conduz robôs, leilões e negociações, e leva os pedidos
## da pessoa às regras em core/industry.gd. Quem desenha é a Mesa e o Painel.

## Acontecimentos dos rivais que merecem aviso na tela; o resto vai só para o diário.
const LOUD := ["fabrica", "colonia", "toma", "gloria", "desfile", "evento", "estacao", "troca", "nave_perdida", "vende_produto", "fim_industria", "defeito"]
## O que não precisa nem ir para o diário.
const QUIET := ["vez", "lance", "passa", "queima", "queima_pouso", "sobrevoo", "bonus_usado", "pivo", "transfere", "abastece", "alija", "taxa"]
## Tempo que um robô pode pensar por ano, em milissegundos, conforme o ritmo escolhido.
const THINK := [1800, 1100, 600]

var game: Game
var line := ""                   # última coisa que um rival fez


func _init(p_game: Game) -> void:
	game = p_game


func _pace() -> float:
	return [1.1, 0.5, 0.05][int(Partidas.opcoes["ritmo"])]


func _wait(seconds: float) -> void:
	await game.get_tree().create_timer(maxf(0.02, seconds)).timeout


## Conta na tela e no diário. who é quem agiu.
func say(events: Array[Dictionary], who: int) -> void:
	var mine: bool = who == game.seat()
	for ev in events:
		var t: String = str(ev["t"])
		if QUIET.has(t) or (t == "ano" and game.state.players.size() > 1):
			continue
		if not mine and t in ["renda", "extrai", "chegada", "larga", "tanques", "posto", "decolagem", "pouso", "pouso_aerofreio", "perigo", "radiacao", "seguro", "parada_forcada"]:
			if t == "chegada":
				line = "%s chegou: %s." % [game.state.players[who].name, ev["em"]]
				game.hud.log_lines.append(line)
			continue
		var text: String = Texts.event(ev)
		if not mine:
			line = text
		if mine or LOUD.has(t) or _about_me(ev):
			game.hud.toast(text, t in ["nave_perdida", "toma", "evento", "defeito"])
		else:
			game.hud.log_lines.append(text)


func _about_me(ev: Dictionary) -> bool:
	var me: String = game.player().name
	return str(ev.get("para", "")) == me or str(ev.get("de", "")) == me or str(ev.get("com", "")) == me or (str(ev["t"]) == "arremata" and str(ev["quem"]) == me)


# ------------------------------------------------------------------ quem joga agora
func after_turn(first: bool) -> void:
	var st: GameState = game.state
	if st.over:
		game._save()
		game.menu.show_page("fim")
		return
	var who: int = st.current
	if st.players[who].kind == "robo":
		_bot_turn()
		return
	var people: int = st.players.filter(func(q: PlayerState) -> bool: return q.kind == "humano").size()
	var change: bool = who != game._last_human
	game._last_human = who
	if people > 1 and (first or change):
		game.refresh()
		game.menu.ask_pass(who, _start)
	else:
		if not first:
			game.hud.toast("Sua vez: ano %d." % st.year)
		_start()


## Antes de jogar: termina o leilão que estava aberto e paga o corte de verbas.
func _start() -> void:
	var st: GameState = game.state
	var who: int = st.current
	var e: int = game.epoch
	line = ""
	game.refresh()
	if not st.auction.is_empty():
		await hold_auction()
		if e != game.epoch:
			return
	if st.cuts.has(who):
		if st.players[who].hand.is_empty():
			st.cuts.erase(who)
		else:
			game.busy = true
			game.mesa.ask_cut(who)
			var id: Variant = await game.mesa.answered
			if e != game.epoch:
				return
			game.busy = false
			if id is String and st.players[who].hand.has(id):
				game._commit(who, Industry.discard(game.db, st, who, id))
	game.refresh()


func _bot_turn() -> void:
	var st: GameState = game.state
	var db: ContentDB = game.db
	var e: int = game.epoch
	var who: int = st.current
	var p: PlayerState = st.players[who]
	line = ""
	game.busy = true
	game.hud.refresh()
	if not st.auction.is_empty():   # a partida foi salva no meio do leilão
		await hold_auction()
		if e != game.epoch:
			return
		game.busy = true
	if st.cuts.has(who):
		if p.hand.is_empty():
			st.cuts.erase(who)
		else:
			say(Industry.discard(db, st, who, IndustryBot.new(db, st, who).cut()), who)
	var bot := IndustryBot.new(db, st, who)
	say(bot.free_actions(), who)
	var deal: Dictionary = bot.proposal()
	if not deal.is_empty():
		await _bot_deal(deal)
		if e != game.epoch:
			return
	bot.prepare()
	var until: int = Time.get_ticks_msec() + int(THINK[int(Partidas.opcoes["ritmo"])])
	var frame: int = Time.get_ticks_usec()
	while bot.step() and Time.get_ticks_msec() < until:
		if Time.get_ticks_usec() - frame > 9000:
			await game.get_tree().process_frame
			if e != game.epoch:
				return
			frame = Time.get_ticks_usec()
	await _wait(_pace())
	if e != game.epoch:
		return
	var job: Dictionary = bot.site_job()
	if not job.is_empty():
		game._commit(who, bot.do(job, game.rng))
		game._commit(who, bot.free_actions())
		await _wait(_pace())
		if e != game.epoch:
			return
	var go: Dictionary = bot.flight()
	if not go.is_empty():
		var r: Dictionary = bot.ready_flight(go)
		if not r.is_empty():
			await game._launch(who, r["motor"], false, r["leg"], r["safe"])
			if e != game.epoch:
				return
			game._commit(who, bot.free_actions())
	game._commit(who, bot.do(bot.operation(), game.rng))
	if not st.auction.is_empty():
		await hold_auction()
		if e != game.epoch:
			return
	game._commit(who, bot.free_actions())
	game._commit(who, Industry.end_turn(db, st, game.rng))
	game.busy = false
	after_turn(false)


# ------------------------------------------------------------------ leilão
## Leva o leilão até o fim: pergunta a cada pessoa e deixa cada robô decidir.
func hold_auction() -> void:
	var st: GameState = game.state
	var db: ContentDB = game.db
	var e: int = game.epoch
	var note := ""
	var was_busy: bool = game.busy
	game.busy = true
	game.hud.refresh()
	while true:
		var who: int = Industry.bidder(st)
		if who < 0:
			break
		var person: bool = st.players[who].kind == "humano"
		game.mesa.show_auction(who, note)
		var value := -1
		if person:
			var v: Variant = await game.mesa.answered
			if e != game.epoch:
				return
			value = int(v) if v != null else -1
			if value >= 0 and not Industry.check_bid(db, st, who, value).ok:
				continue
		else:
			await _wait(_pace() * 0.9)
			if e != game.epoch:
				return
			value = IndustryBot.new(db, st, who).bid()
		var events: Array[Dictionary] = Industry.pass_bid(db, st, who) if value < 0 else Industry.bid(db, st, who, value)
		note = Texts.event(events[0])
		_closed(events)
		game._commit(who, [])
	_closed(Industry.close_if_done(db, st))
	if game.mesa.visible:
		await _wait(0.4 + _pace() * 1.6)
		if e != game.epoch:
			return
		game.mesa.close()
	game.busy = was_busy
	game._commit(st.current, [])


func _closed(events: Array[Dictionary]) -> void:
	for ev in events:
		if str(ev["t"]) != "arremata":
			continue
		say([ev] as Array[Dictionary], -1)
		if game.mesa.visible:
			game.mesa.show_sold(ev)


# ------------------------------------------------------------------ negócios
## Robô propõe: outro robô responde na hora; uma pessoa decide na tela.
func _bot_deal(offer: Dictionary) -> void:
	var st: GameState = game.state
	var to: int = int(offer["to"])
	if st.players[to].kind == "robo":
		if bool(IndustryBot.new(game.db, st, to).answer(offer)["ok"]):
			game._commit(int(offer["from"]), Industry.trade(game.db, st, offer))
		return
	var e: int = game.epoch
	game.mesa.ask_offer(offer, "")
	while true:
		var v: Variant = await game.mesa.answered
		if e != game.epoch:
			return
		if v is String and v == "aceita":
			if Industry.check_trade(st, offer).ok:
				game._commit(int(offer["from"]), Industry.trade(game.db, st, offer))
		elif v is String and v == "muda":
			await _haggle({"from": to, "to": int(offer["from"]), "give": offer["take"].duplicate(true), "take": offer["give"].duplicate(true)}, "Mude o que quiser e proponha de volta.")
			if e != game.epoch:
				return
		break
	game.mesa.close()


## A pessoa abre uma conversa na própria vez.
func negotiate(with: int) -> void:
	if not game.can_act():
		return
	var e: int = game.epoch
	game.busy = true
	await _haggle({"from": game.seat(), "to": with, "give": {}, "take": {}}, "")
	if e != game.epoch:
		return
	game.busy = false
	game.refresh()


## Vai e volta: a pessoa monta a proposta, o outro aceita, recusa ou pede mais.
func _haggle(offer: Dictionary, note: String) -> void:
	var st: GameState = game.state
	var e: int = game.epoch
	var from: int = int(offer["from"])
	var to: int = int(offer["to"])
	var counter := {}
	while true:
		game.mesa.compose(offer, note, counter)
		var v: Variant = await game.mesa.answered
		if e != game.epoch:
			return
		if v == null:
			break
		offer = v
		var check: Verdict = Industry.check_trade(st, offer)
		if not check.ok:
			note = check.text()
			counter = {}
			continue
		var ok := false
		if st.players[to].kind == "humano":
			game.mesa.ask_offer(offer, "%s decide." % st.players[to].name)
			var said: Variant = await game.mesa.answered
			if e != game.epoch:
				return
			ok = said is String and said == "aceita"
			note = "%s não aceitou." % st.players[to].name
			counter = {}
		else:
			var a: Dictionary = IndustryBot.new(game.db, st, to).answer(offer)
			ok = a["ok"]
			note = "%s: “%s”" % [st.players[to].name, a["why"]]
			counter = a["counter"]
		if ok:
			game._commit(from, Industry.trade(game.db, st, offer))
			break
	game.mesa.close()


# ------------------------------------------------------------------ pedidos da pessoa
func _act(v: Verdict, action: Callable) -> void:
	game._do(v, action)


func auction(kind: String) -> void:
	var v: Verdict = Industry.check_auction(game.db, game.state, kind)
	var ok: bool = v.ok and game.can_act()
	_act(v, func() -> Array[Dictionary]: return Industry.start_auction(game.db, game.state, kind))
	if ok:
		var e: int = game.epoch
		await hold_auction()
		if e != game.epoch:
			return
		game.hud.close_panel()


func sell(id: String) -> void:
	_act(Industry.check_sell(game.state, id), func() -> Array[Dictionary]: return Industry.sell(game.db, game.state, id))


func sell_product(index: int) -> void:
	_act(Industry.check_sell_product(game.state, index), func() -> Array[Dictionary]: return Industry.sell_product(game.db, game.state, index))


func boost(ids: Array) -> void:
	var v: Verdict = Industry.check_boost(game.db, game.state, ids)
	var ok: bool = v.ok and game.can_act()
	_act(v, func() -> Array[Dictionary]: return Industry.boost(game.db, game.state, ids))
	if ok:
		game.hangar.picked.clear()
		game.hangar.tab = "base"
		game.hangar.refresh()
		await game._show_work("lancar", 0, {"body": "terra", "id": "terra_leo"}, "Lançamento: %s" % Texts.plural(ids.size(), "peça", "peças"), {})


func prospect(node: String) -> void:
	_act(Industry.check_prospect(game.db, game.state, node), func() -> Array[Dictionary]: return Industry.prospect(game.db, game.state, node, game.rng))


func factory(node: String) -> void:
	_act(Industry.check_factory(game.db, game.state, node), func() -> Array[Dictionary]: return Industry.build_factory(game.db, game.state, node, game.rng))


func produce(node: String, id: String) -> void:
	_act(Industry.check_produce(game.db, game.state, node, id), func() -> Array[Dictionary]: return Industry.produce(game.db, game.state, node, id))


func refuel(node: String) -> void:
	_act(Industry.check_refuel(game.db, game.state, node), func() -> Array[Dictionary]: return Industry.refuel(game.db, game.state, node))


func deliver(node: String, index: int) -> void:
	_act(Industry.check_deliver(game.db, game.state, node, index), func() -> Array[Dictionary]: return Industry.deliver(game.db, game.state, node, index, game.rng))


func colony(node: String) -> void:
	_act(Industry.check_colony(game.db, game.state, node), func() -> Array[Dictionary]: return Industry.colony(game.db, game.state, node))


func jump(node: String) -> void:
	_act(Industry.check_jump(game.db, game.state, node), func() -> Array[Dictionary]: return Industry.jump(game.db, game.state, node))


func repair(s: StackState) -> void:
	_act(Industry.check_repair(game.state, s), func() -> Array[Dictionary]: return Industry.repair(game.db, game.state, s))


func drop(index: int) -> void:
	var ship: StackState = game.ship()
	_act(Industry.check_drop(game.db, game.state, ship, index), func() -> Array[Dictionary]: return Industry.drop(game.db, game.state, ship, index, game.rng))


func pick_up(post: StackState, index: int) -> void:
	_act(GameRules.check_transfer(game.db, post, game.ship(), index), func() -> Array[Dictionary]:
		var out: Array[Dictionary] = Industry.glitch_roll(game.db, game.state, post.owner, post.node, game.rng)
		if index < post.modules.size():
			out.append_array(GameRules.transfer(game.db, game.state, post, game.ship(), index))
		Industry.tidy(game.db, game.state, post.owner)
		return out)


func tanks(n: int) -> void:
	_act(Industry.check_tanks(game.db, game.state, game.ship(), n), func() -> Array[Dictionary]: return Industry.move_tanks(game.db, game.state, game.ship(), n))


func recall(s: StackState) -> void:
	_act(Industry.check_recall(s), func() -> Array[Dictionary]: return Industry.recall(game.db, game.state, s))


func discard(id: String) -> void:
	_act(Verdict.new(), func() -> Array[Dictionary]: return Industry.discard(game.db, game.state, game.seat(), id))
