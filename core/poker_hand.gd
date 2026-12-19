extends RefCounted
## Een enkele hand No-Limit Texas Hold'em, als toestandsmachine.
## Gebruik: start(), daarna herhaald act(current, actie, bedrag) tot phase == DONE.
## Acties: "fold", "check", "call", "bet", "raise", "allin". Bij bet/raise is het bedrag "tot" (totale inzet in deze ronde).

const Deck = preload("deck.gd")
const Evaluator = preload("hand_evaluator.gd")
const HandNames = preload("hand_names.gd")
const Winnings = preload("winnings.gd")

enum Phase { NOT_STARTED, PREFLOP, FLOP, TURN, RIVER, DONE }

var seats: Array
var button := 0
var small_blind := 0
var big_blind := 0
var deck
var board: Array = []
var phase := Phase.NOT_STARTED
var current := -1
var current_bet := 0
var last_raise := 0
var last_aggressor := -1    # laatste bettor/raiser van de laatste inzetronde met actie: toont bij de showdown als eerste
var action_log: Array = []
var result: Dictionary = {}
var last_error := ""
var sb_seat := -1
var bb_seat := -1
var start_stacks: Array = []
var _board_queue: Array = []

func _init(p_seats: Array, p_button: int, p_sb: int, p_bb: int, p_rng) -> void:
	seats = p_seats
	button = p_button
	small_blind = p_sb
	big_blind = p_bb
	deck = Deck.new(p_rng)

# ---------------------------------------------------------------- start

## rig (alleen voor tests): {"holes": {stoel: [k1, k2]}, "board": [5 kaarten]}
func start(rig: Dictionary = {}) -> bool:
	var n_in := 0
	start_stacks = []
	for s in seats:
		s.reset_for_hand()
		s.in_hand = s.stack > 0 and not s.sit_out
		start_stacks.append(s.stack)
		if s.in_hand:
			n_in += 1
	if n_in < 2:
		last_error = "minimaal 2 spelers met chips nodig"
		return false
	deck.reset()
	if rig.has("holes"):
		for idx in rig["holes"]:
			seats[idx].hole = rig["holes"][idx].duplicate()
			for c in seats[idx].hole:
				deck.remove_card(c)
	if rig.has("board"):
		_board_queue = rig["board"].duplicate()
		for c in _board_queue:
			deck.remove_card(c)
	deck.shuffle()
	for r in 2:
		for i in _order_from(button + 1):
			var s = seats[i]
			if s.in_hand and s.hole.size() <= r:
				s.hole.append(deck.draw())
	# blinds
	if n_in == 2:
		sb_seat = button if seats[button].in_hand else _next_in_hand(button)
		bb_seat = _next_in_hand(sb_seat)
	else:
		sb_seat = _next_in_hand(button)
		bb_seat = _next_in_hand(sb_seat)
	phase = Phase.PREFLOP
	_post(sb_seat, small_blind, "post_sb")
	_post(bb_seat, big_blind, "post_bb")
	current_bet = maxi(seats[sb_seat].bet, seats[bb_seat].bet)
	last_raise = big_blind
	# heads-up begint de small blind (de knop), anders de speler links van de big blind
	_advance(sb_seat if n_in == 2 else bb_seat, n_in == 2)
	return true

func _order_from(first: int) -> Array:
	var out: Array = []
	for k in seats.size():
		out.append((first + k) % seats.size())
	return out

func _next_in_hand(from: int) -> int:
	for k in range(1, seats.size() + 1):
		var i := (from + k) % seats.size()
		if seats[i].in_hand:
			return i
	return -1

func _post(i: int, amount: int, kind: String) -> void:
	var s = seats[i]
	var chips := mini(amount, s.stack)
	s.stack -= chips
	s.bet += chips
	s.total += chips
	if s.stack == 0:
		s.all_in = true
	action_log.append({"t": kind, "seat": i, "amount": chips})

# ---------------------------------------------------------------- queries

func pot_total() -> int:
	var t := 0
	for s in seats:
		t += s.total
	return t

func active_count() -> int:
	var n := 0
	for s in seats:
		if s.active():
			n += 1
	return n

func can_act_count() -> int:
	var n := 0
	for s in seats:
		if s.can_act():
			n += 1
	return n

func is_over() -> bool:
	return phase == Phase.DONE

func legal_actions(i: int) -> Dictionary:
	var s = seats[i]
	var to_call := maxi(0, current_bet - s.bet)
	var max_to: int = s.bet + s.stack
	var min_to := mini(current_bet + last_raise, max_to)
	return {
		"to_call": to_call,
		"call_amount": mini(to_call, s.stack),
		"can_check": to_call == 0,
		"can_call": to_call > 0,
		"can_raise": s.can_raise and s.stack > to_call,
		"kind": "bet" if current_bet == 0 else "raise",
		"min_raise_to": min_to,
		"max_raise_to": max_to,
	}

# ---------------------------------------------------------------- acties

func act(i: int, action: String, amount: int = 0) -> bool:
	if phase == Phase.NOT_STARTED or phase == Phase.DONE:
		return _err("hand is niet bezig")
	if i != current:
		return _err("stoel %d is niet aan de beurt" % i)
	var s = seats[i]
	var lg := legal_actions(i)
	match action:
		"fold":
			s.folded = true
			action_log.append({"t": "fold", "seat": i})
		"check":
			if not lg["can_check"]:
				return _err("check niet toegestaan")
			action_log.append({"t": "check", "seat": i})
		"call":
			if not lg["can_call"]:
				return _err("call niet toegestaan")
			var chips: int = lg["call_amount"]
			_put(s, s.bet + chips)
			action_log.append({"t": "call", "seat": i, "amount": chips, "to": s.bet})
		"bet", "raise", "allin":
			var to := amount
			if action == "allin":
				to = lg["max_raise_to"]
			if to <= current_bet:
				if action == "allin" and not lg["can_call"]:
					return _err("niets om all-in mee te gaan")
				# all-in die alleen een call is
				var chips2: int = lg["call_amount"]
				_put(s, s.bet + chips2)
				action_log.append({"t": "allin", "seat": i, "amount": chips2, "to": s.bet})
			else:
				if action == "bet" and current_bet != 0:
					return _err("bet niet toegestaan, er is al een inzet (gebruik raise)")
				if action == "raise" and current_bet == 0:
					return _err("raise niet toegestaan, er is nog geen inzet (gebruik bet)")
				if not lg["can_raise"]:
					return _err("opzetten niet toegestaan")
				if to > lg["max_raise_to"]:
					return _err("meer dan stack")
				if to < lg["min_raise_to"] and to != lg["max_raise_to"]:
					return _err("onder minimale raise (%d)" % lg["min_raise_to"])
				var added: int = to - s.bet
				_raise_to(s, to)
				last_aggressor = i
				action_log.append({"t": "allin" if s.all_in else action, "seat": i, "amount": added, "to": to})
		_:
			return _err("onbekende actie " + action)
	s.acted = true
	_advance(i)
	return true

func _err(msg: String) -> bool:
	last_error = msg
	return false

func _put(s, to: int) -> void:
	var chips: int = to - s.bet
	s.stack -= chips
	s.bet = to
	s.total += chips
	if s.stack == 0:
		s.all_in = true

func _raise_to(s, to: int) -> void:
	var inc := to - current_bet
	var full := inc >= last_raise
	_put(s, to)
	current_bet = to
	if full:
		last_raise = inc
	for o in seats:
		if o == s or not o.can_act():
			continue
		if full:
			o.acted = false
			o.can_raise = true
		else:
			# korte all-in: wie al gehandeld had mag alleen nog callen/folden
			if o.acted:
				o.can_raise = false
			o.acted = false

# ---------------------------------------------------------------- rondeverloop

func _round_complete() -> bool:
	var n := can_act_count()
	for s in seats:
		if s.can_act() and not s.acted:
			if n == 1 and s.bet >= current_bet:
				continue
			return false
	return true

func _find_next(from: int) -> int:
	for k in range(1, seats.size() + 1):
		var i := (from + k) % seats.size()
		if seats[i].can_act() and not seats[i].acted:
			return i
	return -1

## from: laatste actieve stoel (of, met inclusive, de stoel die nu zelf mag beginnen).
func _advance(from: int, inclusive := false) -> void:
	if active_count() == 1:
		_finish_uncontested()
		return
	if _round_complete():
		_end_round()
		return
	current = from if inclusive and seats[from].can_act() and not seats[from].acted else _find_next(from)

func _end_round() -> void:
	for s in seats:
		s.bet = 0
		s.acted = false
		s.can_raise = true
	current_bet = 0
	last_raise = big_blind
	if phase == Phase.RIVER:
		_showdown()
		return
	_deal_street()
	if can_act_count() < 2:
		while phase != Phase.RIVER:
			_deal_street()
		_showdown()
		return
	last_aggressor = -1
	current = _find_next(button)

func _deal_street() -> void:
	var n := 3 if phase == Phase.PREFLOP else 1
	if _board_queue.is_empty():
		deck.draw() # brand
	var new_cards: Array = []
	for i in n:
		var c: int = _board_queue.pop_front() if not _board_queue.is_empty() else deck.draw()
		board.append(c)
		new_cards.append(c)
	phase = (phase + 1) as Phase
	action_log.append({"t": "street", "phase": phase, "cards": new_cards})

func _finish_uncontested() -> void:
	var winner := -1
	for i in seats.size():
		if seats[i].active():
			winner = i
	var payouts := _zeros()
	payouts[winner] = pot_total()
	# wat de winnaar meer inzette dan wie dan ook (ook wie al gepast had) komt ongebruikt terug: dat is geen winst
	# ("You win 75" met 1.830 terug, niet "You win 1,905"). Totale uitbetaling en stacks blijven gelijk.
	var most_other := 0
	for i in seats.size():
		if i != winner:
			most_other = maxi(most_other, seats[i].total)
	var extra := _zeros()
	extra[winner] = maxi(0, seats[winner].total - most_other)
	_conclude(payouts, [], false, {}, extra)

static func build_pots(totals: Array, folded: Array) -> Array:
	var levels: Array = []
	for i in totals.size():
		if not folded[i] and totals[i] > 0 and not levels.has(totals[i]):
			levels.append(totals[i])
	levels.sort()
	var pots: Array = []
	var prev := 0
	var sum_all := 0
	for t in totals:
		sum_all += t
	var assigned := 0
	for level in levels:
		var amount := 0
		var elig: Array = []
		for i in totals.size():
			amount += maxi(0, mini(totals[i], level) - prev)
			if not folded[i] and totals[i] >= level:
				elig.append(i)
		pots.append({"amount": amount, "eligible": elig})
		assigned += amount
		prev = level
	if assigned < sum_all and not pots.is_empty():
		pots[pots.size() - 1]["amount"] += sum_all - assigned
	return pots

func _zeros() -> Array:
	var z: Array = []
	z.resize(seats.size())
	z.fill(0)
	return z

func _showdown() -> void:
	var scores := {}
	for i in seats.size():
		if seats[i].active():
			scores[i] = Evaluator.evaluate(seats[i].hole + board)
	var totals: Array = []
	var folded: Array = []
	for s in seats:
		totals.append(s.total)
		folded.append(s.folded or not s.in_hand)
	var pots := build_pots(totals, folded)
	var payouts := _zeros()
	for pot in pots:
		var best := -1
		for i in pot["eligible"]:
			best = maxi(best, scores[i])
		var winners: Array = []
		for i in _order_from(button + 1):
			if pot["eligible"].has(i) and scores[i] == best:
				winners.append(i)
		var share: int = pot["amount"] / winners.size()
		var rem: int = pot["amount"] % winners.size()
		for k in winners.size():
			payouts[winners[k]] += share + (1 if k < rem else 0)
		pot["winners"] = winners
		# een pot met maar een gerechtigde is zijn eigen niet-gecallde inzet die terugkomt, geen winst
		if pot["eligible"].size() == 1 and pots.size() > 1:
			pot["refund"] = true
	_conclude(payouts, pots, true, scores)

func _conclude(payouts: Array, pots: Array, showdown: bool, scores: Dictionary = {}, extra_refunds: Array = []) -> void:
	var net: Array = []
	var refunds := Winnings.refunds_from_pots(pots, seats.size())
	for i in extra_refunds.size():
		refunds[i] += extra_refunds[i]
	var won: Array = []
	var winners: Array = []
	for i in seats.size():
		seats[i].stack += payouts[i]
		net.append(payouts[i] - seats[i].total)
		won.append(payouts[i] - refunds[i])
		if won[i] > 0:
			winners.append(i)
	phase = Phase.DONE
	current = -1
	var holes := {}
	for i in scores:
		holes[i] = seats[i].hole
	var descr := HandNames.describe_group(holes, board, pots.filter(func(p): return p["eligible"].size() > 1).size() > 1)
	result = {"payouts": payouts, "refunds": refunds, "won": won, "net": net, "pots": pots, "showdown": showdown,
		"winners": winners, "scores": scores, "descriptions": descr, "board": board.duplicate()}
	action_log.append({"t": "result", "payouts": payouts, "showdown": showdown})
