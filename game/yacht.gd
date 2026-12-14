extends Node3D
## Locatie "Jachtdek bij zonsondergang": teakdek, reling, loungemeubels, lantaarns, zee, lucht, zon en tijdsverloop.
## Alles wat op het schip staat hangt onder `ship` (schommelt subtiel); zee, lucht en zon staan in de wereld.

const MeshUtil = preload("mesh_util.gd")
const Mats = preload("materials.gd")
const Settings = preload("settings.gd")
const EnvMats = preload("env/env_mats.gd")
const YachtDressing = preload("env/yacht_dressing.gd")
const Seascape = preload("env/seascape.gd")

const DECK_X := 7.0
const DECK_Z0 := -5.2        # achterschip (ver van de camera)
const DECK_Z1 := 5.2
const SEA_Y := -1.95
const SUN_AZIMUTH_DEG := 24.0
const E_START := 11.0         # zonshoogte (graden) bij t = 0 (gouden uur)
const E_END := -16.0          # bij t = 1 (vroege avond)
const SKY_DIR := "res://assets/environment/sky/"

var ship: Node3D
var world: Node3D
var env: Environment
var world_env: WorldEnvironment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var sky_mat: ShaderMaterial
var sky: Sky
var sea_mat: ShaderMaterial
var lanterns: Array = []       # OmniLight3D (lantaarns en windlichten, uit de aankleding)
var table_spot: SpotLight3D
var dressing                    # env/yacht_dressing.gd
var seascape                    # env/seascape.gd

var tod := 0.0                 # 0..1
var tod_rate := 1.0 / 2700.0   # per seconde; 0 = bevroren
var sway_on := true
var elev_deg := E_START
var _acc := 0.0
var _clock := 0.0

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
	dressing = YachtDressing.new()
	dressing.name = "Dressing"
	ship.add_child(dressing)
	dressing.build()
	lanterns = dressing.lantern_lights
	seascape = Seascape.new()
	seascape.name = "Seascape"
	world.add_child(seascape)
	seascape.build(self)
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
	# drie HDRI's (Poly Haven, CC0): gouden uur, zonsondergang, schemering
	sky_mat.set_shader_parameter("sky_a", load(SKY_DIR + "kloppenheim_06_puresky.exr"))
	sky_mat.set_shader_parameter("sky_b", load(SKY_DIR + "belfast_sunset_puresky.exr"))
	sky_mat.set_shader_parameter("sky_c", load(SKY_DIR + "qwantani_dusk_2_puresky.exr"))
	sky_mat.set_shader_parameter("sun_u", Vector3(0.6138, 0.6050, 0.6030))
	sky_mat.set_shader_parameter("sun_az", deg_to_rad(SUN_AZIMUTH_DEG))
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
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.018
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 5
	fn.fractal_gain = 0.6
	var ft := NoiseTexture2D.new()
	ft.noise = fn
	ft.width = 512
	ft.height = 512
	ft.seamless = true
	ft.normalize = true
	sea_mat.set_shader_parameter("foam_noise", ft)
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

# ------------------------------------------------------------------ dek, romp, reling

func _build_hull_and_deck() -> void:
	var w := DECK_X * 2.0 + 0.4
	var d := DECK_Z1 - DECK_Z0 + 0.4
	var cz := (DECK_Z0 + DECK_Z1) * 0.5
	var hull := _mi(ship, _box(Vector3(w, 2.6, d)), Mats.white_paint(), Vector3(0, -1.31, cz))
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var band := Mats.std(Color(0.02, 0.04, 0.09), 0.25)
	_mi(ship, _box(Vector3(w + 0.02, 0.16, d + 0.02)), band, Vector3(0, -1.75, cz))
	_mi(ship, _box(Vector3(w + 0.02, 0.025, d + 0.02)), EnvMats.steel(), Vector3(0, -0.45, cz))
	# teakdek (foto-textuur, kitnaden)
	var pm := PlaneMesh.new()
	pm.size = Vector2(DECK_X * 2.0 - 0.1, DECK_Z1 - DECK_Z0 - 0.1)
	var deck := _mi(ship, pm, EnvMats.teak_deck(), Vector3(0, 0.0, cz))
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# dekrand (gelakt mahonie)
	var edge_mat := EnvMats.mahogany(1.5)
	_mi(ship, MeshUtil.rounded_box(Vector3(w, 0.07, 0.3), 0.02, 2), edge_mat, Vector3(0, 0.0, DECK_Z0 + 0.05))
	_mi(ship, MeshUtil.rounded_box(Vector3(0.3, 0.07, d), 0.02, 2), edge_mat, Vector3(-DECK_X - 0.05, 0.0, cz))
	_mi(ship, MeshUtil.rounded_box(Vector3(0.3, 0.07, d), 0.02, 2), edge_mat, Vector3(DECK_X + 0.05, 0.0, cz))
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
	var rail_mat := EnvMats.mahogany(1.0)
	var steel := EnvMats.steel()
	var x0 := -DECK_X + 0.1
	var x1 := DECK_X - 0.1
	var zs := DECK_Z0 + 0.12
	var ze := DECK_Z1 - 1.2
	var gate := 0.75          # opening naar de trap in het midden van de hekreling
	var posts: Array = []
	var step := 0.95
	# achterreling (twee delen naast de trapopening)
	for side in [-1.0, 1.0]:
		var a: float = gate * side
		var b: float = x1 * side
		var n := int(round(absf(b - a) / step))
		for i in n + 1:
			posts.append(Vector3(lerpf(a, b, float(i) / n), 0.0, zs))
	# zijrelingen
	var m := int(round((ze - zs) / step))
	for i in m + 1:
		var z := lerpf(zs, ze, float(i) / m)
		posts.append(Vector3(x0, 0.0, z))
		posts.append(Vector3(x1, 0.0, z))
	var xf: Array = []
	for p in posts:
		xf.append(Transform3D(Basis.IDENTITY, p))
	_multi(ship, _stanchion_mesh(), steel, xf)
	# toprail en tussenkabels
	var seg := x1 - gate
	for side in [-1.0, 1.0]:
		var cx: float = side * (gate + seg * 0.5)
		_mi(ship, MeshUtil.rounded_box(Vector3(seg + 0.1, 0.055, 0.1), 0.026, 3), rail_mat, Vector3(cx, 0.935, zs))
		var cab := _cyl(0.005, 1.0, 6)
		for yy in [0.32, 0.62]:
			var c1 := _mi(ship, cab, steel, Vector3(cx, yy, zs), Vector3(0, 0, 90), Vector3(1, seg, 1))
			c1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var side_len := ze - zs
	for sx in [x0, x1]:
		_mi(ship, MeshUtil.rounded_box(Vector3(0.1, 0.055, side_len + 0.1), 0.026, 3), rail_mat, Vector3(sx, 0.935, (zs + ze) * 0.5))
		for yy in [0.32, 0.62]:
			var c2 := _mi(ship, _cyl(0.005, 1.0, 6), steel, Vector3(sx, yy, (zs + ze) * 0.5), Vector3(90, 0, 0), Vector3(1, side_len, 1))
			c2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Spot boven de tafel (zit in de overstek/lichtsnoeren; geen zichtbare lamp meer) en een zacht vullicht.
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
	_apply_sky(e)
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
	env.ambient_light_energy = lerpf(1.0, 1.25, dusk)
	env.tonemap_exposure = lerpf(1.08, 1.22, dusk)
	var haze := Color(1.0, 0.78, 0.55).lerp(Color(0.9, 0.45, 0.30), clampf(1.0 - e / 8.0, 0.0, 1.0))
	haze = haze.lerp(Color(0.18, 0.2, 0.38), clampf((-e) / 12.0, 0.0, 1.0))
	env.fog_light_color = haze
	env.volumetric_fog_albedo = haze.lightened(0.2)
	env.volumetric_fog_ambient_inject = lerpf(0.25, 0.8, dusk)
	sea_mat.set_shader_parameter("scatter_energy", lerpf(0.06, 1.0, clampf((e + 6.0) / 17.0, 0.0, 1.0)))
	sea_mat.set_shader_parameter("uw_light", 0.8 * _smooth(1.0, -6.0, e))
	# lantaarns gaan aan rond de schemering
	var lan := clampf((3.0 - e) / 10.0, 0.0, 1.0)
	_set_lanterns(lan)
	table_spot.light_energy = lerpf(5.0, 6.5, dusk)

## HDRI-overvloeiing en kleuring per zonshoogte (graden).
func _apply_sky(e: float) -> void:
	var ab := _smooth(7.0, 1.0, e)       # 0 = gouden uur, 1 = zonsondergang
	var bc := _smooth(-3.0, -10.0, e)    # 0 = zonsondergang, 1 = schemering
	var w := Vector3((1.0 - ab), ab * (1.0 - bc), bc)
	if ab < 1.0:
		w = Vector3(1.0 - ab, ab, 0.0)
	sky_mat.set_shader_parameter("weights", w)
	var dark := lerpf(1.0, 0.07, _smooth(-6.0, -16.0, e))
	sky_mat.set_shader_parameter("gains", Vector3(0.4, 0.34, 0.45 * dark))
	sky_mat.set_shader_parameter("tint_a", Color(1.12, 0.94, 0.78))
	sky_mat.set_shader_parameter("tint_b", Color(1.18, 0.86, 0.74).lerp(Color(0.78, 0.8, 1.08), _smooth(0.0, -6.0, e)))
	sky_mat.set_shader_parameter("tint_c", Color(0.6, 0.64, 1.0).lerp(Color(0.4, 0.5, 1.0), _smooth(-8.0, -16.0, e)))
	sky_mat.set_shader_parameter("saturation", lerpf(1.25, 1.1, bc))
	var sc := Color(1.0, 0.78, 0.5).lerp(Color(1.0, 0.45, 0.16), _smooth(9.0, 0.0, e))
	sky_mat.set_shader_parameter("sun_color", sc * 1.4)
	sky_mat.set_shader_parameter("sun_disc", _smooth(-2.0, 0.5, e))
	var haze := Color(1.0, 0.62, 0.34).lerp(Color(0.95, 0.42, 0.3), _smooth(4.0, -3.0, e)).lerp(Color(0.25, 0.22, 0.42), _smooth(-4.0, -14.0, e))
	sky_mat.set_shader_parameter("haze_color", haze)
	sky_mat.set_shader_parameter("haze_amount", lerpf(0.35, 0.12, _smooth(-4.0, -14.0, e)) * lerpf(0.6, 1.0, _smooth(10.0, 2.0, e)))
	sky_mat.set_shader_parameter("night", _smooth(-7.0, -15.0, e))

static func _smooth(a: float, b: float, x: float) -> float:
	return smoothstep(0.0, 1.0, clampf((x - a) / (b - a), 0.0, 1.0))
func _set_lanterns(k: float) -> void:
	if dressing != null:
		dressing.set_dusk(k)
	if seascape != null:
		seascape.set_dusk(k, elev_deg)

func _process(delta: float) -> void:
	_clock += delta
	if tod_rate > 0.0 and tod < 1.0:
		tod = minf(1.0, tod + tod_rate * delta)
	_acc += delta
	if _acc >= 0.5:
		_acc = 0.0
		apply_tod(tod)
	if dressing != null:
		dressing.tick(_clock)
	if seascape != null:
		seascape.tick(_clock, delta)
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
