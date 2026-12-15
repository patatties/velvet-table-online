extends RefCounted
## Eigen armen passend maken voor een stoelcamera die iets achter de speler staat (zie SeatCam): daar kan een schouder net
## binnen beeld vallen, terwijl er geen romp bij te zien is. De bovenarm loopt dan iets verder door, tot onder de beeldrand,
## en de hand komt van onderaf in beeld en gaat daar weer weg. Hand en onderarm blijven tijdens het gebaar op hun echte
## plek. Vallen schouder en hand al buiten beeld, dan verandert er niets.
## Werkt op de bindstanden van een eigen Skin, dus skelet en gebaren merken er niets van.

const MARGIN := 1.6          # zo ver (deel van de halve beeldhoogte) onder het midden is iets zeker uit beeld
const LONGEST := 1.3         # verder dan dit wordt een bovenarm nooit uitgerekt (OwnBody.FAR: staat de camera ver weg, dan geen arm)
const IN_AT := 0.45          # bij dit gebaargewicht is de hand op zijn echte plek
const UNDER := Vector3(0.24, -0.85, -0.25)     # onder de camera (cameraruimte, rechterarm): daar gaat de arm heen

## Deel (0..1) van de weg van `a` naar `b` (cameraruimte) tot het punt onder de beeldrand valt; `t`: tan(halve beeldhoek).
static func below(a: Vector3, b: Vector3, t: float) -> float:
	var fa := a.y - a.z * t * MARGIN
	var fb := b.y - b.z * t * MARGIN
	return 0.0 if fa <= 0.0 else clampf(fa / maxf(fa - fb, 0.0001), 0.0, 1.0)

## Beweging die de schouder `s` naar `s2` brengt en de elleboog `e` laat staan: draaien en in de lengte rekken.
static func stretch(s: Vector3, s2: Vector3, e: Vector3) -> Transform3D:
	var u := s - e
	var v := s2 - e
	if u.length() < 0.01 or v.length() < 0.01:
		return Transform3D.IDENTITY
	var k := v.length() / u.length() - 1.0
	u = u.normalized()
	var long := Basis(Vector3.RIGHT + u * u.x * k, Vector3.UP + u * u.y * k, Vector3.BACK + u * u.z * k)
	var b := Basis(Quaternion(u, v.normalized())) * long
	return Transform3D(b, e - b * e)

## Alles platdrukken op het vlak door `s` dwars op `d`.
static func fold(s: Vector3, d: Vector3) -> Transform3D:
	var b := Basis(Vector3.RIGHT - d * d.x, Vector3.UP - d * d.y, Vector3.BACK - d * d.z)
	return Transform3D(b, s - b * s)

var _mi: MeshInstance3D
var _sk: Skeleton3D
var _base: Skin              # de gewone bindstanden
var _skin: Skin
var _up := -1                # botten: bovenarm, onderarm, hand
var _low := -1
var _hand := -1
var _binds: Array = []       # [bind, bot, hoort bij onderarm of hand, hoort bij de romp (de zoom)]
var _side := 1.0
var _hem := Vector3.DOWN      # richting waarin de zoom van de mouw langs de romp hangt (netruimte, zie OwnBody.TAIL)
var _on := false
var longer := 1.0            # zo veel langer dan echt is de bovenarm nu getekend (tests)

func _init(mi: MeshInstance3D, sk: Skeleton3D, up: int, low: int, side: String, hem: Vector3, bone_of: Callable) -> void:
	_mi = mi
	_sk = sk
	_up = up
	_low = low
	_side = 1.0 if side == "R" else -1.0
	_hem = hem.normalized()
	_base = mi.skin
	_skin = _base.duplicate()
	_mi.skin = _skin
	_mi.extra_cull_margin = 2.0
	for c in sk.get_bone_children(low):
		if _hand < 0 or sk.get_bone_children(c).size() > sk.get_bone_children(_hand).size():
			_hand = c
	for b in _base.get_bind_count():
		var bone: int = bone_of.call(_base, sk, b)
		if _under(bone, low):
			_binds.append([b, bone, true, false])
		elif _under(bone, up) or _under(up, bone):
			_binds.append([b, bone, false, not _under(bone, up)])

func _under(bone: int, top: int) -> bool:
	while bone >= 0 and bone != top:
		bone = _sk.get_bone_parent(bone)
	return bone >= 0

## `weight`: gebaargewicht van deze arm (0..1).
func update(cam: Camera3D, weight: float) -> void:
	if _hand < 0:
		return
	var to_cam := cam.global_transform.affine_inverse() * _sk.global_transform
	var from_cam := to_cam.affine_inverse()
	var t := tan(deg_to_rad(cam.fov) * 0.5)
	var end := Vector3(UNDER.x * _side, UNDER.y, UNDER.z)
	var s := to_cam * _sk.get_bone_global_pose(_up).origin
	var e := to_cam * _sk.get_bone_global_pose(_low).origin
	var h := to_cam * _sk.get_bone_global_pose(_hand).origin
	var out := 1.0 - smoothstep(0.0, IN_AT, weight)
	var slide := (end - h) * below(h, end, t) * out
	var s2 := s.lerp(end, below(s, end, t))
	s2 = e + (s2 - e).limit_length(maxf(s.distance_to(e), 0.01) * LONGEST)
	longer = s2.distance_to(e) / maxf(s.distance_to(e), 0.01)
	if slide.length() < 0.001 and s2.distance_to(s) < 0.001:
		if _on:
			_on = false
			for b in _binds:
				_skin.set_bind_pose(b[0], _base.get_bind_pose(b[0]))
		return
	_on = true
	var move := Transform3D(Basis.IDENTITY, slide)
	var fore := from_cam * move * to_cam
	var upper := from_cam * move * stretch(s, s2, e) * to_cam
	for b in _binds:
		var g := _sk.get_bone_global_pose(b[1])
		var bind := _base.get_bind_pose(b[0])
		var m := fore if b[2] else upper
		if b[3]:                 # de zoom invouwen tot vlak bij de schouder: die ligt hier al onder het beeld
			m = m * fold(_sk.get_bone_global_pose(_up).origin, (g.basis * bind.basis * _hem).normalized())
		_skin.set_bind_pose(b[0], g.affine_inverse() * m * g * bind)
