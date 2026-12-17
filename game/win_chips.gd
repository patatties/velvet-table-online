extends Node
## Winst: na de hand gaat de pot zichtbaar naar de winnaar(s) en groeit hun stack echt.
##  1. De pot valt uiteen in een stapeltje per winnaar per pot. Zijpotten eerst (zoals een dealer ze uitbetaalt), dan de
##     hoofdpot; een gedeelde pot geeft een eigen stroom per winnaar. Zijpotten liggen iets naast elkaar.
##  2. De dealer schuift elk stapeltje over het vilt naar de winnaar (Dealer.push; de fiches gaan mee op "push").
##  3. Ligt het voor de winnaar, dan harkt die het soms eerst met twee handen binnen (TableView._rake), en daarna
##     springen de fiches een voor een in een boogje op zijn stack (ChipStack.grow_to): tikjes bij het landen, nawiebelen,
##     en het getal op het naamplaatje telt mee op met een korte opbloei.
##  4. Een grote pot: iets ruimer uitgesponnen, een warme glans boven de stack, een rijkere rinkel en een sterkere opbloei.
## Alles loopt op TableView.spd() (Game speed / Fast animations). finish_now() rondt alles meteen af (nieuwe hand).

signal stack_counted(seat: int, value: int)    # tussenstand van de optellende teller
signal first_payout(seat: int)             # de eerste fiches van deze stoel springen op zijn stack (het getal gaat tellen)
signal stack_bloom(seat: int, strength: float) # opbloei van het stack-getal (1 = gewoon, ~1,7 = grote pot)

const Later = preload("res://game/later.gd")
const ChipStack = preload("chip_stack.gd")
const Audio = preload("audio.gd")
const Winnings = preload("res://core/winnings.gd")

const WAVE_GAP := 0.55         # tussen het uitbetalen van twee potten (s)
const SHUFFLE_WAIT := 1.6      # zo lang na het (laatste) uitbetalen schudt de dealer (s)
const REFUND_ASIDE := 0.06     # wie ook wint, krijgt zijn teruggave naast de pot geschoven (m)
const SPLIT_GAP := 0.14        # tussen de stromen van een gedeelde pot
const POT_SPREAD := 0.085      # zijpotten liggen zoveel naast elkaar (m)
const CLICK_GAP_MS := 38       # hoogstens zo vaak een tikje per stack
const SHOW_WAIT := 0.3         # na een showdown: zo lang eerst de winnende kaarten laten zien, dan beweegt de pot (s)
const FOLD_WAIT := 0.1         # iedereen paste: de pot gaat bijna meteen
const PUSH_LEAD := 0.18        # de dealer reikt achter de pot voor hij schuift (zie DealerActor.gesture_push)
const RAKE_REACH := 0.42       # harken: reiken en handen om de pot (AvatarActor.gesture_collect) tot "rake_grab"
const RAKE_RELEASE := 0.12     # na het grijpen laat de winnaar de fiches al los richting zijn stack (s)
const LAND_DELAY := 0.08       # een pot die niet geharkt wordt springt kort na aankomst op de stack

var view                       # TableView
var _gen := 0                  # telt op bij finish_now: oude callbacks doen dan niets meer
var _piles: Array = []         # stapeltjes onderweg
var _seat := {}                # stoel -> {"queue", "busy", "shown", "pending", "big", "raked", "click"}
var _tweens: Array = []
var _lights: Array = []

func setup(p_view) -> void:
	view = p_view
	name = "WinChips"

## Is dit de eigen stoel van de speler? Voor de eigen stack in de HUD tonen we het definitieve saldo (review VT-007):
## de fiches en de stapel animeren wel, maar het getal springt niet meer op tussenstanden.
func _own(i: int) -> bool:
	return view.ctrl.get("human_controlled") == true and view.ctrl.get("human_seat") != null and int(view.ctrl.human_seat) == i

## Staat er voor deze stoel nog een uitbetaling klaar (dan komt "wins X" via first_payout)?
func has_work_for(i: int) -> bool:
	return _seat.has(i)

## Is er nog iets van de uitbetaling te zien (fiches onderweg, een stack die groeit)?
func busy() -> bool:
	return not _seat.is_empty()

## Hoe de pot uitbetaald wordt: [{"seat", "amount", "wave"}, ...]. Per pot uit result["pots"] (zijpotten eerst, wave
## 0 = de hoogste zijpot), met dezelfde verdeling van de rest als PokerHand (de eerste winnaars na de knop krijgen de
## extra fiche). Klopt dat niet met de payouts (of zijn er geen potten, bv. iedereen paste of een LAN-client), dan
## één stroom per winnaar.
static func streams(result: Dictionary) -> Array:
	var payouts: Array = result.get("payouts", [])
	var pots: Array = result.get("pots", [])
	var out: Array = []
	var ok := not pots.is_empty()
	if ok:
		var sums := {}
		var wave := 0
		for pi in range(pots.size() - 1, -1, -1):
			var pot: Dictionary = pots[pi]
			var amt: int = int(pot.get("amount", 0))
			var w: Array = pot.get("winners", [])
			if amt <= 0:
				continue
			if w.is_empty():
				ok = false
				break
			var share: int = amt / w.size()
			var rem: int = amt % w.size()
			for k in w.size():
				var a: int = share + (1 if k < rem else 0)
				if a > 0:
					out.append({"seat": int(w[k]), "amount": a, "wave": wave, "refund": pot.get("refund", false)})
					sums[int(w[k])] = sums.get(int(w[k]), 0) + a
			wave += 1
		if ok:
			for i in payouts.size():
				if int(payouts[i]) != int(sums.get(i, 0)):
					ok = false
	if not ok:
		# geen (kloppende) potten, bv. een LAN-client: een teruggegeven inzet eerst (wave 0), daarna de winst
		out = []
		var won := Winnings.won(result)
		var refunds := Winnings.refunds(result)
		var any_refund := false
		for i in payouts.size():
			if refunds[i] > 0:
				any_refund = true
				out.append({"seat": i, "amount": refunds[i], "wave": 0, "refund": true})
		for i in payouts.size():
			if won[i] > 0:
				out.append({"seat": i, "amount": won[i], "wave": 1 if any_refund else 0, "refund": false})
	return out

## Hoeveel potten na elkaar uitbetaald worden. Een golf met alleen een teruggegeven inzet telt niet: die schuift
## gelijk met de eerste pot mee en maakt de uitbetaling niet langer.
static func pot_waves(list: Array) -> int:
	var real := {}
	for s in list:
		if not s.get("refund", false):
			real[s["wave"]] = true
	return maxi(1, real.size())

## Seconden (spelsnelheid 1) na de uitslag waarop de dealer het pak pakt voor de volgende hand: na zijn laatste schuifgebaar.
static func shuffle_at(list: Array, showdown: bool) -> float:
	return (SHOW_WAIT if showdown else FOLD_WAIT) + SHUFFLE_WAIT + (pot_waves(list) - 1) * WAVE_GAP

## Is dit een grote pot (iets extra's)? Zelfde maat als de filmische camera (Cinematic.request_win).
static func is_big(amount: int, big_blind: int, total: int) -> bool:
	return amount >= maxi(big_blind, 1) * 30 or (total > 0 and amount >= int(total * 0.25))

## Start de uitbetaling. `wait`: zo lang eerst niets (de winnende kaarten worden getoond), in seconden op spelsnelheid 1.
var _exchange := true
func start(result: Dictionary, wait: float) -> void:
	finish_now()
	_exchange = result.get("showdown", false)
	var list := streams(result)
	if list.is_empty():
		return
	var gen := _gen
	var payouts: Array = result.get("payouts", [])
	var won_list := Winnings.won(result)
	var bb: int = int(view.ctrl.big_blind) if view.ctrl.get("big_blind") != null else 10
	var total: int = int(view.ctrl.get("expected_total")) if view.ctrl.get("expected_total") != null else 0
	var waves: Array = []
	for s in list:
		var i: int = s["seat"]
		while waves.size() <= s["wave"]:
			waves.append([])
		waves[s["wave"]].append(s)
		if not _seat.has(i):
			var d: Dictionary = view.seats[i]
			var got: int = int(payouts[i]) if i < payouts.size() else s["amount"]
			var shown: int = maxi(0, int(view.ctrl.disp_stack[i]) - got)
			var won: int = int(won_list[i]) if i < won_list.size() else got      # een teruggegeven inzet maakt de uitbetaling niet "groot"
			_seat[i] = {"queue": [], "busy": false, "shown": shown, "pending": 0, "won": won > 0, "big": is_big(won, bb, total),
				"raked": false, "click": 0}
			d["stack_lock"] = true          # TableView._refresh_seat laat de 3D-stack en het getal nu aan ons
			d["plate_stack"] = shown
			d["stack"].set_amount(shown)
			if not _own(i):
				stack_counted.emit(i, shown)
		_seat[i]["pending"] += 1
	var nw := waves.size()
	var gap_waves := 0          # alleen echte potten lopen om en om (WAVE_GAP); een teruggave start gelijk
	for wv in nw:
		var items: Array = waves[wv]
		var base: Vector3 = view.POT_POS + Vector3((wv - (nw - 1) / 2.0) * POT_SPREAD, 0.0, 0.0)
		for k in items.size():
			var s: Dictionary = items[k]
			var pile := ChipStack.new(false)
			pile.pile = false          # compacte, nette stapeltjes over het vilt (review VT-040: geen wolk losse fiches)
			var toward: Vector3 = view.seats[s["seat"]]["bet_pos"] - base
			toward.y = 0.0
			# een gedeelde pot ligt al iets uit elkaar, elk deel een paar centimeter richting zijn winnaar
			pile.position = base + (toward.normalized() * 0.03 if items.size() > 1 and toward.length() > 0.01 else Vector3.ZERO)
			view.ship.add_child(pile)
			pile.set_amount(s["amount"])
			s["pile"] = pile
			_piles.append(pile)
		# een teruggegeven inzet schuift meteen en rustig terug (zonder dealergebaar, zonder de echte pot op te houden)
		var only_refund := true
		for it in items:
			if not it.get("refund", false):
				only_refund = false
		_after(wait + gap_waves * WAVE_GAP, func(): _push_wave(items, gen))
		if not only_refund:
			gap_waves += 1

## Hoe lang een stapeltje over het vilt schuift (s op spelsnelheid 1) bij deze afstand (m).
static func slide_duration(dist: float) -> float:
	return 0.34 + dist * 0.25

## Schatting: seconden (spelsnelheid 1) van de uitslag tot het stackgetal begint te tellen. Doel: <= 1,2 s.
## dist: afstand die de pot schuift (m, typisch 0,3-0,8), raked: wordt hij door de winnaar geharkt, gestures: dealer-gebaar.
static func first_count_delay(showdown: bool, dist: float, raked: bool, gestures := true) -> float:
	var t := SHOW_WAIT if showdown else FOLD_WAIT
	if gestures:
		t += PUSH_LEAD
	t += slide_duration(dist)
	return t + (maxf(RAKE_RELEASE, 0.0) if raked else LAND_DELAY)

func _after(sec: float, fn: Callable) -> void:
	Later.run(self, sec / maxf(view.spd(), 0.1), fn)

## De dealer schuift een pot (of de delen van een gedeelde pot) naar de winnaar(s).
func _push_wave(items: Array, gen: int) -> void:
	if gen != _gen:
		return
	var top: Dictionary = items[0]
	for s in items:
		if s["amount"] > top["amount"]:
			top = s
	var go := func():
		for k in items.size():
			var s: Dictionary = items[k]
			if k == 0:
				_slide(s, gen)
			else:
				_after(k * SPLIT_GAP, func(): _slide(s, gen))
	var only_refund := true
	for s in items:
		if not s.get("refund", false):
			only_refund = false
	var dealer = view.dealer
	if only_refund:
		go.call()
	elif dealer != null and dealer.gestures_on():
		dealer.push(view.seats[top["seat"]]["bet_pos"])
		dealer.when("push", go, 0.6)
	else:
		go.call()

## Waar een uitbetaald stapeltje tot stilstand komt: vlak voor de stapel van de winnaar (niet op de inzetplek), zodat
## de fiches aansluiten op de stack en niet als losse groep op het vilt blijven liggen (review VT-040).
static func slide_target(d: Dictionary) -> Vector3:
	return d["bet_pos"].lerp(d["stack_pos"], 0.55) if d.has("stack_pos") else d["bet_pos"]

## Stapeltje over het vilt naar de winnaar: geschoven (niet gegooid), remt af, draait een tikje mee.
func _slide(s: Dictionary, gen: int) -> void:
	var pile = s["pile"]
	var i: int = s["seat"]
	if gen != _gen:
		return
	if not is_instance_valid(pile):
		_enqueue(i, null, s["amount"], gen, s.get("refund", false))
		return
	var d: Dictionary = view.seats[i]
	# tot vlak voor de stapel van de winnaar (niet halverwege op de inzetplek), zodat de fiches aansluiten op de stack
	var to: Vector3 = slide_target(d)
	if s.get("refund", false) and _seat.get(i, {}).get("won", false):
		to += Vector3(-to.z, 0.0, to.x).normalized() * REFUND_ASIDE      # herkenbaar als eigen stapeltje naast de pot
	var dist: float = pile.position.distance_to(to)
	var dur := slide_duration(dist)
	Audio.event_at(view.ship, pile.position, "chip_sweep", -1.0)
	# de winnaar harkt de eerste grote pot soms zelf binnen: het reiken begint al tijdens het schuiven, zodat de handen
	# er zijn als de pot aankomt (en de fiches al weggaan terwijl er nog geharkt wordt)
	var st0: Dictionary = _seat.get(i, {})
	if not st0.is_empty() and not s.get("refund", false) and not st0["raked"] and _ff() <= 1.0 and view.director != null and view.director.wants_rake(i, s["amount"]):
		st0["raked"] = true
		s["raking"] = true
		_after(maxf(0.0, dur - RAKE_REACH), func():
			if gen == _gen and is_instance_valid(pile):
				view._rake(i, pile, func(): _enqueue(i, pile, s["amount"], gen, false), to, RAKE_RELEASE))
	var t: Tween = view._tween_on(pile)
	# zelfde verloop als de handen van de dealer (DealerActor.gesture_push), zodat hij de fiches echt duwt; het
	# stapeltje remt af tot stilstand naast de winnaar (EASE_OUT)
	t.tween_property(pile, "position", to, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(pile, "rotation:y", pile.rotation.y + randf_range(-0.2, 0.2), dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_callback(func(): _arrived(s, gen))

func _arrived(s: Dictionary, gen: int) -> void:
	var pile = s["pile"]
	var i: int = s["seat"]
	if gen != _gen or not _seat.has(i):
		return
	if not is_instance_valid(pile):
		_enqueue(i, null, s["amount"], gen, s.get("refund", false))
		return
	# geharkt (zie _slide): de fiches gaan al weg tijdens het harken. Anders springen ze kort na aankomst op de stack.
	# (niet bij fast-forward na een eigen fold: het harkgebaar loopt in het gewone tempo en zou de uitbetaling ophouden)
	if s.get("raking", false):
		return
	_after(LAND_DELAY, func(): _enqueue(i, pile, s["amount"], gen, s.get("refund", false)))

func _enqueue(i: int, pile, amount: int, gen: int, refund := false) -> void:
	if gen != _gen or not _seat.has(i):
		return
	_seat[i]["queue"].append([pile, amount, refund])
	_pump(i, gen)

## Volgende stapeltje van deze stoel op zijn stack laten springen (één tegelijk, zodat de teller klopt).
func _pump(i: int, gen: int) -> void:
	if gen != _gen or not _seat.has(i):
		return
	var st: Dictionary = _seat[i]
	if st["busy"]:
		return
	if st["queue"].is_empty():
		if st["pending"] <= 0:
			_release(i)
		return
	# de winnaar krijgt ook een niet-gecallde inzet terug: wacht even op zijn pot (die komt vlak erna aan) en laat beide
	# stapeltjes samen opspringen. Na elkaar zou de volgende hand er een hele stapelgroei langer op wachten.
	if st["won"] and st["queue"][0][2] and st["queue"].size() == 1 and st["pending"] > 1:
		return
	st["busy"] = true
	var batch: Array = [st["queue"].pop_front()]
	if batch[0][2] and not st["queue"].is_empty():
		batch.append(st["queue"].pop_front())
	st["pending"] -= batch.size()
	var amount := 0
	var quiet := true          # alleen een teruggegeven inzet: rustig, zonder glans of grote opbloei
	for e in batch:
		amount += int(e[1])
		quiet = quiet and e[2]
	var d: Dictionary = view.seats[i]
	var stack: ChipStack = d["stack"]
	var from: int = st["shown"]
	var to: int = from + amount
	st["shown"] = to
	var sources: Array = []
	for e in batch:
		var pile = e[0]
		if is_instance_valid(pile):
			sources.append_array(pile.chip_transforms_global())
			_piles.erase(pile)
			pile.queue_free()
	var big: bool = st["big"] and not quiet
	if not st.get("labelled", false):
		st["labelled"] = true
		first_payout.emit(i)             # nu pas "wins X" op het naamplaatje: het getal begint zo te tellen
	stack.anim_speed = view.spd()
	var on_land := func(local_pos: Vector3, n: int): _click(i, stack, local_pos, n, big)
	stack.chip_landed.connect(on_land)
	stack.grown.connect(func():
		if stack.chip_landed.is_connected(on_land):
			stack.chip_landed.disconnect(on_land)
		if gen != _gen or not _seat.has(i):
			return
		Audio.play_at(view.ship, d["stack_pos"], "chip_stack", -9.0 if not big else -6.0)
		d["plate_stack"] = to
		_count(i, to)
		_bloom(i, 0.3 if quiet else (0.55 if not big else 0.9))
		st["busy"] = false
		_pump(i, gen), CONNECT_ONE_SHOT)
	# een echt grote winst (RewardMoment) groeit langer door: fiche na fiche
	var more: float = 0.9 * float(view.reward.plan.get("size", 0.0)) if big and view.get("reward") != null and view.reward.running else 0.0
	var opts := {"spread": 1.45 + more if big else 1.0}
	# inwisselen uit de bak van de dealer kost extra tijd: niet als iedereen paste, dan wacht de volgende hand erop
	if _exchange or more > 0.0:
		opts["tray"] = view.ship.to_global(view.TRAY_POS + Vector3(0.0, 0.03, 0.0))
	var dur := stack.grow_to(to, sources, opts)
	# het getal telt mee terwijl de fiches landen (iets voor het nawiebelen klaar): op het naamplaatje via
	# NamePlates.count_stack (zelfde teller als elders), de eigen stack in de HUD via het signaal stack_counted
	var count_t := maxf(0.2, dur - ChipStack.WOBBLE * 0.7)
	if view.plates != null:
		view.plates.count_stack(i, to, count_t / maxf(view.spd(), 0.1), from)
	var tw := create_tween()
	tw.set_speed_scale(view.spd())
	tw.tween_method(func(v: float):
		if gen == _gen and _seat.has(i):
			d["plate_stack"] = int(round(v))
			_count(i, int(round(v))), float(from), float(to), count_t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)      # zelfde curve als NamePlates.count_stack: plaatje en HUD tonen hetzelfde getal
	_tweens.append(tw)
	_bloom(i, 0.5 if quiet else (1.0 if not big else 1.7))
	if big:
		Audio.event_at(view.ship, d["stack_pos"], "chips_land")
		_glint(i, dur)
	else:
		Audio.event_at(view.ship, d["stack_pos"], "chips_land", -8.0)

func _bloom(i: int, strength: float) -> void:
	stack_bloom.emit(i, strength)
	if view.plates != null:
		view.plates.bloom(i, strength)

## Tussenstand voor de HUD (eigen stack); het naamplaatje telt zelf op (count_stack). De eigen stack in de HUD
## krijgt alleen de eindstand (zie _release), niet elke tussenstand (review VT-007).
func _count(i: int, v: int) -> void:
	if _own(i):
		return
	stack_counted.emit(i, v)

## Tikje van een landende fiche (niet te vaak: bij veel fiches wordt het een rinkel, geen ratel).
func _click(i: int, stack: ChipStack, local_pos: Vector3, n: int, big: bool) -> void:
	if not _seat.has(i) or not is_instance_valid(stack):
		return
	var st: Dictionary = _seat[i]
	var now := Time.get_ticks_msec()
	if now - int(st["click"]) < CLICK_GAP_MS:
		return
	st["click"] = now
	var p: Vector3 = view.ship.to_local(stack.to_global(local_pos))
	Audio.play_at(view.ship, p, "chip_click", (-13.0 if big else -15.0) + randf() * 3.0, 0.12)
	if n % 9 == 0:
		Audio.play_at(view.ship, p, "chip_stack", -14.0, 0.1)

## Grote pot: een warme glans boven de stack die opkomt en weer wegzakt (geen flits).
func _glint(i: int, dur: float) -> void:
	var d: Dictionary = view.seats[i]
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.8, 0.5)
	l.omni_range = 0.4
	l.omni_attenuation = 1.6
	l.light_energy = 0.0
	l.shadow_enabled = false
	l.position = d["stack_pos"] + Vector3(0.0, 0.16, 0.0)
	view.ship.add_child(l)
	_lights.append(l)
	var t: Tween = view._tween_on(l)
	t.tween_property(l, "light_energy", 0.5, dur * 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "light_energy", 0.0, dur * 0.9 + 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func():
		_lights.erase(l)
		l.queue_free())

func _release(i: int) -> void:
	if not _seat.has(i):
		return
	_seat.erase(i)
	var d: Dictionary = view.seats[i]
	d.erase("stack_lock")
	d.erase("plate_stack")
	var real := int(view.ctrl.disp_stack[i])
	# afgebroken (nieuwe hand): het naamplaatje telt niet verder naar een tussenstand, maar staat meteen goed
	if view.plates != null and view.plates.is_counting(i):
		view.plates.count_stack(i, real, 0.01, real)
	view._refresh_seat(i)
	stack_counted.emit(i, real)

## Alles meteen afronden: stapeltjes weg, stacks op hun eindstand (bv. bij een nieuwe hand).
func finish_now() -> void:
	_gen += 1
	# winnaars die nog aan het binnenharken zijn: dat gebaar laat geen fiches meer los (de stapeltjes gaan zo weg)
	if view != null:
		for d in view.seats:
			d.erase("defer_rake_grab")
			if d.has("hold") and d["hold"].get("mode", "") == "rake":
				d.erase("hold")
	for p in _piles:
		if is_instance_valid(p):
			p.queue_free()
	_piles.clear()
	for t in _tweens:
		if t != null and t.is_valid():
			t.kill()
	_tweens.clear()
	for l in _lights:
		if is_instance_valid(l):
			l.queue_free()
	_lights.clear()
	for i in _seat.keys():
		var stack = view.seats[i]["stack"]
		if is_instance_valid(stack):
			stack.finish_now()
		_release(i)
	_seat.clear()

## Versnelling na een eigen fold (TableController.ff_mult); 1.0 = gewoon tempo.
func _ff() -> float:
	var m = view.ctrl.get("ff_mult")
	return float(m) if m != null else 1.0
