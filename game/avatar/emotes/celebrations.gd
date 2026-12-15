extends RefCounted
## Winstmomenten (pakket P7), na een grote pot. Zelfde afspraken als tricks.gd; de handen gaan via poser.gd.
## AvatarDirector start ze zodra de winnaar de pot heeft binnengeharkt; kort genoeg voor de pauze tussen twee handen.

const Poser = preload("poser.gd")
const Props = preload("props.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const Dims = preload("res://game/table_dims.gd")

## Vorm: {"e": wire-nummer 300-399 (nooit hergebruiken), "key", "name", "kind": "celebration", "secs", "arms": "" | "R" | "L" | "RL"}
const LIST := [
	{"e": 300, "key": "fist", "name": "Fist pump", "kind": "celebration", "secs": 1.8, "arms": "R"},
	{"e": 301, "key": "hug", "name": "Hug the pot", "kind": "celebration", "secs": 2.1, "arms": "RL"},
	{"e": 302, "key": "rain", "name": "Make it rain", "kind": "celebration", "secs": 2.4, "arms": "RL"},
	{"e": 303, "key": "cool", "name": "Cool nod", "kind": "celebration", "secs": 2.0, "arms": "R"},
]
const TAKES := []
const RAIN := 24
const VALUES := [100, 500, 25, 1000, 100, 500]

static func play(actor, key: String, level: int, tw: Tween) -> void:
	var p = Poser.of(actor)
	match key:
		"fist": _fist(actor, p, level, tw)
		"hug": _hug(actor, p, level, tw)
		"rain": _rain(actor, p, level, tw)
		"cool": _cool(actor, p, level, tw)

static func _fist(actor, p, level: int, tw: Tween) -> void:
	p.look(tw, {"smile": 0.3, "press": 0.6, "bi": -0.5, "lid": 0.5})
	p.hand(tw, "R", "fist")
	var low := {"in": "sh", "at": Vector3(0.1, -0.24, -0.2), "f": Vector3(-0.2, 0.6, -0.75), "p": Vector3(-0.85, 0.1, 0.5), "e": Vector3(0.5, -0.7, 0.6), "arc": 0.06}
	var high := {"in": "sh", "at": Vector3(0.1, 0.32, -0.2), "f": Vector3(-0.05, 1, 0.05), "p": Vector3(-0.75, 0.0, 0.65), "e": Vector3(0.85, -0.3, -0.35)}
	var pull: Dictionary = high.duplicate()
	pull["at"] = Vector3(0.12, 0.2, -0.23)
	p.move(tw, {"R": low}, 0.36, {"lean_add": 0.08, "head_nod": -0.12, "roll_add": -0.03})
	p.look(tw, {"smile": 1.0, "press": 0.0, "bi": -0.15, "br": 0.5, "lid": 0.62})
	p.move(tw, {"R": high}, 0.24, {"lean_add": -0.1, "head_nod": 0.12, "roll_add": 0.05, "jaw_add": 0.38}, Tween.EASE_OUT)
	tw.tween_interval(0.16)
	for k in 1 + level:
		p.move(tw, {"R": pull}, 0.13, {"lean_add": -0.05}, Tween.EASE_IN)
		p.move(tw, {"R": high}, 0.16, {"lean_add": -0.09}, Tween.EASE_OUT)
	tw.tween_property(actor, "jaw_add", 0.1, 0.3)

## Armen om de eigen stapel (aan tafel) of om een berg fiches tegen de borst (staand).
static func _hug(actor, p, level: int, tw: Tween) -> void:
	p.hand(tw, "R", "soft")
	p.hand(tw, "L", "soft")
	p.look(tw, {"smile": 0.9, "br": 0.5, "press": 0.0})
	if not actor.seated or actor.stack_local == null:
		var c := Vector3(0.0, -0.21, -0.27)
		tw.tween_callback(func(): _heap(actor, p, c))
		var r := {"in": "chest", "at": Vector3(-0.03, -0.25, -0.385), "r": 0.5, "d": 0.02, "f": Vector3(-0.97, 0.1, -0.1), "p": Vector3(-0.1, 0.1, 1), "e": Vector3(0.9, -0.6, -0.1)}
		var l: Dictionary = r.duplicate()
		l["at"] = Vector3(-0.03, -0.15, -0.375)
		p.move(tw, {"R": r, "L": l}, 0.55, {"lean_add": 0.02})
		p.look(tw, {"smile": 1.0, "lid": 0.05, "br": 0.35, "hr": 0.16, "press": 0.1})
		p.move(tw, {"R": r, "L": l}, 0.35, {"head_nod": -0.2})
		for k in 1 + level:
			tw.tween_property(actor, "roll_add", 0.06, 0.28)
			tw.tween_property(actor, "roll_add", -0.06, 0.34)
		tw.tween_property(actor, "roll_add", 0.0, 0.2)
		return
	var s: Vector3 = actor.stack_local
	var half := 0.075                  # halve breedte van de stapel, met wat ruimte
	for col in actor.stack_cols:
		if Vector2(col[0] - s.x, col[1] - s.z).length() < 0.16:
			half = maxf(half, absf(col[0] - s.x) + 0.05)
	actor.guard.chips_ok = true
	actor._glance_local(s, 2.6)
	var y: float = Dims.TOP_Y + 0.055
	# onderarmen om de stapel heen, handen erachter over elkaar
	var wide_r := {"at": Vector3(s.x + half + 0.07, y + 0.05, s.z - 0.04), "f": Vector3(-0.35, 0, -1), "p": Vector3(-1, -0.1, 0.35), "e": Vector3(0.95, -0.1, 0.2), "arc": 0.04}
	var wide_l := {"at": Vector3(-(s.x - half - 0.07), y + 0.05, s.z - 0.04), "f": Vector3(-0.35, 0, -1), "p": Vector3(-1, -0.1, 0.35), "e": Vector3(0.95, -0.1, 0.2), "arc": 0.04}
	var in_r := {"at": Vector3(s.x + half + 0.03, y, s.z - 0.075), "f": Vector3(-0.95, 0.0, -0.3), "p": Vector3(-0.3, -0.05, 0.95), "e": Vector3(0.95, 0.05, 0.1)}
	var in_l := {"at": Vector3(-(s.x - half - 0.03), y, s.z - 0.1), "f": Vector3(-0.95, 0.0, -0.3), "p": Vector3(-0.3, -0.05, 0.95), "e": Vector3(0.95, 0.05, 0.1)}
	var turn := -clampf(s.x, -0.2, 0.2)
	p.move(tw, {"R": wide_r, "L": wide_l}, 0.42, {"lean_add": 0.16, "spine_yaw_add": turn})
	p.look(tw, {"smile": 1.0, "lid": 0.08, "br": 0.35, "hr": 0.16 * signf(turn + 0.001), "press": 0.1})
	p.move(tw, {"R": in_r, "L": in_l}, 0.36, {"lean_add": 0.3, "head_nod": -0.18})
	for k in level:
		tw.tween_property(actor, "roll_add", 0.05, 0.3)
		tw.tween_property(actor, "roll_add", -0.05, 0.36)
	tw.tween_property(actor, "roll_add", 0.0, 0.2)
	p.look(tw, {"smile": 0.9, "br": 0.5})
	p.move(tw, {"R": wide_r, "L": wide_l}, 0.3, {"lean_add": 0.12, "head_nod": 0.0})

static func _chip(value: int) -> MeshInstance3D:
	ChipStack._ensure()
	var m := MeshInstance3D.new()
	m.mesh = ChipStack._mesh
	m.material_override = ChipStack._mats[value]
	return m

## Een bergje fichekolommen voor de borst (staand), meebewegend met de romp.
static func _heap(actor, p, at: Vector3) -> void:
	var n := Node3D.new()
	var cols := [[0.0, 0.0, 17], [0.042, 0.004, 13], [-0.042, 0.002, 15], [0.021, 0.038, 12], [-0.021, 0.038, 14], [0.021, -0.036, 10], [-0.022, -0.035, 11]]
	for c in cols.size():
		for k in cols[c][2]:
			var m := _chip(VALUES[c % VALUES.size()])
			m.position = Vector3(cols[c][0] + sin(k * 2.1 + c) * 0.0012, k * Dims.CHIP_H, cols[c][1])
			m.rotation.y = k * 1.7 + c
			n.add_child(m)
	Props.add(actor, n, "")
	n.scale = Vector3.ONE * 0.01
	n.create_tween().tween_property(n, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	p.tick = func(_dt):
		if is_instance_valid(n):
			var c: Transform3D = p.chest()
			n.transform = Transform3D(Basis(c.basis.get_rotation_quaternion()).scaled(n.scale), c * at)

## Twee handen vol fiches omhoog en laten vallen. Aan tafel vallen ze terug op de eigen stapel, staand op de grond.
static func _rain(actor, p, level: int, tw: Tween) -> void:
	var table: bool = actor.seated and actor.stack_local != null
	var s: Vector3 = actor.stack_local if table else Vector3(0.0, 0.0, -0.4)
	p.hand(tw, "R", "cup")
	p.hand(tw, "L", "cup")
	p.look(tw, {"smile": 0.7, "br": 0.5, "press": 0.0})
	var scoop_r := {"in": "sh", "at": Vector3(-0.07, -0.3, -0.3), "f": Vector3(-0.35, 0.1, -0.9), "p": Vector3(-0.5, 0.85, 0.2), "e": Vector3(0.6, -0.8, 0.4)}
	var scoop_l: Dictionary = scoop_r
	if table:
		actor.guard.chips_ok = true
		actor._glance_local(s, 0.7)
		scoop_r = {"at": Vector3(s.x + 0.1, Dims.TOP_Y + 0.075, s.z + 0.04), "f": Vector3(-0.35, -0.15, -0.9), "p": Vector3(-0.85, 0.3, 0.2), "e": Vector3(0.8, -0.4, 0.3), "arc": 0.03}
		scoop_l = {"at": Vector3(-(s.x - 0.1), Dims.TOP_Y + 0.075, s.z + 0.04), "f": Vector3(-0.35, -0.15, -0.9), "p": Vector3(-0.85, 0.3, 0.2), "e": Vector3(0.8, -0.4, 0.3), "arc": 0.03}
	var up := {"in": "sh", "at": Vector3(0.1, 0.2, -0.31), "f": Vector3(-0.15, 0.45, -0.85), "p": Vector3(-0.35, 0.85, 0.35), "e": Vector3(0.7, -0.75, 0.0)}
	var open: Dictionary = up.duplicate()
	open["at"] = Vector3(0.17, 0.27, -0.3)
	open["f"] = Vector3(0.35, 0.75, -0.6)
	open["p"] = Vector3(-0.2, 0.6, -0.75)
	var chips: Array = []
	p.move(tw, {"R": scoop_r, "L": scoop_l}, 0.42, {"lean_add": 0.12 if table else 0.03})
	tw.tween_callback(func(): _handful(actor, p, chips, RAIN + 4 * level))
	tw.tween_interval(0.05)
	tw.tween_callback(func(): actor._glance_local(Vector3(s.x * 0.5, 1.65, -0.6), 1.2))
	p.move(tw, {"R": up, "L": up}, 0.36, {"lean_add": -0.04, "head_nod": 0.1})
	p.look(tw, {"smile": 1.0, "br": 0.8, "press": 0.0})
	p.hand(tw, "R", "open")
	p.hand(tw, "L", "open")
	tw.tween_callback(func(): _drop(actor, chips, s, table))
	p.move(tw, {"R": open, "L": open}, 0.3, {"jaw_add": 0.4, "lean_add": -0.08}, Tween.EASE_OUT)
	tw.tween_interval(0.75)
	tw.tween_callback(func(): actor._glance_local(s + Vector3(0, 0.8 if not table else 0.0, 0), 1.0))
	tw.tween_property(actor, "jaw_add", 0.12, 0.35)

## Fiches in de holte van beide handen; ze volgen de hand tot _drop().
static func _handful(actor, p, chips: Array, count: int) -> void:
	for k in count:
		var m := _chip(VALUES[k % VALUES.size()])
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Props.add(actor, m, "")
		var a := k * 2.4
		chips.append({"n": m, "side": "R" if k % 2 == 0 else "L", "held": true,
			"off": Vector3(0, -0.085, 0) + Vector3(0, sin(a), cos(a)) * 0.011 * sqrt(float(k % 9)), "h": 0.028 + (k / 2) * 0.0025,
			"rot": Vector3(sin(a) * 0.35, a, cos(a * 1.3) * 0.35)})
	p.tick = func(_dt):
		for c in chips:
			if c["held"] and is_instance_valid(c["n"]):
				var sg := 1.0 if c["side"] == "R" else -1.0
				var h: Transform3D = actor.local_xf(actor.rig.bone("RightHand" if sg > 0.0 else "LeftHand"))
				c["n"].transform = Transform3D(h.basis.orthonormalized() * Basis.from_euler(Vector3(0, 0, PI * 0.5)) * Basis.from_euler(c["rot"]),
					h * (c["off"] + Vector3(-sg * c["h"], 0, 0)))

## Loslaten: elke fiche krijgt een klein zetje omhoog, valt en tolt; op tafel verdwijnt hij in de stapel.
static func _drop(actor, chips: Array, s: Vector3, table: bool) -> void:
	for k in chips.size():
		var c: Dictionary = chips[k]
		var m: Node3D = c["n"]
		if not is_instance_valid(m) or not m.is_inside_tree():
			continue
		c["held"] = false
		var from: Vector3 = m.position
		var a := k * 2.4
		var to := s + Vector3(cos(a), 0, sin(a)) * 0.011 * sqrt(float(k)) + Vector3(0, 0.012, 0)
		if table:
			to.y = Dims.TOP_Y + 0.03
		else:
			to = Vector3(from.x * 1.5 + cos(a) * 0.12, 0.004, from.z - 0.1 + sin(a) * 0.12)
		var up := 0.06 + 0.1 * absf(sin(k * 1.9))          # zetje omhoog (m)
		var spin := Vector3(5.0 + k % 5, 2.0, 4.0 + k % 3) * (1.0 if k % 2 == 0 else -1.0)
		var rot: Vector3 = m.rotation
		var vy := sqrt(2.0 * 9.8 * up)
		var fall := (vy + sqrt(vy * vy + 2.0 * 9.8 * maxf(from.y - to.y, 0.0))) / 9.8
		var t: Tween = m.create_tween()
		t.tween_interval(k * 0.03)
		t.tween_method(func(x: float):
			var sec := x * fall
			m.position = Vector3(lerpf(from.x, to.x, x), from.y + vy * sec - 4.9 * sec * sec, lerpf(from.z, to.z, x))
			m.rotation = rot + spin * sec * (1.0 if x < 0.97 else 0.97), 0.0, 1.0, fall)
		if table:
			t.tween_callback(func():
				m.visible = false
				if k % 3 == 0:
					actor._ev("chip_fiddle"))
		else:
			t.tween_callback(func(): m.rotation = Vector3(0, a, 0))

## Koel knikje: kin omhoog, scheve glimlach, en (motion capture) een stofje van de schouder vegen.
static func _cool(actor, p, level: int, tw: Tween) -> void:
	var at := Vector3(0.0, 1.3, -2.0)
	actor._glance_local(at, 1.6)
	p.look(tw, {"smile": 0.45, "asym": 1.0, "press": 0.15, "lid": 0.58, "br": 0.1, "hr": 0.05})
	tw.tween_property(actor, "head_nod", 0.16, 0.3)
	tw.parallel().tween_property(actor, "lean_add", -0.08, 0.35)
	tw.tween_property(actor, "head_nod", 0.0, 0.34)
	p.hand(tw, "R", "soft")
	# de hand veegt over de eigen linkerschouder, het hoofd kijkt er even naar
	var sh := {"in": "chest", "at": Vector3(-0.15, 0.045, -0.1), "r": 0.8, "d": 0.02, "f": Vector3(-0.75, 0.35, 0.45), "p": Vector3(-0.1, -0.8, 0.6), "e": Vector3(0.1, -0.75, -0.65), "arc": 0.02}
	var out: Dictionary = sh.duplicate()
	out["at"] = Vector3(-0.2, 0.06, -0.14)
	out["f"] = Vector3(-0.9, 0.5, 0.1)
	out["arc"] = 0.015
	tw.tween_callback(func(): actor._glance_local(p.shoulder("L") + Vector3(-0.15, -0.05, -0.12), 0.8))
	p.move(tw, {"R": sh}, 0.42, {"head_shake": 0.2, "head_nod": -0.08})
	for k in 1 + level:
		p.move(tw, {"R": out}, 0.13, {}, Tween.EASE_OUT)
		p.move(tw, {"R": sh}, 0.15)
	tw.tween_callback(func(): actor._glance_local(at, 1.4))
	p.look(tw, {"smile": 0.6, "asym": 1.0, "press": 0.0, "br": 0.35, "lid": 0.7})
	p.move(tw, {"R": out}, 0.16, {"head_shake": 0.0, "head_nod": 0.06}, Tween.EASE_OUT)
