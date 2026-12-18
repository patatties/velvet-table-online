extends "case_base.gd"
## Emotes, winstmomenten en het emotewiel (pakket P7): elke emote op beide soorten lichamen, zittend en staand, afbreken op
## elk moment, het wiel (vasthouden, klikken, toetsen, wachttijd), uitzetten, en LAN met een tegenpartij van voor de store.

const Social = preload("res://game/avatar/avatar_social.gd")
const SocialEmotes = preload("res://game/avatar/emotes/social.gd")
const Celebrations = preload("res://game/avatar/emotes/celebrations.gd")
const Poser = preload("res://game/avatar/emotes/poser.gd")
const Props = preload("res://game/avatar/emotes/props.gd")
const Items = preload("res://game/store/item_catalog.gd")
const Profile = preload("res://game/store/profile.gd")
const App = preload("res://game/avatar/avatar_appearance.gd")
const Creator = preload("res://game/avatar/creator_catalog.gd")
const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Dims = preload("res://game/table_dims.gd")
const Lab = preload("hands_lab.gd")
const Hands = preload("test_hands.gd")
const Wheel = preload("res://game/emote_wheel.gd")
const Dial = preload("res://game/emote_dial.gd")
const Editor = preload("res://scenes/emote_wheel_editor.gd")
const EmotePlay = preload("res://game/avatar/emote_play.gd")
const Settings = preload("res://game/settings.gd")
const Lan = preload("test_net_lan.gd")
const DT := 1.0 / 60.0
const NEEDS_TREE := true

func _list() -> Array:
	return SocialEmotes.LIST + Celebrations.LIST

func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root

func _actor(body: String, sit := true):
	var f := body.ends_with("f")
	var app = App.preset_for_model(2 if f else 9)
	if body.begins_with("mh"):
		app.face = Creator.default_face(0 if f else 3)
	var a := Actor.new()
	_root().add_child(a)
	a.setup(Builder.new().build(app), sit, 7)
	if sit:
		var rim := PackedFloat32Array()
		for k in 13:
			rim.append(Dims.SEAT_RIM)
		a.set_rim(rim)
		a.cards_local = Hands.CARDS
		a.stack_local = Hands.STACK
		a.stack_cols = Hands.cols()
	a.set_process(false)
	return a

func _free(a: Node) -> void:
	a.get_parent().remove_child(a)
	a.free()

func _step(a) -> void:
	for t in [a._w_tween, a._g_tween]:
		if t != null and t.is_valid():
			t.custom_step(DT)
	a._update(DT)
	if a.has_meta(Poser.META):
		var p = a.get_meta(Poser.META)
		if is_instance_valid(p) and not p.is_queued_for_deletion():
			p.set_process(false)
			p.step(DT)
	a.rig.sync(DT)

func _bodies() -> Array:
	return ["rbm", "rbf", "mhm", "mhf"] if Builder.creator_available() else ["rbm", "rbf"]

func _props(a) -> int:
	return a.get_meta(Props.META, []).size()

# ------------------------------------------------------------------ catalogus

func test_aanbod_en_prijzen() -> void:
	assert_true(SocialEmotes.LIST.size() >= 10, "minstens tien emotes")
	assert_true(Celebrations.LIST.size() >= 4, "minstens vier winstmomenten")
	for d in _list():
		var it := Items.for_emote(d["key"])
		assert_eq(it.get("kind", ""), d["kind"], d["key"])
		assert_eq(it["name"], d["name"], "zelfde naam in store en wiel")
		var win: bool = d["kind"] == "celebration"
		assert_true(it["price"] >= (400 if win else 150) and it["price"] <= (1000 if win else 400), "%s kost %d" % [d["key"], it["price"]])

# ------------------------------------------------------------------ bewegingen

## Elke emote op elk lichaam: geen sprongen, geen handen in de tafel, alles opgeruimd, en hij duurt zo lang als opgegeven.
func _run_all(sit: bool) -> void:
	for body in _bodies():
		var a = _actor(body, sit)
		var lab := Lab.new()
		lab.setup(a)
		for i in 60:
			_step(a)
		for d in _list():
			var what := "%s %s %s" % [body, d["key"], "zittend" if sit else "staand"]
			lab.res["sprong_max"] = 0.0
			lab.res["draai_max"] = 0.0
			var moved := 0.0
			var deep := 0.0
			var start: Vector3 = a.local_xf(a.rig.bone("RightHand")).origin
			a.play_emote(d["e"])
			assert_true(a.has_meta(Social.META), what + " loopt")
			var n := 0
			while a.has_meta(Social.META) and n < 600:
				_step(a)
				lab.frame()
				moved = maxf(moved, start.distance_to(a.local_xf(a.rig.bone("RightHand")).origin))
				if sit and n % 6 == 0:
					var c: Dictionary = lab.contacts([])
					# een hand die in de mocap-rust langs de tafel hangt (armen op de schoot) telt niet als "in de tafel": die
					# ruststand valt sinds v0.7.0 (kortere rusttijden) wel eens midden in een emote. Alleen de emote-hand telt.
					if not (a.rest_kind == "mocap" and a._rest_w > 0.05):
						deep = maxf(deep, maxf(c["R"], c["L"]))
				n += 1
			var secs := n * DT
			assert_true(n < 600 and absf(secs - d["secs"]) < 0.9, "%s duurt %.2f s, opgegeven %.2f" % [what, secs, d["secs"]])
			for i in 50:
				_step(a)
				lab.frame()
			assert_true(moved > 0.06, what + " beweegt de hand")
			# 0,13 i.p.v. 0,11: sinds v0.7.0 draait de romp mee met de blik (kijken), waardoor de hand bij het begin van een
			# emote een fractie sneller van de rusthouding naar de emotehouding gaat (gemeten 0,114 m bij een gaap).
			assert_true(lab.res["sprong_max"] < 0.13, "%s: hand springt %.3f m in een beeld" % [what, lab.res["sprong_max"]])
			assert_true(lab.res["draai_max"] < 0.7, "%s: hand draait %.2f rad in een beeld" % [what, lab.res["draai_max"]])
			assert_true(deep < 0.02, "%s: hand %.3f m in de tafel" % [what, deep])
			assert_eq(_props(a), 0, what + " spullen weg")
			assert_eq(a.has_meta(Poser.META), false, what + " poser klaar")
			assert_true(a.local_xf(a.rig.bone("RightHand")).is_finite(), what)
			for i in 20:
				_step(a)
				lab.frame()
		_free(a)

func test_elke_emote_zittend() -> void:
	_run_all(true)

func test_elke_emote_staand() -> void:
	_run_all(false)

## Een inzet of een beurt midden in een emote: meteen weg, zonder sprong, en de inzet meldt gewoon zijn fiches.
func test_afbreken_op_elk_moment() -> void:
	for body in ["rbm", _bodies()[-1]]:
		var a = _actor(body)
		var lab := Lab.new()
		lab.setup(a)
		var got: Array = []
		a.gesture_event.connect(func(k): got.append(k))
		for i in 60:
			_step(a)
		for d in _list():
			for at in [1, 14, 40, 75, 110]:
				for how in ["inzet", "beurt"]:
					var what := "%s %s beeld %d %s" % [body, d["key"], at, how]
					a.play_emote(d["e"], 3)
					for i in at:
						_step(a)
						lab.frame()
					lab.res["sprong_max"] = 0.0
					got.clear()
					if how == "inzet":
						a.gesture_bet(Hands.STACK, Hands.BET)
					else:
						Social.stop(a)
					assert_eq(a.has_meta(Social.META), false, what + " meteen klaar")
					assert_eq(_props(a), 0, what + " spullen weg")
					# 170 i.p.v. 130 beelden: sinds VT-055 lijnt o.a. Bruno eerst de stapel uit, waardoor zijn inzetgebaar
					# ruim 2,3 s duurt (met het stemmingstempo erbij); de inzet moet binnen dit venster volledig zijn.
					for i in 170 if how == "inzet" else 45:
						_step(a)
						lab.frame()
					assert_true(lab.res["sprong_max"] < 0.11, "%s: sprong %.3f" % [what, lab.res["sprong_max"]])
					assert_eq(a.has_meta(Poser.META), false, what + " poser klaar")
					if how == "inzet":
						assert_true(not got.is_empty() and a._must.is_empty(), what + " inzet volledig")
		_free(a)

## Met een hoed: die gaat mee in de hand en zit daarna weer precies op zijn plek, ook na afbreken.
func test_hoed_komt_terug() -> void:
	var a = _actor("rbm")
	var hat := Node3D.new()
	hat.set_meta("wear_slot", "hat")
	hat.position = Vector3(0, 0.1, 0.06)
	a.rig.head_holder.add_child(hat)
	for at in [300, 45, 60, 80]:
		for i in 40:
			_step(a)
		var far := 0.0
		a.play_emote(Social.emote_index("hat"))
		for i in at:
			_step(a)
			far = maxf(far, hat.position.distance_to(Vector3(0, 0.1, 0.06)))
		Social.stop(a)
		assert_true(far > 0.05 or at == 45, "hoed gaat omhoog (%d: %.2f)" % [at, far])
		assert_eq(a.has_meta(SocialEmotes.HELD), false)
		for t in (Engine.get_main_loop() as SceneTree).get_processed_tweens():
			t.custom_step(0.5)
		assert_true(hat.position.distance_to(Vector3(0, 0.1, 0.06)) < 0.001, "hoed weer op het hoofd (%d)" % at)
	_free(a)

# ------------------------------------------------------------------ wiel

func _profile():
	var file := ProjectSettings.globalize_path("user://test_emotes_profile.cfg")
	for e in ["", ".bak"]:
		if FileAccess.file_exists(file + e):
			DirAccess.remove_absolute(file + e)
	OS.set_environment("VT_PROFILE_FILE", file)
	var p := Profile.new()
	p.earn(20000, "test")
	Profile.use(p)
	return p

func _no_profile() -> void:
	OS.set_environment("VT_PROFILE_FILE", _env)
	Profile.use(null)

var _env := OS.get_environment("VT_PROFILE_FILE")

func _wheel() -> Wheel:
	var w := Wheel.new()
	_root().add_child(w)
	return w

func test_wiel_richtingen() -> void:
	assert_eq(Dial.slot_of(Vector2.UP), 0)
	assert_eq(Dial.slot_of(Vector2.RIGHT), 2)
	assert_eq(Dial.slot_of(Vector2.DOWN), 4)
	assert_eq(Dial.slot_of(Vector2.LEFT), 6)
	assert_eq(Dial.slot_of(Vector2(-1, -1)), 7)
	for i in 8:
		assert_eq(Dial.slot_of(Dial.direction(i)), i)
	var d := Dial.new(100.0)
	d.size = Vector2(200, 200)
	assert_eq(d.slot_at(Vector2(100, 100)), -1, "midden is geen vak")
	assert_eq(d.slot_at(Vector2(100, 30)), 0)
	assert_eq(d._has_point(Vector2(5, 5)), false, "hoeken laten de muis door")
	d.free()

func test_wiel_toetsen_en_wachttijd() -> void:
	var p = _profile()
	assert_eq(p.buy("emote_wave"), OK)
	assert_true(p.set_loadout(5, "emote_wave"))
	var w := _wheel()
	var got: Array = []
	var moods: Array = []
	w.emote_chosen.connect(func(e): got.append(e))
	w.mood_chosen.connect(func(m): moods.append(m))
	assert_eq(w.key(KEY_6), false, "dicht: cijfers doen niets")
	assert_true(w.key(KEY_G) and w.visible)
	w._release()                                  # meteen los: een tik
	assert_true(w.visible, "tik: blijft open")
	for k in [KEY_1, KEY_5]:
		assert_true(w.key(k))
	assert_eq(moods, [0, 4], "stemmingen op 1-5")
	# de oude toetsen doen nog hetzelfde
	for k in [[KEY_6, 0], [KEY_7, 1], [KEY_8, 2], [KEY_9, 3], [KEY_0, 4], [KEY_MINUS, 201], [KEY_KP_1, 201]]:
		w._cool_until = 0.0
		assert_true(w.key(k[0]))
		assert_eq(got.back(), k[1])
	var n := got.size()
	w.key(KEY_7)
	assert_eq(got.size(), n, "wachttijd")
	w._cool_until = 0.0
	w.key(KEY_EQUAL)
	assert_eq(got.size(), n, "lege plek doet niets")
	assert_eq(w.cooling(), false)
	assert_eq(w.key(KEY_F), false, "actietoetsen blijven van de HUD")
	assert_true(w.key(KEY_E) and not w.visible, "nog een keer: dicht")
	w.queue_free()
	_no_profile()

func test_wiel_vasthouden_en_loslaten() -> void:
	_profile()
	var w := _wheel()
	var got: Array = []
	w.emote_chosen.connect(func(e): got.append(e))
	var mv := InputEventMouseMotion.new()
	mv.position = Vector2(-500, -500)
	mv.relative = Vector2(60, 2)
	w.key(KEY_G)
	w._held_at -= 1.0
	w._input(mv)
	# R2-011: aan tafel vijf gelijke sectoren; naar rechts is dan vak 1 (was 2 bij acht).
	assert_eq(w.dial.shown, 5, "vijf sectoren aan tafel")
	assert_eq(w.dial.hot, 1, "naar rechts")
	var up := InputEventKey.new()
	up.keycode = KEY_G
	w._input(up)
	assert_eq(got, [1])
	assert_eq(w.visible, false, "na loslaten dicht")
	# zonder richting: blijft open
	w._cool_until = 0.0
	w.key(KEY_G)
	w._held_at -= 1.0
	w.dial._set_hot(-1)
	w._input(up)
	assert_eq(got, [1])
	assert_true(w.visible)
	# beurt begint tijdens het kiezen
	w.close()
	w.key(KEY_G)
	w._held_at -= 1.0
	w._input(mv)
	w.close()
	w._input(up)
	assert_eq(got, [1], "beurt: keuze vervalt")
	w.queue_free()
	_no_profile()

func test_bewerker() -> void:
	var p = _profile()
	for id in ["emote_wave", "emote_bow", "win_fist"]:
		assert_eq(p.buy(id), OK)
	var ed := Editor.new()
	_root().add_child(ed)
	var shown: Array = []
	ed.previewed.connect(func(e): shown.append(e))
	ed.pick(6)
	ed.assign("emote_wave")
	assert_eq(p.loadout()[6], "emote_wave")
	ed.pick(0)
	ed.assign("emote_wave")
	assert_eq(p.loadout()[0], "emote_wave", "verhuist")
	assert_eq(p.loadout()[6], "emote_nod", "en wisselt")
	ed.assign("")
	assert_eq(p.loadout()[0], "")
	ed.assign("emote_yawn")
	assert_eq(p.loadout()[0], "", "niet van de speler")
	ed.celebrate("win_fist")
	assert_eq(p.celebration(), "win_fist")
	assert_eq(EmotePlay.celebration(), 300)
	assert_true(201 in shown and 300 in shown)
	assert_true("emote_bow" in Editor.owned(["emote"]) and not "win_rain" in Editor.owned(["celebration"]))
	ed.queue_free()
	_no_profile()

# ------------------------------------------------------------------ tafel: uitzetten, winstmoment, bots

class FakeActor extends RefCounted:
	var gw_r := 0.0
	var gw_l := 0.0
	var _must: Array = []
	var played: Array = []
	var meta := {}
	func hands_busy() -> bool: return not _must.is_empty()
	func play_emote(e, lv := 1) -> void: played.append([e, lv])
class FakeCtrl extends RefCounted:
	var human_seat := 0
	var human_controlled := true
	var big_blind := 10
	var expected_total := 4000
	var hands_played := 1
	var table := {"seats": [{"name": "Piet"}, {"name": "Eva"}, {"name": "Olga"}, {"name": "Max"}]}
	var dir
	func human_emote(e) -> void: dir.emotes.play(human_seat, e, 2)
class FakeChips extends RefCounted:
	var on := false
	func busy() -> bool: return on
class FakeView extends RefCounted:
	func spd() -> float: return 1.0
	var ctrl := FakeCtrl.new()
	var seats := [0, 1, 2, 3]
	var win_chips := FakeChips.new()
class FakeIdle extends RefCounted:
	func cancel(_s, _t) -> void: pass
class FakeDir extends RefCounted:
	var view := FakeView.new()
	var actors := [FakeActor.new(), FakeActor.new(), FakeActor.new(), FakeActor.new()]
	var rng := RandomNumberGenerator.new()
	var idle := FakeIdle.new()
	var emotes
	var _t := 0.0
	var _turn := -1
	var _invested := [0, 0, 0, 0]
	func actor(i): return actors[i]
	func gestures_on() -> bool: return true
	func _bot(i) -> bool: return i != 0
	func _visible(_i) -> bool: return true
	func _busy(_i) -> bool: return false
	func _next_to_act(_i) -> bool: return false
	func _next_after(_i) -> int: return -1
	func _seat_head(i) -> Vector3: return Vector3(i, 1.4, 0)
	func glance_all(_a = null, _b = null, _c = null, _d = null, _e = null, _f = null) -> void: pass

func _dir() -> FakeDir:
	var d := FakeDir.new()
	d.emotes = EmotePlay.new(d)
	d.view.ctrl.dir = d
	return d

func _advance(d: FakeDir, secs: float) -> void:
	for i in int(secs * 20.0):
		d._t += 0.05
		d.emotes.tick()

func test_emotes_van_anderen_uit() -> void:
	var d := _dir()
	Settings.mute_emotes = false
	EmotePlay.muted = {}
	d.emotes.play(1, 2, 1)
	assert_eq(d.actors[1].played, [[2, 1]])
	EmotePlay.set_muted("Eva", true)
	d.emotes.play(1, 2, 1)
	d.emotes.play(2, 201, 3)
	assert_eq(d.actors[1].played.size(), 1, "Eva staat uit")
	assert_eq(d.actors[2].played, [[201, 3]], "Olga niet")
	EmotePlay.set_muted("Eva", false)
	Settings.mute_emotes = true
	d.emotes.play(1, 2, 1)
	d.emotes.on_big_pot(3)
	d.emotes.play(0, 0, 1)
	assert_eq(d.actors[1].played.size() + d.actors[3].played.size(), 1, "iedereen uit")
	assert_eq(d.actors[0].played, [[0, 1]], "zelf altijd")
	Settings.mute_emotes = false
	d.emotes.play(1, 987, 1)
	assert_eq(d.actors[1].played.size(), 1, "onbekend nummer genegeerd")

func _win(seat: int, amount: int) -> Dictionary:
	var pay := [0, 0, 0, 0]
	pay[seat] = amount
	return {"payouts": pay, "showdown": true}

func test_winstmoment_na_grote_pot() -> void:
	var p = _profile()
	assert_eq(p.buy("win_fist"), OK)
	var d := _dir()
	var me: FakeActor = d.actors[0]
	d.emotes.on_hand_started()
	d.emotes.on_hand_finished(_win(0, 2000))
	_advance(d, 4.0)
	assert_eq(me.played, [], "niets gekozen")
	p.set_celebration("win_fist")
	d.emotes.on_hand_finished(_win(0, 40))
	_advance(d, 4.0)
	assert_eq(me.played, [], "kleine pot")
	d._invested = [1000, 5, 10, 0]
	d.emotes.on_hand_finished(_win(0, 1015))
	_advance(d, 4.0)
	assert_eq(me.played, [], "all-in voor alleen de blinds is geen grote pot")
	d._invested = [0, 0, 0, 0]
	# eerst harken, dan vieren
	me._must = ["rake_end"]
	d.view.win_chips.on = true
	d.emotes.on_hand_finished(_win(0, 2000))
	_advance(d, 1.8)
	assert_eq(me.played, [], "nog aan het harken")
	me._must = []
	d.view.win_chips.on = false
	_advance(d, 0.2)
	assert_eq(me.played, [[300, 2]], "daarna meteen")
	# de volgende hand begint eerder: dan niet meer
	me._must = ["rake_end"]
	d.emotes.on_hand_finished(_win(0, 2000))
	_advance(d, 1.5)
	d.emotes.on_hand_started()
	me._must = []
	_advance(d, 4.0)
	assert_eq(me.played.size(), 1, "geen winstmoment in de volgende hand")
	_no_profile()

func test_bots_zijn_spaarzaam() -> void:
	var d := _dir()
	var n := 0
	for h in 200:                      # 200 handen van 40 s met elke keer een dure fold en een lange denkpauze
		d.view.ctrl.hands_played = h
		d.emotes.on_hand_started()
		d._turn = 1
		d.emotes.on_turn_started(1)
		_advance(d, 20.0)
		d._turn = -1
		d.emotes.on_action(2, "fold", 200)
		_advance(d, 20.0)
	for i in 4:
		n += d.actors[i].played.size()
	assert_true(n >= 5 and n <= 70, "%d emotes in 200 handen" % n)
	assert_eq(d.actors[0].played.size(), 0)

func test_mikken() -> void:
	var d := _dir()
	d._turn = 2
	assert_eq(d.emotes.target(0), 2, "wie aan zet is")
	assert_eq(d.emotes.target(2), 0, "anders de overbuur")
	d.emotes.on_action(3, "raise", 50)
	d._turn = -1
	assert_eq(d.emotes.target(0), 3, "wie het laatst inzette")

# ------------------------------------------------------------------ LAN

func test_lan_nieuwe_nummers() -> void:
	var lan = Lan.new()
	lan._pick_ports()
	var host = lan._make_host(1)
	var me = lan._client("Host")
	me.connect_local(host)
	var anna = lan._client("Anna")
	assert_eq(anna.connect_remote("127.0.0.1:%d" % lan._port, lan._factory()), OK)
	var all := [me, anna]
	assert_true(lan._pump(host, all, 6.0, func(): return host.human_count() == 2 and anna.status == "waiting"))
	assert_true(host.start_game())
	assert_true(lan._pump(host, all, 6.0, func(): return anna.started and me.started), "spel loopt")
	var at_me: Array = []
	var at_anna: Array = []
	me.social.connect(func(m): at_me.append(m))
	anna.social.connect(func(m): at_anna.append(m))
	for d in _list():
		host.clock += 1.5
		anna.clock += 1.5
		assert_true(anna.send_emote(d["e"], 3), d["key"])
		var want := {"t": "emote", "s": anna.seat, "e": d["e"], "lv": 3}
		assert_true(lan._pump(host, all, 3.0, func(): return at_me.has(want) and at_anna.has(want)), "iedereen ziet " + d["key"])
	# een host van voor de store kent de nummers niet: stil genegeerd, verbinding en oude emotes blijven goed
	var was: Array = Social.EMOTES
	var n := at_me.size()
	Social.EMOTES = Social.BASE
	host.clock += 1.5
	anna.clock += 1.5
	anna._send({"t": "emote", "e": 201, "lv": 2})
	lan._pump(host, all, 0.4, func(): return false)
	assert_eq(at_me.size(), n, "oude host stuurt niets door")
	host.clock += 1.5
	anna.clock += 1.5
	assert_true(anna.send_emote(1))
	assert_true(lan._pump(host, all, 3.0, func(): return at_me.size() == n + 1), "oude emotes werken gewoon")
	# een oude client die een nieuw nummer binnenkrijgt, doet er niets mee
	var a = _actor("rbm")
	a.play_emote(201, 2)
	_step(a)
	assert_eq(a.has_meta(Social.META), false)
	_free(a)
	Social.EMOTES = was
	for c in all:
		assert_eq(c.invalid_count, 0, "geen ongeldige berichten")
	anna.leave()
	host.close("", 0.0)
