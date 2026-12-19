extends SceneTree
## Driver (gestart door test_pkr_flow, headless): doorlopende tafel met gesimuleerde klok.
## De mens doet niets: eerste time-out = automatisch check (als kan) of fold; tweede time-out op rij = Away/SAT OUT;
## daarna wordt de mens overgeslagen en eindigt de sessie (met 1 bot zijn er geen 2 actieve spelers meer).
## Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")
const Audio = preload("res://game/audio.gd")

var _ctrl
var _errors: Array = []
var _timeouts: Array = []
var _log_lines: Array = []
var _away_events: Array = []
var _clock_ticks: Array = []
var _human_turns := 0
var _handled_token := -1
var _done := false
var _t0 := 0

func _initialize() -> void:
	Session.rng_seed = 7
	Session.test_mode = true
	Session.turn_time = 20.0
	_t0 = Time.get_ticks_msec()
	Audio.reset_audio_state()
	Audio.tracing = true
	_ctrl = load("res://game/table_controller.gd").new()
	_ctrl.num_bots = 1
	_ctrl.rng_seed = 7
	_ctrl.speed = 80.0                 # botpauzes versneld; de klok is handmatig
	_ctrl.wait_for_presentation = false
	_ctrl.clock_manual = true          # geen echte wachttijd: wij zetten de klok per beurt in stappen vooruit
	_ctrl.queue_auto_tick = false
	_ctrl.hand_pause = 0.05
	_ctrl.max_hands = 6
	root.add_child(_ctrl)
	await process_frame
	_ctrl.setup()
	if not is_equal_approx(_ctrl.turn_time, 20.0):
		_errors.append("turn_time niet 20")
	if _ctrl.turn_clock_bank() != 30.0:
		_errors.append("tijdbank start niet op 30")
	_ctrl.turn_timeout.connect(func(seat): _timeouts.append(seat))
	_ctrl.away_changed.connect(func(seat, flag): _away_events.append([seat, flag]))
	_ctrl.turn_clock_tick.connect(func(seat, remaining, bank): _clock_ticks.append([seat, remaining, bank]))
	_ctrl.log_line.connect(func(t): _log_lines.append(t))
	_ctrl.turn_started.connect(_on_turn_started)
	_ctrl.session_finished.connect(_on_finished)
	_ctrl.start()
	while not _done and Time.get_ticks_msec() - _t0 < 18000:
		await process_frame
		step_clock()
	if not _done:
		print("PKR FLOW TIMEOUT turns=%d timeouts=%s away=%s err=%s" % [_human_turns, str(_timeouts), str(_away_events), str(_errors)])
		quit(3)

func step_clock() -> void:
	if _ctrl == null or not is_instance_valid(_ctrl):
		return
	if _ctrl._awaiting_human and _ctrl._turn_token != _handled_token:
		_handled_token = _ctrl._turn_token
		# de mens doet niets: laat de beurtklok in één keer doorlopen (basis 20 + bank 30 = 50 s)
		var total: float = _ctrl.turn_clock_remaining()
		if absf(total - 50.0) > 0.01 and _human_turns == 1:
			_errors.append("eerste beurt niet 20 + 30 = 50 s (%.1f)" % total)
		var r: Dictionary = _ctrl.advance_clock(total + 0.1)
		if not r.get("timed_out", false):
			_errors.append("time-out na totale beurt verwacht")
		if r.get("cues", []).size() != 5:
			_errors.append("waarschuwing + 4 tikken verwacht, kreeg %d" % r.get("cues", []).size())

func _on_turn_started(seat: int, is_human: bool, secs: float) -> void:
	if not is_human:
		return
	_human_turns += 1
	if secs != 0.0:
		_errors.append("lokale menselijke beurt moet de klok aan de controller laten (secs=0), kreeg %.1f" % secs)

func _on_finished(summary: Dictionary) -> void:
	_done = true
	if _ctor_failed():
		return
	if _human_turns != 2:
		_errors.append("verwacht 2 menselijke beurten (twee time-outs), kreeg %d" % _human_turns)
	if _timeouts.size() < 2:
		_errors.append("verwacht 2 time-out-signalen, kreeg %s" % str(_timeouts))
	if _away_events != [[0, true]]:
		_errors.append("verwacht away_changed [0, true], kreeg %s" % str(_away_events))
	var saw_check := false
	var saw_fold := false
	for t in _log_lines:
		if str(t).contains("Time is up: automatic check"):
			saw_check = true
		if str(t).contains("Time is up: automatic fold"):
			saw_fold = true
		if str(t).contains("sitting out after repeated time-outs"):
			pass
	if not (saw_check or saw_fold):
		_errors.append("geen time-outlogregel (check/fold) gezien")
	var saw_out := false
	for t in _log_lines:
		if str(t).contains("sitting out after repeated time-outs"):
			saw_out = true
	if not saw_out:
		_errors.append("geen logregel voor automatisch SAT OUT")
	if not _ctrl.is_away(0):
		_errors.append("is_away(0) niet waar na twee time-outs")
	if summary.get("reason", "") != "sat_out":
		_errors.append("sessie reden niet sat_out maar %s" % str(summary.get("reason", "")))
	# tikken zijn echt in Audio beland (headless trace)
	var warns := Audio.trace.count("time_warn")
	var ticks := Audio.trace.count("time_tick")
	if warns < 2 or ticks < 8:
		_errors.append("klok-tikken niet in Audio-trace (warn=%d tick=%d)" % [warns, ticks])
	if _clock_ticks.is_empty():
		_errors.append("turn_clock_tick nooit gemeld")
	Audio.tracing = false
	Audio.reset_audio_state()
	if _errors.is_empty():
		print("PKR FLOW OK: turns=%d timeouts=%s away=%s reason=%s warn=%d tick=%d" % [_human_turns, str(_timeouts), str(_away_events), str(summary.get("reason", "")), warns, ticks])
		quit(0)
	else:
		print("PKR FLOW FAIL: ", _errors)
		quit(2)

func _ctor_failed() -> bool:
	return false
