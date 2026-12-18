extends "res://game/stage_base.gd"
## Stage "Monte Carlo Salon": klassiek casino-salon. Wit marmer, verguldsel, dieprood fluweel, kroonluchter boven
## de tafel en hoge ramen met uitzicht op de baai bij schemering. Eigen lichtplan, WorldEnvironment en aankleding.

const SALON_Z0 := -4.2
const SALON_Z1 := 6.5
const SALON_X := 7.0
const CEIL_Y := 3.7
const SKY_DIR := "res://assets/environment/sky/"

var crystal_mat: StandardMaterial3D
var sconce_mat: StandardMaterial3D
var chandelier_light: OmniLight3D
var curtain_mats: Array = []
var _chandelier: Node3D

func build() -> void:
	ambience_kind = "salon"
	ambience_day = 0.1
	elev_deg = -10.0
	_init_world()
	_build_lights_and_env()
	_build_floor_and_walls()
	_build_windows_and_curtains()
	_build_columns_and_ceiling()
	_build_chandelier()
	_build_furniture()
	_build_sconces_and_paintings()
	_build_decor()
	_build_dressing("classic")
	_build_outside()
	# stofdeeltjes alleen hoog achter de spelers bij de ramen, nooit tussen camera en vilt (review VT-092):
	# klein en gedempt, zodat ze geen losse lichtbol boven het tafelbeeld worden.
	StageKit.dust(world, Vector3(0, 2.45, -3.2), Vector3(10.0, 1.4, 1.8), 26, Color(1.0, 0.87, 0.68), 0.005, 0.20)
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
	sky_mat.set_shader_parameter("weights", Vector3(0.0, 0.55, 0.45))
	sky_mat.set_shader_parameter("gains", Vector3(0.1, 0.12, 0.14))
	sky_mat.set_shader_parameter("tint_b", Color(1.04, 0.95, 0.9))
	sky_mat.set_shader_parameter("tint_c", Color(0.7, 0.72, 1.0))
	sky_mat.set_shader_parameter("saturation", 0.95)
	sky_mat.set_shader_parameter("sun_disc", 0.0)
	sky_mat.set_shader_parameter("haze_color", Color(0.86, 0.52, 0.36))
	sky_mat.set_shader_parameter("haze_amount", 0.5)
	sky_mat.set_shader_parameter("night", 0.5)
	sky = Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.2
	# review C67/C68: iets meer en neutraler omgevingslicht, zodat de spelerskant en gezichten niet wegvallen
	env.ambient_light_color = Color(0.42, 0.38, 0.36)
	env.ambient_light_energy = 0.72
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.98
	env.tonemap_white = 10.0
	env.glow_enabled = true
	env.glow_intensity = 0.24
	env.glow_strength = 0.9
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.35
	env.glow_hdr_scale = 1.0
	env.glow_hdr_luminance_cap = 6.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.06
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.001
	env.fog_aerial_perspective = 0.15
	env.fog_sky_affect = 0.0
	env.fog_light_color = Color(0.26, 0.2, 0.16)
	env.fog_light_energy = 0.7
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.004
	env.volumetric_fog_albedo = Color(0.95, 0.86, 0.72)
	env.volumetric_fog_length = 24.0
	env.volumetric_fog_anisotropy = 0.4
	env.volumetric_fog_ambient_inject = 0.35
	env.ssao_enabled = true
	env.ssao_radius = 0.8
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.45
	env.ssr_enabled = true
	env.ssr_max_steps = 44
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.22
	world_env = WorldEnvironment.new()
	world_env.environment = env
	world.add_child(world_env)
	# koel schemerlicht door de ramen: randen van kleding en gezichten
	sun = DirectionalLight3D.new()
	sun.name = "WindowFill"
	sun.light_color = Color(0.64, 0.68, 0.95)
	sun.light_energy = 0.36
	sun.light_specular = 0.35
	sun.light_volumetric_fog_energy = 0.7
	sun.shadow_enabled = false
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	sun.rotation_degrees = Vector3(-30, -170, 0)
	world.add_child(sun)
	moon = DirectionalLight3D.new()
	moon.name = "WarmBounce"
	moon.light_color = Color(1.0, 0.78, 0.56)
	moon.light_energy = 0.32
	moon.light_specular = 0.12
	moon.shadow_enabled = false
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	moon.rotation_degrees = Vector3(-22, 10, 0)
	world.add_child(moon)

# ------------------------------------------------------------------ vloer, wanden, lambrisering

func _build_floor_and_walls() -> void:
	# review R2-093: ruwere salonvloer tegen de felle lichtstreep rechts. Let op de volgorde van _make_marble:
	# (base, vein, scale, rough, coat). De notitie noemde 0,04 de ruwheid, maar dat is clearcoat_amount; 0,04 -> 0,22
	# zou de scherpe spiegelpiek (CLEARCOAT_ROUGHNESS 0.08) juist 5x sterker maken. Daarom echt ruwer: roughness
	# 0,55 -> 0,78 en de clearcoat weg (0,04 -> 0,0). De warme lampjes en de andere marmeren banden/velden blijven.
	var marble_floor := _make_marble(Color(0.3, 0.25, 0.19), Color(0.16, 0.13, 0.1), 8.0, 0.78, 0.0)
	var pm := PlaneMesh.new()
	pm.size = Vector2(SALON_X * 2.0 + 2.0, SALON_Z1 - SALON_Z0 + 2.0)
	_mi(ship, pm, marble_floor, Vector3(0, 0.0, (SALON_Z0 + SALON_Z1) * 0.5))
	# donkere marmeren banden en een groen-marmeren veld rond de tafel
	var green_marble := _make_marble(Color(0.04, 0.13, 0.09), Color(0.26, 0.34, 0.27), 6.0, 0.2, 0.55)
	var dark_marble := _make_marble(Color(0.07, 0.06, 0.055), Color(0.26, 0.22, 0.17), 6.0, 0.2, 0.55)
	for sx in [-1.0, 1.0]:
		_mi(ship, _box(Vector3(0.5, 0.006, SALON_Z1 - SALON_Z0)), dark_marble, Vector3(sx * 5.15, 0.003, (SALON_Z0 + SALON_Z1) * 0.5))
	for zz in [-3.7, 6.15]:
		_mi(ship, _box(Vector3(10.3, 0.006, 0.5)), dark_marble, Vector3(0, 0.003, zz))
	_mi(ship, _box(Vector3(10.3, 0.005, 9.8)), dark_marble, Vector3(0, 0.001, 1.22))
	_mi(ship, _box(Vector3(9.8, 0.007, 9.3)), green_marble, Vector3(0, 0.004, 1.22))
	# vloerkleed onder de tafel (bourgondisch rood met gouden bies)
	var rug := PlaneMesh.new()
	rug.size = Vector2(5.6, 4.2)
	var rm := ShaderMaterial.new()
	rm.shader = load("res://game/shaders/rug.gdshader")
	rm.set_shader_parameter("size", Vector2(5.6, 4.2))
	rm.set_shader_parameter("field_color", Color(0.24, 0.05, 0.055))
	rm.set_shader_parameter("border_color", Color(0.68, 0.5, 0.22))
	rm.set_shader_parameter("accent_color", Color(0.12, 0.05, 0.06))
	var rg := _mi(ship, rug, rm, Vector3(0, 0.009, 0.0))
	rg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# wanden: ivoor met lambrisering en vergulde lijsten
	var ivory: Material = EM.pbr("rough_linen", Color(0.72, 0.58, 0.38), 3.0, 0.05, true, "mc_wall_gold")
	var cream: Material = EM.pbr("rough_linen", Color(0.8, 0.68, 0.46), 4.0, 0.0, true, "mc_panel_cream")
	var wainscot := EM.pbr("lacquered_cherry_wood", Color(0.36, 0.23, 0.15), 1.4, 0.05, true, "mc_walnut")
	var gold := EM.metal(Color(0.98, 0.72, 0.3), 0.22, "mc_gold")
	var wall_h := CEIL_Y
	# zijwanden
	for sx in [-1.0, 1.0]:
		_mi(ship, _box(Vector3(0.24, wall_h, SALON_Z1 - SALON_Z0)), ivory, Vector3(sx * (SALON_X + 0.12), wall_h * 0.5, (SALON_Z0 + SALON_Z1) * 0.5))
		_mi(ship, _box(Vector3(0.05, 1.25, SALON_Z1 - SALON_Z0)), wainscot, Vector3(sx * (SALON_X - 0.02), 0.625, (SALON_Z0 + SALON_Z1) * 0.5))
		_mi(ship, _box(Vector3(0.07, 0.11, SALON_Z1 - SALON_Z0)), gold, Vector3(sx * (SALON_X - 0.01), 1.27, (SALON_Z0 + SALON_Z1) * 0.5))
		# lambrisering met vergulde kaderlijstjes
		for k in 5:
			var zw := lerpf(SALON_Z0 + 0.45, SALON_Z1 - 0.45, k / 4.0)
			_mi(ship, _box(Vector3(0.03, 0.82, 0.05)), gold, Vector3(sx * (SALON_X - 0.055), 0.68, zw - 0.9))
			_mi(ship, _box(Vector3(0.03, 0.82, 0.05)), gold, Vector3(sx * (SALON_X - 0.055), 0.68, zw + 0.9))
			_mi(ship, _box(Vector3(0.03, 0.05, 1.85)), gold, Vector3(sx * (SALON_X - 0.055), 1.08, zw))
			_mi(ship, _box(Vector3(0.03, 0.05, 1.85)), gold, Vector3(sx * (SALON_X - 0.055), 0.28, zw))
		# panelen met gouden omlijsting
		for k in 5:
			var zc := lerpf(SALON_Z0 + 0.9, SALON_Z1 - 0.9, k / 4.0)
			_wall_panel(Vector3(sx * (SALON_X - 0.03), 2.32, zc), Vector3(0.04, 1.72, 1.62), 90.0, cream, gold)
		# hoekpilaster naast het raam
		_mi(ship, _box(Vector3(0.34, CEIL_Y, 0.34)), ivory, Vector3(sx * (SALON_X - 0.2), CEIL_Y * 0.5, SALON_Z0 + 0.18))
		_mi(ship, _box(Vector3(0.4, 0.12, 0.4)), gold, Vector3(sx * (SALON_X - 0.2), 1.3, SALON_Z0 + 0.18))
	# achterwand (achter de speler): vergulde panelen en schouw
	_mi(ship, _box(Vector3(SALON_X * 2.0, wall_h, 0.24)), ivory, Vector3(0, wall_h * 0.5, SALON_Z1 + 0.12))
	_mi(ship, _box(Vector3(SALON_X * 2.0, 1.0, 0.05)), wainscot, Vector3(0, 0.5, SALON_Z1 - 0.02))
	_mi(ship, _box(Vector3(SALON_X * 2.0, 0.09, 0.07)), gold, Vector3(0, 1.02, SALON_Z1 - 0.01))
	for sx in [-1.0, 1.0]:
		_wall_panel(Vector3(sx * 3.6, 2.1, SALON_Z1 - 0.03), Vector3(1.8, 1.7, 0.04), 0.0, cream, gold)
	_build_fireplace()
	# plafond met balken
	var ceil_m := EM.plain(Color(0.8, 0.75, 0.65), 0.8, 0.0, "mc_ceiling")
	_mi(ship, _box(Vector3(SALON_X * 2.0 + 0.6, 0.2, SALON_Z1 - SALON_Z0 + 0.6)), ceil_m, Vector3(0, CEIL_Y + 0.1, (SALON_Z0 + SALON_Z1) * 0.5))
	for i in 5:
		_mi(ship, _box(Vector3(SALON_X * 2.0, 0.14, 0.22)), gold, Vector3(0, CEIL_Y - 0.06, lerpf(SALON_Z0 + 0.4, SALON_Z1 - 0.4, i / 4.0)))
	for sx in [-1.0, 0.0, 1.0]:
		_mi(ship, _box(Vector3(0.22, 0.14, SALON_Z1 - SALON_Z0)), gold, Vector3(sx * 4.6, CEIL_Y - 0.06, (SALON_Z0 + SALON_Z1) * 0.5))

func _wall_panel(pos: Vector3, size: Vector3, yaw: float, fill: Material, gold: Material) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw
	ship.add_child(root)
	var w := size.x if absf(yaw) < 1.0 else size.z
	var h := size.y
	_mi(root, _box(Vector3(size.x + 0.12, size.y + 0.12, 0.03)), gold, Vector3.ZERO)
	_mi(root, _box(Vector3(size.x - 0.12, size.y - 0.12, 0.05)), fill, Vector3.ZERO)
	# binnenlijst
	_mi(root, _box(Vector3(size.x - 0.34, size.y - 0.34, 0.015)), gold, Vector3(0, 0, 0.03))
	_mi(root, _box(Vector3(size.x - 0.44, size.y - 0.44, 0.02)), fill, Vector3(0, 0, 0.035))

func _build_fireplace() -> void:
	var root := Node3D.new()
	root.position = Vector3(0, 0, SALON_Z1 - 0.28)
	ship.add_child(root)
	var marble := _make_marble(Color(0.82, 0.78, 0.7), Color(0.4, 0.36, 0.3), 2.6, 0.14, 0.55)
	var gold := EM.metal(Color(0.98, 0.72, 0.3), 0.22, "mc_gold")
	_mi(root, _box(Vector3(2.4, 1.35, 0.22)), marble, Vector3(0, 0.675, 0))
	_mi(root, _box(Vector3(2.7, 0.12, 0.42)), marble, Vector3(0, 1.4, 0.1))
	_mi(root, _box(Vector3(2.5, 0.06, 0.12)), gold, Vector3(0, 1.35, 0.2))
	_mi(root, _box(Vector3(1.3, 0.95, 0.12)), EM.plain(Color(0.02, 0.02, 0.02), 0.5, 0.0, "mc_firebox"), Vector3(0, 0.55, 0.14))
	# haardvuur: gloed en oven
	var ember := EM.emissive(Color(1.0, 0.45, 0.14), 2.6, "mc_ember")
	_mi(root, _box(Vector3(1.05, 0.16, 0.08)), ember, Vector3(0, 0.16, 0.17), Vector3.ZERO, Vector3.ONE, false)
	for k in 5:
		_mi(root, _box(Vector3(0.16, 0.05, 0.08)), ember, Vector3(-0.36 + k * 0.18, 0.25 + 0.04 * sin(k * 2.1), 0.17), Vector3(0, 0, 30.0 * (k % 2 * 2 - 1)), Vector3.ONE, false)
	var fl := OmniLight3D.new()
	fl.position = Vector3(0, 0.55, 0.55)
	fl.light_color = Color(1.0, 0.5, 0.2)
	fl.omni_range = 5.0
	fl.omni_attenuation = 1.4
	fl.shadow_enabled = false
	fl.light_specular = 0.35
	root.add_child(fl)
	_add_flicker(fl, 1.0, 2.0, 0.16)
	# schoorsteenmantel: kandelaar, klok
	_mi(root, _box(Vector3(0.28, 0.4, 0.1)), gold, Vector3(0, 1.66, 0.02))
	_mi(root, _cyl(0.13, 0.02, 24), EM.plain(Color(0.9, 0.88, 0.82), 0.3, 0.0, "mc_dial"), Vector3(0, 1.7, 0.08), Vector3(90, 0, 0))
	lanterns.append(_candle(root, Vector3(-0.85, 1.46, 0.08), 0.22, 0.35, 2.6))
	lanterns.append(_candle(root, Vector3(0.85, 1.46, 0.08), 0.22, 0.35, 2.6))

func _lanterns_append(n) -> void:
	if n is OmniLight3D:
		lanterns.append(n)

# ------------------------------------------------------------------ ramen, gordijnen, zuilen

func _build_windows_and_curtains() -> void:
	var ivory: Material = EM.pbr("rough_linen", Color(0.72, 0.58, 0.38), 3.0, 0.05, true, "mc_wall_gold")
	var wainscot := EM.pbr("lacquered_cherry_wood", Color(0.36, 0.23, 0.15), 1.4, 0.05, true, "mc_walnut")
	var gold := EM.metal(Color(0.98, 0.72, 0.3), 0.22, "mc_gold")
	# kozijnkruis in mat brons (niet spiegelend): de felle ster boven de dealer verdwijnt (review VT-090)
	var mullion := StandardMaterial3D.new()
	mullion.albedo_color = Color(0.24, 0.18, 0.11)
	mullion.roughness = 0.62
	mullion.metallic = 0.15
	mullion.metallic_specular = 0.25
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.1, 0.13, 0.18, 0.12)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.02
	glass.metallic = 0.2
	glass.metallic_specular = 1.0
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var wall_z := SALON_Z0
	var win_cx := [-4.2, 0.0, 4.2]
	var ww := 1.75
	var wy0 := 0.95
	var wy1 := 3.2
	var wall_h := CEIL_Y
	# muurdelen: onder de ramen, boven de ramen, tussen de ramen en de hoeken
	_mi(ship, _box(Vector3(SALON_X * 2.0, wy0, 0.24)), wainscot, Vector3(0, wy0 * 0.5, wall_z - 0.12))
	_mi(ship, _box(Vector3(SALON_X * 2.0, 0.1, 0.3)), gold, Vector3(0, wy0, wall_z - 0.08))
	_mi(ship, _box(Vector3(SALON_X * 2.0, wall_h - wy1, 0.24)), ivory, Vector3(0, (wall_h + wy1) * 0.5, wall_z - 0.12))
	# plint en lambriseringspanelen onder de ramen: muur, plint en vloer blijven drie leesbare vlakken (review VT-091)
	var plinth := EM.pbr("rough_linen", Color(0.84, 0.76, 0.6), 4.0, 0.0, true, "mc_plinth")
	_mi(ship, _box(Vector3(SALON_X * 2.0, 0.17, 0.1)), plinth, Vector3(0, 0.085, wall_z + 0.03))
	_mi(ship, _box(Vector3(SALON_X * 2.0, 0.035, 0.12)), gold, Vector3(0, 0.185, wall_z + 0.03))
	var edges := [-SALON_X, -4.2 - ww * 0.5, -4.2 + ww * 0.5, 0.0 - ww * 0.5, 0.0 + ww * 0.5, 4.2 - ww * 0.5, 4.2 + ww * 0.5, SALON_X]
	for i in [0, 2, 4, 6]:
		var x0: float = edges[i]
		var x1: float = edges[i + 1]
		if x1 - x0 > 0.02:
			_mi(ship, _box(Vector3(x1 - x0, wy1 - wy0, 0.24)), ivory, Vector3((x0 + x1) * 0.5, (wy0 + wy1) * 0.5, wall_z - 0.12))
	# ramen: glas, kozijn, gordijnen
	for cx in win_cx:
		_mi(ship, _box(Vector3(ww, wy1 - wy0, 0.02)), glass, Vector3(cx, (wy0 + wy1) * 0.5, wall_z - 0.06), Vector3.ZERO, Vector3.ONE, false)
		for sx in [-1.0, 1.0]:
			_mi(ship, _box(Vector3(0.09, wy1 - wy0 + 0.1, 0.16)), gold, Vector3(cx + sx * (ww * 0.5 + 0.02), (wy0 + wy1) * 0.5, wall_z - 0.05))
		_mi(ship, _box(Vector3(ww + 0.2, 0.1, 0.18)), gold, Vector3(cx, wy1 + 0.03, wall_z - 0.05))
		_mi(ship, _box(Vector3(ww + 0.24, 0.08, 0.24)), gold, Vector3(cx, wy0 - 0.02, wall_z))
		# verticale stijl uit de middenas (de rechterhelft is breder) en de tussenlat hoog boven de gezichten
		var mx: float = float(cx) + ww * 0.2
		_mi(ship, _box(Vector3(0.035, wy1 - wy0, 0.06)), mullion, Vector3(mx, (wy0 + wy1) * 0.5, wall_z - 0.03))
		_mi(ship, _box(Vector3(ww, 0.035, 0.06)), mullion, Vector3(cx, wy0 + 1.55, wall_z - 0.03))
		# lambriseringspaneel onder het raam met gouden lijstje
		_mi(ship, _box(Vector3(ww - 0.28, 0.5, 0.025)), plinth, Vector3(cx, 0.56, wall_z + 0.015))
		for sx2 in [-1.0, 1.0]:
			_mi(ship, _box(Vector3(0.03, 0.56, 0.035)), gold, Vector3(cx + sx2 * (ww * 0.5 - 0.14), 0.56, wall_z + 0.02))
		_mi(ship, _box(Vector3(ww - 0.28, 0.03, 0.035)), gold, Vector3(cx, 0.84, wall_z + 0.02))
		_mi(ship, _box(Vector3(ww - 0.28, 0.03, 0.035)), gold, Vector3(cx, 0.28, wall_z + 0.02))
		# fluweelgordijnen links en rechts
		for sx in [-1.0, 1.0]:
			_curtain(Vector3(cx + sx * (ww * 0.5 + 0.28), wy0 - 0.15, wall_z + 0.22), 0.62, wy1 - wy0 + 0.55, 7.0, 0.07)
			# gouden koord en kwast
			_mi(ship, _cyl(0.022, 0.22, 12), gold, Vector3(cx + sx * (ww * 0.5 + 0.28), wy0 + 1.45, wall_z + 0.32))
			_mi(ship, _box(Vector3(0.7, 0.16, 0.14)), gold, Vector3(cx + sx * (ww * 0.5 + 0.28), wy0 + 1.62, wall_z + 0.3))
		# gordijnroede
		_mi(ship, _cyl(0.03, ww + 1.4, 12), gold, Vector3(cx, wy1 + 0.22, wall_z + 0.2), Vector3(0, 0, 90))
		_mi(ship, SphereMesh.new(), gold, Vector3(cx - (ww * 0.5 + 0.72), wy1 + 0.22, wall_z + 0.2), Vector3.ZERO, Vector3.ONE * 0.08)
		_mi(ship, SphereMesh.new(), gold, Vector3(cx + (ww * 0.5 + 0.72), wy1 + 0.22, wall_z + 0.2), Vector3.ZERO, Vector3.ONE * 0.08)
	# zacht strijklicht langs de achterwand: scheidt houtwerk, plint en vloer zonder de speelzone te storen.
	# Ook in het midden (achter de dealer), zodat de strook onder de ramen nergens dichtklapt (review VT-091).
	for lx in [-5.2, -2.6, 0.0, 2.6, 5.2]:
		var wl := OmniLight3D.new()
		wl.position = Vector3(lx, 0.5, wall_z + 0.62)
		wl.light_color = Color(1.0, 0.8, 0.58)
		wl.light_energy = 0.46
		wl.omni_range = 3.0
		wl.omni_attenuation = 1.45
		wl.shadow_enabled = false
		wl.light_specular = 0.12
		ship.add_child(wl)

func _curtain(pos: Vector3, width: float, height: float, pleats: float, depth: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://game/shaders/curtain.gdshader")
	m.set_shader_parameter("pleats", pleats)
	m.set_shader_parameter("depth", depth)
	m.set_shader_parameter("color", Color(0.28, 0.035, 0.05))
	curtain_mats.append(m)
	var pm := PlaneMesh.new()
	pm.size = Vector2(width, height)
	pm.subdivide_width = 36
	pm.subdivide_depth = 6
	pm.orientation = PlaneMesh.FACE_Z
	_mi(ship, pm, m, pos + Vector3(0, height * 0.5, 0), Vector3.ZERO, Vector3.ONE, false)

func _build_columns_and_ceiling() -> void:
	var marble := _make_marble(Color(0.78, 0.73, 0.62), Color(0.36, 0.31, 0.25), 1.6, 0.14, 0.62)
	var gold := EM.metal(Color(0.98, 0.72, 0.3), 0.22, "mc_gold")
	var shaft := PackedVector2Array([
		Vector2(0, 0), Vector2(0.28, 0), Vector2(0.28, 0.12), Vector2(0.23, 0.18), Vector2(0.22, 0.3),
		Vector2(0.2, CEIL_Y - 0.5), Vector2(0.24, CEIL_Y - 0.42), Vector2(0.3, CEIL_Y - 0.3), Vector2(0.3, CEIL_Y - 0.18), Vector2(0, CEIL_Y - 0.18)])
	var base_prof := PackedVector2Array([Vector2(0, 0), Vector2(0.34, 0), Vector2(0.34, 0.1), Vector2(0.3, 0.14), Vector2(0.3, 0.22), Vector2(0, 0.22)])
	var cap_prof := PackedVector2Array([Vector2(0, 0), Vector2(0.26, 0), Vector2(0.3, 0.08), Vector2(0.4, 0.14), Vector2(0.42, 0.24), Vector2(0, 0.24)])
	var shaft_mesh := MeshUtil.lathe(shaft, 28)
	var base_mesh := MeshUtil.lathe(base_prof, 28)
	var cap_mesh := MeshUtil.lathe(cap_prof, 28)
	for p in [Vector3(-2.35, 0, -3.9), Vector3(2.35, 0, -3.9), Vector3(-6.4, 0, -3.9), Vector3(6.4, 0, -3.9)]:
		_mi(ship, shaft_mesh, marble, p)
		_mi(ship, base_mesh, marble, p)
		_mi(ship, cap_mesh, gold, p + Vector3(0, CEIL_Y - 0.42, 0))
		# goudband onder het kapiteel
		_mi(ship, _cyl(0.225, 0.06, 28), gold, p + Vector3(0, CEIL_Y - 0.56, 0))

# ------------------------------------------------------------------ kroonluchter

func _build_chandelier() -> void:
	_chandelier = Node3D.new()
	_chandelier.name = "Chandelier"
	_chandelier.position = Vector3(0, 0, 0)
	ship.add_child(_chandelier)
	var gold := EM.metal(Color(0.98, 0.74, 0.34), 0.22, "mc_gold")
	var brass_dark := EM.metal(Color(0.36, 0.27, 0.13), 0.4, "mc_brass_dark")
	# ketting en stam
	for k in 7:
		var y := CEIL_Y - 0.08 - k * 0.1
		var link := MeshUtil.rounded_box(Vector3(0.05, 0.085, 0.016), 0.014, 2)
		_mi(_chandelier, link, gold, Vector3(0, y, 0), Vector3(0, 90.0 * (k % 2), 25.0 if k % 2 == 0 else -25.0))
	_mi(_chandelier, _cyl(0.05, 0.26, 20), gold, Vector3(0, 2.98, 0))
	_mi(_chandelier, MTorus(0.26, 0.035), gold, Vector3(0, 2.86, 0))
	# ringen met kaarslampen en kristallen
	var ring_mesh := MeshUtil.oval_tube(0.95, 0.95, 0.018, 0.0, 72, 10)
	_mi(_chandelier, ring_mesh, gold, Vector3(0, 2.74, 0))
	_mi(_chandelier, MeshUtil.oval_tube(0.55, 0.55, 0.014, 0.0, 56, 8), gold, Vector3(0, 2.9, 0))
	# spaken
	for i in 8:
		var a := TAU * i / 8.0
		var p1 := Vector3(cos(a) * 0.05, 2.96, sin(a) * 0.05)
		var p2 := Vector3(cos(a) * 0.95, 2.74, sin(a) * 0.95)
		_mi(_chandelier, P.tube(PackedVector3Array([p1, p1.lerp(p2, 0.5) + Vector3(0, -0.09, 0), p2]), 0.01, 6), gold)
	crystal_mat = EM.emissive(Color(1.0, 0.86, 0.64), 2.6, "mc_crystal")
	crystal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crystal_mat.albedo_color = Color(1.0, 0.92, 0.78, 0.85)
	crystal_mat.metallic = 0.2
	crystal_mat.roughness = 0.04
	sconce_mat = EM.emissive(Color(1.0, 0.84, 0.6), 4.2, "mc_bulb")
	var bulb := SphereMesh.new()
	bulb.radius = 0.03
	bulb.height = 0.09
	bulb.radial_segments = 10
	bulb.rings = 5
	var drop := MeshUtil.lathe(PackedVector2Array([Vector2(0, 0.0), Vector2(0.01, 0.012), Vector2(0.018, 0.045), Vector2(0.012, 0.085), Vector2(0.0, 0.1)]), 8)
	var bulbs: Array = []
	var drops: Array = []
	for i in 12:
		var a := TAU * i / 12.0
		var r := 0.95
		var p := Vector3(cos(a) * r, 2.76, sin(a) * r)
		# kaarshouder + lamp
		_mi(_chandelier, _cyl(0.035, 0.05, 12), gold, p + Vector3(0, 0.03, 0))
		var wax := EM.plain(Color(0.94, 0.9, 0.82), 0.5, 0.0, "mc_chand_wax")
		_mi(_chandelier, _cyl(0.016, 0.1, 10), wax, p + Vector3(0, 0.1, 0))
		bulbs.append(Transform3D(Basis.IDENTITY, p + Vector3(0, 0.17, 0)))
		for k in 3:
			var a2 := a + (k - 1) * 0.11
			drops.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.9, 0.7 + 0.3 * k, 0.9)), Vector3(cos(a2) * (r + 0.045), 2.68 - k * 0.05, sin(a2) * (r + 0.045))))
	for i in 8:
		var a3 := TAU * i / 8.0 + 0.2
		var p3 := Vector3(cos(a3) * 0.55, 2.92, sin(a3) * 0.55)
		bulbs.append(Transform3D(Basis.IDENTITY, p3 + Vector3(0, 0.15, 0)))
		drops.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.9, 1.0, 0.9)), p3 + Vector3(0, -0.12, 0)))
	var bm := EM.emissive(Color(1.0, 0.84, 0.6), 4.0, "mc_chand_bulb")
	var mm_b := _multi(_chandelier, bulb, bm, bulbs)
	mm_b.name = "ChandelierBulbs"
	var mm_d := _multi(_chandelier, drop, crystal_mat, drops)
	mm_d.name = "ChandelierDrops"
	# warm licht vanuit de kroonluchter + POEL OP HET VILT MET SCHADUWEN (vervangt de tafellamp)
	chandelier_light = OmniLight3D.new()
	chandelier_light.position = Vector3(0, 2.62, 0)
	chandelier_light.light_color = Color(1.0, 0.8, 0.56)
	chandelier_light.light_energy = 1.15
	chandelier_light.omni_range = 5.5
	chandelier_light.omni_attenuation = 1.1
	chandelier_light.shadow_enabled = false
	chandelier_light.light_specular = 0.4
	ship.add_child(chandelier_light)
	_add_flicker(chandelier_light, 1.12, 0.4, 0.025)
	table_spot = SpotLight3D.new()
	table_spot.name = "TableSpot"
	table_spot.position = Vector3(0, 2.78, -0.02)
	table_spot.rotation_degrees = Vector3(-90, 0, 0)
	# review C67/C68: bredere, minder rood-warme poel voor de onderste tafelhelft en de gezichten
	table_spot.light_color = Color(1.0, 0.88, 0.75)
	table_spot.light_energy = 5.4
	table_spot.light_size = 0.2
	table_spot.light_specular = 0.4
	table_spot.spot_range = 3.8
	table_spot.spot_angle = 50.0
	table_spot.spot_angle_attenuation = 1.1
	table_spot.spot_attenuation = 0.45
	table_spot.shadow_enabled = true
	table_spot.shadow_bias = 0.02
	table_spot.shadow_normal_bias = 0.6
	table_spot.light_volumetric_fog_energy = 0.3
	ship.add_child(table_spot)
	table_fill = OmniLight3D.new()
	table_fill.name = "SalonFill"
	# review C67: lager en dichter bij de spelerskant, koeler en sterker
	table_fill.position = Vector3(0, 1.75, 2.5)
	table_fill.light_color = Color(0.88, 0.9, 1.0)
	table_fill.light_energy = 0.82
	table_fill.light_specular = 0.2
	table_fill.omni_range = 9.0
	table_fill.shadow_enabled = false
	ship.add_child(table_fill)
	seat_light = SpotLight3D.new()
	seat_light.name = "ActiveSeatLight"
	seat_light.light_color = Color(1.0, 0.93, 0.84)
	seat_light.light_energy = 0.0
	seat_light.light_specular = 0.25
	seat_light.spot_range = 3.0
	seat_light.spot_angle = 21.0
	seat_light.spot_angle_attenuation = 1.8
	seat_light.shadow_enabled = false
	seat_light.light_volumetric_fog_energy = 0.0
	seat_light.visible = false
	ship.add_child(seat_light)

func MTorus(radius: float, tube: float) -> ArrayMesh:
	return MeshUtil.oval_tube(radius, radius, tube, 0.0, 40, 10)

# ------------------------------------------------------------------ meubels, sconces, schilderijen

func _build_furniture() -> void:
	var gold := EM.metal(Color(0.98, 0.72, 0.3), 0.22, "mc_gold")
	var velvet := EM.velvet(Color(0.34, 0.05, 0.065))
	var marble := _make_marble(Color(0.84, 0.8, 0.72), Color(0.44, 0.4, 0.34), 3.0, 0.14, 0.55)
	# klassieke clubfauteuils bij de gastenplekken (rechts)
	for g in [[Vector3(6.35, 0, -2.66), 78.0], [Vector3(6.35, 0, -1.98), 98.0]]:
		_classic_chair(g[0], g[1], velvet, gold)
	# marmeren bijzettafel ernaast
	var lt := Node3D.new()
	lt.position = Vector3(5.75, 0, -2.35)
	ship.add_child(lt)
	_mi(lt, _cyl(0.06, 0.62, 20), gold, Vector3(0, 0.31, 0))
	_mi(lt, _cyl(0.34, 0.045, 32), marble, Vector3(0, 0.64, 0))
	_ice_bucket(lt, Vector3(-0.05, 0.665, -0.08), true)
	_glass(lt, "coupe", Vector3(0.14, 0.665, 0.1), Color(0.95, 0.85, 0.5, 0.55), 0.8)
	_candle(lt, Vector3(0.08, 0.665, -0.16), 0.13, 0.26, 2.2)
	# klassieke sideboard langs de rechterwand
	var sb := Node3D.new()
	sb.position = Vector3(SALON_X - 0.55, 0, 2.9)
	ship.add_child(sb)
	var wood := EM.pbr("lacquered_cherry_wood", Color(0.3, 0.18, 0.12), 1.2, 0.02, true, "mc_sideboard")
	_mi(sb, MeshUtil.rounded_box(Vector3(0.75, 0.95, 3.2), 0.03, 3), wood, Vector3(0, 0.475, 0))
	_mi(sb, _box(Vector3(0.8, 0.06, 3.3)), marble, Vector3(0, 0.98, 0))
	_mi(sb, _box(Vector3(0.06, 0.03, 3.1)), gold, Vector3(0.38, 0.2, 0))
	for k in 3:
		_mi(sb, _box(Vector3(0.03, 0.03, 0.18)), gold, Vector3(0.4, 0.62, -0.9 + k * 0.9))
	_ice_bucket(sb, Vector3(0.0, 1.01, -0.9), true)
	_ice_bucket(sb, Vector3(0.0, 1.01, -0.45), true)
	_decanter(sb, Vector3(0.05, 1.01, 0.2))
	_glass(sb, "flute", Vector3(-0.15, 1.015, 0.55), Color(0.95, 0.86, 0.5, 0.5), 0.75)
	_glass(sb, "flute", Vector3(0.1, 1.015, 0.75), Color(0.95, 0.86, 0.5, 0.5), 0.75)
	lanterns.append(_candle(sb, Vector3(-0.05, 1.01, 1.2), 0.2, 0.32, 2.4))
	# ronde speeltafel met roulette (links, klassiek casino) — buiten de tafelcamera's
	var rt := Node3D.new()
	rt.position = Vector3(-5.4, 0, 2.3)
	ship.add_child(rt)
	_mi(rt, _cyl(0.45, 0.08, 32), wood, Vector3(0, 0.82, 0))
	_mi(rt, _cyl(0.07, 0.78, 20), wood, Vector3(0, 0.4, 0))
	_mi(rt, _cyl(0.36, 0.04, 28), wood, Vector3(0, 0.02, 0))
	var felt_g := EM.plain(Color(0.03, 0.2, 0.11), 0.95, 0.0, "mc_roulette_felt")
	_mi(rt, _cyl(0.38, 0.012, 32), felt_g, Vector3(0, 0.865, 0))
	_mi(rt, _cyl(0.33, 0.05, 32), gold, Vector3(0, 0.885, 0))
	_mi(rt, _cyl(0.29, 0.06, 32), wood, Vector3(0, 0.9, 0))
	_mi(rt, _cyl(0.25, 0.075, 32), EM.plain(Color(0.5, 0.05, 0.04), 0.5, 0.0, "mc_roulette_red"), Vector3(0, 0.915, 0))
	_mi(rt, _cyl(0.04, 0.1, 16), gold, Vector3(0, 0.96, 0))
	_mi(rt, _cyl(0.005, 0.36, 8), gold, Vector3(0.1, 1.0, 0.05), Vector3(0, 0, 70))
	# champagne-emmer en glazen op de speeltafel
	_glass(rt, "coupe", Vector3(0.3, 0.87, 0.16), Color(0.95, 0.85, 0.5, 0.55), 0.7)
	_candle(rt, Vector3(-0.28, 0.87, 0.18), 0.16, 0.28, 2.2)
	# banken langs de wanden? een bankje tegen de linkerwand
	_mi(ship, MeshUtil.rounded_box(Vector3(0.85, 0.4, 2.8), 0.07, 4), EM.velvet(Color(0.34, 0.05, 0.065)), Vector3(-SALON_X + 0.55, 0.24, -1.2))
	_mi(ship, MeshUtil.rounded_box(Vector3(0.22, 0.55, 2.8), 0.07, 4), wood, Vector3(-SALON_X + 0.16, 0.62, -1.2))

func _classic_chair(pos: Vector3, yaw: float, velvet: Material, gold: Material) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw
	ship.add_child(root)
	# zitting en rug (fluweel), vergulde poten en armleuningen
	_mi(root, MeshUtil.rounded_box(Vector3(0.62, 0.16, 0.6), 0.07, 4), velvet, Vector3(0, 0.44, 0))
	_mi(root, MeshUtil.rounded_box(Vector3(0.62, 0.7, 0.15), 0.07, 4), velvet, Vector3(0, 0.78, 0.32), Vector3(-8, 0, 0))
	for sx in [-1.0, 1.0]:
		_mi(root, MeshUtil.rounded_box(Vector3(0.11, 0.32, 0.58), 0.05, 3), velvet, Vector3(sx * 0.33, 0.62, 0.0))
		_mi(root, _cyl(0.025, 0.36, 10), gold, Vector3(sx * 0.27, 0.18, 0.24))
		_mi(root, _cyl(0.025, 0.36, 10), gold, Vector3(sx * 0.27, 0.18, -0.24))
		_mi(root, SphereMesh.new(), gold, Vector3(sx * 0.36, 0.79, 0.24), Vector3.ZERO, Vector3.ONE * 0.06)
	_mi(root, _box(Vector3(0.66, 0.04, 0.62)), gold, Vector3(0, 0.36, 0))

func _build_sconces_and_paintings() -> void:
	# vergulde wandlampen (zijwanden)
	for sx in [-1.0, 1.0]:
		for z in [-2.6, 0.2, 3.0]:
			_sconce(Vector3(sx * (SALON_X - 0.06), 2.05, z), 90.0 if sx < 0 else -90.0)
	# schilderijen aan de zijwanden en achterwand
	_painting(Vector3(-SALON_X + 0.05, 2.15, -0.9), Vector3(1.75, 1.25, 0.05), 90.0)
	_painting(Vector3(-SALON_X + 0.05, 2.15, 2.2), Vector3(1.4, 1.05, 0.05), 90.0)
	_painting(Vector3(SALON_X - 0.05, 2.15, -0.2), Vector3(1.8, 1.3, 0.05), -90.0)
	_painting(Vector3(SALON_X - 0.05, 2.15, 3.4), Vector3(1.4, 1.05, 0.05), -90.0)
	_painting(Vector3(-4.8, 2.3, SALON_Z1 - 0.05), Vector3(1.5, 1.2, 0.05), 180.0)
	_painting(Vector3(4.8, 2.3, SALON_Z1 - 0.05), Vector3(1.5, 1.2, 0.05), 180.0)

func _sconce(pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw
	ship.add_child(root)
	var gold := EM.metal(Color(0.98, 0.72, 0.3), 0.22, "mc_gold")
	_mi(root, _box(Vector3(0.16, 0.3, 0.05)), gold, Vector3(0, 0, 0.02))
	_mi(root, P.tube(PackedVector3Array([Vector3(0, 0.02, 0.04), Vector3(0, 0.1, 0.2), Vector3(0, 0.24, 0.26)]), 0.016, 8), gold)
	var shade := MeshUtil.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.09, 0), Vector2(0.12, 0.16), Vector2(0.095, 0.22), Vector2(0, 0.22)]), 20)
	if sconce_mat == null:
		sconce_mat = EM.emissive(Color(1.0, 0.84, 0.6), 4.2, "mc_bulb")
	_mi(root, shade, sconce_mat, Vector3(0, 0.24, 0.26), Vector3.ZERO, Vector3.ONE, false)
	var l := OmniLight3D.new()
	l.position = Vector3(0, 0.42, 0.62)
	l.light_color = Color(1.0, 0.78, 0.52)
	l.omni_range = 4.0
	l.omni_attenuation = 1.9
	l.shadow_enabled = false
	l.light_specular = 0.25
	root.add_child(l)
	_add_flicker(l, 0.32, randf() * 20.0, 0.05)
	lanterns.append(l)

func _painting(pos: Vector3, frame: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw
	ship.add_child(root)
	var gold := EM.metal(Color(0.98, 0.72, 0.3), 0.22, "mc_gold")
	_mi(root, _box(Vector3(frame.x + 0.14, frame.y + 0.14, 0.05)), gold, Vector3(0, 0, 0))
	_mi(root, _box(Vector3(frame.x + 0.04, frame.y + 0.04, 0.06)), EM.plain(Color(0.4, 0.3, 0.12), 0.4, 0.8, "mc_frame_inner"), Vector3(0, 0, 0))
	var art := ShaderMaterial.new()
	art.shader = load("res://game/shaders/env_art.gdshader")
	_mi(root, _box(Vector3(frame.x, frame.y, 0.02)), art, Vector3(0, 0, 0.04), Vector3.ZERO, Vector3.ONE, false)

func _build_decor() -> void:
	# palmen in marmeren urnen en kleinere planten
	var marble := _make_marble(Color(0.84, 0.8, 0.72), Color(0.44, 0.4, 0.34), 3.0, 0.16, 0.5)
	var urn := PackedVector2Array([Vector2(0, 0), Vector2(0.2, 0), Vector2(0.21, 0.03), Vector2(0.14, 0.1), Vector2(0.18, 0.34), Vector2(0.24, 0.44), Vector2(0.22, 0.48), Vector2(0, 0.48)])
	var urn_mesh := MeshUtil.lathe(urn, 32)
	for spot in [[Vector3(-5.9, 0, -3.2), "_d", 1.0, 30.0], [Vector3(5.9, 0, -3.2), "_c", 1.1, 160.0], [Vector3(-5.9, 0, 5.4), "_b", 1.15, 80.0], [Vector3(5.9, 0, 5.4), "_a", 1.0, 210.0]]:
		var root := Node3D.new()
		root.position = spot[0]
		ship.add_child(root)
		_mi(root, urn_mesh, marble)
		_mi(root, P.cyl(0.21, 0.01, 20), EM.plain(Color(0.06, 0.05, 0.04), 1.0, 0.0, "mc_soil"), Vector3(0, 0.465, 0), Vector3.ZERO, Vector3.ONE, false)
		var tree := P.model("pachira_aquatica_01", ["bark" + spot[1], "leaves" + spot[1]])
		P.place(root, tree, Vector3(0, 0.44, 0), spot[3], spot[2])
	P.place(ship, P.model("potted_plant_04"), Vector3(2.2, 0, 5.7), 30.0, 1.05)
	P.place(ship, P.model("potted_plant_02"), Vector3(-2.2, 0, 5.7), 160.0, 1.25)

## Tafelstijl (review VT-093): dieprood leer op de rand en warm mahonie, goud blijft; vilt en logo blijven gelijk.
func table_style() -> Dictionary:
	var rail := Mats.leather(Color(0.34, 0.045, 0.035), true)
	var wood := Mats.wood(Color(0.09, 0.03, 0.02), Color(0.30, 0.12, 0.07), 0, 55.0, 3.0)
	var wood_v := Mats.wood(Color(0.09, 0.03, 0.02), Color(0.30, 0.12, 0.07), 1, 50.0, 3.0)
	return {"wood": wood, "wood_v": wood_v, "rail": rail}

func _build_outside() -> void:
	# Baai bij schemering: donker water, een gebogen kade met lantaarns en mastlichten van boten, lage kust en
	# heuvelrand ver erachter. Duidelijk anders dan de skyline van het penthouse (review VT-089).
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.075, 0.10, 0.16)
	water.roughness = 0.06
	water.metallic = 0.65
	water.metallic_specular = 0.85
	var bay := PlaneMesh.new()
	bay.size = Vector2(900.0, 900.0)
	var bay_mi := _mi(world, bay, water, Vector3(0, -2.8, -260.0))
	bay_mi.name = "BayWater"
	bay_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# gebogen kade (boog om de baai) met lantaarns en zachte reflectiestrepen op het water
	var quay_mat := EM.plain(Color(0.1, 0.09, 0.08), 0.9, 0.0, "mc_quay")
	var lamp_mat := EM.emissive(Color(1.0, 0.76, 0.42), 4.4, "mc_quay_lamp")
	lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var streak_mat := StandardMaterial3D.new()
	streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	streak_mat.albedo_color = Color(1.0, 0.62, 0.3, 0.24)
	streak_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var streak_mesh := QuadMesh.new()
	streak_mesh.size = Vector2(0.7, 8.5)
	var quay_r := 104.0
	var quay_n := 42
	var a0 := deg_to_rad(-54.0)
	var a1 := deg_to_rad(54.0)
	var seg_len := quay_r * (a1 - a0) / quay_n + 0.35
	var lamp_sphere := SphereMesh.new()
	lamp_sphere.radius = 0.78
	lamp_sphere.height = 1.56
	lamp_sphere.radial_segments = 10
	lamp_sphere.rings = 5
	for i in quay_n:
		var a := lerpf(a0, a1, (i + 0.5) / quay_n)
		var p := Vector3(sin(a) * quay_r, -2.2, -cos(a) * quay_r)
		var seg := _mi(world, _box(Vector3(seg_len, 1.6, 3.4)), quay_mat, p, Vector3(0, -rad_to_deg(a), 0))
		seg.name = "Quay"
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i % 2 == 1:
			var lp := Vector3(sin(a) * (quay_r - 0.8), -0.55, -cos(a) * (quay_r - 0.8))
			_mi(world, _cyl(0.07, 1.3, 8), quay_mat, lp + Vector3(0, -0.65, 0), Vector3.ZERO, Vector3.ONE, false)
			var lm := _mi(world, lamp_sphere, lamp_mat, lp, Vector3.ZERO, Vector3.ONE * 0.9, false)
			lm.name = "QuayLamp"
			var st := _mi(world, streak_mesh, streak_mat, Vector3(lp.x, -2.4, lp.z + 2.2), Vector3.ZERO, Vector3.ONE, false)
			st.name = "QuayGlint"
	# mastlichten van boten in de baai (donkere rompen, slanke masten, warme toplichten, enkele zeilen)
	var hull_mat := EM.plain(Color(0.03, 0.032, 0.04), 0.55, 0.0, "mc_boat_hull")
	var mast_mat := EM.plain(Color(0.05, 0.05, 0.055), 0.6, 0.2, "mc_boat_mast")
	var sail_mat := StandardMaterial3D.new()
	sail_mat.albedo_color = Color(0.62, 0.56, 0.5)
	sail_mat.roughness = 0.95
	sail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sail_mat.backlight_enabled = true
	sail_mat.backlight = Color(0.5, 0.42, 0.36)
	var mast_light := EM.emissive(Color(1.0, 0.86, 0.62), 5.0, "mc_mast_light")
	mast_light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mast_sphere := SphereMesh.new()
	mast_sphere.radius = 0.34
	mast_sphere.height = 0.68
	mast_sphere.radial_segments = 8
	mast_sphere.rings = 4
	var sail_mesh := ArrayMesh.new()
	var sarr := []
	sarr.resize(Mesh.ARRAY_MAX)
	sarr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1.7, 0.0, 0.0), Vector3(1.7, 0.0, 0.0), Vector3(0.0, 5.6, 0.0)])
	sarr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1)])
	sail_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sarr)
	for i in 15:
		var bx := rng.randf_range(-48.0, 48.0)
		var bz := rng.randf_range(-88.0, -26.0)
		var bl := rng.randf_range(4.5, 8.0)
		var bw := rng.randf_range(1.5, 2.3)
		var yaw := rng.randf_range(-30.0, 30.0)
		var hull := _mi(world, MeshUtil.rounded_box(Vector3(bl, 0.9, bw), 0.15, 2), hull_mat, Vector3(bx, -2.45, bz), Vector3(0, yaw, 0))
		hull.name = "Boat"
		hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mi(world, _box(Vector3(bl * 0.32, 0.55, bw * 0.62)), hull_mat, Vector3(bx, -1.95, bz), Vector3(0, yaw, 0), Vector3.ONE, false)
		var mh := rng.randf_range(7.0, 12.5)
		_mi(world, _cyl(0.075, mh, 6), mast_mat, Vector3(bx, -2.8 + mh * 0.5, bz), Vector3.ZERO, Vector3.ONE, false)
		if i % 2 == 0:
			var sm := _mi(world, sail_mesh, sail_mat, Vector3(bx, -1.9, bz), Vector3(0, yaw + 90.0, 0), Vector3.ONE, false)
			sm.name = "Sail"
		var top := Vector3(bx, -2.8 + mh + 0.15, bz)
		var ml := _mi(world, mast_sphere, mast_light, top, Vector3.ZERO, Vector3.ONE * 0.85, false)
		ml.name = "MastLight"
		_mi(world, streak_mesh, streak_mat, Vector3(bx, -2.4, bz + 1.6), Vector3.ZERO, Vector3.ONE * 0.8, false)
	# lage kustbebouwing ver achter de baai: donkere silhouetten zonder raamraster (dat maakte van de baai weer
	# een stad, review VT-089), met een handvol losse kustlampjes.
	for i in 5:
		var bx2 := rng.randf_range(-16.0, 16.0)
		var bz2 := rng.randf_range(-46.0, -24.0)
		var bl2 := rng.randf_range(5.5, 9.0)
		var bw2 := rng.randf_range(1.6, 2.4)
		var yaw2 := rng.randf_range(-24.0, 24.0)
		var hull2 := _mi(world, MeshUtil.rounded_box(Vector3(bl2, 0.95, bw2), 0.15, 2), hull_mat, Vector3(bx2, -2.4, bz2), Vector3(0, yaw2, 0))
		hull2.name = "Boat"
		hull2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mi(world, _box(Vector3(bl2 * 0.3, 0.55, bw2 * 0.6)), hull_mat, Vector3(bx2 + 0.4, -1.9, bz2), Vector3(0, yaw2, 0), Vector3.ONE, false)
		var mh2 := rng.randf_range(8.0, 13.0)
		_mi(world, _cyl(0.07, mh2, 6), mast_mat, Vector3(bx2, -2.75 + mh2 * 0.5, bz2), Vector3.ZERO, Vector3.ONE, false)
		var sm2 := _mi(world, sail_mesh, sail_mat, Vector3(bx2, -1.85, bz2), Vector3(0, yaw2 + 90.0, 0), Vector3.ONE * 1.35, false)
		sm2.name = "Sail"
		var top2 := Vector3(bx2, -2.75 + mh2 + 0.15, bz2)
		var ml2 := _mi(world, mast_sphere, mast_light, top2, Vector3.ZERO, Vector3.ONE * 1.1, false)
		ml2.name = "MastLight"
		_mi(world, streak_mesh, streak_mat, Vector3(bx2, -2.4, bz2 + 1.7), Vector3.ZERO, Vector3.ONE, false)
	var coast_mat := EM.plain(Color(0.024, 0.022, 0.032), 1.0, 0.0, "mc_coast_silhouette")
	for i in 18:
		var a2 := deg_to_rad(lerpf(-68.0, 68.0, float(i) / 17.0) + rng.randf_range(-3.0, 3.0))
		var dist := rng.randf_range(230.0, 320.0)
		var w := rng.randf_range(14.0, 30.0)
		var h := rng.randf_range(3.0, 6.5)
		if i % 8 == 0:
			h *= 1.5
		var pos := Vector3(sin(a2) * dist, -4.5, -cos(a2) * dist)
		var mi := _mi(world, StageKit.uv_box(Vector3(w, h, rng.randf_range(8.0, 14.0))), coast_mat, pos, Vector3(0, rng.randf_range(0, 25), 0))
		mi.name = "CoastBlock"
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# losse kustlampjes langs de kustlijn
	var shore_lamp := EM.emissive(Color(1.0, 0.78, 0.46), 3.0, "mc_shore_lamp")
	shore_lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var shore_sphere := SphereMesh.new()
	shore_sphere.radius = 0.55
	shore_sphere.height = 1.1
	shore_sphere.radial_segments = 8
	shore_sphere.rings = 4
	for i in 14:
		var al := deg_to_rad(lerpf(-64.0, 64.0, float(i) / 13.0) + rng.randf_range(-2.5, 2.5))
		var dl := rng.randf_range(225.0, 280.0)
		var pl := Vector3(sin(al) * dl, -1.6 + rng.randf_range(0.0, 1.2), -cos(al) * dl)
		_mi(world, shore_sphere, shore_lamp, pl, Vector3.ZERO, Vector3.ONE, false)
	# donkere heuvelrand achter de kust: vult de gaten tussen de gebouwen en geeft diepte
	var hill_m := EM.plain(Color(0.022, 0.022, 0.035), 1.0, 0.0, "mc_hill")
	for i in 22:
		var ah := deg_to_rad(lerpf(-82.0, 82.0, float(i) / 21.0))
		var dh := rng.randf_range(310.0, 370.0)
		var hh := rng.randf_range(14.0, 26.0)
		var ph := Vector3(sin(ah) * dh, -16.0, -cos(ah) * dh)
		var mh := _mi(world, StageKit.uv_box(Vector3(rng.randf_range(70.0, 100.0), hh, 40.0)), hill_m, ph, Vector3(0, rng.randf_range(0, 20), 0), Vector3.ONE, false)
		mh.name = "Hill"
		mh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# warme gloed boven de baai (schemering), zacht
	var glow := OmniLight3D.new()
	glow.position = Vector3(0, 8.0, -45.0)
	glow.light_color = Color(1.0, 0.58, 0.34)
	glow.light_energy = 0.7
	glow.omni_range = 90.0
	glow.omni_attenuation = 1.0
	glow.shadow_enabled = false
	glow.light_specular = 0.0
	world.add_child(glow)

# ------------------------------------------------------------------ tijd (blijft avond, subtiel)

func apply_tod(t: float) -> void:
	var late := clampf(t, 0.0, 1.0)
	env.tonemap_exposure = lerpf(1.04, 0.98, late)
	if sconce_mat != null:
		sconce_mat.emission_energy_multiplier = lerpf(3.8, 4.6, late)
	if crystal_mat != null:
		crystal_mat.emission_energy_multiplier = lerpf(2.3, 2.9, late)
	if table_spot != null:
		table_spot.light_energy = lerpf(5.0, 5.6, late)
	if chandelier_light != null:
		_flick[0][1] = lerpf(1.15, 1.32, late)
	for m in curtain_mats:
		(m as ShaderMaterial).set_shader_parameter("t", _clock)
