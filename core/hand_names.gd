extends RefCounted
## Nederlandse handnamen ("Full house, heren vol vrouwen") en de beste vijf kaarten uit 5-7 kaarten.
## Werkt los van de tafel: ook een LAN-client kan het bij de showdown zelf uitrekenen.

const Evaluator = preload("hand_evaluator.gd")

const RANK_ONE := {2: "twee", 3: "drie", 4: "vier", 5: "vijf", 6: "zes", 7: "zeven", 8: "acht", 9: "negen", 10: "tien",
	11: "boer", 12: "vrouw", 13: "heer", 14: "aas"}
const RANK_MANY := {2: "tweeën", 3: "drieën", 4: "vieren", 5: "vijven", 6: "zessen", 7: "zevens", 8: "achten", 9: "negens", 10: "tienen",
	11: "boeren", 12: "vrouwen", 13: "heren", 14: "azen"}
const SUIT_NAMES := ["klaveren", "ruiten", "harten", "schoppen"]   # c d h s (zie core/card.gd)

## Beste vijf kaarten (volgorde: de beslissende kaarten eerst). Leeg bij minder dan 5 kaarten.
static func best_five(cards: Array) -> Array:
	var n := cards.size()
	if n < 5:
		return []
	var best := -1
	var best_set: Array = []
	for a in n:
		for b in range(a + 1, n):
			for c in range(b + 1, n):
				for d in range(c + 1, n):
					for e in range(d + 1, n):
						var five := [cards[a], cards[b], cards[c], cards[d], cards[e]]
						var s := Evaluator.evaluate(five)
						if s > best:
							best = s
							best_set = five
	return _order(best_set, best)

## Sorteert de vijf kaarten zoals je ze zou neerleggen: groepen (vier/drie/paar) eerst, dan hoog naar laag.
static func _order(five: Array, score: int) -> Array:
	var cnt := {}
	for c in five:
		var r: int = c % 13 + 2
		cnt[r] = cnt.get(r, 0) + 1
	var out := five.duplicate()
	var cat := Evaluator.category(score)
	var wheel := (cat == Evaluator.Category.STRAIGHT or cat == Evaluator.Category.STRAIGHT_FLUSH) and _ranks_value(score, 0) == 5
	out.sort_custom(func(x, y):
		var rx: int = x % 13 + 2
		var ry: int = y % 13 + 2
		if wheel:
			rx = 1 if rx == 14 else rx
			ry = 1 if ry == 14 else ry
		if cnt[x % 13 + 2] != cnt[y % 13 + 2]:
			return cnt[x % 13 + 2] > cnt[y % 13 + 2]
		return rx > ry)
	return out

static func _ranks_value(score: int, i: int) -> int:
	return (score >> (16 - 4 * i)) & 0xF

## Handnaam voor 5-7 kaarten.
static func describe(cards: Array) -> String:
	if cards.size() < 5:
		return ""
	return describe_score(Evaluator.evaluate(cards), best_five(cards))

## Handnaam uit de score (met de vijf kaarten voor de kleur van een flush; mag leeg zijn).
static func describe_score(score: int, five: Array = []) -> String:
	var r0 := _ranks_value(score, 0)
	var r1 := _ranks_value(score, 1)
	match Evaluator.category(score):
		Evaluator.Category.HIGH_CARD:
			return "Hoge kaart, %s" % RANK_ONE.get(r0, "?")
		Evaluator.Category.PAIR:
			return "Paar %s" % RANK_MANY.get(r0, "?")
		Evaluator.Category.TWO_PAIR:
			return "Twee paar, %s en %s" % [RANK_MANY.get(r0, "?"), RANK_MANY.get(r1, "?")]
		Evaluator.Category.TRIPS:
			return "Drie %s" % RANK_MANY.get(r0, "?")
		Evaluator.Category.STRAIGHT:
			return "Straat tot de %s" % RANK_ONE.get(r0, "?")
		Evaluator.Category.FLUSH:
			var suit := _suit_word(five)
			return ("Flush in %s, %s hoog" % [suit, RANK_ONE.get(r0, "?")]) if suit != "" else ("Flush, %s hoog" % RANK_ONE.get(r0, "?"))
		Evaluator.Category.FULL_HOUSE:
			return "Full house, %s vol %s" % [RANK_MANY.get(r0, "?"), RANK_MANY.get(r1, "?")]
		Evaluator.Category.QUADS:
			return "Vier %s" % RANK_MANY.get(r0, "?")
		Evaluator.Category.STRAIGHT_FLUSH:
			if r0 == 14:
				return "Royal flush"
			return "Straight flush tot de %s" % RANK_ONE.get(r0, "?")
	return Evaluator.category_name(score)

static func _suit_word(five: Array) -> String:
	if five.is_empty():
		return ""
	var s: int = five[0] / 13
	for c in five:
		if c / 13 != s:
			return ""
	return SUIT_NAMES[s]
