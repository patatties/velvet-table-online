extends RefCounted
## Eenvoudige pokerbot op basis van handsterkte en pot odds, met 3 stijlen.

const Card = preload("card.gd")
const Evaluator = preload("hand_evaluator.gd")

enum Style { CAUTIOUS, AGGRESSIVE, UNPREDICTABLE }

# raise_thr: sterkte waarboven we waardeslaan; bluff: kans op een bluff; margin: extra marge op pot odds;
# noise: willekeurige ruis op de sterkte; raise_prob: kans dat we bij sterkte ook echt opzetten.
const PARAMS := {
	Style.CAUTIOUS: {"raise_thr": 0.72, "bluff": 0.02, "margin": 0.08, "noise": 0.03, "raise_prob": 0.7},
	Style.AGGRESSIVE: {"raise_thr": 0.5, "bluff": 0.18, "margin": -0.05, "noise": 0.05, "raise_prob": 0.9},
	Style.UNPREDICTABLE: {"raise_thr": 0.6, "bluff": 0.12, "margin": 0.0, "noise": 0.3, "raise_prob": 0.6},
}

var style: int
var rng

func _init(p_style: int, p_rng) -> void:
	style = p_style
	rng = p_rng

## Geeft {"action": ..., "amount": ...}.
func decide(hand, i: int) -> Dictionary:
	var p: Dictionary = PARAMS[style]
	var s = hand.seats[i]
	var lg: Dictionary = hand.legal_actions(i)
	var strength := hand_strength(s.hole, hand.board)
	strength = clampf(strength + (_rf() - 0.5) * 2.0 * p["noise"], 0.0, 1.0)
	var to_call: int = lg["to_call"]
	var pot: int = hand.pot_total()
	var bluff: bool = _rf() < p["bluff"]
	if to_call == 0:
		if lg["can_raise"] and ((strength > p["raise_thr"] and _rf() < p["raise_prob"]) or bluff):
			return _raise(hand, lg, strength)
		return {"action": "check"}
	var odds := float(lg["call_amount"]) / float(pot + lg["call_amount"])
	if lg["can_raise"] and strength > p["raise_thr"] and _rf() < p["raise_prob"]:
		return _raise(hand, lg, strength)
	if strength >= odds + p["margin"]:
		return {"action": "call"}
	if lg["can_raise"] and bluff and to_call <= pot:
		return _raise(hand, lg, strength)
	return {"action": "fold"}

func _rf() -> float:
	return rng.randf()

func _raise(hand, lg: Dictionary, strength: float) -> Dictionary:
	var pot: int = hand.pot_total()
	var frac: float = [0.5, 0.75, 1.0][rng.randi_range(0, 2)]
	var target: int = hand.current_bet + maxi(hand.last_raise, int(pot * frac))
	target = clampi(target, lg["min_raise_to"], lg["max_raise_to"])
	if strength > 0.92 and _rf() < 0.3:
		return {"action": "allin"}
	return {"action": lg["kind"], "amount": target}

## Sterkte 0..1 (grove schatting).
static func hand_strength(hole: Array, board: Array) -> float:
	if board.is_empty():
		return _preflop(hole)
	var all := hole + board
	var score := Evaluator.evaluate(all)
	var cat := Evaluator.category(score)
	var top_rank := (score >> 16) & 15
	var base := 0.0
	match cat:
		Evaluator.Category.HIGH_CARD: base = 0.08 + top_rank / 14.0 * 0.12
		Evaluator.Category.PAIR: base = 0.32 + top_rank / 14.0 * 0.22
		Evaluator.Category.TWO_PAIR: base = 0.72
		Evaluator.Category.TRIPS: base = 0.8
		Evaluator.Category.STRAIGHT: base = 0.86
		Evaluator.Category.FLUSH: base = 0.9
		Evaluator.Category.FULL_HOUSE: base = 0.96
		_: base = 1.0
	# speelt het bord de hand zelf (zonder onze kaarten)? dan is het weinig waard
	if Evaluator.category(Evaluator.evaluate(board)) >= cat and cat <= Evaluator.Category.TWO_PAIR:
		base -= 0.15
	if board.size() < 5:
		base += _draw_bonus(all)
	return clampf(base, 0.0, 1.0)

static func _preflop(hole: Array) -> float:
	var r1 := Card.rank(hole[0])
	var r2 := Card.rank(hole[1])
	var hi := maxi(r1, r2)
	var lo := mini(r1, r2)
	if hi == lo:
		return 0.5 + (hi - 2) / 12.0 * 0.5
	var v := ((hi - 2) + (lo - 2) * 0.5) / 18.0 * 0.6
	if Card.suit(hole[0]) == Card.suit(hole[1]):
		v += 0.05
	if hi - lo <= 2:
		v += 0.04
	return clampf(v, 0.0, 0.95)

static func _draw_bonus(cards: Array) -> float:
	var suits := [0, 0, 0, 0]
	var has := PackedByteArray()
	has.resize(15)
	for c in cards:
		suits[Card.suit(c)] += 1
		has[Card.rank(c)] = 1
	var bonus := 0.0
	if suits.max() == 4:
		bonus += 0.12
	has[1] = has[14]
	for lo in range(1, 11):
		if has[lo] + has[lo + 1] + has[lo + 2] + has[lo + 3] + has[lo + 4] == 4:
			bonus += 0.08
			break
	return bonus
