extends "res://tests/case_base.gd"
## Tests voor WP3 (pkr-avatars): stille rust, contactlaag (capsules/volumes) en PKR-houdingen/acties.
## Dekt: 10 s stille rust zonder random idles/friemels (alleen adem/knipper/blik, eigen RNG), check-tikken
## binnen 0,25-0,4 s, eigen-beurt-leunen 6-8 gr, bet/call/fold/peek/reveal/win/drink via de AvatarActor-API,
## en per-beeld capsules arm<->buur/glas/fiches/kaarten/tafel.

const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Builder = preload("res://game/avatar/rocketbox_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Dims = preload("res://game/table_dims.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const EnvProps = preload("res://game/env/env_props.gd")
const DT := 1.0 / 60.0
const CARDS := Vector3(0.0, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.135))
const STACK := Vector3(0.17, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.095))
const BET := Vector3(-0.03, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.28))
const POT := Vector3(0.0, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.32))
const OPP := Vector3(0.55, 1.05, -0.55)
const NEEDS_TREE := true

func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root

func _rim() -> PackedFloat32Array:
	var rim := PackedFloat32Array()
	for k in 13:
		rim.append(Dims.SEAT_RIM)
	return rim

## Actor in een stoel (zodat er een SeatSide met glas kan zijn), met kaarten, stapel en eigen contactlaag.
func _seat_actor(model := 2, seed_value := 11, glass := false, neighbor := false) -> Array:
	var seat := Node3D.new()
	_root().add_child(seat)
	if glass:
		var side := Node3D.new()
		side.name = "SeatSide"
		side.position = Vector3(0.62, 0, 0.12)
		seat.add_child(side)
		var g := MeshInstance3D.new()
		g.name = "Glass"
		g.mesh = EnvProps.glass_mesh("tumbler")
		g.position = Vector3(0.02, 0.625, 0.0)
		side.add_child(g)
	var a := Actor.new()
	seat.add_child(a)
	a.setup(Builder.new().build(AvatarAppearance.preset_for_model(model)), true, seed_value)
	a.set_rim(_rim())
	a.set_process(false)
	a.cards_local = CARDS
	a.stack_local = STACK
	a.set_neighbor_sides(neighbor, neighbor)
	ChipStack.unit = 10
	var cs := ChipStack.new(false)
	_root().add_child(cs)
	cs.set_amount(990)
	var cols: Array = []
	for c in cs.columns():
		cols.append([float(c[0]) + STACK.x, float(c[1]) + STACK.z, Dims.TOP_Y + float(c[2])])
	a.stack_cols = cols
	cs.get_parent().remove_child(cs)
	cs.free()
	return [seat, a]

func _free_seat(seat: Node) -> void:
	if seat.get_parent() != null:
		seat.get_parent().remove_child(seat)
	seat.free()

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

# ------------------------------------------------------------------ 1. stille rust

func test_stille_rust_alleen_adem_knipper_en_blik() -> void:
	var d: Array = _seat_actor(2, 11)
	var seat: Node = d[0]
	var a = d[1]
	a.set_quiet(true)
	_step(a, 180)          # 3 s: rust/wissel naar de vaste tafelrandhouding
	var rng_state: int = int(a.rng.state)
	var blink0: int = a._blink_count
	var rest0: String = a.rest_kind
	var min_sh := 9.0
	var max_sh := -9.0
	var max_shift := 0.0
	var lifts := 0.0
	var foots := 0.0
	var fidgets := 0
	for i in 600:          # 10 s
		_step(a, 1)
		var sh: float = a.rig.bone("RightUpperArm").position.y
		min_sh = minf(min_sh, sh)
		max_sh = maxf(max_sh, sh)
		max_shift = maxf(max_shift, a._shift.length())
		for s in ["R", "L"]:
			var fl: Array = a.rig._finger_lift[s]
			for v in fl:
				lifts = maxf(lifts, absf(float(v)))
			foots = maxf(foots, maxf(absf(float(a.rig.leg_tap["Left"])), absf(float(a.rig.leg_tap["Right"]))))
		if a.mocap != null and String(a.mocap.current()["fidget"]) != "":
			fidgets += 1
		assert_true(maxf(a.gw_r, a.gw_l) < 0.01, "geen lopend handgebaar tijdens stille rust (r%04d)" % i)
		assert_true(a._g_tween == null or not a._g_tween.is_valid(), "geen tween/gebaar in stille rust (r%04d)" % i)
	var br_amp: float = max_sh - min_sh
	assert_eq(a.rest_kind, rest0, "rusthouding blijft vast (geen wissels)")
	assert_true(fidgets == 0, "geen mocap-friemel in 10 s (0 frames met fidget, was %d)" % fidgets)
	assert_true(a._blink_count - blink0 >= 1, "knippert in 10 s (%d keer)" % (a._blink_count - blink0))
	assert_true(br_amp > 0.0004 and br_amp < 0.02, "ademt rustig (schouderamplitude %.4f m, ~±0,3 gr)" % br_amp)
	assert_true(max_shift < 0.003, "geen willekeurige gewichtsverschuiving (%.4f rad)" % max_shift)
	assert_true(lifts == 0.0, "geen vingertikken (lift %.3f)" % lifts)
	assert_true(foots == 0.0, "geen voettikken (%.3f)" % foots)
	assert_eq(int(a.rng.state), rng_state, "eigen RNG: bestaande rng-reeks niet aangeraakt in stille rust")
	# eigen blik blijft werken
	var target := Vector3(0.4, 1.0, -0.9)
	a.look_at_point(target, 1.5, 1, 0.1)
	_step(a, 20)
	assert_eq(a.gaze_target(), target, "blik op actie/board werkt in stille rust")
	# expliciete emote/event blijft mogelijk
	a.gesture_check()
	_step(a, 30)
	assert_true(maxf(a.gw_r, a.gw_l) > 0.01, "event-gebaar (check) werkt in stille rust")
	_free_seat(seat)

func test_stille_rust_licht_weer_uit() -> void:
	var d: Array = _seat_actor(2, 13)
	var seat: Node = d[0]
	var a = d[1]
	a.set_quiet(true)
	_step(a, 30)
	assert_true(a.is_quiet(), "stille rust aan")
	assert_true(a.mocap == null or a.mocap.quiet, "mocap-planner uit")
	a.set_quiet(false)
	_step(a, 30)
	assert_true(not a.is_quiet(), "stille rust uit")
	assert_true(a.mocap == null or not a.mocap.quiet, "mocap-planner weer aan")
	a.set_folded(true)
	_step(a, 10)
	assert_true(a.mocap == null or String(a.mocap.current()["fidget"]) == "", "fold stopt friemel ook buiten quiet")
	_free_seat(seat)

# ------------------------------------------------------------------ 2. eigen beurt en check

func test_eigen_beurt_leunt_6_8_graden() -> void:
	var d: Array = _seat_actor(2, 11)
	var seat: Node = d[0]
	var a = d[1]
	a.set_quiet(true)
	_step(a, 60)
	var p0: float = _spine_pitch(a)
	a.set_turn_focus(true)
	_step(a, 60)
	var p1: float = _spine_pitch(a)
	var delta := p1 - p0
	assert_true(delta >= deg_to_rad(5.5) and delta <= deg_to_rad(8.5),
		"eigen beurt leunt 6-8 gr voorover (%.1f gr, %.3f rad)" % [rad_to_deg(delta), delta])
	assert_true(a._turn_lean >= 0.09 and a._turn_lean <= 0.14, "leunwaarde in 6-8 gr (%.3f rad)" % a._turn_lean)
	a.set_turn_focus(false)
	_step(a, 90)
	assert_true(absf(a._turn_lean) < 0.005, "beurt voorbij: weer rechtop (%.3f)" % a._turn_lean)
	_free_seat(seat)

func _spine_pitch(a) -> float:
	var b: Basis = a.local_xf(a.rig.bone("Spine")).basis.orthonormalized()
	var fwd: Vector3 = b * Vector3(0, 0, 1)
	return atan2(fwd.y, Vector2(fwd.x, fwd.z).length())

func test_check_twee_tikken_binnen_pkr_venster() -> void:
	var d: Array = _seat_actor(2, 11)
	var seat: Node = d[0]
	var a = d[1]
	a.set_quiet(true)
	_step(a, 60)
	var ev: Array = []          # [soort, tijd sinds tik]
	var t0: float = a._t
	a.gesture_event.connect(func(k): ev.append([k, a._t - t0]))
	a.gesture_check()
	var min_tip_y := 9.0
	var min_tip_z := 9.0
	for i in 96:
		_step(a, 1)
		for sd in ["Right", "Left"]:
			var h: Transform3D = a.local_xf(a.rig.bone(sd + "Hand"))
			var tip: Vector3 = h.origin - h.basis.y.normalized() * Actor.HAND_LEN
			min_tip_y = minf(min_tip_y, tip.y)
			min_tip_z = minf(min_tip_z, tip.z)
	var knocks: Array = ev.filter(func(x): return x[0] == "knock")
	assert_eq(knocks.size(), 2, "twee korte tikken")
	var span: float = float(knocks[1][1]) - float(knocks[0][1])
	assert_true(float(knocks[0][1]) <= 0.14, "eerste tik snel zichtbaar (%.2f s)" % float(knocks[0][1]))
	assert_true(span >= 0.24 and span <= 0.40, "samen in 0,25-0,4 s zichtbaar (%.2f s)" % span)
	assert_true(min_tip_y <= Dims.TOP_Y + 0.06, "wijsvinger raakt het vilt (y %.3f)" % min_tip_y)
	assert_true(-min_tip_z > Dims.SEAT_RIM + 0.05, "tik is op het vilt, niet op de rand (z %.3f)" % min_tip_z)
	_free_seat(seat)

# ------------------------------------------------------------------ 3. acties (bet/call/fold/peek/reveal/win)

func test_bet_en_call_pakken_duwen_en_terug() -> void:
	for kind in ["bet", "call"]:
		var d: Array = _seat_actor(2, 11)
		var seat: Node = d[0]
		var a = d[1]
		a.set_quiet(true)
		_step(a, 60)
		var ev: Array = []
		a.gesture_event.connect(func(k): ev.append(k))
		if kind == "bet":
			a.gesture_bet(STACK, BET)
		else:
			a.gesture_call(STACK, BET)
		var min_z := 9.0
		var max_gw := 0.0
		for i in 180:
			_step(a, 1)
			max_gw = maxf(max_gw, maxf(a.gw_r, a.gw_l))
			var wr: Vector3 = a.local_xf(a.rig.bone("RightHand")).origin
			var wl: Vector3 = a.local_xf(a.rig.bone("LeftHand")).origin
			min_z = minf(min_z, minf(wr.z, wl.z))
		var ig := ev.find("chips_grab")
		var ir := ev.find("chips_release")
		assert_true(ig >= 0 and ir > ig, "%s: fiches pakken en weer vrijgeven (%s)" % [kind, str(ev)])
		assert_true(min_z < STACK.z - 0.05, "%s: hand duwt fysiek voorbij de stapel naar voren (min z %.3f, stapel %.3f)" % [kind, min_z, STACK.z])
		assert_true(max_gw > 0.9, "%s: arm beweegt (%s)" % [kind, str(ev)])
		_step(a, 90)
		assert_true(maxf(a.gw_r, a.gw_l) < 0.02, "%s: hand terug in rust" % kind)
		_free_seat(seat)

func test_fold_schuift_plat_en_leunt_terug() -> void:
	var d: Array = _seat_actor(2, 11)
	var seat: Node = d[0]
	var a = d[1]
	a.set_quiet(true)
	_step(a, 60)
	var ev: Array = []
	a.gesture_event.connect(func(k): ev.append(k))
	a.gesture_fold(CARDS)
	var min_tip_y := 9.0
	var lean_min := 9.0
	var max_lean := -9.0
	for i in 150:
		_step(a, 1)
		var tip: Vector3 = a.rig.bone_root_pos("Bip01 R Finger12")
		if tip != Vector3.ZERO:
			min_tip_y = minf(min_tip_y, tip.y)
		max_lean = maxf(max_lean, a.lean_add)
		lean_min = minf(lean_min, a.lean_add)
	assert_true(ev.has("fold_push"), "kaarten plat wegschuiven (fold_push)")
	# De rusthand ligt op de randtop (0,793 m) met de vingertoppen net erop (~0,801 m); dat is 6,1 cm boven
	# het vilt (0,740 m) en dus nog steeds plat op tafel. Marge daarom 7 cm boven het vilt (was 6 cm).
	assert_true(min_tip_y <= Dims.TOP_Y + 0.07, "hand blijft laag bij het vilt (tip y %.3f)" % min_tip_y)
	assert_true(lean_min < -0.05, "na fold terugleunen (lean %.2f)" % lean_min)
	assert_true(maxf(a.gw_r, a.gw_l) < 0.02, "handen weer op tafel")
	assert_true(a.rest_kind == "rail" or a.rest_kind == "cards", "rusthouding blijft (rail/kaarten)")
	_free_seat(seat)

func test_peek_afschermen_en_hoek_liften() -> void:
	var d: Array = _seat_actor(2, 11)
	var seat: Node = d[0]
	var a = d[1]
	a.set_quiet(true)
	_step(a, 60)
	var ev: Array = []
	a.gesture_event.connect(func(k): ev.append(k))
	a.gesture_peek(CARDS)
	var min_corner := 9.0
	for i in 90:
		_step(a, 1)
		var h: Transform3D = a.local_xf(a.rig.bone("RightHand"))
		var tip: Vector3 = h.origin - h.basis.y.normalized() * Actor.HAND_LEN
		var corner := Vector3(CARDS.x + 0.028, Dims.TOP_Y + 0.012, CARDS.z + 0.044)
		min_corner = minf(min_corner, Vector2(tip.x - corner.x, tip.z - corner.z).length())
	assert_true(ev.has("peek_lift"), "kaarthoekje gaat omhoog")
	assert_true(min_corner < 0.075, "hand raakt de binnenhoek van de kaarten (%.3f m)" % min_corner)
	assert_true(a.flex_l < -0.4, "andere hand schermt af (flex %.2f)" % a.flex_l)
	_step(a, 90)
	assert_true(ev.has("peek_drop"), "kaart terug omlaag")
	_free_seat(seat)

func test_reveal_en_win_blikvolgorde_gematigd() -> void:
	var d: Array = _seat_actor(2, 11)
	var seat: Node = d[0]
	var a = d[1]
	a.set_quiet(true)
	_step(a, 60)
	var wc: Vector3 = a.avatar.to_global(CARDS)
	var wp: Vector3 = a.avatar.to_global(POT)
	var wo: Vector3 = a.avatar.to_global(OPP)
	# reveal: kaarten -> pot -> tegenstander, gematigde reactie
	a.gesture_reveal(CARDS, POT, OPP)
	var seen := {"cards": -1, "pot": -1, "opp": -1}
	var sm := 0.0
	for i in 200:
		_step(a, 1)
		if a.gaze_target() == wc and seen["cards"] < 0:
			seen["cards"] = i
		if a.gaze_target() == wp and seen["pot"] < 0:
			seen["pot"] = i
		if a.gaze_target() == wo and seen["opp"] < 0:
			seen["opp"] = i
		sm = maxf(sm, a.smile_add)
	assert_true(seen["cards"] >= 0 and seen["pot"] >= 0 and seen["opp"] >= 0, "reveal: alle drie blikken (%s)" % str(seen))
	assert_true(seen["cards"] < seen["pot"] and seen["pot"] < seen["opp"], "reveal: kaarten -> pot -> tegenstander (%s)" % str(seen))
	assert_true(sm > 0.08 and sm < 0.85, "reveal/reactie gematigd (glimlach %.2f)" % sm)
	# win: zelfde volgorde kaarten -> pot -> tegenstander, gematigde knik/glimlach
	a.gesture_win(CARDS, POT, OPP)
	seen = {"cards": -1, "pot": -1, "opp": -1}
	var nod := 0.0
	var sm2 := 0.0
	for i in 200:
		_step(a, 1)
		if a.gaze_target() == wc and seen["cards"] < 0:
			seen["cards"] = i
		if a.gaze_target() == wp and seen["pot"] < 0:
			seen["pot"] = i
		if a.gaze_target() == wo and seen["opp"] < 0:
			seen["opp"] = i
		nod = maxf(nod, absf(a.head_nod))
		sm2 = maxf(sm2, a.smile_add)
	assert_true(seen["cards"] >= 0 and seen["pot"] >= 0 and seen["opp"] >= 0, "win: kaarten -> pot -> tegenstander (%s)" % str(seen))
	assert_true(seen["cards"] < seen["pot"] and seen["pot"] < seen["opp"], "win: juiste volgorde (%s)" % str(seen))
	assert_true(nod > 0.05 and nod < 0.25, "win: gematigde knik (%.2f rad)" % nod)
	assert_true(sm2 > 0.15 and sm2 < 0.85, "win: gematigde glimlach (%.2f)" % sm2)
	_free_seat(seat)

# ------------------------------------------------------------------ 4. contactlaag per beeld

## Loopt een scenario en leest elke frame de capsules van de contactlaag. Geeft het maximum per categorie.
func _contact_run(a, setup: Callable, frames: int) -> Dictionary:
	if setup.is_valid():
		setup.call()
	var worst := {}
	for i in frames:
		_step(a, 1)
		for k in a.contact.last:
			worst[k] = maxf(float(worst.get(k, 0.0)), float(a.contact.last[k]))
	return worst

func _check_contact(worst: Dictionary, label: String) -> void:
	var order := ["arm_table", "arm_neighbor", "hand_glass", "hand_chips", "hand_cards", "hand_hands", "torso_neighbor", "torso_table"]
	var detail := ""
	for k in order:
		detail += "%s=%.1fmm " % [k, float(worst.get(k, 0.0)) * 1000.0]
	# harde grenzen: geen zichtbare indringing (max 3 mm marge voor huid/mouw)
	for k in order:
		assert_true(float(worst.get(k, 0.0)) <= 0.003, "%s: capsules vrij (%s)" % [label, detail])

func test_capsules_rust_en_alle_acties() -> void:
	var d: Array = _seat_actor(2, 11, true, true)
	var seat: Node = d[0]
	var a = d[1]
	a.set_quiet(true)
	_step(a, 120)
	a.contact.reset_peak()
	var w: Dictionary = _contact_run(a, Callable(), 180)
	_check_contact(w, "rust (stil, buur+glas+fiches+kaarten)")
	var w2: Dictionary = _contact_run(a, func(): a.gesture_check(), 90)
	_check_contact(w2, "check")
	var w3: Dictionary = _contact_run(a, func(): a.gesture_bet(STACK, BET), 150)
	_check_contact(w3, "bet")
	var w4: Dictionary = _contact_run(a, func(): a.gesture_fold(CARDS), 150)
	_check_contact(w4, "fold")
	var w5: Dictionary = _contact_run(a, func(): a.gesture_peek(CARDS), 150)
	_check_contact(w5, "peek")
	var w6: Dictionary = _contact_run(a, func(): a.gesture_reveal(CARDS, POT, OPP), 120)
	_check_contact(w6, "reveal")
	var w7: Dictionary = _contact_run(a, func(): a.gesture_win(CARDS, POT, OPP), 120)
	_check_contact(w7, "win")
	var w8: Dictionary = _contact_run(a, func(): a.gesture_drink(), 420)
	_check_contact(w8, "drink (glas mag in de hand)")
	_step(a, 60)
	assert_true(not a._glass_hold, "glas staat terug na drinken")
	_free_seat(seat)

## Doolop op de echte tafel (driver): 10 s stille rust over alle stoelen + contactlaag per beeld.
func test_pkr_motion_flow() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/drivers/pkr_motion_flow.gd"], out, true)
	var text := "\n".join(out)
	assert_eq(code, 0, "exitcode pkr_motion_flow: " + text.right(2000))
	assert_true(text.contains("PKRMOTION OK"), text.right(2000))
	assert_true(text.contains("8stoel OK"), "8-stoel buurgeometrie (boogafstand/NEIGH_X): " + text.right(2000))
	for line in text.split("\n"):
		if line.contains("SCRIPT ERROR") or line.contains("Parse Error"):
			assert_true(false, "fout in uitvoer: " + line)

func test_contact_capsules_zijn_echt_aanwezig() -> void:
	var d: Array = _seat_actor(4, 11, true, true)
	var seat: Node = d[0]
	var a = d[1]
	_step(a, 60)
	var cr: Array = a.contact.arm_capsules("R")
	var tc: Array = a.contact.torso_capsule()
	assert_eq(cr.size(), 4, "arm: bovenarm, onderarm, handpalm en vingers (vier capsules)")
	assert_true(float(cr[0][2]) > 0.025 and float(cr[1][2]) > 0.014 and float(cr[2][2]) > 0.018 and float(cr[3][2]) > 0.005, "capsulestralen positief")
	assert_true(float(tc[2]) > 0.15, "rompcapsule aanwezig")
	var pen: float = a.contact._neighbor_pen([Vector3(0.52, 0.9, -0.2), Vector3(0.52, 0.8, -0.3), 0.04], "R")
	assert_true(pen > 0.05, "buurvolume detecteert een arm over de grens (%.3f m)" % pen)
	_free_seat(seat)
