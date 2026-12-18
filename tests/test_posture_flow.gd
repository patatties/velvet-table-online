extends "case_base.gd"
## Review VT-127 t/m VT-130 en VT-139: gewicht verplaatsen tussen houdingen, slok tijdens een beurt,
## geen tweeling, pasvorm in de zittende voorvertoning en dresscode per locatie.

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
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const Profile = preload("res://game/store/profile.gd")

const DT := 1.0 / 60.0
const CARDS := Vector3(0.0, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.135))
const STACK := Vector3(0.17, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.095))
const BET := Vector3(-0.03, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.28))
const NEEDS_TREE := true

func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root

func _actor(model := 6, seed_value := 7):
	var a = Actor.new()
	_root().add_child(a)
	a.setup(Builder.new().build(AvatarAppearance.preset_for_model(model)), true, seed_value)
	var rim := PackedFloat32Array()
	for k in 13:
		rim.append(Dims.SEAT_RIM)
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

# ------------------------------------------------------------------ VT-127: gewicht verplaatsen

func test_wisselen_verplaatst_gewicht_in_stappen_en_blijft_stabiel() -> void:
	var a = _actor(6, 71)
	a.set_posture("social", true, {"support": "R", "wrist_turn": 0.0, "leg_spread": 0.015, "breath": 0.5})
	_step(a, 90)
	var old_sup := "R"
	var new_sup := "L"
	var old_pos := _hand_h(a, old_sup)
	a.set_posture_speed(0.5)
	a.set_posture("recline", false, {"support": "L", "wrist_turn": 0.0, "leg_spread": 0.015, "breath": 0.5})
	var new_target: Vector3 = a._rest_target(new_sup)[0]
	var new_t_h := Vector2(new_target.x, new_target.z)
	var frames := 0
	var hand_stage_done := false
	var max_old_slide := 0.0
	var max_new_slide := 0.0
	var prev_new := _hand_h(a, new_sup)
	var max_hip_step := 0.0
	var min_hip_y := 9.0
	var max_hip_z := -9.0
	var min_hip_z := 9.0
	var prev_old := old_pos
	var prev_hip := _hips(a)
	var lean_in_hand_stage := 9.0
	var lean_after_trunk := 0.0
	var old_lifted := false
	while a._posture_u < 1.0 and frames < 600:
		_step(a, 1)
		frames += 1
		var cur_old := _hand_h(a, old_sup)
		var cur_new := _hand_h(a, new_sup)
		var hip := _hips(a)
		max_hip_step = maxf(max_hip_step, prev_hip.distance_to(hip))
		min_hip_y = minf(min_hip_y, hip.y)
		max_hip_z = maxf(max_hip_z, hip.z)
		min_hip_z = minf(min_hip_z, hip.z)
		if a._posture_u < Posture.STAGE_HAND:
			max_old_slide = maxf(max_old_slide, prev_old.distance_to(cur_old))
		else:
			max_new_slide = maxf(max_new_slide, prev_new.distance_to(cur_new))
			old_lifted = old_lifted or cur_old.distance_to(old_pos) > 0.03
		prev_old = cur_old
		prev_new = cur_new
		prev_hip = hip
		if a._posture_u < Posture.STAGE_HAND:
			lean_in_hand_stage = minf(lean_in_hand_stage, a._lean_back())
		if not hand_stage_done and a._posture_u >= Posture.STAGE_HAND:
			hand_stage_done = true
			assert_true(_hand_h(a, new_sup).distance_to(new_t_h) < 0.02,
				"eerst vindt de vrije hand het nieuwe steunpunt (%.3f m)" % _hand_h(a, new_sup).distance_to(new_t_h))
		if a._posture_u >= Posture.STAGE_TRUNK:
			lean_after_trunk = maxf(lean_after_trunk, a._lean_back())
	assert_true(hand_stage_done, "de wissel doorloopt de handstap")
	assert_true(max_old_slide < 0.002, "de belaste hand schuift niet terwijl de vrije hand steun zoekt (max %.4f m per beeld)" % max_old_slide)
	assert_true(max_new_slide < 0.002, "de nieuwe steunhand schuift niet tijdens de rompverplaatsing (max %.4f m per beeld)" % max_new_slide)
	assert_true(old_lifted, "de oude arm geeft pas na de rompverplaatsing vrij")
	assert_true(lean_in_hand_stage >= 0.10, "de romp verplaatst pas na de handstap (min %.2f)" % lean_in_hand_stage)
	assert_true(lean_after_trunk >= 0.42, "na de rompverplaatsing is de houding achterover (%.2f)" % lean_after_trunk)
	assert_true(min_hip_y >= Dims.SEAT_TOP + 0.04, "de heup komt niet door de zitting (min y %.3f)" % min_hip_y)
	assert_true(max_hip_z <= 0.36 and min_hip_z >= -0.16, "de heup blijft op de zitting (z %.3f..%.3f)" % [min_hip_z, max_hip_z])
	assert_true(max_hip_step < 0.03, "het gewicht verplaatst in kleine stappen (max %.3f m)" % max_hip_step)
	assert_true(frames >= 150, "op halve snelheid duurt de wissel langer (%.2f s)" % (frames * DT))
	# nieuwe steunhand staat op de rand, oude hand rust op de dij
	assert_true(_hand(a, new_sup).y > Dims.RAIL_Y - 0.03, "nieuwe steunhand ligt op de rand")
	assert_true(_hand(a, old_sup).y < _hand(a, new_sup).y - 0.03, "oude steunhand rust lager op de dij")
	# onderbroken wissel: halverwege een nieuwe houding, daarna rustig eindigen
	var b = _actor(6, 71)
	b.set_posture("recline", true, {"support": "R", "wrist_turn": 0.0, "leg_spread": 0.015, "breath": 0.5})
	_step(b, 60)
	b.set_posture_speed(0.5)
	b.set_posture("social")
	_step(b, 45)
	assert_true(b._posture_u > 0.1 and b._posture_u < 0.9, "midden in de wissel")
	b.set_posture("attentive")
	_step(b, 200)
	assert_true(b._posture_u >= 0.999, "onderbroken wissel loopt af")
	assert_eq(b.get_posture(), "attentive")
	var h0r := _hand_h(b, "R")
	var h0l := _hand_h(b, "L")
	_step(b, 80)
	assert_true(h0r.distance_to(_hand_h(b, "R")) < 0.006 and h0l.distance_to(_hand_h(b, "L")) < 0.01,
		"eindigt stabiel op de nieuwe steunpunten")
	assert_true(_hand(b, "R").y > Dims.RAIL_Y - 0.03 and _hand(b, "L").y > Dims.RAIL_Y - 0.03, "attentive: beide handen op de rand")
	_free(a)
	_free(b)

# ------------------------------------------------------------------ VT-128: slok blokkeert geen beurt

func _drink_rig():
	var seat := Node3D.new()
	_root().add_child(seat)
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
	a.setup(Builder.new().build(AvatarAppearance.preset_for_model(4)), true, 7)
	a.set_rim(PackedFloat32Array([Dims.SEAT_RIM, Dims.SEAT_RIM, Dims.SEAT_RIM, Dims.SEAT_RIM, Dims.SEAT_RIM, Dims.SEAT_RIM, Dims.SEAT_RIM,
		Dims.SEAT_RIM, Dims.SEAT_RIM, Dims.SEAT_RIM, Dims.SEAT_RIM, Dims.SEAT_RIM, Dims.SEAT_RIM]))
	a.set_process(false)
	a.cards_local = CARDS
	a.stack_local = STACK
	return [seat, side, g, a]

func test_slok_blokkeert_geen_beurt_of_gebaar() -> void:
	var r = _drink_rig()
	var seat = r[0]
	var side = r[1]
	var g = r[2]
	var a = r[3]
	assert_true(a.gesture_drink(), "drinkgebaar start")
	var peak := false
	for i in 380:
		_step(a, 1)
		if a._glass_hold and a._glass_tilt > 0.5:
			peak = true
			break
	assert_true(peak, "glas is bij de lippen")
	var gs := String(a.get_meta("glass_side", "R"))
	assert_true(a.hand_reserved(gs), "de hand met het glas is gereserveerd")
	assert_eq(a.gesture_hand_fidget(), false, "geen tweede handgebruik tijdens de slok")
	var orig: Transform3D = a._glass[0][1]
	var kids: int = side.get_child_count()
	var nodes: int = a._glass.size()
	# beurt begint midden in de slok: glas zacht terug, inzet gaat gewoon door
	a.cancel_drink_soft()
	a.gesture_bet(STACK, BET)
	assert_true(not a.hand_reserved(gs), "de hand is meteen vrij voor de beurt")
	assert_true(a._g_tween != null and a._g_tween.is_valid(), "de inzet is gestart")
	_step(a, 1)
	assert_true(g.transform.origin.distance_to(orig.origin) > 0.01, "het glas wordt teruggezet, niet meteen versprongen")
	var ev: Array = []
	a.gesture_event.connect(func(k): ev.append(k))
	for i in 30:
		_step(a, 1)
	assert_true(g.transform.origin.distance_to(orig.origin) < 0.002, "binnen een korte terugzetbeweging staat het glas terug")
	for i in 230:
		_step(a, 1)
	assert_true(ev.has("chips_grab") and ev.has("chips_release"), "de inzet is volledig uitgedaan (geen verloren invoer)")
	assert_eq(side.get_child_count(), kids, "geen dubbel glas")
	assert_eq(a._glass.size(), nodes, "hetzelfde glas")
	assert_true(not a._glass_hold, "geen glas in de hand")
	# tweede geval: een gewoon gebaar (check) op het hoogste punt van een nieuwe slok
	assert_true(a.gesture_drink(), "tweede slok start")
	var peak2 := false
	for i in 380:
		_step(a, 1)
		if a._glass_hold and a._glass_tilt > 0.5:
			peak2 = true
			break
	assert_true(peak2, "tweede slok bij de lippen")
	var knocked := [0]
	a.gesture_event.connect(func(k):
		if k == "knock":
			knocked[0] += 1)
	a.gesture_check()
	assert_true(not a._glass_hold, "nieuw gebaar neemt de hand over en zet het glas zacht terug")
	for i in 40:
		_step(a, 1)
	assert_true(g.transform.origin.distance_to(orig.origin) < 0.002, "glas staat terug na het gebaar")
	for i in 150:
		_step(a, 1)
	assert_true(knocked[0] >= 2, "check is uitgevoerd (%d tikken)" % knocked[0])
	assert_true(not a._glass_hold and a._drink_aim == Vector3.INF, "hand vrij en glas weg")
	_root().remove_child(seat)
	seat.free()

# ------------------------------------------------------------------ VT-129: geen tweeling

func test_zelfde_pose_geen_tweeling_en_blijft_bij_camerawissel() -> void:
	var sides := {}
	var wrist := {}
	var legs := {}
	var breath := {}
	for s in range(1, 17):
		var v: Dictionary = Posture.variant(s * 97, "Gast%d" % s)
		sides[v["support"]] = true
		wrist[snappedf(v["wrist_turn"], 0.01)] = true
		legs[snappedf(v["leg_spread"], 0.001)] = true
		breath[snappedf(v["breath"], 0.01)] = true
	assert_eq(sides.size(), 2, "steunzijde wisselt per personage")
	assert_true(wrist.size() >= 8, "polshoek varieert (%d)" % wrist.size())
	assert_true(legs.size() >= 8, "beenstand varieert (%d)" % legs.size())
	assert_true(breath.size() >= 8, "ademfase varieert (%d)" % breath.size())
	# vier avatars met dezelfde gekozen houding
	var actors: Array = []
	var cfgs: Array = []
	var supports := {}
	for i in 4:
		var a = _actor(6, 101 + i)
		a.set_posture("social", true)
		_step(a, 120)
		actors.append(a)
		var cfg: Dictionary = a._posture_live_cfg()
		cfgs.append(cfg.duplicate())
		supports[cfg["support"]] = true
	assert_eq(supports.size(), 2, "vier avatars gebruiken beide steunzijden")
	var free_pos: Array = []
	for a in actors:
		var free_s: String = a._posture_live_cfg()["free"]
		free_pos.append(_hand(a, free_s))
	var max_diff := 0.0
	for i in 4:
		for j in range(i + 1, 4):
			max_diff = maxf(max_diff, (free_pos[i] as Vector3).distance_to(free_pos[j]))
	assert_true(max_diff > 0.01, "handen staan niet allemaal gelijk (%d mm verschil)" % int(max_diff * 1000.0))
	# camerawissel/blik verandert de houding niet
	for i in 4:
		var a = actors[i]
		var before: Dictionary = a._posture_live_cfg().duplicate()
		var var0: Dictionary = a.posture_variant()
		var sup: String = before["support"]
		var h0 := _hand_h(a, sup)
		a.look_at_point(Vector3(-1.0 + i, 1.2, -2.0), 1.5, 1)
		a.set_rest_gaze(Vector3(0, 1.0, -2.0))
		_step(a, 120)
		assert_eq(a._posture_live_cfg(), before, "camerawissel: zelfde houding")
		assert_eq(a.posture_variant(), var0, "camerawissel: zelfde persoonlijke variant")
		assert_true(h0.distance_to(_hand_h(a, sup)) < 0.008, "steunhand blijft staan na de camerawissel")
	for a in actors:
		_free(a)

# ------------------------------------------------------------------ VT-130: pasvorm en zittende voorvertoning

func test_pasvorm_past_bij_elk_lichaam_en_elke_houding() -> void:
	var tested := 0
	for m in range(Catalog.count()):
		if not Catalog.available(m):
			continue
		tested += 1
		var a = _actor(m, 9)
		for pid in Posture.IDS:
			a.set_posture(pid, true, {"support": "R", "wrist_turn": 0.0, "leg_spread": 0.012, "breath": 0.5})
			_step(a, 60)
			var fit: Dictionary = a.posture_fit()
			for k in ["seat", "back_plane", "armrest", "floor", "rail_d", "rail_top", "hip_y", "foot_ok", "hip_ok", "arm_ok", "ok"]:
				assert_true(fit.has(k), "pasvormmaat %s" % k)
			assert_true(fit["foot_ok"], "%s %s: voeten passen op de vloer" % [Catalog.entry(m)["id"], pid])
			assert_true(fit["hip_ok"], "%s %s: heup past op de zitting" % [Catalog.entry(m)["id"], pid])
			assert_true(fit["arm_ok"], "%s %s: arm reikt naar de rand" % [Catalog.entry(m)["id"], pid])
			assert_true(fit["ok"], "%s %s: pasvorm ok" % [Catalog.entry(m)["id"], pid])
			var hip := _hips(a)
			assert_true(hip.y >= Dims.SEAT_TOP + 0.04 and hip.y < Dims.SEAT_TOP + 0.2, "%s %s: heup op de zitting (%.3f)" % [Catalog.entry(m)["id"], pid, hip.y])
			var supp: String = a._posture_live_cfg()["support"]
			var sw := _hand(a, supp)
			assert_true(sw.y >= Dims.rail_top() + 0.02 and sw.y < Dims.rail_top() + 0.25,
				"%s %s: mouw/pols raakt de rand zonder erin te verdwijnen (%.3f)" % [Catalog.entry(m)["id"], pid, sw.y])
			var ankles: Dictionary = a.rig.ankles()
			for side in ["Left", "Right"]:
				var ay: float = (ankles[side] as Vector3).y
				assert_true(absf(ay - float(a.rig.dims["ankle_h"])) < 0.06, "%s %s: voet op de vloer (%.3f)" % [Catalog.entry(m)["id"], pid, ay])
		_free(a)
	if tested == 0:
		assert_true(true, "geen Rocketbox-assets: overgeslagen")

var _env := {}
var _files := {"VT_PROFILE_FILE": "user://t_posture_profile.cfg", "VT_AVATAR_FILE": "user://t_posture_avatar.cfg"}

func _screen_begin():
	for k in _files:
		_env[k] = OS.get_environment(k)
		OS.set_environment(k, ProjectSettings.globalize_path(_files[k]))
		for e in ["", ".bak", ".tmp", ".broken"]:
			if FileAccess.file_exists(_files[k] + e):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(_files[k] + e))
	Profile.use(null)
	AvatarStore.override = null
	var s = Screen.new()
	_root().add_child(s)
	s.open(Screen.MODE_CREATOR)
	return s

func _screen_end(s):
	_free(s)
	for k in _env:
		OS.set_environment(k, _env[k])
	Profile.use(null)
	AvatarStore.override = null

func test_zittende_voorvertoning_toont_en_bewaard_keuze() -> void:
	var old_p: String = Settings.posture
	var old_m: int = Settings.mood
	Settings.posture = "social"
	Settings.mood = 0
	var s = _screen_begin()
	assert_eq(s._seated, false, "de voorvertoning start staand")
	assert_true(s._choice_label != null and s._choice_label.text.contains(tr("Sitting")), "de blijvende keuzes staan klein bij het profiel")
	s._pick_posture("recline")
	assert_eq(s._seated, true, "zittende voorvertoning met de echte stoel")
	assert_true(s._seat_geo != null and s._seat_geo.visible, "stoel en rand zijn zichtbaar")
	assert_true(s._actor != null and s._actor.seated, "het personage zit")
	assert_eq(s._actor.get_posture(), "recline", "de gekozen houding staat in de voorvertoning")
	assert_eq(Settings.posture, "recline", "de voorkeur is bewaard")
	assert_true(s._actor.posture_fit()["ok"], "de pasvorm klopt al in de voorvertoning")
	assert_true(s._choice_label.text.contains("Reclining"), "de keuze staat in de regel")
	s._pick_mood(Social.CONFIDENT)
	assert_eq(Settings.mood, Social.CONFIDENT, "stemming apart bewaard")
	assert_eq(s._actor.mood, Social.CONFIDENT, "stemming leeft door in de voorvertoning")
	assert_eq(s._actor.get_posture(), "recline", "stemming verandert de houding niet")
	s._set_seated_preview(false)
	assert_true(s._seat_geo.visible == false and s._actor.seated == false, "terug naar de staande voorvertoning")
	_screen_end(s)
	Settings.posture = old_p
	Settings.mood = old_m
	Settings.save_settings()

# ------------------------------------------------------------------ VT-139: dresscode per locatie

func test_dresscode_per_locatie_en_eigen_outfit_blijft() -> void:
	assert_eq(DressCode.NAMES.size(), 3)
	assert_true(DressCode.palette("yacht")["formality"] < DressCode.palette("penthouse")["formality"])
	assert_true(DressCode.palette("penthouse")["formality"] < DressCode.palette("montecarlo")["formality"])
	var preset := AvatarAppearance.presets()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var stage_outs := {}
	for sid in DressCode.NAMES:
		var outs := {}
		for p in preset:
			var app = p.duplicate_app()
			DressCode.apply(app, rng, sid)
			outs[app.outfit] = int(outs.get(app.outfit, 0)) + 1
		stage_outs[sid] = outs
	# aan dek geen bestuursvergadering: geen smoking bij de bots
	assert_true(not stage_outs["yacht"].has("smoking"), "jacht: geen smoking-dresscode (%s)" % str(stage_outs["yacht"]))
	assert_true(stage_outs["yacht"].has("linnen") or stage_outs["yacht"].has("casual"), "jacht: linnen/open boord aan dek")
	# casino: klassiek formeel
	assert_true(stage_outs["montecarlo"].get("smoking", 0) >= 6, "Monte Carlo: overwegend formeel (%s)" % str(stage_outs["montecarlo"]))
	assert_true(stage_outs["montecarlo"].get("smoking", 0) > stage_outs["yacht"].get("smoking", 0), "sfeer verschilt per locatie")
	assert_true(stage_outs["yacht"].size() >= 3, "aan dek verschillende kledingstukken")
	# deterministisch per naam + locatie; ander locatie = andere outfit
	var v1 = AvatarAppearance.preset_by_name("Victor").duplicate_app()
	var v2 = AvatarAppearance.preset_by_name("Victor").duplicate_app()
	DressCode.apply(v1, rng, "yacht")
	DressCode.apply(v2, rng, "yacht")
	assert_eq(v1.outfit, v2.outfit, "zelfde gast + locatie: zelfde outfit")
	assert_eq(v1.outfit_color, v2.outfit_color)
	var changed := false
	for p in preset:
		var a1 = p.duplicate_app()
		var a2 = p.duplicate_app()
		DressCode.apply(a1, rng, "yacht")
		DressCode.apply(a2, rng, "montecarlo")
		if a1.outfit != a2.outfit or a1.outfit_color != a2.outfit_color:
			changed = true
	assert_true(changed, "locatie verandert het kledingpalet")
	# persoonlijk herkenningspunt blijft: vaste accessoires per gezicht, en accessoires worden niet aangeraakt
	for nm in BotWear.STYLE:
		assert_true(BotWear.STYLE.has(nm))
	assert_eq(BotWear.STYLE["Victor"], ["watch_steel", "guard_coin"], "Victor houdt zijn vaste herkenningspunten")
	var app2 = AvatarAppearance.preset_by_name("Victor").duplicate_app()
	var watch_n: int = preload("res://game/store/item_catalog.gd").by_id("watch_steel")["n"]
	app2.set_extra("watch", watch_n)
	DressCode.apply(app2, rng, "montecarlo")
	assert_eq(app2.extra("watch"), watch_n, "accessoire/herkenningspunt blijft om")
	# eigen outfit van de speler blijft
	var own = AvatarAppearance.new()
	own.name = "Player"
	own.outfit = "smoking"
	own.outfit_color = 3
	DressCode.apply(own, rng, "yacht")
	assert_eq(own.outfit, "smoking", "eigen outfitkeuze wordt gerespecteerd")
	assert_eq(own.outfit_color, 3)
	# BotWear past de dresscode toe en respecteert de eigen look
	var b = BotWear.dress(AvatarAppearance.preset_by_name("Victor").duplicate_app(), rng, "yacht")
	assert_true(b.outfit in ["linnen", "casual"], "BotWear geeft de bot de jacht-dresscode (%s)" % b.outfit)
	var own2 = BotWear.dress(own, rng, "yacht")
	assert_eq(own2.outfit, "smoking", "BotWear laat het eigen personage staan")
