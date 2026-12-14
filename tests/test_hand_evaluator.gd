extends "case_base.gd"

const Card = preload("res://core/card.gd")
const E = preload("res://core/hand_evaluator.gd")

func _s(text: String) -> int:
	return E.evaluate(Card.parse(text))

func _cat(text: String) -> int:
	return E.category(_s(text))

func test_all_categories() -> void:
	assert_eq(_cat("As Kd 9c 7h 4s"), E.Category.HIGH_CARD)
	assert_eq(_cat("As Ad 9c 7h 4s"), E.Category.PAIR)
	assert_eq(_cat("As Ad 9c 9h 4s"), E.Category.TWO_PAIR)
	assert_eq(_cat("As Ad Ac 9h 4s"), E.Category.TRIPS)
	assert_eq(_cat("5s 6d 7c 8h 9s"), E.Category.STRAIGHT)
	assert_eq(_cat("As Ks 9s 7s 4s"), E.Category.FLUSH)
	assert_eq(_cat("As Ad Ac 9h 9s"), E.Category.FULL_HOUSE)
	assert_eq(_cat("As Ad Ac Ah 9s"), E.Category.QUADS)
	assert_eq(_cat("5s 6s 7s 8s 9s"), E.Category.STRAIGHT_FLUSH)

func test_category_ordering() -> void:
	var hands := ["As Kd 9c 7h 4s", "As Ad 9c 7h 4s", "As Ad 9c 9h 4s", "As Ad Ac 9h 4s", "5s 6d 7c 8h 9s",
		"As Ks 9s 7s 4s", "As Ad Ac 9h 9s", "As Ad Ac Ah 9s", "5s 6s 7s 8s 9s"]
	for i in range(hands.size() - 1):
		assert_gt(_s(hands[i + 1]), _s(hands[i]), hands[i + 1])

func test_wheel_is_lowest_straight() -> void:
	var wheel := _s("As 2d 3c 4h 5s")
	assert_eq(E.category(wheel), E.Category.STRAIGHT)
	assert_gt(_s("2s 3d 4c 5h 6s"), wheel)
	assert_gt(wheel, _s("As Ad Ac 9h 4s"), "wheel verslaat drie gelijke")
	assert_gt(wheel, _s("As Ad Kc Kh 4s"), "wheel verslaat twee paar")

func test_wheel_ties_with_wheel_and_ignores_extra_cards() -> void:
	assert_eq(_s("As 2d 3c 4h 5s"), _s("Ad 2c 3h 4s 5d"))
	# 7 kaarten: wheel + paar, straat blijft wheel
	assert_eq(_s("As 2d 3c 4h 5s Kd Kc"), _s("As 2d 3c 4h 5s"))

func test_no_wraparound_straight() -> void:
	assert_eq(_cat("Qs Kd Ac 2h 3s"), E.Category.HIGH_CARD)
	assert_eq(_cat("Ks Ad 2c 3h 4s"), E.Category.HIGH_CARD)

func test_broadway_and_royal() -> void:
	assert_eq(_cat("Ts Jd Qc Kh As"), E.Category.STRAIGHT)
	assert_gt(_s("Ts Jd Qc Kh As"), _s("9s Td Jc Qh Ks"))
	var royal := _s("Ts Js Qs Ks As")
	assert_eq(E.category(royal), E.Category.STRAIGHT_FLUSH)
	assert_gt(royal, _s("9s Ts Js Qs Ks"))

func test_steel_wheel() -> void:
	var sw := _s("As 2s 3s 4s 5s")
	assert_eq(E.category(sw), E.Category.STRAIGHT_FLUSH)
	assert_gt(_s("2s 3s 4s 5s 6s"), sw)
	assert_gt(sw, _s("As Ad Ac Ah Ks"))

func test_flush_beats_straight_in_seven_cards() -> void:
	# straat 5-9 gemengd, maar vier schoppen + extra schoppen => flush wint
	var seven := _s("5s 6s 7d 8s 9c Ks 2s")
	assert_eq(E.category(seven), E.Category.FLUSH)
	assert_gt(seven, _s("5s 6d 7c 8h 9s"))

func test_straight_flush_not_confused_with_flush_plus_straight() -> void:
	# straat bestaat, flush bestaat, maar de straat zit niet in de flushkleur
	var h := _s("5s 6s 7s 8s 9d 2s Kc")
	assert_eq(E.category(h), E.Category.FLUSH)
	var sf := _s("5s 6s 7s 8s 9s 2s Kc")
	assert_eq(E.category(sf), E.Category.STRAIGHT_FLUSH)

func test_seven_cards_best_straight_flush_over_quads() -> void:
	var sf := _s("5h 6h 7h 8h 9h 9s 9d")
	assert_eq(E.category(sf), E.Category.STRAIGHT_FLUSH)

func test_flush_kickers() -> void:
	assert_gt(_s("As Ks 9s 7s 4s"), _s("As Ks 9s 7s 3s"))
	assert_gt(_s("As Ks 9s 7s 4s"), _s("Qs Js Ts 8s 6s"))
	# 6 schoppen: beste 5 tellen
	assert_eq(_s("As Ks 9s 7s 4s 2s 3d"), _s("As Ks 9s 7s 4s"))
	assert_eq(_s("As Ks 9s 7s 4s 3s 2s"), _s("As Ks 9s 7s 4s"))

func test_pair_kickers() -> void:
	assert_gt(_s("As Ad Kc 7h 4s"), _s("Ac Ah Qc 7d 4h"))
	assert_gt(_s("As Ad Kc 7h 4s"), _s("Ac Ah Kd 6d 4h"))
	assert_gt(_s("As Ad Kc 7h 4s"), _s("Ac Ah Kd 7d 3h"))
	assert_eq(_s("As Ad Kc 7h 4s"), _s("Ac Ah Kd 7c 4h"))
	# vierde kaart telt niet mee: 4 kickers is te veel (alleen 3)
	assert_eq(_s("As Ad Kc 7h 4s 3c 2d"), _s("As Ad Kc 7h 4s"))

func test_two_pair_kicker_and_three_pairs() -> void:
	assert_gt(_s("As Ad Kc Kh 4s"), _s("As Ad Qc Qh Js"))
	assert_gt(_s("As Ad Kc Kh 5s"), _s("As Ad Kc Kh 4s"))
	# drie paar in 7 kaarten: derde paar kan kicker zijn
	assert_eq(_s("As Ad Kc Kh Qs Qd 2c"), _s("As Ad Kc Kh Qc"))
	assert_eq(_s("As Ad Kc Kh 5s 5d 4c"), _s("As Ad Kc Kh 5c"))
	assert_gt(_s("As Ad Kc Kh Qs Qd 2c"), _s("As Ad Kc Kh Js Jd Tc"))

func test_trips_kickers() -> void:
	assert_gt(_s("7s 7d 7c As Kh"), _s("7h 7s 7d As Qh"))
	assert_eq(_s("7s 7d 7c As Kh 3c 2d"), _s("7s 7d 7c As Kh"))

func test_full_house_ordering() -> void:
	assert_gt(_s("3s 3d 3c 2h 2s"), _s("2s 2d 2c Ah As"))
	assert_gt(_s("3s 3d 3c Ah As"), _s("3h 3d 3c Kh Ks"))
	# twee trips: de lagere levert het paar
	var two_trips := _s("Ks Kd Kc 5h 5s 5d 2c")
	assert_eq(two_trips, _s("Ks Kd Kc 5h 5s"))
	# trips + twee paar: hoogste paar
	assert_eq(_s("Ks Kd Kc 5h 5s 9d 9c"), _s("Ks Kd Kc 9h 9s"))

func test_quads_kickers() -> void:
	assert_gt(_s("9s 9d 9c 9h As"), _s("9s 9d 9c 9h Ks"))
	assert_gt(_s("Ts Td Tc Th 2s"), _s("9s 9d 9c 9h As"))
	# kicker uit 7 kaarten: hoogste restkaart, ook als dat uit trips/paar komt
	assert_eq(_s("9s 9d 9c 9h Ks Kd Kc"), _s("9s 9d 9c 9h Ks"))

func test_high_card_kickers() -> void:
	assert_gt(_s("As Kd 9c 7h 5s"), _s("As Kd 9c 7h 4s"))
	assert_eq(_s("As Kd 9c 7h 5s 3d 2c"), _s("As Kd 9c 7h 5s"))

func test_split_board_plays() -> void:
	var board := "Ts Jd Qc Kh As"
	var a := E.evaluate(Card.parse("2c 3d " + board))
	var b := E.evaluate(Card.parse("4c 5d " + board))
	assert_eq(a, b)

func test_suits_do_not_matter_for_ranking() -> void:
	assert_eq(_s("As Kd 9c 7h 4s"), _s("Ah Kc 9d 7s 4h"))

func test_category_name() -> void:
	assert_eq(E.category_name(_s("As Ad Ac 9h 9s")), "Full house")
