class_name SpaceScene extends Cine
## Manobras perto de um mundo, em escala de verdade: o mundo enche o horizonte e a
## nave é pequena diante dele. Partida, chegada, aerofrenagem e perda.

const TIMES := {"partida": 7.6, "chegada": 9.6, "aerofreio": 5.0, "perda": 4.0}
## Mundos grandes usam sempre o mesmo raio de cena; os pequenos ficam pequenos.
const BIG := 600.0
const RADIUS := {"bennu": 40.0, "ryugu": 60.0, "itokawa": 32.0, "apofis": 32.0, "nereu": 34.0, "eros": 200.0, "fobos": 230.0, "deimos": 150.0}
const AIR := {"terra": Color(0.36, 0.62, 1.0), "marte": Color(0.95, 0.62, 0.42), "venus": Color(1.0, 0.85, 0.55)}
const SUN := Vector3(0.45, 0.62, 0.64)

var _body: Node3D
var _r := BIG
var _id := ""
var _spin := 0.0
var _aero := false
var _plasma: MeshInstance3D
var _sparks: CPUParticles3D
var _flash: MeshInstance3D
var _boom: CPUParticles3D
var _boomed := false
var _glow: OmniLight3D
var _flip := 0.0


func total() -> float:
	return TIMES[kind] if not (kind == "chegada" and _aero) else 5.6


func _build() -> void:
	_env.ambient_light_energy = 0.35
	_sun.light_energy = 2.0
	_sun.light_color = Color("fff4e2")
	_sun.look_at_from_position(SUN, Vector3.ZERO)
	var dome := SphereMesh.new()
	dome.radius = 6000.0
	dome.height = 12000.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_FRONT
	mat.albedo_texture = load("res://assets/cenas/ceu.jpg")
	mat.albedo_color = Color(0.22, 0.22, 0.27)
	dome.material = mat
	var sky := MeshInstance3D.new()
	sky.mesh = dome
	_world.add_child(sky)
	var stars_: MultiMeshInstance3D = WorldModel.stars(Color("05070f"))
	stars_.scale = Vector3.ONE * 13.0
	_world.add_child(stars_)
	_glow = OmniLight3D.new()
	_glow.omni_range = 14.0
	_world.add_child(_glow)
	_plasma = MeshInstance3D.new()
	var bow := SphereMesh.new()
	bow.radial_segments = 48
	bow.rings = 24
	_plasma.mesh = bow
	var pm := ShaderMaterial.new()
	pm.shader = load("res://ui/plasma.gdshader")
	_plasma.material_override = pm
	_world.add_child(_plasma)
	_sparks = _particles(46, 0.5, 0.34)
	_sparks.spread = 9.0
	_sparks.gravity = Vector3.ZERO
	_sparks.color_ramp = _fade(Color(1.0, 0.62, 0.25, 0.8))
	_boom = _particles(12, 2.7, 1.0, "fogo")
	_boom.one_shot = true
	_boom.explosiveness = 0.92
	_boom.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_boom.gravity = Vector3.ZERO
	_boom.spread = 180.0
	var burn := Gradient.new()   # clarão amarelo, brasa e fuligem
	burn.offsets = PackedFloat32Array([0.0, 0.18, 0.45, 0.75, 1.0])
	burn.colors = PackedColorArray([Color(1, 0.92, 0.6), Color(1, 0.72, 0.36), Color(0.85, 0.5, 0.36), Color(0.45, 0.42, 0.42, 0.9), Color(0.3, 0.3, 0.32, 0)])
	_boom.color_ramp = burn
	_flash = _soft_quad(Vector2(1, 1), true)


## O mundo de perto: planetas com mapa grande e ar; asteroides com a forma deles.
func _make_body(db: ContentDB, id: String) -> void:
	if _body != null:
		_body.queue_free()
	_body = Node3D.new()
	_world.add_child(_body)
	_r = float(RADIUS.get(id, BIG))
	var data := {}
	for b: Dictionary in db.map.meta["bodies"]:
		if b["id"] == id:
			data = b
	var mesh := MeshInstance3D.new()
	_body.add_child(mesh)
	if data.has("shape"):
		mesh.mesh = load("res://assets/rochas/%s.obj" % data["shape"])
		var ground := ShaderMaterial.new()
		ground.shader = load("res://ui/solo.gdshader")
		ground.set_shader_parameter("tom", load("res://assets/solo/po_cor.jpg"))
		ground.set_shader_parameter("relevo", load("res://assets/solo/po_nor.jpg"))
		var tint: Color = (MapView.CLASS_COLORS.get(str(data.get("class", "")), Color.GRAY) as Color).lerp(Color("8d857b"), 0.5)
		ground.set_shader_parameter("cor", tint)
		ground.set_shader_parameter("cor2", tint.darkened(0.25))
		ground.set_shader_parameter("passo", 2.4)
		mesh.material_override = ground
		return
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 256
	ball.rings = 128
	mesh.mesh = ball
	var m := ShaderMaterial.new()
	m.shader = load("res://ui/planeta.gdshader")
	var near: String = "res://assets/mundos/perto_%s.jpg" % id
	m.set_shader_parameter("mapa", load(near if ResourceLoader.exists(near) else "res://assets/mundos/%s.jpg" % str(data.get("tex", "lua"))))
	m.set_shader_parameter("sol", SUN)
	m.set_shader_parameter("tem_nuvens", 1.0 if id == "terra" else 0.0)
	if id == "terra":
		m.set_shader_parameter("nuvens", load("res://assets/mundos/perto_nuvens.jpg"))
	m.set_shader_parameter("miudo", {"terra": 0.05, "venus": 0.02, "marte": 0.12}.get(id, 0.2))
	m.set_shader_parameter("tem_ar", 1.0 if AIR.has(id) else 0.0)
	m.set_shader_parameter("ar", AIR.get(id, Color.BLACK))
	mesh.material_override = m
	if AIR.has(id):
		var halo := MeshInstance3D.new()
		halo.mesh = ball
		halo.scale = Vector3.ONE * 1.05
		var hm := ShaderMaterial.new()
		hm.shader = load("res://ui/halo.gdshader")
		hm.set_shader_parameter("cor", AIR[id])
		hm.set_shader_parameter("sol", SUN)
		hm.set_shader_parameter("casca", 1.05)
		halo.material_override = hm
		_body.add_child(halo)


func _stage(place: Dictionary) -> void:
	var id: String = place.get("body", "")
	_aero = bool(place.get("aero", false))
	_id = id
	_make_body(place["db"], id if id != "" else "terra")
	_body.visible = id != "" and kind != "perda"
	_plasma.visible = false
	_sparks.emitting = false
	_flash.visible = kind == "perda"
	_boom.emitting = false
	_boomed = false
	_boom.emission_sphere_radius = _size * 0.35
	_boom.initial_velocity_min = _size * 0.05
	_boom.initial_velocity_max = _size * 0.35
	_boom.scale_amount_min = _size * 0.7
	_boom.scale_amount_max = _size * 1.6
	_spin = {"terra": 1.9, "marte": 4.4, "lua": 0.6}.get(id, 0.0)
	_flip = 0.0
	_ship.set_vacuum(1.0)


func _step(t: float, delta: float) -> void:
	match kind:
		"partida":
			_departure(t, delta)
		"chegada":
			_arrival(t, delta)
		"aerofreio":
			_aerobrake(t)
		"perda":
			_loss(t)
	_glow.light_color = ShipModel.jet_color(_engine)
	Som.continuo("amb_cabine", 1.0)
	Som.gatilho("explosao", kind == "perda" and t > 0.7)
	Som.gatilho("paineis", kind == "partida" and t > 0.3)


## Mundo na direção `angle` (0 = à frente, 90 = embaixo) e a `dist` raios do centro.
func _body_at(angle: float, dist: float, turn: float) -> void:
	var a: float = deg_to_rad(angle)
	var far: float = maxf(dist * _r, _r + 14.0)
	# Os mundos pequenos ficam atrás da nave, para aparecerem inteiros.
	var back: float = -0.12 if _r > 100.0 else -1.5 * sin(a)
	_body.position = Vector3(cos(a), -sin(a) * (1.0 if _r > 100.0 else 0.62), back) * far
	# O polo aponta para o fundo: a nave corre ao longo do equador, um pouco inclinada.
	_body.basis = (Basis.from_euler(Vector3(PI / 2.0 - 0.42, 0.0, 0.0)) * Basis(Vector3.UP, _spin + turn)).scaled(Vector3.ONE * _r)


func _fire(power: float) -> void:
	_ship.burn(_engine, power)
	Som.motor(_engine, power, true)
	_glow.light_energy = 3.0 * power
	_glow.position = _ship.position - _ship.basis.x.normalized() * _ship.push_dir(_engine) * (_size * 0.5 + 0.9)


func _departure(t: float, delta: float) -> void:
	const HOUR := 3.6
	var fire: float = smoothstep(HOUR, HOUR + 0.25, t) * (1.0 - smoothstep(6.6, 7.0, t))
	var push: float = _ship.push_dir(_engine)
	_ship.deploy(smoothstep(0.3, 2.9, t))
	_ship.rotation = Vector3(0.35 + 0.05 * sin(t), 0.0 if push > 0.0 else PI, 0.0)
	_ship.thrusters(1.0 if t > 1.0 and t < 1.25 or t > 2.1 and t < 2.3 else 0.0)
	var run: float = maxf(0.0, t - HOUR - 0.15)
	_ship.position = Vector3(0.5 * _size * run * run * 0.16, 0, 0)
	_fire(fire)
	var gone: float = smoothstep(HOUR, 7.6, t)
	_body_at(90.0, 1.0, 0.012 * t + 0.01 * run * run)
	# O mundo vai ficando para trás da nave, inteiro, no fundo do quadro.
	var below := Vector3(0, -1, -0.12) if _r > 100.0 else Vector3(0, -0.62, -1.5)
	var dir: Vector3 = below.normalized().slerp(Vector3(-0.10, -0.30, -1).normalized(), gone)
	_body.position = dir * _r * exp(lerpf(log(1.13 if _r > 100.0 else 1.9), log(3.6 if _r > 100.0 else 7.0), gone))
	var d: float = _reach(_size, _ship.height, 0.22)
	var yaw: float = lerpf(-0.62, -0.30, smoothstep(0.0, 7.0, t))
	_cam.position = Vector3(sin(yaw) * d, d * 0.17, cos(yaw) * d) + _shake(0.02 * _size * fire * exp(-run))
	_cam.look_at(Vector3(_ship.position.x * 0.55, -d * 0.12, 0))


func _arrival(t: float, delta: float) -> void:
	const HOUR := 6.0
	var near: float = smoothstep(0.0, 4.9, t)
	var k: float = 1.0 - pow(1.0 - near, 2.0)
	var push: float = _ship.push_dir(_engine)
	var start: float = 9.0 if _r >= BIG * 0.9 else 14.0
	_body_at(lerpf(8.0, 90.0, smoothstep(0.35, 1.0, near)), exp(lerpf(log(start), log(1.13 if _r > 100.0 else 1.7), k)), 0.012 * t)
	_flip = smoothstep(4.1, 5.4, t) if not _aero else 0.0
	_ship.thrusters(1.0 if not _aero and (t > 4.1 and t < 4.45 or t > 5.05 and t < 5.4) else 0.0)
	_ship.rotation = Vector3(0.35, (0.0 if push > 0.0 else PI) + PI * _flip, 0.0)
	var fire: float = 0.0 if _aero else smoothstep(HOUR, HOUR + 0.25, t) * (1.0 - smoothstep(8.1, 8.5, t))
	_fire(fire)
	# Começa atrás da nave, olhando o mundo crescer; termina de lado, sobre o horizonte.
	var side: float = smoothstep(1.2, 5.2, t)
	var yaw: float = lerpf(-1.18, -0.25, side)
	var d: float = _reach(_size, _ship.height, lerpf(0.17, 0.22, side))
	_cam.position = Vector3(sin(yaw) * d, d * lerpf(0.22, 0.17, side), cos(yaw) * d) + _shake(0.02 * _size * fire * 0.4)
	_cam.look_at(Vector3(lerpf(d * 0.30, 0.0, side), -d * lerpf(0.02, 0.12, side), 0))


func _aerobrake(t: float) -> void:
	_ship.deploy(1.0 - smoothstep(0.0, 0.7, t))   # fecha tudo antes de entrar no ar
	var heat: float = smoothstep(0.5, 1.4, t) * (1.0 - smoothstep(3.6, 4.4, t))
	_ship.set_vacuum(0.4)
	Som.continuo("aerofreio", heat)
	_fire(0.0)
	_ship.rotation = Vector3(0.15 * sin(t * 2.2), PI, 0.16 + 0.02 * sin(t * 19.0) * heat)
	_ship.position = Vector3.ZERO
	var dir: Vector3 = -_ship.basis.x.normalized()   # a popa vai na frente, como escudo
	_plasma.visible = heat > 0.01
	var r: float = maxf(_ship.height, 2.2) * 0.62
	var z: Vector3 = dir.cross(Vector3.UP).normalized()
	_plasma.transform = Transform3D(Basis(dir * _size * 0.75, z.cross(dir).normalized() * r * 1.5, z * r * 1.5), dir * _size * 0.12)
	(_plasma.material_override as ShaderMaterial).set_shader_parameter("forca", heat)
	_sparks.emitting = heat > 0.15
	_sparks.position = dir * _size * 0.3
	_sparks.direction = -dir
	_sparks.initial_velocity_min = _size * 4.0
	_sparks.initial_velocity_max = _size * 7.0
	_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_sparks.emission_sphere_radius = r * 0.9
	_glow.light_energy = 2.4 * heat
	_glow.position = dir * _size * 0.7
	_body_at(90.0, 1.035, 0.03 * t)
	var d: float = _reach(_size, _ship.height, 0.28)
	_cam.position = Vector3(-0.30 * d, d * 0.13, d) + _shake(0.03 * _size * heat)
	_cam.look_at(Vector3(0, -d * 0.05, 0))


func _loss(t: float) -> void:
	var boom: float = maxf(0.0, t - 0.7)
	if boom > 0.0 and not _boomed:
		_boomed = true
		_boom.restart()
	_ship.rotation = Vector3(0.5 * t, 0.7 + 0.3 * t, 0.3 + 0.2 * t)
	_ship.scatter(_size * 0.35 * (1.0 - exp(-boom * 0.9)))
	_fire(0.0)
	var glow: float = 0.0 if boom <= 0.0 else exp(-boom * 4.0)
	_flash.scale = Vector3.ONE * maxf(0.01, _size * (1.0 + 7.0 * (1.0 - exp(-boom * 4.0))))
	((_flash.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = Color(1.0, 0.62 * glow + 0.25, 0.35 * glow + 0.05, 1.0) * glow
	var d: float = _reach(_size * 1.8, _size * 1.6, 0.6)
	_cam.position = Vector3(0, _size * 0.15, d) + _shake(0.1 * _size * glow)
	_cam.look_at(Vector3.ZERO)
