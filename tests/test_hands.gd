extends "case_base.gd"
## Handen aan tafel: geen sprongen, niet in vilt, rand of fiches, niet door de eigen mouw, en een gebaar dat afgebroken
## wordt laat geen fiches of kaarten in de lucht hangen. Meet aan skelet en huid (hands_lab.gd).

const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")
const Builder = preload("res://game/avatar/rocketbox_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Dims = preload("res://game/table_dims.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const Lab = preload("hands_lab.gd")
const DT := 1.0 / 60.0
const NEEDS_TREE := true     # zie run_tests.gd

## Plekken zoals TableView ze neerlegt (CARD_SPOT, STACK_SPOT, BET_SPOT), in stoelruimte.
const CARDS := Vector3(0.0, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.135))
const STACK := Vector3(0.17, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.095))
const BET := Vector3(-0.03, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.28))

func _actor(model: int, seed_value := 7):
	var a := Actor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(a)
	a.setup(Builder.new().build(AvatarAppearance.preset_for_model(model)), true, seed_value)
	var rim := PackedFloat32Array()
	for k in 13:
		rim.append(Dims.SEAT_RIM)
	a.set_rim(rim)
	a.set_process(false)
	a.cards_local = CARDS
	a.stack_local = STACK
	if "stack_cols" in a:
		a.stack_cols = cols()
	return a

func _free(a: Node) -> void:
	a.get_parent().remove_child(a)
	a.free()

## Fichekolommen van een stapel van 1000: [[x, z, bovenkant], ...].
static func cols() -> Array:
	var h := {}
	for c in ChipStack.layout(1000):
		var p: Vector3 = STACK + c[1].origin
		var key := Vector2i(roundi(p.x * 100), roundi(p.z * 100))
		if not h.has(key):
			h[key] = [p.x, p.z, p.y]
		h[key][2] = maxf(h[key][2], p.y + ChipStack.CHIP_H * 0.5)
	return h.values()

func run_rest(model: int, secs: float) -> Dictionary:
	var a = _actor(model)
	var lab := Lab.new()
	lab.setup(a)
	var c := cols()
	for i in int(secs * 60.0):
		a._update(DT)
		a.rig.sync(DT)
		if i > 60:
			lab.frame()
		if i > 60 and i % 30 == 0:
			lab.contacts(c)
	_free(a)
	return lab.res

const GESTURES := ["peek", "fold", "bet", "allin", "check", "fiddle", "stack", "riffle", "collect"]

func start(a, g: String) -> void:
	match g:
		"peek": a.gesture_peek(CARDS)
		"fold": a.gesture_fold(CARDS)
		"bet": a.gesture_bet(STACK, BET)
		"allin": a.gesture_allin(STACK, BET)
		"check": a.gesture_check()
		"fiddle": a.gesture_fiddle(STACK)
		"stack": a.gesture_stack(STACK)
		"riffle": a.gesture_riffle(STACK)
		"collect": a.gesture_collect(BET, STACK)

## Elk gebaar vanuit elke rusthouding; tweens met de hand vooruit gezet (vaste tijdstap).
func run_gestures(model: int) -> Dictionary:
	var a = _actor(model)
	var lab := Lab.new()
	lab.setup(a)
	for rest in ["rail", "fold", "cards", "mocap"]:
		for g in GESTURES:
			a._switch_rest(rest)
			a._rest_next = 1.0e9
			for i in 90:
				step(a)
				lab.frame()
			start(a, g)
			var n := 0
			while (a._g_tween != null and a._g_tween.is_valid() or n < 30) and n < 600:
				step(a)
				lab.frame()
				if n % 10 == 0:
					if g in ["peek", "fold", "check"]:
						lab.contacts([])
					if g in ["fold", "bet", "check", "fiddle", "stack", "riffle"] and a.gw_r > 0.6:
						lab.sleeve("L")
				n += 1
	_free(a)
	return lab.res

func step(a) -> void:
	for t in [a._w_tween, a._g_tween]:
		if t != null and t.is_valid():
			t.custom_step(DT)
	a._update(DT)
	a.rig.sync(DT)

# ------------------------------------------------------------------ tests (kort; de volledige meting voor alle
# personages: tests/drivers/hands_lab_run.gd)

func test_rustende_handen_springen_niet_en_liggen_op_de_tafel() -> void:
	for model in [1, 7]:         # een die achterover zit (handen vaak van schoot naar tafel) en een met grote handen
		var r := run_rest(model, 18.0)
		assert_true(r["sprong_max"] < 0.075, "model %d: hand verspringt %.0f mm in een beeld" % [model, r["sprong_max"] * 1000.0])
		assert_true(r["draai_max"] < 0.52, "model %d: hand klapt %.0f graden om" % [model, rad_to_deg(r["draai_max"])])
		var mean: float = r["diep_som"] / maxf(r["n"], 1.0)
		assert_true(mean < 0.010, "model %d: handen gemiddeld %.1f mm in het blad" % [model, mean * 1000.0])

func test_vrije_hand_blijft_uit_de_andere_mouw() -> void:
	var a = _actor(0)
	var lab := Lab.new()
	lab.setup(a)
	for g in ["fold", "bet"]:
		a._switch_rest("fold")       # handen over elkaar: het lastigste begin
		a._rest_next = 1.0e9
		for i in 90:
			step(a)
		start(a, g)
		for n in 150:
			step(a)
			lab.frame()
			if a.gw_r > 0.6 and n % 5 == 0:
				lab.sleeve("L")
	assert_gt(lab.res["mouw_n"], 4)
	assert_eq(lab.res["mouw"], 0, "linkerhand door de rechtermouw")
	assert_true(lab.res["sprong_max"] < 0.09, "hand verspringt %.0f mm" % (lab.res["sprong_max"] * 1000.0))
	_free(a)

func test_afgebroken_gebaar_laat_fiches_en_kaarten_los() -> void:
	var a = _actor(0)
	var got: Array = []
	a.gesture_event.connect(func(k): got.append(k))
	a.gesture_bet(STACK, BET)
	assert_true(a.hands_busy(), "inzetten is bezig")
	for i in 20:
		step(a)
	a.gesture_peek(CARDS)
	assert_eq(got.count("chips_grab"), 1, "fiches een keer gepakt: %s" % [got])
	assert_eq(got.count("chips_release"), 1, "fiches losgelaten: %s" % [got])
	got.clear()
	a.gesture_collect(BET, STACK)
	a.gesture_fold(CARDS)
	assert_eq(got.slice(got.size() - 2), ["rake_grab", "rake_end"], "harken afgemaakt")
	a.finish_events()
	assert_true(not a._must.size(), "niets meer open")
	_free(a)

func test_fichekolommen_van_een_stapel() -> void:
	var s := ChipStack.new(false)
	s.set_amount(1000)
	var c := s.columns()
	assert_gt(c.size(), 1)
	for e in c:
		assert_gt(e[2], 0.0)
	s.set_amount(0)
	assert_eq(s.columns().size(), 0)
	s.free()

## Buiten beeld wordt er nauwelijks gerekend: de hand mag daar en bij de terugkeer niet springen, en ligt meteen goed.
func test_terug_in_beeld_geeft_geen_sprong() -> void:
	for model in [2, 5]:
		var a = _actor(model)
		var g = a.guard
		var last := {}
		var worst := 0.0
		for i in 900:
			if i == 300:
				start(a, "bet")
			if i == 420:
				start(a, "allin")
			for tw in [a._w_tween, a._g_tween]:
				if tw != null and tw.is_valid():
					tw.custom_step(DT)
			# om de 37 beelden in en uit beeld
			g.force_off = 1 if (i / 37) % 2 == 1 else 0
			a._update(DT)
			a.rig.sync(DT)
			for s in ["R", "L"]:
				if i > 60:
					worst = maxf(worst, (a._eff[s] as Vector3).distance_to(last[s]))
				last[s] = a._eff[s]
		assert_true(worst < 0.08, "model %d: hand springt %.0f mm rond in en uit beeld" % [model, worst * 1000.0])
		_free(a)
