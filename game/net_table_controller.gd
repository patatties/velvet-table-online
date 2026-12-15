extends Node
## Presentatie van een netwerktafel met dezelfde signalen en velden als TableController, zodat HUD en
## TableView ongewijzigd voor lokaal en netwerk werken. Speelt de berichten van de NetClient in hetzelfde
## tempo af als TableController (Protocol.PACE_*). De eigen stoel staat altijd op weergave-index 0.
## Clients sturen alleen intenties; wat er echt gebeurt bepaalt de host.

const Protocol = preload("res://net/protocol.gd")
const TableMirror = preload("res://net/table_mirror.gd")
const Card = preload("res://core/card.gd")
const LogText = preload("res://game/log_text.gd")
const HandNames = preload("res://core/hand_names.gd")
const GameLog = preload("game_log.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Pacing = preload("res://core/pacing.gd")
const Showdown = preload("res://core/showdown.gd")

signal hand_started(hand)
signal action_taken(seat: int, entry: Dictionary)
signal bets_swept
signal board_dealt(phase: int, cards: Array)
signal turn_started(seat: int, is_human: bool, seconds: float)
signal turn_ended(seat: int)
signal showdown(hands: Dictionary)
signal hand_finished(result: Dictionary)
signal session_finished(summary: Dictionary)
signal log_line(text: String)
signal invalid_action(message: String)
signal appearance_changed(seat: int)
signal mood_changed(seat: int, mood: int)
signal emote_played(seat: int, emote: int)

var is_network := true

var client
var table                       # TableMirror (weergave-volgorde)
var hand                        # = table tijdens een hand, anders null
var human_seat := 0
var human_controlled := true
var speed := 1.0
var hand_pause := 3.0
var tempo: int = Pacing.Speed.NORMAL     # alleen voor de lokale pauzes; het echte tempo bepaalt de host
var wait_for_presentation := false      # zie TableController: op stem en gebaar wachten (niet bij autoplay/--fast)
var presentation_busy := Callable()
var max_hands := 0
var small_blind := 5
var big_blind := 10
var expected_total := 0
var hands_played := 0
var chip_violations := 0
var hold := false
var finished := false
var summary: Dictionary = {}
var disp_stack: Array = []
var disp_bet: Array = []
var disp_pot := 0

var _awaiting := false
var _look_cache := {}
var _turn_seat := -1

## Bouwt de spiegel uit de laatste state-snapshot van de client (moet er zijn: de tafel start pas na "state").
func setup() -> void:
	table = TableMirror.new()
	table.follow_me = true
	var snap := {}
	while not client.queue.is_empty():
		var m: Dictionary = client.queue.pop_front()
		if m["t"] == "state":
			snap = m
			break
	if snap.is_empty():
		snap = _empty_state()
	_apply_state(snap, false)
	table.apply_lobby_apps(client.lobby)
	client.lobby_updated.connect(_on_lobby)
	client.social.connect(_on_social)
	client.closed.connect(_on_closed)
	client.status_changed.connect(func(st):
		if st == "reconnecting":
			log_line.emit(tr("Connection to the host lost; reconnecting...")))

func _empty_state() -> Dictionary:
	var seats: Array = []
	for i in 2:
		seats.append({"name": "", "kind": "empty", "conn": false, "stack": 0, "bet": 0, "total": 0, "in_hand": false, "folded": false, "all_in": false})
	return {"t": "state", "you": 0, "hand_no": 0, "active": false, "button": 0, "sb": 5, "bb": 10, "board": [], "hole": [],
		"current": -1, "cur_bet": 0, "last_raise": 10, "seats": seats}

func start() -> void:
	_run()

func seat_name(i: int) -> String:
	if i < 0 or i >= table.seats.size():
		return ""
	var n: String = table.seats[i].name
	if i < table.conn.size() and not table.conn[i] and table.kinds[i] == "human":
		n += tr(" (offline)")
	return n

## Personage van een stoel (weergave-index): wat de host stuurde, anders een preset op naam of op stoelnummer.
func seat_appearance(i: int):
	if i < 0 or i >= table.apps.size():
		return AvatarAppearance.presets()[0]
	var w: Dictionary = table.apps[i]
	if not w.is_empty():
		var k := JSON.stringify(w)
		if not _look_cache.has(k):
			_look_cache[k] = AvatarAppearance.from_wire(w)
		return _look_cache[k]
	var pr = AvatarAppearance.preset_by_name(table.seats[i].name)
	return pr if pr != null else AvatarAppearance.presets()[i % AvatarAppearance.presets().size()]

func _on_lobby(lobby: Dictionary) -> void:
	if table.apply_lobby_apps(lobby):
		for i in table.seats.size():
			appearance_changed.emit(i)

func _on_social(msg: Dictionary) -> void:
	var i: int = table.d(msg["s"])
	if i < 0 or i >= table.seats.size():
		return
	if msg["t"] == "mood":
		mood_changed.emit(i, msg["m"])
	else:
		emote_played.emit(i, msg["e"])

## Stemming/emote van de eigen speler: naar de host; die stuurt het terug naar iedereen (ook naar ons).
func human_mood(m: int) -> void:
	client.send_mood(m)

func human_emote(e: int) -> void:
	client.send_emote(e)

func is_human(i: int) -> bool:
	return human_controlled and i == human_seat

func pot_display_total() -> int:
	var t := disp_pot
	for b in disp_bet:
		t += b
	return t

func _delay(sec: float) -> void:
	# loopt de presentatie achter (veel berichten in de wachtrij), dan inhalen
	var f := 8.0 if client.queue.size() > 6 else 1.0
	await get_tree().create_timer(sec / maxf(speed * f, 0.01)).timeout

func _run() -> void:
	await get_tree().process_frame
	while is_inside_tree() and not finished:
		if client.queue.is_empty():
			await get_tree().process_frame
			continue
		while hold:
			await get_tree().process_frame
		var msg: Dictionary = client.queue.pop_front()
		await _handle(msg)

func _handle(msg: Dictionary) -> void:
	match msg["t"]:
		"state":
			_apply_state(msg, true)
		"hand":
			_on_hand(msg)
			await _delay(Protocol.PACE_HAND_START)
		"act":
			await _on_act(msg)
		"board":
			await _on_board(msg)
		"turn":
			_on_turn(msg)
		"show":
			await _on_show(msg)
		"result":
			await _on_result(msg)
		"nack":
			invalid_action.emit(msg["reason"])
			if table.current == 0 and human_controlled:
				_awaiting = true
				turn_started.emit(0, true, 10.0)
		"chat":
			log_line.emit("%s: %s" % [msg["name"], msg["text"]])
		"info":
			log_line.emit(msg["text"])
		"end":
			_on_end(msg)

# ------------------------------------------------------------------ berichten

func _apply_state(msg: Dictionary, emit_signals: bool) -> void:
	table.apply(msg)
	small_blind = table.small_blind
	big_blind = table.big_blind
	hands_played = table.hand_no
	disp_stack = []
	disp_bet = []
	disp_pot = 0
	expected_total = 0
	for s in table.seats:
		disp_stack.append(s.stack)
		disp_bet.append(s.bet)
		disp_pot += s.total - s.bet
		expected_total += s.stack + s.total
	hand = table if table.active else null
	if emit_signals:
		if hand != null:
			hand_started.emit(hand)
			if not table.board.is_empty():
				board_dealt.emit(table.phase, table.board.duplicate())
		bets_swept.emit()
		log_line.emit(tr("You are seated at the table (seat %d).") % (table.my_seat + 1))

func _on_hand(msg: Dictionary) -> void:
	table.apply(msg)
	hand = table
	hands_played = table.hand_no
	_awaiting = false
	for i in table.seats.size():
		disp_stack[i] = table.seats[i].stack
		disp_bet[i] = 0
	disp_pot = 0
	log_line.emit(tr("--- Hand %d, button: %s ---") % [hands_played, seat_name(table.button)])
	hand_started.emit(hand)

func _on_act(msg: Dictionary) -> void:
	var i: int = table.d(msg["s"])
	if i < 0 or i >= table.seats.size():
		return
	if _turn_seat == i:
		_turn_seat = -1
		turn_ended.emit(i)
	if i == 0:
		_awaiting = false
	table.apply(msg)
	var e := {"t": msg["a"], "seat": i, "amount": msg["n"]}
	if msg.has("to"):
		e["to"] = msg["to"]
	disp_stack[i] -= msg["n"]
	disp_bet[i] += msg["n"]
	action_taken.emit(i, e)
	log_line.emit(_describe(e))
	if wait_for_presentation and not str(e["t"]).begins_with("post_"):
		await _settle(Pacing.action_pause(e["t"], tempo), Pacing.settle_cap(false, tempo))
	elif wait_for_presentation:
		await _delay(Pacing.action_pause(e["t"], tempo))
	else:
		await _delay(Protocol.PACE_ACTION)

func _on_board(msg: Dictionary) -> void:
	_sweep()
	if wait_for_presentation:
		await _settle(Protocol.PACE_SWEEP, 2.5)
	else:
		await _delay(Protocol.PACE_SWEEP)
	table.apply(msg)
	board_dealt.emit(msg["ph"], msg["c"])
	var n := 3 if msg["ph"] == 2 else (4 if msg["ph"] == 3 else 5)
	log_line.emit("%s: %s" % [["", "", tr("Flop"), tr("Turn"), tr("River")][clampi(msg["ph"], 0, 4)], Card.list_to_str(table.board.slice(0, n))])
	if wait_for_presentation:
		await _settle(Pacing.board_pause(msg["c"].size(), tempo), Pacing.settle_cap(true, tempo))
	else:
		await _delay(Protocol.PACE_FLOP if msg["c"].size() == 3 else Protocol.PACE_STREET)

## Minstens `min_sec` wachten en daarna tot stem en gebaar klaar zijn (hooguit `cap` s). Loopt de presentatie achter op
## de host (berichten in de wachtrij), dan niet extra wachten: de host bepaalt het tempo.
func _settle(min_sec: float, cap: float) -> void:
	await _delay(min_sec)
	if not presentation_busy.is_valid():
		return
	var t0 := Time.get_ticks_msec()
	while client.queue.size() <= 2 and presentation_busy.call() and (Time.get_ticks_msec() - t0) < cap * 1000.0:
		await get_tree().process_frame

func _on_turn(msg: Dictionary) -> void:
	if hand == null:
		return
	table.apply(msg)
	var i: int = table.d(msg["s"])
	var mine: bool = msg["s"] == table.my_seat
	if _turn_seat >= 0 and _turn_seat != i:
		turn_ended.emit(_turn_seat)
	_turn_seat = i
	_awaiting = mine and human_controlled
	turn_started.emit(i, mine and human_controlled, msg["ms"] / 1000.0 if msg["ms"] > 0 else 0.0)

var _shown_desc := {}    # zitplaats (weergave-index) -> handnaam, lokaal vertaald

func _on_show(msg: Dictionary) -> void:
	_sweep()
	await _delay(Protocol.PACE_SWEEP)
	table.apply(msg)
	var hands := {}
	for h in msg["hands"]:
		var i: int = table.d(h["s"])
		hands[i] = h["c"].duplicate()
		# De handnaam wordt hier in de eigen taal opgebouwd; "d" van de host is alleen een terugval.
		var dtxt: String = HandNames.describe(h["c"] + table.board) if table.board.size() >= 3 else str(h["d"])
		_shown_desc[i] = dtxt
		log_line.emit(LogText.shows(seat_name(i), i == human_seat, Card.list_to_str(h["c"]), dtxt))
	showdown.emit(hands)
	await _delay(Showdown.duration(hands.size()) + 0.3)

func _on_result(msg: Dictionary) -> void:
	_sweep()
	var payouts: Array = table._rotate_from(msg["payouts"])
	var desc_r: Array = []
	desc_r.resize(table.n)
	desc_r.fill("")
	for real in mini(table.n, msg["desc"].size()):
		desc_r[table.d(real)] = msg["desc"][real]
	for i in _shown_desc:
		desc_r[i] = _shown_desc[i]
	_shown_desc.clear()
	table.apply(msg)
	for i in payouts.size():
		if payouts[i] > 0:
			var how: String = desc_r[i] if msg["showdown"] else ""
			log_line.emit(LogText.wins(seat_name(i), i == human_seat, payouts[i], how))
	for i in table.seats.size():
		disp_stack[i] = table.seats[i].stack
		disp_bet[i] = 0
	disp_pot = 0
	var descr := {}
	for i in desc_r.size():
		if desc_r[i] != "":
			descr[i] = desc_r[i]
	hand = null
	_turn_seat = -1
	hand_finished.emit({"payouts": payouts, "showdown": msg["showdown"], "descriptions": descr, "board": table.board.duplicate()})
	GameLog.info("nethand %d klaar: stacks=%s afwijkingen=%d" % [hands_played, str(msg["stacks"]), table.desyncs])

func _sweep() -> void:
	var any := false
	for i in disp_bet.size():
		if disp_bet[i] > 0:
			disp_pot += disp_bet[i]
			disp_bet[i] = 0
			any = true
	if any:
		bets_swept.emit()

func _on_end(msg: Dictionary) -> void:
	finished = true
	var stacks: Array = []
	for real in mini(table.n, msg["stacks"].size()):
		stacks.append({"name": table.seats[table.d(real)].name, "stack": msg["stacks"][real]})
	var reason := "klaar"
	if msg["reason"] == "winnaar":
		reason = "winnaar" if table.seats[0].stack > 0 else "uitgeschakeld"
	summary = {"hands": msg["hands"], "reason": reason, "stacks": stacks, "desyncs": table.desyncs,
		"invalid": client.invalid_count, "ok": table.desyncs == 0 and client.invalid_count == 0, "network": true}
	GameLog.info("NETSESSIE KLAAR: %s" % JSON.stringify(summary))
	session_finished.emit(summary)

func _on_closed(reason: String) -> void:
	if finished:
		return
	finished = true
	_awaiting = false
	summary = {"hands": hands_played, "reason": "gesloten", "message": reason, "ok": false, "network": true}
	GameLog.warn("nettafel gestopt: " + reason)
	log_line.emit(reason)
	session_finished.emit(summary)

func _describe(e: Dictionary) -> String:
	var s: int = e["seat"]
	return LogText.action(e["t"], seat_name(s), s == human_seat, e.get("amount", 0), e.get("to", e.get("amount", 0)))

# ------------------------------------------------------------------ de speler

## Door de HUD aangeroepen. Alleen een intentie: de host beslist (en kan weigeren met "nack").
func submit_human(choice: Dictionary) -> void:
	if not _awaiting or hand == null or table.current != 0:
		return
	if not _legal(choice):
		invalid_action.emit(tr("That action is not available right now"))
		return
	_awaiting = false
	client.send_action(choice)
	turn_ended.emit(0)

func send_chat(text: String) -> void:
	client.send_chat(text)

func _legal(choice: Dictionary) -> bool:
	var lg: Dictionary = table.legal_actions(0)
	var amount: int = choice.get("amount", 0)
	match choice.get("action", ""):
		"fold": return true
		"check": return lg["can_check"]
		"call": return lg["can_call"]
		"allin": return lg["can_raise"] or lg["can_call"]
		"bet", "raise":
			return lg["can_raise"] and choice["action"] == lg["kind"] \
				and amount >= lg["min_raise_to"] and amount <= lg["max_raise_to"]
	return false
