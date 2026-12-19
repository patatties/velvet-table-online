extends SceneTree
## Bewijsbeelden voor pkr-seats8: altijd 8 fysieke stoelen rond de PKR-tafel (6 spelers: 6 bezet + 2 leeg).
## Draaien op de onzichtbare desktop via work/tools/run_hidden.ps1:
##   godot --path . --windowed --audio-driver Dummy --fixed-fps 60 --script tests/drivers/pkr_seats8_shots.gd -- --out <map>
## Maakt (1920x1080, seed 12, 5 bots): seats8_overview (8 stoelen), seats8_own_turn_dynamic, seats8_orbit.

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
	Session.stage_id = "terrace"
	Settings.last_stage = "terrace"
	Settings.turn_camera = 0
	Settings.cinematic = false
	Settings.show_tips = false
	var a := OS.get_cmdline_user_args()
	var oi := a.find("--out")
	if oi >= 0 and oi + 1 < a.size():
		_out = a[oi + 1]
	if _out == "":
		_out = ProjectSettings.globalize_path("res://").path_join("../pkr_seats8_shots")
	_out = _out.simplify_path()
	DirAccess.make_dir_recursive_absolute(_out)
	print("SEATSSHOTS naar ", _out)
	create_timer(120.0).timeout.connect(func():
		print("SEATSSHOTS TIMEOUT")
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
	_ctrl.speed = 1.0
	_ctrl.turn_time = 60.0
	for s in range(1, _ctrl.table.seats.size()):
		_ctrl.bots[s] = CheckBot.new()
	var t0 := Time.get_ticks_msec()
	while not (_hud._ui_revealed and _ctrl._awaiting_human) and Time.get_ticks_msec() - t0 < 40000:
		await process_frame
	await _wait(0.5)
	print("SEATSSHOTS stoelen bezet=%d leeg=%d" % [_view.seats.size(), _view.empty_chairs.size()])
	await _shot("seats8_own_turn_dynamic")
	await _mode_shot("overview", "seats8_overview")
	_view.set_camera_mode("orbit", true)
	_view.orbit_rest()
	await _wait(0.4)
	await _shot("seats8_orbit")
	print("SEATSSHOTS KLAAR %d beelden" % _n)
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
		print("SEATSSHOTS LEEG ", name)
		return
	var path := _out.path_join(name + ".png")
	img.save_png(path)
	_n += 1
	print("SEATSSHOTS %s.png %dx%d" % [name, img.get_width(), img.get_height()])
