extends RefCounted
## HandGuard: houdt de handen van een zelfgemaakt personage (MetaHuman-lichaam) uit de tafel, de fiches en elkaar.
## Elke hand is een stel bollen (pols, muis van de hand, knokkels, vingerkootjes). Per beeld:
##   1. `lift()`: zoveel moet de pols omhoog zodat de handpalm nergens in zakt (AvatarActor lost de arm daarmee opnieuw op);
##   2. `part()`: zoveel moeten de polsen uit elkaar (naast elkaar) of moet rechts hoger (gevouwen handen);
##   3. `fingers()`: een vinger die in het vilt of een fiche zou prikken, strekt zich net genoeg (aangeroepen door de rig).
## Alles in de ruimte van de avatar-wortel. Alleen rekenwerk, geen natuurkunde-engine.

const SIDES := ["L", "R"]
const PALM_R := 0.017            # halve dikte van de hand bij de knokkels
const TIP_R := 0.0105
const SKIN := 0.0015             # zoveel lucht (of vilt) blijft er over
const UP_SPEED := 2.0            # m/s: zo snel gaat een hand omhoog voor een obstakel
const DOWN_SPEED := 0.3
const MAX_LIFT := 0.12
const SLEEVE := [[0.03, 0.036], [0.075, 0.042], [0.125, 0.046], [0.18, 0.05]]      # bollen langs de onderarm: [afstand tot de pols, straal]
const MAX_UNCURL := 1.35         # 1 = kaarsrechte vinger, daarboven iets achterover

var actor
var rig
var stacks: Array = []           # ChipStack-knopen (eigen stapel en inzet)
var hand_xf := {}                # zijde -> Transform3D van de hand van dit beeld
var lifts := {"L": 0.0, "R": 0.0}
var raise := {"L": 0.0, "R": 0.0}
var backs := {"L": 0.0, "R": 0.0}
var uncurl := {"L": [0.0, 0.0, 0.0, 0.0, 0.0], "R": [0.0, 0.0, 0.0, 0.0, 0.0]}
var _palm := {}                  # zijde -> [[punt, straal]] in handruimte
var _chain := {}                 # zijde -> per vinger [beginpunt, g0-bases, lokale stappen, rusthoeken]
var _pts := {"L": [], "R": []}   # alle bollen in handruimte, met de vingers zoals ze nu staan
var _extra := {"L": 0.0, "R": 0.0}   # wat de vingers niet zelf konden oplossen
var _cols: Array = []            # [x, z, bovenkant] per fichekolom
var _cols_key := ""
var _dt := 1.0 / 60.0

func setup(p_actor, p_rig) -> void:
	actor = p_actor
	rig = p_rig
	for s in SIDES:
		var hb: int = rig._bi("Bip01 %s Hand" % s)
		var g: Basis = rig._map[hb]["g0"]
		var sg := -1.0 if s == "R" else 1.0         # handpalmkant langs X
		var chains := []
		var palm := [[Vector3.ZERO, 0.031]]
		for f in 5:
			var xf := Transform3D(g, Vector3.ZERO)
			var org := []
			var bases := []
			for k in 3:
				var b: int = rig._bi("Bip01 %s Finger%d%s" % [s, f, "" if k == 0 else str(k)])
				# tussenbotten (middenhand) tellen mee
				var path := []
				var c := b
				var stop: int = hb if k == 0 else rig._bi("Bip01 %s Finger%d%s" % [s, f, "" if k == 1 else str(k - 1)])
				while c != stop:
					path.push_front(c)
					c = rig.skel.get_bone_parent(c)
				for q in path:
					xf = xf * rig.skel.get_bone_rest(q)
				org.append(xf.origin)
				bases.append(rig._map[b]["g0"])
			var d1: Vector3 = org[1] - org[0]
			var d2: Vector3 = org[2] - org[1]
			var tip: Vector3 = d2.normalized() * maxf(d2.length() * 0.82, 0.016)
			var a1 := atan2(sg * d1.x, -d1.y)
			var a2 := atan2(sg * d2.x, -d2.y)
			chains.append({"o": org[0], "d": [d1, d2, tip.rotated(Vector3.BACK, sg * 0.1)], "rest": [a1, a2, a2 + 0.1]})
			palm.append([org[0], PALM_R if f > 0 else 0.019])
		# muis van de hand, onder de pink en onder de duim
		palm.append([(org_mid(palm, 5) * 0.45) + Vector3(sg * 0.012, 0, 0), 0.026])
		palm.append([(palm[1][0] as Vector3).lerp(palm[2][0], 0.35) + Vector3(sg * 0.01, 0, 0), 0.026])
		_palm[s] = palm
		_chain[s] = chains
		_pts[s] = palm.duplicate()

static func org_mid(palm: Array, i: int) -> Vector3:
	return palm[i][0]

## Krommen van kootje k van vinger f (opgeteld), na de correctie voor de houding en het strekken. f: 1 = wijsvinger.
func angle(side: String, f: int, k: int, ang: float) -> float:
	var rest: float = _chain[side][f]["rest"][k]
	# de rusthand van een MetaHuman is al krommer dan die van Rocketbox, waarvoor de houdingen gemaakt zijn
	ang -= maxf(rest - [0.24, 0.43, 0.45][k], 0.0)
	var u: float = uncurl[side][f]
	return lerpf(ang, -rest, u) if u > 0.0 else ang

## Duim: hoek waarmee hij van de handpalm weg draait.
func thumb(side: String) -> float:
	return uncurl[side][0] * 0.75

func begin(dt: float) -> void:
	_dt = dt
	_update_cols()

func _update_cols() -> void:
	var key := ""
	for st in stacks:
		if is_instance_valid(st):
			key += "%d %s|" % [st.amount, st.position]
	if key == _cols_key:
		return
	_cols_key = key
	_cols = []
	if not actor.is_inside_tree():
		return
	var inv: Transform3D = actor.global_transform.affine_inverse()
	for st in stacks:
		if not is_instance_valid(st) or not st.is_inside_tree():
			continue
		var by := {}
		var xf: Transform3D = inv * st.global_transform
		for d in st._xfs:
			for x in st._xfs[d]:
				var p: Vector3 = xf * (x as Transform3D).origin
				var kk := Vector2i(roundi(p.x / 0.02), roundi(p.z / 0.02))
				if not by.has(kk) or by[kk].z < p.y:
					by[kk] = Vector3(p.x, p.z, p.y)
		for kk in by:
			_cols.append(by[kk] + Vector3(0, 0, 0.0017))

## Hoogte die het midden van een bol met straal r op (x, z) minstens moet hebben; -INF = daar is niets.
func floor_at(p: Vector3, r: float) -> float:
	var h: float = actor.table_surface(p.x, -p.z)
	if h < 0.0:
		return -INF
	return _over_chips(p, r, h + r + SKIN)

## Minstens boven de fichekolommen die onder of vlak naast de bol staan; h = wat er al nodig is.
func _over_chips(p: Vector3, r: float, h: float) -> float:
	for c in _cols:
		var dx: float = p.x - c.x
		var dz: float = p.z - c.y
		var d2 := dx * dx + dz * dz
		var out: float = 0.0195 + r
		if d2 < out * out:
			h = maxf(h, lerpf(maxf(h, actor.FELT_TOP), c.z + r + SKIN, 1.0 - smoothstep(out - 0.008, out, sqrt(d2))))
	return h

func _near(w: Vector3) -> bool:
	return w.y > actor.FELT_TOP - 0.02 and w.y < actor.FELT_TOP + 0.35 and -w.z > actor.rim_at(w.x) - 0.2

## Hoeveel de pols omhoog moet (gedempt in de tijd).
func lift(side: String, w: Vector3, b: Basis) -> float:
	var need := 0.0
	if _near(w):
		for e in _palm[side]:
			var p: Vector3 = w + b * (e[0] as Vector3)
			need = maxf(need, floor_at(p, e[1]) - p.y)
		# ook helemaal gestrekt nog te laag: dat kan een vinger niet zelf oplossen (meteen meenemen, niet pas het volgende beeld)
		var hx := Transform3D(b, w)
		var falls: bool = w.y < float(_last_y[side]) - 0.0005
		for f in 5:
			if not falls and uncurl[side][f] < 0.5:
				continue
			need = maxf(need, _finger_depth(_finger_points(side, f, hx, rig._curl_now[side], MAX_UNCURL if f > 0 else 1.0), hx))
		if elbow.has(side) and not _cols.is_empty():      # de mouw gaat over de fiches heen, niet erdoor
			var d: Vector3 = (elbow[side] as Vector3 - w).normalized()
			for q in SLEEVE:
				var p: Vector3 = w + d * float(q[0])
				need = maxf(need, _over_chips(p, q[1], -INF) - p.y)
		need = minf(need + _extra[side], MAX_LIFT)
	_last_y[side] = w.y
	var now: float = lifts[side]
	lifts[side] = move_toward(now, need, (UP_SPEED if need > now else DOWN_SPEED) * _dt)
	return lifts[side]

## Elleboog omhoog (0-1) zolang de onderarm door de tafelrand zou gaan; e = elleboog, w = pols van dit beeld.
func elbow_up(side: String, e: Vector3, w: Vector3) -> float:
	var deep := -1.0
	for k in 7:
		var p := e.lerp(w, k * 0.14)
		if p.y > actor.TABLE_UNDER - 0.1:
			var h: float = actor.table_surface(p.x, -p.z)
			if h >= 0.0:
				deep = maxf(deep, h + 0.034 - p.y)
	var now: float = raise[side]
	if deep > 0.0:
		now += minf(deep * 160.0, 12.0) * _dt
	elif deep < -0.03:
		now -= 0.8 * _dt
	raise[side] = clampf(now, 0.0, 1.0)
	return raise[side]

## Een hand die voor de tafel langs naar de schoot zakt, prikt niet met de vingers in de rand: zoveel naar het lichaam toe.
func back_off(side: String, w: Vector3, b: Basis) -> float:
	var need := 0.0
	var edge: float = actor.rim_at(w.x) - actor.RAIL_R
	if -w.z < edge + 0.01 and w.y < actor.RAIL_Y + 0.1:
		for e in _pts[side]:
			var p: Vector3 = w + b * (e[0] as Vector3)
			if p.y > actor.TABLE_UNDER and p.y < actor.RAIL_Y + actor.RAIL_FLAT * actor.RAIL_R:
				need = maxf(need, -p.z + float(e[1]) - (actor.rim_at(p.x) - actor.RAIL_R))
	backs[side] = move_toward(backs[side], minf(need, 0.15), (1.5 if need > backs[side] else 0.4) * _dt)
	return backs[side]

## Handen uit elkaar. stacked: de ene hand ligt op de andere (gevouwen) en gaat omhoog; anders opzij, elk de helft.
## Ook de mouwen tellen mee: een duim prikt niet door de onderarm van de andere hand.
## Geeft [verschuiving links, verschuiving rechts].
func part(wl: Vector3, bl: Basis, wr: Vector3, br: Basis, stacked: bool) -> Array:
	if wl.distance_squared_to(wr) > 0.13:
		_top = ""
		return [Vector3.ZERO, Vector3.ZERO]
	var tl := Transform3D(bl, wl)
	var tr := Transform3D(br, wr)
	if _parted.size() > 0 and _parted[2] == stacked and _same(tl, _parted[0]) and _same(tr, _parted[1]):
		return _parted[3]
	var lp := _ball_list("L", wl, bl)
	var rp := _ball_list("R", wr, br)
	# welke hand boven ligt, blijft zo tot ze weer los van elkaar zijn
	var top: String = _top if _top != "" else ("L" if wl.y > wr.y + 0.012 else "R")
	var sg := 1.0 if top == "R" else -1.0
	var need := 0.0
	var touch := false
	# alleen bollen die in de buurt van de andere hand zijn
	rp = _close(rp, lp)
	lp = _close(lp, rp) if not rp.is_empty() else []
	for k in rp.size():
		var p: Vector3 = rp[k][0]
		for m in lp.size():
			if rp[k][2] and lp[m][2]:
				continue                # onderarm tegen onderarm: laten
			var d: Vector3 = p - lp[m][0]
			var r: float = rp[k][1] + lp[m][1] + SKIN
			if d.length_squared() >= r * r:
				continue
			touch = true
			if stacked:
				need = maxf(need, sqrt(maxf(r * r - d.x * d.x - d.z * d.z, 0.0)) - d.y * sg)
			else:
				need = maxf(need, sqrt(maxf(r * r - d.y * d.y - d.z * d.z, 0.0)) - d.x)
	_top = top if touch else ""
	if stacked:
		var up := Vector3(0, minf(need, 0.11), 0)
		_parted = [tl, tr, stacked, [up, Vector3.ZERO] if top == "L" else [Vector3.ZERO, up]]
		return _parted[3]
	var h := minf(need, 0.16) * 0.5
	_parted = [tl, tr, stacked, [Vector3(-h, 0, 0), Vector3(h, 0, 0)]]
	return _parted[3]

static func _close(a: Array, b: Array) -> Array:
	var box := AABB(b[0][0], Vector3.ZERO)
	for e in b:
		box = box.expand(e[0])
	box = box.grow(0.05)
	var out := []
	for e in a:
		if box.grow(e[1]).has_point(e[0]):
			out.append(e)
	return out

var _last_y := {"L": 0.0, "R": 0.0}
var _want := {"L": [0.0, 0.0, 0.0, 0.0, 0.0], "R": [0.0, 0.0, 0.0, 0.0, 0.0]}      # gevonden strekking van het vorige beeld
var _top := ""
var elbow := {}                  # zijde -> elleboog van het vorige beeld

## Bollen van hand en mouw: [midden, straal, is mouw].
func _ball_list(side: String, w: Vector3, b: Basis) -> Array:
	var out := []
	for e in _pts[side]:
		out.append([w + b * (e[0] as Vector3), e[1], false])
	if elbow.has(side):
		var d: Vector3 = (elbow[side] as Vector3 - w).normalized()
		for q in SLEEVE:
			out.append([w + d * float(q[0]), q[1], true])
	return out

func _finger_points(side: String, f: int, hand: Transform3D, cur: Array, u: float) -> Array:
	var c: Dictionary = _chain[side][f]
	var sg := -1.0 if side == "R" else 1.0
	var p: Vector3 = c["o"]
	var out := []
	var keep: float = uncurl[side][f]
	uncurl[side][f] = u
	var sp := Basis.IDENTITY
	var ang := 0.0
	if f > 0:
		sp = Basis(Vector3.RIGHT, cur[12] * rig.SPREAD_DIR[f - 1])
	for k in 3:
		var rot: Basis
		if f == 0:
			rot = Basis(Vector3.UP, sg * (thumb(side) - cur[13] * (k + 1) * 0.5))
		else:
			ang += cur[(f - 1) * 3 + k]
			rot = sp * Basis(Vector3.BACK, sg * angle(side, f, k, ang))
		p += rot * (c["d"][k] as Vector3)
		out.append(p)
	uncurl[side][f] = keep
	return out

func _finger_depth(pts: Array, hand: Transform3D) -> float:
	var deep := 0.0
	for k in 3:
		var p: Vector3 = hand * (pts[k] as Vector3)
		var r := TIP_R if k > 0 else 0.0115
		deep = maxf(deep, floor_at(p, r) - p.y)
	return deep

## Aangeroepen door de rig, vlak voor de vingerbotten gezet worden. cur = 12 krommingen, spreiding, duim.
func fingers(side: String, hand: Transform3D, cur: Array) -> void:
	# staat de hand (bijna) stil ten opzichte van de vorige berekening, dan klopt die nog: scheelt de meeste rekentijd
	var old: Array = _solved[side]
	if old.size() > 0 and old[1] == _cols_key and _same(hand, old[0]) and _curl_diff(cur, old[2]) < 0.01:
		return
	var near := _near(hand.origin)
	var busy := false
	var left := 0.0
	var all: Array = _palm[side].duplicate()
	for f in 5:
		var want := 0.0
		var pts := _finger_points(side, f, hand, cur, 0.0)
		if near and _finger_depth(pts, hand) > 0.0:
			var lo := 0.0
			var hi := MAX_UNCURL if f > 0 else 1.0
			# meestal klopt het antwoord van het vorige beeld nog: alleen daaromheen zoeken
			var c: float = _want[side][f]
			if c > 0.05 and c < hi:
				if _finger_depth(_finger_points(side, f, hand, cur, c), hand) > 0.0:
					lo = c
				else:
					hi = c
					if _finger_depth(_finger_points(side, f, hand, cur, c - 0.05), hand) > 0.0:
						lo = c - 0.05
			var rest := 0.0
			if hi > c or c <= 0.05:
				rest = _finger_depth(_finger_points(side, f, hand, cur, hi), hand)
			if rest > 0.0005:
				# helemaal gestrekt nog steeds te laag: de rest doet de pols
				want = hi
				left = maxf(left, rest)
			else:
				while hi - lo > 0.051:
					var mid := (lo + hi) * 0.5
					if _finger_depth(_finger_points(side, f, hand, cur, mid), hand) > 0.0:
						lo = mid
					else:
						hi = mid
				want = hi
		_want[side][f] = want
		var now: float = uncurl[side][f]
		uncurl[side][f] = move_toward(now, want, (60.0 if want > now else 3.0) * _dt)
		busy = busy or uncurl[side][f] != want
		if uncurl[side][f] > 0.0:
			pts = _finger_points(side, f, hand, cur, uncurl[side][f])
		for q in pts:
			all.append([q, 0.0095])
	_pts[side] = all
	_extra[side] = move_toward(_extra[side], minf(left + (_extra[side] if left > 0.0 else 0.0), 0.08), 3.0 * _dt) if left > 0.0 else maxf(_extra[side] - 0.15 * _dt, 0.0)
	_solved[side] = [] if busy or left > 0.0 or _extra[side] > 0.0 else [hand, _cols_key, cur.duplicate()]

static func _same(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.distance_squared_to(b.origin) < 2.5e-7 and a.basis.x.distance_squared_to(b.basis.x) < 1.6e-5 and a.basis.y.distance_squared_to(b.basis.y) < 1.6e-5

static func _curl_diff(a: Array, b: Array) -> float:
	var m := 0.0
	for i in a.size():
		m = maxf(m, absf(a[i] - b[i]))
	return m

var _solved := {"L": [], "R": []}      # [handstand, fiches, kromming] van de laatste berekening
var _parted := []                      # [links, rechts, gestapeld, antwoord] van part()

## Rustdoel [pols, basis, houding] opzij schuiven (langs de rand) tot de hand naast de eigen fiches ligt.
func clear_of_chips(tg: Array, hand_len: float) -> Array:
	if _cols.is_empty():
		return tg
	var w: Vector3 = tg[0]
	var v: Vector3 = (tg[1] as Basis) * Vector3(0, -hand_len, 0)
	var mid := 0.0
	for c in _cols:
		mid += c.x
	mid /= _cols.size()
	var dir := signf(w.x + v.x * 0.5 - mid)
	if dir == 0.0:
		dir = -signf(mid)
	var shift := 0.0
	const CLEAR := 0.07             # halve hand + fiche + wat lucht
	for c in _cols:
		for i in 5:
			var q := w + v * (i * 0.25)
			var dz: float = q.z - c.y
			if absf(dz) < CLEAR:
				shift = maxf(shift, sqrt(CLEAR * CLEAR - dz * dz) - (q.x - c.x) * dir)
	if shift <= 0.0:
		return tg
	var out := tg.duplicate()
	out[0] = w + Vector3(dir * minf(shift, 0.2), 0, 0)
	return out
