extends Node
## Personages spreken aan tafel hun handelingen uit ("Check.", "Raise.", "All in!") en zeggen af
## en toe iets (begroeting, "Nice hand.", "Thank you."), zodat het spel ook op geluid te volgen is.
## Elke stoel heeft een eigen stem (Voice.assign) en een eigen ruimtelijke speler bij het hoofd; een bedrag wordt
## uit losse woordgroepen samengesteld (Voice.number_keys) die zonder pauze na elkaar spelen.
## Instellingen: Settings.voice_mode (0 handelingen + praat, 1 alleen handelingen, 2 uit) en het stemvolume.

const Voice = preload("voice.gd")
const Audio = preload("audio.gd")
const Settings = preload("settings.gd")
const Session = preload("session.gd")
const GameLog = preload("game_log.gd")
const Runout = preload("res://core/runout.gd")
const Winnings = preload("res://core/winnings.gd")

const HEAD := Vector3(0.0, 1.22, 0.05)   # ongeveer de mond van een zittend personage, in de stoel-ruimte
const GAP := 0.035                        # tussen woordgroepen van één zin (s)

static var force := false                 # tests: ook headless afspelen (geluid gaat dan naar de dummy-driver)

var view                                  # TableView
var voices: Array = []                    # stoel -> stem-id
var own: Array = []                       # stoel -> bool: eigen ingesproken stem (alleen de eigen stoel 0)
var _players: Array = []                  # stoel -> AudioStreamPlayer3D
var _queue: Array = []                    # stoel -> nog te spelen clip-namen
var _talking: Array = []                  # stoel -> bool (voor de mondbeweging)
var _t := 0.0
var _dealer                               # dealerstem: AudioStreamPlayer3D bij de mond van de dealer (TableView.dealer)
var _dealer_queue: Array = []
var _greeted := false
var _waiting: Array = []                  # [stoel, regels, tijd_ms, handnummer, is_handeling]: wachten tot niemand meer praat (stoel -1 = dealer)
var _hand_serial := 0                     # telt de handen: oude spraak van een vorige hand vervalt
var _hand_over := false                   # de uitslag is er: handelingen van daarvoor klinken niet meer
var _your_turn := false                   # de mens is nu aan de beurt (voor "Your action")
var _dealer_busy := false                 # de dealer is aan het woord
var _pending := 0                         # uitgestelde dealermeldingen (timer loopt nog)

func setup(table_view) -> void:
	view = table_view
	if Session.voice_test:
		force = true
	Audio.ensure_buses()
	var ctrl = view.ctrl
	var n: int = view.seats.size()
	for i in n:
		var p := AudioStreamPlayer3D.new()
		p.bus = Audio.BUS_VOICE
		p.unit_size = 4.0
		p.max_db = 4.0
		p.attenuation_filter_cutoff_hz = 12000.0
		p.attenuation_filter_db = -4.0
		p.position = HEAD
		view.seats[i]["root"].add_child(p)
		var si := i
		p.finished.connect(func(): _next(si))
		_players.append(p)
		_queue.append([])
		_talking.append(false)
	if view.get("dealer") != null:
		# de dealer zit tegenover je aan tafel: zijn stem komt ruimtelijk uit zijn mond (iets luider dan de spelers)
		var dp := AudioStreamPlayer3D.new()
		dp.bus = Audio.BUS_VOICE
		dp.unit_size = 5.0
		dp.max_db = 4.0
		dp.attenuation_filter_cutoff_hz = 14000.0
		dp.attenuation_filter_db = -3.0
		dp.position = view.dealer.HEAD
		view.dealer.mouth_parent().add_child(dp)
		_dealer = dp
	else:
		var p2 := AudioStreamPlayer.new()
		p2.volume_db = -2.0
		add_child(p2)
		_dealer = p2
	_dealer.bus = Audio.BUS_VOICE
	_dealer.finished.connect(_dealer_next)
	_assign()
	ctrl.board_dealt.connect(_on_board)
	ctrl.turn_started.connect(_on_turn)
	ctrl.action_taken.connect(_on_action)
	ctrl.hand_started.connect(_on_hand_started)
	ctrl.hand_finished.connect(_on_hand_finished)
	ctrl.turn_ended.connect(_on_turn_ended)
	ctrl.appearance_changed.connect(func(_i): _assign())
	# fiches en stings wijken voor de stem (Audio.DUCK)
	Audio.speech_active = func() -> bool: return is_instance_valid(self) and busy()

func _exit_tree() -> void:
	Audio.speech_active = Callable()

func _assign() -> void:
	var looks: Array = []
	for i in view.seats.size():
		looks.append(view.ctrl.seat_appearance(i))
	voices = Voice.assign(looks)
	own = []
	for i in looks.size():
		# stoel 0 is altijd de speler zelf; een "own"-stem van iemand anders in LAN hoor je als zijn TTS-stem
		own.append(i == 0 and looks[i] != null and str(looks[i].voice) == Voice.OWN)

func enabled() -> bool:
	return Settings.voice_mode != 2 and (force or not Audio.silent()) and Voice.available()

func chatter() -> bool:
	return Settings.voice_mode == 0

## Eén stem tegelijk: wie nog niet aan de beurt is om te praten, wacht in deze rij (FIFO). De dealer gaat voor:
## zijn eigen rij (_dealer_queue: bordkaarten, "your turn") speelt zodra niemand meer praat, vóór de wachtende spelers.
## Een handeling uitspreken: om de beurt, zodat "Raise." niet over de volgende "Call." heen valt.
## Wachten er te veel (tempo, snelle animaties), dan vallen de oudste weg.
const MAX_WAITING := 6

## Een handeling die achterloopt blijft hoorbaar, maar vervalt als hij te oud is (ca. 3 s, schaalt met het tempo), bij
## een nieuwe hand of na de uitslag: dan klinkt hij tijdens de beurt van een ander of als "Check." na "Henri wins.".
const MAX_AGE_MS := 4000.0

func say_in_turn(seat: int, lines: Array) -> void:
	say(seat, lines, 0.0, true)

## Wachtende regels: [stoel, regels, tijd, hand, is_handeling]; stoel -1 = de dealer die een handeling meldt (dealer_mode 2).
func _enqueue(seat: int, lines: Array, action := false) -> void:
	_waiting.append([seat, lines, Time.get_ticks_msec(), _hand_serial, action])
	while _waiting.size() > MAX_WAITING:
		_waiting.pop_front()

func _stale(w: Array) -> bool:
	if w.size() < 5:
		return false
	if int(w[3]) != _hand_serial:
		return true
	if not bool(w[4]):
		return false
	if _hand_over:
		return true
	return float(Time.get_ticks_msec() - int(w[2])) > MAX_AGE_MS / maxf(view.spd(), 0.1)

func player_talking() -> bool:
	for t in _talking:
		if t:
			return true
	return false

func dealer_talking() -> bool:
	return _dealer_busy

## Heeft de dealer nog iets te zeggen (bezig, in de rij of met een korte vertraging onderweg)? Het bord wacht hierop,
## zodat elke bordkaart volledig wordt genoemd voordat de volgende straat komt.
func dealer_pending() -> bool:
	return _dealer_busy or not _dealer_queue.is_empty() or _pending > 0

func anyone_talking() -> bool:
	return player_talking() or _dealer_busy

## Is er nog een stem bezig of in aantocht (voor het tempo: het spel gaat pas verder als dit false is)?
func busy() -> bool:
	return anyone_talking() or not _waiting.is_empty() or not _dealer_queue.is_empty() or _pending > 0

## Volgende spreker: eerst de dealer, dan wie het langst wacht.
func _pump() -> void:
	if anyone_talking():
		return
	if not _dealer_queue.is_empty():
		_dealer_next()
		if _dealer_busy:
			return
	while not _waiting.is_empty() and not anyone_talking():
		var w: Array = _waiting.pop_front()
		if _stale(w):
			continue
		if int(w[0]) < 0:
			_dealer_queue.append_array(w[1])
			_dealer_next()
		else:
			_start(int(w[0]), w[1])

## Laat een stoel een reeks clips zeggen. Praat er al iemand (of de dealer), dan wacht hij zijn beurt af.
func say(seat: int, lines: Array, delay := 0.0, action := false) -> void:
	if not enabled() or seat < 0 or seat >= _players.size() or voices[seat] == "":
		return
	var clean: Array = []
	for l in lines:
		if str(l) != "":
			clean.append(l)
	if clean.is_empty():
		return
	if delay > 0.0:
		get_tree().create_timer(delay / maxf(view.spd(), 0.1)).timeout.connect(func(): say(seat, clean, 0.0, action))
		return
	if anyone_talking() or not _waiting.is_empty() or not _dealer_queue.is_empty():
		_enqueue(seat, clean, action)
		_pump()
		return
	_start(seat, clean)

func _start(seat: int, lines: Array) -> void:
	_queue[seat] = lines.duplicate()
	_players[seat].stop()
	_next(seat)

func _next(seat: int) -> void:
	var q: Array = _queue[seat]
	while not q.is_empty():
		var line: String = q.pop_front()
		var s: AudioStream = Voice.own_stream(line) if own[seat] else null
		if s == null and own[seat] and Voice.is_chatter(line):
			continue      # eigen stem, zin niet opgenomen: liever stil dan ineens een vreemde stem
		if s == null:
			s = Voice.stream(voices[seat], line)
		if s == null:
			continue
		var p: AudioStreamPlayer3D = _players[seat]
		if force:
			GameLog.info("STEM %d %s: %s" % [seat, voices[seat], line])
		p.stream = s
		if p.is_inside_tree():
			p.play()
			_talking[seat] = true
			return
	_talking[seat] = false
	_pump()

func is_talking(seat: int) -> bool:
	return seat >= 0 and seat < _talking.size() and _talking[seat]

## Mond: zolang een stoel praat, beweegt de kaak een beetje mee (AvatarActor.jaw_add, als het personage die kent).
func _process(delta: float) -> void:
	_t += delta
	_dealer_mouth()
	for i in _talking.size():
		var a = view.seats[i].get("actor")
		if a == null or not is_instance_valid(a) or not ("jaw_add" in a):
			continue
		if _talking[i]:
			a.jaw_add = 0.06 + 0.16 * absf(sin(_t * 15.0 + i)) * (0.6 + 0.4 * absf(sin(_t * 5.3 + i * 2.0)))
			a.set_meta("voice_jaw", true)
		elif a.has_meta("voice_jaw"):
			a.jaw_add = 0.0
			a.remove_meta("voice_jaw")

## Mond van de dealer: klein meebewegen zolang hij praat (zelfde kaakbeweging als bij de spelers, maar zachter).
func _dealer_mouth() -> void:
	var d = view.get("dealer")
	var a = d.actor if d != null and "actor" in d else null
	if a == null or not is_instance_valid(a) or not ("jaw_add" in a):
		return
	if _dealer_busy:
		a.jaw_add = 0.04 + 0.1 * absf(sin(_t * 14.0 + 1.3)) * (0.6 + 0.4 * absf(sin(_t * 5.1)))
		a.set_meta("voice_jaw", true)
	elif a.has_meta("voice_jaw"):
		a.jaw_add = 0.0
		a.remove_meta("voice_jaw")

func _on_action(seat: int, entry: Dictionary) -> void:
	if dealer_mode() == 2:
		# de personages zeggen hun handeling zelf; de dealer voegt bij een inzet alleen stoel en bedrag toe (na hun zin).
		# Zijn de personages stil (stemmen uit), dan meldt de dealer de hele handeling.
		var lines := Voice.dealer_action_lines(seat, entry, Settings.voice_mode == 2)
		if enabled():
			say_in_turn(seat, Voice.action_lines(entry, chatter()))
		if not lines.is_empty():
			# na wat de speler zelf zegt, in de gewone rij (niet voor de speler uit)
			_enqueue(-1, lines, true)
			_pump()
		return
	if not enabled():
		return
	say_in_turn(seat, Voice.action_lines(entry, chatter()))

# ------------------------------------------------------------------ dealer

## 0 uit, 1 kaarten en jouw beurt, 2 alles (Settings.dealer_mode).
func dealer_mode() -> int:
	if (Audio.silent() and not force) or not Voice.has_dealer():
		return 0
	return Settings.dealer_mode

func dealer_say(lines: Array, delay := 0.0, interrupt := false) -> void:
	if dealer_mode() == 0 or lines.is_empty():
		return
	if delay > 0.0:
		_pending += 1
		get_tree().create_timer(delay / maxf(view.spd(), 0.1)).timeout.connect(func():
			_pending -= 1
			dealer_say(lines, 0.0, interrupt))
		return
	# Nooit iets afbreken of weggooien: wat al klinkt wordt uitgesproken en de dealer volgt direct daarna (_pump:
	# de dealer gaat voor de wachtende spelers). Het spel wacht met de volgende straat tot dit klaar is.
	# `interrupt` bestaat nog voor oude aanroepen en doet niets meer.
	_dealer_queue.append_array(lines)
	_pump()

func _dealer_next() -> void:
	while not _dealer_queue.is_empty():
		var line: String = _dealer_queue.pop_front()
		if line == "d_your_turn" and not _your_turn:
			continue      # de speler heeft al gehandeld
		var s := Voice.stream(Voice.DEALER, line)
		if s != null and force:
			GameLog.info("DEALER: %s" % line)
		if s != null and _dealer.is_inside_tree():
			_dealer.stream = s
			_dealer.play()
			_dealer_busy = true
			return
	var was := _dealer_busy
	_dealer_busy = false
	if was:
		_pump()

func _on_board(phase: int, cards: Array) -> void:
	if dealer_mode() == 0:
		return
	# versneld (na een eigen fold): alleen de kop ("The flop."), geen halve opsomming van kaarten
	# en ook bij een runout om weinig: de kaarten volgen elkaar dan vlotter op dan hij ze kan noemen
	var fast: bool = float(view.ctrl.get("ff_mult")) > 1.0 or (view.get("runout") != null and view.runout.active and not Runout.waits_for_dealer(float(view.ctrl.get("stakes"))))
	# een kaart van de vorige straat die nog in de rij staat, hoort niet meer bij het bord dat nu ligt
	_dealer_queue = _dealer_queue.filter(func(l): return not (str(l).begins_with("c_") or str(l).begins_with("d_flop") or str(l).begins_with("d_turn") or str(l).begins_with("d_river")))
	# bij een all-in-runout hangt alles aan die ene kaart: de dealer noemt hem pas als hij open ligt
	var tense: bool = view.get("runout") != null and view.runout.active
	dealer_say(Voice.board_announcement(phase, cards, fast), 0.6 if tense else 0.25, true)

func _on_turn(seat: int, is_human: bool, _seconds: float) -> void:
	if is_human and seat == 0:
		_your_turn = true
		if dealer_mode() >= 1:
			dealer_say(["d_your_turn"], 0.35)

## De mens heeft gehandeld: "Your action." die nog moet klinken vervalt.
func _on_turn_ended(seat: int) -> void:
	if seat == 0:
		_your_turn = false
		_dealer_queue = _dealer_queue.filter(func(l): return str(l) != "d_your_turn")

## Zijn er lege stoelen (LAN)? Die groeten niet.
func _occupied(i: int) -> bool:
	var t = view.ctrl.get("table")
	if t != null and "kinds" in t and i < t.kinds.size():
		return str(t.kinds[i]) != "empty"
	return true

func _on_hand_started(_hand) -> void:
	_hand_serial += 1
	_hand_over = false
	_waiting.clear()
	_dealer_queue.clear()
	if _greeted or not enabled() or not chatter():
		return
	_greeted = true
	# bij de eerste hand groeten een of twee andere spelers (niet de eigen stoel, niet een lege stoel)
	var others: Array = range(1, view.seats.size()).filter(func(i): return _occupied(i))
	others.shuffle()
	for k in mini(2, others.size()):
		say(others[k], [Voice.variant("greet")], 0.6 + k * 1.4)

func _on_hand_finished(result: Dictionary) -> void:
	_hand_over = true
	_your_turn = false
	_dealer_winner(result)
	if not enabled() or not chatter():
		return
	if view.get("reward") != null:
		view.reward.prepare(result)
		if view.reward.was_moment:
			return      # wie wat zegt na een grote pot: RewardMoment
	var payouts: Array = Winnings.won(result)
	var showdown: bool = result.get("showdown", false)
	var winners: Array = []
	var total := 0
	for i in payouts.size():
		if payouts[i] > 0:
			winners.append(i)
			total += int(payouts[i])
	if winners.is_empty():
		return
	if winners.size() > 1:
		if randf() < 0.5:
			say(winners[0], [Voice.variant("split")], 0.9)
		return
	var w: int = winners[0]
	var big: bool = total >= 30 * _bb()
	if showdown and big and randf() < 0.45:
		say(w, [Voice.variant("win_big")], 0.7)
	elif randf() < (0.45 if showdown else 0.22):
		say(w, [Voice.variant("win")], 0.8)
	# een verliezer bij de showdown geeft soms een compliment
	if showdown:
		var losers: Array = []
		for s in payouts.size():
			if s != w and s < payouts.size() and payouts[s] == 0 and not view.seats[s].get("folded", false):
				losers.append(s)
		if not losers.is_empty() and randf() < 0.4:
			say(losers[randi() % losers.size()], [Voice.variant("unlucky" if big and randf() < 0.4 else "nice_hand")], 2.0)

func _dealer_winner(result: Dictionary) -> void:
	if dealer_mode() < 2:
		return
	var payouts: Array = Winnings.won(result)
	var winners: Array = []
	for i in payouts.size():
		if payouts[i] > 0:
			winners.append(i)
	if winners.size() > 1:
		dealer_say(["d_split"], 0.5)
	elif winners.size() == 1:
		var w: int = winners[0]
		dealer_say(["d_win_you"] if w == 0 else ["d_seat", "n%d" % (w + 1), "d_wins"], 0.5)

func _bb() -> int:
	var bb := 10
	var t = view.ctrl.get("table")
	if t != null and "big_blind" in t:
		bb = int(t.big_blind)
	return maxi(bb, 1)
