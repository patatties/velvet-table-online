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

# ------------------------------------------------------------------ PKR-terras (Seaside Terrace, WP4)

## Teal-vilt voor de terrasstage (PKR-achtig): #2F8080. De overige stages houden hun donkergroene vilt.
const TERRACE_FELT := Color(0.184, 0.502, 0.502)

static func terrace_felt_color() -> Color:
	return TERRACE_FELT

## Donker, mat gelakt hout voor de tafelzijde, tafelvoet en het dienblad (PKR-terras).
static func terrace_table_wood() -> StandardMaterial3D:
	return pbr("teak_veneer", Color(0.16, 0.10, 0.07), 1.4, -0.1, true, "terrace_table_wood")

## Donkere houten tafelrand met een zachte glans (PKR: donker hout, geen rood leer).
static func terrace_table_rail() -> StandardMaterial3D:
	return pbr("teak_veneer", Color(0.075, 0.052, 0.04), 1.2, -0.32, true, "terrace_table_rail")

## Zilveren trim (biezen, binnenring, fichebakstrip) in plaats van messing.
static func terrace_table_trim() -> StandardMaterial3D:
	return metal(Color(0.82, 0.84, 0.86), 0.18, "terrace_silver")

## Groen kussenleer voor de stoelen (PKR: groene kussens op een houten frame).
static func terrace_chair_cushion() -> ShaderMaterial:
	if _cache.has("terrace_chair_cushion"):
		return _cache["terrace_chair_cushion"]
	_hook()
	var m := ShaderMaterial.new()
	m.shader = load("res://game/shaders/leather.gdshader")
	m.set_shader_parameter("leather_color", Color(0.04, 0.28, 0.17))
	m.set_shader_parameter("stitches", true)
	m.set_shader_parameter("stitch_v", Vector2(0.12, 0.88))
	m.set_shader_parameter("stitch_density", 14.0)
	m.set_shader_parameter("thread_color", Color(0.72, 0.66, 0.46))
	_cache["terrace_chair_cushion"] = m
	return m

## Warm houten stoelframe (teakhout).
static func terrace_chair_frame() -> StandardMaterial3D:
	return pbr("teak_veneer", Color(0.48, 0.31, 0.19), 2.2, 0.02, true, "terrace_chair_frame")

## Bewerkte zandkleurige steen (balustrade, vloer, plint). Fijne ruwe korrel via procedurele normaal.
static func sandstone(tint := Color(0.80, 0.73, 0.60), key := "terrace_sandstone", rough := 0.88) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	_hook()
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	m.metallic_specular = 0.32
	var n := FastNoiseLite.new()
	n.frequency = 0.09
	n.fractal_octaves = 4
	var nt := NoiseTexture2D.new()
	nt.noise = n
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 1.2
	m.normal_enabled = true
	m.normal_texture = nt
	m.normal_scale = 0.45
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.5, 0.5, 0.5)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = m
	return m

## Terracotta (planters, vloerband, dakpannen).
static func terracotta(tint := Color(0.68, 0.33, 0.19), key := "terrace_terracotta", rough := 0.78) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	_hook()
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	m.metallic_specular = 0.3
	var n := FastNoiseLite.new()
	n.frequency = 0.16
	n.fractal_octaves = 3
	var nt := NoiseTexture2D.new()
	nt.noise = n
	nt.width = 128
	nt.height = 128
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 0.8
	m.normal_enabled = true
	m.normal_texture = nt
	m.normal_scale = 0.4
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(1.0, 1.0, 1.0)
	_cache[key] = m
	return m

## Palmblad: dubbelzijdig, licht doorschijnend groen (geen schaduw op de bladen zelf).
static func palm_leaf() -> StandardMaterial3D:
	if _cache.has("terrace_palm_leaf"):
		return _cache["terrace_palm_leaf"]
	_hook()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.18, 0.42, 0.15)
	m.roughness = 0.62
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.backlight_enabled = true
	m.backlight = Color(0.42, 0.58, 0.22)
	m.rim_enabled = true
	m.rim = 0.2
	m.rim_tint = 0.4
	_cache["terrace_palm_leaf"] = m
	return m

## Palmstam (ringschors).
static func palm_trunk() -> StandardMaterial3D:
	return pbr("teak_veneer", Color(0.78, 0.64, 0.46), 2.0, 0.28, true, "terrace_palm_trunk")

## Houten vlonder rond het terras: warm teakhout met fijne nerf (foto-PBR, triplanaal; geen fijne planklijnen die op
## afstand gaan zinderen in de schaduw van de balustrade).
static func terrace_deck() -> StandardMaterial3D:
	var k := "terrace_deck_wood"
	if _cache.has(k):
		return _cache[k]
	_hook()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.26, 0.145, 0.08)
	m.roughness = 0.82
	m.metallic_specular = 0.3
	var n := FastNoiseLite.new()
	n.frequency = 0.12
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	var nt := NoiseTexture2D.new()
	nt.noise = n
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 1.4
	m.normal_enabled = true
	m.normal_texture = nt
	m.normal_scale = 0.5
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.6, 0.6, 0.6)
	_cache[k] = m
	return m

## Witte stuc (villa's op de achtergrond) en mediterraan dakgroen/donkergroen.
static func stucco() -> StandardMaterial3D:
	return plain(Color(0.92, 0.89, 0.82), 0.82, 0.0, "terrace_stucco")

static func shrub_green() -> StandardMaterial3D:
	return plain(Color(0.12, 0.30, 0.12), 0.78, 0.0, "terrace_shrub")

# ------------------------------------------------------------------ PKR-terras WP4-uitbreiding (zwembad, hut, parasols, bloemen, dakpannen)

## Zwembadwater: helder turkoois, licht doorschijnend, fijne rimpeling via procedurele normale kaart.
## (Eigen eenvoudig materiaal: de zeeshader heeft golflengten van meters en is voor een bad van 2 m te grof.)
static func pool_water() -> StandardMaterial3D:
	if _cache.has("terrace_pool_water"):
		return _cache["terrace_pool_water"]
	_hook()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.0, 0.44, 0.74, 0.96)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.10
	m.metallic = 0.05
	m.metallic_specular = 0.7
	m.emission_enabled = true
	m.emission = Color(0.0, 0.14, 0.28)
	m.emission_energy_multiplier = 0.45
	var n := FastNoiseLite.new()
	n.frequency = 0.22
	n.fractal_octaves = 3
	var nt := NoiseTexture2D.new()
	nt.noise = n
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 1.0
	m.normal_enabled = true
	m.normal_texture = nt
	m.normal_scale = 0.55
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.9, 0.9, 0.9)
	_cache["terrace_pool_water"] = m
	return m

## Zwembadtegel (licht aqua-wit met fijne mozaïekkorrel). `tint`/`key` voor de donkere sierband.
static func pool_tile(tint := Color(0.80, 0.95, 0.94), key := "terrace_pool_tile", rough := 0.34) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	_hook()
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	m.metallic_specular = 0.45
	# mozaïek: alleen een fijne reliëfruis (geen grauwe albedotekstuur, de tegel moet helder aqua-wit blijven)
	var n2 := FastNoiseLite.new()
	n2.frequency = 0.5
	n2.fractal_octaves = 2
	var nt2 := NoiseTexture2D.new()
	nt2.noise = n2
	nt2.width = 128
	nt2.height = 128
	nt2.seamless = true
	nt2.as_normal_map = true
	nt2.bump_strength = 0.6
	m.normal_enabled = true
	m.normal_texture = nt2
	m.normal_scale = 0.3
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(2.4, 2.4, 2.4)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = m
	return m

## Riet (hutdak, tiki-parasol): goudbruine strohalmen met fijne strepen (procedurele textuur) en ruwe oppervlakte.
static func thatch() -> StandardMaterial3D:
	if _cache.has("terrace_thatch"):
		return _cache["terrace_thatch"]
	_hook()
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 717
	var cols: Array = []
	for x in 128:
		cols.append(rng.randf_range(0.78, 1.08) * (0.86 if x % 3 == 0 else 1.0))
	for y in 128:
		var row := 0.82 + 0.18 * float(int(y / 7) % 2)
		for x in 128:
			var v: float = cols[x] * row * rng.randf_range(0.90, 1.05)
			var c := Color(0.74 * v, 0.56 * v, 0.27 * v)
			img.set_pixel(x, y, c)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.98, 0.95, 0.88)
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.92
	m.metallic_specular = 0.15
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(1.4, 1.4, 1.4)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache["terrace_thatch"] = m
	return m

## Parasoldoek: mat katoen, licht doorschijnend van onderen (zon schijnt erdoor), dubbelzijdig.
static func parasol_fabric(tint := Color(0.28, 0.45, 0.26), key := "terrace_parasol_green") -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	_hook()
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = 0.86
	m.metallic_specular = 0.12
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.backlight_enabled = true
	m.backlight = Color(0.62, 0.56, 0.36)
	m.rim_enabled = true
	m.rim = 0.12
	m.rim_tint = 0.5
	_cache[key] = m
	return m

## Bamboe (hutpalen, bar): warm gelig hout met fijne knoopringen.
static func bamboo() -> StandardMaterial3D:
	return pbr("teak_veneer", Color(0.86, 0.70, 0.38), 3.4, 0.06, true, "terrace_bamboo")

## Oranjerode dakpannen: heldere terracotta met verticale pannenrijen en horizontale overlappen (procedureel).
## Ons dak heeft UV = (x, z) in meters, dus de textuur herhaalt netjes per meter.
static func roof_tiles() -> StandardMaterial3D:
	if _cache.has("terrace_roof_tiles"):
		return _cache["terrace_roof_tiles"]
	_hook()
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		var row := float(int(y / 6) % 2) * 6.0
		for x in 64:
			var sx := (x + int(row)) % 8
			var ridge := 1.0 if sx in [0, 1] else (0.94 if sx in [2, 3] else (0.78 if sx in [4, 5] else (0.62 if sx in [6, 7] else 1.0)))
			var groove := 0.86 if (y % 6) == 0 else 1.0
			var v := ridge * groove
			img.set_pixel(x, y, Color(0.90 * v, 0.37 * v, 0.17 * v))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.96, 0.92)
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.80
	m.metallic_specular = 0.28
	m.uv1_scale = Vector3(1.5, 1.5, 1.5)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache["terrace_roof_tiles"] = m
	return m

## Blauwe luiken bij de villa's (helder geschilderd hout).
static func shutter_blue() -> StandardMaterial3D:
	return plain(Color(0.10, 0.38, 0.66), 0.65, 0.0, "terrace_shutter_blue")
