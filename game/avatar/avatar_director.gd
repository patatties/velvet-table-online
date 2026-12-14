extends RefCounted
## AvatarDirector: regisseert het leven aan tafel. Vertaalt spelgebeurtenissen naar kijkrichtingen, gebaren,
## stemmingen en emotes van de AvatarActors. Bots kiezen hun stemming op basis van het verloop van het spel
## (stack t.o.v. de rest, wie er verhoogt, winst/verlies, folds); de mens kiest zelf (emote-menu).
## Alleen openbare informatie telt: een bot verraadt zijn kaarten niet.

const Social = preload("avatar_social.gd")

var view                      # TableView
var rng := RandomNumberGenerator.new()
var _next_glance: Array = []  # per stoel: tijdstip van de volgende blikwisseling
var _t := 0.0
var _folded: Array = []
var _invested: Array = []
var _fast := false            # testmodus met hoge snelheid: geen gebaren (alles meteen)

func setup(p_view) -> void:
	view = p_view
	rng.randomize()
	for i in view.seats.size():
		_next_glance.append(rng.randf_range(0.5, 3.0))
		_folded.append(false)
		_invested.append(0)

func actor(i: int):
	return view.seats[i].get("actor")

func gestures_on() -> bool:
	return view.ctrl.speed < 4.0

func _bot(i: int) -> bool:
	return view.is_bot_seat(i)

# ------------------------------------------------------------------ kijken

func _seat_head(i: int) -> Vector3:
	return view.seats[i]["root"].to_global(Vector3(0, 1.38, 0))

func _pot_point() -> Vector3:
	return view.ship.to_global(view.POT_POS + Vector3(0, 0.05, 0))

func _board_point() -> Vector3:
	return view.ship.to_global(Vector3(0, view.TOP_Y, view.BOARD_Z))

func _own_cards_point(i: int) -> Vector3:
	var d: Dictionary = view.seats[i]
	return view.ship.to_global((d["card_pos"][0] + d["card_pos"][1]) * 0.5)

func _look(i: int, pos: Vector3, secs: float) -> void:
	var a = actor(i)
	if a != null:
		a.look_at_point(pos, secs)

func glance_all(pos: Vector3, secs: float, chance := 1.0, except := -1) -> void:
	for i in view.seats.size():
		if i == except or not view.seats[i]["avatar"].visible:
			continue
		if rng.randf() <= chance:
			_look(i, pos, secs * rng.randf_range(0.8, 1.3))

func tick(delta: float) -> void:
	_t += delta
	_tick_drinks()
	for i in view.seats.size():
		if _t < _next_glance[i]:
			continue
		var a = actor(i)
		if a == null or not view.seats[i]["avatar"].visible:
			_next_glance[i] = _t + 1.0
			continue
		_next_glance[i] = _t + rng.randf_range(1.6, 4.5) * (a.glance_scale() if a.has_method("glance_scale") else 1.0)
		var r := rng.randf()
		var n: int = view.seats.size()
		if r < 0.34:
			a.look_at_point(_pot_point(), rng.randf_range(0.8, 1.8))
		elif r < 0.52 and not view.board_cards.is_empty():
			a.look_at_point(_board_point(), rng.randf_range(0.8, 1.6))
		elif r < 0.78:
			var j: int = (i + 1 + rng.randi() % maxi(n - 1, 1)) % n
			a.look_at_point(_seat_head(j), rng.randf_range(0.7, 1.6))
		elif r < 0.9:
			a.look_at_point(_own_cards_point(i), rng.randf_range(0.6, 1.3))
		# anders: rustblik

# ------------------------------------------------------------------ spelgebeurtenissen

func on_hand_started(hand) -> void:
	var n: int = view.seats.size()
	var total := 0
	var count := 0
	for s in hand.seats:
		if s.stack + s.bet > 0:
			total += s.stack + s.bet
			count += 1
	var avg := float(total) / maxi(count, 1)
	for i in n:
		_folded[i] = false
		_invested[i] = 0
		var a = actor(i)
		if a != null and "stack_local" in a:
			# de eigen fiches: daar leggen de handen zich niet op (rusthouding schuift opzij)
			a.stack_local = _local(i, view.ship.to_global(view.seats[i]["stack_pos"]))
		if a == null or not _bot(i):
			continue
		var st: int = hand.seats[i].stack + hand.seats[i].bet
		var ratio := st / maxf(avg, 1.0)
		a.set_base_mood(Social.CONFIDENT if ratio > 1.45 else (Social.FOCUSED if ratio < 0.6 else Social.RELAXED))
		# kaarten bekijken: bots kijken even na het delen
		if gestures_on() and hand.seats[i].in_hand and i != 0 and rng.randf() < 0.8:
			var seat_i := i
			var delay := 1.4 + rng.randf() * 2.8
			view.get_tree().create_timer(delay / maxf(view.spd(), 0.1)).timeout.connect(func():
				var ac = actor(seat_i)
				if ac != null and not view.seats[seat_i]["folded"] and view.seats[seat_i]["cards"].size() > 0 and view.ctrl.hand != null:
					ac.gesture_peek(_local(seat_i, _own_cards_point(seat_i))))

func _local(i: int, world_pos: Vector3) -> Vector3:
	return view.seats[i]["root"].to_local(world_pos)

func on_turn_started(seat: int, _is_human: bool) -> void:
	_turn = seat
	var a = actor(seat)
	if a != null:
		a.set_active(true)
		a.look_at_point(_own_cards_point(seat) if rng.randf() < 0.55 else _pot_point(), 1.4)
	glance_all(_seat_head(seat), 1.8, 0.65, seat)

func on_turn_ended(seat: int) -> void:
	if _turn == seat:
		_turn = -1
	var a = actor(seat)
	if a != null:
		a.set_active(false)

func on_action(seat: int, entry: Dictionary) -> void:
	var a = actor(seat)
	var kind: String = entry["t"]
	if kind == "fold":
		_folded[seat] = true
	_invested[seat] += int(entry.get("amount", 0))
	# stemmingen
	var big: int = view.ctrl.big_blind
	if kind == "raise" or kind == "allin" or kind == "bet":
		if a != null and _bot(seat) and rng.randf() < 0.5:
			a.set_temp_mood(Social.CONFIDENT, 6.0)
		for i in view.seats.size():
			var o = actor(i)
			if i != seat and o != null and _bot(i) and not _folded[i] and rng.randf() < 0.6:
				o.set_temp_mood(Social.FOCUSED if kind != "allin" else Social.IRRITATED if rng.randf() < 0.25 else Social.FOCUSED, 5.0)
	elif kind == "fold" and a != null and _bot(seat) and _invested[seat] >= big * 6:
		a.set_temp_mood(Social.DISAPPOINTED, 5.0)
	glance_all(view.ship.to_global(view.seats[seat]["bet_pos"]), 1.0, 0.45, seat)
	# gebaren
	if a == null or not gestures_on() or not view.seats[seat]["avatar"].visible:
		return
	var d: Dictionary = view.seats[seat]
	var stack_l: Vector3 = d["root"].to_local(view.ship.to_global(d["stack_pos"]))
	var bet_l: Vector3 = d["root"].to_local(view.ship.to_global(d["bet_pos"]))
	match kind:
		"check": a.gesture_check()
		"fold": a.gesture_fold(d["root"].to_local(view.ship.to_global((d["card_pos"][0] + d["card_pos"][1]) * 0.5)))
		"allin": a.gesture_allin(stack_l, bet_l)
		"call", "bet", "raise", "post_sb", "post_bb": a.gesture_bet(stack_l, bet_l)

func on_board(_phase: int, _cards: Array) -> void:
	glance_all(_board_point(), 1.5, 0.85)
	# na nieuwe kaarten: sommigen kijken hun eigen kaarten nog eens na (nerveus vaker dan zelfverzekerd)
	if not gestures_on():
		return
	for i in range(1, view.seats.size()):
		var a = actor(i)
		if a == null or not _bot(i) or _folded[i] or not view.seats[i]["avatar"].visible or not a.has_method("recheck_chance"):
			continue
		if rng.randf() < a.recheck_chance():
			var seat_i := i
			view.get_tree().create_timer(rng.randf_range(1.2, 3.0) / maxf(view.spd(), 0.1)).timeout.connect(func():
				var ac = actor(seat_i)
				if ac != null and not view.seats[seat_i]["folded"] and view.seats[seat_i]["cards"].size() > 0 \
						and view.ctrl.hand != null and not _busy(seat_i):
					ac.gesture_peek(_local(seat_i, _own_cards_point(seat_i))))

## Is iemand nu aan de beurt of met de handen bezig (gebaar)?
func _busy(i: int) -> bool:
	var a = actor(i)
	if a == null:
		return true
	return maxf(a.gw_r, a.gw_l) > 0.01 or _turn == i

# ------------------------------------------------------------------ drinken

var _next_drink: Array = []
var _turn := -1

## Af en toe een slokje, niet als je aan de beurt bent of net iets doet; nooit twee tegelijk.
func _tick_drinks() -> void:
	if _next_drink.size() != view.seats.size():
		_next_drink.clear()
		for i in view.seats.size():
			var a = actor(i)
			_next_drink.append(_t + rng.randf_range(8.0, 40.0) + (a.drink_interval() * 0.3 if a != null and a.has_method("drink_interval") else 0.0))
	if not gestures_on():
		return
	for i in range(1, view.seats.size()):
		if _t < _next_drink[i]:
			continue
		var a = actor(i)
		if a == null or not a.has_method("gesture_drink") or not view.seats[i]["avatar"].visible:
			_next_drink[i] = _t + 30.0
			continue
		if _busy(i) or _next_to_act(i):
			_next_drink[i] = _t + rng.randf_range(3.0, 8.0)
			continue
		_next_drink[i] = _t + a.drink_interval()
		a.gesture_drink()
		return

## Is deze stoel binnenkort aan de beurt (de volgende)? Dan geen slokje.
func _next_to_act(i: int) -> bool:
	if _turn < 0 or _folded[i]:
		return false
	var n: int = view.seats.size()
	for k in range(1, n):
		var j := (_turn + k) % n
		if not _folded[j]:
			return j == i
	return false

func on_showdown(hands: Dictionary) -> void:
	var first := true
	for i in hands:
		if first:
			glance_all(_own_cards_point(i), 2.0, 0.7)
			first = false

func on_hand_finished(result: Dictionary) -> void:
	var payouts: Array = result["payouts"]
	var big: int = view.ctrl.big_blind
	var showdown: bool = result.get("showdown", false)
	var best := 0
	for i in payouts.size():
		if payouts[i] > payouts[best]:
			best = i
	for i in payouts.size():
		var a = actor(i)
		if a == null:
			continue
		if payouts[i] > 0:
			if _bot(i):
				a.set_temp_mood(Social.CONFIDENT, 8.0)
			# de pot harken: TableView start dat zelf als de fiches voor de winnaar liggen (zie wants_rake)
		elif showdown and not _folded[i] and _bot(i) and _invested[i] > 0:
			a.set_temp_mood(Social.DISAPPOINTED if rng.randf() < 0.7 else Social.IRRITATED, 7.0)
			if gestures_on() and view.seats[i]["avatar"].visible and rng.randf() < 0.65:
				var who = a
				view.get_tree().create_timer(rng.randf_range(0.3, 1.2)).timeout.connect(func():
					if is_instance_valid(who):
						who.gesture_lose())
	# een grote pot: iemand applaudisseert of knikt
	if payouts[best] >= big * 15 and gestures_on():
		var cands: Array = []
		for i in view.seats.size():
			if i != best and _bot(i) and view.seats[i]["avatar"].visible and actor(i) != null:
				cands.append(i)
		if not cands.is_empty() and rng.randf() < 0.55:
			var who: int = cands[rng.randi() % cands.size()]
			actor(who).play_emote(Social.APPLAUD if rng.randf() < 0.5 else Social.NOD)

# ------------------------------------------------------------------ spelers (mens, LAN)

func on_mood(seat: int, m: int) -> void:
	var a = actor(seat)
	if a != null:
		a.set_base_mood(m)
		a.set_mood(m)

func on_emote(seat: int, e: int) -> void:
	var a = actor(seat)
	if a != null:
		a.play_emote(e)
		glance_all(_seat_head(seat), 1.6, 0.6, seat)

## Harkt de winnaar de pot zelf binnen (met beide handen), in plaats van dat de fiches naar de stapel vliegen?
func wants_rake(i: int, amount: int) -> bool:
	return actor(i) != null and gestures_on() and view.seats[i]["avatar"].visible and amount >= view.ctrl.big_blind * 4
