extends "case_base.gd"
## Fichetrucs (game/avatar/emotes/tricks.gd): elke truc op elk niveau op Rocketbox- en MetaHuman-handen. De fiches zitten bij
## de vingers of zijn in de lucht, gaan nergens doorheen en verspringen niet; afbreken laat geen fiche en geen scheve hand
## achter; de eigen stapel blijft zoals hij was.

const App = preload("res://game/avatar/avatar_appearance.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const Tricks = preload("res://game/avatar/emotes/tricks.gd")
const Props = preload("res://game/avatar/emotes/props.gd")
const Items = preload("res://game/store/items_tricks.gd")
const Dims = preload("res://game/table_dims.gd")
const Hands = preload("test_hands.gd")
const DT := 1.0 / 60.0
const NEEDS_TREE := true
## r = Rocketbox-model, c = MetaHuman-gezicht; van allebei een man en een vrouw.
const WHO := ["r6", "r0", "c3", "c0"]

func _actor(who: String):
	var app
	if who[0] == "r":
		app = App.preset_for_model(int(who.substr(1)))
	else:
		app = App.preset_for_model(6)
		app.face = Cat.default_face(int(who.substr(1)))
	var n = Builder.new().build(app)
	var a := Actor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(a)
	a.setup(n, true, 7)
	var rim := PackedFloat32Array()
	for k in 13:
		rim.append(Dims.SEAT_RIM)
	a.set_rim(rim)
	a.set_process(false)
	a.cards_local = Hands.CARDS
	a.stack_local = Hands.STACK
	a.stack_cols = Hands.cols()
	for s in n.find_children("RigSync", "", true, false):
		s.set_process(false)
	for i in 60:
		_step(a)
	return a

func _free(a: Node) -> void:
	a.get_parent().remove_child(a)
	a.free()

## Een beeld met vaste tijdstap, in dezelfde volgorde als in het spel.
func _step(a) -> void:
	for tw in [a._g_tween, a._w_tween]:
		if tw != null and tw.is_valid():
			tw.pause()
			tw.custom_step(DT)
	a._update(DT)
	var p = a.get_node_or_null("TrickPlayer")
	if p != null:
		p.set_process(false)
		p.get_child(0).set_process(false)
		p.before()
	a.rig.sync(DT)
	if p != null and (p.running() or p._free > 0.0):
		p.after(DT)

func _start(a, key: String, level: int, fail := false):
	var p = Tricks.Player.of(a)
	p.n = 1 if fail else 2
	a.play_emote(Social.emote_index(key), level)
	a._g_tween.pause()
	return p

## Kleinste afstand van een punt tot een vingerkootje of de handpalm van de handen in de truc.
func _near(p, c: Vector3) -> float:
	var d := INF
	for s in p.hand:
		var h = p.hand[s]
		for f in 5:
			for k in 3:
				d = minf(d, c.distance_to(h.out(h.joint(f, k, 0.5))))
		d = minf(d, c.distance_to(h.out(h.v(0.05, 0, 0))))
	return d

## Gooit de meester de fiche van de vingerrol nu expres op (slot van niveau 3)?
static func popped(p) -> bool:
	return p.mem.has("plan") and Tricks.SCRIPTS["chip"][0]._step(p, p.t)[0] == "pop"

## Ruimte (m) tussen de schijf van fiche c en de huid van de dichtstbijzijnde vinger of handpalm; 0 of minder = raakt.
static func gap(p, c: MeshInstance3D) -> float:
	var pts := [c.transform.origin]
	for i in 16:
		var d := c.transform.basis * Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * Dims.CHIP_R
		pts.append(c.transform.origin + d)
		pts.append(c.transform.origin + d * 0.55)
	var out := INF
	for s in p.hand:
		var h = p.hand[s]
		var segs := []
		for f in 5:
			for k in 3:
				segs.append([h.out(h.joint(f, k, 0.0)), h.out(h.joint(f, k, 1.0)), 0.009 * h.thick])
			if f > 0:
				segs.append([h.out(h.v(0.0, 0, 0)), h.out(h.joint(f, 0, 0.0)), 0.014 * h.thick])
		for q in pts:
			for g in segs:
				out = minf(out, (q as Vector3).distance_to(Geometry3D.get_closest_point_to_segment(q, g[0], g[1])) - g[2])
	return out - Dims.CHIP_H * 0.5

func _run(who: String, a, key: String, level: int, fail: bool) -> void:
	var tag := "%s %s niveau %d%s" % [who, key, level, " (mislukt)" if fail else ""]
	var p = _start(a, key, level, fail)
	assert_eq(p.fail, fail, tag + " mislukt alleen als het de beurt is")
	var dur: float = p.dur
	assert_true(dur > 1.5 and dur < 12.0, "%s duurt %.1f s" % [tag, dur])
	var seen := false
	var deep := 0.0
	var jump := 0.0
	var far := 0.0               # langst achter elkaar los van een hand en niet op tafel
	var loose := 0.0
	var bad := false
	var before := {}
	for i in int(dur * 90.0):
		_step(a)
		if not p.running():
			break
		var away := false
		for j in p.chips.size():
			var m: MeshInstance3D = p.chips[j]
			if not m.visible:
				before.erase(j)
				continue
			seen = true
			var c := m.transform.origin
			if not m.transform.is_finite():
				bad = true
				break
			# laagste punt van de schijf boven het blad
			var n := m.transform.basis.y.normalized()
			var low := c.y - Dims.CHIP_R * sqrt(maxf(1.0 - n.y * n.y, 0.0)) - Dims.CHIP_H * 0.5 * absf(n.y)
			deep = maxf(deep, p.floor_at(c) - low)
			if before.has(j):
				jump = maxf(jump, c.distance_to(before[j]))
			before[j] = c
			if _near(p, c) > 0.06 and low > p.floor_at(c) + 0.012:
				away = true
		loose = loose + DT if away else 0.0
		far = maxf(far, loose)
	assert_true(seen, tag + " heeft een fiche")
	assert_true(not bad, tag + " geeft geldige standen")
	assert_true(deep < 0.006, "%s: fiche %.1f mm in het blad" % [tag, deep * 1000.0])
	assert_true(jump < 0.075, "%s: fiche verspringt %.0f mm" % [tag, jump * 1000.0])
	assert_true(far < 0.62, "%s: fiche %.2f s los in de lucht" % [tag, far])
	for i in 45:
		_step(a)
	_clean(a, tag)

func _clean(a, tag: String) -> void:
	assert_eq(a.has_meta(Props.META), false, tag + " laat niets achter")
	assert_eq(a.has_meta(Social.META), false, tag + " is klaar")
	var p = a.get_node("TrickPlayer")
	assert_true(not p.running() and p._free == 0.0 and p.chips.is_empty(), tag + " is helemaal los")
	for n in a.get_children():
		assert_true(not String(n.name).begins_with("TrickChips") or n.is_queued_for_deletion(), tag + " ruimt de fiches op")

func _keys() -> Array:
	return ["chip"] + Tricks.LIST.map(func(d): return d["key"])

func test_alle_trucs() -> void:
	for who in WHO:
		var a = _actor(who)
		for key in _keys():
			for level in [1, 2, 3]:
				_run(who, a, key, level, false)
			_run(who, a, key, 1, true)
		assert_eq(a.stack_local, Hands.STACK, who + " eigen stapel blijft liggen")
		assert_eq(a.cards_local, Hands.CARDS, who + " eigen kaarten blijven liggen")
		_free(a)

## Vinger- en handstand (t.o.v. de ouder) van beide armen; per arm eerst de hand, dan de vingers (PER in totaal).
const PER := 9
## Zo ver (rad) bewegen vingers in rust uit zichzelf (gemeten over 40 s zonder truc: 0,67; de pols beweegt met de mocap mee).
const FINGER_REST := 0.72
func _pose(a) -> Array:
	var out := []
	for s in ["R", "L"]:
		for b in ["Hand", "Finger0", "Finger01", "Finger1", "Finger11", "Finger2", "Finger21", "Finger4", "Finger41"]:
			out.append(a.rig.skel.get_bone_pose_rotation(a.rig._bi("Bip01 %s %s" % [s, b])))
	return out

func test_afbreken() -> void:
	for who in ["r6", "c3"]:
		var a = _actor(who)
		for i in 120:
			_step(a)
		var rest := _pose(a)
		for key in _keys():
			for part in [0.02, 0.2, 0.45, 0.7, 0.95]:
				for how in (["stop", "check"] if part == 0.45 else ["stop"]):
					var tag := "%s %s afgebroken (%s) op %d%%" % [who, key, how, part * 100]
					var p = _start(a, key, 1 + int(part * 10.0) % 3, part == 0.7)
					while p.t < p.dur * part:
						_step(a)
					if how == "stop":
						Social.stop(a)
					else:
						a.gesture_check()
					assert_true(not p.running(), tag + ": fiches meteen weg")
					var old := _pose(a)
					var turn := 0.0
					for i in 110:
						_step(a)
						var now := _pose(a)
						for k in now.size():
							turn = maxf(turn, (now[k] as Quaternion).angle_to(old[k]))
						old = now
					_clean(a, tag)
					assert_true(turn < 0.6, "%s: vinger of hand draait %.2f rad in een beeld" % [tag, turn])
					var off := 0.0
					for k in rest.size():
						if k % PER != 0:
							off = maxf(off, (old[k] as Quaternion).angle_to(rest[k]))
					assert_true(off < FINGER_REST, "%s: vinger staat %.2f rad anders dan in rust" % [tag, off])
					# de pols is weer van het personage zelf: een verstoorde stand is een beeld later weg
					for b in ["LeftHand", "RightHand"]:
						var n: Node3D = a.rig.bone(b)
						var was := n.basis.get_rotation_quaternion()
						n.basis = Basis(Vector3.UP, 2.0)
						_step(a)
						assert_true(n.basis.get_rotation_quaternion().angle_to(was) < 0.1, tag + ": pols weer vrij")
		_free(a)

## De oude vingerrol liet de fiche los van de hand zweven: nu raakt hij de hele tijd de hand, op elk niveau
## (behalve als de meester hem aan het eind opgooit en vangt).
func test_vingerrol_raakt_de_hand() -> void:
	for who in WHO:
		var a = _actor(who)
		assert_true(a._chip == null, "oude fiche bestaat niet")
		for level in [1, 2, 3]:
			var p = _start(a, "chip", level)
			var worst := 0.0
			var n := 0
			while p.running() and n < 1200:
				_step(a)
				n += 1
				if p.running() and p.chips[0].visible and not popped(p):
					worst = maxf(worst, gap(p, p.chips[0]))
			assert_true(a._chip == null, "de oude vingerrol (avatar_actor.gd) doet niet mee")
			assert_true(worst < 0.006, "%s niveau %d: fiche %.1f mm los van de hand" % [who, level, worst * 1000.0])
		_free(a)

## Wat er ook tussenkomt (inzet, all-in, fold, andere zit): de fiche is hetzelfde beeld weg en komt niet terug.
func test_spel_breekt_truc_af() -> void:
	for who in ["r6", "c3"]:
		var a = _actor(who)
		var bet := Hands.STACK + Vector3(0, 0, -0.2)
		var cuts := {
			"bet": func(): a.gesture_bet(Hands.STACK, bet), "allin": func(): a.gesture_allin(Hands.STACK, bet),
			"fold": func(): a.gesture_fold(Hands.CARDS), "peek": func(): a.gesture_peek(Hands.CARDS),
			"beurt": func(): Social.stop(a), "reikwijdte": func(): a.set_reach(a.reach),
		}
		for key in ["chip", "chip_shuffle", "chip_vanish"]:
			for c in cuts:
				var tag := "%s %s afgebroken door %s" % [who, key, c]
				var p = _start(a, key, 2)
				while p.t < p.dur * 0.5:
					_step(a)
				assert_true(p.running(), tag + ": truc loopt nog")
				cuts[c].call()
				_step(a)
				assert_true(not p.running(), tag + ": fiche meteen weg")
				for i in 420:
					_step(a)
				_clean(a, tag)
				assert_true(maxf(a.gw_r, a.gw_l) < 0.01 and not a.mocap.suspended, tag + ": armen weer vrij")
		_free(a)

## Een echte partij (game/table_view.gd, director, controller): beurten en inzetten breken trucs af. Apart proces.
func test_aan_de_echte_tafel() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/drivers/tricks_table.gd"], out, true)
	var text := "\n".join(out)
	assert_eq(code, 0, "exitcode van tricks_table: " + text.right(1500))
	assert_true(text.contains("TRICKS OK"), "trucs aan tafel: " + text.right(1500))
	assert_true(not text.contains("SCRIPT ERROR"), "geen scriptfouten: " + text.right(1500))

## Een truc na een truc: de tweede neemt het over zonder fiches van de eerste.
func test_truc_over_truc() -> void:
	var a = _actor("r6")
	_start(a, "chip_pass", 3)
	for i in 100:
		_step(a)
	var p = _start(a, "chip_shuffle", 2)
	_step(a)
	assert_eq(p.chips.size(), 8, "alleen de fiches van de nieuwe truc")
	assert_eq((a.get_meta(Props.META) as Array).size(), 1, "een groep spullen")
	for i in int(p.dur * 90.0) + 60:
		_step(a)
	_clean(a, "truc over truc")
	_free(a)

func test_niveaus_en_toeval() -> void:
	for key in _keys():
		var s = Tricks.SCRIPTS[key][0]
		assert_true(s.secs(1, true) != s.secs(1, false), key + ": een mislukte keer ziet er anders uit")
	# twee schermen met dezelfde speler: dezelfde keren gaan mis, en alleen bij een beginner
	var a = _actor("r6")
	var p = Tricks.Player.of(a)
	var l := []
	for level in [1, 1, 1, 1, 1, 1, 2, 3, 2, 3]:
		a.play_emote(Social.emote_index("chip_spin"), level)
		l.append(p.fail)
	assert_eq(l, [false, true, false, false, true, false, false, false, false, false])
	_free(a)

func test_winkel() -> void:
	var sold := Items.LIST.map(func(d): return d["data"]["emote"])
	assert_true(Tricks.LIST.size() >= 7, "minstens zeven nieuwe trucs")
	for key in _keys():
		assert_true(key in sold, key + " ligt in de winkel")
		assert_true(Tricks.SCRIPTS.has(key), key + " heeft een beweging")
	for d in Items.LIST:
		assert_true((d["price"] == 0) == (d["data"]["emote"] == "chip"), "alleen de knokkelrol is gratis")
		assert_true(d["price"] <= 2500, d["id"] + " prijs")
