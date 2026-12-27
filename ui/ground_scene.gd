class_name GroundScene extends Cine
## Pouso e decolagem num terreno 3D com relevo, sombra e poeira. A descida é uma
## simulação simples: quem quiser segura o motor; senão, o piloto automático pousa.

const G := 2.9                   # queda, em unidades da cena
const TOP := 84.0                # altura em que a cena começa
const SLOW := 15.0               # segundos; frear cedo demais gasta combustível
const SAFE := 1.6                # velocidade boa para tocar o chão
## Terreno, solo, duas cores do chão, céu (baixo e alto; preto = sem ar) e poeira.
const PLACES := {
	"lua": ["lua", "po", Color("8f8b84"), Color("6b6762"), Color.BLACK, Color.BLACK, Color("a8a39a")],
	"mercurio": ["lua", "po", Color("85756a"), Color("5f534a"), Color.BLACK, Color.BLACK, Color("a08c78")],
	"marte": ["marte", "cascalho", Color("936049"), Color("663d2e"), Color("c99a78"), Color("86614e"), Color("c98659")],
	"polo": ["polo", "gelo", Color("97a2ad"), Color("837872"), Color("d2b8a4"), Color("8c776b"), Color("efe6de")],
	"asteroide": ["asteroide", "po", Color("7d776f"), Color("55504a"), Color.BLACK, Color.BLACK, Color("7f7a72")],
	"venus": ["", "po", Color("e8cf96"), Color("d6b36f"), Color("f0d79c"), Color("d9ae62"), Color("f3e2b4")],
}
const SUN := Vector3(-0.62, 0.42, 0.52)

var _powered := true
var _manual := false
var _air := false
var _h := TOP                    # altura acima do apoio
var _v := 0.0
var _touch := -1.0               # instante do toque
var _burn := 0.0
var _rest_y := 3.0
var _squash := 0.0
var _helped := false
var _open_at := 1.5              # quando o paraquedas abre
var _swing := 0.0

var _ground: MeshInstance3D
var _pad: MeshInstance3D
var _sky: MeshInstance3D
var _stars_3d: Node3D
var _earth: Node3D
var _legs: Node3D
var _leg_parts: Array[Node3D] = []
var _chute: Node3D
var _cloth: MeshInstance3D
var _lines: Array[MeshInstance3D] = []
var _sheet: MeshInstance3D
var _dust: CPUParticles3D
var _glow: OmniLight3D
var _leg_mat: StandardMaterial3D
static var _terrains: Dictionary = {}


func total() -> float:
	if kind == "decolagem":
		return 7.4
	return 60.0 if _touch < 0.0 else _touch + 3.0


func _build() -> void:
	_cam.fov = 38.0
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 90.0
	_sun.shadow_bias = 0.06
	_sun.look_at_from_position(SUN, Vector3.ZERO)
	var ball := SphereMesh.new()
	ball.radius = 5000.0
	ball.height = 10000.0
	_sky = MeshInstance3D.new()
	_sky.mesh = ball
	var sm := ShaderMaterial.new()
	sm.shader = load("res://ui/ceu.gdshader")
	sm.set_shader_parameter("sol", SUN)
	_sky.material_override = sm
	_world.add_child(_sky)
	_stars_3d = WorldModel.stars(Color("020308"))
	_stars_3d.scale = Vector3.ONE * 11.0
	_world.add_child(_stars_3d)
	_ground = MeshInstance3D.new()
	var gm := ShaderMaterial.new()
	gm.shader = load("res://ui/solo.gdshader")
	_ground.material_override = gm
	_world.add_child(_ground)
	_pad = MeshInstance3D.new()
	var deck := CylinderMesh.new()
	deck.top_radius = 15.0
	deck.bottom_radius = 13.0
	deck.height = 1.6
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color("8a8577")
	dm.roughness = 0.8
	deck.material = dm
	_pad.mesh = deck
	_pad.position.y = -0.8
	_world.add_child(_pad)
	_leg_mat = StandardMaterial3D.new()
	_leg_mat.albedo_color = Color("c9ced8")
	_leg_mat.metallic = 0.4
	_leg_mat.roughness = 0.45
	_legs = Node3D.new()
	_world.add_child(_legs)
	_build_chute()
	var disc := PlaneMesh.new()
	disc.size = Vector2(2, 2)
	_sheet = MeshInstance3D.new()
	_sheet.mesh = disc
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dust := ShaderMaterial.new()
	dust.shader = load("res://ui/poeira.gdshader")
	_sheet.material_override = dust
	_world.add_child(_sheet)
	_dust = _particles(80, 1.7, 1.0)
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_dust.emission_ring_axis = Vector3.UP
	_dust.emission_ring_height = 0.2
	_dust.direction = Vector3(0, 1, 0)
	_dust.spread = 40.0
	_dust.gravity = Vector3(0, -0.6, 0)
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.25))
	grow.add_point(Vector2(1, 1.0))
	_dust.scale_amount_curve = grow
	_glow = OmniLight3D.new()
	_glow.omni_range = 18.0
	_world.add_child(_glow)


func _build_chute() -> void:
	_chute = Node3D.new()
	_world.add_child(_chute)
	var dome := SphereMesh.new()
	dome.is_hemisphere = true
	dome.radius = 1.0
	dome.height = 0.62
	dome.radial_segments = 80
	dome.rings = 14
	_cloth = MeshInstance3D.new()
	_cloth.mesh = dome
	var cm := ShaderMaterial.new()
	cm.shader = load("res://ui/paraquedas.gdshader")
	_cloth.material_override = cm
	_chute.add_child(_cloth)
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color("e6e8ee")
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 5
	cyl.rings = 1
	cyl.material = lm
	for k in 21:   # 20 cordas e a correia que prende no nariz
		var line := MeshInstance3D.new()
		line.mesh = cyl
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_chute.add_child(line)
		_lines.append(line)


func _stick(node: MeshInstance3D, a: Vector3, b: Vector3, r: float) -> void:
	var y: Vector3 = b - a
	if y.length() < 0.001:
		return
	var x: Vector3 = y.cross(Vector3(0.13, 0.21, 1.0)).normalized()
	node.transform = Transform3D(Basis(x * r, y, x.cross(y).normalized() * r), (a + b) * 0.5)


## Quatro pernas dobradas junto do casco; `_open_legs` as abre.
func _build_legs() -> void:
	for c in _legs.get_children():
		c.queue_free()
	_leg_parts.clear()
	var tube := CylinderMesh.new()
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	tube.height = 1.0
	tube.radial_segments = 10
	tube.material = _leg_mat
	var foot := CylinderMesh.new()
	foot.top_radius = 0.34
	foot.bottom_radius = 0.42
	foot.height = 0.12
	foot.material = _leg_mat
	for i in 4:
		var arm := Node3D.new()
		arm.rotation.y = PI / 4.0 + PI / 2.0 * i
		_legs.add_child(arm)
		for k in 3:
			var s := MeshInstance3D.new()
			s.mesh = tube
			arm.add_child(s)
		var f := MeshInstance3D.new()
		f.mesh = foot
		arm.add_child(f)
		_leg_parts.append(arm)


func _open_legs(k: float) -> void:
	var out: float = maxf(2.3, _size * 0.40)
	var hip := Vector3(0.74, -_size * 0.5 + minf(2.1, _size * 0.36), 0)
	var low: float = -_rest_y + 0.06 + _squash
	var pad := Vector3(1.25, hip.y + 1.3, 0).lerp(Vector3(out, low, 0), k)
	pad.x += 0.5 * sin(k * PI)
	for arm in _leg_parts:
		_stick(arm.get_child(0), hip, pad, 0.085)
		_stick(arm.get_child(1), hip + Vector3(-0.05, -0.7, 0.4), pad.lerp(hip, 0.25), 0.05)
		_stick(arm.get_child(2), hip + Vector3(-0.05, -0.7, -0.4), pad.lerp(hip, 0.25), 0.05)
		(arm.get_child(3) as Node3D).position = pad


static func _terrain(name_: String) -> Mesh:
	if not _terrains.has(name_):
		var root: Node = (load("res://assets/solo/%s.glb" % name_) as PackedScene).instantiate()
		_terrains[name_] = (root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		root.free()
	return _terrains[name_]


func _stage(place: Dictionary) -> void:
	var body: String = str(place.get("body", ""))
	_powered = bool(place.get("motor", true))
	_manual = bool(place.get("manual", false)) and kind == "pouso"
	var key: String = body if PLACES.has(body) else "asteroide"
	if str(place.get("node", "")) == "marte_boreal":
		key = "polo"
	if body == "terra":
		key = "marte"
	var p: Array = PLACES[key]
	_air = p[4] != Color.BLACK
	_pad.visible = p[0] == ""
	_ground.position.y = 0.0 if p[0] != "" else -70.0
	_ground.mesh = _terrain(p[0] if p[0] != "" else "polo")
	var gm := _ground.material_override as ShaderMaterial
	gm.set_shader_parameter("tom", load("res://assets/solo/%s_cor.jpg" % p[1]))
	gm.set_shader_parameter("relevo", load("res://assets/solo/%s_nor.jpg" % p[1]))
	gm.set_shader_parameter("cor", p[2])
	gm.set_shader_parameter("cor2", p[3])
	gm.set_shader_parameter("passo", 0.11 if p[1] != "gelo" else 0.07)
	gm.set_shader_parameter("aspero", 0.8 if p[1] == "gelo" else 1.0)
	_sky.visible = _air
	_stars_3d.visible = not _air
	(_sky.material_override as ShaderMaterial).set_shader_parameter("baixo", p[4])
	(_sky.material_override as ShaderMaterial).set_shader_parameter("alto", p[5])
	_env.fog_enabled = _air
	_env.fog_light_color = p[4]
	_env.fog_density = 0.0016 if key != "venus" else 0.006
	_env.fog_sky_affect = 0.0
	_env.ambient_light_color = (p[4] as Color).lerp(Color.WHITE, 0.3) if _air else Color("9aa6c0")
	_env.ambient_light_energy = 0.5 if _air else 0.16
	_sun.light_energy = 1.7 if _air else 2.6
	_sun.light_color = Color("ffe9d2") if _air else Color("fff8ee")
	if _earth != null:
		_earth.queue_free()
		_earth = null
	if body == "lua":
		for b: Dictionary in (place["db"] as ContentDB).map.meta["bodies"]:
			if b["id"] == "terra":
				_earth = WorldModel.make(b)
				_earth.scale = Vector3.ONE * 90.0
				_earth.position = Vector3(-900, 950, -3000)
				_world.add_child(_earth)
	(_sheet.material_override as ShaderMaterial).set_shader_parameter("cor", (p[6] as Color).lightened(0.12))
	(_sheet.material_override as ShaderMaterial).set_shader_parameter("brilho", ShipModel.jet_color(_engine))
	_dust.color_ramp = _fade(Color(p[6], 0.42))
	_glow.light_color = ShipModel.jet_color(_engine)
	_ship.set_vacuum(0.0 if _air else 0.75)
	_rest_y = _size * 0.5 + 0.75
	_build_legs()
	_h = (TOP if _powered else TOP * 1.15) if kind == "pouso" else 0.0
	_v = -11.0 if _powered else -17.0
	_touch = -1.0
	_burn = 0.0
	_squash = 0.0
	_helped = false
	_open_at = 1.9
	_chute.visible = kind == "pouso" and not _powered
	if _manual:
		if _powered:
			_pilot.ask_landing(TOP)
		else:
			_pilot.ask_time("Abrir", Color("c4643a"))


func _rest() -> void:
	_dust.emitting = false


func _step(t: float, delta: float) -> void:
	if kind == "pouso":
		_descend(t, delta)
	else:
		_lift(t)
	_dress(t)
	_shoot(t)


## Velocidade de queda que ainda dá para frear a tempo.
func _glide(h: float) -> float:
	return 0.95 + sqrt(maxf(0.0, 2.0 * G * 0.85 * maxf(0.0, h - 1.0)))


func _descend(t: float, delta: float) -> void:
	if _touch >= 0.0:
		var s: float = t - _touch
		_squash = 0.30 * exp(-s * 3.2) * absf(sin(s * 7.0 + 0.5)) + 0.10 * (1.0 - exp(-s * 5.0))
		_burn = move_toward(_burn, 0.0, delta * 5.0)
		_pilot.tick(9.0, delta)
		return
	var want := false
	if _powered:
		var limit: float = _glide(_h)
		want = -_v > limit
		if _pilot.taken:
			var must: bool = -_v > limit * 1.12 + 1.3   # último instante: o computador assume
			_helped = _helped or must
			want = _pilot.holding or must
			if -_v < 0.7 + 0.12 * _h:   # não deixa a nave pairar nem subir
				want = false
		_burn = move_toward(_burn, 1.0 if want else 0.0, delta * 7.0)
		_v += (-G + G * 2.15 * _burn) * delta
		_pilot.show_descent(_h, -_v, maxf(SAFE, limit * 0.9))
		_pilot.tick(9.0, delta)
	else:
		_pilot.tick(_open_at - t, delta)
		var open: float = smoothstep(_open_at, _open_at + 1.1, t)
		var goal: float = lerpf(17.0, 6.2, open)
		if _h < 7.0:   # rajada curta de freio perto do chão, com os jatos de manobra
			goal = lerpf(1.3, 6.2, _h / 7.0)
		_v = move_toward(_v, -goal, delta * (16.0 if open > 0.0 else 4.0))
	_h += _v * delta
	if _h <= 0.0:
		_h = 0.0
		_touch = t
		if _powered:
			if _helped:
				_pilot.land(1, "Pousou com ajuda")
			elif -_v > SAFE:
				_pilot.land(2, "Bom pouso, um pouco forte")
			elif t > SLOW:
				_pilot.land(2, "Suave, mas devagar demais")
			else:
				_pilot.land(3, "Pouso perfeito!")
		_v = 0.0


func _lift(t: float) -> void:
	_burn = smoothstep(1.1, 1.6, t)
	var run: float = maxf(0.0, t - 1.7)
	_h = 0.75 * run * run * (1.0 + 0.12 * run)


func _dress(t: float) -> void:
	var wind: float = 1.0 if _air else 0.0
	var tail: float = _ship.push_dir(_engine)   # o motor em uso fica embaixo
	var sway := 0.0
	if kind == "pouso" and not _powered and _touch < 0.0:
		sway = 0.14 * sin(t * 1.5) * clampf(_h / 14.0, 0.0, 1.0) * smoothstep(_open_at, _open_at + 1.0, t)
	var y: float = _rest_y + _h - _squash
	_ship.basis = Basis(Vector3.BACK, sway) * Basis(Vector3.UP, 0.6) * Basis(Vector3.BACK, PI * 0.5 * tail)
	_ship.position = Vector3(sin(sway) * _size, y, 0)
	_ship.burn(_engine, _burn, _h + _rest_y - _size * 0.5)
	_ship.thrusters(0.9 if (not _powered and kind == "pouso" and _h < 7.0 and _touch < 0.0) or (kind == "pouso" and _touch < 0.0 and fmod(t, 1.7) < 0.16) else 0.0)
	_legs.position = _ship.position
	_legs.rotation = Vector3(0, 0.6, sway)
	var legs: float = 1.0 - smoothstep(20.0, 34.0, _h) if kind == "pouso" else 1.0 - smoothstep(9.0, 22.0, _h)
	_open_legs(legs)
	# O jato bate no chão e abre em leque.
	var close: float = clampf(1.0 - _h / 15.0, 0.0, 1.0)
	var power: float = _burn * close
	if not _powered and kind == "pouso":
		power = 0.5 * clampf(1.0 - _h / 5.0, 0.0, 1.0) * (1.0 if _touch < 0.0 else exp(-(t - _touch) * 2.5))
	elif _touch >= 0.0:
		power = maxf(power, 0.55 * exp(-(t - _touch) * 1.6))
	_sheet.visible = power > 0.01
	_sheet.position.y = 0.10
	var wide: float = 9.0 + 15.0 * close
	_sheet.scale = Vector3(wide, 1, wide)
	var dust := _sheet.material_override as ShaderMaterial
	dust.set_shader_parameter("forca", power)
	dust.set_shader_parameter("fogo", _burn * clampf(1.0 - _h / 6.0, 0.0, 1.0))
	_dust.emitting = power > 0.12
	_dust.emission_ring_inner_radius = 2.0
	_dust.emission_ring_radius = 6.0
	_dust.position.y = 0.4
	_dust.initial_velocity_min = 0.8
	_dust.initial_velocity_max = 2.6
	_dust.radial_accel_min = 7.0
	_dust.radial_accel_max = 15.0
	_dust.damping_min = 1.0
	_dust.damping_max = 3.0 * wind + 1.0
	_dust.scale_amount_min = 2.0
	_dust.scale_amount_max = 5.5
	_glow.light_energy = 5.0 * _burn
	_glow.position = Vector3(0, maxf(0.8, y - _size * 0.5 - 1.0), 0)
	if kind == "pouso" and not _powered:
		_hang(t, sway)


## O paraquedas prende no nariz da nave e balança junto; depois do toque, solta.
func _hang(t: float, sway: float) -> void:
	var open: float = smoothstep(_open_at, _open_at + 1.0, t)
	var stream: float = smoothstep(_open_at - 0.35, _open_at, t)
	var free: float = 0.0 if _touch < 0.0 else t - _touch
	var up: Vector3 = _ship.basis.x * _ship.push_dir(_engine)
	var nose: Vector3 = _ship.position + up * (_size * 0.5 - 0.05)
	var long: float = _size * 2.0
	var wide: float = _size * 0.95 * lerpf(0.10, 1.0 + 0.10 * sin(PI * open), open) * exp(-free * 0.5)
	_chute.visible = stream > 0.0 and free < 2.9
	_chute.position = nose + Vector3(free * free * 2.2 + free * 1.5, -free * free * 0.9, -free * 1.2)
	_chute.basis = Basis(Vector3.BACK, sway * 1.5 - 0.9 * smoothstep(0.0, 1.6, free) + 0.03 * sin(t * 4.0))
	_cloth.position = Vector3(0, long * stream, 0)
	_cloth.scale = Vector3(wide, _size * lerpf(1.5, 1.0, open) * exp(-free * 0.4), wide)
	var knot := Vector3(0, _size * 0.55, 0)
	for k in 20:
		var a: float = TAU * k / 20.0
		_stick(_lines[k], knot, _cloth.position + Vector3(sin(a) * wide, -0.02, cos(a) * wide), 0.012)
	_stick(_lines[20], Vector3.ZERO, knot, 0.035)
	_lines[20].visible = free <= 0.0


## Câmera: acompanha do alto, vendo o terreno; termina perto do chão, olhando para cima.
func _shoot(t: float) -> void:
	var k: float = smoothstep(0.0, 34.0, _h)
	var tall: float = _size * (1.9 if _powered or kind == "decolagem" else lerpf(4.2, 2.0, smoothstep(0.0, 1.6, t - _touch) if _touch >= 0.0 else 0.0))
	var d: float = _reach(_ship.span * 1.5, tall, lerpf(0.66, 0.52, k))
	var lift: float = lerpf(0.05, 0.36, k)
	if kind == "decolagem":
		lift = lerpf(0.05, -0.05, smoothstep(0.0, 30.0, _h))
	var turn: float = 0.35 + 0.05 * t
	var hub := Vector3(0, _rest_y + _h, 0)
	if kind == "pouso" and not _powered:
		hub.y += _size * 0.95 * (1.0 if _touch < 0.0 else 1.0 - smoothstep(0.0, 1.8, t - _touch))
	if kind == "decolagem":
		hub.y = _rest_y + _h * 0.86
	var eye: Vector3 = hub + Vector3(sin(turn) * cos(lift), sin(lift), cos(turn) * cos(lift)) * d
	eye.y = maxf(eye.y, 1.3)
	_cam.position = eye + _shake(0.05 * _burn * (1.0 - k))
	_cam.look_at(hub + Vector3(0, -_size * 0.12, 0))
	# Em tela em pé, sobe a nave para os instrumentos não cobrirem o jato.
	_cam.v_offset = -d * 0.16 if size.x < size.y and _pilot.visible else 0.0
