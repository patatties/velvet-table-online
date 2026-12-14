extends RefCounted
## Handwaardering voor 5-7 kaarten. Geeft een int: hoger = betere hand, gelijk = gelijkspel.
## score = categorie << 20 | vijf nibbles met de beslissende rangen (hoog naar laag).

enum Category { HIGH_CARD, PAIR, TWO_PAIR, TRIPS, STRAIGHT, FLUSH, FULL_HOUSE, QUADS, STRAIGHT_FLUSH }

const NAMES := ["High Card", "Pair", "Two Pair", "Three of a Kind", "Straight", "Flush", "Full House", "Four of a Kind", "Straight Flush"]

static func category(score: int) -> int:
	return score >> 20

static func category_name(score: int) -> String:
	return NAMES[score >> 20]

static func _pack(cat: int, vals: Array) -> int:
	var s := cat << 20
	for i in vals.size():
		s |= int(vals[i]) << (16 - 4 * i)
	return s

## Hoogste kaart van een straat in de aanwezigheidslijst (index 2..14), 0 als er geen is. Wheel = 5.
static func _straight_high(has: PackedByteArray) -> int:
	for high in range(14, 4, -1):
		var ok := true
		for i in 5:
			var r := high - i
			if r == 1:
				r = 14
			if has[r] == 0:
				ok = false
				break
		if ok:
			return high
	return 0

static func _top_excluding(has: PackedInt32Array, excl: Array, n: int) -> Array:
	var out: Array = []
	for r in range(14, 1, -1):
		if has[r] > 0 and not excl.has(r):
			out.append(r)
			if out.size() == n:
				break
	return out

static func evaluate(cards: Array) -> int:
	var rc := PackedInt32Array()
	rc.resize(15)
	var by_suit: Array = [[], [], [], []]
	for c in cards:
		var r: int = c % 13 + 2
		rc[r] += 1
		by_suit[c / 13].append(r)
	# flush / straight flush
	var flush_ranks: Array = []
	for s in 4:
		if by_suit[s].size() >= 5:
			flush_ranks = by_suit[s]
	if not flush_ranks.is_empty():
		var fh := PackedByteArray()
		fh.resize(15)
		for r in flush_ranks:
			fh[r] = 1
		var sf := _straight_high(fh)
		if sf > 0:
			return _pack(Category.STRAIGHT_FLUSH, [sf])
	var quads := 0
	var trips: Array = []
	var pairs: Array = []
	for r in range(14, 1, -1):
		match rc[r]:
			4: quads = r
			3: trips.append(r)
			2: pairs.append(r)
	if quads > 0:
		return _pack(Category.QUADS, [quads] + _top_excluding(rc, [quads], 1))
	if trips.size() >= 1 and (trips.size() >= 2 or pairs.size() >= 1):
		var p: int = pairs[0] if pairs.size() > 0 else 0
		if trips.size() >= 2:
			p = maxi(p, trips[1])
		return _pack(Category.FULL_HOUSE, [trips[0], p])
	if not flush_ranks.is_empty():
		flush_ranks.sort()
		flush_ranks.reverse()
		return _pack(Category.FLUSH, flush_ranks.slice(0, 5))
	var has := PackedByteArray()
	has.resize(15)
	for r in range(2, 15):
		has[r] = 1 if rc[r] > 0 else 0
	var st := _straight_high(has)
	if st > 0:
		return _pack(Category.STRAIGHT, [st])
	if trips.size() >= 1:
		return _pack(Category.TRIPS, [trips[0]] + _top_excluding(rc, [trips[0]], 2))
	if pairs.size() >= 2:
		return _pack(Category.TWO_PAIR, [pairs[0], pairs[1]] + _top_excluding(rc, [pairs[0], pairs[1]], 1))
	if pairs.size() == 1:
		return _pack(Category.PAIR, [pairs[0]] + _top_excluding(rc, [pairs[0]], 3))
	return _pack(Category.HIGH_CARD, _top_excluding(rc, [], 5))
