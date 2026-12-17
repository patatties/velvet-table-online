extends RefCounted
## Sociale emotes (pakket P7), zoals zwaaien of proosten. Zelfde afspraken als tricks.gd; de handen gaan via poser.gd.
## Werkt zittend aan tafel en staand in de store. Wie wijst of proost kijkt naar de plek in de meta "emote_at" op de actor
## (wereldruimte; AvatarDirector zet die), anders recht vooruit.
##
## Niveau (beheersing): 2 en 3 doen hetzelfde iets ruimer en met een slag of tikje meer; nooit veel langer.

const Poser = preload("poser.gd")
const Props = preload("props.gd")

const AT := "emote_at"

## Vorm: {"e": wire-nummer 200-299 (nooit hergebruiken), "key", "name", "kind": "emote", "secs", "arms": "" | "R" | "L" | "RL"}
const LIST := [
	{"e": 200, "key": "shrug", "name": "Shrug", "kind": "emote", "secs": 2.2, "arms": "RL"},
	{"e": 201, "key": "wave", "name": "Wave", "kind": "emote", "secs": 1.8, "arms": "R"},
	{"e": 202, "key": "facepalm", "name": "Facepalm", "kind": "emote", "secs": 2.1, "arms": "R"},
	{"e": 203, "key": "point", "name": "Point", "kind": "emote", "secs": 1.9, "arms": "R"},
	{"e": 204, "key": "hat", "name": "Tip of the hat", "kind": "emote", "secs": 1.9, "arms": "R"},
	{"e": 205, "key": "cheers", "name": "Cheers", "kind": "emote", "secs": 2.4, "arms": "R"},
	{"e": 206, "key": "hush", "name": "Hush", "kind": "emote", "secs": 2.0, "arms": "R"},
	{"e": 207, "key": "yawn", "name": "Yawn", "kind": "emote", "secs": 4.8, "arms": "R"},
	{"e": 208, "key": "knock", "name": "Knock on the table", "kind": "emote", "secs": 1.5, "arms": "R"},
	{"e": 209, "key": "bow", "name": "Bow", "kind": "emote", "secs": 2.2, "arms": "R"},
]
const TAKES := []

static func play(actor, key: String, level: int, tw: Tween) -> void:
	var p = Poser.of(actor)
	match key:
		"shrug": _shrug(actor, p, level, tw)
		"wave": _wave(actor, p, level, tw)
		"facepalm": _facepalm(actor, p, level, tw)
		"point": _point(actor, p, level, tw)
		"hat": _hat(actor, p, level, tw)
		"cheers": _cheers(actor, p, level, tw)
		"hush": _hush(actor, p, level, tw)
		"yawn": _yawn(actor, p, level, tw)
		"knock": _knock(actor, p, level, tw)
		"bow": _bow(actor, p, level, tw)

## Waar de emote op gericht is (avatar-ruimte): de aangewezen speler, anders schuin over de tafel.
static func aim(actor, fallback := Vector3(0.0, 1.25, -2.0)) -> Vector3:
	if actor.has_meta(AT) and actor.avatar.is_inside_tree():
		return actor.avatar.to_local(actor.get_meta(AT))
	return fallback

static func glance(actor, at: Vector3, secs: float) -> void:
	actor._glance_local(at, secs)

## Motion capture: schouders op, handen open naar buiten.
static func _shrug(actor, p, level: int, tw: Tween) -> void:
	p.look(tw, {"smile": -0.25, "press": 0.35, "br": 0.75, "bi": 0.25, "sh": 0.03 + 0.005 * level, "hr": 0.09}, {"MouthShrugUpper": 0.3})
	p.hand(tw, "R", "open")
	p.hand(tw, "L", "open")
	glance(actor, aim(actor), 2.6)
	p.play_clip(tw, "f_shrug2", 0.45, 2.75, 1.1, 0.8, 0.35, true)

static func _wave(actor, p, level: int, tw: Tween) -> void:
	p.look(tw, {"smile": 0.75, "br": 0.45, "press": 0.0})
	p.hand(tw, "R", "open")
	glance(actor, aim(actor), 2.4)
	var y := 0.14 + 0.03 * level
	var mid := {"in": "sh", "at": Vector3(0.14, y, -0.2), "f": Vector3(0.0, 1, -0.05), "p": Vector3(-0.15, 0, -1), "e": Vector3(0.7, -0.75, 0.0), "arc": 0.03}
	var a: Dictionary = mid.duplicate()
	a["at"] = Vector3(0.18, y - 0.015, -0.2)
	a["f"] = Vector3(0.48, 1, -0.05)
	a["arc"] = 0.0
	var b: Dictionary = mid.duplicate()
	b["at"] = Vector3(0.1, y - 0.015, -0.21)
	b["f"] = Vector3(-0.38, 1, -0.05)
	b["arc"] = 0.0
	p.move(tw, {"R": mid}, 0.42, {"lean_add": -0.02, "roll_add": 0.03, "jaw_add": 0.08}, Tween.EASE_OUT)
	for k in 2 + level:
		p.move(tw, {"R": a}, 0.17)
		p.move(tw, {"R": b}, 0.2)
	p.move(tw, {"R": mid}, 0.16)

static func _facepalm(actor, p, level: int, tw: Tween) -> void:
	p.look(tw, {"smile": -0.45, "press": 0.4, "bi": 0.35, "lid": 0.3})
	p.hand(tw, "R", "soft")
	var on := {"in": "head", "at": Vector3(0.015, 0.02, -0.045), "r": 0.56, "d": 0.03, "f": Vector3(-0.5, 1, 0.12), "p": Vector3(0.05, 0.1, 1), "e": Vector3(0.55, -0.8, -0.35), "arc": 0.0}
	var near: Dictionary = on.duplicate()
	near["d"] = 0.12
	p.move(tw, {"R": near}, 0.42, {"lean_add": 0.04, "head_nod": -0.12})
	p.look(tw, {"smile": -0.45, "press": 0.5, "bi": 0.35, "lid": 0.02})
	p.move(tw, {"R": on}, 0.16, {"lean_add": 0.07, "head_nod": -0.3}, Tween.EASE_IN)
	tw.tween_interval(0.35)
	for k in 1 + level / 2:
		tw.tween_property(actor, "head_shake", 0.13, 0.26)
		tw.tween_property(actor, "head_shake", -0.13, 0.32)
	tw.tween_property(actor, "head_shake", 0.0, 0.2)
	p.look(tw, {"smile": -0.35, "press": 0.3, "bi": 0.3})
	p.move(tw, {"R": near}, 0.25, {"head_nod": -0.1, "lean_add": 0.02})

static func _point(actor, p, level: int, tw: Tween) -> void:
	var at := aim(actor, Vector3(-0.35, 1.2, -2.0))
	glance(actor, at, 2.6)
	p.look(tw, {"smile": 0.5, "asym": 0.7, "press": 0.0, "br": 0.5, "lid": 0.78})
	p.hand(tw, "R", "point")
	# arm bijna gestrekt langs de lijn schouder - doel; een doel te ver opzij: de romp draait mee en de arm blijft voor
	var d: Vector3 = (at - p.shoulder("R")).normalized()
	var yaw := clampf(atan2(d.x, -d.z), -1.0, 0.95)
	d = Vector3(sin(yaw), clampf(d.y, -0.05, 0.3), -cos(yaw)).normalized()
	var arm: float = actor.rig.dims["upper_len"] + actor.rig.dims["fore_len"]
	var cock := {"in": "sh", "at": Vector3(0.03, 0.02, -0.2) + d * 0.03, "f": Vector3(d.x, 0.55, d.z), "p": Vector3(-0.9, -0.3, 0.0), "e": Vector3(0.6, -0.8, 0.1)}
	var out := {"in": "sh", "at": d * arm * 0.9, "f": d, "p": Vector3(-0.55, -0.8, 0.0), "e": Vector3(0.45, -0.9, 0.1)}
	var back: Dictionary = out.duplicate()
	back["at"] = d * arm * 0.8
	back["f"] = d + Vector3(0, 0.14, 0)
	p.move(tw, {"R": cock}, 0.36, {"spine_yaw_add": -yaw * 0.12, "lean_add": -0.02})
	p.move(tw, {"R": out}, 0.2, {"spine_yaw_add": -yaw * 0.25, "lean_add": 0.06, "head_nod": 0.05}, Tween.EASE_OUT)
	for k in level:
		p.move(tw, {"R": back}, 0.14)
		p.move(tw, {"R": out}, 0.12, {}, Tween.EASE_OUT)
	tw.tween_interval(0.95)

## Met hoed: aan de rand pakken, optillen, terugzetten. Zonder: een knikkend tikje aan het voorhoofd.
static func _hat(actor, p, level: int, tw: Tween) -> void:
	glance(actor, aim(actor), 2.6)
	p.look(tw, {"smile": 0.55, "asym": 0.35, "press": 0.0, "br": 0.3})
	var hat: Node3D = hat_of(actor)
	if hat == null:
		p.hand(tw, "R", "soft")
		var on := {"in": "head", "at": Vector3(0.05, 0.055, -0.03), "r": 1.0, "d": 0.012, "f": Vector3(-0.62, 0.75, 0.0), "p": Vector3(-0.35, -0.35, 0.8), "e": Vector3(0.95, -0.35, -0.1), "arc": 0.03}
		var off := {"in": "head", "at": Vector3(0.12, 0.12, -0.2), "r": 1.0, "f": Vector3(-0.15, 0.9, -0.5), "p": Vector3(-0.8, -0.3, -0.35), "e": Vector3(0.8, -0.6, 0.0)}
		p.move(tw, {"R": on}, 0.46, {"lean_add": 0.02})
		tw.tween_interval(0.2)
		p.move(tw, {"R": on}, 0.2, {"head_nod": -0.2 - 0.03 * level})
		p.move(tw, {"R": off}, 0.26, {"head_nod": 0.02}, Tween.EASE_OUT)
		tw.tween_interval(0.55)
		return
	var brim := brim_of(actor, hat)
	var at := {"in": "head", "at": brim, "r": 0.78, "d": 0.015, "f": Vector3(-0.75, 0.25, 0.35), "p": Vector3(0.1, -1, 0.2), "e": Vector3(0.95, -0.35, -0.1), "arc": 0.03}
	var up: Dictionary = at.duplicate()
	up["at"] = brim + Vector3(0.03, 0.13 + 0.02 * level, -0.07)
	up["f"] = Vector3(-0.75, 0.1, 0.1)
	up["arc"] = 0.0
	p.hand(tw, "R", "pinch")
	p.move(tw, {"R": at}, 0.48, {"lean_add": 0.02})
	tw.tween_callback(func(): hold_hat(actor, p, hat))
	p.move(tw, {"R": up}, 0.36, {"head_nod": -0.12}, Tween.EASE_OUT)
	p.move(tw, {"R": up}, 0.3, {"head_nod": -0.28, "lean_add": 0.08})
	tw.tween_interval(0.2)
	p.move(tw, {"R": at}, 0.4, {"head_nod": 0.0, "lean_add": 0.0})
	tw.tween_callback(func(): drop_hat(actor, p))
	tw.tween_interval(0.06)

const HELD := "emote_hat"

## De hoed die het personage draagt (pakket P4: een Node3D met meta "wear_slot" = "hat"), of null.
static func hat_of(actor) -> Node3D:
	for n in actor.avatar.find_children("*", "Node3D", true, false):
		if n.get_meta("wear_slot", "") == "hat" and n.visible:
			return n
	return null

## Rand van de hoed rechtsvoor, in hoofdruimte. Een hoed kan hem zelf opgeven (meta "brim", in hoedruimte).
static func brim_of(actor, hat: Node3D) -> Vector3:
	var head: Transform3D = actor.local_xf(actor.rig.head_holder).orthonormalized()
	var to_head: Transform3D = head.affine_inverse() * actor.rig.root.global_transform.affine_inverse() * hat.global_transform
	if hat.has_meta("brim"):
		return to_head * (hat.get_meta("brim") as Vector3)
	var box := AABB()
	var first := true
	for m in [hat] + hat.find_children("*", "MeshInstance3D", true, false):
		if m is MeshInstance3D and m.mesh != null:
			var b: AABB = (hat.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
	if first:
		return Vector3(0.06, 0.09, -0.1)
	var bh: AABB = to_head * box
	return Vector3(bh.get_center().x + bh.size.x * 0.3, bh.position.y + minf(bh.size.y * 0.25, 0.03), bh.position.z + bh.size.z * 0.12)

## De hoed volgt de hand tot drop_hat(); ook bij afbreken komt hij terug (ended() ruimt de meta op, zie poser.tick).
static func hold_hat(actor, p, hat: Node3D) -> void:
	if not is_instance_valid(hat) or not hat.is_inside_tree():
		return
	var hand: Node3D = actor.rig.bone("RightHand")
	actor.set_meta(HELD, [hat, hat.transform])
	var off: Transform3D = hand.global_transform.affine_inverse() * hat.global_transform
	p.tick = func(_dt):
		if is_instance_valid(hat) and actor.has_meta(HELD):
			hat.global_transform = hand.global_transform * off

static func drop_hat(actor, p = null) -> void:
	if p != null and is_instance_valid(p):
		p.tick = Callable()
	if not actor.has_meta(HELD):
		return
	var h: Array = actor.get_meta(HELD)
	actor.remove_meta(HELD)
	if is_instance_valid(h[0]):
		if h[0].is_inside_tree():
			h[0].create_tween().tween_property(h[0], "transform", h[1], 0.18).set_trans(Tween.TRANS_SINE)
		else:
			h[0].transform = h[1]

## Proosten: aan tafel met het eigen glas van het bijzettafeltje, anders met een glas dat meekomt.
static func _cheers(actor, p, level: int, tw: Tween) -> void:
	var up := {"in": "sh", "at": Vector3(0.04, -0.01 + 0.02 * level, -0.4), "f": Vector3(-0.75, 0.12, -0.62), "p": Vector3(-0.62, 0.0, 0.78), "e": Vector3(0.6, -0.85, 0.1), "arc": 0.04}
	var high: Dictionary = up.duplicate()
	high["at"] = Vector3(0.05, 0.05 + 0.02 * level, -0.45)
	high["arc"] = 0.0
	var own: bool = actor.seated and actor._find_glass()
	var wrist := Vector3.ZERO
	var grip := {}
	if own:
		var g: Node3D = actor._glass[0][0]
		var gp: Vector3 = actor._avatar_local(g.global_position)
		own = gp.x > 0.05          # staat het glas links, dan een glas dat meekomt: de rechterarm gaat niet dwars door de romp
		var gh := 0.1
		if g is VisualInstance3D:
			gh = clampf((g as VisualInstance3D).get_aabb().size.y * g.scale.y, 0.05, 0.3)
		actor._glass_h = gh * 0.42
		var sh: Vector3 = p.shoulder("R")
		var to := Vector3(sh.x - gp.x, 0, sh.z - gp.z).normalized()
		wrist = gp + Vector3(0, actor._glass_h, 0)
		grip = {"at": wrist, "r": 0.5, "d": 0.045, "f": -to + Vector3(0, -0.15, 0), "p": Vector3(-to.z, 0, to.x), "e": Vector3(0.5, 0.2, 0.9)}
	p.look(tw, {"smile": 0.35, "br": 0.2})
	if own:
		glance(actor, wrist, 1.0)
		p.hand(tw, "R", "cup")
		var above: Dictionary = grip.duplicate()
		above["at"] = wrist + Vector3(0, 0.06, 0)
		p.move(tw, {"R": above}, 0.5, {"roll_add": -0.1, "spine_yaw_add": -0.16})
		p.move(tw, {"R": grip}, 0.18)
		tw.tween_callback(func(): actor.rig.set_hand_pose("R", "grip"); actor._grab_glass("R"))
		tw.tween_interval(0.08)
	else:
		p.hand(tw, "R", "grip")
		tw.tween_callback(func(): _glass(actor, p))
	tw.tween_callback(func(): glance(actor, aim(actor), 2.4))
	p.look(tw, {"smile": 0.7, "br": 0.45, "press": 0.0})
	p.move(tw, {"R": up}, 0.62, {"roll_add": 0.0, "spine_yaw_add": 0.06, "lean_add": 0.05})
	p.move(tw, {"R": high}, 0.22, {"head_nod": 0.06, "jaw_add": 0.06}, Tween.EASE_OUT)
	tw.tween_interval(0.6)
	p.move(tw, {"R": up}, 0.3, {"head_nod": -0.1, "jaw_add": 0.0})
	tw.tween_interval(0.5)
	if own:
		tw.tween_callback(func(): glance(actor, wrist, 1.0))
		var put: Dictionary = grip.duplicate()
		put["at"] = wrist + Vector3(0, 0.045, 0)
		p.move(tw, {"R": put}, 0.65, {"roll_add": -0.1, "spine_yaw_add": -0.16, "lean_add": 0.0, "head_nod": 0.0})
		p.move(tw, {"R": grip}, 0.16)
		tw.tween_callback(func(): actor._release_glass(true); actor.rig.set_hand_pose("R", "open"))

## Een whiskyglas in de hand (store, of geen eigen glas op tafel): komt op met de hand en verdwijnt met Props.clear().
static func _glass(actor, p) -> void:
	var n := Node3D.new()
	n.add_child(_cyl(0.034, 0.03, 0.085, Vector3.ZERO, Color(0.85, 0.92, 0.95, 0.28), 0.05))
	n.add_child(_cyl(0.03, 0.028, 0.03, Vector3(0, -0.024, 0), Color(0.62, 0.3, 0.06, 0.85), 0.1))
	Props.add(actor, n, "")
	n.scale = Vector3.ONE * 0.01
	n.create_tween().tween_property(n, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_SINE)
	var hand: Node3D = actor.rig.bone("RightHand")
	p.tick = func(_dt):
		# rechtop in de holte van de hand
		if is_instance_valid(n) and n.is_inside_tree():
			n.global_position = hand.global_transform * Vector3(-0.042, -0.088, 0.0)
			n.global_basis = actor.avatar.global_basis.orthonormalized().scaled(n.scale)

static func _cyl(top: float, bottom: float, h: float, at: Vector3, col: Color, rough: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 24
	m.mesh = c
	m.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

static func _hush(actor, p, level: int, tw: Tween) -> void:
	glance(actor, aim(actor), 2.4)
	p.look(tw, {"smile": 0.1, "br": 0.55, "bi": 0.1, "lid": 0.78, "press": 0.0}, {"MouthPucker": 0.55})
	p.hand(tw, "R", "point")
	var on := {"in": "head", "at": Vector3(0.004, -0.035, -0.075), "r": 0.93, "f": Vector3(-0.06, 1, 0.1), "p": Vector3(-1, 0, 0.1), "e": Vector3(0.5, -0.85, -0.15), "arc": 0.02}
	p.move(tw, {"R": on}, 0.46, {"lean_add": 0.07, "head_nod": -0.06})
	p.look(tw, {"smile": 0.1, "br": 0.7, "bi": 0.1, "lid": 0.8, "press": 0.0}, {"MouthPucker": 0.8, "MouthFunnel": 0.25})
	tw.tween_interval(0.5)
	tw.tween_property(actor, "head_shake", 0.07, 0.2)
	tw.tween_property(actor, "head_shake", -0.07, 0.26)
	tw.tween_property(actor, "head_shake", 0.0, 0.16)
	tw.tween_interval(0.1 * level)
	p.look(tw, {"smile": 0.4, "asym": 0.6, "br": 0.3})
	tw.tween_interval(0.2)

## Motion capture: hand voor de mond en het hoofd achterover.
static func _yawn(actor, p, _level: int, tw: Tween) -> void:
	p.hand(tw, "R", "soft")
	if Poser.library() == null:
		p.move(tw, {"R": {"in": "head", "at": Vector3(0.0, -0.06, -0.07), "r": 0.6, "f": Vector3(-0.8, 0.5, 0), "p": Vector3(0, 0, 1)}}, 0.6, {"head_nod": 0.2, "jaw_add": 0.6})
		tw.tween_interval(1.2)
		return
	# de hand volgt de mond van dit hoofd (andere maten dan de acteur van de opname), de romp en het hoofd de opname
	var f: bool = actor.avatar.get_meta("frame", "m") == "f"
	var mouth := {"in": "head", "at": Vector3(0.0, -0.066, -0.085), "r": 0.55, "d": 0.03, "f": Vector3(-0.72, 0.68, 0.1), "p": Vector3(0.1, 0.0, 1), "e": Vector3(0.5, -0.85, -0.2), "arc": 0.02}
	var t := {"a": 0.0}
	tw.tween_callback(func(): t["a"] = 1.0)
	var start := 0.3
	var an: Animation = Poser.library().get_animation(("f_" if f else "m_") + "yawn")
	var stop := an.length - 0.5
	tw.set_parallel(true)
	tw.tween_callback(func():
		p._clip = an
		p._clip_t = start
		p._clip_rate = 1.25).set_delay(0.0)
	var dur := (stop - start) / 1.25
	tw.tween_property(p, "clip_w", 0.85, 0.45)
	tw.tween_callback(func(): p._begin("R", mouth)).set_delay(0.25)
	tw.tween_property(p, "u_r", 1.0, 0.75).from(0.0).set_delay(0.27)
	tw.tween_callback(func():
		p.face = {"smile": -0.2, "press": 0.0, "lid": 0.3, "br": 0.35, "bi": 0.3}).set_delay(0.5)
	tw.tween_property(actor, "jaw_add", 0.2, 0.4).set_delay(0.5)
	tw.tween_property(actor, "jaw_add", 0.85, 1.0).set_delay(0.95)
	tw.tween_callback(func():
		p.face = {"smile": -0.3, "press": 0.0, "lid": 0.0, "br": 0.5, "bi": 0.5}
		p.shape = {"EyeSquintLeft": 0.7, "EyeSquintRight": 0.7, "MouthFunnel": 0.3}).set_delay(1.1)
	tw.tween_property(actor, "jaw_add", 0.0, 0.6).set_delay(dur - 1.2)
	tw.tween_callback(func():
		p.face = {"smile": 0.0, "press": 0.5, "lid": 0.55}
		p.shape = {}).set_delay(dur - 0.9)
	tw.tween_property(p, "clip_w", 0.0, 0.6).set_delay(dur - 0.6)
	tw.set_parallel(false)
	tw.tween_interval(0.01)

## Met de knokkels op tafel; staand (geen tafel) met de knokkels in de andere handpalm.
static func _knock(actor, p, level: int, tw: Tween) -> void:
	p.look(tw, {"smile": 0.3, "br": 0.3, "press": 0.15})
	p.hand(tw, "R", "fist")
	var down: Dictionary
	var up: Dictionary
	if actor.seated:
		var x := 0.13
		var d: float = actor.rim_at(x) + 0.16
		var y: float = actor.table_surface(x, d)
		down = {"at": Vector3(x, y + 0.085, -d + 0.085), "f": Vector3(-0.12, -0.42, -0.9), "p": Vector3(0, -0.9, 0.4), "e": Vector3(0.75, -0.3, 0.4)}
		up = down.duplicate()
		up["at"] = down["at"] + Vector3(0, 0.11, 0.02)
		up["f"] = Vector3(-0.12, 0.1, -0.98)
		p.move(tw, {"R": up}, 0.4, {"lean_add": 0.07})
	else:
		var palm := {"in": "sh", "at": Vector3(-0.1, -0.33, -0.3), "r": 0.0, "f": Vector3(-0.85, 0.05, -0.5), "p": Vector3(0, 1, 0.1), "e": Vector3(0.6, -0.8, 0.5)}
		down = {"in": "sh", "at": Vector3(-0.07, -0.21, -0.28), "f": Vector3(-0.7, -0.45, -0.5), "p": Vector3(-0.3, -0.9, 0.2), "e": Vector3(0.9, -0.4, 0.2)}
		up = down.duplicate()
		up["at"] = down["at"] + Vector3(0.02, 0.1, 0.0)
		up["f"] = Vector3(-0.75, 0.05, -0.5)
		p.hand(tw, "L", "open")
		p.move(tw, {"R": up, "L": palm}, 0.42, {"lean_add": 0.04})
	glance(actor, aim(actor), 1.6)
	for k in 1 + level:
		p.move(tw, {"R": down}, 0.13, {"head_nod": -0.05}, Tween.EASE_IN)
		tw.tween_callback(func(): actor._ev("knock"))
		p.move(tw, {"R": up}, 0.2, {"head_nod": 0.0}, Tween.EASE_OUT)
	tw.tween_interval(0.3)

static func _bow(actor, p, level: int, tw: Tween) -> void:
	glance(actor, aim(actor), 0.9)
	p.look(tw, {"smile": 0.45, "press": 0.1, "lid": 0.7})
	p.hand(tw, "R", "soft")
	var on := {"in": "chest", "at": Vector3(0.0, -0.06, -0.13), "r": 0.55, "d": 0.03, "f": Vector3(-0.92, 0.35, -0.12), "p": Vector3(-0.1, 0, 1), "e": Vector3(0.8, -0.6, 0.0)}
	p.move(tw, {"R": on}, 0.5, {"head_nod": 0.04})
	var deep := (0.3 if actor.seated else 0.5) + 0.04 * level
	p.look(tw, {"smile": 0.4, "press": 0.1, "lid": 0.25})
	tw.tween_callback(func(): glance(actor, Vector3(0, 0.2, -1.2), 0.9))
	p.move(tw, {"R": on}, 0.55, {"lean_add": deep, "head_nod": -0.3})
	tw.tween_interval(0.3 + 0.08 * level)
	tw.tween_callback(func(): glance(actor, aim(actor), 1.2))
	p.look(tw, {"smile": 0.6, "press": 0.0})
	p.move(tw, {"R": on}, 0.55, {"lean_add": 0.0, "head_nod": 0.0})
	tw.tween_interval(0.1)
