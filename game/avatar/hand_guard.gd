extends RefCounted
## HandGuard: de laatste controle op de handen van een zittend personage, tussen "waar wil de hand heen" (mocap, rust of
## gebaar, zie AvatarActor._solve_arm_mocap) en de botten. Werkt op maten van de rig (proxy-handen en vingerbotten), dus
## voor elk lichaam met de RocketboxRig-interface, ook een MetaHuman.
##   route()    geen sprongen: een hand die van schoot naar tafel gaat (of terug) loopt om de leren rand heen, met een
##              begrensde snelheid. Een doel dat gewoon beweegt wordt exact gevolgd, dus gebaren worden niet trager.
##   turn()     idem voor de draaiing: nooit in een beeld omklappen.
##   clear()    vingers uit het vilt en de rand: de hand kantelt iets op, en komt zo nodig omhoog.
##   elbow()    onderarm uit de leren rand: de elleboog draait zover naar buiten en omhoog als de rand vraagt.
##   raise_elbow()  onderarm over de rand, niet erdoor: de elleboog komt omhoog (alleen `fine`).
##   aside()    een hand die niets met de fiches doet ligt ernaast, niet erin; rustende handen niet door elkaar.
## Zuinig (zie tests/drivers/hands_cost.gd): wat niet beweegt wordt hergebruikt (STILL_*), een hand die nergens bij in de
## buurt is slaat de punten over, en buiten beeld wordt nog maar een op de OFF_EVERY beelden gerekend.
##   park       gewicht per kant: de vrije hand ligt opzij zolang de andere hand een gebaar maakt.

const Dims = preload("res://game/table_dims.gd")
const V_REST := 1.5            # m/s: hoogste snelheid waarmee een rustende hand een sprong van zijn doel inhaalt
const V_GESTURE := 3.5         # idem tijdens een gebaar (maal het speltempo)
const W_REST := 6.0            # rad/s
const W_GESTURE := 30.0
const SKIN := 0.011            # vingerbot tot huid (m)
const TIP := 0.8               # vingertop: zoveel maal het middenkootje voorbij het laatste gewricht
const FRONT := 0.04            # zo ver voor de rand gaat een hand omhoog of omlaag
const RAIL_HI := Dims.RAIL_Y + Dims.RAIL_R + SKIN      # hoger dan dit raakt niets de tafel
const TILT_MAX := 0.5
const LIFT_MAX := 0.08
const THICK_MAX := 0.009       # dikte van een vingerwortel bovenop SKIN
const DROP_MAX := 0.02         # `fine`: zoveel zakt een rustende hand die nog boven het blad zweeft
const AIR := 0.0015
const OPEN_MAX := 0.75         # `fine`: zoveel strekken rustende vingers die anders de hand omhoog zouden duwen
const STILL_P := 0.001         # minder bewogen dan dit (m, rad): vorige uitkomst geldt nog
const STILL_DOT := 0.999998    # idem als inproduct van de draaiingen (~0,004 rad)
const SLOW_P := 0.003          # langzame beweging: een op de zes beelden rekenen is genoeg
const SLOW_DOT := 0.99997
const OFF_EVERY := 8
const OFF_R := 1.1             # straal rond een personage die buiten beeld moet vallen (m)
const PALM_REACH := 0.1        # tot hier (m van de pols) is het de hand, verder zijn het de vingers

var a                          # AvatarActor
var fine := false              # MetaHuman-lichaam: de handpalm rondom meten (de opnames draaien die hand verder) en vingers elk beeld
var chips_ok := false          # dit gebaar pakt fiches: de hand mag bij de stapel
var tempo := 1.0               # speltempo (dealer): grens voor de handsnelheid loopt mee
var raise := {"L": 0.0, "R": 0.0}          # `fine`: elleboog omhoog (0-1) zolang de onderarm anders door de rand gaat
var park := {"R": 0.0, "L": 0.0}
var _idx := {}                 # kant -> botindexen van duim en vingers (3 per vinger), dan de hand
var _pts := {"R": PackedVector3Array(), "L": PackedVector3Array()} # kant -> punten van de hand in handruimte (vorig beeld): vingers, dan handpalm
var _thick := {}               # kant -> per vingerpunt: zoveel dikker dan SKIN (m), alleen `fine`
var _skin_of := {}             # kant -> huidpunten, alleen tijdens het meten
var _palm := {}                # kant -> huidpunten van de handpalm in handruimte (vast)
var _fin := {}                 # kant -> handstand na clear(), vorig beeld
var _fin_n := 0
var _rad := {"R": 0.25, "L": 0.25}    # grootste afstand van een punt tot de pols
var _rev := {"R": 0, "L": 0}          # telt op als de vingers echt anders staan
var _n := 0                           # beeldteller
static var _made := 0
var _off := false                     # buiten beeld
var force_off := -1                   # voor tests: 0 = in beeld, 1 = buiten beeld
var _near := 9.0
var _sep_memo: Array = []             # [pols R, pols L, stand R, stand L, beeld]
var _box := PackedFloat32Array()      # vak om alle fichekolommen (x0, x1, z0, z1)
var _box_of: Array = []
var _cols := PackedVector3Array()     # dezelfde kolommen: x, hoogte + SKIN, z
var _aside_memo := {}
var _clear_memo := {}
var _pos := {}
var _goal := {}
var _rot := {}
var _rgoal := {}
var _mix := {}
var _side := {"R": -1.0, "L": -1.0}   # kant waarheen een hand van de fiches wijkt
var _sep := 0.0
var _fix := {"R": [0.0, 0.0, 0.0], "L": [0.0, 0.0, 0.0]}     # clear(): terugtrekken (m), kantelen (rad), optillen (m)

func _init(actor) -> void:
	a = actor
	_made += 1
	_n = _made * 3             # niet alle personages in hetzelfde beeld laten rekenen

# ------------------------------------------------------------------ aanroepen vanuit AvatarActor (met tijdmeting)

## Rekentijd meten (tests/drivers/hands_cost.gd): `cost` telt de microseconden van alle personages op.
static var timed := false
static var cost := 0

## Begin van een beeld.
func begin(dt: float) -> void:
	var t0 := Time.get_ticks_usec() if timed else 0
	_begin(dt)
	if timed:
		cost += Time.get_ticks_usec() - t0

## Polsdoel: naast de fiches, zonder sprong en om de rand heen.
func wrist(side: String, goal: Vector3, ws: float, dt: float) -> Vector3:
	var t0 := Time.get_ticks_usec() if timed else 0
	if a.contact != null:
		goal = a.contact.clamp_hand(side, goal, ws)      # contactlaag: buur/glas harde grenzen (WP3)
	var p := route(side, aside(side, goal, ws), ws, dt)
	if timed:
		cost += Time.get_ticks_usec() - t0
	return p

## Pols en handstand: niet omklappen, vingers uit het tafelblad. Geeft [pols, handstand].
func settle(side: String, p: Vector3, goal: Basis, ws: float, dt: float) -> Array:
	var t0 := Time.get_ticks_usec() if timed else 0
	var r := clear(side, p, turn(side, goal, ws, dt), dt)
	if timed:
		cost += Time.get_ticks_usec() - t0
	return r

## Richting voor de elleboog: `pole`, zo nodig zover gedraaid dat de onderarm boven de leren rand blijft.
func elbow(side: String, pole: Vector3, shoulder: Vector3, p: Vector3, dt: float) -> Vector3:
	var t0 := Time.get_ticks_usec() if timed else 0
	var out := _elbow(side, pole, shoulder, p, dt)
	if timed:
		cost += Time.get_ticks_usec() - t0
	return out

# ------------------------------------------------------------------

## Vingerpunten van het vorige beeld lezen, parkeren en uit elkaar houden bijwerken.
func _begin(dt: float) -> void:
	_n += 1
	_off = _out_of_view() if force_off < 0 else force_off == 1
	for s in ["R", "L"]:
		var other: float = a.gw_l if s == "R" else a.gw_r
		var own: float = a.gw_r if s == "R" else a.gw_l
		var want := 1.0 if other > 0.02 and own < 0.02 and a.seated and a.rest_kind != "lap" else 0.0
		if park[s] != want:
			park[s] = move_toward(park[s], want, dt * (5.0 if want > 0.5 else 1.4))
	# vingers bewegen traag: om de beurt, in rust elke hand een op de acht beelden (de eerste beelden steeds)
	if _fin_n < 16:
		_read_fingers("R")
		_read_fingers("L")
	else:
		var every := 16 if _off else (4 if maxf(a.gw_r, a.gw_l) > 0.02 else 8)
		var m := _n % every
		if fine and not _off and (a._rest_w < 0.99 or maxf(a.gw_r, a.gw_l) > 0.02):
			_read_fingers("L" if m == 0 else "R")      # en hieronder de andere kant
			m = every / 2 if m != 0 else 0
		if m == 0:
			_read_fingers("R")
		elif m == every / 2:
			_read_fingers("L")
	_update_sep(dt)

func _read_fingers(s: String) -> void:
	var rig = a.rig
	if not _idx.has(s):
		_idx[s] = PackedInt32Array()
		if rig.has_method("bone_root_pos"):
			for f in 5:
				for k in ["", "1", "2"]:
					_idx[s].append(rig._bi("Bip01 %s Finger%d%s" % [s, f, k]))
			_idx[s].append(rig._bi("Bip01 %s Hand" % s))
	var ix: PackedInt32Array = _idx[s]
	if ix.is_empty() or ix.has(-1) or rig._sg[ix[0]] == null or not _fin.has(s):
		_pts[s] = PackedVector3Array([Vector3(0, -a.HAND_LEN * 0.55, 0), Vector3(0, -a.HAND_LEN, 0)])
		return
	var back: Transform3D = rig._root_to_sk.affine_inverse()
	# handruimte van het vorige beeld: de stand die clear() gaf, op de plek waar het skelet de hand echt heeft
	var inv: Transform3D = Transform3D(_fin[s], back * (rig._sg[ix[15]] as Transform3D).origin).affine_inverse() * back
	var old: PackedVector3Array = _pts[s]
	var l := PackedVector3Array()
	var changed := old.size() < 19
	for f in 5:
		var p0: Vector3 = inv * rig._sg[ix[f * 3]].origin
		var p1: Vector3 = inv * rig._sg[ix[f * 3 + 1]].origin
		var p2: Vector3 = inv * rig._sg[ix[f * 3 + 2]].origin
		if f > 0:
			l.append(p0)
		l.append(p1)
		l.append(p2)
		l.append(p2 + (p2 - p1) * TIP)
		if not changed and old[l.size() - 1].distance_squared_to(l[l.size() - 1]) > STILL_P * STILL_P:
			changed = true
	_fin_n += 1
	if not _palm.has(s) and _fin_n > 6:
		if fine:
			_measure_fingers(s, inv, l)
		_palm[s] = PackedVector3Array(_palm_points(s, inv))
		changed = true
	if not changed:
		return
	l.append_array(_palm.get(s, PackedVector3Array()))
	var far := 0.0
	for p in l:
		far = maxf(far, p.length_squared())
	_rad[s] = sqrt(far)
	_rev[s] += 1
	_pts[s] = l

static var _planes: Array = []
static var _planes_at := -1

## Valt dit personage ruim buiten het beeld van de actieve camera?
func _out_of_view() -> bool:
	if not a.is_inside_tree():
		return false
	var fr := Engine.get_process_frames()
	if fr != _planes_at:
		_planes_at = fr
		var cam: Camera3D = a.get_viewport().get_camera_3d()
		_planes = cam.get_frustum() if cam != null else []
	if _planes.is_empty():
		return false
	var c: Vector3 = a.global_position + Vector3(0, 0.9, 0)
	for pl in _planes:
		if (pl as Plane).distance_to(c) > OFF_R:
			return true
	return false

## Handpalm en zijkanten van de hand uit het huidnet (elk lichaam is anders), in handruimte, SKIN naar binnen zodat ze net als
## de vingerbotten tellen. Alles wat aan de hand hangt en geen vinger is telt mee (bij MetaHuman de middenhand).
func _palm_points(s: String, inv: Transform3D) -> Array:
	var skel: Skeleton3D = a.rig.skel
	var hb: int = a.rig._bi("Bip01 %s Hand" % s)
	var down: Vector3 = a.hand_basis(s, Vector3.FORWARD, Vector3.DOWN).inverse() * Vector3.DOWN
	var ax := down.cross(Vector3.UP)
	# [richting, hiel van de hand (pols, manchet) of de voorkant]
	var dirs := [[down, true], [down + ax * 0.8, true], [down - ax * 0.8, true], [ax, true], [-ax, true],
		[down, false], [ax, false], [-ax, false]]
	if fine:          # rondom, in drie banden: pols, hiel, voorkant
		dirs = []
		for k in 12:
			var d := down.rotated(Vector3.UP, TAU * k / 12.0)
			dirs.append_array([[d, 0], [d, 1], [d, 2]])
	var best: Array = []
	for d in dirs:
		best.append([-9.0, Vector3.ZERO])
	if fine:
		for e in _hand_skin(s, inv):
			if e[0] != hb and _idx[s].has(e[0]):
				continue
			for p in e[1]:
				var band := 0 if p.y > 0.0 else (1 if p.y > -0.045 else 2)
				for k in range(band, dirs.size(), 3):
					var h: float = p.dot(dirs[k][0])
					if h > best[k][0]:
						best[k] = [h, p]
		_skin_of.erase(s)
	else:
		for mi in a.avatar.find_children("*", "MeshInstance3D", true, false):
			if mi.skin == null or mi.mesh == null or not (mi.visible or mi.has_meta("own_body")):
				continue
			var bind := {}       # bindnummer -> huid naar handruimte, alleen voor de handpalm
			for b in mi.skin.get_bind_count():
				var nm := String(mi.skin.get_bind_name(b))
				var bi: int = skel.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(b)
				var up := bi
				while up >= 0 and up != hb:
					up = skel.get_bone_parent(up)
				if up == hb and (bi == hb or not _idx[s].has(bi)):
					bind[b] = inv * a.rig._sg[bi] * mi.skin.get_bind_pose(b)
			if bind.is_empty():
				continue
			for sf in mi.mesh.get_surface_count():
				var ar: Array = mi.mesh.surface_get_arrays(sf)
				if ar[Mesh.ARRAY_BONES] == null:
					continue
				var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
				var per: int = ar[Mesh.ARRAY_BONES].size() / vs.size()
				for n in vs.size():
					for q in per:
						if ar[Mesh.ARRAY_WEIGHTS][n * per + q] > 0.34 and bind.has(ar[Mesh.ARRAY_BONES][n * per + q]):
							var p: Vector3 = bind[ar[Mesh.ARRAY_BONES][n * per + q]] * vs[n]
							for k in dirs.size():
								var h: float = p.dot(dirs[k][0])
								if h > best[k][0] and (p.y > -0.045) == dirs[k][1]:
									best[k] = [h, p]
	var out: Array = []
	for k in dirs.size():
		if best[k][0] > -9.0:
			out.append(best[k][1] - (dirs[k][0] as Vector3).normalized() * SKIN)
	return out

## Dikte van de vingers bij elk gewricht uit het huidnet: de vingerwortels van een MetaHuman zijn veel dikker dan SKIN.
func _measure_fingers(s: String, inv: Transform3D, pts: PackedVector3Array) -> void:
	var ix: PackedInt32Array = _idx[s]
	var ax: Vector3 = (a.hand_basis(s, Vector3.FORWARD, Vector3.DOWN).inverse() * Vector3.DOWN).cross(Vector3.UP)
	var most := PackedFloat32Array()
	most.resize(19)
	for e in _hand_skin(s, inv):
		var at: int = ix.find(e[0])
		if at < 0 or at >= 15:
			continue
		var f := at / 3
		var first: int = 0 if f == 0 else f * 4 - 1
		var last := first + (2 if f == 0 else 3)
		for p in e[1]:
			var near := first
			for k in range(first + 1, last + 1):
				if p.distance_squared_to(pts[k]) < p.distance_squared_to(pts[near]):
					near = k
			var dir := (pts[near + 1] - pts[near]) if near < last else (pts[near] - pts[near - 1])
			var r: Vector3 = p - pts[near]
			r -= dir * minf(r.dot(dir) / dir.length_squared(), 1.0)
			if f == 0 or r.dot(dir.cross(ax)) < -0.3 * r.length() * dir.length():      # de kant waarmee een vinger ligt
				most[near] = maxf(most[near], r.length() - SKIN)
	for i in 19:
		most[i] = minf(most[i], THICK_MAX)
	_thick[s] = most

## Huidpunten van een hand in handruimte, per bot: [[bot, punten], ...]. Welke punten van het net bij de hand horen is
## voor elke bouwvorm gelijk en wordt maar een keer uitgezocht (alle gewichten nalopen kost ~50 ms).
static var _skin_ix := {}
func _hand_skin(s: String, inv: Transform3D) -> Array:
	if _skin_of.has(s):
		return _skin_of[s]
	var skel: Skeleton3D = a.rig.skel
	var hb: int = a.rig._bi("Bip01 %s Hand" % s)
	var out := {}
	for mi in a.avatar.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or mi.mesh == null or not (mi.visible or mi.has_meta("own_body")) or mi.name == "Head":
			continue
		for sf in mi.mesh.get_surface_count():
			var key := "%s %s %d %d %s" % [a.avatar.get_meta("frame", ""), mi.name, sf, mi.mesh.surface_get_array_len(sf), s]
			if _skin_ix.has(key) and _skin_ix[key].is_empty():
				continue
			var ar: Array = mi.mesh.surface_get_arrays(sf)
			if not _skin_ix.has(key):
				_skin_ix[key] = _find_hand(mi, ar, hb)
			var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
			for b in _skin_ix[key]:
				var nm := String(mi.skin.get_bind_name(b))
				var bi: int = skel.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(b)
				var xf: Transform3D = inv * a.rig._sg[bi] * mi.skin.get_bind_pose(b)
				if not out.has(bi):
					out[bi] = PackedVector3Array()
				var l: PackedVector3Array = out[bi]
				for n in _skin_ix[key][b]:
					l.append(xf * vs[n])
				out[bi] = l
	_skin_of[s] = out.keys().map(func(k): return [k, out[k]])
	return _skin_of[s]

## Bindnummer -> punten van dit net die vooral aan dat bot van de hand hangen.
func _find_hand(mi: MeshInstance3D, ar: Array, hb: int) -> Dictionary:
	var out := {}
	if ar[Mesh.ARRAY_BONES] == null:
		return out
	var skel: Skeleton3D = a.rig.skel
	var mine := {}
	for b in mi.skin.get_bind_count():
		var nm := String(mi.skin.get_bind_name(b))
		var up: int = skel.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(b)
		while up >= 0 and up != hb:
			up = skel.get_bone_parent(up)
		if up == hb:
			mine[b] = true
	if mine.is_empty():
		return out
	var bo: PackedInt32Array = ar[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = ar[Mesh.ARRAY_WEIGHTS]
	var count: int = ar[Mesh.ARRAY_VERTEX].size()
	var per := bo.size() / count
	for n in count:
		for q in per:
			if we[n * per + q] > 0.3 and mine.has(bo[n * per + q]):
				if not out.has(bo[n * per + q]):
					out[bo[n * per + q]] = PackedInt32Array()
				out[bo[n * per + q]].append(n)
	return out

## Punten van een hand t.o.v. de pols in avatar-richtingen; een dik gewricht telt zoveel lager.
func _rel(side: String, b: Basis) -> PackedVector3Array:
	var rel: PackedVector3Array = Transform3D(b, Vector3.ZERO) * (_pts[side] as PackedVector3Array)
	if _thick.has(side) and rel.size() >= 19:
		var t: PackedFloat32Array = _thick[side]
		for i in 19:
			rel[i].y -= t[i]
	return rel

## Rustende handen die door elkaar steken rustig uit elkaar laten schuiven (en weer naar elkaar toe als het kan).
func _update_sep(dt: float) -> void:
	var two := minf(a.gw_r, a.gw_l) > 0.3       # gebaar met beide handen (kaarten kijken, all-in, harken)
	if not (two or maxf(a.gw_r, a.gw_l) < 0.02) or not _pos.has("R") or not _pos.has("L"):
		_near = 9.0
	else:
		_near = _hand_gap()
	if _near < 0.032:
		_sep = minf(_sep + dt * (0.4 if two else 0.2), maxf(_sep, 0.07) if two else 0.16)
	elif _near > 0.042:
		_sep = maxf(_sep - dt * 0.03, 0.0)

## Kleinste afstand tussen de punten van beide handen (boven 0,042 m niet precies: 9).
func _hand_gap() -> float:
	var pr: Vector3 = _pos["R"]
	var pl: Vector3 = _pos["L"]
	if pr.distance_to(pl) >= 0.3:
		return 9.0
	var qr: Quaternion = _rot["R"]
	var ql: Quaternion = _rot["L"]
	if not _sep_memo.is_empty():
		var age: int = _n - _sep_memo[4]
		if age < (OFF_EVERY if _off else 6):
			return _near
		if age < 30 and (pr - pl).distance_squared_to(_sep_memo[0]) < 1.0e-6 and absf(qr.dot(_sep_memo[1])) > STILL_DOT \
				and absf(ql.dot(_sep_memo[2])) > STILL_DOT and _sep_memo[3] == _rev["R"] + _rev["L"]:
			return _near
	_sep_memo = [pr - pl, qr, ql, _rev["R"] + _rev["L"], _n]
	var wl: PackedVector3Array = Transform3D(Basis(ql), pl) * (_pts["L"] as PackedVector3Array)
	var wr: PackedVector3Array = Transform3D(Basis(qr), pr) * (_pts["R"] as PackedVector3Array)
	# alleen wat in elkaars vak (plus marge) ligt
	var bl := AABB(wl[0], Vector3.ZERO)
	for p in wl:
		bl = bl.expand(p)
	bl = bl.grow(0.042)
	var cr := PackedVector3Array()
	for p in wr:
		if bl.has_point(p):
			cr.append(p)
	if cr.is_empty():
		return 9.0
	var br := AABB(cr[0], Vector3.ZERO)
	for p in cr:
		br = br.expand(p)
	br = br.grow(0.042)
	var near := 81.0
	for p in wl:
		if br.has_point(p):
			for q in cr:
				near = minf(near, p.distance_squared_to(q))
	return sqrt(near)

## Twee draaiingen mengen zonder halverwege van draairichting te wisselen (de kortste weg klapt om bij ~180 graden).
func mix(key: String, qa: Quaternion, qb: Quaternion, w: float) -> Quaternion:
	if w <= 0.001 or w >= 0.999 or not _mix.has(key):
		if qa.dot(qb) < 0.0:
			qb = -qb
	else:
		var pr: Array = _mix[key]
		if qa.dot(pr[0]) < 0.0:
			qa = -qa
		if qb.dot(pr[1]) < 0.0:
			qb = -qb
	_mix[key] = [qa, qb]
	return (qa.slerpni(qb, w) if absf(qa.dot(qb)) < 0.9995 else qa.slerp(qb, w)).normalized()

## Uitwijken (voor route()): naast de eigen fiches, en rustende handen naast elkaar. `ws`: gewicht van het gebaar.
func aside(side: String, p: Vector3, ws: float) -> Vector3:
	if _sep > 0.0:
		p.x += (-0.5 if side == "L" else 0.5) * _sep * (1.0 - ws * (1.0 - smoothstep(0.0, 0.3, minf(a.gw_r, a.gw_l))))
	var k := 1.0 - ws if chips_ok else 1.0
	if k <= 0.0 or a.stack_cols.is_empty() or not _rot.has(side):
		return p
	# eerst grof: alleen een hand die bij het vak komt waar de kolommen staan
	if not is_same(_box_of, a.stack_cols):
		_set_box()
	var rad: float = _rad[side]
	if p.x + rad < _box[0] or p.x - rad > _box[1] or p.z + rad < _box[2] or p.z - rad > _box[3] or p.y - rad > _box[4]:
		return p
	var q: Quaternion = _rot[side]
	var me: Array = _aside_memo.get(side, [])
	if not me.is_empty() and is_same(me[4], a.stack_cols) and _fresh(me, side, p, q):
		p.x += me[3] * k
		return p
	var dx := _aside_x(side, p, q)
	_aside_memo[side] = [p, q, _rev[side], dx, a.stack_cols, _n]
	p.x += dx * k
	return p

## Geldt een bewaarde uitkomst [pols, stand, vingerversie, .., .., beeld] nog?
func _fresh(me: Array, side: String, p: Vector3, q: Quaternion) -> bool:
	var age: int = _n - me[5]
	if _off:
		return age < OFF_EVERY
	var d := p.distance_squared_to(me[0])
	var t := absf(q.dot(me[1]))
	if age < 6:
		return d < SLOW_P * SLOW_P and t > SLOW_DOT
	return d < STILL_P * STILL_P and t > STILL_DOT and me[2] == _rev[side]

func _set_box() -> void:
	_box_of = a.stack_cols
	var m := Dims.CHIP_R + SKIN
	_box = PackedFloat32Array([9.0, -9.0, 9.0, -9.0, 0.0])
	_cols.clear()
	for c in _box_of:
		_cols.append(Vector3(c[0], c[2] + SKIN, c[1]))
		_box[0] = minf(_box[0], c[0] - 0.09)
		_box[1] = maxf(_box[1], c[0] + 0.09)
		_box[2] = minf(_box[2], c[1] - m)
		_box[3] = maxf(_box[3], c[1] + m)
		_box[4] = maxf(_box[4], c[2] + SKIN)

func _aside_x(side: String, p: Vector3, q: Quaternion) -> float:
	var m := Dims.CHIP_R + SKIN
	var left := 0.0
	var right := 0.0
	var wp: PackedVector3Array = Transform3D(Basis(q), p) * (_pts[side] as PackedVector3Array)
	var hb := AABB(wp[0], Vector3.ZERO)
	for w in wp:
		hb = hb.expand(w)
	var x0 := hb.position.x - 0.09
	var x1 := hb.end.x + 0.09
	var z0 := hb.position.z - m
	var z1 := hb.end.z + m
	for c in _cols:
		if c.x < x0 or c.x > x1 or c.z < z0 or c.z > z1 or c.y < hb.position.y:
			continue
		var cx := c.x
		var cz := c.z
		for w in wp:
			if absf(w.z - cz) > m or w.y > c.y or absf(w.x - cx) > 0.09 or w.y < Dims.TOP_Y - 0.03:
				continue
			left = maxf(left, w.x - cx + m)
			right = maxf(right, cx - w.x + m)
	if left <= 0.0 or right <= 0.0:
		return 0.0
	if minf(left, right) < (left if _side[side] < 0.0 else right) - 0.03:
		_side[side] = -1.0 if left < right else 1.0
	return _side[side] * minf(left if _side[side] < 0.0 else right, 0.14)

## Polsdoel volgen zonder sprong en om de tafelrand heen.
func route(side: String, goal: Vector3, ws: float, dt: float) -> Vector3:
	if not _pos.has(side) or not a.seated or dt <= 0.0:
		_pos[side] = goal
		_goal[side] = goal
		return goal
	var p: Vector3 = _pos[side]
	var tv: float = goal.distance_to(_goal[side]) / dt
	_goal[side] = goal
	var top: float = Dims.rail_top() + a.WRIST_CLEAR
	if p.y >= top and goal.y >= top:         # boven de rand: niets in de weg
		p = p.move_toward(goal, minf(tv + 0.25 + p.distance_to(goal) * 10.0, lerpf(V_REST, V_GESTURE, ws) * tempo) * dt)
		_pos[side] = p
		return p
	var front: float = a.rim_at(p.x) - Dims.RAIL_R - FRONT
	var aim := goal
	var rest := 0.0
	var p_low := p.y < top - 0.006
	var g_low := goal.y < top - 0.006
	if p_low and -p.z <= front + 0.012 and -goal.z > front + 0.012:
		aim = Vector3(lerpf(p.x, goal.x, 0.5), top + 0.01, -(front - 0.015))      # eerst omhoog, voor de rand langs
	elif g_low and -goal.z <= front + 0.012 and -p.z > front + 0.012:
		aim = Vector3(lerpf(p.x, goal.x, 0.5), maxf(p.y, top + 0.004), -(front - 0.01))   # eerst terug over de rand
	if aim != goal:
		rest = aim.distance_to(goal)
	var gap := p.distance_to(aim) + rest
	var step := minf(tv + 0.25 + gap * 10.0, lerpf(V_REST, V_GESTURE, ws) * tempo) * dt
	p = p.move_toward(aim, step)
	if aim == goal and -p.z > front + 0.012:
		# over de rand: nooit erdoorheen (behalve als het doel zelf lager ligt)
		var surf: float = a.table_surface(p.x, maxf(-p.z, a.rim_at(p.x) - Dims.RAIL_R))
		p.y = maxf(p.y, minf(surf + a.WRIST_CLEAR * 0.9, maxf(goal.y, surf + 0.02)))
	_pos[side] = p
	return p

const ARM_R := 0.036           # halve dikte van een onderarm met mouw (m)
const SWING_STEP := 0.12       # rad
const SWING_MAX := 1.6
var _swing := {"R": 0.0, "L": 0.0}       # elleboog zover naar buiten en omhoog gedraaid (rad)
var _swing_want := {"R": 0.0, "L": 0.0}

## De elleboog ligt op een cirkel om de lijn schouder-pols. Zoek vanaf `pole` de kleinste draai naar buiten waarbij de
## onderarm over de rand heen gaat, en loop daar rustig naartoe. Alleen armmaten en de rand: geldt voor elk skelet.
func _elbow(side: String, pole: Vector3, shoulder: Vector3, p: Vector3, dt: float) -> Vector3:
	var sw: float = _swing[side]
	var over: bool = a.seated and -p.z > a.rim_at(p.x) - Dims.RAIL_R and p.y > Dims.TOP_Y
	if not over and sw == 0.0:
		return pole
	# armen bewegen traag tegenover de beelden: in rust een op de acht beelden zoeken, en zonder draai niets rekenen
	var every := OFF_EVERY if _off or maxf(a.gw_r, a.gw_l) < 0.02 else 4
	var look := _n % every == (0 if side == "R" else every / 2) or dt <= 0.0
	if not look and sw == 0.0 and _swing_want[side] == 0.0:
		return pole
	var v := p - shoulder
	var l1: float = a.rig.dims["upper_len"]
	var l2: float = a.rig.dims["fore_len"]
	var dist := clampf(v.length(), 0.1, l1 + l2 - 0.002)
	var dir := v.normalized()
	var flat := (pole - dir * pole.dot(dir)).normalized()
	var axis := dir * (1.0 if (dir.cross(flat)).dot(Vector3(-1.0 if side == "L" else 1.0, 0.6, 0.0)) > 0.0 else -1.0)
	if look:
		var want := 0.0
		if over:
			var along := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
			var h := sqrt(maxf(l1 * l1 - along * along, 0.0))
			var best := 9.0
			var t := 0.0
			while t <= SWING_MAX:
				var d := _arm_depth(shoulder + dir * along + flat.rotated(axis, t) * h, p)
				if d < best - 0.001:
					best = d
					want = t
				if d <= 0.0:
					break
				t += SWING_STEP
		_swing_want[side] = want
	sw = _swing_want[side] if dt <= 0.0 else move_toward(sw, _swing_want[side], absf(_swing_want[side] - sw) * minf(dt * 7.0, 1.0) + 0.02 * dt)
	_swing[side] = sw
	return flat.rotated(axis, sw) if sw > 0.0 else pole

## Hoe diep de onderarm van elleboog `e` naar pols `p` in de leren rand steekt (m; <= 0: erboven).
func _arm_depth(e: Vector3, p: Vector3) -> float:
	var worst := -1.0
	for k in 5:
		var q := p.lerp(e, 0.08 + 0.2 * k)
		var u: float = -q.z - a.rim_at(q.x)
		if absf(u) < Dims.RAIL_R:
			worst = maxf(worst, Dims.RAIL_Y + Dims.RAIL_FLAT * sqrt(Dims.RAIL_R * Dims.RAIL_R - u * u) + ARM_R * (1.0 - 0.35 * (1.0 - 0.2 * k)) - q.y)
	return worst

## Handstand volgen zonder omklappen.
func turn(side: String, goal: Basis, ws: float, dt: float) -> Basis:
	var g := goal.orthonormalized().get_rotation_quaternion()
	if not _rot.has(side) or dt <= 0.0:
		_rot[side] = g
		_rgoal[side] = g
		return goal
	var q: Quaternion = _rot[side]
	var tv: float = g.angle_to(_rgoal[side]) / dt
	_rgoal[side] = g
	var ang := q.angle_to(g)
	var step := minf(tv + 0.8 + ang * 9.0, lerpf(W_REST, W_GESTURE, ws)) * dt
	q = g if ang <= step else q.slerp(g, step / ang).normalized()
	_rot[side] = q
	return Basis(q)

## Correctie `i` van clear() rustig laten meelopen: een vinger die net het blad raakt geeft anders zelf een sprong.
func _ease(side: String, i: int, want: float, up: float, down: float, dt: float) -> float:
	var l: Array = _fix[side]
	var v: float = l[i]
	if v != want:
		# ook buiten beeld rustig meelopen (2x tempo): geen sprong als de hand weer in beeld komt of de
		# correctie vervalt (de vorige snap gaf tot 8 cm teleport bij de nieuwe, bredere rand)
		l[i] = move_toward(v, want, (up if want > v else down) * dt * (2.0 if _off else 1.0))
		if l[i] != want:
			_busy = true
	return l[i]

var _busy := false             # een correctie loopt nog: niet hergebruiken

## Vingers uit het tafelblad: [nieuwe pols, nieuwe handstand].
func clear(side: String, p: Vector3, b: Basis, dt: float) -> Array:
	if not a.seated:
		_fin[side] = b
		return [p, b]
	var q: Quaternion = _rot[side]
	var me: Array = _clear_memo.get(side, [])
	if not me.is_empty() and _fresh(me, side, p, q):
		if me[4] != null:
			b = me[4] * b
		_fin[side] = b
		return [p + me[3], b]
	_busy = false
	_tilt = null
	var r := _clear(side, p, b, dt)
	_fin[side] = r[1]
	_clear_memo[side] = [] if _busy else [p, q, _rev[side], r[0] - p, _tilt, _n]
	return r

var _tilt = null               # draaiing die _clear() toevoegde (Basis) of null

func _clear(side: String, p: Vector3, b: Basis, dt: float) -> Array:
	var fix: Array = _fix[side]
	var rad: float = _rad[side]
	var rim: float = a.rim_at(p.x)
	var front := rim - Dims.RAIL_R
	var at_table := -p.z + rad > front - 0.05        # kan een vinger bij de tafel? (marge: de rand loopt rond)
	if (not at_table or p.y - rad > RAIL_HI) and fix[0] == 0.0 and fix[1] == 0.0 and fix[2] == 0.0:
		return [p, b]
	if fine and not _off:
		_open(side, p, b, rim, dt)
	# de rand bij deze hand als rechte lijn: scheelt een opzoeking per punt
	var slope: float = (a.rim_at(p.x + 0.1) - a.rim_at(p.x - 0.1)) * 5.0
	var rel := _rel(side, b)
	# hand lager dan het blad: vingers niet van onderen in de rand steken, dan ligt de hand iets dichter bij het lichaam
	var low := 1.0 - smoothstep(0.72, 0.80, p.y)
	var back := 0.0
	if low > 0.0 and at_table:
		for r in rel:
			var over := -p.z - r.z + SKIN - front - slope * r.x
			if over > back and p.y + r.y > Dims.TABLE_UNDER - 0.03:
				back = maxf(back, over * smoothstep(Dims.TABLE_UNDER - 0.03, Dims.TABLE_UNDER, p.y + r.y))
	p.z += _ease(side, 0, minf(back, 0.11) * low, 1.2, 0.6, dt)
	# een hand op schoot hangt onder de tafel: pas meedoen als hij naar boven komt
	var k := maxf(smoothstep(0.70, 0.79, p.y), smoothstep(front - 0.02, front + 0.02, -p.z))
	if k <= 0.0:
		_ease(side, 1, 0.0, 6.0, 2.0, dt)
		_ease(side, 2, 0.0, 1.0, 0.4, dt)
		return [p, b]
	var f: Vector3 = b * Vector3(0, -1, 0)
	f.y = 0.0
	var tilt := 0.0
	# eerst de hand zelf (palm, knokkels) omhoog, dan pas de vingers optillen: anders wijzen die van de tafel weg
	var lift := 0.0
	var top := LIFT_MAX * (1.6 if fine else 1.0)
	var u0 := -p.z - rim                               # afstand voorbij de middellijn van de rand, bij de pols
	if f.length() > 0.2:
		f = f.normalized()
		var fingers := PackedVector3Array()
		for r in rel:
			var u := u0 - r.z - slope * r.x
			if u < -Dims.RAIL_R or p.y + r.y >= RAIL_HI:
				continue
			if r.dot(f) <= PALM_REACH:
				lift = maxf(lift, _depth(u, p.y + r.y))
			else:
				fingers.append(r)
		lift = minf(lift, top)
		p.y += lift * k
		for r in fingers:
			if p.y + r.y < RAIL_HI:
				tilt = maxf(tilt, _depth(u0 - r.z - slope * r.x, p.y + r.y) / r.dot(f))
		tilt = _ease(side, 1, minf(tilt, TILT_MAX) * k, 6.0, 2.0, dt)
		if tilt > 0.0:
			_tilt = Basis(f.cross(Vector3.UP).normalized(), tilt)
			b = _tilt * b
			rel = _rel(side, b)
	var more := 0.0
	var rest: bool = fine and not _off and not (side == "R" and a.rest_kind == "fold") and a._rest_w > 0.95 and maxf(a.gw_r, a.gw_l) < 0.01 and lift <= 0.0 and tilt <= 0.0 and fix[1] <= 0.0
	if rest:
		# deze hand is rondom gemeten: laat hem echt op het blad rusten
		more = -DROP_MAX
		for r in rel:
			var u := u0 - r.z - slope * r.x
			if u > -Dims.RAIL_R:
				more = maxf(more, _depth(u, p.y + r.y) + AIR)
	for r in (rel if lift > 0.0 or tilt > 0.0 else PackedVector3Array()):        # anders raakt er niets
		if p.y + r.y < RAIL_HI:
			var u := u0 - r.z - slope * r.x
			if u > -Dims.RAIL_R:
				more = maxf(more, _depth(u, p.y + r.y))
	p.y += _ease(side, 2, minf(lift + more, top) * k, 2.0 if fine else 1.0, 0.4, dt) - lift * k
	return [p, b]

## Onderarm van elleboog `e` naar pols `w` niet door de leren rand: past `raise` aan voor het volgende beeld.
func raise_elbow(side: String, e: Vector3, w: Vector3, dt: float) -> void:
	var now: float = raise[side]
	if not a.seated or (_off and now == 0.0):
		return
	var deep := -1.0
	if maxf(e.y, w.y) > Dims.TABLE_UNDER:
		for k in 7:
			var p := e.lerp(w, k * 0.14)
			if p.y > Dims.TABLE_UNDER - 0.1:
				var h: float = a.table_surface(p.x, -p.z)
				if h >= 0.0:
					deep = maxf(deep, h + 0.034 - p.y)
	if deep > 0.0:
		now += minf(deep * 160.0, 12.0) * dt
	elif deep < -0.03:
		now -= 0.8 * dt
	raise[side] = clampf(now, 0.0, 1.0)

## Rustende vingers strekken of krommen rustig tot ze even hoog liggen als de handpalm: anders staat de hand als een klauw
## op zijn vingertoppen. Tijdens een gebaar geldt de houding van het gebaar.
func _open(side: String, p: Vector3, b: Basis, rim: float, dt: float) -> void:
	var now: float = a.rig.curl_open[side]
	var want := 0.0
	if maxf(a.gw_r, a.gw_l) < 0.01 and a._rest_w > 0.5 and p.y > Dims.TOP_Y - 0.02:
		var rel := _rel(side, b)
		var palm := -1.0
		var tips := -1.0
		for i in rel.size():
			var u: float = -p.z - rim - rel[i].z
			if u < -Dims.RAIL_R * 0.5:
				continue
			var d := _depth(u, p.y + rel[i].y)
			if i < 3 or (i < 19 and (i - 3) % 4 == 0):
				continue                       # duim en knokkels
			if i < 19:
				tips = maxf(tips, d)
			else:
				palm = maxf(palm, d)
		if tips <= -1.0 or palm <= -1.0:
			return
		var diff := tips - palm
		want = now if absf(diff) < 0.004 else clampf(now + diff * 12.0, 0.0, OPEN_MAX)
	if want != now:
		a.rig.curl_open[side] = move_toward(now, want, (1.2 if want > now else 2.0) * dt)
		_busy = true

## Hoe diep een punt op hoogte `y` in de tafel zit (m, omhoog te verhelpen), `u` m voorbij de middellijn van de rand.
## Loopt vanaf de voorkant van de rand geleidelijk op.
static func _depth(u: float, y: float) -> float:
	var surf := Dims.TOP_Y
	if u <= Dims.RAIL_R:
		surf = Dims.RAIL_Y + Dims.RAIL_FLAT * sqrt(maxf(Dims.RAIL_R * Dims.RAIL_R - u * u, 0.0))
	return minf(surf + SKIN - y, (u + Dims.RAIL_R) * 4.0)
