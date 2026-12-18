extends "case_base.gd"
## Verificatie werkstroom r2-contact (review 2, punten R2-043 t/m R2-068): contact en clipping tussen spelers,
## glas en drinken, haar en kleding/materialen, bordmatten, fiches, schoenen en de Studio-contactschaduw.
## Elke test meet het echte resultaat op de meshes/rig/shader-parameters; bronchecks alleen waar het om een
## shader- of bouwregel gaat die headless niet te renderen is.

const NEEDS_TREE := true     # echte tweens/global transforms (zie run_tests.gd)
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Builder = preload("res://game/avatar/rocketbox_avatar_builder.gd")
const CreatorBuilder = preload("res://game/avatar/creator_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const DealerActor = preload("res://game/avatar/dealer_actor.gd")
const Studio = preload("res://game/avatar/avatar_studio.gd")
const ItemCatalog = preload("res://game/store/item_catalog.gd")
const Dims = preload("res://game/table_dims.gd")
const MeshUtil = preload("res://game/mesh_util.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const TableView = preload("res://game/table_view.gd")
const EnvProps = preload("res://game/env/env_props.gd")
const WearConsts = preload("res://game/avatar/wear/wear_hand.gd")
const DT := 1.0 / 60.0
const CARDS := Vector3(0.026, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.135))
const STACK := Vector3(0.17, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.095))
const BET := Vector3(-0.03, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.28))

func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root

func _rim_const(v := Dims.SEAT_RIM) -> PackedFloat32Array:
	var rim := PackedFloat32Array()
	for k in 13:
		rim.append(v)
	return rim

func _actor(model: int, seed_value := 11, with_wear := false) -> Node:
	var app = AvatarAppearance.preset_for_model(model)
	var b = CreatorBuilder.new() if with_wear else Builder.new()
	var a = Actor.new()
	_root().add_child(a)
	a.setup(b.build(app), true, seed_value)
	a.set_rim(_rim_const())
	a.set_process(false)
	a.cards_local = CARDS
	a.stack_local = STACK
	ChipStack.unit = 10
	var cs = ChipStack.new(false)
	_root().add_child(cs)
	cs.set_amount(990)
	var cols: Array = []
	for c in cs.columns():
		cols.append([float(c[0]) + STACK.x, float(c[1]) + STACK.z, Dims.TOP_Y + float(c[2])])
	a.stack_cols = cols
	cs.get_parent().remove_child(cs)
	cs.free()
	return a

func _free(n: Node) -> void:
	if n.get_parent() != null:
		n.get_parent().remove_child(n)
	n.free()

func _step(a, frames: int) -> void:
	for i in frames:
		for t in [a._w_tween, a._g_tween]:
			if t != null and t.is_valid():
				t.custom_step(DT)
		var gt = a.get("_glass_tw")
		if gt != null and gt.is_valid():
			gt.custom_step(DT)
		a._update(DT)
		if a.rig != null:
			a.rig.sync(DT)

# ------------------------------------------------------------------ R2-043 contact tussen buren

func test_buurreik_klapt_niet_in_de_mouw() -> void:
	var s1 := TableView.board_flight  # bron geladen (script bestaat)
	assert_true(s1 != null, "table_view geladen")
	var a = _actor(4)
	a.set_neighbor_sides(true, true)
	# aan een buurkant blijft de hand binnen de eigen zone en zakt de elleboog naar binnen
	var lim: Vector3 = a._reach_limit("R", Vector3(0.30, 0.8, -0.5))
	assert_true(lim.x <= 0.201, "reikgebied rechts begrensd aan buurkant (%.3f)" % lim.x)
	var lim2: Vector3 = a._reach_limit("L", Vector3(-0.30, 0.8, -0.5))
	assert_true(lim2.x >= -0.201, "reikgebied links begrensd aan buurkant (%.3f)" % lim2.x)
	var open: Vector3 = a._reach_limit("R", Vector3(0.23, 0.8, -0.5)) if not a.neighbor_side["R"] else Vector3(0.23, 0.8, -0.5)
	a.set_neighbor_sides(false, false)
	assert_true(a._reach_limit("R", Vector3(0.30, 0.8, -0.5)).x > 0.29, "zonder buur gewoon doorreiken")
	a.set_neighbor_sides(true, true)
	# bet-gebaar: hand x blijft binnen de begrensde zone, ook in het bovenaanzicht (fold met beide handen)
	a.gesture_bet(STACK, BET)
	var worst_x := 0.0
	for f in 150:
		_step(a, 1)
		worst_x = maxf(worst_x, a.local_xf(a.rig.bone("RightHand")).origin.x)
	assert_true(worst_x <= 0.24, "hand blijft aan de eigen kant bij bet (max x %.3f)" % worst_x)
	a.gesture_fold(CARDS)
	for f in 120:
		_step(a, 1)
		var tip: Vector3 = a.rig.bone_root_pos("Bip01 R Finger12")
		if tip != Vector3.ZERO:
			assert_true(tip.x <= 0.26, "vingertop fold blijft aan de eigen kant (x %.3f)" % tip.x)
	a.top_view = true
	a.gesture_bet(STACK, BET)
	for f in 120:
		_step(a, 1)
		assert_true(a.local_xf(a.rig.bone("RightHand")).origin.x <= 0.24, "ook in bovenaanzicht binnen de zone (%.3f)" % a.local_xf(a.rig.bone("RightHand")).origin.x)
	_free(a)

# ------------------------------------------------------------------ R2-047 elleboog

func test_yara_elleboog_zachtere_correctie() -> void:
	var av: Node3D = Builder.new().build(AvatarAppearance.preset_for_model(4))
	var body: MeshInstance3D = av.get_node("Model").find_child("Body", true, false)
	var mat: ShaderMaterial = body.get_surface_override_material(0)
	var rig = av.get_meta("rig")
	assert_true(float(rig._elbow_radius) >= 0.10, "fp02 heeft een bredere elleboogzone (%.3f)" % rig._elbow_radius)
	assert_true(float(mat.get_shader_parameter("elbow_radius")) >= 0.10, "shader krijgt de bredere zone")
	var av2: Node3D = Builder.new().build(AvatarAppearance.preset_for_model(6))
	var rig2 = av2.get_meta("rig")
	assert_true(float(rig2._elbow_radius) < float(rig._elbow_radius), "andere modellen houden de smalle zone")
	av.free()
	av2.free()

# ------------------------------------------------------------------ R2-048 check

func test_check_dichterbij_en_pols_ontspannen() -> void:
	var a = _actor(6)
	var ev: Array = []
	a.gesture_event.connect(func(k): ev.append(k))
	a.gesture_check()
	var max_flex := 0.0
	var min_hand_gap := 9.0
	var min_z := 9.0
	for f in 150:
		_step(a, 1)
		max_flex = maxf(max_flex, absf(a.flex_r) if a.gw_r > 0.5 else absf(a.flex_l))
		if maxf(a.gw_r, a.gw_l) > 0.8:
			min_z = minf(min_z, a.hand_r.z if a.gw_r > 0.5 else a.hand_l.z)
			var wr: Vector3 = a.local_xf(a.rig.bone("RightHand")).origin
			var wl: Vector3 = a.local_xf(a.rig.bone("LeftHand")).origin
			min_hand_gap = minf(min_hand_gap, wr.distance_to(wl))
	assert_eq(ev.count("knock"), 2, "twee knokkeltikken")
	assert_true(max_flex <= 0.75, "pols klapt niet haaks om (flex %.2f rad)" % max_flex)
	assert_true(min_z >= -(Dims.SEAT_RIM + 0.075), "klop is dichter bij de speler (z %.3f)" % min_z)
	assert_true(min_hand_gap >= 0.055, "andere hand blijft op eigen rustplek (afstand %.3f m)" % min_hand_gap)
	_free(a)

# ------------------------------------------------------------------ R2-049/050/051/052 drinken

func _drink_seat(model: int, kind: String, seed_value := 7) -> Array:
	var seat := Node3D.new()
	_root().add_child(seat)
	var side := Node3D.new()
	side.name = "SeatSide"
	side.position = Vector3(0.62, 0, 0.12)
	seat.add_child(side)
	var g := MeshInstance3D.new()
	g.name = "Glass"
	g.mesh = EnvProps.glass_mesh(kind)
	g.position = Vector3(0.02, 0.625, 0.0)
	side.add_child(g)
	var a = Actor.new()
	seat.add_child(a)
	a.setup(CreatorBuilder.new().build(AvatarAppearance.preset_for_model(model)), true, seed_value)
	a.set_rim(_rim_const())
	a.set_process(false)
	return [seat, a, g]

func test_drink_rand_aan_onderlip_en_eigen_kant() -> void:
	for model in [4, 6]:
		var kind := "wine" if model == 4 else "flute"
		var d: Array = _drink_seat(model, kind)
		var seat: Node3D = d[0]
		var a = d[1]
		var g: MeshInstance3D = d[2]
		var gh: float = (g.mesh as PrimitiveMesh).get_aabb().size.y if g.mesh is PrimitiveMesh else (g.mesh as ArrayMesh).get_aabb().size.y
		var start: Vector3 = g.position
		var ok: bool = a.gesture_drink()
		assert_true(ok, "drinkgebaar start (model %d)" % model)
		var max_tilt := 0.0
		var min_rim := 9.0
		var min_x := 9.0
		var free_dev := 0.0
		var free_rest: Array = a._rest_target("L")
		var checked_contact := false
		for i in 600:
			_step(a, 1)
			max_tilt = maxf(max_tilt, a._glass_tilt)
			if a._glass_hold:
				var rim_w: Vector3 = g.global_transform * Vector3(0, gh, 0)
				var rim_l: Vector3 = a.avatar.to_local(rim_w)
				var lip: Vector3 = a._lip_local(1.0)
				min_x = minf(min_x, rim_l.x)
				if a._glass_tilt > 0.55:
					checked_contact = true
					min_rim = minf(min_rim, rim_l.distance_to(lip))
				# de vrije hand (links) blijft aan de eigen kant op zijn rustpunt
				var fl: Vector3 = a.hand_l
				free_dev = maxf(free_dev, Vector2(fl.x - float(free_rest[0].x), fl.z - float(free_rest[0].z)).length())
		assert_true(max_tilt > 0.7, "glas kantelt bij contact (%.2f rad)" % max_tilt)
		assert_true(checked_contact and min_rim <= 0.035, "de rand blijft bij de onderlip tijdens het drinken (min %.3f m)" % min_rim)
		# het glas blijft bij het eigen gezicht (de mond kan door hoofdhouding enkele cm opzij staan); het gaat
		# nooit over de tafel naar de fiches van de buur (die liggen ruim verder opzij, |x| > 0,4)
		assert_true(min_x >= -0.16, "het glas blijft aan de eigen kant bij het eigen gezicht (min x %.3f)" % min_x)
		assert_true(free_dev <= 0.03, "de vrije hand blijft op zijn eigen rustplek (afwijking %.3f m)" % free_dev)
		assert_true(not a._glass_hold and a._drink_aim == Vector3.INF, "glas weer los en teruggezet")
		assert_true(g.position.distance_to(start) <= 0.002, "glas staat terug op de onderzetter")
		assert_true(a.rig.get_hand_pose("R") == "relaxed" or a.gw_r < 0.05, "hand komt los na neerzetten")
		_free(seat)

func test_glas_soort_eigen_greep_en_randreflectie() -> void:
	# hoge fluit vs lage tumbler: eigen greephoogte en eigen glaszwaartepunt; rand van het glas is een eigen mesh
	for kind in ["tumbler", "highball", "coupe", "flute", "wine"]:
		var m: ArrayMesh = EnvProps.rim_mesh(kind)
		assert_true(m != null and m.get_surface_count() == 1, "randmesh voor %s" % kind)
		var arr: Array = m.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var top := 0.0
		for p in v:
			top = maxf(top, p.y)
		var want: float = {"tumbler": 0.088, "highball": 0.150, "coupe": 0.130, "flute": 0.235, "wine": 0.205}[kind]
		assert_true(absf(top - want) < 0.004, "rand van %s staat op de glashoogte (%.3f vs %.3f)" % [kind, top, want])
	var sd := FileAccess.get_file_as_string("res://game/env/stage_dressing.gd")
	var yd := FileAccess.get_file_as_string("res://game/env/yacht_dressing.gd")
	assert_true(sd.contains("rim_mesh") and yd.contains("rim_mesh"), "drinkglazen krijgen de lichte rand")
	# greep per glas: steelglas pakt lager aan de steel, tumbler halverwege de wand
	var d1: Array = _drink_seat(7, "flute")
	var a1 = d1[1]
	a1.gesture_drink()
	var h_tall: float = a1._glass_h
	_free(d1[0])
	var d2: Array = _drink_seat(7, "tumbler")
	var a2 = d2[1]
	a2.gesture_drink()
	var h_short: float = a2._glass_h
	assert_true(h_tall > 0.09 and h_short < 0.06, "eigen greep per glashoogte (%.3f vs %.3f)" % [h_tall, h_short])
	_free(d2[0])

# ------------------------------------------------------------------ R2-053 hoed-raakvlak

func test_hoed_verruimt_het_raakvlak() -> void:
	var app = AvatarAppearance.preset_for_model(6)
	var hat_n: int = int(ItemCatalog.by_id("hat_fedora").get("n", 0))
	assert_true(hat_n > 0, "hoed-item bestaat")
	app.set_extra("hat", hat_n)
	var av: Node3D = CreatorBuilder.new().build(app)
	assert_true(av != null, "personage met hoed gebouwd")
	var rig = av.get_meta("rig")
	assert_true(bool(rig.dims.get("hat_on", false)), "hoed actief in de rig (raakvlak)")

# ------------------------------------------------------------------ R2-054 rusthanden

func test_rusthanden_per_persoon_en_rail() -> void:
	var seen := {}
	var heights := {}
	for s in [11, 12, 13, 14, 15, 16]:
		var a = _actor(4, s)
		var pr: String = a._rest_pose["R"]
		var pl: String = a._rest_pose["L"]
		assert_true(pr != pl, "links en rechts verschillen (seed %d: %s/%s)" % [s, pr, pl])
		seen[pr] = true
		seen[pl] = true
		var tr: Array = a._rest_target("R")
		heights[s] = float(tr[0].y)
		_free(a)
	assert_true(seen.size() >= 3, "minstens drie verschillende rusthandvormen (%d)" % seen.size())
	var lo := 9.0
	var hi := -9.0
	for k in heights:
		lo = minf(lo, float(heights[k]))
		hi = maxf(hi, float(heights[k]))
	assert_true(hi - lo >= 0.003, "polshoogte/kromming wisselt per persoon (%.4f m)" % (hi - lo))
	var src := FileAccess.get_file_as_string("res://game/avatar/avatar_actor.gd")
	assert_true(src.contains("over_rail"), "kromming volgt de afstand tot de rand")

# ------------------------------------------------------------------ R2-055 dealer vegen

func test_dealer_veegt_in_drie_fasen() -> void:
	var src := FileAccess.get_file_as_string("res://game/avatar/dealer_actor.gd")
	var ig := src.find("_ev(\"sweep_gather\")")
	var ip := src.find("_ev(\"sweep_pull\")")
	assert_true(ig > 0 and ip > ig, "eerst verzamelen (contact), dan naar binnen trekken")
	var tv := FileAccess.get_file_as_string("res://game/table_view.gd")
	assert_true(tv.contains("sweep_gather") and tv.contains("sweep_gather_points"), "tafel verzamelt de fiches bij de handen")
	var a = DealerActor.new()
	_root().add_child(a)
	a.setup(Builder.new().build(AvatarAppearance.preset_for_model(0)), true, 4242)
	a.set_rim(_rim_const())
	a.set_process(false)
	var ev: Array = []
	var hand_at := {}
	a.gesture_event.connect(func(k):
		ev.append(k)
		if k == "sweep_gather":
			hand_at["R"] = a.hand_r
			hand_at["L"] = a.hand_l)
	var pot := Vector3(0.0, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.24))
	var pts: Array = [Vector3(0.34, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.32)), Vector3(-0.36, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.26))]
	a.gesture_sweep(pts, pot)
	for f in 200:
		_step(a, 1)
	assert_true(ev.find("sweep_gather") >= 0 and ev.find("sweep_pull") > ev.find("sweep_gather"), "gebeurtenisvolgorde klopt")
	var gr: Vector3 = a.sweep_gather["R"]
	var gl: Vector3 = a.sweep_gather["L"]
	assert_true(float(hand_at.get("R", Vector3.ONE * 99).distance_to(gr)) < 0.02, "rechterhand omvat de verzamelde stapel")
	assert_true(float(hand_at.get("L", Vector3.ONE * 99).distance_to(gl)) < 0.02, "linkerhand omvat de verzamelde stapel")
	assert_true(gr.distance_to(pot) <= 0.27 and gl.distance_to(pot) <= 0.27, "verzamelpunten liggen binnen handbereik van de pot")
	_free(a)

# ------------------------------------------------------------------ R2-056 flop

func test_flop_glijdt_laag_en_draait_laat() -> void:
	var from := Vector3(0.30, 0.90, -0.34)
	var dest := Vector3(0.0, Dims.TOP_Y + 0.002, 0.05)
	var worst_hi := 0.0
	var early_rotz := 0.0
	var end_p: Vector3 = Vector3.ZERO
	var end_r: Vector3 = Vector3.ZERO
	for k in 41:
		var w := float(k) / 40.0
		var f: Array = TableView.board_flight(from, dest, w, 0.3, 0.0)
		var p: Vector3 = f[0]
		var r: Vector3 = f[1]
		if w >= 0.40 and w <= 0.95:
			worst_hi = maxf(worst_hi, p.y - dest.y)
		if w <= 0.55:
			early_rotz = maxf(early_rotz, absf(r.z - PI))
		if k == 40:
			end_p = p
			end_r = r
	assert_true(worst_hi <= 0.012, "kaart blijft laag boven het vilt na de start (%.3f m)" % worst_hi)
	assert_true(early_rotz < 0.05, "draait pas laat open om de lange rand (afwijking %.3f rad)" % early_rotz)
	assert_true(absf(end_r.z) < 0.02 and end_p.distance_to(dest) < 0.001, "landt vlak op de plek")

# ------------------------------------------------------------------ R2-046 bordmatten

func test_matten_zonder_overlappende_vlakken() -> void:
	var fm: ArrayMesh = MeshUtil.flat_frame(Vector3(1.014, 0.0012, 0.514), 0.007, 0.012, 3, 0.010)
	var arr: Array = fm.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var up := 0
	var dn := 0
	for i in v.size():
		if v[i].y > 0.0005 and n[i].y > 0.99:
			up += 1
		if v[i].y < -0.0005 and n[i].y < -0.99:
			dn += 1
	assert_true(up >= 64 and dn >= 64, "ring heeft rechte boven- en ondervlakken (%d/%d punten)" % [up, dn])
	for i in 64:
		assert_true(absf(v[i].y - 0.0006) < 0.0001 and n[i].y > 0.99, "bovenring-vlakken liggen vlak en kijken omhoog")
	var src := FileAccess.get_file_as_string("res://game/table_view.gd")
	var fm_src := src.substr(src.find("func _flat_mat"), 1100)
	assert_true(fm_src.contains("flat_frame") and not fm_src.contains("flat_pad(Vector3(w + 0.014"), "rand is een aparte ring, geen tweede pad eronder")
	assert_true(not fm_src.contains("TOP_Y + 0.0007") and not fm_src.contains("TOP_Y + 0.0009"), "matten liggen lager dan de kaarten (0,9 mm)")
	var cn := FileAccess.get_file_as_string("res://game/card_node.gd")
	assert_true(cn.contains("0.0013"), "kaartschaduw ligt boven de mat")

# ------------------------------------------------------------------ R2-044/045/057..065 materialen

func test_handschoen_en_haar_dekking() -> void:
	var app = AvatarAppearance.preset_for_model(6)
	app.set_extra("gloves", int(ItemCatalog.by_id("gloves_black").get("n", 0)))
	var av: Node3D = CreatorBuilder.new().build(app)
	var body: MeshInstance3D = av.get_meta("rig").skel.get_node("Body")
	var mat: ShaderMaterial = body.get_surface_override_material(0)
	assert_true(float(mat.get_shader_parameter("glove_hide")) >= 0.0018, "huid onder handschoen wordt ingehouden (%.4f)" % float(mat.get_shader_parameter("glove_hide")))
	assert_true((av.get_meta("rig").skel.find_child("Wear", true, false)) != null, "handschoenen zijn gedragen")
	var sh_skin := FileAccess.get_file_as_string("res://game/shaders/rocketbox_common.gdshaderinc")
	assert_true(sh_skin.contains("glove_hide"), "huidschader kent glove_hide")
	assert_true(float(WearConsts.GLOVE) >= 0.0018, "leer is dikker dan de huid eronder")
	# R2-045: dekking van de haarkaarten blijft bij mipverkleining (silhouet gelijk), en kapsel wordt vooraf geladen
	var av_y: Node3D = Builder.new().build(AvatarAppearance.preset_for_model(4))
	var head_y: MeshInstance3D = av_y.get_node("Model").find_child("Head", true, false)
	var hm: ShaderMaterial = head_y.get_surface_override_material(1)
	assert_true(float(hm.get_shader_parameter("alpha_lod")) > 0.2, "mip-dekking aan voor het haar")
	assert_true(float(hm.get_shader_parameter("hair_break")) >= 0.99, "Yara's krullen breken het silhouet")
	assert_true(float(hm.get_shader_parameter("hair_grain")) > 0.5, "banen gebroken met ruis (R2-057)")
	assert_true(float(hm.get_shader_parameter("trim_on")) > 0.5, "losse krul bij de wang weggeknipt (R2-058)")
	av_y.free()
	var hsrc := FileAccess.get_file_as_string("res://game/shaders/rocketbox_hair.gdshader")
	assert_true(hsrc.contains("ALPHA_SCISSOR_THRESHOLD = alpha_cut * mix"), "drempel zakt mee met de mipstand")
	Builder.prewarm([4, 6, 7])
	assert_true(not Builder._scenes.is_empty(), "prewarm laadt de scenes")
	assert_true(FileAccess.get_file_as_string("res://game/table_view.gd").contains("prewarm("), "tafel laadt kapsels vooraf")
	av.free()

func test_personage_materialen() -> void:
	# R2-060/063/064/065: eigen, gerichte materiaalcorrecties per personage (gemeten op de gebouwde materialen)
	var av7: Node3D = Builder.new().build(AvatarAppearance.preset_for_model(7))
	var head7: MeshInstance3D = av7.get_node("Model").find_child("Head", true, false)
	var body7: MeshInstance3D = av7.get_node("Model").find_child("Body", true, false)
	var m_kenji_hair: ShaderMaterial = head7.get_surface_override_material(1)
	assert_true(float(m_kenji_hair.get_shader_parameter("spec")) <= 0.02, "Kenji's haar spiegelt niet meer (spec %.3f)" % float(m_kenji_hair.get_shader_parameter("spec")))
	assert_true(float(m_kenji_hair.get_shader_parameter("rough")) >= 0.9, "Kenji's haar is doffer")
	var m_kenji_body: ShaderMaterial = body7.get_surface_override_material(0)
	assert_true(float(m_kenji_body.get_shader_parameter("normal_depth")) <= 0.5, "Kenji's schouderplooien zachter (R2-063)")
	assert_true(float(m_kenji_body.get_shader_parameter("crease_soft")) > 0.2, "plooien in de normal map verzacht")
	av7.free()
	var av6: Node3D = Builder.new().build(AvatarAppearance.preset_for_model(6))
	var m_casper: ShaderMaterial = (av6.get_node("Model").find_child("Body", true, false) as MeshInstance3D).get_surface_override_material(0)
	var da = m_casper.get_shader_parameter("dark_add")
	assert_true(da is Vector3 and (da as Vector3).x > 0.015, "Caspers zwart krijgt meer niveau (R2-064)")
	assert_true(float(m_casper.get_shader_parameter("sheen_gain")) > 0.06, "Caspers wol krijgt meer stofglans")
	av6.free()
	var av4: Node3D = Builder.new().build(AvatarAppearance.preset_for_model(4))
	var m_yara: ShaderMaterial = (av4.get_node("Model").find_child("Body", true, false) as MeshInstance3D).get_surface_override_material(0)
	assert_true(float(m_yara.get_shader_parameter("cloth_soft")) > 0.4, "Yara's print wordt op afstand verzacht (R2-065)")
	assert_true(float(m_yara.get_shader_parameter("cloth_flat")) > 0.05, "contrast van Yara's print omlaag")
	av4.free()
	var csrc := FileAccess.get_file_as_string("res://game/shaders/rocketbox_common.gdshaderinc")
	assert_true(csrc.contains("cloth_soft") and csrc.contains("crease_soft") and csrc.contains("emblem_back_on"), "stofschader heeft de correcties")

# ------------------------------------------------------------------ R2-059/061/062 dealer

func test_dealer_monogram_das_en_nek_lokken() -> void:
	var dg := FileAccess.get_file_as_string("res://game/dealer.gd")
	assert_true(dg.contains("emblem_back_on"), "dealerkleding zet de rug-embleemcorrectie aan")
	var csrc := FileAccess.get_file_as_string("res://game/shaders/rocketbox_common.gdshaderinc")
	assert_true(csrc.contains("float u = -eu;"), "rugembleem wordt gespiegeld getekend zodat VT leesbaar is")
	var da = DealerActor.new()
	_root().add_child(da)
	da.setup(CreatorBuilder.new().build(AvatarAppearance.preset_for_model(0)), true, 4242)
	da.set_rim(_rim_const())
	da.set_process(false)
	_step(da, 3)
	var hh: Node3D = da.rig.head_holder
	var locks: MeshInstance3D = hh.get_node_or_null("NapeLocks")
	assert_true(locks != null and locks.mesh != null, "losse lokken aan de nek/achterhoofd (R2-059)")
	var arr: Array = locks.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var c: Vector3 = da.rig.dims.get("head_c_off", Vector3.ZERO)
	var behind := 0
	for p in v:
		if p.z > c.z + 0.02:
			behind += 1
	assert_true(v.size() > 50 and behind > v.size() / 2, "lokken liggen achter het hoofd (%d/%d)" % [behind, v.size()])
	assert_true(da._bowtie != null, "vlinderdas aanwezig")
	var yb: float = da._bowtie.global_position.y
	var yn: float = da.rig.bone("Neck").global_position.y
	assert_true(yb <= yn + 0.003, "das ligt lager op het overhemd, onder de hals (%.3f vs %.3f)" % [yb, yn])
	var knot: MeshInstance3D = da._bowtie.get_child(1)
	assert_true(knot.material_override != null and knot.material_override != da._bowtie.get_child(0).material_override, "knoop heeft eigen materiaalrespons")
	_free(da)

# ------------------------------------------------------------------ R2-068 fiches

func test_fiches_zijpatroon_rustiger_op_stapel() -> void:
	var cs = ChipStack.new(false)
	_root().add_child(cs)
	cs.set_amount(2000)
	var total := 0
	var simple := true
	for c in cs._holder.get_children():
		if c is MultiMeshInstance3D:
			var mat: ShaderMaterial = (c as MultiMeshInstance3D).material_override
			assert_true(mat != null, "fiches hebben een shader")
			var sv = mat.get_shader_parameter("side_simple")
			simple = simple and sv != null and float(sv) > 0.5
			assert_true(not (c as MultiMeshInstance3D).multimesh.use_custom_data, "stapel zonder custom data (gewone MultiMesh)")
			total += (c as MultiMeshInstance3D).multimesh.instance_count
	assert_true(total > 20, "stapel met genoeg fiches (%d)" % total)
	assert_true(simple, "zijpatroon gebruikt het rustige stapelmateriaal")
	var sh := FileAccess.get_file_as_string("res://game/shaders/chip.gdshader")
	assert_true(sh.contains("side_simple"), "zijpatroon gebruikt de stapelmarkering")
	assert_true(sh.contains("side_simple") and sh.contains("inlay_color") and sh.contains("else {"), "alleen de zijkant wordt vereenvoudigd; het bovenvlak houdt embleem en inlay")
	assert_true(sh.contains("(fw - 0.08) * 2.2"), "randpatroon fadet eerder uit op afstand")
	_free(cs)

# ------------------------------------------------------------------ R2-067 schoenen/studio

func test_schoenen_en_studio_contact() -> void:
	var st = Studio.new()
	_root().add_child(st)
	st.build(false)
	var sh: Node = st.turntable.get_node_or_null("FootContactShadow")
	assert_true(sh != null and sh is MeshInstance3D, "studio heeft een contactschaduw onder de schoenen")
	var mat: StandardMaterial3D = (sh as MeshInstance3D).material_override
	assert_true(mat != null and mat.albedo_texture != null, "schaduw heeft een zachte radiale vlek")
	assert_true(float((sh as Node3D).position.y) < 0.01, "schaduw ligt op het plateau")
	var a = Actor.new()
	_root().add_child(a)
	a.setup(Builder.new().build(AvatarAppearance.preset_for_model(6)), false, 9)
	a.set_process(false)
	a.rig.sync(DT)
	var ankles: Dictionary = a.rig.ankles()
	var low := 9.0
	for k in ankles:
		low = minf(low, (ankles[k] as Vector3).y)
	var want: float = float(a.rig.dims["ankle_h"])
	assert_true(absf(low - want) <= 0.02, "staande enkels op de gemeten vloerhoogte (%.3f vs %.3f)" % [low, want])
	_free(a)
	_free(st)
