extends SceneTree
## Meet hoe de bots pokeren, zonder venster en zonder tafelscene:
##   godot --headless --path . --script tools/bot_sim.gd -- [opties]
##   --hands N     aantal handen per onderdeel (standaard 3000)
##   --seed N      startwaarde (standaard 1)
##   --mode M      stats (stijl en waarmee grote inzetten worden gecalld), exploit (bluffen en blind all-in), show (handen uitschrijven)
##   --players N   spelers aan tafel (standaard 6)
##   --bot PAD     ander botscript om mee te vergelijken (zelfde decide-functie)

const Card = preload("res://core/card.gd")
const Table = preload("res://core/poker_table.gd")
const Profiles = preload("res://core/bot_profiles.gd")
const Ev = preload("res://core/bot_eval.gd")
const Pacing = preload("res://core/pacing.gd")

const MADE := ["niets", "alleen aas", "gatdraw", "draw", "paar", "twee paar+"]

var hands := 3000
var seed_value := 1
var players := 6
var bot_path := "res://core/bot.gd"
var Bot
var old_bot := false
var usec: Array = []
var usec_street := [[], [], [], [], []]

func _initialize() -> void:
	var mode := "stats"
	var a := OS.get_cmdline_user_args()
	for i in a.size() - 1:
		match a[i]:
			"--hands": hands = int(a[i + 1])
			"--seed": seed_value = int(a[i + 1])
			"--players": players = int(a[i + 1])
			"--mode": mode = a[i + 1]
			"--bot": bot_path = a[i + 1]
	Ev.init_tables()
	Bot = load(bot_path)
	old_bot = bot_path != "res://core/bot.gd"
	match mode:
		"stats": _stats()
		"exploit": _exploit()
		"show": _show()
	quit(0)

func _rng(v: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = v
	return r

## Namen aan tafel voor een sessie (altijd verschillende stijlen); het oude script kent alleen drie stijlen.
func _cast(n: int, r: RandomNumberGenerator) -> Array:
	return Profiles.cast(Profiles.BY_PERSON.keys(), r).slice(0, n)

func _bot(i: int, name: String, s: int):
	return Bot.new(i % 3, _rng(s)) if old_bot else Bot.new(i % 3, _rng(s), name)

func _label(bot) -> String:
	return ["voorzichtig", "agressief", "onvoorspelbaar"][bot.style] if old_bot else Profiles.NAMES[bot.style]

## Wat heeft iemand in handen (na de flop): index in MADE.
static func made(hole: Array, board: Array) -> int:
	var b := Ev.base(board)
	var mine := Ev.score(b, hole[0], hole[1])
	if Ev.own_hand(mine, Ev.score_board(b)):
		return 4 if mine >> 20 == 1 else 5
	if Ev.score_board(b) >> 20 >= 4:
		return 4                  # bord speelt zelf een straat of beter: delen
	if board.size() < 5:
		var d := Ev.draw_kind(b, hole[0], hole[1])
		if d > 0:
			return 1 + d
	return 1 if hole[0] % 13 == 12 or hole[1] % 13 == 12 else 0

func _timed(bot, hand, i: int) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var c: Dictionary = bot.decide(hand, i)
	var t := Time.get_ticks_usec() - t0
	usec.append(t)
	usec_street[clampi(hand.phase, 0, 4)].append(t)
	return c

func _print_time() -> void:
	for k in range(1, 5):
		var l: Array = usec_street[k]
		if l.is_empty():
			continue
		l.sort()
		print("  tijd %-8s mediaan %.2f ms, 95%% %.2f, 99%% %.2f, max %.2f (%d beslissingen)" % [["", "preflop", "flop", "turn", "river"][k],
			l[l.size() / 2] / 1000.0, l[l.size() * 95 / 100] / 1000.0, l[l.size() * 99 / 100] / 1000.0, l[-1] / 1000.0, l.size()])

# ------------------------------------------------------------------ stijl

func _stats() -> void:
	var st := {}          # stijl -> tellers
	var who := {}         # personage -> tellers
	var calls := {}       # soort grote inzet -> stijl -> [per MADE]
	var pre_calls := {}   # grote call voor de flop -> [handen in top 5, 10, 20, 35, 100%]
	var faced := {}       # soort grote inzet -> stijl -> [gezien, gefold]
	var worst: Array = []
	var done := 0
	var session := 0
	var pace := [0.0, 0]  # geschatte speeltijd op Normal, aantal handelingen
	var pace_rng := _rng(5)
	while done < hands:
		session += 1
		var r := _rng(seed_value * 1000 + session)
		var names := _cast(players, r)
		var table := Table.new(r, 5, 10)
		var bots: Array = []
		for i in players:
			table.add_seat(names[i], 1000)
			bots.append(_bot(i, names[i], seed_value * 77 + session * 10 + i))
		for n in 40:
			if table.players_with_chips() < 2 or done >= hands:
				break
			done += 1
			var flags := {}
			var raises := [0]
			var chooser := func(hand, i: int) -> Dictionary:
				var c := _timed(bots[i], hand, i)
				var lb := _label(bots[i])
				var f: Dictionary = flags.get_or_add(i, {})
				var a: String = c["action"]
				var lg: Dictionary = hand.legal_actions(i)
				pace[0] += Pacing.think_time(c, lg, hand.pot_total(), hand.seats[i].stack, 10, bots[i].style, pace_rng, 1, Pacing.checks_this_street(hand.action_log)) + Pacing.action_pause(a, 1)
				pace[1] += 1
				var up: bool = a in ["bet", "raise"] or (a == "allin" and lg["max_raise_to"] > hand.current_bet)
				if hand.phase == 1:
					if a == "call" or up or a == "allin":
						f["vpip"] = 1
					if raises[0] == 1 and not f.has("pfr"):
						f["can3"] = 1
						if up:
							f["did3"] = 1
					if up:
						f["pfr"] = 1
						raises[0] += 1
				else:
					f["flop"] = 1
					if up:
						f["agg"] = f.get("agg", 0) + 1
					elif a == "call" or a == "allin":
						f["call"] = f.get("call", 0) + 1
				var cost: int = lg["call_amount"]
				if cost > 0:
					var s = hand.seats[i]
					var before: int = hand.pot_total() - cost
					var kinds: Array = []
					if cost * 2 > before:
						kinds.append("boven halve pot")
						if hand.phase == 4:
							kinds.append("river, boven halve pot")
					if cost * 2 > s.stack:
						kinds.append("boven halve stack")
					if cost >= s.stack:
						kinds.append("voor alles")
					var called: bool = a == "call" or (a == "allin" and not up)
					if hand.phase > 1:
						for k in kinds:
							var fc: Array = faced.get_or_add(k, {}).get_or_add(lb, [0, 0])
							fc[0] += 1
							fc[1] += 1 if a == "fold" else 0
							if called:
								var m := made(s.hole, hand.board)
								calls.get_or_add(k, {}).get_or_add(lb, [0, 0, 0, 0, 0, 0])[m] += 1
								if m < 2 and (k == "voor alles" or k == "boven halve stack" or hand.phase == 4):
									worst.append("%s callt %d (pot %d, stack %d) met %s op %s" % [names[i], cost, hand.pot_total(), s.stack,
										Card.list_to_str(s.hole), Card.list_to_str(hand.board)])
					elif called and (cost * 2 > s.stack):
						var p: float = Ev.PRE[s.hole[0] * 52 + s.hole[1]]
						var deep := "voor de flop, halve stack+, vanaf 15 bb" if cost >= 150 else "voor de flop, halve stack+, klein"
						var l: Array = pre_calls.get_or_add(deep, [0, 0, 0, 0, 0])
						l[0 if p < 0.05 else (1 if p < 0.1 else (2 if p < 0.2 else (3 if p < 0.35 else 4)))] += 1
						if cost >= 150 and p > 0.3:
							worst.append("%s callt preflop %d (pot %d, stack %d) met %s" % [names[i], cost, hand.pot_total(), s.stack, Card.list_to_str(s.hole)])
				return c
			var was: Array = []
			for s in table.seats:
				was.append(s.stack > 0)
			var hand = table.play_hand(chooser)
			for e in hand.action_log:
				if e["t"] == "street":
					pace[0] += Pacing.board_pause(e["cards"].size(), 1) + Pacing.settle_cap(true, 1)
			for i in players:
				if not was[i]:
					continue
				for d in [st.get_or_add(_label(bots[i]), {}), who.get_or_add(names[i], {})]:
					d["n"] = d.get("n", 0) + 1
					d["net"] = d.get("net", 0) + hand.result["net"][i]
					for k in flags.get(i, {}):
						d[k] = d.get(k, 0) + flags[i][k]
					if hand.result["showdown"] and hand.seats[i].active() and flags.get(i, {}).has("flop"):
						d["sd"] = d.get("sd", 0) + 1
						d["sdwin"] = d.get("sdwin", 0) + (1 if hand.result["won"][i] > 0 else 0)
	print("%d handen, %d spelers, seed %d, %s" % [done, players, seed_value, bot_path])
	print("gemiddeld %.1f handelingen en ongeveer %.0f s per hand (denktijd en pauzes op Normal)" % [float(pace[1]) / done, pace[0] / done])
	_print_table(st)
	if not old_bot:
		_print_table(who)
	for k in ["boven halve pot", "river, boven halve pot", "boven halve stack", "voor alles"]:
		if not calls.has(k):
			continue
		print("\nGecalld na de flop, inzet %s (in %%): %s" % [k, " | ".join(PackedStringArray(MADE))])
		for lb in calls[k]:
			var l: Array = calls[k][lb]
			var tot := 0
			for x in l:
				tot += x
			var parts := PackedStringArray()
			for x in l:
				parts.append("%5.1f" % (100.0 * x / tot))
			print("  %-14s %s   n=%d, foldt %.0f%%" % [lb, " ".join(parts), tot, 100.0 * faced[k][lb][1] / faced[k][lb][0]])
	for k in pre_calls:
		print("\nGecalld %s: top 5%% / 10%% / 20%% / 35%% / rest = %s" % [k, str(pre_calls[k])])
	print("\nOpvallende calls: %d" % worst.size())
	for w in worst.slice(0, 25):
		print("  " + w)
	_print_time()

func _print_table(st: Dictionary) -> void:
	print("\n%-15s handen  VPIP   PFR  3-bet  agressie  showdown  wint showdown  bb/100" % "")
	for lb in st:
		var d: Dictionary = st[lb]
		var n: float = d["n"]
		print("%-15s %6d  %4.0f%%  %3.0f%%  %4.1f%%  %8.2f  %7.0f%%  %12.0f%%  %6.0f" % [lb, d["n"], 100.0 * d.get("vpip", 0) / n, 100.0 * d.get("pfr", 0) / n,
			100.0 * d.get("did3", 0) / maxf(1, d.get("can3", 0)), float(d.get("agg", 0)) / maxf(1, d.get("call", 0)),
			100.0 * d.get("sd", 0) / maxf(1, d.get("flop", 0)), 100.0 * d.get("sdwin", 0) / maxf(1, d.get("sd", 0)), d["net"] / n * 10.0])

# ------------------------------------------------------------------ simpele tegenstanders

## Stoel 0 speelt een vaste strategie tegen de bots; stacks elke hand terug naar 1000, winst in big blinds per 100 handen.
func _exploit() -> void:
	print("%s, seed %d" % [bot_path, seed_value])
	for n in [2, 3, 4, 6]:
		for plan in ["allin", "bluf"]:
			_run_plan(plan, n)
	_print_time()

func _run_plan(plan: String, n: int) -> void:
	var net := 0
	var sq := 0.0
	var bluffs := {}        # straat -> [aantal, gefold]
	var per := {}           # stijl -> [bluffs tegen hem alleen, gefold]
	var done := 0
	var session := 0
	while done < hands:
		session += 1
		var r := _rng(seed_value * 5000 + session * 7 + n)
		var names := _cast(n - 1, r)
		var table := Table.new(r, 5, 10)
		table.add_seat("Tester", 1000)
		var bots: Array = [null]
		for i in n - 1:
			table.add_seat(names[i], 1000)
			bots.append(_bot(i + session, names[i], seed_value * 99 + session * 10 + i))
		for h in 50:
			done += 1
			for s in table.seats:
				s.stack = 1000
			var last := []         # bluffs deze hand: [straat, stijl als er één tegenstander was]
			var chooser := func(hand, i: int) -> Dictionary:
				if i > 0:
					return bots[i].decide(hand, i)
				if plan == "allin":
					return {"action": "allin"}
				return _bluff_plan(hand, last, bots)
			var hand = table.play_hand(chooser)
			var v: int = hand.result["net"][0]
			net += v
			sq += float(v) * v
			# elke bluf telt: geslaagd als iedereen er meteen op foldt
			var won: bool = not hand.result["showdown"] and hand.result["won"][0] > 0
			for k in last.size():
				var rows: Array = [bluffs.get_or_add(last[k][0], [0, 0])]
				if last[k][1] != "":
					rows.append(per.get_or_add(last[k][1], [0, 0]))
				for row in rows:
					row[0] += 1
					row[1] += 1 if won and k == last.size() - 1 else 0
	var err := sqrt(sq / done) / sqrt(done) * 10.0
	print("%d spelers, %-5s: %+.0f bb/100 (± %.0f)" % [n, plan, net * 10.0 / done, err])
	for k in bluffs:
		print("     bluf van 2/3 pot op %s: %d keer, iedereen foldt %.0f%% (loont vanaf 40%%)" % [["", "", "flop", "turn", "river"][k], bluffs[k][0], 100.0 * bluffs[k][1] / bluffs[k][0]])
	if not per.is_empty():
		var parts := PackedStringArray()
		for k in per:
			parts.append("%s %.0f%% (%d)" % [k, 100.0 * per[k][1] / per[k][0], per[k][0]])
		print("     foldt als hij alleen tegenover de bluf zit: " + ", ".join(parts))

## Eenvoudige bluffer: verhoogt de helft van zijn handen als dat nog niet gebeurde, en zet daarna tegen hooguit twee
## spelers elke straat 2/3 pot in, wat hij ook heeft. Wordt hij verhoogd, dan speelt hij alleen verder met twee paar of beter.
func _bluff_plan(hand, last: Array, bots: Array) -> Dictionary:
	var lg: Dictionary = hand.legal_actions(0)
	var s = hand.seats[0]
	if hand.phase == 1:
		if hand.current_bet > hand.big_blind:
			return {"action": "call"} if lg["to_call"] <= 30 and Ev.PRE[s.hole[0] * 52 + s.hole[1]] < 0.15 else {"action": "fold"}
		if Ev.PRE[s.hole[0] * 52 + s.hole[1]] < 0.5 and lg["can_raise"]:
			return {"action": "raise", "amount": 30}
		return {"action": "check" if lg["can_check"] else "fold"}
	var m := made(s.hole, hand.board)
	if lg["to_call"] > 0:
		return {"action": "call"} if m == 5 or (m >= 3 and lg["call_amount"] < hand.pot_total() / 3) else {"action": "fold"}
	var alive: Array = []
	for k in range(1, hand.seats.size()):
		if hand.seats[k].active():
			alive.append(k)
	if alive.size() > 2 or not lg["can_raise"]:
		return {"action": "check"}
	var to := clampi(int(hand.pot_total() * 0.66), lg["min_raise_to"], lg["max_raise_to"])
	if m < 4:
		last.append([hand.phase, _label(bots[alive[0]]) if alive.size() == 1 else ""])
	return {"action": "bet", "amount": to}

# ------------------------------------------------------------------ handen uitschrijven

func _show() -> void:
	var pick := _rng(seed_value * 3)
	var session := 0
	var shown := 0
	while shown < hands:
		session += 1
		var r := _rng(seed_value * 4000 + session)
		var names := _cast(players, r)
		var table := Table.new(r, 5, 10)
		var bots: Array = []
		for i in players:
			table.add_seat(names[i], 1000)
			bots.append(_bot(i, names[i], seed_value * 55 + session * 10 + i))
		var chooser := func(hand, i: int) -> Dictionary: return bots[i].decide(hand, i)
		var want := pick.randi_range(3, 25)      # uit elke sessie een willekeurige hand die de flop haalt
		for n in 40:
			var hand = table.play_hand(chooser)
			if hand == null:
				break
			if n >= want and not hand.board.is_empty():
				_write_hand(hand, names, bots)
				shown += 1
				break

func _write_hand(hand, names: Array, bots: Array) -> void:
	print("\n--- knop %s" % names[hand.button])
	for i in names.size():
		if hand.start_stacks[i] > 0:
			print("  %-10s %-13s %5d  %s" % [names[i], _label(bots[i]), hand.start_stacks[i], Card.list_to_str(hand.seats[i].hole)])
	var pot := 0
	var line := "  preflop:"
	for e in hand.action_log:
		if e["t"] == "street":
			print(line)
			var nb: int = e["phase"] + 1
			line = "  %s [%s] pot %d:" % [["", "", "flop", "turn", "river"][e["phase"]], Card.list_to_str(hand.board.slice(0, nb)), pot]
		elif e.has("seat"):
			pot += e.get("amount", 0)
			if not e["t"].begins_with("post_"):
				line += " %s %s%s," % [names[e["seat"]], e["t"], " " + str(e.get("to", "")) if e.has("to") else ""]
	print(line)
	var out := PackedStringArray()
	for i in names.size():
		if hand.result["won"][i] > 0:
			out.append("%s wint %d" % [names[i], hand.result["won"][i]])
	print("  " + ", ".join(out) + (" (showdown)" if hand.result["showdown"] else ""))
