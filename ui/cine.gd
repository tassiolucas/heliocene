class_name Cine extends Control
## Base das cenas de voo em tela cheia: palco 3D próprio, nave, câmera, legenda
## e o relógio que pode acelerar ou pular.

signal finished

var kind := ""
var clock := 0.0
var fast := false
var frozen := false              # capturas de tela
var skip_all := false

static var quality := 0          # 0 melhor … 2 leve, igual ao mapa

var _lag := 0.016                # tempo médio de quadro

var _view: SubViewport
var _picture: TextureRect
var _world: Node3D
var _cam: Camera3D
var _ship: ShipModel
var _env: Environment
var _sun: DirectionalLight3D
var _caption: Label
var _speed_button: Button
var _gain: Label                 # número grande no alto, como "+8 de água"
var _engine := ""
var _size := 6.0                 # comprimento da nave


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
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
	_world = Node3D.new()
	_view.add_child(_world)
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color.BLACK
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color("a9bbe0")
	var we := WorldEnvironment.new()
	we.environment = _env
	_world.add_child(we)
	_sun = DirectionalLight3D.new()
	_world.add_child(_sun)
	_cam = Camera3D.new()
	_cam.fov = 35.0
	_cam.near = 0.2
	_cam.far = 14000.0
	_world.add_child(_cam)
	_ship = ShipModel.new()
	_world.add_child(_ship)
	_build()
	_gain = Style.label("", 34, Style.SKY_WATER, 800)
	_gain.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	_gain.add_theme_constant_override("outline_size", 10)
	_gain.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_gain.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_gain.offset_top = 26
	_gain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gain)
	var bar := MarginContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for side in ["left", "right", "bottom"]:
		bar.add_theme_constant_override("margin_" + side, 18)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var h: HBoxContainer = Style.row(10)
	bar.add_child(h)
	_caption = Style.para("", 22, Style.SKY_INK, 750)
	_caption.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_caption.add_theme_constant_override("outline_size", 6)
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	h.add_child(_caption)
	_speed_button = Style.button("Acelerar", "", func() -> void: _set_fast(not fast))
	var skip: Button = Style.button("Pular", "ano", func() -> void:
		skip_all = true
		clock = 999.0)
	for b: Button in [_speed_button, skip]:
		b.size_flags_vertical = Control.SIZE_SHRINK_END
		h.add_child(b)


func _set_fast(on: bool) -> void:
	fast = on
	_speed_button.text = "Normal" if on else "Acelerar"


# ------------------------------------------------------------------ o que cada cena define
func _build() -> void:
	pass


func _stage(_place: Dictionary) -> void:
	pass


func _step(_t: float, _delta: float) -> void:
	pass


func total() -> float:
	return 4.0


# ------------------------------------------------------------------ tocar
## ids e tanks: como a nave estava; place: {"body", "node"}.
func play(p_kind: String, db: ContentDB, ids: PackedStringArray, tanks: int, engine_id: String, place: Dictionary, caption: String, opts: Dictionary = {}) -> void:
	if skip_all:
		return
	kind = p_kind
	_engine = engine_id
	_caption.text = caption
	_ship.build(db, ids, tanks)
	_size = _ship.length
	_ship.transform = Transform3D.IDENTITY
	_ship.visible = true
	_ship.burn("", 0.0)
	_ship.thrusters(0.0)
	_ship.scatter(0.0)
	_set_fast(false)
	_ship.deploy(1.0)
	_gain.text = ""
	place = place.duplicate()
	place["db"] = db
	place.merge(opts)
	_stage(place)
	clock = 0.0
	visible = true
	_fit()
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	modulate.a = 0.0
	_step(0.0, 0.0)
	await finished
	Som.fim_da_cena()
	visible = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_rest()


func _rest() -> void:
	pass


func _fit() -> void:
	var sharp: float = minf([1.5, 1.2, 0.9][quality], get_viewport().get_screen_transform().get_scale().x)
	_view.size = Vector2i((size * sharp).max(Vector2(16, 16)))


func _process(delta: float) -> void:
	if not visible or frozen:
		return
	_lag = lerpf(_lag, minf(delta, 0.2), 0.05)
	if _lag > 0.032 and clock > 1.2 and quality < 2 and int(Partidas.opcoes["qualidade"]) == 0:
		quality += 1   # o aparelho não acompanha: menos pixels, mesma cena
		_lag = 0.016
		_fit()
	var step: float = minf(delta, 0.05) * (3.0 if fast else 1.0)
	clock += step
	if clock >= total():
		modulate.a = 0.0
		finished.emit()
		return
	modulate.a = minf(smoothstep(0.0, 0.3, clock), 1.0 - smoothstep(total() - 0.3, total(), clock))
	_step(clock, step)


## Vai direto a um instante, para capturas de tela.
func freeze(t: float) -> void:
	frozen = true
	var x := 0.0
	while x < t:
		x += 0.03
		_step(x, 0.03)
	clock = t
	modulate.a = 1.0


func _shake(amount: float) -> Vector3:
	return Vector3(sin(clock * 71.0) + sin(clock * 43.0), sin(clock * 83.0) + sin(clock * 57.0), 0) * amount * 0.5


## Quanto a câmera precisa recuar para algo deste tamanho ocupar a fração `fill` da tela.
func _reach(across: float, up: float, fill: float) -> float:
	var half: float = tan(deg_to_rad(_cam.fov * 0.5))
	var aspect: float = maxf(0.3, size.x / maxf(1.0, size.y))
	return maxf(up / (2.0 * half), across / (2.0 * half * aspect)) / fill


func _soft_quad(size_: Vector2, add: bool) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size_
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
	m.albedo_texture = _puff()
	q.material = m
	var inst := MeshInstance3D.new()
	inst.mesh = q
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(inst)
	return inst


static func _puff() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


func _particles(amount: int, life: float, size_: float, sheet: String = "") -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	var q := QuadMesh.new()
	q.size = Vector2(size_, size_)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = load("res://assets/efeitos/%s.png" % sheet) if sheet != "" else _puff()
	if sheet != "":   # folha de 8 x 8 quadros, um por instante da vida da partícula
		m.particles_anim_h_frames = 8
		m.particles_anim_v_frames = 8
		m.particles_anim_loop = false
		m.billboard_keep_scale = true
		p.anim_speed_min = 1.0
		p.anim_speed_max = 1.0
		p.angle_min = -180.0
		p.angle_max = 180.0
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	_world.add_child(p)
	return p


func _fade(from: Color) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.12, 1.0])
	g.colors = PackedColorArray([Color(from, 0.0), from, Color(from, 0.0)])
	return g
