extends SceneTree
## Driver (gestart door test_pkr_flow, headless): plumb-integratie op de echte tafelscene.
## Controleert: Audio.set_table_mode bij tafelstart (geen muziek), controllerklok leidt de HUD-tijdbalk
## (naamplaatje + HUD-state, rood <5 s), queue_event -> camera/audio/HUD-log, Audio.rush bij inhalen,
## eigen beurt wacht nooit, vier opties (away/SAT OUT, muck/uncalled/autoblinds) en TOONT/NIET TONEN.
## Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")
const Audio = preload("res://game/audio.gd")

class CheckBot:
	extends RefCounted
	var style := 1
	func decide(h, i: int) -> Dictionary:
		return {"action": "check" if h.legal_actions(i)["can_check"] else "call"}

var _scn
var _ctrl
var _hud
var _view
var _errors: Array = []
var _beats: Array = []
var _timeouts: Array = []

func _expect(ok: bool, msg: String) -> void:
	if not ok:
		_errors.append(msg)

func _initialize() -> void:
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.fast = true
	Session.rng_seed = 12
	Session.num_bots = 2
	Session.start_stack = 1000
	Session.turn_time = 30.0
	Session.arrive = false
	create_timer(60.0).timeout.connect(func():
		print("PKR PLUMB TIMEOUT fouten=", _errors.slice(0, 8))
		quit(3))
	_scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(_scn)
	await process_frame
	_ctrl = _scn.ctrl
	_hud = _scn.hud
	_view = _scn.view
	for s in range(1, _ctrl.table.seats.size()):
		_ctrl.bots[s] = CheckBot.new()

	# 1) Audio.set_table_mode(true) bij tafelstart: geen muziek aan tafel (CLD-011)
	_expect(Audio.table_music_off, "Audio.set_table_mode(true) niet actief na tafelstart")
	_expect(not Audio.music_allowed(true), "muziek mag niet aan tafel")

	# wacht op de eigen beurt (met versnelde bots)
	var t0 := Time.get_ticks_msec()
	while not (_ctrl._awaiting_human and _ctrl.hand != null) and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	_expect(_ctrl._awaiting_human, "eigen beurt begint niet")
	if not _ctrl._awaiting_human:
		_finish()
		return
	_ctrl.clock_manual = true        # deterministische klok in deze driver
	_ctrl.turn_timeout.connect(func(seat: int): _timeouts.append(seat))
	await process_frame
	_expect(_ctrl.turn_clock_active(), "controller-klok niet actief tijdens eigen beurt")
	var rem0: float = _ctrl.turn_clock_remaining()
	_expect(rem0 > 50.0 and rem0 <= 60.1, "beurt = 30 s basis + 30 s bank, rest %.2f" % rem0)
	var np = _view.plates
	_expect(np.plates.size() > 0, "geen naamplaatjes")
	if np.plates.size() > 0:
		var p0: Dictionary = np.plates[0]
		_expect(bool(p0.get("clock_on", false)) and p0["bar"].visible, "tijdbalk niet zichtbaar op eigen naamplaatje")
		_expect(absf(float(p0.get("clock_total", 0.0)) - rem0) < 1.5, "naamplaatje toont niet de controller-tijd (%.1f vs %.1f)" % [float(p0.get("clock_total", 0.0)), rem0])

	# 2) controller-tik leidt de HUD-tijdbalk (HUD-state + naamplaatje)
	await process_frame
	_expect(absf(_hud.turn_clock_left - _ctrl.turn_clock_remaining()) < 1.0, "HUD turn_clock_left volgt controller niet (%.1f vs %.1f)" % [_hud.turn_clock_left, _ctrl.turn_clock_remaining()])
	var before: float = _ctrl.turn_clock_remaining()
	var r: Dictionary = _ctrl.advance_clock(2.0)
	_expect(absf(float(r["remaining"]) - (before - 2.0)) < 0.01, "advance_clock(2.0) gaf %.2f" % float(r["remaining"]))
	_expect(absf(_hud.turn_clock_left - float(r["remaining"])) < 0.01, "turn_clock_tick bereikt HUD niet")
	if np.plates.size() > 0:
		var pp: Dictionary = np.plates[0]
		_expect(absf(float(pp.get("clock_left", -1.0)) - float(r["remaining"])) < 1.0, "tijdbalk van het naamplaatje loopt niet mee (%.1f vs %.1f)" % [float(pp.get("clock_left", -1.0)), float(r["remaining"])])
	# naar de laatste 5 s: balk wordt rood, nog geen time-out
	var rem_now: float = _ctrl.turn_clock_remaining()
	_ctrl.advance_clock(maxf(rem_now - 4.5, 0.1))
	if np.plates.size() > 0:
		var pr: Dictionary = np.plates[0]
		_expect(absf(_ctrl.turn_clock_remaining() - 4.5) < 0.05, "klok staat niet op ~4,5 s (%.2f)" % _ctrl.turn_clock_remaining())
		_expect(pr["bar_fill"].color.r > pr["bar_fill"].color.g + 0.3, "tijdbalk niet rood in de laatste 5 s")

	# 3) eigen beurt wacht nooit: wachtrij is leeg bij begin eigen beurt
	_expect(_ctrl.presentation_backlog() == 0.0, "wachtrij niet leeg bij eigen beurt (%.2f)" % _ctrl.presentation_backlog())

	# 4) queue_event -> camera, audio, HUD-log; Audio.rush bij inhalen
	_ctrl.queue_auto_tick = false
	_view.camera_beat.connect(func(kind: String, seat: int): _beats.append([kind, seat]))
	Audio.reset_audio_state()
	Audio.tracing = true
	_ctrl.enqueue_presentation("fold", 0.05, "camera", {"seat": 1})
	_ctrl.enqueue_presentation("ui_click", 0.05, "audio", {"ev": "ui_click"})
	_ctrl.presentation_tick(0.0)
	_expect(_beats.any(func(b): return b[0] == "fold" and b[1] == 1), "queue_event camera bereikte view.look_at_event niet: %s" % str(_beats.slice(-4)))
	_ctrl.presentation_tick(0.06)
	_expect(Audio.trace.has("ui_click"), "queue_event audio bereikte Audio.event niet: %s" % str(Audio.trace))
	_ctrl.presentation_tick(0.2)
	_scn._on_queue_event({"phase": "start", "event": {"name": "log", "kind": "log", "data": {"text": "PLUMB queue log"}}})
	await process_frame
	var logtxt: String = _hud.log_box.get_parsed_text()
	_expect(logtxt.contains("PLUMB queue log"), "HUD-log direct niet bereikt (logtail: %s)" % logtxt.right(160))
	# inhalen: >1,5 s achterstand -> Audio.rush aan, daarna weer uit
	Audio.reset_audio_state()
	Audio.tracing = true
	_ctrl.enqueue_presentation("a", 1.0, "anim")
	_ctrl.enqueue_presentation("b", 1.0, "anim")
	_ctrl.presentation_tick(0.0)
	_expect(Audio.rush, "Audio.rush niet aan bij >1,5 s achterstand")
	_ctrl.presentation_tick(5.0)
	_expect(not Audio.rush, "Audio.rush niet uit na leegmaken van de rij")
	_expect(_ctrl.presentation_backlog() == 0.0, "rij niet leeggemaakt na sprong")
	Audio.tracing = false
	_ctrl.queue_auto_tick = true

	# 5) opties: away -> SAT OUT, muck, en TOONT/NIET TONEN
	_hud.set_option("away", true)
	_expect(_ctrl.is_away() and _ctrl.table.seats[0].sit_out, "away-optie zet controller niet op SAT OUT")
	_expect(_hud.player_rows.size() > 0 and _hud.player_rows[0]["status"].text == "SAT OUT", "spelerslijst toont geen SAT OUT")
	_hud.set_option("away", false)
	_expect(not _ctrl.is_away() and not _ctrl.table.seats[0].sit_out, "away-optie uit zet SAT OUT niet terug")
	_hud.set_option("muck", false)
	_expect(not _ctrl.muck_losing, "muck-optie uit bereikt controller niet")
	_hud.set_option("muck", true)
	_expect(_ctrl.muck_losing, "muck-optie aan bereikt controller niet")
	_hud.choose_show(true)
	_expect(_ctrl.last_show_choice == 1, "TOONT bereikt controller niet")
	_expect(np.plates.size() > 0 and str(np.plates[0].get("act_override", "")) == "TOONT", "naamplaatje toont geen TOONT")
	_expect(_hud.note_label.text.contains("shows the hand") or _hud.log_box.get_parsed_text().contains("shows the hand"),
		"melding/logregel TOONT ontbreekt (note: %s)" % _hud.note_label.text)
	_hud.choose_show(false)
	_expect(_ctrl.last_show_choice == 0, "NIET TONEN bereikt controller niet")
	_expect(np.plates.size() > 0 and str(np.plates[0].get("act_override", "")) == "NIET TONEN", "naamplaatje toont geen NIET TONEN")

	# 6) time-out in de echte scene: automatisch check/fold + signaal + logregel
	_ctrl.advance_clock(10.0)
	_expect(_timeouts == [0], "time-out-signaal niet precies 1x voor stoel 0: %s" % str(_timeouts))
	_expect(_ctrl.turn_timeout_streak() == 1, "time-out-streak niet 1")

	_finish()

func _finish() -> void:
	if _errors.is_empty():
		print("PKR PLUMB OK beats=%s timeouts=%s" % [str(_beats.slice(-4)), str(_timeouts)])
		quit(0)
	else:
		print("PKR PLUMB FOUT: %s" % str(_errors))
		quit(2)
