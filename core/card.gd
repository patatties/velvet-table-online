extends RefCounted
## Kaartcodering: een kaart is een int 0..51. rank = 2..14 (14 = aas), suit = 0..3 (c,d,h,s).

const RANK_CHARS := "23456789TJQKA"
const SUIT_CHARS := "cdhs"

static func rank(c: int) -> int:
	return c % 13 + 2

static func suit(c: int) -> int:
	return c / 13

static func make(p_rank: int, p_suit: int) -> int:
	return p_suit * 13 + (p_rank - 2)

static func to_str(c: int) -> String:
	return RANK_CHARS[rank(c) - 2] + SUIT_CHARS[suit(c)]

## "As" -> kaart. Geeft -1 bij ongeldige invoer.
static func from_str(s: String) -> int:
	if s.length() != 2:
		return -1
	var r := RANK_CHARS.find(s[0].to_upper())
	var su := SUIT_CHARS.find(s[1].to_lower())
	if r < 0 or su < 0:
		return -1
	return make(r + 2, su)

## "As Kd 2c" -> [kaarten]
static func parse(text: String) -> Array:
	var out: Array = []
	for part in text.split(" ", false):
		out.append(from_str(part))
	return out

static func list_to_str(cards: Array) -> String:
	var parts: PackedStringArray = []
	for c in cards:
		parts.append(to_str(c))
	return " ".join(parts)
