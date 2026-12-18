extends "case_base.gd"
## R2-069 t/m R2-094 (gedrag, houding, privé/publiek, aankomst en camera): pure helpers en afspraken.
## De tafel-integratie staat in tests/drivers/r2_gedragcam_flow.gd; hier de rekenregels die zonder tafel te toetsen zijn.

const Director = preload("res://game/avatar/avatar_director.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const Game = preload("res://game/game.gd")
const NEEDS_TREE := true      # echte nodes voor de fold-geometrie (global_transform)

## Tafel-integratie: aankomst/camera/houding/inset en de gedragsregels op de echte tafel (driver, headless).
func test_r2_gedragcam_flow() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/drivers/r2_gedragcam_flow.gd"], out, true)
	var text := "\n".join(out)
	for line in text.split("\n"):
		if line.contains("SCRIPT ERROR") or line.contains("Parse Error"):
			assert_true(false, "fout in uitvoer: " + line)
	assert_eq(code, 0, "exitcode van r2_gedragcam_flow: " + text.right(3000))
	assert_true(text.contains("R2 GEDRAGCAM OK"), "aankomst, camera, houding, inset en gedrag: " + text.right(3000))

func _dir_with_view(seats_n := 4) -> Array:
	var d = Director.new()
	var ship := Node3D.new()
	ship.name = "FakeShip"
	(Engine.get_main_loop() as SceneTree).root.add_child(ship)
	var fv := FakeView.new()
	fv.ship = ship
	for i in seats_n:
		var root := Node3D.new()
		root.name = "Seat%d" % i
		root.position = Vector3(0.0, 0.0, 0.75 if i == 0 else -0.7)
		ship.add_child(root)
		fv.seats.append({"root": root, "avatar": Node3D.new(), "actor": null, "cards": [], "card_pos": [Vector3(0, 0.75, -0.1), Vector3(0.07, 0.75, -0.1)], "bet_pos": Vector3(-0.03, 0.75, -0.25), "stack_pos": Vector3(0.17, 0.75, -0.1), "stack": null, "folded": false})
	d.view = fv
	d._folded = [false, false, false, false]
	d._invested = [0, 0, 0, 0]
	d._next_glance = [1.0, 1.0, 1.0, 1.0]
	d._pron_last = [[-100.0, "", -1], [-100.0, "", -1], [-100.0, "", -1], [-100.0, "", -1]]
	d._idle_hand = ["", "", "", ""]
	d._idle_hand_no = [-1, -1, -1, -1]
	d._folded_next = [0.0, 0.0, 0.0, 0.0]
	d._pron_seen = ["", "", "", ""]
	d.idle.setup(4, 7)
	return [d, fv, ship]

# ------------------------------------------------------------------ R2-071 afkoeltijd

func test_afkoeltijd_uitgesproken_gebaren() -> void:
	var a := _dir_with_view()
	var d = a[0]
	if a[2].get_parent() != null:
		a[2].get_parent().remove_child(a[2])
	a[2].free()
	d.note_pronounced(1, "touchface", 10.0, 2)
	assert_true(not d.pronounced_ok(1, "touchface", 20.0, 2), "zelfde dassorrectie binnen de afkoeltijd wordt geweigerd")
	assert_true(d.pronounced_ok(1, "scratch", 20.0, 2), "een ander gebaar van hetzelfde personage mag wel")
	assert_true(not d.pronounced_ok(1, "touchface", 40.0, 3), "zelfde combinatie niet in de eerstvolgende hand")
	assert_true(d.pronounced_ok(1, "touchface", 40.0, 5), "na meer dan een hand afstand mag het weer")
	assert_true(d.pronounced_ok(2, "touchface", 11.0, 2), "afkoeltijd is per personage, niet tafelbreed")
	assert_true(d.pronounced_ok(1, "look", 10.1, 2), "kleine/ademhalings-bewegingen hebben geen afkoeltijd")

# ------------------------------------------------------------------ R2-081 Focused langer naar bord

func test_board_blik_focused_langer_en_confident_ontspannen() -> void:
	var d = Director.new()
	assert_true(d.board_gaze_scale(Social.FOCUSED) > d.board_gaze_scale(Social.RELAXED), "Focused houdt de blik langer bij het bord")
	assert_true(d.board_gaze_scale(Social.CONFIDENT) >= d.board_gaze_scale(Social.RELAXED), "Confident kijkt niet korter dan neutraal")
	assert_true(d.board_gaze_scale(Social.FOCUSED) > d.board_gaze_scale(Social.CONFIDENT), "Focused > Confident voor de bordblik")

# ------------------------------------------------------------------ R2-073 folddoel dichterbij

func test_fold_doel_ligt_dichterbij_dan_de_kaarten() -> void:
	var a := _dir_with_view()
	var d = a[0]
	var fv = a[1]
	var seat: Dictionary = fv.seats[1]
	var c: Vector3 = (seat["card_pos"][0] + seat["card_pos"][1]) * 0.5
	var target: Vector3 = d._fold_target(1)
	assert_true(target.z > c.z + 0.05, "kaartdoel van een fold ligt naar de eigen stoel toe (%.3f > %.3f)" % [target.z, c.z])
	assert_true(absf(target.x) < absf(c.x) + 0.01, "niet verder opzij naar de buur")
	if a[2].get_parent() != null:
		a[2].get_parent().remove_child(a[2])
	a[2].free()

# ------------------------------------------------------------------ R2-077 freeze na laatste call

func test_showdown_freeze_start_bij_laatste_call() -> void:
	var a := _dir_with_view()
	var d = a[0]
	var fv = a[1]
	fv.ctrl = FakeCtrl.new()
	fv.ctrl.hand = FakeHand.new(false, true)
	assert_true(not d._maybe_showdown_freeze("bet"), "bet start de freeze niet")
	fv.ctrl.hand = FakeHand.new(true, false)
	assert_true(not d._maybe_showdown_freeze("call"), "geen showdown: geen freeze")
	fv.ctrl.hand = FakeHand.new(true, true)
	assert_true(d._maybe_showdown_freeze("call"), "laatste call met showdown start de freeze")
	assert_true(d._in_showdown_freeze(), "freeze actief")
	fv.ctrl.hand = FakeHand.new(true, true)
	assert_true(not d._maybe_showdown_freeze("raise"), "een raise is geen afsluitende call")
	if a[2].get_parent() != null:
		a[2].get_parent().remove_child(a[2])
	a[2].free()

# ------------------------------------------------------------------ R2-089 intro-invoer

func test_intro_invoer_wacht_op_loslaten() -> void:
	var g = Game.new()
	var press := InputEventKey.new()
	press.keycode = KEY_6
	press.pressed = true
	g.note_intro_input(press)
	var echo := InputEventKey.new()
	echo.keycode = KEY_6
	echo.pressed = true
	echo.echo = true
	assert_true(g.intro_swallow(echo), "ingehouden toets (echo) landt niet in de speellaag")
	var other := InputEventKey.new()
	other.keycode = KEY_F
	other.pressed = true
	assert_true(not g.intro_swallow(other), "andere toets blijft gewoon beschikbaar")
	var rel := InputEventKey.new()
	rel.keycode = KEY_6
	rel.pressed = false
	assert_true(g.intro_swallow(rel), "loslaten van dezelfde toets wordt opgeslokt")
	var again := InputEventKey.new()
	again.keycode = KEY_6
	again.pressed = true
	assert_true(not g.intro_swallow(again), "na loslaten telt een nieuwe druk gewoon weer")
	# muisklik waarmee de intro werd overgeslagen: alleen de loslating tegenhouden (geen click-through)
	var mp := InputEventMouseButton.new()
	mp.button_index = MOUSE_BUTTON_LEFT
	mp.pressed = true
	g.note_intro_input(mp)
	var mr := InputEventMouseButton.new()
	mr.button_index = MOUSE_BUTTON_LEFT
	mr.pressed = false
	assert_true(g.intro_swallow(mr), "muisklik van de intro klikt niet door bij loslaten")
	var mp2 := InputEventMouseButton.new()
	mp2.button_index = MOUSE_BUTTON_LEFT
	mp2.pressed = true
	assert_true(not g.intro_swallow(mp2), "een nieuwe muisdruk werkt daarna gewoon")
	g.free()

# ------------------------------------------------------------------ R2-091 camerawissel laatste invoer wint

func test_camerawissel_tijdens_uitbetaling_laatste_wint() -> void:
	var g = Game.new()
	var cam := FakeCam.new()
	g.view = cam
	# twee klikken in dezelfde tijd: laatste wens is weer de huidige stand -> geen tussenstand
	g._on_camera_request()
	g._on_camera_request()
	g._tick_camera_request(0.016)
	assert_true(not cam.overview, "dubbele klik eindigt waar je begon (laatste invoer wint)")
	# een klik wisselt gewoon
	g._on_camera_request()
	g._tick_camera_request(0.016)
	assert_true(cam.overview, "enkele klik wisselt naar overzicht")
	# tijdens de uitbetaling wacht de wissel; daarna één keer toepassen
	cam.win_chips = FakeWin.new()
	cam.win_chips.on = true
	g._on_camera_request()
	g._tick_camera_request(0.016)
	assert_true(cam.overview, "tijdens de uitbetaling geen extra camerawissel")
	cam.win_chips.on = false
	g._tick_camera_request(0.016)
	assert_true(not cam.overview, "na de uitbetaling valt de wissel in één keer")
	g.free()

class FakeView:
	var ship
	var seats: Array = []
	var ctrl = null
	var board_cards: Array = []
	var TOP_Y := 0.755
	var BOARD_Z := 0.05
	var POT_POS := Vector3(0.0, 0.755, -0.24)
	func spd() -> float:
		return 1.0
	func is_bot_seat(_i: int) -> bool:
		return false
	func own_gesture(_kind := "") -> bool:
		return false

class FakeCtrl:
	var hand = null
	var big_blind := 10
	var human_seat := 0
	var speed := 1.0
	func seat_name(_i: int) -> String:
		return "bot"

class FakeHand:
	var _over := false
	var result: Dictionary = {}
	func _init(over: bool, showdown: bool) -> void:
		_over = over
		result = {"showdown": showdown}
	func is_over() -> bool:
		return _over

class FakeCam:
	var overview := false
	var win_chips = null
	func toggle_camera() -> void:
		overview = not overview

class FakeWin:
	var on := false
	func busy() -> bool:
		return on
