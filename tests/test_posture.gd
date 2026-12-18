extends "case_base.gd"
## Review VT-121 t/m VT-130 (eigen zithouding, gewicht verplaatsen, slok tijdens een beurt, geen tweeling,
## pasvorm in de voorvertoning) en VT-139 (dresscode per locatie).

const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")
const Builder = preload("res://game/avatar/rocketbox_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Posture = preload("res://game/avatar/posture.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const Settings = preload("res://game/settings.gd")
const Dims = preload("res://game/table_dims.gd")
const BotWear = preload("res://game/avatar/wear/bot_wear.gd")
const DressCode = preload("res://game/store/dresscode.gd")
const Screen = preload("res://scenes/avatar_screen.gd")

const DT := 1.0 / 60.0
const CARDS := Vector3(0.0, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.135))
const STACK := Vector3(0.17, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.095))
const BET := Vector3(-0.03, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.28))
const NEEDS_TREE := true

func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root

func _actor(model := 6, seed_value := 7, rim_d := Dims.SEAT_RIM):
	var a = Actor.new()
	_root().add_child(a)
	a.setup(Builder.new().build(AvatarAppearance.preset_for_model(model)), true, seed_value)
	var rim := PackedFloat32Array()
	for k in 13:
		rim.append(rim_d)
	a.set_rim(rim)
	a.set_process(false)
	a.cards_local = CARDS
	a.stack_local = STACK
	return a

func _free(a: Node) -> void:
	if a.get_parent() != null:
		a.get_parent().remove_child(a)
	a.free()

func _step(a, frames: int) -> void:
	for i in frames:
		for t in [a._w_tween, a._g_tween, a._glass_tw]:
			if t != null and t.is_valid():
				t.custom_step(DT)
		a._update(DT)
		a.rig.sync(DT)

func _hand(a, side: String) -> Vector3:
	var pre := "Left" if side == "L" else "Right"
	return a.local_xf(a.rig.bone(pre + "Hand")).origin

func _hand_h(a, side: String) -> Vector2:
	var p := _hand(a, side)
	return Vector2(p.x, p.z)

func _hips(a) -> Vector3:
	return a.local_xf(a.rig.bone("Hips")).origin

func _spine_fwd(a) -> float:
	# hoe ver de nek vóór de heupen staat (m): positief = voorover, negatief = achterover
	var n: Vector3 = a.local_xf(a.rig.bone("Neck")).origin
	var h: Vector3 = _hips(a)
	return (h.z - n.z)

# ------------------------------------------------------------------ VT-121/122/123/124: drie houdingen

func test_drie_houdingen_zijn_duidelijk_verschillend() -> void:
	assert_eq(Posture.IDS.size(), 3, "drie basis silhouetten")
	assert_true(Posture.IDS.has("recline") and Posture.IDS.has("social") and Posture.IDS.has("attentive"))
	var a = _actor()
	var seen := {}
	var leans := {}
	var yaws := {}
	var pitches := {}
	for pid in Posture.IDS:
		a.set_posture(pid, true, {"support": "R", "wrist_turn": 0.0, "leg_spread": 0.012, "breath": 0.5})
		_step(a, 70)
		var cfg: Dictionary = a._posture_live_cfg()
		assert_eq(cfg["id"], pid)
		leans[pid] = a._lean_back()
		yaws[pid] = absf(float(cfg["spine_yaw"]))
		pitches[pid] = float(cfg["spine_pitch"])
		# steunhand op de rand, vrije hand lager bij de dij (niet breed vóór de buik)
		var supp: String = cfg["support"]
		var free_s: String = cfg["free"]
		var sw := _hand(a, supp)
		var fw := _hand(a, free_s)
		assert_true(sw.y > Dims.RAIL_Y - 0.02 and sw.y < Dims.RAIL_Y + 0.25, "%s: steunhand op de rand (%.3f)" % [pid, sw.y])
		if pid in ["recline", "social"]:
			assert_true(fw.y < sw.y - 0.03, "%s: vrije hand rust lager op de dij (%.3f < %.3f)" % [pid, fw.y, sw.y])
		else:
			assert_true(fw.y > Dims.RAIL_Y - 0.02, "attentive: beide onderarmen op de rand (%.3f)" % fw.y)
		seen[snappedf(sw.x, 0.01)] = true
	assert_true(leans["recline"] > leans["social"] + 0.15, "achterover leunt echt achterover (%.2f vs %.2f)" % [leans["recline"], leans["social"]])
	assert_true(leans["attentive"] < leans["social"], "aandachtig leunt niet achterover")
	assert_true(yaws["social"] > 0.06, "social draait de borst naar de buur (%.2f)" % yaws["social"])
	assert_true(pitches["attentive"] > pitches["recline"], "attentive heeft een licht voorwaarts bekken")
	_free(a)

func test_achteroverleunen_is_rustig_en_blijft_een_hand() -> void:
	var a = _actor(4, 21)
	a.set_posture("recline", true, {"support": "R", "wrist_turn": 0.05, "leg_spread": 0.02, "breath": 0.4})
	_step(a, 60)
	var supp := "R"
	var h0 := _hand_h(a, supp)
	var min_lean := 9.0
	var max_slide := 0.0
	var prev := h0
	var max_head_down := 9.0
	for i in 720:
		if i == 120:
			a.set_base_mood(Social.FOCUSED)
			a.set_mood(Social.FOCUSED)
		if i == 260:
			a.set_mood(Social.RELAXED)
		if i == 320:
			a.look_at_point(Vector3(-1.2, 1.0, -1.5), 2.0, 1)
		if i == 430:
			a.set_cards(CARDS)
			assert_eq(a.shift_arms(), false, "rustwissel laat de gekozen houding staan")
		_step(a, 1)
		min_lean = minf(min_lean, a._lean_back())
		var cur := _hand_h(a, supp)
		max_slide = maxf(max_slide, prev.distance_to(cur))
		prev = cur
		max_head_down = minf(max_head_down, a._head_pitch)
	assert_true(min_lean >= 0.42, "blijft de hele hand achterover (min %.2f)" % min_lean)
	assert_true(max_slide < 0.003, "steunhand schuift niet weg (max per beeld %.4f m)" % max_slide)
	assert_true(h0.distance_to(prev) < 0.008, "steunhand blijft op zijn steunpunt (%.3f m)" % h0.distance_to(prev))
	assert_eq(a.rest_kind, "recline", "de gekozen houding blijft de rusthouding")
	assert_true(max_head_down > -0.2, "blik blijft over de tafel (hoofd niet de hele tijd omlaag, %.2f)" % max_head_down)
	_free(a)

func test_social_links_rechts_gespiegeld_en_vrije_hand_werkt() -> void:
	var xs := {}
	for side in ["R", "L"]:
		var a = _actor(2, 33)
		a.set_posture("social", true, {"support": side, "wrist_turn": 0.02, "leg_spread": 0.012, "breath": 0.5})
		_step(a, 80)
		var cfg: Dictionary = a._posture_live_cfg()
		assert_eq(cfg["support"], side)
		var sx := _hand(a, side).x
		xs[side] = a._rest_cur[side][0].x
		assert_true(signf(sx) == (1.0 if side == "R" else -1.0), "steunarm aan de eigen kant (%s: %.2f)" % [side, sx])
		# vrije hand pakt een fiche / tikt op het vilt: steunarm blijft op zijn plek, vrije arm werkt
		var sup0 := _hand_h(a, side)
		var free_s: String = cfg["free"]
		var max_free := 0.0
		var max_sup := 0.0
		var free0 := _hand(a, free_s)
		a.gesture_bet(STACK, BET)
		for i in 230:
			_step(a, 1)
			max_free = maxf(max_free, free0.distance_to(_hand(a, free_s)))
			max_sup = maxf(max_sup, sup0.distance_to(_hand_h(a, side)))
		assert_true(max_free > 0.08, "%s: vrije hand werkt (bewoog %.3f m)" % [side, max_free])
		assert_true(max_sup < 0.008, "%s: steunarm blijft liggen tijdens de inzet (%.4f m)" % [side, max_sup])
		assert_true(sup0.distance_to(_hand_h(a, side)) < 0.006, "%s: steunarm komt terug" % side)
		a.gesture_check()
		for i in 160:
			_step(a, 1)
			max_sup = maxf(max_sup, sup0.distance_to(_hand_h(a, side)))
		assert_true(max_sup < 0.01, "%s: steunarm blijft ook bij check (%.4f m)" % [side, max_sup])
		_free(a)
	assert_true(absf(float(xs["R"]) + float(xs["L"])) < 0.03, "links en rechts zijn gespiegeld (%.3f / %.3f)" % [xs["R"], xs["L"]])

func test_aandachtig_oogt_alert_zonder_gespannen_schouders() -> void:
	var a = _actor(9, 41)
	a.set_posture("attentive", true, {"support": "L", "wrist_turn": -0.03, "leg_spread": 0.015, "breath": 0.5})
	_step(a, 80)
	var cfg: Dictionary = a._posture_live_cfg()
	assert_true(float(cfg["spine_pitch"]) > 0.0 and float(cfg["spine_pitch"]) <= 0.05, "licht voorwaarts, geen diepe buiging")
	assert_true(float(cfg["shoulder"]) < 0.0, "schouders laag")
	assert_true(float(cfg["jaw"]) > 0.005, "losse kaak")
	var hR := _hand(a, "R")
	var hL := _hand(a, "L")
	assert_true(hR.y > Dims.RAIL_Y - 0.03 and hL.y > Dims.RAIL_Y - 0.03, "brede onderarmsteun op de rand")
	var fwd0 := _spine_fwd(a)
	var max_sh := 0.0
	for i in 300:
		_step(a, 1)
		max_sh = maxf(max_sh, a._p["sh"])
	assert_true(max_sh < 0.02, "geen opgetrokken schouders (max schouderstand %.3f)" % max_sh)
	assert_true(absf(_spine_fwd(a) - fwd0) < 0.09 and a._lean_back() < 0.02, "blijft rustig alert zitten")
	# diepe buiging alleen als korte functionele actie (kaarten bekijken), daarna terug
	var max_lean := 0.0
	a.gesture_peek(CARDS)
	for i in 260:
		_step(a, 1)
		max_lean = maxf(max_lean, a.lean_add)
	assert_true(max_lean > 0.08 and max_lean < 0.16, "korte functionele buiging (%.2f rad)" % max_lean)
	assert_true(absf(a.lean_add) < 0.02, "daarna weer rechtop in de houding")
	_free(a)

# ------------------------------------------------------------------ VT-125/126: aparte keuzes en een inzet overleven

func test_houding_stemming_en_emote_zijn_los_van_elkaar() -> void:
	var a = _actor(6, 55)
	a.set_posture("recline", true, {"support": "R", "wrist_turn": 0.0, "leg_spread": 0.015, "breath": 0.5})
	a.set_base_mood(Social.CONFIDENT)
	a.set_mood(Social.CONFIDENT)
	_step(a, 70)
	var lean0: float = a._lean_back()
	var support0: Vector3 = _hand(a, "R")
	a.play_emote(Social.NOD, 1)
	for i in 220:
		_step(a, 1)
	assert_eq(a.get_posture(), "recline", "na de emote zit de speler nog achterover")
	assert_eq(a.rest_kind, "recline")
	assert_eq(a.mood, Social.CONFIDENT, "stemming blijft opgewekt na de emote")
	assert_true(absf(a._lean_back() - lean0) < 0.025, "stoelpositie blijft gelijk")
	assert_true(support0.distance_to(_hand(a, "R")) < 0.012, "steunhand staat weer op zijn plek")
	a.set_mood(Social.RELAXED)
	_step(a, 60)
	assert_eq(a.get_posture(), "recline", "neutrale/relaxte stemming zet de stoel niet terug")
	assert_true(absf(a._lean_back() - lean0) < 0.025)
	assert_eq(a.rest_kind, "recline")
	_free(a)
	# de twee blijvende keuzes staan los in de instellingen
	var old_p: String = Settings.posture
	var old_m: int = Settings.mood
	Settings.posture = "recline"
	Settings.mood = Social.CONFIDENT
	Settings.save_settings()
	Settings.posture = "social"
	Settings.mood = 0
	Settings.load_settings()
	assert_eq(Settings.posture, "recline", "zithouding bewaard")
	assert_eq(Settings.mood, Social.CONFIDENT, "stemming bewaard")
	Settings.posture = old_p
	Settings.mood = old_m
	Settings.save_settings()

func test_eigen_houding_overleeft_check_call_en_fold() -> void:
	for pid in Posture.IDS:
		for model in [6, 2]:
			var a = _actor(model, 61)
			a.set_posture(pid, true, {"support": "R", "wrist_turn": 0.02, "leg_spread": 0.015, "breath": 0.5})
			_step(a, 90)
			var supp: String = a._posture_live_cfg()["support"]
			var sup0 := _hand_h(a, supp)
			var hip0 := _hips(a)
			var rest0 = a._rest_cur.duplicate(true)
			for kind in ["check", "bet", "fold"]:
				match kind:
					"check":
						a.gesture_check()
					"bet":
						a.gesture_bet(STACK, BET)
					"fold":
						a.gesture_fold(CARDS)
				var max_step := 0.0
				var prev := _hand_h(a, supp)
				for i in 280:
					_step(a, 1)
					var cur := _hand_h(a, supp)
					max_step = maxf(max_step, prev.distance_to(cur))
					prev = cur
				assert_true(prev.distance_to(sup0) < 0.01, "%s/%s na %s: steunhand terug (%.4f m)" % [pid, Catalog.entry(model)["id"], kind, prev.distance_to(sup0)])
				assert_true(absf(hip0.y - _hips(a).y) < 0.02 and absf(hip0.z - _hips(a).z) < 0.05, "%s na %s: bekken terug op zijn steunpunt" % [pid, kind])
				assert_true(max_step < 0.05, "%s na %s: geen sprong (max %.3f m per beeld)" % [pid, kind, max_step])
				assert_eq(a.get_posture(), pid, "houding blijft gekozen")
				assert_eq(a.rest_kind, pid)
			assert_true(a._rest_cur.has(supp), "steunpunt nog bekend")
			_free(a)
