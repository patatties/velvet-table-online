extends RefCounted
## Showdown-regie zonder beeld: in welke volgorde handen opengaan en welke kaarten de winnende vijf zijn.
## Werkt los van de tafel, zodat host, client en tests dezelfde uitkomst krijgen.

const HandNames = preload("hand_names.gd")

const STEP := 0.65        # seconden per hand die wordt omgedraaid (bij tempo 1,0)
const LEAD := 0.5         # aanloop voor de eerste hand

## Hoe lang de showdown-presentatie duurt voor `hands` handen (de uitslag volgt daarna).
static func duration(hands: int, stakes := 1.0) -> float:
	return (LEAD + STEP * maxi(hands, 1)) * rate(stakes)

## Bij een kleine pot gaan de handen vlotter open (zie Stakes).
static func rate(stakes: float) -> float:
	return lerpf(0.65, 1.0, clampf(stakes, 0.0, 1.0))

## Volgorde van tonen: de laatste agressor eerst, dan met de klok mee (oplopende stoelnummers; zo loopt ook de actie).
## Zonder agressor (iedereen checkte door of de actie was al klaar): de eerste actieve speler links van de button.
static func order(active: Array, seat_count: int, button: int, aggressor: int) -> Array:
	var start := aggressor if aggressor >= 0 and active.has(aggressor) else (button + 1) % maxi(seat_count, 1)
	var out: Array = []
	for k in seat_count:
		var s := (start + k) % seat_count
		if active.has(s):
			out.append(s)
	return out

## De winnende vijf kaarten per winnaar: {stoel: [5 kaarten]} (uit 2 kaarten in de hand + het bord).
static func winning_fives(holes: Dictionary, board: Array, winners: Array) -> Dictionary:
	var out := {}
	for i in winners:
		if holes.has(i):
			out[i] = HandNames.best_five(holes[i] + board)
	return out

## Welke bordkaarten horen bij (een van) de winnende vijf? Geeft een set {kaart: true}.
static func lit_board(fives: Dictionary, board: Array) -> Dictionary:
	var out := {}
	for i in fives:
		for c in fives[i]:
			if board.has(c):
				out[c] = true
	return out

## Handnaam voor het banner. Bij een gedeelde pot met dezelfde handnaam krijgen beide winnaars hem; leeg zonder 5 kaarten.
static func hand_title(hole: Array, board: Array) -> String:
	return HandNames.describe(hole + board) if board.size() >= 3 else ""
