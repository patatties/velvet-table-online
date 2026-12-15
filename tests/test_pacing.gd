extends "case_base.gd"
## Tempo aan tafel (core/pacing.gd): denktijd van bots, pauzes na handelingen, Game speed; en de actielabels.

const Pacing = preload("res://core/pacing.gd")
const LogText = preload("res://game/log_text.gd")
const Settings = preload("res://game/settings.gd")

func _lg(to_call: int, can_check: bool) -> Dictionary:
	return {"to_call": to_call, "call_amount": to_call, "can_check": can_check, "can_call": to_call > 0, "can_raise": true,
		"kind": "bet" if can_check else "raise", "min_raise_to": 20, "max_raise_to": 1000}

func _avg(choice: Dictionary, lg: Dictionary, pot: int, stack: int, style: int, speed: int, n := 400) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lo := INF
	var hi := 0.0
	var sum := 0.0
	for k in n:
		var t := Pacing.think_time(choice, lg, pot, stack, 10, style, rng, speed)
		lo = minf(lo, t)
		hi = maxf(hi, t)
		sum += t
	return [sum / n, lo, hi]

func test_zwaarte_van_beslissingen() -> void:
	assert_eq(Pacing.weight({"action": "check"}, _lg(0, true), 30, 1000, 10), 0, "check = makkelijk")
	assert_eq(Pacing.weight({"action": "fold"}, _lg(10, false), 15, 1000, 10), 0, "fold tegen de blind = makkelijk")
	assert_eq(Pacing.weight({"action": "fold"}, _lg(300, false), 200, 1000, 10), 1, "fold tegen een grote inzet = nadenken")
	assert_eq(Pacing.weight({"action": "call"}, _lg(10, false), 30, 1000, 10), 0, "kleine call")
	assert_eq(Pacing.weight({"action": "call"}, _lg(60, false), 200, 1000, 10), 1, "flinke call")
	assert_eq(Pacing.weight({"action": "call"}, _lg(400, false), 300, 1000, 10), 2, "call van een groot deel van de stack")
	assert_eq(Pacing.weight({"action": "raise", "amount": 60}, _lg(20, false), 100, 1000, 10), 1, "gewone raise")
	assert_eq(Pacing.weight({"action": "raise", "amount": 600}, _lg(20, false), 100, 1000, 10), 2, "grote raise")
	assert_eq(Pacing.weight({"action": "allin"}, _lg(20, false), 100, 1000, 10), 2, "all-in = groot")

func test_denktijd_menselijk() -> void:
	var easy := _avg({"action": "check"}, _lg(0, true), 30, 1000, -1, Pacing.Speed.NORMAL)
	var mid := _avg({"action": "raise", "amount": 60}, _lg(20, false), 100, 1000, -1, Pacing.Speed.NORMAL)
	var big := _avg({"action": "allin"}, _lg(20, false), 100, 1000, -1, Pacing.Speed.NORMAL)
	assert_true(easy[1] >= 0.5 and easy[0] > 0.7 and easy[0] < 1.3, "check: ~0,6-1,2 s (gem. %.2f, min %.2f)" % [easy[0], easy[1]])
	assert_true(mid[0] > easy[0] + 0.8, "raise duurt langer dan check (%.2f vs %.2f)" % [mid[0], easy[0]])
	assert_true(big[0] > mid[0] and big[0] > 3.0 and big[0] < 6.5, "grote beslissing 2,5-6 s (gem. %.2f)" % big[0])
	assert_true(big[2] > 6.0, "af en toe tanken (max %.2f)" % big[2])
	assert_true(big[2] <= Pacing.TANK_MAX + 0.001, "nooit langer dan %.1f s" % Pacing.TANK_MAX)
	assert_true(easy[2] < 1.6, "een makkelijke beslissing wordt nooit een tank (max %.2f)" % easy[2])

func test_temperament() -> void:
	var c := {"action": "call"}
	var lg := _lg(60, false)
	var cautious := _avg(c, lg, 200, 1000, 0, Pacing.Speed.NORMAL)
	var aggressive := _avg(c, lg, 200, 1000, 1, Pacing.Speed.NORMAL)
	var wild := _avg(c, lg, 200, 1000, 2, Pacing.Speed.NORMAL)
	assert_true(cautious[0] > aggressive[0], "voorzichtig denkt langer dan agressief (%.2f vs %.2f)" % [cautious[0], aggressive[0]])
	assert_true(wild[2] - wild[1] > aggressive[2] - aggressive[1], "onvoorspelbaar wisselt meer")

func test_game_speed() -> void:
	var c := {"action": "raise", "amount": 60}
	var lg := _lg(20, false)
	var fast := _avg(c, lg, 100, 1000, -1, Pacing.Speed.FAST)
	var normal := _avg(c, lg, 100, 1000, -1, Pacing.Speed.NORMAL)
	var relaxed := _avg(c, lg, 100, 1000, -1, Pacing.Speed.RELAXED)
	assert_true(fast[0] < normal[0] and normal[0] < relaxed[0], "snel < normaal < rustig (%.2f %.2f %.2f)" % [fast[0], normal[0], relaxed[0]])
	for k in ["fold", "check", "call", "bet", "raise", "allin"]:
		assert_true(Pacing.action_pause(k, Pacing.Speed.FAST) < Pacing.action_pause(k, Pacing.Speed.RELAXED), "pauze %s volgt Game speed" % k)
		assert_true(Pacing.action_pause(k, Pacing.Speed.FAST) >= 0.4, "%s: ook snel blijft het label even staan" % k)
	assert_true(Pacing.action_pause("raise") > Pacing.action_pause("check"), "na een raise iets langer stilstaan")
	assert_true(Pacing.action_pause("post_bb") < Pacing.action_pause("check"), "blinds gaan snel")
	assert_true(Pacing.board_pause(3) > Pacing.board_pause(1), "flop langer dan turn")
	assert_true(Pacing.settle_cap(true) <= 2.0 and Pacing.settle_cap(false) <= 2.0, "hooguit ~2 s extra wachten op stem en dealer: de volgende speler start al terwijl de dealer uitpraat")
	# Settings.tempo_index = Pacing.Speed (0 snel, 1 normaal, 2 rustig): bestaande settings.cfg blijft geldig
	assert_eq(Pacing.Speed.FAST, 0, "tempo 0 = snel")
	assert_eq(Pacing.Speed.RELAXED, 2, "tempo 2 = rustig")
	var names: Array = preload("res://scenes/main.gd").tempo_names()
	assert_eq(names.size(), 3, "drie standen")
	assert_eq(names[0], "Relaxed", "weergave: Relaxed / Normal / Fast")
	assert_eq(names[2], "Fast", "weergave: Relaxed / Normal / Fast")

func test_vaste_seed_zelfde_beslissingen() -> void:
	# de denktijd gebruikt een eigen rng: beslissingen van bots blijven met een vaste seed gelijk
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var a := Pacing.think_time({"action": "check"}, _lg(0, true), 30, 1000, 10, 0, rng)
	rng.seed = 1
	var b := Pacing.think_time({"action": "check"}, _lg(0, true), 30, 1000, 10, 0, rng)
	assert_eq(a, b, "zelfde rng-toestand = zelfde denktijd")

func test_actielabels() -> void:
	assert_eq(LogText.label("call", 20, 0), "Call 20", "call met bedrag")
	assert_eq(LogText.label("raise", 60, 80), "Raise to 80", "raise to")
	assert_eq(LogText.label("bet", 40, 40), "Bet 40", "bet")
	assert_eq(LogText.label("check", 0, 0), "Check", "check")
	assert_eq(LogText.label("fold", 0, 0), "Fold", "fold")
	assert_eq(LogText.label("allin", 950, 950), "All-in", "all-in")
	assert_eq(LogText.label("raise", 1000, 12500), "Raise to 12,500", "duizendtallen")
	assert_eq(LogText.label("post_bb", 10, 0), "Big blind 10", "big blind")
	assert_eq(LogText.label("onbekend", 0, 0), "", "onbekend: geen label")

func test_mens_nooit_blokkeren() -> void:
	for k in ["fold", "check", "call", "bet", "raise", "allin"]:
		assert_true(Pacing.human_next_pause(k) < 0.5, "%s, daarna de mens: hooguit een flits (%.2f s)" % [k, Pacing.human_next_pause(k)])
		assert_true(Pacing.human_next_pause(k) < Pacing.action_pause(k, Pacing.Speed.FAST), "%s: sneller dan tussen bots, ook op Fast" % k)
	for n in [3, 1]:
		assert_true(Pacing.human_board_pause(n) < Pacing.board_pause(n, Pacing.Speed.FAST), "bord (%d), daarna de mens: niet wachten op de dealer" % n)
		assert_true(Pacing.human_board_pause(n) > 0.0, "de kaarten zie je wel even landen")

func test_na_eigen_fold() -> void:
	assert_eq(Pacing.view_mult(Pacing.AfterFold.WATCH, false), 1.0, "niet gefold: gewoon tempo")
	assert_eq(Pacing.view_mult(Pacing.AfterFold.FAST_FORWARD, false), 1.0, "niet gefold: ook met fast-forward gewoon tempo")
	assert_eq(Pacing.view_mult(Pacing.AfterFold.WATCH, true), 1.0, "Watch: rest van de hand gewoon kijken")
	assert_eq(Pacing.view_mult(Pacing.AfterFold.FAST_FORWARD, true), Pacing.FF_SPEED, "Fast-forward")
	assert_eq(Pacing.view_mult(Pacing.AfterFold.SKIP, true), Pacing.SKIP_SPEED, "Skip")
	assert_eq(Pacing.view_mult(Pacing.AfterFold.WATCH, true, true), Pacing.SKIP_SPEED, "knop 'Skip to next hand' werkt in elke stand")
	assert_eq(Pacing.view_mult(Pacing.AfterFold.SKIP, false, true), 1.0, "skip zonder fold doet niets")
	assert_true(Pacing.FF_SPEED >= 2.0 and Pacing.FF_SPEED <= 3.0, "fast-forward 2-3x")
	assert_eq(Settings.after_fold_names().size(), 3, "drie standen in Settings")
	assert_eq(Settings.after_fold_names()[0], "Watch", "Watch / Fast-forward / Skip to next hand")
	assert_eq(Pacing.AfterFold.FAST_FORWARD, 1, "volgorde = Settings.after_fold")

func test_check_na_check_vlotter() -> void:
	var log_a := [{"t": "post_sb"}, {"t": "post_bb"}, {"t": "call"}, {"t": "check"}, {"t": "street"}, {"t": "check"}, {"t": "check"}]
	assert_eq(Pacing.checks_this_street(log_a), 2, "alleen checks sinds de laatste bordkaarten")
	assert_eq(Pacing.checks_this_street([{"t": "street"}]), 0, "nieuwe ronde: nog geen checks")
	var rng := RandomNumberGenerator.new()
	var c := {"action": "check"}
	var lg := _lg(0, true)
	var first := 0.0
	var later := 0.0
	rng.seed = 3
	for k in 300:
		first += Pacing.think_time(c, lg, 30, 1000, 10, -1, rng, Pacing.Speed.NORMAL, 0)
	rng.seed = 3
	for k in 300:
		later += Pacing.think_time(c, lg, 30, 1000, 10, -1, rng, Pacing.Speed.NORMAL, 2)
	assert_true(later < first * 0.8, "check na check sneller (%.2f vs %.2f gem.)" % [later / 300.0, first / 300.0])
	rng.seed = 3
	var r1 := Pacing.think_time({"action": "raise", "amount": 60}, _lg(20, false), 100, 1000, 10, -1, rng, Pacing.Speed.NORMAL, 0)
	rng.seed = 3
	var r2 := Pacing.think_time({"action": "raise", "amount": 60}, _lg(20, false), 100, 1000, 10, -1, rng, Pacing.Speed.NORMAL, 3)
	assert_eq(r1, r2, "een raise na checks blijft even lang nadenken")

# ---------------------------------------------------------------- tempo2: simpele beslissingen kort, grote lang

func test_tempo2_simpele_beslissingen_kort() -> void:
	# preflop-fold, check zonder inzet, kleine call: ~0,6-1,2 s op Normal; nooit een tank
	var folds := _avg({"action": "fold"}, _lg(10, false), 15, 1000, -1, Pacing.Speed.NORMAL, 600)
	var checks := _avg({"action": "check"}, _lg(0, true), 30, 1000, -1, Pacing.Speed.NORMAL, 600)
	var calls := _avg({"action": "call"}, _lg(10, false), 30, 1000, -1, Pacing.Speed.NORMAL, 600)
	for e in [["fold", folds], ["check", checks], ["call", calls]]:
		var r: Array = e[1]
		assert_true(r[1] >= Pacing.MIN_THINK - 0.001, "%s: nooit korter dan %.1f s (min %.2f)" % [e[0], Pacing.MIN_THINK, r[1]])
		assert_true(r[0] >= 0.75 and r[0] <= 1.2, "%s: gemiddeld ~0,8-1,2 s (gem. %.2f)" % [e[0], r[0]])
		assert_true(r[2] <= 1.2 * 1.35 + 0.001, "%s: nooit een tank (max %.2f)" % [e[0], r[2]])
	var big := _avg({"action": "allin"}, _lg(20, false), 100, 1000, -1, Pacing.Speed.NORMAL, 600)
	assert_true(big[0] > 3.0 and big[0] > 2.5 * checks[0], "een grote beslissing blijft lang (%.2f vs %.2f)" % [big[0], checks[0]])

func test_tempo2_stilstand_per_handeling_blijft() -> void:
	# de korte stilstand (label lezen, gebaar) blijft: zo zie je wie wat doet
	for k in ["fold", "check", "call", "bet", "raise", "allin"]:
		assert_true(Pacing.action_pause(k) >= 0.6, "%s: minstens 0,6 s stilstand" % k)

func test_tempo2_gewone_hand_onder_de_30_s() -> void:
	# Schatting van een gewone 6-handed hand op Normal: preflop 6 handelingen (mix fold/call/check), 3 straten met ~3
	# checks, 3 bordkaart-pauzes. Per handeling: stilstand + denktijd (de stem loopt gelijk op, zie _await_presentation).
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var total := 0.0
	var runs := 200
	for n in runs:
		var t := 1.1                                      # blinds + delen
		for k in 4:                                       # preflop: 4 simpele beslissingen
			t += Pacing.action_pause("fold") + Pacing.think_time({"action": "fold"}, _lg(10, false), 15, 1000, 10, -1, rng)
		for k in 2:                                       # en 2 callers
			t += Pacing.action_pause("call") + Pacing.think_time({"action": "call"}, _lg(10, false), 30, 1000, 10, -1, rng)
		for s in 3:                                       # flop, turn, river
			t += Pacing.board_pause(3 if s == 0 else 1) + 0.8
			for k in 3:
				t += Pacing.action_pause("check") + Pacing.think_time({"action": "check"}, _lg(0, true), 40, 1000, 10, -1, rng, Pacing.Speed.NORMAL, k)
		total += t
	var avg := total / runs
	assert_true(avg <= 30.0, "gewone hand (6 handelingen preflop, 3x3 checks) <= 30 s (gem. %.1f)" % avg)
