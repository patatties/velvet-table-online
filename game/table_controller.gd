extends Node
## Stuurt PokerTable/PokerHand aan: bots met denkpauze, wachten op de mens, en signalen voor de presentatie.
## Alle tijden lopen via timers (niet per frame). `speed` versnelt pauzes (tests/autoplay).
## De presentatie leest de "disp_*"-toestand: die loopt per actie gelijk met wat het scherm toont,
## ook als het model (hand) al verder is.

const PokerTable = preload("res://core/poker_table.gd")
const Bot = preload("res://core/bot.gd")
const CryptoRng = preload("res://core/crypto_rng.gd")
const LogText = preload("res://game/log_text.gd")
const Evaluator = preload("res://core/hand_evaluator.gd")
const Card = preload("res://core/card.gd")
const GameLog = preload("game_log.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const AvatarSocial = preload("res://game/avatar/avatar_social.gd")
const Pacing = preload("res://core/pacing.gd")
const Showdown = preload("res://core/showdown.gd")

static var BOT_NAMES: Array = AvatarAppearance.preset_names()   # = namen van de personage-presets

signal hand_started(hand)
signal action_taken(seat: int, entry: Dictionary)     # blinds, fold/check/call/bet/raise/allin
signal bets_swept                                      # inzetten gaan naar de pot
signal board_dealt(phase: int, cards: Array)
signal turn_started(seat: int, is_human: bool, seconds: float)
signal turn_ended(seat: int)
signal showdown(hands: Dictionary)                     # stoel -> kaarten
signal hand_finished(result: Dictionary)
signal session_finished(summary: Dictionary)
signal log_line(text: String)
signal invalid_action(message: String)
signal human_decided(choice: Dictionary)
signal appearance_changed(seat: int)
signal mood_changed(seat: int, mood: int)
signal emote_played(seat: int, emote: int)

var table
var hand
var bots := {}                 # stoel -> Bot
var human_seat := 0            # de stoel van de speler (altijd stoel 0)
var human_controlled := true   # false bij autoplay: de menselijke stoel wordt door een bot gespeeld
var num_bots := 3
var start_stack := 1000
var small_blind := 5
var big_blind := 10
var tempo: int = Pacing.Speed.NORMAL   # "Game speed" (Settings.tempo_index): denktijd van bots en pauzes
## Wacht na elke handeling en bordkaart tot stem en gebaar (grotendeels) klaar zijn (presentation_busy), zodat
## niets door elkaar loopt. Uit bij autoplay/--fast/tests: dan de oude vaste, korte pauzes.
var wait_for_presentation := false
var presentation_busy := Callable()     # () -> bool, zie TableView.presentation_busy
var log_tempo := false                  # testmodus: per handeling de tijd sinds de vorige in het log ("TEMPO")
var _last_act_ms := 0
var hand_pause := 3.0
var turn_time := 30.0
var speed := 1.0
var max_hands := 0             # 0 = tot er een winnaar is
var rng_seed := -1
var appearances: Array = []       # per stoel: AvatarAppearance (mens = eigen personage, bots = preset met dezelfde naam)
var _last_social := -99.0
var hold := false              # presentatie (screenshot) kan de flow even vasthouden

var hands_played := 0
var expected_total := 0
var chip_violations := 0
var disp_stack: Array = []
var disp_bet: Array = []
var disp_pot := 0
var finished := false
var summary: Dictionary = {}

var _log_idx := 0
var _awaiting_human := false
var _turn_token := 0
var _ui_rng := RandomNumberGenerator.new()

func setup() -> void:
	var rng
	if rng_seed >= 0:
		rng = RandomNumberGenerator.new()
		rng.seed = rng_seed
		_ui_rng.seed = rng_seed + 1
	else:
		rng = CryptoRng.new()
		_ui_rng.randomize()
	table = PokerTable.new(rng, small_blind, big_blind)
	table.add_seat(tr("You"), start_stack)
	var me = AvatarStore.load_current()
	var names := BOT_NAMES.duplicate()
	if names.has(me.name) and names.size() - 1 >= num_bots:
		names.erase(me.name)           # kiest de mens een preset, dan krijgt geen bot dezelfde look
	names.shuffle()
	for i in num_bots:
		var s: int = table.add_seat(names[i], start_stack)
		bots[s] = Bot.new(i % 3, _bot_rng(i))
	if not human_controlled:
		bots[0] = Bot.new(0, _bot_rng(99))
	appearances = [me]
	for i in range(1, table.seats.size()):
		var pr = AvatarAppearance.preset_by_name(table.seats[i].name)
		appearances.append(pr if pr != null else AvatarAppearance.presets()[i % AvatarAppearance.presets().size()])
	expected_total = table.total_chips()
	disp_stack = []
	disp_bet = []
	for s in table.seats:
		disp_stack.append(s.stack)
		disp_bet.append(0)

func _bot_rng(i: int):
	if rng_seed >= 0:
		var r := RandomNumberGenerator.new()
		r.seed = rng_seed * 31 + i
		return r
	var r2 := RandomNumberGenerator.new()
	r2.randomize()
	return r2

func start() -> void:
	_run()

func seat_name(i: int) -> String:
	return table.seats[i].name

func seat_appearance(i: int):
	return appearances[i] if i >= 0 and i < appearances.size() else AvatarAppearance.presets()[0]

## De mens kiest een stemming of emote (kort na elkaar spammen wordt genegeerd).
func human_mood(m: int) -> void:
	if AvatarSocial.mood_ok(m):
		mood_changed.emit(human_seat, m)

func human_emote(e: int) -> void:
	if not AvatarSocial.emote_ok(e):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_social < 0.8:
		return
	_last_social = now
	emote_played.emit(human_seat, e)

func is_human(i: int) -> bool:
	return human_controlled and i == human_seat

func _delay(sec: float) -> void:
	await get_tree().create_timer(sec / maxf(speed, 0.01)).timeout

func _run() -> void:
	await get_tree().process_frame
	while is_inside_tree():
		if max_hands > 0 and hands_played >= max_hands:
			break
		if table.players_with_chips() < 2:
			break
		if human_controlled and table.seats[human_seat].stack == 0:
			break
		await _play_one_hand()
	if is_inside_tree():
		_finish()

func _finish() -> void:
	finished = true
	var stacks: Array = []
	var total := 0
	for s in table.seats:
		stacks.append({"name": s.name, "stack": s.stack})
		total += s.stack
	var reason := "klaar"
	if human_controlled and table.seats[human_seat].stack == 0:
		reason = "uitgeschakeld"
	elif table.players_with_chips() < 2:
		reason = "winnaar" if table.seats[human_seat].stack > 0 else "uitgeschakeld"
	summary = {"hands": hands_played, "total": total, "expected": expected_total,
		"violations": chip_violations, "stacks": stacks, "reason": reason,
		"ok": total == expected_total and chip_violations == 0}
	var parts: PackedStringArray = []
	for e in stacks:
		parts.append("%s=%d" % [e["name"], e["stack"]])
	GameLog.info("SESSIE KLAAR: handen=%d fiches=%d verwacht=%d schendingen=%d reden=%s stacks: %s" % [
		hands_played, total, expected_total, chip_violations, reason, ", ".join(parts)])
	session_finished.emit(summary)

# ------------------------------------------------------------------ een hand

func _play_one_hand() -> void:
	hand = table.begin_hand()
	if hand == null:
		hands_played = max_hands if max_hands > 0 else hands_played + 1
		return
	hands_played += 1
	_log_idx = 0
	for i in table.seats.size():
		disp_stack[i] = hand.start_stacks[i]
		disp_bet[i] = 0
	disp_pot = 0
	log_line.emit(tr("--- Hand %d, button: %s ---") % [hands_played, seat_name(hand.button)])
	GameLog.info("hand %d: knop=%s stacks=%s" % [hands_played, seat_name(hand.button), str(hand.start_stacks)])
	hand_started.emit(hand)
	await _delay(0.9)
	await _flush_log()
	# de dealer deelt nog: de eerste beurt begint pas als de kaarten liggen
	await _settle(0.0, 4.0)
	var guard := 0
	while not hand.is_over():
		guard += 1
		if guard > 500:
			GameLog.error("hand loopt vast")
			break
		var i: int = hand.current
		var choice: Dictionary
		if is_human(i):
			choice = await _human_turn(i)
		else:
			turn_started.emit(i, false, 0.0)
			while hold:
				await get_tree().process_frame
			# eerst beslissen (de toestand verandert niet terwijl de bot nadenkt), dan zo lang nadenken als bij die
			# beslissing past: een check gaat snel, een grote inzet duurt langer
			choice = bots[i].decide(hand, i)
			if not _legal(i, choice):
				choice = {"action": "check" if hand.legal_actions(i)["can_check"] else "fold"}
			await _delay(think_time(i, choice))
			while hold:
				await get_tree().process_frame
		turn_ended.emit(i)
		if not hand.act(i, choice.get("action", "fold"), choice.get("amount", 0)):
			GameLog.warn("ongeldige actie van %s: %s (%s)" % [seat_name(i), str(choice), hand.last_error])
			if not hand.act(i, "check"):
				hand.act(i, "fold")
		await _flush_log()
	await _finish_hand()

func _flush_log() -> void:
	while _log_idx < hand.action_log.size():
		var e: Dictionary = hand.action_log[_log_idx]
		_log_idx += 1
		match e["t"]:
			"post_sb", "post_bb", "fold", "check", "call", "bet", "raise", "allin":
				_apply_entry(e)
				if log_tempo:
					var now := Time.get_ticks_msec()
					GameLog.info("TEMPO stoel %d %s na %.2f s" % [e["seat"], e["t"], (now - _last_act_ms) / 1000.0])
					_last_act_ms = now
				action_taken.emit(e["seat"], e)
				log_line.emit(_describe(e))
				if wait_for_presentation and not e["t"].begins_with("post_"):
					await _settle(Pacing.action_pause(e["t"], tempo), Pacing.settle_cap(false, tempo))
				elif wait_for_presentation:
					await _delay(Pacing.action_pause(e["t"], tempo))     # blinds: kort, terwijl de dealer deelt
				else:
					await _delay(0.45)
			"street":
				_sweep()
				if wait_for_presentation:
					await _settle(0.5, 2.5)      # de dealer veegt de inzetten naar de pot
				else:
					await _delay(0.5)
				board_dealt.emit(e["phase"], e["cards"])
				log_line.emit("%s: %s" % [_street_name(e["phase"]), _board_text(e["phase"])])
				if wait_for_presentation:
					await _settle(Pacing.board_pause(e["cards"].size(), tempo), Pacing.settle_cap(true, tempo))
				else:
					await _delay(1.0 if e["cards"].size() == 3 else 0.8)

## Denktijd van een bot voor deze beslissing (Pacing.think_time), met het temperament van de bot.
func think_time(i: int, choice: Dictionary) -> float:
	var style: int = bots[i].style if bots.has(i) else -1
	return Pacing.think_time(choice, hand.legal_actions(i), hand.pot_total(), hand.seats[i].stack, big_blind, style, _ui_rng, tempo)

## Minstens `min_sec` wachten, en daarna (als dat aan staat) tot stem en gebaar klaar zijn, hooguit `cap` seconden.
func _settle(min_sec: float, cap: float) -> void:
	if min_sec > 0.0:
		await _delay(min_sec)
	if not wait_for_presentation or not presentation_busy.is_valid():
		return
	var t0 := Time.get_ticks_msec()
	while presentation_busy.call() and (Time.get_ticks_msec() - t0) < cap * 1000.0:
		await get_tree().process_frame

func _board_text(phase: int) -> String:
	var n := 3 if phase == 2 else (4 if phase == 3 else 5)
	return Card.list_to_str(hand.board.slice(0, n))

func _street_name(phase: int) -> String:
	match phase:
		2: return tr("Flop")
		3: return tr("Turn")
		4: return tr("River")
	return tr("Board")

func _apply_entry(e: Dictionary) -> void:
	if e.has("amount") and e["t"] != "result":
		var s: int = e["seat"]
		disp_stack[s] -= e["amount"]
		disp_bet[s] += e["amount"]

func _sweep() -> void:
	var any := false
	for i in disp_bet.size():
		if disp_bet[i] > 0:
			disp_pot += disp_bet[i]
			disp_bet[i] = 0
			any = true
	if any:
		bets_swept.emit()

func _describe(e: Dictionary) -> String:
	var s: int = e["seat"]
	return LogText.action(e["t"], seat_name(s), s == human_seat, e.get("amount", 0), e.get("to", e.get("amount", 0)))

func pot_display_total() -> int:
	var t := disp_pot
	for b in disp_bet:
		t += b
	return t

func _finish_hand() -> void:
	_sweep()
	await _delay(0.5)
	var res: Dictionary = hand.result
	if res.get("showdown", false):
		var hands := {}      # in showvolgorde: laatste agressor eerst, dan met de klok mee
		var active: Array = []
		for i in table.seats.size():
			if table.seats[i].active():
				active.append(i)
		for i in Showdown.order(active, table.seats.size(), hand.button, hand.last_aggressor):
			hands[i] = table.seats[i].hole.duplicate()
		showdown.emit(hands)
		for i in hands:
			log_line.emit(LogText.shows(seat_name(i), i == human_seat, Card.list_to_str(hands[i]), res["descriptions"].get(i, "")))
		await _delay(Showdown.duration(hands.size()) + 0.3)
	var payouts: Array = res["payouts"]
	for i in payouts.size():
		if payouts[i] > 0:
			var how := ""
			if res.get("showdown", false):
				how = res["descriptions"].get(i, "")
			log_line.emit(LogText.wins(seat_name(i), i == human_seat, payouts[i], how))
	for i in payouts.size():
		disp_stack[i] += payouts[i]
	disp_pot = 0
	hand_finished.emit(res)
	if table.total_chips() != expected_total:
		chip_violations += 1
		GameLog.error("fiches kloppen niet: %d, verwacht %d" % [table.total_chips(), expected_total])
	GameLog.info("hand %d klaar: payouts=%s stacks=%s" % [hands_played, str(payouts), str(_stacks())])
	await _delay(hand_pause)
	while hold:
		await get_tree().process_frame

func _stacks() -> Array:
	var out: Array = []
	for s in table.seats:
		out.append(s.stack)
	return out

# ------------------------------------------------------------------ de mens

func _human_turn(i: int) -> Dictionary:
	_awaiting_human = true
	_turn_token += 1
	var token := _turn_token
	turn_started.emit(i, true, turn_time)
	var timer := get_tree().create_timer(turn_time)
	timer.timeout.connect(func():
		if _awaiting_human and token == _turn_token:
			var can_check: bool = hand.legal_actions(i)["can_check"]
			GameLog.info("tijd om voor %s: automatisch %s (fase %d)" % [seat_name(i), "check" if can_check else "fold", hand.phase])
			log_line.emit(tr("Time is up: automatic check") if can_check else tr("Time is up: automatic fold"))
			human_decided.emit({"action": "check" if can_check else "fold"}))
	var choice: Dictionary = await human_decided
	_awaiting_human = false
	return choice

## Door de UI aangeroepen. Ongeldige keuzes geven invalid_action en de beurt blijft staan.
func submit_human(choice: Dictionary) -> void:
	if not _awaiting_human or hand == null or hand.current != human_seat:
		return
	if not _legal(human_seat, choice):
		invalid_action.emit(tr("That action is not available right now"))
		return
	human_decided.emit(choice)

func _legal(i: int, choice: Dictionary) -> bool:
	var lg: Dictionary = hand.legal_actions(i)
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
