extends SceneTree
## Vaste bewijsbeelden voor de werkstroom pkr-look (overview-compositie + stoel/tafel-materialen).
## Draaien op de onzichtbare desktop via work/tools/run_hidden.ps1:
##   godot --path . --windowed --audio-driver Dummy --fixed-fps 60 --script tests/drivers/pkr_look_shots.gd -- --out <map>
## Maakt (1920x1080, seed 12, 5 bots): look_own_turn_dynamic, look_overview, look_first_person, look_orbit.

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
		_out = ProjectSettings.globalize_path("res://").path_join("../pkr_look_shots")
	_out = _out.simplify_path()
	DirAccess.make_dir_recursive_absolute(_out)
	print("LOOKSHOTS naar ", _out)
	create_timer(120.0).timeout.connect(func():
		print("LOOKSHOTS TIMEOUT")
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
	# 1) dynamic eigen beurt (first-person-achtig met actiebalk): tafel, kaarten, handen, omgeving
	await _shot("look_own_turn_dynamic")
	# 2) overview (PKR u8-compositie: tafel + stoelen + terras + balustrade + zee + zwembad/palmen/villa/hut)
	await _mode_shot("overview", "look_overview")
	# 3) first_person
	await _mode_shot("first_person", "look_first_person")
	# 4) orbit ruststand
	_view.set_camera_mode("orbit", true)
	_view.orbit_rest()
	await _wait(0.4)
	await _shot("look_orbit")
	print("LOOKSHOTS KLAAR %d beelden" % _n)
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
		print("LOOKSHOTS LEEG ", name)
		return
	var path := _out.path_join(name + ".png")
	img.save_png(path)
	_n += 1
	print("LOOKSHOTS %s.png %dx%d" % [name, img.get_width(), img.get_height()])
