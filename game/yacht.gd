extends Node3D
## Locatie "Jachtdek bij zonsondergang": teakdek, reling, loungemeubels, lantaarns, zee, lucht, zon en tijdsverloop.
## Alles wat op het schip staat hangt onder `ship` (schommelt subtiel); zee, lucht en zon staan in de wereld.

const MeshUtil = preload("mesh_util.gd")
const Mats = preload("materials.gd")
const Settings = preload("settings.gd")
const EnvMats = preload("env/env_mats.gd")
const YachtDressing = preload("env/yacht_dressing.gd")
const Seascape = preload("env/seascape.gd")
const StageKit = preload("res://game/env/stage_kit.gd")
const Graphics = preload("res://game/graphics.gd")

const DECK_X := 7.0
const DECK_Z0 := -5.2        # achterschip (ver van de camera)
const DECK_Z1 := 5.2
const SEA_Y := -1.95
const SUN_AZIMUTH_DEG := 43.0   # verder naar stuurboord: de zonneglitter valt naast de hoofden, niet erachter (VT-087)
const E_START := 11.0         # zonshoogte (graden) bij t = 0 (gouden uur)
const E_END := -16.0          # bij t = 1 (vroege avond)
const SKY_DIR := "res://assets/environment/sky/"
const EXPOSURE := 1.0
const AMBIENT_SKY := 0.72      # deel van het omgevingslicht uit de lucht; de rest is een koel-neutrale basis
const LAMP_Y := 2.06           # onderkant van de hanglamp boven de tafel (buiten beeld van de stoel- en overzichtscamera)
const ROOF_Y := 3.4            # plafond van de hardtop (zie env/yacht_dressing.gd)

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
var table_fill: OmniLight3D     # zacht, koel-neutraal vullicht van de kant van de salon
var lamp_glow: StandardMaterial3D
var seat_light: SpotLight3D     # subtiele spot/rim op de speler die aan de beurt is (set_active_seat)
var _seat_target: Node3D
var _seat_k := 0.0              # 0..1, faden in/uit
var dressing                    # env/yacht_dressing.gd
var seascape                    # env/seascape.gd
var moon_disc: MeshInstance3D
var moon_disc_mat: StandardMaterial3D
var moon_halo: MeshInstance3D
var moon_halo_mat: StandardMaterial3D

var tod := 0.0                 # 0..1
var tod_rate := 1.0 / 2700.0   # per seconde; 0 = bevroren
var sway_on := true
var can_sway := true           # het jacht schommelt; binnenstages niet (table_view kijkt hiernaar)
var ambience_kind := "yacht"
var elev_deg := E_START
var _acc := 0.0
var _clock := 0.0
var _dust: Array = []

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
	_build_moon()
	# fijne stofdeeltjes hoog achter de spelers, nooit tussen camera en vilt (review VT-092)
	StageKit.dust(world, Vector3(0, 2.45, -2.8), Vector3(8.0, 1.2, 2.4), 24, Color(1.0, 0.82, 0.62), 0.005, 0.22)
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
	# niet alleen de (warme) lucht: een koel-neutrale basis houdt huid en kleding natuurlijk
	env.ambient_light_sky_contribution = AMBIENT_SKY
	env.ambient_light_color = Color(0.60, 0.67, 0.78)
	env.ambient_light_energy = 1.12      # review C67: iets meer vullicht voor de donkere onderhelft van de tafel
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = EXPOSURE
	env.tonemap_white = 12.0
	env.glow_enabled = true
	env.glow_intensity = 0.16
	env.glow_strength = 0.8
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 3.2
	env.glow_hdr_scale = 1.0
	env.glow_hdr_luminance_cap = 4.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.0005
	env.fog_aerial_perspective = 0.75
	env.fog_sky_affect = 0.0
	env.fog_light_color = Color(0.82, 0.78, 0.74)
	env.fog_light_energy = 1.0
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0016
	env.volumetric_fog_albedo = Color(0.92, 0.9, 0.88)
	env.volumetric_fog_length = 40.0
	env.volumetric_fog_anisotropy = 0.25
	env.volumetric_fog_ambient_inject = 0.25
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
	# koel hemellicht van de kant tegenover de zon (blauwe lucht achter de camera): vult gezichten en kleding
	# die van de laagstaande zon wegkijken, zodat niet alles oranje wordt; 's avonds het schemerlicht.
	moon = DirectionalLight3D.new()
	moon.name = "SkyFill"
	moon.light_color = Color(0.68, 0.78, 1.0)
	moon.light_energy = 0.3
	moon.light_specular = 0.25
	moon.shadow_enabled = false
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	moon.rotation_degrees = Vector3(-34, 20, 0)
	world.add_child(moon)

## Tafelstijl per locatie (review VT-093): de leesbare kaartzone (vilt, logo, lijnen) blijft gelijk, de materialen op
## korte afstand wisselen: mat teakhout op het jacht.
func table_style() -> Dictionary:
	var teak := EnvMats.teak(1.8)
	return {"wood": teak, "wood_v": teak, "rail": EnvMats.teak(2.1)}

func _build_moon() -> void:
	# maan hoog aan de hemel, aan de kant tegenover de zon; verschijnt zodra de zon zakt
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.add_point(0.55, Color(1, 0.98, 0.92, 1))
	g.add_point(0.66, Color(1, 0.96, 0.88, 0))
	g.set_color(g.get_point_count() - 1, Color(1, 0.96, 0.88, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	var dir := Vector3(-0.38, 0.12, -0.92).normalized() * 340.0
	moon_disc_mat = StandardMaterial3D.new()
	moon_disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	moon_disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	moon_disc_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	moon_disc_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	moon_disc_mat.billboard_keep_scale = true
	moon_disc_mat.albedo_texture = gt
	moon_disc_mat.albedo_color = Color(1.0, 0.96, 0.88, 0.0)
	moon_disc_mat.disable_receive_shadows = true
	moon_disc_mat.disable_fog = true
	var q := QuadMesh.new()
	q.size = Vector2(14, 14)
	q.material = moon_disc_mat
	moon_disc = MeshInstance3D.new()
	moon_disc.name = "MoonDisc"
	moon_disc.mesh = q
	moon_disc.position = dir
	moon_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(moon_disc)
	var halo_mat := moon_disc_mat.duplicate() as StandardMaterial3D
	moon_halo_mat = halo_mat
	moon_halo_mat.albedo_color = Color(0.8, 0.86, 1.0, 0.0)
	moon_halo_mat.disable_fog = true
	var q2 := QuadMesh.new()
	q2.size = Vector2(70, 70)
	q2.material = halo_mat
	moon_halo = MeshInstance3D.new()
	moon_halo.name = "MoonHalo"
	moon_halo.mesh = q2
	moon_halo.position = dir
	moon_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(moon_halo)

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
	rug.size = Vector2(4.9, 3.5)
	var rm := ShaderMaterial.new()
	rm.shader = load("res://game/shaders/rug.gdshader")
	rm.set_shader_parameter("size", Vector2(4.9, 3.5))
	var rg := _mi(ship, rug, rm, Vector3(0, 0.006, 0.0))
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

## Hanglamp boven de tafel: een lange, lage lamp van donker brons met messing kopse kanten en een opaal
## diffusor, aan twee kabels onder de hardtop. Een warme spot (2700 K) geeft de lichtpoel op het vilt met
## zachte schaduwen (lichtgrootte -> PCSS); een koel-neutraal vullicht van de salonkant houdt gezichten natuurlijk.
func _build_table_light() -> void:
	var lamp := Node3D.new()
	lamp.name = "TableLamp"
	lamp.position = Vector3(0, LAMP_Y, -0.02)
	ship.add_child(lamp)
	var bronze := EnvMats.metal(Color(0.09, 0.07, 0.05), 0.38, "lamp_bronze")
	var brass := EnvMats.metal(Color(0.72, 0.56, 0.32), 0.32, "lamp_brass")   # geborsteld messing
	lamp_glow = StandardMaterial3D.new()
	lamp_glow.albedo_color = Color(0.95, 0.92, 0.86)
	lamp_glow.emission_enabled = true
	lamp_glow.emission = Color(1.0, 0.80, 0.58)
	lamp_glow.emission_energy_multiplier = 2.0
	lamp_glow.roughness = 0.5
	var L := 1.25
	var body := _mi(lamp, MeshUtil.rounded_box(Vector3(L, 0.085, 0.17), 0.03, 4), bronze, Vector3(0, 0.062, 0))
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var diff := _mi(lamp, _box(Vector3(L - 0.06, 0.006, 0.13)), lamp_glow, Vector3(0, 0.018, 0))
	diff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx in [-1.0, 1.0]:
		var cap := _mi(lamp, MeshUtil.rounded_box(Vector3(0.018, 0.095, 0.18), 0.008, 2), brass, Vector3(sx * (L * 0.5 + 0.002), 0.062, 0))
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# kabel naar het plafond + rozet
		var h := ROOF_Y - LAMP_Y - 0.1
		var cab := _mi(lamp, _cyl(0.0025, h, 6), brass, Vector3(sx * L * 0.36, 0.1 + h * 0.5, 0))
		cab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mi(lamp, _cyl(0.045, 0.02, 20), brass, Vector3(sx * L * 0.36, ROOF_Y - LAMP_Y - 0.01, 0))
	table_spot = SpotLight3D.new()
	table_spot.name = "TableSpot"
	table_spot.position = Vector3(0, LAMP_Y + 0.005, -0.02)
	table_spot.rotation_degrees = Vector3(-90, 0, 0)
	# review C67/C68: minder rood-warm en een bredere, lagere poel zodat ook de spelerskant en de gezichten leesbaar zijn
	table_spot.light_color = Color(1.0, 0.86, 0.72)
	table_spot.light_energy = 5.2
	table_spot.light_size = 0.12          # zachte schaduwen van handen, kaarten en fiches
	table_spot.light_specular = 0.35
	table_spot.spot_range = 3.8
	table_spot.spot_angle = 50.0
	table_spot.spot_angle_attenuation = 1.1   # poel: helder midden, zachte val naar de rand
	table_spot.spot_attenuation = 0.45
	table_spot.shadow_enabled = true
	table_spot.shadow_bias = 0.02
	table_spot.shadow_normal_bias = 0.6
	table_spot.light_volumetric_fog_energy = 0.25
	ship.add_child(table_spot)
	table_fill = OmniLight3D.new()
	table_fill.name = "SalonFill"
	# review C67: lager en dichter bij de spelerkant, zodat de onderste tafelhelft en de handen niet in het donker vallen
	table_fill.position = Vector3(0, 1.75, 2.5)
	table_fill.light_color = Color(0.88, 0.92, 1.0)
	table_fill.light_energy = 0.82
	table_fill.light_specular = 0.2
	table_fill.omni_range = 9.0
	table_fill.shadow_enabled = false
	ship.add_child(table_fill)
	# brede, zachte reflectie van het zonnige dek op de gezichten (van voren/onder, geen harde schaduw)
	var deck_bounce := OmniLight3D.new()
	deck_bounce.name = "DeckBounce"
	deck_bounce.position = Vector3(0.0, 0.95, 2.3)
	deck_bounce.light_color = Color(1.0, 0.85, 0.72)
	deck_bounce.light_energy = 0.78
	deck_bounce.light_specular = 0.12
	deck_bounce.omni_range = 8.5
	deck_bounce.omni_attenuation = 1.05
	deck_bounce.shadow_enabled = false
	ship.add_child(deck_bounce)
	# spot voor de speler aan de beurt (standaard uit)
	seat_light = SpotLight3D.new()
	seat_light.name = "ActiveSeatLight"
	seat_light.light_color = Color(1.0, 0.93, 0.84)
	seat_light.light_energy = 0.0
	seat_light.light_specular = 0.25
	seat_light.spot_range = 3.0
	seat_light.spot_angle = 21.0
	seat_light.spot_angle_attenuation = 1.8   # zachte rand: een lichtpoel, geen harde cirkel
	seat_light.shadow_enabled = false
	seat_light.light_volumetric_fog_energy = 0.0
	seat_light.visible = false
	ship.add_child(seat_light)

## Zet een spot op de speler die aan de beurt is (stoelwortel uit table_view), of null = uit. Review VT-080: de
## beurt mag de huid niet veranderen (de spot op het gezicht maakte van een beurt een flitsfoto). Daarom een
## laag randlicht van achteren/boven op schouder, haar en rug, niet op het gezicht; de gloed op de kleding
## (AvatarActor.set_active) en de naamplaatjes doen de rest. Faden gebeurt in _process.
const SEAT_LIGHT_DAY := 1.05
const SEAT_LIGHT_DUSK := 0.85
var _seat_energy := SEAT_LIGHT_DAY

func set_active_seat(seat_root: Node3D) -> void:
	_seat_target = seat_root if is_instance_valid(seat_root) else null
	if _seat_target != null:
		_place_seat_light()

func _place_seat_light() -> void:
	var p := ship.to_local(_seat_target.global_position)
	var out := Vector3(p.x, 0.0, p.z)
	out = out.normalized() if out.length() > 0.01 else Vector3(0, 0, 1)
	var chest := Vector3(p.x, 1.05, p.z) - out * 0.10
	var from := chest + out * 0.75 + Vector3(0, 1.25, 0)       # achter en boven de speler: randlicht
	seat_light.transform = Transform3D(Basis.looking_at(chest - from, Vector3.UP), from)

func _update_seat_light(delta: float) -> void:
	if seat_light == null:
		return
	var want := 1.0 if _seat_target != null and is_instance_valid(_seat_target) else 0.0
	_seat_k = move_toward(_seat_k, want, delta * 2.5)
	if want > 0.0 and _seat_k < 1.0:
		_place_seat_light()
	seat_light.visible = _seat_k > 0.001
	seat_light.light_energy = _seat_energy * smoothstep(0.0, 1.0, _seat_k)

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
	# zonlicht: zacht warm-wit bij het gouden uur -> amber bij zonsondergang, uit zodra de zon onder is.
	# Bewust minder verzadigd dan een "echte" ondergaande zon: de lucht en de nevel vertellen het tijdstip al.
	var col := Color(1.0, 0.86, 0.70).lerp(Color(1.0, 0.68, 0.42), clampf(1.0 - (e - 2.0) / 9.0, 0.0, 1.0))
	if e < 2.0:
		col = col.lerp(Color(1.0, 0.55, 0.30), clampf((2.0 - e) / 3.0, 0.0, 1.0))
	sun.light_color = col
	var sun_energy := lerpf(0.0, 2.3, clampf((e + 1.5) / 6.0, 0.0, 1.0))
	sun.light_energy = sun_energy
	sun.visible = sun_energy > 0.02
	var dusk := clampf((4.0 - e) / 16.0, 0.0, 1.0)   # 0 overdag, 1 laat
	# koel hemellicht: overdag een lichte blauwe vulling, in de schemering het hoofdlicht van buiten
	moon.light_energy = lerpf(0.3, 0.42, dusk)
	moon.light_color = Color(0.70, 0.79, 1.0).lerp(Color(0.48, 0.56, 0.95), dusk)
	env.ambient_light_energy = lerpf(1.12, 1.3, dusk)
	env.ambient_light_color = Color(0.60, 0.67, 0.78).lerp(Color(0.38, 0.43, 0.62), dusk)
	env.tonemap_exposure = lerpf(EXPOSURE, EXPOSURE + 0.12, dusk)
	var haze := Color(0.86, 0.80, 0.73).lerp(Color(0.86, 0.64, 0.52), clampf(1.0 - e / 6.0, 0.0, 1.0))
	haze = haze.lerp(Color(0.2, 0.22, 0.38), clampf((-e) / 12.0, 0.0, 1.0))
	env.fog_light_color = haze
	env.volumetric_fog_albedo = haze.lightened(0.15)
	env.volumetric_fog_ambient_inject = lerpf(0.2, 0.6, dusk)
	sea_mat.set_shader_parameter("scatter_energy", lerpf(0.06, 0.8, clampf((e + 6.0) / 17.0, 0.0, 1.0)))
	sea_mat.set_shader_parameter("uw_light", 0.8 * _smooth(1.0, -6.0, e))
	sea_mat.set_shader_parameter("sun_dir_w", sv)
	sea_mat.set_shader_parameter("haze_color", haze)
	sea_mat.set_shader_parameter("whitecap", lerpf(0.35, 0.75, dusk))
	# lantaarns gaan aan rond de schemering
	var lan := clampf((3.0 - e) / 10.0, 0.0, 1.0)
	_set_lanterns(lan)
	# maan: zichtbaar zodra de zon onder is (zacht oplichtend, met halo)
	if moon_disc_mat != null:
		var mv := clampf((-e + 2.0) / 8.0, 0.0, 1.0)
		moon_disc_mat.albedo_color = Color(1.0, 0.96, 0.88, mv)
		moon_halo_mat.albedo_color = Color(0.78, 0.84, 1.0, 0.22 * mv)
		moon_disc.visible = mv > 0.01
		moon_halo.visible = mv > 0.01
	# de tafellamp brandt altijd, maar telt pas echt als het buiten donkerder wordt
	table_spot.light_energy = lerpf(3.6, 5.2, dusk)
	_seat_energy = lerpf(SEAT_LIGHT_DAY, SEAT_LIGHT_DUSK, dusk)
	lamp_glow.emission_energy_multiplier = lerpf(1.6, 3.5, dusk)
	table_fill.light_energy = lerpf(0.82, 0.95, dusk)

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
	sky_mat.set_shader_parameter("tint_a", Color(1.0, 0.97, 0.94))
	sky_mat.set_shader_parameter("tint_b", Color(1.06, 0.93, 0.88).lerp(Color(0.78, 0.8, 1.08), _smooth(0.0, -6.0, e)))
	sky_mat.set_shader_parameter("tint_c", Color(0.6, 0.64, 1.0).lerp(Color(0.4, 0.5, 1.0), _smooth(-8.0, -16.0, e)))
	sky_mat.set_shader_parameter("saturation", lerpf(0.92, 1.02, ab) * lerpf(1.0, 1.05, bc))
	var sc := Color(1.0, 0.86, 0.66).lerp(Color(1.0, 0.56, 0.28), _smooth(9.0, 0.0, e))
	sky_mat.set_shader_parameter("sun_color", sc * 1.15)
	sky_mat.set_shader_parameter("sun_disc", _smooth(-2.0, 0.5, e))
	var haze := Color(0.92, 0.80, 0.68).lerp(Color(0.92, 0.6, 0.45), _smooth(4.0, -3.0, e)).lerp(Color(0.25, 0.22, 0.42), _smooth(-4.0, -14.0, e))
	sky_mat.set_shader_parameter("haze_color", haze)
	sky_mat.set_shader_parameter("haze_amount", lerpf(0.3, 0.12, _smooth(-4.0, -14.0, e)) * lerpf(0.6, 1.0, _smooth(10.0, 2.0, e)))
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
	_update_seat_light(delta)
	if _dust.is_empty():
		for c in world.get_children():
			if c is GPUParticles3D and c.name == "Dust":
				_dust.append(c)
	for d in _dust:
		(d as GPUParticles3D).visible = Graphics.current >= 2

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
