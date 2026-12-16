extends "case_base.gd"
## Hoe de bots pokeren: grote inzetten niet met niets betalen, bluffen moet kunnen, blind all-in gaan niet,
## herkenbare stijlen, geen blik op andermans kaarten en met dezelfde seed altijd dezelfde handen.

const Card = preload("res://core/card.gd")
const Bot = preload("res://core/bot.gd")
const Ev = preload("res://core/bot_eval.gd")
const Profiles = preload("res://core/bot_profiles.gd")
const Evaluator = preload("res://core/hand_evaluator.gd")
const Table = preload("res://core/poker_table.gd")
const Appearance = preload("res://game/avatar/avatar_appearance.gd")

func _rng(v: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = v
	return r

## Tafel met vaste personages; stacks 1000, blinds 5/10.
func _table(names: Array, seed_value: int) -> Dictionary:
	var table := Table.new(_rng(seed_value), 5, 10)
	var bots: Array = []
	for i in names.size():
		table.add_seat(names[i], 1000)
		bots.append(Bot.new(i % 3, _rng(seed_value * 31 + i), names[i]))
	return {"table": table, "bots": bots}

func _is_aggressive(hand, i: int, c: Dictionary) -> bool:
	return c["action"] in ["bet", "raise"] or (c["action"] == "allin" and hand.legal_actions(i)["max_raise_to"] > hand.current_bet)

# ------------------------------------------------------------------ rekenwerk

func test_snelle_waardering_gelijk_aan_de_gewone() -> void:
	Ev.init_tables()
	var r := _rng(7)
	var wrong := 0
	for t in 4000:
		var cards: Array = []
		while cards.size() < 5 + t % 3:
			var c := r.randi_range(0, 51) if t % 4 > 0 else r.randi_range(0, 15)      # ook veel flushes en straight flushes
			if not cards.has(c):
				cards.append(c)
		var b := Ev.base(cards.slice(2))
		if Ev.score(b, cards[0], cards[1]) != Evaluator.evaluate(cards):
			wrong += 1
	for text in ["As 2d 3c 4h 5s 9d 9c", "9s 9d 9h 5c 5d 5h 2s", "Ks Kd Kh Kc 2d 2h 2s", "As Ks Qs Js Ts 9s 8s", "As 2s 3s 4s 5s Kd Kh"]:
		var cards := Card.parse(text)
		if Ev.score(Ev.base(cards.slice(2)), cards[0], cards[1]) != Evaluator.evaluate(cards):
			wrong += 1
	assert_eq(wrong, 0, "bitmaskers en gewone waardering geven dezelfde score")

func test_volgorde_van_starthanden() -> void:
	Ev.init_tables()
	var pct := func(t: String) -> float:
		var c := Card.parse(t)
		return Ev.PRE[c[0] * 52 + c[1]]
	assert_gt(0.01, pct.call("As Ah"), "azen bovenaan")
	assert_gt(pct.call("7s 2h"), 0.9, "7-2 onderaan")
	assert_gt(pct.call("Ts 2h"), 0.7)
	assert_gt(pct.call("As Kh"), pct.call("As Ks"), "gelijke kleur is beter")
	assert_gt(pct.call("Qs 4h"), pct.call("6s 6h"))

func test_eigen_hand_of_bord() -> void:
	var own := func(hole: String, board: String) -> bool:
		var b := Ev.base(Card.parse(board))
		var h := Card.parse(hole)
		return Ev.own_hand(Ev.score(b, h[0], h[1]), Ev.score_board(b))
	assert_true(not own.call("2c 9d", "4s 3h Qd Th Qc"), "2-9 op 4-3-Q-10-Q speelt het bord")
	assert_true(not own.call("5c 7d", "4s 3h Qd Th Qc"))
	assert_true(own.call("4c 7d", "4s 3h Qd Th Qc"), "een vier geeft een tweede paar")
	assert_true(own.call("Ac 7d", "4s 3h 7h Th Qc"))
	assert_true(not own.call("Ac Kd", "Qs Qh 7h 7d 2c"), "alleen een hoge kaart naast twee paar op het bord")

# ------------------------------------------------------------------ grote inzetten

## Iedereen gaat mee voor de flop, checkt flop en turn, en stoel 0 zet op de river `bet` in: wat doet stoel 1?
func _river_answer(person: String, hole: String, board: String, bet: int, seed_value: int) -> String:
	var d := _table(["Tester", person], seed_value)
	var hand = d["table"].begin_hand({"holes": {0: Card.parse("As Ks"), 1: Card.parse(hole)}, "board": Card.parse(board)})
	var guard := 0
	while hand.phase < 4 and guard < 20:
		guard += 1
		if hand.phase == 1 and hand.current == 0 and hand.current_bet == 10:
			hand.act(0, "raise", 60)
		elif not hand.act(hand.current, "check"):
			hand.act(hand.current, "call")
	if hand.current == 1:
		hand.act(1, "check")
	hand.act(0, "bet", bet)
	return d["bots"][1].decide(hand, 1)["action"]

func test_niemand_betaalt_de_river_met_niets() -> void:
	# de handen uit de film: 2-9 en 5-7 op 4-3-Q-10-Q, en 10-2 en A-5 voor een hele stack
	for person in Profiles.BY_PERSON:
		for s in 4:
			for hole in ["2c 9d", "5c 7d"]:
				assert_true(_river_answer(person, hole, "4s 3h Qd Th Qc", 137, s) != "call", "%s callt 137 met %s" % [person, hole])
				assert_true(_river_answer(person, hole, "4s 3h Qd Th Qc", 940, s) == "fold", "%s gaat all-in mee met %s" % [person, hole])
			assert_eq(_river_answer(person, "Tc 2d", "4s 3h Qd 9h Kc", 940, s), "fold", "%s met 10-2" % person)
			assert_eq(_river_answer(person, "Ac 5d", "4s 3h Qd 9h Kc", 940, s), "fold", "%s met A-5 zonder paar" % person)

func test_sterke_handen_worden_wel_betaald() -> void:
	var paid := 0
	for person in Profiles.BY_PERSON:
		if _river_answer(person, "Qh 4c", "4s 3h Qd Th Qc", 300, 1) != "fold":
			paid += 1
	assert_eq(paid, Profiles.BY_PERSON.size(), "full house foldt niemand")

func test_grote_calls_over_veel_handen() -> void:
	var bad: Array = []
	var count := [0, 0]           # gezien, gecalld
	for session in 14:
		var names := Profiles.cast(Profiles.BY_PERSON.keys(), _rng(500 + session)).slice(0, 6)
		var d := _table(names, 900 + session)
		var chooser := func(hand, i: int) -> Dictionary:
			var c: Dictionary = d["bots"][i].decide(hand, i)
			var lg: Dictionary = hand.legal_actions(i)
			var cost: int = lg["call_amount"]
			if hand.phase == 1 or cost == 0:
				return c
			var s = hand.seats[i]
			var half_stack: bool = cost * 2 > s.stack
			if half_stack or cost * 2 > hand.pot_total() - cost:
				count[0] += 1
				if c["action"] == "call" or (c["action"] == "allin" and not _is_aggressive(hand, i, c)):
					count[1] += 1
					var b := Ev.base(hand.board)
					var table_score := Ev.score_board(b)
					var nothing: bool = not Ev.own_hand(Ev.score(b, s.hole[0], s.hole[1]), table_score) and table_score >> 20 < 4 \
						and (hand.phase == 4 or Ev.draw_kind(b, s.hole[0], s.hole[1]) == 0)
					if nothing and (half_stack or (hand.phase == 4 and s.hole[0] % 13 < 12 and s.hole[1] % 13 < 12)):
						bad.append("%s %d met %s op %s" % [names[i], cost, Card.list_to_str(s.hole), Card.list_to_str(hand.board)])
			return c
		for n in 40:
			if d["table"].play_hand(chooser) == null:
				break
	print("    %d inzetten boven halve pot of halve stack, %d gecalld" % count)
	assert_gt(count[1], 40, "er wordt nog wel gecalld")
	assert_gt(count[0], count[1] * 1.5, "en vaak genoeg gefold")
	assert_eq(bad, [], "nooit met niets")

# ------------------------------------------------------------------ uitbuiten

## Stoel 0 speelt `plan`; stacks elke hand terug naar 1000. Geeft de winst in fiches per hand.
func _play_plan(n: int, hands: int, plan: Callable) -> float:
	var net := 0
	for session in hands / 40:
		var names := Profiles.cast(Profiles.BY_PERSON.keys(), _rng(session * 3 + n)).slice(0, n - 1)
		var d := _table(["Tester"] + names, 4000 + session * 10 + n)
		for k in 40:
			for s in d["table"].seats:
				s.stack = 1000
			var hand = d["table"].play_hand(func(h, i: int) -> Dictionary:
				return plan.call(h) if i == 0 else d["bots"][i].decide(h, i))
			net += hand.result["net"][0]
	return float(net) / hands

func test_blind_all_in_verliest() -> void:
	var shove := func(_h) -> Dictionary: return {"action": "allin"}
	for n in [2, 4, 6]:
		var v := _play_plan(n, 800, shove)
		print("    blind all-in met %d spelers: %.0f fiches per hand" % [n, v])
		assert_gt(0.0, v, "elke hand all-in mag met %d spelers niets opleveren" % n)

func test_bluffen_loont_soms_maar_niet_altijd() -> void:
	var tried := [0, 0]
	for t in 360:
		var person: String = Profiles.BY_PERSON.keys()[t % Profiles.BY_PERSON.size()]
		var r := _rng(t)
		var deck: Array = []
		while deck.size() < 7:
			var c := r.randi_range(0, 50)
			if not deck.has(c) and c != 49 and c != 50 and c != 51:      # As en Ks zijn van de bluffer
				deck.append(c)
		var answer := _river_answer(person, Card.list_to_str(deck.slice(0, 2)), Card.list_to_str(deck.slice(2)), 80, t)
		tried[0] += 1
		tried[1] += 1 if answer == "fold" else 0
	var part: float = float(tried[1]) / tried[0]
	print("    inzet van 2/3 pot op de river: %.0f%% foldt" % (part * 100.0))
	assert_gt(part, 0.4, "een bluf verdient zichzelf vaak genoeg terug")
	assert_gt(0.8, part, "maar lang niet altijd")

# ------------------------------------------------------------------ stijl

func test_stijlen_zijn_te_herkennen() -> void:
	var st := {}
	for session in 12:
		var names := Profiles.cast(Profiles.BY_PERSON.keys(), _rng(70 + session)).slice(0, 6)
		var d := _table(names, 7000 + session)
		for n in 40:
			for s in d["table"].seats:
				s.stack = 1000
			var did := {}
			d["table"].play_hand(func(h, i: int) -> Dictionary:
				var c: Dictionary = d["bots"][i].decide(h, i)
				var row: Dictionary = st.get_or_add(d["bots"][i].style, {"n": 0, "in": 0, "up": 0, "agg": 0, "call": 0})
				if not did.has(i):
					did[i] = {}
					row["n"] += 1
				var up := _is_aggressive(h, i, c)
				if h.phase == 1:
					if (up or c["action"] == "call") and not did[i].has("in"):
						did[i]["in"] = true
						row["in"] += 1
					if up and not did[i].has("up"):
						did[i]["up"] = true
						row["up"] += 1
				elif up:
					row["agg"] += 1
				elif c["action"] == "call":
					row["call"] += 1
				return c)
	assert_eq(st.size(), 6, "alle zes de stijlen zitten aan tafel")
	var vpip := func(s: int) -> float: return float(st[s]["in"]) / st[s]["n"]
	var pfr := func(s: int) -> float: return float(st[s]["up"]) / st[s]["n"]
	var agg := func(s: int) -> float: return float(st[s]["agg"]) / maxf(1.0, st[s]["call"])
	for s in st:
		print("    %s: doet mee %.0f%%, verhoogt %.0f%%, inzetten per call %.1f" % [Profiles.NAMES[s], vpip.call(s) * 100.0, pfr.call(s) * 100.0, agg.call(s)])
	assert_gt(vpip.call(Bot.Style.CALLER), vpip.call(Bot.Style.SOLID) + 0.1, "kijkerig doet veel vaker mee")
	assert_gt(vpip.call(Bot.Style.SOLID), vpip.call(Bot.Style.CAUTIOUS), "voorzichtig doet het minst mee")
	assert_gt(pfr.call(Bot.Style.AGGRESSIVE), pfr.call(Bot.Style.CALLER) + 0.08, "agressief verhoogt, kijkerig callt")
	assert_gt(agg.call(Bot.Style.BLUFFER), agg.call(Bot.Style.CALLER) * 2.0, "de bluffer zet in, de kijker betaalt")

func test_personages_hebben_een_stijl_en_tafels_zijn_gemengd() -> void:
	for p in Appearance.presets():
		assert_true(Profiles.BY_PERSON.has(p.name), "%s heeft een vaste speelstijl" % p.name)
	for k in 20:
		var seen := {}
		for name in Profiles.cast(Appearance.bot_names(), _rng(k)).slice(0, 5):
			seen[Profiles.style_of(name, -1)] = true
		assert_eq(seen.size(), 5, "vijf bots, vijf stijlen")
	assert_eq(Profiles.cast(Appearance.bot_names(), _rng(3)), Profiles.cast(Appearance.bot_names(), _rng(3)), "zelfde seed, zelfde tafel")

func test_inzetten_zijn_rond_en_wisselend() -> void:
	var d := _table(["Malik", "Isa", "Victor", "Yara"], 12)
	var fracs := {}
	var odd := 0
	var count := [0]
	for n in 250:
		for s in d["table"].seats:
			s.stack = 1000
		d["table"].play_hand(func(h, i: int) -> Dictionary:
			var c: Dictionary = d["bots"][i].decide(h, i)
			if c["action"] in ["bet", "raise"]:
				count[0] += 1
				if c["amount"] % 5 != 0:
					count.append(c["amount"])
				if c["action"] == "bet":
					fracs[int(10.0 * c["amount"] / h.pot_total())] = true
			return c)
	odd = count.size() - 1
	assert_gt(count[0], 100)
	assert_eq(odd, 0, "inzetten zijn met gewone fiches te leggen")
	assert_gt(fracs.size(), 5, "verschillende groottes ten opzichte van de pot")

# ------------------------------------------------------------------ eerlijk en herhaalbaar

## Andermans kaarten en het kaartspel verwisselen mag niets aan een beslissing veranderen.
func test_bots_kijken_niet_in_andermans_kaarten() -> void:
	var d := _table(["Malik", "Bruno", "Isa", "Casper", "Yara"], 33)
	var r := _rng(5)
	var checked := [0, 0]
	for n in 60:
		for s in d["table"].seats:
			s.stack = 1000
		d["table"].play_hand(func(h, i: int) -> Dictionary:
			var bot = d["bots"][i]
			bot._remember(h)
			var state: int = bot.rng.state
			var c: Dictionary = bot.decide(h, i)
			var end: int = bot.rng.state
			var holes: Array = []
			for s in h.seats:
				holes.append(s.hole)
			var deck: Array = h.deck.cards
			for k in h.seats.size():
				if k != i:
					h.seats[k].hole = [-1, -1] if n % 2 == 0 else [r.randi_range(0, 51), r.randi_range(0, 51)]
			h.deck.cards = []
			bot._key = ""
			bot.rng.state = state
			var again: Dictionary = bot.decide(h, i)
			checked[0] += 1
			if again != c or bot.rng.state != end:
				checked[1] += 1
			for k in h.seats.size():
				h.seats[k].hole = holes[k]
			h.deck.cards = deck
			return c)
	assert_gt(checked[0], 300)
	assert_eq(checked[1], 0, "beslissing hangt alleen af van eigen kaarten en wat open ligt")

func test_zelfde_seed_zelfde_handen() -> void:
	var logs: Array = []
	for run in 2:
		var d := _table(["Malik", "Henri", "Dolores", "Kenji", "Elena", "Charlotte"], 77)
		var text := ""
		for n in 40:
			var hand = d["table"].play_hand(func(h, i: int) -> Dictionary: return d["bots"][i].decide(h, i))
			if hand == null:
				break
			text += str(hand.action_log, hand.board)
		logs.append(text.hash())
	assert_eq(logs[0], logs[1])

func test_beslissen_kost_geen_hapering() -> void:
	var d := _table(["Malik", "Henri", "Dolores", "Kenji", "Elena", "Charlotte"], 78)
	var times: Array = []
	for n in 60:
		for s in d["table"].seats:
			s.stack = 1000
		d["table"].play_hand(func(h, i: int) -> Dictionary:
			var t0 := Time.get_ticks_usec()
			var c: Dictionary = d["bots"][i].decide(h, i)
			if h.phase > 1:
				times.append(Time.get_ticks_usec() - t0)
			return c)
	times.sort()
	print("    na de flop: mediaan %.1f ms, 95%% %.1f ms" % [times[times.size() / 2] / 1000.0, times[times.size() * 95 / 100] / 1000.0])
	assert_gt(12000, times[times.size() / 2], "ruim binnen een beeldje (mediaan, ook op een drukke pc)")
