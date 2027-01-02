extends SceneTree
## Roda todas as cenas de voo até o fim, em cada mundo.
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
				count += 1
			ground.play("decolagem", db, PackedStringArray(ids), 3, ids[-1], place, "")
			_run(ground, "decolagem de %s" % body)
			ground.play("extrair", db, PackedStringArray(ids + ["robo_minerador"] if ids.size() > 1 else ids), 1, ids[-1], place, "", {"pecas": ids + ["robo_minerador"] if ids.size() > 1 else ids, "ganho": 5, "depois": 4})
			_run(ground, "extração em %s" % body)
			count += 2
	for id: String in Som.MESA:
		_check(Som.existe(id), "falta o som %s" % id)
	for id: String in Som.MUSICAS:
		_check(FileAccess.file_exists("res://web/musica_%s.mp3" % id), "falta a música da web %s" % id)
	for arq in DirAccess.get_files_at("res://assets/sons"):
		_check(arq.ends_with(".import") or Som.MESA.has(arq.get_basename()), "som sem volume definido: %s" % arq)
	ground.play("lancar", db, PackedStringArray(), 0, "", {"body": "terra", "node": "terra_leo"}, "")
	_run(ground, "lançamento")
	print("cenas: %d" % count)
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
