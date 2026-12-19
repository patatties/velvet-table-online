extends SceneTree
## Bewijsbeelden voor pkr-check: overview (eigen avatar zichtbaar aan de zuidstoel), check-close (medium close-up van
## de knokkeltik op het vilt), reveal_board (bordgroep met context, niet onder de HUD) en first_person (eigen lichaam
## verborgen). Draaien op de onzichtbare desktop via work/tools/run_hidden.ps1:
##   godot --path . --windowed --audio-driver Dummy --fixed-fps 60 --script tests/drivers/pkr_check_shots.gd -- --out <map>
## Maakt (1920x1080, seed 12, 5 bots): overview.png, check_close.png, reveal_board.png, first_person.png.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const Settings = preload("res://game/settings.gd")
const Dims = preload("res://game/table_dims.gd")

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
		_out = ProjectSettings.globalize_path("res://").path_join("../pkr_check_shots")
	_out = _out.simplify_path()
	DirAccess.make_dir_recursive_absolute(_out)
	print("CHECKSHOTS naar ", _out)
	create_timer(150.0).timeout.connect(func():
		print("CHECKSHOTS TIMEOUT")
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
	# 1) overview: eigen avatar moet aan de zuidstoel zichtbaar zijn
	_view.set_camera_mode("overview", true)
	await _wait(0.6)
	await _shot("overview")
	# 2) first_person: eigen lichaam verborgen (alleen armen)
	_view.set_camera_mode("first_person", true)
	await _wait(0.4)
	await _shot("first_person")
	# 3) check-close: medium close-up van de eigen tik op het vilt (camera + echte gesture)
	_view.set_camera_mode("dynamic", true)
	_view.camera_director.force = true
	var own = _view.seats[0]["actor"]
	var knocks := [0, 0.0]
	own.gesture_event.connect(func(k):
		if k == "knock":
			knocks[0] += 1
			if knocks[0] == 2:
				knocks[1] = _view.camera_director._t)
	_view.look_at_event("check", 0)
	own.gesture_check()
	var t_chk := Time.get_ticks_msec()
	while _view.camera_director._t < 0.30 and knocks[0] < 2 and Time.get_ticks_msec() - t_chk < 400:
		await process_frame
	var arm := own.rig.skel.get_node_or_null("OwnArmR") as Node3D
	var armL := own.rig.skel.get_node_or_null("OwnArmL") as Node3D
	print("CHECKSHOTS dir kind=%s active=%s t=%.3f dur=%.3f knocks=%d t2=%.3f rig=%s gw=%.2f/%.2f ob=%d seen=%s back=%.2f armR=%s armL=%s head=%s" % [_view.camera_director.kind, str(_view.camera_director.active), _view.camera_director._t, _view.camera_director._dur, knocks[0], float(knocks[1]), str(_view.rig.transform.origin), own.gw_r, own.gw_l, _view.own_body.mode, str(_view.own_body._seen), _view.seat_cam_back(), str(arm.visible if arm != null else null), str(armL.visible if armL != null else null), str(own.rig.bone_root_pos("Bip01 R Finger12"))])
	await _shot("check_close")
	await _wait(1.0)
	_view.camera_director.force = false
	# 4) reveal_board: speel de flop, open de handen en toon de bordgroep van de showdown-regie
	if _ctrl._awaiting_human:
		var lg: Dictionary = _ctrl.hand.legal_actions(_ctrl.human_seat)
		_ctrl.submit_human({"action": "check" if lg.get("can_check", false) else "call"})
	var t1 := Time.get_ticks_msec()
	while not (_ctrl._awaiting_human and _view.board_open >= 3) and _ctrl.hand != null and not _ctrl.hand.is_over() and Time.get_ticks_msec() - t1 < 30000:
		if _ctrl._awaiting_human and _view.board_open < 3:
			var lg2: Dictionary = _ctrl.hand.legal_actions(_ctrl.human_seat)
			_ctrl.submit_human({"action": "check" if lg2.get("can_check", false) else "call"})
		await process_frame
	await _wait(0.4)
	if _ctrl.hand != null and not _ctrl.hand.is_over():
		_ctrl.hold = true
		_view.set_camera_mode("dynamic", true)
		_view.camera_director.force = true
		for i in range(1, _view.seats.size()):
			for c in _view.seats[i]["cards"]:
				if is_instance_valid(c) and c.card >= 0:
					c.set_open(true)
		_view._last_reveal_order = [1, 2, 3]
		_view.look_at_event("showdown", 0)
		# wacht tot de bordgroep-beat (na de spelers) is ingeblend (0,34 s) en rustig in beeld staat
		var wt := 0.0
		for p in _view.camera_director._seq:
			wt += float(p[2])
			if p[0] == "reveal_board":
				wt = wt - float(p[2]) + 0.34 + 0.08
				break
		await _wait(wt)
		await _shot("reveal_board")
		await _wait(1.2)
	print("CHECKSHOTS KLAAR %d beelden" % _n)
	quit(0)

func _wait(secs: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < int(secs * 1000.0):
		await process_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		print("CHECKSHOTS LEEG ", name)
		return
	var path := _out.path_join(name + ".png")
	img.save_png(path)
	_n += 1
	print("CHECKSHOTS %s.png %dx%d" % [name, img.get_width(), img.get_height()])
