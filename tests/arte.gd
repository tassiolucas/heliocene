extends SceneTree
## Troca a arte das cartas no meio de uma partida e confere que a interface é
## montada de novo no mesmo ponto. Uso: godot --headless --path . -s tests/arte.gd

var falhas := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		falhas += 1
		print("FALHA: ", what)


func _init() -> void:
	var game: Game = (load("res://ui/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	for i in 3:
		await process_frame
	game.start_guided("corrida_marte")
	game.hud.toast("aviso de teste")
	var state: GameState = game.state
	for pages: String in ["", "opcoes", "cartas", "carta", "sozinho"]:
		for arte in [2, 1, 0, 2]:
			if pages != "":
				game.menu.show_page(pages)
			Partidas.opcoes["arte"] = arte
			game.apply_options()
			for i in 3:
				await process_frame
			_check(Style.skin == arte, "arte %d em uso" % arte)
			_check(game.menu.visible == (pages != "") and (pages == "" or game.menu.page == pages), "menu continua em '%s'" % pages)
			_check(game.hud.visible and game.state == state, "partida continua")
			_check(game.hud.log_lines.has("aviso de teste"), "diário de bordo continua")
			_check(game._root.get_children().filter(func(c: Node) -> bool: return c is Hud or c is Hangar or c is Coach or c is Menu).size() == 4, "uma interface só")
			_check(game._root.get_children().back() == game.menu, "menu por cima")
	game.menu.visible = false
	game.toggle_hangar()
	_check(game.hangar.visible, "hangar abre depois da troca")
	print("Arte sem falhas." if falhas == 0 else "%d falhas" % falhas)
	quit(0 if falhas == 0 else 1)
