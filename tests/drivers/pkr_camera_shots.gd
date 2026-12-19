extends SceneTree
## Vaste opnames voor WP1 (PKR-tafel + camerasysteem + director + peek-bron), gerund via work/tools/run_hidden.ps1.
## Gebruik: godot --path . --script tests/drivers/pkr_camera_shots.gd -- --test --mute --out <map>
## Schrijft: overview, orbit_a, orbit_b, first_person, compass_north, dynamic_deal_low, dynamic_deal_cards,
## dynamic_check, dynamic_reveal_seat, dynamic_reveal_board, peek (PiP-bron). Vaste seed 12, 1920x1080.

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
var _n := 0

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.start_stack = 1000
	Session.num_bots = 4
	Session.rng_seed = 12
	Settings.turn_camera = 0
	var a := OS.get_cmdline_user_args()
	var oi := a.find("--out")
	if oi >= 0 and oi + 1 < a.size():
		_out = a[oi + 1]
	if _out == "":
		_out = ProjectSettings.globalize_path("res://").path_join("../pkr_camera_shots")
	DirAccess.make_dir_recursive_absolute(_out)
	print("PKRSHOTS naar ", _out)
	create_timer(120.0).timeout.connect(func():
		print("PKRSHOTS TIMEOUT")
		quit(3))
	root.size = Vector2i(1920, 1080)
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	await process_frame
	root.size = Vector2i(1920, 1080)
	await process_frame
	_view = scn.view
	_ctrl = scn.ctrl
	# vaste, controleerbare hand: iedere stoel checkt/callt (eigen stoel ook), en op de flop houden we de flow vast
	_ctrl.human_controlled = false
	for s in range(1, _ctrl.table.seats.size()):
		_ctrl.bots[s] = CheckBot.new()
	_ctrl.bots[0] = CheckBot.new()
	await create_timer(0.5).timeout
	var t0 := Time.get_ticks_msec()
	while (_view.seats[0]["cards"].size() < 2 or _view.board_open < 3) and Time.get_ticks_msec() - t0 < 40000:
		await process_frame
	_ctrl.hold = true
	await create_timer(0.8).timeout

	# 1) vaste camerastanden
	await _mode_shot("overview", "pkr_overview")
	_view.set_camera_mode("orbit", true)
	_view.orbit_rest()
	_view.orbit_yaw = deg_to_rad(-38.0)
	_view.orbit_pitch = 27.0
	_view.orbit_dist = 3.3
	await _wait(0.35)
	await _shot("pkr_orbit_a")
	_view.orbit_yaw = deg_to_rad(142.0)
	_view.orbit_pitch = 47.0
	_view.orbit_dist = 4.6
	await _wait(0.35)
	await _shot("pkr_orbit_b")
	await _mode_shot("first_person", "pkr_first_person")
	await _mode_shot("north", "pkr_compass_north")
	await _mode_shot("west", "pkr_compass_west")

	# 3) dynamic: deal (laag tafelbeeld, dan close-up eigen kaarten), check (knokkeltik), reveal (speler + bordgroep)
	Settings.turn_camera = 0
	_view.set_camera_mode("dynamic", true)
	_view.camera_director.force = true
	_view.look_at_event("deal", 0)
	await _wait(0.30)
	await _shot("pkr_dynamic_deal_low")
	await _wait(0.62)
	await _shot("pkr_dynamic_deal_cards")
	await _wait(1.4)
	_view.look_at_event("check", 2)
	await _wait(0.20)
	await _shot("pkr_dynamic_check")
	await _wait(0.8)
	# reveal: open handen tonen (testbeeld) en de showdown-beat afspelen
	for i in range(1, _view.seats.size()):
		for c in _view.seats[i]["cards"]:
			if is_instance_valid(c) and c.card >= 0:
				c.set_open(true)
	_view._last_reveal_order = [1, 2, 3]
	_view.look_at_event("showdown", 0)
	await _wait(0.62)
	await _shot("pkr_dynamic_reveal_seat")
	await _wait(1.05)
	await _shot("pkr_dynamic_reveal_board")
	await _wait(1.5)
	# 4) peek-bron (PiP): eigen kaarten dicht op het vilt + peek-camera tekstuur
	_view.set_camera_mode("first_person", true)
	await _wait(0.4)
	_view.start_peek_cam(0)
	await _wait(0.35)
	var pv: Texture2D = _view.get_peek_texture()
	if pv != null:
		await RenderingServer.frame_post_draw
		var img: Image = pv.get_image()
		if img != null and not img.is_empty():
			img.save_png(_out.path_join("pkr_peek.png"))
			_n += 1
			print("PKRSHOTS pkr_peek.png %dx%d" % [img.get_width(), img.get_height()])
	await _wait(0.2)
	await _shot("pkr_peek_table")
	_view.stop_peek_cam()
	print("PKRSHOTS KLAAR %d beelden" % _n)
	quit(0)

func _wait(secs: float) -> void:
	await create_timer(secs).timeout

func _mode_shot(mode: String, name: String) -> void:
	_view.set_camera_mode(mode, true)
	await _wait(0.35)
	await _shot(name)

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		print("PKRSHOTS LEEG ", name)
		return
	var path := _out.path_join(name + ".png")
	img.save_png(path)
	_n += 1
	print("PKRSHOTS %s.png %dx%d" % [name, img.get_width(), img.get_height()])
