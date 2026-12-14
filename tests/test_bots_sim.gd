extends "case_base.gd"

const Card = preload("res://core/card.gd")
const Bot = preload("res://core/bot.gd")
const Table = preload("res://core/poker_table.gd")
const CryptoRng = preload("res://core/crypto_rng.gd")

func _rng(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r

func _is_legal(hand, i: int, choice: Dictionary) -> bool:
	var lg: Dictionary = hand.legal_actions(i)
	var amount: int = choice.get("amount", 0)
	match choice["action"]:
		"fold": return true
		"check": return lg["can_check"]
		"call": return lg["can_call"]
		"allin": return lg["can_raise"] or lg["can_call"]
		"bet", "raise":
			return lg["can_raise"] and choice["action"] == lg["kind"] \
				and amount >= lg["min_raise_to"] and amount <= lg["max_raise_to"]
	return false

## Speelt `hands` handen met bots; geeft statistieken terug. Controleert onderweg chip-behoud.
func _simulate(seed_value: int, n_players: int, hands: int, stats: Dictionary) -> void:
	var rng := _rng(seed_value)
	var table := Table.new(rng, 10, 20)
	var bots: Array = []
	for i in n_players:
		table.add_seat("Bot%d" % i, 1000)
		bots.append(Bot.new(i % 3, _rng(seed_value * 31 + i)))
	var total := table.total_chips()
	var chooser := func(hand, i: int) -> Dictionary:
		var choice: Dictionary = bots[i].decide(hand, i)
		stats["decisions"] += 1
		if not _is_legal(hand, i, choice):
			stats["illegal"] += 1
		stats["style_%d_%s" % [bots[i].style, choice["action"]]] = stats.get("style_%d_%s" % [bots[i].style, choice["action"]], 0) + 1
		return choice
	for n in hands:
		if table.players_with_chips() < 2:
			# nieuw toernooi: stacks terug naar start, blinds blijven
			for s in table.seats:
				s.stack = 1000
		var hand = table.play_hand(chooser)
		if hand == null:
			break
		stats["hands"] += 1
		if hand.result["showdown"]:
			stats["showdowns"] += 1
		if table.total_chips() != total:
			stats["leaks"] += 1
		for s in table.seats:
			if s.stack < 0:
				stats["negative"] += 1
		if not hand.is_over() or not hand.result.has("payouts"):
			stats["unfinished"] += 1
		var paid := 0
		for p in hand.result["payouts"]:
			paid += p
		if paid != hand.pot_total():
			stats["pot_mismatch"] += 1
		# na een hand mag niemand meer dan het totaal hebben
		for s in table.seats:
			if s.stack > total:
				stats["negative"] += 1

func _new_stats() -> Dictionary:
	return {"hands": 0, "decisions": 0, "illegal": 0, "leaks": 0, "negative": 0, "unfinished": 0,
		"pot_mismatch": 0, "showdowns": 0}

func test_bot_simulation_conserves_chips_for_2_to_6_players() -> void:
	var stats := _new_stats()
	for n_players in range(2, 7):
		_simulate(100 + n_players, n_players, 800, stats)
	print("    sim: %d handen, %d beslissingen, %d showdowns" % [stats["hands"], stats["decisions"], stats["showdowns"]])
	assert_gt(stats["hands"], 3900, "aantal gesimuleerde handen")
	assert_eq(stats["leaks"], 0, "chips ontstaan/verdwijnen niet")
	assert_eq(stats["negative"], 0, "geen negatieve stacks")
	assert_eq(stats["unfinished"], 0)
	assert_eq(stats["pot_mismatch"], 0, "uitbetaling == pot")
	assert_eq(stats["illegal"], 0, "bots doen alleen legale acties")
	assert_gt(stats["showdowns"], 300, "er zijn showdowns")

func test_bot_simulation_with_short_stacks_and_all_ins() -> void:
	# kleine stacks t.o.v. de blinds: veel all-ins en side pots
	var stats := _new_stats()
	for n_players in [3, 4, 5, 6]:
		var rng := _rng(900 + n_players)
		var table := Table.new(rng, 25, 50)
		var bots: Array = []
		for i in n_players:
			table.add_seat("B%d" % i, 100 + i * 70)
			bots.append(Bot.new(Bot.Style.AGGRESSIVE if i % 2 == 0 else Bot.Style.UNPREDICTABLE, _rng(i + 5)))
		var total := table.total_chips()
		var chooser := func(hand, i: int) -> Dictionary:
			return bots[i].decide(hand, i)
		for n in 400:
			if table.players_with_chips() < 2:
				for k in table.seats.size():
					table.seats[k].stack = 100 + k * 70
			var hand = table.play_hand(chooser)
			stats["hands"] += 1
			if table.total_chips() != total:
				stats["leaks"] += 1
			if hand.result["pots"].size() > 1:
				stats["showdowns"] += 1   # hier: aantal handen met zijpotten
	assert_eq(stats["leaks"], 0)
	assert_gt(stats["showdowns"], 50, "er zijn handen met side pots")

func test_simulation_with_crypto_rng() -> void:
	var table := Table.new(CryptoRng.new(), 10, 20)
	var bots: Array = []
	for i in 4:
		table.add_seat("C%d" % i, 1000)
		bots.append(Bot.new(i % 3, _rng(i)))
	var chooser := func(hand, i: int) -> Dictionary:
		return bots[i].decide(hand, i)
	for n in 200:
		if table.players_with_chips() < 2:
			for s in table.seats:
				s.stack = 1000
		table.play_hand(chooser)
		assert_eq(table.total_chips(), 4000)

func test_simulation_is_deterministic_with_seed() -> void:
	var a := _new_stats()
	var b := _new_stats()
	_simulate(555, 4, 60, a)
	_simulate(555, 4, 60, b)
	assert_eq(a, b)

func test_button_rotates_and_busted_players_are_skipped() -> void:
	var rng := _rng(3)
	var table := Table.new(rng, 5, 10)
	table.add_seat("a", 500)
	table.add_seat("b", 0)
	table.add_seat("c", 500)
	var chooser := func(_hand, _i: int) -> Dictionary:
		return {"action": "fold"}
	table.play_hand(chooser)
	var first := table.button
	table.play_hand(chooser)
	assert_true(table.button != first)
	assert_true(table.button != 1, "knop niet bij speler zonder chips")

func test_bot_styles_differ_in_aggression() -> void:
	var stats := _new_stats()
	_simulate(2024, 6, 1500, stats)
	var aggr := {}
	for style in 3:
		var raises: int = stats.get("style_%d_raise" % style, 0) + stats.get("style_%d_bet" % style, 0)
		var folds: int = stats.get("style_%d_fold" % style, 0)
		var total := 0
		for k in stats:
			if str(k).begins_with("style_%d_" % style):
				total += stats[k]
		aggr[style] = float(raises) / float(total)
		print("    stijl %d: %.1f%% bet/raise, %d folds van %d acties" % [style, aggr[style] * 100.0, folds, total])
	assert_gt(aggr[Bot.Style.AGGRESSIVE], aggr[Bot.Style.CAUTIOUS], "agressief zet vaker in dan voorzichtig")

func test_hand_strength_ordering() -> void:
	var aa := Bot.hand_strength(Card.parse("As Ah"), [])
	var seven_two := Bot.hand_strength(Card.parse("7s 2h"), [])
	assert_gt(aa, seven_two)
	var board := Card.parse("Kc 8d 3h")
	var top_pair := Bot.hand_strength(Card.parse("Ks Qd"), board)
	var nothing := Bot.hand_strength(Card.parse("5s 2d"), board)
	var set_k := Bot.hand_strength(Card.parse("Ks Kd"), board)
	assert_gt(top_pair, nothing)
	assert_gt(set_k, top_pair)
	for s in [aa, seven_two, top_pair, nothing, set_k]:
		assert_true(s >= 0.0 and s <= 1.0)
