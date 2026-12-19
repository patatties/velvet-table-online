extends Node
## Stuurt PokerTable/PokerHand aan: bots met denkpauze, wachten op de mens, en signalen voor de presentatie.
## Alle tijden lopen via timers (niet per frame). `speed` versnelt pauzes (tests/autoplay).
## De presentatie leest de "disp_*"-toestand: die loopt per actie gelijk met wat het scherm toont,
## ook als het model (hand) al verder is.

const PokerTable = preload("res://core/poker_table.gd")
const Bot = preload("res://core/bot.gd")
const BotProfiles = preload("res://core/bot_profiles.gd")
const CryptoRng = preload("res://core/crypto_rng.gd")
const LogText = preload("res://game/log_text.gd")
const Evaluator = preload("res://core/hand_evaluator.gd")
const Card = preload("res://core/card.gd")
const GameLog = preload("game_log.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const BotWear = preload("res://game/avatar/wear/bot_wear.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const AvatarSocial = preload("res://game/avatar/avatar_social.gd")
const Profile = preload("res://game/store/profile.gd")
const Lineup = preload("res://game/lineup.gd")
const Pacing = preload("res://core/pacing.gd")
const Showdown = preload("res://core/showdown.gd")
const MetaHumanCatalog = preload("res://game/avatar/metahuman_catalog.gd")
const Session = preload("res://game/session.gd")
const Winnings = preload("res://core/winnings.gd")
const Runout = preload("res://core/runout.gd")
const BetRest = preload("bet_rest.gd")
const AllinMoment = preload("allin_moment.gd")
const BigMoment = preload("res://core/big_moment.gd")
const Stakes = preload("res://core/stakes.gd")
const TurnClock = preload("res://game/turn_clock.gd")
const EventQueue = preload("res://game/event_queue.gd")
const Audio = preload("res://game/audio.gd")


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
signal emote_played(seat: int, emote: int, level: int)
signal peek_requested(seat: int)                  # bewust opnieuw kijken van een stoel (review VT-044)
signal _left_table                                       # wordt nooit gegeven, zie _frame
signal fast_forward_changed(mult: float)                # na een eigen fold: weergave versneld (1.0 = normaal)
# PKR flow (CLD-005 / CLD-010): beurtklok/tijdbank, time-out, away/SAT OUT en de gebeurteniswachtrij.
signal turn_timeout(seat: int)                          # beurtklok af: automatisch check (als kan) of fold
signal away_changed(seat: int, away: bool)              # Away / SAT OUT aan of uit (ook automatisch na 2 time-outs)
signal turn_clock_tick(seat: int, remaining: float, bank: float)   # per tik van de eigen beurtklok (HUD)
signal queue_event(record: Dictionary)                  # record uit de gebeurteniswachtrij (start/done/skip/jump/urgent)
signal show_choice(seat: int, shown: bool)              # TOONT / NIET TONEN (naamplaatje, CLD-015/018)

var table
var hand
var bots := {}                 # stoel -> Bot
var human_seat := 0            # de stoel van de speler (altijd stoel 0)
var human_controlled := true   # false bij autoplay: de menselijke stoel wordt door een bot gespeeld
var num_bots := 3
var bot_level := 1             # tafelniveau van de bots (BotProfiles.level_profile)
var opponents: Array = []      # namen die het menu al liet zien (Lineup); leeg = zelf schudden
var start_stack := 1000
var human_stack := -1          # fiches van de speler (Bankroll.sit); -1 = gelijk aan start_stack
var small_blind := 5
var big_blind := 10
var tempo: int = Pacing.Speed.NORMAL   # "Game speed" (Settings.tempo_index): denktijd van bots en pauzes
## Wacht na elke handeling en bordkaart tot stem en gebaar (grotendeels) klaar zijn (presentation_busy), zodat
## niets door elkaar loopt. Uit bij autoplay/--fast/tests: dan de oude vaste, korte pauzes.
const REWARD_CAP := 24.0           # vangnet: nooit langer wachten op het moment na een grote pot
var wait_for_presentation := false
var dealer_busy := Callable()          # () -> bool: de dealer moet nog bordkaarten of een melding uitspreken
var presentation_busy := Callable()     # () -> bool, zie TableView.presentation_busy
var reveal_busy := Callable()           # () -> bool: actie/kaarten op tafel zijn nog niet klaar (TableView.reveal_busy)
var _out_seats: Array = []         # wie uitgeschakeld is maar nog aan tafel zit (zie tell_out)
var reward_busy := Callable()      # het moment na een grote pot of uitschakeling loopt nog (RewardMoment)
var payout_busy := Callable()            # () -> bool: gaat de pot nog naar de winnaar(s) (WinChips.busy)
var bet_rest := Callable()               # () -> float: hoe lang de laatste inzet nog moet blijven liggen (TableView.bet_rest_left)
var _runout_next := false                # tijdens een runout geklikt: de volgende kaart komt meteen
var _hands_shown := false                # all-in-runout: de handen liggen al open voordat het bord compleet is
var stakes := 1.0                        # belang van de lopende hand (core/stakes.gd, 0 klein .. 1 groot): bepaalt hoeveel stilte een runout krijgt
var show_rate := 1.0                     # tempofactor voor het omdraaien van de handen (Showdown.rate)
var log_tempo := false                  # testmodus: per handeling de tijd sinds de vorige in het log ("TEMPO")
var _last_act_ms := 0
## "After I fold" (Pacing.AfterFold): na een eigen fold de rest van de hand kijken, versneld of doorspoelen.
var after_fold: int = Pacing.AfterFold.FAST_FORWARD
var ff_in_autoplay := false             # tests: ook bij autoplay de eigen (bot)stoel als "ik" behandelen
var ff_mult := 1.0                      # huidige versnelling van de weergave (TableView.spd leest dit ook)
var _skip_requested := false
var _hand_live := false                 # hand wordt nog afgespeeld (tot hand_finished)
var _hand_t0 := 0
## Tot wanneer (ms) de volgende handeling nog op stem en gebaar van de vorige mag wachten. De bot die aan de beurt is,
## denkt intussen al na: denktijd en het uitpraten van de vorige lopen gelijk op (niet meer na elkaar).
var _busy_until := 0
var hand_pause := 3.0
var turn_time := 20.0                     # basisbeurt van de mens (PKR CLD-005; --turn-time overschrijft)
var turn_clock := TurnClock.new()         # beurtklok + tijdbank (API voor HUD: remaining/bank/time-out/away)
var clock_manual := false                 # tests: klok loopt niet op de frameklok maar via advance_clock(dt)
var event_queue := EventQueue.new()       # PKR CLD-010: presentatie-wachtrij (animatie/camera/audio)
var use_event_queue := true               # controller zet presentaties in de rij (later op game.gd aan te sluiten)
var queue_auto_tick := true               # _process laat de rij met de frameklok lopen
var away := false                         # speler staat Away / SAT OUT (handmatig of na 2 time-outs)
# PKR-opties (CLD-014): sessiegebonden, geen nieuwe instellingen. `options` spiegelt de vier HUD-knoppen.
var options := {"away": false, "muck": true, "uncalled": true, "autoblinds": true}
var muck_losing := true                   # ALWAYS MUCK LOSING HANDS: verliezende showdown-hand niet tonen
var never_show_uncalled := true           # NEVER SHOW UNCALLED HANDS: niet-gecallde winnende hand verborgen
var auto_post_blinds := true              # AUTO POST BLINDS: blinds worden altijd automatisch geplaatst
var last_show_choice := -1                # 1 = TOONT, 0 = NIET TONEN (laatste keuze van de mens)
var _clock_seat := -1
var speed := 1.0
var max_hands := 0             # 0 = tot er een winnaar is
var rng_seed := -1
var appearances: Array = []       # per stoel: AvatarAppearance (mens = eigen personage, bots = preset met dezelfde naam)
var _last_social := -99.0
var hold := false              # presentatie (screenshot) kan de flow even vasthouden
var menu_pause := false        # spelmenu open: bots wachten (hold) en de beurtklok van de mens staat stil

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
	table.add_seat(tr("You"), human_stack if human_stack >= 0 else start_stack)
	var me = AvatarStore.load_current()
	var names := AvatarAppearance.bot_names([me.model])     # niet de look van de mens en niet die van de dealer
	# gezaaid: dezelfde seed geeft dezelfde tegenstanders (hun speelstijl hoort bij hun naam), en zo verschillend mogelijk
	names = BotProfiles.cast(names, _bot_rng(77))
	if not opponents.is_empty():
		names = Lineup.seat_names(opponents, names, names.size())      # wie het menu liet zien, zit er ook echt
	MetaHumanCatalog.seat_name_first(names, Session.metahuman_seat - 1, Session.metahuman_id)
	for i in num_bots:
		var s: int = table.add_seat(names[i], start_stack)
		bots[s] = Bot.new(i % 3, _bot_rng(i), names[i], bot_level)
	if not human_controlled:
		bots[0] = Bot.new(0, _bot_rng(99), "", bot_level)
	var look_rng := RandomNumberGenerator.new()      # eigen toeval: het denktempo van de bots blijft bij dezelfde seed gelijk
	look_rng.seed = hash(_ui_rng.seed)
	appearances = [me]
	for i in range(1, table.seats.size()):
		var pr = AvatarAppearance.preset_by_name(table.seats[i].name)
		appearances.append(BotWear.dress(pr, look_rng) if pr != null else AvatarAppearance.presets()[i % AvatarAppearance.presets().size()])
	expected_total = table.total_chips()
	disp_stack = []
	disp_bet = []
	for s in table.seats:
		disp_stack.append(s.stack)
		disp_bet.append(0)
	turn_clock.reset_session()
	turn_clock.base = turn_time
	away = false
	options["away"] = false
	for s in table.seats:
		s.sit_out = false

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
	var level: int = Profile.current().emote_level(e)      # 0 = onbekend of niet van de speler
	if level == 0:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_social < 0.8:
		return
	_last_social = now
	Profile.current().count_emote(e)
	emote_played.emit(human_seat, e, level)

## Bewust opnieuw kijken (review VT-044): de eigen stoel geeft het openbare kijkgebaar (lokaal: aan de tafel).
func human_peek() -> void:
	peek_requested.emit(human_seat)

func is_human(i: int) -> bool:
	return human_controlled and i == human_seat

## Een beeld verder. Is de tafel intussen verlaten (de scene is al uit de boom, maar nog niet vrijgegeven), dan gaat wat hier
## wachtte niet meer verder: alle wachtlussen hieronder stoppen zo vanzelf.
func _frame() -> void:
	if is_inside_tree():
		await get_tree().process_frame
	if not is_inside_tree():
		await _left_table

func _delay(sec: float) -> void:
	if is_inside_tree():
		await get_tree().create_timer(sec / maxf(speed * ff_mult, 0.01)).timeout
	if not is_inside_tree():
		await _left_table

func _run() -> void:
	await _frame()
	while is_inside_tree():
		if max_hands > 0 and hands_played >= max_hands:
			break
		if table.players_ready() < 2:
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
	elif human_controlled and away and table.players_ready() < 2:
		reason = "sat_out"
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
	turn_clock.note_hand_played()
	_log_idx = 0
	_skip_requested = false
	_hands_shown = false
	_runout_next = false
	stakes = 0.0
	show_rate = 1.0
	_hand_live = true
	_set_ff(1.0)
	_hand_t0 = Time.get_ticks_msec()
	for i in table.seats.size():
		disp_stack[i] = hand.start_stacks[i]
		disp_bet[i] = 0
	disp_pot = 0
	log_line.emit(tr("--- Hand %d, button: %s ---") % [hands_played, seat_name(hand.button)])
	GameLog.info("hand %d: knop=%s stacks=%s" % [hands_played, seat_name(hand.button), str(hand.start_stacks)])
	hand_started.emit(hand)
	await _delay(0.9)
	await _flush_log()
	# de dealer deelt nog: de eerste bot denkt al na, maar handelt pas als de kaarten liggen; moet de mens als eerste,
	# dan wacht het actiepaneel niet op de dealer (zijn kaarten staan al in de HUD)
	_busy_until = 0 if _human_up_next() else Time.get_ticks_msec() + 4000
	var guard := 0
	while not hand.is_over():
		guard += 1
		if guard > 500:
			GameLog.error("hand loopt vast")
			break
		var i: int = hand.current
		var choice: Dictionary
		# beurt, pot, stacks en acties horen bij dezelfde stand van de hand: pas vrijgeven als de tafel dat ook toont
		# (chips gecalld, bordkaarten open, eigen kaarten gedeeld). Anders staat "to act" al naast de oude pot.
		await _await_reveal()
		if is_human(i):
			choice = await _human_turn(i)
		else:
			turn_started.emit(i, false, 0.0)
			while hold:
				await _frame()
			# eerst beslissen (de toestand verandert niet terwijl de bot nadenkt), dan zo lang nadenken als bij die
			# beslissing past: een check gaat snel, een grote inzet duurt langer
			choice = bots[i].decide(hand, i)
			if not _legal(i, choice):
				choice = {"action": "check" if hand.legal_actions(i)["can_check"] else "fold"}
			await _delay(think_time(i, choice))
			await _await_presentation()       # wat er nog te horen/zien is van de vorige handeling
			while hold:
				await _frame()
		turn_ended.emit(i)
		if not hand.act(i, choice.get("action", "fold"), choice.get("amount", 0)):
			GameLog.warn("ongeldige actie van %s: %s (%s)" % [seat_name(i), str(choice), hand.last_error])
			if not hand.act(i, "check"):
				hand.act(i, "fold")
		await _flush_log()
	await _await_presentation()
	await _finish_hand()

## De blinds (post_sb/post_bb) als één stap: beide inzetten worden samen verwerkt en gelegd; pas als ze op tafel
## liggen verschijnen de logregels en gaat de beurt naar de eerste speler. Zo zie je nooit "Victor 1.000, pot 0"
## terwijl het log al zegt dat hij zijn big blind heeft geplaatst.
func _flush_blinds(first: Dictionary) -> void:
	var batch: Array = [first]
	while _log_idx < hand.action_log.size() and str(hand.action_log[_log_idx].get("t", "")).begins_with("post_"):
		batch.append(hand.action_log[_log_idx])
		_log_idx += 1
	# R2-034: eerst beide blinds boeken, dan pas melden. Zo gaat de pot in één stap van 0 naar 15 en staan de stacks
	# van beide blinds in dezelfde stand (935 / 1.045) als het eerste blindlabel verschijnt.
	for e in batch:
		_apply_entry(e)
		stakes = _stakes_now()
	for e in batch:
		if log_tempo:
			var now := Time.get_ticks_msec()
			GameLog.info("TEMPO stoel %d %s na %.2f s" % [e["seat"], e["t"], (now - _last_act_ms) / 1000.0])
			_last_act_ms = now
		action_taken.emit(e["seat"], e)
	var waited := await _await_reveal()
	for e in batch:
		log_line.emit(_describe(e))
	if not waited:
		await _delay(0.45 if not wait_for_presentation else Pacing.action_pause("post_bb", tempo))

## Wacht tot wat de tafel toont bij is (TableView.reveal_busy): gehanteerde fiches liggen op hun plek, de
## bordkaarten zijn open en de eigen kaarten zijn gedeeld. true = er was een tafel om op te wachten.
func _await_reveal() -> bool:
	if not reveal_busy.is_valid():
		return false
	var t0 := Time.get_ticks_msec()
	while is_inside_tree() and reveal_busy.is_valid() and reveal_busy.call() and Time.get_ticks_msec() - t0 < 6000:
		var tree := get_tree()
		if tree == null:
			return false
		await tree.process_frame
	if not is_inside_tree():
		return false            # weg van tafel (change_scene) terwijl we wachtten: niets meer melden
	if reveal_busy.is_valid() and reveal_busy.call():
		GameLog.warn("tafel bleef achter bij de hand: beurt gaat toch door")
	return true

func _flush_log() -> void:
	while _log_idx < hand.action_log.size():
		var e: Dictionary = hand.action_log[_log_idx]
		_log_idx += 1
		if str(e["t"]).begins_with("post_"):
			# beide blinds als één stap: ze gaan samen naar de pot en de boeken zijn pas bij als ze er liggen
			await _flush_blinds(e)
			continue
		match e["t"]:
			"fold", "check", "call", "bet", "raise", "allin":
				_apply_entry(e)
				stakes = _stakes_now()
				if log_tempo:
					var now := Time.get_ticks_msec()
					GameLog.info("TEMPO stoel %d %s na %.2f s" % [e["seat"], e["t"], (now - _last_act_ms) / 1000.0])
					_last_act_ms = now
				action_taken.emit(e["seat"], e)
				enqueue_presentation(str(e["t"]), Pacing.action_settle_estimate(str(e["t"]), tempo), "anim", {"seat": e["seat"]})
				log_line.emit(_describe(e))
				if e["t"] == "fold" and e["seat"] == human_seat:
					_on_own_fold()
				if wait_for_presentation and AllinMoment.is_allin(self, e["seat"], e):
					# alleen bij een all-in: even stilte aan tafel
					await _delay((Runout.ALLIN_HUMAN_HOLD if _human_up_next() else Runout.ALLIN_HOLD) * Runout.soften(stakes))
				if wait_for_presentation and _human_up_next():
					_busy_until = 0
					await _delay(Pacing.human_next_pause(e["t"]))      # de mens is aan de beurt: niet op stem/gebaar wachten
				elif wait_for_presentation and not e["t"].begins_with("post_"):
					await _delay(Pacing.action_pause(e["t"], tempo))
					_busy_until = Time.get_ticks_msec() + int(Pacing.settle_cap(false, tempo) * 1000.0)
				elif wait_for_presentation:
					await _delay(Pacing.action_pause(e["t"], tempo))     # blinds: kort, terwijl de dealer deelt
				else:
					await _delay(0.45)
			"street":
				_busy_until = 0
				var brisk := Runout.pending(hand.action_log, _log_idx - 1) and not Runout.waits_for_dealer(stakes)
				var rested := await _rest_bets()      # de laatste inzet ligt eerst even voor de speler
				var any := _sweep()
				if wait_for_presentation and _human_up_next():
					await _delay(0.5 if any else 0.1)            # vegen loopt door terwijl de mens al kan kiezen
				elif wait_for_presentation and brisk:
					if any:
						await _delay(0.45)                       # runout om weinig: niet op stemmen en de dealer wachten
				elif wait_for_presentation:
					# de dealer veegt de inzetten naar de pot; wat hiervoor al gewacht is, gaat van het uitpraten af
					await _settle(0.45 if any else 0.1, maxf(0.35, 1.1 - rested))
				else:
					await _delay(0.5)
				if Runout.pending(hand.action_log, _log_idx - 1):
					# niemand kan meer inzetten: eerst alle handen open, dan het bord kaart voor kaart
					if not _hands_shown:
						show_rate = Showdown.rate(stakes)
						await _open_hands(_board_count(e["phase"]) - e["cards"].size())
						await _runout_wait(Runout.OPEN_PAUSE * Runout.soften(stakes))
					if Runout.waits_for_dealer(stakes):
						await _wait_dealer()
					await _runout_wait(Runout.breath(e["phase"], stakes))
					_runout_next = false
				if not _hands_shown or Runout.waits_for_dealer(stakes):
					await _wait_dealer()
				board_dealt.emit(e["phase"], e["cards"])
				enqueue_presentation("board_%d" % e["phase"], Pacing.board_settle_estimate(e["cards"].size(), tempo), "anim", {"phase": e["phase"]})
				log_line.emit("%s: %s" % [_street_name(e["phase"]), _board_text(e["phase"])])
				if wait_for_presentation and _human_up_next():
					await _delay(Pacing.human_board_pause(e["cards"].size()))
				elif _hands_shown and wait_for_presentation and not Runout.waits_for_dealer(stakes):
					# kleine pot: de kaarten volgen elkaar vlot op
					# (versneld na een eigen fold: de kaarten blijven te volgen)
					await _runout_wait(Runout.street_secs(e["cards"].size()) * Pacing.pause_factor(tempo) * maxf(1.0, ff_mult / Runout.FOLDED_MAX))
				elif _hands_shown and wait_for_presentation:
					await _runout_wait(Pacing.board_pause(e["cards"].size(), tempo))
					if not _runout_next:
						_busy_until = Time.get_ticks_msec() + int(Pacing.settle_cap(true, tempo) * 1000.0)
				elif wait_for_presentation:
					# de dealer noemt de kaarten; de volgende bot denkt intussen al na
					await _delay(Pacing.board_pause(e["cards"].size(), tempo))
					_busy_until = Time.get_ticks_msec() + int(Pacing.settle_cap(true, tempo) * 1000.0)
				else:
					await _delay(1.0 if e["cards"].size() == 3 else 0.8)

## Denktijd van een bot voor deze beslissing (Pacing.think_time), met het temperament van de bot.
func think_time(i: int, choice: Dictionary) -> float:
	var style: int = bots[i].style if bots.has(i) else -1
	return Pacing.think_time(choice, hand.legal_actions(i), hand.pot_total(), hand.seats[i].stack, big_blind, style, _ui_rng, tempo,
		Pacing.checks_this_street(hand.action_log))

## Wacht (hooguit tot _busy_until) tot stem en gebaar van de vorige handeling klaar zijn.
func _await_presentation() -> void:
	var until := _busy_until
	_busy_until = 0
	if not wait_for_presentation or not presentation_busy.is_valid() or ff_mult > 1.0:
		return
	while presentation_busy.call() and Time.get_ticks_msec() < until:
		await _frame()

## Het volgende bord komt pas als de dealer de vorige kaarten helemaal heeft genoemd (ook bij all-in runouts en na een
## eigen fold): liever even wachten dan dat beeld en tekst uit elkaar lopen. Veiligheidsgrens 15 s.
func _wait_dealer() -> void:
	if not wait_for_presentation or not dealer_busy.is_valid():
		return
	var t0 := Time.get_ticks_msec()
	while dealer_busy.call() and not _runout_next and Time.get_ticks_msec() - t0 < 15000:
		await _frame()

## Wachten tijdens een all-in-runout: staat het spelmenu open, dan staat ook het bord stil; een klik gaat meteen door.
func _runout_wait(sec: float) -> void:
	var left := sec
	while (left > 0.0 and not _runout_next) or hold:
		await _frame()
		if not hold:
			left -= get_process_delta_time() * speed * ff_mult

## Klik of toets tijdens een runout: niet langer op de volgende kaart wachten. false = er loopt geen runout.
func next_runout_card() -> bool:
	if not _hands_shown or not _hand_live or finished:
		return false
	_runout_next = true
	return true

## Minstens `min_sec` wachten, en daarna (als dat aan staat) tot stem en gebaar klaar zijn, hooguit `cap` seconden.
func _settle(min_sec: float, cap: float) -> void:
	if min_sec > 0.0:
		await _delay(min_sec)
	if not wait_for_presentation or not presentation_busy.is_valid() or ff_mult > 1.0:
		return      # versneld (na een eigen fold): niet op stemmen wachten, de oudste vallen vanzelf weg
	var t0 := Time.get_ticks_msec()
	while presentation_busy.call() and (Time.get_ticks_msec() - t0) < cap * 1000.0:
		await _frame()

## "X is out of chips and leaves the table": pas op het moment dat hij opstaat (RewardMoment). -1 = iedereen die nog open staat.
func tell_out(seat := -1) -> void:
	for i in _out_seats.duplicate():
		if seat < 0 or i == seat:
			_out_seats.erase(i)
			log_line.emit(LogText.out(seat_name(i), i == human_seat and human_controlled))

func _board_count(phase: int) -> int:
	return 3 if phase == 2 else (4 if phase == 3 else 5)

func _board_text(phase: int) -> String:
	return Card.list_to_str(hand.board.slice(0, _board_count(phase)))

## De laatste inzet even laten liggen voor het vegen (versneld alleen het all-in-shot afwachten; niet in de snelle testmodus).
func _rest_bets() -> float:
	if not wait_for_presentation:
		return 0.0
	return await BetRest.wait(self, bet_rest, speed)

## Alle handen open in showvolgorde (laatste agressor eerst, dan met de klok mee), met de handnamen bij de `n_board`
## bordkaarten die er dan liggen.
func _open_hands(n_board: int) -> void:
	# ALWAYS MUCK LOSING HANDS (CLD-014): verliest de mens een gewone showdown (niet all-in, niet al open),
	# dan gaat zijn hand niet mee de tafel op. De eigen kaarten blijven voor hemzelf zichtbaar.
	var hide := -1
	if not _hands_shown and muck_losing and human_controlled and hand != null and hand.is_over() \
			and bool(hand.result.get("showdown", false)) and human_seat < table.seats.size():
		var hs = table.seats[human_seat]
		if hs.in_hand and not hs.folded and not hs.all_in and not Winnings.winners(hand.result).has(human_seat):
			hide = human_seat
	_hands_shown = true
	var hands := {}
	var active: Array = []
	for i in table.seats.size():
		if table.seats[i].active():
			active.append(i)
	for i in Showdown.order(active, table.seats.size(), hand.button, hand.last_aggressor):
		if i == hide:
			continue
		hands[i] = table.seats[i].hole.duplicate()
	var names: Dictionary = Runout.names(hands, hand.board.slice(0, n_board))
	showdown.emit(hands)
	for i in hands:
		log_line.emit(LogText.shows(seat_name(i), i == human_seat, Card.list_to_str(hands[i]), names.get(i, "")))
	await _delay((Showdown.duration(hands.size()) + 0.3) * show_rate)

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

func _describe(e: Dictionary) -> String:
	var s: int = e["seat"]
	return LogText.action(e["t"], seat_name(s), s == human_seat, e.get("amount", 0), e.get("to", e.get("amount", 0)))

func pot_display_total() -> int:
	var t := disp_pot
	for b in disp_bet:
		t += b
	return t

## Het belang van de hand zoals hij er nu voor staat (het model kan de uitbetaling al bij de stacks hebben geteld).
func _stakes_now() -> float:
	return Stakes.of(table.seats, big_blind, [human_seat] if human_controlled else [], hand.result["payouts"] if hand.is_over() else [])

func _finish_hand() -> void:
	var res: Dictionary = hand.result
	stakes = _stakes_now()
	if _hands_shown:
		await _runout_wait(Runout.RIVER_HOLD * Runout.soften(stakes))      # de handen lagen al open: de river even laten landen
	else:
		await _rest_bets()
		_sweep()
		await _delay(0.5)
		if res.get("showdown", false):
			await _open_hands(5)
	var payouts: Array = res["payouts"]
	var won := Winnings.won(res)
	var refunds := Winnings.refunds(res)
	for i in payouts.size():
		disp_stack[i] += payouts[i]
	disp_pot = 0
	_hand_live = false
	# na een eigen fold (fast-forward/skip) gaat ook de uitbetaling versneld; daarna weer het gewone tempo
	var ff_payout := ff_mult > 1.0
	if not ff_payout:
		_set_ff(1.0)
	hand_finished.emit(res)
	# na de uitslag, zodat de HUD de regel kan vasthouden tot de fiches bij de winnaar zijn
	for i in payouts.size():
		if won[i] > 0:
			var how: String = res["descriptions"].get(i, "") if res.get("showdown", false) else ""
			log_line.emit(LogText.wins(seat_name(i), i == human_seat, won[i], how))
		if refunds[i] > 0:
			log_line.emit(LogText.returned(seat_name(i), i == human_seat, refunds[i]))
	_out_seats = BigMoment.busts(res, table.seats)
	if human_controlled:
		tell_out(human_seat)
	if not wait_for_presentation:
		tell_out()
	if table.total_chips() != expected_total:
		chip_violations += 1
		GameLog.error("fiches kloppen niet: %d, verwacht %d" % [table.total_chips(), expected_total])
	GameLog.info("hand %d klaar: payouts=%s stacks=%s" % [hands_played, str(payouts), str(_stacks())])
	if log_tempo:
		GameLog.info("HANDDUUR hand %d: %.1f s (tot de uitslag)" % [hands_played, (Time.get_ticks_msec() - _hand_t0) / 1000.0])
	if ff_payout:
		# wachten tot de (versnelde) uitbetaling klaar is; zonder payout_busy op de hele presentatie, korter
		var busy: Callable = payout_busy if payout_busy.is_valid() else presentation_busy
		var cap := 4000 if payout_busy.is_valid() else 1500
		var t0 := Time.get_ticks_msec()
		while busy.is_valid() and busy.call() and Time.get_ticks_msec() - t0 < cap:
			await _frame()
		_set_ff(1.0)        # de pauze tot de volgende hand weer in het gewone tempo
	await _delay(Pacing.hand_gap(hand_pause, res.get("showdown", false), stakes, ff_payout))
	# de pot gaat nog naar de winnaar(s) of de dealer is nog aan het woord: de volgende hand wacht daarop, met een bovengrens.
	# Een "Thank you" van een speler mag over het delen heen klinken.
	await _await_payout(3.0)
	# grote pot of uitschakeling: de volgende hand begint pas als het moment voorbij is en de banner weg is
	var t_rw := 0.0
	while wait_for_presentation and reward_busy.is_valid() and reward_busy.call() and t_rw < REWARD_CAP:
		await _frame()
		t_rw += get_process_delta_time()
	tell_out()
	while hold:
		await _frame()

func _await_payout(cap: float) -> void:
	if not wait_for_presentation:
		return
	if not payout_busy.is_valid():
		await _settle(0.0, cap)
		return
	var t0 := Time.get_ticks_msec()
	while (payout_busy.call() or (dealer_busy.is_valid() and dealer_busy.call())) and Time.get_ticks_msec() - t0 < cap * 1000.0:
		await _frame()

func _stacks() -> Array:
	var out: Array = []
	for s in table.seats:
		out.append(s.stack)
	return out

# ------------------------------------------------------------------ de mens

## Is de mens als volgende aan de beurt, zonder dat er nog iets (bordkaarten) tussen zit?
func _human_up_next() -> bool:
	if hand == null or hand.is_over() or _log_idx < hand.action_log.size():
		return false
	return is_human(hand.current)

## Heeft de eigen stoel deze hand gefold?
func own_folded() -> bool:
	return hand != null and human_seat < hand.seats.size() and hand.seats[human_seat].folded \
		and (human_controlled or ff_in_autoplay)

func _on_own_fold() -> void:
	if human_controlled or ff_in_autoplay:
		_set_ff(Pacing.view_mult(after_fold, true, _skip_requested))

## "Skip to next hand" (knop of toets N): alleen na een eigen fold; de rest van de hand speelt in een flits uit.
func skip_hand() -> void:
	if not own_folded() or finished or not _hand_live:
		return
	_skip_requested = true
	_set_ff(Pacing.view_mult(after_fold, true, true))

## Kan "Skip to next hand" nu (gefold, hand loopt nog, nog niet aan het doorspoelen)?
func can_skip() -> bool:
	return own_folded() and _hand_live and ff_mult < Pacing.SKIP_SPEED

func _set_ff(m: float) -> void:
	if is_equal_approx(m, ff_mult):
		return
	ff_mult = m
	if log_tempo:
		GameLog.info("FASTFORWARD x%.1f" % m)
	fast_forward_changed.emit(m)

func _human_turn(i: int) -> Dictionary:
	if away:
		# Away / SAT OUT: geen klok, meteen vouwen (de speler zit niet meer aan de hand; CLD-005)
		GameLog.info("away: %s vouwt automatisch (fase %d)" % [seat_name(i), hand.phase])
		return {"action": "fold"}
	_awaiting_human = true
	_turn_token += 1
	var token := _turn_token
	_clock_seat = i
	# PKR CLD-005: beurt = basis (20 s) + tijdbank (30..60 s). De controller bezit de klok en de tikken; de tafel
	# krijgt 0.0 en plant geen tweede klok meer. turn_clock_tick/turn_started voeden de HUD-tijdbalk en naamplaatjes.
	var total: float = turn_clock.begin(turn_time)
	turn_started.emit(i, true, 0.0)
	turn_clock_tick.emit(i, turn_clock.remaining(), turn_clock.bank_available())
	if use_event_queue:
		# eigen beurt wacht nooit: alles wat nog in de presentatierij staat vervalt meteen (CLD-010)
		for rec in event_queue.begin_own_turn():
			queue_event.emit(rec)
	_emit_queue_rush()
	_turn_clock(i, token, total)
	var choice: Dictionary = await human_decided
	_awaiting_human = false
	turn_clock.stop()
	if use_event_queue:
		event_queue.end_own_turn()
	return choice

## Beurtklok van de mens. Staat het spelmenu open (menu_pause), dan loopt de tijd niet door.
## `clock_manual` (tests): de klok loopt niet op de frameklok; de test roept advance_clock(dt) aan.
func _turn_clock(i: int, token: int, _secs: float) -> void:
	while is_inside_tree() and _awaiting_human and token == _turn_token and turn_clock.active():
		await _frame()
		if not _awaiting_human or token != _turn_token:
			return
		if clock_manual or menu_pause:
			continue
		var r := advance_clock(get_process_delta_time())
		if r.get("timed_out", false):
			return

## Laat de eigen beurtklok `dt` seconden lopen (ook bruikbaar in tests: clock_manual = true). Geeft de stand:
## {remaining, base_left, bank_left, in_bank, cues, timed_out}. Speelt de tikken (time_warn/time_tick) af.
func advance_clock(dt: float) -> Dictionary:
	if not _awaiting_human or not turn_clock.active():
		return {"remaining": turn_clock.remaining(), "base_left": turn_clock.base_left(), "bank_left": turn_clock.bank_left(),
			"in_bank": false, "cues": [], "timed_out": false}
	var r: Dictionary = turn_clock.tick(dt)
	for ev in r.get("cues", []):
		Audio.event(str(ev))
	var seat := _clock_seat
	turn_clock_tick.emit(seat, float(r["remaining"]), float(r["bank_left"]))
	if bool(r.get("timed_out", false)):
		_on_turn_timeout(seat, _turn_token)
	return r

## Time-out: check als dat kan, anders fold. Twee time-outs op rij zetten de speler automatisch Away / SAT OUT.
func _on_turn_timeout(i: int, token: int) -> void:
	if not _awaiting_human or token != _turn_token or hand == null or hand.is_over():
		return
	var can_check: bool = hand.legal_actions(i)["can_check"]
	var now_away: bool = turn_clock.record_timeout()
	var action := "check" if can_check else "fold"
	GameLog.info("tijd om voor %s: automatisch %s (fase %d), time-out %d op rij" % [seat_name(i), action, hand.phase, turn_clock.timeouts_streak])
	log_line.emit(tr("Time is up: automatic check") if can_check else tr("Time is up: automatic fold"))
	turn_timeout.emit(i)
	if now_away and not away:
		_apply_away(true, true)
		log_line.emit(tr("%s is sitting out after repeated time-outs.") % (tr("You") if human_controlled and i == human_seat else seat_name(i)))
	human_decided.emit({"action": action})

## Door de UI aangeroepen. Ongeldige keuzes geven invalid_action en de beurt blijft staan.
func submit_human(choice: Dictionary) -> void:
	if not _awaiting_human or hand == null or hand.current != human_seat:
		return
	if not _legal(human_seat, choice):
		invalid_action.emit(tr("That action is not available right now"))
		return
	turn_clock.record_action()
	human_decided.emit(choice)

# ------------------------------------------------------------------ beurtklok/tijdbank en away (API voor HUD/game)

## Resterende seconden van de eigen beurt (basis + tijdbank); 0 als de klok niet loopt.
func turn_clock_remaining() -> float:
	return turn_clock.remaining()

## Huidige tijdbank (seconden die nog beschikbaar zijn; groeit +5 per 10 handen tot max 60).
func turn_clock_bank() -> float:
	return turn_clock.bank_available()

## Basisbeurt in seconden (default 20).
func turn_clock_base() -> float:
	return turn_clock.base

func turn_clock_active() -> bool:
	return _awaiting_human and turn_clock.active()

func turn_clock_in_bank() -> bool:
	return turn_clock.in_bank()

## Aantal time-outs op rij van de speler (twee = automatisch Away/SAT OUT).
func turn_timeout_streak() -> int:
	return turn_clock.timeouts_streak

## Momenten (seconden na begin van de beurt) van waarschuwing + tikken; voor de HUD-tijdbalk.
func turn_clock_cues() -> Array:
	return TurnClock.cue_plan(TurnClock.total_seconds(turn_clock.base, turn_clock.bank))

## Staat deze stoel Away / SAT OUT? (standaard: de menselijke stoel)
func is_away(seat := -1) -> bool:
	var s: int = human_seat if seat < 0 else seat
	if s == human_seat and human_controlled:
		return away
	return s >= 0 and s < table.seats.size() and table.seats[s].sit_out

## Away/SAT OUT aan of uit (HUD-optie "Away from table", of automatisch na twee time-outs).
func set_away(flag: bool) -> void:
	_apply_away(flag, false)

func _apply_away(flag: bool, automatic: bool) -> void:
	if flag == away and table != null and human_seat < table.seats.size() and table.seats[human_seat].sit_out == flag:
		return
	away = flag
	if not flag:
		turn_clock.set_away(false)
	elif automatic:
		turn_clock.away = true
	else:
		turn_clock.set_away(true)
	if table != null and human_seat >= 0 and human_seat < table.seats.size():
		table.seats[human_seat].sit_out = flag
	options["away"] = flag
	away_changed.emit(human_seat, flag)

# ------------------------------------------------------------------ opties en show-keuze (CLD-014/015)

## Dunne controller-API voor de vier HUD-opties: AWAY FROM TABLE, ALWAYS MUCK LOSING HANDS,
## NEVER SHOW UNCALLED HANDS, AUTO POST BLINDS. Onbekende id's worden alleen onthouden.
func set_option(id: String, on: bool) -> void:
	if not options.has(id):
		return
	options[id] = on
	match id:
		"away":
			set_away(on)
		"muck":
			set_muck_losing(on)
		"uncalled":
			set_never_show_uncalled(on)
		"autoblinds":
			set_auto_post_blinds(on)

func option_on(id: String) -> bool:
	return bool(options.get(id, false))

func set_muck_losing(on: bool) -> void:
	muck_losing = on
	options["muck"] = on

func set_never_show_uncalled(on: bool) -> void:
	never_show_uncalled = on
	options["uncalled"] = on

## Auto post blinds: deze tafel plaatst de blinds sowieso altijd automatisch; de vlag houdt de HUD-optie bij.
func set_auto_post_blinds(on: bool) -> void:
	auto_post_blinds = on
	options["autoblinds"] = on

## TOONT / NIET TONEN: keuze van de mens bij de showdown. Meldt het naamplaatje via `show_choice` en de logregel;
## de HUD toont de status (de interactieve 3 s-keuze is nog geen blokkerende flow-stap).
func choose_show(shown: bool, seat := -1) -> void:
	var s: int = human_seat if seat < 0 else seat
	last_show_choice = 1 if shown else 0
	show_choice.emit(s, shown)
	var who: String = tr("You") if human_controlled and s == human_seat else seat_name(s)
	log_line.emit((tr("%s shows the hand.") if shown else tr("%s mucks the hand.")) % who)

# ------------------------------------------------------------------ gebeurteniswachtrij (CLD-010, API voor game/view)

## Zet een presentatie in de wachtrij (animatie/camera/audio). Directe soorten (hud/log/chat) geven "direct"
## en moeten meteen getoond worden. Geeft "queued" of "direct".
func enqueue_presentation(name: String, dur: float, kind := "anim", data = {}) -> String:
	if not use_event_queue:
		return "direct"
	return event_queue.enqueue({"name": name, "dur": maxf(dur, 0.0), "kind": kind, "data": data})

## Eigen beurt / urgente presentatie: mag nooit wachten; de rest van de rij vervalt (eindtoestand).
func enqueue_urgent(ev: Dictionary) -> String:
	return event_queue.push_urgent(ev)

## Laat de wachtrij `dt` seconden lopen; geeft de records (start/done/skip/jump/urgent) en meldt ze op queue_event.
## Koppelt de inhaalstand aan Audio.rush (bij inhalen wordt niet-prioritair geluid overgeslagen).
func presentation_tick(dt: float) -> Array:
	var out: Array = event_queue.tick(dt)
	for rec in out:
		queue_event.emit(rec)
	_emit_queue_rush()
	return out

func presentation_backlog() -> float:
	return event_queue.backlog()

func presentation_rate() -> float:
	return event_queue.rate()

## Stand van de wachtrij voor tests/HUD: 0 = rust, 1 = normaal, 2 = inhalen (2x), 3 = springen naar eindtoestand.
func presentation_state() -> int:
	if event_queue.should_jump():
		return 3
	if event_queue.should_rush():
		return 2
	return 1 if event_queue.busy() else 0

func _emit_queue_rush() -> void:
	Audio.rush = use_event_queue and event_queue.should_rush()

func _process(delta: float) -> void:
	if queue_auto_tick and use_event_queue and not event_queue.is_empty():
		presentation_tick(delta)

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
