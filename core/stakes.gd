extends RefCounted
## Het belang van een all-in of uitslag: 0 = klein (vlot afhandelen), 1 = groot (alle tijd voor de spanning).
## Telt mee: de pot in big blinds, of er een mens in de hand zit, en of er iemand uit kan vallen. Puur rekenwerk, gedeeld
## door de lokale controller, de LAN-host en de LAN-client: die hebben dezelfde pot en stoelen en komen dus op hetzelfde uit.

const SMALL_BB := 20.0        # een pot tot hier is klein ...
const BIG_BB := 40.0          # ... en vanaf hier groot (= BigMoment.MIN_BB)
const HUMAN := 1.5            # zit er een mens in de hand, dan telt de pot zwaarder
const BUST := 1.25            # en ook als er iemand uit kan vallen
const HUMAN_OUT := 0.3        # kan een mens zelf uitvallen, dan is het nooit helemaal klein: wel adem bij elke kaart, maar om een
                              # restje van een paar big blinds geen halve minuut (0,6 was ruim 27 s); vanaf zo'n 15 bb telt de pot vanzelf

static func level(pot: int, big_blind: int, human_in: bool, bust: bool, human_bust := false) -> float:
	var bb := float(pot) / maxi(big_blind, 1)
	if human_in:
		bb *= HUMAN
	if bust:
		bb *= BUST
	var s := clampf((bb - SMALL_BB) / (BIG_BB - SMALL_BB), 0.0, 1.0)
	return maxf(s, HUMAN_OUT) if human_bust else s

## Belang van de lopende hand. `seats`: Seat's (total, stack, in_hand, folded); `humans`: stoelen met een mens; `paid`: wat elke
## stoel met de uitslag al bij zijn stack kreeg (het model is dan al verder dan het beeld).
static func of(seats: Array, big_blind: int, humans: Array, paid := []) -> float:
	var live: Array = range(seats.size()).filter(func(i): return seats[i].in_hand and not seats[i].folded)
	var left := func(i: int) -> int: return int(seats[i].stack) - (int(paid[i]) if i < paid.size() else 0)
	var human_in := false
	var bust := false
	var human_bust := false
	var top := 0                # het meeste dat nog gecalld is of kan worden: wat daarboven ligt komt terug
	for i in live:
		var others := 0
		for k in live:
			if k != i:
				others = maxi(others, int(seats[k].total) + left.call(k))
		top = maxi(top, mini(int(seats[i].total), others))
		var human: bool = humans.has(i)
		human_in = human_in or human
		if left.call(i) <= 0 and int(seats[i].total) <= others:      # niet wie iedereen dekt: die krijgt zijn overschot terug
			bust = true
			human_bust = human_bust or human
	var pot := 0
	for s in seats:
		pot += mini(int(s.total), top)
	return level(pot, big_blind, human_in, bust, human_bust)

## Een duur die met het belang meegroeit.
static func secs(small: float, big: float, s: float) -> float:
	return lerpf(small, big, clampf(s, 0.0, 1.0))
