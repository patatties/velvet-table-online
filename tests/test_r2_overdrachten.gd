extends "case_base.gd"
## Overdrachten van r2-gedragcam / r2-contact naar de resterende bestanden (review 2):
## R2-075 check met vingertoppen en snel eerste contact, R2-073 fold met steunarm op de rail, R2-081 lossere pols
## bij Confident, R2-092 overzichtsrichtpunt, R2-093 ruwere salonvloer, R2-067 voetcontact in de winkelpasstand.
## De tafel-integratie (R2-070/078/079/082) staat in tests/drivers/r2_overdrachten_flow.gd.

const NEEDS_TREE := true
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Builder = preload("res://game/avatar/rocketbox_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const Dims = preload("res://game/table_dims.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const TableView = preload("res://game/table_view.gd")
const Stages = preload("res://game/stages.gd")
const Stage = preload("res://scenes/store_stage.gd")
const Card = preload("res://core/card.gd")
const Showdown = preload("res://core/showdown.gd")
const DT := 1.0 / 60.0
const CARDS := Vector3(0.026, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.135))
const STACK := Vector3(0.17, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.095))
const BET := Vector3(-0.03, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.28))

func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root

func _actor(model: int, seed_value := 11):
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

func _free(a: Node) -> void:
	a.get_parent().remove_child(a)
	a.free()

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

func _tip(a, side: String, finger: int) -> Vector3:
	return a.rig.bone_root_pos("Bip01 %s Finger%d2" % [side, finger])

# ------------------------------------------------------------------ R2-075 check met vingertoppen

func test_check_vingertoppen_en_snel_contact() -> void:
	for m in [4, 6]:
		for mood in [Social.RELAXED, Social.DISAPPOINTED]:
			var a = _actor(m)
			a.set_mood(mood)
			_step(a, 60)
			var ev: Array = []
			a.gesture_event.connect(func(k): ev.append(k))
			var first_frame := -1
			var tip_low := 9.0
			var pose_ok := false
			var max_flex := 0.0
			var side: String = a._arm_side(a._hand_pref)
			a.gesture_check()
			for f in 200:
				_step(a, 1)
				if first_frame < 0 and ev.size() >= 1:
					first_frame = f + 1
					pose_ok = a.rig.get_hand_pose(side) == "point"
					for fi in 2:
						var tp := _tip(a, side, fi)
						if tp != Vector3.ZERO:
							tip_low = minf(tip_low, tp.y)
				if maxf(a.gw_r, a.gw_l) > 0.5:
					var fx: float = a.flex_r if side == "R" else a.flex_l
					max_flex = maxf(max_flex, absf(fx))
			var t_first: float = float(first_frame) * DT
			var tag := "model %d stemming %d" % [m, mood]
			assert_true(first_frame > 0 and t_first <= 0.12 + 0.0001, "%s: eerste contact binnen 0,12 s (%.3f s)" % [tag, t_first])
			assert_eq(ev.count("knock"), 2, "%s: twee korte vingertikken" % tag)
			assert_true(pose_ok, "%s: handhouding is wijzend (vingertoppen, niet de vuist)" % tag)
			assert_true(a.rig.get_hand_pose(side) == "relaxed" or maxf(a.gw_r, a.gw_l) < 0.05, "%s: daarna terug naar rust" % tag)
			# op het contact ligt de wijsvinger op het vilt: niet door de vloer en niet hoog erboven
			assert_true(tip_low <= Dims.TOP_Y + 0.050, "%s: vingertop raakt het vilt (y %.3f vs %.3f)" % [tag, tip_low, Dims.TOP_Y])
			assert_true(tip_low >= Dims.TOP_Y - 0.014, "%s: vingertop gaat niet door het vilt (y %.3f vs %.3f)" % [tag, tip_low, Dims.TOP_Y])
			assert_true(max_flex <= 0.75, "%s: pols klapt niet haaks om (flex %.2f rad)" % [tag, max_flex])
			_free(a)

# ------------------------------------------------------------------ R2-073 fold met steunarm op de rail

func test_fold_steunarm_blijft_op_de_rail() -> void:
	for m in [4, 6]:
		var a = _actor(m)
		_step(a, 45)
		var side: String = a._arm_side("R")
		var other := "L" if side == "R" else "R"
		var rest_t: Vector3 = a.rest_target(other)
		var pre := "Left" if other == "L" else "Right"
		var pre_p := "Left" if side == "L" else "Right"
		var ev: Array = []
		a.gesture_event.connect(func(k): ev.append(k))
		a.gesture_fold(CARDS)
		var worst_other := 0.0
		var min_other_z := 9.0
		var max_other_tip_x := 0.0
		var play_ok := true
		var both_took := false
		var other_ext := 0.0
		for f in 170:
			_step(a, 1)
			if a.gw_r > 0.9 and a.gw_l > 0.9:
				both_took = true
			if maxf(a.gw_r, a.gw_l) > 0.5:
				var pp: Vector3 = a.local_xf(a.rig.bone(pre_p + "Hand")).origin
				if pp.z < CARDS.z - 0.12 or pp.z > 0.02 or absf(pp.x) > 0.28:
					play_ok = false
				# de steunarm is eerst ~0,35-0,45 s onderweg naar de rail; meet hem daarna (liggend op de rail)
				if f >= 40:
					var op: Vector3 = a.local_xf(a.rig.bone(pre + "Hand")).origin
					worst_other = maxf(worst_other, op.distance_to(rest_t))
					min_other_z = minf(min_other_z, op.z)
					var tip: Vector3 = _tip(a, other, 1)
					if tip != Vector3.ZERO:
						max_other_tip_x = maxf(max_other_tip_x, absf(tip.x))
					var arm_len: float = float(a.rig.dims["upper_len"]) + float(a.rig.dims["fore_len"])
					var sh: Vector3 = a.local_xf(a.rig.bone(pre + "UpperArm")).origin
					other_ext = maxf(other_ext, sh.distance_to(op) / arm_len)
		assert_true(both_took, "model %d: fold neemt beide armen over (arms = RL)" % m)
		assert_true(ev.has("fold_push"), "model %d: kaarten worden weggeschoven" % m)
		assert_true(worst_other <= 0.085, "model %d: niet-spelende hand blijft op de rail (afwijking %.3f m)" % [m, worst_other])
		assert_true(min_other_z >= rest_t.z - 0.06, "model %d: steunhand schuift niet het vilt op naar de kaarten (z %.3f vs %.3f)" % [m, min_other_z, rest_t.z])
		assert_true(max_other_tip_x <= 0.26, "model %d: steunarm blijft aan de eigen kant (vingertop x %.3f)" % [m, max_other_tip_x])
		assert_true(other_ext <= 0.90, "model %d: steunarm blijft relaxed gebogen (%.2f van de armlengte)" % [m, other_ext])
		assert_true(play_ok, "model %d: speelhand blijft bij de kaarten op het vilt" % m)
		_free(a)

# ------------------------------------------------------------------ R2-081 lossere pols Confident

func test_confident_lossere_pols_en_handdoel() -> void:
	for m in [4, 6]:
		var a = _actor(m)
		a.rest_kind = "rail"
		a._rest_next = 1.0e9
		a.set_mood(Social.FOCUSED)
		_step(a, 150)
		var f_t: Array = a._rest_target("R")
		var f_hp: float = float(a._p["hp"])
		var f_basis: Basis = f_t[1]
		a.set_mood(Social.CONFIDENT)
		_step(a, 200)
		var c_t: Array = a._rest_target("R")
		var c_hp: float = float(a._p["hp"])
		var c_basis: Basis = c_t[1]
		var qf: Quaternion = f_basis.orthonormalized().get_rotation_quaternion()
		var qc: Quaternion = c_basis.orthonormalized().get_rotation_quaternion()
		var roll: float = qf.angle_to(qc)
		var dx: float = (c_t[0] as Vector3).x - (f_t[0] as Vector3).x
		var dy: float = (c_t[0] as Vector3).y - (f_t[0] as Vector3).y
		assert_true(c_hp > f_hp + 0.04, "model %d: Confident richt de kin op (hp %.2f > %.2f)" % [m, c_hp, f_hp])
		assert_true(dx >= 0.012, "model %d: Confident handdoel ligt lossers/verder open (dx %.3f m)" % [m, dx])
		assert_true(dy >= 0.002, "model %d: Confident pols ligt ontspannen iets hoger (dy %.3f m)" % [m, dy])
		assert_true(roll >= 0.10, "model %d: Confident pols rolt losser naar buiten (%.2f rad)" % [m, roll])
		assert_eq(a.rest_kind, "rail", "model %d: zitbasis/rustkeuze blijft gelijk" % m)
		# Focused blijft gespannen: geen lossere rol of extra handdoel-verschuiving
		var fl: float = float(a.MOODS[Social.FOCUSED]["loose"])
		assert_true(fl <= 0.01, "model %d: Focused houdt zijn gespannen pols (loose %.2f)" % [m, fl])
		_free(a)

# ------------------------------------------------------------------ R2-092 overzichtsrichtpunt

func test_overzichtsrichtpunt_naar_de_overkant() -> void:
	var src := FileAccess.get_file_as_string("res://game/table_view.gd")
	assert_true(src.contains("OVERVIEW_TARGET := Vector3(0.0, 0.70, -0.04)"), "R2-092: overzichtsrichtpunt (0, 0.70, -0.04), was (0, 0.6, 0.06)")
	assert_true(TableView.OVERVIEW_FULL.is_equal_approx(Vector3(0.0, 3.0, 1.8)), "overzichtscamera blijft op dezelfde hoogte/afstand")

# ------------------------------------------------------------------ R2-093 ruwere salonvloer

func _floor_marble(stage_id: String) -> ShaderMaterial:
	var st = Stages.make(stage_id)
	_root().add_child(st)
	st.build()
	var out: ShaderMaterial = null
	for n in st.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh is PlaneMesh and mi.material_override is ShaderMaterial:
			var sm := mi.material_override as ShaderMaterial
			if sm.shader != null and sm.shader.resource_path.ends_with("marble.gdshader"):
				var pm := mi.mesh as PlaneMesh
				if pm.size.x >= 10.0:
					out = sm
					break
	_root().remove_child(st)
	st.free()
	return out

func test_salonvloer_ruwer_en_andere_stages_gelijk() -> void:
	var mc := _floor_marble("montecarlo")
	assert_true(mc != null, "salonvloer-materiaal gevonden")
	if mc != null:
		var rough: float = float(mc.get_shader_parameter("roughness"))
		var coat: float = float(mc.get_shader_parameter("clearcoat_amount"))
		assert_true(rough >= 0.70, "R2-093: salonvloer echt ruwer (roughness %.2f, was 0.55)" % rough)
		assert_true(coat <= 0.02, "R2-093: scherpe clearcoat-spiegel weg (clearcoat %.2f, was 0.04)" % coat)
	var ph := _floor_marble("penthouse")
	assert_true(ph != null, "penthousevloer gevonden")
	if ph != null:
		assert_true(absf(float(ph.get_shader_parameter("roughness")) - 0.14) <= 0.01, "andere stage (penthouse) houdt dezelfde vloerruwheid")

# ------------------------------------------------------------------ R2-067 voeten op de pasvloer

func test_winkelpasstand_voeten_op_de_vloer() -> void:
	var st = Stage.new()
	_root().add_child(st)
	st.set_running(true)
	st.show_look(AvatarAppearance.preset_for_model(6), "figure")
	# een paar frames zodat het personage en de studio staan
	for k in 6:
		st._process(0.05)
	var a = st.actor
	assert_true(a != null and a.rig != null, "passtand-personage gebouwd")
	if a != null and a.rig != null:
		a.rig.sync(DT)
		var ankles: Dictionary = a.rig.ankles()
		var want: float = float(a.rig.dims["ankle_h"])
		var low := 9.0
		for k in ankles:
			low = minf(low, (ankles[k] as Vector3).y)
		assert_true(absf(low - want) <= 0.015, "staande voeten op de gemeten vloerhoogte (enkel %.3f vs %.3f)" % [low, want])
		var tt: Node3D = st._studio.turntable
		assert_true(absf(tt.position.y) <= 0.001, "draaiplateau op de studiovloer (y %.3f)" % tt.position.y)
		var sh: Node3D = tt.get_node_or_null("FootContactShadow")
		assert_true(sh != null and sh is MeshInstance3D, "contactschaduw onder de schoenen aanwezig in de passtand")
		if sh != null:
			var plat: Node3D = st._studio.get_node_or_null("Platform")
			assert_true(plat != null and plat.visible, "podium zichtbaar in de staande passtand")
			assert_true(float(sh.position.y) <= 0.004 and float(sh.position.y) >= -0.001, "contactschaduw ligt op het plateau (y %.4f)" % float(sh.position.y))
	st.set_running(false)
	_root().remove_child(st)
	st.free()

# ------------------------------------------------------------------ R2-040 winnaar: gegroepeerde vijf

func test_winnaar_vijf_groepeert_paren_en_kicker_rustiger() -> void:
	# Kenji's winnende hand uit de review: J♥ J♦ 7♠ 7♣ (twee paren) + A♥ als kicker
	var board := Card.parse("Jd 7c Ah 2c 3d")
	var holes := {2: Card.parse("Jh 7s")}
	var fives: Dictionary = Showdown.winning_fives(holes, board, [2])
	assert_eq((fives[2] as Array).size(), 5, "de winnende groep is precies vijf kaarten")
	var g: Dictionary = TableView.five_glow(fives[2])
	var jh: int = Card.from_str("Jh")
	var jd: int = Card.from_str("Jd")
	var s7: int = Card.from_str("7s")
	var c7: int = Card.from_str("7c")
	var ah: int = Card.from_str("Ah")
	var pair_min: float = minf(minf(float(g[jh]), float(g[jd])), minf(float(g[s7]), float(g[c7])))
	assert_true(pair_min >= 0.95, "beide paren lichten even sterk op (%.2f)" % pair_min)
	assert_true(float(g[ah]) <= 0.60, "de aas als vijfde/kicker-kaart licht rustiger op (%.2f)" % float(g[ah]))
	assert_true(float(g[ah]) < pair_min * 0.7, "kicker duidelijk zwakker dan de paren (%.2f vs %.2f)" % [float(g[ah]), pair_min])
	# straat (geen groepen): alle vijf even sterk, zodat een straat niet onterecht als kicker wordt gedimd
	var st_board := Card.parse("Ts Jd Qh Kc 2s")
	var st_fives: Dictionary = Showdown.winning_fives({0: Card.parse("Ah 3d")}, st_board, [0])
	var sg: Dictionary = TableView.five_glow(st_fives[0])
	var smin := 9.0
	var smax := 0.0
	for k in sg:
		smin = minf(smin, float(sg[k]))
		smax = maxf(smax, float(sg[k]))
	assert_true(smin >= 0.85 and absf(smax - smin) <= 0.01, "zonder groepen (straat) lichten alle vijf gelijk op (%.2f-%.2f)" % [smin, smax])
	var src := FileAccess.get_file_as_string("res://game/table_view.gd")
	var hw := src.substr(src.find("func _highlight_winners"), 2600)
	assert_true(hw.contains("five_glow") and hw.contains("seat_glow"), "goudmarkering groepeert de vijf en koppelt hole-kaarten aan de winnaar")
	assert_true(hw.contains("c.set_glow(g)") and not hw.contains("c.set_glow(g), 0.0, 1.0, 0.5"), "paren branden sterker dan de rustige kicker")

# ------------------------------------------------------------------ tafel-integratie (driver)

func test_r2_overdrachten_flow() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/drivers/r2_overdrachten_flow.gd"], out, true)
	var text := "\n".join(out)
	for line in text.split("\n"):
		if line.contains("SCRIPT ERROR") or line.contains("Parse Error"):
			assert_true(false, "fout in uitvoer: " + line)
	assert_eq(code, 0, "exitcode van r2_overdrachten_flow: " + text.right(3000))
	assert_true(text.contains("OVERDRACHTEN OK"), "overdrachten op de tafel: " + text.right(3000))
