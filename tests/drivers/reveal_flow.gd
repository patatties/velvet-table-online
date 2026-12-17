extends SceneTree
## Driver (wordt door test_seat_camera gestart, headless): log, straatnaam, handhint en pot lopen nooit voor op wat er op
## tafel te zien is. Kijkt elk frame naar de 3D-kaarten en -fiches zelf, los van TableView.revealed. Speelt handen met
## gebaren: normaal, een eigen fold (versneld) en een all-in (runout, showdown). Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")

const HANDS := 4
var _ctrl
var _view
var _hud
var _hands := 0
var _errors: Array = []
var _seen := {"bord": 0, "toont": 0, "fold": 0, "wint": 0, "eigen": 0, "hint": 0, "pot": 0}
var _paid := {}
var _log := ""
var _landed := {}

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.num_bots = 4
	Session.start_stack = 1000
	Session.rng_seed = 8
	Engine.max_fps = 60
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	if scn.ctrl == null:
		await process_frame
	_ctrl = scn.ctrl
	_view = scn.view
	_hud = scn.hud
	_ctrl.speed = 2.5        # vlot, maar nog met gebaren (AvatarDirector.gestures_on)
	_ctrl.after_fold = 1     # versneld
	_ctrl.hand_started.connect(func(_h):
		_hands += 1
		_paid.clear()
		_landed.clear())
	_ctrl.turn_started.connect(_on_turn)
	_view.win_chips.first_payout.connect(func(i): _paid[i] = true)
	_ctrl.hand_finished.connect(func(_r):
		if _hands >= HANDS:
			create_timer(3.0).timeout.connect(_finish))
	_ctrl.session_finished.connect(func(_s): _finish())
	create_timer(170.0).timeout.connect(func():
		print("REVEAL TIMEOUT ", _seen)
		quit(3))

func _on_turn(seat: int, is_human: bool, _secs: float) -> void:
	if not is_human:
		return
	await create_timer(0.1).timeout
	if _ctrl.hand == null or _ctrl.hand.is_over() or _ctrl.hand.current != seat:
		return
	var lg: Dictionary = _ctrl.hand.legal_actions(seat)
	var check: bool = lg["can_check"]
	if _hands == 2 and not check:
		_ctrl.submit_human({"action": "fold"})
	elif _hands == 4:
		_ctrl.submit_human({"action": "allin"})
	else:
		_ctrl.submit_human({"action": "check" if check else "call"})

func _fail(msg: String) -> void:
	if _errors.size() < 20:
		_errors.append("hand %d: %s" % [_hands, msg])

func _is_up(c) -> bool:
	return is_instance_valid(c) and c.card >= 0 and c.is_visible_in_tree() and c.global_transform.basis.y.y > 0.0

func _open_board() -> int:
	var n := 0
	for c in _view.board_cards:
		if _is_up(c):
			n += 1
	return n

func _process(_dt: float) -> bool:
	if _hud == null or _view == null or not is_instance_valid(_view) or _hands == 0:
		return false
	var open := _open_board()
	if _hud._board.size() > open:
		_fail("handhint rekent met %d bordkaarten, %d open" % [_hud._board.size(), open])
	elif open >= 3 and _hud.hint_label.text != "":
		_seen["hint"] += 1
	if _hud.hint_label.text != "" and open == 0:
		var own: Array = _view.seats[0]["cards"]
		_seen["eigen"] += 1
		for c in own:
			if is_instance_valid(c) and not c.visible:
				_fail("handhint terwijl de eigen kaarten nog niet gedeeld zijn")
	if _hud._hand_on:
		_check_pot()
	var t: String = _hud.log_box.get_parsed_text()
	if t.length() > _log.length():
		for l in t.substr(_log.length()).split("\n", false):
			_check_line(l, open)
		_log = t
	return false

## De getallen op het scherm horen bij dezelfde stand van de hand: pot + alle stacks = het tafel-totaal, ook
## terwijl fiches nog onderweg zijn (review VT-004). De pot loopt nooit voor op het model.
func _check_pot() -> void:
	var shown := int(str(_hud.pot_label.text).replace(",", "").replace(".", ""))
	_seen["pot"] += 1
	if shown > int(_ctrl.pot_display_total()):
		_fail("pot toont %d, verwerkt is %d" % [shown, int(_ctrl.pot_display_total())])
	var total := shown
	for i in _view.seats.size():
		total += int(_view.shown_stack(i))
	if total != int(_ctrl.expected_total):
		_fail("pot + stacks = %d, verwacht %d (pot %d)" % [total, int(_ctrl.expected_total), shown])

func _check_line(l: String, open: int) -> void:
	for s in [["Flop:", 3], ["Turn:", 4], ["River:", 5]]:
		if l.begins_with(s[0]):
			_seen["bord"] += 1
			if open < s[1]:
				_fail("'%s' met %d kaarten open" % [l, open])
			return
	for i in range(1, _view.seats.size()):
		if not (l.begins_with(_ctrl.seat_name(i) + " ") or l.begins_with(_ctrl.seat_name(i) + "'s ")):
			continue
		var cards: Array = _view.seats[i]["cards"]
		if l.contains(" folds"):
			_seen["fold"] += 1
			for k in cards.size():
				if is_instance_valid(cards[k]) and cards[k].visible and cards[k].position.distance_to(_view.seats[i]["card_pos"][k]) < 0.01:
					_fail("'%s' terwijl zijn kaarten er nog liggen" % l)
		elif l.contains(" shows "):
			_seen["toont"] += 1
			for c in cards:
				if not _is_up(c):
					_fail("'%s' met een dichte kaart" % l)
		elif l.contains(" wins ") or l.contains("uncalled bet"):
			_seen["wint"] += 1
			if not _paid.has(i):
				_fail("'%s' voordat de fiches bij hem zijn" % l)
		return

func _finish() -> void:
	var ok := _errors.is_empty()
	for k in _seen:
		ok = ok and _seen[k] > 0
	print("REVEAL %s handen=%d gezien=%s fouten=%d %s" % ["OK" if ok else "FOUT", _hands, str(_seen), _errors.size(), "\n  ".join(_errors.slice(0, 10))])
	quit(0 if ok else 2)
