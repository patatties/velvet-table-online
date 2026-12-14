extends Node3D
## Locatie "Jachtdek bij zonsondergang": teakdek, reling, loungemeubels, lantaarns, zee, lucht, zon en tijdsverloop.
## Alles wat op het schip staat hangt onder `ship` (schommelt subtiel); zee, lucht en zon staan in de wereld.

const MeshUtil = preload("mesh_util.gd")
const Mats = preload("materials.gd")
const Settings = preload("settings.gd")

const DECK_X := 7.0
const DECK_Z0 := -5.2        # achterschip (ver van de camera)
const DECK_Z1 := 5.2
const SEA_Y := -1.95
const SUN_AZIMUTH_DEG := 24.0
const E_START := 11.0         # zonshoogte (graden) bij t = 0 (gouden uur)
const E_END := -16.0          # bij t = 1 (vroege avond)

var ship: Node3D
var world: Node3D
var env: Environment
var world_env: WorldEnvironment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var sky_mat: ShaderMaterial
var sky: Sky
var sea_mat: ShaderMaterial
var lanterns: Array = []       # OmniLight3D
var lantern_glass: StandardMaterial3D
var lantern_flame: StandardMaterial3D
var table_spot: SpotLight3D

var tod := 0.0                 # 0..1
var tod_rate := 1.0 / 2700.0   # per seconde; 0 = bevroren
var sway_on := true
var elev_deg := E_START
var _acc := 0.0
var _clock := 0.0
var _flicker_seed: Array = []

# ------------------------------------------------------------------ opbouw

func build() -> void:
	ship = Node3D.new()
	ship.name = "Ship"
	add_child(ship)
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	_build_sky_and_env()
	_build_sea()
	_build_hull_and_deck()
	_build_rails()
	_build_cabin()
	_build_furniture()
	_build_lanterns()
	_build_table_light()
	apply_tod(tod)

func _mi(parent: Node, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot_deg := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation_degrees = rot_deg
	m.scale = scl
	parent.add_child(m)
	return m

func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

func _cyl(r: float, h: float, seg := 32) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

func _multi(parent: Node, mesh: Mesh, mat: Material, xforms: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	parent.add_child(mmi)

# ------------------------------------------------------------------ lucht, zon, omgeving

func _build_sky_and_env() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://game/shaders/sky.gdshader")
	var cn := FastNoiseLite.new()
	cn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	cn.frequency = 0.012
	cn.fractal_type = FastNoiseLite.FRACTAL_FBM
	cn.fractal_octaves = 5
	cn.fractal_gain = 0.55
	var ct := NoiseTexture2D.new()
	ct.noise = cn
	ct.width = 512
	ct.height = 512
	ct.seamless = true
	sky_mat.set_shader_parameter("cloud_noise", ct)
	sky = Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.08
	env.tonemap_white = 10.0
	env.glow_enabled = true
	env.glow_intensity = 0.32
	env.glow_strength = 0.9
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 2.4
	env.glow_hdr_scale = 1.0
	env.glow_hdr_luminance_cap = 6.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.1
	env.adjustment_saturation = 1.12
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.0011
	env.fog_aerial_perspective = 0.7
	env.fog_sky_affect = 0.0
	env.fog_light_color = Color(0.85, 0.6, 0.45)
	env.fog_light_energy = 1.0
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.004
	env.volumetric_fog_albedo = Color(1.0, 0.86, 0.7)
	env.volumetric_fog_length = 40.0
	env.volumetric_fog_anisotropy = 0.35
	env.volumetric_fog_ambient_inject = 0.4
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 2.0
	env.ssao_power = 1.6
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.4
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.2
	world_env = WorldEnvironment.new()
	world_env.environment = env
	world.add_child(world_env)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.75, 0.45)
	sun.light_energy = 2.2
	sun.light_angular_distance = 0.5
	sun.light_specular = 0.7
	sun.light_volumetric_fog_energy = 1.0
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.4
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 26.0
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.5
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	world.add_child(sun)
	moon = DirectionalLight3D.new()
	moon.name = "Twilight"
	moon.light_color = Color(0.45, 0.55, 0.95)
	moon.light_energy = 0.0
	moon.shadow_enabled = false
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	moon.rotation_degrees = Vector3(-52, 160, 0)
	world.add_child(moon)

func _build_sea() -> void:
	sea_mat = ShaderMaterial.new()
	sea_mat.shader = load("res://game/shaders/sea.gdshader")
	var nn := FastNoiseLite.new()
	nn.frequency = 0.02
	nn.fractal_type = FastNoiseLite.FRACTAL_FBM
	nn.fractal_octaves = 4
	var nt := NoiseTexture2D.new()
	nt.noise = nn
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 4.0
	sea_mat.set_shader_parameter("detail_normal", nt)
	var near := PlaneMesh.new()
	near.size = Vector2(240, 240)
	near.subdivide_width = 480
	near.subdivide_depth = 480
	var n := _mi(world, near, sea_mat, Vector3(0, SEA_Y, 0))
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.extra_cull_margin = 4.0
	var far := PlaneMesh.new()
	far.size = Vector2(20000, 20000)
	far.subdivide_width = 24
	far.subdivide_depth = 24
	var f := _mi(world, far, sea_mat, Vector3(0, SEA_Y - 0.03, 0))
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.extra_cull_margin = 100.0

# ------------------------------------------------------------------ dek, romp, cabine

func _build_hull_and_deck() -> void:
	var w := DECK_X * 2.0 + 0.4
	var d := DECK_Z1 - DECK_Z0 + 0.4
	var cz := (DECK_Z0 + DECK_Z1) * 0.5
	var hull := _mi(ship, _box(Vector3(w, 2.6, d)), Mats.white_paint(), Vector3(0, -1.31, cz))
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var band := Mats.std(Color(0.02, 0.04, 0.09), 0.25)
	_mi(ship, _box(Vector3(w + 0.02, 0.16, d + 0.02)), band, Vector3(0, -1.75, cz))
	_mi(ship, _box(Vector3(w + 0.02, 0.025, d + 0.02)), Mats.brass(), Vector3(0, -0.45, cz))
	# teakdek
	var pm := PlaneMesh.new()
	pm.size = Vector2(DECK_X * 2.0 - 0.1, DECK_Z1 - DECK_Z0 - 0.1)
	var deck := _mi(ship, pm, Mats.teak(), Vector3(0, 0.0, cz))
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# dekrand (gelakt hout)
	var edge_mat := Mats.wood(Color(0.09, 0.04, 0.02), Color(0.24, 0.12, 0.06), 0, 30.0, 3.0)
	_mi(ship, _box(Vector3(w, 0.07, 0.3)), edge_mat, Vector3(0, 0.0, DECK_Z0 + 0.05))
	_mi(ship, _box(Vector3(w, 0.07, 0.3)), edge_mat, Vector3(0, 0.0, DECK_Z1 - 0.05))
	_mi(ship, _box(Vector3(0.3, 0.07, d)), edge_mat, Vector3(-DECK_X - 0.05, 0.0, cz))
	_mi(ship, _box(Vector3(0.3, 0.07, d)), edge_mat, Vector3(DECK_X + 0.05, 0.0, cz))
	# vloerkleed onder de tafel
	var rug := PlaneMesh.new()
	rug.size = Vector2(8.2, 4.7)
	var rm := ShaderMaterial.new()
	rm.shader = load("res://game/shaders/rug.gdshader")
	rm.set_shader_parameter("size", Vector2(8.2, 4.7))
	var rg := _mi(ship, rug, rm, Vector3(0, 0.006, -0.1))
	rg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _stanchion_mesh() -> ArrayMesh:
	var prof := PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(0.05, 0.0), Vector2(0.05, 0.012), Vector2(0.05, 0.012), Vector2(0.022, 0.03), Vector2(0.022, 0.03),
		Vector2(0.015, 0.06), Vector2(0.015, 0.06), Vector2(0.015, 0.86), Vector2(0.015, 0.86), Vector2(0.028, 0.88), Vector2(0.028, 0.9), Vector2(0.0, 0.9)])
	return MeshUtil.lathe(prof, 16)

func _build_rails() -> void:
	var rail_mat := Mats.wood(Color(0.09, 0.04, 0.02), Color(0.27, 0.13, 0.06), 0, 40.0, 3.0)
	rail_mat.set_shader_parameter("roughness_base", 0.3)
	var x0 := -DECK_X + 0.1
	var x1 := DECK_X - 0.1
	var zs := DECK_Z0 + 0.12
	var ze := DECK_Z1 - 1.2
	var posts: Array = []
	var cables: Array = []   # [mittelpunt, lengte, as]
	var step := 0.95
	# achterreling
	var n := int(round((x1 - x0) / step))
	for i in n + 1:
		posts.append(Vector3(lerpf(x0, x1, float(i) / n), 0.0, zs))
	# zijrelingen
	var m := int(round((ze - zs) / step))
	for i in m + 1:
		var z := lerpf(zs, ze, float(i) / m)
		posts.append(Vector3(x0, 0.0, z))
		posts.append(Vector3(x1, 0.0, z))
	var xf: Array = []
	for p in posts:
		xf.append(Transform3D(Basis.IDENTITY, p))
	_multi(ship, _stanchion_mesh(), Mats.brass(), xf)
	# toprail en tussenkabels
	var back_len := x1 - x0
	_mi(ship, MeshUtil.rounded_box(Vector3(back_len + 0.1, 0.055, 0.1), 0.026, 3), rail_mat, Vector3(0, 0.935, zs))
	var side_len := ze - zs
	for sx in [x0, x1]:
		_mi(ship, MeshUtil.rounded_box(Vector3(0.1, 0.055, side_len + 0.1), 0.026, 3), rail_mat, Vector3(sx, 0.935, (zs + ze) * 0.5))
	var cab := _cyl(0.008, 1.0, 8)
	for yy in [0.32, 0.62]:
		var c1 := _mi(ship, cab, Mats.brass(), Vector3(0, yy, zs), Vector3(0, 0, 90), Vector3(1, back_len, 1))
		c1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for sx in [x0, x1]:
			_mi(ship, cab, Mats.brass(), Vector3(sx, yy, (zs + ze) * 0.5), Vector3(90, 0, 0), Vector3(1, side_len, 1))
	# reddingsboei
	var ring := TorusMesh.new()
	ring.inner_radius = 0.17
	ring.outer_radius = 0.30
	ring.rings = 32
	ring.ring_segments = 12
	var rmat := Mats.std(Color(0.92, 0.28, 0.08), 0.45)
	_mi(ship, ring, rmat, Vector3(-3.4, 0.62, zs + 0.06), Vector3(90, 0, 0))

func _build_cabin() -> void:
	var z := DECK_Z1 - 0.55
	_mi(ship, _box(Vector3(DECK_X * 2.0, 3.4, 1.1)), Mats.white_paint(), Vector3(0, 1.7, DECK_Z1 - 0.05 + 0.0))
	_mi(ship, _box(Vector3(DECK_X * 2.0 + 0.3, 0.12, 2.2)), Mats.white_paint(), Vector3(0, 3.45, DECK_Z1 - 0.6))
	var glass := _mi(ship, _box(Vector3(DECK_X * 1.6, 2.3, 0.04)), Mats.glass(Color(0.03, 0.06, 0.08, 0.55)), Vector3(0, 1.25, z - 0.02))
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var trim := Mats.wood(Color(0.09, 0.04, 0.02), Color(0.27, 0.13, 0.06), 0, 40.0, 3.0)
	for i in 9:
		var x := lerpf(-DECK_X * 0.8, DECK_X * 0.8, i / 8.0)
		_mi(ship, _box(Vector3(0.07, 2.35, 0.08)), trim, Vector3(x, 1.25, z - 0.02))
	_mi(ship, _box(Vector3(DECK_X * 1.6 + 0.07, 0.07, 0.08)), trim, Vector3(0, 2.42, z - 0.02))
	_mi(ship, _box(Vector3(DECK_X * 1.6 + 0.07, 0.07, 0.08)), trim, Vector3(0, 0.08, z - 0.02))

# ------------------------------------------------------------------ meubels

func _build_furniture() -> void:
	var frame := Mats.wood(Color(0.09, 0.04, 0.02), Color(0.27, 0.13, 0.06), 0, 40.0, 3.0)
	frame.set_shader_parameter("clearcoat_amount", 0.35)
	frame.set_shader_parameter("roughness_base", 0.5)
	var cream := Mats.fabric(Color(0.80, 0.74, 0.62))
	var navy := Mats.fabric(Color(0.07, 0.11, 0.2))
	var gold := Mats.fabric(Color(0.62, 0.45, 0.2))
	# bank rechts langs de zijreling
	_sofa(Vector3(DECK_X - 1.3, 0.0, -1.2), 90.0, 3.6, frame, cream, [navy, gold, navy, gold])
	# twee ligbedden links achter
	_lounger(Vector3(-5.5, 0.0, -3.4), 18.0, frame, cream)
	_lounger(Vector3(-4.2, 0.0, -4.1), 18.0, frame, cream)
	# ligbed rechts achter
	_lounger(Vector3(5.2, 0.0, -4.0), -10.0, frame, cream)
	# bijzettafeltjes
	_side_table(Vector3(-5.4, 0.0, -0.8), frame, true)
	_side_table(Vector3(DECK_X - 2.5, 0.0, -3.4), frame, true)
	_side_table(Vector3(-3.7, 0.0, -3.9), frame, false)

func _sofa(pos: Vector3, yaw: float, length: float, frame: Material, fab: Material, pillows: Array) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw
	ship.add_child(root)
	_mi(root, MeshUtil.rounded_box(Vector3(length, 0.22, 1.05), 0.03, 3), frame, Vector3(0, 0.14, 0))
	for lx in [-length * 0.5 + 0.1, length * 0.5 - 0.1]:
		_mi(root, _box(Vector3(0.08, 0.06, 0.9)), frame, Vector3(lx, 0.03, 0))
	var n := 3
	var cw := (length - 0.3) / n
	for i in n:
		var x := -length * 0.5 + 0.15 + cw * (i + 0.5)
		_mi(root, MeshUtil.rounded_box(Vector3(cw - 0.02, 0.2, 0.82), 0.07, 5), fab, Vector3(x, 0.36, 0.08))
		var back := _mi(root, MeshUtil.rounded_box(Vector3(cw - 0.02, 0.5, 0.2), 0.08, 5), fab, Vector3(x, 0.72, -0.34), Vector3(-10, 0, 0))
		back.name = "Back"
	for sx in [-1.0, 1.0]:
		_mi(root, MeshUtil.rounded_box(Vector3(0.14, 0.42, 1.0), 0.06, 4), fab, Vector3(sx * (length * 0.5 - 0.07), 0.5, 0.0))
	for i in pillows.size():
		var x := -length * 0.5 + 0.5 + (length - 1.0) * (i / maxf(1.0, pillows.size() - 1.0))
		_mi(root, MeshUtil.rounded_box(Vector3(0.42, 0.4, 0.13), 0.05, 4), pillows[i], Vector3(x, 0.68, -0.14), Vector3(-18 + (i % 2) * 8, (i - 1.5) * 9, (i % 2) * 7 - 3))

func _lounger(pos: Vector3, yaw: float, frame: Material, fab: Material) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw
	ship.add_child(root)
	for sx in [-0.34, 0.34]:
		_mi(root, _box(Vector3(0.06, 0.3, 1.95)), frame, Vector3(sx, 0.17, 0))
	_mi(root, MeshUtil.rounded_box(Vector3(0.74, 0.12, 1.2), 0.05, 4), fab, Vector3(0, 0.36, 0.38))
	_mi(root, MeshUtil.rounded_box(Vector3(0.74, 0.12, 0.85), 0.05, 4), fab, Vector3(0, 0.55, -0.62), Vector3(32, 0, 0))

func _side_table(pos: Vector3, frame: Material, with_drinks: bool) -> void:
	var root := Node3D.new()
	root.position = pos
	ship.add_child(root)
	var prof := PackedVector2Array([Vector2(0, 0), Vector2(0.26, 0), Vector2(0.26, 0.015), Vector2(0.26, 0.015), Vector2(0.035, 0.05), Vector2(0.035, 0.05), Vector2(0.03, 0.5), Vector2(0.03, 0.5), Vector2(0.34, 0.52), Vector2(0.34, 0.52), Vector2(0.34, 0.55), Vector2(0.0, 0.55)])
	_mi(root, MeshUtil.lathe(prof, 40), Mats.wood(Color(0.07, 0.03, 0.02), Color(0.22, 0.11, 0.055), 0, 30.0, 3.0))
	_mi(root, _cyl(0.345, 0.012, 40), Mats.brass(), Vector3(0, 0.551, 0))
	if with_drinks:
		_glass(root, Vector3(-0.1, 0.557, 0.06), true)
		_glass(root, Vector3(0.12, 0.557, -0.08), false)
	else:
		_glass(root, Vector3(0.0, 0.557, 0.05), true)

func _glass(parent: Node, pos: Vector3, amber: bool) -> void:
	var prof := PackedVector2Array([Vector2(0, 0), Vector2(0.03, 0.0), Vector2(0.03, 0.006), Vector2(0.034, 0.1), Vector2(0.034, 0.1), Vector2(0.0, 0.1)])
	var gm := Mats.glass(Color(0.85, 0.9, 0.95, 0.18))
	var g := _mi(parent, MeshUtil.lathe(prof, 20), gm, pos)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lq := Mats.std(Color(0.55, 0.28, 0.06) if amber else Color(0.8, 0.75, 0.4), 0.1)
	lq.emission_enabled = true
	lq.emission = Color(0.6, 0.3, 0.05) if amber else Color(0.6, 0.55, 0.2)
	lq.emission_energy_multiplier = 0.25
	_mi(parent, _cyl(0.028, 0.06, 20), lq, pos + Vector3(0, 0.035, 0))

# ------------------------------------------------------------------ lantaarns

func _build_lanterns() -> void:
	lantern_glass = Mats.std(Color(1.0, 0.8, 0.5, 0.75), 0.15)
	lantern_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lantern_glass.emission_enabled = true
	lantern_glass.emission = Color(1.0, 0.62, 0.25)
	lantern_glass.emission_energy_multiplier = 0.05
	lantern_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var spots := [
		[Vector3(-3.9, 0.0, -3.3), 0.9], [Vector3(3.9, 0.0, -3.3), 0.9],
		[Vector3(-5.4, 0.55, -0.8), 0.32], [Vector3(DECK_X - 2.5, 0.55, -3.4), 0.32],
		[Vector3(-3.7, 0.55, -3.9), 0.32],
		[Vector3(-5.6, 0.0, 2.2), 0.8], [Vector3(5.6, 0.0, 2.6), 0.8],
	]
	for s in spots:
		_lantern(s[0], s[1])

func _lantern(pos: Vector3, h: float) -> void:
	var root := Node3D.new()
	root.position = pos
	ship.add_child(root)
	var s := h / 0.9
	var r := 0.085 * clampf(s, 0.55, 1.0)
	var base_h := 0.06
	var body_h := h * 0.55
	var prof := PackedVector2Array([Vector2(0, 0), Vector2(r * 1.5, 0), Vector2(r * 1.5, 0.012), Vector2(r * 1.5, 0.012), Vector2(r * 1.1, base_h), Vector2(r * 1.1, base_h), Vector2(0, base_h)])
	var stem_h := h - body_h - base_h - 0.05
	if stem_h > 0.05:
		_mi(root, _cyl(0.012, stem_h, 10), Mats.brass(), Vector3(0, base_h + stem_h * 0.5, 0))
	var by := base_h + maxf(stem_h, 0.0)
	_mi(root, MeshUtil.lathe(prof, 20), Mats.brass(), Vector3(0, 0, 0))
	var gl := _mi(root, _cyl(r, body_h, 20), lantern_glass, Vector3(0, by + body_h * 0.5, 0))
	gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 4:
		var a := TAU * k / 4.0 + PI / 4.0
		_mi(root, _cyl(0.006, body_h, 6), Mats.brass(), Vector3(cos(a) * r, by + body_h * 0.5, sin(a) * r))
	var cap := PackedVector2Array([Vector2(0, 0), Vector2(r * 1.25, 0), Vector2(r * 1.25, 0), Vector2(r * 0.3, r * 1.0), Vector2(r * 0.3, r * 1.0), Vector2(0, r * 1.0)])
	_mi(root, MeshUtil.lathe(cap, 20), Mats.brass(), Vector3(0, by + body_h, 0))
	var flame := Mats.std(Color(1, 0.8, 0.4), 0.5)
	flame.emission_enabled = true
	flame.emission = Color(1.0, 0.7, 0.3)
	flame.emission_energy_multiplier = 0.1
	var sph := SphereMesh.new()
	sph.radius = 0.018
	sph.height = 0.045
	var fl := _mi(root, sph, flame, Vector3(0, by + body_h * 0.3, 0))
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if lantern_flame == null:
		lantern_flame = flame
	var light := OmniLight3D.new()
	light.position = Vector3(0, by + body_h * 0.45, 0)
	light.light_color = Color(1.0, 0.64, 0.30)
	light.light_energy = 0.0
	light.omni_range = 4.2
	light.omni_attenuation = 1.6
	light.shadow_enabled = false
	light.light_specular = 0.6
	root.add_child(light)
	lanterns.append(light)
	_flicker_seed.append(randf() * 100.0)

func _build_table_light() -> void:
	table_spot = SpotLight3D.new()
	table_spot.position = Vector3(0, 3.6, 0.3)
	table_spot.rotation_degrees = Vector3(-90, 0, 0)
	table_spot.light_color = Color(1.0, 0.82, 0.6)
	table_spot.light_energy = 6.0
	table_spot.spot_range = 7.0
	table_spot.spot_angle = 60.0
	table_spot.spot_attenuation = 0.7
	table_spot.shadow_enabled = true
	table_spot.light_volumetric_fog_energy = 0.7
	ship.add_child(table_spot)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 2.7, 3.4)
	fill.light_color = Color(1.0, 0.78, 0.6)
	fill.light_energy = 0.7
	fill.omni_range = 9.0
	fill.shadow_enabled = false
	ship.add_child(fill)
	# de lamp zelf: een messing kap aan een dunne stang
	var prof := PackedVector2Array([Vector2(0.0, -0.01), Vector2(0.48, -0.125), Vector2(0.48, -0.125), Vector2(0.5, -0.12), Vector2(0.5, -0.12), Vector2(0.03, 0.0), Vector2(0.03, 0.0)])
	var shade := _mi(ship, MeshUtil.lathe(prof, 40), Mats.brass(), Vector3(0, 3.75, 0.3))
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rod := _mi(ship, _cyl(0.012, 1.0, 8), Mats.brass(), Vector3(0, 4.25, 0.3), Vector3.ZERO, Vector3(1, 1, 1))
	rod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ------------------------------------------------------------------ tijd en schommelen

func sun_vector(e_deg: float) -> Vector3:
	var e := deg_to_rad(e_deg)
	var az := deg_to_rad(SUN_AZIMUTH_DEG)
	return Vector3(sin(az) * cos(e), sin(e), -cos(az) * cos(e)).normalized()

func set_time(t: float) -> void:
	tod = clampf(t, 0.0, 1.0)
	apply_tod(tod)

func apply_tod(t: float) -> void:
	var e := lerpf(E_START, E_END, t)
	elev_deg = e
	var sv := sun_vector(e)
	sky_mat.set_shader_parameter("sun_dir", sv)
	sun.transform.basis = Basis.looking_at(-sv, Vector3.UP)
	# zonlicht: goudgeel -> diep oranje, uit zodra de zon onder is
	var col := Color(1.0, 0.80, 0.52).lerp(Color(1.0, 0.52, 0.22), clampf(1.0 - e / 11.0, 0.0, 1.0))
	if e < 2.0:
		col = col.lerp(Color(1.0, 0.36, 0.12), clampf((2.0 - e) / 3.0, 0.0, 1.0))
	sun.light_color = col
	var sun_energy := lerpf(0.0, 2.6, clampf((e + 1.5) / 6.0, 0.0, 1.0))
	sun.light_energy = sun_energy
	sun.visible = sun_energy > 0.02
	var dusk := clampf((4.0 - e) / 16.0, 0.0, 1.0)   # 0 overdag, 1 laat
	moon.light_energy = lerpf(0.0, 0.5, dusk)
	moon.light_color = Color(0.55, 0.6, 0.95).lerp(Color(0.4, 0.5, 0.95), dusk)
	env.ambient_light_energy = lerpf(1.0, 1.9, dusk)
	env.tonemap_exposure = lerpf(1.08, 1.4, dusk)
	var haze := Color(1.0, 0.78, 0.55).lerp(Color(0.9, 0.45, 0.30), clampf(1.0 - e / 8.0, 0.0, 1.0))
	haze = haze.lerp(Color(0.18, 0.2, 0.38), clampf((-e) / 12.0, 0.0, 1.0))
	env.fog_light_color = haze
	env.volumetric_fog_albedo = haze.lightened(0.2)
	env.volumetric_fog_ambient_inject = lerpf(0.25, 0.8, dusk)
	sea_mat.set_shader_parameter("scatter_energy", lerpf(0.06, 1.0, clampf((e + 6.0) / 17.0, 0.0, 1.0)))
	# lantaarns gaan aan rond de schemering
	var lan := clampf((3.0 - e) / 10.0, 0.0, 1.0)
	_set_lanterns(lan)
	table_spot.light_energy = lerpf(5.0, 6.5, dusk)

func _set_lanterns(k: float) -> void:
	lantern_glass.emission_energy_multiplier = 0.05 + k * 1.1
	lantern_glass.albedo_color.a = lerpf(0.55, 0.8, k)
	if lantern_flame != null:
		lantern_flame.emission_energy_multiplier = 0.1 + k * 6.0
	for i in lanterns.size():
		var l: OmniLight3D = lanterns[i]
		var fl := 1.0 + 0.05 * sin(_clock * 7.3 + _flicker_seed[i]) + 0.03 * sin(_clock * 13.1 + _flicker_seed[i] * 2.0)
		l.light_energy = k * 1.5 * fl
		l.visible = k > 0.01

var _lan_k := 0.0

func _process(delta: float) -> void:
	_clock += delta
	sky_mat.set_shader_parameter("cloud_time", _clock)
	if tod_rate > 0.0 and tod < 1.0:
		tod = minf(1.0, tod + tod_rate * delta)
	_acc += delta
	if _acc >= 0.5:
		_acc = 0.0
		apply_tod(tod)
	elif _clock > 0.0:
		var e := elev_deg
		var lan := clampf((3.0 - e) / 10.0, 0.0, 1.0)
		for i in lanterns.size():
			var l: OmniLight3D = lanterns[i]
			var fl := 1.0 + 0.05 * sin(_clock * 7.3 + _flicker_seed[i]) + 0.03 * sin(_clock * 13.1 + _flicker_seed[i] * 2.0)
			l.light_energy = lan * 1.5 * fl
	_sway(delta)

func _sway(_delta: float) -> void:
	if not sway_on:
		ship.rotation = Vector3.ZERO
		ship.position = Vector3.ZERO
		return
	var t := _clock
	var roll := deg_to_rad(0.32) * (sin(t * 0.71) * 0.7 + sin(t * 1.13 + 1.3) * 0.3)
	var pitch := deg_to_rad(0.22) * (sin(t * 0.53 + 0.6) * 0.65 + sin(t * 0.97) * 0.35)
	ship.rotation = Vector3(pitch, 0.0, roll)
	ship.position.y = 0.012 * sin(t * 0.83 + 0.4)
