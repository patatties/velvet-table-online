extends SceneTree
## Driver (gestart door test_never_block, headless): de mens wordt nooit geblokkeerd.
## De presentatie is hier altijd "bezig" (alsof er een stem blijft praten): tussen bots wacht het spel daarop (tot de
## bovengrens), maar is de mens aan de beurt, dan komt zijn beurt meteen. Daarna: na een fold versneld afspelen
## (fast-forward, ook de uitbetaling), "Skip to next hand" via de HUD-knop, en in de volgende hand weer het gewone tempo.
## Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")
const Pacing = preload("res://core/pacing.gd")

const SPEED := 3.5

var _ctrl
var _view
var _hud
var _last_ev := 0          # ms van de laatste handeling/bordkaart op het scherm
var _last_reveal_ms := 0   # ms waarop de tafel voor het laatst bij was (TableView.reveal_busy werd false)
var _was_busy := false
var _last_act_ms := 0
var _last_act_seat := -1
var _human_gaps: Array = []
var _bot_gaps: Array = []
var _errors: Array = []
var _ff_hand_ms := -1      # duur van de rest van de hand na een fold met fast-forward
var _skip_hand_ms := -1
var _fold_at := 0
var _fold_mode := ""       # "ff", "skip" of "vrij" (zelf te duur gevonden) in de hand waarin de mens foldt
var _skip_pressed := false
var _panel_seen := false

func _initialize() -> void:
	Session.rng_seed = 9
	Session.num_bots = 3
	Session.start_stack = 1000
	Session.test_mode = true
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	await process_frame
	_ctrl = scn.ctrl
	_view = scn.view
	_hud = scn.hud
	# echt tempo (wachten op de presentatie), alleen sneller; de presentatie is altijd bezig
	_ctrl.speed = SPEED
	_ctrl.wait_for_presentation = true
	_ctrl.presentation_busy = func(): return true
	_ctrl.after_fold = Pacing.AfterFold.FAST_FORWARD
	_ctrl.max_hands = 4
	_ctrl.action_taken.connect(_on_action)
	_ctrl.board_dealt.connect(func(_p, _c): _last_ev = Time.get_ticks_msec())
	_ctrl.turn_started.connect(_on_turn)
	_ctrl.fast_forward_changed.connect(_on_ff)
	_ctrl.hand_finished.connect(_on_hand_finished)
	_ctrl.hand_started.connect(_on_hand_started)
	_ctrl.session_finished.connect(_on_finished)
	create_timer(150.0).timeout.connect(func():
		print("NOBLOCK TIMEOUT ", _errors)
		quit(3))

## Tussen twee bot-handelingen (zonder bordkaarten ertussen) wacht het spel op de "stem" van de vorige (tot de grens).
func _on_action(seat: int, e: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	if seat != 0 and _last_act_seat > 0 and _last_ev == _last_act_ms and _ctrl.ff_mult == 1.0 and not str(e["t"]).begins_with("post_"):
		_bot_gaps.append((now - _last_act_ms) / 1000.0)
	_last_ev = now
	_last_act_ms = now
	_last_act_seat = seat

## De tafel mag even nodig hebben om de vorige actie/bordkaarten te tonen (reveal_busy); de beurt mag pas komen als
## dat klaar is (review VT-001/002/005) en daarna meteen, zonder op stem of gebaar te wachten.
func _process(_dt: float) -> bool:
	if _view != null and is_instance_valid(_view):
		var b: bool = _view.reveal_busy()
		if _was_busy and not b:
			_last_reveal_ms = Time.get_ticks_msec()
		_was_busy = b
	return false

func _on_turn(seat: int, is_human: bool, _secs: float) -> void:
	if _view.reveal_busy():
		_errors.append("beurt terwijl de tafel nog niet bij is (pot/kaarten niet klaar)")
	var anchor: int = maxi(_last_ev, _last_reveal_ms)
	var gap := (Time.get_ticks_msec() - anchor) / 1000.0
	if not is_human:
		return
	_human_gaps.append(gap)
	if _ctrl.ff_mult != 1.0:
		_errors.append("mens aan de beurt terwijl de weergave nog versneld is")
	await process_frame
	if not _hud.action_panel.visible:
		_errors.append("actiepaneel niet zichtbaar bij de eigen beurt")
	_hud.guard.until_ms = 0      # een speler die even gewacht heeft (de HUD negeert klikken kort na een paneelwissel)
	var lg: Dictionary = _ctrl.hand.legal_actions(seat)
	match _ctrl.hands_played:
		2:
			_fold_mode = "ff"
			_fold("fold met fast-forward")
		3:
			_fold_mode = "skip"
			_fold("fold, dan doorspoelen")
		_:
			if lg["can_check"]:
				_hud._on_call()
			elif lg["call_amount"] <= 60:
				_hud._on_call()
			else:
				_fold_mode = "vrij"        # te duur: een gewone fold, ook dan loopt de rest versneld
				_hud._on_fold()

func _fold(_why: String) -> void:
	_fold_at = Time.get_ticks_msec()
	_hud.guard.until_ms = 0
	_hud._on_fold()

func _on_ff(mult: float) -> void:
	if mult <= 1.0:
		return
	if _fold_mode == "ff" and not is_equal_approx(mult, Pacing.FF_SPEED):
		_errors.append("fast-forward: x%.1f in plaats van x%.1f" % [mult, Pacing.FF_SPEED])
	if _fold_mode == "skip" and not _skip_pressed:
		# eerst fast-forward (instelling), dan via de HUD-knop doorspoelen
		await process_frame
		if not (_hud.ff_panel.visible and _hud.btn_skip.visible):
			_errors.append("na een fold: paneel met 'Skip to next hand' niet zichtbaar")
		else:
			_panel_seen = true
		_skip_pressed = true
		_hud.btn_skip.pressed.emit()
		if not is_equal_approx(_ctrl.ff_mult, Pacing.SKIP_SPEED):
			_errors.append("skip: x%.1f in plaats van x%.1f" % [_ctrl.ff_mult, Pacing.SKIP_SPEED])

func _on_hand_finished(_r: Dictionary) -> void:
	var folded_mode := _fold_mode
	if _fold_at > 0:
		var ms := Time.get_ticks_msec() - _fold_at
		if _fold_mode == "ff":
			_ff_hand_ms = ms
		elif _fold_mode == "skip":
			_skip_hand_ms = ms
		_fold_at = 0
	_fold_mode = ""
	# na een eigen fold loopt ook de uitbetaling (WinChips) nog versneld; anders de uitslag in het gewone tempo
	if folded_mode != "" and _ctrl.ff_mult <= 1.0:
		_errors.append("uitbetaling na een fold niet versneld")
	elif folded_mode == "" and _ctrl.ff_mult != 1.0:
		_errors.append("uitslag niet in het gewone tempo")

## De volgende hand begint altijd weer in het gewone tempo (ook na een versnelde uitbetaling).
func _on_hand_started(_h) -> void:
	if _ctrl.ff_mult != 1.0:
		_errors.append("nieuwe hand niet in het gewone tempo (x%.1f)" % _ctrl.ff_mult)

func _on_finished(summary: Dictionary) -> void:
	var max_h := 0.0
	for g in _human_gaps:
		max_h = maxf(max_h, g)
	var min_b := 99.0
	for g in _bot_gaps:
		min_b = minf(min_b, g)
	# Pacing: human_next_pause/human_board_pause gedeeld door SPEED, plus een paar frames speling
	var limit := (Pacing.human_board_pause(3) + 0.5) / SPEED + 0.25
	if _human_gaps.is_empty() or max_h > limit:
		_errors.append("eigen beurt kwam te laat: max %.2f s (grens %.2f)" % [max_h, limit])
	# (tempo2: een snelle bot-fold na een check duurt ~1,3-2 s: stilstand 0,65 + denktijd >= 0,5; zonder wachten zou het ~0,2 s zijn)
	if _bot_gaps.is_empty() or min_b < 1.4:
		_errors.append("tussen bots werd niet op de presentatie gewacht (min %.2f s)" % min_b)
	if _ff_hand_ms < 0 or _skip_hand_ms < 0:
		_errors.append("fold-handen niet gemeten (ff %d ms, skip %d ms)" % [_ff_hand_ms, _skip_hand_ms])
	if not _panel_seen:
		_errors.append("skip-knop niet gezien")
	var ok: bool = summary.get("ok", false) and _errors.is_empty()
	print("NOBLOCK %s mens-gaps=%s bot-gaps(min)=%.2f ff-rest=%d ms skip-rest=%d ms fouten=%s samenvatting=%s" % [
		"OK" if ok else "FOUT", str(_human_gaps), min_b, _ff_hand_ms, _skip_hand_ms, str(_errors), JSON.stringify(summary)])
	quit(0 if ok else 2)
