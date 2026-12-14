extends "case_base.gd"

const Card = preload("res://core/card.gd")
const Deck = preload("res://core/deck.gd")
const CryptoRng = preload("res://core/crypto_rng.gd")

func test_card_string_roundtrip() -> void:
	for c in 52:
		assert_eq(Card.from_str(Card.to_str(c)), c)
	assert_eq(Card.to_str(Card.from_str("As")), "As")
	assert_eq(Card.rank(Card.from_str("Ah")), 14)
	assert_eq(Card.rank(Card.from_str("2c")), 2)
	assert_eq(Card.from_str("Xx"), -1)
	assert_eq(Card.parse("As Kd 2c").size(), 3)

func test_deck_has_52_unique_cards() -> void:
	var d := Deck.new(RandomNumberGenerator.new())
	d.shuffle()
	var seen := {}
	for i in 52:
		seen[d.draw()] = true
	assert_eq(seen.size(), 52)
	assert_eq(d.size(), 0)

func test_seeded_shuffle_is_deterministic() -> void:
	var r1 := RandomNumberGenerator.new()
	r1.seed = 42
	var r2 := RandomNumberGenerator.new()
	r2.seed = 42
	var r3 := RandomNumberGenerator.new()
	r3.seed = 43
	var d1 := Deck.new(r1)
	var d2 := Deck.new(r2)
	var d3 := Deck.new(r3)
	d1.shuffle()
	d2.shuffle()
	d3.shuffle()
	assert_eq(d1.cards, d2.cards)
	assert_true(d1.cards != d3.cards)
	assert_true(d1.cards != range(52))

func test_shuffle_is_roughly_uniform() -> void:
	# kaart 0 mag niet altijd bovenaan eindigen
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var counts := [0, 0, 0, 0]
	for n in 2000:
		var d := Deck.new(r)
		d.shuffle()
		counts[d.cards.find(0) / 13] += 1
	for c in counts:
		assert_true(c > 400 and c < 600, "ongelijke verdeling %s" % str(counts))

func test_crypto_rng_range_and_shuffle() -> void:
	var rng := CryptoRng.new()
	for i in 500:
		var v := rng.randi_range(3, 9)
		assert_true(v >= 3 and v <= 9)
	var d := Deck.new(rng)
	d.shuffle()
	var s := {}
	for c in d.cards:
		s[c] = true
	assert_eq(s.size(), 52)
