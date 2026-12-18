extends "res://game/stage_base.gd"
## Stage "Penthouse Lounge": moderne rooftop bij avond. Floor-to-ceiling glas achter de tegenstanders met een
## verlichte skyline, warme hanglamp boven de tafel, open haard, cocktailbar en loungehoek. Eigen lichtplan,
## WorldEnvironment (bloom, SSAO, SSR, volumetrische mist) en stadssfeer (geen zee, geen meeuwen).

const SKY_DIR := "res://assets/environment/sky/"
const SKY_Z := -3.8            # glaswand achter de tegenstanders
const ROOM_Z0 := -3.8
const ROOM_Z1 := 6.6
const ROOM_X := 7.0
const CEIL_Y := 3.5

var bulb_mat: StandardMaterial3D
var fire_mat: StandardMaterial3D
var cove_mat: StandardMaterial3D
var city_lights: Array = []      # [materiaal, energie] knipperende daklichten
var _beacon_mats: Array = []

func build() -> void:
	ambience_kind = "penthouse"
	ambience_day = 0.12
	elev_deg = -8.0
	_init_world()
	_build_lights_and_env()
	_build_floor_and_walls()
	_build_glass_and_terrace()
	_build_furniture()
	_build_decor()
	_build_table_light()
	# review C67/C68: minder rood-warm spotlicht en sterker, koeler vullicht
	table_spot.light_color = Color(1.0, 0.88, 0.75)
	table_spot.light_energy = 5.4
	table_fill.light_color = Color(0.9, 0.9, 0.98)
	table_fill.light_energy = 0.8
	_build_dressing("modern")
	_build_city()
	# stofdeeltjes alleen achter de spelers (bij het glas/terras) en hoog boven de tafel, nooit tussen camera en vilt
	StageKit.dust(world, Vector3(0, 2.55, -2.9), Vector3(9.5, 1.2, 2.2), 26, Color(1.0, 0.82, 0.6), 0.005, 0.20)
	StageKit.dust(world, Vector3(0, 1.8, -6.6), Vector3(11.0, 2.0, 2.4), 20, Color(0.88, 0.9, 1.0), 0.005, 0.16)
	apply_tod(tod)

# ------------------------------------------------------------------ lucht en omgeving

func _build_lights_and_env() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://game/shaders/sky.gdshader")
	sky_mat.set_shader_parameter("sky_a", load(SKY_DIR + "kloppenheim_06_puresky.exr"))
	sky_mat.set_shader_parameter("sky_b", load(SKY_DIR + "belfast_sunset_puresky.exr"))
	sky_mat.set_shader_parameter("sky_c", load(SKY_DIR + "qwantani_dusk_2_puresky.exr"))
	sky_mat.set_shader_parameter("sun_u", Vector3(0.6138, 0.6050, 0.6030))
	sky_mat.set_shader_parameter("sun_az", deg_to_rad(24.0))
	sky_mat.set_shader_parameter("weights", Vector3(0.0, 0.12, 0.88))
	sky_mat.set_shader_parameter("gains", Vector3(0.3, 0.3, 0.42))
	sky_mat.set_shader_parameter("tint_c", Color(0.62, 0.68, 1.0))
	sky_mat.set_shader_parameter("saturation", 0.9)
	sky_mat.set_shader_parameter("sun_disc", 0.0)
	sky_mat.set_shader_parameter("haze_color", Color(0.42, 0.28, 0.34))
	sky_mat.set_shader_parameter("haze_amount", 0.35)
	sky_mat.set_shader_parameter("night", 0.85)
	sky = Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.4
	env.ambient_light_color = Color(0.28, 0.27, 0.3)
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.02
	env.tonemap_white = 10.0
	env.glow_enabled = true
	env.glow_intensity = 0.2
	env.glow_strength = 0.85
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.5
	env.glow_hdr_scale = 1.0
	env.glow_hdr_luminance_cap = 6.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 1.02
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.0009
	env.fog_aerial_perspective = 0.2
	env.fog_sky_affect = 0.0
	env.fog_light_color = Color(0.16, 0.15, 0.22)
	env.fog_light_energy = 0.7
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0032
	env.volumetric_fog_albedo = Color(0.86, 0.82, 0.78)
	env.volumetric_fog_length = 26.0
	env.volumetric_fog_anisotropy = 0.35
	env.volumetric_fog_ambient_inject = 0.3
	env.ssao_enabled = true
	env.ssao_radius = 0.75
	env.ssao_intensity = 2.1
	env.ssao_power = 1.5
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.45
	env.ssr_enabled = true
	env.ssr_max_steps = 40
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.25
	world_env = WorldEnvironment.new()
	world_env.environment = env
	world.add_child(world_env)
	# koele stadsgloed / maanlicht vanachter het glas: randen van kleding en gezichten
	sun = DirectionalLight3D.new()
	sun.name = "CityRim"
	sun.light_color = Color(0.58, 0.68, 1.0)
	sun.light_energy = 0.5
	sun.light_specular = 0.4
	sun.light_volumetric_fog_energy = 0.5
	sun.shadow_enabled = false
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	sun.rotation_degrees = Vector3(-32, -155, 0)
	world.add_child(sun)
	# warme vulling van de kamerzijde (haard/bar): houdt gezichten en kleding warm en natuurlijk
	moon = DirectionalLight3D.new()
	moon.name = "RoomFill"
	moon.light_color = Color(1.0, 0.78, 0.6)
	moon.light_energy = 0.42
	moon.light_specular = 0.12
	moon.shadow_enabled = false
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	moon.rotation_degrees = Vector3(-24, 12, 0)
	world.add_child(moon)

# ------------------------------------------------------------------ vloer, wanden, plafond

func _build_floor_and_walls() -> void:
	var floor_marble := _make_marble(Color(0.14, 0.13, 0.13), Color(0.36, 0.35, 0.34), 7.0, 0.14, 0.6)
	var pm := PlaneMesh.new()
	pm.size = Vector2(ROOM_X * 2.0 + 6.0, ROOM_Z1 - ROOM_Z0 + 2.0)
	_mi(ship, pm, floor_marble, Vector3(0, 0.0, (ROOM_Z0 + ROOM_Z1) * 0.5))
	# tegelvoegen in de vloer (dunne donkere latten, geven diepte en schaal)
	var joint := EM.plain(Color(0.025, 0.024, 0.024), 0.4, 0.0, "floor_joint")
	for i in 9:
		var x := -8.0 + i * 2.0
		_mi(ship, _box(Vector3(0.012, 0.004, ROOM_Z1 - ROOM_Z0 + 2.0)), joint, Vector3(x, 0.003, (ROOM_Z0 + ROOM_Z1) * 0.5))
	for i in 6:
		var z := ROOM_Z0 + 0.5 + i * 2.0
		_mi(ship, _box(Vector3(ROOM_X * 2.0 + 6.0, 0.004, 0.012)), joint, Vector3(0, 0.003, z))
	# vloerkleed onder de tafel (modern, donker met goudbies)
	var rug := PlaneMesh.new()
	rug.size = Vector2(5.4, 4.0)
	var rm := ShaderMaterial.new()
	rm.shader = load("res://game/shaders/rug.gdshader")
	rm.set_shader_parameter("size", Vector2(5.4, 4.0))
	rm.set_shader_parameter("field_color", Color(0.09, 0.1, 0.12))
	rm.set_shader_parameter("border_color", Color(0.62, 0.5, 0.32))
	rm.set_shader_parameter("accent_color", Color(0.05, 0.06, 0.08))
	var rg := _mi(ship, rug, rm, Vector3(0, 0.006, 0.0))
	rg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# plafond
	var ceil_mat := EM.plain(Color(0.1, 0.095, 0.09), 0.75, 0.0, "pent_ceiling")
	_mi(ship, _box(Vector3(ROOM_X * 2.0 + 0.6, 0.18, ROOM_Z1 - ROOM_Z0 + 0.6)), ceil_mat, Vector3(0, CEIL_Y + 0.09, (ROOM_Z0 + ROOM_Z1) * 0.5))
	# overstek boven het terras met ledstrip
	_mi(ship, _box(Vector3(ROOM_X * 2.0 + 0.6, 0.16, 2.4)), ceil_mat, Vector3(0, CEIL_Y + 0.08, ROOM_Z0 - 1.2))
	cove_mat = EM.emissive(Color(1.0, 0.78, 0.52), 2.6, "pent_cove")
	_mi(ship, _box(Vector3(ROOM_X * 2.0 - 0.6, 0.02, 0.03)), cove_mat, Vector3(0, CEIL_Y - 0.015, ROOM_Z0 - 2.34), Vector3.ZERO, Vector3.ONE, false)
	_mi(ship, _box(Vector3(0.03, 0.02, ROOM_Z1 - ROOM_Z0 - 0.2)), cove_mat, Vector3(-ROOM_X + 0.05, CEIL_Y - 0.015, (ROOM_Z0 + ROOM_Z1) * 0.5), Vector3.ZERO, Vector3.ONE, false)
	_mi(ship, _box(Vector3(0.03, 0.02, ROOM_Z1 - ROOM_Z0 - 0.2)), cove_mat, Vector3(ROOM_X - 0.05, CEIL_Y - 0.015, (ROOM_Z0 + ROOM_Z1) * 0.5), Vector3.ZERO, Vector3.ONE, false)
	# inbouwspots in het plafond
	bulb_mat = EM.emissive(Color(1.0, 0.82, 0.6), 3.2, "pent_spot")
	for ix in 9:
		for iz in 3:
			var x2 := lerpf(-5.8, 5.8, ix / 8.0)
			var z2 := lerpf(-2.6, 4.8, iz / 2.0)
			if absf(x2) < 1.3 and absf(z2) < 1.3:
				continue
			_mi(ship, _cyl(0.05, 0.012, 16), bulb_mat, Vector3(x2, CEIL_Y - 0.01, z2), Vector3.ZERO, Vector3.ONE, false)
	# wanden: donker hout met verticale latten en marmeren vlakken
	var wood := EM.pbr("lacquered_cherry_wood", Color(0.22, 0.15, 0.11), 1.3, 0.1, true, "pent_wood")
	var stone := _make_marble(Color(0.3, 0.29, 0.28), Color(0.56, 0.53, 0.48), 4.0, 0.28, 0.3)
	for sx in [-1.0, 1.0]:
		_mi(ship, _box(Vector3(0.25, CEIL_Y, ROOM_Z1 - ROOM_Z0)), wood, Vector3(sx * (ROOM_X + 0.12), CEIL_Y * 0.5, (ROOM_Z0 + ROOM_Z1) * 0.5))
		# verticale latten
		for k in 16:
			var z3 := lerpf(ROOM_Z0 + 0.3, ROOM_Z1 - 0.3, k / 15.0)
			_mi(ship, _box(Vector3(0.03, CEIL_Y - 0.25, 0.06)), stone, Vector3(sx * (ROOM_X - 0.02), (CEIL_Y - 0.25) * 0.5, z3))
	# achterwand (achter de speler) met haard en steen
	_mi(ship, _box(Vector3(ROOM_X * 2.0 + 0.5, CEIL_Y, 0.3)), wood, Vector3(0, CEIL_Y * 0.5, ROOM_Z1 + 0.15))
	_mi(ship, _box(Vector3(5.6, CEIL_Y, 0.32)), stone, Vector3(0, CEIL_Y * 0.5, ROOM_Z1 - 0.02))
	# open haard (lijnvlam) in de steenwand
	fire_mat = EM.emissive(Color(1.0, 0.52, 0.2), 4.0, "pent_fire")
	_mi(ship, _box(Vector3(2.3, 0.1, 0.04)), EM.plain(Color(0.02, 0.02, 0.02), 0.35, 0.4, "fire_niche"), Vector3(0, 0.62, ROOM_Z1 - 0.2))
	_mi(ship, _box(Vector3(2.2, 0.045, 0.05)), fire_mat, Vector3(0, 0.68, ROOM_Z1 - 0.19), Vector3.ZERO, Vector3.ONE, false)
	for k in 7:
		_mi(ship, _box(Vector3(0.16, 0.05, 0.05)), fire_mat, Vector3(-0.9 + k * 0.3, 0.66 + 0.02 * sin(k * 1.7), ROOM_Z1 - 0.19), Vector3(0, 0, 25.0 * (k % 2 * 2 - 1)), Vector3.ONE, false)
	var fire_l := OmniLight3D.new()
	fire_l.position = Vector3(0, 0.85, ROOM_Z1 - 0.75)
	fire_l.light_color = Color(1.0, 0.5, 0.2)
	fire_l.omni_range = 6.5
	fire_l.omni_attenuation = 1.2
	fire_l.shadow_enabled = false
	fire_l.light_specular = 0.5
	ship.add_child(fire_l)
	_add_flicker(fire_l, 1.5, 1.3, 0.16)
	_place_picture(Vector3(-3.9, 1.85, ROOM_Z1 - 0.21), Vector3(1.5, 1.05, 0.05), 0.0)
	_place_picture(Vector3(3.9, 1.85, ROOM_Z1 - 0.21), Vector3(1.5, 1.05, 0.05), 0.0)
	_place_picture(Vector3(-ROOM_X + 0.01, 1.85, 1.6), Vector3(0.05, 1.05, 1.5), 90.0)

func _place_picture(pos: Vector3, frame: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw
	ship.add_child(root)
	var gold := EM.metal(Color(0.72, 0.58, 0.36), 0.3, "pent_frame")
	_mi(root, _box(Vector3(frame.x + 0.06, frame.y + 0.06, 0.03)), gold, Vector3.ZERO, Vector3.ZERO, Vector3.ONE)
	var art := ShaderMaterial.new()
	art.shader = load("res://game/shaders/env_art.gdshader")
	_mi(root, _box(Vector3(frame.x, frame.y, 0.012)), art, Vector3(0, 0, 0.022), Vector3.ZERO, Vector3.ONE, false)

# ------------------------------------------------------------------ glaswand, terras, skyline

func _wall_sconce(pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw
	ship.add_child(root)
	var bronze := EM.metal(Color(0.08, 0.07, 0.06), 0.3, "pent_sconce_body")
	_mi(root, _box(Vector3(0.1, 0.42, 0.04)), bronze, Vector3(0, 0, 0.02))
	var glow := EM.emissive(Color(1.0, 0.76, 0.5), 4.5, "pent_sconce_glow")
	_mi(root, _box(Vector3(0.05, 0.32, 0.03)), glow, Vector3(0, 0, 0.055), Vector3.ZERO, Vector3.ONE, false)
	var l := OmniLight3D.new()
	l.position = Vector3(0, 0, 0.3)
	l.light_color = Color(1.0, 0.72, 0.46)
	l.omni_range = 5.0
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	l.light_specular = 0.3
	root.add_child(l)
	_add_flicker(l, 0.75, randf() * 20.0, 0.03)

func _floor_lamp(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	ship.add_child(root)
	var bronze := EM.metal(Color(0.09, 0.08, 0.07), 0.3, "pent_lamp_body")
	_mi(root, _cyl(0.16, 0.025, 24), bronze, Vector3(0, 0.012, 0))
	_mi(root, _cyl(0.015, 1.55, 10), bronze, Vector3(0, 0.78, 0))
	_mi(root, _cyl(0.12, 0.03, 20), bronze, Vector3(0, 1.56, 0))
	var shade := EM.emissive(Color(1.0, 0.78, 0.52), 2.8, "pent_lamp_shade")
	_mi(root, _cyl(0.2, 0.3, 24, 0.13), shade, Vector3(0, 1.72, 0), Vector3.ZERO, Vector3.ONE, false)
	var l := OmniLight3D.new()
	l.position = Vector3(0, 1.62, 0)
	l.light_color = Color(1.0, 0.76, 0.5)
	l.omni_range = 5.5
	l.omni_attenuation = 1.25
	l.shadow_enabled = false
	l.light_specular = 0.25
	root.add_child(l)
	_add_flicker(l, 0.95, randf() * 20.0, 0.025)

func _build_glass_and_terrace() -> void:
	var steel := EM.metal(Color(0.06, 0.06, 0.07), 0.25, "pent_mullion")
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.14, 0.18, 0.22, 0.1)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.02
	glass.metallic = 0.25
	glass.metallic_specular = 1.0
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mi(ship, _box(Vector3(ROOM_X * 2.0, CEIL_Y, 0.025)), glass, Vector3(0, CEIL_Y * 0.5, SKY_Z), Vector3.ZERO, Vector3.ONE, false).name = "GlassWall"
	for i in 8:
		var x := lerpf(-ROOM_X, ROOM_X, i / 7.0)
		_mi(ship, _box(Vector3(0.06, CEIL_Y, 0.08)), steel, Vector3(x, CEIL_Y * 0.5, SKY_Z))
	_mi(ship, _box(Vector3(ROOM_X * 2.0, 0.07, 0.09)), steel, Vector3(0, 0.035, SKY_Z))
	_mi(ship, _box(Vector3(ROOM_X * 2.0, 0.07, 0.09)), steel, Vector3(0, CEIL_Y - 0.035, SKY_Z))
	# terrasvloer (teak) en glazen balustrade
	var deck := EM.pbr("teak_veneer", Color(0.42, 0.33, 0.25), 1.6, 0.05, true, "pent_terrace")
	_mi(ship, _box(Vector3(ROOM_X * 2.0 + 0.6, 0.08, 4.2)), deck, Vector3(0, -0.04, SKY_Z - 2.1))
	var bal := StandardMaterial3D.new()
	bal.albedo_color = Color(0.6, 0.68, 0.72, 0.12)
	bal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bal.roughness = 0.02
	bal.metallic_specular = 1.0
	_mi(ship, _box(Vector3(ROOM_X * 2.0 + 0.6, 1.0, 0.02)), bal, Vector3(0, 0.52, SKY_Z - 4.15), Vector3.ZERO, Vector3.ONE, false)
	_mi(ship, _box(Vector3(ROOM_X * 2.0 + 0.6, 0.045, 0.06)), steel, Vector3(0, 1.04, SKY_Z - 4.15))
	for sx in [-ROOM_X, ROOM_X]:
		_mi(ship, _box(Vector3(0.02, 1.0, 4.0)), bal, Vector3(sx, 0.52, SKY_Z - 2.1), Vector3.ZERO, Vector3.ONE, false)
		_mi(ship, _box(Vector3(0.06, 0.045, 4.1)), steel, Vector3(sx, 1.04, SKY_Z - 2.1))
	# lichtslinger op het terras
	var wire := EM.plain(Color(0.03, 0.03, 0.03), 0.6, 0.0, "pent_wire")
	var bulb := SphereMesh.new()
	bulb.radius = 0.022
	bulb.height = 0.05
	bulb.radial_segments = 10
	bulb.rings = 5
	var xf: Array = []
	var strings := [
		[Vector3(-ROOM_X + 0.1, CEIL_Y - 0.25, SKY_Z - 0.15), Vector3(ROOM_X - 0.1, CEIL_Y - 0.25, SKY_Z - 4.05), 0.55],
		[Vector3(-ROOM_X + 0.1, CEIL_Y - 0.25, SKY_Z - 4.05), Vector3(ROOM_X - 0.1, CEIL_Y - 0.25, SKY_Z - 0.15), 0.45],
	]
	for s in strings:
		var pts := P.catenary(s[0], s[1], s[2], 34)
		_mi(ship, P.tube(pts, 0.004, 4), wire, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
		var total := 0.0
		for i in range(1, pts.size()):
			total += pts[i].distance_to(pts[i - 1])
		var nb := int(total / 0.5)
		for b in nb:
			var t := (b + 0.5) / nb
			var fi := t * (pts.size() - 1)
			var i0 := int(fi)
			var p: Vector3 = pts[i0].lerp(pts[mini(i0 + 1, pts.size() - 1)], fi - i0)
			xf.append(Transform3D(Basis.IDENTITY, p + Vector3(0, -0.045, 0)))
	for t2 in [Vector3(-4.2, 2.55, SKY_Z - 2.0), Vector3(0.0, 2.35, SKY_Z - 2.0), Vector3(4.2, 2.55, SKY_Z - 2.0)]:
		var l := OmniLight3D.new()
		l.position = t2
		l.light_color = Color(1.0, 0.74, 0.46)
		l.omni_range = 5.5
		l.omni_attenuation = 1.3
		l.shadow_enabled = false
		l.light_specular = 0.3
		ship.add_child(l)
		_add_flicker(l, 0.6, randf() * 20.0, 0.04)
	var mmi := _multi(ship, bulb, EM.emissive(Color(1.0, 0.78, 0.5), 4.0, "pent_bulb"), xf)
	mmi.name = "FestoonBulbs"

	# warme wandlampen langs de muren en een vloerlamp bij de zithoek (warm licht in het stoelbeeld)
	for sx in [-1.0, 1.0]:
		_wall_sconce(Vector3(sx * (ROOM_X - 0.06), 1.95, -2.2), 90.0 if sx < 0 else -90.0)
		_wall_sconce(Vector3(sx * (ROOM_X - 0.06), 1.95, 2.4), 90.0 if sx < 0 else -90.0)
	_floor_lamp(Vector3(-5.15, 0, -2.35))
	_floor_lamp(Vector3(5.15, 0, -2.35))

## Tafelstijl (review VT-093): donkere metalen rand en donker gelakt hout, koele trim; vilt en logo blijven gelijk.
func table_style() -> Dictionary:
	var rail := EM.metal(Color(0.045, 0.05, 0.06), 0.34, "pent_table_rail")
	var wood := EM.pbr("lacquered_cherry_wood", Color(0.10, 0.09, 0.085), 1.4, 0.05, true, "pent_table_wood")
	var trim := EM.metal(Color(0.10, 0.105, 0.115), 0.3, "pent_table_trim")
	return {"wood": wood, "wood_v": wood, "rail": rail, "brass": trim}

func _build_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2027
	var haze := Color(0.075, 0.07, 0.13)
	var mats := [
		StageKit.city_material(0.26, 1.15, 1.0, Color(0.008, 0.01, 0.016), 1.9, 1.7, haze, 90.0, 360.0),
		StageKit.city_material(0.30, 1.05, 7.0, Color(0.01, 0.012, 0.02), 2.0, 1.8, haze, 90.0, 360.0),
		StageKit.city_material(0.22, 1.0, 13.0, Color(0.014, 0.013, 0.016), 1.8, 1.6, haze, 90.0, 360.0),
		StageKit.city_material(0.32, 1.1, 21.0, Color(0.008, 0.009, 0.015), 2.1, 1.9, haze, 90.0, 360.0),
	]
	# brede boog achter het glas, ver genoeg voor een lage skyline met lucht erboven; daken liggen onder ooghoogte
	# (het penthouse staat hoog, review VT-089)
	var count := 72
	for i in count:
		var a := deg_to_rad(lerpf(-84.0, 84.0, float(i) / (count - 1)) + rng.randf_range(-2.0, 2.0))
		var row := i % 3
		var dist := rng.randf_range(170.0, 250.0) + row * 130.0
		var w := rng.randf_range(22.0, 48.0) * (1.0 + row * 0.22)
		var d := rng.randf_range(18.0, 34.0)
		var h := rng.randf_range(11.0, 27.0) * (0.78 + row * 0.2)
		if i % 11 == 0:
			h *= 1.45
		var pos := Vector3(sin(a) * dist, -24.0, -cos(a) * dist)
		var mesh := StageKit.uv_box(Vector3(w, h, d))
		var mi := _mi(world, mesh, mats[i % mats.size()], pos, Vector3(0, rng.randf_range(0, 30), 0))
		mi.name = "Tower"
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# daklicht / antenne op hoge torens
		if i % 9 == 0:
			var beacon := EM.emissive(Color(1.0, 0.2, 0.14), 3.0, "pent_beacon")
			var top := pos + Vector3(0, h + 1.6, 0)
			_mi(world, _box(Vector3(0.6, 0.6, 0.6)), beacon, top, Vector3.ZERO, Vector3.ONE, false)
			_beacon_mats.append(beacon)
	# een paar lagere gebouwen dichterbij voor diepte (daken duidelijk onder ooghoogte).
	# Eigen, rustige materiaal: spaarzaam verlichte daken achter de gezichten (review VT-088/089).
	var low_mat := StageKit.city_material(0.10, 1.25, 9.0, Color(0.012, 0.013, 0.02), 2.6, 2.1, haze, 90.0, 360.0)
	for i in 14:
		var a2 := deg_to_rad(lerpf(-78.0, 78.0, float(i) / 13.0) + rng.randf_range(-4.0, 4.0))
		var d2 := rng.randf_range(75.0, 120.0)
		var w2 := rng.randf_range(8.0, 16.0)
		var h2 := rng.randf_range(7.0, 15.0)
		var pos2 := Vector3(sin(a2) * d2, -18.0, -cos(a2) * d2)
		var mi2 := _mi(world, StageKit.uv_box(Vector3(w2, h2, rng.randf_range(8.0, 14.0))), low_mat, pos2, Vector3(0, rng.randf_range(0, 30), 0))
		mi2.name = "LowBlock"
		mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ------------------------------------------------------------------ meubels, bar, lounge

func _build_furniture() -> void:
	# cocktailbar langs de linkermuur (x = -ROOM_X)
	var bar := Node3D.new()
	bar.name = "Bar"
	bar.position = Vector3(-ROOM_X + 0.55, 0, 1.9)
	ship.add_child(bar)
	var stone_top := _make_marble(Color(0.08, 0.08, 0.085), Color(0.34, 0.32, 0.3), 3.0, 0.12, 0.6)
	var cabinet := EM.pbr("lacquered_cherry_wood", Color(0.16, 0.12, 0.1), 1.2, 0.05, true, "pent_bar_wood")
	_mi(bar, _box(Vector3(0.62, 1.02, 3.4)), cabinet, Vector3(0, 0.51, 0))
	_mi(bar, _box(Vector3(0.68, 0.05, 3.5)), stone_top, Vector3(0, 1.045, 0))
	_mi(bar, _box(Vector3(0.05, 0.06, 3.4)), EM.emissive(Color(1.0, 0.72, 0.42), 2.2, "pent_bar_led"), Vector3(0.33, 0.14, 0), Vector3.ZERO, Vector3.ONE, false)
	# flessenwand achter de bar (tegen de muur)
	var shelf_glow := EM.emissive(Color(1.0, 0.68, 0.38), 1.5, "pent_shelf_glow")
	for k in 3:
		var y := 1.3 + k * 0.45
		_mi(bar, _box(Vector3(0.22, 0.02, 2.4)), shelf_glow, Vector3(-0.42, y, 0), Vector3.ZERO, Vector3.ONE, false)
		for b in 8:
			var bk: String = ["spirit", "decanter", "spirit", "champagne"][(b + k) % 4]
			var col: Color = [Color(0.35, 0.18, 0.05, 0.85), Color(0.12, 0.25, 0.1, 0.85), Color(0.9, 0.9, 0.85, 0.5), Color(0.5, 0.25, 0.08, 0.85)][(b * 3 + k) % 4]
			P.mi(bar, P.bottle_mesh(bk), EM.liquid(col, 0.6), Vector3(-0.4, y + 0.012, -1.0 + b * 0.28), Vector3.ZERO, Vector3.ONE * (0.85 if bk == "decanter" else 1.0), false)
	var bar_l := OmniLight3D.new()
	bar_l.position = Vector3(-ROOM_X + 1.4, 1.7, 1.9)
	bar_l.light_color = Color(1.0, 0.72, 0.44)
	bar_l.omni_range = 5.5
	bar_l.omni_attenuation = 1.2
	bar_l.shadow_enabled = false
	bar_l.light_specular = 0.3
	ship.add_child(bar_l)
	_add_flicker(bar_l, 1.05, 4.2, 0.03)
	# barkrukken
	for k in 3:
		var st := Node3D.new()
		st.position = Vector3(-ROOM_X + 1.5, 0, 0.9 + k * 1.0)
		ship.add_child(st)
		var chrome := EM.metal(Color(0.82, 0.83, 0.85), 0.08, "pent_chrome")
		_mi(st, _cyl(0.03, 0.72, 16), chrome, Vector3(0, 0.36, 0))
		_mi(st, _cyl(0.2, 0.02, 24), chrome, Vector3(0, 0.01, 0))
		_mi(st, _cyl(0.19, 0.09, 28), EM.velvet(Color(0.16, 0.2, 0.26)), Vector3(0, 0.77, 0))
		_mi(st, MeshUtil.rounded_box(Vector3(0.06, 0.26, 0.32), 0.03, 3), EM.velvet(Color(0.16, 0.2, 0.26)), Vector3(0.17, 0.96, 0), Vector3(0, 0, -10))
	# dressoir / bar bovenblad met glaswerk
	_ice_bucket(bar, Vector3(0.05, 1.07, -0.7), true)
	_decanter(bar, Vector3(0.0, 1.07, 0.2))
	_glass(bar, "tumbler", Vector3(0.16, 1.075, 0.55), Color(0.55, 0.26, 0.05, 0.75), 0.4, true)
	_glass(bar, "coupe", Vector3(-0.12, 1.075, 0.75), Color(0.95, 0.85, 0.5, 0.55), 0.8, false)
	_candle(bar, Vector3(-0.12, 1.07, -0.25), 0.14, 0.3, 2.4)
	# lounge voor de gasten (rechts, de gasten van table_view zitten hier)
	for g in [[Vector3(ROOM_X - 0.55, 0, -2.66), 78.0], [Vector3(ROOM_X - 0.55, 0, -1.98), 98.0]]:
		var ch := P.place(ship, P.model("mid_century_lounge_chair"), g[0], g[1], 1.02)
		P.place(ship, P.model("Ottoman_01"), Vector3(ROOM_X - 1.55, 0, -2.35), 30.0, 0.75)
	# loungetafel tussen de gastenstoelen en de tafel
	var lt := Node3D.new()
	lt.position = Vector3(ROOM_X - 1.25, 0, -2.35)
	ship.add_child(lt)
	_mi(lt, _cyl(0.36, 0.04, 32), stone_top, Vector3(0, 0.42, 0))
	_mi(lt, _cyl(0.04, 0.4, 16), _stone_metal(), Vector3(0, 0.2, 0))
	_mi(lt, _cyl(0.24, 0.02, 28), _stone_metal(), Vector3(0, 0.01, 0))
	_decanter(lt, Vector3(0.05, 0.44, -0.1))
	_glass(lt, "tumbler", Vector3(-0.15, 0.445, 0.05), Color(0.55, 0.26, 0.05, 0.75), 0.45, true)
	_candle(lt, Vector3(0.12, 0.44, 0.14), 0.13, 0.28, 2.4)

func _stone_metal() -> StandardMaterial3D:
	return EM.metal(Color(0.08, 0.08, 0.09), 0.22, "pent_dark_metal")

# ------------------------------------------------------------------ planten, terrasmeubels, details

func _build_decor() -> void:
	var soil := EM.plain(Color(0.06, 0.05, 0.04), 1.0, 0.0, "pent_soil")
	var planter := EM.plain(Color(0.07, 0.07, 0.075), 0.3, 0.0, "pent_planter")
	var pprof := PackedVector2Array([Vector2(0, 0), Vector2(0.24, 0), Vector2(0.25, 0.02), Vector2(0.3, 0.52), Vector2(0.27, 0.54), Vector2(0.0, 0.54)])
	var pmesh := MeshUtil.lathe(pprof, 32)
	for spot in [[Vector3(-5.6, 0, -3.3), "_d", 1.0, 30.0], [Vector3(5.6, 0, -3.3), "_c", 1.1, 150.0], [Vector3(-6.3, 0, 5.6), "_b", 1.15, 80.0], [Vector3(6.2, 0, 5.4), "_a", 1.0, 200.0]]:
		var root := Node3D.new()
		root.position = spot[0]
		ship.add_child(root)
		_mi(root, pmesh, planter)
		_mi(root, P.cyl(0.27, 0.01, 24), soil, Vector3(0, 0.525, 0), Vector3.ZERO, Vector3.ONE, false)
		var tree := P.model("pachira_aquatica_01", ["bark" + spot[1], "leaves" + spot[1]])
		P.place(root, tree, Vector3(0, 0.5, 0), spot[3], spot[2])
	# kleinere planten op de bar en bij de haard
	P.place(ship, P.model("potted_plant_04"), Vector3(-2.9, 0, ROOM_Z1 - 0.65), 20.0, 1.0)
	P.place(ship, P.model("potted_plant_02"), Vector3(2.9, 0, ROOM_Z1 - 0.65), 140.0, 1.15)
	# terras: loungestoel, kruk en een tafeltje (lager dan de tafel, achter de spelers)
	var deck_fab := EM.linen(Color(0.2, 0.22, 0.25), 2.0)
	var teak := EM.pbr("teak_veneer", Color(0.42, 0.33, 0.25), 1.6, 0.05, true, "pent_terrace_f")
	_mi(ship, MeshUtil.rounded_box(Vector3(2.6, 0.38, 0.9), 0.08, 4), deck_fab, Vector3(-2.2, 0.26, SKY_Z - 3.2))
	_mi(ship, MeshUtil.rounded_box(Vector3(2.6, 0.45, 0.2), 0.08, 4), deck_fab, Vector3(-2.2, 0.66, SKY_Z - 3.62))
	_mi(ship, MeshUtil.rounded_box(Vector3(1.3, 0.05, 0.65), 0.02, 3), teak, Vector3(-2.2, 0.36, SKY_Z - 2.35))
	_mi(ship, _box(Vector3(1.1, 0.34, 0.05)), _stone_metal(), Vector3(-2.2, 0.17, SKY_Z - 2.35))
	_ice_bucket(ship, Vector3(-2.4, 0.385, SKY_Z - 2.35), true)
	_glass(ship, "coupe", Vector3(-1.9, 0.39, SKY_Z - 2.3), Color(0.95, 0.85, 0.5, 0.55), 0.8)
	_candle(ship, Vector3(2.4, 0.36, SKY_Z - 3.3), 0.1, 0.3, 2.4)
	# terracotta potten op het terras
	P.place(ship, P.model("potted_plant_02"), Vector3(2.6, 0.0, SKY_Z - 3.4), 200.0, 1.5)
	P.place(ship, P.model("ceramic_vase_01"), Vector3(-4.9, 0.0, SKY_Z - 1.2), 40.0, 1.4)

# ------------------------------------------------------------------ tijd (avond -> late nacht, subtiel)

func apply_tod(t: float) -> void:
	var late := clampf(t, 0.0, 1.0)
	# laat op de avond: iets donkerder buiten, lampen iets warmer/sterker
	env.tonemap_exposure = lerpf(1.08, 1.0, late)
	env.fog_light_color = Color(0.16, 0.15, 0.22).lerp(Color(0.08, 0.09, 0.16), late)
	sky_mat.set_shader_parameter("gains", Vector3(0.32, 0.31, 0.44).lerp(Vector3(0.2, 0.22, 0.36), late))
	cove_mat.emission_energy_multiplier = lerpf(2.2, 3.0, late)
	bulb_mat.emission_energy_multiplier = lerpf(2.8, 3.6, late)
	if lamp_glow != null:
		lamp_glow.emission_energy_multiplier = lerpf(2.2, 2.7, late)
