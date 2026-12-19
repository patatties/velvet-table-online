extends SceneTree
## Vaste bewijsbeelden voor de integratiewerkstroom pkr-wire (nieuwe env + tafel + PKR-HUD + camerasysteem).
## Draaien op de onzichtbare desktop via work/tools/run_hidden.ps1:
##   godot --path . --windowed --audio-driver Dummy --fixed-fps 60 --script tests/drivers/pkr_wire_shots.gd -- --out <map>
## Maakt (1920x1080, seed 12, 5 bots): wire_own_turn_preflop, wire_overview, wire_first_person, wire_orbit,
## wire_peek_pip, wire_check, wire_own_turn_flop, wire_reveal.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const Settings = preload("res://game/settings.gd")

class CheckBot:
	extends RefCounted
	var style := 2
	func decide(h, i: int) -> Dictionary:
		return {"action": "check" if h.legal_actions(i)["can_check"] else "call"}

var _out := ""
var _view
var _ctrl
var _hud
var _n := 0

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.start_stack = 1000
	Session.num_bots = 5
	Session.rng_seed = 12
	Session.arrive = false
	Settings.turn_camera = 0
	Settings.cinematic = false
	Settings.show_tips = false
	var a := OS.get_cmdline_user_args()
	var oi := a.find("--out")
	if oi >= 0 and oi + 1 < a.size():
		_out = a[oi + 1]
	if _out == "":
		_out = ProjectSettings.globalize_path("res://").path_join("../pkr_wire_shots")
	_out = _out.simplify_path()
	DirAccess.make_dir_recursive_absolute(_out)
	print("WIRESHOTS naar ", _out)
	create_timer(150.0).timeout.connect(func():
		print("WIRESHOTS TIMEOUT")
		quit(3))
	root.size = Vector2i(1920, 1080)
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	await process_frame
	root.size = Vector2i(1920, 1080)
	await process_frame
	_view = scn.view
	_ctrl = scn.ctrl
	_hud = scn.hud
	# eigen beurt: mens speelt verder met check/call zodat de actiebalk en presets zichtbaar zijn
	_ctrl.speed = 1.0
	_ctrl.turn_time = 60.0
	for s in range(1, _ctrl.table.seats.size()):
		_ctrl.bots[s] = CheckBot.new()
	var t0 := Time.get_ticks_msec()
	while not (_hud._ui_revealed and _ctrl._awaiting_human) and Time.get_ticks_msec() - t0 < 40000:
		await process_frame
	await _wait(0.5)
	# 1) eigen beurt preflop in dynamic (actiebalk + presets + HUD)
	await _shot("wire_own_turn_preflop")
	# 2) vaste camerastanden met HUD
	await _mode_shot("overview", "wire_overview")
	await _mode_shot("first_person", "wire_first_person")
	_view.set_camera_mode("orbit", true)
	_view.orbit_rest()
	await _wait(0.4)
	await _shot("wire_orbit")
	# 3) Peek-PiP met echte 3D-kaartcamera (3,0 s), boardpaneel weg en daarna terug
	await _mode_shot("first_person", "wire_peek_base")
	_hud._request_peek()
	var t1 := Time.get_ticks_msec()
	while not _view.peek_active() and Time.get_ticks_msec() - t1 < 3000:
		await process_frame
	var t2 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t2 < 900:
		await process_frame
	await _shot("wire_peek_pip")
	await _wait(2.6)
	await _shot("wire_peek_returned")
	# 4) dynamic check-beat (knokkeltik close-up), director geforceerd voor vast beeld
	_view.set_camera_mode("dynamic", true)
	_view.camera_director.force = true
	_view.look_at_event("check", 2)
	await _wait(0.20)
	await _shot("wire_check")
	await _wait(0.9)
	_view.camera_director.force = false
	# 5) speel de flop: actiebalk met postflop-presets (½ pot / ¾ pot)
	if _ctrl._awaiting_human:
		var lg: Dictionary = _ctrl.hand.legal_actions(_ctrl.human_seat)
		_ctrl.submit_human({"action": "check" if lg.get("can_check", false) else "call"})
	t1 = Time.get_ticks_msec()
	while not (_ctrl._awaiting_human and _view.board_open >= 3) and _ctrl.hand != null and not _ctrl.hand.is_over() and Time.get_ticks_msec() - t1 < 30000:
		if _ctrl._awaiting_human and _view.board_open < 3:
			var lg2: Dictionary = _ctrl.hand.legal_actions(_ctrl.human_seat)
			_ctrl.submit_human({"action": "check" if lg2.get("can_check", false) else "call"})
		await process_frame
	await _wait(0.4)
	if _ctrl._awaiting_human and _view.board_open >= 3:
		await _shot("wire_own_turn_flop")
	# 6) reveal-beeld in dynamic: open handen + bordgroep (showdown-beat)
	if _ctrl.hand != null and not _ctrl.hand.is_over():
		_ctrl.hold = true
		_view.camera_director.force = true
		for i in range(1, _view.seats.size()):
			for c in _view.seats[i]["cards"]:
				if is_instance_valid(c) and c.card >= 0:
					c.set_open(true)
		_view._last_reveal_order = [1, 2, 3]
		_view.look_at_event("showdown", 0)
		await _wait(0.62)
		await _shot("wire_reveal")
		await _wait(1.2)
	print("WIRESHOTS KLAAR %d beelden" % _n)
	quit(0)

func _wait(secs: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < int(secs * 1000.0):
		await process_frame

func _mode_shot(mode: String, name: String) -> void:
	_view.set_camera_mode(mode, true)
	await _wait(0.4)
	await _shot(name)

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		print("WIRESHOTS LEEG ", name)
		return
	var path := _out.path_join(name + ".png")
	img.save_png(path)
	_n += 1
	print("WIRESHOTS %s.png %dx%d" % [name, img.get_width(), img.get_height()])
