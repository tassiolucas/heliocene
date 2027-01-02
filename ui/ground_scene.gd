class_name GroundScene extends Cine
## O que acontece no chão, num terreno 3D com relevo, sombra e poeira: pouso,
## decolagem, extração de água e lançamento de peças da Terra.

const G := 2.9                   # queda, em unidades da cena
const TOP := 84.0                # altura em que a cena começa
## Terreno, solo, duas cores do chão, céu (baixo e alto; preto = sem ar) e poeira.
const PLACES := {
	"lua": ["lua", "po", Color("8f8b84"), Color("6b6762"), Color.BLACK, Color.BLACK, Color("a8a39a")],
	"mercurio": ["lua", "po", Color("85756a"), Color("5f534a"), Color.BLACK, Color.BLACK, Color("a08c78")],
	"marte": ["marte", "cascalho", Color("936049"), Color("663d2e"), Color("c99a78"), Color("86614e"), Color("c98659")],
	"polo": ["polo", "gelo", Color("97a2ad"), Color("837872"), Color("d2b8a4"), Color("8c776b"), Color("efe6de")],
	"asteroide": ["asteroide", "po", Color("7d776f"), Color("55504a"), Color.BLACK, Color.BLACK, Color("7f7a72")],
	"terra": ["marte", "po", Color("7d8263"), Color("5f5c45"), Color("b9d3ea"), Color("3f74b8"), Color("eef1f4")],
	"venus": ["", "po", Color("e8cf96"), Color("d6b36f"), Color("f0d79c"), Color("d9ae62"), Color("f3e2b4")],
}
const SUN := Vector3(-0.62, 0.42, 0.52)

var _powered := true
var _air := false
var _ambiente := "amb_cabine"    # som do lugar; sem ar, só o da cabine
var _h := TOP                    # altura acima do apoio
var _v := 0.0
var _touch := -1.0               # instante do toque
var _burn := 0.0
var _rest_y := 3.0
var _squash := 0.0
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
var _cloth: MeshInstance3D       # velame e cordas; a abertura é uma simulação de tecido
var _strap: MeshInstance3D
var _cords: BaseMaterial3D
var _sheet: MeshInstance3D
var _dust: CPUParticles3D
var _glow: OmniLight3D
var _db: ContentDB
var _ids: PackedStringArray
var _tanks_after := 0
var _gained := 0
var _tri: TriangleMesh           # terreno, para as rodas acharem o chão
var _rig: Node3D                 # perfuratriz
var _rover: Node3D
var _hose: Array[MeshInstance3D] = []
var _chips: CPUParticles3D
var _pad_earth: Node3D           # foguete e torre
var _rocket: Node3D
var _rocket_jet: ShaderMaterial
var _smoke: CPUParticles3D
var _trail: CPUParticles3D
static var _terrains: Dictionary = {}
static var _kits: Dictionary = {}


func total() -> float:
	match kind:
		"decolagem":
			return 7.4
		"extrair":
			return 10.0
		"lancar":
			return 8.6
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
	_dust = _particles(64, 2.2, 1.0, "poeira")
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
	_build_work()


func _build_chute() -> void:
	_chute = Node3D.new()
	_world.add_child(_chute)
	_cloth = _parts("paraquedas")["paraquedas"].duplicate()
	for i in _cloth.mesh.get_surface_count():
		var m: BaseMaterial3D = _cloth.mesh.surface_get_material(i).duplicate()
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.backlight_enabled = true
		m.backlight = Color(0.35, 0.33, 0.3)
		_cloth.set_surface_override_material(i, m)
		if m.resource_name == "corda":
			_cords = m
	_cloth.extra_cull_margin = 20.0
	_chute.add_child(_cloth)
	_strap = _rod(Color("d9dce4"))
	_chute.add_child(_strap)


## Malhas de uma peça da oficina, pelo nome de cada parte.
static func _parts(file: String) -> Dictionary:
	if not _kits.has(file):
		var out := {}
		var root: Node = (load("res://assets/nave/kit/%s.glb" % file) as PackedScene).instantiate()
		for m in root.find_children("*", "MeshInstance3D", true, false):
			out[str(m.name)] = m
		_kits[file] = out
	return _kits[file]


static func _kit(file: String) -> Node3D:
	return (load("res://assets/nave/kit/%s.glb" % file) as PackedScene).instantiate()


## Vareta de 1 de raio e 1 de altura, para `_stick`.
func _rod(color: Color) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 8
	cyl.rings = 1
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.6
	cyl.material = m
	var inst := MeshInstance3D.new()
	inst.mesh = cyl
	return inst


func _stick(node: MeshInstance3D, a: Vector3, b: Vector3, r: float) -> void:
	var y: Vector3 = b - a
	if y.length() < 0.001:
		return
	var x: Vector3 = y.cross(Vector3(0.13, 0.21, 1.0)).normalized()
	node.transform = Transform3D(Basis(x * r, y, x.cross(y).normalized() * r), (a + b) * 0.5)


## Estende uma malha de 1 de comprimento (+Y) de a até b, sem mudar a grossura.
func _span(node: Node3D, a: Vector3, b: Vector3, thick: float = 1.0) -> void:
	var y: Vector3 = b - a
	var x: Vector3 = y.cross(Vector3(0.13, 0.21, 1.0)).normalized()
	node.transform = Transform3D(Basis(x * thick, y, x.cross(y).normalized() * thick), a)


## Quatro pernas dobradas junto do casco; `_open_legs` as abre.
func _build_legs() -> void:
	for c in _legs.get_children():
		c.queue_free()
	_leg_parts.clear()
	var kit: Dictionary = _parts("perna")
	for i in 4:
		var arm := Node3D.new()
		arm.rotation.y = PI / 4.0 + PI / 2.0 * i
		_legs.add_child(arm)
		for n: String in ["camisa", "haste", "escora", "escora", "pe"]:
			arm.add_child((kit[n] as Node3D).duplicate())
		_leg_parts.append(arm)


func _open_legs(k: float) -> void:
	var out: float = maxf(2.3, _size * 0.40)
	var hip := Vector3(0.80, -_size * 0.5 + minf(2.3, _size * 0.40), 0)
	var low: float = -_rest_y + 0.10 + _squash
	var pad := Vector3(1.20, hip.y + 1.5, 0).lerp(Vector3(out, low, 0), k)
	pad.x += 0.5 * sin(k * PI)
	for arm in _leg_parts:
		_span(arm.get_child(0), hip, pad)
		_span(arm.get_child(1), hip, pad)
		_span(arm.get_child(2), hip + Vector3(-0.05, -0.8, 0.45), pad.lerp(hip, 0.30))
		_span(arm.get_child(3), hip + Vector3(-0.05, -0.8, -0.45), pad.lerp(hip, 0.30))
		(arm.get_child(4) as Node3D).position = pad


static func _terrain(name_: String) -> Mesh:
	if not _terrains.has(name_):
		var root: Node = (load("res://assets/solo/%s.glb" % name_) as PackedScene).instantiate()
		_terrains[name_] = (root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		root.free()
	return _terrains[name_]


func _place_key(place: Dictionary) -> String:
	if str(place.get("node", "")) == "marte_boreal":
		return "polo"
	var body: String = str(place.get("body", ""))
	return body if PLACES.has(body) else "asteroide"


func _stage(place: Dictionary) -> void:
	var body: String = str(place.get("body", ""))
	_powered = bool(place.get("motor", true))
	var key: String = _place_key(place)
	var p: Array = PLACES[key]
	_air = p[4] != Color.BLACK
	_ambiente = {"marte": "amb_marte", "polo": "amb_marte", "venus": "amb_venus", "terra": "amb_terra"}.get(key, "amb_cabine")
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
	_dust.color_ramp = _fade(Color((p[6] as Color).lightened(0.35), 0.62))
	_glow.light_color = ShipModel.jet_color(_engine) if kind != "lancar" else Color("ffb35c")
	_glow.omni_range = 18.0
	_ship.set_vacuum(0.0 if _air else 0.75)
	_rest_y = _size * 0.5 + 0.75
	_build_legs()
	_legs.visible = kind != "lancar"
	_ship.visible = kind != "lancar"
	_h = (TOP if _powered else TOP * 1.15) if kind == "pouso" else 0.0
	_v = -11.0 if _powered else -17.0
	_touch = -1.0
	_burn = 0.0
	_squash = 0.0
	_open_at = 1.9
	_chute.visible = kind == "pouso" and not _powered
	_stage_work(place)


func _rest() -> void:
	_dust.emitting = false


func _step(t: float, delta: float) -> void:
	Som.continuo(_ambiente, 1.0)
	Som.gatilho("lancamento", kind == "lancar" and t > 0.02)
	Som.gatilho("paineis", kind == "extrair" and t > 0.2)
	Som.gatilho("ganho", kind == "extrair" and t > 7.6)
	Som.gatilho("paraquedas", kind == "pouso" and not _powered and t > _open_at - 0.35)
	match kind:
		"pouso":
			_descend(t, delta)
		"decolagem":
			_lift(t)
		"lancar":
			_launch(t)
			return
		"extrair":
			_mine(t, delta)
	_dress(t)
	Som.motor(_engine, _burn, not _air)
	Som.gatilho("toque_solo" + ("" if _air else "_casco"), kind == "pouso" and _touch >= 0.0)
	_shoot(t)


## Velocidade de queda que ainda dá para frear a tempo.
func _glide(h: float) -> float:
	return 0.95 + sqrt(maxf(0.0, 2.0 * G * 0.85 * maxf(0.0, h - 1.0)))


func _descend(t: float, delta: float) -> void:
	if _touch >= 0.0:
		var s: float = t - _touch
		_squash = 0.30 * exp(-s * 3.2) * absf(sin(s * 7.0 + 0.5)) + 0.10 * (1.0 - exp(-s * 5.0))
		_burn = move_toward(_burn, 0.0, delta * 5.0)
		return
	if _powered:
		var want: bool = -_v > _glide(_h)
		_burn = move_toward(_burn, 1.0 if want else 0.0, delta * 7.0)
		_v += (-G + G * 2.15 * _burn) * delta
	else:
		var open: float = smoothstep(_open_at, _open_at + 1.1, t)
		var goal: float = lerpf(17.0, 6.2, open)
		if _h < 7.0:   # rajada curta de freio perto do chão, com os jatos de manobra
			goal = lerpf(1.3, 6.2, _h / 7.0)
		_v = move_toward(_v, -goal, delta * (16.0 if open > 0.0 else 4.0))
	_h += _v * delta
	if _h <= 0.0:
		_h = 0.0
		_touch = t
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
	_dust.scale_amount_min = 2.4
	_dust.scale_amount_max = 5.0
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
	_chute.visible = stream > 0.0 and free < 2.9
	_chute.position = nose + Vector3(free * free * 1.4 + free * 1.2, -free * free * 0.75, -free * 1.2)
	_chute.basis = Basis(Vector3.BACK, sway * 1.5 - 0.7 * smoothstep(0.0, 1.8, free) + 0.03 * sin(t * 4.0))
	var strap: float = _size * 0.35 * stream
	_cloth.position = Vector3(0, strap, 0)
	_cloth.scale = Vector3.ONE * _size * 0.74 * maxf(0.05, stream)
	_stick(_strap, Vector3.ZERO, Vector3(0, strap, 0), 0.04)
	_strap.visible = free <= 0.0 and stream > 0.0
	# Quadros 0 a 9 da simulação: o pano abrindo; 10 a 17: murchando depois do toque.
	# Cordas frouxas virariam um novelo: somem assim que a carga acaba.
	_cords.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if free > 0.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	_cords.albedo_color.a = clampf(1.0 - free * 3.0, 0.0, 1.0)
	var pose: float = 9.0 * open if free <= 0.0 else minf(17.0, 9.0 + free * 3.6)
	var low: int = mini(16, int(pose))
	for i in _cloth.get_blend_shape_count():
		_cloth.set_blend_shape_value(i, 1.0 - (pose - low) if i == low else (pose - low if i == low + 1 else 0.0))


## Câmera: acompanha do alto, vendo o terreno; termina perto do chão, olhando para cima.
func _shoot(t: float) -> void:
	if kind == "extrair":
		_shoot_work(t)
		return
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


# ------------------------------------------------------------------ extração e lançamento
func _build_work() -> void:
	_rig = _kit("perfuratriz")
	_world.add_child(_rig)
	_rover = _kit("robo_minerador")
	_world.add_child(_rover)
	for i in 14:
		var h: MeshInstance3D = _rod(Color("2b2f38") if i % 7 != 3 else Color("d9772b"))
		_world.add_child(h)
		_hose.append(h)
	_chips = _particles(60, 1.1, 0.16)
	_chips.gravity = Vector3(0, -3.4, 0)
	_chips.direction = Vector3.UP
	_chips.spread = 34.0
	_chips.initial_velocity_min = 1.6
	_chips.initial_velocity_max = 3.6
	_pad_earth = _kit("foguete")
	_pad_earth.rotation.z = PI / 2.0
	_pad_earth.position.y = 1.7
	_world.add_child(_pad_earth)
	_rocket = _pad_earth.get_node("foguete")
	_rocket_jet = ShipModel.jet(_rocket, Vector3(-0.45, 0, 0), Vector3(-1, 0, 0), 1.0, 13.0, Color("ff9a3d"))
	_smoke = _particles(60, 3.4, 1.0, "poeira")
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_smoke.emission_ring_axis = Vector3.UP
	_smoke.emission_ring_height = 0.6
	_smoke.emission_ring_radius = 3.4
	_smoke.emission_ring_inner_radius = 0.8
	_smoke.position.y = 1.0
	_smoke.direction = Vector3.UP
	_smoke.spread = 60.0
	_smoke.initial_velocity_min = 0.5
	_smoke.initial_velocity_max = 2.4
	_smoke.radial_accel_min = 5.0
	_smoke.radial_accel_max = 12.0
	_smoke.damping_min = 1.5
	_smoke.damping_max = 3.0
	_smoke.gravity = Vector3(0, 0.5, 0)
	_smoke.scale_amount_min = 5.0
	_smoke.scale_amount_max = 10.0
	_smoke.color_ramp = _fade(Color(1, 1, 1, 0.8))
	_trail = _particles(48, 2.4, 1.0, "poeira")
	_trail.direction = Vector3.DOWN
	_trail.spread = 8.0
	_trail.gravity = Vector3.ZERO
	_trail.initial_velocity_min = 5.0
	_trail.initial_velocity_max = 9.0
	_trail.damping_min = 3.0
	_trail.damping_max = 5.0
	_trail.scale_amount_min = 2.4
	_trail.scale_amount_max = 5.0
	_trail.color_ramp = _fade(Color(1, 1, 1, 0.6))


func _stage_work(place: Dictionary) -> void:
	_db = place["db"]
	_ids = PackedStringArray(place.get("pecas", []))
	_gained = int(place.get("ganho", 0))
	_tanks_after = int(place.get("depois", -1))
	var dig: bool = kind == "extrair"
	var robot: bool = _ids.has("robo_minerador")
	_rig.visible = dig and not robot
	_rover.visible = dig and robot
	for h in _hose:
		h.visible = dig and not robot
	_pad_earth.visible = kind == "lancar"
	_chips.emitting = false
	_smoke.emitting = false
	_trail.emitting = false
	var dust: Color = PLACES[_place_key(place)][6]
	_chips.color_ramp = _fade(dust.lightened(0.25))
	if dig:
		_tri = _ground.mesh.generate_triangle_mesh()
		var own: Node3D = _ship.piece("robo_minerador")
		if own != null:   # o robô desceu da nave
			own.visible = false
	if kind == "pouso" or kind == "decolagem":
		_ship.deploy(0.0)


## Altura do chão, para as rodas e a sonda.
func _floor(x: float, z: float) -> float:
	var hit: Dictionary = _tri.intersect_segment(Vector3(x, 30, z), Vector3(x, -30, z)) if _tri != null else {}
	return (hit["position"] as Vector3).y + _ground.position.y if hit.has("position") else 0.0


func _mine(t: float, delta: float) -> void:
	_ship.deploy(smoothstep(0.2, 2.4, t))
	var work: float = smoothstep(2.4, 2.9, t) * (1.0 - smoothstep(7.4, 7.9, t))
	var spot := Vector3(5.0, 0, 2.4)
	if _rover.visible:
		# Vai até o ponto, escava andando devagar e volta de ré.
		var go: float = smoothstep(0.3, 2.7, t) * 5.2 + clampf((t - 2.7) / 4.8, 0.0, 1.0) * 1.5 - smoothstep(7.6, 9.8, t) * 4.6
		var x: float = 2.4 + go
		var y: float = _floor(x, 3.0)
		var tilt: float = atan2(_floor(x + 0.6, 3.0) - _floor(x - 0.6, 3.0), 1.2)
		_rover.transform = Transform3D(Basis(Vector3.BACK, tilt), Vector3(x, y + 0.60, 3.0))
		for i in 6:
			(_rover.get_node("roda_%d" % i) as Node3D).rotation.z = -go / 0.25
		var down: float = smoothstep(2.5, 3.2, t) * (1.0 - smoothstep(7.3, 7.8, t))
		for arm: Array in [["braco_f", "tambor_f", -1.0], ["braco_t", "tambor_t", 1.0]]:
			var b := _rover.find_child(arm[0], true, false) as Node3D
			b.rotation.z = float(arm[2]) * lerpf(-0.45, 0.62, down)
			(_rover.find_child(arm[1], true, false) as Node3D).rotation.z -= float(arm[2]) * -9.0 * work * delta
		(_rover.find_child("mastro", true, false) as Node3D).rotation.y = 0.5 * sin(t * 1.1)
		spot = Vector3(x + 1.25, y, 3.0)
	else:
		spot.y = _floor(spot.x, spot.z)
		var up: float = smoothstep(0.3, 1.9, t)
		_rig.transform = Transform3D(Basis.from_scale(Vector3(lerpf(0.55, 1.0, up), maxf(0.05, up), lerpf(0.55, 1.0, up))), spot)
		var head := _rig.find_child("cabeca", true, false) as Node3D
		head.position.y = 2.45 - 1.75 * smoothstep(2.4, 7.4, t) + 0.02 * sin(t * 40.0) * work
		(_rig.find_child("trado", true, false) as Node3D).rotation.y -= 11.0 * work * delta
		# Mangueira da sonda até a nave, com uma barriga no meio.
		var a: Vector3 = spot + Vector3(-0.2, 0.25, -0.1)
		var b := Vector3(0.85, _rest_y - _size * 0.22, 0.35)
		var laid: float = smoothstep(1.4, 2.4, t)
		var last: Vector3 = a
		for i in _hose.size():
			var k: float = float(i + 1) / _hose.size()
			var p: Vector3 = a.lerp(b, k)
			p.y = maxf(0.10, lerpf(a.y, b.y, pow(k, 3.0)) + 0.03 * sin(k * 16.0 - t * 9.0) * work)
			_stick(_hose[i], last, p, 0.055)
			_hose[i].visible = k <= laid
			last = p
	_dust.color_ramp = _fade(Color((_dust.color_ramp as Gradient).colors[1], 0.5))
	_chips.position = spot + Vector3(0, 0.15, 0)
	_chips.emitting = work > 0.4
	_gain.text = "" if t < 2.6 else "+%d de água" % roundi(_gained * smoothstep(2.6, 7.6, t))
	_gain.scale = Vector2.ONE * (1.0 + 0.18 * exp(-maxf(0.0, t - 7.6) * 5.0) * float(t > 7.6))
	_gain.pivot_offset = _gain.size * 0.5
	if t > 7.4 and _tanks_after >= 0:   # os tanques cheios aparecem, se couberem sem mudar a nave de lugar
		var before: float = _ship.length
		_ship.build(_db, _ids, _tanks_after)
		if absf(_ship.length - before) > 0.01:
			_ship.build(_db, _ids, 0)
		var own: Node3D = _ship.piece("robo_minerador")
		if own != null:
			own.visible = false
		_tanks_after = -1
	_work_at = spot
	_work = work
	Som.continuo("escavacao" + ("" if _air else "_casco"), work)


var _work := 0.0
var _work_at := Vector3.ZERO


func _shoot_work(t: float) -> void:
	# Nuvem de pó no ponto da escavação.
	_dust.position = _work_at + Vector3(0, 0.3, 0)
	_dust.emission_ring_radius = 0.7
	_dust.emission_ring_inner_radius = 0.1
	_dust.radial_accel_min = 0.6
	_dust.radial_accel_max = 1.8
	_dust.scale_amount_min = 1.2
	_dust.scale_amount_max = 2.8
	_dust.emitting = _work > 0.4
	var hub := Vector3(3.1, _rest_y * 0.72, 1.4)
	var d: float = _reach(10.5, _size * 1.45, 0.86)
	if _size > 6.0:   # nave alta: começa nela inteira e chega perto de quem trabalha
		var near: float = smoothstep(1.2, 4.2, t) * (1.0 - smoothstep(7.6, 9.8, t))
		hub = hub.lerp(Vector3(_work_at.x - 1.6, 1.9, 2.2), near)
		d = lerpf(d, _reach(8.5, 6.4, 0.9), near)
	var turn: float = lerpf(0.10, 0.62, smoothstep(0.0, total(), t))
	var lift: float = lerpf(0.20, 0.09, smoothstep(0.0, 5.0, t))
	_cam.position = hub + Vector3(sin(turn) * cos(lift), sin(lift), cos(turn) * cos(lift)) * d
	_cam.position.y = maxf(_cam.position.y, 1.2)
	_cam.look_at(hub)


## Foguete leva uma peça da Terra até a base em órbita.
func _launch(t: float) -> void:
	const HOUR := 1.7
	var fire: float = smoothstep(HOUR - 0.4, HOUR, t)
	var run: float = maxf(0.0, t - HOUR - 0.5)
	var up: float = 0.62 * run * run * (1.0 + 0.16 * run)
	_rocket.position.x = up
	for m: ShaderMaterial in [_rocket_jet, _rocket_jet.get_meta("miolo")]:
		m.set_shader_parameter("forca", fire * (2.4 + 0.2 * sin(t * 60.0)))
		m.set_shader_parameter("vacuo", 0.0)
		m.set_shader_parameter("corte", (up + 1.6) / 13.0 / (0.55 if m != _rocket_jet else 1.0))
	for i in 2:   # os braços da torre recuam
		(_pad_earth.get_node("braco_%d" % i) as Node3D).rotation.x = -1.35 * smoothstep(0.5 + 0.25 * i, 1.5 + 0.25 * i, t)
	_sheet.visible = false
	_dust.emitting = false
	_smoke.emitting = fire > 0.3 and up < 22.0
	_trail.emitting = fire > 0.5
	_trail.position = Vector3(0, up - 5.5, 0)   # a fumaça nasce no fim da chama
	_glow.light_energy = 9.0 * fire
	_glow.omni_range = 26.0
	_glow.position = Vector3(0, maxf(1.5, up + 0.2), 1.0)
	var hub := Vector3(1.2, 7.6 + up * 0.94, 0)
	var d: float = _reach(8.0, 17.5, 0.88)
	var turn: float = 0.75 - 0.03 * t
	_cam.position = Vector3(sin(turn) * d + 1.2, 2.2 + up * 0.72, cos(turn) * d) + _shake(0.10 * fire * exp(-run * 0.5))
	_cam.look_at(hub)
