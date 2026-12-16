extends "case_base.gd"
## Het belang van een pot (core/stakes.gd) en wat dat met het tempo doet: kleine all-ins kort, grote met alle tijd.

const Stakes = preload("res://core/stakes.gd")
const Runout = preload("res://core/runout.gd")
const Showdown = preload("res://core/showdown.gd")
const BigMoment = preload("res://core/big_moment.gd")
const Pacing = preload("res://core/pacing.gd")
const Seat = preload("res://core/seat.gd")

## [[ingezet, over, gepast], ...]
func _seats(list: Array) -> Array:
	var out: Array = []
	for k in list.size():
		var s := Seat.new(k, "S%d" % k, list[k][1])
		s.in_hand = true
		s.total = list[k][0]
		s.folded = list[k].size() > 2
		out.append(s)
	return out

func test_kleine_pot_is_klein_ook_met_een_uitvaller() -> void:
	assert_eq(Stakes.of(_seats([[10, 990], [10, 0], [5, 900, true]]), 10, [0]), 0.0, "3 bb, jij betaalt, een bot kan eruit")
	assert_eq(Stakes.of(_seats([[10, 990, true], [70, 0], [70, 500]]), 10, [0]), 0.0, "15 bb tussen twee bots")

func test_grote_pot_en_eigen_deelname() -> void:
	assert_eq(Stakes.of(_seats([[0, 1000, true], [200, 300], [200, 0]]), 10, [0]), 1.0, "40 bb tussen bots")
	var bots := Stakes.of(_seats([[0, 1000, true], [125, 300], [125, 300]]), 10, [0])
	var me := Stakes.of(_seats([[125, 300], [125, 300], [0, 1000, true]]), 10, [0])
	assert_gt(me, bots, "doe je zelf mee, dan telt dezelfde pot zwaarder")

func test_zelf_uitvallen_is_nooit_klein() -> void:
	var s := Stakes.of(_seats([[90, 0], [90, 800]]), 10, [0])
	assert_true(Runout.waits_for_dealer(s), "18 bb en jij kunt eruit: het rustige bord (%.2f)" % s)

func test_zelf_uitvallen_om_een_restje() -> void:
	var s := Stakes.of(_seats([[30, 0], [30, 800]]), 10, [0])
	assert_eq(s, Stakes.HUMAN_OUT)
	var m := {"big": false, "busts": [0], "loser": 0, "size": 0.0}
	var total := func(x: float): return _runout(2, x) + maxf(Pacing.hand_gap(3.0, true, x, false), BigMoment.estimate(m, true, x))
	var t: float = total.call(s)
	assert_true(t > total.call(0.0) + 1.0, "meer adem dan bij een bot (%.1f s)" % t)
	assert_true(t < 14.0 and t < total.call(0.6) - 5.0, "maar geen halve minuut (%.1f s)" % t)

func test_overschot_telt_niet() -> void:
	# stoel 1 schuift 1000, stoel 2 gaat mee met zijn laatste 30: er staat 6 bb op het spel
	assert_eq(Stakes.of(_seats([[0, 1000, true], [1000, 0], [30, 0]]), 10, [0]), 0.0)
	# maar zolang jij nog mag callen gaat het om alles
	assert_eq(Stakes.of(_seats([[10, 990], [1000, 0], [30, 0]]), 10, [0]), 1.0)

func test_uitbetaling_verandert_het_belang_niet() -> void:
	var before := Stakes.of(_seats([[200, 300], [200, 0]]), 10, [])
	assert_eq(Stakes.of(_seats([[200, 300], [200, 400]]), 10, [], [0, 400]), before, "de winnaar kreeg zijn pot al")

## Van de laatste inzet tot de volgende hand, zoals de controllers het optellen (zonder de bots die nog moeten handelen).
func _runout(hands: int, s: float) -> float:
	var t := Runout.ALLIN_HOLD * Runout.soften(s) + Pacing.action_pause("call") + 0.45
	t += (Showdown.duration(hands) + 0.3) * Showdown.rate(s) + Runout.OPEN_PAUSE * Runout.soften(s)
	for ph in [2, 3, 4]:
		var n := 3 if ph == 2 else 1
		t += Runout.breath(ph, s) + (Pacing.board_settle_estimate(n) if Runout.waits_for_dealer(s) else Runout.street_secs(n))
	return t + Runout.RIVER_HOLD * Runout.soften(s)

func test_kleine_runout_hooguit_tien_seconden() -> void:
	var m := {"big": false, "busts": [1], "loser": 1, "size": 0.0}
	assert_true(BigMoment.is_brief(m, 0.0))
	var small := _runout(2, 0.0) + maxf(Pacing.hand_gap(3.0, true, 0.0, false), BigMoment.estimate(m, true, 0.0))
	assert_true(small <= 10.0, "klein, met uitvaller: %.1f s" % small)
	assert_gt(_runout(2, 1.0), 13.0, "groot houdt zijn spanning")
	assert_eq(Runout.breath(4, 1.0), Runout.breath(4), "groot = zoals het was")
	assert_eq(Showdown.duration(3, 1.0), Showdown.duration(3))

func test_uitschakeling_in_een_grote_pot_houdt_zijn_shots() -> void:
	var m := {"big": false, "busts": [1], "loser": 1, "size": 0.0}
	assert_true(not BigMoment.is_brief(m, 1.0))
	assert_true(not BigMoment.is_brief({"big": true, "busts": [1]}, 0.0))
	assert_gt(BigMoment.estimate(m, true), BigMoment.estimate(m, true, 0.0))

func test_pauze_tussen_handen() -> void:
	var me_in := Pacing.hand_gap(3.0, false, 0.0, false)
	var me_out := Pacing.hand_gap(3.0, false, 0.0, true)
	assert_true(me_out < me_in, "zelf gepast: sneller door (%.1f tegen %.1f)" % [me_out, me_in])
	assert_true(me_in < 3.0 and me_in >= 2.0, "de uitslag blijft te lezen")
	assert_eq(Pacing.hand_gap(3.0, true, 1.0, false), 3.0, "grote showdown: zoals het was")

func test_bedenktijd_past_bij_het_bedrag() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var lg := {"to_call": 30, "call_amount": 30, "can_check": false}
	var longest := 0.0
	for k in 2000:
		longest = maxf(longest, Pacing.think_time({"action": "allin"}, lg, 45, 30, 10, k % 6, rng))
		longest = maxf(longest, Pacing.think_time({"action": "call"}, lg, 45, 60, 10, k % 6, rng))
	assert_true(longest < 3.5, "30 fiches: nooit lang (max %.1f s)" % longest)
	var sum := 0.0
	for k in 500:
		sum += Pacing.think_time({"action": "call"}, {"to_call": 600, "call_amount": 600}, 900, 900, 10, -1, rng)
	assert_gt(sum / 500.0, 3.0, "om 60 bb denkt hij wel na")
