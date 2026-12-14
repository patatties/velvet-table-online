extends "case_base.gd"
## Tests voor de realistische personages (Microsoft Rocketbox): catalogus en assets, builder, de proxy -> skelet-
## koppeling (handen en voeten van het echte skelet komen waar de actor ze wil hebben), gezicht via blendshapes,
## handhoudingen en de procedurele fallback.

const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")
const Builder = preload("res://game/avatar/rocketbox_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Social = preload("res://game/avatar/avatar_social.gd")

func _tree_root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root

func _actor(model: int, sit := true):
	var app = AvatarAppearance.preset_for_model(model)
	var a := Actor.new()
	_tree_root().add_child(a)
	a.setup(Builder.new().build(app), sit, 7)
	return a

func _cleanup(a: Node) -> void:
	_tree_root().remove_child(a)
	a.free()

func _step(a, n: int, dt := 0.05) -> void:
	for i in n:
		a._update(dt)
		a.rig.sync(dt)

# ------------------------------------------------------------------ catalogus

func test_catalogus_compleet_en_assets_aanwezig() -> void:
	assert_true(Catalog.count() >= 8 and Catalog.count() <= 12, "8 tot 12 personages: %d" % Catalog.count())
	var ids := {}
	var frames := {}
	for i in Catalog.count():
		var e: Dictionary = Catalog.entry(i)
		ids[e["id"]] = true
		frames[e["frame"]] = frames.get(e["frame"], 0) + 1
		assert_true(Catalog.available(i), "assets van %s aanwezig" % e["id"])
		for t in ["head_color", "head_normal", "head_spec", "body_color", "body_normal", "body_spec"]:
			assert_true(ResourceLoader.exists(Catalog.dir_of(i) + t + ".webp"), "%s/%s" % [e["id"], t])
		assert_true(AvatarAppearance.preset_for_model(i) != null, "elk model heeft een preset (%s)" % e["id"])
	assert_eq(ids.size(), Catalog.count(), "unieke id's")
	assert_true(frames.get("f", 0) >= 4 and frames.get("m", 0) >= 4, "mannen en vrouwen")
	assert_true(not Catalog.valid(-1) and not Catalog.valid(Catalog.count()) and not Catalog.valid("bf01"))
	assert_true(FileAccess.file_exists("res://assets/avatars/LICENSE-Rocketbox.txt"), "MIT-licentie en naamsvermelding meegeleverd")

func test_presets_zijn_realistisch_en_uniek() -> void:
	var ps := AvatarAppearance.presets()
	var models := {}
	for p in ps:
		assert_true(p.is_realistic(), "%s is een realistisch personage" % p.name)
		models[p.model] = true
		assert_eq(AvatarAppearance.from_wire(p.to_wire()).to_dict(), p.to_dict(), "wire-rondreis %s" % p.name)
	assert_eq(models.size(), ps.size(), "elk preset een ander model")

# ------------------------------------------------------------------ builder

func test_builder_bouwt_alle_modellen_met_skelet_en_gezicht() -> void:
	var b := Builder.new()
	for i in Catalog.count():
		var av: Node3D = b.build(AvatarAppearance.preset_for_model(i))
		var rig = av.get_meta("rig")
		assert_true(rig != null and rig.skel != null, "rig met skelet (%d)" % i)
		assert_eq(av.get_meta("model_id", ""), Catalog.entry(i)["id"])
		for bone in ["Hips", "Spine", "Neck", "Head", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm",
				"RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot"]:
			assert_true(rig.bone(bone) != null, "proxy %s" % bone)
		assert_true(rig.has_face_shapes(), "blendshapes voor knipperen/gezicht (%d)" % i)
		assert_eq(rig.eyes.size(), 2)
		var tris := 0
		for mi in rig.skel.get_children():
			if mi is MeshInstance3D:
				for s in mi.mesh.get_surface_count():
					tris += mi.mesh.surface_get_array_index_len(s) / 3
		assert_true(tris > 5000 and tris < 20000, "driehoeken %d: %d" % [i, tris])
		var h: float = rig.dims["height"]
		assert_true(h > 1.5 and h < 2.0, "lengte %.2f m" % h)
		av.free()

func test_fallback_procedureel() -> void:
	var a = AvatarAppearance.presets()[0]
	a.model = -1
	var av: Node3D = Builder.new().build(a)
	var rig = av.get_meta("rig")
	assert_true(rig.mouth != null, "model -1 -> procedurele builder")
	av.free()

# ------------------------------------------------------------------ koppeling proxy -> skelet

func test_skelet_volgt_de_ik_handen_op_doel() -> void:
	for model in [0, 6, 10]:
		var a = _actor(model, true)
		a.disable_mocap()     # rustdoel = procedurele houding (mocap: zie test_mocap_*)
		a.set_reach(preload("res://game/table_dims.gd").SEAT_RIM)
		_step(a, 6)
		for side in ["R", "L"]:
			var pre := "Right" if side == "R" else "Left"
			var want: Vector3 = a.rest_target(side)
			var proxy: Vector3 = a.local_xf(a.rig.bone(pre + "Hand")).origin
			var real: Vector3 = a.rig.bone_root_pos("Bip01 %s Hand" % side)
			assert_true(proxy.distance_to(want) < 0.02, "proxy-pols %s op doel (%.3f)" % [side, proxy.distance_to(want)])
			assert_true(real.distance_to(proxy) < 0.01, "skelet-pols %s volgt proxy (%.3f m, model %d)" % [side, real.distance_to(proxy), model])
		# tijdens een gebaar en met opgehaalde schouders (geirriteerd)
		a.set_mood(Social.IRRITATED)
		var c := Vector3(0.1, 0.79, -0.42)
		a.gesture_bet(c, c + Vector3(0, 0, -0.2))
		for i in 12:
			a._update(0.05)
			a.rig.sync(0.05)
			var p: Vector3 = a.local_xf(a.rig.bone("RightHand")).origin
			assert_true(a.rig.bone_root_pos("Bip01 R Hand").distance_to(p) < 0.012, "gebaar: skelet volgt (%d)" % i)
		var head_p: Vector3 = a.local_xf(a.rig.bone("Head")).origin
		assert_true(a.rig.bone_root_pos("Bip01 Head").distance_to(head_p) < 0.01, "hoofd volgt")
		_cleanup(a)

func test_zittend_voeten_op_de_vloer_en_niet_door_de_zitting() -> void:
	for model in range(Catalog.count()):
		var a = _actor(model, true)
		_step(a, 3)
		for s in ["L", "R"]:
			var foot: Vector3 = a.rig.bone_root_pos("Bip01 %s Foot" % s)
			var toe: Vector3 = a.rig.bone_root_pos("Bip01 %s Toe0" % s)
			var knee: Vector3 = a.rig.bone_root_pos("Bip01 %s Calf" % s)
			assert_true(absf(foot.y - a.rig.dims["ankle_h"]) < 0.03, "enkel op hoogte (%.3f, model %d)" % [foot.y, model])
			assert_true(toe.y > -0.02 and toe.y < 0.06, "tenen op de vloer (%.3f, model %d)" % [toe.y, model])
			assert_true(knee.y > 0.4 and knee.y > foot.y + 0.3, "knie boven de voet (%.2f / %.2f)" % [knee.y, foot.y])
		var pel: Vector3 = a.rig.bone_root_pos("Bip01 Pelvis")
		assert_true(pel.y > a.rig.SEAT_TOP + 0.04, "bekken boven de zitting (%.3f)" % pel.y)
		_cleanup(a)

func test_staand_geen_t_pose() -> void:
	var a = _actor(2, false)
	_step(a, 5)
	for s in ["L", "R"]:
		var sh: Vector3 = a.rig.bone_root_pos("Bip01 %s UpperArm" % s)
		var hand: Vector3 = a.rig.bone_root_pos("Bip01 %s Hand" % s)
		assert_true(sh.y - hand.y > 0.45, "arm hangt omlaag (%.2f)" % (sh.y - hand.y))
		assert_true(absf(hand.x) < absf(sh.x) + 0.12, "hand langs het lichaam")
	_cleanup(a)

# ------------------------------------------------------------------ gezicht en handen

func test_knipperen_en_stemmingen_via_blendshapes() -> void:
	var a = _actor(4, true)
	var blink := []
	for i in 300:
		a._update(0.02)
		blink.append(a.rig.blend_value("EyeBlinkLeft"))
	assert_true(blink.max() > 0.8, "knippert (max %.2f)" % blink.max())
	assert_true(blink.min() < 0.2, "ogen meestal open (min %.2f)" % blink.min())
	a.set_mood(Social.CONFIDENT)
	for i in 120:
		a._update(0.03)
	assert_true(a.rig.blend_value("MouthSmileLeft") > a.rig.blend_value("MouthSmileRight") + 0.05, "scheve glimlach (zelfverzekerd)")
	a.set_mood(Social.DISAPPOINTED)
	for i in 200:
		a._update(0.03)
	assert_true(a.rig.blend_value("MouthFrownLeft") > 0.2, "teleurgesteld: mondhoeken omlaag")
	assert_true(a.rig.blend_value("BrowInnerUp") > 0.3, "teleurgesteld: wenkbrauwen binnen omhoog")
	assert_eq(a.rig.blend_value("MouthSmileLeft"), 0.0)
	a.set_mood(Social.IRRITATED)
	for i in 200:
		a._update(0.03)
	assert_true(a.rig.blend_value("BrowDownLeft") > 0.3, "geirriteerd: fronsen")
	_cleanup(a)

func test_vuist_met_duim_kromt_de_vingers() -> void:
	var a = _actor(7, true)
	_step(a, 4)
	var hand: Vector3 = a.rig.bone_root_pos("Bip01 R Hand")
	var tip_open: float = a.rig.bone_root_pos("Bip01 R Finger12").distance_to(hand)
	a.rig.set_hand_pose("R", "fist_thumb")
	_step(a, 20)
	hand = a.rig.bone_root_pos("Bip01 R Hand")
	var tip_fist: float = a.rig.bone_root_pos("Bip01 R Finger12").distance_to(hand)
	assert_true(tip_fist < tip_open - 0.025, "vingertop dichter bij de pols in een vuist (%.3f -> %.3f)" % [tip_open, tip_fist])
	_cleanup(a)

func test_emotes_en_gebaren_zonder_fouten() -> void:
	var a = _actor(9, true)
	var c := Vector3(0.0, 0.9, -0.7)
	a.gesture_peek(c)
	_step(a, 30)
	for e in Social.EMOTE_COUNT:
		a.play_emote(e)
		_step(a, 25)
	a.gesture_allin(c, c + Vector3(0, 0, -0.2))
	_step(a, 40)
	a.look_at_point(Vector3(0, 1.4, 6.0), 3.0)
	_step(a, 40)
	assert_true(a.rig.bone_root_pos("Bip01 Head").y > 1.0, "hoofd nog op zijn plek")
	_cleanup(a)

# ------------------------------------------------------------------ motion capture (Rocketbox-animaties, mocap_layer.gd)

const MocapLayer = preload("res://game/avatar/mocap_layer.gd")

## Tafelrand zoals in table_view.gd (SEAT_RIM): overal even ver.
func _rim() -> PackedFloat32Array:
	var r := PackedFloat32Array()
	for k in 13:
		r.append(preload("res://game/table_dims.gd").SEAT_RIM + absf(k - 6) * 0.004)
	return r

func test_mocap_bibliotheek_compleet_en_gecomprimeerd() -> void:
	var lib: AnimationLibrary = MocapLayer.library()
	assert_true(lib != null, "assets/animations/seated.res aanwezig")
	for sex in ["m", "f"]:
		for c in ["breathe", "neutral1", "neutral2", "relaxed", "waiting", "look", "touchface", "shrug", MocapLayer.LEAN]:
			var n: String = sex + "_" + c
			assert_true(lib.has_animation(n), "clip %s" % n)
			var a: Animation = lib.get_animation(n)
			assert_true(a.length > 1.0 and a.get_track_count() == 21, "%s: %.1f s, %d sporen" % [n, a.length, a.get_track_count()])
	assert_true(FileAccess.file_exists("res://assets/animations/LICENSE-Rocketbox-animations.txt"), "licentie en bronvermelding")

func test_mocap_zitten_handen_voeten_en_tafel() -> void:
	for model in [0, 4, 6, 9]:
		var a = _actor(model, true)
		assert_true(a.mocap != null, "mocap actief (model %d)" % model)
		a.set_rim(_rim())
		var worst_hand := 1.0
		var worst_foot := 0.0
		for i in 240:
			a._update(0.05)
			a.rig.sync(0.05)
			for s in ["L", "R"]:
				var w: Vector3 = a.rig.bone_root_pos("Bip01 %s Hand" % s)
				var surf: float = a.table_surface(w.x, -w.z)
				if surf > 0.0:
					worst_hand = minf(worst_hand, w.y - surf)
				var ft: Vector3 = a.rig.bone_root_pos("Bip01 %s Foot" % s)
				worst_foot = maxf(worst_foot, absf(ft.y - a.rig.dims["ankle_h"]))
				var toe: Vector3 = a.rig.bone_root_pos("Bip01 %s Toe0" % s)
				assert_true(toe.y > -0.03, "tenen niet door de vloer (%.3f)" % toe.y)
			var pel: Vector3 = a.rig.bone_root_pos("Bip01 Pelvis")
			assert_true(pel.y > a.rig.SEAT_TOP + 0.03 and pel.y < a.rig.SEAT_TOP + 0.16, "bekken op de zitting (%.3f)" % pel.y)
		assert_true(worst_hand > 0.0, "polsen nooit in de tafel (min %.3f m boven het oppervlak, model %d)" % [worst_hand, model])
		assert_true(worst_foot < 0.03, "enkels op de vloer (max %.3f, model %d)" % [worst_foot, model])
		_cleanup(a)

func test_mocap_skelet_volgt_proxy_exact() -> void:
	var a = _actor(10, true)
	a.set_rim(_rim())
	_step(a, 30)
	for pr in a.rig.PROXIES:
		var p: Vector3 = a.local_xf(a.rig.bone(pr[0])).origin
		assert_true(a.rig.bone_root_pos(pr[1]).distance_to(p) < 0.002, "%s volgt" % pr[0])
	_cleanup(a)

func test_mocap_niet_twee_tegelijk_hetzelfde() -> void:
	var actors: Array = []
	for i in 6:
		actors.append(_actor([6, 7, 8, 9, 10, 11][i], true))
	var bases := {}
	for a in actors:
		bases[a.mocap.current()["base"]] = true
	assert_true(bases.size() >= 5, "6 mannen, minstens 5 verschillende idles (%d)" % bases.size())
	# friemelen: nooit twee tegelijk dezelfde clip
	for k in 400:
		var fids := {}
		for a in actors:
			a._update(0.05)
			var f: String = a.mocap.current()["fidget"]
			if f != "":
				assert_true(not fids.has(f), "friemel-clip %s maar bij een persoon tegelijk" % f)
				fids[f] = true
	for a in actors:
		_cleanup(a)

func test_mocap_gebaar_neemt_arm_over_en_geeft_terug() -> void:
	var a = _actor(2, true)
	a.set_rim(_rim())
	_step(a, 10)
	var rest_r: Vector3 = a._eff["R"]
	var c := Vector3(0.1, 0.79, -0.45)
	a.gesture_bet(c, c + Vector3(0, 0, -0.2))
	assert_true(a.mocap.suspended, "geen friemel-clips tijdens een gebaar")
	assert_true(a.hand_r.distance_to(rest_r) < 0.001, "gebaar begint waar de hand echt is")
	# gebaar volledig: de pols gaat naar het gebaardoel
	a._g_tween.kill()
	a._w_tween.kill()
	a.gw_r = 1.0
	a.hand_r = Vector3(0.16, 0.86, -0.4)
	_step(a, 40)
	var got: Vector3 = a.local_xf(a.rig.bone("RightHand")).origin
	assert_true(got.distance_to(a.hand_r) < 0.02, "pols op het gebaardoel (%s -> %s, schouder %s)" % [a.hand_r, got, a.local_xf(a.rig.bone("RightUpperArm")).origin])
	# gewicht terug naar 0: de pols volgt weer de mocap (en zit dus niet meer op het gebaardoel)
	a.gw_r = 0.0
	a.mocap.suspended = false
	_step(a, 2)
	assert_true(a._eff["R"].distance_to(a.local_xf(a.rig.bone("RightHand")).origin) < 0.02, "mocap-pols")
	_cleanup(a)

## Rusthoudingen: de handen liggen echt op de rand/het vilt (contact, niet erin, niet erboven zweven), met een
## passende vingerhouding; een hand dekt de kaarten af als er kaarten liggen.
func test_rusthouding_handen_liggen_op_tafel() -> void:
	for model in [0, 6]:
		for kind in ["rail", "fold", "cards"]:
			var a = _actor(model, true)
			a.set_rim(_rim())
			a.cards_local = Vector3(0.0, 0.755, -(preload("res://game/table_dims.gd").SEAT_RIM + 0.135))
			a.rest_kind = kind
			a._rest_next = 1.0e9
			a.mocap.set_process(false)
			# geen friemel-clips met de armen tijdens de meting
			a.mocap._next_fid = 1.0e9
			a.mocap._next_base = 1.0e9
			_step(a, 80)
			for s in ["L", "R"]:
				var w: Vector3 = a.rig.bone_root_pos("Bip01 %s Hand" % s)
				var surf: float = a.table_surface(w.x, -w.z)
				assert_true(surf > 0.0, "%s-hand boven de tafel (%s, %s)" % [s, kind, w])
				var gap: float = w.y - surf
				assert_true(gap > 0.0 and gap < 0.1, "%s-pols op het oppervlak (%s, model %d): %.3f m" % [s, kind, model, gap])
				var tip: Vector3 = a.rig.bone_root_pos("Bip01 %s Finger22" % s)
				var ts: float = a.table_surface(tip.x, -tip.z)
				if ts > 0.0:
					assert_true(tip.y - ts > -0.01 and tip.y - ts < 0.07, "%s-vingertop raakt bijna het oppervlak (%s, model %d): %.3f" % [s, kind, model, tip.y - ts])
			if kind == "cards":
				var g: String = a._guard_side
				var gw: Vector3 = a.rig.bone_root_pos("Bip01 %s Hand" % g)
				assert_true(Vector2(gw.x, gw.z).distance_to(Vector2(a.cards_local.x, a.cards_local.z)) < 0.14, "hand op de kaarten (%s)" % gw)
				assert_eq(a.rig.get_hand_pose(g), "flat")
			_cleanup(a)

# ------------------------------------------------------------------ levendigheid (temperament, adem, tikken, drinken)

const Temperament = preload("res://game/avatar/avatar_temperament.gd")

func test_temperament_vast_per_preset_en_verschillend() -> void:
	var a = _actor(9, true)      # Bruno
	assert_eq(a.temper, Temperament.RELAXED, "Bruno is ontspannen")
	var b = _actor(6, true)      # Casper
	assert_eq(b.temper, Temperament.NERVOUS, "Casper is nerveus")
	assert_true(b._tempo() > a._tempo() * 1.1, "nerveus beweegt sneller dan ontspannen")
	assert_true(b.glance_scale() < a.glance_scale(), "nerveus kijkt vaker weg")
	var seen := {}
	for p in AvatarAppearance.presets():
		seen[Temperament.for_person(p.name, RandomNumberGenerator.new())] = true
	assert_eq(seen.size(), 3, "alle drie de temperamenten komen voor aan tafel")
	_cleanup(a)
	_cleanup(b)

func test_ademhaling_en_gewichtsverschuiving_zichtbaar() -> void:
	var a = _actor(9, true)
	a.set_rim(_rim())
	var lo := 9.0
	var hi := -9.0
	var shift_max := 0.0
	for i in 1200:
		a._update(0.05)
		a.rig.sync(0.05)
		var y: float = a.rig.bone("RightUpperArm").position.y
		lo = minf(lo, y)
		hi = maxf(hi, y)
		shift_max = maxf(shift_max, a._shift.length())
	assert_true(hi - lo > 0.004, "schouders gaan zichtbaar op en neer met de adem (%.4f m)" % (hi - lo))
	assert_true(shift_max > 0.01, "gewicht verschuift (%.3f rad)" % shift_max)
	_cleanup(a)

func test_nerveus_trommelt_met_de_vingers() -> void:
	var a = _actor(6, true)      # Casper, nerveus
	a.set_rim(_rim())
	a.rest_kind = "rail"
	a._rest_next = 1.0e9
	a.mocap._next_fid = 1.0e9
	var lifted := 0.0
	for i in 800:
		a._update(0.05)
		for s in ["L", "R"]:
			for v in a.rig._finger_lift[s]:
				lifted = maxf(lifted, v)
	assert_true(lifted > 0.5, "binnen 40 s tikt of trommelt hij (%.2f)" % lifted)
	_cleanup(a)

## Zonder bijzettafeltje met glas (of buiten de scène: de testrunner heeft geen actieve boom) is er niets te drinken:
## het gebaar weigert netjes en de actor blijft gewoon in zijn rusthouding. Het drinken zelf: zie --gesture drink.
func test_drinken_zonder_glas_weigert_netjes() -> void:
	var a = _actor(2, true)
	a.set_rim(_rim())
	assert_true(not a.gesture_drink(), "geen glas, geen gebaar")
	_step(a, 20)
	assert_true(not a._glass_hold and a.hand_r.is_finite())
	_cleanup(a)

## Iedereen zit hoog genoeg: ogen ruim boven de tafelrand, ook als iemand onderuit zakt of voorover leunt
## (Bruno en de kleinere vrouwelijke personages verdwijnen niet achter de rand vanuit de standaardcamera).
func test_zithoogte_ogen_boven_de_rand() -> void:
	var rail := preload("res://game/table_dims.gd").rail_top()
	for model in Catalog.count():
		var a = _actor(model, true)
		a.set_rim(_rim())
		var lo := 9.0
		for i in 600:
			if i == 200:
				a.set_base_mood(Social.DISAPPOINTED if "DISAPPOINTED" in Social else 4)
			if i == 400:
				a.set_base_mood(2)
			a._update(0.05)
			a.rig.sync(0.05)
			lo = minf(lo, a.local_xf(a.rig.head_holder).origin.y)
		assert_true(lo > rail + 0.3, "ogen minstens 30 cm boven de rand (model %d: %.3f m)" % [model, lo - rail])
		_cleanup(a)
