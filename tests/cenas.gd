extends SceneTree
## Roda todas as cenas de voo até o fim, em cada mundo, e confere a pilotagem.
## Uso: godot --headless --path . -s tests/cenas.gd

var bad := 0


func _check(ok: bool, text: String) -> void:
	if not ok:
		bad += 1
		print("FALHA: ", text)


func _init() -> void:
	var db := ContentDB.load_pack("res://content/packs/original")
	var space := SpaceScene.new()
	var ground := GroundScene.new()
	root.add_child(space)
	root.add_child(ground)
	await process_frame
	space.frozen = true   # o relógio é nosso
	ground.frozen = true
	var bodies := {}
	for n: Dictionary in db.map.nodes.values():
		if str(n["body"]) != "":
			bodies[n["body"]] = n["id"] if not bodies.has(n["body"]) or str(n["kind"]) == "sitio" else bodies[n["body"]]
	var ships := [["capsula_criogenica"], ["capsula_criogenica", "painel_fotovoltaico", "propulsor_hall", "motor_nuclear_termico"]]
	var count := 0
	for body: String in bodies:
		for ids: Array in ships:
			var place := {"body": body, "node": bodies[body]}
			for kind: String in ["partida", "chegada", "aerofreio", "perda"]:
				space.play(kind, db, PackedStringArray(ids), 3, ids[-1], place, "")
				_run(space, "%s em %s" % [kind, body])
				count += 1
			for motor: bool in [true, false]:
				ground.play("pouso", db, PackedStringArray(ids), 3, ids[-1], place, "", {"motor": motor})
				var secs: float = _run(ground, "pouso em %s" % body)
				_check(secs > 7.0 and secs < 24.0, "pouso em %s dura %.1f s" % [body, secs])
				_check(ground._pilot.stars == -1, "sem tocar, fica no automático")
				count += 1
			ground.play("decolagem", db, PackedStringArray(ids), 3, ids[-1], place, "")
			_run(ground, "decolagem de %s" % body)
			count += 1
	# Pouso manual: quem freia bem ganha mais; quem solta tudo é salvo pelo computador.
	var got: Array[int] = []
	for style: String in ["bom", "solto", "preso"]:
		ground.play("pouso", db, PackedStringArray(ships[0]), 3, "capsula_criogenica", {"body": "marte", "node": "marte_arcadia"}, "", {"motor": true, "manual": true})
		ground._pilot._press()
		var t := 0.0
		while ground._touch < 0.0 and t < 60.0:
			match style:
				"bom":
					ground._pilot.holding = -ground._v > 0.9 + sqrt(maxf(0.0, 3.2 * (ground._h - 1.0)))
				"solto":
					ground._pilot.holding = false
				"preso":
					ground._pilot.holding = true
			t += 0.02
			ground._step(t, 0.02)
		_check(ground._touch > 0.0, "pouso manual '%s' termina" % style)
		got.append(ground._pilot.stars)
	_check(got[0] == 3 and got[1] == 1 and got[2] == 2, "estrelas do pouso: %s" % [got])
	# Acertar a hora da queima.
	space.play("partida", db, PackedStringArray(ships[0]), 3, "capsula_criogenica", {"body": "terra", "node": "terra_leo"}, "", {"manual": true})
	var x := 0.0
	while x < 3.55:
		x += 0.02
		space._step(x, 0.02)
	space._pilot._press()
	_check(space._pilot.stars == 3, "queima na hora certa vale 3 estrelas")
	print("cenas: %d; pouso manual %s" % [count, got])
	print("Cenas sem falhas." if bad == 0 else "%d falhas" % bad)
	quit(0 if bad == 0 else 1)


func _run(scene: Cine, what: String) -> float:
	var t := 0.0
	while t < scene.total() and t < 90.0:
		t += 0.05
		scene._step(t, 0.05)
		if not scene._cam.position.is_finite() or not scene._ship.position.is_finite():
			_check(false, what + ": posição inválida")
			break
	return t
