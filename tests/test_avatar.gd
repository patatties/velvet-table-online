extends "case_base.gd"
## Tests voor het personagesysteem: datamodel (validatie, rondreis, presets, opslag), de procedurele builder,
## de actor (IK, kijken met limieten, gebaren) en de stemming/emote-berichten.

const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const Builder = preload("res://game/avatar/procedural_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const MeshKit = preload("res://game/avatar/mesh_kit.gd")

func _tree_root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root

# ------------------------------------------------------------------ datamodel

func test_standaard_is_geldig_en_rondreis_dictionary() -> void:
	var a = AvatarAppearance.new()
	var d: Dictionary = a.to_dict()
	var b = AvatarAppearance.from_dict(d)
	assert_eq(b.to_dict(), d, "rondreis via Dictionary")
	assert_true(a.equals(b))
	assert_eq(b.key(), a.key())

func test_validatie_onbekende_sleutels_en_waarden() -> void:
	var a = AvatarAppearance.from_dict({"name": "Piet", "outfit": "ruimtepak", "skin": 99, "hair_style": 7, "frame": "x",
		"onbekend": 1, "accessories": ["bril", "jetpack", "bril", "hoed"], "hair_color": "rood", "eye_color": -1})
	var def = AvatarAppearance.new()
	assert_eq(a.name, "Piet")
	assert_eq(a.outfit, def.outfit, "onbekend outfit genegeerd")
	assert_eq(a.skin, def.skin, "skin buiten bereik genegeerd")
	assert_eq(a.hair_style, def.hair_style, "verkeerd type genegeerd")
	assert_eq(a.frame, def.frame)
	assert_eq(a.hair_color, def.hair_color)
	assert_eq(a.eye_color, def.eye_color)
	assert_eq(a.accessories, ["bril", "hoed"], "alleen bekende accessoires, zonder dubbele, in vaste volgorde")
	assert_true(not a.to_dict().has("onbekend"), "onbekende sleutels vallen weg")
	assert_eq(AvatarAppearance.from_dict("geen dict").to_dict(), def.to_dict(), "geen Dictionary -> standaard")

func test_naam_opschonen_en_lengte() -> void:
	assert_eq(AvatarAppearance.clean_name("  Marie\n\t"), "Marie")
	assert_eq(AvatarAppearance.clean_name(""), "Player")
	assert_eq(AvatarAppearance.clean_name(42), "Player")
	assert_eq(AvatarAppearance.clean_name("x".repeat(60)).length(), AvatarAppearance.MAX_NAME)
	assert_eq(AvatarAppearance.clean_name("a" + String.chr(0x202E) + "b"), "ab")

func test_wire_rondreis_en_bereik() -> void:
	for p in AvatarAppearance.presets():
		var w: Dictionary = p.to_wire()
		assert_eq(AvatarAppearance.from_wire(w).to_dict(), p.to_dict(), "wire-rondreis %s" % p.name)
		assert_eq(AvatarAppearance.sanitize_wire(w), w)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 40:
		var r = AvatarAppearance.random_look(rng, "R%d" % i)
		assert_eq(AvatarAppearance.from_wire(r.to_wire()).to_dict(), r.to_dict(), "willekeurig personage %d" % i)

func test_wire_ongeldige_waarden_worden_genegeerd() -> void:
	var def = AvatarAppearance.new()
	var w := {"n": "Z", "fr": 5, "bd": -3, "sk": 1000, "hs": "x", "hc": 2.5, "fh": 99, "of": 9, "oc": 1 << 30, "ac": 9999, "ey": null, "fs": [1],
		"extra": 1}
	var a = AvatarAppearance.from_wire(w)
	assert_eq(a.name, "Z")
	assert_eq(a.frame, def.frame)
	assert_eq(a.build, def.build)
	assert_eq(a.skin, def.skin)
	assert_eq(a.outfit, def.outfit)
	assert_eq(a.accessories, def.accessories, "bitmasker buiten bereik genegeerd")
	assert_true(not AvatarAppearance.sanitize_wire(w).has("extra"))
	assert_eq(AvatarAppearance.sanitize_wire("rommel"), {})
	assert_eq(AvatarAppearance.sanitize_wire([1, 2]), {})

func test_presets_twaalf_divers_en_uniek() -> void:
	var ps := AvatarAppearance.presets()
	assert_eq(ps.size(), 12)
	var names := {}
	var keys := {}
	var skins := {}
	var frames := {}
	for p in ps:
		names[p.name] = true
		keys[p.key()] = true
		skins[p.skin] = true
		frames[p.frame] = true
		assert_eq(AvatarAppearance.from_dict(p.to_dict()).to_dict(), p.to_dict(), "preset %s is geldig" % p.name)
	assert_eq(names.size(), 12, "unieke namen")
	assert_eq(keys.size(), 12, "unieke looks")
	assert_true(skins.size() >= 5, "diverse huidskleuren")
	assert_eq(frames.size(), 2, "mannelijke en vrouwelijke modellen")
	assert_true(AvatarAppearance.preset_by_name("Victor") != null)
	assert_true(AvatarAppearance.preset_by_name("Onbekend") == null)

func test_opslaan_en_laden_avatar_cfg() -> void:
	var path := "user://test_avatar_%d.cfg" % Time.get_ticks_usec()
	var a = AvatarAppearance.presets()[3]
	a.accessories = ["bril", "ketting"]
	assert_true(AvatarStore.save(a, path))
	var b = AvatarStore.load_current(path)
	assert_eq(b.to_dict(), a.to_dict(), "rondreis via avatar.cfg")
	# een beschadigd/handbewerkt bestand wordt gevalideerd
	var cfg := ConfigFile.new()
	cfg.set_value("avatar", "outfit", "raar")
	cfg.set_value("avatar", "skin", 4)
	cfg.set_value("avatar", "name", "Test")
	cfg.save(path)
	var c = AvatarStore.load_current(path)
	assert_eq(c.skin, 4)
	assert_eq(c.outfit, AvatarAppearance.new().outfit)
	DirAccess.remove_absolute(path)
	assert_eq(AvatarStore.load_current("user://bestaat_niet.cfg").name, AvatarAppearance.presets()[0].name, "ontbrekend bestand -> eerste preset")

# ------------------------------------------------------------------ builder

func _count_nodes(n: Node, into: Dictionary) -> void:
	into["nodes"] += 1
	if n is MeshInstance3D and n.mesh != null:
		into["meshes"] += 1
		for s in n.mesh.get_surface_count():
			var arr: Array = n.mesh.surface_get_arrays(s)
			into["tris"] += arr[Mesh.ARRAY_INDEX].size() / 3
	for c in n.get_children():
		_count_nodes(c, into)

func test_builder_bouwt_alle_presets_met_skelet() -> void:
	var b := Builder.new()
	for p in AvatarAppearance.presets():
		var av: Node3D = b.build(p)
		var rig = av.get_meta("rig")
		assert_true(rig != null, "rig-meta %s" % p.name)
		for bone in ["Hips", "Spine", "Neck", "Head", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm",
				"RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot"]:
			assert_true(rig.bone(bone) != null, "bot %s bij %s" % [bone, p.name])
		assert_eq(rig.eyes.size(), 2)
		assert_eq(rig.lids.size(), 2)
		assert_eq(rig.brows.size(), 2)
		assert_true(rig.mouth != null and rig.mouth.mesh != null)
		var cnt := {"nodes": 0, "meshes": 0, "tris": 0}
		_count_nodes(av, cnt)
		assert_true(cnt["tris"] > 20000 and cnt["tris"] < 150000, "driehoeken %s: %d" % [p.name, cnt["tris"]])
		assert_true(cnt["meshes"] < 60, "weinig meshes per personage: %d" % cnt["meshes"])
		av.free()

func test_builder_alle_combinaties_geldig() -> void:
	var b := Builder.new()
	var made := 0
	for outfit in AvatarAppearance.OUTFITS:
		for frame in AvatarAppearance.FRAMES:
			for build in AvatarAppearance.BUILDS:
				var a = AvatarAppearance.new({"outfit": outfit, "frame": frame, "build": build, "hair_style": "golvend",
					"facial_hair": "baard" if frame == "m" else "geen", "accessories": ["bril", "horloge", "hoed", "ketting"]})
				var av: Node3D = b.build(a)
				assert_true(av.get_child_count() > 0)
				made += 1
				av.free()
	assert_eq(made, 24)
	for hs in AvatarAppearance.HAIR_STYLES:
		for fh in AvatarAppearance.FACIAL_HAIR:
			var av2: Node3D = b.build(AvatarAppearance.new({"hair_style": hs, "facial_hair": fh}))
			assert_true(av2.get_meta("rig").head_holder != null, "%s/%s" % [hs, fh])
			av2.free()

func test_meshkit_normalen_wijzen_naar_buiten() -> void:
	var g := MeshKit.sphere(Vector3.ZERO, Vector3.ONE * 0.5, 16, 10)
	var out := 0
	for k in g["v"].size():
		if g["n"][k].dot(g["v"][k].normalized()) > 0.5:
			out += 1
	assert_true(out > g["v"].size() * 0.95, "bol: normalen naar buiten")
	var l := MeshKit.loft([[0.0, 0.1, 0.1, 0.0, 0.0], [0.3, 0.12, 0.1, 0.0, 0.0], [0.6, 0.08, 0.08, 0.0, 0.0]], 16)
	var ok := 0
	for k in l["v"].size():
		var radial: Vector3 = Vector3(l["v"][k].x, 0, l["v"][k].z)
		if radial.length() > 0.01 and l["n"][k].dot(radial.normalized()) > 0.3:
			ok += 1
	assert_true(ok > 20, "loft: normalen naar buiten (%d)" % ok)

# ------------------------------------------------------------------ actor

func _make_actor(seat_look := 0, sit := true):
	var a := Actor.new()
	_tree_root().add_child(a)
	a.setup(Builder.new().build(AvatarAppearance.presets()[seat_look]), sit, 3)
	return a

func _cleanup(a: Node) -> void:
	_tree_root().remove_child(a)
	a.free()

func test_actor_ik_raakt_het_handdoel() -> void:
	var a = _make_actor(1, true)
	a.set_reach(preload("res://game/table_dims.gd").SEAT_RIM)
	for i in 5:
		a._update(0.05)
	for side in ["R", "L"]:
		var bone: String = "RightHand" if side == "R" else "LeftHand"
		var want: Vector3 = a.rest_target(side)
		var got: Vector3 = a.local_xf(a.rig.bone(bone)).origin
		assert_true(got.distance_to(want) < 0.02, "pols %s op doel: %.3f m ernaast" % [side, got.distance_to(want)])
	# een doel buiten bereik: arm strekt zich, schiet niet door
	a.hand_r = Vector3(0.2, 1.0, -2.0)
	a._update(0.05)
	var reach_d: float = a.local_xf(a.rig.bone("RightUpperArm")).origin.distance_to(a.local_xf(a.rig.bone("RightHand")).origin)
	assert_true(reach_d <= a.rig.dims["upper_len"] + a.rig.dims["fore_len"] + 0.003, "arm niet langer dan onder- plus bovenarm")
	_cleanup(a)

func test_actor_kijken_blijft_binnen_limieten() -> void:
	var a = _make_actor(2, true)
	a.look_at_point(Vector3(0, 1.4, 6.0), 5.0)      # recht achter het personage (het kijkt naar -Z)
	for i in 120:
		a._update(0.03)
	var head: Basis = a.rig.bone("Head").basis
	var neck: Basis = a.rig.bone("Neck").basis
	var yaw: float = absf(neck.get_euler().y) + absf(head.get_euler().y)
	assert_true(yaw < 1.1, "nek + hoofd draaien niet voorbij de limiet: %.2f rad" % yaw)
	a.look_at_point(Vector3(0, 8.0, -0.5), 5.0)     # recht omhoog
	for i in 120:
		a._update(0.03)
	var pitch: float = absf(a.rig.bone("Head").basis.get_euler().x + a.rig.bone("Neck").basis.get_euler().x)
	assert_true(pitch < 0.7, "pitch binnen limiet: %.2f" % pitch)
	_cleanup(a)

func test_actor_stemmingen_en_knipperen() -> void:
	var a = _make_actor(0, true)
	var lid_open := []
	for i in 400:
		a._update(0.02)
		lid_open.append(a.rig.lids[0].rotation.x)
	var mn: float = lid_open.min()
	var mx: float = lid_open.max()
	assert_true(mx - mn > 0.4, "knipperen: lid beweegt (%.2f)" % (mx - mn))
	var smile_before: float = a._p["smile"]
	a.set_mood(Social.DISAPPOINTED)
	for i in 200:
		a._update(0.03)
	assert_true(a._p["smile"] < smile_before - 0.4, "teleurgesteld: mondhoeken omlaag")
	assert_true(a._p["hp"] < -0.1, "teleurgesteld: hoofd omlaag")
	a.set_temp_mood(Social.IRRITATED, 0.5)
	for i in 60:
		a._update(0.03)
	assert_eq(a.mood, 0, "tijdelijke stemming valt terug op basis")
	a.set_mood(99)
	assert_eq(a.mood, 0, "ongeldige stemming genegeerd")
	_cleanup(a)

func test_actor_gebaren_en_emotes_zonder_fouten() -> void:
	var a = _make_actor(4, true)
	var events: Array = []
	a.gesture_event.connect(func(k): events.append(k))
	var c := Vector3(0.0, 0.9, -0.7)
	a.gesture_bet(c, c + Vector3(0, 0, -0.2))
	for e in Social.EMOTE_COUNT:
		a.play_emote(e)
	a.play_emote(99)
	for i in 30:
		a._update(0.05)
	a.gesture_allin(c, c + Vector3(0, 0, -0.2))
	a.gesture_fold(c)
	a.gesture_check()
	a.gesture_peek(c)
	a.gesture_collect(c)
	for i in 30:
		a._update(0.05)
	assert_true(a.hand_r.is_finite() and a.hand_l.is_finite())
	# chip-truc: chip hangt aan de rechterhand en verdwijnt weer
	a.play_emote(Social.CHIP_TRICK)
	a._start_chip()
	for i in 20:
		a._update(0.05)
	assert_true(a._chip != null and a._chip.get_parent() == a.rig.bone("RightHand"), "chip aan de hand")
	a._remove_chip()
	assert_true(a._chip == null)
	_cleanup(a)

func test_social_validatie() -> void:
	assert_true(Social.mood_ok(0) and Social.mood_ok(4))
	assert_true(not Social.mood_ok(5) and not Social.mood_ok(-1) and not Social.mood_ok("1") and not Social.mood_ok(1.0))
	assert_true(Social.emote_ok(4) and not Social.emote_ok(5))
	assert_eq(Social.emote_index("applaud"), 2)
	assert_eq(Social.emote_index("nope"), -1)
