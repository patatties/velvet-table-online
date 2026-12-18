extends Node3D
## Gemeenschappelijke basis voor binnenstages (penthouse, Monte Carlo-salon). Heeft dezelfde publieke interface
## als het jacht (yacht.gd): build(), ship, world, env, sun, lanterns, elev_deg, sway_on, tod_rate, set_time(t),
## set_active_seat(node), _seat_k, plus alles wat graphics.gd en ambience.gd gebruiken.
## De tafel, stoelen, kaarten en camera's komen van table_view en staan onder `ship`.

const MeshUtil = preload("res://game/mesh_util.gd")
const Mats = preload("res://game/materials.gd")
const EM = preload("res://game/env/env_mats.gd")
const P = preload("res://game/env/env_props.gd")
const StageDressing = preload("res://game/env/stage_dressing.gd")
const StageKit = preload("res://game/env/stage_kit.gd")
const Settings = preload("res://game/settings.gd")
const Graphics = preload("res://game/graphics.gd")

const ROOF_Y := 3.5
const LAMP_Y := 2.06

var ship: Node3D
var world: Node3D
var env: Environment
var world_env: WorldEnvironment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var sky: Sky
var sky_mat: ShaderMaterial
var sea_mat: ShaderMaterial = null      # binnenstages hebben geen zee; graphics.gd controleert dit
var lanterns: Array = []               # sfeerlampen die ambience.gd zacht hoort knetteren (als ze dat wil)
var table_spot: SpotLight3D
var table_fill: OmniLight3D
var lamp_glow: StandardMaterial3D
var seat_light: SpotLight3D
var dressing
var _seat_target: Node3D
var _seat_k := 0.0
var seat_energy := 0.95

var tod := 0.0
var tod_rate := 0.0
var sway_on := false
var can_sway := false
var has_guests := true
var ambience_kind := "penthouse"
var ambience_day := 0.15
var elev_deg := -8.0

var _clock := 0.0
var _acc := 0.0
var _flick: Array = []                 # [light, basisenergie, fase, sterkte]
var _dust: Array = []                  # stofdeeltjes: alleen bij Hoog/Ultra (review VT-092)

# ------------------------------------------------------------------ opbouw

func _init_world() -> void:
	ship = Node3D.new()
	ship.name = "Ship"
	add_child(ship)
	world = Node3D.new()
	world.name = "World"
	add_child(world)

func _build_dressing(style: String) -> void:
	dressing = StageDressing.new()
	dressing.name = "Dressing"
	dressing.style = style
	ship.add_child(dressing)

func _mi(parent: Node, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot_deg := Vector3.ZERO, scl := Vector3.ONE, shadows := true) -> MeshInstance3D:
	return P.mi(parent, mesh, mat, pos, rot_deg, scl, shadows)

func _box(size: Vector3) -> BoxMesh:
	return P.box(size)

func _cyl(r: float, h: float, seg := 24, r_top := -1.0) -> CylinderMesh:
	return P.cyl(r, h, seg, r_top)

func _multi(parent: Node, mesh: Mesh, mat: Material, xforms: Array, shadows := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi

## Tafellamp: boven de tafel, buiten beeld van de stoel- en overzichtscamera (zelfde hoogte als op het jacht).
func _build_table_light() -> void:
	var lamp := Node3D.new()
	lamp.name = "TableLamp"
	lamp.position = Vector3(0, LAMP_Y, -0.02)
	ship.add_child(lamp)
	var body_mat := EM.metal(Color(0.08, 0.07, 0.06), 0.3, "stage_lamp_body")
	var trim_mat := EM.metal(Color(0.78, 0.62, 0.38), 0.28, "stage_lamp_trim")
	lamp_glow = StandardMaterial3D.new()
	lamp_glow.albedo_color = Color(0.95, 0.92, 0.86)
	lamp_glow.emission_enabled = true
	lamp_glow.emission = Color(1.0, 0.78, 0.55)
	lamp_glow.emission_energy_multiplier = 2.4
	lamp_glow.roughness = 0.5
	var L := 1.25
	var body := _mi(lamp, MeshUtil.rounded_box(Vector3(L, 0.085, 0.17), 0.03, 4), body_mat, Vector3(0, 0.062, 0))
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var diff := _mi(lamp, _box(Vector3(L - 0.06, 0.006, 0.13)), lamp_glow, Vector3(0, 0.018, 0))
	diff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx in [-1.0, 1.0]:
		var cap := _mi(lamp, MeshUtil.rounded_box(Vector3(0.018, 0.095, 0.18), 0.008, 2), trim_mat, Vector3(sx * (L * 0.5 + 0.002), 0.062, 0))
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var h := ROOF_Y - LAMP_Y - 0.1
		var cab := _mi(lamp, _cyl(0.0025, h, 6), trim_mat, Vector3(sx * L * 0.36, 0.1 + h * 0.5, 0))
		cab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mi(lamp, _cyl(0.045, 0.02, 20), trim_mat, Vector3(sx * L * 0.36, ROOF_Y - LAMP_Y - 0.01, 0))
	table_spot = SpotLight3D.new()
	table_spot.name = "TableSpot"
	table_spot.position = Vector3(0, LAMP_Y + 0.005, -0.02)
	table_spot.rotation_degrees = Vector3(-90, 0, 0)
	# review C67/C68: bredere, minder rood-warme poel (ook de spelerskant en gezichten leesbaar)
	table_spot.light_color = Color(1.0, 0.86, 0.72)
	table_spot.light_energy = 5.2
	table_spot.light_size = 0.12
	table_spot.light_specular = 0.35
	table_spot.spot_range = 3.8
	table_spot.spot_angle = 50.0
	table_spot.spot_angle_attenuation = 1.1
	table_spot.spot_attenuation = 0.45
	table_spot.shadow_enabled = true
	table_spot.shadow_bias = 0.02
	table_spot.shadow_normal_bias = 0.6
	table_spot.light_volumetric_fog_energy = 0.25
	ship.add_child(table_spot)
	table_fill = OmniLight3D.new()
	table_fill.name = "SalonFill"
	# review C67: lager en dichter bij de spelerskant voor de donkere onderhelft van de tafel
	table_fill.position = Vector3(0, 1.75, 2.5)
	table_fill.light_color = Color(0.88, 0.92, 1.0)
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

func _add_flicker(light: OmniLight3D, energy: float, phase: float, strength := 0.15) -> void:
	_flick.append([light, energy, phase, strength])

# ------------------------------------------------------------------ actieve speler (spot)

func set_active_seat(seat_root: Node3D) -> void:
	_seat_target = seat_root if is_instance_valid(seat_root) else null
	if _seat_target != null:
		_place_seat_light()

func _place_seat_light() -> void:
	var p := ship.to_local(_seat_target.global_position)
	var out := Vector3(p.x, 0.0, p.z)
	out = out.normalized() if out.length() > 0.01 else Vector3(0, 0, 1)
	var chest := Vector3(p.x, 1.05, p.z) - out * 0.10
	var from := chest + out * 0.75 + Vector3(0, 1.25, 0)       # randlicht van achteren/boven (review VT-080)
	seat_light.transform = Transform3D(Basis.looking_at(chest - from, Vector3.UP), from)

func _update_seat_light(delta: float) -> void:
	if seat_light == null:
		return
	var want := 1.0 if _seat_target != null and is_instance_valid(_seat_target) else 0.0
	_seat_k = move_toward(_seat_k, want, delta * 2.5)
	if want > 0.0 and _seat_k < 1.0:
		_place_seat_light()
	seat_light.visible = _seat_k > 0.001
	seat_light.light_energy = seat_energy * smoothstep(0.0, 1.0, _seat_k)

# ------------------------------------------------------------------ tijd, leven en schommelen

func set_time(t: float) -> void:
	tod = clampf(t, 0.0, 1.0)
	apply_tod(tod)

func apply_tod(_t: float) -> void:
	pass

func _stage_tick(_delta: float) -> void:
	pass

func _process(delta: float) -> void:
	_clock += delta
	if tod_rate > 0.0 and tod < 1.0:
		tod = minf(1.0, tod + tod_rate * delta)
	_acc += delta
	if _acc >= 0.5:
		_acc = 0.0
		apply_tod(tod)
	# flakkerende lampen/kaarsen
	for f in _flick:
		var l: OmniLight3D = f[0]
		var ph: float = f[2]
		var s: float = f[3]
		var fl := 1.0 + s * (0.55 * sin(_clock * 8.7 + ph) + 0.3 * sin(_clock * 15.3 + ph * 2.1) + 0.15 * sin(_clock * 27.0 + ph))
		l.light_energy = f[1] * fl
	_stage_tick(delta)
	if _dust.is_empty():
		for c in world.get_children():
			if c is GPUParticles3D and c.name == "Dust":
				_dust.append(c)
	for d in _dust:
		(d as GPUParticles3D).visible = Graphics.current >= 2
	if sway_on:
		var t := _clock
		var roll := deg_to_rad(0.32) * (sin(t * 0.71) * 0.7 + sin(t * 1.13 + 1.3) * 0.3)
		var pitch := deg_to_rad(0.22) * (sin(t * 0.53 + 0.6) * 0.65 + sin(t * 0.97) * 0.35)
		ship.rotation = Vector3(pitch, 0.0, roll)
		ship.position.y = 0.012 * sin(t * 0.83 + 0.4)
	_update_seat_light(delta)

# ------------------------------------------------------------------ gedeelde hulpmiddelen

func _glass(parent: Node3D, kind: String, pos: Vector3, drink: Color, level: float, ice := false) -> void:
	var g := P.mi(parent, P.glass_mesh(kind), EM.clear_glass(), pos, Vector3.ZERO, Vector3.ONE, false)
	g.name = "Glass"
	if level > 0.0 and drink.a > 0.0:
		P.mi(parent, P.fill_mesh(kind, level), EM.liquid(drink), pos, Vector3.ZERO, Vector3.ONE, false)
		if ice:
			var cube := P.cached("ice", func(): return MeshUtil.rounded_box(Vector3(0.026, 0.026, 0.026), 0.005, 2))
			var ice_m := EM.clear_glass(Color(0.9, 0.95, 1.0, 0.35))
			for k in 2:
				P.mi(parent, cube, ice_m, pos + Vector3(-0.01 + k * 0.02, 0.016 + 0.07 * level - 0.008, 0.005 - k * 0.01), Vector3(20 * k, 30 + 25 * k, 10), Vector3.ONE, false)

func _decanter(parent: Node3D, pos: Vector3) -> void:
	P.mi(parent, P.bottle_mesh("decanter"), EM.clear_glass(Color(0.9, 0.93, 0.95, 0.22)), pos, Vector3.ZERO, Vector3.ONE * 0.8, false)
	var liq := MeshUtil.lathe(PackedVector2Array([Vector2(0, 0.012), Vector2(0.074, 0.012), Vector2(0.076, 0.1), Vector2(0.0, 0.1)]), 28)
	P.mi(parent, liq, EM.liquid(Color(0.5, 0.22, 0.04, 0.85), 0.35), pos, Vector3.ZERO, Vector3.ONE * 0.8, false)
	P.mi(parent, P.bottle_mesh("stopper"), EM.clear_glass(Color(0.9, 0.93, 0.95, 0.35)), pos, Vector3.ZERO, Vector3.ONE * 0.8, false)

func _ice_bucket(parent: Node3D, pos: Vector3, with_bottle := true) -> void:
	var prof := PackedVector2Array([Vector2(0, 0), Vector2(0.09, 0), Vector2(0.1, 0.01), Vector2(0.115, 0.22), Vector2(0.122, 0.225), Vector2(0.112, 0.225), Vector2(0.105, 0.03), Vector2(0.0, 0.03)])
	P.mi(parent, MeshUtil.lathe(prof, 36), EM.steel(), pos)
	P.mi(parent, P.cyl(0.108, 0.01, 24), EM.clear_glass(Color(0.85, 0.92, 1.0, 0.55)), pos + Vector3(0, 0.19, 0), Vector3.ZERO, Vector3.ONE, false)
	if with_bottle:
		var b := P.model("wine_bottles_01", ["_champagne"])
		P.place(parent, b, pos + Vector3(0.0, 0.05, 0.0), 30.0)
		b.rotation_degrees = Vector3(14, 30, 8)

func _candle(parent: Node3D, pos: Vector3, height := 0.16, energy := 0.35, rng := 2.2) -> OmniLight3D:
	var wax := EM.plain(Color(0.95, 0.92, 0.85), 0.5, 0.0, "wax")
	P.mi(parent, P.cyl(0.028, height, 18), wax, pos + Vector3(0, height * 0.5, 0))
	var flame := EM.emissive(Color(1.0, 0.68, 0.32), 3.2, "stage_flame")
	flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.042)
	P.mi(parent, q, flame, pos + Vector3(0, height + 0.018, 0), Vector3.ZERO, Vector3.ONE, false)
	var l := OmniLight3D.new()
	l.position = pos + Vector3(0, height + 0.05, 0)
	l.light_color = Color(1.0, 0.64, 0.32)
	l.omni_range = rng
	l.omni_attenuation = 1.5
	l.shadow_enabled = false
	l.light_specular = 0.4
	parent.add_child(l)
	_add_flicker(l, energy, randf() * 100.0, 0.18)
	return l

func _make_marble(base: Color, vein: Color, scale: float, rough := 0.18, coat := 0.5) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://game/shaders/marble.gdshader")
	m.set_shader_parameter("base_color", base)
	m.set_shader_parameter("vein_color", vein)
	m.set_shader_parameter("scale", scale)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("clearcoat_amount", coat)
	return m
