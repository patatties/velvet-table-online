extends RefCounted
## Idle-leven: wachtende bots doen af en toe iets kleins (fiches stapelen of schudden, een slokje, naar het uitzicht
## kijken, de armen verleggen). Deze planner bepaalt wie wanneer wat doet, met een harde grens: hooguit MAX_ACTIVE
## tegelijk aan tafel, en tussen twee starts altijd even rust, zodat het rustig blijft (PKR: 1-2 tegelijk).
## Puur rekenwerk (geen nodes); AvatarDirector zegt wie in aanmerking komt en laat de AvatarActor het gebaar maken.

const MAX_ACTIVE := 2
const KINDS := ["drink", "stack", "riffle", "view", "arms", "fingers"]
## Geschatte duur per soort (seconden): zo lang telt iemand als bezig.
const DUR := {"drink": 6.5, "stack": 4.0, "riffle": 3.6, "view": 5.0, "arms": 2.0, "fingers": 2.6}
## Voorkeur per temperament (zelfverzekerd, nerveus, ontspannen), in de volgorde van KINDS: de zelfverzekerde stapelt
## netjes, de nerveuze schudt fiches en verlegt vaak zijn armen, de ontspannene drinkt en kijkt naar het uitzicht.
const WEIGHTS := [
	[1.0, 3.0, 1.2, 1.2, 1.0, 0.8],
	[1.2, 1.0, 3.0, 0.8, 2.0, 2.6],
	[3.0, 0.8, 0.8, 3.0, 1.2, 1.4],
]

var rng := RandomNumberGenerator.new()
var _until: Array = []       # per stoel: tot wanneer bezig (-1 = niet)
var _next: Array = []        # per stoel: niet eerder dan dit weer iets doen
var _gap_next := 0.0         # tafelbreed: niet eerder dan dit een volgende start

func setup(n: int, seed_value := 0) -> void:
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	_until.clear()
	_next.clear()
	for i in n:
		_until.append(-1.0)
		_next.append(rng.randf_range(4.0, 16.0))
	_gap_next = rng.randf_range(2.8, 6.0)

func active_count(t: float) -> int:
	var c := 0
	for u in _until:
		if u > t:
			c += 1
	return c

func is_active(seat: int, t: float) -> bool:
	return seat >= 0 and seat < _until.size() and _until[seat] > t

## Kies (hooguit) één nieuwe idle: {"seat": i, "kind": "drink"} of {} als het nu niet past.
## eligible: per stoel of die nu iets mag doen; tempers: per stoel het temperament (-1 = onbekend).
func pick(t: float, eligible: Array, tempers: Array) -> Dictionary:
	if t < _gap_next or active_count(t) >= MAX_ACTIVE:
		return {}
	var cands: Array = []
	for i in mini(eligible.size(), _until.size()):
		if eligible[i] and _until[i] <= t and t >= _next[i]:
			cands.append(i)
	if cands.is_empty():
		return {}
	var seat: int = cands[rng.randi() % cands.size()]
	var tp: int = tempers[seat] if seat < tempers.size() else -1
	var w: Array = WEIGHTS[tp] if tp >= 0 and tp < WEIGHTS.size() else [1.0, 1.0, 1.0, 1.0, 1.0]
	var total := 0.0
	for x in w:
		total += x
	var r := rng.randf() * total
	var kind: String = KINDS[KINDS.size() - 1]
	for k in KINDS.size():
		r -= w[k]
		if r <= 0.0:
			kind = KINDS[k]
			break
	return {"seat": seat, "kind": kind}

## De idle is echt begonnen: stoel is bezig, en de tafel wacht even met de volgende.
func started(seat: int, kind: String, t: float) -> void:
	var d: float = DUR.get(kind, 4.0)
	_until[seat] = t + d
	_next[seat] = t + d + rng.randf_range(9.0, 22.0)
	_gap_next = t + rng.randf_range(2.8, 6.5)

## Kon niet (geen glas, handen bezig): deze stoel later nog eens.
func skipped(seat: int, t: float) -> void:
	_next[seat] = t + rng.randf_range(3.0, 8.0)

## Afgebroken (de bot is aan de beurt, of er gebeurt iets): niet meer bezig.
func cancel(seat: int, t: float) -> void:
	if seat >= 0 and seat < _until.size() and _until[seat] > t:
		_until[seat] = t

## Even niemand iets laten beginnen (showdown, nieuwe boardkaarten: iedereen kijkt).
func hush(t: float, secs: float) -> void:
	_gap_next = maxf(_gap_next, t + secs)
