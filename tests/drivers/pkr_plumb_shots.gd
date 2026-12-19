extends SceneTree
## Vaste bewijsbeelden voor pkr-plumb: tijdbalk in het naamplaatje (goudgeel + rood in de laatste 5 s),
## SAT OUT na de optie Away from table, en een optie uit (ALWAYS MUCK LOSING HANDS -> ✕).
## Draaien op de onzichtbare desktop via work/tools/run_hidden.ps1:
##   godot --path . --windowed --audio-driver Dummy --fixed-fps 60 --script tests/drivers/pkr_plumb_shots.gd -- --out <map>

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
		_out = ProjectSettings.globalize_path("res://").path_join("../pkr_plumb_shots")
	_out = _out.simplify_path()
	DirAccess.make_dir_recursive_absolute(_out)
	print("PLUMBSHOTS naar ", _out)
	create_timer(160.0).timeout.connect(func():
		print("PLUMBSHOTS TIMEOUT")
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

	# 1) tijdbalk in het naamplaatje: stoel 1 goudgeel (12 s van 20 s), stoel 2 rood in de laatste 5 s
	var np = _view.plates
	await process_frame
	np.refresh(1, _ctrl.seat_name(1), "990", "", "folded", true, "fold", "", "", 990)
	# een niet-gevouwen speler aan de beurt, zodat de ring + balk goed zichtbaar zijn
	np.refresh(1, _ctrl.seat_name(1), "990", "", "normal", true, "", "", "", 990)
	np._on_turn_started(1, false, 20.0)
	np._on_turn_clock_tick(1, 12.0, 30.0)
	np.refresh(2, _ctrl.seat_name(2), "990", "", "normal", true, "", "", "", 990)
	np._on_turn_started(2, false, 20.0)
	np._on_turn_clock_tick(2, 4.2, 30.0)
	# eigen stoel: laat ook de controller-klok (60 s + 30 s bank) op het eigen plaatje zien
	np._on_turn_clock_tick(0, _ctrl.turn_clock_remaining(), _ctrl.turn_clock_bank())
	await _wait(0.35)
	await _shot("pkr_plumb_clock")
	np._on_turn_ended(1)
	np._on_turn_ended(2)

	# 2) SAT OUT: de optie AWAY FROM TABLE aan -> spelerslijst toont SAT OUT bij de eigen stoel
	_hud.set_option("away", true)
	await _wait(0.45)
	await _shot("pkr_plumb_satout")

	# 3) optie uit: AWAY weer terug, ALWAYS MUCK LOSING HANDS uit -> ✕ in het optiepaneel
	_hud.set_option("away", false)
	_hud.set_option("muck", false)
	await _wait(0.45)
	await _shot("pkr_plumb_option_off")
	print("PLUMBSHOTS KLAAR %d beelden" % _n)
	quit(0)

func _wait(secs: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < int(secs * 1000.0):
		await process_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		print("PLUMBSHOTS LEEG ", name)
		return
	var path := _out.path_join(name + ".png")
	img.save_png(path)
	_n += 1
	print("PLUMBSHOTS %s.png %dx%d" % [name, img.get_width(), img.get_height()])
