extends RefCounted
## Pokerbot. Beslist zoals een mens aan tafel: wat heb ik, waar kan de ander mee zitten gezien wat hij deed, wat kost het
## en wat levert het op. Een speelstijl (bot_profiles.gd) kleurt dat.
##
## Geen valsspelen: `observe` maakt een lijstje van wat aan tafel te zien is plus de eigen twee kaarten, en alles
## daarna werkt alleen met dat lijstje. Andermans kaarten en het kaartspel komen er niet in voor.
## Alle toeval komt uit `rng`: dezelfde seed geeft dezelfde handen.

const Card = preload("card.gd")
const Evaluator = preload("hand_evaluator.gd")
const Profiles = preload("bot_profiles.gd")
const Ev = preload("bot_eval.gd")

const Style = Profiles.Style

const SAMPLES := 170              # getrokken situaties per schatting (ongeveer 4% onnauwkeurig, net als een mens)
const BLUFF_BASE := 0.19          # hoe vaak een zwakke hand volgens ons toch inzet, voor we iemand kennen

var style: int
var person := ""
var prof: Dictionary
var rng

# wat deze bot over de anderen onthoudt: stoel -> [handen, meegedaan, verhoogd, agressief na de flop, all-in voor de flop]
var _notes := {}
var _seen_hand                    # de hand die nu loopt (van de vorige wordt alleen het openbare verloop nagelezen)
var _mood := 0.0                  # -1 stil .. 1 wild, per hand
var _key := ""                    # waarvoor _combos geldt
var _combos: Array = []

func _init(p_style: int, p_rng, p_person := "", p_level := 1) -> void:
	Ev.init_tables()
	person = p_person
	style = Profiles.style_of(p_person, p_style)
	prof = Profiles.level_profile(Profiles.profile(style, p_person), p_level)
	rng = p_rng

## Geeft {"action": ..., "amount": ...}.
func decide(hand, i: int) -> Dictionary:
	_remember(hand)
	var o := observe(hand, i)
	if o["hole"].size() < 2 or o["hole"][0] < 0:
		return {"action": "check" if o["lg"]["can_check"] else "fold"}
	return _tidy(o, _preflop(o) if o["board"].is_empty() else _postflop(o))

func _rf() -> float:
	return rng.randf()

## Waarde met wat spreiding eromheen (meestal dichtbij, hooguit d ernaast).
func _around(v: float, d: float) -> float:
	return v + (_rf() + _rf() - 1.0) * d

# ------------------------------------------------------------------ wat er aan tafel te zien is

## Alles wat speler i mag weten: zijn eigen kaarten, het open bord, stacks, inzetten en het verloop van de hand.
static func observe(hand, i: int) -> Dictionary:
	var me = hand.seats[i]
	var lg: Dictionary = hand.legal_actions(i).duplicate()
	var n: int = hand.seats.size()
	var call: int = lg["call_amount"]
	var reach: int = me.total + call           # tot hier doet onze inzet mee in de pot
	var pot := 0
	var dealt := 0
	var deep := 0                              # het meeste dat een ander deze ronde kan inzetten
	var opps: Array = []
	for k in n:
		var s = hand.seats[k]
		pot += mini(s.total, reach)
		if s.in_hand:
			dealt += 1
			if k != i and not s.folded:
				opps.append(k)
				deep = maxi(deep, s.stack + s.bet)
	var after := 0                             # wie er deze ronde nog na ons mag
	var late := 0                              # wie er na de flop na ons zit
	for j in opps:
		var s = hand.seats[j]
		if not s.all_in and (not s.acted or s.bet < hand.current_bet):
			after += 1
		if posmod(j - hand.button - 1, n) > posmod(i - hand.button - 1, n):
			late += 1
	lg["can_raise"] = lg["can_raise"] and deep > hand.current_bet      # verhogen tegen iemand die al all-in is, heeft geen zin
	var o := {"me": i, "hole": me.hole.duplicate(), "board": hand.board.duplicate(), "lg": lg,
		"bb": maxi(1, hand.big_blind), "sb": maxi(1, hand.small_blind), "pot": pot, "to_call": lg["to_call"], "call": call,
		"bet": me.bet, "stack": me.stack, "eff": clampi(deep - me.bet, 0, me.stack), "current_bet": hand.current_bet,
		"opps": opps, "dealt": dealt, "after": after, "late": late}
	var log = hand.get("action_log")
	if log is Array and not log.is_empty():
		_read_log(o, log)
	else:
		_guess_log(o, hand)
	return o

## Het verloop van de hand, vertaald naar wat iedereen deed. Rollen voor de flop: 1 verhoogd, 2 herverhoogd, 3 nog vaker,
## 4 meegelopen, 5 een verhoging gecalld.
static func _read_log(o: Dictionary, log: Array) -> void:
	var pre := {}             # stoel -> {"role", "to", "shove"}
	var acts := {}            # stoel -> [[straat, soort, deel van de pot], ...] na de flop
	var raises := 0
	var limps := 0
	var callers := 0          # wie er al met de laatste verhoging meeging
	var raiser := -1
	var street := 1
	var street_raises := 0
	var pot := 0
	var bets := {}
	var current := 0
	for e in log:
		var t: String = e["t"]
		if t == "street":
			street = e["phase"]
			bets = {}
			current = 0
			street_raises = 0
			continue
		if not e.has("seat"):
			continue
		var s: int = e["seat"]
		var put: int = e.get("amount", 0)
		var to: int = bets.get(s, 0) + put
		var up := put > 0 and to > current
		if t.begins_with("post_"):
			pass
		elif street == 1:
			if up:
				raises += 1
				callers = 0
				raiser = s
				pre[s] = {"role": mini(raises, 3), "to": to, "shove": t == "allin"}
			elif put > 0:
				if raises == 0:
					limps += 1
				else:
					callers += 1
				pre[s] = {"role": 5 if raises > 0 else 4, "to": to, "shove": false, "raised": pre.get(s, {}).get("role", 9) < 4}
		else:
			var kind := t
			var frac := 0.0
			if up:
				frac = float(to - current) / maxf(1.0, pot + current - bets.get(s, 0))
				kind = "raise" if current > 0 else "bet"
				street_raises += 1
			elif put > 0:
				frac = float(put) / maxf(1.0, pot - put)
				kind = "call"
			if not acts.has(s):
				acts[s] = []
			acts[s].append([street, kind, frac])
		current = maxi(current, to)
		bets[s] = to
		pot += put
	o.merge({"pre": pre, "acts": acts, "raises": raises, "limps": limps, "callers": callers, "raiser": raiser,
		"street_raises": street_raises})

## Alleen de stand bekend (een meespelende client kent het verloop niet): wie het hoogst staat, zette in.
static func _guess_log(o: Dictionary, hand) -> void:
	var pre := {}
	var acts := {}
	var raiser := -1
	var preflop: bool = o["board"].is_empty()
	for k in o["opps"]:
		var s = hand.seats[k]
		if o["to_call"] <= 0 or s.bet != hand.current_bet:
			continue
		if not preflop:
			acts[k] = [[o["board"].size() - 1, "bet", float(o["call"]) / maxf(1.0, o["pot"] - o["call"])]]
		elif s.bet > o["bb"]:
			raiser = k
			pre[k] = {"role": 1, "to": s.bet, "shove": s.all_in}
	o.merge({"pre": pre, "acts": acts, "raises": 1 if raiser >= 0 else 0, "limps": 0, "callers": 0, "raiser": raiser,
		"street_raises": 0 if acts.is_empty() else 1})

# ------------------------------------------------------------------ geheugen

## Nieuwe hand begonnen: het openbare verloop van de vorige nalezen (wie deed mee, wie verhoogde, wie zette in).
func _remember(hand) -> void:
	if hand == _seen_hand:
		return
	var old = _seen_hand
	_seen_hand = hand
	_mood = _rf() * 2.0 - 1.0
	_key = ""
	var log = old.get("action_log") if old != null else null
	if not log is Array:
		return
	var did := {}
	for k in old.seats.size():
		if old.start_stacks[k] > 0:
			did[k] = [1.0, 0.0, 0.0, 0.0, 0.0]
	var preflop := true
	var current := 0
	var bets := {}
	for e in log:
		if e["t"] == "street":
			preflop = false
			current = 0
			bets = {}
			continue
		if not e.has("seat"):
			continue
		var s: int = e["seat"]
		var to: int = bets.get(s, 0) + e.get("amount", 0)
		if did.has(s) and e.get("amount", 0) > 0 and not e["t"].begins_with("post_"):
			if preflop:
				did[s][1] = 1.0
			if to > current:
				did[s][2 if preflop else 3] = 1.0
				if preflop and e["t"] == "allin":
					did[s][4] = 1.0
		current = maxi(current, to)
		bets[s] = to
	for s in did:
		if not _notes.has(s):
			_notes[s] = [0.0, 0.0, 0.0, 0.0, 0.0]
		for k in 5:
			_notes[s][k] = _notes[s][k] * 0.985 + did[s][k]     # oude indrukken vervagen langzaam

## Hoe vaak deed stoel s dit, vergeleken met een gewone speler (1 = gewoon)? Na een paar handen weegt het nog weinig.
func _habit(s: int, what: int, usual: float) -> float:
	if not _notes.has(s):
		return 1.0
	var w: float = 10.0 / prof["learn"]
	return (_notes[s][what] + usual * w) / (_notes[s][0] + w) / usual

# ------------------------------------------------------------------ voor de flop

## Deel van de starthanden (0..1, van boven af) waar stoel s vermoedelijk mee zit, naar wat hij voor de flop deed.
func _range_top(o: Dictionary, s: int) -> float:
	var r: Dictionary = o["pre"].get(s, {})
	var wide: float = [0.0, 0.0, 2.1, 1.6, 1.3, 1.12, 1.0][clampi(o["dealt"], 2, 6)]
	var top := 1.0
	match r.get("role", 0):
		1:
			top = clampf(0.2 * wide * _habit(s, 2, 0.2), 0.05, 1.0)
		2:
			top = clampf((0.06 + 0.02 * wide) * sqrt(_habit(s, 2, 0.2)), 0.035, 0.4)
		3:
			top = clampf(0.04 * sqrt(_habit(s, 2, 0.2)), 0.025, 0.2)
		4:
			top = clampf(0.55 * wide * _habit(s, 1, 0.3), 0.3, 1.0)
		5:
			top = 0.12 if r.get("raised", false) else clampf((0.3 if o["raises"] < 2 else 0.1) * wide * sqrt(_habit(s, 1, 0.3)), 0.06, 0.8)
	if r.get("shove", false):
		# all-in: hoe kleiner de stack, hoe ruimer; wie het steeds doet, heeft het ook steeds minder vaak
		var bbs: float = float(r["to"]) / o["bb"]
		var usual := clampf(1.1 / sqrt(maxf(bbs, 1.0)) - 0.045, 0.06, 0.6) * sqrt(wide)
		top = minf(usual, 1.0) if r["role"] == 1 else minf(usual, 2.0 * top)
		if _notes.has(s) and _notes[s][4] >= 2.0:
			top = maxf(top, minf(1.0, _habit(s, 4, 0.03) * 0.03 * 1.4))
	return top

func _preflop(o: Dictionary) -> Dictionary:
	var p: float = Ev.PRE[o["hole"][0] * 52 + o["hole"][1]]
	var n: int = o["dealt"]
	# minder spelers of een late plek: ruimer spelen
	var wide: float = [0.0, 0.0, 2.3, 1.7, 1.35, 1.15, 1.0][clampi(n, 2, 6)]
	var spot := 1.0
	if n > 2:
		spot = lerpf(1.45, 0.72, clampf(float(o["late"]) / (n - 1), 0.0, 1.0))
	var temper := 1.0 + _mood * (0.45 if style == Style.UNPREDICTABLE else 0.08)
	var pfr: float = minf(prof["pfr"] * wide * spot * temper, 0.85)
	var vpip: float = minf(prof["vpip"] * wide * lerpf(1.0, spot, 0.6) * temper, 0.92)
	var stack_bb: float = float(o["bet"] + o["eff"]) / o["bb"]
	if o["raises"] == 0:
		return _open(o, p, pfr, vpip, stack_bb)
	return _face_raise(o, p, wide, vpip, stack_bb, temper)

## Nog niemand verhoogde.
func _open(o: Dictionary, p: float, pfr: float, vpip: float, stack_bb: float) -> Dictionary:
	var bb: float = o["bb"]
	var can_raise: bool = o["lg"]["can_raise"]
	if stack_bb <= 11.0:
		# kleine stack: meedoen is alles of niets
		var top := clampf(pfr * 1.1 + (11.0 - stack_bb) * 0.025, 0.08, 0.85)
		if p < top:
			return _shove(o) if can_raise else {"action": "call"}
		if o["to_call"] == 0:
			return {"action": "check"}
		return {"action": "call"} if p < vpip and stack_bb > 6.0 and prof["pfr"] < 0.12 else {"action": "fold"}
	var go: bool = p < pfr / (1.0 + 0.3 * o["limps"])
	if go and p < 0.02 and _rf() < prof["slow"] * 0.25:
		go = false                # af en toe een val met azen of heren
	if go and can_raise:
		return _raise_to(o, (_around(2.2 + prof["size"] * 0.9, 0.25 + prof["spread"]) + o["limps"]) * bb)
	if o["to_call"] == 0:
		return {"action": "check"}
	# alleen meelopen: kijkerige en wisselvallige spelers vaak, de rest vooral als anderen dat al deden
	var limp := vpip
	if style != Style.CALLER and style != Style.UNPREDICTABLE:
		if o["limps"] > 0:
			limp = lerpf(pfr, vpip, 0.6)
		elif o["to_call"] == o["bb"] and style != Style.CAUTIOUS:
			limp = 0.0            # wie van aanvallen houdt, opent niet met alleen de blind
	if o["to_call"] < bb:
		limp *= 1.35              # de small blind betaalt maar half
	return {"action": "call"} if p < minf(limp, 0.9) else {"action": "fold"}

## Er is verhoogd: folden, meegaan of er nog eens overheen.
func _face_raise(o: Dictionary, p: float, wide: float, vpip: float, stack_bb: float, temper: float) -> Dictionary:
	var bb: float = o["bb"]
	var cost: int = o["call"]
	var part := float(cost) / maxf(1.0, o["stack"])
	var odds := float(cost) / maxf(1.0, o["pot"] + cost)
	var reraise: int = o["raises"]
	var loose := sqrt(wide) * clampf(_habit(o["raiser"], 2, 0.2), 0.6, 2.0)
	if o["lg"]["can_raise"]:
		var three: float = prof["three"] * loose * temper
		if reraise == 2:
			three = minf(0.028, prof["three"] * 0.5) * sqrt(loose)
		elif reraise > 2:
			three = 0.014
		var bluff: bool = reraise == 1 and p > three and p < 0.4 and o["callers"] == 0 and stack_bb > 25.0 \
			and _rf() < prof["three_bluff"] * (1.5 if o["late"] == 0 else 0.7)
		if p < three or bluff:
			var to: float = o["current_bet"] * (_around(3.0 if reraise == 1 else 2.3, 0.35) + (0.4 if o["late"] > 0 else 0.0) + 0.8 * o["callers"])
			var trap: bool = p < 0.015 and reraise == 1 and _rf() < prof["slow"] * 0.4
			if not trap and (not bluff or to < 0.22 * (o["stack"] + o["bet"])):
				return _raise_to(o, to)
	if part > 0.16 or cost > 11.0 * bb:
		# grote inzet, of veel van de stack: uitrekenen tegen wat de ander kan hebben
		if p > 0.62 and o["stack"] > 4.0 * bb:
			return {"action": "fold"}
		var need: float = odds + maxf(prof["margin"], 0.0) + prof["risk"] * part + 0.03 * o["after"]
		if part < 0.6:
			need += 0.08 * (1.0 - part)        # er komen nog inzetten: niet elke kans wordt verzilverd
		return {"action": "call"} if _equity(o) > need else {"action": "fold"}
	# gewone verhoging: de prijs en de plek bepalen hoe ruim we meegaan
	var price := clampf(0.3 / maxf(odds, 0.05), 0.5, 2.2)
	var size := clampf(3.2 * bb / maxf(1.0, cost), 0.35, 1.25)
	var top: float = vpip * 0.72 * price * size * (0.45 if reraise >= 2 else 1.0)
	# kleine paren en gelijke kleuren verdienen het terug als de stacks diep zijn
	var h: Array = o["hole"]
	if stack_bb > 40.0 and part < 0.07 and (h[0] % 13 == h[1] % 13 or h[0] / 13 == h[1] / 13):
		top *= 1.25
	return {"action": "call"} if p < minf(top, 0.85) else {"action": "fold"}

# ------------------------------------------------------------------ waar kan de ander mee zitten

const PB := 48       # vakjes voor de starthand
const QB := 32       # vakjes voor de sterkte op dit bord

## Alle mogelijke handen van een ander op dit bord: kaart 1, kaart 2, score, vakje starthand, vakje sterkte (+QB met een draw).
func _build_combos(o: Dictionary, b: PackedInt32Array) -> void:
	var key := str(o["hole"], o["board"])
	if key == _key:
		return
	_key = key
	var deck := PackedInt32Array()
	for c in 52:
		if not o["hole"].has(c) and not o["board"].has(c):
			deck.append(c)
	var k1 := PackedInt32Array()
	var k2 := PackedInt32Array()
	var sc := PackedInt32Array()
	var early: bool = o["board"].size() < 5
	var step := 2 if early else 1        # op flop en turn volstaat de helft
	var nd := deck.size()
	for x in nd:
		var cx := deck[x]
		for y in range(x + 1 + (x % step), nd, step):
			var cy := deck[y]
			k1.append(cx)
			k2.append(cy)
			sc.append(Ev.score(b, cx, cy))
	var size := sc.size()
	var order := sc.duplicate()
	order.sort()
	var pb := PackedInt32Array()
	var qb := PackedInt32Array()
	pb.resize(size)
	qb.resize(size)
	for x in size:
		var mid := (order.bsearch(sc[x]) + order.bsearch(sc[x], false)) * 0.5 / size
		var q := mini(QB - 1, int(mid * QB))
		if early and q < 24 and Ev.draw_kind(b, k1[x], k2[x]) == 2:
			q += QB
		qb[x] = q
		pb[x] = mini(PB - 1, int(Ev.PRE[k1[x] * 52 + k2[x]] * PB))
	_combos = [k1, k2, sc, pb, qb]

## Gewicht per mogelijke hand van stoel s, opgeteld (om uit te trekken), naar alles wat hij deze hand deed.
func _weights(o: Dictionary, s: int) -> PackedFloat32Array:
	var top := _range_top(o, s)
	var r: Dictionary = o["pre"].get(s, {})
	var role: int = r.get("role", 0)
	var lp := PackedFloat32Array()
	for k in PB:
		var x := (k + 0.5) / PB
		var w := 0.02 + 1.0 / (1.0 + exp((x - top) / (0.02 + top * 0.12)))
		if (role == 4 or role == 5) and x < 0.05 and not r.get("raised", false):
			w *= 0.35             # met iets heel moois had hij verhoogd
		elif role == 0 and x < 0.1:
			w *= 0.4
		lp.append(w)
	var lq := PackedFloat32Array()
	lq.resize(QB * 2)
	lq.fill(1.0)
	var wild := clampf(_habit(s, 3, 0.3), 0.55, 2.4)
	var now: int = o["board"].size() - 1
	for ev in o["acts"].get(s, []):
		var same: bool = ev[0] == now
		var frac: float = minf(ev[2], 2.0)
		for k in QB * 2:
			var q := ((k % QB) + 0.5) / QB
			var drawy := k >= QB
			var w := 1.0
			match ev[1]:
				"bet", "raise":
					var up: bool = ev[1] == "raise"
					var t := 0.5 + 0.2 * minf(frac, 1.3) + (0.1 if up else 0.0) - 0.1 * (wild - 1.0)
					var weak := 0.4                  # vorige straat: kan van alles zijn geworden
					if same:
						weak = clampf(BLUFF_BASE * wild * (0.6 if up else 1.0), 0.04, 0.42)
					w = maxf(1.0 / (1.0 + exp((t - q) / 0.05)), maxf(weak, minf(0.5 * wild, 0.9) if drawy else 0.0))
				"call":
					var t2 := 0.38 + 0.22 * minf(frac, 1.2)
					w = maxf(1.0 / (1.0 + exp((t2 - q) / 0.06)), 0.8 if drawy else (0.08 if same else 0.22))
					if q > 0.94:
						w *= 0.65
				"check":
					if q > 0.8:
						w = 0.6
			lq[k] *= w
	var pb: PackedInt32Array = _combos[3]
	var qb: PackedInt32Array = _combos[4]
	var out := PackedFloat32Array()
	out.resize(pb.size())
	var sum := 0.0
	for k in pb.size():
		sum += lp[pb[k]] * lq[qb[k]]
		out[k] = sum
	return out

## Kans om deze hand te winnen als er niet meer wordt ingezet (gelijkspel telt voor het deel dat je krijgt).
func _equity(o: Dictionary) -> float:
	var hole: Array = o["hole"]
	var b := Ev.base(o["board"])
	var ranges: Array = []
	if o["board"].is_empty():
		for s in o["opps"]:
			if o["pre"].has(s):            # wie nog moet beslissen, telt hier niet mee
				ranges.append(_range_top(o, s))
		return _draw_out(o, b, ranges if not ranges.is_empty() else [1.0])
	_build_combos(o, b)
	for s in o["opps"]:
		ranges.append(_weights(o, s))
	if o["board"].size() < 5 or ranges.size() > 1:
		return _draw_out(o, b, ranges)
	# river tegen een speler: precies uit te tellen
	var mine := Ev.score(b, hole[0], hole[1])
	var sc: PackedInt32Array = _combos[2]
	var cum: PackedFloat32Array = ranges[0]
	var won := 0.0
	var before := 0.0
	for k in sc.size():
		if sc[k] <= mine:
			won += (cum[k] - before) * (0.5 if sc[k] == mine else 1.0)
		before = cum[k]
	return won / maxf(before, 0.0001)

## Trekt telkens handen voor de anderen en de rest van het bord. `ranges`: per ander de opgetelde gewichten (na de flop)
## of het deel van de starthanden (voor de flop).
func _draw_out(o: Dictionary, b0: PackedInt32Array, ranges: Array) -> float:
	var hole: Array = o["hole"]
	var pre: bool = o["board"].is_empty()
	var k1: PackedInt32Array = PackedInt32Array() if pre else _combos[0]
	var k2: PackedInt32Array = PackedInt32Array() if pre else _combos[1]
	var todo: int = 5 - o["board"].size()
	var others := ranges.size()
	var count := SAMPLES if others < 3 else SAMPLES * 2 / 3
	var mask0 := 0
	for c in hole + o["board"]:
		mask0 |= 1 << c
	var cards := PackedInt32Array()
	cards.resize(others * 2)
	var won := 0.0
	for t in count:
		var mask := mask0
		for k in others:
			var a := 0
			var c := 0
			for attempt in (200 if pre else 30):
				if pre:
					a = rng.randi_range(0, 51)
					c = rng.randi_range(0, 51)
					if a == c or Ev.PRE[a * 52 + c] > ranges[k]:
						continue
				else:
					var cum: PackedFloat32Array = ranges[k]
					var x := mini(cum.bsearch(_rf() * cum[-1]), cum.size() - 1)
					a = k1[x]
					c = k2[x]
				if mask & (1 << a) == 0 and mask & (1 << c) == 0:
					break
			mask |= (1 << a) | (1 << c)
			cards[k * 2] = a
			cards[k * 2 + 1] = c
		var b := b0.duplicate()
		for k in todo:
			var c: int = rng.randi_range(0, 51)
			while mask & (1 << c):
				c = rng.randi_range(0, 51)
			mask |= 1 << c
			Ev.add(b, c)
		var mine := Ev.score(b, hole[0], hole[1])
		var share := 1
		for k in others:
			var his := Ev.score(b, cards[k * 2], cards[k * 2 + 1])
			if his > mine:
				share = 0
				break
			if his == mine:
				share += 1
		if share > 0:
			won += 1.0 / share
	return won / count

# ------------------------------------------------------------------ na de flop

func _postflop(o: Dictionary) -> Dictionary:
	var b := Ev.base(o["board"])
	var hole: Array = o["hole"]
	var mine := Ev.score(b, hole[0], hole[1])
	var table := Ev.score_board(b)
	var river: bool = o["board"].size() == 5
	var eq := _equity(o)
	var h := {"eq": eq, "eq1": pow(eq, 1.0 / o["opps"].size()),        # eq1: omgerekend naar een tegenstander
		"own": Ev.own_hand(mine, table), "river": river, "draw": 0 if river else Ev.draw_kind(b, hole[0], hole[1]),
		"ace": hole[0] % 13 == 12 or hole[1] % 13 == 12, "over": Ev.HI[b[0]] < mini(hole[0] % 13, hole[1] % 13) + 2,
		"board_made": table >> 20 >= 4}
	return _face_bet(o, h) if o["to_call"] > 0 else _lead(o, h, b)

## Er ligt een inzet: folden, callen of verhogen.
func _face_bet(o: Dictionary, h: Dictionary) -> Dictionary:
	var cost: int = o["call"]
	var pot: int = o["pot"]
	var part := float(cost) / maxf(1.0, o["stack"])
	var odds := float(cost) / maxf(1.0, pot + cost)
	var frac := float(cost) / maxf(1.0, pot - cost)           # inzet ten opzichte van de pot die er lag
	var eq: float = h["eq"]
	var opps: int = o["opps"].size()
	if o["lg"]["can_raise"]:
		var want: float = 0.76 + prof["value"] + 0.07 * maxi(0, o["street_raises"] - 1) + 0.06 * part
		if h["eq1"] > want and (h["own"] or h["board_made"]):
			var keen: float = prof["raise"] + (0.3 if h["eq1"] > 0.9 else 0.0)
			if (o["street_raises"] >= 3 and h["eq1"] < 0.93) or (not h["river"] and h["eq1"] > 0.93 and _rf() < prof["slow"]):
				keen = 0.0
			if _rf() < keen:
				return _raise_post(o)
		elif opps == 1 and o["street_raises"] == 1 and part < 0.22 and frac < 0.9 and not h["own"]:
			# zonder hand verhogen: liefst met een draw, anders zelden, en nooit tegen een tweede verhoging
			if _rf() < prof["semi"] * (1.0 if h["draw"] == 2 else 0.22) and o["current_bet"] * 3 < 0.4 * (o["stack"] + o["bet"]):
				return _raise_post(o)
	if not h["own"] and not h["board_made"] and h["draw"] < 2 and _give_up(o, h, part, frac, odds):
		return {"action": "fold"}
	# callen: is de prijs goed genoeg? Nieuwsgierigheid telt alleen bij bedragen die geen pijn doen.
	var need: float = odds + prof["risk"] * part
	need += prof["margin"] * (clampf(1.0 - part * 2.2, 0.0, 1.0) if prof["margin"] < 0.0 else 1.0)
	if not h["river"]:
		if h["draw"] == 2 and part < 0.25:
			need -= 0.05          # raakt hij, dan volgt er meer
		elif part < 0.5:
			need += 0.03 if o["late"] == 0 else 0.055
	need = _around(need + 0.015 * o["after"], 0.03)
	if part > 0.5:
		need = maxf(need, odds + 0.02)
	return {"action": "call"} if eq > need else {"action": "fold"}

## Geen paar, geen goede draw: een serieuze inzet betaal je dan niet, hoe nieuwsgierig je ook bent.
func _give_up(o: Dictionary, h: Dictionary, part: float, frac: float, odds: float) -> bool:
	match o["board"].size():
		5:
			if frac <= 0.2 and part <= 0.05:
				return false
			# met alleen een aas af en toe een bluf willen vangen
			return not (h["ace"] and o["opps"].size() == 1 and frac <= 0.8 and part < 0.2 and h["eq"] > odds and _rf() < prof["hero"])
		4:
			if frac <= 0.4 and part <= 0.08:
				return false
			return frac > 0.55 or part > 0.1 or not (h["draw"] == 1 or (h["ace"] and _rf() < prof["hero"]))
	if part > 0.3:
		return true
	if part > 0.12 or frac > 1.0:
		return h["eq"] < odds + 0.08
	return frac > 0.5 and not h["over"] and not h["ace"] and h["draw"] == 0

## Er ligt nog niets: checken, voor waarde inzetten of bluffen.
func _lead(o: Dictionary, h: Dictionary, b: PackedInt32Array) -> Dictionary:
	if not o["lg"]["can_raise"]:
		return {"action": "check"}
	var opps: int = o["opps"].size()
	var last: bool = o["late"] == 0
	var street: int = o["board"].size() - 1
	var led := _drove(o, o["me"], street)      # had ik vorige ronde het initiatief?
	var wait := false                          # of een ander, die nog niet geweest is
	if not led and not last:
		for s in o["opps"]:
			wait = wait or _drove(o, s, street)
	var eq1: float = h["eq1"]
	# waarde: goed genoeg om door een slechtere hand betaald te worden
	var want: float = 0.63 + prof["value"] + 0.03 * (opps - 1) + (0.04 if h["river"] else 0.0)
	if h["own"] and eq1 > want:
		var chance := 0.82 if eq1 > want + 0.08 else 0.55
		if wait:
			chance *= 0.3         # laat de inzetter maar komen
		if eq1 > 0.93 and not h["river"]:
			chance *= 1.0 - prof["slow"]
		return _bet(o, h, b, true) if _rf() < chance else {"action": "check"}
	if wait:
		return {"action": "check"}
	# bluffen: met iets dat zelf niet wint, tegen weinig spelers, het liefst met kans op verbetering
	if eq1 > 0.5 and h["draw"] < 2 and not (led and street == 2):
		return {"action": "check"}
	var p := 0.0
	if led:
		p = [prof["cbet"], prof["barrel"], prof["river_bluff"]][street - 2]
		if h["river"] and (h["own"] or eq1 > 0.42):
			p *= 0.3
	else:
		p = prof["stab"] * (1.0 if last else 0.45) * (0.6 if h["own"] else 1.0)
	if h["draw"] == 2:
		p = minf(0.9, p * 1.4 + 0.08)
	p *= [1.0, 1.0, 0.5, 0.2, 0.1, 0.05][mini(opps, 5)]
	if style == Style.UNPREDICTABLE:
		p *= 1.0 + 0.6 * _mood
	if o["eff"] < 0.6 * o["pot"]:
		p *= 0.35                 # wie al bijna alles in de pot heeft, foldt niet meer
	return _bet(o, h, b, false) if _rf() < p else {"action": "check"}

## Zette stoel s in de vorige ronde als laatste in (of verhoogde hij voor de flop als laatste)?
static func _drove(o: Dictionary, s: int, street: int) -> bool:
	if street == 2:
		return o["raiser"] == s
	for ev in o["acts"].get(s, []):
		if ev[0] == street - 1 and (ev[1] == "bet" or ev[1] == "raise"):
			return true
	return false

# ------------------------------------------------------------------ bedragen

## Inzet als deel van de pot. De hoogte hangt af van bord, straat en speler, niet van de hand: een bluf oogt als waarde.
func _bet(o: Dictionary, h: Dictionary, b: PackedInt32Array, value: bool) -> Dictionary:
	var f: float = prof["size"]
	var street: int = o["board"].size() - 1
	if street < 4:
		var suited := 0
		for s in range(4, 8):
			suited = maxi(suited, Ev.POP[b[s]])
		f *= 1.15 if suited >= 2 and (suited >= 3 or Ev.DRAW[b[0]] > 0 or Ev.POP[b[0] >> 6] >= 2) else 0.9
	if street == 2:
		f *= 0.9
	f = _around(f, prof["spread"])
	if street >= 3 and (h["eq1"] > 0.86 or h["eq1"] < 0.25) and _rf() < prof["overbet"]:
		f = _around(1.3, 0.25)
	var amount: float = clampf(f, 0.28, 1.6) * o["pot"]
	if amount > 0.6 * o["eff"]:
		# bijna alles: dan meteen alles, of met een matige hand liever iets kleins
		if (value and h["eq1"] > 0.74) or (not value and (h["draw"] == 2 or _rf() < prof["river_bluff"])):
			return _shove(o)
		amount = 0.35 * o["eff"]
		if amount < 0.22 * o["pot"]:
			return {"action": "check"}
	return _raise_to(o, amount)

func _raise_post(o: Dictionary) -> Dictionary:
	var to: float = o["current_bet"] * _around(2.7 if o["street_raises"] < 2 else 2.3, 0.4)
	return _raise_to(o, maxf(to, o["current_bet"] + 0.45 * o["pot"]))

## Verhogen (of inzetten) tot een rond bedrag. Wie daarmee het grootste deel van zijn stack inzet, gaat all-in.
func _raise_to(o: Dictionary, to: float) -> Dictionary:
	var lg: Dictionary = o["lg"]
	if to - o["bet"] > 0.6 * o["eff"] or lg["min_raise_to"] - o["bet"] >= o["eff"]:
		return _shove(o)
	var unit: int = o["sb"]
	for step in [2, 5, 10, 20, 50, 100]:
		if to >= 18.0 * step * o["sb"]:
			unit = step * o["sb"]
	var amount := clampi(int(round(to / unit)) * unit, lg["min_raise_to"], o["bet"] + o["eff"])
	return {"action": lg["kind"], "amount": amount}

## Alles erin. Hebben de anderen minder, dan precies genoeg om hen voor alles te laten kiezen.
func _shove(o: Dictionary) -> Dictionary:
	var lg: Dictionary = o["lg"]
	var to := maxi(o["bet"] + o["eff"], lg["min_raise_to"])
	if to < lg["max_raise_to"]:
		return {"action": lg["kind"], "amount": to}
	return {"action": "allin"}

## Laatste controle: alleen wat volgens de regels mag, en nooit folden als checken gratis is.
static func _tidy(o: Dictionary, c: Dictionary) -> Dictionary:
	var lg: Dictionary = o["lg"]
	var a: String = c["action"]
	if a == "fold" and lg["can_check"]:
		return {"action": "check"}
	if a in ["bet", "raise", "allin"] and not lg["can_raise"]:
		return {"action": "call"} if lg["can_call"] else {"action": "check"}
	return c

# ------------------------------------------------------------------ grove handsterkte (alleen voor de tells)

## Sterkte 0..1 (grove schatting).
static func hand_strength(hole: Array, board: Array) -> float:
	if board.is_empty():
		return _preflop_strength(hole)
	var all := hole + board
	var score := Evaluator.evaluate(all)
	var cat := Evaluator.category(score)
	var top_rank := (score >> 16) & 15
	var base := 0.0
	match cat:
		Evaluator.Category.HIGH_CARD: base = 0.08 + top_rank / 14.0 * 0.12
		Evaluator.Category.PAIR: base = 0.32 + top_rank / 14.0 * 0.22
		Evaluator.Category.TWO_PAIR: base = 0.72
		Evaluator.Category.TRIPS: base = 0.8
		Evaluator.Category.STRAIGHT: base = 0.86
		Evaluator.Category.FLUSH: base = 0.9
		Evaluator.Category.FULL_HOUSE: base = 0.96
		_: base = 1.0
	# speelt het bord de hand zelf (zonder onze kaarten)? dan is het weinig waard
	if Evaluator.category(Evaluator.evaluate(board)) >= cat and cat <= Evaluator.Category.TWO_PAIR:
		base -= 0.15
	if board.size() < 5:
		base += _draw_bonus(all)
	return clampf(base, 0.0, 1.0)

static func _preflop_strength(hole: Array) -> float:
	var r1 := Card.rank(hole[0])
	var r2 := Card.rank(hole[1])
	var hi := maxi(r1, r2)
	var lo := mini(r1, r2)
	if hi == lo:
		return 0.5 + (hi - 2) / 12.0 * 0.5
	var v := ((hi - 2) + (lo - 2) * 0.5) / 18.0 * 0.6
	if Card.suit(hole[0]) == Card.suit(hole[1]):
		v += 0.05
	if hi - lo <= 2:
		v += 0.04
	return clampf(v, 0.0, 0.95)

static func _draw_bonus(cards: Array) -> float:
	var suits := [0, 0, 0, 0]
	var has := PackedByteArray()
	has.resize(15)
	for c in cards:
		suits[Card.suit(c)] += 1
		has[Card.rank(c)] = 1
	var bonus := 0.0
	if suits.max() == 4:
		bonus += 0.12
	has[1] = has[14]
	for lo in range(1, 11):
		if has[lo] + has[lo + 1] + has[lo + 2] + has[lo + 3] + has[lo + 4] == 4:
			bonus += 0.08
			break
	return bonus
