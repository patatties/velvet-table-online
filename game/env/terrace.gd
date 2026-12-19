extends "res://game/stage_base.gd"
## Stage "Seaside Terrace": mediterraan buiten-terras in helder daglicht (eigen ontwerp, geen PKR-assets).
## Zandkleurige stenen balustrade rond het terras, zee met horizon, blauwe lucht met lichte bewolking,
## palmen en planten in terracotta potten, terracotta vloerband en houten vlonderring, warme zon en koele
## hemelvulling. Geen sombere avondsfeer: de tijd (t) schuift alleen de zonnehoogte/heldering binnen daglicht.
## Hangt als de andere stages onder de tafel: tafel, stoelen, kaarten en camera's komen van table_view.
##
## Materialen voor de tafel en stoelen (PKR-stijl) staan in game/env/env_mats.gd en worden hier via
## table_style()/chair_style()/apply_table_look() aangeboden; table_view hoeft alleen table_style() te lezen
## (al aanwezig) en kan voor de stoelen chair_style() gebruiken.

const SKY_DIR := "res://assets/environment/sky/"
const SEA_Y := -1.85
const TERRACE_R := 5.25           # zandstenen vlonder
const DECK_R := 6.75             # houten vlonderring met de balustrade erop
const BALUSTRADE_R := 6.42
const RAIL_TOP := 1.02           # bovenkant leuning
const TAIL_GAP := 0.29           # opening in de balustrade aan de camerakant (radialen, rond +z)
const SUN_AZIMUTH_DEG := 150.0   # zon van achter de camera (zuid-oost): gezichten en tafel in het licht
# WP4-uitbreiding: zwembad direct naast het terras, op het noord-westen (linksachter vanaf de stoelcamera, zoals
# in PKR-frame u8). Het bad ligt in de terrasring tussen de zandsteenband en de balustrade, op terrasniveau:
# wide hoek in radialen (0 = +z / zuid, richting +x = oost) en de binnen-/buitenrand in meters vanaf het midden.
const POOL_A0 := 3.246            # 186 gr: net west van noord
const POOL_A1 := 4.503            # 258 gr: west, iets noord
const POOL_R0 := 4.25             # binnenrand bad (buiten de zandsteenring)
const POOL_R1 := 6.22             # buitenrand bad, tegen de balustradeplint
const POOL_WATER_Y := -0.16       # wateroppervlak (hoog waterpeil, 16 cm onder de tegelrand)
const DAY_E0 := 43.0             # zonshoogte bij t = 0 (ochtend) en t = 1 (middag): altijd duidelijk dag
const DAY_E1 := 52.0
const AMBIENT_SKY := 0.75
const EXPOSURE := 0.98

var _deck_mat: StandardMaterial3D
var _floor_mat: StandardMaterial3D
var _sand_light: StandardMaterial3D
var _sand_dark: StandardMaterial3D
var _terra_floor: StandardMaterial3D
var _cloud_root: Node3D
var _palms: Array = []           # [crown Node3D, basisrotatie, fase]
var _boats: Array = []           # [Node3D, basispositie, snelheid, fase]

# ------------------------------------------------------------------ opbouw

func build() -> void:
	ambience_kind = "terrace"    # PKR Terrace: water, wind en vogels 12-18 dB onder spel (zie ambience.gd)
	ambience_day = 1.0
	can_sway = false
	sway_on = false
	_init_world()
	_floor_mat = EM.sandstone(Color(0.74, 0.64, 0.48), "terrace_floor_sand", 0.88)
	_sand_light = EM.sandstone(Color(0.82, 0.73, 0.57), "terrace_sand_light", 0.86)
	_sand_dark = EM.sandstone(Color(0.60, 0.52, 0.40), "terrace_sand_dark", 0.92)
	_terra_floor = EM.terracotta(Color(0.80, 0.45, 0.27), "terrace_terracotta_floor", 0.80)
	_deck_mat = EM.terrace_deck()
	_build_sky_and_env()
	_build_sea_and_coast()
	_build_floor()
	_build_pool()
	_build_balustrade()
	_build_planters_and_palms()
	_build_villas()
	_build_tiki_hut()
	_build_poolside_parasols()
	_build_flower_boxes()
	_build_far_scenery()
	_build_table_light()
	_build_dressing("modern")
	# fijne stofdeeltjes hoog achter de spelers, nooit tussen camera en vilt (zelfde regel als de andere stages)
	StageKit.dust(world, Vector3(0, 2.55, -3.0), Vector3(9.0, 1.2, 2.2), 22, Color(1.0, 0.97, 0.9), 0.005, 0.16)
	apply_tod(tod)

# ------------------------------------------------------------------ lucht, zon en omgeving

func _sun_vector(e_deg: float) -> Vector3:
	var e := deg_to_rad(e_deg)
	var az := deg_to_rad(SUN_AZIMUTH_DEG)
	return Vector3(sin(az) * cos(e), sin(e), -cos(az) * cos(e)).normalized()

func _build_sky_and_env() -> void:
	# Eigen, heldere daglucht via Godots procedurele lucht (geen zonsondergang-HDRI): blauw boven, lichtblauw aan de
	# horizon; de losse wolkenlaag en de zon komen erbij. Graphics.gd stelt radiance/process_mode op `sky` in.
	sky_mat = null
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.07, 0.30, 0.74)
	psm.sky_horizon_color = Color(0.38, 0.65, 0.92)
	psm.sky_curve = 0.07
	psm.sky_energy_multiplier = 1.0
	psm.ground_bottom_color = Color(0.12, 0.26, 0.36)
	psm.ground_horizon_color = Color(0.38, 0.62, 0.88)
	psm.ground_curve = 0.08
	psm.ground_energy_multiplier = 0.8
	psm.sun_angle_max = 6.0
	psm.sun_curve = 0.08
	psm.sky_cover = null
	sky = Sky.new()
	sky.sky_material = psm
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = AMBIENT_SKY
	env.ambient_light_color = Color(0.55, 0.68, 0.86)
	env.ambient_light_energy = 0.95
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = EXPOSURE
	env.tonemap_white = 12.0
	env.glow_enabled = true
	env.glow_intensity = 0.10
	env.glow_strength = 0.65
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 3.2
	env.glow_hdr_scale = 1.0
	env.glow_hdr_luminance_cap = 4.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.08
	env.adjustment_brightness = 1.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.00035
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.0
	env.fog_light_color = Color(0.76, 0.87, 0.97)
	env.fog_light_energy = 1.0
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0009
	env.volumetric_fog_albedo = Color(0.92, 0.95, 1.0)
	env.volumetric_fog_length = 60.0
	env.volumetric_fog_anisotropy = 0.3
	env.volumetric_fog_ambient_inject = 0.3
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 1.8
	env.ssao_power = 1.5
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.4
	env.ssr_enabled = true
	env.ssr_max_steps = 40
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.22
	world_env = WorldEnvironment.new()
	world_env.environment = env
	world.add_child(world_env)
	# warme zonnewit; schaduwen op volle kwaliteit zoals het jacht (Graphics schakelt dit per preset)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 2.15
	sun.light_angular_distance = 0.6
	sun.light_specular = 0.8
	sun.light_volumetric_fog_energy = 0.8
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.0
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 28.0
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.5
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	world.add_child(sun)
	# koele hemelvulling van de tegenoverliggende kant: gezichten die van de zon af kijken blijven fris, niet geel
	moon = DirectionalLight3D.new()
	moon.name = "SkyFill"
	moon.light_color = Color(0.64, 0.78, 1.0)
	moon.light_energy = 0.42
	moon.light_specular = 0.2
	moon.shadow_enabled = false
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	var fv := Vector3(-0.42, 0.52, 0.74).normalized()
	moon.transform.basis = Basis.looking_at(-fv, Vector3.UP)
	world.add_child(moon)

# ------------------------------------------------------------------ zee, horizon en verte

func _build_sea_and_coast() -> void:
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
	nt.bump_strength = 3.0
	sea_mat.set_shader_parameter("detail_normal", nt)
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.018
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 4
	fn.fractal_gain = 0.6
	var ft := NoiseTexture2D.new()
	ft.noise = fn
	ft.width = 256
	ft.height = 256
	ft.seamless = true
	ft.normalize = true
	sea_mat.set_shader_parameter("foam_noise", ft)
	# helder middagblauw met turkooise doorschijn en een lichte horizonnevel; geen kielzog (die hoort bij het jacht)
	sea_mat.set_shader_parameter("deep_color", Color(0.02, 0.16, 0.36))
	sea_mat.set_shader_parameter("scatter_color", Color(0.04, 0.44, 0.58))
	sea_mat.set_shader_parameter("scatter_energy", 1.0)
	sea_mat.set_shader_parameter("base_rough", 0.08)
	sea_mat.set_shader_parameter("wave_amp", 0.85)
	sea_mat.set_shader_parameter("detail_amount", 1.0)
	sea_mat.set_shader_parameter("flow_speed", 0.7)
	sea_mat.set_shader_parameter("foam_amount", 0.0)
	sea_mat.set_shader_parameter("whitecap", 0.12)
	sea_mat.set_shader_parameter("haze_color", Color(0.78, 0.88, 0.97))
	sea_mat.set_shader_parameter("horizon_haze", 0.7)
	sea_mat.set_shader_parameter("uw_light", 0.0)
	var near := PlaneMesh.new()
	near.size = Vector2(240, 240)
	near.subdivide_width = 180
	near.subdivide_depth = 180
	var n := _mi(world, near, sea_mat, Vector3(0, SEA_Y, 0))
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.name = "SeaNear"
	var far := PlaneMesh.new()
	far.size = Vector2(20000, 20000)
	far.subdivide_width = 16
	far.subdivide_depth = 16
	var f := _mi(world, far, sea_mat, Vector3(0, SEA_Y - 0.04, 0))
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.name = "SeaFar"
	# verre heuvels/landtongen aan de horizon (noord/noord-west), zacht door de nevel
	var land := EM.plain(Color(0.28, 0.36, 0.31), 1.0, 0.0, "terrace_far_land")
	var hill := SphereMesh.new()
	hill.radius = 1.0
	hill.height = 2.0
	hill.radial_segments = 20
	hill.rings = 8
	for spot in [[-430.0, -1050.0, 300.0, 46.0, 130.0], [120.0, -1250.0, 420.0, 38.0, 160.0], [620.0, -1080.0, 240.0, 32.0, 120.0]]:
		var h := _mi(world, hill, land, Vector3(spot[0], SEA_Y - 8.0, spot[1]), Vector3.ZERO, Vector3(spot[2], spot[3], spot[4]))
		h.name = "DistantIsland"
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# twee kleine zeilboten op de rede voor wat leven
	var white := EM.plain(Color(0.92, 0.92, 0.9), 0.5, 0.0, "terrace_boat_white")
	var sail := EM.plain(Color(0.95, 0.94, 0.9), 0.85, 0.0, "terrace_boat_sail")
	sail.cull_mode = BaseMaterial3D.CULL_DISABLED
	sail.backlight_enabled = true
	sail.backlight = Color(0.6, 0.58, 0.52)
	var mast := EM.plain(Color(0.35, 0.3, 0.25), 0.6, 0.0, "terrace_boat_mast")
	for b in [[Vector3(-46.0, SEA_Y, -128.0), 0.62, 0.62, 0.0, Vector3(0.55, 0, -0.22)], [Vector3(78.0, SEA_Y, -196.0), 0.42, 0.48, 2.0, Vector3(0.35, 0, -0.2)],
			[Vector3(-150.0, SEA_Y, 150.0), 0.5, 0.55, 4.0, Vector3(0.3, 0, 0.18)], [Vector3(190.0, SEA_Y, 96.0), 0.36, 0.44, 5.0, Vector3(-0.26, 0, 0.2)],
			[Vector3(-230.0, SEA_Y, -40.0), 0.72, 0.6, 6.0, Vector3(0.3, 0, -0.16)]]:
		var boat := Node3D.new()
		boat.name = "Boat_%d" % int(b[3])
		world.add_child(boat)
		boat.position = b[0]
		boat.rotation_degrees.y = b[1]
		boat.scale = Vector3.ONE * b[2]
		P.mi(boat, P.box(Vector3(2.4, 0.9, 9.0)), white, Vector3(0, 0.35, 0))
		P.mi(boat, P.box(Vector3(1.6, 0.5, 2.8)), white, Vector3(0, 1.0, 0.4))
		P.mi(boat, P.cyl(0.09, 14.0, 8), mast, Vector3(0, 7.4, 0.2))
		var sm := ArrayMesh.new()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 1.6, 1.0), Vector3(0, 13.4, 0.4), Vector3(0, 1.6, -4.2),
			Vector3(0, 1.8, 1.2), Vector3(0, 12.0, 0.6), Vector3(0, 1.0, 5.0)])
		arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT])
		sm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var sails := P.mi(boat, sm, sail, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
		sails.name = "Sails"
		_boats.append([boat, boat.position, b[4], b[3]])

# ------------------------------------------------------------------ vloer

## Punt op afstand `r` onder hoek `deg` (graden, 0 = +z / zuid, 90 = +x / oost; zoals de balustrade-hoeken).
func _polar(r: float, deg: float, y := 0.0) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(sin(a) * r, y, cos(a) * r)

func _ring_flat(r0: float, r1: float, y: float, segs := 96, a0 := 0.0, a1 := TAU) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var t0 := lerpf(a0, a1, float(i) / segs)
		var t1 := lerpf(a0, a1, float(i + 1) / segs)
		var p00 := Vector3(sin(t0) * r0, y, cos(t0) * r0)
		var p01 := Vector3(sin(t0) * r1, y, cos(t0) * r1)
		var p10 := Vector3(sin(t1) * r0, y, cos(t1) * r0)
		var p11 := Vector3(sin(t1) * r1, y, cos(t1) * r1)
		_quad(st, p00, p10, p11, p01, Vector3.UP)
	return st.commit()

## Driekhoek met de juiste winding voor de gewenste normaal (Godot: voorkant is met de klok mee vanaf de normaal-
## kant, dus de rechtshandige kruisproduct hoort tegen de normaal in te wijzen). Zonder indexbuffer: eenvoudig en
## betrouwbaar voor de grote ringen en daken.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var tmp := b
		b = c
		c = tmp
	for p in [a, b, c]:
		st.set_normal(n)
		st.set_uv(Vector2(p.x, p.z))
		st.add_vertex(p)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	_tri(st, a, b, c, n)
	_tri(st, a, c, d, n)

## Massieve ring (bovenkant + buiten- en binnenwand) langs een boog; voor leuningen, plinten en banden.
func _arc_ring_solid(r0: float, r1: float, y0: float, y1: float, a0: float, a1: float, segs := 96) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var t0 := lerpf(a0, a1, float(i) / segs)
		var t1 := lerpf(a0, a1, float(i + 1) / segs)
		var d0 := Vector3(sin(t0), 0, cos(t0))
		var d1 := Vector3(sin(t1), 0, cos(t1))
		# bovenkant
		_quad(st,
			Vector3(d0.x * r0, y1, d0.z * r0), Vector3(d0.x * r1, y1, d0.z * r1),
			Vector3(d1.x * r1, y1, d1.z * r1), Vector3(d1.x * r0, y1, d1.z * r0), Vector3.UP)
		# buitenwand
		_quad(st,
			Vector3(d0.x * r1, y0, d0.z * r1), Vector3(d0.x * r1, y1, d0.z * r1),
			Vector3(d1.x * r1, y1, d1.z * r1), Vector3(d1.x * r1, y0, d1.z * r1), (d0 + d1).normalized())
		# binnenwand
		_quad(st,
			Vector3(d0.x * r0, y0, d0.z * r0), Vector3(d1.x * r0, y0, d1.z * r0),
			Vector3(d1.x * r0, y1, d1.z * r0), Vector3(d0.x * r0, y1, d0.z * r0), -(d0 + d1).normalized())
	# eindvlakken (meestal achter een post of buiten beeld)
	for a in [a0, a1]:
		var d := Vector3(sin(a), 0, cos(a))
		var tan := Vector3(cos(a), 0, -sin(a))
		var nrm: Vector3 = tan if a == a0 else -tan
		_quad(st,
			Vector3(d.x * r0, y0, d.z * r0), Vector3(d.x * r1, y0, d.z * r1),
			Vector3(d.x * r1, y1, d.z * r1), Vector3(d.x * r0, y1, d.z * r0), nrm)
	return st.commit()

func _build_floor() -> void:
	# vloer als aaneengesloten ringzones op exact dezelfde hoogte (y = 0), zonder over elkaar liggende
	# vlakken: dat zou op afstand en onder een lage hoek gaan zinderen/z-fighten.
	var zones := [
		[1.20, 1.26, _terra_floor],
		[1.26, 2.04, _floor_mat],
		[2.04, 2.09, _sand_dark],
		[2.09, 4.28, _floor_mat],
		[4.28, 4.32, _sand_dark],
		[4.32, 4.88, _terra_floor],
		[4.88, 4.92, _sand_dark],
	]
	var idx := 0
	for z in zones:
		var mesh: ArrayMesh
		if z[0] >= POOL_R0 - 0.001:
			# buiten de zwembadbocht: het bad neemt dit deel van de terrasring in (zie _build_pool)
			mesh = _arc_ring_solid(z[0], z[1], -0.3, 0.0, POOL_A1, POOL_A0 + TAU, 96)
		else:
			mesh = _arc_ring_solid(z[0], z[1], -0.3, 0.0, 0.0, TAU, 96)
		var mi := _mi(ship, mesh, z[2], Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if idx == 5:
			mi.name = "TerracottaBand"
		idx += 1
	# binnenschijf onder de terracotta ring
	var base := _mi(ship, P.cyl(1.20, 0.3, 64), _floor_mat, Vector3(0, -0.15, 0), Vector3.ZERO, Vector3.ONE, false)
	base.name = "TerraceFloor"
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# houten vlonderring (warm teakhout) tussen de zandstenen vloer en de balustrade, met een uitsparing voor het bad
	var deck := _mi(ship, _arc_ring_solid(4.92, DECK_R, -0.3, 0.0, POOL_A1, POOL_A0 + TAU, 128), _deck_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
	deck.name = "WoodDeck"
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# zandstenen buitenrand/plint en de klip waar het terras op staat
	_mi(ship, _arc_ring_solid(DECK_R - 0.02, DECK_R + 0.22, -0.05, 0.17, 0.0, TAU, 128), _sand_dark).name = "TerraceCurb"
	var cliff := _mi(ship, P.cyl(DECK_R + 0.2, 3.2, 64, DECK_R + 0.06), EM.sandstone(Color(0.60, 0.53, 0.42), "terrace_cliff", 0.94), Vector3(0, -1.75, 0))
	cliff.name = "TerraceCliff"
	cliff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ------------------------------------------------------------------ zwembad (direct naast het terras, NW)

## Eigengemaakt zwembad in de terrasring: gebogen bad met tegelrand, mozaïekwanden, turkoois water, trapje
## en een brede tegelband die tot de balustradeplint doorloopt (zoals PKR-frame u8: blauw water linksachter
## het terras, tussen de tafel en de leuning). Alle delen liggen op eigen hoogtes (geen z-fighting).
func _build_pool() -> void:
	var a0 := POOL_A0
	var a1 := POOL_A1
	var tile := EM.pool_tile()
	var tile_deep := EM.pool_tile(Color(0.16, 0.62, 0.76), "terrace_pool_tile_deep", 0.32)
	var tile_band := EM.pool_tile(Color(0.10, 0.46, 0.62), "terrace_pool_tile_band", 0.30)
	var water := EM.pool_water()
	var seg := 56
	# wateroppervlak, vlak onder de rand
	var wt := _mi(ship, _ring_flat(POOL_R0 + 0.20, 6.10, POOL_WATER_Y, seg, a0 + 0.012, a1 - 0.012), water, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
	wt.name = "PoolWater"
	wt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# badbodem en binnen-/buitenwand (tegels)
	var bottom := _mi(ship, _ring_flat(POOL_R0 + 0.18, 6.12, -0.95, seg, a0, a1), tile, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
	bottom.name = "PoolFloor"
	bottom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wall_in := _mi(ship, _arc_ring_solid(POOL_R0 + 0.16, POOL_R0 + 0.19, -0.95, -0.02, a0, a1, seg), tile_deep)
	wall_in.name = "PoolWallInner"
	wall_in.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wall_out := _mi(ship, _arc_ring_solid(6.08, 6.11, -0.95, -0.02, a0, a1, seg), tile_deep)
	wall_out.name = "PoolWallOuter"
	wall_out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# tegelrand (coping): binnenrand naast de zandsteenring, buitenrand tot aan de plint van de balustrade
	var cope_in := _mi(ship, _arc_ring_solid(POOL_R0 - 0.05, POOL_R0 + 0.22, 0.0, 0.055, a0 - 0.006, a1 + 0.006, seg), tile)
	cope_in.name = "PoolCopingInner"
	var cope_out := _mi(ship, _arc_ring_solid(6.06, DECK_R + 0.01, 0.0, 0.055, a0 - 0.006, a1 + 0.006, seg), tile)
	cope_out.name = "PoolCopingOuter"
	cope_out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# donkere tegelband net onder de rand (leesbare waterlijn), aan de binnen- en buitenzijde
	_mi(ship, _arc_ring_solid(POOL_R0 + 0.155, POOL_R0 + 0.20, -0.13, -0.05, a0, a1, seg), tile_band).name = "PoolTileLineInner"
	_mi(ship, _arc_ring_solid(6.07, 6.115, -0.13, -0.05, a0, a1, seg), tile_band).name = "PoolTileLineOuter"
	# trapje met rvs leuning aan het oostelijke uiteinde van het bad
	var steel := EM.steel()
	var la := a0 + 0.22
	var ladder := Node3D.new()
	ladder.name = "PoolLadder"
	ship.add_child(ladder)
	for da in [-0.085, 0.085]:
		var base_p := _polar(POOL_R0 + 0.26, rad_to_deg(la + da))
		P.mi(ladder, P.cyl(0.024, 1.35, 10), steel, base_p + Vector3(0, 0.10, 0))
		var top_p := _polar(POOL_R0 + 0.02, rad_to_deg(la + da))
		P.mi(ladder, P.cyl(0.024, 0.55, 10), steel, top_p + Vector3(0, 0.50, 0))
	for k in 3:
		var rp := _polar(POOL_R0 + 0.20, rad_to_deg(la), -0.30 - k * 0.24)
		var rg := P.mi(ladder, P.box(Vector3(0.40, 0.035, 0.035)), steel, rp)
		rg.rotation.y = -(la)

# ------------------------------------------------------------------ balustrade (zandsteen)

func _build_balustrade() -> void:
	var a0 := TAIL_GAP
	var a1 := TAU - TAIL_GAP
	# plint, balusters, leuning
	var plinth := _mi(ship, _arc_ring_solid(BALUSTRADE_R - 0.16, BALUSTRADE_R + 0.16, 0.0, 0.15, a0, a1, 96), _sand_light)
	plinth.name = "BalustradePlinth"
	var top := _mi(ship, _arc_ring_solid(BALUSTRADE_R - 0.18, BALUSTRADE_R + 0.18, RAIL_TOP - 0.15, RAIL_TOP, a0, a1, 96), _sand_light)
	top.name = "BalustradeRail"
	# balusters: één lathe-mesh in een MultiMesh (één draw call voor de hele ring)
	var prof := PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(0.105, 0.0), Vector2(0.105, 0.03), Vector2(0.070, 0.055),
		Vector2(0.056, 0.15), Vector2(0.090, 0.30), Vector2(0.102, 0.47), Vector2(0.072, 0.59),
		Vector2(0.062, 0.66), Vector2(0.092, 0.70), Vector2(0.092, 0.74), Vector2(0.0, 0.74)])
	var bal_mesh := P.cached("terrace_baluster", func(): return MeshUtil.lathe(prof, 14))
	# posts op vaste hoeken (8 stuks, inclusief de twee bij de opening)
	var posts: Array = []
	for k in 8:
		posts.append(lerpf(a0, a1, float(k) / 7.0))
	var xf: Array = []
	var post_xf: Array = []
	var cap_xf: Array = []
	# balusters tussen de posts, met vaste tussenruimte
	for pi in posts.size() - 1:
		var s0: float = posts[pi]
		var s1: float = posts[pi + 1]
		var cnt := maxi(1, int(round((s1 - s0) * BALUSTRADE_R / 0.40)))
		for j in cnt:
			var a := lerpf(s0, s1, (float(j) + 0.5) / cnt)
			var p := Vector3(sin(a) * BALUSTRADE_R, 0.15, cos(a) * BALUSTRADE_R)
			xf.append(Transform3D(Basis(Vector3.UP, a), p))
	_multi(ship, bal_mesh, _sand_light, xf, false).name = "Balusters"
	for pa in posts:
		var pp := Vector3(sin(pa) * BALUSTRADE_R, 0.0, cos(pa) * BALUSTRADE_R)
		post_xf.append(Transform3D(Basis(Vector3.UP, pa), pp + Vector3(0, 0.55, 0)))
		cap_xf.append(Transform3D(Basis(Vector3.UP, pa), pp + Vector3(0, 1.12, 0)))
	_multi(ship, MeshUtil.rounded_box(Vector3(0.34, 1.10, 0.34), 0.02, 2), _sand_light, post_xf, true).name = "BalustradePosts"
	_multi(ship, MeshUtil.rounded_box(Vector3(0.42, 0.09, 0.42), 0.02, 2), _sand_light, cap_xf, true).name = "BalustradeCaps"

# ------------------------------------------------------------------ palmen, planters en bloemen

## Stam als taps toelopende buis langs een licht gebogen lijn (één mesh).
func _trunk_mesh(n: int, h: float, lean: Vector2, r0: float, r1: float, sides := 10) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = []
	for i in n + 1:
		var t := float(i) / n
		pts.append(Vector3(lean.x * h * t * t, h * t, lean.y * h * t * t))
	for i in n:
		var t0 := float(i) / n
		var t1 := float(i + 1) / n
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var dir := (b - a).normalized()
		var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		var u := dir.cross(up).normalized()
		var v := u.cross(dir).normalized()
		var ra := lerpf(r0, r1, t0)
		var rb := lerpf(r0, r1, t1)
		for s in sides:
			var a0 := TAU * s / sides
			var a1 := TAU * (s + 1) / sides
			var n0 := u * cos(a0) + v * sin(a0)
			var n1 := u * cos(a1) + v * sin(a1)
			var p00 := a + n0 * ra
			var p01 := a + n1 * ra
			var p10 := b + n0 * rb
			var p11 := b + n1 * rb
			_tri(st, p00, p10, p11, (n0 + n1).normalized())
			_tri(st, p00, p11, p01, (n0 + n1).normalized())
	return st.commit()

## Kroon van bladveer: gebogen steel met aan weerszijden puntige blaadjes (één mesh, vertexkleuren voor variatie).
func _frond_mesh(fronds: int, frond_len: float, seed_v: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(1, 1, 1))
	for f in fronds:
		var az := TAU * float(f) / fronds + rng.randf_range(-0.18, 0.18)
		var dir := Vector3(cos(az), 0, sin(az))
		var side := Vector3(-sin(az), 0, cos(az))
		var L := frond_len * rng.randf_range(0.85, 1.15)
		var lift := rng.randf_range(0.42, 0.62)
		var droop := rng.randf_range(0.62, 0.8)
		var n := 9
		var stems: Array = []
		for i in n + 1:
			var t := float(i) / n
			stems.append(dir * (L * t) + Vector3.UP * (L * (lift * t - droop * t * t)))
		var tint := Color(0.78, 0.92, 0.70).lerp(Color(1.0, 1.0, 0.86), rng.randf())
		for i in n:
			var p0: Vector3 = stems[i]
			var p1: Vector3 = stems[i + 1]
			var tan := (p1 - p0).normalized()
			var t := (float(i) + 0.5) / n
			var w := 0.34 * L * sin(PI * sqrt(t)) * rng.randf_range(0.9, 1.05)
			for sgn in [-1.0, 1.0]:
				var tip: Vector3 = p0.lerp(p1, 0.35) + side * sgn * w + Vector3.DOWN * (0.18 * w) + tan * (0.10 * w)
				var base_a: Vector3 = p0 + tan * 0.02
				var base_b: Vector3 = p1 + tan * 0.02
				var c := Color(tint.r * 0.78, tint.g * 0.86, tint.b * 0.78)
				for p in [base_a, base_b, tip]:
					st.set_normal(Vector3.UP)
					st.set_color(c)
					st.set_uv(Vector2(t, 0.5))
					st.add_vertex(p)
		# dunne steel/rib langs de bovenkant
		var rib := Color(0.62, 0.72, 0.48)
		for i in n:
			var q0: Vector3 = stems[i]
			var q1: Vector3 = stems[i + 1]
			var rt := (q1 - q0).normalized().cross(Vector3.UP).normalized() * 0.018
			for p in [q0 - rt, q0 + rt, q1 + rt, q0 - rt, q1 + rt, q1 - rt]:
				st.set_normal(Vector3.UP)
				st.set_color(rib)
				st.set_uv(Vector2.ZERO)
				st.add_vertex(p)
	return st.commit()

func _pot_mesh() -> Mesh:
	return P.cached("terrace_pot", func():
		var prof := PackedVector2Array([
			Vector2(0.0, 0.0), Vector2(0.31, 0.0), Vector2(0.34, 0.025), Vector2(0.44, 0.47),
			Vector2(0.49, 0.52), Vector2(0.49, 0.58), Vector2(0.45, 0.58), Vector2(0.40, 0.54), Vector2(0.0, 0.52)])
		return MeshUtil.lathe(prof, 28))

func _palm(pos: Vector3, h: float, lean: Vector2, pot: bool, seed_v: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 79 + 3
	var root := Node3D.new()
	root.name = "Palm_%d" % seed_v
	root.position = pos
	ship.add_child(root)
	var base_y := 0.0
	if pot:
		P.mi(root, _pot_mesh(), EM.terracotta(), Vector3.ZERO)
		P.mi(root, P.cyl(0.40, 0.02, 20), EM.plain(Color(0.10, 0.075, 0.055), 1.0, 0.0, "terrace_soil"), Vector3(0, 0.515, 0), Vector3.ZERO, Vector3.ONE, false)
		base_y = 0.50
	var trunk := P.mi(root, _trunk_mesh(8, h, lean, 0.17, 0.105, 10), EM.palm_trunk(), Vector3(0, base_y, 0))
	trunk.name = "Trunk"
	var top := Vector3(lean.x * h, base_y + h, lean.y * h)
	var crown := Node3D.new()
	crown.name = "Crown"
	crown.position = top
	root.add_child(crown)
	var fr := P.mi(crown, _frond_mesh(10, h * 0.42, seed_v, rng), EM.palm_leaf(), Vector3.ZERO)
	fr.name = "Fronds"
	fr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_palms.append([crown, crown.rotation, rng.randf() * TAU])
	return root

func _build_planters_and_palms() -> void:
	# Palmen rondom het terras (360 gr): in de noord-westhoek bij het zwembad, noord-oost, west, zuid-oost,
	# zuid-west en oost. De potten staan binnen de balustrade en naast (niet in) het zwembad.
	_palm(Vector3(-2.38, 0, -2.64), 3.4, Vector2(0.10, -0.05), true, 1)     # NW, langs het zwembad (linksachter)
	_palm(Vector3(2.10, 0, -5.19), 3.2, Vector2(0.04, -0.10), true, 2)      # NNO (naast de hut)
	_palm(Vector3(-5.30, 0, 0.37), 3.7, Vector2(0.07, 0.04), true, 3)       # W
	_palm(Vector3(3.05, 0, 4.87), 3.1, Vector2(-0.08, 0.06), true, 4)       # ZO
	_palm(Vector3(-2.88, 0, 4.98), 3.5, Vector2(0.08, 0.05), true, 5)       # ZW
	_palm(Vector3(5.61, 0, 0.99), 3.2, Vector2(-0.06, 0.05), true, 6)       # O (tussen hut en ligstoelen in)
	# planten in terracotta potten (bestaande Poly Haven-modellen): bij de ingang en aan de zuid-oostkant
	for spot in [[-1.15, 5.55, 20.0, 1.0, "potted_plant_02"], [1.15, 5.55, 150.0, 1.05, "potted_plant_04"],
			[4.05, 4.55, 240.0, 1.0, "potted_plant_02"]]:
		P.place(ship, P.model(spot[4]), Vector3(spot[0], 0, spot[1]), spot[2], spot[3])
	# bloeiende struiken (bougainvillea/oleander-achtig): groene bollen met felle oranje/gele/rode/roze bloemen
	var shrub_mat := EM.shrub_green()
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 12
	ball.rings = 6
	var flower_orange := EM.plain(Color(0.98, 0.48, 0.10), 0.7, 0.0, "terrace_flower_orange")
	var flower_yellow := EM.plain(Color(0.98, 0.80, 0.18), 0.7, 0.0, "terrace_flower_yellow")
	var flower_red := EM.plain(Color(0.95, 0.12, 0.10), 0.65, 0.0, "terrace_flower_red")
	var flower_pink := EM.plain(Color(0.97, 0.38, 0.58), 0.65, 0.0, "terrace_flower_pink")
	var fl_or: Array = []
	var fl_ye: Array = []
	var fl_re: Array = []
	var fl_pi: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	for bush in [[Vector3(-5.07, 0.55, 2.93), 0.58], [Vector3(3.38, 0.55, -5.02), 0.56]]:
		var bp: Vector3 = bush[0]
		var s: float = bush[1]
		for k in 5:
			var dx := rng.randf_range(-0.35, 0.35) * s / 0.6
			var dz := rng.randf_range(-0.35, 0.35) * s / 0.6
			var rr := s * rng.randf_range(0.55, 0.85)
			_mi(ship, ball, shrub_mat, bp + Vector3(dx, rng.randf_range(-0.05, 0.3), dz), Vector3.ZERO, Vector3(rr, rr * 0.85, rr))
		for k in 30:
			var a := rng.randf() * TAU
			var rr2 := s * rng.randf_range(0.45, 0.95)
			var fp := bp + Vector3(cos(a) * rr2, rng.randf_range(-0.05, 0.55), sin(a) * rr2)
			var xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.7, 1.3)), fp)
			var pick := rng.randf()
			if pick < 0.32:
				fl_or.append(xf)
			elif pick < 0.56:
				fl_ye.append(xf)
			elif pick < 0.80:
				fl_re.append(xf)
			else:
				fl_pi.append(xf)
	# een pot onder elke struik
	for bp2 in [[-5.07, 2.93], [3.38, -5.02]]:
		P.mi(ship, _pot_mesh(), EM.terracotta(), Vector3(bp2[0], 0, bp2[1]), Vector3.ZERO, Vector3.ONE * 0.85)
	var fb := SphereMesh.new()
	fb.radius = 0.06
	fb.height = 0.12
	fb.radial_segments = 8
	fb.rings = 4
	if not fl_or.is_empty():
		_multi(ship, fb, flower_orange, fl_or, false).name = "FlowersOrange"
	if not fl_ye.is_empty():
		_multi(ship, fb, flower_yellow, fl_ye, false).name = "FlowersYellow"
	if not fl_re.is_empty():
		_multi(ship, fb, flower_red, fl_re, false).name = "FlowersRed"
	if not fl_pi.is_empty():
		_multi(ship, fb, flower_pink, fl_pi, false).name = "FlowersPink"
	_build_clouds()

## Lichte bewolking: zachte, doorschijnende wolkensluiers hoog aan de noordelijke hemel (billboards, 1 materiaal).
func _build_clouds() -> void:
	_cloud_root = Node3D.new()
	_cloud_root.name = "Clouds"
	world.add_child(_cloud_root)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.62))
	g.add_point(0.42, Color(1, 1, 1, 0.38))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.0))
	g.set_offset(g.get_point_count() - 1, 1.0)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = gt
	m.albedo_color = Color(1.0, 1.0, 1.0, 0.85)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.disable_receive_shadows = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var specs := [
		[-150.0, 62.0, -230.0, 135.0, 34.0], [-40.0, 78.0, -260.0, 155.0, 38.0],
		[82.0, 66.0, -235.0, 140.0, 34.0], [178.0, 56.0, -210.0, 115.0, 30.0],
		[-235.0, 52.0, -190.0, 105.0, 28.0], [20.0, 96.0, -300.0, 180.0, 42.0],
		[-95.0, 44.0, -180.0, 90.0, 24.0]]
	for c in specs:
		var q := QuadMesh.new()
		q.size = Vector2(c[3], c[4])
		var mi := P.mi(_cloud_root, q, m, Vector3(c[0], c[1], c[2]), Vector3.ZERO, Vector3.ONE, false)
		mi.rotation_degrees.z = rng.randf_range(-5.0, 5.0)
		mi.name = "Cloud"

# ------------------------------------------------------------------ villa op de achtergrond

## Schilddak: vier hellende vlakken op een rechthoekige basis rond een korte nok (eigen mesh, één draw call).
func _hip_roof(w: float, d: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := w * 0.5
	var hz := d * 0.5
	var ridge := maxf(0.0, (w - d) * 0.35)
	var a := Vector3(-hx, 0, hz)
	var b := Vector3(hx, 0, hz)
	var c := Vector3(hx, 0, -hz)
	var e := Vector3(-hx, 0, -hz)
	var r0 := Vector3(-ridge, h, 0)
	var r1 := Vector3(ridge, h, 0)
	# zuid- en noordvlak (trapezoïden) en de twee zijden (driehoeken)
	var faces := [
		[a, b, r1, r0], [c, e, r0, r1], [b, c, r1], [e, a, r0]]
	for f in faces:
		var pts: Array = f
		if pts.size() >= 3:
			var p0v: Vector3 = pts[0]
			var p1v: Vector3 = pts[1]
			var p2v: Vector3 = pts[2]
			var nn: Vector3 = (p1v - p0v).cross(p2v - p0v).normalized()
			if nn.y < 0.0:
				nn = -nn
			for i in range(1, pts.size() - 1):
				_tri(st, p0v, pts[i], pts[i + 1], nn)
	return st.commit()

func _villa(pos: Vector3, size: Vector3, yaw: float, seed_v: int) -> void:
	var root := Node3D.new()
	root.name = "Villa_%d" % seed_v
	root.position = pos
	root.rotation_degrees.y = yaw
	world.add_child(root)
	# stenige klip onder de villa, zodat hij boven de zee staat
	P.mi(root, P.box(Vector3(size.x + 0.8, 5.0, size.z + 0.8)), _sand_dark, Vector3(0, -2.55, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var stucco := EM.stucco()
	P.mi(root, P.box(Vector3(size.x, size.y, size.z)), stucco, Vector3(0, size.y * 0.5, 0))
	# schilddak met oranjerode dakpannen (pannenrijen via textuur) en brede overstek
	var roof_mat := EM.roof_tiles()
	var rf := P.mi(root, _hip_roof(size.x + 1.1, size.z + 1.1, 1.75), roof_mat, Vector3(0, size.y + 0.10, 0))
	rf.name = "Roof"
	# daklijst en een tweede, lagere dakvleugel aan de zijkant
	P.mi(root, P.box(Vector3(size.x + 0.7, 0.16, size.z + 0.7)), stucco, Vector3(0, size.y + 0.04, 0))
	var wing_w := size.x * 0.42
	P.mi(root, P.box(Vector3(wing_w, size.y * 0.82, size.z * 0.9)), stucco, Vector3(size.x * 0.5 + wing_w * 0.5 - 0.2, size.y * 0.41, 0.25))
	P.mi(root, _hip_roof(wing_w + 0.9, size.z * 0.9 + 0.9, 1.1), roof_mat, Vector3(size.x * 0.5 + wing_w * 0.5 - 0.2, size.y * 0.82 + 0.06, 0.25))
	# ramen met blauwe luiken (helder geschilderd); twee verdiepingen bij een hoge villa
	var win := EM.plain(Color(0.14, 0.22, 0.32), 0.22, 0.15, "terrace_window")
	var shutter := EM.shutter_blue()
	var frame := EM.plain(Color(0.97, 0.96, 0.92), 0.7, 0.0, "terrace_window_frame")
	var cols := maxi(2, int(size.x / 1.9))
	var floors := 2 if size.y >= 4.2 else 1
	for k in cols:
		var x := lerpf(-size.x * 0.36, size.x * 0.36, float(k) / maxf(1.0, cols - 1.0))
		for fl in floors:
			var y := (1.15 if floors == 1 else 1.15 + fl * 1.95)
			if y > size.y - 0.75:
				continue
			P.mi(root, P.box(Vector3(0.86, 1.10, 0.05)), frame, Vector3(x, y, size.z * 0.5 + 0.02), Vector3.ZERO, Vector3.ONE, false)
			P.mi(root, P.box(Vector3(0.72, 0.98, 0.06)), win, Vector3(x, y, size.z * 0.5 + 0.03), Vector3.ZERO, Vector3.ONE, false)
			for sx in [-1.0, 1.0]:
				P.mi(root, P.box(Vector3(0.30, 1.08, 0.07)), shutter, Vector3(x + sx * 0.58, y, size.z * 0.5 + 0.04), Vector3.ZERO, Vector3.ONE, false)
	# deur op de begane grond (donkerblauw geschilderd)
	P.mi(root, P.box(Vector3(0.95, 1.95, 0.06)), EM.plain(Color(0.10, 0.24, 0.34), 0.55, 0.0, "terrace_door"), Vector3(-size.x * 0.22, 0.98, size.z * 0.5 + 0.03))
	# balkon op de verdieping met witte balustrade (alleen bij hoge villa's)
	if floors == 2:
		var by := 2.15
		P.mi(root, P.box(Vector3(size.x * 0.62, 0.10, 0.9)), stucco, Vector3(-size.x * 0.08, by, size.z * 0.5 + 0.45))
		for bx in [-1.0, -0.33, 0.33, 1.0]:
			P.mi(root, P.box(Vector3(0.07, 0.78, 0.07)), stucco, Vector3(-size.x * 0.08 + bx * size.x * 0.29, by + 0.44, size.z * 0.5 + 0.84)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		P.mi(root, P.box(Vector3(size.x * 0.62, 0.07, 0.09)), stucco, Vector3(-size.x * 0.08, by + 0.86, size.z * 0.5 + 0.84))
	# terrasafdak/luifel aan de zijkant
	P.mi(root, P.box(Vector3(2.0, 0.14, size.z * 0.62)), roof_mat, Vector3(-size.x * 0.5 - 0.9, 2.1, 0))
	for sx2 in [-size.x * 0.5 - 1.8, -size.x * 0.5 - 0.1]:
		P.mi(root, P.box(Vector3(0.14, 2.05, 0.14)), stucco, Vector3(sx2, 1.02, size.z * 0.26))

func _build_villas() -> void:
	# Hoofdvilla achter het zwembad (noord-west): wit stuc, oranjerood pannendak, blauwe luiken.
	# De villa's staan laag op de klip (net boven de zee) en verder weg, zodat dak en luiken vanuit de
	# stoel- en overzichtscamera boven de balustrade uitkomen.
	_villa(Vector3(-11.5, -0.9, -17.5), Vector3(7.8, 3.9, 5.4), 18.0, 1)
	# Tweede villa rechtsachter (noord-oost) en twee kleine verder west/oost, zodat de achtergrond rond is.
	_villa(Vector3(12.0, -1.1, -19.0), Vector3(5.6, 3.2, 4.6), -26.0, 2)
	_villa(Vector3(-25.0, -1.3, -10.0), Vector3(5.0, 3.0, 4.2), 36.0, 3)
	_villa(Vector3(23.0, -1.5, -8.0), Vector3(4.6, 2.8, 4.0), -50.0, 4)

# ------------------------------------------------------------------ rieten hut, parasols, ligstoelen, bloembakken en 360-gr decor

## Tiki-hut met rieten dak aan de oostkant (rechtsachter vanaf de stoelcamera, zoals PKR-frame t38):
## vier bamboepalen, open bar met blad en flessen, dubbele rieten kap. Opening gericht op de tafel.
func _build_tiki_hut() -> void:
	var deg := 128.0
	var root := Node3D.new()
	root.name = "TikiHut"
	root.position = _polar(5.0, deg)
	root.rotation.y = deg_to_rad(deg + 180.0)
	ship.add_child(root)
	var bamboo := EM.bamboo()
	var teak := EM.teak(2.0)
	var thatch := EM.thatch()
	# vier palen + ringbalken
	for sx in [-0.78, 0.78]:
		for sz in [-0.78, 0.78]:
			P.mi(root, P.cyl(0.065, 2.25, 10), bamboo, Vector3(sx, 1.125, sz))
	for sz2 in [-0.78, 0.78]:
		P.mi(root, P.box(Vector3(2.0, 0.10, 0.10)), bamboo, Vector3(0, 2.22, sz2))
	for sx2 in [-0.78, 0.78]:
		P.mi(root, P.box(Vector3(0.10, 0.10, 2.0)), bamboo, Vector3(sx2, 2.22, 0))
	# rieten dak: hoofdkap + bredere, lagere rafelrand
	var roof := P.mi(root, _hip_roof(2.85, 2.75, 1.25), thatch, Vector3(0, 2.26, 0))
	roof.name = "ThatchRoof"
	var skirt := P.mi(root, _hip_roof(3.06, 2.96, 0.46), thatch, Vector3(0, 2.02, 0))
	skirt.name = "ThatchSkirt"
	# bar met blad, verticale latten en flessen
	P.mi(root, P.box(Vector3(1.95, 0.92, 0.48)), teak, Vector3(0, 0.46, 0.42))
	P.mi(root, P.box(Vector3(2.12, 0.08, 0.62)), EM.terrace_chair_frame(), Vector3(0, 0.97, 0.40))
	for k in 7:
		P.mi(root, P.box(Vector3(0.09, 0.80, 0.05)), EM.teak(2.0), Vector3(lerpf(-0.78, 0.78, float(k) / 6.0), 0.46, 0.68))
	var bottle_mats := [EM.plain(Color(0.10, 0.42, 0.20), 0.12, 0.2, "terrace_bottle_green"), EM.plain(Color(0.52, 0.30, 0.08), 0.14, 0.2, "terrace_bottle_amber"),
		EM.plain(Color(0.68, 0.74, 0.80), 0.10, 0.2, "terrace_bottle_glass")]
	for k in 5:
		var mesh_kind := "wine" if k % 2 == 0 else "champagne"
		P.mi(root, P.bottle_mesh(mesh_kind), bottle_mats[k % 3], Vector3(lerpf(-0.68, 0.68, float(k) / 4.0), 1.01 + (0.02 if mesh_kind == "wine" else 0.0), 0.46), Vector3.ZERO, Vector3.ONE * 0.92, false)
	# twee barkrukken aan de tafelkant
	for kx in [-0.52, 0.52]:
		P.mi(root, P.cyl(0.045, 0.60, 8), bamboo, Vector3(kx, 0.30, 1.02))
		P.mi(root, P.cyl(0.19, 0.07, 14), teak, Vector3(kx, 0.64, 1.02))
		P.mi(root, P.cyl(0.14, 0.025, 14), EM.terracotta(), Vector3(kx, 0.01, 1.02)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Parasol: stenen voet, paal, ronde doek- of rieten kap. `thatched` geeft een dubbele rieten kap met rafelrand.
func _parasol(pos: Vector3, pole_h: float, radius: float, mat: Material, thatched: bool, nm: String) -> Node3D:
	var root := Node3D.new()
	root.name = nm
	root.position = pos
	ship.add_child(root)
	var wood := EM.bamboo() if thatched else EM.plain(Color(0.52, 0.40, 0.26), 0.6, 0.0, "terrace_parasol_pole")
	P.mi(root, P.cyl(radius * 0.34, 0.16, 16, radius * 0.24), _sand_dark, Vector3(0, 0.08, 0))
	P.mi(root, P.cyl(0.05, pole_h, 12), wood, Vector3(0, pole_h * 0.5, 0))
	var drop := radius * (0.62 if thatched else 0.40)
	var canopy := P.mi(root, P.cyl(radius, drop, 12, 0.05), mat, Vector3(0, pole_h + drop * 0.5 - 0.05, 0))
	canopy.name = "Canopy"
	if thatched:
		var skirt := P.mi(root, P.cyl(radius * 1.06, drop * 0.42, 12, radius * 0.84), mat, Vector3(0, pole_h - 0.06, 0))
		skirt.name = "ThatchSkirt"
	else:
		P.mi(root, P.cyl(radius * 0.985, 0.14, 12, radius * 0.94), mat, Vector3(0, pole_h - 0.12, 0), Vector3.ZERO, Vector3.ONE, false)
	P.mi(root, P.cyl(0.075, 0.14, 10), wood, Vector3(0, pole_h + drop + 0.03, 0))
	return root

## Ligstoel: teak frame, roomwitte kussens, opgeklapt rugdeel.
func _lounger(pos: Vector3, yaw_deg: float, idx: int) -> Node3D:
	var root := Node3D.new()
	root.name = "SunLounger_%d" % idx
	root.position = pos
	root.rotation_degrees.y = yaw_deg
	ship.add_child(root)
	var frame := EM.teak(2.0)
	var cush := EM.plain(Color(0.96, 0.93, 0.84), 0.85, 0.0, "terrace_lounger_cushion")
	for sx in [-0.34, 0.34]:
		P.mi(root, P.box(Vector3(0.07, 0.09, 2.0)), frame, Vector3(sx, 0.30, 0))
		for sz in [-0.86, 0.86]:
			P.mi(root, P.box(Vector3(0.07, 0.28, 0.07)), frame, Vector3(sx, 0.14, sz))
		P.mi(root, P.box(Vector3(0.06, 0.06, 0.72)), frame, Vector3(sx, 0.62, -0.86))
	P.mi(root, P.box(Vector3(0.74, 0.06, 1.30)), frame, Vector3(0, 0.36, 0.28))
	P.mi(root, P.box(Vector3(0.70, 0.14, 1.24)), cush, Vector3(0, 0.46, 0.28))
	var back := P.mi(root, P.box(Vector3(0.70, 0.13, 0.72)), cush, Vector3(0, 0.66, -0.86))
	back.rotation_degrees.x = 52.0
	return root

func _build_poolside_parasols() -> void:
	var green := EM.parasol_fabric(Color(0.22, 0.42, 0.24), "terrace_parasol_green")
	var cream := EM.parasol_fabric(Color(0.92, 0.88, 0.78), "terrace_parasol_cream")
	var thatch := EM.thatch()
	# twee ligstoelen met groene doekparasol op de zonnige zuid-oostkant
	_lounger(_polar(5.6, 46.0), 46.0 - 90.0, 1)
	_lounger(_polar(5.6, 66.0), 66.0 - 90.0, 2)
	_parasol(_polar(5.3, 56.0), 2.45, 1.45, green, false, "Parasol_Green")
	# roomwitte parasol aan de zuid-westkant en een rieten tiki-parasol naast het zwembad (360 gr decor)
	_parasol(_polar(5.15, 304.0), 2.35, 1.35, cream, false, "Parasol_Cream")
	_parasol(_polar(5.15, 262.0), 2.5, 1.45, thatch, true, "Parasol_Thatch")

## Bloembakken (geraniums/oleander) langs de balustrade en drie lage bloempotten dichter bij de tafel.
## Alle bloemen gaan in MultiMeshes per kleur, zodat de hele bloemenzee op een paar draw calls blijft.
func _build_flower_boxes() -> void:
	var box_mat := EM.terracotta(Color(0.74, 0.36, 0.22), "terrace_flowerbox", 0.82)
	var leaf := EM.shrub_green()
	var red := EM.plain(Color(0.95, 0.10, 0.08), 0.62, 0.0, "terrace_geranium_red")
	var pink := EM.plain(Color(0.98, 0.36, 0.58), 0.62, 0.0, "terrace_oleander_pink")
	var white := EM.plain(Color(1.0, 0.97, 0.92), 0.62, 0.0, "terrace_flower_white")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261219
	var fl_r: Array = []
	var fl_p: Array = []
	var fl_w: Array = []
	var leaf_xf: Array = []
	var leaf_mesh := SphereMesh.new()
	leaf_mesh.radius = 1.0
	leaf_mesh.height = 2.0
	leaf_mesh.radial_segments = 10
	leaf_mesh.rings = 5
	var bloom := SphereMesh.new()
	bloom.radius = 0.085
	bloom.height = 0.17
	bloom.radial_segments = 8
	bloom.rings = 4
	var box_degs := [20.0, 88.0, 172.0, 286.0, 322.0]
	for i in box_degs.size():
		var deg: float = box_degs[i]
		var a := deg_to_rad(deg)
		var p := _polar(6.02, deg, 0.17)
		var b := P.mi(ship, P.box(Vector3(1.05, 0.34, 0.30)), box_mat, p)
		b.name = "FlowerBox_%d" % (i + 1)
		b.rotation.y = a
		var tangent := Vector3(cos(a), 0, -sin(a))
		var outward := Vector3(sin(a), 0, cos(a))
		for k in 7:
			var t := lerpf(-0.42, 0.42, float(k) / 6.0)
			var lp := p + tangent * t + Vector3(0, 0.18 + rng.randf_range(-0.02, 0.06), 0) - outward * rng.randf_range(0.0, 0.04)
			leaf_xf.append(Transform3D(Basis.IDENTITY.scaled(Vector3(rng.randf_range(0.15, 0.22), rng.randf_range(0.12, 0.17), rng.randf_range(0.15, 0.22))), lp))
			for j in 3:
				var fp := p + tangent * (t + rng.randf_range(-0.06, 0.06)) + Vector3(0, 0.44 + rng.randf_range(0.0, 0.14), 0) - outward * rng.randf_range(0.0, 0.16)
				var xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.8, 1.3)), fp)
				var pick := rng.randf()
				if pick < 0.62:
					fl_r.append(xf)
				elif pick < 0.86:
					fl_p.append(xf)
				else:
					fl_w.append(xf)
		# oleander: twee hogere takken met roze/witte trossen
		for k in 2:
			var sp := p + tangent * (-0.25 + k * 0.5) + Vector3(0, 0.30, 0) - outward * 0.02
			P.mi(ship, P.cyl(0.025, 0.62, 6), EM.palm_trunk(), sp + Vector3(0, 0.28, 0))
			for j in 4:
				var fp2 := sp + Vector3(rng.randf_range(-0.07, 0.07), 0.56 + rng.randf_range(0.0, 0.16), rng.randf_range(-0.07, 0.07))
				var xf2 := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(1.0, 1.4)), fp2)
				if (j % 3) != 2:
					fl_p.append(xf2)
				else:
					fl_w.append(xf2)
	var lm := _multi(ship, leaf_mesh, leaf, leaf_xf, false)
	lm.name = "FlowerBoxLeaves"
	_multi(ship, bloom, red, fl_r, false).name = "GeraniumRed"
	_multi(ship, bloom, pink, fl_p, false).name = "OleanderPink"
	_multi(ship, bloom, white, fl_w, false).name = "FlowerWhite"
	# drie lage terracotta bloempotten dichter bij de tafel (ook zichtbaar in het overzicht tussen de stoelen)
	var pot_degs := [166.0, 276.0, 318.0]
	for i in pot_degs.size():
		var pp := _polar(3.72, pot_degs[i])
		P.mi(ship, _pot_mesh(), EM.terracotta(), pp, Vector3.ZERO, Vector3.ONE * 0.72)
		var fol := _mi(ship, leaf_mesh, leaf, pp + Vector3(0, 0.40, 0), Vector3.ZERO, Vector3(0.30, 0.24, 0.30))
		fol.name = "FlowerPotLeaves_%d" % (i + 1)
		var pts: Array = []
		for k in 7:
			var ang := TAU * k / 7.0
			pts.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.8, 1.2)), pp + Vector3(cos(ang) * 0.27, 0.50 + rng.randf_range(-0.02, 0.08), sin(ang) * 0.27)))
		_multi(ship, bloom, red if i != 2 else pink, pts, false).name = "FlowerPot_%d" % (i + 1)

## Verre heuvels/landtongen rondom (360 gr) en extra zeilboten: ook achter de camera en aan de zijkanten
## is er een horizon met land in plaats van een lege zee. Eén materiaal, geen schaduwen.
func _build_far_scenery() -> void:
	var land := EM.plain(Color(0.28, 0.36, 0.31), 1.0, 0.0, "terrace_far_land")
	var hill := SphereMesh.new()
	hill.radius = 1.0
	hill.height = 2.0
	hill.radial_segments = 20
	hill.rings = 8
	for spot in [[520.0, -420.0, 300.0, 42.0, 130.0], [820.0, 60.0, 360.0, 38.0, 150.0], [640.0, 520.0, 320.0, 40.0, 140.0],
			[120.0, 820.0, 360.0, 34.0, 150.0], [-480.0, 640.0, 300.0, 36.0, 140.0], [-760.0, 160.0, 340.0, 44.0, 150.0],
			[-560.0, -380.0, 280.0, 36.0, 120.0]]:
		var h := _mi(world, hill, land, Vector3(spot[0], SEA_Y - 8.0, spot[1]), Vector3.ZERO, Vector3(spot[2], spot[3], spot[4]))
		h.name = "DistantIsland"
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ------------------------------------------------------------------ tafellicht

## Geen hanglamp op het open terras: alleen een zachte spotlight boven het vilt (dagstand, laag) en een koele
## hemelvulling aan de spelerskant; de sfeer komt van zon en lucht. Houdt de breedte/hoogte van de andere stages.
func _build_table_light() -> void:
	table_spot = SpotLight3D.new()
	table_spot.name = "TableSpot"
	table_spot.position = Vector3(0, 2.65, -0.02)
	table_spot.rotation_degrees = Vector3(-90, 0, 0)
	table_spot.light_color = Color(1.0, 0.94, 0.86)
	table_spot.light_energy = 0.9
	table_spot.light_size = 0.18
	table_spot.light_specular = 0.2
	table_spot.spot_range = 4.2
	table_spot.spot_angle = 52.0
	table_spot.spot_angle_attenuation = 1.05
	table_spot.spot_attenuation = 0.45
	table_spot.shadow_enabled = true
	table_spot.shadow_bias = 0.03
	table_spot.shadow_normal_bias = 0.6
	table_spot.light_volumetric_fog_energy = 0.15
	ship.add_child(table_spot)
	table_fill = OmniLight3D.new()
	table_fill.name = "TerraceFill"
	table_fill.position = Vector3(0, 1.75, 2.5)
	table_fill.light_color = Color(0.86, 0.92, 1.0)
	table_fill.light_energy = 0.9
	table_fill.light_specular = 0.15
	table_fill.omni_range = 9.0
	table_fill.shadow_enabled = false
	ship.add_child(table_fill)
	seat_light = SpotLight3D.new()
	seat_light.name = "ActiveSeatLight"
	seat_light.light_color = Color(1.0, 0.95, 0.88)
	seat_light.light_energy = 0.0
	seat_light.light_specular = 0.2
	seat_light.spot_range = 3.0
	seat_light.spot_angle = 21.0
	seat_light.spot_angle_attenuation = 1.8
	seat_light.shadow_enabled = false
	seat_light.light_volumetric_fog_energy = 0.0
	seat_light.visible = false
	ship.add_child(seat_light)
	seat_energy = 0.55

# ------------------------------------------------------------------ tafel- en stoelmaterialen (API voor table_view)

## Tafelstijl voor table_view._build_table: donker hout, zilveren trim en teal vilt (#2F8080, PKR-achtig).
func table_style() -> Dictionary:
	return {
		"wood": EM.terrace_table_wood(),
		"wood_v": EM.terrace_table_wood(),
		"rail": EM.terrace_table_rail(),
		"brass": EM.terrace_table_trim(),
		"felt_color": EM.terrace_felt_color(),
	}

## Stoelmaterialen voor table_view._build_seats/_build_chair: groen kussen (leer met stiksel) + houten frame.
## table_view kan dit lezen als `yacht.chair_style()` wanneer de stage het heeft; andere stages hebben het niet.
func chair_style() -> Dictionary:
	return {"cushion": EM.terrace_chair_cushion(), "frame": EM.terrace_chair_frame()}

## Past de PKR-terraslook toe op een al gebouwde tafel/stoel-boom (table_view): teal vilt en groene kussens
## op houten frames. Alleen materialen van bestaande meshes worden aangepast; geometrie en namen blijven.
## Geeft het aantal aangepaste materialen terug (voor tests/diagnose). Roep dit na _build_table/_build_seats.
func apply_table_look(table_root: Node) -> int:
	if table_root == null:
		return 0
	var changed := 0
	var cushion_col := Color(0.04, 0.28, 0.17)
	var seen := {}
	for c in table_root.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var mat := mi.material_override
		if mat == null or seen.has(mat.get_instance_id()):
			continue
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			if sm.shader == null:
				continue
			var path := sm.shader.resource_path
			if path.ends_with("felt.gdshader"):
				sm.set_shader_parameter("felt_color", EM.terrace_felt_color())
				seen[mat.get_instance_id()] = true
				changed += 1
			elif path.ends_with("leather.gdshader"):
				var lc: Variant = sm.get_shader_parameter("leather_color")
				if lc is Color and (lc as Color).r > 0.10 and (lc as Color).g < 0.10:
					sm.set_shader_parameter("leather_color", cushion_col)
					sm.set_shader_parameter("stitches", true)
					seen[mat.get_instance_id()] = true
					changed += 1
		elif mat is StandardMaterial3D:
			var stm := mat as StandardMaterial3D
			# donkere metalen stoelpoot van table_view (bijna zwart, metallisch) wordt het houten frame
			if stm.metallic >= 0.5 and stm.albedo_color.v < 0.12:
				mi.material_override = EM.terrace_chair_frame()
				seen[mat.get_instance_id()] = true
				changed += 1
	return changed

# ------------------------------------------------------------------ tijd en leven

func set_time(t: float) -> void:
	tod = clampf(t, 0.0, 1.0)
	apply_tod(tod)

## Altijd daglicht: t schuift de zonshoogte van ochtend naar middag (nooit een avond- of gouden sfeer).
func apply_tod(t: float) -> void:
	var k := clampf(t, 0.0, 1.0)
	var e := lerpf(DAY_E0, DAY_E1, k)
	elev_deg = e
	var sv := _sun_vector(e)
	sun.transform.basis = Basis.looking_at(-sv, Vector3.UP)
	sun.light_energy = lerpf(2.05, 2.25, k)
	sun.light_color = Color(1.0, 0.94, 0.84).lerp(Color(1.0, 0.97, 0.9), k)
	moon.light_energy = lerpf(0.38, 0.44, k)
	env.tonemap_exposure = lerpf(EXPOSURE, EXPOSURE + 0.04, k)
	env.ambient_light_energy = lerpf(0.9, 0.98, k)
	env.fog_light_color = Color(0.74, 0.86, 0.97).lerp(Color(0.8, 0.9, 0.98), k)
	env.volumetric_fog_albedo = Color(0.92, 0.95, 1.0)
	sea_mat.set_shader_parameter("sun_dir_w", sv)
	sea_mat.set_shader_parameter("scatter_energy", 1.0)
	table_spot.light_energy = lerpf(0.75, 0.95, k)
	table_fill.light_energy = 0.9
	# lucht iets dieper blauw in de middag
	if sky != null and sky.sky_material is ProceduralSkyMaterial:
		var psm := sky.sky_material as ProceduralSkyMaterial
		psm.sky_top_color = Color(0.08, 0.32, 0.76).lerp(Color(0.06, 0.27, 0.70), k)
		psm.sky_horizon_color = Color(0.40, 0.67, 0.93).lerp(Color(0.36, 0.63, 0.90), k)

func _stage_tick(delta: float) -> void:
	# bladeren wiegen zacht in de zeebries
	for p in _palms:
		var crown: Node3D = p[0]
		var base: Vector3 = p[1]
		var ph: float = p[2]
		crown.rotation = base + Vector3(0.018 * sin(_clock * 0.9 + ph), 0.0, 0.022 * sin(_clock * 0.7 + ph * 1.3))
	# zeilboten deinen langzaam
	for b in _boats:
		var n: Node3D = b[0]
		var basep: Vector3 = b[1]
		var v: Vector3 = b[2]
		var ph2: float = b[3]
		n.position = basep + v * _clock
		n.position.y = SEA_Y + 0.12 * sin(_clock * 0.7 + ph2)
		n.rotation.z = 0.025 * sin(_clock * 0.55 + ph2)
	# wolken drijven heel langzaam
	if _cloud_root != null:
		_cloud_root.position.x = 5.0 * sin(_clock * 0.014)
