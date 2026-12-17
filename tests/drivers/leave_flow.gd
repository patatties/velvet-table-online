extends SceneTree
## Driver (test_scene_switch, headless): elke scènewissel via de echte knoppen. Na elke wissel moet het beeld licht worden, de
## nieuwe scène staan, en mag de oude geen enkel beeld buiten de boom doorleven. In een release-exe bevriest het spel dan:
## zijn coroutines wachten op get_tree(), en die is er niet meer. Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const Fade = preload("res://game/fade.gd")
const BetRest = preload("res://game/bet_rest.gd")
const SceneSwitch = preload("res://game/scene_switch.gd")
const ScriptErrors = preload("res://tests/script_errors.gd")

var _bad: Array = []
var _watch := ScriptErrors.new()
var _old: WeakRef = null
var _loose := 0

class Caller:
	extends RefCounted
	var style := 2
	func decide(_hand, _i: int) -> Dictionary:
		return {"action": "call"}

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.rng_seed = 42
	Session.num_bots = 2
	OS.add_logger(_watch)
	process_frame.connect(func():
		var s = _old.get_ref() if _old != null else null
		if s != null and not s.is_inside_tree():
			_loose += 1)
	create_timer(240.0, true, false, true).timeout.connect(func():
		print("WISSEL TIMEOUT")
		quit(3))
	await process_frame
	Settings.cinematic = true
	change_scene_to_file("res://scenes/main.tscn")
	await _arrived("hoofdmenu", SceneSwitch.MENU)
	# tijdens de eigen beurt (de fout van v0.5.1), tijdens de aankomst, en op de momenten waarop iets anders loopt
	for moment in ["eigen beurt", "aankomst", "beurt van een bot", "all-in-shot", "runout", "uitslag"]:
		await _start()
		await _to_moment(moment)
		await _leave(moment)
	await _delayed_calls()
	# New Session en daarna Main Menu, midden in de eigen beurt: zelfde knoppen als op het eindscherm
	await _start()
	await _to_moment("eigen beurt")
	_mark()
	current_scene.hud.restart_requested.emit()
	await _arrived("New Session", SceneSwitch.TABLE)
	await _to_moment("eigen beurt")
	_mark()
	current_scene.hud.menu_requested.emit()
	await _arrived("Main Menu", SceneSwitch.MENU)
	# een scène die niet te laden is: de oude blijft staan en het beeld wordt weer licht
	var here := current_scene
	_watch.take()
	Fade.out_then(self, SceneSwitch.go.bind(self, "res://scenes/bestaat_niet.tscn"), 0.2)
	await create_timer(1.2).timeout
	_expect(current_scene == here and Fade.darkness() < 0.01, "laden mislukt: scherm blijft licht (%.2f)" % Fade.darkness())
	_watch.take()
	print("WISSEL %s %s" % ["OK" if _bad.is_empty() else "FOUT", "\n  ".join(_bad)])
	quit(0 if _bad.is_empty() else 2)

## De crash van v0.5.0 t/m v0.5.2 (0xC0000005): uitgestelde aanroepen van de tafel gingen na het vertrek gewoon af, met
## vrijgegeven fiches in hun variabelen. Zonder de oplossing valt dit elke keer om.
func _delayed_calls() -> void:
	await _start()
	await _to_moment("eigen beurt")
	var view = current_scene.view
	var log: Array = []
	var bet = view.seats[1]["bet"]
	# de bots zetten in met een gebaar dat nooit "chips_grab" meldt: dan gaat de reservetijd van 1,6 s af
	view._defer(1, "proef", func():
		log.append("_defer")
		bet.set_amount(10), true)
	view.win_chips._after(1.0, func(): log.append("_after"))
	BetRest.wait(view, func(): return 1.0, 1.0)
	await _leave("uitgestelde aanroepen")
	_watch.take()
	await create_timer(2.5).timeout
	_expect(not is_instance_valid(bet), "de fiches zijn weg")
	_expect(log.is_empty(), "uitgestelde aanroepen liepen door na het vertrek: " + ", ".join(log))
	var errs := _watch.take()
	_expect(errs.is_empty(), "scriptfouten na het vertrek: " + " | ".join(errs))

func _start() -> void:
	_mark()
	current_scene._start_game()
	await _arrived("Start", SceneSwitch.TABLE, false)

func _to_moment(what: String) -> void:
	var scn = current_scene
	if what == "aankomst":
		await create_timer(0.5).timeout
		return
	for i in scn.ctrl.bots:
		scn.ctrl.bots[i] = Caller.new()
	var seen := [""]
	scn.ctrl.turn_started.connect(func(_i, human, _s): if not human: seen[0] = "beurt van een bot")
	scn.ctrl.hand_finished.connect(func(_r): seen[0] = "uitslag")
	var ok := await _until(func():
		if what != "eigen beurt" and scn.hud._human_turn:
			if what == "beurt van een bot":
				scn.ctrl.submit_human({"action": "call"})
			else:
				scn.ctrl.submit_human({"action": "allin"})
		match what:
			"eigen beurt": return scn.hud._human_turn
			"all-in-shot": return scn.view.cinema.active
			"runout": return scn.view.runout.active
		return seen[0] == what, 45.0)
	_expect(ok, "moment bereikt: " + what)

## Esc (zo vaak als nodig: het eerste slaat aankomst of shot over), Leave table, en in de vraag nog eens Leave table.
func _leave(what: String) -> void:
	var hud = current_scene.hud
	await _until(func():
		if not hud.flow.is_open():
			_esc()
		return hud.flow.is_open(), 8.0)
	hud.btn_leave_menu.pressed.emit()
	_expect(hud.confirm_panel.visible, what + ": eerst de vraag")
	_mark()
	hud.btn_leave_go.pressed.emit()
	await _arrived("Leave table tijdens " + what, SceneSwitch.MENU)

func _mark() -> void:
	_watch.take()
	_loose = 0
	_old = weakref(current_scene)

## De nieuwe scène staat er, het beeld is licht, en de oude scène is nergens meer.
func _arrived(what: String, path: String, light := true) -> void:
	var old = _old
	var ok := await _until(func(): return current_scene != null and (old == null or old.get_ref() == null) and current_scene.scene_file_path == path, 10.0)
	_expect(ok, what + ": nieuwe scène")
	if light:
		_expect(await _until(func(): return Fade.darkness() < 0.01, 3.0), "%s: beeld licht (%.2f)" % [what, Fade.darkness()])
	await process_frame
	_expect(_loose == 0, "%s: oude scène liep %d beeld(en) door buiten de boom" % [what, _loose])
	var errs := _watch.take()
	_expect(errs.is_empty(), "%s: scriptfouten %s" % [what, " | ".join(errs)])

func _esc() -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_ESCAPE
		e.physical_keycode = KEY_ESCAPE
		e.pressed = down
		root.push_input(e)

func _until(cond: Callable, secs: float) -> bool:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await process_frame
	return false

func _expect(ok: bool, msg: String) -> void:
	if not ok:
		print("  FOUT ", msg)
		_bad.append(msg)
