class_name TransferScene extends Control
## A viagem entre dois mundos como numa mesa de navegação: a nave dá a volta em
## órbita, queima no ponto certo, percorre a meia elipse de transferência enquanto
## os mundos andam nas órbitas deles, e chega com o destino no lugar marcado.
## Raios das órbitas e tempos são proporcionais aos reais; os mundos e a nave
## aparecem muito maiores do que seriam.

signal finished

const REACH := 24.0              # raio da maior órbita da viagem, em unidades da cena
const SIZES := {"sol": 2.3, "mercurio": 0.7, "venus": 1.1, "terra": 1.2, "marte": 0.95, "jupiter": 2.0, "lua": 0.62, "ceres": 0.6}
const APSES := {"sol": ["Periélio", "Afélio"], "terra": ["Perigeu", "Apogeu"]}
const COL_PATH := Color("7df9c4")
const COL_A := Color("7fb2ff")
const COL_B := Color("ffb27a")

var clock := 0.0
var rate := 1.0
var fast := false                # tempo acelerado
var stopped := false             # capturas de tela
var low_text := 0.0              # espaço ocupado pela doca, embaixo

var _db: ContentDB
var _trip: Dictionary = {}
var _k := 1.0                    # unidades da cena por km
var _r0 := 1.0
var _r1 := 1.0
var _axis := 1.0
var _half := 1.0                 # duração da meia elipse, em tempo da cena
var _start := 0.0                # ângulo de partida
var _d := PackedFloat32Array([0, 0, 0, 0, 0])
var _a: Dictionary = {}
var _b: Dictionary = {}
var _others: Array[Dictionary] = []
var _aero := false
var _fires := true
var _engine := ""
var _heading := Vector3.RIGHT
var _flip := 0.0
var _wake: Array = []            # últimas posições da nave, no referencial do momento

var _view: SubViewport
var _picture: TextureRect
var _world: Node3D
var _cam: Camera3D
var _sky: MeshInstance3D
var _sun_light: OmniLight3D
var _side_light: DirectionalLight3D
var _ship: ShipModel
var _models: Dictionary = {}     # id -> Node3D
var _lines: Array[MeshInstance3D] = []
var _path: ShaderMaterial
var _over: Control
var _title: Label
var _stats: Label
var _phase: Label
var _bar: MarginContainer
var _speed: Button
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_font = Style.font(700)
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_picture = TextureRect.new()
	_picture.texture = _view.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	_over = Control.new()
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	add_child(_over)
	_build_world()
	_bar = MarginContainer.new()
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	var h: HBoxContainer = Style.row(12)
	_bar.add_child(h)
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_SHRINK_END
	box.add_theme_stylebox_override("panel", Style.box(Color(0.03, 0.05, 0.1, 0.72), 14, Color(COL_PATH, 0.3), 12))
	h.add_child(box)
	var v: VBoxContainer = Style.col(2)
	box.add_child(v)
	_title = Style.para("", 20, Style.SKY_INK, 800)
	v.add_child(_title)
	_phase = Style.para("", 15, COL_PATH, 600)
	v.add_child(_phase)
	_stats = Style.para("", 14, Style.SKY_DIM, 600)
	v.add_child(_stats)
	_speed = Style.button("Acelerar", "", func() -> void:
		fast = not fast
		_speed.text = "Normal" if fast else "Acelerar")
	_speed.size_flags_vertical = Control.SIZE_SHRINK_END
	h.add_child(_speed)
	var skip: Button = Style.button("Pular", "ano", func() -> void: clock = 999.0)
	skip.size_flags_vertical = Control.SIZE_SHRINK_END
	h.add_child(skip)


func _build_world() -> void:
	_world = Node3D.new()
	_view.add_child(_world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8fa3cc")
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_cam.far = 1500.0
	_world.add_child(_cam)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.4
	fill.rotation_degrees = Vector3(-15, 25, 0)
	_cam.add_child(fill)
	_sun_light = OmniLight3D.new()
	_sun_light.omni_range = 160.0
	_sun_light.omni_attenuation = 0.3
	_sun_light.light_energy = 2.4
	_sun_light.light_color = Color("fff1d6")
	_world.add_child(_sun_light)
	_side_light = DirectionalLight3D.new()
	_side_light.light_energy = 1.7
	_side_light.light_color = Color("fff1d6")
	_side_light.rotation_degrees = Vector3(-18, -70, 0)
	_world.add_child(_side_light)
	var dome := SphereMesh.new()
	dome.radius = 900.0
	dome.height = 1800.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_FRONT
	mat.albedo_texture = load("res://assets/cenas/ceu.jpg")
	mat.albedo_color = Color(0.2, 0.2, 0.25)
	dome.material = mat
	_sky = MeshInstance3D.new()
	_sky.mesh = dome
	_world.add_child(_sky)
	_sky.add_child(WorldModel.stars(Color("05070f")))
	_ship = ShipModel.new()
	_world.add_child(_ship)


# ------------------------------------------------------------------ preparar
## trip vem de Orbit.between. aero: a atmosfera do destino freia a nave.
func play(db: ContentDB, ids: PackedStringArray, tanks: int, engine_id: String, trip: Dictionary, opts: Dictionary) -> void:
	_db = db
	_trip = trip
	_engine = engine_id
	_aero = bool(opts.get("aero", false))
	_fires = bool(opts.get("queima", true))
	rate = float(opts.get("ritmo", 1.0))
	low_text = float(opts.get("abaixo", 0.0))
	fast = false
	_speed.text = "Acelerar"
	_ship.build(db, ids, tanks)
	_ship.thrusters(0.0)
	_prepare(str(opts.get("quem", "")), bool(opts.get("curta", false)))
	clock = 0.0
	visible = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_fit()
	_show(0.0, 0.016)
	modulate.a = 0.0
	await finished
	visible = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _world_name(id: String) -> String:
	for b: Dictionary in _db.map.meta["bodies"]:
		if b["id"] == id:
			if str(b["name"]) != "":
				return b["name"]
	for n: Dictionary in _db.map.nodes.values():
		if n["body"] == id and str(n["kind"]) == "sitio":
			return n["name"]
	return id.capitalize()


## Com artigo, para o meio da frase: "a Terra", "a Lua", "Marte".
func _the(id: String) -> String:
	return ("a " if id in ["terra", "lua"] else "") + _world_name(id)


func _of(id: String) -> String:
	return ("da " if id in ["terra", "lua"] else "de ") + _world_name(id)


func _prepare(who: String, short: bool) -> void:
	var a: Dictionary = _trip["a"]
	var b: Dictionary = _trip["b"]
	var center: String = _trip["centro"]
	_k = REACH / maxf(a["r"], b["r"])
	_a = _setup_end(a)
	_b = _setup_end(b)
	_r0 = float(a["r"]) * _k
	_r1 = float(b["r"]) * _k
	if a["tipo"] == "baixa":
		_r0 = _a["park"]
	if b["tipo"] == "baixa":
		_r1 = _b["park"]
	if a["tipo"] == "ponto" and center != "sol":   # não deixa o ponto dentro do planeta
		_r0 = maxf(_r0, float(SIZES.get(center, 1.0)) * 2.6)
	if b["tipo"] == "ponto" and center != "sol":
		_r1 = maxf(_r1, float(SIZES.get(center, 1.0)) * 2.6)
	_axis = (_r0 + _r1) * 0.5
	_half = PI * pow(_axis, 1.5)
	_start = deg_to_rad(-150.0 if size.x > size.y else -115.0)
	var orbits: float = 0.0 if short else 1.0
	_d = PackedFloat32Array([
		0.0 if a["tipo"] == "ponto" else 1.0 * orbits,
		2.6 if a["tipo"] == "mundo" else 0.0,
		10.5 if not short else 4.2,
		2.8 if b["tipo"] == "mundo" else 0.0,
		0.0 if b["tipo"] == "ponto" else 0.4 * orbits])

	for m: Node3D in _models.values():
		m.queue_free()
	_models.clear()
	for l in _lines:
		l.queue_free()
	_lines.clear()
	_others.clear()
	_add_world(center, float(SIZES.get(center, 1.2)) * (1.0 if center == "sol" else 1.35))
	_sun_light.visible = center == "sol"
	_side_light.visible = center != "sol"
	for e: Dictionary in [_a, _b]:
		if e["id"] != "" and e["id"] != center:
			_add_world(e["id"], e["size"])
			if e["perto"] != "":
				_add_world(e["perto"], float(SIZES[e["perto"]]) * 1.3)
			_ring(_r0 if e == _a else _r1, Color(COL_A if e == _a else COL_B, 0.75), 2.4)
	if center == "sol":
		var n := 0
		for id: String in ["mercurio", "venus", "terra", "marte", "jupiter"]:
			var r: float = float(Orbit.SUN_ORBIT[id]) * Orbit.AU * _k
			n += 1
			if _models.has(id) or r < 4.2 or r > REACH * 1.9:
				continue
			_add_world(id, float(SIZES[id]) * 0.8)
			_ring(r, Color(0.6, 0.7, 0.9, 0.28), 1.6)
			_others.append({"id": id, "r": r, "at": 2.1 * n})
	var pts := PackedVector3Array()
	var u := PackedFloat32Array()
	for i in 181:
		var t: float = i / 180.0
		pts.append(_pos_on_ellipse(t))
		u.append(t)
	_path = _line(pts, u, COL_PATH, 3.6)
	_path.set_shader_parameter("tracos", 46.0)
	# A outra metade da elipse: para onde a nave iria se não freasse.
	var back := PackedVector3Array()
	var ub := PackedFloat32Array()
	for i in 121:
		var q: Vector2 = Orbit.at(_r1, _r0, i / 120.0)
		back.append(_polar(_start + PI + q.y, q.x))
		ub.append(2.0 + i / 120.0)
	_line(back, ub, Color(COL_PATH, 0.4), 1.8).set_shader_parameter("tracos", 46.0)
	_plan_ends()
	var deep: String = "o espaço profundo" if center == "sol" else "a órbita alta"
	var way: String = "%s para %s" % [_of(a["id"]) if a["id"] != "" else "d" + deep, _the(b["id"]) if b["id"] != "" else deep]
	_title.text = "%s: %s" % [who, way] if who != "" else way.left(1).to_upper() + way.substr(1)
	_heading = _tangent(_start)
	_flip = 0.0
	_wake.clear()
	for e: Array in [[_a, _r0], [_b, _r1]]:   # órbita baixa em volta de cada mundo
		var d: Dictionary = e[0]
		if d["tipo"] != "ponto":
			var m: Node3D = _models[d["id"]]
			_ring(float(d["park"]) / m.scale.x, Color(COL_PATH, 0.35), 1.6)
			_lines[-1].reparent(m, false)
	for side in ["left", "right"]:
		_bar.add_theme_constant_override("margin_" + side, 14)
	_bar.add_theme_constant_override("margin_bottom", int(14.0 + low_text))


func _setup_end(e: Dictionary) -> Dictionary:
	var s: float = float(SIZES.get(e["id"], 0.45))
	if e["tipo"] == "baixa":
		s *= 1.35
	return {"id": e["id"], "tipo": e["tipo"], "perto": e["perto"], "size": s, "park": s * 1.5 + 0.35, "soi": s * 2.4 + 1.3}


func _add_world(id: String, r: float) -> void:
	if _models.has(id):
		return
	for b: Dictionary in _db.map.meta["bodies"]:
		if b["id"] == id:
			var m: Node3D = WorldModel.make(b)
			m.scale = Vector3.ONE * r
			_world.add_child(m)
			_models[id] = m


func _line(pts: PackedVector3Array, u: PackedFloat32Array, color: Color, width: float) -> ShaderMaterial:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in pts.size() - 1:
		var d0: Vector3 = (pts[k + 1] - pts[maxi(k - 1, 0)]).normalized()
		var d1: Vector3 = (pts[mini(k + 2, pts.size() - 1)] - pts[k]).normalized()
		for v: Array in [[k, d0, -1.0], [k, d0, 1.0], [k + 1, d1, 1.0], [k, d0, -1.0], [k + 1, d1, 1.0], [k + 1, d1, -1.0]]:
			st.set_normal(v[1])
			st.set_uv(Vector2(v[2], 0))
			st.set_uv2(Vector2(u[v[0]], 0))
			st.add_vertex(pts[v[0]])
	var mat := ShaderMaterial.new()
	mat.shader = load("res://ui/orbita.gdshader")
	mat.set_shader_parameter("cor", color)
	mat.set_shader_parameter("largura", width)
	mat.set_shader_parameter("altura", size.y)
	var inst := MeshInstance3D.new()
	inst.mesh = st.commit()
	inst.material_override = mat
	inst.extra_cull_margin = 100.0
	_world.add_child(inst)
	_lines.append(inst)
	return mat


func _ring(r: float, color: Color, width: float) -> void:
	var pts := PackedVector3Array()
	var u := PackedFloat32Array()
	for i in 193:
		pts.append(_polar(TAU * i / 192.0, r))
		u.append(0.0)
	_line(pts, u, color, width)


# ------------------------------------------------------------------ mecânica
## Visto do norte, tudo gira no sentido anti-horário.
func _polar(angle: float, r: float) -> Vector3:
	return Vector3(cos(angle) * r, 0, -sin(angle) * r)


func _tangent(angle: float) -> Vector3:
	return Vector3(-sin(angle), 0, -cos(angle))


func _pos_on_ellipse(f: float) -> Vector3:
	var q: Vector2 = Orbit.at(_r0, _r1, clampf(f, 0.0, 1.0))
	return _polar(_start + q.y, q.x)


## Perto de uma órbita baixa a nave passa voando; o relógio corre mais devagar ali.
func _warp(x: float) -> float:
	if _trip["a"]["tipo"] == "baixa":
		return pow(x, 2.4)
	if _trip["b"]["tipo"] == "baixa":
		return 1.0 - pow(1.0 - x, 2.4)
	return x


## Tempo da cena (0 = saída, _half = chegada) em cada instante do relógio. Perto
## dos mundos o tempo quase para, e acelera durante a travessia.
func _sim(t: float) -> float:
	var s: float = _half / _d[2]
	var t1: float = _d[0]
	var t2: float = t1 + _d[1]
	var t3: float = t2 + _d[2]
	if t < t1:
		return -s * _d[1] * 0.5
	if t < t2:
		var x: float = (t - t1) / _d[1]
		return s * _d[1] * 0.5 * (x * x - 1.0)
	if t < t3:
		return _half * _warp((t - t2) / _d[2])
	if t < t3 + _d[3]:
		var y: float = (t - t3) / _d[3]
		return _half + s * _d[3] * (y - 0.5 * y * y)
	return _half + s * _d[3] * 0.5


## Sai adiantado (subindo) ou atrasado (descendo) em relação ao mundo de origem.
func _side_a() -> float:
	return 1.0 if _trip["sobe"] else -1.0


func _angle_a(sim: float) -> float:
	return _start - _side_a() * float(_a["soi"]) / _r0 + sim * pow(_r0, -1.5)


## O destino chega ao ponto de encontro junto com a nave.
func _angle_b(sim: float) -> float:
	return _start + PI - _side_a() * float(_b["soi"]) / _r1 + (sim - _half) * pow(_r1, -1.5)


func _hermite(p0: Vector3, v0: Vector3, p1: Vector3, v1: Vector3, x: float) -> Vector3:
	var x2: float = x * x
	var x3: float = x2 * x
	return p0 * (2.0 * x3 - 3.0 * x2 + 1.0) + v0 * (x3 - 2.0 * x2 + x) + p1 * (3.0 * x2 - 2.0 * x3) + v1 * (x3 - x2)


func _spin(e: Dictionary) -> float:
	return TAU * 0.62 * pow(1.6 / float(e["park"]), 0.5)


var _esc: Array = []             # fuga: p0, v0, p1, v1, relativos ao mundo
var _cap: Array = []             # captura
var _phi_a := 0.0                # onde a queima acontece na órbita de espera
var _phi_b := 0.0


func _plan_ends() -> void:
	var s: float = _half / _d[2]
	var h := 0.0005
	_phi_a = _start
	_phi_b = _start + PI
	if _d[1] > 0.0:
		var at0: float = _angle_a(0.0)
		_phi_a = at0 + (0.0 if _trip["sobe"] else PI)
		var p1: Vector3 = _pos_on_ellipse(0.0) - _polar(at0, _r0)
		var v1: Vector3 = ((_pos_on_ellipse(h) - _pos_on_ellipse(0.0)) / (h * _half) - (_polar(_angle_a(h * _half), _r0) - _polar(at0, _r0)) / (h * _half)) * s * _d[1]
		_esc = [_polar(_phi_a, _a["park"]), _tangent(_phi_a) * _spin(_a) * float(_a["park"]) * 1.35 * _d[1], p1, v1]
	if _d[3] > 0.0:
		var at1: float = _angle_b(_half)
		_phi_b = at1 + (PI if _trip["sobe"] else 0.0)
		var p0: Vector3 = _pos_on_ellipse(1.0) - _polar(at1, _r1)
		var v0: Vector3 = ((_pos_on_ellipse(1.0) - _pos_on_ellipse(1.0 - h)) / (h * _half) - (_polar(at1, _r1) - _polar(_angle_b(_half - h * _half), _r1)) / (h * _half)) * s * _d[3]
		_cap = [p0, v0, _polar(_phi_b, _b["park"]), _tangent(_phi_b) * _spin(_b) * float(_b["park"]) * 1.35 * _d[3]]


func _body_a(sim: float) -> Vector3:
	return _polar(_angle_a(sim), _r0) if _trip["a"]["tipo"] == "mundo" else Vector3.ZERO


func _body_b(sim: float) -> Vector3:
	return _polar(_angle_b(sim), _r1) if _trip["b"]["tipo"] == "mundo" else Vector3.ZERO


## Posição da nave e do referencial em que ela se move naquele instante.
func _ship_at(t: float) -> Array:
	var sim: float = _sim(t)
	var t1: float = _d[0]
	var t2: float = t1 + _d[1]
	var t3: float = t2 + _d[2]
	var t4: float = t3 + _d[3]
	if t < t1:
		return [_body_a(sim) + _polar(_phi_a + _spin(_a) * (t - t1), _a["park"]), _body_a(sim)]
	if t < t2:
		return [_body_a(sim) + _hermite(_esc[0], _esc[1], _esc[2], _esc[3], (t - t1) / _d[1]), _body_a(sim)]
	if t < t3:
		return [_pos_on_ellipse(sim / _half), Vector3.ZERO]
	if t < t4:
		return [_body_b(sim) + _hermite(_cap[0], _cap[1], _cap[2], _cap[3], (t - t3) / _d[3]), _body_b(sim)]
	return [_body_b(sim) + _polar(_phi_b + _spin(_b) * (t - t4), _b["park"]), _body_b(sim)]


func total() -> float:
	return _d[0] + _d[1] + _d[2] + _d[3] + _d[4]


# ------------------------------------------------------------------ mostrar
func _fit() -> void:
	var sharp: float = minf([1.5, 1.2, 0.9][Cine.quality], get_viewport().get_screen_transform().get_scale().x)
	_view.size = Vector2i((size * sharp).max(Vector2(16, 16)))


func _process(delta: float) -> void:
	if not visible or stopped:
		return
	var step: float = minf(delta, 0.05) * rate * (3.5 if fast else 1.0)
	clock += step
	var end: float = total()
	if clock >= end:
		modulate.a = 0.0
		finished.emit()
		return
	modulate.a = minf(smoothstep(0.0, 0.3, clock), 1.0 - smoothstep(end - 0.25, end, clock))
	_show(clock, step)


## Vai direto a um instante, para capturas de tela.
func freeze(t: float) -> void:
	var x := 0.0
	while x < t:
		x += 0.04
		_show(minf(x, t), 0.04)
	clock = t
	stopped = true
	modulate.a = 1.0


func _show(t: float, delta: float) -> void:
	var sim: float = _sim(t)
	var t1: float = _d[0]
	var t2: float = t1 + _d[1]
	var t3: float = t2 + _d[2]
	var t4: float = t3 + _d[3]
	var a_at: Vector3 = _body_a(sim)
	var b_at: Vector3 = _body_b(sim)
	for m: Node3D in _models.values():
		(m.get_child(0) as Node3D).rotation.y = t * 0.35
	for e: Array in [[_a, a_at], [_b, b_at]]:
		var d: Dictionary = e[0]
		if d["tipo"] == "mundo":
			(_models[d["id"]] as Node3D).position = e[1]
			if d["perto"] != "":
				(_models[d["perto"]] as Node3D).position = (e[1] as Vector3) + _polar(_start + 1.2, 4.2) + Vector3(0, -0.6, 0)
	for o: Dictionary in _others:
		o["now"] = _polar(float(o["at"]) + sim * pow(float(o["r"]), -1.5), o["r"])
		(_models[o["id"]] as Node3D).position = o["now"]
	_path.set_shader_parameter("feito", clampf(sim / _half, 0.0, 1.0) if t >= t2 else -1.0)

	if t < t2 or t > t3:
		_wake.append((_ship_at(t)[0] as Vector3) - (_ship_at(t)[1] as Vector3))
		if _wake.size() > 55:
			_wake.pop_front()
	else:
		_wake.clear()

	# Nave: rumo no referencial de quem a segura; na chegada, vira a popa para a frente.
	var here: Array = _ship_at(t)
	var later: Array = _ship_at(t + 0.02)
	var at: Vector3 = here[0]
	var way: Vector3 = ((later[0] as Vector3) - (later[1] as Vector3)) - (at - (here[1] as Vector3))
	if way.length() > 0.00001 and (later[1] as Vector3).distance_to(here[1]) < 1.0:
		var goal: Vector3 = way.normalized()
		if _heading.dot(goal) < -0.98:
			goal = (goal + Vector3(0.1, 0.25, 0.1)).normalized()
		_heading = _heading.slerp(goal, 1.0 - exp(-delta * 7.0)).normalized()
	var burn_out: float = 0.0
	if _d[1] > 0.0:
		burn_out = smoothstep(t1 - 0.4, t1 - 0.2, t) * (1.0 - smoothstep(t1 + 0.55, t1 + 0.9, t))
	else:
		burn_out = smoothstep(t2 - 0.3, t2 - 0.1, t) * (1.0 - smoothstep(t2 + 0.9, t2 + 1.2, t))
	var t_in: float = t4 if _d[3] > 0.0 else t3
	var burn_in: float = 0.0 if _aero else smoothstep(t_in - 0.75, t_in - 0.55, t) * (1.0 - smoothstep(t_in + 0.25, t_in + 0.5, t))
	var before: float = _flip
	_flip = move_toward(_flip, 1.0 if not _aero and _fires and t > t_in - 1.7 and t < t_in + 0.6 else 0.0, delta * 1.5)
	_ship.burn(_engine, maxf(burn_out, burn_in) if _fires else 0.0)
	Som.motor(_engine, 0.7 * maxf(burn_out, burn_in) if _fires else 0.0, true)
	Som.continuo("amb_cabine", 0.7)
	_ship.thrusters(1.0 if absf(_flip - before) > 0.0001 else 0.0)

	# Câmera: de perto do mundo de saída, para o sistema inteiro, para perto do destino.
	var wide: float = size.x / maxf(1.0, size.y)
	var tall: bool = wide < 1.0
	var pitch: float = deg_to_rad(62.0 if tall else 44.0)
	var far: float = REACH * maxf(2.65, 1.3 / (0.364 * wide))
	var out: float = smoothstep(t1 + _d[1] * 0.35, t2 + _d[2] * 0.24, t)
	var back: float = smoothstep(t3 - _d[2] * 0.22, t3 + _d[3] * 0.75, t)
	var near_a: float = _near(_a)
	var near_b: float = _near(_b)
	var focus_a: Vector3 = a_at if _trip["a"]["tipo"] != "ponto" else at
	var focus_b: Vector3 = b_at if _trip["b"]["tipo"] != "ponto" else at
	var mid: Vector3 = Vector3.ZERO.lerp(at, 0.28)
	var focus: Vector3 = focus_a.lerp(mid, out).lerp(focus_b, back)
	var dist: float = exp(lerpf(lerpf(log(near_a), log(far), out), log(near_b), back)) * (1.35 if tall and (out < 0.5 or back > 0.5) else 1.0)
	pitch = lerpf(lerpf(deg_to_rad(24.0), pitch, out), deg_to_rad(24.0), back)
	var yaw: float = lerpf(-0.35, 0.3, t / maxf(0.1, total()))
	_cam.position = focus + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	_cam.look_at(focus)
	# Sobe a cena o bastante para a legenda não cobrir as órbitas.
	_cam.v_offset = -dist * 0.728 * 0.45 * clampf((_bar.size.y + low_text) / maxf(1.0, size.y), 0.0, 0.4)
	_sky.position = _cam.position

	var depth: float = maxf(1.0, (_cam.position - at).dot(_cam.basis.z))
	var px: float = depth * 2.0 * tan(deg_to_rad(_cam.fov * 0.5)) / maxf(1.0, size.y)
	var long: float = clampf(size.y * 0.058, 30.0, 52.0)
	var x: Vector3 = _heading * _ship.push_dir(_engine)
	var y: Vector3 = Vector3.UP
	var z: Vector3 = x.cross(y).normalized()
	y = z.cross(x).normalized()
	_ship.transform = Transform3D(Basis(x, y, z).rotated(y, PI * smoothstep(0.0, 1.0, _flip)).rotated(x, 0.4 + 0.2 * sin(t)).scaled(Vector3.ONE * px * long / _ship.span), at)
	_tell(t, sim)
	_over.queue_redraw()


func _near(e: Dictionary) -> float:
	return float(e["park"]) * 4.6 + 1.0 if e["tipo"] != "ponto" else 16.0


## Uma frase por fase e os números da órbita de verdade.
func _tell(t: float, sim: float) -> void:
	var up: bool = _trip["sobe"]
	var dest: String = _the(_trip["b"]["id"]) if _trip["b"]["id"] != "" else "o destino"
	var t2: float = _d[0] + _d[1]
	var t3: float = t2 + _d[2]
	var text: String = "Motor desligado: a gravidade do %s curva o caminho sozinha." % "Sol" if _trip["centro"] == "sol" else "Motor desligado: a gravidade curva o caminho sozinha."
	if not _fires:
		text = "Só na inércia: a gravidade curva o caminho sozinha."
	if t < _d[0] - 0.4:
		text = "Em órbita, esperando o ponto certo para acender o motor."
	elif t < t2 + 0.5 and _fires:
		text = ("Acelera a favor da órbita: o caminho estica até %s." if up else "Freia contra a órbita: o caminho cai até %s.") % dest
	elif t > t3 - 0.2 and _trip["b"]["tipo"] != "ponto":
		text = "A atmosfera vai frear a nave de graça." if _aero else "Vira a popa e freia para ficar presa pela gravidade %s." % _of(_trip["b"]["id"])
	_phase.text = text
	var real: Vector2 = Orbit.at(_trip["a"]["r"], _trip["b"]["r"], clampf(sim / _half, 0.0, 1.0))
	var v: float = Orbit.speed(_trip["centro"], real.x, _trip["eixo"])
	var where: String = "%d milhões de km do Sol" % roundi(real.x / 1e6) if _trip["centro"] == "sol" else "%d mil km do centro %s" % [maxi(1, roundi(real.x / 1000.0)), _of(_trip["centro"])]
	var days: float = _trip["dias"]
	var clock_text: String = "" if days < 1.0 or days > 366.0 else "Dia %d de %d  ·  " % [roundi(days * clampf(sim / _half, 0.0, 1.0)), roundi(days)]
	_stats.text = "%s%s km/s  ·  %s%s" % [clock_text, ("%.1f" % v).replace(".", ","), where, "  ·  tempo acelerado" if fast else ""]


func _spot(p: Vector3) -> Variant:
	return null if _cam.is_position_behind(p) else _cam.unproject_position(p) * (size / Vector2(_view.size))


func _tag(p: Vector3, text: String, color: Color, drop: float, big: int = 15) -> void:
	var s: Variant = _spot(p)
	if s == null:
		return
	var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var at: Vector2 = (s as Vector2) + Vector2(-w * 0.5, drop)
	_over.draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 6, Color(0, 0, 0, 0.75))
	_over.draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, color)


func _radius_px(p: Vector3, r: float) -> float:
	var depth: float = maxf(0.5, (_cam.position - p).dot(_cam.basis.z))
	return r * size.y / (depth * 2.0 * tan(deg_to_rad(_cam.fov * 0.5)))


func _draw_over() -> void:
	if _trip.is_empty():
		return
	var t: float = clock
	var sim: float = _sim(t)
	var t2: float = _d[0] + _d[1]
	var t3: float = t2 + _d[2]
	# Rastro recente perto dos mundos, no referencial de cada um.
	var base: Vector3 = _ship_at(t)[1]
	var line := PackedVector2Array()
	var cols := PackedColorArray()
	for k in _wake.size():
		var s: Variant = _spot(base + (_wake[k] as Vector3))
		if s != null:
			line.append(s)
			cols.append(Color(COL_PATH, 0.85 * k / _wake.size()))
	if line.size() > 1:
		_over.draw_polyline_colors(line, cols, 2.5, true)
	for e: Array in [[_a, _body_a(sim), COL_A], [_b, _body_b(sim), COL_B]]:
		var d: Dictionary = e[0]
		if d["tipo"] == "mundo":
			_tag(e[1], _world_name(d["id"]), e[2], _radius_px(e[1], d["size"]) + 20.0, 17)
			if d["perto"] != "":
				var near: Vector3 = (_models[d["perto"]] as Node3D).position
				_tag(near, _world_name(d["perto"]), Style.SKY_DIM, _radius_px(near, float(SIZES[d["perto"]]) * 1.3) + 18.0)
	for o: Dictionary in _others:
		_tag(o["now"], _world_name(o["id"]), Color(0.7, 0.77, 0.9, 0.8), _radius_px(o["now"], SIZES[o["id"]]) + 16.0, 13)
	# Ponto mais perto e mais longe do centro, e onde o destino vai estar.
	var mid: float = smoothstep(t2 + 0.2, t2 + 1.0, t) * (1.0 - smoothstep(t3 - 1.0, t3 - 0.3, t))
	if mid > 0.01:
		var names: Array = APSES.get(_trip["centro"], ["Ponto mais baixo", "Ponto mais alto"])
		for k in 2:
			var p: Vector3 = _pos_on_ellipse(float(k))
			var s: Variant = _spot(p)
			if s == null:
				continue
			var c: Vector2 = s
			_over.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(6, 0), c + Vector2(0, 6), c + Vector2(-6, 0)]), Color(COL_PATH, mid))
			_tag(p, names[k if _trip["sobe"] else 1 - k], Color(COL_PATH, mid), -14.0, 13)
		if _trip["b"]["tipo"] == "mundo":
			var goal: Vector3 = _body_b(_half)
			var g: Variant = _spot(goal)
			if g != null:
				var r: float = maxf(9.0, _radius_px(goal, float(_b["size"]) * 1.25))
				for i in 12:
					_over.draw_arc(g, r, TAU * i / 12.0, TAU * (i + 0.55) / 12.0, 5, Color(COL_B, 0.85 * mid), 2.0, true)
				_tag(goal, "%s na chegada" % _world_name(_trip["b"]["id"]), Color(COL_B, mid), r + 18.0, 13)
