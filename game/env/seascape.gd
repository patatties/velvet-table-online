extends Node3D
## Wereld rond het jacht: eilanden aan de horizon met lichtjes die bij schemer aangaan (en een vuurtoren),
## een zeilboot en een ander jacht op afstand, boeien, en meeuwen die rondzweven. Staat in de wereld (schommelt niet).

const P = preload("res://game/env/env_props.gd")
const EM = preload("res://game/env/env_mats.gd")

var yacht
var sea_y := -1.95
var town_mat: StandardMaterial3D
var nav_mats: Array = []          # [materiaal, energie]
var lighthouse_mat: StandardMaterial3D
var boats: Array = []             # [Node3D, start, snelheid(vector), fase]
var birds: Array = []             # [Node3D, middelpunt, straal, hoogte, snelheid, fase, vleugelL, vleugelR]
var buoys: Array = []             # [Node3D, basispositie, fase]
var _dusk := 0.0
var _elev := 10.0

func build(p_yacht) -> void:
	yacht = p_yacht
	sea_y = yacht.SEA_Y
	town_mat = EM.emissive(Color(1.0, 0.72, 0.4), 0.0, "town_lights")
	town_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	town_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	town_mat.disable_fog = false
	lighthouse_mat = EM.emissive(Color(1.0, 0.95, 0.85), 0.0, "lighthouse")
	lighthouse_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lighthouse_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_build_islands()
	_build_boats()
	_build_buoys()
	_build_birds()

# ------------------------------------------------------------------ eilanden

func _island_mesh(seed_v: int, radius: Vector2, height: float) -> ArrayMesh:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.frequency = 2.2
	n.fractal_octaves = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 22
	var segs := 64
	for r in rings + 1:
		var fr := float(r) / rings
		for s in segs + 1:
			var a := TAU * s / segs
			var dir := Vector2(cos(a), sin(a))
			var edge := 1.0 + 0.35 * n.get_noise_2d(dir.x * 0.6, dir.y * 0.6)
			var p := dir * radius * fr * edge
			var u := Vector2(p.x / radius.x, p.y / radius.y)
			var hmask := smoothstep(0.0, 1.0, clampf((1.0 - fr) * 1.6, 0.0, 1.0))
			var h := height * hmask * (0.65 + 0.55 * n.get_noise_2d(u.x, u.y)) - 6.0 * fr * fr
			st.set_uv(u)
			st.add_vertex(Vector3(p.x, h, p.y))
	for r in rings:
		for s in segs:
			var i := r * (segs + 1) + s
			var j := i + segs + 1
			for idx in [i, i + 1, j, i + 1, j + 1, j]:
				st.add_index(idx)
	st.generate_normals()
	return st.commit()

func _build_islands() -> void:
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color(0.07, 0.075, 0.06)
	rock.roughness = 1.0
	var spots := [
		# [hoek (graden, 0 = -z/achtersteven, + = stuurboord), afstand, straal x/z, hoogte, zaad, lichtjes]
		[-38.0, 1500.0, Vector2(380, 160), 120.0, 3, 26],
		[-62.0, 2100.0, Vector2(700, 240), 190.0, 7, 40],
		[52.0, 1800.0, Vector2(420, 180), 95.0, 11, 18],
		[78.0, 2600.0, Vector2(900, 300), 240.0, 5, 0],
		[8.0, 3200.0, Vector2(500, 200), 70.0, 13, 10],
	]
	var lights_xf: Array = []
	for s in spots:
		var a := deg_to_rad(s[0])
		var pos := Vector3(sin(a) * s[1], sea_y - 1.0, -cos(a) * s[1])
		var m := P.mi(self, _island_mesh(s[4], s[2], s[3]), rock, pos, Vector3(0, -s[0] + 90.0, 0), Vector3.ONE, false)
		m.name = "Island"
		# lichtjes langs de kust (dorpje)
		var rng := RandomNumberGenerator.new()
		rng.seed = s[4] * 31
		for k in s[5]:
			var aa := rng.randf_range(-0.9, 0.9) + (PI if rng.randf() < 0.5 else 0.0)
			var rr := rng.randf_range(0.45, 0.8)
			var local := Vector3(cos(aa) * (s[2] as Vector2).x * rr, rng.randf_range(2.0, 14.0), sin(aa) * (s[2] as Vector2).y * rr * 0.6)
			var b := Basis(Vector3.UP, deg_to_rad(-s[0] + 90.0))
			lights_xf.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.7, 1.4)), pos + b * local + Vector3(0, 1.0, 0)))
	var q := QuadMesh.new()
	q.size = Vector2(3.5, 3.5)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = lights_xf.size()
	for i in lights_xf.size():
		mm.set_instance_transform(i, lights_xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = town_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	# vuurtoren op de punt van het tweede eiland
	var a2 := deg_to_rad(-62.0)
	var lp := Vector3(sin(a2) * 2100.0, sea_y, -cos(a2) * 2100.0) + Basis(Vector3.UP, deg_to_rad(62.0 + 90.0)) * Vector3(-560, 0, 0)
	P.mi(self, P.cyl(6.0, 40.0, 12, 4.5), EM.plain(Color(0.85, 0.83, 0.8), 0.8, 0.0, "lighthouse_body"), lp + Vector3(0, 20, 0), Vector3.ZERO, Vector3.ONE, false)
	var lq := QuadMesh.new()
	lq.size = Vector2(14, 14)
	P.mi(self, lq, lighthouse_mat, lp + Vector3(0, 42, 0), Vector3.ZERO, Vector3.ONE, false).name = "LighthouseLamp"

# ------------------------------------------------------------------ boten

func _build_boats() -> void:
	var white := EM.plain(Color(0.88, 0.88, 0.86), 0.4, 0.0, "boat_white")
	var sail := EM.plain(Color(0.92, 0.9, 0.85), 0.9, 0.0, "sail")
	sail.cull_mode = BaseMaterial3D.CULL_DISABLED
	sail.backlight_enabled = true
	sail.backlight = Color(0.5, 0.45, 0.4)
	var dark := EM.plain(Color(0.05, 0.06, 0.07), 0.2, 0.0, "boat_dark")
	# zeilboot (ca. 14 m), langzaam van links naar rechts
	var sb := Node3D.new()
	sb.name = "Sailboat"
	add_child(sb)
	P.mi(sb, P.box(Vector3(3.6, 1.4, 13.0)), white, Vector3(0, 0.3, 0))
	P.mi(sb, P.box(Vector3(2.6, 0.8, 4.0)), white, Vector3(0, 1.3, -0.5))
	P.mi(sb, P.cyl(0.12, 17.0, 8), dark, Vector3(0, 9.5, 0.8))
	var main_sail := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 2.0, 1.0), Vector3(0, 17.5, 0.9), Vector3(0, 2.0, -4.8), Vector3(0, 2.2, 1.3), Vector3(0, 16.0, 1.1), Vector3(0, 0.8, 6.2)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT])
	main_sail.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sm := P.mi(sb, main_sail, sail, Vector3.ZERO, Vector3(0, 0, -6), Vector3.ONE, false)
	sm.name = "Sails"
	sb.position = Vector3(-420, sea_y, -820)
	sb.rotation_degrees.y = 70.0
	boats.append([sb, sb.position, Vector3(0.9, 0, -0.35), 0.0])
	_nav_lights(sb, 7.0, 18.0)
	# motorjacht verder weg, met verlichte ramen
	var my := Node3D.new()
	my.name = "DistantYacht"
	add_child(my)
	P.mi(my, P.box(Vector3(8.0, 3.0, 38.0)), white, Vector3(0, 0.8, 0))
	P.mi(my, P.box(Vector3(6.8, 2.6, 20.0)), white, Vector3(0, 3.6, -2.0))
	P.mi(my, P.box(Vector3(5.6, 2.2, 11.0)), white, Vector3(0, 6.0, -3.0))
	var win := EM.emissive(Color(1.0, 0.75, 0.45), 0.0, "yacht_windows")
	nav_mats.append([win, 5.0])
	for sx in [-1.0, 1.0]:
		P.mi(my, P.box(Vector3(0.05, 0.9, 16.0)), win, Vector3(sx * 3.42, 3.6, -2.0), Vector3.ZERO, Vector3.ONE, false)
		P.mi(my, P.box(Vector3(0.05, 0.7, 9.0)), win, Vector3(sx * 2.82, 6.0, -3.0), Vector3.ZERO, Vector3.ONE, false)
	my.position = Vector3(980, sea_y, -1650)
	my.rotation_degrees.y = -35.0
	boats.append([my, my.position, Vector3(-0.6, 0, 0.25), 1.7])
	_nav_lights(my, 20.0, 9.0)

func _nav_lights(boat: Node3D, half_len: float, mast_h: float) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1.4, 1.4)
	for spec in [[Color(1, 0.1, 0.08), Vector3(-2.0, 2.0, -half_len * 0.6)], [Color(0.1, 1, 0.3), Vector3(2.0, 2.0, -half_len * 0.6)], [Color(1, 0.97, 0.9), Vector3(0, mast_h, 0)]]:
		var m := EM.emissive(spec[0], 0.0, "nav_%s" % spec[0])
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		if not nav_mats.any(func(e): return e[0] == m):
			nav_mats.append([m, 14.0])
		P.mi(boat, q, m, spec[1], Vector3.ZERO, Vector3.ONE, false)

# ------------------------------------------------------------------ boeien

func _build_buoys() -> void:
	var b1 := P.model("lateral_sea_marker", [], false, 900.0)
	P.place(self, b1, Vector3(48.0, sea_y - 1.0, -150.0), 20.0, 0.8)
	buoys.append([b1, b1.position, 0.0])
	var b2 := P.model("ocean_buoy", [], false, 900.0)
	P.place(self, b2, Vector3(-75.0, sea_y - 0.6, -230.0), 0.0, 1.2)
	buoys.append([b2, b2.position, 2.1])

# ------------------------------------------------------------------ meeuwen

func _build_birds() -> void:
	var body_m := EM.plain(Color(0.9, 0.9, 0.88), 0.8, 0.0, "gull")
	var tip_m := EM.plain(Color(0.15, 0.15, 0.16), 0.8, 0.0, "gull_tip")
	var wing := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0.12), Vector3(0, 0, -0.1), Vector3(0.55, 0.02, -0.02), Vector3(0, 0, -0.1), Vector3(0, 0, 0.12), Vector3(0.55, 0.02, -0.02)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN])
	wing.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var body := CapsuleMesh.new()
	body.radius = 0.06
	body.height = 0.42
	body.radial_segments = 8
	body.rings = 2
	for i in 7:
		var root := Node3D.new()
		root.name = "Gull"
		add_child(root)
		P.mi(root, body, body_m, Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE, false)
		var wl := Node3D.new()
		root.add_child(wl)
		P.mi(wl, wing, body_m, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
		P.mi(wl, P.box(Vector3(0.12, 0.005, 0.06)), tip_m, Vector3(0.5, 0.02, -0.03), Vector3.ZERO, Vector3.ONE, false)
		var wr := Node3D.new()
		wr.scale = Vector3(-1, 1, 1)
		root.add_child(wr)
		P.mi(wr, wing, body_m, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
		P.mi(wr, P.box(Vector3(0.12, 0.005, 0.06)), tip_m, Vector3(0.5, 0.02, -0.03), Vector3.ZERO, Vector3.ONE, false)
		var center := Vector3(randf_range(-60, 60), 0, randf_range(-140, -30))
		birds.append([root, center, randf_range(18.0, 45.0), randf_range(9.0, 26.0), randf_range(0.08, 0.16) * (1.0 if i % 2 == 0 else -1.0), randf() * TAU, wl, wr])

# ------------------------------------------------------------------ tijd

## k: 0 dag .. 1 donker; e = zonshoogte (graden).
func set_dusk(k: float, e: float) -> void:
	_dusk = k
	_elev = e
	town_mat.emission_energy_multiplier = 9.0 * smoothstep(0.25, 0.8, k)
	town_mat.albedo_color.a = 1.0
	for m in nav_mats:
		(m[0] as StandardMaterial3D).emission_energy_multiplier = m[1] * smoothstep(0.2, 0.7, k)
	for b in birds:
		(b[0] as Node3D).visible = e > -7.0

func tick(clock: float, _delta: float) -> void:
	for b in boats:
		var n: Node3D = b[0]
		n.position = (b[1] as Vector3) + (b[2] as Vector3) * clock
		n.position.y = sea_y + 0.25 * sin(clock * 0.6 + b[3])
		n.rotation.z = 0.02 * sin(clock * 0.5 + b[3])
	for b in buoys:
		var n2: Node3D = b[0]
		n2.position.y = (b[1] as Vector3).y + 0.18 * sin(clock * 0.9 + b[2])
		n2.rotation.x = 0.06 * sin(clock * 0.7 + b[2])
		n2.rotation.z = 0.05 * sin(clock * 1.1 + b[2] * 1.3)
	for b in birds:
		var root: Node3D = b[0]
		if not root.visible:
			continue
		var a: float = b[5] + clock * (b[4] as float)
		var c: Vector3 = b[1]
		var r: float = b[2]
		var p := Vector3(c.x + cos(a) * r, b[3] + 2.0 * sin(clock * 0.3 + b[5]), c.z + sin(a) * r)
		var fwd := Vector3(-sin(a), 0, cos(a)) * signf(b[4])
		root.position = p
		root.basis = Basis.looking_at(fwd, Vector3.UP).rotated(fwd, 0.25 * signf(b[4]))
		root.basis = Basis.looking_at(-fwd, Vector3.UP)
		# vleugelslag met zweefpauzes
		var flap := sin(clock * 7.0 + b[5] * 3.0) * (0.55 if fmod(clock + b[5] * 2.0, 6.0) < 2.5 else 0.08)
		(b[6] as Node3D).rotation.z = flap + 0.1
		(b[7] as Node3D).rotation.z = -flap - 0.1
	# vuurtoren: knipperen (2 flitsen per 10 s)
	var ph := fmod(clock, 10.0)
	var flash := 1.0 if (ph < 0.35 or (ph > 1.2 and ph < 1.55)) else 0.0
	lighthouse_mat.emission_energy_multiplier = 30.0 * flash * smoothstep(0.2, 0.7, _dusk)
