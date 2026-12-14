extends RefCounted
## Handsterkte-hint voor de speler zelf: wat je nu hebt ("Two Pair, Aces and Sevens") en eventueel een draw
## ("Flush Draw", "Open-Ended Straight Draw", "Gutshot Straight Draw"). Gebruikt de evaluator in core/.

const Card = preload("res://core/card.gd")
const HandNames = preload("res://core/hand_names.gd")
const Evaluator = preload("res://core/hand_evaluator.gd")

## [hand, draw]; draw is leeg als er geen is. Zonder eigen kaarten: ["", ""].
static func describe(hole: Array, board: Array) -> Array:
	if hole.size() < 2 or hole[0] < 0 or hole[1] < 0:
		return ["", ""]
	if board.size() < 3:
		return [_preflop(hole), ""]
	var all := hole + board
	var cat := Evaluator.category(Evaluator.evaluate(all))
	var made := HandNames.describe(all)
	var draw := ""
	if board.size() < 5:
		if cat < Evaluator.Category.FLUSH and _flush_draw(hole, board):
			draw = TranslationServer.translate("Flush Draw")
		if cat < Evaluator.Category.STRAIGHT:
			var outs := _straight_outs(hole, board)
			if outs >= 2:
				draw = TranslationServer.translate("Open-Ended Straight Draw") if draw == "" else TranslationServer.translate("Flush and Straight Draw")
			elif outs == 1 and draw == "":
				draw = TranslationServer.translate("Gutshot Straight Draw")
	return [made, draw]

static func _preflop(hole: Array) -> String:
	var r0 := Card.rank(hole[0])
	var r1 := Card.rank(hole[1])
	if r0 == r1:
		return TranslationServer.translate("Pocket %s") % HandNames.rank_many(r0)
	var hi := maxi(r0, r1)
	var lo := mini(r0, r1)
	if Card.suit(hole[0]) == Card.suit(hole[1]):
		return TranslationServer.translate("%s-%s suited") % [HandNames.rank_one(hi), HandNames.rank_one(lo)]
	return TranslationServer.translate("%s-%s offsuit") % [HandNames.rank_one(hi), HandNames.rank_one(lo)]

## Vier van één kleur, waarvan minstens één eigen kaart.
static func _flush_draw(hole: Array, board: Array) -> bool:
	for s in 4:
		var n := 0
		var mine := false
		for c in hole + board:
			if Card.suit(c) == s:
				n += 1
				mine = mine or hole.has(c)
		if n == 4 and mine:
			return true
	return false

## Aantal verschillende rangen die een straat afmaken waar een eigen kaart in zit (2 = open-ended of dubbele gutshot).
static func _straight_outs(hole: Array, board: Array) -> int:
	var have := {}
	for c in hole + board:
		have[Card.rank(c)] = true
	if have.has(14):
		have[1] = true
	var mine := {}
	for c in hole:
		mine[Card.rank(c)] = true
		if Card.rank(c) == 14:
			mine[1] = true
	var outs := {}
	for low in range(1, 11):
		var missing: Array = []
		var uses_mine := false
		for r in range(low, low + 5):
			if have.has(r):
				uses_mine = uses_mine or mine.has(r)
			else:
				missing.append(r)
		if missing.size() == 1 and uses_mine:
			outs[14 if missing[0] == 1 else missing[0]] = true
	return outs.size()
