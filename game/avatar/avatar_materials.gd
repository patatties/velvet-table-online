extends RefCounted
## Materialen voor personages: huid (met subsurface), stof (shader), satijn, haar, leer, metaal, glas, ogen.

const CLOTH_SHADER := "res://game/shaders/avatar_cloth.gdshader"
static var _cloth_shader: Shader = null

static func _shader() -> Shader:
	if _cloth_shader == null:
		_cloth_shader = load(CLOTH_SHADER)
	return _cloth_shader

static func skin(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.52
	m.metallic_specular = 0.45
	m.subsurf_scatter_enabled = true
	m.subsurf_scatter_strength = 0.35
	m.subsurf_scatter_skin_mode = true
	m.rim_enabled = true
	m.rim = 0.25
	m.rim_tint = 0.6
	return m

static func cloth(col: Color, kind := 0, weave := 700.0, sheen := 0.3) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader()
	m.set_shader_parameter("cloth_color", col)
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("weave_scale", weave)
	m.set_shader_parameter("sheen_amount", sheen)
	return m

static func satin(col: Color) -> ShaderMaterial:
	return cloth(col, 2, 700.0, 0.55)

static func shirt(col := Color(0.88, 0.87, 0.84)) -> ShaderMaterial:
	return cloth(col, 3, 900.0, 0.2)

static func hair(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.42
	m.metallic_specular = 0.7
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.4
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func leather(col: Color, gloss := 0.25) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = gloss
	m.metallic_specular = 0.8
	m.clearcoat_enabled = true
	m.clearcoat = 0.7
	m.clearcoat_roughness = 0.12
	return m

static func metal(col: Color, rough := 0.22) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 1.0
	m.roughness = rough
	return m

static func lens() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.6, 0.65, 0.12)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.04
	m.metallic_specular = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func plain(col: Color, rough := 0.5, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	return m

static func eye_white() -> StandardMaterial3D:
	var m := plain(Color(0.9, 0.88, 0.85), 0.18)
	m.metallic_specular = 0.9
	return m

static func iris(col: Color) -> StandardMaterial3D:
	var m := plain(col, 0.25)
	m.metallic_specular = 0.9
	return m
