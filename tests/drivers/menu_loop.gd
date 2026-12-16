extends SceneTree
## Driver (test_menu_loop, headless of met beeld): tientallen keren menu -> tafel -> Leave table -> menu, met een gemaakt personage
## (MetaHuman als de assets er zijn) dat in het menu op een werkdraad wordt gebouwd. Start wordt ook gedrukt terwijl die bouw nog
## loopt, en dubbel. Elke wissel heeft een grens. Daarna Store, creator en LAN tijdens een bouw, en een bouw die niet op tijd klaar is.
## Argument: --rounds N. Omgeving: VT_ROSTER_FILE en VT_MENU_3D=1 verplicht. Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const Roster = preload("res://game/store/roster.gd")
const Build = preload("res://game/figure_build.gd")
const App = preload("res://game/avatar/avatar_appearance.gd")
const Creator = preload("res://game/avatar/creator_catalog.gd")
const Head = preload("res://game/avatar/creator_head.gd")
const ScriptErrors = preload("res://tests/script_errors.gd")
const MENU := "res://scenes/main.tscn"
const TABLE := "res://scenes/table.tscn"
const LIMIT := 15000               # ms per wissel, inclusief laden

var _bad: Array = []
var _watch := ScriptErrors.new()
var _times := {}
var _during := 0                   # zo vaak gewisseld terwijl er echt een bouw liep
var _tick := 0
var _gap := 0                      # langste beeld terwijl het menu op de bouw wachtte
var _waiting := false

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.rng_seed = 5
	OS.add_logger(_watch)
	var args := OS.get_cmdline_user_args()
	var rounds := int(args[args.find("--rounds") + 1]) if args.has("--rounds") else 30
	create_timer(rounds * 20.0 + 120.0, true, false, true).timeout.connect(func():
		print("LUS TIMEOUT na ", _times)
		quit(3))
	process_frame.connect(func():
		var now := Time.get_ticks_msec()
		var w: bool = current_scene != null and current_scene.get("_veil") != null
		if w and _waiting:
			_gap = maxi(_gap, now - _tick)
		_waiting = w
		_tick = now)
	await process_frame
	var r = Roster.current()
	for f in 2:
		var look = App.new()
		look.face = Creator.default_face(f)
		look.frame = Creator.FACES[f]["frame"]
		r.create(look)
	_expect(r.size() == 3, "twee gemaakte personages")
	change_scene_to_file(MENU)
	await _at(MENU, "eerste menu")
	_expect(current_scene._who.figure != null, "3D-personage in het menu (VT_MENU_3D)")
	for k in rounds:
		if r.broke():
			r.refill()
		Session.num_bots = 1 + k % 5
		Build.slow_ms = [0, 0, 250, 600][k % 4]
		if k % 4 != 1:
			current_scene._who._step(1)          # ander personage: er begint een nieuwe bouw
		if k % 4 == 1:
			await _until(func(): return not Build.busy(), LIMIT)
		if Build.busy():
			_during += 1
		current_scene._bots_slider.value = Session.num_bots
		current_scene._start_game()
		if k % 3 == 0:
			current_scene._start_game()          # dubbel gedrukt
		await _at(TABLE, "Start")
		_expect(not Build.busy(), "geen bouw meer bezig aan tafel")
		if k % 2 == 1:
			await _until(func(): return current_scene.ctrl._awaiting_human, 6000)
		if k % 5 == 2:
			var was: int = current_scene.get_instance_id()
			var sum: int = r.chips() + r.at_table()
			current_scene.hud.restart_requested.emit()
			_expect(await _until(func(): return current_scene != null and current_scene.get_instance_id() != was and current_scene.is_node_ready(), LIMIT), "Play Again")
			_expect(r.at_table() > 0 and r.chips() + r.at_table() <= sum, "Play Again: verrekend en opnieuw aangeschoven")
			_errors("Play Again")
		var total: int = r.chips() + r.at_table()
		current_scene.hud.menu_requested.emit()
		_expect(r.at_table() == 0 and r.chips() <= total, "verrekend bij het vertrek")
		await _at(MENU, "Leave table")
	# store, creator en LAN tijdens een bouw: pas open als hij klaar is, en maar een van de twee
	Build.slow_ms = 500
	for what in ["_open_store", "_open_avatar", "_lan"]:
		var m = current_scene
		await _until(func(): return not Build.busy(), LIMIT)
		m._who._step(1)
		_expect(Build.busy(), what + ": er loopt een bouw")
		var got := [0]
		match what:
			"_open_store":
				m._open_store()
				_expect(not m._store.visible, "store wacht")
				_expect(await _until(func(): return m._store.visible, LIMIT), "store open")
				m._leave_store()
			"_open_avatar":
				m._open_avatar(0)
				m._open_store()
				_expect(await _until(func(): return m._avatar.visible, LIMIT), "creator open")
				_expect(not m._store.visible, "tweede knop telt niet")
				m._avatar.back.emit()
				# met beeld maakt dat scherm op de hoofddraad nog portretten; zolang bouwt het menu daar ook
				if DisplayServer.get_name() != "headless":
					_expect(await _until(func(): return m._avatar._portraits.size() >= App.presets().size(), 60000), "portretten klaar")
			"_lan":
				m._lan.before_table.call(func(): got[0] += 1, func(): got[0] += 100)
				await _until(func(): return got[0] > 0, LIMIT)
				_expect(got[0] == 1, "LAN na de bouw")
				m._show(m._settings_box)
				m._show(m._menu_box)
	# een bouw die te lang duurt: het menu blijft bruikbaar en zegt het; later lukt het alsnog
	var menu = current_scene
	await _until(func(): return not Build.busy(), LIMIT)
	Build.slow_ms = 2500
	Build.limit_ms = 300
	menu._who._step(1)
	_watch.take()
	menu._start_game()
	await create_timer(0.9).timeout
	var here: bool = current_scene == menu and menu._veil == null and Build.busy()
	_expect(here, "te laat: menu staat er nog, knoppen weer open")
	if not here:
		print("LUS FOUT")
		quit(2)
		return
	_expect(menu.get_child(-1).get_child_count() == 1 and menu.get_child(-1).get_child(0).text.begins_with("Your character"), "melding in beeld")
	Build.slow_ms = 0
	Build.limit_ms = 8000
	menu._start_game()
	await _at(TABLE, "Start na een te trage bouw")
	current_scene.hud.menu_requested.emit()
	await _at(MENU, "laatste menu")
	# het menu verdwijnt met een bouw die nog loopt: de werkdraad loopt gewoon af en ruimt zichzelf op
	await _until(func(): return not Build.busy(), LIMIT)
	Build.slow_ms = 600
	current_scene._who._step(1)
	var empty := PackedScene.new()
	var n := Node.new()
	empty.pack(n)
	n.free()
	change_scene_to_packed(empty)
	_expect(await _until(func(): return not Build.busy(), LIMIT), "losse bouw opgeruimd")
	_errors("einde")
	for w in _times:
		print("%s: %d keer, gemiddeld %d ms, langste %d ms" % [w, _times[w].size(), _times[w].reduce(func(a, b): return a + b) / _times[w].size(), _times[w].max()])
	print("tijdens een bouw gestart: %d, langste beeld tijdens het wachten: %d ms, MetaHuman: %s" % [_during, _gap, Head.available()])
	_expect(_during >= rounds / 4, "vaak genoeg tijdens een bouw gestart")
	print("LUS %s\n  %s" % ["OK" if _bad.is_empty() else "FOUT", "\n  ".join(_bad)])
	quit(0 if _bad.is_empty() else 2)

func _at(path: String, what: String) -> void:
	var t0 := Time.get_ticks_msec()
	var ok := await _until(func(): return current_scene != null and current_scene.scene_file_path == path and current_scene.is_node_ready(), LIMIT)
	await process_frame
	var ms := Time.get_ticks_msec() - t0
	_expect(ok and ms < LIMIT, "%s: nieuwe scene binnen %d ms (was %d)" % [what, LIMIT, ms])
	if not _times.has(what):
		_times[what] = []
	_times[what].append(ms)
	_errors(what)
	if not ok:
		print("LUS FOUT blijft hangen: ", what)
		quit(2)

func _errors(what: String) -> void:
	var e := _watch.take()
	_expect(e.is_empty(), "%s: scriptfouten %s" % [what, " | ".join(e)])

func _until(f: Callable, ms: int) -> bool:
	var end := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < end:
		if f.call():
			return true
		await process_frame
	return false

func _expect(ok: bool, msg: String) -> void:
	if not ok:
		print("  FOUT ", msg)
		_bad.append(msg)
