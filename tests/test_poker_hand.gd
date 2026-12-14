extends "case_base.gd"

const Card = preload("res://core/card.gd")
const Hand = preload("res://core/poker_hand.gd")
const Seat = preload("res://core/seat.gd")

func _rng(seed_value := 1) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r

func _seats(stacks: Array) -> Array:
	var out: Array = []
	for i in stacks.size():
		out.append(Seat.new(i, "S%d" % i, stacks[i]))
	return out

func _hand(stacks: Array, button := 0, sb := 5, bb := 10, rig := {}):
	var h := Hand.new(_seats(stacks), button, sb, bb, _rng())
	assert_true(h.start(rig), "start")
	return h

func _holes(texts: Array) -> Dictionary:
	var d := {}
	for i in texts.size():
		d[i] = Card.parse(texts[i])
	return d

func _total(h) -> int:
	var t := 0
	for s in h.seats:
		t += s.stack
	return t

## Check/call tot het einde.
func _passive(h) -> void:
	var guard := 0
	while not h.is_over() and guard < 100:
		guard += 1
		var lg: Dictionary = h.legal_actions(h.current)
		h.act(h.current, "check" if lg["can_check"] else "call")

# ---------------------------------------------------------------- side pots (puur)

func test_build_pots_multiple_all_ins() -> void:
	var pots := Hand.build_pots([50, 100, 200, 200], [false, false, false, false])
	assert_eq(pots.size(), 3)
	assert_eq(pots[0]["amount"], 200)
	assert_eq(pots[0]["eligible"], [0, 1, 2, 3])
	assert_eq(pots[1]["amount"], 150)
	assert_eq(pots[1]["eligible"], [1, 2, 3])
	assert_eq(pots[2]["amount"], 200)
	assert_eq(pots[2]["eligible"], [2, 3])

func test_build_pots_with_folded_contribution() -> void:
	var pots := Hand.build_pots([50, 100, 200, 80], [false, false, false, true])
	assert_eq(pots.size(), 3)
	assert_eq(pots[0]["amount"], 200)
	assert_eq(pots[1]["amount"], 130)
	assert_eq(pots[1]["eligible"], [1, 2])
	assert_eq(pots[2]["amount"], 100)
	assert_eq(pots[2]["eligible"], [2])
	var sum := 0
	for p in pots:
		sum += p["amount"]
	assert_eq(sum, 430)

func test_build_pots_equal_totals_single_pot() -> void:
	var pots := Hand.build_pots([100, 100, 100], [false, false, false])
	assert_eq(pots.size(), 1)
	assert_eq(pots[0]["amount"], 300)

# ---------------------------------------------------------------- posities en blinds

func test_blinds_and_first_actor_three_handed() -> void:
	var h = _hand([1000, 1000, 1000], 0)
	assert_eq(h.sb_seat, 1)
	assert_eq(h.bb_seat, 2)
	assert_eq(h.seats[1].bet, 5)
	assert_eq(h.seats[2].bet, 10)
	assert_eq(h.current, 0, "knop begint preflop bij 3 spelers")
	assert_eq(h.pot_total(), 15)

func test_heads_up_button_is_small_blind_and_acts_first_preflop() -> void:
	var h = _hand([1000, 1000], 0)
	assert_eq(h.sb_seat, 0)
	assert_eq(h.bb_seat, 1)
	assert_eq(h.current, 0)
	h.act(0, "call")
	assert_eq(h.current, 1, "BB heeft nog de optie")
	h.act(1, "check")
	assert_eq(h.phase, Hand.Phase.FLOP)
	assert_eq(h.board.size(), 3)
	assert_eq(h.current, 1, "heads-up begint de big blind postflop")

func test_big_blind_option_can_raise() -> void:
	var h = _hand([1000, 1000, 1000], 0)
	h.act(0, "call")
	h.act(1, "call")
	assert_eq(h.current, 2)
	assert_true(h.legal_actions(2)["can_raise"])
	assert_true(h.act(2, "raise", 30))
	assert_eq(h.current, 0)

func test_postflop_first_actor_is_left_of_button() -> void:
	var h = _hand([1000, 1000, 1000, 1000], 3)
	# knop 3, sb 0, bb 1, eerste preflop = 2
	assert_eq(h.current, 2)
	h.act(2, "call")
	h.act(3, "call")
	h.act(0, "call")
	h.act(1, "check")
	assert_eq(h.phase, Hand.Phase.FLOP)
	assert_eq(h.current, 0)

func test_players_without_chips_are_skipped() -> void:
	var h = _hand([1000, 0, 1000], 0)
	assert_true(not h.seats[1].in_hand)
	assert_eq(h.sb_seat, 0)
	assert_eq(h.bb_seat, 2)

func test_start_needs_two_players() -> void:
	var h := Hand.new(_seats([100, 0]), 0, 5, 10, _rng())
	assert_true(not h.start())

# ---------------------------------------------------------------- inzetregels

func test_out_of_turn_and_illegal_actions_rejected() -> void:
	var h = _hand([1000, 1000, 1000], 0)
	assert_true(not h.act(1, "call"), "niet aan de beurt")
	assert_true(not h.act(0, "check"), "check kan niet tegenover de big blind")
	assert_true(not h.act(0, "bet", 50), "bet mag niet als er al een inzet is")
	assert_true(not h.act(0, "raise", 15), "onder minimale raise")
	assert_true(not h.act(0, "raise", 5000), "meer dan stack")
	assert_true(not h.act(0, "dans"), "onbekende actie")
	assert_true(h.act(0, "raise", 20), "minimale raise is 2x bb")

func test_min_raise_tracks_last_raise_size() -> void:
	var h = _hand([5000, 5000, 5000], 0)
	h.act(0, "raise", 50)      # raise-grootte 40
	var lg: Dictionary = h.legal_actions(1)
	assert_eq(lg["min_raise_to"], 90)
	assert_true(not h.act(1, "raise", 80))
	assert_true(h.act(1, "raise", 150))   # raise-grootte 100
	assert_eq(h.legal_actions(2)["min_raise_to"], 250)

func test_postflop_bet_minimum_is_big_blind() -> void:
	var h = _hand([1000, 1000], 0)
	h.act(0, "call")
	h.act(1, "check")
	assert_true(not h.act(1, "bet", 5))
	assert_true(not h.act(1, "raise", 20), "raise zonder inzet")
	assert_true(h.act(1, "bet", 10))

func test_check_not_allowed_when_facing_bet() -> void:
	var h = _hand([1000, 1000], 0)
	h.act(0, "call")
	h.act(1, "check")
	h.act(1, "bet", 40)
	assert_true(not h.act(0, "check"))
	assert_true(h.act(0, "call"))

func test_short_all_in_does_not_reopen_betting() -> void:
	var h = _hand([1000, 1000, 40], 0)
	assert_true(h.act(0, "raise", 30))     # raise-grootte 20
	assert_true(h.act(1, "call"))
	assert_true(h.act(2, "allin"))         # naar 40: slechts +10, korte all-in
	assert_eq(h.current, 0)
	assert_true(not h.legal_actions(0)["can_raise"])
	assert_true(not h.act(0, "raise", 200))
	assert_true(not h.act(0, "allin"))
	assert_true(h.act(0, "call"))
	assert_true(h.act(1, "call"))
	assert_eq(h.phase, Hand.Phase.FLOP)

func test_full_all_in_reopens_betting() -> void:
	var h = _hand([1000, 1000, 80], 0)
	h.act(0, "raise", 30)
	h.act(1, "call")
	assert_true(h.act(2, "allin"))         # naar 80: +50 is een volledige raise
	assert_true(h.legal_actions(0)["can_raise"])
	assert_true(h.act(0, "raise", 130))

func test_uncontested_pot_goes_to_last_player() -> void:
	var h = _hand([1000, 1000, 1000], 0)
	h.act(0, "fold")
	h.act(1, "fold")
	assert_true(h.is_over())
	assert_true(not h.result["showdown"])
	assert_eq(h.seats[2].stack, 1005)
	assert_eq(_total(h), 3000)

func test_uncalled_bet_returns() -> void:
	var h = _hand([1000, 1000], 0)
	h.act(0, "call")
	h.act(1, "check")
	h.act(1, "bet", 100)
	h.act(0, "fold")
	assert_eq(h.seats[1].stack, 1010)
	assert_eq(h.seats[0].stack, 990)

func test_short_blind_all_in() -> void:
	var h = _hand([1000, 1000, 6], 0)   # BB heeft maar 6
	assert_eq(h.seats[2].bet, 6)
	assert_true(h.seats[2].all_in)
	assert_eq(h.current_bet, 6)

# ---------------------------------------------------------------- showdown en side pots

func test_three_way_all_in_side_pots_pay_correctly() -> void:
	var rig := {"holes": _holes(["As Ah", "Ks Kh", "Qs Qh"]), "board": Card.parse("2c 7d 9h Js 3c")}
	var h = _hand([100, 300, 500], 0, 5, 10, rig)
	assert_true(h.act(0, "allin"))
	assert_true(h.act(1, "allin"))
	assert_true(h.act(2, "call"))
	assert_true(h.is_over())
	assert_eq(h.board.size(), 5)
	assert_eq(h.seats[0].stack, 300)
	assert_eq(h.seats[1].stack, 400)
	assert_eq(h.seats[2].stack, 200)
	assert_eq(_total(h), 900)

func test_four_way_all_in_distinct_winners_per_pot() -> void:
	var rig := {"holes": _holes(["As Ah", "Ks Kh", "Qs Qh", "Js Jh"]), "board": Card.parse("2c 7d 9h 4s 3c")}
	var h = _hand([50, 150, 400, 400], 3, 5, 10, rig)
	assert_eq(h.current, 2)
	assert_true(h.act(2, "allin"))
	assert_true(h.act(3, "call"))
	assert_true(h.act(0, "call"))
	assert_true(h.act(1, "call"))
	assert_true(h.is_over())
	var p: Array = h.result["payouts"]
	assert_eq(p, [200, 300, 500, 0])
	assert_eq(h.result["pots"].size(), 3)
	assert_eq(_total(h), 1000)

func test_best_hand_loses_side_pot_it_is_not_in() -> void:
	# korte stack heeft de beste hand maar wint alleen de hoofdpot
	var rig := {"holes": _holes(["As Ah", "Ks Kh", "Qs Qh"]), "board": Card.parse("2c 7d 9h Js 3c")}
	var h = _hand([100, 1000, 1000], 0, 5, 10, rig)
	h.act(0, "allin")
	h.act(1, "call")
	h.act(2, "call")
	# flop: s1 zet 100 in, s2 gaat mee; KK wint de zijpot van 200 tegen QQ
	h.act(1, "bet", 100)
	h.act(2, "call")
	_passive(h)
	assert_eq(h.seats[0].stack, 300)
	assert_eq(h.seats[1].stack, 1000)
	assert_eq(h.seats[2].stack, 800)

func test_split_pot_odd_chip_goes_left_of_button() -> void:
	var rig := {"holes": _holes(["Ah Kc", "Ad Ks", "5h 3h"]), "board": Card.parse("2c 7d 9h Jc 4s")}
	var h = _hand([100, 100, 7], 2, 5, 10, rig)
	assert_eq(h.current, 2)
	assert_true(h.act(2, "call"))   # all-in voor 7
	assert_true(h.act(0, "call"))
	assert_true(h.act(1, "check"))
	_passive(h)
	assert_true(h.is_over())
	assert_eq(h.seats[0].stack, 104, "odd chip naar stoel links van de knop")
	assert_eq(h.seats[1].stack, 103)
	assert_eq(h.seats[2].stack, 0)
	assert_eq(_total(h), 207)

func test_exact_split_board_plays() -> void:
	var rig := {"holes": _holes(["2c 3d", "4c 5d"]), "board": Card.parse("Ts Jd Qc Kh As")}
	var h = _hand([100, 100], 0, 5, 10, rig)
	h.act(0, "call")
	h.act(1, "check")
	_passive(h)
	assert_eq(h.seats[0].stack, 100)
	assert_eq(h.seats[1].stack, 100)
	assert_eq(h.result["winners"].size(), 2)

func test_folded_player_cannot_win_even_with_best_hand() -> void:
	var rig := {"holes": _holes(["As Ah", "Ks Kh", "Qs Qh"]), "board": Card.parse("2c 7d 9h Js 3c")}
	var h = _hand([1000, 1000, 1000], 0, 5, 10, rig)
	h.act(0, "raise", 40)
	h.act(1, "call")
	h.act(2, "call")
	# flop: s1 bet, s0 (AA) folds
	h.act(1, "bet", 100)
	h.act(2, "fold")
	h.act(0, "fold")
	assert_true(h.is_over())
	assert_eq(h.seats[1].stack, 1000 + 40 + 40)
	assert_eq(_total(h), 3000)

func test_all_in_runout_deals_full_board_and_logs() -> void:
	var h = _hand([100, 100], 0)
	h.act(0, "allin")
	h.act(1, "call")
	assert_true(h.is_over())
	assert_eq(h.board.size(), 5)
	assert_true(h.result["showdown"])
	var streets := 0
	var has_result := false
	for e in h.action_log:
		if e["t"] == "street":
			streets += 1
		if e["t"] == "result":
			has_result = true
	assert_eq(streets, 3)
	assert_true(has_result)
	assert_eq(_total(h), 200)

func test_cards_are_unique_across_holes_and_board() -> void:
	var h = _hand([100, 100, 100, 100, 100, 100])
	for s in h.seats:
		assert_eq(s.hole.size(), 2)
	while not h.is_over():
		h.act(h.current, "allin")
	var seen := {}
	for s in h.seats:
		for c in s.hole:
			seen[c] = true
	for c in h.board:
		seen[c] = true
	assert_eq(seen.size(), 12 + 5)
