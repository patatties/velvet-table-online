extends SceneTree
## Driver (wordt door test_autoplay gestart, headless): speelt de menselijke stoel via de echte HUD-knoppen
## (fold/call/raise-presets/all-in) tegen bots en controleert dat de fiches kloppen.
## Exitcode 0 = goed, 2 = fiches/flow fout, 3 = time-out.

const Session = preload("res://game/session.gd")

var _n := 0
var _ctrl
var _hud
var _hands_target := 8
var _done := false
var _pre_set := 0
var _pre_fired := 0
var _bot_turns := 0

func _initialize() -> void:
	Session.fast = true
	Session.rng_seed = 3
	Session.num_bots = 3
	Session.start_stack = 1000
	Session.test_mode = true
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	await process_frame
	_ctrl = scn.ctrl
	_hud = scn.hud
	_ctrl.turn_started.connect(_on_turn)
	_ctrl.session_finished.connect(_on_finished)
	_ctrl.hand_finished.connect(func(_r):
		if _ctrl.hands_played >= _hands_target and not _done:
			_ctrl.max_hands = _ctrl.hands_played)
	create_timer(90.0).timeout.connect(func():
		print("HUMANFLOW TIMEOUT")
		quit(3))

func _on_turn(_seat: int, is_human: bool, _secs: float) -> void:
	if not is_human:
		# af en toe een voor-actie kiezen via de echte knoppen terwijl een bot aan de beurt is
		_bot_turns += 1
		if _bot_turns % 3 == 0 and _hud.pre_panel.visible and _hud.pre.mode == 0:
			var modes: Array = _hud.pre_buttons.keys()
			var b: Button = _hud.pre_buttons[modes[(_bot_turns / 3) % modes.size()]]
			if b.visible:
				_hud.guard.until_ms = 0      # een speler die even gewacht heeft (de HUD negeert klikken kort na een paneelwissel)
				b.pressed.emit()
				_pre_set += 1
		return
	if _hud.pre.mode != 0 and not _hud.pre.decide(_hud._lg).is_empty():
		_pre_fired += 1      # de HUD verstuurt de voor-actie zelf (normale actie via submit_human)
		return
	await process_frame
	_hud.guard.until_ms = 0      # een speler die even gewacht heeft
	_n += 1
	var k := _n % 13
	if k == 12 and not _hud.btn_allin.disabled:
		_hud._on_allin()
	elif k % 4 == 0 and k != 12:
		_hud._on_fold()
	elif k % 4 == 2 and not _hud.btn_raise.disabled:
		_hud._preset(0.5 if k < 5 else 1.0)
		_hud._on_raise()
	else:
		_hud._on_call()

func _on_finished(summary: Dictionary) -> void:
	_done = true
	var ok: bool = summary["ok"] and summary["hands"] >= 1
	ok = ok and _pre_fired > 0
	print("HUMANFLOW %s beurten=%d voor-acties gekozen=%d uitgevoerd=%d samenvatting=%s" % ["OK" if ok else "FOUT", _n, _pre_set, _pre_fired, JSON.stringify(summary)])
	quit(0 if ok else 2)
