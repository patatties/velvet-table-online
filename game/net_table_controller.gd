extends Node
## Presentatie van een netwerktafel met dezelfde signalen en velden als TableController, zodat HUD en
## TableView ongewijzigd voor lokaal en netwerk werken. Speelt de berichten van de NetClient in hetzelfde
## tempo af als TableController (Protocol.PACE_*). De eigen stoel staat altijd op weergave-index 0.
## Clients sturen alleen intenties; wat er echt gebeurt bepaalt de host.

const Protocol = preload("res://net/protocol.gd")
const TableMirror = preload("res://net/table_mirror.gd")
const Card = preload("res://core/card.gd")
const LogText = preload("res://game/log_text.gd")
const GameLog = preload("game_log.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Pacing = preload("res://core/pacing.gd")
const Showdown = preload("res://core/showdown.gd")
const Winnings = preload("res://core/winnings.gd")
const Runout = preload("res://core/runout.gd")
const BetRest = preload("bet_rest.gd")
const AllinMoment = preload("allin_moment.gd")
const BigMoment = preload("res://core/big_moment.gd")
const Stakes = preload("res://core/stakes.gd")
const Fade = preload("res://game/fade.gd")
const SceneSwitch = preload("res://game/scene_switch.gd")
const NetSession = preload("res://net/net_session.gd")
const Session = preload("res://game/session.gd")

const AvatarSocial = preload("res://game/avatar/avatar_social.gd")
const Profile = preload("res://game/store/profile.gd")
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
signal emote_played(seat: int, emote: int, level: int)
signal peek_requested(seat: int)                  # bewust opnieuw kijken van een stoel (review VT-044)
signal _left_table                                       # wordt nooit gegeven, zie _frame
signal fast_forward_changed(mult: float)        # zie TableController: na een eigen fold de weergave versnellen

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
var dealer_busy := Callable()          # () -> bool: de dealer moet nog bordkaarten of een melding uitspreken
var presentation_busy := Callable()
var bet_rest := Callable()             # zie TableController
var reward_busy := Callable()          # zie TableController
const REWARD_WAIT := 4.0               # zo lang (s) houdt het moment na een grote pot de volgende hand hier hooguit op
var _hands_shown := false              # all-in-runout: de handen liggen al open voordat het bord compleet is
var stakes := 1.0                      # zie TableController; hier uit de spiegel berekend, de host komt op hetzelfde uit
var show_rate := 1.0
var _card_ms := 0                      # wanneer er voor het laatst iets open ging (adempauze tussen de straten)
var log_tempo := false
## "After I fold" (Pacing.AfterFold), alleen lokale weergave: de host bepaalt het echte tempo, dus versneld afspelen
## haalt hooguit de achterstand op de host in. Doorspoelen naar de volgende hand kan in LAN niet (geen knop).
var after_fold: int = Pacing.AfterFold.FAST_FORWARD
var ff_in_autoplay := false
var ff_mult := 1.0
var _hand_live := false
var _busy_until := 0      # zie TableController: tot wanneer de volgende handeling nog op stem/gebaar mag wachten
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
	if table.apply_lobby_apps(lobby, true):
		for i in table.seats.size():
			appearance_changed.emit(i)

func _on_social(msg: Dictionary) -> void:
	var i: int = table.d(msg["s"])
	if i < 0 or i >= table.seats.size():
		return
	if msg["t"] == "peek":
		peek_requested.emit(i)
	elif msg["t"] == "mood":
		mood_changed.emit(i, msg["m"])
	else:
		if i == human_seat:
			_unechoed = -1
		emote_played.emit(i, msg["e"], AvatarSocial.clean_level(msg.get("lv", 1)))

## Stemming/emote van de eigen speler: naar de host; die stuurt het terug naar iedereen (ook naar ons).
func human_mood(m: int) -> void:
	client.send_mood(m)

## Bewust opnieuw kijken (review VT-044): de client stuurt het openbare kijkgebaar; de host geeft het aan iedereen door
## (ook aan ons terug), en dan speelt de tafel hetzelfde gebaar af als bij iedereen.
func human_peek() -> void:
	client.send_peek()

func human_emote(e: int) -> void:
	var level: int = Profile.current().emote_level(e)      # 0 = onbekend of niet van de speler
	if level > 0 and client.send_emote(e, level):
		Profile.current().count_emote(e)
		# een oudere host kent de nieuwe nummers niet en stuurt niets terug: dan zien we hem in elk geval zelf
		_unechoed = e
		await get_tree().create_timer(1.2).timeout
		if _unechoed == e and is_inside_tree():
			_unechoed = -1
			emote_played.emit(human_seat, e, level)

var _unechoed := -1

func is_human(i: int) -> bool:
	return human_controlled and i == human_seat

func pot_display_total() -> int:
	var t := disp_pot
	for b in disp_bet:
		t += b
	return t

## Een beeld verder. Is de tafel intussen verlaten (de scene is al uit de boom, maar nog niet vrijgegeven), dan gaat wat hier
## wachtte niet meer verder: alle wachtlussen hieronder stoppen zo vanzelf.
func _frame() -> void:
	if is_inside_tree():
		await get_tree().process_frame
	if not is_inside_tree():
		await _left_table

func _delay(sec: float) -> void:
	# loopt de presentatie achter (veel berichten in de wachtrij), dan inhalen
	if is_inside_tree():
		await get_tree().create_timer(sec / maxf(_rate(), 0.01)).timeout
	if not is_inside_tree():
		await _left_table

## Afspeeltempo: speed, versneld na een eigen fold, en inhalen als er veel berichten wachten.
func _rate() -> float:
	return speed * ff_mult * (8.0 if client.queue.size() > 6 else 1.0)

func _run() -> void:
	await _frame()
	if hand != null:
		_show_running()
	while is_inside_tree() and not finished:
		if client.queue.is_empty():
			await _frame()
			continue
		while hold:
			await _frame()
		var msg: Dictionary = client.queue.pop_front()
		await _handle(msg)

func _handle(msg: Dictionary) -> void:
	match msg["t"]:
		"state":
			_apply_state(msg, true)
		"hand":
			await _await_reward()
			_on_hand(msg)
			await _delay(Protocol.PACE_HAND_START)
		"act":
			if table.d(msg["s"]) != 0:
				await _await_presentation()      # eigen handeling meteen tonen; die van een ander na de vorige stem
			await _on_act(msg)
		"board":
			await _await_presentation()
			await _on_board(msg)
		"turn":
			_on_turn(msg)
		"show":
			await _await_presentation()
			await _on_show(msg)
		"result":
			await _await_presentation()
			await _on_result(msg)
		"nack":
			invalid_action.emit(msg["reason"])
			if table.current == 0 and human_controlled:
				_awaiting = true
				turn_started.emit(0, true, _turn_left())
		"chat":
			log_line.emit("%s: %s" % [msg["name"], msg["text"]])
		"info":
			log_line.emit(msg["text"])
		"end":
			await _await_reward()
			_on_end(msg)

# ------------------------------------------------------------------ berichten

func _apply_state(msg: Dictionary, emit_signals: bool) -> void:
	_hands_shown = false
	_shown_desc.clear()
	_awaiting = false
	_turn_seat = -1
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
	_count_hand()
	if emit_signals:
		for i in table.seats.size():
			appearance_changed.emit(i)      # na opnieuw verbinden kan er iemand anders zitten
		_show_running()
		log_line.emit(tr("You are seated at the table (seat %d).") % (table.my_seat + 1))

## Een hand die al loopt (terug na wegvallen, of net aangeschoven) op tafel zetten zoals hij er nu bij ligt.
func _show_running() -> void:
	if hand != null:
		hand_started.emit(hand)
		if not table.board.is_empty():
			board_dealt.emit(table.phase, table.board.duplicate())
	bets_swept.emit()          # eerdere straten in de pot; de inzetten van deze straat (disp_bet) blijven liggen

## Handen waarin de eigen stoel meedeed, voor het eindscherm: niet die van voor zijn komst of na zijn uitschakeling.
var _my_hands := 0
var _counted := 0
func _count_hand() -> void:
	if table.active and table.hand_no != _counted and table.seats[0].in_hand:
		_counted = table.hand_no
		_my_hands += 1

## "X is out of chips and leaves the table": pas op het moment dat hij opstaat (RewardMoment), zie TableController.
var _out_seats: Array = []
func tell_out(seat := -1) -> void:
	for i in _out_seats.duplicate():
		if seat < 0 or i == seat:
			_out_seats.erase(i)
			log_line.emit(LogText.out(seat_name(i), i == human_seat and human_controlled))

func _on_hand(msg: Dictionary) -> void:
	tell_out()
	table.apply(msg)
	small_blind = table.small_blind
	big_blind = table.big_blind
	hand = table
	hands_played = table.hand_no
	_awaiting = false
	for i in table.seats.size():
		disp_stack[i] = table.seats[i].stack
		disp_bet[i] = 0
	disp_pot = 0
	_hand_live = true
	stakes = 0.0
	show_rate = 1.0
	_count_hand()
	_hands_shown = false
	_shown_desc.clear()
	_set_ff(1.0)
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
	stakes = _stakes_now()
	action_taken.emit(i, e)
	log_line.emit(_describe(e))
	if i == 0 and e["t"] == "fold" and (human_controlled or ff_in_autoplay):
		_set_ff(Pacing.view_mult(after_fold, true))
	if wait_for_presentation and AllinMoment.is_allin(self, i, e):
		await _delay((Runout.ALLIN_HUMAN_HOLD if my_turn_queued() else Runout.ALLIN_HOLD) * Runout.soften(stakes))
	if wait_for_presentation and not str(e["t"]).begins_with("post_"):
		await _settle(Pacing.action_pause(e["t"], tempo), 0.0)
		_busy_until = 0 if my_turn_queued() else Time.get_ticks_msec() + int(Pacing.settle_cap(false, tempo) * 1000.0)
	elif wait_for_presentation:
		await _delay(Pacing.action_pause(e["t"], tempo))
	else:
		await _delay(Protocol.PACE_ACTION)

func _on_board(msg: Dictionary) -> void:
	if not _hands_shown and Runout.closed(table.seats):
		# een oudere host stuurt bij een runout eerst het hele bord en dan pas de handen: die gaan toch eerst open
		for k in client.queue.size():
			if client.queue[k]["t"] == "show":
				var early: Dictionary = client.queue[k]
				client.queue.remove_at(k)
				await _on_show(early)
				break
	await _rest_bets()
	var any := _sweep()
	if _hands_shown:
		await _breathe(msg["ph"])
	elif wait_for_presentation:
		await _settle(Protocol.PACE_SWEEP if any else 0.1, 1.2)
	else:
		await _delay(Protocol.PACE_SWEEP)
	if wait_for_presentation and dealer_busy.is_valid() and not _hands_shown:
		var t0 := Time.get_ticks_msec()
		while dealer_busy.call() and Time.get_ticks_msec() - t0 < 15000:
			await _frame()
	table.apply(msg)
	_card_ms = Time.get_ticks_msec()
	board_dealt.emit(msg["ph"], msg["c"])
	var n := 3 if msg["ph"] == 2 else (4 if msg["ph"] == 3 else 5)
	log_line.emit("%s: %s" % [["", "", tr("Flop"), tr("Turn"), tr("River")][clampi(msg["ph"], 0, 4)], Card.list_to_str(table.board.slice(0, n))])
	if wait_for_presentation:
		var bp := Pacing.board_pause(msg["c"].size(), tempo)
		await _settle(Protocol.net_runout(bp) if _hands_shown else bp, 0.0)
		_busy_until = 0 if my_turn_queued() else Time.get_ticks_msec() + int(Pacing.settle_cap(true, tempo) * 1000.0)
	else:
		await _delay(Protocol.PACE_FLOP if msg["c"].size() == 3 else Protocol.PACE_STREET)

## De laatste inzet even laten liggen voor het vegen (zie TableController), niet als er al veel berichten wachten.
func _rest_bets() -> void:
	if wait_for_presentation and client.queue.size() <= 4:
		await BetRest.wait(self, bet_rest, speed)

## Adempauze voor de volgende straat van een runout. De host stuurt de kaarten zelf al met pauzes; hier wachten we
## alleen nog als ze sneller binnenkwamen (oudere host).
func _breathe(phase: int) -> void:
	if not wait_for_presentation:
		await _delay(Protocol.PACE_SWEEP)
		return
	var slow := Runout.waits_for_dealer(stakes)
	if slow and dealer_busy.is_valid() and not _hands_shown:
		var t0 := Time.get_ticks_msec()
		while dealer_busy.call() and Time.get_ticks_msec() - t0 < 15000:
			await _frame()
	var gap := ((1.4 if slow else 0.6) + Runout.breath(phase, stakes)) / maxf(speed * ff_mult, 0.01)
	if _hands_shown:
		gap = Protocol.net_runout(gap)      # snel LAN-runouttempo (protocol 4): de host stuurt de kaarten ook zo
	while (Time.get_ticks_msec() - _card_ms) / 1000.0 < gap:
		await _frame()

## Minstens `min_sec` wachten en daarna tot stem en gebaar klaar zijn (hooguit `cap` s). Loopt de presentatie achter op
## de host (berichten in de wachtrij), dan niet extra wachten: de host bepaalt het tempo.
## Staat de eigen beurt al klaar in de wachtrij, dan niet wachten: het actiepaneel verschijnt meteen (na een heel korte
## pauze), stem en gebaar lopen door. Na een eigen fold (versneld) ook niet op stemmen wachten.
func _settle(min_sec: float, cap: float) -> void:
	var t0 := Time.get_ticks_msec()
	while true:
		var el := (Time.get_ticks_msec() - t0) / 1000.0
		var min_t := min_sec / maxf(_rate(), 0.01)
		if my_turn_queued() and el >= minf(min_t, Pacing.HUMAN_NEXT_PAUSE / maxf(speed, 0.01)):
			return
		if el >= min_t:
			if not presentation_busy.is_valid() or ff_mult > 1.0 or client.queue.size() > 2:
				return
			if not presentation_busy.call() or el - min_t >= cap:
				return
		await _frame()

## Vóór de volgende handeling: wachten tot stem en gebaar van de vorige klaar zijn (hooguit tot _busy_until), maar niet
## als er al veel berichten wachten (de host bepaalt het tempo) of als de weergave versneld is.
func _await_presentation() -> void:
	var until := _busy_until
	_busy_until = 0
	if not wait_for_presentation or not presentation_busy.is_valid() or ff_mult > 1.0:
		return
	while presentation_busy.call() and Time.get_ticks_msec() < until and client.queue.size() <= 2:
		await _frame()

## De host schat hoe lang het moment na een grote pot duurt; loopt het hier nog (tragere pc, later begonnen), dan maakt het
## zich af in plaats van midden in een shot te stoppen. Niet als de eigen beurt al wacht: daarvan loopt de klok.
func _await_reward() -> void:
	var t := 0.0
	while _reward_holds() and t < REWARD_WAIT:
		await _frame()
		t += get_process_delta_time()

func _reward_holds() -> bool:
	if not wait_for_presentation or finished or not reward_busy.is_valid() or not reward_busy.call():
		return false
	return not client.queue.any(func(m): return m["t"] == "turn" and m["s"] == table.my_seat)

## Is het volgende bericht in de wachtrij de beurt van de eigen stoel?
func my_turn_queued() -> bool:
	if not human_controlled or client.queue.is_empty():
		return false
	var m: Dictionary = client.queue[0]
	return m.get("t", "") == "turn" and m.get("s", -1) == table.my_seat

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
	if _awaiting:
		_busy_until = 0
	# de host telt vanaf het moment dat hij de beurt stuurde: wat hier al voorbij is, gaat van de getoonde tijd af
	_turn_end = int(msg.get("at", Time.get_ticks_msec())) + int(msg["ms"])
	turn_started.emit(i, mine and human_controlled, _turn_left() if msg["ms"] > 0 else 0.0)

var _turn_end := 0             # wanneer (ms) de host deze beurt afbreekt
func _turn_left() -> float:
	return maxf((_turn_end - Time.get_ticks_msec()) / 1000.0, 0.5)

var _shown_desc := {}    # zitplaats (weergave-index) -> handnaam, lokaal vertaald

func _on_show(msg: Dictionary) -> void:
	if _hands_shown or not _shown_desc.is_empty():
		return      # herhaling na een runout, voor oudere clients; de namen bij het hele bord maakt _on_result zelf
	await _rest_bets()
	_sweep()
	await _delay(Protocol.PACE_SWEEP)
	table.apply(msg)
	_hands_shown = table.board.size() < 5
	show_rate = Showdown.rate(stakes) if _hands_shown else 1.0
	var hands := {}
	var lines: Array = []
	for h in msg["hands"]:
		hands[table.d(h["s"])] = h["c"].duplicate()
	# De handnamen worden hier in de eigen taal opgebouwd (met kickers als twee handen dezelfde naam hebben);
	# "d" van de host is alleen een terugval.
	var names: Dictionary = Runout.names(hands, table.board)
	for h in msg["hands"]:
		var i: int = table.d(h["s"])
		var dtxt: String = str(names.get(i, h["d"]))
		_shown_desc[i] = dtxt
		lines.append(LogText.shows(seat_name(i), i == human_seat, Card.list_to_str(h["c"]), dtxt))
	showdown.emit(hands)
	for l in lines:
		log_line.emit(l)      # na het signaal, zoals TableController: de HUD toont elke regel als die hand open ligt
	var sd := (Showdown.duration(hands.size()) + 0.3) * show_rate
	await _delay(Protocol.net_runout(sd) if _hands_shown else sd)
	_card_ms = Time.get_ticks_msec()
	if _hands_shown:
		await _delay(Protocol.net_runout(Runout.OPEN_PAUSE * Runout.soften(stakes)))

func _stakes_now() -> float:
	return Stakes.of(table.seats, big_blind, range(table.seats.size()).filter(func(i): return i < table.kinds.size() and table.kinds[i] == "human"))

func _on_result(msg: Dictionary) -> void:
	stakes = _stakes_now()
	if _hands_shown:
		if not _shown_desc.is_empty() and table.board.size() >= 5:
			var holes := {}
			for i in _shown_desc:
				holes[i] = table.seats[i].hole
			_shown_desc = Runout.names(holes, table.board)
		await _delay(Protocol.net_runout(Runout.RIVER_HOLD * Runout.soften(stakes)) if _hands_shown else Runout.RIVER_HOLD * Runout.soften(stakes))      # de river even laten landen
	else:
		await _rest_bets()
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
	_hand_live = false
	table.apply(msg)
	# een niet-gecallde inzet die terugkomt (host >= deze versie meldt hem in "refund"; een oude host niet: dan telt alles als winst)
	var refunds: Array = table._rotate_from(msg["refund"]) if msg.has("refund") else []
	var res := {"payouts": payouts, "refunds": refunds}
	var won := Winnings.won(res)
	refunds = Winnings.refunds(res)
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
	hand_finished.emit({"payouts": payouts, "refunds": refunds, "won": won, "showdown": msg["showdown"], "descriptions": descr, "board": table.board.duplicate()})
	for i in payouts.size():
		if won[i] > 0:
			log_line.emit(LogText.wins(seat_name(i), i == human_seat, won[i], desc_r[i] if msg["showdown"] else ""))
		if refunds[i] > 0:
			log_line.emit(LogText.returned(seat_name(i), i == human_seat, refunds[i]))
	_out_seats = BigMoment.busts(res, table.seats)
	_count_places()
	if human_controlled:
		tell_out(human_seat)
	if not wait_for_presentation:
		tell_out()
	# na een eigen fold is de uitbetaling (TableView/WinChips, net gestart) ook versneld; daarna weer het gewone tempo
	_set_ff(1.0)
	GameLog.info("nethand %d klaar: stacks=%s afwijkingen=%d" % [hands_played, str(msg["stacks"]), table.desyncs])

## Eindplaats van de eigen stoel: die staat vast zodra hij zijn laatste fiches kwijt is, ook als de tafel daarna nog uren
## doorspeelt. Lege stoelen tellen niet mee als tegenstander.
var _players := 0              # hoogste aantal spelers dat aan een hand meedeed, of eerder uitviel
var _busted := 0
var _place := 0
func _count_places() -> void:
	var left: int = table.seats.filter(func(s): return s.stack > 0).size()
	var dealt: int = table.seats.filter(func(s): return s.in_hand).size()
	_players = maxi(_players, dealt + _busted)
	_busted += _out_seats.size()
	if _out_seats.has(0):
		_place = left + 1

func _sweep() -> bool:
	var any := false
	for i in disp_bet.size():
		if disp_bet[i] > 0:
			disp_pot += disp_bet[i]
			disp_bet[i] = 0
			any = true
	if any:
		bets_swept.emit()
	return any

func _on_end(msg: Dictionary) -> void:
	tell_out()
	finished = true
	var stacks: Array = []
	for real in mini(table.n, msg["stacks"].size()):
		stacks.append({"name": table.seats[table.d(real)].name, "stack": msg["stacks"][real]})
	var reason := "klaar"
	if msg["reason"] == "winnaar":
		reason = "winnaar" if table.seats[0].stack > 0 else "uitgeschakeld"
	summary = {"hands": msg["hands"], "reason": reason, "stacks": stacks, "desyncs": table.desyncs,
		"mine": _my_hands, "place": _place, "players": _players, "invalid": client.invalid_count, "ok": table.desyncs == 0 and client.invalid_count == 0, "network": true}
	GameLog.info("NETSESSIE KLAAR: %s" % JSON.stringify(summary))
	session_finished.emit(summary)

## Als de host de tafel sluit: de melding staat even in beeld (eindscherm), daarna vanzelf terug naar het menu.
const MENU_RETURN_DELAY := 4.0
var menu_return_delay := MENU_RETURN_DELAY
var return_hook := Callable()          # tests: vervangt de scènewissel
var _menu_return_scheduled := false

func _schedule_menu_return() -> void:
	if _menu_return_scheduled or not is_inside_tree() or get_tree() == null:
		return
	if Session.autoplay > 0:
		return
	_menu_return_scheduled = true
	var t := get_tree().create_timer(menu_return_delay, true, false, true)
	t.timeout.connect(_return_to_menu)

func _return_to_menu() -> void:
	if not is_inside_tree():
		return
	if return_hook.is_valid():
		return_hook.call()
		return
	if NetSession.current != null:
		NetSession.current.shutdown()
	Fade.out_then(get_tree(), SceneSwitch.go.bind(get_tree(), SceneSwitch.MENU), 0.4)

func _on_closed(reason: String) -> void:
	if finished:
		return
	finished = true
	_awaiting = false
	summary = {"hands": hands_played, "mine": _my_hands, "reason": "gesloten", "message": reason, "ok": false, "network": true}
	GameLog.warn("nettafel gestopt: " + reason)
	log_line.emit(reason)
	session_finished.emit(summary)
	_schedule_menu_return()

func _describe(e: Dictionary) -> String:
	var s: int = e["seat"]
	return LogText.action(e["t"], seat_name(s), s == human_seat, e.get("amount", 0), e.get("to", e.get("amount", 0)))

# ------------------------------------------------------------------ de speler

## Heeft de eigen stoel deze hand gefold?
func own_folded() -> bool:
	return _hand_live and hand != null and table.seats.size() > 0 and table.seats[0].folded and (human_controlled or ff_in_autoplay)

## In LAN geen doorspoelknop: de host bepaalt het tempo ("After I fold" versnelt alleen de eigen weergave).
func can_skip() -> bool:
	return false

func skip_hand() -> void:
	pass

func _set_ff(m: float) -> void:
	if is_equal_approx(m, ff_mult):
		return
	ff_mult = m
	if log_tempo:
		GameLog.info("FASTFORWARD x%.1f" % m)
	fast_forward_changed.emit(m)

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
