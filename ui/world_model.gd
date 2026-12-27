class_name WorldModel extends RefCounted
## Um mundo em 3D com raio 1: esfera com textura ou rocha, ar e brilho.
## Usado pelo mapa e pela viagem orbital.

const GLOW := {"terra": Color(0.3, 0.6, 1.0), "venus": Color(1.0, 0.75, 0.35), "marte": Color(1.0, 0.45, 0.25), "jupiter": Color(0.95, 0.7, 0.45)}


## O primeiro filho é o corpo, que gira; o ar não precisa girar.
static func make(b: Dictionary) -> Node3D:
	var id: String = str(b["id"])
	var root := Node3D.new()
	var mesh := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.roughness = 1.0
	mat.metallic_specular = 0.15
	if b.has("shape"):
		mesh.mesh = load("res://assets/rochas/%s.obj" % b["shape"])
		mat.albedo_color = (MapView.CLASS_COLORS.get(str(b.get("class", "")), Color.GRAY) as Color).lerp(Color("a39b90"), 0.35)
		mat.albedo_texture = load("res://assets/mundos/fobos.jpg")
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3.ONE * 0.6
	else:
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		sphere.radial_segments = 64
		sphere.rings = 32
		mesh.mesh = sphere
		if b.has("tex"):
			mat.albedo_texture = load("res://assets/mundos/%s.jpg" % b["tex"])
	mesh.material_override = mat
	mesh.rotation.z = 0.2
	root.add_child(mesh)
	if id == "sol":
		var fire := ShaderMaterial.new()
		fire.shader = load("res://ui/sol.gdshader")
		mesh.material_override = fire
		root.add_child(_halo(6.5, Color(1.0, 0.62, 0.2, 0.85)))
	elif GLOW.has(id):
		var air := MeshInstance3D.new()
		air.mesh = mesh.mesh
		air.scale = Vector3.ONE * 1.045
		var am := ShaderMaterial.new()
		am.shader = load("res://ui/atmosfera.gdshader")
		am.set_shader_parameter("cor", GLOW[id])
		air.material_override = am
		root.add_child(air)
	return root


static func _halo(size: float, color: Color) -> MeshInstance3D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.28, 0.45, 1.0])
	grad.colors = PackedColorArray([color, Color(color, 0.55), Color(color, 0.16), Color(color, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = tex
	quad.material = mat
	var inst := MeshInstance3D.new()
	inst.mesh = quad
	return inst


## Estrelas como pontos numa esfera distante, sempre voltados para a câmera.
static func stars(back: Color) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	quad.material = mat
	mm.mesh = quad
	mm.instance_count = 2600
	for i in mm.instance_count:
		var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var glow: float = pow(rng.randf(), 4.0)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * lerpf(0.55, 1.5, glow)), d * 430.0))
		var tint: Color = Color("ffd9b0").lerp(Color("b9d2ff"), rng.randf())
		mm.set_instance_color(i, back.lerp(tint, lerpf(0.22, 1.0, glow)))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	return inst
