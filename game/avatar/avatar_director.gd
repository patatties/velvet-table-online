extends RefCounted
## AvatarDirector: regisseert het leven aan tafel. Vertaalt spelgebeurtenissen naar kijkrichtingen, gebaren,
## stemmingen en emotes van de AvatarActors. Bots kiezen hun stemming op basis van het verloop van het spel
## (stack t.o.v. de rest, wie er verhoogt, winst/verlies, folds); de mens kiest zelf (emote-menu).
## Daarbovenop:
##   blik     - iedereen kijkt naar wie aan de beurt is of inzet, naar het bord als er een kaart valt, naar de getoonde
##              kaarten en de winnaar bij de showdown, en af en toe naar de eigen kaarten of fiches; niet allemaal
##              tegelijk (reactietijd), met prioriteiten (een eigen gebaar gaat voor rondkijken);
##   idle     - wachtende bots doen kleine dingen (avatar_idle.gd), hooguit twee tegelijk;
##   tells    - bots verraden hun hand een beetje (avatar_tells.gd): per personage vaste, subtiele signalen, met ruis.
##              Alleen bots, en alleen als hun kaarten op deze machine bekend zijn (netwerk: niet bij andere spelers).
## Alles is lokaal (wat de actors ermee doen); er gaat niets over het netwerk. Werkt via de actor-methoden, dus ook
## voor andere rigs (MetaHuman) met dezelfde proxy-interface.

const Later = preload("res://game/later.gd")
const Social = preload("avatar_social.gd")
const Tells = preload("avatar_tells.gd")
const Idle = preload("avatar_idle.gd")
const EmotePlay = preload("emote_play.gd")
const Bot = preload("res://core/bot.gd")
const GameLog = preload("res://game/game_log.gd")
const Winnings = preload("res://core/winnings.gd")

const OWN_PEEK := 2.5         # s na het begin van de hand (dan is er gedeeld) kijk je in je eigen kaarten

var view                      # TableView
var rng := RandomNumberGenerator.new()
var idle := Idle.new()
var emotes: EmotePlay           # emotes van spelers en bots, winstmomenten
var tells := {}               # stoel -> Tells (alleen bots)
var _next_glance: Array = []  # per stoel: tijdstip van de volgende blikwisseling
var _t := 0.0
var _folded: Array = []
var _invested: Array = []
var _turn := -1
var _fast := false            # testmodus met hoge snelheid: geen gebaren (alles meteen)

func setup(p_view) -> void:
	view = p_view
	emotes = EmotePlay.new(self)
	rng.randomize()
	for i in view.seats.size():
		_next_glance.append(rng.randf_range(0.5, 3.0))
		_folded.append(false)
		_invested.append(0)
	idle.setup(view.seats.size(), rng.randi() | 1)

## Over `secs` iets doen, als deze tafel er dan nog is: wie vertrekt laat geplande blikken en gebaren achter.
func _later(secs: float, fn: Callable) -> void:
	Later.run(view, secs, func():
		if is_instance_valid(view) and view.is_inside_tree():
			fn.call())

func actor(i: int):
	return view.seats[i].get("actor")

func gestures_on() -> bool:
	return view.ctrl.speed < 4.0

func _bot(i: int) -> bool:
	return view.is_bot_seat(i)

func _visible(i: int) -> bool:
	return view.seats[i]["avatar"].visible

# ------------------------------------------------------------------ kijken

## Kijkpunt van een speler: de ogen van die speler zelf (hoofd beweegt mee met leunen en draaien),
## anders een vaste hoogte op ooghoogte van iemand die zit.
func _seat_head(i: int) -> Vector3:
	var a = actor(i)
	if a != null and "rig" in a and a.rig != null:
		var hh = a.rig.get("head_holder")
		if hh is Node3D and is_instance_valid(hh) and hh.is_inside_tree():
			return hh.global_position + Vector3(0, 0.02, 0)
	return view.seats[i]["root"].to_global(Vector3(0, 1.22, 0))

func _pot_point() -> Vector3:
	return view.ship.to_global(view.POT_POS + Vector3(0, 0.05, 0))

func _board_point() -> Vector3:
	return view.ship.to_global(Vector3(0, view.TOP_Y, view.BOARD_Z))

func _own_cards_point(i: int) -> Vector3:
	var d: Dictionary = view.seats[i]
	return view.ship.to_global((d["card_pos"][0] + d["card_pos"][1]) * 0.5)

func _own_stack_point(i: int) -> Vector3:
	return view.ship.to_global(view.seats[i]["stack_pos"] + Vector3(0, 0.03, 0))

func _look(i: int, pos: Vector3, secs: float, prio := 1, delay := 0.0) -> void:
	var a = actor(i)
	if a == null:
		return
	if delay > 0.0 and a.has_method("look_later"):
		a.look_later(pos, secs, delay, prio)
	else:
		a.look_at_point(pos, secs, prio)

## Iedereen (met kans `chance`) kijkt naar `pos`, elk met een eigen reactietijd (niet als een zwerm tegelijk).
func glance_all(pos: Vector3, secs: float, chance := 1.0, except := -1, prio := 1, react := 0.7) -> void:
	for i in view.seats.size():
		if i == except or not _visible(i):
			continue
		if rng.randf() <= chance:
			_look(i, pos, secs * rng.randf_range(0.8, 1.3), prio, rng.randf_range(0.04, react))

func tick(delta: float) -> void:
	_t += delta
	_tick_idles()
	emotes.tick()
	for i in view.seats.size():
		if _t < _next_glance[i]:
			continue
		var a = actor(i)
		if a == null or not _visible(i):
			_next_glance[i] = _t + 1.0
			continue
		_next_glance[i] = _t + rng.randf_range(2.0, 5.5) * (a.glance_scale() if a.has_method("glance_scale") else 1.0)
		var r := rng.randf()
		var n: int = view.seats.size()
		var in_hand: bool = not _folded[i] and view.seats[i]["cards"].size() > 0
		# rondkijken (prioriteit 0): het meest naar wie aan de beurt is, verder pot, bord, de anderen, eigen spul
		if r < 0.24 and _turn >= 0 and _turn != i:
			a.look_at_point(_seat_head(_turn), rng.randf_range(1.2, 2.6), 0)
		elif r < 0.42:
			a.look_at_point(_pot_point(), rng.randf_range(1.0, 2.0), 0)
		elif r < 0.56 and not view.board_cards.is_empty():
			a.look_at_point(_board_point(), rng.randf_range(1.0, 2.0), 0)
		elif r < 0.67:
			var j: int = (i + 1 + rng.randi() % maxi(n - 1, 1)) % n
			if _visible(j):
				a.look_at_point(_seat_head(j), rng.randf_range(0.9, 1.8), 0)
		elif r < 0.78 and in_hand:
			a.look_at_point(_own_cards_point(i), rng.randf_range(0.8, 1.5), 0)
		elif r < 0.87:
			a.look_at_point(_own_stack_point(i), rng.randf_range(0.8, 1.4), 0)
		# anders: rustblik

# ------------------------------------------------------------------ tells

## De tells van een bot (vast per personage); null voor mensen of zonder actor.
func tells_for(i: int):
	if not _bot(i):
		return null
	var a = actor(i)
	if a == null or not a.has_method("set_calm"):
		return null
	var person := ""
	if a.avatar != null:
		person = String(a.avatar.get_meta("person", ""))
	if person == "":
		person = "seat%d" % i
	var key := "%d:%s" % [i, person]
	if not tells.has(i) or tells[i].get_meta("key", "") != key:
		var t = Tells.new()
		t.setup(person, a.temper, 0)
		t.set_meta("key", key)
		tells[i] = t
	return tells[i]

## Handsterkte (0..1) van stoel i zoals die op tafel ligt (eigen kaarten + zichtbaar bord); -1 als de kaarten hier
## niet bekend zijn (netwerk) of er geen zijn.
func strength(i: int) -> float:
	var hole: Array = []
	for c in view.seats[i]["cards"]:
		if not is_instance_valid(c) or int(c.card) < 0:
			return -1.0
		hole.append(int(c.card))
	if hole.size() < 2:
		return -1.0
	var board: Array = []
	for c in view.board_cards:
		if is_instance_valid(c) and int(c.card) >= 0:
			board.append(int(c.card))
	return Bot.hand_strength(hole, board)

func _read_tell(i: int, aggressive: bool):
	var t = tells_for(i)
	if t == null or _folded[i]:
		return null
	var s := strength(i)
	if s < 0.0:
		return null
	var r: Dictionary = t.read(s, aggressive)
	_log("TELL stoel %d %s %s sterkte=%.2f toont=%s" % [i, t.person, str(t.kinds), s, r["shown"]])
	return r

## Testmodus: wat het leven aan tafel doet, in het log (TELL/IDLE), om na te gaan of het klopt.
func _log(msg: String) -> void:
	if view.ctrl.get("log_tempo") == true:
		GameLog.info(msg)

# ------------------------------------------------------------------ spelgebeurtenissen

func on_hand_started(hand) -> void:
	emotes.on_hand_started()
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
			_col_amt.erase(i)
			update_stack(i)
		if i == 0 and a != null and gestures_on() and hand.seats[0].in_hand:
			# je eigen kaarten: de hoeken optillen zodra ze er liggen
			_later(OWN_PEEK / maxf(view.spd(), 0.1), func(): _peek(0, hand, 4))
		if a == null or not _bot(i):
			continue
		var st: int = hand.seats[i].stack + hand.seats[i].bet
		var ratio := st / maxf(avg, 1.0)
		a.set_base_mood(Social.CONFIDENT if ratio > 1.45 else (Social.FOCUSED if ratio < 0.6 else Social.RELAXED))
		# kaarten bekijken: bots kijken even na het delen
		if gestures_on() and hand.seats[i].in_hand and i != 0 and rng.randf() < 0.8:
			var seat_i := i
			var delay := 1.4 + rng.randf() * 2.8
			_later(delay / maxf(view.spd(), 0.1), func():
				_peek(seat_i, hand))

## Eigen kaarten bekijken. Is iemand net zijn blind of inzet aan het neerleggen, dan daarna (een afgebroken inzet liet
## de fiches aan de hand hangen); duurt dat te lang of is het een andere hand geworden, dan niet.
func _peek(i: int, hand, tries := 12) -> void:
	var a = actor(i)
	if a == null or tries <= 0 or view.ctrl.hand != hand or view.seats[i]["folded"] or view.seats[i]["cards"].is_empty():
		return
	if a.has_method("hands_busy") and a.hands_busy():
		_later(0.25 / maxf(view.spd(), 0.1), func(): _peek(i, hand, tries - 1))
		return
	if i == 0 and not view.own_gesture():
		return      # geen hand in beeld: de kaarten blijven liggen
	idle.cancel(i, _t)
	a.gesture_peek(_local(i, _own_cards_point(i)))

## De stapel van stoel i is veranderd: geef iedereen die er met de handen bij kan de kolommen door (zijn eigen fiches en
## die van zijn buren), zodat rustende handen ernaast liggen (HandGuard.aside).
func update_stack(i: int) -> void:
	var amt: int = view.seats[i]["stack"].amount if is_instance_valid(view.seats[i]["stack"]) else 0
	if _col_amt.get(i, -1) == amt:
		return
	_col_amt[i] = amt
	for k in view.seats.size():
		var a = actor(k)
		if a == null or not "stack_cols" in a:
			continue
		var inv: Transform3D = view.seats[k]["root"].global_transform.affine_inverse()
		if k != i and (inv * view.ship.to_global(view.seats[i]["stack_pos"])).length() > 0.85:
			continue
		var out: Array = []
		for n in view.seats.size():
			var st = view.seats[n]["stack"]
			if not is_instance_valid(st):
				continue
			var xf: Transform3D = inv * st.global_transform
			if n != k and Vector2(xf.origin.x, xf.origin.z).length() > 0.85:
				continue
			for c in st.columns():
				var p: Vector3 = xf * Vector3(c[0], c[2], c[1])
				out.append([p.x, p.z, p.y])
		a.stack_cols = out

var _col_amt := {}             # stoel -> stapel waarvoor de kolommen zijn doorgegeven

func _local(i: int, world_pos: Vector3) -> Vector3:
	return view.seats[i]["root"].to_local(world_pos)

func on_turn_started(seat: int, _is_human: bool) -> void:
	_turn = seat
	emotes.on_turn_started(seat)
	idle.cancel(seat, _t)
	var a = actor(seat)
	if a != null:
		Social.stop(a)            # een emote of truc houdt de beurt niet op
		a.set_active(true)
		var tl = _read_tell(seat, false)
		if tl != null:
			a.set_calm(tl["calm"], 7.0)
		if tl != null and tl["chip_stare"] > 0.0:
			# tell: met een sterke hand stil en lang naar de eigen fiches kijken
			a.look_at_point(_own_stack_point(seat), tl["chip_stare"], 2)
		else:
			a.look_at_point(_own_cards_point(seat) if rng.randf() < 0.55 else _pot_point(), 1.4)
		glance_all(_seat_head(seat), 1.8, 0.42, seat, 1, 0.75)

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
	emotes.on_action(seat, kind, _invested[seat])
	idle.cancel(seat, _t)
	# stemmingen
	var big: int = view.ctrl.big_blind
	var aggressive := kind == "raise" or kind == "allin" or kind == "bet"
	if aggressive:
		if a != null and _bot(seat) and rng.randf() < 0.5:
			a.set_temp_mood(Social.CONFIDENT, 6.0)
		for i in view.seats.size():
			var o = actor(i)
			if i != seat and o != null and _bot(i) and not _folded[i] and rng.randf() < 0.6:
				o.set_temp_mood(Social.FOCUSED if kind != "allin" else Social.IRRITATED if rng.randf() < 0.25 else Social.FOCUSED, 5.0)
	elif kind == "fold" and a != null and _bot(seat) and _invested[seat] >= big * 6:
		a.set_temp_mood(Social.DISAPPOINTED, 5.0)
	# wie inzet, krijgt de blikken (prioriteit boven rondkijken)
	glance_all(view.ship.to_global(view.seats[seat]["bet_pos"]), 1.0, 0.40 if not aggressive else 0.62, seat)
	if aggressive:
		glance_all(_seat_head(seat), 1.4, 0.32, seat, 1, 0.9)
	# tells na de beslissing (niet bij blinds of fold)
	var tl = null
	if a != null and not kind.begins_with("post_") and kind != "fold":
		tl = _read_tell(seat, aggressive)
	if tl != null:
		a.set_calm(tl["calm"], 8.0)
		if aggressive or kind == "call":
			a.next_gesture_speed(tl["speed"])
		_after_tell(seat, tl, aggressive)
	# gebaren
	if a == null or not gestures_on() or not _visible(seat):
		return
	if seat == 0 and not view.own_gesture(kind):
		return      # TableView._on_action laat kaarten en fiches dan zelf bewegen
	var d: Dictionary = view.seats[seat]
	var stack_l: Vector3 = d["root"].to_local(view.ship.to_global(d["stack_pos"]))
	var bet_l: Vector3 = d["root"].to_local(view.ship.to_global(d["bet_pos"]))
	match kind:
		"check": a.gesture_check()
		"fold": a.gesture_fold(d["root"].to_local(view.ship.to_global((d["card_pos"][0] + d["card_pos"][1]) * 0.5)))
		"allin": a.gesture_allin(stack_l, bet_l)
		"call", "bet", "raise", "post_sb", "post_bb": a.gesture_bet(stack_l, bet_l)

## Na het inzetten: wegkijken (bluf) of de volgende speler aankijken (sterk), of een slokje nemen.
func _after_tell(seat: int, tl: Dictionary, aggressive: bool) -> void:
	var a = actor(seat)
	var spd := maxf(view.spd(), 0.1)
	var look: String = tl["look_after"]
	if look == "away" and aggressive:
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		_later(rng.randf_range(1.4, 2.0) / spd, func():
			if is_instance_valid(a) and _turn != seat:
				a.look_out(side, rng.randf_range(2.0, 3.2)))
	elif look == "stare":
		_later(rng.randf_range(1.5, 2.1) / spd, func():
			var nx := _next_after(seat)
			if is_instance_valid(a) and _turn != seat and nx >= 0:
				a.look_at_point(_seat_head(nx), rng.randf_range(1.4, 2.2), 2))
	if aggressive and tl["sip"] > 0.0 and gestures_on() and rng.randf() < tl["sip"]:
		_later(rng.randf_range(2.4, 3.4) / spd, func():
			if is_instance_valid(a) and not _busy(seat) and idle.active_count(_t) < Idle.MAX_ACTIVE and a.gesture_drink():
				idle.started(seat, "drink", _t))

## De eerstvolgende speler na `seat` die nog meedoet (-1 als er geen is). Soms de vorige: niet iedereen
## draait tegelijk dezelfde kant op (dat oogt als een zwerm).
func _next_after(seat: int) -> int:
	var n: int = view.seats.size()
	var cands: Array = []
	for k in range(1, n):
		var j := (seat + k) % n
		if not _folded[j] and view.seats[j]["cards"].size() > 0 and _visible(j):
			cands.append(j)
	if cands.is_empty():
		return -1
	if cands.size() > 1 and rng.randf() < 0.55:
		# bij voorkeur een andere bot dan de mens (niet iedereen staart naar stoel 0)
		var others: Array = cands.filter(func(j): return j != 0)
		var pool: Array = others if others.size() > 1 else cands
		return pool[rng.randi() % pool.size()]
	return cands[0]

func on_board(_phase: int, _cards: Array) -> void:
	idle.hush(_t, 2.5)
	glance_all(_board_point(), 1.5, 0.78, -1, 1, 0.45)
	# na nieuwe kaarten: sommigen kijken hun eigen kaarten nog eens na (nerveus vaker dan zelfverzekerd; met een tell
	# vaker bij een zwakke of trekkende hand, nooit bij een sterke)
	if not gestures_on():
		return
	for i in range(1, view.seats.size()):
		var a = actor(i)
		if a == null or not _bot(i) or _folded[i] or not _visible(i) or not a.has_method("recheck_chance"):
			continue
		var chance: float = a.recheck_chance()
		var tl = _read_tell(i, false)
		if tl != null:
			chance = clampf(chance + tl["recheck"], 0.0, 0.9)
			a.set_calm(tl["calm"] * 0.6, 5.0)
		if rng.randf() < chance:
			var seat_i := i
			_later(rng.randf_range(1.2, 3.0) / maxf(view.spd(), 0.1), func():
				var ac = actor(seat_i)
				if ac != null and not view.seats[seat_i]["folded"] and view.seats[seat_i]["cards"].size() > 0 \
						and view.ctrl.hand != null and not _busy(seat_i):
					idle.cancel(seat_i, _t)
					ac.gesture_peek(_local(seat_i, _own_cards_point(seat_i))))

## Is iemand nu aan de beurt of met de handen bezig (gebaar)?
func _busy(i: int) -> bool:
	var a = actor(i)
	if a == null:
		return true
	return maxf(a.gw_r, a.gw_l) > 0.01 or _turn == i or a.has_meta(Social.META)

# ------------------------------------------------------------------ idle-leven

## Wachtende bots doen af en toe iets kleins (zie avatar_idle.gd): hooguit twee tegelijk, nooit wie aan de beurt is of
## de volgende, en niet tijdens gebaren.
func _tick_idles() -> void:
	if not gestures_on():
		return
	var n: int = view.seats.size()
	var eligible: Array = []
	var tempers: Array = []
	for i in n:
		var a = actor(i)
		var ok: bool = i != 0 and a != null and _bot(i) and _visible(i) and a.has_method("gesture_stack") \
				and not _busy(i) and not _next_to_act(i)
		eligible.append(ok)
		tempers.append(a.temper if a != null and "temper" in a else -1)
	var pick: Dictionary = idle.pick(_t, eligible, tempers)
	if pick.is_empty():
		return
	var seat: int = pick["seat"]
	var a2 = actor(seat)
	var ok2 := false
	match pick["kind"]:
		"drink":
			ok2 = a2.gesture_drink()
		"stack", "riffle":
			if a2.stack_local != null:
				if pick["kind"] == "stack":
					a2.gesture_stack(a2.stack_local)
				else:
					a2.gesture_riffle(a2.stack_local)
				ok2 = true
		"view":
			a2.look_out(1.0 if rng.randf() < 0.5 else -1.0, rng.randf_range(2.0, 3.5))
			ok2 = true
		"arms":
			ok2 = a2.shift_arms()
		"fingers":
			ok2 = a2.gesture_hand_fidget() if a2.has_method("gesture_hand_fidget") else false
	if ok2:
		idle.started(seat, pick["kind"], _t)
		_log("IDLE stoel %d %s (bezig: %d)" % [seat, pick["kind"], idle.active_count(_t)])
	else:
		idle.skipped(seat, _t)

## Is deze stoel binnenkort aan de beurt (de volgende)? Dan geen idle.
func _next_to_act(i: int) -> bool:
	if _turn < 0 or _folded[i]:
		return false
	var n: int = view.seats.size()
	for k in range(1, n):
		var j := (_turn + k) % n
		if not _folded[j]:
			return j == i
	return false

# ------------------------------------------------------------------ showdown en einde

func on_showdown(hands: Dictionary) -> void:
	idle.hush(_t, 4.0)
	# iedereen kijkt de getoonde kaarten een voor een na, in de volgorde waarin ze open gaan
	var k := 0
	for i in hands:
		glance_all(_own_cards_point(i), 1.2, 0.75 if k == 0 else 0.5, -1, 2, 0.3 + k * 0.9)
		k += 1

func on_hand_finished(result: Dictionary) -> void:
	idle.hush(_t, 3.0)
	emotes.on_hand_finished(result)
	var payouts: Array = Winnings.won(result)      # een teruggegeven inzet is geen winst
	var big: int = view.ctrl.big_blind
	var showdown: bool = result.get("showdown", false)
	var best := 0
	for i in payouts.size():
		if payouts[i] > payouts[best]:
			best = i
	# de winnaar krijgt de blikken; de winnaar zelf kijkt naar de pot
	if payouts.size() > 0 and payouts[best] > 0 and best < view.seats.size():
		glance_all(_seat_head(best), rng.randf_range(1.6, 2.4), 0.8, best, 2, 0.7)
		_look(best, _pot_point(), 1.5, 2)
	for i in payouts.size():
		var a = actor(i)
		if a == null:
			continue
		if payouts[i] > 0:
			if _bot(i):
				a.set_temp_mood(Social.CONFIDENT, 8.0)
			# de pot harken: TableView start dat zelf als de fiches voor de winnaar liggen (zie wants_rake)
		elif showdown and not _folded[i] and _bot(i) and _invested[i] > 0 and not view.reward.owns(i):
			a.set_temp_mood(Social.DISAPPOINTED if rng.randf() < 0.7 else Social.IRRITATED, 7.0)
			if gestures_on() and _visible(i) and rng.randf() < 0.65:
				var who = a
				_later(rng.randf_range(0.3, 1.2), func():
					if is_instance_valid(who):
						who.gesture_lose())
		if a.has_method("set_calm"):
			a.set_calm(0.0, 0.0)
	# een grote pot: iemand applaudisseert of knikt
	if payouts[best] >= big * 15 and gestures_on() and not view.reward.was_moment:
		var cands: Array = []
		for i in view.seats.size():
			if i != best and _bot(i) and _visible(i) and actor(i) != null:
				cands.append(i)
		if not cands.is_empty() and rng.randf() < 0.55:
			var who: int = cands[rng.randi() % cands.size()]
			emotes.on_big_pot(who)

# ------------------------------------------------------------------ spelers (mens, LAN)

func on_mood(seat: int, m: int) -> void:
	var a = actor(seat)
	if a != null:
		a.set_base_mood(m)
		a.set_mood(m)

func on_emote(seat: int, e: int, level := 1) -> void:
	emotes.play(seat, e, level)

## Harkt de winnaar de pot zelf binnen (met beide handen), in plaats van dat de fiches naar de stapel vliegen? Ook een
## kleine pot: het reiken begint al tijdens het schuiven, dus het kost geen tijd.
## Je eigen personage harkt niet: van achter je eigen ogen steekt zijn elleboog dan als een stomp voor de camera.
func wants_rake(i: int, amount: int) -> bool:
	if i == 0:
		return false
	return actor(i) != null and gestures_on() and _visible(i) and amount > 0
