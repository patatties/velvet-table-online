extends Node
## Speelt een fichetruc af: de tween van het gebaar zet de tijd (seek), deze knoop zet daarna elk beeld de handen, de
## vingers en de fiches. Een truc is een script met `static func hands(p, t)` (waar moeten de handen heen, personageruimte) en
## `static func pose(p, t)` (vingers en fiches, als de botten van dit beeld bekend zijn).
##
## Volgorde per beeld: AvatarActor (0) -> deze knoop (50: handstand) -> RigSync (100) -> After (101: vingers, fiches).
## Alles hangt alleen van `t` af (geen natuurkundemotor), dus elke speler ziet dezelfde beweging.
## Houdt de truc op of wordt hij afgebroken, dan ruimt Props de fiches op en laat deze knoop de vingers in RELEASE tellen los.

const TrickHand = preload("trick_hand.gd")
const Props = preload("props.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const Dims = preload("res://game/table_dims.gd")
const Audio = preload("res://game/audio.gd")
const NAME := "TrickPlayer"
const RELEASE := 0.28
const R := Dims.CHIP_R
const H := Dims.CHIP_H
const BEND_MAX := 1.15           # de pols knikt niet verder dan dit t.o.v. de onderarm (rad)

class After extends Node:
	func _process(dt: float) -> void:
		get_parent().after(dt)

var a                            # AvatarActor
var trick                        # script van de truc
var key := ""
var level := 1
var fail := false                # deze keer gaat het mis (alleen beginner)
var n := 0                       # hoeveelste keer dat dit personage een truc doet (bepaalt `fail`, bij iedereen gelijk)
var t := 0.0
var dur := 1.0
var mem := {}                    # wat een truc van het ene op het andere beeld wil onthouden (alleen plekken, geen toeval)
var hand := {}                   # kant -> TrickHand
var chips: Array = []            # MeshInstance3D's, in personageruimte
var _holder: Node3D = null
var _tw: Tween = null            # het gebaar waar de truc op loopt
var _want := {}                  # kant -> gewenste handstand (Basis, personageruimte)
var _rel := {}                   # kant -> laatste handstand t.o.v. de onderarm
var _near := {}                  # kant -> [eigen stand, gewenste stand] van het vorige beeld (zie _turn)
var _start := {}                 # kant -> pols bij het begin
var _w := 0.0
var _free := 0.0                 # gewicht dat nog losgelaten wordt
var _rang := {}                  # al geklonken

static func of(actor) -> Node:
	var p = actor.get_node_or_null(NAME)
	if p == null:
		p = load("res://game/avatar/emotes/trick_player.gd").new()
		p.name = NAME
		p.a = actor
		actor.add_child(p)
	return p

func _init() -> void:
	process_priority = 50
	var l := After.new()
	l.name = "After"
	l.process_priority = 101
	add_child(l)
	_on(false)

func _on(yes: bool) -> void:
	set_process(yes)
	get_child(0).set_process(yes)

## Start de truc op de tween van het gebaar. Het script van de truc zegt hoe lang hij duurt en welke fiches erbij horen.
func start(p_trick, p_key: String, p_level: int, sides: String, tw: Tween) -> void:
	trick = p_trick
	key = p_key
	level = p_level
	t = 0.0
	n += 1
	fail = level == 1 and n % 3 == 2
	dur = trick.secs(level, fail)
	mem = {}
	_rang = {}
	_want = {}
	_near = {}
	_start = {}
	_free = 0.0
	hand = {}
	for s in sides.split("", false):
		hand[s] = TrickHand.new(a.rig, s)
		_start[s] = a.hand_r if s == "R" else a.hand_l
	_holder = Node3D.new()
	_holder.name = "TrickChips"
	Props.add(a, _holder, "")
	ChipStack._ensure()
	chips = []
	for c in trick.COLORS:
		var m := MeshInstance3D.new()
		m.mesh = ChipStack._mesh
		m.material_override = ChipStack._mats[c]
		m.layers = a.AVATAR_LAYER      # de contactschaduw van de armen valt er niet op
		m.visible = false
		_holder.add_child(m)
		chips.append(m)
	# kijken waar het gebeurt: een beginner de hele tijd, een meester bijna niet
	a._glance_local(trick.look(self), dur * [1.0, 0.85, 0.5, 0.25][level])
	_tw = tw
	_on(true)
	seek(0.0)
	tw.tween_method(seek, 0.0, dur, dur).set_trans(Tween.TRANS_LINEAR)

func running() -> bool:
	return _holder != null and is_instance_valid(_holder) and not _holder.is_queued_for_deletion()

## Tijd van de truc (s): de handdoelen gaan mee.
func seek(p_t: float) -> void:
	if not running():
		return
	t = p_t
	_w = ss(0.0, 0.35, t)
	trick.hands(self, t)

## Gewenste pols (personageruimte) en handstand: waar wijzen de vingers heen, en waar kijkt de handpalm heen.
func aim(s: String, wrist: Vector3, fingers: Vector3, palm: Vector3) -> void:
	var e := ss(0.0, 0.45, t)
	var p: Vector3 = (_start[s] as Vector3).lerp(wrist, e) if e < 1.0 else wrist
	if s == "R":
		a.hand_r = p
	else:
		a.hand_l = p
	_want[s] = a.hand_basis(s, fingers, palm)

func _process(_dt: float) -> void:
	before()

## Handstand op de proxy-hand zetten, voor rig.sync().
func before() -> void:
	var run := running()
	if run and (_tw == null or not _tw.is_valid()):
		# het gebaar is gestopt zonder op te ruimen (AvatarActor._apply_rest: andere zit of reikwijdte): de fiche zou
		# in de hand blijven hangen. Zelfde afloop als AvatarSocial.stop().
		a._finish_to_rest(a._new_gesture(""), 0.25)
		run = false
	for s in (hand if run else _rel):
		var node: Node3D = a.rig.bone("LeftHand" if s == "L" else "RightHand")
		var q := node.basis.get_rotation_quaternion()
		if run and _want.has(s):
			var fore: Basis = a.local_xf(node.get_parent()).basis.orthonormalized()
			var g := _limit((fore.inverse() * (_want[s] as Basis)).orthonormalized().get_rotation_quaternion())
			_rel[s] = g
			node.basis = Basis(_turn(s, q, g, _w))
		elif _rel.has(s) and _free > 0.0:
			node.basis = Basis(_turn(s, q, _rel[s], ss(0.0, 1.0, _free)))

## Van q naar g. Liggen die bijna een halve slag uiteen, dan kan de kortste weg van het ene op het andere beeld omklappen;
## daarom blijft de draairichting die van het vorige beeld.
func _turn(s: String, q: Quaternion, g: Quaternion, w: float) -> Quaternion:
	if _near.has(s):
		q = -q if q.dot(_near[s][0]) < 0.0 else q
		g = -g if g.dot(_near[s][1]) < 0.0 else g
	elif q.dot(g) < 0.0:
		g = -g
	_near[s] = [q, g]
	return q.slerpni(g, w).normalized()

## Polsknik begrenzen: de draaiing om de onderarm blijft vrij, de knik niet verder dan BEND_MAX.
static func _limit(q: Quaternion) -> Quaternion:
	var d := q * Vector3.DOWN
	var ang := d.angle_to(Vector3.DOWN)
	if ang <= BEND_MAX:
		return q
	var to := Vector3.DOWN.slerp(d, BEND_MAX / ang)
	return (Quaternion(d, to) * q).normalized()

## Vingers en fiches, na rig.sync().
func after(dt: float) -> void:
	if running():
		_holder.transform = a.avatar.transform
		for s in hand:
			hand[s].frame()
		trick.pose(self, t)
		for s in hand:
			hand[s].apply(_w)
		_free = _w
		return
	_free = maxf(_free - dt / RELEASE, 0.0)
	if _free <= 0.0:
		_rel = {}
		hand = {}
		chips = []
		_holder = null
		_on(false)
		return
	for s in hand:
		hand[s].fade(ss(0.0, 1.0, _free))

# ------------------------------------------------------------------ hulpjes voor de trucs

static func ss(x0: float, x1: float, x: float) -> float:
	return smoothstep(x0, x1, x)

## Deel 0..1 van x tussen x0 en x1, zonder versoepeling.
static func part(x0: float, x1: float, x: float) -> float:
	return clampf((x - x0) / maxf(x1 - x0, 1e-5), 0.0, 1.0)

## Fiche i neerzetten: midden, richting van de as (bovenkant), draai om die as. `grow` 0..1 = tevoorschijn komen.
func chip(i: int, pos: Vector3, up: Vector3, spin := 0.0, grow := 1.0) -> void:
	var m: MeshInstance3D = chips[i]
	m.visible = grow > 0.01
	if not m.visible:
		return
	up = up.normalized()
	var x := Vector3.RIGHT - up * up.x
	if x.length_squared() < 0.01:
		x = Vector3.BACK - up * up.z
	x = x.normalized()
	m.transform = Transform3D((Basis(x, up, x.cross(up)) * Basis(Vector3.UP, spin)).scaled(Vector3.ONE * grow), pos)

## Fiche i met een volledige stand.
func chip_xf(i: int, x: Transform3D, grow := 1.0) -> void:
	var m: MeshInstance3D = chips[i]
	m.visible = grow > 0.01
	if m.visible:
		m.transform = Transform3D(x.basis.orthonormalized().scaled(Vector3.ONE * grow), x.origin)

func hide(i: int) -> void:
	chips[i].visible = false

## Hoogte waarop een fiche op de tafel ligt.
func floor_at(p: Vector3) -> float:
	if not a.seated:
		return 0.95
	return maxf(a.table_surface(p.x, -p.z), Dims.TOP_Y)

## Een keer een geluid op tijdstip `at` (niet bij terugspoelen). Zacht: het is sfeer.
func sound(id: String, at: float, pos: Vector3, name := "chip_click", db := -15.0) -> void:
	if t < at or _rang.has(id):
		return
	_rang[id] = true
	if a.is_inside_tree():
		if not a.has_meta("silent"):            # opname voor een kaart in de store
			Audio.play_at(a, a.avatar.transform * pos, name, db, 0.09, 2.0)
