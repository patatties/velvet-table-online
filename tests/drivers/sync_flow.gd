extends SceneTree
## Driver (gestart door test_table_sync, headless): speelt de echte tafel met de menselijke stoel en kijkt elk frame
## naar de afspraken uit review hoofdstuk 1:
##   VT-001/003: staat de beurt er ("Your turn"/"X to act"), dan kloppen pot + stacks met het tafel-totaal en zijn de
##               blinds/actie waarop de beurt volgt al op tafel.
##   VT-002:     de eigen beurt komt pas als beide eigen kaarten gedeeld zijn.
##   VT-004:     pot + alle stacks = 4000 op elk frame (ook terwijl fiches naar hun plek gaan).
##   VT-005:     de beurt gaat pas in nadat alle bordkaarten van de straat open liggen.
## Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")

var _ctrl
var _view
var _hud
var _hands := 0
var _target := 2
var _errors: Array = []
var _frames := 0
var _log_len := 0
var _turn_seen := false

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.num_bots = 3
	Session.start_stack = 1000
	Session.rng_seed = 8
	Engine.max_fps = 60
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	await process_frame
	_ctrl = scn.ctrl
	_view = scn.view
	_hud = scn.hud
	_ctrl.speed = 2.0
	_ctrl.turn_time = 30.0
	_ctrl.hand_pause = 2.0
	_ctrl.hand_started.connect(func(_h):
		_hands += 1
		if _hands >= _target:
			_ctrl.max_hands = _hands)
	_ctrl.turn_started.connect(_on_turn)
	_ctrl.session_finished.connect(_finish)
	create_timer(180.0).timeout.connect(func():
		_fail("time-out na %d handen" % _hands)
		_finish())

func _fail(msg: String) -> void:
	if _errors.size() < 12:
		_errors.append("hand %d: %s" % [_hands, msg])

func _on_turn(seat: int, is_human: bool, _secs: float) -> void:
	_turn_seen = true
	if _view.reveal_busy():
		_fail("beurt vrijgegeven terwijl de tafel nog niet bij is (pot %s, eigen kaarten %d/%d, bord %d/%d)" % [
			_hud.pot_label.text, _view.own_dealt, _view.own_expected, _view.board_open, _view.board_expected])
	if is_human:
		_play(seat)
	else:
		return

func _play(seat: int) -> void:
	await create_timer(0.25).timeout
	if _ctrl.hand == null or _ctrl.hand.is_over() or _ctrl.hand.current != seat or not _ctrl._awaiting_human:
		return
	var lg: Dictionary = _ctrl.hand.legal_actions(seat)
	var act := {"action": "check" if lg["can_check"] else "call"}
	if _ctrl.hand.board.is_empty() and lg["can_raise"] and _ctrl.hands_played % 2 == 1:
		act = {"action": "raise", "amount": int(lg["min_raise_to"])}
	_ctrl.submit_human(act)

func _process(_dt: float) -> bool:
	if _hud == null or _view == null or not is_instance_valid(_view) or _hands == 0 or _hud._hand_on == false:
		return false
	_frames += 1
	var pot := int(str(_hud.pot_label.text).replace(",", "").replace(".", "").to_int())
	var total := pot
	for i in _view.seats.size():
		total += int(_view.shown_stack(i))
	if total != int(_ctrl.expected_total):
		_fail("pot + stacks = %d, verwacht %d (pot %d, stacks %s)" % [total, int(_ctrl.expected_total), pot, str(_stacks())])
	var turn := str(_hud.turn_label.text)
	if turn != "":
		if _ctrl._awaiting_human and _view.own_dealt < _view.own_expected:
			_fail("eigen beurt met %d van %d eigen kaarten" % [_view.own_dealt, _view.own_expected])
		if _view.board_open < _view.board_expected:
			_fail("'%s' terwijl het bord nog niet open is (%d van %d kaarten)" % [turn, _view.board_open, _view.board_expected])
	# de blindregels horen pas te verschijnen als beide blinds op tafel liggen (pot 15, stacks verlaagd)
	var t: String = _hud.log_box.get_parsed_text()
	if t.length() > _log_len:
		var fresh := t.substr(_log_len)
		if fresh.contains("posts the small blind"):
			var st := _stacks()
			if pot != int(_ctrl.small_blind) + int(_ctrl.big_blind):
				_fail("blinds in het log bij pot %d" % pot)
			var blinds_ok := 0
			for i in st.size():
				if int(_ctrl.disp_stack[i]) < int(_ctrl.hand.start_stacks[i]):
					blinds_ok += 1
			if blinds_ok < 2:
				_fail("blinds in het log met nog maar %d verlaagde stacks (%s)" % [blinds_ok, str(st)])
		_log_len = t.length()
	return false

func _stacks() -> Array:
	var out: Array = []
	for i in _view.seats.size():
		out.append(int(_view.shown_stack(i)))
	return out

func _finish(_summary = null) -> void:
	var ok := _errors.is_empty() and _turn_seen and _hands >= _target
	print("SYNC %s handen=%d frames=%d fouten=%d %s" % ["OK" if ok else "FOUT", _hands, _frames, _errors.size(), "\n  ".join(_errors.slice(0, 8))])
	quit(0 if ok else 2)
