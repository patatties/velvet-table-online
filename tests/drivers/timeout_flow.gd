extends SceneTree
## Driver (wordt door test_autoplay gestart, headless): de mens doet nooit iets, zodat elke beurt op tijd afloopt
## ("Time is up"). Controleert dat een fold door tijdsoverschrijding in de HUD hetzelfde is als een gewone fold
## (kaarten gedimd, geen handnaam) en dat er bij de showdown/uitbetaling geen 3D-inzetlabels meer staan.
## Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")

var _ctrl
var _hud
var _view
var _timeout_folds := 0
var _errors: Array = []
var _checked_labels := 0

func _initialize() -> void:
	Session.fast = true
	Session.rng_seed = 5
	Session.num_bots = 3
	Session.start_stack = 1000
	Session.test_mode = true
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	await process_frame
	_ctrl = scn.ctrl
	_hud = scn.hud
	_view = scn.view
	_ctrl.turn_time = 0.25
	_ctrl.turn_clock.bank = 0.0      # PKR: alleen de korte basisbeurt testen, zonder tijdbank
	_ctrl.max_hands = 6
	_ctrl.action_taken.connect(_on_action)
	_ctrl.showdown.connect(func(_h): _check_labels("showdown"))
	_ctrl.hand_finished.connect(func(_r): _check_labels("uitbetaling"))
	_ctrl.session_finished.connect(_on_finished)
	create_timer(90.0).timeout.connect(func():
		print("TIMEOUTFLOW TIMEOUT")
		quit(3))

func _on_action(seat: int, entry: Dictionary) -> void:
	if seat != _ctrl.human_seat or entry.get("t", "") != "fold":
		return
	_timeout_folds += 1
	if not _hud.is_folded():
		_errors.append("fold door tijd niet als fold in de HUD")
	if _hud.hint_label.text != "":
		_errors.append("handhint na fold: '%s'" % _hud.hint_label.text)
	for c in _hud._preview_cards:
		if c.modulate != _hud.FOLD_DIM:
			_errors.append("eigen kaart niet gedimd na fold door tijd")
	# ook na een volgende bordkaart blijft de hint leeg
	_ctrl.board_dealt.connect(func(_p, _c):
		if _hud.is_folded() and _hud.hint_label.text != "":
			_errors.append("handhint terug na bordkaart"), CONNECT_ONE_SHOT)

func _check_labels(moment: String) -> void:
	for i in _view.seats.size():
		var bs = _view.seats[i]["bet"]
		_checked_labels += 1
		if bs._label.visible:
			_errors.append("%s: inzetlabel '%s' staat nog bij stoel %d" % [moment, bs._label.text, i])

func _on_finished(summary: Dictionary) -> void:
	var ok: bool = summary["ok"] and _timeout_folds > 0 and _checked_labels > 0 and _errors.is_empty()
	print("TIMEOUTFLOW %s folds_door_tijd=%d labels_gecontroleerd=%d fouten=%s" % ["OK" if ok else "FOUT", _timeout_folds, _checked_labels, str(_errors.slice(0, 5))])
	quit(0 if ok else 2)
