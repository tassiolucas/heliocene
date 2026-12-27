extends SceneTree
## Joga a missão guiada inteira tocando só onde a seta do guia aponta.
## Uso: godot --headless --path . -s tests/guia.gd [-- LARGURAxALTURA]


func _init() -> void:
	var game: Game = (load("res://ui/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	var wide := Vector2i(1100, 700)
	for arg in OS.get_cmdline_user_args():
		if arg.contains("x"):
			wide = Vector2i(int(arg.get_slice("x", 0)), int(arg.get_slice("x", 1)))
	root.min_size = wide
	root.size = wide
	root.content_scale_size = wide
	for i in 3:
		await process_frame
	game.coach.enabled = true
	Partidas.opcoes["dicas"] = true
	Partidas.opcoes["cenas"] = 1
	game.start_guided("corrida_marte")
	game.rng = SeededRng.new(3)
	var total: int = Mission.steps(game.db, "corrida_marte").size()
	var seen: Array[int] = []
	var taps := 0
	var trips := 0
	var cards := 0
	var idle := 0
	for frame in 6000:
		await process_frame
		for c: Cine in [game.space, game.ground]:
			if c.visible:
				c.clock = 999.0
		if game.transfer.visible and game.transfer.clock < 900.0:
			trips += 1
			game.transfer.clock = 999.0
		if not seen.has(game.state.mission_step):
			seen.append(game.state.mission_step)
		if game.state.mission_step >= total:
			break
		if game.busy or frame % 25 != 0:
			continue
		if game.coach.busy():
			cards += 1
			game.coach._advance()
			continue
		var spot: Rect2 = game.hud.next_spot()
		if not spot.has_area():
			idle += 1
			if idle > 20:
				break
			continue
		idle = 0
		taps += 1
		for down: bool in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = spot.get_center()
			e.global_position = e.position
			root.push_input(e, true)
			await process_frame
	var ok: bool = game.state.mission_step >= total and trips >= 2
	print("guia: passo %d de %d, ano %d, %d toques, %d cartões, %d viagens, passos %s" % [game.state.mission_step, total, game.state.year, taps, cards, trips, seen])
	print("Guia sem falhas." if ok else "FALHA: a missão não terminou seguindo a seta (nave em %s, dica '%s')" % [game.ship().node, game.hud._hint])
	quit(0 if ok else 1)
