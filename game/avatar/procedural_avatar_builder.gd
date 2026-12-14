extends "avatar_builder.gd"
## ProceduralAvatarBuilder: bouwt een mannequin-achtig, realistisch gevormd personage uit code.
## Gladde lofts en bolvormen (MeshKit), hoofd met neus/oren/ogen/wenkbrauwen/lippen, kleding als eigen laag
## (smoking met satijnen revers, linnen pak, cocktailjurk, casual blazer), haar/baard, accessoires.
## Eigen skelet als Node3D-hierarchie met humanoid-botnamen (Hips, Spine, Neck, Head, Left/RightUpperArm, ...).
## Starre delen zijn samengevoegd tot een MeshInstance3D per bot met een oppervlak per materiaal (weinig draw calls).

const AvatarAppearance = preload("avatar_appearance.gd")
const MeshKit = preload("mesh_kit.gd")
const AM = preload("avatar_materials.gd")
const Rig = preload("avatar_rig.gd")

const UPPER_LEN := 0.29
const FORE_LEN := 0.26
const THIGH_LEN := 0.43
const SHIN_LEN := 0.42
const HEAD_OFF := Vector3(0, 0.088, -0.004)    # schedelmidden t.o.v. de Head-joint
const NECK_POS := Vector3(0, 0.60, -0.008)     # Neck-joint in Spine-ruimte
const SEG := 28

## Hoofdoppervlak: de vorm (richting -> punt) en een cache voor de voorste z bij (x, y).
class HeadSurf:
	var fn: Callable
	var cache := {}

	## Voorste z op de schedel bij (x, y): bisectie op de sterachtige vorm.
	func zs(x: float, y: float) -> float:
		var k := Vector2(snappedf(x, 0.0001), snappedf(y, 0.0001))
		if cache.has(k):
			return cache[k]
		var lo := -0.3
		var hi := 0.0
		for it in 26:
			var mid := (lo + hi) * 0.5
			var p := Vector3(x, y, mid)
			var q: Vector3 = fn.call(p.normalized())
			if p.length() < q.length():
				hi = mid
			else:
				lo = mid
		cache[k] = hi
		return hi

	func surf(x: float, y: float, out := 0.0) -> Vector3:
		return Vector3(x, y, zs(x, y) - out)

var _app
var _d := {}
var _mats := {}
var _hs: HeadSurf

# ------------------------------------------------------------------ hulpfuncties

static func _cr(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)

## keys: Array van [y, a, b, c, ...]; geeft de geinterpoleerde waarden (zonder y) op hoogte y.
static func _interp(keys: Array, y: float) -> Array:
	var n := keys.size()
	var i := 0
	while i < n - 2 and y > keys[i + 1][0]:
		i += 1
	var k1: Array = keys[i]
	var k2: Array = keys[i + 1]
	var k0: Array = keys[maxi(i - 1, 0)]
	var k3: Array = keys[mini(i + 2, n - 1)]
	var t := clampf((y - k1[0]) / maxf(k2[0] - k1[0], 1e-6), 0.0, 1.0)
	var out: Array = []
	for c in range(1, k1.size()):
		out.append(_cr(k0[c], k1[c], k2[c], k3[c], t))
	return out

func _frame_mul() -> float:
	return 1.0

# ------------------------------------------------------------------ afmetingen

func _dims() -> Dictionary:
	var a = _app
	var fem: bool = a.is_feminine()
	var bi: int = a.BUILDS.find(a.build)
	var d := {}
	d["fem"] = fem
	d["bi"] = bi
	d["hip"] = (0.166 if not fem else 0.162) * [0.95, 1.0, 1.1][bi]
	d["waist"] = (0.140 if not fem else 0.122) * [0.94, 1.0, 1.2][bi]
	d["waist_z"] = (0.098 if not fem else 0.088) * [0.95, 1.0, 1.24][bi]
	d["chest"] = (0.168 if not fem else 0.144) * [0.94, 1.03, 1.08][bi]
	d["chest_z"] = (0.108 if not fem else 0.098) * [0.95, 1.0, 1.1][bi]
	d["bust"] = 0.013 if fem else 0.0
	d["shoulder"] = (0.176 if not fem else 0.15) * [0.95, 1.0, 1.04][bi]
	d["arm_r"] = (0.040 if not fem else 0.033) * [0.92, 1.0, 1.14][bi]
	d["neck_r"] = (0.049 if not fem else 0.041) * [0.94, 1.0, 1.1][bi]
	d["thigh_r"] = (0.080 if not fem else 0.083) * [0.9, 1.0, 1.15][bi]
	d["hips_seated"] = 0.565          # zitting aan tafel op 0,48 m (zie table_dims.gd)
	d["hips_standing"] = 0.94
	d["shoulder_y"] = 0.47
	d["upper_len"] = UPPER_LEN
	d["fore_len"] = FORE_LEN
	return d

func _torso_keys() -> Array:
	var d := _d
	return [
		[-0.07, d["hip"] * 0.84, 0.090, 0.004],
		[-0.03, d["hip"] * 0.94, 0.104, 0.004],
		[0.0, d["hip"], 0.113, 0.004],
		[0.09, d["hip"] * 0.95, 0.108, 0.0],
		[0.19, d["waist"], d["waist_z"], -0.002],
		[0.29, lerpf(d["waist"], d["chest"], 0.6), lerpf(d["waist_z"], d["chest_z"], 0.65), -0.004],
		[0.38, d["chest"], d["chest_z"] + d["bust"], -0.008 - d["bust"] * 0.8],
		[0.46, d["chest"] * 1.01, d["chest_z"] * 0.97 + d["bust"] * 0.3, -0.004 - d["bust"] * 0.3],
		[0.50, d["shoulder"] * 0.97, d["chest_z"] * 0.84, 0.0],
		[0.535, d["shoulder"] * 0.79, 0.076, 0.002],
		[0.567, d["shoulder"] * 0.49, 0.066, 0.004],
		[0.60, d["neck_r"] * 1.6, 0.057, 0.004],
		[0.628, d["neck_r"] * 1.12, d["neck_r"] * 1.12, 0.006],
	]

## Loft van de romp tussen y0 en y1. infl: float of Callable(y) -> float (opblazen voor kleding).
func _torso(y0: float, y1: float, infl, cap0 := true, cap1 := true, skip_fn: Callable = Callable(), step := 0.035, n := SEG) -> Dictionary:
	var keys := _torso_keys()
	var prof: Array = []
	var ys: Array = []
	var cnt := maxi(int(ceil((y1 - y0) / step)), 2)
	for k in cnt + 1:
		var y := lerpf(y0, y1, float(k) / cnt)
		var v := _interp(keys, y)
		var inf: float = infl.call(y) if infl is Callable else float(infl)
		prof.append([y, v[0] + inf, v[1] + inf, v[2], 0.0])
		ys.append(y)
	# cz als x-offset is 0; de z-verschuiving zit in index 3 -> kolom 4 (z)
	for p in prof:
		p[4] = p[3]
		p[3] = 0.0
	var sk := Callable()
	if skip_fn.is_valid():
		sk = func(r, c): return skip_fn.call(ys[r], ys[mini(r + 1, ys.size() - 1)], c, n, prof[mini(r, prof.size() - 1)])
	return MeshKit.loft(prof, n, cap0, cap1, Callable(), sk)

# ------------------------------------------------------------------ bouwen

func build(app) -> Node3D:
	_app = app
	_d = _dims()
	_mats = {}
	var root := Node3D.new()
	root.name = "Avatar_" + str(app.name)
	var rig = Rig.new()
	rig.root = root
	rig.dims = _d.duplicate()
	root.set_meta("rig", rig)
	root.set_meta("person", str(app.name))
	_make_materials(rig)
	_hs = HeadSurf.new()
	_hs.fn = _make_head_fn()

	var hips := _joint(root, rig, "Hips", Vector3(0, _d["hips_seated"], 0.04))
	var spine := _joint(hips, rig, "Spine", Vector3.ZERO)
	_add_mesh(spine, "TorsoMesh", _torso_acc())
	var neck := _joint(spine, rig, "Neck", NECK_POS)
	_add_mesh(neck, "NeckMesh", _neck_acc())
	var head := _joint(neck, rig, "Head", Vector3(0, 0.074, -0.01))
	_build_head(head, rig)
	for side in ["Left", "Right"]:
		_build_arm(spine, rig, side)
		_build_leg(hips, rig, side)
	rig.finalize_rest()
	rig.set_stance(true)
	rig.set_mouth(0.12, 0.0, 0.0)
	rig.set_lids(0.8)
	rig.set_brows(0.0, 0.0)
	return root

func _joint(parent: Node3D, rig, bone_name: String, pos: Vector3) -> Node3D:
	var j := Node3D.new()
	j.name = bone_name
	j.position = pos
	parent.add_child(j)
	rig.bones[bone_name] = j
	return j

func _add_mesh(parent: Node3D, node_name: String, acc, pos := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = acc.commit(_mats) if acc is MeshKit.Acc else acc
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

# ------------------------------------------------------------------ materialen

func _outfit_palette() -> Dictionary:
	var a = _app
	var base: Color = a.cloth_color()
	var out := {"main": base, "trouser": base, "shirt": Color(0.88, 0.87, 0.84), "shoe": Color(0.03, 0.025, 0.025), "satin": Color(0.02, 0.02, 0.025),
		"kind": 0, "hat": Color(0.04, 0.04, 0.045)}
	match a.outfit:
		"smoking":
			out["satin"] = base.darkened(0.55) if base.get_luminance() > 0.12 else Color(0.015, 0.015, 0.02)
			out["kind"] = 0
		"linnen":
			out["kind"] = 1
			out["shirt"] = Color(0.78, 0.77, 0.73) if base.get_luminance() < 0.5 else Color(0.7, 0.75, 0.8)
			out["shoe"] = Color(0.34, 0.2, 0.1)
			out["hat"] = Color(0.82, 0.74, 0.55) if base.get_luminance() > 0.3 else Color(0.76, 0.68, 0.5)
		"cocktail":
			out["kind"] = 2
			out["shoe"] = base.darkened(0.7)
			out["satin"] = base.lightened(0.1)
		"casual":
			out["kind"] = 0
			out["trouser"] = Color(0.16, 0.15, 0.15) if base.get_luminance() > 0.12 else Color(0.28, 0.25, 0.22)
			out["shirt"] = Color(0.72, 0.71, 0.68) if base.get_luminance() < 0.3 else Color(0.12, 0.14, 0.2)
			out["shoe"] = Color(0.22, 0.12, 0.07)
			out["hat"] = Color(0.3, 0.27, 0.24)
	if a.outfit != "linnen" and a.outfit != "casual":
		out["hat"] = Color(0.04, 0.04, 0.045) if a.outfit == "smoking" else base.darkened(0.5)
	return out

func _make_materials(rig) -> void:
	var a = _app
	var pal := _outfit_palette()
	_mats["skin"] = AM.skin(a.skin_color())
	var lip_col: Color = a.skin_color().lerp(Color(0.5, 0.18, 0.2), 0.42)
	_mats["lip"] = AM.plain(lip_col, 0.35)
	_mats["lip"].metallic_specular = 0.7
	_mats["hair"] = AM.hair(a.hair_col())
	var stub_col: Color = a.hair_col().lerp(a.skin_color(), 0.55)
	_mats["stubble"] = AM.plain(stub_col, 0.7)
	var cloth_kind: int = pal["kind"]
	var main = AM.cloth(pal["main"], 1 if a.outfit == "linnen" else (2 if a.outfit == "cocktail" else 0), 650.0, 0.3)
	_mats["cloth"] = main
	_mats["trouser"] = AM.cloth(pal["trouser"], 1 if a.outfit == "linnen" else 0, 650.0, 0.25)
	_mats["satin"] = AM.satin(pal["satin"])
	_mats["shirt"] = AM.shirt(pal["shirt"])
	_mats["shoe"] = AM.leather(pal["shoe"], 0.22)
	_mats["metal"] = AM.metal(Color(0.86, 0.68, 0.34), 0.2)
	_mats["steel"] = AM.metal(Color(0.7, 0.72, 0.75), 0.18)
	_mats["frame"] = AM.metal(Color(0.86, 0.68, 0.34), 0.2) if a.is_feminine() else AM.plain(Color(0.05, 0.05, 0.055), 0.3, 0.6)
	_mats["lens"] = AM.lens()
	_mats["hat"] = AM.cloth(pal["hat"], 0, 500.0, 0.25)
	_mats["band"] = AM.satin(pal["hat"].darkened(0.5) if pal["hat"].get_luminance() > 0.3 else Color(0.01, 0.01, 0.012))
	_mats["eyewhite"] = AM.eye_white()
	_mats["iris"] = AM.iris(a.eye_col())
	_mats["pupil"] = AM.plain(Color(0.01, 0.01, 0.012), 0.2)
	_mats["dark"] = AM.plain(Color(0.02, 0.012, 0.012), 0.8)
	_mats["watchface"] = AM.plain(Color(0.03, 0.035, 0.05), 0.15, 0.4)
	for k in ["cloth", "trouser", "satin", "shirt"]:
		rig.cloth_mats.append(_mats[k])

func _skin_col(p: Vector3) -> Color:
	return Color.WHITE

# ------------------------------------------------------------------ romp en nek

## Romp als open bogen (voor jasjes): a_fn(y, rx) -> Vector2(hoek_begin, hoek_eind); voorkant = 1.5*PI.
func _torso_arc(y0: float, y1: float, infl, a_fn: Callable, step := 0.02, n := 60) -> Dictionary:
	var keys := _torso_keys()
	var rows: Array = []
	var ref: Array = []
	var cnt := maxi(int(ceil((y1 - y0) / step)), 2)
	for k in cnt + 1:
		var y := lerpf(y0, y1, float(k) / cnt)
		var v := _interp(keys, y)
		var inf: float = infl.call(y) if infl is Callable else float(infl)
		var ang: Vector2 = a_fn.call(y, v[0] + inf)
		rows.append(MeshKit.arc_ring(Vector3(0, y, v[2]), v[0] + inf, v[1] + inf, n, ang.x, ang.y))
		ref.append(Vector3(0, y, v[2]))
	return MeshKit.grid(rows, ref, Callable(), Callable(), false)

static func _vw(y: float, y_btn: float, slope: float, vmax: float) -> float:
	return minf(minf((y - y_btn) * slope, vmax), 0.075 + 0.05 * clampf((0.6 - y) / 0.1, 0.0, 1.0)) if y > y_btn else 0.0

## Jasje met V-opening: de rand van de opening loopt exact langs de boog (geen trapjes).
func _jacket_surface(infl, y_btn: float, slope: float, vmax: float) -> Dictionary:
	var a_fn := func(y: float, rx: float) -> Vector2:
		var th := asin(clampf(_vw(y, y_btn, slope, vmax) / rx, 0.0, 0.95)) - 0.016
		return Vector2(1.5 * PI + th, 3.5 * PI - th)
	return _torso_arc(-0.085, 0.59, infl, a_fn, 0.02, 64)

## Revers: twee smalle banden langs de rand van de opening.
func _lapel_strips(infl, y_btn: float, slope: float, vmax: float, width: float) -> Array:
	var out: Array = []
	var keys := _torso_keys()
	for side in [-1.0, 1.0]:
		var rows: Array = []
		var ref: Array = []
		var cnt := 14
		for k in cnt + 1:
			var y := lerpf(y_btn, 0.575, float(k) / cnt)
			var v := _interp(keys, y)
			var inf: float = infl.call(y) if infl is Callable else float(infl)
			var rx: float = v[0] + inf
			var vw := _vw(y, y_btn, slope, vmax)
			var w: float = width * (0.75 + 0.9 * clampf((y - y_btn) / 0.25, 0.0, 1.0)) * smoothstep(0.0, 0.05, y - y_btn)
			var a_in: float = 1.5 * PI + side * (asin(clampf(vw / rx, 0.0, 0.95)) + 0.004)
			var a_out: float = 1.5 * PI + side * asin(clampf((vw + w) / rx, 0.0, 0.97))
			rows.append(MeshKit.arc_ring(Vector3(0, y, v[2]), rx, v[1] + inf, 6, a_in, a_out))
			ref.append(Vector3(0, y, v[2]))
		out.append(MeshKit.grid(rows, ref, Callable(), Callable(), false))
	return out

func _torso_acc() -> MeshKit.Acc:
	var a = _app
	var d := _d
	var acc := MeshKit.Acc.new()
	var col_fn := Callable()
	acc.add("skin", _torso(-0.07, 0.628, 0.0, true, true))
	var pal := _outfit_palette()
	match a.outfit:
		"smoking":
			_dress_jacket(acc, 0.27, 0.42, 0.072, 0.036, true)
			acc.add("shirt", _torso(-0.02, 0.612, 0.004, false, true))
			_collar(acc, true)
			_bow_tie(acc)
		"linnen":
			_dress_jacket(acc, 0.2, 0.5, 0.09, 0.042, false)
			acc.add("shirt", _torso(-0.02, 0.612, 0.004, false, true))
			_collar(acc, false)
		"casual":
			_dress_jacket(acc, 0.22, 0.48, 0.085, 0.038, false)
			acc.add("shirt", _torso(-0.02, 0.612, 0.004, false, true))
			_collar(acc, false)
		"cocktail":
			_cocktail_dress(acc)
	if a.outfit != "cocktail":
		# broek rond het bekken
		acc.add("trouser", _torso(-0.075, 0.13, func(y): return 0.007 + 0.006 * smoothstep(0.13, -0.05, y), false, false))
	if a.has_accessory("ketting"):
		_necklace(acc)
	return acc

func _dress_jacket(acc: MeshKit.Acc, y_btn: float, slope: float, vmax: float, lapel_w: float, satin_lapel: bool) -> void:
	var infl := func(y): return 0.011 + 0.008 * smoothstep(0.1, -0.06, y)
	acc.add("cloth", _jacket_surface(infl, y_btn, slope, vmax))
	var lap_infl := func(y): return 0.0138 + 0.008 * smoothstep(0.1, -0.06, y)
	for strip in _lapel_strips(lap_infl, y_btn, slope, vmax, lapel_w):
		acc.add("satin" if satin_lapel else "cloth", strip)

func _collar(acc: MeshKit.Acc, stand_up: bool) -> void:
	var nr: float = _d["neck_r"]
	var pts: Array = []
	var radii: Array = []
	var steps := 36
	for k in steps + 1:
		var t := TAU * k / steps
		pts.append(NECK_POS + Vector3(cos(t) * (nr + 0.009), 0.016 + (0.004 if stand_up else 0.0), sin(t) * (nr + 0.009) + 0.002))
		radii.append(Vector2(0.0075, 0.0085))
	acc.add("shirt", MeshKit.tube(pts, radii, 8, false))

func _bow_tie(acc: MeshKit.Acc) -> void:
	var nr: float = _d["neck_r"]
	var c := NECK_POS + Vector3(0, 0.002, -(nr + 0.012))
	acc.add("satin", MeshKit.sphere(c, Vector3(0.011, 0.01, 0.009), 12, 8))
	for sg in [-1.0, 1.0]:
		var b := Basis(Vector3.BACK, sg * 0.18)
		acc.add("satin", MeshKit.sphere(c + Vector3(sg * 0.026, 0, 0.002), Vector3(0.022, 0.0135, 0.006), 14, 8, 0.0, PI, b))

func _cocktail_dress(acc: MeshKit.Acc) -> void:
	var infl := func(y): return 0.006 + 0.014 * smoothstep(0.12, -0.07, y)
	acc.add("cloth", _torso(-0.085, 0.46, infl, false, false, Callable(), 0.03))
	# rand bovenaan (satijn) en bandjes
	var keys := _torso_keys()
	var v := _interp(keys, 0.46)
	var pts: Array = []
	var radii: Array = []
	for k in SEG + 1:
		var t := TAU * k / SEG
		pts.append(Vector3(cos(t) * (v[0] + 0.006), 0.46, sin(t) * (v[1] + 0.006) + v[2]))
		radii.append(Vector2(0.0075, 0.0075))
	acc.add("satin", MeshKit.tube(pts, radii, 8, false))
	for sg in [-1.0, 1.0]:
		var path: Array = [Vector3(sg * 0.072, 0.452, -0.094), Vector3(sg * 0.078, 0.52, -0.082), Vector3(sg * 0.082, 0.575, -0.035),
			Vector3(sg * 0.084, 0.588, 0.0), Vector3(sg * 0.08, 0.57, 0.04), Vector3(sg * 0.076, 0.5, 0.083), Vector3(sg * 0.07, 0.452, 0.092)]
		var rad: Array = []
		for k in path.size():
			rad.append(Vector2(0.0065, 0.0045))
		acc.add("satin", MeshKit.tube(path, rad, 8, true))

func _necklace(acc: MeshKit.Acc) -> void:
	var nr: float = _d["neck_r"]
	var pts: Array = []
	var radii: Array = []
	var steps := 48
	var low := Vector3.ZERO
	for k in steps + 1:
		var t := TAU * k / steps
		var front := maxf(0.0, -sin(t))
		var drop := pow(front, 1.4) * 0.075
		var y := 0.612 - drop
		var rx := nr + 0.012 + front * 0.03
		var rz := nr + 0.012 + front * 0.045
		var p := Vector3(cos(t) * rx, y, sin(t) * rz - 0.004)
		pts.append(p)
		radii.append(0.0028)
		if p.y < low.y or low == Vector3.ZERO:
			low = p
	acc.add("metal", MeshKit.tube(pts, radii, 6, false))
	acc.add("metal", MeshKit.sphere(low + Vector3(0, -0.012, -0.004), Vector3(0.0085, 0.012, 0.005), 12, 8))

func _neck_acc() -> MeshKit.Acc:
	var acc := MeshKit.Acc.new()
	var nr: float = _d["neck_r"]
	var prof := [
		[-0.02, nr * 1.08, nr * 1.08, 0.0, 0.0],
		[0.03, nr * 0.98, nr * 0.98, 0.0, -0.003],
		[0.075, nr * 0.92, nr * 0.94, 0.0, -0.008],
		[0.11, nr * 0.9, nr * 0.93, 0.0, -0.012],
	]
	acc.add("skin", MeshKit.loft(prof, 20, false, false))
	return acc

# ------------------------------------------------------------------ hoofd

func _make_head_fn() -> Callable:
	var a = _app
	var shape: String = a.face_shape
	var fem: bool = a.is_feminine()
	var A := 0.077 * (0.95 if fem else 1.0)
	var B := 0.102
	var C := 0.096
	var taper := 0.13
	var length := 1.0
	var cheek := 0.05
	var chin := 0.010
	match shape:
		"hartvorm":
			taper = 0.24
			cheek = 0.07
			chin = 0.006
			A *= 1.02
		"vierkant":
			taper = 0.02
			cheek = 0.03
			chin = 0.012
			length = 0.97
			A *= 1.03
		"lang":
			taper = 0.12
			length = 1.1
			A *= 0.95
			chin = 0.012
	if fem:
		taper += 0.0
		chin *= 0.7
	var by := B * length
	return func(dir: Vector3) -> Vector3:
		var ne := 2.0 + 0.9 * smoothstep(0.15, -0.55, dir.y)
		var r0 := pow(pow(absf(dir.x) / A, ne) + pow(absf(dir.y) / by, ne) + pow(absf(dir.z) / C, ne), -1.0 / ne)
		var p := dir * r0
		var yn := p.y / by
		if yn < 0.2:
			var t := smoothstep(0.2, -1.0, yn)
			p.x *= 1.0 - taper * pow(t, 1.9)
			if p.z < 0.0:
				p.z -= chin * smoothstep(-0.35, -0.9, yn) * (-dir.z)
		var front := maxf(0.0, -dir.z)
		p.x *= 1.0 + cheek * exp(-pow((yn + 0.18) / 0.28, 2.0)) * front
		if p.z > 0.0:
			p.z *= 1.05
		if yn > 0.55:
			p.x *= 1.0 - 0.05 * smoothstep(0.55, 1.0, yn)
		return p

func _build_head(head: Node3D, rig) -> void:
	var a = _app
	var holder := Node3D.new()
	holder.name = "HeadHolder"
	holder.position = HEAD_OFF
	head.add_child(holder)
	rig.head_holder = holder
	var f := _hs.fn
	var acc := MeshKit.Acc.new()
	var blush := func(p: Vector3) -> Color:
		var fr := clampf(-p.z / 0.09, 0.0, 1.0)
		var d1 := Vector2(absf(p.x) - 0.046, p.y + 0.022).length()
		var b := exp(-pow(d1 / 0.028, 2.0)) * fr
		var shade := 1.0 - 0.05 * smoothstep(0.0, -0.1, p.y) * (1.0 - fr)
		return Color(shade, shade * (1.0 - 0.07 * b), shade * (1.0 - 0.1 * b))
	acc.add("skin", MeshKit.star(f, 44, 30, Vector3.ZERO, blush))
	# neus
	var nose_tip := _hs.surf(0, -0.023, 0.0155)
	var nose_top := _hs.surf(0, 0.022, 0.003)
	var nose_mid := _hs.surf(0, -0.004, 0.0105)
	var np := [nose_top, nose_mid, nose_tip + Vector3(0, 0.004, 0.003)]
	acc.add("skin", MeshKit.tube(np, [Vector2(0.0048, 0.0052), Vector2(0.0062, 0.0078), Vector2(0.0075, 0.0092)], 10, true))
	acc.add("skin", MeshKit.sphere(nose_tip + Vector3(0, 0.0, 0.0), Vector3(0.0092, 0.0085, 0.0105), 14, 10))
	for sg in [-1.0, 1.0]:
		acc.add("skin", MeshKit.sphere(_hs.surf(sg * 0.0125, -0.0235, 0.0035), Vector3(0.0068, 0.0082, 0.0085), 12, 8))
		acc.add("dark", MeshKit.sphere(_hs.surf(sg * 0.0068, -0.0285, 0.0068), Vector3(0.0034, 0.0022, 0.0042), 8, 6))
	# oren
	for sg in [-1.0, 1.0]:
		var ear := MeshKit.sphere(Vector3.ZERO, Vector3(0.0075, 0.027, 0.0175), 14, 10)
		var bz := Basis(Vector3.BACK, sg * 0.1) * Basis(Vector3.UP, sg * 0.28)
		acc.add("skin", ear, Transform3D(bz, Vector3(sg * 0.0775, -0.006, 0.004)))
	add_hair_and_face_extras(acc, rig)
	var mi := _add_mesh(holder, "HeadMesh", acc)
	# ogen
	var eye_r := 0.0108
	for i in 2:
		var sg := -1.0 if i == 0 else 1.0
		var s := _hs.surf(sg * 0.0325, 0.012)
		var n := Vector3(sg * 0.2, 0.0, -1.0).normalized()
		var ec := s + Vector3(sg * -0.0005, 0, 0.0035)
		var eye := Node3D.new()
		eye.name = "Eye" + ("L" if i == 0 else "R")
		eye.position = ec
		holder.add_child(eye)
		var eacc := MeshKit.Acc.new()
		eacc.add("eyewhite", MeshKit.sphere(Vector3.ZERO, Vector3.ONE * eye_r, 18, 12))
		var front := Basis(Vector3.RIGHT, -PI * 0.5)     # +y -> -z
		eacc.add("iris", MeshKit.sphere(Vector3.ZERO, Vector3.ONE * (eye_r * 1.004), 18, 6, 0.0, deg_to_rad(36.0), front))
		eacc.add("pupil", MeshKit.sphere(Vector3.ZERO, Vector3.ONE * (eye_r * 1.008), 14, 4, 0.0, deg_to_rad(15.0), front))
		_add_mesh(eye, "Eyeball", eacc, Vector3.ZERO, false)
		rig.eyes.append(eye)
		# ooglid
		var lid := Node3D.new()
		lid.name = "Lid" + ("L" if i == 0 else "R")
		lid.position = ec
		holder.add_child(lid)
		var lacc := MeshKit.Acc.new()
		lacc.add("skin", MeshKit.sphere(Vector3.ZERO, Vector3.ONE * (eye_r + 0.0014), 18, 8, 0.0, deg_to_rad(100.0)))
		_add_mesh(lid, "LidMesh", lacc, Vector3.ZERO, false)
		rig.lids.append(lid)
		# wenkbrauw
		var bro := Node3D.new()
		bro.name = "Brow" + ("L" if i == 0 else "R")
		var pivot := _hs.surf(sg * 0.033, 0.037, 0.0012)
		bro.position = pivot
		holder.add_child(bro)
		var bpts: Array = []
		var brad: Array = []
		for k in 9:
			var t := float(k) / 8.0
			var x := lerpf(0.012, 0.056, t)
			var y := 0.036 + 0.0075 * sin(t * PI * 0.85) - 0.0085 * t * t
			var p := _hs.surf(sg * x, y, 0.0012) - pivot
			bpts.append(p)
			brad.append(Vector2(0.0048 * (1.0 - 0.55 * t * t), 0.0030) if a.is_feminine() else Vector2(0.0058 * (1.0 - 0.4 * t * t), 0.0036))
		if sg > 0:
			pass
		var bacc := MeshKit.Acc.new()
		bacc.add("hair", MeshKit.tube(bpts, brad, 8, true, Vector3.FORWARD))
		_add_mesh(bro, "BrowMesh", bacc, Vector3.ZERO, false)
		rig.brows.append(bro)
	# mond
	var mouth_pivot := _hs.surf(0, -0.056, 0.0005)
	var mnode := MeshInstance3D.new()
	mnode.name = "Mouth"
	mnode.position = mouth_pivot
	mnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mnode)
	rig.mouth = mnode
	var hs = _hs
	var mats = _mats
	rig.mouth_builder = func(smile: float, asym: float, press: float) -> ArrayMesh:
		return _mouth_mesh(hs, mats, smile, asym, press, mouth_pivot)
	if a.has_accessory("bril"):
		_glasses(holder)
	if a.has_accessory("hoed"):
		_hat(holder)

static func _mouth_mesh(hs, mats: Dictionary, smile: float, asym: float, press: float, pivot: Vector3) -> ArrayMesh:
	var acc := MeshKit.Acc.new()
	var w := 0.025 - press * 0.002
	var upper: Array = []
	var lower: Array = []
	var ur: Array = []
	var lr: Array = []
	var steps := 11
	for k in steps + 1:
		var t := float(k) / steps * 2.0 - 1.0       # -1..1
		var x := t * w
		var corner := smile * 0.0065 * t * t
		var side := asym * 0.004 * (t if t > 0.0 else 0.0) * smile
		var cupid := 0.0012 * cos(t * PI)
		var yu := corner + side + cupid + 0.0016
		var yl := corner + side - 0.0066 + press * 0.0016 + 0.0008 * (1.0 - t * t)
		var thick := 1.0 - 0.45 * absf(t)
		upper.append(hs.surf(x, -0.056 + yu, -0.0007) - pivot)
		lower.append(hs.surf(x, -0.056 + yl, -0.0007) - pivot)
		ur.append(Vector2(0.0036 * thick, 0.0030))
		lr.append(Vector2(0.0044 * thick, 0.0034))
	acc.add("lip", MeshKit.tube(upper, ur, 8, true, Vector3.FORWARD))
	acc.add("lip", MeshKit.tube(lower, lr, 8, true, Vector3.FORWARD))
	return acc.commit(mats)

# ------------------------------------------------------------------ haar en gezichtsbeharing

func _dir_rc(r: int, c: int, seg: int, rings: int) -> Vector3:
	var th := PI * (r + 0.5) / rings
	var a := TAU * (c + 0.5) / seg
	return Vector3(cos(a) * sin(th), cos(th), sin(a) * sin(th))

## Schil om het hoofd. region_fn(dir, punt) -> float: positief = binnen het gebied; de rand loopt glad doordat de schil
## daar onder het huidoppervlak wegzakt (width = overgangsbreedte in dezelfde eenheid als region_fn).
func _shell(offset_fn: Callable, region_fn: Callable, seg := 72, rings := 48, down := Callable(), width := 0.12) -> Dictionary:
	var f := _hs.fn
	var pf := func(dir: Vector3) -> Vector3:
		var p: Vector3 = f.call(dir)
		var o: float = offset_fn.call(dir)
		var s: float = region_fn.call(dir, p)
		var m := smoothstep(0.0, width, s)
		var q := p + p.normalized() * lerpf(-0.006, o, m)
		if down.is_valid():
			q += down.call(dir, p) * m
		return q
	var skip := func(r: int, c: int) -> bool:
		var dir := _dir_rc(r, c, seg, rings)
		return region_fn.call(dir, f.call(dir)) < -3.0 * width
	return MeshKit.star(pf, seg, rings, Vector3.ZERO, Callable(), skip)

func _front_w(dir: Vector3) -> float:
	return smoothstep(0.1, -0.7, dir.z)

func _hairline_ok(dir: Vector3, back_low: float, front_hi: float, side_drop := 0.22) -> float:
	var fw := _front_w(dir)
	var thr := lerpf(back_low, front_hi, fw) - side_drop * absf(dir.x) * fw
	var s := dir.y - thr
	# oor vrijhouden
	if absf(dir.x) > 0.8 and dir.y < 0.12:
		s = minf(s, (0.8 - absf(dir.x)) * 2.0)
	return s

func add_hair_and_face_extras(acc: MeshKit.Acc, rig) -> void:
	var a = _app
	var f := _hs.fn
	var style: String = a.hair_style
	var hat: bool = a.has_accessory("hoed")
	match style:
		"kortgeknipt":
			acc.add("hair", _shell(func(d): return 0.0035, func(d, p): return _hairline_ok(d, -0.3, 0.50, 0.15)))
		"zijscheiding":
			var off := func(d: Vector3) -> float:
				return 0.0085 + 0.011 * smoothstep(0.2, 0.95, d.y) + 0.007 * smoothstep(0.0, -0.9, d.x) * smoothstep(0.2, 0.8, d.y)
			acc.add("hair", _shell(off, func(d, p): return _hairline_ok(d, -0.45, 0.58, 0.2)))
		"achterover":
			var off2 := func(d: Vector3) -> float:
				return 0.006 + 0.013 * smoothstep(0.35, 1.0, d.y) * smoothstep(0.0, -0.9, d.z) + 0.006 * smoothstep(0.1, 0.9, d.y)
			acc.add("hair", _shell(off2, func(d, p): return _hairline_ok(d, -0.62, 0.55, 0.28)))
		"krullen":
			acc.add("hair", _shell(func(d): return 0.006, func(d, p): return _hairline_ok(d, -0.35, 0.55, 0.2)))
			_curls(acc, 54, 0.022)
		"golvend":
			acc.add("hair", _shell(func(d): return 0.009, func(d, p): return _hairline_ok(d, -0.55, 0.6, 0.15)))
			_hair_curtain(acc, 0.045, -0.235, 0.012, 0.95, 0.8, 7.0, 0.004)
		"paardenstaart":
			acc.add("hair", _shell(func(d): return 0.0045, func(d, p): return _hairline_ok(d, -0.4, 0.6, 0.28)))
			_ponytail(acc)
		"knot":
			acc.add("hair", _shell(func(d): return 0.0045, func(d, p): return _hairline_ok(d, -0.35, 0.56, 0.25)))
			acc.add("hair", MeshKit.sphere(Vector3(0, 0.108, 0.04), Vector3(0.036, 0.034, 0.036), 18, 12))
			acc.add("band", MeshKit.sphere(Vector3(0, 0.088, 0.046), Vector3(0.0285, 0.004, 0.0285), 16, 4))
		"bob":
			acc.add("hair", _shell(func(d): return 0.010, func(d, p): return _hairline_ok(d, -0.5, 0.6, 0.1)))
			_hair_curtain(acc, 0.05, -0.082, -0.016, 1.0, 0.95, 9.0, 0.002)
		"pixie":
			var off4 := func(d: Vector3) -> float:
				return 0.0075 + 0.008 * smoothstep(0.3, 0.9, d.y) + 0.006 * _front_w(d) * smoothstep(0.35, 0.8, d.y)
			acc.add("hair", _shell(off4, func(d, p): return _hairline_ok(d, -0.3, 0.45, 0.2)))
	_facial_hair(acc)

func _curls(acc: MeshKit.Acc, count: int, r: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var f := _hs.fn
	var placed := 0
	var guard := 0
	while placed < count and guard < 2000:
		guard += 1
		var u := rng.randf()
		var v := rng.randf()
		var th := acos(1.0 - u * 0.95)      # alleen bovenste halfrond
		var ph := TAU * v
		var d := Vector3(cos(ph) * sin(th), cos(th), sin(ph) * sin(th))
		if _hairline_ok(d, -0.3, 0.6, 0.2) < 0.05 or d.y < 0.1:
			continue
		var p: Vector3 = f.call(d)
		var rr := r * rng.randf_range(0.85, 1.25)
		var c := p + d * (rr * 0.55)
		acc.add("hair", MeshKit.sphere(c, Vector3(rr, rr * 0.9, rr), 8, 6))
		placed += 1

func _hair_curtain(acc: MeshKit.Acc, y_top: float, y_bot: float, flare: float, gap_top: float, gap_bot: float, wave_f: float, wave_a: float) -> void:
	var rows: Array = []
	var ref: Array = []
	var steps := int(absf(y_top - y_bot) / 0.016) + 2
	for k in steps + 1:
		var t := float(k) / steps
		var y := lerpf(y_top, y_bot, t)
		var rx := 0.090 + flare * t * t + wave_a * sin(y * wave_f * 8.0)
		var rz := 0.108 + flare * 0.8 * t * t + wave_a * sin(y * wave_f * 8.0 + 1.0)
		var th := lerpf(gap_top, gap_bot, t)
		var c := Vector3(0, y, 0.006 + 0.012 * t)
		rows.append(MeshKit.arc_ring(c, rx, rz, 44, 1.5 * PI + th, 3.5 * PI - th))
		ref.append(Vector3(0, y, 0.0))
	acc.add("hair", MeshKit.grid(rows, ref, Callable(), Callable(), false))

func _long_locks(acc: MeshKit.Acc) -> void:
	var f := _hs.fn
	var starts := [[-1.0, 0.0], [1.0, 0.0], [-0.8, 0.55], [0.8, 0.55], [0.0, 0.9], [-0.45, 0.8], [0.45, 0.8]]
	for s in starts:
		var ang: float = atan2(s[1], s[0])
		var dir0 := Vector3(s[0], 0.2, s[1]).normalized()
		var p0: Vector3 = f.call(Vector3(dir0.x, 0.35, dir0.z).normalized())
		var out := Vector3(s[0], 0.0, s[1]).normalized()
		var path: Array = []
		var rad: Array = []
		var steps := 9
		for k in steps + 1:
			var t := float(k) / steps
			var y := lerpf(p0.y * 0.9, -0.215, t)
			var spread := 0.014 + 0.012 * sin(t * PI * 0.7) + 0.01 * t
			var wave := sin(t * 7.0 + ang * 3.0) * 0.008 * t
			var q := Vector3(p0.x, 0, p0.z) * (1.0 + 0.04 * t) + out * (spread + wave)
			if absf(s[0]) > 0.7:
				q.x = signf(s[0]) * (absf(p0.x) * (1.0 + 0.02 * t) + 0.012 + 0.008 * sin(t * PI * 0.7) + wave)
			path.append(Vector3(q.x, y, q.z))
			rad.append(Vector2(0.021 - 0.006 * t, 0.012))
		acc.add("hair", MeshKit.tube(path, rad, 10, true, Vector3.UP))

func _ponytail(acc: MeshKit.Acc) -> void:
	var path: Array = []
	var rad: Array = []
	var steps := 10
	for k in steps + 1:
		var t := float(k) / steps
		var y := lerpf(0.075, -0.13, t * t * 0.4 + t * 0.6)
		var z := 0.085 + 0.085 * sin(t * PI * 0.55) * (1.0 - t * 0.25)
		path.append(Vector3(sin(t * 5.0) * 0.006 * t, y, z))
		rad.append(Vector2(0.021 * (1.0 - 0.45 * t) + 0.004, 0.019 * (1.0 - 0.45 * t) + 0.004))
	acc.add("hair", MeshKit.tube(path, rad, 12, true, Vector3.UP))
	acc.add("band", MeshKit.sphere(Vector3(0, 0.068, 0.092), Vector3(0.016, 0.006, 0.016), 12, 4, 0.0, PI, Basis(Vector3.RIGHT, 0.9)))

func _facial_hair(acc: MeshKit.Acc) -> void:
	var a = _app
	var fh: String = a.facial_hair
	if fh == "geen" or a.is_feminine():
		return
	var f := _hs.fn
	match fh:
		"stoppels":
			acc.add("stubble", _shell(func(d): return 0.0013, func(d, p): return _beard_s(p), 72, 48, Callable(), 0.006))
		"snor":
			_moustache(acc)
		"baard":
			var down := func(d: Vector3, p: Vector3) -> Vector3:
				var chin_w := smoothstep(-0.06, -0.1, p.y) * clampf(-d.z * 2.0 + 0.4, 0.0, 1.0)
				return Vector3(0, -0.014 * chin_w, -0.008 * chin_w)
			acc.add("hair", _shell(func(d): return 0.0075, func(d, p): return _beard_s(p), 72, 48, down, 0.006))
			_moustache(acc)
		"sik":
			var down2 := func(d: Vector3, p: Vector3) -> Vector3:
				return Vector3(0, -0.012, -0.007) * smoothstep(-0.075, -0.1, p.y)
			acc.add("hair", _shell(func(d): return 0.0075, func(d, p): return minf(minf(-0.078 - p.y, 0.021 - absf(p.x)), -p.z), 72, 48, down2, 0.005))
			_moustache(acc, 0.8)

func _beard_s(p: Vector3) -> float:
	var lim := lerpf(-0.04, 0.004, smoothstep(0.02, 0.07, absf(p.x)))
	var s := minf(lim - p.y, 0.045 - p.z)
	if p.z < 0.0:
		var dx := absf(p.x) - 0.027
		var dy := maxf(-0.069 - p.y, p.y + 0.046)
		s = minf(s, maxf(dx, dy))
	return s

func _mouth_hole(p: Vector3) -> bool:
	return absf(p.x) < 0.027 and p.y > -0.069 and p.y < -0.046 and p.z < 0.0

func _moustache(acc: MeshKit.Acc, scale := 1.0) -> void:
	var pts: Array = []
	var rad: Array = []
	var steps := 12
	for k in steps + 1:
		var t := float(k) / steps * 2.0 - 1.0
		var x := t * 0.034 * scale
		var y := -0.0455 - 0.0045 * pow(absf(t), 2.2) + 0.002 * (1.0 - absf(t))
		pts.append(_hs.surf(x, y, 0.0035))
		var th := 0.0068 * (1.0 - pow(absf(t), 2.4)) + 0.0022
		rad.append(Vector2(th * scale, th * 0.8))
	acc.add("hair", MeshKit.tube(pts, rad, 8, true, Vector3.FORWARD))

# ------------------------------------------------------------------ accessoires op het hoofd

func _glasses(holder: Node3D) -> void:
	var acc := MeshKit.Acc.new()
	var zf := _hs.zs(0.032, 0.012) - 0.0165
	for sg in [-1.0, 1.0]:
		var pts: Array = []
		var rad: Array = []
		var steps := 28
		for k in steps + 1:
			var t := TAU * k / steps
			pts.append(Vector3(sg * 0.032 + cos(t) * 0.0225, 0.011 + sin(t) * 0.0205, zf))
			rad.append(0.0017)
		acc.add("frame", MeshKit.tube(pts, rad, 6, false))
		acc.add("lens", MeshKit.sphere(Vector3(sg * 0.032, 0.011, zf), Vector3(0.0222, 0.0202, 0.0007), 20, 6))
		var arm: Array = [Vector3(sg * 0.0545, 0.016, zf + 0.001), Vector3(sg * 0.0705, 0.0165, zf + 0.03), Vector3(sg * 0.0775, 0.0105, 0.0)]
		acc.add("frame", MeshKit.tube(arm, [0.0015, 0.0015, 0.0015], 6, true))
	var bridge: Array = [Vector3(-0.0095, 0.0165, zf), Vector3(0, 0.0185, zf - 0.002), Vector3(0.0095, 0.0165, zf)]
	acc.add("frame", MeshKit.tube(bridge, [0.0016, 0.0016, 0.0016], 6, true))
	_add_mesh(holder, "Glasses", acc, Vector3.ZERO, false)

func _hat(holder: Node3D) -> void:
	var a = _app
	var acc := MeshKit.Acc.new()
	var fem: bool = a.is_feminine()
	var rin := 0.083
	var brim := 0.165 if not fem else 0.19
	# kroon: loft, bovenkant licht ingedeukt
	var prof := [
		[0.062, 0.0855, 0.0985, 0.0, 0.003],
		[0.085, 0.0845, 0.0975, 0.0, 0.003],
		[0.12, 0.0825, 0.0945, 0.0, 0.003],
		[0.152, 0.077, 0.089, 0.0, 0.004],
		[0.165, 0.068, 0.078, 0.0, 0.004],
		[0.166, 0.045, 0.055, 0.0, 0.004],
	]
	var crown := MeshKit.loft(prof, 40, false, true)
	var tilt := Basis(Vector3.RIGHT, -0.06)
	var xf := Transform3D(tilt, Vector3(0, 0.0, 0.0))
	acc.add("hat", crown, xf)
	acc.add("hat", MeshKit.disc(0.064, rin, brim, 0.0045, 48, 1.0, 1.13, 0.018), xf)
	# lint
	var pts: Array = []
	var rad: Array = []
	for k in 41:
		var t := TAU * k / 40
		pts.append(Vector3(cos(t) * 0.0865, 0.082, sin(t) * 0.0995 + 0.003))
		rad.append(Vector2(0.0075, 0.0035))
	acc.add("band", MeshKit.tube(pts, rad, 8, false), xf)
	_add_mesh(holder, "Hat", acc)

# ------------------------------------------------------------------ armen en handen

func _arm_dims() -> Dictionary:
	return {"r": _d["arm_r"]}

func _build_arm(spine: Node3D, rig, side: String) -> void:
	var a = _app
	var sg := -1.0 if side == "Left" else 1.0
	var upper := _joint(spine, rig, side + "UpperArm", Vector3(sg * _d["shoulder"], _d["shoulder_y"], 0.0))
	var lower := _joint(upper, rig, side + "LowerArm", Vector3(0, -UPPER_LEN, 0))
	var hand := _joint(lower, rig, side + "Hand", Vector3(0, -FORE_LEN, 0))
	var mir := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO) if sg < 0.0 else Transform3D.IDENTITY
	var outfit: String = a.outfit
	var sleeves: bool = outfit != "cocktail"
	var r: float = _d["arm_r"]
	# bovenarm
	var ua := MeshKit.Acc.new()
	var uprof := [
			[0.0, r * 1.18, r * 1.2, 0, 0], [-0.08, r * 1.08, r * 1.12, 0, 0],
		[-0.18, r * 0.98, r * 1.02, 0, 0], [-0.29, r * 0.88, r * 0.92, 0, 0.0]]
	ua.add("skin", MeshKit.loft(uprof, 20, false, false), mir)
	ua.add("skin", MeshKit.sphere(Vector3.ZERO, Vector3(r * 1.18, r * 1.1, r * 1.2), 20, 8, 0.0, PI * 0.5), mir)
	if sleeves:
		var sp: Array = []
		for p in uprof:
			sp.append([p[0], p[1] + 0.0085, p[2] + 0.0085, 0, 0])
		sp.append([-0.3, r * 0.88 + 0.0085, r * 0.92 + 0.0085, 0, 0])
		ua.add("cloth", MeshKit.loft(sp, 22, false, false), mir)
		ua.add("cloth", MeshKit.sphere(Vector3.ZERO, Vector3(r * 1.18 + 0.0085, r * 1.1 + 0.0085, r * 1.2 + 0.0085), 22, 8, 0.0, PI * 0.5), mir)
	_add_mesh(upper, "UpperArmMesh", ua)
	# onderarm
	var la := MeshKit.Acc.new()
	var fr := r * 0.86
	var fprof := [
		[0.012, fr * 1.02, fr * 1.08, 0, 0], [-0.04, fr * 0.97, fr * 1.04, 0, 0], [-0.12, fr * 0.84, fr * 0.92, 0, 0],
		[-0.20, fr * 0.7, fr * 0.8, 0, 0], [-0.262, fr * 0.62, fr * 0.78, 0, 0]]
	la.add("skin", MeshKit.loft(fprof, 18, true, false), mir)
	if sleeves:
		var fp2: Array = []
		for p in fprof:
			fp2.append([p[0], p[1] + 0.0085, p[2] + 0.0085, 0, 0])
		fp2[0][0] = 0.012
		fp2[fp2.size() - 1][0] = -0.232
		fp2[fp2.size() - 1][1] = fr * 0.66 + 0.0075
		fp2[fp2.size() - 1][2] = fr * 0.82 + 0.0075
		fp2[fp2.size() - 2][0] = -0.2
		la.add("cloth", MeshKit.loft(fp2, 20, false, false), mir)
		la.add("cloth", MeshKit.sphere(Vector3(0, 0.002, 0), Vector3(fr * 1.08 + 0.0085, fr * 1.0, fr * 1.12 + 0.0085), 16, 10), mir)
		# manchet (overhemd) schuift er een stukje onder uit
		var cp := [[-0.224, fr * 0.66 + 0.0055, fr * 0.82 + 0.0055, 0, 0], [-0.252, fr * 0.62 + 0.0048, fr * 0.78 + 0.0048, 0, 0]]
		la.add("shirt", MeshKit.loft(cp, 20, false, false), mir)
	if a.has_accessory("horloge") and side == "Left":
		var wr := fr * 0.62
		var band := [[-0.2, wr * 1.0 + 0.003, wr * 1.25 + 0.003, 0, 0], [-0.218, wr * 1.0 + 0.0035, wr * 1.25 + 0.0035, 0, 0]]
		la.add("steel", MeshKit.loft(band, 24, false, false), mir)
		la.add("steel", MeshKit.sphere(Vector3(wr * 1.0 + 0.0045, -0.209, 0), Vector3(0.0038, 0.0215, 0.0215), 20, 8, 0.0, PI, Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5)), mir)
		la.add("watchface", MeshKit.sphere(Vector3(wr * 1.0 + 0.0085, -0.209, 0), Vector3(0.0012, 0.0172, 0.0172), 20, 8, 0.0, PI, Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5)), mir)
	_add_mesh(lower, "LowerArmMesh", la)
	# hand (drie varianten)
	rig.hand_meshes[side.left(1)] = {}
	for pose in Rig.HAND_POSES:
		var hacc := MeshKit.Acc.new()
		_hand_geometry(hacc, pose, mir)
		var mi := _add_mesh(hand, "Hand_" + pose, hacc, Vector3.ZERO, true)
		mi.visible = (pose == "relaxed")
		rig.hand_meshes[side.left(1)][pose] = mi

## Rechterhand, hangend langs het been: vingers langs -y, handpalm naar -x (binnenkant), duim naar -z (voor).
func _hand_geometry(acc: MeshKit.Acc, pose: String, xf: Transform3D) -> void:
	var fem: bool = _app.is_feminine()
	var s := 0.93 if fem else 1.0
	var wr: float = _d["arm_r"] * 0.86 * 0.62
	# pols + handpalm
	var wrist := [[0.004, wr * 1.0, wr * 1.25, 0, 0], [-0.012, wr * 1.04, wr * 1.3, 0, 0]]
	acc.add("skin", MeshKit.loft(wrist, 16, false, false), xf)
	acc.add("skin", MeshKit.sphere(Vector3(0, -0.048 * s, 0), Vector3(0.0165, 0.052, 0.0425) * s, 18, 12), xf)
	var fz := [-0.027, -0.0092, 0.0092, 0.0265]
	var fl := [0.067, 0.074, 0.069, 0.055]
	for i in 4:
		var z: float = fz[i] * s
		var L: float = fl[i] * s
		var pts: Array = []
		var rad: Array = []
		var kn := Vector3(-0.001, -0.085 * s, z)
		match pose:
			"open":
				var spread: float = (i - 1.5) * 0.12
				pts = [kn, kn + Vector3(0, -L * 0.5, spread * L * 0.5), kn + Vector3(0.001, -L, spread * L)]
			"fist_thumb":
				pts = [kn, kn + Vector3(-0.012, -0.024 * s, 0), kn + Vector3(-0.033, -0.022 * s, 0.001), kn + Vector3(-0.038, 0.0, z * 0.1)]
			_:
				var curl: float = 0.07 + 0.018 * i
				pts = [kn, kn + Vector3(-curl * L * 0.18, -L * 0.52, 0), kn + Vector3(-curl * L * 0.55, -L * 0.9, 0), kn + Vector3(-curl * L * 1.1 - 0.004, -L * 1.02, 0)]
		for k in pts.size():
			var t := float(k) / (pts.size() - 1)
			rad.append(0.0092 * s * (1.0 - 0.28 * t))
		acc.add("skin", MeshKit.tube(pts, rad, 8, true), xf)
	# duim
	var th: Array
	if pose == "fist_thumb":
		th = [Vector3(-0.011, -0.03, -0.03) * s, Vector3(-0.013, -0.006, -0.036) * s, Vector3(-0.012, 0.026, -0.038) * s, Vector3(-0.012, 0.047, -0.038) * s]
	elif pose == "open":
		th = [Vector3(-0.008, -0.03, -0.032) * s, Vector3(-0.012, -0.05, -0.058) * s, Vector3(-0.012, -0.068, -0.078) * s]
	else:
		th = [Vector3(-0.011, -0.03, -0.03) * s, Vector3(-0.018, -0.054, -0.048) * s, Vector3(-0.02, -0.078, -0.052) * s]
	var trad: Array = []
	for k in th.size():
		trad.append(0.0108 * s * (1.0 - 0.22 * float(k) / (th.size() - 1)))
	acc.add("skin", MeshKit.tube(th, trad, 8, true), xf)

# ------------------------------------------------------------------ benen

func _stand_skirt_acc() -> MeshKit.Acc:
	var acc := MeshKit.Acc.new()
	var hp: float = _d["hip"]
	var prof := [
		[-0.06, hp + 0.028, 0.112 + 0.028, 0.004, 0.0], [-0.14, hp + 0.048, 0.118 + 0.04, 0.004, 0.0],
		[-0.25, hp + 0.062, 0.125 + 0.05, 0.004, 0.0], [-0.36, hp + 0.07, 0.128 + 0.056, 0.004, 0.0]]
	for p in prof:
		var tmp = p[3]
		p[3] = 0.0
		p[4] = tmp
	acc.add("cloth", MeshKit.loft(prof, 40, false, false))
	var hem: Array = []
	for k in 41:
		var t := TAU * k / 40
		hem.append(Vector3(cos(t) * (hp + 0.07), -0.36, sin(t) * (0.128 + 0.056) + 0.004))
	acc.add("satin", MeshKit.tube(hem, [0.0035], 6, false))
	return acc

func _build_leg(hips: Node3D, rig, side: String) -> void:
	var a = _app
	var sg := -1.0 if side == "Left" else 1.0
	var thigh := _joint(hips, rig, side + "UpperLeg", Vector3(sg * 0.088, -0.012, 0.0))
	var knee := _joint(thigh, rig, side + "LowerLeg", Vector3(0, -THIGH_LEN, 0))
	var foot := _joint(knee, rig, side + "Foot", Vector3(0, -SHIN_LEN, 0))
	var r: float = _d["thigh_r"]
	var outfit: String = a.outfit
	var dress: bool = outfit == "cocktail"
	var tacc := MeshKit.Acc.new()
	var tprof := [[0.03, r * 1.0, r * 1.0, 0, 0], [-0.1, r * 1.0, r * 0.98, 0, 0], [-0.25, r * 0.82, r * 0.84, 0, 0], [-0.43, r * 0.62, r * 0.66, 0, 0]]
	tacc.add("skin", MeshKit.loft(tprof, 18, true, false))
	if dress:
		var dp := [[0.03, r * 1.0 + 0.03, r * 1.0 + 0.03, 0, 0], [-0.1, r * 1.0 + 0.026, r * 0.98 + 0.026, 0, 0], [-0.23, r * 0.84 + 0.02, r * 0.86 + 0.02, 0, 0], [-0.3, r * 0.78 + 0.016, r * 0.8 + 0.016, 0, 0]]
		var dacc := MeshKit.Acc.new()
		dacc.add("cloth", MeshKit.loft(dp, 20, false, false))
		var hem: Array = []
		for k in 25:
			var t := TAU * k / 24
			hem.append(Vector3(cos(t) * (r * 0.78 + 0.016), -0.3, sin(t) * (r * 0.8 + 0.016)))
		dacc.add("satin", MeshKit.tube(hem, [0.0035], 6, false))
		rig.seat_only.append(_add_mesh(thigh, "ThighDress", dacc))
		if side == "Left":
			rig.stand_only.append(_add_mesh(hips, "StandSkirt", _stand_skirt_acc()))
	else:
		var tp: Array = []
		for p in tprof:
			tp.append([p[0], p[1] + 0.009, p[2] + 0.009, 0, 0])
		tp[0][0] = 0.05
		tp[tp.size() - 1][0] = -0.435
		tacc.add("trouser", MeshKit.loft(tp, 20, false, false))
		tacc.add("trouser", MeshKit.sphere(Vector3(0, -THIGH_LEN, 0), Vector3(r * 0.62 + 0.009, 0.03, r * 0.66 + 0.009), 14, 8))
	_add_mesh(thigh, "ThighMesh", tacc)
	var sacc := MeshKit.Acc.new()
	var kr := r * 0.62
	var sprof := [[0.0, kr, kr * 1.05, 0, 0], [-0.1, kr * 0.96, kr * 1.02, 0, 0.004], [-0.25, kr * 0.74, kr * 0.8, 0, 0.0], [-0.36, kr * 0.56, kr * 0.58, 0, 0], [-0.42, kr * 0.5, kr * 0.5, 0, 0]]
	sacc.add("skin", MeshKit.loft(sprof, 16, false, false))
	if not dress:
		var sp: Array = []
		for p in sprof:
			sp.append([p[0], p[1] + 0.0085, p[2] + 0.0085, 0, p[4]])
		sp[sp.size() - 1][0] = -0.405
		sacc.add("trouser", MeshKit.loft(sp, 18, false, true))
	_add_mesh(knee, "ShinMesh", sacc)
	var facc := MeshKit.Acc.new()
	var heel: float = 0.0
	var tilt := Basis.IDENTITY
	if dress:
		tilt = Basis(Vector3.RIGHT, 0.32)
		heel = 1.0
	var mir := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO) if sg < 0.0 else Transform3D.IDENTITY
	var shoe_xf := Transform3D(tilt, Vector3(0, 0.0, 0.0))
	facc.add("skin", MeshKit.sphere(Vector3(0, -0.012, 0), Vector3(0.036, 0.04, 0.038), 14, 8), mir)
	facc.add("shoe", MeshKit.sphere(Vector3(0, -0.046, -0.058), Vector3(0.044, 0.033, 0.125), 20, 12), shoe_xf * mir)
	facc.add("shoe", MeshKit.sphere(Vector3(0, -0.04, 0.028), Vector3(0.041, 0.04, 0.052), 16, 10), shoe_xf * mir)
	if dress:
		facc.add("shoe", MeshKit.tube([Vector3(0, -0.045, 0.062), Vector3(0, -0.12, 0.066)], [0.011, 0.005], 8, true), mir)
	_add_mesh(foot, "FootMesh", facc)
