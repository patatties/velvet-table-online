extends "case_base.gd"
## Economie (P1): wat een hand oplevert, dagdoelen en mijlpalen, en dat het toekennen precies een keer per hand gebeurt,
## ook als een hand twee keer wordt gemeld. Een teruggegeven inzet is geen winst. Doelen belonen nooit roekeloos spelen.

const Card = preload("res://core/card.gd")
const PokerTable = preload("res://core/poker_table.gd")
const Evaluator = preload("res://core/hand_evaluator.gd")
const Winnings = preload("res://core/winnings.gd")
const TableMirror = preload("res://net/table_mirror.gd")
const Profile = preload("res://game/store/profile.gd")
const DiskWork = preload("res://game/store/disk_work.gd")
const Session = preload("res://game/session.gd")
const Rewards = preload("res://game/store/rewards.gd")
const Goals = preload("res://game/store/goals.gd")
const HandAwards = preload("res://game/store/hand_awards.gd")
const RewardToast = preload("res://game/store/reward_toast.gd")

const FILE := "user://test_econ_profile.cfg"
var _file := ProjectSettings.globalize_path(FILE)
var _env := OS.get_environment("VT_PROFILE_FILE")

## Een controller van mier: wat hand_awards.gd van een tafelcontroller nodig heeft.
class FakeCtrl extends Node:
	signal hand_finished(result: Dictionary)
	signal hand_started(hand)
	signal turn_started(seat: int, is_human: bool, seconds: float)
	signal turn_ended(seat: int)
	var table
	var human_seat := 0
	var hands_played := 0

func _begin() -> Profile:
	OS.set_environment("VT_PROFILE_FILE", _file)
	_wipe()
	return Profile.new(_file)

func _end() -> void:
	_wipe()
	OS.set_environment("VT_PROFILE_FILE", _env)

func _wipe() -> void:
	DiskWork.settle()          # de laatste hand kan nog geschreven worden
	for e in ["", ".bak", ".tmp", ".broken", ".bak.broken"]:
		if FileAccess.file_exists(_file + e):
			DirAccess.remove_absolute(_file + e)

func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 3
	return r

## Tafel met vaste kaarten; stoel 0 is de speler. holes: ["As Ah", ...], board: "2c 7d 9h Js 3c".
func _table(stacks: Array, holes: Array, board: String, button := -1) -> PokerTable:
	var t := PokerTable.new(_rng(), 5, 10)
	t.button = button
	for i in stacks.size():
		t.add_seat("S%d" % i, stacks[i])
	var hd := {}
	for i in holes.size():
		hd[i] = Card.parse(holes[i])
	assert_true(t.begin_hand({"holes": hd, "board": Card.parse(board)}) != null, "begin_hand")
	return t

func _ctrl(t: PokerTable, me := 0) -> FakeCtrl:
	var c := FakeCtrl.new()
	c.table = t
	c.human_seat = me
	c.hands_played = 1
	return c

func _result(t: PokerTable) -> Dictionary:
	var res: Dictionary = t.last_hand.result.duplicate()
	return res

func _line(lines: Array, reason: String) -> int:
	var s := 0
	for e in lines:
		if e["reason"] == reason:
			s += int(e["amount"])
	return s

# ------------------------------------------------------------------ bedragen

func test_bedragen_uit_het_plan() -> void:
	assert_eq(Rewards.total(Rewards.for_hand({"played": true})), 1, "alleen uitgespeeld")
	assert_eq(Rewards.total(Rewards.for_hand({"played": true, "showdown": true})), Rewards.PLAYED + Rewards.SHOWDOWN, "+ showdown")
	assert_eq(Rewards.total(Rewards.for_hand({"played": true, "won": 50})), 3, "+2 pot gewonnen")
	assert_eq(Rewards.total(Rewards.for_hand({"played": true, "showdown": true, "won": 50, "category": 1})), 4, "paar: geen bonus")
	var want := {4: 10, 5: 15, 6: 25, 7: 75, 8: 200}
	for cat in want:
		var l := Rewards.for_hand({"played": true, "showdown": true, "won": 50, "category": cat})
		assert_eq(_line(l, "strong_hand"), want[cat], "categorie %d" % cat)
		assert_eq(Rewards.total(l), 4 + want[cat])
	assert_eq(_line(Rewards.for_hand({"played": true, "won": 50, "knockouts": 2}), "knockout"), 2 * Rewards.KNOCKOUT, "per tegenstander")
	assert_eq(Rewards.total(Rewards.for_hand({"played": false, "won": 50, "showdown": true})), 0, "niet meegespeeld")
	assert_eq(Rewards.for_hand({}).size(), 0)

func test_dagbonus_alleen_bij_de_tiende_hand() -> void:
	for n in 14:
		var l := Rewards.for_hand({"played": true, "hand_of_day": n + 1})
		assert_eq(_line(l, "daily_hands"), 60 if n + 1 == 10 else 0, "hand %d van de dag" % (n + 1))

func test_verliezen_kost_niets_en_een_sterke_hand_telt_alleen_bij_winst() -> void:
	var lost := Rewards.for_hand({"played": true, "showdown": true, "won": 0, "category": 8, "knockouts": 3})
	assert_eq(Rewards.total(lost), Rewards.PLAYED + Rewards.SHOWDOWN, "verloren met een straatflush: alleen gespeeld + showdown")
	for e in lost:
		assert_true(int(e["amount"]) > 0)

# ------------------------------------------------------------------ uitkomst van een echte hand

func test_teruggegeven_inzet_is_geen_winst() -> void:
	# AA (100) wint tegen KK (300); KK krijgt 200 terug. Stoel 1 is de speler.
	var t := _table([100, 300], ["As Ah", "Ks Kh"], "2c 7d 9h Js 3c", 0)
	var h = t.last_hand
	assert_eq(h.current, 1)
	h.act(1, "allin")
	h.act(0, "call")
	var res := _result(t)
	var c := _ctrl(t, 1)
	var o: Dictionary = HandAwards.observe(c, res)
	assert_true(o["played"])
	assert_eq(o["won"], 0, "alleen de teruggave, geen winst")
	var l := Rewards.for_hand(o)
	assert_eq(Rewards.total(l), Rewards.PLAYED + Rewards.SHOWDOWN, "gespeeld + showdown, geen pot gewonnen")
	assert_eq(_line(l, "pot_won"), 0)
	c.free()
	# en de winnaar zelf krijgt wel de pot, en de tegenstander is uitgeschakeld? nee: KK houdt 200
	var c0 := _ctrl(t, 0)
	var o0: Dictionary = HandAwards.observe(c0, res)
	assert_eq(o0["won"], 200)
	assert_eq(o0["knockouts"], 0, "KK heeft nog chips")
	assert_eq(o0["category"], Evaluator.Category.PAIR)
	c0.free()

func test_straatflush_met_knock_out() -> void:
	# speler 0: 9s 8s met bord 7s 6s 5s: straatflush; de tegenstander gaat all-in en verliest zijn laatste chips
	var t := _table([100, 100], ["9s 8s", "Ac Ad"], "7s 6s 5s Kd 2c")
	var h = t.last_hand
	h.act(h.current, "allin")
	h.act(h.current, "call")
	assert_true(h.is_over())
	var c := _ctrl(t, 0)
	var o: Dictionary = HandAwards.observe(c, _result(t))
	assert_eq(o["category"], Evaluator.Category.STRAIGHT_FLUSH)
	assert_eq(o["knockouts"], 1)
	assert_true(o["showdown"])
	var l := Rewards.for_hand(o)
	assert_eq(Rewards.total(l), Rewards.PLAYED + Rewards.SHOWDOWN + 200 + Rewards.WON_POT + Rewards.KNOCKOUT)
	c.free()

func test_gefold_is_gespeeld_zonder_showdown() -> void:
	var t := _table([100, 100, 100], ["As Ah", "Ks Kh", "Qs Qh"], "2c 7d 9h Js 3c")
	var h = t.last_hand
	var me := 1
	while not h.is_over():
		var i: int = h.current
		h.act(i, "fold" if i == me else ("check" if h.legal_actions(i)["can_check"] else "fold"))
	var c := _ctrl(t, me)
	var o: Dictionary = HandAwards.observe(c, _result(t))
	assert_true(o["played"])
	assert_true(not o["showdown"])
	assert_eq(Rewards.total(Rewards.for_hand(o)), Rewards.PLAYED + (Rewards.WON_POT if o["won"] > 0 else 0))
	c.free()

func test_niet_meegedeeld_geeft_niets() -> void:
	var t := PokerTable.new(_rng(), 5, 10)
	t.add_seat("a", 100)
	t.add_seat("b", 100)
	t.add_seat("c", 0)
	t.begin_hand()
	var c := _ctrl(t, 2)
	var o: Dictionary = HandAwards.observe(c, t.last_hand.result if not t.last_hand.result.is_empty() else {"payouts": [0, 0, 0]})
	assert_true(not o["played"])
	assert_eq(Rewards.total(Rewards.for_hand(o)), 0)
	c.free()

func test_spiegeltafel_van_lan_geeft_dezelfde_uitkomst() -> void:
	# de client heeft een TableMirror met de eigen stoel op 0; hole en bord komen uit hand- en show-berichten
	var m := TableMirror.new()
	m.follow_me = true
	m.apply({"t": "state", "you": 1, "hand_no": 0, "active": false, "button": 0, "sb": 5, "bb": 10, "board": [], "hole": [],
		"current": -1, "cur_bet": 0, "last_raise": 10, "seats": [
			{"name": "A", "kind": "bot", "conn": true, "stack": 100, "bet": 0, "total": 0, "in_hand": false, "folded": false, "all_in": false},
			{"name": "Ik", "kind": "human", "conn": true, "stack": 100, "bet": 0, "total": 0, "in_hand": false, "folded": false, "all_in": false}]})
	m.apply({"t": "hand", "no": 7, "button": 0, "stacks": [100, 100], "in_hand": [1, 1], "names": ["A", "Ik"], "hole": Card.parse("9s 8s")})
	m.apply({"t": "act", "s": 0, "a": "allin", "n": 100})
	m.apply({"t": "act", "s": 1, "a": "call", "n": 100})
	m.apply({"t": "board", "ph": 4, "c": Card.parse("7s 6s 5s Kd 2c")})
	m.apply({"t": "show", "hands": [{"s": 0, "c": Card.parse("Ac Ad"), "d": ""}, {"s": 1, "c": Card.parse("9s 8s"), "d": ""}]})
	m.apply({"t": "result", "payouts": [0, 200], "stacks": [0, 200], "board": Card.parse("7s 6s 5s Kd 2c"), "showdown": true, "desc": ["", ""],
		"refund": [0, 0]})
	var c := FakeCtrl.new()
	c.table = m
	c.human_seat = 0
	c.hands_played = 7
	var res := {"payouts": m._rotate_from([0, 200]), "refunds": m._rotate_from([0, 0]), "showdown": true, "board": m.board.duplicate()}
	var o: Dictionary = HandAwards.observe(c, res)
	assert_true(o["played"])
	assert_eq(o["won"], 200)
	assert_eq(o["category"], Evaluator.Category.STRAIGHT_FLUSH)
	assert_eq(o["knockouts"], 1, "A zit zonder chips")
	assert_true(o["showdown"])
	assert_eq(Rewards.total(Rewards.for_hand(o)), Rewards.PLAYED + Rewards.SHOWDOWN + 200 + Rewards.WON_POT + Rewards.KNOCKOUT)
	c.free()

# ------------------------------------------------------------------ toekennen: precies een keer

func test_toekennen_precies_een_keer_per_hand() -> void:
	var p := _begin()
	var t := _table([100, 100], ["9s 8s", "Ac Ad"], "7s 6s 5s Kd 2c")
	var h = t.last_hand
	h.act(h.current, "allin")
	h.act(h.current, "call")
	var c := _ctrl(t, 0)
	var a := HandAwards.attach(c, p)
	var seen: Array = []
	a.awarded.connect(func(lines, total, hand): seen.append([total, hand]))
	var res := _result(t)
	var before := p.balance()
	c.hand_finished.emit(res)
	var first := p.balance() - before
	assert_eq(first, seen[0][0], "de melding noemt precies wat erbij kwam")
	assert_true(first >= Rewards.PLAYED + Rewards.SHOWDOWN + 200 + Rewards.WON_POT + Rewards.KNOCKOUT, "minstens de hand zelf")
	c.hand_finished.emit(res)         # dezelfde hand nog een keer (opnieuw verbinden)
	c.hand_finished.emit(res)
	assert_eq(seen.size(), 1, "een melding")
	assert_eq(p.balance() - before, first, "niets erbij bij herhaling")
	c.hands_played = 2                # de volgende hand telt weer
	c.hand_finished.emit(res)
	assert_eq(seen.size(), 2)
	c.free()
	_end()

func test_toekennen_telt_niet_in_testmodus_zonder_profielbestand() -> void:
	var p := _begin()
	OS.set_environment("VT_PROFILE_FILE", "")
	var was_test: bool = Session.test_mode
	Session.test_mode = true
	var t := _table([100, 100], ["9s 8s", "Ac Ad"], "7s 6s 5s Kd 2c")
	var h = t.last_hand
	h.act(h.current, "allin")
	h.act(h.current, "call")
	var c := _ctrl(t, 0)
	var a := HandAwards.attach(c, p)
	var before := p.balance()
	c.hand_finished.emit(_result(t))
	Session.test_mode = was_test
	assert_eq(p.balance(), before, "testmodus verdient niets")
	assert_eq(p.stat("lt_hands", 0), 0, "ook geen tellers")
	c.free()
	_end()

func test_afgebroken_hand_geeft_niets() -> void:
	var p := _begin()
	var t := _table([100, 100], ["9s 8s", "Ac Ad"], "7s 6s 5s Kd 2c")
	var c := _ctrl(t, 0)
	HandAwards.attach(c, p)
	var before := p.balance()
	# de hand wordt nooit afgemaakt (menu, nieuw spel): er komt geen hand_finished, dus ook geen Laurels
	c.free()
	assert_eq(p.balance(), before)
	_end()

# ------------------------------------------------------------------ doelen

func test_dagdoelen_vast_per_dag_en_genoeg_keuze() -> void:
	assert_gt(Goals.DAILY.size(), 14, "minstens 15 doelen")
	var seen := {}
	var by_day := {}
	for d in 120:
		var day := "2027-%02d-%02d" % [1 + d / 28, 1 + d % 28]
		var a: Array = Goals.for_day(day)
		var b: Array = Goals.for_day(day)
		assert_eq(a.size(), 3, "drie doelen op " + day)
		assert_eq(a, b, "zelfde dag, zelfde doelen")
		var counters := {}
		for g in a:
			counters[g["counter"]] = true
			seen[g["id"]] = true
		assert_eq(counters.size(), 3, "drie verschillende soorten op " + day)
		by_day[day] = a
	assert_eq(seen.size(), Goals.DAILY.size(), "binnen vier maanden komt elk doel een keer voorbij")
	var distinct := {}
	for day in by_day:
		distinct[str(by_day[day].map(func(g): return g["id"]))] = true
	assert_gt(distinct.size(), 30, "de dagen verschillen")

func test_doelen_belonen_geen_roekeloos_spel() -> void:
	# elke teller komt uit gedeelde kaarten, uitgespeelde handen of uitkomsten; niets uit acties als inzetten of folden
	for g in Goals.DAILY:
		assert_true(Goals.COUNTERS.has(g["counter"]), g["id"])
	for bad in ["fold", "raise", "allin", "bet", "bluff", "folds", "raises"]:
		assert_true(not Goals.COUNTERS.has(bad))
	assert_eq(Goals.REWARD, 50)
	# een hand waarin je meteen foldt (gespeeld, niet gewonnen, geen showdown) telt voor niets behalve gespeeld en je kaarten
	var f := Goals.facts({"played": true, "won": 0, "showdown": false, "hole": Card.parse("As Ah"), "button": false})
	for k in f:
		assert_true(k in ["played", "pair", "suited", "ace", "broadway", "button"], "teller " + k)
	# een all-in zonder winst geeft niets extra's
	var all_in_loss := Goals.facts({"played": true, "won": 0, "showdown": true, "category": 1, "hole": Card.parse("7c 2d")})
	assert_true(not all_in_loss.has("won") and not all_in_loss.has("sd_won") and not all_in_loss.has("strong"))

func test_doel_een_keer_uitbetalen_en_volgende_dag_opnieuw() -> void:
	var p := _begin()
	var day := "2027-03-01"
	var goals: Array = Goals.for_day(day)
	var guard := 0
	var paid := 0
	var done := {}
	# speel gewone gewonnen handen met een paar in de hand tot alle drie de doelen klaar zijn
	while done.size() < 3 and guard < 80:
		guard += 1
		var o := {"played": true, "won": 40, "showdown": true, "category": 2, "hole": Card.parse("As Ah"), "knockouts": 1, "button": true}
		var r := Goals.record(p, o, day)
		for e in r["lines"]:
			if e["reason"] == "goal":
				assert_true(not done.has(e["text"]), "elk doel een keer: " + e["text"])
				done[e["text"]] = true
				paid += e["amount"]
	assert_eq(done.size(), 3, "alle drie behaald")
	assert_eq(paid, 150)
	# verder spelen betaalt die doelen niet nog eens
	var again := Goals.record(p, {"played": true, "won": 40, "showdown": true, "category": 2, "hole": Card.parse("As Ah")}, day)
	for e in again["lines"]:
		assert_true(e["reason"] != "goal", "geen tweede uitbetaling")
	for s in Goals.state(p, day):
		assert_true(s["done"], s["text"])
	# volgende dag: tellers terug, weer drie te halen
	var next_day := "2027-03-02"
	for s in Goals.state(p, next_day):
		assert_true(not s["done"] and s["progress"] == 0, "nieuwe dag begint leeg: " + s["text"])
	var got := 0
	for k in 80:
		var r2 := Goals.record(p, {"played": true, "won": 40, "showdown": true, "category": 2, "hole": Card.parse("As Ah"), "knockouts": 1, "button": true}, next_day)
		for e in r2["lines"]:
			if e["reason"] == "goal":
				got += 1
	assert_eq(got, 3, "ook de volgende dag precies drie")
	_end()

func test_mijlpalen_een_keer_en_binnen_de_grenzen() -> void:
	for m in Goals.MILESTONES:
		assert_true(m["reward"] >= 100 and m["reward"] <= 1000, m["id"])
	var p := _begin()
	var total := 0
	var hit := {}
	for n in 130:
		var r := Goals.record(p, {"played": true, "won": 0}, "2027-04-%02d" % (1 + n / 50))
		for e in r["lines"]:
			if e["reason"] == "milestone":
				assert_true(not hit.has(e["text"] + str(e["amount"])), "mijlpaal een keer")
				hit[e["text"] + str(e["amount"])] = true
				total += e["amount"]
	# 130 handen over 3 dagen: hands_25 (100) en hands_100 (150) en days_3 (150)
	assert_eq(total, 100 + 150 + 150)
	assert_eq(p.stat("lt_hands", 0), 130)
	assert_eq(p.stat("lt_days", 0), 3)
	_end()

func test_voortgang_blijft_bewaard_in_het_profiel() -> void:
	var p := _begin()
	var day := Goals.today()
	Goals.record(p, {"played": true, "won": 10, "showdown": true, "category": 1, "hole": Card.parse("As Kd")}, day)
	var q := Profile.new(_file)
	assert_eq(Goals.counter(q, "played", day), 1)
	assert_eq(Goals.counter(q, "won", day), 1)
	assert_eq(q.stat("lt_hands", 0), 1)
	_end()

func test_dagbonus_tiende_hand_via_awarder() -> void:
	var p := _begin()
	var day := Goals.today()
	var t := _table([100, 100], ["9s 8s", "Ac Ad"], "7s 6s 5s Kd 2c")
	var h = t.last_hand
	h.act(h.current, "fold")        # de speler (of de ander) foldt: kleine hand, we kijken alleen naar de dagbonus
	var c := _ctrl(t, 0)
	var a := HandAwards.attach(c, p)
	var bonus := [0]
	a.awarded.connect(func(lines, _total, hand):
		for e in lines:
			if e["reason"] == "daily_hands":
				bonus[0] += int(e["amount"]))
	var res := _result(t)
	for n in 12:
		c.hands_played = n + 1
		c.hand_finished.emit(res)
	assert_eq(bonus[0], 60, "een keer, bij de tiende hand van de dag")
	assert_eq(Goals.counter(p, "played", day), 12)
	c.free()
	_end()

# ------------------------------------------------------------------ melding (zonder boom: alleen de keuze van de regels)

func test_melding_kiest_belangrijkste_regels() -> void:
	var lines: Array = [
		{"reason": "hand_played", "amount": 2, "text": "Hand played"},
		{"reason": "showdown", "amount": 2, "text": "Showdown"},
		{"reason": "pot_won", "amount": 4, "text": "Pot won"},
		{"reason": "strong_hand", "amount": 25, "text": "Full house"},
		{"reason": "knockout", "amount": 20, "text": "Knockout"},
		{"reason": "goal", "amount": 50, "text": "Win 3 pots"},
		{"reason": "milestone", "amount": 100, "text": "Play 25 hands"}]
	var p: Array = RewardToast.pick(lines)
	assert_eq(p.size(), RewardToast.MAX_LINES)
	assert_eq(p[0]["reason"], "milestone")
	assert_eq(p[1]["reason"], "goal")
	assert_eq(p[RewardToast.MAX_LINES - 1]["reason"], "more", "de rest is samengevoegd")
	var shown := 0
	for e in p:
		shown += int(e["amount"])
	assert_eq(shown, 2 + 2 + 4 + 25 + 20 + 50 + 100, "niets valt weg uit het totaal")
	assert_eq(RewardToast.pick(lines.slice(0, 3)).size(), 3)
