extends RefCounted
## All-in-runout: er kan niemand meer inzetten, maar er komen nog bordkaarten. Dan gaan eerst alle handen open en komt de
## rest van het bord kaart voor kaart, met een adempauze ertussen. Puur rekenwerk, gedeeld door de lokale controller,
## de LAN-host en de LAN-client, zodat iedereen dezelfde regel gebruikt.

const HandNames = preload("hand_names.gd")

## Alle tijden hieronder zijn die van een grote pot; `stakes` (core/stakes.gd, 0..1) maakt ze bij een kleine korter.
const SMALL := 0.35            # zo veel blijft er van de stiltes over als het nergens om gaat
const SMALL_STREET := 0.7     # en zo snel volgen de kaarten elkaar dan op (s na het leggen, zonder op de dealer te wachten)
const NET_LAND := 0.55        # LAN: bij de spelers moet elke kaart nog landen en omdraaien; anders blijft de uitslag te kort staan
const FOLDED_MAX := 1.4        # hooguit zo veel sneller als je zelf al gepast hebt ("After I fold")
const DEALER_WAIT := 0.5       # vanaf dit belang wacht het bord tot de dealer elke kaart heeft genoemd

const OPEN_PAUSE := 0.7        # alle handen liggen open (met winstkans): even kijken voor de eerste kaart komt (s)
const RIVER_HOLD := 0.9        # na de river: even laten landen voor de uitslag
const ALLIN_HOLD := 0.8        # extra stilte aan tafel na een all-in; alleen dan
const ALLIN_HUMAN_HOLD := 0.9  # moet de mens daarna beslissen: eerst de fiches zien liggen

## Adempauze voor deze straat (PokerHand.Phase: 2 flop, 3 turn, 4 river): hoe dichter bij de beslissing, hoe langer.
static func breath(phase: int, stakes := 1.0) -> float:
	match phase:
		3: return 0.7 * soften(stakes)
		4: return 1.2 * soften(stakes)
	return 0.3 * soften(stakes)

## Factor voor een stilte bij dit belang.
static func soften(stakes: float) -> float:
	return lerpf(SMALL, 1.0, clampf(stakes, 0.0, 1.0))

## Kleine pot: van de ene kaart tot de volgende (de flop heeft drie kaarten om te leggen).
static func street_secs(n_cards: int) -> float:
	return SMALL_STREET + (0.5 if n_cards >= 3 else 0.0)

## Wacht het bord op de stem van de dealer? Bij een kleine pot noemt hij alleen de straat en lopen de kaarten door.
static func waits_for_dealer(stakes: float) -> bool:
	return stakes >= DEALER_WAIT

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
