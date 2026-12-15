extends "case_base.gd"
## Showdown-regie: volgorde van omdraaien (laatste agressor, dan met de klok mee) en de winnende vijf kaarten.

const Card = preload("res://core/card.gd")
const Hand = preload("res://core/poker_hand.gd")
const Seat = preload("res://core/seat.gd")
const Showdown = preload("res://core/showdown.gd")

func _hand(stacks: Array, button: int, rig := {}):
	var seats: Array = []
	for i in stacks.size():
		seats.append(Seat.new(i, "S%d" % i, stacks[i]))
	var r := RandomNumberGenerator.new()
	r.seed = 3
	var h := Hand.new(seats, button, 5, 10, r)
	assert_true(h.start(rig), "start")
	return h

func _holes(texts: Array) -> Dictionary:
	var d := {}
	for i in texts.size():
		d[i] = Card.parse(texts[i])
	return d

## Speel tot de hand klaar is: wie aan de beurt is callt/checkt, behalve `bettor` die op `street` een bet doet.
func _play(h, bettor: int, street: int) -> void:
	var guard := 0
	while not h.is_over() and guard < 60:
		guard += 1
		var i: int = h.current
		var lg: Dictionary = h.legal_actions(i)
		if i == bettor and h.phase == street and lg["can_raise"] and h.current_bet == 0:
			assert_true(h.act(i, "bet", 20), "bet")
		elif lg["can_check"]:
			assert_true(h.act(i, "check"))
		else:
			assert_true(h.act(i, "call"))

func test_volgorde_met_de_klok_mee() -> void:
	assert_eq(Showdown.order([0, 2, 3, 5], 6, 1, 3), [3, 5, 0, 2], "agressor eerst, daarna oplopend en rondom")
	assert_eq(Showdown.order([0, 2, 3, 5], 6, 1, 5), [5, 0, 2, 3])
	assert_eq(Showdown.order([0, 2, 3, 5], 6, 4, 0), [0, 2, 3, 5])

func test_zonder_agressor_eerst_links_van_de_button() -> void:
	assert_eq(Showdown.order([0, 2, 3, 5], 6, 2, -1), [3, 5, 0, 2], "eerste actieve na de button")
	assert_eq(Showdown.order([1, 4], 6, 5, -1), [1, 4], "rond de tafel heen")
	assert_eq(Showdown.order([0, 1], 2, 1, -1), [0, 1])

func test_agressor_die_niet_meer_meedoet_valt_terug() -> void:
	assert_eq(Showdown.order([0, 2], 4, 0, 3), [2, 0], "geen agressor in de lijst: links van de button")

func test_hand_onthoudt_laatste_agressor() -> void:
	var rig := {"holes": _holes(["As Ah", "Ks Kh", "Qs Qh"]), "board": Card.parse("2c 7d 9h Js 3c")}
	var h = _hand([500, 500, 500], 0, rig)
	_play(h, 2, Hand.Phase.RIVER)
	assert_true(h.is_over())
	assert_eq(h.last_aggressor, 2, "de bet op de river telt, niet de blinds")

func test_geen_agressor_als_iedereen_checkt() -> void:
	var rig := {"holes": _holes(["As Ah", "Ks Kh"]), "board": Card.parse("2c 7d 9h Js 3c")}
	var h = _hand([500, 500], 0, rig)
	_play(h, -1, Hand.Phase.RIVER)
	assert_true(h.is_over())
	assert_eq(h.last_aggressor, -1)

func test_agressor_blijft_na_all_in_runout() -> void:
	var rig := {"holes": _holes(["As Ah", "Ks Kh", "Qs Qh"]), "board": Card.parse("2c 7d 9h Js 3c")}
	var h = _hand([500, 500, 500], 0, rig)
	assert_true(h.act(0, "allin"))
	assert_true(h.act(1, "call"))
	assert_true(h.act(2, "call"))
	assert_true(h.is_over())
	assert_eq(h.last_aggressor, 0, "geen inzet meer op de runout: de laatste raiser toont eerst")

func test_winnende_vijf_en_lichtbord() -> void:
	var board := Card.parse("Ks 7d 7h 2c 9s")
	var holes := {0: Card.parse("Kd Kc"), 1: Card.parse("Ah Qs")}
	var fives := Showdown.winning_fives(holes, board, [0])
	assert_eq(fives[0].size(), 5)
	var lit := Showdown.lit_board(fives, board)
	assert_true(lit.has(Card.from_str("Ks")) and lit.has(Card.from_str("7d")) and lit.has(Card.from_str("7h")), "full house op het bord")
	assert_true(not lit.has(Card.from_str("2c")) and not lit.has(Card.from_str("9s")), "losse bordkaarten doen niet mee")
	assert_eq(Showdown.hand_title(holes[0], board), "Full House, Kings full of Sevens")

func test_gedeelde_pot_licht_beide_op() -> void:
	var board := Card.parse("Ts Jd Qh Kc 2s")
	var holes := {0: Card.parse("Ah 3d"), 1: Card.parse("Ac 4d")}
	var fives := Showdown.winning_fives(holes, board, [0, 1])
	assert_eq(fives.size(), 2)
	var lit := Showdown.lit_board(fives, board)
	assert_eq(lit.size(), 4, "straat op het bord: vier bordkaarten, de 2 valt af")

func test_duur_groeit_met_aantal_handen() -> void:
	assert_gt(Showdown.duration(4), Showdown.duration(2))
	assert_gt(Showdown.duration(0), 0.0)

const Table = preload("res://core/poker_table.gd")

func test_volgorde_in_echte_handen() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var t := Table.new(rng, 5, 10)
	for i in 5:
		t.add_seat("S%d" % i, 2000)
	var shown := 0
	for n in 60:
		var h = t.begin_hand()
		assert_true(h != null)
		while not h.is_over():
			var lg: Dictionary = h.legal_actions(h.current)
			var r := rng.randf()
			if r < 0.12 and not lg["can_check"]:
				h.act(h.current, "fold")
			elif r < 0.3 and lg["can_raise"] and h.current_bet == 0:
				h.act(h.current, "bet", maxi(10, lg["min_raise_to"]))
			elif lg["can_check"]:
				h.act(h.current, "check")
			else:
				h.act(h.current, "call")
		if not h.result.get("showdown", false):
			continue
		shown += 1
		var active: Array = []
		for i in h.seats.size():
			if h.seats[i].active():
				active.append(i)
		var order := Showdown.order(active, h.seats.size(), h.button, h.last_aggressor)
		var sorted := order.duplicate()
		sorted.sort()
		assert_eq(sorted, active, "alle actieve handen, elk één keer")
		if h.last_aggressor >= 0 and active.has(h.last_aggressor):
			assert_eq(order[0], h.last_aggressor)
		# met de klok mee: elk volgend stoelnummer is hoger, behalve één keer over de rand
		var wraps := 0
		for k in range(1, order.size()):
			if order[k] < order[k - 1]:
				wraps += 1
		assert_true(wraps <= 1, "hoogstens één keer rond de tafel")
	assert_gt(shown, 5, "er waren showdowns")
