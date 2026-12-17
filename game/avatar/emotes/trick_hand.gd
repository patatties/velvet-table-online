extends RefCounted
## Een hand van een personage zoals een truc hem nodig heeft: waar zitten de vingerkootjes nu echt, en zet ze zo dat een
## vingertop een fiche raakt. Werkt op de botten van de rig (Rocketbox en MetaHuman hebben dezelfde methoden), na
## rig.sync() en dus boven op de gewone handhouding; `apply(w)` mengt ertussen.
##
## Handruimte (gelijk voor links en rechts, met `v()`): f = naar de vingers, d = naar de rug van de hand, k = naar de duim.

const PAD := 0.0075              # botas tot huid bij de vingertop (m)
const TIP := 0.8                 # topkootje: zoveel maal het middenkootje (zie HandGuard.TIP)
const PALM := 0.017              # middenhand: botas tot huid van de handpalm
## Voor rigs zonder vingerbotten: gewone maten (f, d, k van het eerste gewricht, lengte van de drie kootjes).
const PLAIN := [[0.03, -0.012, 0.03, 0.045, 0.032, 0.026], [0.088, 0.0, 0.027, 0.043, 0.026, 0.021], [0.09, 0.0, 0.005, 0.047, 0.03, 0.024],
	[0.086, 0.0, -0.015, 0.043, 0.028, 0.022], [0.079, -0.002, -0.033, 0.034, 0.02, 0.016]]

var side: String
var sg: float
var rig
var node: Node3D                 # de hand van de rig (proxy)
var h := Transform3D.IDENTITY    # hand in personageruimte
var base: Array = []             # eerste gewricht van duim en vingers, handruimte
var seg: Array = []              # [vinger][kootje] -> vector in handruimte bij gestrekte hand
var rot: Array = []              # [vinger][kootje] -> draaiing in handruimte (de houding)
var _ix: Array = []
var _g0: Array = []
var _hand := -1
var _last: Array = []            # laatst gezette botdraaiing, om na afloop zacht los te laten
var thick := 1.0                 # dikte van vingers en handpalm t.o.v. Rocketbox
var miss := [0.0, 0.0, 0.0, 0.0, 0.0]      # zover bleef elke vinger dit beeld van zijn doel (m; voor de tests)
var size := 1.0                  # grootte t.o.v. een gemiddelde hand

func _init(p_rig, p_side: String) -> void:
	rig = p_rig
	side = p_side
	sg = -1.0 if side == "L" else 1.0
	node = rig.bone("LeftHand" if side == "L" else "RightHand")
	for f in 5:
		rot.append([Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY])
	if rig.has_method("bone_root_pos") and rig.get("_map") != null:
		_hand = rig._bi("Bip01 %s Hand" % side)
		for f in 5:
			_ix.append([])
			for k in ["", "1", "2"]:
				var b: int = rig._bi("Bip01 %s Finger%d%s" % [side, f, k])
				if b < 0 or not rig._map.has(b):
					_hand = -1
				_ix[f].append(b)
	if _hand >= 0:
		var sc: float = rig._root_to_sk.affine_inverse().basis.get_scale().x
		for f in 5:
			var g := []
			for k in 3:
				g.append(rig._map[_ix[f][k]]["g0"])
			_g0.append(g)
			var l1: Vector3 = rig.skel.get_bone_rest(_ix[f][1]).origin * sc
			var l2: Vector3 = rig.skel.get_bone_rest(_ix[f][2]).origin * sc
			seg.append([g[0] * l1, g[1] * l2, g[2] * l2 * TIP])
		thick = 1.15 if rig.has_method("_setup_twist") else 1.0      # MetaHuman: vollere vingers
		size = (seg[2][0].length() + seg[2][1].length()) / 0.075
	else:
		for p in PLAIN:
			base.append(v(p[0], p[1], p[2]))
			seg.append([v(p[3], 0, 0), v(p[4], 0, 0), v(p[5], 0, 0)])
	frame()

## Vector in handruimte uit (vingers, rug, duim).
func v(f: float, d: float, k: float) -> Vector3:
	return Vector3(sg * d, -f, -k)

## Punt van handruimte naar personageruimte en terug.
func out(p: Vector3) -> Vector3:
	return h * p

func into(p: Vector3) -> Vector3:
	return h.affine_inverse() * p

## De stand van dit beeld lezen (na rig.sync()).
func frame() -> void:
	miss.fill(0.0)
	var x := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != rig.root:
		x = (cur as Node3D).transform * x
		cur = cur.get_parent()
	h = x.orthonormalized()
	if _hand < 0 or rig._sg[_hand] == null:
		return
	var back: Transform3D = rig._root_to_sk.affine_inverse()
	h.origin = (back * rig._sg[_hand]).origin
	var inv := h.affine_inverse() * back
	base = []
	for f in 5:
		base.append(inv * (rig._sg[_ix[f][0]] as Transform3D).origin)

# ------------------------------------------------------------------ houding

## Vinger f (1 wijsvinger .. 4 pink) krommen per gewricht (rad), met spreiding (+ = naar de duim).
func curl(f: int, c0: float, c1: float, c2: float, spread := 0.0) -> void:
	var s := Basis(Vector3.RIGHT, spread)
	rot[f][0] = s * Basis(Vector3.BACK, -sg * c0)
	rot[f][1] = s * Basis(Vector3.BACK, -sg * (c0 + c1))
	rot[f][2] = s * Basis(Vector3.BACK, -sg * (c0 + c1 + c2))

## Alle vingers: lijst van vier [c0, c1, c2] of [c0, c1, c2, spreiding].
func curls(l: Array) -> void:
	for f in 4:
		curl(f + 1, l[f][0], l[f][1], l[f][2], l[f][3] if l[f].size() > 3 else 0.0)

## Gewricht k (0..2) of vingertop (3) van vinger f in handruimte; `part`: deel van het kootje daarna.
func joint(f: int, k: int, part := 0.0) -> Vector3:
	var p: Vector3 = base[f]
	for j in mini(k, 3):
		p += rot[f][j] * seg[f][j]
	if part > 0.0 and k < 3:
		p += rot[f][k] * seg[f][k] * part
	return p

## Midden van de vingertop (waar hij iets vastpakt) in personageruimte.
func tip(f: int) -> Vector3:
	return out(joint(f, 2, 0.7))

## Vingertop van vinger f naar punt `to` (personageruimte). Bij de vingers: eerst de spreiding, dan krommen.
func reach(f: int, to: Vector3, bend := 0.55) -> void:
	if f == 0:
		_reach_thumb(into(to))
		miss[0] = maxf(miss[0], tip(0).distance_to(to))
		return
	var d: Vector3 = into(to) - base[f]
	var s: Array = seg[f]
	var lo := 0.0
	var hi := 2.0
	var want := d.length()
	for i in 12:
		var m := (lo + hi) * 0.5
		if _planar(s, m, bend).length() > want:
			lo = m
		else:
			hi = m
	var c1 := (lo + hi) * 0.5
	var p := _planar(s, c1, bend)
	# om de knokkel: p (x, y) zo draaien dat x klopt, de rest is spreiding
	var r := Vector2(p.x, p.y).length()
	var a0 := atan2(-sg * p.x, -p.y)
	var a1 := asin(clampf(-sg * d.x / maxf(r, 0.001), -1.0, 1.0))
	if d.y > 0.0:
		a1 = PI - a1
	# het kootje staat in de ruststand van de rig al wat gekromd (Rocketbox en MetaHuman verschillend)
	var c0 := clampf(a1 - a0, -0.4 - atan2(-sg * s[0].x, -s[0].y), 1.75)
	var y := -r * cos(a0 + c0)
	var sp := clampf(wrapf(atan2(d.z, d.y) - atan2(p.z, y), -PI, PI), -0.4, 0.4)
	# spreiden helpt alleen een gestrekte vinger; een die omlaag wijst leunt vanuit de knokkel opzij
	var x0 := p.x * cos(c0) - p.y * sin(-sg * c0)
	sp *= y * y / maxf(y * y + x0 * x0, 1e-6)
	curl(f, c0, c1, c1 * bend, sp)
	var q: Vector3 = joint(f, 2, 0.7) - base[f]
	if Vector2(q.x, q.z).length() > 0.008 and Vector2(d.x, d.z).length() > 0.008:
		var roll := Basis(Vector3.UP, clampf(wrapf(atan2(q.z, q.x) - atan2(d.z, d.x), -PI, PI), -0.45, 0.45))
		for k in 3:
			rot[f][k] = roll * rot[f][k]
	miss[f] = maxf(miss[f], tip(f).distance_to(to))

func _planar(s: Array, c1: float, bend: float) -> Vector3:
	return s[0] + Basis(Vector3.BACK, -sg * c1) * s[1] + Basis(Vector3.BACK, -sg * c1 * (1.0 + bend)) * s[2] * 0.7

## Duim: drie kootjes naar een punt (FABRIK vanuit een gewone gebogen stand), elk kootje draait zo weinig mogelijk.
func _reach_thumb(to: Vector3, bow := 0.35) -> void:
	var s: Array = seg[0]
	var l := [s[0].length(), s[1].length(), s[2].length() * 0.7]
	var p0: Vector3 = base[0]
	var dir := (to - p0).normalized()
	# de knik wijst van de handpalm af en naar de duimkant
	var side_v := v(0.3, 0.35, 1.0)
	side_v = (side_v - dir * side_v.dot(dir)).normalized()
	var p := [p0, p0 + (dir + side_v * bow).normalized() * l[0], Vector3.ZERO, to]
	p[2] = p[1] + (to - p[1]).normalized() * l[1]
	for i in 10:
		p[3] = to
		for j in [2, 1]:
			p[j] = p[j + 1] + (p[j] - p[j + 1]).normalized() * l[j]
		p[0] = p0
		for j in 3:
			p[j + 1] = p[j] + (p[j + 1] - p[j]).normalized() * l[j]
	for j in 3:
		rot[0][j] = Basis(Quaternion(s[j].normalized(), (p[j + 1] - p[j]).normalized()))

## Duim in een gewone stand: `close` 0 = naast de hand, 1 = dwars voor de handpalm.
func thumb(close: float, bent := 0.3) -> void:
	var a := v(0.75, -0.1, 0.65).normalized().slerp(v(0.45, -0.75, 0.35).normalized(), close)
	var b := a.slerp(v(0.35, -0.55, -0.75).normalized(), bent * (0.4 + close))
	var c := b.slerp(v(0.1, -0.5, -0.85).normalized(), bent * (0.4 + close))
	var l := [a, b, c]
	for j in 3:
		rot[0][j] = Basis(Quaternion(seg[0][j].normalized(), l[j]))

## Hele houding mengen met een eerder bewaarde (zie copy()).
func blend(from: Array, w: float) -> void:
	for f in 5:
		for k in 3:
			rot[f][k] = Basis((from[f][k] as Basis).get_rotation_quaternion().slerp((rot[f][k] as Basis).get_rotation_quaternion(), w))

func copy() -> Array:
	return rot.map(func(r): return r.duplicate())

# ------------------------------------------------------------------ naar de botten

## Zet de houding op het skelet, met gewicht w over de stand die rig.sync() net gaf.
func apply(w: float) -> void:
	if _hand < 0 or w <= 0.0:
		return
	var skel: Skeleton3D = rig.skel
	var back: Basis = rig._root_to_sk.basis.orthonormalized()
	_last = []
	for f in 5:
		for k in 3:
			var i: int = _ix[f][k]
			var par: Transform3D = rig._sg[rig._bone_parent[i]]
			var q: Quaternion = (par.basis.orthonormalized().inverse() * (back * h.basis * rot[f][k] * _g0[f][k])).get_rotation_quaternion()
			_last.append(q)
			_bone(skel, i, par, q, w)
	_shield(w)

func _bone(skel: Skeleton3D, i: int, par: Transform3D, q: Quaternion, w: float) -> void:
	var now := skel.get_bone_pose_rotation(i)
	if w < 1.0:
		q = now.slerp(q, w)
	skel.set_bone_pose_rotation(i, q)
	rig._sg[i] = par * Transform3D(Basis(q).scaled(skel.get_bone_pose_scale(i)), skel.get_bone_pose_position(i))

## Loslaten: de laatst gezette stand, met afnemend gewicht.
func fade(w: float) -> void:
	if _hand < 0 or _last.is_empty() or w <= 0.0:
		return
	for f in 5:
		for k in 3:
			var i: int = _ix[f][k]
			_bone(rig.skel, i, rig._sg[rig._bone_parent[i]], _last[f * 3 + k], w)
	_shield(w)

## HandGuard leest volgend beeld de vingerpunten uit rig._sg en tilt de hand op als er een bij het vilt is. Bij een truc horen
## ze daar juist, en een hogere hand strekt zijn vingers verder: dan blijft hij stijgen. De wacht ziet daarom alleen de
## knokkels en de handpalm. rig.sync() rekent _sg elk beeld opnieuw uit, dus dit werkt verder nergens door.
func _shield(w: float) -> void:
	for f in 5:
		var at: Vector3 = (rig._sg[_ix[f][0]] as Transform3D).origin
		for k in [1, 2]:
			var x: Transform3D = rig._sg[_ix[f][k]]
			x.origin = x.origin.lerp(at, w)
			rig._sg[_ix[f][k]] = x
