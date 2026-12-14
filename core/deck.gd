extends RefCounted
## Kaartspel van 52 kaarten. De RNG is injecteerbaar (iets met randi_range(from, to)):
## RandomNumberGenerator (seedbaar voor tests) of CryptoRng (echte spellen).

var cards: Array = []
var rng

func _init(p_rng) -> void:
	rng = p_rng
	reset()

func reset() -> void:
	cards.clear()
	for i in 52:
		cards.append(i)

## Fisher-Yates.
func shuffle() -> void:
	for i in range(cards.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t = cards[i]
		cards[i] = cards[j]
		cards[j] = t

func draw() -> int:
	return cards.pop_back()

func remove_card(c: int) -> bool:
	var i := cards.find(c)
	if i < 0:
		return false
	cards.remove_at(i)
	return true

func size() -> int:
	return cards.size()
