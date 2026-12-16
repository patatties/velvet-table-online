extends RefCounted
## Welke uitslag is een groot moment, en hoeveel tijd krijgt die? Puur rekenwerk (geen scene), gedeeld door de tafel
## (RewardMoment), de stemmen en de LAN-host (NetHost rekt er zijn pauze mee). Gewone handen krijgen nooit extra tijd.

const Winnings = preload("winnings.gd")

const MIN_BB := 40.0           # vanaf zoveel big blinds winst is het een groot moment
const FULL_BB := 200.0         # vanaf hier duurt het niet langer meer
const TENSE_BB := 40.0         # spanning (geluid): pot vanaf zoveel big blinds ...
const TENSE_ALLIN_BB := 20.0   # ... of een all-in in een pot vanaf hier

## Zo lang (s, spelsnelheid 1) blijft de fichesshot na de uitbetaling staan en daarna het gezicht van de verliezer: [klein, vol].
const OWN_CHIPS := [0.5, 1.3]
const OWN_LOSER := [2.3, 3.1]
const BOT_CHIPS := [0.1, 0.4]
const BOT_LOSER := [1.5, 2.0]
const BUST_WAIT := 1.6           # wie eruit ligt: zo lang balen en groeten voor hij opstaat
const QUICK := 1.7               # na een eigen fold: een enkel kort shot
const LEAVE := 3.2             # iemand staat op en verlaat de tafel
const RETURN := 0.9            # camera terug
const BRIEF_BELOW := 0.5       # onder dit belang (core/stakes.gd) krijgt een uitschakeling geen eigen shots ...
const BRIEF_FIRST := 0.6       # eerst de winnende kaarten; de handen lagen meestal al open
const BRIEF_LEAVE := 1.5       # ... maar staat hij vlot op en loopt weg terwijl de pot naar de winnaar gaat

## {"winner", "loser" (-1 = niemand), "won", "bb", "big", "size" 0..1, "busts": [stoelen]}.
## `invested`: wat elke stoel deze hand inzette; `stacks`: de stacks na de uitslag.
static func read(result: Dictionary, invested: Array, stacks: Array, big_blind: int) -> Dictionary:
	var won := Winnings.won(result)
	var out := {"winner": -1, "loser": -1, "won": 0, "bb": 0.0, "big": false, "size": 0.0, "busts": []}
	for i in won.size():
		if won[i] > out["won"]:
			out["won"] = won[i]
			out["winner"] = i
	out["bb"] = float(out["won"]) / maxi(big_blind, 1)
	# een gedeelde pot waarin de winnaar vooral zijn eigen inzet terugkrijgt is geen groot moment
	var w: int = out["winner"]
	var gain := 0
	if w >= 0:
		gain = int(won[w]) - (maxi(0, int(invested[w]) - int(Winnings.refunds(result)[w])) if w < invested.size() else 0)
	out["big"] = w >= 0 and out["bb"] >= MIN_BB and gain * 4 >= int(won[w])
	out["size"] = clampf((out["bb"] - MIN_BB) / (FULL_BB - MIN_BB), 0.0, 1.0)
	var most := 0
	for i in mini(invested.size(), stacks.size()):
		var put: int = int(invested[i])
		if put <= 0 or (i < won.size() and won[i] > 0):
			continue
		if int(stacks[i]) == 0:
			out["busts"].append(i)
		# wie eruit ligt gaat voor; anders wie het meeste kwijt is
		var weight: int = put + (1 << 40 if int(stacks[i]) == 0 else 0)
		if weight > most:
			most = weight
			out["loser"] = i
	return out

## Stoelen die met deze uitslag hun laatste fiches kwijt zijn. `seats`: Seat's met total en stack.
static func busts(result: Dictionary, seats: Array) -> Array:
	var put: Array = []
	var stacks: Array = []
	for s in seats:
		put.append(s.total)
		stacks.append(s.stack)
	return read(result, put, stacks, 1)["busts"]

static func is_moment(m: Dictionary) -> bool:
	return m["big"] or not m["busts"].is_empty()

## Iemand ligt eruit in een pot waar het verder nergens om ging: kort houden.
static func is_brief(m: Dictionary, stakes: float) -> bool:
	return not m["big"] and not m["busts"].is_empty() and stakes < BRIEF_BELOW

static func _mix(r: Array, size: float) -> float:
	return lerpf(r[0], r[1], size)

## Tijd op de fiches na de uitbetaling / op de verliezer.
static func chips_secs(own: bool, size: float) -> float:
	return _mix(OWN_CHIPS if own else BOT_CHIPS, size)

static func loser_secs(own: bool, size: float) -> float:
	return _mix(OWN_LOSER if own else BOT_LOSER, size)

## Schatting van het hele moment vanaf de uitslag (s): de LAN-host wacht zo lang, want hij ziet de clients niet.
## `own`: wint er een mens?
static func estimate(m: Dictionary, own: bool, stakes := 1.0) -> float:
	if not is_moment(m):
		return 0.0
	if is_brief(m, stakes):
		return BRIEF_FIRST + LEAVE / BRIEF_LEAVE
	var t := 3.0 + RETURN           # uitbetalen en terug
	if m["big"]:
		t += 0.8 + chips_secs(own, m["size"])
		if m["loser"] >= 0 and m["busts"].is_empty():
			t += loser_secs(own, m["size"]) + 0.5
	if not m["busts"].is_empty():
		t += 0.5 + BUST_WAIT + LEAVE
	return t
