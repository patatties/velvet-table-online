extends SceneTree
## Testdriver stemmen: speelt handen op gewoon tempo (Normal, wacht op stem en gebaar) als mens, headless en gedempt, en logt
## met milliseconde-tijden welke stemclips echt starten (per stoel en dealer), de Audio.trace-gebeurtenissen en spelgebeurtenissen.
## godot --headless --path <project> --script tests/drivers/voice_flow.gd -- <prefix> <handen> <seed> <bots> <dealer_mode> <uitvoermap|-> [stack] [passive|allin|play] [after_fold]
## Drukt aan het eind VOICEFLOW-regels af: ontbrekende bordkaarten, verkeerde kaarten, te vroeg afgebroken clips,
## straten waarvan de dealer nog niet klaar was toen de volgende kwam. Met een uitvoermap ook een jsonl-log.
const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const Audio = preload("res://game/audio.gd")
const Voice = preload("res://game/voice.gd")

var _prefix := "run"
var _hands := 20
var _dir := ""
var _ctrl
var _view
var _vo
var _out: FileAccess
var _t0 := 0
var _hand_no := 0
var _trace_n := 0
var _prev_stream := {}
var _prev_playing := {}
var _rng := RandomNumberGenerator.new()
var _decisions := 0
var _rev := {}

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_prefix = a[0]
	_hands = int(a[1])
	Session.rng_seed = int(a[2])
	Session.num_bots = int(a[3])
	var dm := int(a[4])
	_dir = a[5]
	if a.size() > 6:
		Session.start_stack = int(a[6])
	passive = a.size() > 7 and a[7] == "passive"
	allin_always = a.size() > 7 and a[7] == "allin"
	if a.size() > 8:
		Session.after_fold = int(a[8])
	_rng.seed = Session.rng_seed + 7
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.voice_test = true
	Session.window_size = Vector2i(1280, 720)
	Settings.load_settings()
	Settings.dealer_mode = dm            # alleen in het geheugen, niet bewaard
	Settings.apply_test_mode(true)
	Audio.tracing = true
	if _dir != "-":
		_out = FileAccess.open("%s/run_%s.jsonl" % [_dir, _prefix], FileAccess.WRITE)
	create_timer(70.0 * _hands + 300.0).timeout.connect(func():
		print("PLAY TIMEOUT")
		_log({"k": "timeout"})
		quit(3))
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	await process_frame
	_ctrl = scn.ctrl
	_view = scn.view
	_vo = _view.voices
	_ctrl.max_hands = _hands
	if allin_always:
		for s in _ctrl.bots:
			_ctrl.bots[s] = Payer.new()      # een gewone bot foldt op een blinde all-in; hier is de runout nodig
	_ctrl.hand_started.connect(func(_h):
		_hand_no += 1
		_log({"k": "hand", "n": _hand_no}))
	_ctrl.turn_started.connect(_on_turn)
	_ctrl.action_taken.connect(func(seat, e): _log({"k": "act", "seat": seat, "e": e}))
	_ctrl.board_dealt.connect(func(phase, cards):
		var names: Array = []
		for c in cards:
			names.append(Voice.card_line(int(c)))
		_log({"k": "board", "phase": phase, "cards": names, "n_board": _ctrl.hand.board.size() if _ctrl.hand != null else -1,
			"board_all": _ctrl.hand.board.map(func(c): return Voice.card_line(int(c))) if _ctrl.hand != null else []}))
	_ctrl.showdown.connect(func(h): _log({"k": "showdown", "seats": h.keys()}))
	_ctrl.hand_finished.connect(func(r): _log({"k": "result", "payouts": r.get("payouts", []), "showdown": r.get("showdown", false)}))
	_ctrl.session_finished.connect(func(_s):
		_log({"k": "session_end", "hands": _hand_no})
		if _out != null:
			_out.flush()
		_summary()
		quit(0))
	_log({"k": "start", "voices": _vo.voices, "dealer_mode": Settings.dealer_mode, "voice_mode": Settings.voice_mode,
		"dealer_model": _view.dealer.model, "dealer_id": load("res://game/avatar/rocketbox_catalog.gd").entry(_view.dealer.model).get("id", "?"), "dealer_frame": load("res://game/avatar/rocketbox_catalog.gd").entry(_view.dealer.model).get("frame", "?"), "seat_models": range(_view.seats.size()).map(func(i): return int(_ctrl.seat_appearance(i).model)), "seat_frames": range(_view.seats.size()).map(func(i): return str(_ctrl.seat_appearance(i).frame)), "tempo": Settings.tempo_index, "bots": Session.num_bots, "seed": Session.rng_seed, "force": _vo.force,
		"names": range(_view.seats.size()).map(func(i): return _ctrl.seat_name(i))})
	_t0 = Time.get_ticks_usec()

func _ms() -> float:
	return (Time.get_ticks_usec() - _t0) / 1000.0

func _log(d: Dictionary) -> void:
	d["t"] = snappedf(_ms(), 0.1)
	d["h"] = _hand_no
	if _out != null:
		_out.store_line(JSON.stringify(d))
	match d["k"]:
		"clip":
			if _open.has(d["who"]):
				var o: Dictionary = _open[d["who"]]
				o["end"] = minf(o["end"], d["t"])
			var c := {"who": d["who"], "key": str(d["key"]).get_slice("/", 1), "start": d["t"], "end": d["t"] + float(d["len"]) * 1000.0, "len": float(d["len"]) * 1000.0, "h": d["h"]}
			_open[d["who"]] = c
			_clips.append(c)
		"clip_end":
			if _open.has(d["who"]):
				_open[d["who"]]["end"] = minf(_open[d["who"]]["end"], d["t"])
				_open.erase(d["who"])
		"board":
			_boards.append(d.duplicate())
		"showdown":
			_shows.append(d.duplicate())
		"result":
			_results.append(d.duplicate())

var _shows: Array = []

func _summary() -> void:
	var hands := {}
	for b in _boards:
		hands[b["h"]] = true
	var boards_total := 0
	var missing := 0
	var wrong := 0
	var runouts := 0
	var streets_unfinished := 0
	for h in hands:
		var bs: Array = _boards.filter(func(b): return b["h"] == h)
		var final: Array = bs[bs.size() - 1]["board_all"]
		boards_total += final.size()
		var spoken: Array = _clips.filter(func(c): return c["who"] == "dealer" and c["h"] == h and str(c["key"]).begins_with("c_"))
		var names: Array = spoken.map(func(c): return c["key"])
		missing += maxi(final.size() - names.size(), 0)
		var pos := -1
		for nme in names:
			var i := final.find(nme)
			if i < 0 or i <= pos:
				wrong += 1
			else:
				pos = i
		# runout: de handen liggen al open terwijl het bord nog komt (core/runout.gd)
		if _shows.any(func(s): return s["h"] == h and s["t"] < bs[bs.size() - 1]["t"]):
			runouts += 1
		# elke straat: de dealer is klaar (kop + alle kaarten) voordat de volgende komt
		for k in bs.size():
			var t0: float = bs[k]["t"]
			var t1: float = bs[k + 1]["t"] if k + 1 < bs.size() else 1e18
			var want: int = bs[k]["cards"].size()
			var got: Array = _clips.filter(func(c): return c["who"] == "dealer" and c["h"] == h and c["start"] >= t0 and c["start"] < t1 and str(c["key"]).begins_with("c_"))
			var unfinished: bool = got.size() < want
			for c in got:
				if c["end"] < c["start"] + c["len"] - 100.0:
					unfinished = true
			if unfinished and k + 1 < bs.size():
				streets_unfinished += 1
	var cut := 0
	for c in _clips:
		if c["end"] < c["start"] + c["len"] - 100.0:
			cut += 1
	print("VOICEFLOW handen=%d borden=%d bordkaarten=%d ontbrekend=%d verkeerd=%d runouts=%d straten_onaf=%d clips=%d afgekapt=%d" % [
		_results.size(), hands.size(), boards_total, missing, wrong, runouts, streets_unfinished, _clips.size(), cut])

func _key_of(s) -> String:
	if _rev.size() != Voice._cache.size():
		_rev.clear()
		for k in Voice._cache:
			if Voice._cache[k] != null:
				_rev[Voice._cache[k].get_instance_id()] = k
	return str(_rev.get(s.get_instance_id(), "?"))

func _process(_dt: float) -> bool:
	if _vo == null or _t0 == 0:
		return false
	for i in _vo._players.size():
		_poll(_vo._players[i], "s%d" % i, i)
	_poll(_vo._dealer, "dealer", -1)
	while _trace_n < Audio.trace.size():
		_log({"k": "sfx", "ev": Audio.trace[_trace_n]})
		_trace_n += 1
	return false

func _poll(p, name: String, seat: int) -> void:
	var playing: bool = p.playing
	var st = p.stream
	var sid: int = st.get_instance_id() if st != null else 0
	var was: bool = _prev_playing.get(name, false)
	if playing and (not was or sid != _prev_stream.get(name, 0)):
		_log({"k": "clip", "who": name, "seat": seat, "key": _key_of(st), "len": snappedf(st.get_length(), 0.001),
			"talking": _vo.is_talking(seat) if seat >= 0 else _vo.dealer_talking()})
	elif was and not playing:
		_log({"k": "clip_end", "who": name})
	_prev_playing[name] = playing
	_prev_stream[name] = sid

func _on_turn(seat: int, is_human: bool, _secs: float) -> void:
	if not is_human:
		return
	await create_timer(_rng.randf_range(0.8, 2.0)).timeout
	if _ctrl.hand == null or _ctrl.hand.is_over() or _ctrl.hand.current != seat:
		return
	_decisions += 1
	var lg: Dictionary = _ctrl.hand.legal_actions(seat)
	var r := _rng.randf()
	var choice := {}
	if allin_always and (lg["can_raise"] or lg["can_call"]):
		_ctrl.submit_human({"action": "allin"})
		return
	if passive:
		if lg["can_check"]:
			choice = {"action": "check"}
		elif lg["call_amount"] <= _ctrl.big_blind * 8:
			choice = {"action": "call"}
		else:
			choice = {"action": "fold"}
		_ctrl.submit_human(choice)
		return
	if r < 0.04 and (lg["can_raise"] or lg["can_call"]):
		choice = {"action": "allin"}
	elif lg["can_check"]:
		choice = {"action": "check"}
		if r < 0.30 and lg.get("can_raise", false):
			choice = {"action": lg["kind"], "amount": lg["min_raise_to"]}
	elif r < 0.45 and lg.get("can_raise", false) and lg["call_amount"] < _ctrl.hand.seats[seat].stack / 2:
		choice = {"action": lg["kind"], "amount": mini(lg["min_raise_to"] * 2, lg["max_raise_to"])}
	elif lg["call_amount"] < _ctrl.hand.seats[seat].stack / 3:
		choice = {"action": "call"}
	else:
		choice = {"action": "fold"}
	_ctrl.submit_human(choice)

var passive := false
var allin_always := false
var _clips: Array = []
var _open := {}
var _boards: Array = []
var _results: Array = []

## Bot die elke inzet betaalt.
class Payer:
	var style := 0
	func decide(hand, i: int) -> Dictionary:
		return {"action": "check" if hand.legal_actions(i)["can_check"] else "call"}
