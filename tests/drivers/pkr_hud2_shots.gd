extends SceneTree
## Vaste bewijsbeelden voor pkr-hud2 (PKR-HUD-aanvullingen): emotelijst open (>=40, twee kolommen), groene
## emote-logregels in de chat, naamplaatje-actie (groen) + beurt (goudgeel + tijdsbalk), HAND HISTORY open.
## Draaien op de onzichtbare desktop via work/tools/run_hidden.ps1:
##   godot --path . --windowed --audio-driver Dummy --fixed-fps 60 --script tests/drivers/pkr_hud2_shots.gd -- --out <map>

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")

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
		_out = ProjectSettings.globalize_path("res://").path_join("../pkr_hud2_shots")
	_out = _out.simplify_path()
	DirAccess.make_dir_recursive_absolute(_out)
	print("HUD2SHOTS naar ", _out)
	create_timer(160.0).timeout.connect(func():
		print("HUD2SHOTS TIMEOUT")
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
	while not (_hud._ui_revealed and _ctrl._awaiting_human) and Time.get_ticks_msec() - t0 < 45000:
		await process_frame
	await _wait(0.5)
	# 1) emotelijst open: >= 40 items, twee kolommen, boven de actieknoppen
	_hud._open_emote_group("emotes")
	await _wait(0.45)
	await _shot("pkr_hud2_emotelist")
	# gerichte emote + gewone emote -> groene logregels in de chat
	var ep = _hud.emote_panel
	ep.set_target(1)
	var b: Button = _find_button(ep, "GOOD JOB")
	if b != null:
		b.pressed.emit()
	await _wait(0.7)
	_hud._open_emote_group("emotes")
	await _wait(0.25)
	ep.set_target(-1)
	var b2: Button = _find_button(ep, "APPLAUSE")
	if b2 != null:
		b2.pressed.emit()
	await _wait(0.9)
	await _shot("pkr_hud2_chat_green")
	# naamplaatje: verse actie (groen, 2 s) op stoel 1, beurt (goudgeel + tijdsbalk) op stoel 2
	var np = _view.plates
	np.refresh(1, _ctrl.seat_name(1), "990", "", "normal", true, "", "", "", 990)
	np._on_action(1, {"t": "call", "amount": 20, "to": 20})
	np._on_turn_started(2, false, 20.0)
	np.refresh(2, _ctrl.seat_name(2), "990", "", "turn", true, "", "", "", 990)
	await _wait(0.35)
	await _shot("pkr_hud2_nameplate_action")
	# hand afspelen tot hij klaar is (fold) en daarna HAND HISTORY openen
	_hud.guard.until_ms = 0
	_hud._on_fold()
	t0 = Time.get_ticks_msec()
	while _hud._hand_on and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	await _wait(0.4)
	_hud.history_tab.pressed.emit()
	await _wait(0.55)
	await _shot("pkr_hud2_history")
	print("HUD2SHOTS KLAAR %d beelden" % _n)
	quit(0)

func _find_button(list, label: String) -> Button:
	for c in list.list_box.get_children():
		if c is Button and (c as Button).text == label:
			return c
	return null

func _wait(secs: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < int(secs * 1000.0):
		await process_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		print("HUD2SHOTS LEEG ", name)
		return
	var path := _out.path_join(name + ".png")
	img.save_png(path)
	_n += 1
	print("HUD2SHOTS %s.png %dx%d" % [name, img.get_width(), img.get_height()])
