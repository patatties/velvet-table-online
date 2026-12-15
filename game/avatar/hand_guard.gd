extends RefCounted
## HandGuard: de laatste controle op de handen van een zittend personage, tussen "waar wil de hand heen" (mocap, rust of
## gebaar, zie AvatarActor._solve_arm_mocap) en de botten. Werkt op maten van de rig (proxy-handen en vingerbotten), dus
## voor elk lichaam met de RocketboxRig-interface, ook een MetaHuman.
##   route()    geen sprongen: een hand die van schoot naar tafel gaat (of terug) loopt om de leren rand heen, met een
##              begrensde snelheid. Een doel dat gewoon beweegt wordt exact gevolgd, dus gebaren worden niet trager.
##   turn()     idem voor de draaiing: nooit in een beeld omklappen.
##   clear()    vingers uit het vilt en de rand: de hand kantelt iets op, en komt zo nodig omhoog.
##   aside()    een hand die niets met de fiches doet ligt ernaast, niet erin; rustende handen niet door elkaar.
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
const PALM_REACH := 0.1        # tot hier (m van de pols) is het de hand, verder zijn het de vingers

var a                          # AvatarActor
var chips_ok := false          # dit gebaar pakt fiches: de hand mag bij de stapel
var tempo := 1.0               # speltempo (dealer): grens voor de handsnelheid loopt mee
var park := {"R": 0.0, "L": 0.0}
var _idx := {}                 # kant -> botindexen van duim en vingers, 3 per vinger
var _pts := {"R": [], "L": []} # kant -> punten van de hand in handruimte (vorig beeld): vingers, dan handpalm
var _palm := {}                # kant -> huidpunten van de handpalm in handruimte (vast)
var _fin := {}                 # kant -> handstand na clear(), vorig beeld
var _fin_n := 0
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

## Begin van een beeld: vingerpunten van het vorige beeld lezen, parkeren en uit elkaar houden bijwerken.
func begin(dt: float) -> void:
	var rig = a.rig
	for s in ["R", "L"]:
		var other: float = a.gw_l if s == "R" else a.gw_r
		var own: float = a.gw_r if s == "R" else a.gw_l
		var want := 1.0 if a.seated and other > 0.02 and own < 0.02 and a.rest_kind != "lap" else 0.0
		park[s] = move_toward(park[s], want, dt * (5.0 if want > 0.5 else 1.4))
		if not _idx.has(s):
			_idx[s] = PackedInt32Array()
			if rig.has_method("bone_root_pos"):
				for f in 5:
					for k in ["", "1", "2"]:
						_idx[s].append(rig._bi("Bip01 %s Finger%d%s" % [s, f, k]))
		if _idx[s].is_empty() or _idx[s].has(-1) or rig._sg[_idx[s][0]] == null or not _fin.has(s):
			_pts[s] = [Vector3(0, -a.HAND_LEN * 0.55, 0), Vector3(0, -a.HAND_LEN, 0)]
			continue
		var back: Transform3D = rig._root_to_sk.affine_inverse()
		# handruimte van het vorige beeld: de stand die clear() gaf, op de plek waar het skelet de hand echt heeft
		var inv: Transform3D = Transform3D(_fin[s], rig.bone_root_pos("Bip01 %s Hand" % s)).affine_inverse() * back
		var l: Array = []
		for f in 5:
			var p0: Vector3 = inv * rig._sg[_idx[s][f * 3]].origin
			var p1: Vector3 = inv * rig._sg[_idx[s][f * 3 + 1]].origin
			var p2: Vector3 = inv * rig._sg[_idx[s][f * 3 + 2]].origin
			if f > 0:
				l.append(p0)
			l.append_array([p1, p2, p2 + (p2 - p1) * TIP])
		_fin_n += 1
		if not _palm.has(s) and _fin_n > 6:
			_palm[s] = _palm_points(s, inv)
		l.append_array(_palm.get(s, []))
		_pts[s] = l
	_update_sep(dt)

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
	var best: Array = []
	for d in dirs:
		best.append([-9.0, Vector3.ZERO])
	for mi in a.avatar.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or mi.mesh == null or not mi.visible:
			continue
		var bind := {}       # bindnummer -> huid naar handruimte, alleen voor de handpalm
		for b in mi.skin.get_bind_count():
			var nm := String(mi.skin.get_bind_name(b))
			var bi: int = skel.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(b)
			var up := bi
			while up >= 0 and up != hb:
				up = skel.get_bone_parent(up)
			if up == hb and not _idx[s].has(bi):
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

## Rustende handen die door elkaar steken rustig uit elkaar laten schuiven (en weer naar elkaar toe als het kan).
func _update_sep(dt: float) -> void:
	var near := 9.0
	var two := minf(a.gw_r, a.gw_l) > 0.3       # gebaar met beide handen (kaarten kijken, all-in, harken)
	if (two or maxf(a.gw_r, a.gw_l) < 0.02) and _pos.has("R") and _pos.has("L") and (_pos["R"] as Vector3).distance_to(_pos["L"]) < 0.3:
		var l: Array = []
		for p in _pts["L"]:
			l.append(_pos["L"] + (_rot["L"] as Quaternion) * p)
		for p in _pts["R"]:
			var w: Vector3 = _pos["R"] + (_rot["R"] as Quaternion) * p
			for q in l:
				near = minf(near, w.distance_squared_to(q))
		near = sqrt(near)
	if near < 0.032:
		_sep = minf(_sep + dt * (0.4 if two else 0.2), maxf(_sep, 0.07) if two else 0.16)
	elif near > 0.042:
		_sep = maxf(_sep - dt * 0.03, 0.0)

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
	var sg := -1.0 if side == "L" else 1.0
	p.x += sg * _sep * 0.5 * (1.0 - ws * (1.0 - smoothstep(0.0, 0.3, minf(a.gw_r, a.gw_l))))
	var k := 1.0 - ws if chips_ok else 1.0
	if k <= 0.0 or a.stack_cols.is_empty() or not _rot.has(side):
		return p
	var q: Quaternion = _rot[side]
	var left := 0.0
	var right := 0.0
	var m := Dims.CHIP_R + SKIN
	# eerst grof: alleen punten boven het vak waar de kolommen staan
	var x0 := 9.0
	var x1 := -9.0
	var z0 := 9.0
	var z1 := -9.0
	for c in a.stack_cols:
		x0 = minf(x0, c[0] - 0.09)
		x1 = maxf(x1, c[0] + 0.09)
		z0 = minf(z0, c[1] - m)
		z1 = maxf(z1, c[1] + m)
	var cand: Array = []
	for lp in _pts[side]:
		var w0: Vector3 = p + q * lp
		if w0.x > x0 and w0.x < x1 and w0.z > z0 and w0.z < z1:
			cand.append(w0)
	if cand.is_empty():
		return p
	for c in a.stack_cols:
		for w in cand:
			if w.y > c[2] + SKIN or w.y < Dims.TOP_Y - 0.03 or absf(w.z - c[1]) > m or absf(w.x - c[0]) > 0.09:
				continue
			left = maxf(left, w.x - c[0] + m)
			right = maxf(right, c[0] - w.x + m)
	if left <= 0.0 or right <= 0.0:
		return p
	if minf(left, right) < (left if _side[side] < 0.0 else right) - 0.03:
		_side[side] = -1.0 if left < right else 1.0
	p.x += _side[side] * minf(left if _side[side] < 0.0 else right, 0.14) * k
	return p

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

## Hoe diep punt `w` in de tafel zit (m, omhoog te verhelpen). Loopt vanaf de voorkant van de rand geleidelijk op.
func _depth(w: Vector3) -> float:
	var d := -w.z
	var surf: float = a.table_surface(w.x, d)
	if surf < 0.0:
		return 0.0
	return minf(surf + SKIN - w.y, (d - a.rim_at(w.x) + Dims.RAIL_R) * 4.0)

## Correctie `i` van clear() rustig laten meelopen: een vinger die net het blad raakt geeft anders zelf een sprong.
func _ease(side: String, i: int, want: float, up: float, down: float, dt: float) -> float:
	var v: float = _fix[side][i]
	_fix[side][i] = move_toward(v, want, (up if want > v else down) * dt)
	return _fix[side][i]

## Vingers uit het tafelblad: [nieuwe pols, nieuwe handstand].
func clear(side: String, p: Vector3, b: Basis, dt: float) -> Array:
	var r := _clear(side, p, b, dt)
	_fin[side] = (r[1] as Basis).orthonormalized()
	return r

func _clear(side: String, p: Vector3, b: Basis, dt: float) -> Array:
	if not a.seated:
		return [p, b]
	var front: float = a.rim_at(p.x) - Dims.RAIL_R
	# hand lager dan het blad: vingers niet van onderen in de rand steken, dan ligt de hand iets dichter bij het lichaam
	var low := 1.0 - smoothstep(0.72, 0.80, p.y)
	var back := 0.0
	if low > 0.0:
		for lp in _pts[side]:
			var w: Vector3 = p + b * lp
			back = maxf(back, (-w.z + SKIN - (a.rim_at(w.x) - Dims.RAIL_R)) * smoothstep(Dims.TABLE_UNDER - 0.03, Dims.TABLE_UNDER, w.y))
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
	if f.length() > 0.2:
		f = f.normalized()
		for lp in _pts[side]:
			var r0: Vector3 = b * lp
			if r0.dot(f) <= PALM_REACH and p.y + r0.y < RAIL_HI:
				lift = maxf(lift, _depth(p + r0))
		lift = minf(lift, LIFT_MAX)
		p.y += lift * k
		for lp in _pts[side]:
			var r: Vector3 = b * lp
			var reach := r.dot(f)
			if reach > PALM_REACH and p.y + r.y < RAIL_HI:
				tilt = maxf(tilt, _depth(p + r) / reach)
		tilt = _ease(side, 1, minf(tilt, TILT_MAX) * k, 6.0, 2.0, dt)
		if tilt > 0.0:
			b = Basis(f.cross(Vector3.UP).normalized(), tilt) * b
	var more := 0.0
	for lp in _pts[side]:
		var r2: Vector3 = b * lp
		if p.y + r2.y < RAIL_HI:
			more = maxf(more, _depth(p + r2))
	p.y += _ease(side, 2, minf(lift + more, LIFT_MAX) * k, 1.0, 0.4, dt) - lift * k
	return [p, b]
