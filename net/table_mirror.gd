extends RefCounted
## Spiegel van de tafel aan clientzijde, opgebouwd uit host-berichten (state/hand/act/board/turn/show/result).
## Biedt de leesinterface van PokerTable + PokerHand waar HUD, TableView en Bot op leunen
## (seats, button, board, current, current_bet, last_raise, pot_total(), legal_actions(), is_over()).
## Stoelen kunnen gedraaid worden opgeslagen: weergave-index = (echte stoel - rot) mod n, zodat de eigen
## stoel op index 0 staat (de camera-stoel van de TableView). Kaarten van anderen zijn -1 tot de showdown.

const Seat = preload("res://core/seat.gd")

var seats: Array = []
var n := 0
var rot := 0
var follow_me := false     # rot = eigen stoel (presentatie); false = echte indices (model)
var my_seat := -1          # echte stoel
var hand_no := 0
var active := false
var button := 0
var board: Array = []
var current := -1
var current_bet := 0
var last_raise := 0
var phase := 0             # zoals PokerHand.Phase: 1 preflop .. 4 river
var small_blind := 0
var big_blind := 0
var legal := {}
var kinds: Array = []
var conn: Array = []
var desyncs := 0           # afwijkingen t.o.v. de stacks/het bord die de host meestuurt in "result"
var last_result := {}
var apps: Array = []          # per weergave-index: personage in wire-vorm ({} = onbekend)

## echte stoel -> weergave-index
func d(real: int) -> int:
	return posmod(real - rot, n) if n > 0 and real >= 0 else -1

## weergave-index -> echte stoel
func r(disp: int) -> int:
	return posmod(disp + rot, n) if n > 0 and disp >= 0 else -1

func _resize(count: int) -> void:
	if count == n and seats.size() == n:
		return
	n = count
	seats = []
	kinds = []
	conn = []
	apps = []
	for i in n:
		seats.append(Seat.new(i, "", 0))
		kinds.append("empty")
		conn.append(true)
		apps.append({})

func _rotate_from(real_list: Array) -> Array:
	var out: Array = []
	out.resize(n)
	out.fill(0)
	for i in mini(real_list.size(), n):
		out[d(i)] = real_list[i]
	return out

## Personages uit een lobby-bericht (echte stoelindex -> weergave-index). Geeft true als er iets veranderde.
## Met `seating` ook wie er zit: wie er tussen de handen bij komt of weggaat, staat alleen in de lobby, en de dealer
## hangt af van de bezette stoelen.
func apply_lobby_apps(lobby: Dictionary, seating := false) -> bool:
	var changed := false
	if n == 0:
		return false
	if seating and lobby.has("players"):
		var now: Array = []
		now.resize(n)
		now.fill("empty")
		for pl in lobby["players"]:
			if pl["seat"] >= 0 and pl["seat"] < n:
				now[d(pl["seat"])] = pl["kind"]
		# ook wie er even weg is of terug: "(offline)" bij de naam
		var on: Array = []
		on.resize(n)
		on.fill(false)
		for pl in lobby["players"]:
			if pl["seat"] >= 0 and pl["seat"] < n:
				on[d(pl["seat"])] = pl.get("conn", true)
		changed = now != kinds or on != conn
		kinds = now
		conn = on
	for pl in lobby.get("players", []):
		var real: int = pl["seat"]
		if real < 0 or real >= n or not pl.has("app"):
			continue
		if apps[d(real)] != pl["app"]:
			apps[d(real)] = pl["app"]
			changed = true
	return changed

func apply(msg: Dictionary) -> void:
	match msg.get("t", ""):
		"welcome":
			my_seat = msg["seat"]
		"state":
			_apply_state(msg)
		"hand":
			_apply_hand(msg)
		"act":
			_apply_act(msg)
		"board":
			_sweep()
			for c in msg["c"]:
				board.append(c)
			phase = msg["ph"]
			current = -1
		"turn":
			current = d(msg["s"])
			if msg["s"] == my_seat and msg.has("legal"):
				legal = msg["legal"]
				current_bet = msg.get("cur_bet", current_bet)
				last_raise = msg.get("last_raise", last_raise)
		"show":
			for h in msg["hands"]:
				var i := d(h["s"])
				if i >= 0 and i < n:
					seats[i].hole = h["c"].duplicate()
		"result":
			_apply_result(msg)

func _apply_state(msg: Dictionary) -> void:
	my_seat = msg["you"]
	_resize(msg["seats"].size())
	if follow_me and my_seat >= 0:
		rot = my_seat
	hand_no = msg["hand_no"]
	active = msg["active"]
	small_blind = msg["sb"]
	big_blind = msg["bb"]
	button = d(msg["button"])
	board = msg["board"].duplicate()
	current = d(msg["current"]) if active else -1
	current_bet = msg["cur_bet"]
	last_raise = msg["last_raise"]
	phase = [1, 1, 1, 2, 3, 4][clampi(board.size(), 0, 5)] if active else 0
	legal = {}
	for real in n:
		var ps: Dictionary = msg["seats"][real]
		var s = seats[d(real)]
		s.name = ps["name"]
		s.stack = ps["stack"]
		s.bet = ps["bet"]
		s.total = ps["total"]
		s.in_hand = ps["in_hand"] and active
		s.folded = ps["folded"]
		s.all_in = ps["all_in"]
		s.acted = false
		s.hole = []
		if s.in_hand:
			s.hole = msg["hole"].duplicate() if real == my_seat and msg["hole"].size() == 2 else [-1, -1]
		kinds[d(real)] = ps["kind"]
		apps[d(real)] = ps.get("app", {})
		conn[d(real)] = ps["conn"]

func _apply_hand(msg: Dictionary) -> void:
	if n == 0:
		_resize(msg["stacks"].size())
	hand_no = msg["no"]
	button = d(msg["button"])
	if msg.has("sb"):
		small_blind = msg["sb"]
	if msg.has("bb"):
		big_blind = msg["bb"]
	board = []
	current = -1
	current_bet = 0
	last_raise = big_blind
	phase = 1
	active = true
	legal = {}
	for real in mini(n, msg["stacks"].size()):
		var s = seats[d(real)]
		s.reset_for_hand()
		s.stack = msg["stacks"][real]
		if real < msg["names"].size():
			s.name = msg["names"][real]
		s.in_hand = real < msg["in_hand"].size() and msg["in_hand"][real] == 1
		if s.in_hand:
			s.hole = msg["hole"].duplicate() if real == my_seat and msg["hole"].size() == 2 else [-1, -1]

func _apply_act(msg: Dictionary) -> void:
	var i := d(msg["s"])
	if i < 0 or i >= n:
		return
	var s = seats[i]
	var amount: int = maxi(0, msg["n"])
	var prev_bet := current_bet
	s.stack -= amount
	s.bet += amount
	s.total += amount
	if amount > 0 and s.stack <= 0:
		s.all_in = true
	if msg["a"] == "fold":
		s.folded = true
	if msg["a"] in ["bet", "raise", "allin"] and s.bet > prev_bet:
		last_raise = maxi(last_raise, s.bet - prev_bet)
	current_bet = maxi(current_bet, s.bet)
	s.acted = true
	current = -1
	if msg["s"] == my_seat:
		legal = {}

func _sweep() -> void:
	for s in seats:
		s.bet = 0
		s.acted = false
	current_bet = 0
	last_raise = big_blind

func _apply_result(msg: Dictionary) -> void:
	_sweep()
	var payouts: Array = msg["payouts"]
	for real in mini(n, payouts.size()):
		seats[d(real)].stack += payouts[real]
	for real in mini(n, msg["stacks"].size()):
		var s = seats[d(real)]
		if s.stack != msg["stacks"][real]:
			# alleen stoelen die meespeelden tellen: een lege stoel kan tussendoor door een nieuwe speler bezet zijn
			if s.in_hand:
				desyncs += 1
			s.stack = msg["stacks"][real]
	if msg["board"] != board:
		desyncs += 1
		board = msg["board"].duplicate()
	current = -1
	active = false
	legal = {}
	last_result = msg

# ------------------------------------------------------------------ leesinterface (zoals PokerTable/PokerHand)

func total_chips() -> int:
	var t := 0
	for s in seats:
		t += s.stack
	return t

func players_with_chips() -> int:
	var k := 0
	for s in seats:
		if s.stack > 0:
			k += 1
	return k

func pot_total() -> int:
	var t := 0
	for s in seats:
		t += s.total
	return t

func is_over() -> bool:
	return not active

## Voor de eigen stoel: wat de host bij de beurt meestuurde. Anders een schatting (alleen weergave).
func legal_actions(i: int) -> Dictionary:
	if not legal.is_empty():
		return legal
	var s = seats[i]
	var to_call := maxi(0, current_bet - s.bet)
	var max_to: int = s.bet + s.stack
	return {
		"to_call": to_call, "call_amount": mini(to_call, s.stack), "can_check": to_call == 0,
		"can_call": to_call > 0, "can_raise": s.stack > to_call, "kind": "bet" if current_bet == 0 else "raise",
		"min_raise_to": mini(current_bet + last_raise, max_to), "max_raise_to": max_to,
	}

## Publieke toestand in echte stoelvolgorde (voor tests: vergelijken met de host).
func public_state() -> Dictionary:
	var stacks: Array = []
	var names: Array = []
	for real in n:
		stacks.append(seats[d(real)].stack)
		names.append(seats[d(real)].name)
	return {"hand_no": hand_no, "stacks": stacks, "names": names, "board": board.duplicate(), "button": r(button)}
