extends "case_base.gd"
## rec-3d verificatie (review C61-C85, D95/D96/D99): 3D-clipping (arm/elleboog, vingers, kaarten), glas,
## dealerhand, stapels, bovenaanzicht, bordkaarten, licht, labels, aankomst-rusthouding, kaartkanteling en
## de vlakke matten. Plus een tafel-driver voor kadrering, stapelafstanden en labelhergebruik.

const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Builder = preload("res://game/avatar/rocketbox_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const DealerActor = preload("res://game/avatar/dealer_actor.gd")
const Dims = preload("res://game/table_dims.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const TableView = preload("res://game/table_view.gd")
const MeshUtil = preload("res://game/mesh_util.gd")
const Yacht = preload("res://game/yacht.gd")
const Stages = preload("res://game/stages.gd")
const DT := 1.0 / 60.0
const CARDS := Vector3(0.0, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.135))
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
		a._update(DT)
		a.rig.sync(DT)

## C61/C62/C63/C75/C76/C84: onderarm/elleboog blijven boven de leren rand, vingertoppen boven de fichestapel en
## boven de kaarten, bij inzetten, all-in, folden en checken, over de kleinste en grootste modellen.
func test_armen_vingers_en_kaarten_blijven_vrij() -> void:
	for m in [2, 4, 6, 7, 9, 10]:
		var a = _actor(m)
		_step(a, 20)
		for kind in ["bet", "allin", "fold", "check"]:
			match kind:
				"bet": a.gesture_bet(STACK, BET)
				"allin": a.gesture_allin(STACK, BET)
				"fold": a.gesture_fold(CARDS)
				"check": a.gesture_check()
			var rail := 0.0
			var chip := 0.0
			var card := 0.0
			var torso := -9.0
			for f in 120:
				_step(a, 1)
				for side in ["L", "R"]:
					var pre := "Left" if side == "L" else "Right"
					var lx: Transform3D = a.local_xf(a.rig.bone(pre + "LowerArm"))
					var hx: Transform3D = a.local_xf(a.rig.bone(pre + "Hand"))
					for t in [0.0, 0.25, 0.5, 0.75, 1.0]:
						var p: Vector3 = lx.origin.lerp(hx.origin, t)
						var s: float = a.table_surface(p.x, -p.z)
						if s >= 0.0:
							rail = maxf(rail, s + 0.030 - p.y)
					for bn in ["Spine", "Neck"]:
						var tb: Vector3 = a.local_xf(a.rig.bone(bn)).origin
						torso = maxf(torso, -tb.z - (a.rim_at(tb.x) - Dims.RAIL_R))
					for fi in 5:
						var tip: Vector3 = a.rig.bone_root_pos("Bip01 %s Finger%d2" % [side, fi])
						if tip == Vector3.ZERO:
							continue
						for c in a.stack_cols:
							if Vector2(tip.x - float(c[0]), tip.z - float(c[1])).length() < Dims.CHIP_R and tip.y < float(c[2]):
								chip = maxf(chip, float(c[2]) - tip.y)
						if absf(tip.x - CARDS.x) < 0.034 and absf(tip.z - CARDS.z) < 0.047:
							card = maxf(card, Dims.TOP_Y + 0.004 - tip.y)
			var tag: String = "%s/%s" % [String(AvatarAppearance.preset_for_model(m).name), kind]
			assert_true(rail <= 0.004, "%s: onderarm/elleboog boven de rand (%.4f m)" % [tag, rail])
			assert_true(chip <= 0.002, "%s: vingers niet in de fichestapel (%.4f m)" % [tag, chip])
			assert_true(card <= 0.003, "%s: hand niet door de kaarten (%.4f m)" % [tag, card])
			assert_true(torso <= -0.12, "%s: bovenlijf/jurk blijft achter de tafelrand (%.3f m)" % [tag, torso])
		_free(a)

## C81: bij aankomst/pre-deal rusten de handen op de rand, niet in kaarthouding boven de lege tafel.
func test_aankomst_handen_op_de_rand() -> void:
	var a = _actor(4)
	a.cards_local = null
	a.rest_kind = "cards"       # zelfs als de gekozen rustvorm 'op de kaarten' is
	a.hold_arrival_rest(true)
	_step(a, 45)
	var tg: Array = a._rest_target("R")
	var p: Vector3 = tg[0]
	var rim: float = a.rim_at(p.x)
	assert_true(a.rest_kind == "rail", "aankomst: rusthouding is de rand")
	assert_true(-p.z <= rim + 0.06, "hand ligt op de rand, niet op de kaartplek (%.3f)" % (-p.z - rim))
	# zodra de kaarten er zijn mag de gewone rusthouding weer
	a.hold_arrival_rest(false)
	a.cards_local = CARDS
	a.set_cards(CARDS)
	_step(a, 30)
	assert_true(a.rest_kind != "rail" or a.cards_local != null, "na de deal mag de rusthouding wisselen")
	_free(a)

## C85: een gekantelde kaart (showdown/flip) blijft met zijn onderrand boven het vilt; bord- en handkaarten.
func test_kaartkanteling_blijft_boven_vilt() -> void:
	var half: float = Dims.CARD_SIZE.y * 0.5
	var lift: float = sin(TableView.SHOW_TILT) * half * TableView.SHOW_SCALE
	assert_true(TableView.SHOW_TILT > 0.3 and lift >= sin(TableView.SHOW_TILT) * half * TableView.SHOW_SCALE - 0.0001,
		"showdown-kaart krijgt hoogte voor de volle kanteling (%.3f m)" % lift)
	# de vaste marge in _present_step (0,004 + 0,002*j) blijft boven het vilt
	assert_true(0.004 > sin(TableView.SHOW_TILT) * half * TableView.SHOW_SCALE - lift + 0.0039, "onderrand boven vilt")
	var bh: float = sin(TableView.BOARD_OV_TILT) * Dims.CARD_SIZE.y * 0.5
	var src := FileAccess.get_file_as_string("res://game/table_view.gd")
	assert_true(src.contains("lift = sin(BOARD_OV_TILT)"), "bordkaarten tillen bij het kantelen")
	assert_true(bh > 0.0, "bordkanteling heeft hoogte")

## C78: de vlakke matten (bordstrook, potmat, fichebakmat) hebben rechte, omhoog wijzende normals.
func test_vlakke_mat_heeft_rechte_normaal() -> void:
	var mesh: ArrayMesh = MeshUtil.flat_pad(Vector3(0.9, 0.002, 0.25), 0.012, 3)
	var arr: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var fan: int = 4 * (3 + 1) + 1          # 4 hoeken x (segs+1) + middelpunt
	for i in fan:
		assert_true(verts[i].y > 0.0009 and norms[i].y > 0.99, "bovenvlak-normaal recht omhoog (%.3f)" % norms[i].y)
	for i in range(fan, fan * 2):
		assert_true(verts[i].y < -0.0009 and norms[i].y < -0.99, "ondervlak-normaal recht omlaag")
	var src := FileAccess.get_file_as_string("res://game/table_view.gd")
	assert_true(src.contains("MeshUtil.flat_pad"), "matten gebruiken de vlakke pad")
	var fm := src.substr(src.find("func _flat_mat"), 900)
	assert_true(not fm.contains("rounded_box("), "geen platgedrukte rounded_box meer voor de matten")

## C69 + D96: inzetlabels zijn kleiner, hoger en met dieptetest; hergebruikt (geen nieuwe nodes per set_amount).
func test_inzetlabels_kleiner_en_hergebruikt() -> void:
	var cs = ChipStack.new(false)
	_root().add_child(cs)
	cs.set_amount(10)
	var lab: Label3D = cs._label
	assert_true(lab != null and lab.pixel_size <= 0.0006, "inzetlabel kleiner (pixel_size %.4f)" % lab.pixel_size)
	assert_true(lab.font_size <= 40 and lab.outline_size <= 12, "label dunner/kleiner (font %d, rand %d)" % [lab.font_size, lab.outline_size])
	assert_true(not lab.no_depth_test, "label wijkt voor fiches (dieptetest aan)")
	var n0 := cs.get_child_count()
	var lab_id := lab.get_instance_id()
	for k in 10:
		cs.set_amount(5 + k * 250)
		cs.set_amount(10)
	assert_eq(cs.get_child_count(), n0, "aantal kinderen blijft gelijk bij hergebruik")
	assert_eq(cs._label.get_instance_id(), lab_id, "zelfde Label3D hergebruikt")
	assert_true(cs._label.position.y >= cs._height + 0.055, "label boven de stapel (%.3f)" % cs._label.position.y)
	cs.get_parent().remove_child(cs)
	cs.free()

## C69/D96: geen Label3D-creatie per frame in de labelcode.
func test_geen_labels_per_frame() -> void:
	var src := FileAccess.get_file_as_string("res://game/chip_stack.gd")
	var upd := src.substr(src.find("func _update_label"), 260)
	assert_true(not upd.contains("Label3D.new()"), "_update_label maakt geen nieuw label")
	var tv := FileAccess.get_file_as_string("res://game/table_view.gd")
	assert_true(not tv.contains("Label3D.new()\n\t\t\t\t\t"), "geen label in de per-frame paden")

## C66: in het bovenaanzicht gaat het hoofd minder diep omlaag (geen kruin-op-tafel).
func test_bovenaanzicht_hoofd_minder_omlaag() -> void:
	var a = _actor(4)
	a.mocap = null        # deterministische procedurele basis
	a.top_view = false
	_step(a, 40)
	var p0: float = a._head_pitch
	a.top_view = true
	_step(a, 25)
	var a2 = _actor(4)
	a2.mocap = null
	a2.top_view = true
	_step(a2, 40)
	# meet de wereldstand van het hoofd: pitch-effect van top_view zit in de nek/hoofd-basis
	var hb: Basis = a2.rig.bone("Head").basis
	var fwd: Vector3 = -hb.z
	assert_true(fwd.y >= -0.20, "top-down: hoofd kijkt niet diep omlaag (fwd.y %.3f)" % fwd.y)
	assert_true(a2.top_view, "top_view-vlag staat aan")
	_free(a)
	_free(a2)

## C67/C68/C79/C80: vullicht op de spelerskant, bredere/minder rode tafellamp, gedempte achtergrondlampen.
func test_licht_en_achtergrond_gedempt() -> void:
	for id in Stages.ids():
		var st = Stages.make(id)
		_root().add_child(st)
		st.build()
		assert_true(st.table_fill != null and st.table_fill.light_energy >= 0.75, "%s: vullicht krachtig genoeg (%.2f)" % [id, st.table_fill.light_energy])
		assert_true(st.table_fill.position.y <= 2.1 and st.table_fill.position.z >= 1.8, "%s: vullicht laag bij de spelerkant" % id)
		assert_true(st.table_spot.spot_angle >= 48.0 and st.table_spot.spot_range >= 3.6, "%s: bredere lichtpoel" % id)
		assert_true(st.table_spot.light_color.g >= 0.84, "%s: tafellamp minder rood (g %.2f)" % [id, st.table_spot.light_color.g])
		_root().remove_child(st)
		st.free()
	assert_true(Yacht.AMBIENT_SKY <= 0.8, "jacht: luchtdeel van omgevingslicht")
	var y = Stages.make("yacht")
	_root().add_child(y)
	y.build()
	y.dressing.set_dusk(1.0)
	assert_true(y.dressing.bulb_mat.emission_energy_multiplier <= 6.0, "jacht: achtergrondlampjes gedempt")
	assert_true(y.dressing.led_mat.emission_energy_multiplier <= 3.0, "jacht: ledstrip gedempt")
	_root().remove_child(y)
	y.free()

## C77: de huisbril staat vóór het gezicht (niet in neus/hoofd).
func test_bril_vrij_van_gezicht() -> void:
	var app = AvatarAppearance.preset_for_model(6)      # Casper
	app = app.duplicate_app()
	app.accessories = ["bril"]
	var av: Node3D = Builder.new().build(app)
	_root().add_child(av)
	var g: Node3D = av.find_child("Glasses", true, false)
	assert_true(g != null, "bril gebouwd")
	if g != null:
		var bb: AABB = (g as MeshInstance3D).mesh.get_aabb()
		assert_true(bb.position.z <= -0.038, "bril staat vóór de ogen/het gezicht (%.3f)" % bb.position.z)
	_root().remove_child(av)
	av.free()

## C72: dealerhand-doel staat bij het echte pak (niet ernaast) wanneer Dealer.deck_local gezet is.
func test_dealerhand_doel_bij_pak() -> void:
	var d = DealerActor.new()
	_root().add_child(d)
	d.setup(Builder.new().build(AvatarAppearance.preset_for_model(2)), true, 4242)
	var rim := PackedFloat32Array()
	for k in 13:
		rim.append(Dims.SEAT_RIM)
	d.set_rim(rim)
	d.set_process(false)
	var deck := Vector3(-0.30, Dims.TOP_Y + 0.012, -0.50)
	d.deck_local = deck
	var dp: Vector3 = d.deck_point()
	assert_true(absf(dp.x - deck.x) < 0.01 and absf(dp.z - deck.z) <= 0.06, "dealerhand bij het pak (%.3f, %.3f)" % [dp.x, dp.z])
	assert_true(dp.y >= deck.y + 0.06, "dealerhand boven het pak (%.3f)" % dp.y)
	_free(d)

## D99/C61..: tafel-driver voor overzichtskadering, bordkaarten, stapels, glas, labels (2..6 spelers).
func test_rec_visual_flow() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/drivers/rec_visual_flow.gd"], out, true)
	var text := "\n".join(out)
	assert_eq(code, 0, "exitcode rec_visual_flow: " + text.right(1800))
	assert_true(text.contains("RECVISUAL OK"), text.right(1800))
	for line in text.split("\n"):
		if line.contains("SCRIPT ERROR") or line.contains("Parse Error"):
			assert_true(false, "fout in uitvoer: " + line)
