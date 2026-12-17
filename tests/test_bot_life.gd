extends "case_base.gd"
## Tests voor "bots die leven": tells (vast per personage, deterministisch per seed, met ruis), de idle-planner
## (hooguit twee tegelijk), de blik (ogen eerst, hoofd volgt; prioriteiten) en gebaren zonder lege tweens.

const Tells = preload("res://game/avatar/avatar_tells.gd")
const Idle = preload("res://game/avatar/avatar_idle.gd")
const Temperament = preload("res://game/avatar/avatar_temperament.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const ProcBuilder = preload("res://game/avatar/procedural_avatar_builder.gd")
const RbBuilder = preload("res://game/avatar/rocketbox_avatar_builder.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const NEEDS_TREE := true     # echte tweens (custom_step) werken pas als de wortel in de boom zit; zie run_tests.gd

func _tree_root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root

func _tells(person: String, seed_value := 0):
	var t = Tells.new()
	t.setup(person, Temperament.for_person(person, RandomNumberGenerator.new()), seed_value)
	return t

# ------------------------------------------------------------------ tells

func test_tells_deterministisch_per_seed() -> void:
	var a = _tells("Victor", 1234)
	var b = _tells("Victor", 1234)
	var c = _tells("Victor", 999)
	var src := RandomNumberGenerator.new()
	src.seed = 42
	var same := true
	var differs := false
	for i in 80:
		var s := src.randf()
		var ag := src.randf() < 0.4
		var ra: Dictionary = a.read(s, ag)
		var rb: Dictionary = b.read(s, ag)
		var rc: Dictionary = c.read(s, ag)
		same = same and ra == rb
		differs = differs or ra != rc
	assert_true(same, "zelfde personage + seed: precies dezelfde tells")
	assert_true(differs, "andere seed: andere ruis")
	assert_eq(c.kinds, a.kinds, "de soort tells hangt niet van de seed af, alleen van het personage")

func test_tells_vast_per_personage_en_passend_bij_temperament() -> void:
	var sets := {}
	for p in AvatarAppearance.presets():
		var t1 = _tells(p.name)
		var t2 = _tells(p.name)
		assert_eq(t1.kinds, t2.kinds, "%s: altijd dezelfde tells" % p.name)
		assert_eq(t1.honesty, t2.honesty)
		assert_eq(t1.kinds.size(), 2, "%s: twee eigen tells" % p.name)
		assert_true(t1.kinds[0] != t1.kinds[1], "%s: twee verschillende tells" % p.name)
		var pool: Array = Tells.POOL[Temperament.for_person(p.name, RandomNumberGenerator.new())]
		assert_true(pool.has(t1.kinds[0]) and pool.has(t1.kinds[1]), "%s: tells passen bij het temperament" % p.name)
		assert_true(t1.honesty >= 0.6 and t1.honesty <= 0.8, "%s: eerlijkheid 60-80%% (%.2f)" % [p.name, t1.honesty])
		var k: Array = t1.kinds.duplicate()
		k.sort()
		sets[str(k)] = true
	assert_true(sets.size() >= 4, "niet iedereen heeft dezelfde tells (%d combinaties)" % sets.size())

func test_tells_leerbaar_maar_niet_betrouwbaar() -> void:
	var t = _tells("Isa", 7)
	var n := 3000
	var strong_shown := 0
	var bluff_shown := 0
	for i in n:
		var r: Dictionary = t.read(0.9, false)
		assert_eq(r["state"], "strong")
		if r["shown"] == "strong":
			strong_shown += 1
		var r2: Dictionary = t.read(0.15, true)
		assert_eq(r2["state"], "bluff", "zwak maar inzetten is bluf")
		if r2["shown"] == "bluff":
			bluff_shown += 1
		# subtiel: binnen de grenzen
		assert_true(absf(r2["calm"]) <= 1.0 and r2["speed"] >= 0.6 and r2["speed"] <= 1.6)
	var fs := float(strong_shown) / n
	var fb := float(bluff_shown) / n
	assert_true(fs > 0.6 and fs < 0.97, "sterk zichtbaar in %.0f%% (meestal, niet altijd)" % (fs * 100.0))
	assert_true(fb > 0.6 and fb < 0.97, "bluf zichtbaar in %.0f%%" % (fb * 100.0))
	assert_eq(Tells.state_of(0.5, true), "neutral")
	assert_eq(Tells.state_of(0.2, false), "weak")

func test_tells_signalen_volgen_de_soort() -> void:
	# een personage met stare_chips kijkt bij een sterke hand naar zijn fiches; zonder die tell nooit
	var with_stare = null
	var without = null
	for p in AvatarAppearance.presets():
		var t = _tells(p.name, 5)
		if t.has("stare_chips") and with_stare == null:
			with_stare = t
		elif not t.has("stare_chips") and without == null:
			without = t
	assert_true(with_stare != null and without != null, "beide soorten personages bestaan")
	var stares := 0
	for i in 200:
		if with_stare.read(0.95, false)["chip_stare"] > 0.0:
			stares += 1
		assert_eq(without.read(0.95, false)["chip_stare"], 0.0)
	assert_true(stares > 100, "met een sterke hand meestal naar de fiches (%d/200)" % stares)

# ------------------------------------------------------------------ idle-planner

func _simulate_idles(seed_value: int, eligible: Array, secs := 600.0) -> Dictionary:
	var idle = Idle.new()
	idle.setup(eligible.size(), seed_value)
	var tempers := [0, 1, 2, 0, 1, 2]
	var t := 0.0
	var max_active := 0
	var starts: Array = []
	var kinds := {}
	while t < secs:
		var p: Dictionary = idle.pick(t, eligible, tempers)
		if not p.is_empty():
			idle.started(p["seat"], p["kind"], t)
			starts.append([snappedf(t, 0.01), p["seat"], p["kind"]])
			kinds[p["kind"]] = true
		max_active = maxi(max_active, idle.active_count(t))
		t += 0.1
	return {"max": max_active, "starts": starts, "kinds": kinds}

func test_idle_hooguit_twee_tegelijk() -> void:
	var r := _simulate_idles(11, [false, true, true, true, true, true])
	assert_true(r["max"] <= Idle.MAX_ACTIVE, "hooguit %d tegelijk (was %d)" % [Idle.MAX_ACTIVE, r["max"]])
	assert_eq(Idle.MAX_ACTIVE, 2)
	assert_true(r["starts"].size() > 20, "er gebeurt wel iets (%d idles in 10 min)" % r["starts"].size())
	assert_eq(r["kinds"].size(), Idle.KINDS.size(), "alle soorten idles komen voor")
	var prev := -100.0
	var min_gap := 100.0
	for s in r["starts"]:
		min_gap = minf(min_gap, s[0] - prev)
		prev = s[0]
		assert_true(s[1] != 0, "stoel 0 (mens) doet nooit een idle")
	assert_true(min_gap >= 2.4, "rust tussen twee starts (%.1f s)" % min_gap)

func test_idle_deterministisch_per_seed() -> void:
	var el := [false, true, true, true, true, true]
	assert_eq(_simulate_idles(5, el, 200.0)["starts"], _simulate_idles(5, el, 200.0)["starts"])
	assert_true(_simulate_idles(5, el, 200.0)["starts"] != _simulate_idles(6, el, 200.0)["starts"])

func test_idle_annuleren_en_stilte() -> void:
	var idle = Idle.new()
	idle.setup(3, 3)
	var p: Dictionary = {}
	var t := 0.0
	while p.is_empty() and t < 60.0:
		p = idle.pick(t, [true, true, true], [0, 1, 2])
		t += 0.1
	assert_true(not p.is_empty())
	idle.started(p["seat"], p["kind"], t)
	assert_true(idle.is_active(p["seat"], t + 0.5))
	idle.cancel(p["seat"], t + 0.5)
	assert_true(not idle.is_active(p["seat"], t + 0.6), "aan de beurt: idle afgebroken")
	idle.hush(t, 30.0)
	assert_true(idle.pick(t + 10.0, [true, true, true], [0, 1, 2]).is_empty(), "showdown: even niemand")

# ------------------------------------------------------------------ actor: blik, tells, idles

func _proc_actor(look := 2):
	var a := Actor.new()
	_tree_root().add_child(a)
	a.setup(ProcBuilder.new().build(AvatarAppearance.presets()[look]), true, 3)
	return a

func _rb_actor(model := 2):
	var a := Actor.new()
	_tree_root().add_child(a)
	a.setup(RbBuilder.new().build(AvatarAppearance.preset_for_model(model)), true, 7)
	return a

func _cleanup(a: Node) -> void:
	_tree_root().remove_child(a)
	a.free()

func test_blik_ogen_eerst_hoofd_volgt() -> void:
	var a = _proc_actor()
	for i in 20:
		a._update(0.03)
	a.look_at_point(Vector3(2.5, 1.3, -1.2), 4.0)     # flink opzij
	for i in 3:
		a._update(0.03)
	var eye_early: float = absf(a._eye_yaw)
	var head_early: float = absf(a._head_yaw)
	assert_true(eye_early > 0.2, "ogen springen meteen (%.2f)" % eye_early)
	assert_true(head_early < 0.15, "hoofd nog bijna stil (%.2f)" % head_early)
	for i in 60:
		a._update(0.03)
	assert_true(absf(a._head_yaw) > 0.4, "hoofd draait bij (%.2f)" % absf(a._head_yaw))
	assert_true(absf(a._eye_yaw) < eye_early, "ogen centreren terwijl het hoofd draait")
	_cleanup(a)

func test_blik_prioriteit_en_uitgesteld() -> void:
	var a = _proc_actor()
	var p_gesture := Vector3(0.0, 0.8, -0.5)
	a.look_at_point(p_gesture, 2.0, 3)
	a.look_at_point(Vector3(3, 1.4, 0), 2.0, 0)
	assert_eq(a.gaze_target(), p_gesture, "rondkijken onderbreekt het kijken naar de eigen hand niet")
	a.look_at_point(Vector3(-3, 1.4, 0), 2.0, 3)
	assert_eq(a.gaze_target(), Vector3(-3, 1.4, 0), "gelijke prioriteit mag wel")
	for i in 80:
		a._update(0.03)
	assert_true(a.gaze_target() == null, "blik loopt af")
	a.look_later(Vector3(1, 1.4, -2), 1.0, 0.3)
	a._update(0.1)
	assert_true(a.gaze_target() == null, "nog niet: reactietijd")
	for i in 10:
		a._update(0.05)
	assert_eq(a.gaze_target(), Vector3(1, 1.4, -2), "na de reactietijd wel")
	_cleanup(a)

func test_tell_rust_en_tempo() -> void:
	var a = _rb_actor(2)
	var base: float = a.mocap.fidget_scale
	a.set_calm(1.0, 10.0)
	for i in 60:
		a._update(0.05)
	assert_true(a.calm() > 0.8, "stil (%.2f)" % a.calm())
	assert_true(a.mocap.fidget_scale > base * 1.5, "minder friemelen")
	for i in 260:
		a._update(0.05)
	assert_true(absf(a.calm()) < 0.05, "na afloop weer gewoon")
	a.next_gesture_speed(1.4)
	var c := Vector3(0.1, 0.79, -0.45)
	a.gesture_bet(c, c + Vector3(0, 0, -0.2))
	assert_true(a.last_gesture_speed > 1.1 * sqrt(a._tempo()), "bluf-tell: vlotter inzetten")
	a.gesture_check()
	assert_true(a.last_gesture_speed < 1.05 * sqrt(a._tempo()) * 1.2, "tempo geldt alleen voor het eerstvolgende gebaar")
	_cleanup(a)

## "Tween started with no Tweeners": gebaren zonder armen (knikken, hoofdschudden, verloren) maakten met mocap een
## lege tween voor het armgewicht.
func test_gebaar_zonder_armen_geen_lege_tween() -> void:
	var a = _rb_actor(2)
	assert_true(a.mocap != null, "mocap actief")
	a.gesture_lose()
	assert_true(a._w_tween == null, "verloren: geen armtween")
	a.play_emote(Social.NOD)
	assert_true(a._w_tween == null, "knikken: geen armtween")
	a.play_emote(Social.SHAKE)
	assert_true(a._w_tween == null, "hoofdschudden: geen armtween")
	a.play_emote(Social.THUMB)
	assert_true(a._w_tween != null and a._w_tween.is_valid(), "duim omhoog neemt de arm wel over")
	_cleanup(a)

func test_idle_gebaren_zonder_fouten() -> void:
	var a = _rb_actor(6)
	var events: Array = []
	a.gesture_event.connect(func(k): events.append(k))
	var s := Vector3(0.2, 0.79, -0.45)
	a.stack_local = s
	a.gesture_stack(s)
	assert_true(a._g_tween.is_valid())
	a.gesture_riffle(s)
	a.look_out(1.0, 3.0)
	assert_true(a.gaze_target() != null, "kijkt naar het uitzicht")
	for i in 40:
		a._update(0.05)
	assert_true(a.hand_r.is_finite() and a.hand_l.is_finite())
	a._g_tween.kill()
	a._w_tween.kill()
	a.gw_r = 0.0
	a.gw_l = 0.0
	var before: String = a.rest_kind
	assert_true(a.shift_arms(), "armen verleggen")
	assert_true(a.rest_kind != before, "andere rusthouding")
	_cleanup(a)

## Nieuw leven (leven-2027): handfriemel, voet-tik en knipper-teller werken zonder fouten.
func test_leven_friemel_voet_en_knipper() -> void:
	var a = _rb_actor(2)
	assert_true(a._blink_next > 0.0 and "_blink_count" in a, "knipper-teller aanwezig")
	var ok: bool = a.gesture_hand_fidget()
	assert_true(ok, "handfriemel begint")
	assert_true(a._g_tween != null and a._g_tween.is_valid(), "eigen tween voor de friemel")
	for i in 35:
		a._update(0.05)
	assert_true(a.hand_r.is_finite() and a.hand_l.is_finite(), "handdoelen blijven geldig")
	assert_true("leg_tap" in a.rig, "rig heeft voet-tik")
	a._foot_next = a._t
	var seen := false
	for i in 60:
		a._update(0.05)
		if absf(float(a.rig.leg_tap["Left"])) + absf(float(a.rig.leg_tap["Right"])) > 0.0005:
			seen = true
	assert_true(seen, "voet tikt even")
	_cleanup(a)

## Pols natuurlijk (pols-2027): de draaiing van de hand om de onderarm (pronatie) gebeurt in de onderarm, niet
## als een twist in het polsgewricht, en de pols buigt nooit voorbij de natuurlijke grens. Geldt in elke
## rusthouding en bij elk gebaar (het gebrek was een pols die ~130 gr. gedraaid en ~90 gr. omgeklapt stond).
func _pols_meting(a, side: String) -> Array:
	var pre := "Left" if side == "L" else "Right"
	var lx: Transform3D = a.local_xf(a.rig.bone(pre + "LowerArm"))
	var hx: Transform3D = a.local_xf(a.rig.bone(pre + "Hand"))
	var fdir: Vector3 = -(lx.basis.y).normalized()
	var hdir: Vector3 = -(hx.basis.y).normalized()
	var ang := fdir.angle_to(hdir)
	var xh: Vector3 = hx.basis.x - fdir * hx.basis.x.dot(fdir)
	var xl: Vector3 = lx.basis.x - fdir * lx.basis.x.dot(fdir)
	var tw := 0.0
	if xh.length() > 0.01 and xl.length() > 0.01:
		xh = xh.normalized()
		xl = xl.normalized()
		tw = atan2(xl.cross(xh).dot(fdir), xl.dot(xh))
	return [ang, absf(tw)]

func test_pols_natuurlijk_in_rust_en_gebaren() -> void:
	var dims = preload("res://game/table_dims.gd")
	var cards := Vector3(0.0, dims.TOP_Y, -(dims.SEAT_RIM + 0.135))
	var stack := Vector3(0.17, dims.TOP_Y, -(dims.SEAT_RIM + 0.095))
	var bet := Vector3(-0.03, dims.TOP_Y, -(dims.SEAT_RIM + 0.28))
	var dt := 1.0 / 60.0
	var max_bend := 0.0
	var max_tw := 0.0
	var where := ""
	for model in [0, 2, 5]:
		var a = _rb_actor(model)
		var rim := PackedFloat32Array()
		for k in 13:
			rim.append(dims.SEAT_RIM)
		a.set_rim(rim)
		a.set_process(false)
		a.cards_local = cards
		a.stack_local = stack
		for kind in ["rail", "fold", "cards", "mocap"]:
			a._switch_rest(kind)
			a._rest_next = 1.0e9
			for i in 150:
				a._update(dt)
			for side in ["R", "L"]:
				var m: Array = _pols_meting(a, side)
				if m[0] > max_bend:
					max_bend = m[0]
					where = "model %d rust %s %s" % [model, kind, side]
				max_tw = maxf(max_tw, m[1])
		for g in ["peek", "fold", "bet", "allin", "check", "fiddle", "stack", "riffle", "collect"]:
			a._switch_rest("rail")
			a._rest_next = 1.0e9
			for i in 90:
				a._update(dt)
			match g:
				"peek": a.gesture_peek(cards)
				"fold": a.gesture_fold(cards)
				"bet": a.gesture_bet(stack, bet)
				"allin": a.gesture_allin(stack, bet)
				"check": a.gesture_check()
				"fiddle": a.gesture_fiddle(stack)
				"stack": a.gesture_stack(stack)
				"riffle": a.gesture_riffle(stack)
				"collect": a.gesture_collect(bet, stack)
			for n in 150:
				for t in [a._w_tween, a._g_tween]:
					if t != null and t.is_valid():
						t.custom_step(dt)
				a._update(dt)
				for side in ["R", "L"]:
					var m: Array = _pols_meting(a, side)
					if m[0] > max_bend:
						max_bend = m[0]
						where = "model %d gebaar %s %s" % [model, g, side]
					max_tw = maxf(max_tw, m[1])
		_cleanup(a)
	assert_true(max_bend <= 1.02, "pols buigt hooguit ~58 gr: %.0f gr (%s)" % [rad_to_deg(max_bend), where])
	assert_true(max_tw <= 0.30, "geen twist in de pols (max %.0f gr, %s)" % [rad_to_deg(max_tw), where])

# ------------------------------------------------------------------ review-gedrag (VT-043 t/m VT-060, VT-131/132/134/135/140)

func _step_actor(a, secs: float, dt := 1.0 / 60.0) -> void:
	var n := int(secs / dt)
	for i in n:
		for t in [a._w_tween, a._g_tween]:
			if t != null and t.is_valid():
				t.custom_step(dt)
		a._update(dt)

func _rim_actor(model := 2):
	var dims = preload("res://game/table_dims.gd")
	var a = _rb_actor(model)
	var rim := PackedFloat32Array()
	for k in 13:
		rim.append(dims.SEAT_RIM)
	a.set_rim(rim)
	a.set_process(false)
	return a

## VT-043: de kijkbeweging raakt met de vingertoppen de binnenhoek van het kaartpaar (contactpunt) en tilt de
## hoek op; de andere hand schermt af.
func test_peek_raakt_kaarthoek() -> void:
	var dims = preload("res://game/table_dims.gd")
	var a = _rim_actor(2)
	var cards := Vector3(0.0, dims.TOP_Y, -(dims.SEAT_RIM + 0.135))
	var events: Array = []
	a.gesture_event.connect(func(k): events.append(k))
	a.gesture_peek(cards)
	_step_actor(a, 0.95)
	var hand: Transform3D = a.local_xf(a.rig.bone("RightHand"))
	var fdir: Vector3 = -(hand.basis.y).normalized()
	var tip: Vector3 = hand.origin + fdir * Actor.HAND_LEN
	var corner := Vector3(cards.x + 0.028, dims.TOP_Y + 0.012, cards.z + 0.044)
	var d := Vector2(tip.x - corner.x, tip.z - corner.z).length()
	assert_true(d < 0.075, "vingertoppen bij de kaarthoek (%.3f m)" % d)
	assert_true(absf(tip.y - corner.y) < 0.09, "vinger op kaarthoogte (%.3f m)" % absf(tip.y - corner.y))
	assert_true(events.has("peek_lift"), "hoek gaat omhoog tijdens het kijken")
	_step_actor(a, 1.6)
	assert_true(events.has("peek_drop"), "hoek gaat terug omlaag")
	_cleanup(a)

## VT-053: check is twee duidelijke knokkeltikken op een vrij stuk vilt, niet bij de stapel of de kaarten.
func test_check_twee_klops_op_vilt() -> void:
	var dims = preload("res://game/table_dims.gd")
	var a = _rim_actor(2)
	var events: Array = []
	a.gesture_event.connect(func(k): events.append(k))
	a.gesture_check()
	var min_z := 0.0
	var min_y := 9.0
	for i in 96:
		for t in [a._w_tween, a._g_tween]:
			if t != null and t.is_valid():
				t.custom_step(1.0 / 60.0)
		a._update(1.0 / 60.0)
		for sd in ["Right", "Left"]:
			var h: Transform3D = a.local_xf(a.rig.bone(sd + "Hand"))
			var tip: Vector3 = h.origin - h.basis.y.normalized() * Actor.HAND_LEN
			min_z = minf(min_z, tip.z)
			min_y = minf(min_y, tip.y)
	var knocks := events.filter(func(k): return k == "knock").size()
	assert_eq(knocks, 2, "twee klops")
	assert_true(-min_z > dims.SEAT_RIM + 0.05, "hand komt op het vilt (niet op de rand)")
	assert_true(min_y <= dims.TOP_Y + 0.09, "hand zakt naar het vilt")
	_cleanup(a)

## VT-131: dezelfde fold met alleen een andere stemming: kaarten verlaten op hetzelfde moment de hand, de
## uitloop leest anders (glimlach/knik/schudden).
func test_fold_verschilt_per_stemming_zelfde_moment() -> void:
	var dims = preload("res://game/table_dims.gd")
	var cards := Vector3(0.0, dims.TOP_Y, -(dims.SEAT_RIM + 0.135))
	var push_t := []
	var tail := []
	for m in [Social.RELAXED, Social.CONFIDENT, Social.IRRITATED]:
		var a = _rim_actor(2)
		a.set_mood(m)
		var t_push := [-1.0]
		a.gesture_event.connect(func(k):
			if k == "fold_push" and t_push[0] < 0.0:
				t_push[0] = a._t)
		a.gesture_fold(cards)
		_step_actor(a, 1.4)
		push_t.append(t_push[0])
		tail.append([snappedf(a.smile_add, 0.01), snappedf(a.head_shake, 0.01), snappedf(a.head_nod, 0.01)])
		_cleanup(a)
	assert_true(push_t[0] > 0.0 and push_t[1] > 0.0 and push_t[2] > 0.0, "fold_push gemeld")
	assert_true(absf(push_t[0] - push_t[1]) < 0.05 and absf(push_t[0] - push_t[2]) < 0.05,
		"zelfde moment dat de kaarten weggaan (%.2f/%.2f/%.2f)" % push_t)
	assert_true(tail[0] != tail[1] and tail[1] != tail[2], "drie verschillende reacties: %s" % str(tail))

## VT-056: win-moment varieert en herhaalt niet meteen hetzelfde.
func test_win_moment_varieert() -> void:
	var a = _rim_actor(2)
	var seen := {}
	var prev := ""
	var repeats := 0
	for i in 12:
		var s: String = a._pick_win_style()
		seen[s] = true
		if s == prev:
			repeats += 1
		prev = s
	assert_true(seen.size() >= 3, "meerdere win-momenten (%s)" % str(seen.keys()))
	assert_eq(repeats, 0, "nooit twee keer achter elkaar hetzelfde")
	_cleanup(a)

## VT-045: geen twee stoelen tegelijk dezelfde idle-beweging, en niet meteen dezelfde opnieuw.
func test_idle_geen_synchrone_zelfde_beweging() -> void:
	var idle = Idle.new()
	idle.setup(6, 21)
	var t := 0.0
	var starts := 0
	var same_active := 0
	var repeat := 0
	var last := {}
	var active := {}
	while t < 600.0:
		for s in active.keys():
			if idle._until[s] <= t:
				active.erase(s)
		var p: Dictionary = idle.pick(t, [false, true, true, true, true, true], [0, 1, 2, 0, 1, 2])
		if not p.is_empty():
			var seat: int = p["seat"]
			var kind: String = p["kind"]
			for s in active:
				if active[s] == kind:
					same_active += 1
			if last.get(seat, "") == kind:
				repeat += 1
			last[seat] = kind
			active[seat] = kind
			idle.started(seat, kind, t)
			starts += 1
		t += 0.1
	assert_true(starts > 20, "er gebeurt iets (%d)" % starts)
	assert_eq(same_active, 0, "geen twee stoelen tegelijk dezelfde beweging")
	assert_eq(repeat, 0, "niet meteen dezelfde beweging opnieuw")

## VT-046/047/060: friemel stopt bij handstart en bij fold; gefold alleen nog kleine blikken, minder beweging.
func test_friemel_stopt_bij_handstart_en_fold() -> void:
	var a = _rim_actor(2)
	assert_true(a.mocap != null, "mocap actief")
	assert_true(a.mocap.play_fidget("touchface"), "touchface begint")
	assert_eq(a.mocap.current()["fidget"], "touchface")
	a.interrupt_idle()
	assert_eq(a.mocap.current()["fidget"], "", "handstart onderbreekt de friemel (VT-046)")
	a.mocap.play_fidget("touchface")
	a.set_folded(true)
	assert_eq(a.mocap.current()["fidget"], "", "fold stopt de grote friemel (VT-047)")
	var base_scale: float = a.mocap.fidget_scale
	assert_true(base_scale > float(a._tp["fidget"]) * 1.5, "gefold: minder friemelen (VT-060)")
	a._update(0.05)
	assert_true(a.mocap.fidget_scale > float(a._tp["fidget"]) * 1.5, "blijft rustig na _update")
	a.set_folded(false)
	assert_true(a.mocap.fidget_scale < base_scale, "weer normaal na fold")
	# niet meteen dezelfde clip achter elkaar (VT-048/049)
	var seen := {}
	for i in 8:
		a.mocap._fid = ""
		a.mocap.play_fidget()
		seen[a.mocap.current()["fidget"]] = true
		a.mocap._last_fid = a.mocap.current()["fidget"]
	assert_true(seen.size() >= 3, "afwisselende friemel-clips (%s)" % str(seen.keys()))
	_cleanup(a)

## VT-050: de dealer kijkt tijdens het delen naar de kaartbaan (beperkte hoofddraai), niet ver opzij/omhoog.
func test_dealer_blik_beperkt_tijdens_delen() -> void:
	var DealerActor = preload("res://game/avatar/dealer_actor.gd")
	var dims = preload("res://game/table_dims.gd")
	var a = DealerActor.new()
	_tree_root().add_child(a)
	a.setup(RbBuilder.new().build(AvatarAppearance.preset_for_model(2)), true, 7)
	var rim := PackedFloat32Array()
	for k in 13:
		rim.append(dims.SEAT_RIM)
	a.set_rim(rim)
	a.set_process(false)
	var aims: Array = []
	for k in 6:
		aims.append([Vector3(-0.5 + k * 0.2, dims.TOP_Y, -(dims.SEAT_RIM + 0.135)), 0.3 + k * 0.16])
	a.gesture_deal(aims)
	var max_yaw := 0.0
	var max_pitch := 0.0
	for i in 240:
		for t in [a._w_tween, a._g_tween]:
			if t != null and t.is_valid():
				t.custom_step(1.0 / 60.0)
		a._update(1.0 / 60.0)
		max_yaw = maxf(max_yaw, absf(a._head_yaw))
		max_pitch = maxf(max_pitch, absf(a._head_pitch))
	assert_true(max_yaw < 0.35, "dealer draait het hoofd beperkt tijdens delen (%.2f rad)" % max_yaw)
	assert_true(max_pitch < 0.22, "dealer kijkt niet ver omhoog (%.2f rad)" % max_pitch)
	_cleanup(a)

## VT-055: eigen bewegingsprofiel per personage (Bruno lijnt eerst de stapel uit, Isa telt kort en precies).
func test_personage_eigen_gebaarstijl() -> void:
	var dims = preload("res://game/table_dims.gd")
	var stack := Vector3(0.17, dims.TOP_Y, -(dims.SEAT_RIM + 0.095))
	var bet := Vector3(-0.03, dims.TOP_Y, -(dims.SEAT_RIM + 0.28))
	var counts := []
	for model in [9, 2]:      # Bruno, Isa
		var a = _rim_actor(model)
		var ev: Array = []
		a.gesture_event.connect(func(k): ev.append(k))
		a.gesture_bet(stack, bet)
		_step_actor(a, 0.9)
		var before_grab := 0
		for k in ev:
			if k == "chips_grab":
				break
			if k == "chip_fiddle":
				before_grab += 1
		counts.append(before_grab)
		_cleanup(a)
	assert_true(counts[0] >= 2, "Bruno lijnt eerst de stapel uit (%d tikjes)" % counts[0])
	assert_true(counts[1] <= 1, "Isa telt kort en precies (%d tikje)" % counts[1])
	assert_true(counts[0] > counts[1], "verschillend gebaar voor dezelfde inzet")

## VT-057: een gerichte reactie kijkt naar de ontvanger en draait het bovenlichaam mee.
func test_emote_gericht_op_ontvanger() -> void:
	var a = _rim_actor(2)
	var tgt := Vector3(0.9, 1.2, -0.6)
	a.play_emote(Social.NOD, tgt)
	_step_actor(a, 0.4)
	assert_eq(a.gaze_target(), tgt, "kijkt naar de ontvanger")
	assert_true(absf(a.spine_yaw_add) > 0.02, "bovenlichaam draait mee (%.2f)" % a.spine_yaw_add)
	_cleanup(a)

## VT-058: het glas kantelt met de rand aan de lippen, de kin volgt en er is een slikpauze.
func test_drink_rand_aan_lip_en_slik() -> void:
	var seat := Node3D.new()
	_tree_root().add_child(seat)
	var side := Node3D.new()
	side.name = "SeatSide"
	side.position = Vector3(0.62, 0, 0.12)
	seat.add_child(side)
	var g := MeshInstance3D.new()
	g.name = "Glass"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.12, 0.07)
	g.mesh = bm
	g.position = Vector3(0.02, 0.625, 0.0)
	side.add_child(g)
	var a := Actor.new()
	seat.add_child(a)
	a.setup(RbBuilder.new().build(AvatarAppearance.preset_for_model(4)), true, 7)
	a.set_process(false)
	var ok: bool = a.gesture_drink()
	assert_true(ok, "drinkgebaar start")
	var max_tilt := 0.0
	var max_jaw := 0.0
	var min_rim := 9.0
	for i in 420:
		for t in [a._w_tween, a._g_tween]:
			if t != null and t.is_valid():
				t.custom_step(1.0 / 60.0)
		a._update(1.0 / 60.0)
		max_tilt = maxf(max_tilt, a._glass_tilt)
		max_jaw = maxf(max_jaw, a.jaw_add)
		if a._glass_hold and a._glass_tilt > 0.5:
			var eyes: Vector3 = a.local_xf(a.rig.head_holder).origin
			var lips := Vector3(0.0, eyes.y - 0.075, eyes.z - 0.03)
			var rim_w: Vector3 = g.global_transform * Vector3(0, 0.06, 0)
			var rim_l: Vector3 = a.avatar.to_local(rim_w)
			min_rim = minf(min_rim, rim_l.distance_to(lips))
	assert_true(max_tilt > 0.7, "glas kantelt duidelijk (%.2f rad)" % max_tilt)
	assert_true(max_jaw > 0.02, "slikpauze (kaak %.2f)" % max_jaw)
	assert_true(min_rim < 0.07, "glasrand blijft bij de lippen (min %.3f m)" % min_rim)
	assert_true(not a._glass_hold, "glas staat weer terug")
	_tree_root().remove_child(seat)
	seat.free()

## VT-134/135: kleine chiptrucs (tellen, fiche rollen) veranderen niets aan stapel of bedrag.
func test_chiptrucs_veranderen_niets() -> void:
	var dims = preload("res://game/table_dims.gd")
	var a = _rim_actor(2)
	var stack := Vector3(0.17, dims.TOP_Y, -(dims.SEAT_RIM + 0.095))
	a.stack_local = stack
	var ev: Array = []
	a.gesture_event.connect(func(k): ev.append(k))
	for i in 20:
		a.gesture_count(stack)
		_step_actor(a, 0.5)
		a.gesture_chip_roll(stack)
		_step_actor(a, 0.5)
		a._g_tween.kill()
		a.gw_r = 0.0
		a.gw_l = 0.0
		a._remove_chip()
	assert_true(not ev.has("chips_grab") and not ev.has("chips_release"), "geen fiches gepakt of verplaatst")
	assert_true(a._chip == null, "losse fiche weg na de truc")
	_cleanup(a)

## VT-132: gezicht en rust hangen niet af van verborgen kaarten; dezelfde openbare acties + seed geven
## hetzelfde waarneembare gedrag, ook met andere kaarten op het vilt.
func test_geen_onbedoeld_kaartlek_in_gezicht_en_rust() -> void:
	var dims = preload("res://game/table_dims.gd")
	var res := []
	for hole in [[0, 1], [50, 51]]:
		var a = _rim_actor(2)
		a.set_meta("test_hole", hole)
		a.set_base_mood(Social.RELAXED)
		a.set_mood(Social.RELAXED)
		a.gesture_check()
		_step_actor(a, 2.0)
		res.append([snappedf(a._p["smile"], 0.02), a.rest_kind, a._blink_count])
		_cleanup(a)
	assert_eq(res[0], res[1], "zelfde openbare actie + seed: zelfde gezicht/rust, los van de kaarten")

## VT-140: de terugblik bevat openbare gebeurtenissen met stoel, soort en tijd, en geen kaartwaarden.
func test_terugblik_openbaar() -> void:
	var Director = preload("res://game/avatar/avatar_director.gd")
	var d = Director.new()
	var fv := FakeView.new()
	fv.seats = [{"avatar": null}, {"avatar": null}, {"avatar": null}]
	d.view = fv
	d._recap_hand = 3
	d._recap = [
		{"t": 0.0, "seat": -1, "kind": "hand_start", "target": -1},
		{"t": 4.2, "seat": 1, "kind": "raise", "target": -1},
		{"t": 5.0, "seat": 2, "kind": "fold", "target": -1},
		{"t": 6.1, "seat": 0, "kind": "emote_0", "target": 1},
	]
	d._finish_recap(1, 120)
	var r: Dictionary = d.last_recap
	assert_eq(r["hand"], 3)
	assert_eq(r["winner"], 1)
	assert_eq(r["events"].size(), 4)
	var txt: String = r["text"]
	assert_true(txt.contains("raise") and txt.contains("fold") and txt.contains("emote_0 -> seat1"), "openbare gebeurtenissen in de tekst: %s" % txt)
	assert_true(not txt.contains("Ace") and not txt.contains("hole"), "geen kaartwaarden in de terugblik")

class FakeView:
	var seats: Array = []
	var ctrl = null
