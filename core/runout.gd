extends RefCounted
## All-in-runout: er kan niemand meer inzetten, maar er komen nog bordkaarten. Dan gaan eerst alle handen open en komt de
## rest van het bord kaart voor kaart, met een adempauze ertussen. Puur rekenwerk, gedeeld door de lokale controller,
## de LAN-host en de LAN-client, zodat iedereen dezelfde regel gebruikt.

const HandNames = preload("hand_names.gd")

const OPEN_PAUSE := 0.7        # alle handen liggen open (met winstkans): even kijken voor de eerste kaart komt (s)
const RIVER_HOLD := 0.9        # na de river: even laten landen voor de uitslag
const ALLIN_HOLD := 0.8        # extra stilte aan tafel na een all-in; alleen dan
const ALLIN_HUMAN_HOLD := 0.9  # moet de mens daarna beslissen: eerst de fiches zien liggen

## Adempauze voor deze straat (PokerHand.Phase: 2 flop, 3 turn, 4 river): hoe dichter bij de beslissing, hoe langer.
static func breath(phase: int) -> float:
	match phase:
		3: return 0.7
		4: return 1.2
	return 0.3

## Volgt er vanaf regel `idx` van het actielog alleen nog bord en een showdown? Dan is het inzetten klaar en mogen de
## handen open. Bij een zijpot waarin nog twee spelers kunnen inzetten stopt het log bij een straat zonder uitslag.
static func pending(action_log: Array, idx: int) -> bool:
	var streets := 0
	for k in range(maxi(idx, 0), action_log.size()):
		var e: Dictionary = action_log[k]
		match str(e.get("t", "")):
			"street": streets += 1
			"result": return streets > 0 and bool(e.get("showdown", false))
			_: return false
	return false

## Kan er volgens de stoelen (LAN-spiegel) niemand meer inzetten? Hooguit een speler met fiches, en iedereen die nog
## meedoet heeft de hoogste inzet gecalld of is all-in.
static func closed(seats: Array) -> bool:
	var live := 0
	var can_act := 0
	var top := 0
	for s in seats:
		top = maxi(top, s.bet)
	for s in seats:
		if not s.in_hand or s.folded:
			continue
		live += 1
		if s.stack > 0:
			can_act += 1
			if s.bet < top:
				return false
	return live >= 2 and can_act <= 1

## Handnamen bij het bord dat er ligt; leeg zolang er nog geen flop is. Kickers pas als het bord compleet is: tijdens de
## runout staat alleen de korte naam op het plaatje en in het log.
static func names(hands: Dictionary, board: Array) -> Dictionary:
	if board.size() >= 5:
		return HandNames.describe_group(hands, board)
	var out := {}
	for i in hands:
		out[i] = HandNames.describe(hands[i] + board) if board.size() >= 3 else ""
	return out
