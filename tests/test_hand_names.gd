extends "case_base.gd"

const Card = preload("res://core/card.gd")
const E = preload("res://core/hand_evaluator.gd")
const HN = preload("res://core/hand_names.gd")

func _d(text: String) -> String:
	return HN.describe(Card.parse(text))

func test_namen_per_categorie() -> void:
	assert_eq(_d("As Kd 9c 7h 4s"), "Hoge kaart, aas")
	assert_eq(_d("Qs Qd 9c 7h 4s"), "Paar vrouwen")
	assert_eq(_d("As Ad 8c 8h 4s"), "Twee paar, azen en achten")
	assert_eq(_d("7s 7d 7c 9h 4s"), "Drie zevens")
	assert_eq(_d("9s Td Jc Qh Ks"), "Straat tot de heer")
	assert_eq(_d("As 2d 3c 4h 5s"), "Straat tot de vijf")
	assert_eq(_d("Ah Th 8h 5h 2h"), "Flush in harten, aas hoog")
	assert_eq(_d("Ks Kd Kc Qh Qs"), "Full house, heren vol vrouwen")
	assert_eq(_d("2s 2d 2c 2h 9s"), "Vier tweeën")
	assert_eq(_d("5c 6c 7c 8c 9c"), "Straight flush tot de negen")
	assert_eq(_d("Td Jd Qd Kd Ad"), "Royal flush")

func test_beste_vijf_uit_zeven() -> void:
	var cards := Card.parse("Ks Kd 2c Kc Qh Qs 3d")
	var five := HN.best_five(cards)
	assert_eq(five.size(), 5)
	assert_eq(E.evaluate(five), E.evaluate(cards), "beste vijf hebben dezelfde score als de zeven")
	assert_true(not five.has(Card.from_str("2c")) and not five.has(Card.from_str("3d")), "lage kaarten vallen af")
	assert_eq(Card.rank(five[0]), 13, "drie heren eerst")
	assert_eq(_d("Ks Kd 2c Kc Qh Qs 3d"), "Full house, heren vol vrouwen")

func test_wiel_en_flush_kleur_uit_zeven() -> void:
	var five := HN.best_five(Card.parse("As 2d 3c 4h 5s Kd Qd"))
	assert_eq(Card.rank(five[0]), 5, "bij het wiel staat de vijf vooraan")
	assert_eq(Card.rank(five[4]), 14, "de aas telt laag")
	assert_eq(_d("2s 7s 9s Js Ks Ah Ad"), "Flush in schoppen, heer hoog")

func test_te_weinig_kaarten() -> void:
	assert_eq(HN.best_five(Card.parse("As Kd")).size(), 0)
	assert_eq(_d("As Kd"), "")
