extends RefCounted
## PBR-materialen voor de omgeving, op basis van gefotografeerde textures (Poly Haven, CC0; zie
## assets/environment/LICENSE.txt). Valt terug op effen kleuren als een textuur ontbreekt.

const TEX := "res://assets/environment/textures/"
static var _cache := {}

static func _tex(set_id: String, kind: String) -> Texture2D:
	for k in [kind] + ({"diff": ["albedo"]}.get(kind, []) as Array):
		var p := "%s%s/%s_%s_2k.jpg" % [TEX, set_id, set_id, k]
		if ResourceLoader.exists(p):
			return load(p)
	return null

static func _hook() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and not _cache.has("_hooked"):
		_cache["_hooked"] = true
		tree.root.tree_exiting.connect(func(): _cache.clear(), CONNECT_ONE_SHOT)

## Standaardmateriaal uit een textuurset, objectruimte-triplanar (onze eigen meshes hebben geen nette UV's).
static func pbr(set_id: String, tint: Color, scale: float, rough_bias := 0.0, triplanar := true, key := "") -> StandardMaterial3D:
	var ck := key if key != "" else "%s_%s_%s_%s" % [set_id, tint, scale, rough_bias]
	if _cache.has(ck):
		return _cache[ck]
	_hook()
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	var a := _tex(set_id, "diff")
	if a != null:
		m.albedo_texture = a
	var n := _tex(set_id, "nor_gl")
	if n != null:
		m.normal_enabled = true
		m.normal_texture = n
		m.normal_scale = 1.0
	var r := _tex(set_id, "rough")
	if r != null:
		m.roughness_texture = r
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.roughness = 1.0 + rough_bias
	else:
		m.roughness = 0.6 + rough_bias
	m.uv1_triplanar = triplanar
	m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[ck] = m
	return m

static func teak_deck() -> ShaderMaterial:
	if _cache.has("teak_deck"):
		return _cache["teak_deck"]
	_hook()
	var m := ShaderMaterial.new()
	m.shader = load("res://game/shaders/teak.gdshader")
	m.set_shader_parameter("teak_albedo", _tex("teak_veneer", "diff"))
	m.set_shader_parameter("teak_normal", _tex("teak_veneer", "nor_gl"))
	m.set_shader_parameter("teak_rough", _tex("teak_veneer", "rough"))
	_cache["teak_deck"] = m
	return m

## Massief teak (meubels, trap, kist): geolied, zijdeglans.
static func teak(scale := 1.6) -> StandardMaterial3D:
	var m := pbr("teak_veneer", Color(0.60, 0.53, 0.43), scale, -0.25)
	return m

## Hoogglans gelakt mahonie (reling, deurlijsten, bar): kersen-/mahoniefineer met een dikke laklaag.
static func mahogany(scale := 1.2) -> StandardMaterial3D:
	var k := "mahogany_%s" % scale
	if _cache.has(k):
		return _cache[k]
	var m := pbr("lacquered_cherry_wood", Color(0.62, 0.36, 0.26), scale, -0.55, true, k)
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.08
	return m

static func linen(tint: Color, scale := 2.5) -> StandardMaterial3D:
	var m := pbr("rough_linen", tint, scale, 0.0)
	m.normal_scale = 0.8
	m.rim_enabled = true
	m.rim = 0.2
	m.rim_tint = 0.6
	return m

static func leather_white(tint := Color(1, 1, 1), scale := 2.0) -> StandardMaterial3D:
	var m := pbr("leather_white", tint, scale, -0.15)
	return m

static func velvet(tint: Color, scale := 3.0) -> StandardMaterial3D:
	var k := "velvet_%s" % tint
	if _cache.has(k):
		return _cache[k]
	var m := pbr("velour_velvet", tint, scale, 0.0, true, k)
	# de fotokleur van de velours (rood-bruin) niet vermenigvuldigen met de tint: anders wordt elk kussen bruin
	m.albedo_texture = null
	m.rim_enabled = true
	m.rim = 0.6
	m.rim_tint = 0.3
	return m

static func metal(col: Color, rough: float, key: String) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	_hook()
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 1.0
	m.roughness = rough
	m.metallic_specular = 0.5
	_cache[key] = m
	return m

## Gepolijst roestvrij staal (relingpalen, trapleuning, ijsemmer).
static func steel() -> StandardMaterial3D:
	return metal(Color(0.78, 0.79, 0.8), 0.16, "steel")

static func brass_polished() -> StandardMaterial3D:
	return metal(Color(0.93, 0.74, 0.42), 0.22, "brass_pol")

static func chrome() -> StandardMaterial3D:
	return metal(Color(0.9, 0.9, 0.92), 0.06, "chrome")

## Helder glas voor glazen en karaffen.
static func clear_glass(tint := Color(0.92, 0.95, 0.97, 0.16)) -> StandardMaterial3D:
	var k := "glass_%s" % tint
	if _cache.has(k):
		return _cache[k]
	_hook()
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.03
	m.metallic_specular = 1.0
	m.rim_enabled = true
	m.rim = 0.5
	m.rim_tint = 1.0
	# review 19-12: alleen voorvlakken; met CULL_DISABLED tekende de dubbele wand/voet alle achtervlakken
	# er nog eens doorheen (waaierige flikkering in close-up).
	m.cull_mode = BaseMaterial3D.CULL_BACK
	m.shadow_to_opacity = false
	_cache[k] = m
	return m

## Vloeistof in een glas (whisky, champagne, wijn...).
static func liquid(col: Color, glow := 0.15) -> StandardMaterial3D:
	var k := "liq_%s" % col
	if _cache.has(k):
		return _cache[k]
	_hook()
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.05
	m.emission_enabled = true
	m.emission = Color(col.r, col.g, col.b) * 0.6
	m.emission_energy_multiplier = glow
	_cache[k] = m
	return m

static func plain(col: Color, rough := 0.6, metallic := 0.0, key := "") -> StandardMaterial3D:
	var k := key if key != "" else "plain_%s_%s_%s" % [col, rough, metallic]
	if _cache.has(k):
		return _cache[k]
	_hook()
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	_cache[k] = m
	return m

static func emissive(col: Color, energy: float, key: String) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	_hook()
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.4
	_cache[key] = m
	return m
