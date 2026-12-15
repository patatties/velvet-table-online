extends RefCounted
## Meetbank voor handen (gebruikt door test_hands.gd en tests/drivers/hands_measure.gd). Meet aan het echte skelet en de
## echte huidpunten van een personage, los van hoe avatar_actor.gd het doet:
##   sprong - pols verplaatst in een beeld verder dan een hand in rust kan (of draait in een beeld verder dan 30 graden)
##   diep   - hoe ver het laagste huidpunt van de hand onder vilt of leren rand zit
##   fiches - huidpunten van de hand binnen een fichekolom
##   hoog   - hoe ver een rustende hand boven het blad zweeft (laagste huidpunt)
##   mouw   - vingers van de ene hand in de onderarm van de andere
##   vingers - vingers van beide handen door elkaar
## Andere lichamen (MetaHuman): de botnamen gaan via rig._bn() als die er is.

const Dims = preload("res://game/table_dims.gd")
const JUMP := 0.06          # m per beeld (bij 60 beelden/s: 3,6 m/s)
const TURN := 0.52          # rad per beeld (30 graden)

var a                       # AvatarActor
var skel: Skeleton3D
var pts: Array = []         # [kant, [[bot, gewicht, punt in botruimte], ...]]
var _prev := {}
var res := {"frames": 0, "sprong": 0, "sprong_max": 0.0, "draai": 0, "draai_max": 0.0, "n": 0, "diep": 0, "diep_som": 0.0,
	"diep_max": 0.0, "hoog_n": 0, "hoog_som": 0.0, "hoog_max": 0.0, "fiches": 0, "mouw": 0, "mouw_n": 0, "vingers": 0}

func bn(n: String) -> String:
	return a.rig._bn(n) if a.rig.has_method("_bn") else n

func setup(actor) -> void:
	a = actor
	skel = a.rig.skel
	var side_of := {}
	for s in ["R", "L"]:
		var names := ["Bip01 %s Hand" % s]
		for f in 5:
			for k in ["", "1", "2"]:
				names.append("Bip01 %s Finger%d%s" % [s, f, k])
		for nm in names:
			var b := skel.find_bone(bn(nm))
			if b >= 0:
				side_of[b] = s
	for mi in a.avatar.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or mi.mesh == null:
			continue
		var binds: Array = []
		for b in mi.skin.get_bind_count():
			var bi: int = mi.skin.get_bind_bone(b)
			if String(mi.skin.get_bind_name(b)) != "":
				bi = skel.find_bone(mi.skin.get_bind_name(b))
			binds.append([bi, mi.skin.get_bind_pose(b)])
		for s in mi.mesh.get_surface_count():
			var ar: Array = mi.mesh.surface_get_arrays(s)
			if ar[Mesh.ARRAY_BONES] == null:
				continue
			var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
			var per: int = ar[Mesh.ARRAY_BONES].size() / vs.size()
			for n in range(0, vs.size(), 3):
				var best := 0.0
				var side := ""
				var l: Array = []
				for q in per:
					var w: float = ar[Mesh.ARRAY_WEIGHTS][n * per + q]
					if w < 0.02:
						continue
					var bd: Array = binds[ar[Mesh.ARRAY_BONES][n * per + q]]
					l.append([bd[0], w, bd[1] * vs[n]])
					if w > best:
						best = w
						side = side_of.get(bd[0], "")
				if side != "":
					pts.append([side, l])

## Huidpunten van de handen in avatar-ruimte: {"R": [...], "L": [...]}.
func skin_points() -> Dictionary:
	var base: Transform3D = a.rig._root_to_sk.affine_inverse()
	var xf: Array = []
	for b in skel.get_bone_count():
		xf.append(base * a.rig._sg[b])
	var out := {"R": [], "L": []}
	for e in pts:
		var p := Vector3.ZERO
		var w := 0.0
		for x in e[1]:
			p += (xf[x[0]] * x[2]) * x[1]
			w += x[1]
		out[e[0]].append(p / w)
	return out

## Per beeld: sprongen. Aanroepen na _update en sync.
func frame() -> void:
	res["frames"] += 1
	for s in ["R", "L"]:
		var x: Transform3D = a.local_xf(a.rig.bone("RightHand" if s == "R" else "LeftHand"))
		var q := x.basis.orthonormalized().get_rotation_quaternion()
		if _prev.has(s):
			var d: float = x.origin.distance_to(_prev[s][0])
			var an: float = q.angle_to(_prev[s][1])
			res["sprong_max"] = maxf(res["sprong_max"], d)
			res["draai_max"] = maxf(res["draai_max"], an)
			if d > JUMP:
				res["sprong"] += 1
			if an > TURN:
				res["draai"] += 1
		_prev[s] = [x.origin, q]

## Doorsnijdingen nu. `cols`: fichekolommen [[x, z, bovenkant], ...] in avatar-ruimte. Geeft {"R": diepte, "L": diepte}.
func contacts(cols: Array = []) -> Dictionary:
	var sp := skin_points()
	var deep := {"R": 0.0, "L": 0.0}
	for s in ["R", "L"]:
		var over := false
		var chip := 0
		var gap := 9.0
		for p in sp[s]:
			var surf: float = a.table_surface(p.x, -p.z)
			if surf > 0.0:
				gap = minf(gap, p.y - surf)
			# alleen wat echt in het blad of de rand zit (een hand op schoot hangt onder de tafel)
			if surf > 0.0 and p.y > Dims.TABLE_UNDER + 0.02:
				over = true
				deep[s] = maxf(deep[s], surf - p.y)
			for c in cols:
				if p.y < c[2] - 0.001 and p.y > Dims.TOP_Y and Vector2(p.x - c[0], p.z - c[1]).length() < Dims.CHIP_R - 0.002:
					chip += 1
					break
		# echt in rust (geen opname, geen gebaar): dan ligt de hand ergens op, hij zweeft niet
		if gap < 9.0 and a._rest_w > 0.95 and maxf(a.gw_r, a.gw_l) < 0.01 and maxf(a.guard.park["R"], a.guard.park["L"]) < 0.01:
			res["hoog_n"] += 1
			res["hoog_som"] += maxf(gap, 0.0)
			res["hoog_max"] = maxf(res["hoog_max"], gap)
		if over:
			res["n"] += 1
			res["diep_som"] += deep[s]
			res["diep_max"] = maxf(res["diep_max"], deep[s])
			if deep[s] > 0.01:
				res["diep"] += 1
		if chip >= 3:
			res["fiches"] += 1
	if finger_gap() < 0.009:
		res["vingers"] += 1
	return deep

func _bone(n: String) -> Vector3:
	return a.rig.bone_root_pos(n)

func _segs(s: String) -> Array:
	var out: Array = []
	var h := _bone("Bip01 %s Hand" % s)
	for f in range(1, 5):
		var p0 := _bone("Bip01 %s Finger%d" % [s, f])
		var p1 := _bone("Bip01 %s Finger%d1" % [s, f])
		var p2 := _bone("Bip01 %s Finger%d2" % [s, f])
		out.append_array([[h, p0], [p0, p1], [p1, p2 + (p2 - p1) * 0.7]])
	return out

static func seg_dist(x: Array, y: Array) -> float:
	var r := Geometry3D.get_closest_points_between_segments(x[0], x[1], y[0], y[1])
	return r[0].distance_to(r[1])

## Kleinste afstand tussen vingers (hartlijnen) van de twee handen.
func finger_gap() -> float:
	if _bone("Bip01 R Hand").distance_to(_bone("Bip01 L Hand")) > 0.4:
		return 9.0
	var m := 9.0
	var l := _segs("L")
	for x in _segs("R"):
		for y in l:
			m = minf(m, seg_dist(x, y))
	return m

## Kleinste afstand van de vingers van `s` tot de onderarm van de andere kant (hartlijnen).
func sleeve_gap(s: String) -> float:
	var o := "L" if s == "R" else "R"
	var h := _bone("Bip01 %s Hand" % o)
	var fore := [_bone("Bip01 %s Forearm" % o), h]
	var m := 9.0
	for x in _segs(s):
		m = minf(m, seg_dist(x, fore))
	return m

func sleeve(s: String) -> void:
	res["mouw_n"] += 1
	if sleeve_gap(s) < 0.035:
		res["mouw"] += 1
