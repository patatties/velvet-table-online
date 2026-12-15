extends "case_base.gd"
## Winstkansen bij een all-in-runout (core/equity.gd) en de regel wanneer de handen open gaan (core/runout.gd).

const Equity = preload("res://core/equity.gd")
const Evaluator = preload("res://core/hand_evaluator.gd")
const Runout = preload("res://core/runout.gd")
const PokerHand = preload("res://core/poker_hand.gd")
const Seat = preload("res://core/seat.gd")
const Card = preload("res://core/card.gd")

func _c(txt: String) -> Array:
	var out: Array = []
	for w in txt.split(" ", false):
		out.append("cdhs".find(w[1]) * 13 + "23456789TJQKA".find(w[0]))
	return out

func test_score_gelijk_aan_evaluator() -> void:
	assert_eq(Card.list_to_str(_c("Ah Td 2c")), "Ah Td 2c", "kaartcodering van deze test")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var deck := range(52)
	var bad := 0
	for k in 6000:
		for j in 7:
			var r := rng.randi_range(j, 51)
			var t: int = deck[r]
			deck[r] = deck[j]
			deck[j] = t
		# de helft uit een klein pak, zodat carre, full house en straight flush ook voorkomen
		var cards: Array = deck.slice(0, 7)
		if k % 2 == 0:
			cards = []
			while cards.size() < 7:
				var c: int = rng.randi_range(0, 1) * 13 + rng.randi_range(4, 12) if k % 4 == 0 else rng.randi_range(0, 3) * 13 + rng.randi_range(8, 12)
				if not cards.has(c):
					cards.append(c)
		if Equity.score_cards(cards) != Evaluator.evaluate(cards):
			bad += 1
	assert_eq(bad, 0, "zelfde score als HandEvaluator")

func test_bekende_kansen() -> void:
	var e := Equity.compute({0: _c("Ah Ac"), 1: _c("Kd Ks")}, [])
	assert_true(absf(e[0] - 0.8195) < 0.02, "AA tegen KK preflop ~82%% (%.3f)" % e[0])
	assert_true(absf(e[0] + e[1] - 1.0) < 1e-6, "samen 1")
	# flop: flushdraw tegen set, exact tegen de gewone evaluator nagerekend
	var h := {2: _c("Ah Kh"), 4: _c("9c 9d")}
	var b := _c("9h 4h 2s")
	var want := 0.0
	var n := 0
	var used: Array = h[2] + h[4] + b
	for x in 52:
		for y in range(x + 1, 52):
			if used.has(x) or used.has(y):
				continue
			var s0 := Evaluator.evaluate(h[2] + b + [x, y])
			var s1 := Evaluator.evaluate(h[4] + b + [x, y])
			want += 1.0 if s0 > s1 else (0.5 if s0 == s1 else 0.0)
			n += 1
	assert_eq(n, 990, "aantal borden")
	assert_true(absf(Equity.compute(h, b)[2] - want / n) < 1e-9, "flop exact")
	# turn: 44 kaarten, en drie spelers
	var t := Equity.compute({0: _c("Ah Kh"), 1: _c("9c 9d"), 3: _c("4c 5c")}, _c("9h 4h 2s Td"))
	assert_true(absf(t[0] + t[1] + t[3] - 1.0) < 1e-9, "drie spelers samen 1")
	assert_eq(Equity.compute({0: _c("2c 3d"), 1: _c("2d 3c")}, _c("Ah Kh Qh Jh Th")), {0: 0.5, 1: 0.5}, "split")

func test_teksten() -> void:
	assert_eq(Equity.texts({0: 1.0 / 3, 1: 1.0 / 3, 2: 1.0 / 3}), {0: "34%", 1: "33%", 2: "33%"}, "samen 100")
	assert_eq(Equity.texts({0: 0.998, 1: 0.002}), {0: ">99%", 1: "<1%"}, "nooit ten onrechte 0 of 100")
	assert_eq(Equity.texts({0: 1.0, 1: 0.0}), {0: "100%", 1: "0%"}, "beslist")

func _hand(stacks: Array) -> Object:
	var seats: Array = []
	for i in stacks.size():
		seats.append(Seat.new(i, "S%d" % i, stacks[i]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var h = PokerHand.new(seats, 0, 5, 10, rng)
	h.start()
	return h

func test_runout_regel() -> void:
	var h = _hand([500, 500])
	h.act(h.current, "allin")
	assert_true(not Runout.pending(h.action_log, 0), "nog een beslissing open")
	var at: int = h.action_log.size() + 1
	h.act(h.current, "call")
	assert_true(Runout.pending(h.action_log, at), "all-in gecalld: runout")
	assert_true(not Runout.pending(h.action_log, h.action_log.size() - 1), "bord compleet: gewone showdown")
	# zijpot: een korte all-in, twee anderen kunnen nog inzetten
	h = _hand([500, 500, 60])
	var guard := 0
	while not h.is_over() and h.board.size() < 3 and guard < 20:
		guard += 1
		h.act(h.current, "allin" if h.current == 2 else ("call" if h.legal_actions(h.current)["can_call"] else "check"))
	assert_true(h.seats[2].all_in and h.board.size() == 3 and not h.is_over(), "zijpot loopt door")
	var flop := -1
	for k in h.action_log.size():
		if h.action_log[k]["t"] == "street":
			flop = k
	assert_true(not Runout.pending(h.action_log, flop), "zijpot met inzetten: handen dicht")
	assert_true(not Runout.closed(h.seats), "ook volgens de stoelen")
	h.act(h.current, "allin")
	at = h.action_log.size() + 1
	h.act(h.current, "call")
	assert_true(Runout.pending(h.action_log, at), "nu ook de zijpot dicht: runout")
	# iedereen foldt: geen runout
	h = _hand([500, 500])
	h.act(h.current, "allin")
	h.act(h.current, "fold")
	assert_true(not Runout.pending(h.action_log, 3), "fold: niets open")
