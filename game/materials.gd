extends RefCounted
## Gedeelde materialen en lettertypes voor de jachtlocatie en de tafel.

const SH := "res://game/shaders/"
static var _cache := {}
static var _noises := {}

static func _shader(name: String) -> Shader:
	return load(SH + name + ".gdshader")

static func noise_tex(key: String, freq: float, normal: bool, size := 256, fractal := true, bump := 1.0, ramp: Gradient = null) -> NoiseTexture2D:
	var k := "%s_%s_%s" % [key, freq, normal]
	if _noises.has(k):
		return _noises[k]
	var n := FastNoiseLite.new()
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM if fractal else FastNoiseLite.FRACTAL_NONE
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.noise = n
	t.width = size
	t.height = size
	t.seamless = true
	t.as_normal_map = normal
	t.bump_strength = bump
	if ramp != null:
		t.color_ramp = ramp
	_noises[k] = t
	return t

static func serif() -> Font:
	if not _cache.has("serif"):
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Book Antiqua", "Cambria", "Times New Roman", "serif"])
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		f.hinting = TextServer.HINTING_NONE
		f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		_cache["serif"] = f
	return _cache["serif"]

static func serif_bold() -> Font:
	if not _cache.has("serif_bold"):
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Book Antiqua", "Cambria", "Times New Roman", "serif"])
		f.font_weight = 700
		f.hinting = TextServer.HINTING_NONE
		f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		_cache["serif_bold"] = f
	return _cache["serif_bold"]

static func std(col: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

static func brass() -> StandardMaterial3D:
	if not _cache.has("brass"):
		var m := std(Color(0.90, 0.70, 0.34), 1.0, 1.0)
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.16, 0.16, 0.16))
		ramp.set_color(1, Color(0.50, 0.50, 0.50))
		m.roughness_texture = noise_tex("brass", 0.03, false, 256, true, 1.0, ramp)
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(1.4, 1.4, 1.4)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_cache["brass"] = m
	return _cache["brass"]

static func teak() -> ShaderMaterial:
	if not _cache.has("teak"):
		var m := ShaderMaterial.new()
		m.shader = _shader("teak")
		_cache["teak"] = m
	return _cache["teak"]

static func felt(col := Color(0.02, 0.19, 0.10)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("felt")
	m.set_shader_parameter("felt_color", col)
	return m

static func leather(col: Color, stitches := false, triplanar := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("leather")
	m.set_shader_parameter("leather_color", col)
	m.set_shader_parameter("stitches", stitches)
	m.set_shader_parameter("triplanar", triplanar)
	return m

static func wood(dark := Color(0.07, 0.03, 0.018), light := Color(0.19, 0.095, 0.05), axis := 0, across := 60.0, along := 4.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("wood")
	m.set_shader_parameter("wood_dark", dark)
	m.set_shader_parameter("wood_light", light)
	m.set_shader_parameter("grain_axis", axis)
	m.set_shader_parameter("across_scale", across)
	m.set_shader_parameter("along_scale", along)
	return m

static func white_paint() -> StandardMaterial3D:
	if not _cache.has("paint"):
		var m := std(Color(0.88, 0.89, 0.88), 0.22)
		m.clearcoat_enabled = true
		m.clearcoat = 0.8
		m.clearcoat_roughness = 0.1
		_cache["paint"] = m
	return _cache["paint"]

static func fabric(col: Color) -> StandardMaterial3D:
	var m := std(col, 0.95)
	m.normal_enabled = true
	m.normal_texture = noise_tex("fabric", 0.5, true, 256, false, 1.2)
	m.normal_scale = 0.5
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(7, 7, 7)
	m.rim_enabled = true
	m.rim = 0.25
	m.rim_tint = 0.7
	return m

static func glass(tint := Color(0.05, 0.09, 0.11, 0.35)) -> StandardMaterial3D:
	var m := std(tint, 0.05)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.0
	m.metallic_specular = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
