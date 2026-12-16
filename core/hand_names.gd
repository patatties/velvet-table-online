extends RefCounted
## Handnamen ("Full House, Kings full of Queens") en de beste vijf kaarten uit 5-7 kaarten. Teksten via tr() (Engels is de brontaal).
## Werkt los van de tafel: ook een LAN-client kan het bij de showdown zelf uitrekenen.

const Evaluator = preload("hand_evaluator.gd")

static func rank_one(r: int) -> String:
	match r:
		2: return TranslationServer.translate("Two")
		3: return TranslationServer.translate("Three")
		4: return TranslationServer.translate("Four")
		5: return TranslationServer.translate("Five")
		6: return TranslationServer.translate("Six")
		7: return TranslationServer.translate("Seven")
		8: return TranslationServer.translate("Eight")
		9: return TranslationServer.translate("Nine")
		10: return TranslationServer.translate("Ten")
		11: return TranslationServer.translate("Jack")
		12: return TranslationServer.translate("Queen")
		13: return TranslationServer.translate("King")
		14: return TranslationServer.translate("Ace")
	return "?"

static func rank_many(r: int) -> String:
	match r:
		2: return TranslationServer.translate("Twos")
		3: return TranslationServer.translate("Threes")
		4: return TranslationServer.translate("Fours")
		5: return TranslationServer.translate("Fives")
		6: return TranslationServer.translate("Sixes")
		7: return TranslationServer.translate("Sevens")
		8: return TranslationServer.translate("Eights")
		9: return TranslationServer.translate("Nines")
		10: return TranslationServer.translate("Tens")
		11: return TranslationServer.translate("Jacks")
		12: return TranslationServer.translate("Queens")
		13: return TranslationServer.translate("Kings")
		14: return TranslationServer.translate("Aces")
	return "?"

static func suit_name(s: int) -> String:
	match s:
		0: return TranslationServer.translate("Clubs")
		1: return TranslationServer.translate("Diamonds")
		2: return TranslationServer.translate("Hearts")
		3: return TranslationServer.translate("Spades")
	return "?"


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
			return TranslationServer.translate("High Card, %s") % rank_one(r0)
		Evaluator.Category.PAIR:
			return TranslationServer.translate("Pair of %s") % rank_many(r0)
		Evaluator.Category.TWO_PAIR:
			return TranslationServer.translate("Two Pair, %s and %s") % [rank_many(r0), rank_many(r1)]
		Evaluator.Category.TRIPS:
			return TranslationServer.translate("Three of a Kind, %s") % rank_many(r0)
		Evaluator.Category.STRAIGHT:
			return TranslationServer.translate("Straight, %s high") % rank_one(r0)
		Evaluator.Category.FLUSH:
			var suit := _suit_word(five)
			if suit != "":
				return TranslationServer.translate("Flush in %s, %s high") % [suit, rank_one(r0)]
			return TranslationServer.translate("Flush, %s high") % rank_one(r0)
		Evaluator.Category.FULL_HOUSE:
			return TranslationServer.translate("Full House, %s full of %s") % [rank_many(r0), rank_many(r1)]
		Evaluator.Category.QUADS:
			return TranslationServer.translate("Four of a Kind, %s") % rank_many(r0)
		Evaluator.Category.STRAIGHT_FLUSH:
			if r0 == 14:
				return TranslationServer.translate("Royal Flush")
			return TranslationServer.translate("Straight Flush, %s high") % rank_one(r0)
	return Evaluator.category_name(score)

## Handnamen voor alle handen die samen de showdown halen ({stoel: holekaarten}, plus het bord). Hebben twee handen
## dezelfde naam maar wint de ene op een kicker ("Pair of Threes" tegen "Pair of Threes"), dan krijgen die handen er de
## beslissende kicker(s) bij: "Pair of Threes, Ace kicker". Bij een echte gelijke stand (split) blijft de naam gewoon, en
## ook als een derde hand toch al beter is. `sides`: er is een zijpot, dan kan de kicker ook tussen lagere handen beslissen.
static func describe_group(holes: Dictionary, board: Array, sides := false) -> Dictionary:
	var names := {}
	var scores := {}
	for i in holes:
		var cards: Array = holes[i] + board
		names[i] = describe(cards)
		scores[i] = Evaluator.evaluate(cards)
	var by_name := {}
	for i in holes:
		if not by_name.has(names[i]):
			by_name[names[i]] = []
		by_name[names[i]].append(i)
	for nm in by_name:
		var group: Array = by_name[nm]
		if group.size() < 2 or not (sides or group.any(func(i): return scores[i] == scores.values().max())):
			continue
		var cat := Evaluator.category(scores[group[0]])
		var from := _named_ranks(cat)
		var decide := -1
		for k in range(from, _packed_ranks(cat)):
			var v0 := _ranks_value(scores[group[0]], k)
			for i in group:
				if _ranks_value(scores[i], k) != v0:
					decide = k
			if decide >= 0:
				break
		if decide < 0:
			continue
		for i in group:
			names[i] = "%s, %s" % [names[i], _kicker_text(scores[i], from, decide)]
	return names

## Hoeveel rangen van de score staan al in de handnaam zelf (de rest zijn kickers).
static func _named_ranks(cat: int) -> int:
	return 2 if (cat == Evaluator.Category.TWO_PAIR or cat == Evaluator.Category.FULL_HOUSE) else 1

## Hoeveel rangen de score bevat (zie HandEvaluator._pack).
static func _packed_ranks(cat: int) -> int:
	match cat:
		Evaluator.Category.HIGH_CARD, Evaluator.Category.FLUSH: return 5
		Evaluator.Category.PAIR: return 4
		Evaluator.Category.TWO_PAIR, Evaluator.Category.TRIPS: return 3
		Evaluator.Category.FULL_HOUSE, Evaluator.Category.QUADS: return 2
	return 1

## "Ace kicker" / "Ace and Nine kickers" / "King, Ten and Nine kickers": de kickers van from tot en met decide.
static func _kicker_text(score: int, from: int, decide: int) -> String:
	var parts: Array = []
	for k in range(from, decide + 1):
		parts.append(rank_one(_ranks_value(score, k)))
	if parts.size() == 1:
		return TranslationServer.translate("%s kicker") % parts[0]
	var last: String = parts.pop_back()
	return TranslationServer.translate("%s and %s kickers") % [", ".join(parts), last]

static func _suit_word(five: Array) -> String:
	if five.is_empty():
		return ""
	var s: int = five[0] / 13
	for c in five:
		if c / 13 != s:
			return ""
	return suit_name(s)
