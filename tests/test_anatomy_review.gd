extends "case_base.gd"
## Review VT-061 t/m VT-082 (anatomie, gewrichten, contact, mesh): vaste grenzen aan armstrekking, elleboogvolume,
## hoofd/hals-contact bij friemel-clips, rusthanden die per persoon verschillen, dealer-houding en uitbetaling,
## paardenstaart-beweging en het randlicht van de beurt.

const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")
const Builder = preload("res://game/avatar/rocketbox_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const DealerActor = preload("res://game/avatar/dealer_actor.gd")
const Dims = preload("res://game/table_dims.gd")
const DT := 1.0 / 60.0
const CARDS := Vector3(0.0, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.135))
const STACK := Vector3(0.17, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.095))
const BET := Vector3(-0.03, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.28))
const NEEDS_TREE := true

func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root

func _actor(model: int, seed_value := 7, dealer := false):
	var a = DealerActor.new() if dealer else Actor.new()
	_root().add_child(a)
	var app = AvatarAppearance.preset_for_model(model)
	a.setup(Builder.new().build(app), true, seed_value)
	var rim := PackedFloat32Array()
	for k in 13:
		rim.append(Dims.SEAT_RIM)
	a.set_rim(rim)
	a.set_process(false)
	a.cards_local = CARDS
	a.stack_local = STACK
	return a

func _free(a: Node) -> void:
	a.get_parent().remove_child(a)
	a.free()

func _step(a, frames: int) -> void:
	for i in frames:
		for t in [a._w_tween, a._g_tween]:
			if t != null and t.is_valid():
				t.custom_step(DT)
		a._update(DT)
		a.rig.sync(DT)

func _arm(a, side: String) -> Dictionary:
	var pre := "Left" if side == "L" else "Right"
	var ux: Transform3D = a.local_xf(a.rig.bone(pre + "UpperArm"))
	var lx: Transform3D = a.local_xf(a.rig.bone(pre + "LowerArm"))
	var hx: Transform3D = a.local_xf(a.rig.bone(pre + "Hand"))
	var up := (lx.origin - ux.origin).normalized()
	var fo := (hx.origin - lx.origin).normalized()
	var l: float = a.rig.dims["upper_len"] + a.rig.dims["fore_len"]
	return {"ext": ux.origin.distance_to(hx.origin) / l, "bend": acos(clampf(up.dot(fo), -1.0, 1.0)), "wrist": hx.origin}

func _head(a) -> Dictionary:
	var hx: Transform3D = a.local_xf(a.rig.bone("Head"))
	var nx: Transform3D = a.local_xf(a.rig.bone("Neck"))
	# roll en zijdelingse lean in het rompvlak meten (niet in de wereldprojectie: anders telt een grote yaw mee)
	var par: Basis = a.local_xf(a.rig.bone("Neck").get_parent()).basis.orthonormalized()
	var pi := par.inverse()
	var uh: Vector3 = pi * hx.basis.y
	var un: Vector3 = pi * nx.basis.y
	var v: Vector3 = pi * (hx.origin - nx.origin)
	return {"pitch": asin(clampf((-hx.basis.z.normalized()).y, -1.0, 1.0)), "roll": atan2(uh.x, uh.y),
		"nroll": atan2(un.x, un.y), "lean": atan2(v.x, v.y)}

## VT-061/062: ook de kleinste en grootste personages strekken de arm nooit helemaal, bij bet, all-in en fold; de
## fold-hand blijft in de eigen speelzone (de kaarten glijden zelf verder).
func test_armen_blijven_gebogen_en_fold_blijft_dichtbij() -> void:
	for m in [2, 4, 6, 7, 9, 10]:
		for kind in ["bet", "allin", "fold"]:
			var a = _actor(m, 11)
			_step(a, 20)
			match kind:
				"bet":
					a.gesture_bet(STACK, BET)
				"allin":
					a.gesture_allin(STACK, BET)
				"fold":
					a.gesture_fold(CARDS)
			var max_ext := 0.0
			var min_bend := 9.0
			var max_fwd := 0.0
			for i in 150:
				_step(a, 1)
				for s in ["R", "L"]:
					var st := _arm(a, s)
					max_ext = maxf(max_ext, st["ext"])
					min_bend = minf(min_bend, st["bend"])
				if kind == "fold":
					max_fwd = maxf(max_fwd, -(a._eff["R"].z))
			assert_true(max_ext <= 0.945, "%s %s: arm strekt niet helemaal (%.3f)" % [Catalog.entry(m)["id"], kind, max_ext])
			assert_true(min_bend >= deg_to_rad(18.0), "%s %s: elleboog houdt buiging (%.0f gr)" % [Catalog.entry(m)["id"], kind, rad_to_deg(min_bend)])
			if kind == "fold":
				assert_true(max_fwd <= Dims.SEAT_RIM + 0.26, "%s fold: hand blijft bij de eigen kaarten (%.3f m)" % [Catalog.entry(m)["id"], max_fwd])
			_free(a)

## VT-064/068: bij het kaarten kijken blijft het gezicht leesbaar (hoofd niet in de borst) en houden de twee handen
## afstand: de vingertoppen van links en rechts raken elkaar niet.
func test_peek_hoofd_blijft_leesbaar_en_handen_gescheiden() -> void:
	for m in [4, 2]:
		var a = _actor(m, 5)
		_step(a, 20)
		a.gesture_peek(CARDS)
		var min_pitch := 0.0
		var min_tip := 9.0
		for i in 118:     # de peek-pose zelf (0.45+0.35+0.9+0.3 s); daarna gaat de hand terug naar de mocap-houding
			_step(a, 1)
			min_pitch = minf(min_pitch, float(_head(a)["pitch"]))
			if i > 40:
				for fr in 5:
					var pr: Vector3 = a.rig.bone_root_pos("Bip01 R Finger%d2" % fr)
					for fl in 5:
						var pl: Vector3 = a.rig.bone_root_pos("Bip01 L Finger%d2" % fl)
						if pr != Vector3.ZERO and pl != Vector3.ZERO:
							min_tip = minf(min_tip, pr.distance_to(pl))
		assert_true(rad_to_deg(min_pitch) >= -38.0, "%s peek: hoofd kantelt niet in de borst (%.0f gr)" % [Catalog.entry(m)["id"], rad_to_deg(min_pitch)])
		assert_true(min_tip >= 0.012, "%s peek: vingertoppen van beide handen blijven uit elkaar (%.3f m)" % [Catalog.entry(m)["id"], min_tip])
		_free(a)

## VT-069: rusthanden verschillen per persoon (platte, losse, gekrulde hand; losse pink) en de vingertoppen liggen
## niet allemaal op dezelfde hoogte.
func test_rusthanden_verschillen_per_persoon() -> void:
	var poses := {}
	var lo := 9.0
	var hi := -9.0
	for seed_value in range(1, 9):
		var a = _actor(2, seed_value)
		a._rest_next = 1.0e9
		a._switch_rest("rail")
		a._rest_w = 1.0
		a._rest_t = 1.0
		_step(a, 90)
		poses[a.rig.get_hand_pose("R")] = true
		for s in ["R", "L"]:
			for f in 4:
				var p: Vector3 = a.rig.bone_root_pos("Bip01 %s Finger%d2" % [s, f])
				lo = minf(lo, p.y)
				hi = maxf(hi, p.y)
		_free(a)
	assert_true(poses.size() >= 2, "meerdere rusthandvormen (%s)" % str(poses.keys()))
	assert_true(hi - lo >= 0.008, "vingertoppen verschillen in hoogte (%.3f m)" % (hi - lo))

## VT-066/067: bij een friemel-clip met de hand bij het hoofd blijven de vingertoppen buiten het kapsel (ellipsoide
## uit de mesh) en vóór de kraag/das, voor kaal, kort haar en krullen.
func test_hand_blijft_buiten_kapsel_en_kraag() -> void:
	for m in [6, 10, 4, 2]:
		var a = _actor(m, 3)
		_step(a, 30)
		for f in ["touchface", "scratch", "thoughtful"]:
			a.mocap.stop_fidget()
			a.mocap._fid = ""
			_step(a, 60)        # vorige clip netjes uitlaten faden, zoals in het spel
			a.mocap.play_fidget(f)
			var min_q := 9.0
			var max_neck_z := -9.0
			for i in 150:
				_step(a, 1)
				var hh: Transform3D = a.local_xf(a.rig.head_holder)
				var hc: Vector3 = hh.origin + hh.basis * (a.rig.dims.get("head_c_off", Vector3.ZERO) as Vector3)
				var hr: Vector3 = a.rig.dims.get("head_r", Vector3(0.1, 0.14, 0.12))
				var neck: Vector3 = a.local_xf(a.rig.bone("Neck")).origin
				for s in ["R", "L"]:
					for ff in 5:
						var p: Vector3 = a.rig.bone_root_pos("Bip01 %s Finger%d2" % [s, ff])
						if p == Vector3.ZERO:
							continue
						min_q = minf(min_q, ((p - hc) / hr).length())
						var v := p - neck
						if v.y > -0.17 and v.y < 0.045 and absf(v.x) < 0.12:
							max_neck_z = maxf(max_neck_z, v.z)
			assert_true(min_q >= 0.96, "%s %s: vingertoppen buiten hoofd+haar (q %.2f)" % [Catalog.entry(m)["id"], f, min_q])
			var lim := -0.065 if f == "touchface" else -0.06
			assert_true(max_neck_z <= lim, "%s %s: vingers voor de kraag/das (%.3f)" % [Catalog.entry(m)["id"], f, max_neck_z])
		_free(a)

## VT-063/075/079/076/082: correcties op de mesh staan aan (elleboogvolume, haarbeweging, normal depth, stofglans).
func test_mesh_correcties_en_instellingen() -> void:
	var a = _actor(0, 7)     # bf04: paardenstaart
	_step(a, 20)
	a.set_rest_gaze(a.avatar.to_global(Vector3(0.0, 1.2, -0.4)))
	_step(a, 10)
	a.look_at_point(a.avatar.to_global(Vector3(0.5, 1.2, -0.3)), 3.0, 3)
	a.gesture_bet(STACK, BET)
	var elbow_max := 0.0
	var sway_max := 0.0
	for i in 80:
		_step(a, 1)
		var v = a.rig.body.get_instance_shader_parameter("elbow_l_dir")
		if v is Vector3:
			elbow_max = maxf(elbow_max, (v as Vector3).length())
		sway_max = maxf(sway_max, a.rig._sway.length())
	assert_true(a.rig._hair_tail, "bf04 heeft een paardenstaart die kan na-ijlen")
	assert_true(elbow_max > 0.001, "elleboog-correctie actief bij buigen (%.4f m)" % elbow_max)
	assert_true(sway_max > 0.0002, "paardenstaart ijlt na bij een snelle kopbeweging (%.4f m)" % sway_max)
	_free(a)
	var b = _actor(7, 7)     # bm02: zachtere normal map op de schouder
	var mat: ShaderMaterial = b.rig.body.get_surface_override_material(0)
	var nd_bm02 = mat.get_shader_parameter("normal_depth")
	# review R2-063: de schouderplooien van Kenji (bm02) zijn nog zachter (was 0.55 uit VT-076)
	assert_true(nd_bm02 != null and absf(float(nd_bm02) - 0.45) < 0.01, "bm02: normal depth 0.45 (R2-063)")
	_free(b)
	var c = _actor(6, 7)     # bm01: gewone normal depth
	var mat2: ShaderMaterial = c.rig.body.get_surface_override_material(0)
	var nd_bm01 = mat2.get_shader_parameter("normal_depth")
	# review R2-064: Caspers zwarte pak (bm01) krijgt meer reliëf in de revers (was 1.0)
	assert_true(nd_bm01 == null or absf(float(nd_bm01) - 1.12) < 0.01, "bm01: normal depth 1.12 (R2-064)")
	_free(c)
	var sh := FileAccess.get_file_as_string("res://game/shaders/rocketbox_common.gdshaderinc")
	assert_true(sh.contains("sheen") and sh.contains("dark"), "zwarte stof krijgt een eigen glans en niveau (VT-082)")
	assert_true(sh.contains("elbow_l_dir"), "elleboog-correctie in de huid-shader (VT-063)")

## VT-065/071: de dealer kijkt niet met een scheefgekantelde hals en opent de handen bij het wegduwen van de pot.
func test_dealer_houding_en_open_handen_bij_uitbetalen() -> void:
	var a = _actor(Catalog.index_of("bf01"), 7, true)
	a._rest_next = 1.0e9
	_step(a, 60)
	for g in [Vector3(-0.5, 0.8, -0.45), Vector3(0.5, 0.8, -0.45), Vector3(0.0, 1.5, 0.2)]:
		a.look_at_point(a.avatar.to_global(g), 3.0, 3)
		_step(a, 100)
		var hs := _head(a)
		assert_true(rad_to_deg(float(hs["pitch"])) <= 24.0, "dealer kin niet te ver omhoog (%.0f gr)" % rad_to_deg(float(hs["pitch"])))
		assert_true(absf(rad_to_deg(float(hs["nroll"]))) <= 8.0, "dealer nek niet zijwaarts (%.1f gr)" % rad_to_deg(float(hs["nroll"])))
		assert_true(absf(rad_to_deg(float(hs["lean"]))) <= 8.0, "dealer nek helt niet opzij (%.1f gr)" % rad_to_deg(float(hs["lean"])))
	a.look_free()
	a.gesture_push(Vector3(0.0, 0.8, -0.5), Vector3(0.3, 0.8, -0.5), 0.5)
	_step(a, 25)
	assert_true(a.rig.get_hand_pose("R") == "open" and a.rig.get_hand_pose("L") == "open", "handen open tijdens het wegduwen")
	_step(a, 35)
	assert_true(a.rig.get_hand_pose("R") == "open", "handen blijven open, geen lege kom")
	assert_true(a.hand_r.y <= a.felt_y - 0.015, "handpalm zakt naar het vilt (%.3f vs vilt %.3f)" % [a.hand_r.y, a.felt_y])
	_step(a, 40)
	assert_true(a.rig.get_hand_pose("R") != "cup", "geen kom meer na het uitbetalen")
	_free(a)

## VT-080: het beurtlicht is een laag randlicht (niet meer de felle spot op het gezicht).
func test_beurtlicht_is_laag_randlicht() -> void:
	var Yacht = load("res://game/yacht.gd")
	var StageBase = load("res://game/stage_base.gd")
	assert_true(Yacht.SEAT_LIGHT_DAY <= 1.2 and Yacht.SEAT_LIGHT_DUSK <= 1.0, "jacht: beurtlicht laag (%.2f)" % Yacht.SEAT_LIGHT_DAY)
	var sb = StageBase.new()
	var se: float = sb.seat_energy
	sb.free()
	assert_true(se <= 1.2, "salon/penthouse: beurtlicht laag")
