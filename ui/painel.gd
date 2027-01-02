class_name Painel extends RefCounted
## Conteúdo do painel deslizante no jogo completo: operações do ano, leilões,
## vendas, trabalhos num lugar, naves e postos, placar e o conselho do cartão de cima.

const SEARCH := {"salto": "salta: +2 na chance em mundos minúsculos", "laser": "procura de longe, sem pousar", "estrada": "procura em todos os sítios do mundo, com duas tentativas"}

var hud: Hud
var game: Game


func _init(p_hud: Hud) -> void:
	hud = p_hud
	game = p_hud.game


# ------------------------------------------------------------------ cartas em uma linha
## Números e avisos de uma tecnologia, em frases curtas.
static func facts(t: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	if t.has("isru"):
		out.append("índice de extração %d" % int(t["isru"]))
	if t.has("search"):
		out.append(SEARCH[str(t["search"])])
	if (t.get("needs", []) as Array).has("energia"):
		out.append("precisa de gerador ou reator")
	if (t.get("requires", []) as Array).has("gerador"):
		out.append("precisa de gerador")
	if bool(t.get("near_sun", false)):
		out.append("não funciona no cinturão")
	if str(t.get("provides", "")) == "gerador":
		out.append("dá energia à nave")
	if str(t.get("provides", "")) == "reator":
		out.append("com radiador, +%d de empuxo no motor" % int(t.get("thrust_mod", 0)))
		out.append("pede %d de resfriamento" % int(t.get("heat", 0)))
	elif int(t.get("thrust_mod", 0)) != 0:
		out.append("+%d de empuxo no motor elétrico" % int(t["thrust_mod"]))
	if t.has("cool"):
		out.append("resfria %d de calor" % int(t["cool"]))
	return out


static func short_facts(db: ContentDB, id: String) -> String:
	var t: Dictionary = db.tech(id)
	return "%s · massa %d · %s" % [db.kind_name(str(t["kind"])), int(t["mass"]), str(t.get("material", ""))]


## Carta deitada: figura pequena, tipo, nome, números e o que ela faz.
static func card_line(db: ContentDB, id: String, text: bool = true, made: bool = false) -> HBoxContainer:
	var t: Dictionary = db.space[id] if made else db.tech(id)
	var h: HBoxContainer = Style.row(10)
	var pic: Control = Carta.art(id, 8.0)
	pic.custom_minimum_size = Vector2(84, 64)
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(pic)
	var v: VBoxContainer = Style.col(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var kind: String = str(t["kind"])
	v.add_child(Style.tag(db.kind_name(kind) + (" · feito no espaço" if made else (" · " + str(t["material"]) if t.has("material") else "")), 12, Carta.color(kind)))
	v.add_child(Style.para(str(t["name"]), 16, Style.INK, 700))
	v.add_child(Carta.stats(t))
	if text and not facts(t).is_empty():
		v.add_child(Style.para(Painel.cap(", ".join(facts(t))) + ".", 13, Style.SOFT))
	return h


static func cap(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)


static func season_color(season: String) -> Color:
	return {"azul": Style.WATER, "amarela": Style.GOLD, "vermelha": Style.DANGER}.get(season, Style.DIM)


# ------------------------------------------------------------------ montagem
func _add(c: Control) -> void:
	hud._body.add_child(c)


## Botão largo com ícone, título e uma linha de explicação. Com recusa, mostra o motivo.
func _op(title: String, sub: String, icon_id: String, v: Verdict, action: Callable, strong: bool = false) -> Button:
	var ok: bool = (v == null or v.ok) and game.can_act()
	var b: Button = Style.button("", "", action)
	b.disabled = not ok
	var color: Color = Style.TEAL if strong and ok else Style.LINE
	for st in ["normal", "disabled"]:
		b.add_theme_stylebox_override(st, Style.box(Style.ON if strong and ok else Style.RAISED, 14, color, 10, 2 if strong and ok else 1))
	var h: HBoxContainer = Style.row(12)
	b.add_child(h)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	h.add_child(Style.pic(icon_id, 26, Style.TEAL if strong and ok else Style.DIM))
	var c: VBoxContainer = Style.col(0)
	c.alignment = BoxContainer.ALIGNMENT_CENTER
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)
	c.add_child(Style.para(title, 16, Style.INK, 700))
	var line: String = sub if v == null or v.ok else v.reasons[0].text()
	if line != "":
		c.add_child(Style.para(line, 13, Style.DIM if v == null or v.ok else Style.WARN))
	h.modulate.a = 1.0 if ok else 0.6
	# O botão não pede altura pelo que tem dentro: ela acompanha o texto aqui.
	var grow := func() -> void: b.custom_minimum_size.y = maxf(60.0, h.get_combined_minimum_size().y + 18.0)
	h.minimum_size_changed.connect(grow)
	c.resized.connect(grow)
	_add(b)
	return b


func _heading(text: String) -> void:
	_add(Style.tag(text, 13))


## Preenche o painel; devolve false se o assunto não é do jogo completo.
func fill(kind: String) -> bool:
	match kind:
		"operacao": _operations()
		"leilao": _auctions()
		"vender": _sell()
		"postos": _stacks()
		"placar": _score()
		"ajuda": _help()
		_: return false
	return true


# ------------------------------------------------------------------ operações do ano
## Lugares onde tenho peças, a nave primeiro.
func _my_places() -> Array[String]:
	var out: Array[String] = []
	for s in [game.ship()] + game.player().posts():
		if s.node != game.db.map.home and not (s.modules.is_empty() and s.cargo_tanks <= 0) and not out.has(s.node):
			out.append(s.node)
	return out


func _operations() -> void:
	var db: ContentDB = game.db
	var st: GameState = game.state
	var p: PlayerState = game.player()
	hud._panel_title.text = "Operação do ano"
	hud._panel_sub.visible = true
	hud._panel_sub.text = "Uma por ano. Voar, montar e negociar não contam."
	if p.operation_done:
		hud._note("A operação deste ano já foi feita.", "certo", Style.TEAL)
	else:
		for node in _my_places():
			_site_jobs(node, true)
		for i in p.base().modules.size():
			var m: ModuleState = p.base().modules[i]
			if m.built == "espaco":
				_op("Vender %s" % db.tech_name(m.tech_id), "Produto do espaço: +%d de água. A patente volta para a mão." % Industry.price(db, st, str(db.of(m)["material"])), "renda", null, game.rodada.sell_product.bind(i), true)
		var full: bool = not Industry.can_bid(db, st, st.current)
		_op("Abrir um leilão", "Escolha uma patente nova; todos podem dar lance." if not full else "Sua mão está cheia. Lance, venda ou descarte uma patente.", "cartas", null, hud.open.bind("leilao"))
		_op("Lançar peças", "Sua mão tem %s. Custa 1 de água por unidade de massa." % Texts.plural(p.hand.size(), "patente", "patentes") if not p.hand.is_empty() else "Você não tem patentes na mão.", "foguete", null, func() -> void:
			hud.close_panel()
			game.hangar.tab = "hand"
			game.toggle_hangar())
		_op("Vender uma patente", "+%d de água cada uma" % Industry.card_price(db, st, game.seat()), "trocar", null, hud.open.bind("vender"))
		_op("Receber renda", "+1 de água", "renda", GameRules.check_income(st), game.on_income)
	_heading("AÇÕES LIVRES")
	if st.players.size() > 1:
		_op("Negociar com um rival", "Troque água, patentes e uso de fábricas.", "tripulacao", null, hud.open.bind("placar"))
	if not _my_places().is_empty():
		_op("Nave e postos", "Deixar peças, passar água, desmontar", "massa", null, hud.open.bind("postos"))
	_op("Como se joga", "As regras em dois minutos", "livro", null, hud.open.bind("ajuda"))


func _auctions() -> void:
	var db: ContentDB = game.db
	hud._panel_title.text = "Abrir um leilão"
	hud._panel_sub.visible = true
	hud._panel_sub.text = "Você abre com lance zero. Se um rival vencer, ele paga a você."
	for kind: String in Industry.KINDS:
		var id: String = Industry.top(game.state, kind)
		if id == "":
			continue
		var frame := PanelContainer.new()
		frame.mouse_filter = Control.MOUSE_FILTER_PASS
		frame.add_theme_stylebox_override("panel", Style.box(Style.RAISED, 14, Color(Carta.color(kind), 0.55), 10))
		_add(frame)
		var v: VBoxContainer = Style.col(6)
		frame.add_child(v)
		v.add_child(card_line(db, id))
		var gifts: PackedStringArray = []
		for k in Industry.bonus_kinds(db, id):
			if Industry.top(game.state, k) != "":
				gifts.append(db.tech_name(Industry.top(game.state, k)))
		if not gifts.is_empty():
			v.add_child(Style.para("Vem junto: %s." % ", ".join(gifts), 13, Style.TEAL, 600))
		var check: Verdict = Industry.check_auction(db, game.state, kind)
		var b: Button = Style.button("Leiloar", "cartas", game.rodada.auction.bind(kind), "Forte")
		b.disabled = not check.ok or not game.can_act()
		v.add_child(b)
		if not check.ok:
			v.add_child(Style.para(check.text(), 13, Style.WARN))


func _sell() -> void:
	hud._panel_title.text = "Vender uma patente"
	hud._panel_sub.visible = true
	hud._panel_sub.text = "Ela volta ao baralho e você recebe %d de água." % Industry.card_price(game.db, game.state, game.seat())
	for id in game.player().hand:
		_add(card_line(game.db, id, false))
		var b: Button = Style.button("Vender", "renda", game.rodada.sell.bind(id))
		b.disabled = not Industry.check_sell(game.state, id).ok or not game.can_act()
		_add(b)
	if game.player().hand.is_empty():
		_add(Style.para("Sua mão está vazia.", 15, Style.DIM))


# ------------------------------------------------------------------ um lugar do mapa
## O que dá para fazer num lugar. far: o botão diz onde é.
func _site_jobs(node: String, far: bool) -> void:
	var db: ContentDB = game.db
	var st: GameState = game.state
	var who: int = game.seat()
	if not game.can_act():
		return
	var at: String = " em %s" % db.map.nodes[node]["name"] if far else ""
	if not game.player().operation_done:
		var found: Dictionary = Industry.best_search(db, st, who, node)
		if not found.is_empty():
			var odds: PackedStringArray = []
			for site: String in found["sites"]:
				odds.append("%s: %s" % [db.map.nodes[site]["name"], chance(Industry.odds(db, db.of(found["tool"]), site))])
			_op("Prospectar" + at, "; ".join(odds), "mira", Industry.check_prospect(db, st, node), game.rodada.prospect.bind(node), true)
		if Industry.check_factory(db, st, node).ok:
			_op("Erguer fábrica" + at, "O robô e a refinaria ficam lá, e as patentes voltam para a mão. Vale %d pontos hoje." % (1 + Industry.price(db, st, str(db.map.nodes[node]["site"]["class"]), 1)), "refinaria", null, game.rodada.factory.bind(node), true)
		elif not far and st.sites.has(node) and int(st.sites[node]["owner"]) == who and not bool(st.sites[node]["factory"]):
			_op("Erguer fábrica", "", "refinaria", Industry.check_factory(db, st, node), Callable())
	if far and not st.sites.has(node):
		return
	if Industry.can_use(db, st, who, node) and not game.player().operation_done:
		for id in game.player().hand:
			if Industry.check_produce(db, st, node, id).ok:
				_op("Fabricar %s%s" % [db.tech_name(id), at], "Versão feita no espaço: mais leve, mais forte ou à venda por %d na Terra." % Industry.price(db, st, str(db.tech(id)["material"])), "robo", null, game.rodada.produce.bind(node, id), true)
		_op("Tirar 7 tanques da fábrica" + at, "Enche a nave que estiver ali; o resto fica num posto.", "extrair", Industry.check_refuel(db, st, node), game.rodada.refuel.bind(node))
		var post: StackState = Industry.stack_at(st, who, node)
		if post != null:
			for i in post.modules.size():
				if post.modules[i].built == "espaco":
					_op("Mandar %s para a Terra" % db.tech_name(post.modules[i].tech_id), "Frete: %d tanques do posto." % Industry.freight(db, node), "foguete", Industry.check_deliver(db, st, node, i), game.rodada.deliver.bind(node, i), true)
	if Industry.check_colony(db, st, node).ok:
		_op("Fundar colônia" + at, "A tripulação fica morando na fábrica. +%s. Ação livre." % Texts.plural(2 if (db.pack["industry"]["life"] as Array).has(node) else 1, "ponto", "pontos"), "tripulacao", null, game.rodada.colony.bind(node), true)
	if Industry.check_jump(db, st, node).ok:
		_op("Tomar o território" + at, "De %s. Não conta como operação, mas ele não vai esquecer." % st.players[int(st.sites[node]["owner"])].name, "aviso", null, game.rodada.jump.bind(node), true)


static func chance(n: int) -> String:
	return "certo" if n >= 6 else ("só com 1" if n == 1 else "de 1 a %d no dado" % n)


## Território, fábrica e chance de prospecção, para o painel do destino.
func site_info(node: String) -> void:
	var db: ContentDB = game.db
	var st: GameState = game.state
	var site: Dictionary = db.map.nodes[node]["site"]
	var mat: String = str(site["class"])
	var mark: Dictionary = st.sites.get(node, {})
	if mark.is_empty():
		var tool: ModuleState = null
		for m in game.ship().modules:
			if db.of(m).has("isru") and Industry.can_dig(db, db.of(m), node) and (tool == null or Industry.odds(db, db.of(m), node) > Industry.odds(db, db.of(tool), node)):
				tool = m
		if tool != null:
			_add(hud._line("mira", "Sem dono. Prospecção: %s" % chance(Industry.odds(db, db.of(tool), node)), Style.TEAL))
		else:
			_add(hud._line("mira", "Sem dono. Para prospectar, leve uma peça com índice até %d" % int(site["water"]), Style.DIM))
	elif int(mark["owner"]) < 0:
		_add(hud._line("fechar", "Esgotado: já procuraram e não há o que minerar", Style.DIM))
	else:
		var what: String = "Território"
		if bool(mark["factory"]):
			what = "Fábrica"
		if bool(mark["colony"]):
			what += " e colônia"
		_add(hud._line("refinaria" if bool(mark["factory"]) else "mira", ("%s: seu" if what == "Território" else "%s: sua") % what if int(mark["owner"]) == game.seat() else "%s de %s" % [what, st.players[int(mark["owner"])].name], Style.PLAYERS[int(mark["owner"])]))
	if mark.is_empty() or int(mark["owner"]) >= 0 and not bool(mark["factory"]):
		_add(hud._line("refinaria", "Uma fábrica de %s aqui vale %d pontos hoje" % [mat, 1 + Industry.price(db, st, mat, 1)], Style.DIM))


func site_jobs(node: String) -> void:
	var mine: bool = _my_places().has(node) or Industry.can_use(game.db, game.state, game.seat(), node)
	if mine:
		_site_jobs(node, false)
	if not game.db.map.nodes.has(node):
		return
	for s in [game.ship()] + game.player().posts():
		if s.node == node and node != game.db.map.home and not (s.modules.is_empty() and s.cargo_tanks <= 0):
			_add(Style.button("Nave e postos", "massa", hud.open.bind("postos")))
			break


# ------------------------------------------------------------------ nave e postos
func _stacks() -> void:
	var db: ContentDB = game.db
	var st: GameState = game.state
	var ship: StackState = game.ship()
	hud._panel_title.text = "Nave e postos"
	hud._panel_sub.visible = true
	hud._panel_sub.text = "Tudo aqui é ação livre. Dá para ter %d postos." % Industry.num(db, "post_limit")
	var some := false
	for s: StackState in [ship] + game.player().posts():
		if s.modules.is_empty() and s.cargo_tanks <= 0:
			continue
		some = true
		var is_ship: bool = s.kind == "nave"
		_heading("%s · %s" % ["NAVE" if is_ship else "POSTO", str(db.map.nodes[s.node]["name"]).to_upper()])
		if s.glitch:
			hud._note("Defeito escondido: o dado quebra peças na próxima manobra delicada.", "aviso", Style.WARN)
			_op("Consertar", "Precisa de gente no local.", "hangar", Industry.check_repair(st, s), game.rodada.repair.bind(s))
		for i in s.modules.size():
			var m: ModuleState = s.modules[i]
			var h: HBoxContainer = Style.row(8)
			h.add_child(Style.pic(str(Carta.ICON.get(str(db.of(m)["kind"]), "info")), 20, Carta.color(str(db.of(m)["kind"]))))
			h.add_child(Style.para(db.tech_name(m.tech_id) + (" (do espaço)" if m.built == "espaco" else ""), 15, Style.INK, 600))
			var b: Button = null
			if is_ship and s.node != db.map.home:
				b = Style.button("Deixar aqui", "", game.rodada.drop.bind(i))
				b.disabled = not Industry.check_drop(db, st, s, i).ok
			elif not is_ship and ship.node == s.node:
				b = Style.button("Pôr na nave", "", game.rodada.pick_up.bind(s, i))
				b.disabled = not GameRules.check_transfer(db, s, ship, i).ok
			if b != null:
				b.disabled = b.disabled or not game.can_act()
				h.add_child(b)
			_add(h)
		if not is_ship and s.cargo_tanks > 0:
			_add(hud._line("agua", "%s guardados" % Texts.plural(s.cargo_tanks, "tanque", "tanques"), Style.WATER))
			if ship.node == s.node and not ship.modules.is_empty():
				_tank_row(1, "Encher a nave")
		if is_ship and s.node != db.map.home and Flight.fuel_mass(db, s) >= 1.0:
			_tank_row(-1, "Guardar num posto")
		if not is_ship or s.node != db.map.home:
			_op("Desmontar", "As patentes voltam para a mão; a água se perde.", "fechar", Industry.check_recall(s), game.rodada.recall.bind(s))
	if not some:
		_add(Style.para("Você não tem nave montada nem postos.", 15, Style.DIM))


func _tank_row(way: int, text: String) -> void:
	var h: HBoxContainer = Style.row(6)
	h.add_child(Style.para(text, 14, Style.DIM, 600))
	for n: int in [1, 3, 7]:
		var b: Button = Style.button(str(n), "agua", game.rodada.tanks.bind(n * way))
		b.disabled = not Industry.check_tanks(game.db, game.state, game.ship(), n * way).ok or not game.can_act()
		h.add_child(b)
	_add(h)


# ------------------------------------------------------------------ placar
func _score() -> void:
	var db: ContentDB = game.db
	var st: GameState = game.state
	hud._panel_title.text = "Placar"
	hud._panel_sub.visible = true
	hud._panel_sub.text = "Ano %d de %d · estação %s%s · próximo acontecimento no fim do ano %d" % [st.year, st.limit, Industry.season(st), " · anarquia" if st.anarchy else "", next_event()]
	for i in Industry.ranking(db, st):
		var p: PlayerState = st.players[i]
		var s: Dictionary = Industry.score(db, st, i)
		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.add_theme_stylebox_override("panel", Style.box(Style.RAISED, 14, Color(Style.PLAYERS[i], 0.9 if i == st.current else 0.35), 10, 2))
		_add(card)
		var v: VBoxContainer = Style.col(5)
		card.add_child(v)
		var h: HBoxContainer = Style.row(8)
		v.add_child(h)
		h.add_child(Style.para(p.name, 18, Style.PLAYERS[i], 800))
		h.add_child(Style.stat("agua", str(p.water), Style.WATER, 15))
		h.add_child(Style.stat("trofeu", str(s["total"]), Style.GOLD, 18))
		var f: Dictionary = Industry.faction(db, p.faction)
		var who: PackedStringArray = []
		if p.kind == "robo":
			who.append(str(IndustryBot.LOOKS[p.style]["name"]))
		if not f.is_empty():
			who.append("%s: %s" % [f["name"], str(f["text"]).left(1).to_lower() + str(f["text"]).substr(1)])
		v.add_child(Style.para(" · ".join(who), 13, Style.DIM))
		v.add_child(Style.para(points(s), 14, Style.INK, 600))
		if not p.hand.is_empty():
			v.add_child(Style.para("Na mão: " + ", ".join(p.hand.map(func(id: String) -> String: return db.tech_name(id))), 13, Style.SOFT))
		var places: PackedStringArray = []
		if not p.ship().modules.is_empty():
			places.append("nave em " + str(db.map.nodes[p.ship().node]["name"]))
		for post in p.posts():
			places.append("posto em " + str(db.map.nodes[post.node]["name"]))
		if not places.is_empty():
			v.add_child(Style.para(cap("; ".join(places)) + ".", 13, Style.SOFT))
		var row: HBoxContainer = Style.row(8)
		if i != game.seat() and not st.over:
			if int(p.grudge.get(str(game.seat()), 0)) >= 4 and p.kind == "robo":
				v.add_child(Style.para("Ainda está com raiva de você.", 13, Style.WARN, 600))
			var b: Button = Style.button("Negociar", "trocar", game.rodada.negotiate.bind(i))
			b.disabled = not game.can_act()
			row.add_child(b)
		if not p.ship().modules.is_empty():
			row.add_child(Style.button("Ver nave", "mira", func() -> void:
				var node: String = p.ship().node
				hud.close_panel()
				game.map_view.center_on(node)))
		if row.get_child_count() > 0:
			v.add_child(row)


static func points(s: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k: Array in [["fabricas", "fábricas"], ["territorios", "territórios"], ["colonias", "colônias"], ["glorias", "glórias"], ["naves", "naves e postos"]]:
		if int(s[k[0]]) > 0:
			parts.append("%s %d" % [k[1], int(s[k[0]])])
	return cap(" · ".join(parts)) if not parts.is_empty() else "Ainda sem pontos"


func next_event() -> int:
	var y: int = game.state.year
	while not (game.db.pack["industry"]["event_years"] as Array).any(func(e: Variant) -> bool: return int(e) == (y - 1) % 12 + 1):
		y += 1
	return mini(y, game.state.limit)


func _help() -> void:
	hud._panel_title.text = "Como se joga"
	for t: Array in [
		["Objetivo", "Ter mais pontos no fim do último ano. Fábricas valem mais quando há poucas do mesmo material."],
		["A cada ano", "Você faz uma operação, pode voar com a nave uma vez e negociar quanto quiser. Depois, passa o ano."],
		["1. Consiga patentes", "Abra leilões até ter um robô e uma refinaria. A água é o dinheiro: venda o que sobrar ou receba renda."],
		["2. Lance e monte", "Lançar leva as patentes da mão para a órbita da Terra. No Hangar, monte a nave e ponha água."],
		["3. Pouse e prospecte", "O robô só procura onde a água do sítio é igual ou maior que o índice de extração dele. O dado precisa ficar até o tamanho do mundo."],
		["4. Erga a fábrica", "Com robô e refinaria no seu território, a fábrica sobe no ano seguinte. As patentes voltam para a mão."],
		["5. Cresça", "A fábrica dá água e fabrica versões melhores das patentes do mesmo material. Use-as ou venda na Terra."],
		["Gente", "A primeira tripulação a pousar em cada zona ganha glória, que dobra se voltar. Quem fica numa fábrica funda uma colônia."],
		["Cuidado com o Sol", "A cada três anos há um acontecimento: anarquia na estação azul, corte de verbas na amarela, tempestade na vermelha."],
		["Rivais", "Dão lances, propõem trocas, cobram pelo que é deles e lembram de quem os prejudicou."]]:
		_add(Style.para(t[0], 16, Style.GOLD, 750))
		_add(Style.para(t[1], 14, Style.SOFT))


# ------------------------------------------------------------------ conselho do cartão de cima
func _has(kind: String) -> bool:
	var p: PlayerState = game.player()
	if p.hand.any(func(id: String) -> bool: return str(game.db.tech(id)["kind"]) == kind):
		return true
	return p.stacks.any(func(s: StackState) -> bool: return s.modules.any(func(m: ModuleState) -> bool: return str(game.db.of(m)["kind"]) == kind))


func _carries(kind: String) -> bool:
	return game.ship().modules.any(func(m: ModuleState) -> bool: return str(game.db.of(m)["kind"]) == kind)


## O próximo passo que faz sentido: {"text", "button", "icon", "action"}.
func advice() -> Dictionary:
	var db: ContentDB = game.db
	var st: GameState = game.state
	var p: PlayerState = game.player()
	var ship: StackState = game.ship()
	var end := {"text": "Você já fez a operação do ano.", "button": "Passar ano", "icon": "ano", "action": game.on_end_year}
	var hangar := func(tab: String) -> Callable:
		return func() -> void:
			game.hangar.tab = tab
			if not game.hangar.visible:
				game.toggle_hangar()
	if not ship.modules.is_empty() and ship.node != db.map.home:
		var here: String = str(db.map.nodes[ship.node]["name"])
		if Industry.check_colony(db, st, ship.node).ok:
			return {"text": "A tripulação pode ficar morando em %s: ação livre." % here, "button": "Fundar colônia", "icon": "tripulacao", "action": game.rodada.colony.bind(ship.node)}
		if Industry.check_jump(db, st, ship.node).ok:
			return {"text": "Este território é de outro e está sem gente.", "button": "Tomar", "icon": "aviso", "action": game.rodada.jump.bind(ship.node)}
		if Industry.check_factory(db, st, ship.node).ok:
			return {"text": "Tudo pronto para a fábrica em %s." % here, "button": "Erguer fábrica", "icon": "refinaria", "action": game.rodada.factory.bind(ship.node)}
		if Industry.check_prospect(db, st, ship.node).ok:
			return {"text": "Procure recursos em %s para reivindicar o território." % here, "button": "Prospectar", "icon": "mira", "action": game.rodada.prospect.bind(ship.node)}
		if p.operation_done and ship.moved:
			return end
		if p.glory_aboard != "":
			return {"text": "Glória a bordo: volte à órbita da Terra para ela valer 2, ou siga explorando.", "button": "", "icon": "", "action": Callable()}
		if ship.moved:
			return {"text": "A nave já voou. Falta a operação do ano.", "button": "Operação", "icon": "hangar", "action": hud.open.bind("operacao")}
		if db.map.is_site(ship.node) and st.sites.has(ship.node) and int(st.sites[ship.node]["owner"]) == game.seat() and not bool(st.sites[ship.node]["factory"]) and not p.operation_done:
			return {"text": "%s é seu. Para a fábrica, é preciso um robô e uma refinaria funcionando aqui." % here, "button": "Nave e postos", "icon": "massa", "action": hud.open.bind("postos")}
		return {"text": "Escolha o próximo destino no mapa. Sítios mostram a chance de achar recursos.", "button": "", "icon": "", "action": Callable()}
	if not p.operation_done:
		for i in p.base().modules.size():
			if p.base().modules[i].built == "espaco":
				return {"text": "Há um produto do espaço na Terra: venda ou use na nave.", "button": "Operação", "icon": "renda", "action": hud.open.bind("operacao")}
		for need: Array in [["robo", "um robô para procurar recursos"], ["refinaria", "uma refinaria para erguer a fábrica"]]:
			if not _has(need[0]) and Industry.can_bid(db, st, game.seat()) and Industry.top(st, need[0]) != "":
				return {"text": "Falta %s." % need[1], "button": "Leilão", "icon": "cartas", "action": hud.open.bind("leilao")}
		if not p.hand.is_empty() and p.hand.any(func(id: String) -> bool: return Industry.check_boost(db, st, [id]).ok):
			return {"text": "Lance as patentes da mão para a órbita da Terra.", "button": "Lançar", "icon": "foguete", "action": hangar.call("hand")}
	var ready: bool = _carries("robo") or _carries("refinaria")
	if not ready and p.base().modules.any(func(m: ModuleState) -> bool: return str(db.of(m)["kind"]) in ["robo", "refinaria"]):
		return {"text": "As peças estão em órbita. Monte a nave.", "button": "Hangar", "icon": "hangar", "action": hangar.call("base")}
	if ready and Flight.fuel_mass(db, ship) < 1.0:
		return {"text": "Ponha água na nave com o botão + e escolha um sítio no mapa.", "button": "", "icon": "", "action": Callable()}
	if ready and not ship.moved:
		return {"text": "Escolha um sítio no mapa. O painel mostra a chance de achar recursos e a rota.", "button": "", "icon": "", "action": Callable()}
	if p.operation_done:
		return end
	return {"text": "Falta água para lançar. Receba renda ou venda uma patente.", "button": "Operação", "icon": "renda", "action": hud.open.bind("operacao")}
