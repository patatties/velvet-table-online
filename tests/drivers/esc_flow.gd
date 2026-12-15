extends SceneTree
## Driver (test_menu_flow, headless): Esc tijdens de aankomst, een all-in-shot en het bovenaanzicht. Aankomst en shot worden
## overgeslagen zonder dat er een onzichtbaar menu opengaat; in het bovenaanzicht komt het spelmenu. Nooit van tafel.
## Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const MenuFlow = preload("res://game/menu_flow.gd")

var _bad: Array = []
var _left := 0

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.rng_seed = 42
	Session.num_bots = 5
	Session.start_stack = 1000
	create_timer(90.0).timeout.connect(func():
		print("ESC TIMEOUT")
		quit(3))
	await process_frame
	Settings.cinematic = true
	Session.arrive = true
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	var hud = scn.hud
	var view = scn.view
	for c in hud.menu_requested.get_connections():
		hud.menu_requested.disconnect(c["callable"])
	hud.menu_requested.connect(func(): _left += 1)
	# 1. aankomst
	await create_timer(1.0).timeout
	_expect(not hud.root.visible, "aankomst loopt")
	_esc()
	await _until(func(): return hud.root.visible, 3.0)
	_expect(hud.root.visible and not hud.flow.is_open(), "Esc slaat de aankomst over, zonder menu")
	# 2. all-in-shot
	await create_timer(1.0).timeout
	view.cinema.request_allin(2)
	await create_timer(0.8).timeout
	_expect(view.cinema.active and not hud.root.visible, "all-in-shot loopt")
	_esc()
	_expect(view.cinema.returning and not hud.flow.is_open(), "Esc slaat het shot over, zonder onzichtbaar menu")
	await _until(func(): return not view.cinema.active, 3.0)
	_expect(hud.root.visible and not hud.flow.is_open() and not scn.ctrl.menu_pause, "het spel loopt gewoon door")
	# 3. bovenaanzicht
	view.set_camera(true)
	await create_timer(1.0).timeout
	_esc()
	_expect(hud.flow.state == MenuFlow.State.MENU and hud.menu_panel.is_visible_in_tree() and view.overview, "Esc in het bovenaanzicht opent het spelmenu")
	_expect(scn.ctrl.menu_pause, "tegen bots pauzeert het spel")
	_esc()
	_expect(not hud.flow.is_open() and not scn.ctrl.menu_pause and view.overview, "nog een keer Esc: weer spelen")
	view.set_camera(false)
	await create_timer(1.0).timeout
	# 4. venster sluiten tijdens een shot: de vraag is te zien
	await create_timer(4.0).timeout      # rust tussen twee shots
	view.cinema._last_end_ms = -100000
	view.cinema.request_allin(2)
	await create_timer(0.8).timeout
	_expect(view.cinema.active, "tweede all-in-shot loopt")
	hud.on_close_request()
	_expect(hud.confirm_panel.is_visible_in_tree(), "sluiten tijdens een shot: eerst de vraag, zichtbaar")
	_esc()
	_expect(not hud.flow.is_open(), "Esc: blijven spelen")
	_expect(_left == 0, "nooit van tafel (%d)" % _left)
	print("ESC %s %s" % ["OK" if _bad.is_empty() else "FOUT", "\n  ".join(_bad)])
	quit(0 if _bad.is_empty() else 2)

func _esc() -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_ESCAPE
		e.physical_keycode = KEY_ESCAPE
		e.pressed = down
		root.push_input(e)

func _until(cond: Callable, secs: float) -> void:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < end:
		await process_frame

func _expect(ok: bool, msg: String) -> void:
	print("  ", "goed " if ok else "FOUT ", msg)
	if not ok:
		_bad.append(msg)
