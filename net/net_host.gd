extends RefCounted
## Host-autoritatieve pokertafel over het netwerk. De host draait PokerTable/PokerHand en de bots;
## clients sturen alleen intenties (actie + bedrag + volgnummer). Alles wordt hier gevalideerd.
## Elke speler krijgt een eigen view: nooit gatkaarten van anderen, behalve bij de showdown.
## Geen SceneTree nodig: roep tick(delta) regelmatig aan (NetSession doet dat; tests draaien het zelf).
## De speler op de host-pc is een gewone NetClient die via attach_local() zonder netwerk verbonden is.

const Protocol = preload("protocol.gd")
const PokerTable = preload("res://core/poker_table.gd")
const Bot = preload("res://core/bot.gd")
const BotProfiles = preload("res://core/bot_profiles.gd")
const CryptoRng = preload("res://core/crypto_rng.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const BotWear = preload("res://game/avatar/wear/bot_wear.gd")
const AvatarSocial = preload("res://game/avatar/avatar_social.gd")
const Pacing = preload("res://core/pacing.gd")
const Showdown = preload("res://core/showdown.gd")
const Runout = preload("res://core/runout.gd")
const BigMoment = preload("res://core/big_moment.gd")
const Stakes = preload("res://core/stakes.gd")
const TurnClock = preload("res://game/turn_clock.gd")

signal log_line(text: String)
signal lobby_changed
signal session_finished(summary: Dictionary)

enum State { LOBBY, PLAYING, FINISHED, CLOSED }

const LOCAL_PEER := 1
const EMOTE_MIN := 1.0        # seconden tussen twee emotes van dezelfde speler
const MOOD_MIN := 1.5
const PEEK_MIN := 0.9         # seconden tussen twee bewuste kijkgebaar-berichten (review VT-044/133)
const HELLO_TIMEOUT := 5.0
const RATE_WINDOW := 1.0
const RATE_MAX := 30          # berichten per seconde per peer; daarboven: verbinding verbroken
const INVALID_MAX := 20       # ongeldige berichten per peer; daarboven: verbinding verbroken

var transport = null
var state := State.LOBBY
var table_name := "Velvet Table"
var max_players := 6
var small_blind := 5
var big_blind := 10
var start_stack := 1000
var num_bots := 0
var turn_time := 20.0             # PKR CLD-005: basisbeurt van de mens (was 30); tijdbank komt erbij
var reconnect_time := 60.0
var hand_pause := 3.0
var speed := 1.0
var tempo: int = Pacing.Speed.NORMAL   # "Game speed" van de host: denktijd van bots en pauzes (de host bepaalt het tempo)
var max_hands := 0
var bot_level := 1             # tafelniveau van de bots: 0 Relaxed, 1 Normal, 2 Sharp
var blind_every := 0           # oplopende blinds: elke zoveel handen x2 (0 = uit)
var peek_public := true        # bewust spieken (P) is voor de hele tafel te zien (review VT-044/133)
var rng_seed := -1
var version := ""
var record := false            # tests: bewaar per hand alle gatkaarten in history

var meta: Array = []           # per stoel: {kind, name, peer, token, conn, dc_at, last_seq, leaving}
var table
var hand
var bots := {}
var hands_played := 0
var expected_total := 0
var chip_violations := 0
var history := {}              # hand_no -> {stoel: [k1, k2]}
var summary := {}
var clock := 0.0
var lobby_id := ""

var _wait := 0.0
var _log_idx := 0
var _turn_key := ""
var _settle_left := 0.0      # wat de clients nog aan stem/gebaar van de vorige handeling afspelen (overlapt met denktijd)
var _bot_choice := {}          # beslissing van de bot die nu "nadenkt" (Pacing.think_time), voor beurt _bot_key
var _bot_key := ""
var _turn_deadline := 0.0
var _turn_bank := 0.0           # tijdbank voor de lopende menselijke beurt (seconden)
var _timeouts := {}             # stoel -> time-outs op rij (2 = automatisch SAT OUT)
var _peer_seat := {}           # peer -> stoel
var _pending := {}             # peer -> moment van verbinden (wacht op hello)
var _kick := {}                # peer -> moment van verbreken
var _rate := {}                # peer -> [venster-start, aantal]
var _invalid := {}             # peer -> aantal ongeldige berichten
var _local_client = null
var _local_inbox: Array = []
var _ui_rng := RandomNumberGenerator.new()
var _close_at := -1.0

# ------------------------------------------------------------------ openen / sluiten

## Opent de tafel (wachtkamer). transport mag null zijn (alleen lokale speler + bots).
## Geeft "" terug bij succes, anders een foutmelding.
func open(p_transport) -> String:
	meta = []
	for i in clampi(max_players, 2, Protocol.MAX_SEATS):
		meta.append(_empty_meta())
	max_players = meta.size()
	if rng_seed >= 0:
		_ui_rng.seed = rng_seed + 7
	else:
		_ui_rng.randomize()
	transport = p_transport
	if transport != null:
		transport.peer_connected.connect(_on_peer_connected)
		transport.peer_disconnected.connect(_on_peer_disconnected)
		transport.message_received.connect(_on_message)
		lobby_id = transport.host_lobby(_lobby_info())
		if lobby_id == "":
			var why: String = transport.get("last_error") if transport.get("last_error") != null else ""
			return why if why != "" else tr("Could not open the table")
	state = State.LOBBY
	_log("tafel '%s' geopend (%s), max %d spelers" % [table_name, lobby_id, max_players])
	return ""

func _empty_meta() -> Dictionary:
	return {"kind": "empty", "name": "", "peer": 0, "token": "", "conn": false, "dc_at": 0.0, "last_seq": 0, "leaving": false, "app": {}, "buy": -1, "given": false, "last_emote": -99.0, "last_mood": -99.0, "last_peek": -99.0}

## Koppelt de speler op deze pc (NetClient) zonder netwerk.
func attach_local(client) -> void:
	_local_client = client

func local_send(data: PackedByteArray) -> void:
	_local_inbox.append(data)

## Tafel sluiten: iedereen krijgt een duidelijke melding. De verbindingen blijven nog `linger` seconden
## open (tick blijft pollen), zodat het "closed"-bericht echt aankomt.
## De clients hangen op zodra ze dit lezen (is_closing() wordt dan false); `linger` is het uiterste voor wie niet antwoordt.
func close(reason := "", linger := 1.0) -> void:
	if reason == "":
		reason = tr("The host closed the table.")
	if state == State.CLOSED:
		return
	_to_all({"t": "closed", "reason": reason.left(200)})
	state = State.CLOSED
	_close_at = clock + linger
	if linger <= 0.0:
		_finish_close()
	_log("tafel gesloten: " + reason)

func _finish_close() -> void:
	_close_at = -1.0
	if transport != null:
		transport.leave_lobby()

func is_closing() -> bool:
	return state == State.CLOSED and _close_at >= 0.0

func _remote_peers() -> bool:
	return _pending.size() > 0 or _peer_seat.keys().any(func(p): return p != LOCAL_PEER)

# ------------------------------------------------------------------ instellingen en start

func set_settings(p_stack: int, p_bots: int, p_level := -1, p_blind_every := -1) -> void:
	if state != State.LOBBY:
		return
	start_stack = maxi(100, p_stack)
	var bb := maxi(10, int(round(start_stack / 100.0 / 5.0)) * 5)
	big_blind = bb
	small_blind = maxi(5, bb / 2)
	num_bots = clampi(p_bots, 0, max_players - human_count())
	if p_level >= 0:
		bot_level = clampi(p_level, 0, 2)
	if p_blind_every >= 0:
		blind_every = clampi(p_blind_every, 0, 100)
	_broadcast_lobby()

func human_count() -> int:
	var k := 0
	for m in meta:
		if m["kind"] == "human":
			k += 1
	return k

func can_start() -> bool:
	return state == State.LOBBY and human_count() + mini(num_bots, max_players - human_count()) >= 2

func start_game() -> bool:
	if not can_start():
		return false
	var rng
	if rng_seed >= 0:
		rng = RandomNumberGenerator.new()
		rng.seed = rng_seed
	else:
		rng = CryptoRng.new()
	table = PokerTable.new(rng, small_blind, big_blind)
	var human_models: Array = []
	for m in meta:
		if m["kind"] == "human":
			human_models.append(m["app"].get("md", -1))
	var names := AvatarAppearance.bot_names(human_models)     # niet de look van een mens en niet die van de dealer
	if rng_seed < 0:
		names.shuffle()
	names = BotProfiles.varied(names)       # zo verschillend mogelijke speelstijlen
	var bots_left := mini(num_bots, max_players - human_count())
	for i in meta.size():
		var m: Dictionary = meta[i]
		if m["kind"] == "empty" and bots_left > 0:
			bots_left -= 1
			m["kind"] = "bot"
			var person: String = names[bots.size() % names.size()]
			m["name"] = _unique_name(person)
			m["app"] = _bot_look(m["name"])
			m["conn"] = true
			var r := RandomNumberGenerator.new()
			r.seed = (rng_seed * 31 + i) if rng_seed >= 0 else randi()
			bots[i] = Bot.new(bots.size() % 3, r, person, bot_level)
		var occupied: bool = m["kind"] != "empty"
		table.add_seat(m["name"], stack_for(i) if occupied else 0)
	expected_total = table.total_chips()
	state = State.PLAYING
	hands_played = 0
	_wait = 0.5
	for p in _peer_seat:
		_send(p, _state_for(_peer_seat[p]))
	_broadcast_lobby()
	_log("spel gestart: %d spelers, blinds %d/%d, stack %d, niveau %d, blinds elke %d handen" % [table.players_with_chips(), small_blind, big_blind, start_stack, bot_level, blind_every])
	return true

## Waarmee deze stoel aanschuift: de startstack, of minder als de speler zelf meldt dat hij minder heeft ("buy" in hello). Nooit
## meer dan de startstack en nooit niets; oudere clients melden niets en krijgen de startstack.
func stack_for(i: int) -> int:
	var b: int = meta[i]["buy"]
	return clampi(b, 1, start_stack) if b >= 0 else start_stack

## Wie geen personage koos, krijgt er een dat nog niemand aan tafel heeft (ook geen bot of de dealer).
func _give_look(seat: int) -> void:
	var used: Array = []
	for i in meta.size():
		if i != seat and meta[i]["kind"] != "empty":
			used.append(meta[i]["app"].get("md", -1))
	var free := AvatarAppearance.bot_names(used)
	if free.is_empty():
		free = AvatarAppearance.bot_names()
	meta[seat]["app"] = AvatarAppearance.preset_by_name(free[seat % free.size()]).to_wire()
	meta[seat]["given"] = true

## Een eigen keuze gaat voor: heeft iemand die look toevallig gekregen, dan krijgt die een andere. Alleen in de wachtkamer;
## aan tafel verandert niemand meer van lichaam.
func _make_room(seat: int) -> void:
	if state != State.LOBBY:
		return
	for i in meta.size():
		if i != seat and meta[i]["given"] and meta[i]["app"].get("md", -1) == meta[seat]["app"].get("md", -1):
			_give_look(i)

func _bot_look(bot_name: String) -> Dictionary:
	var p = AvatarAppearance.preset_by_name(bot_name)
	if p == null:
		p = AvatarAppearance.presets()[0]
		p.name = bot_name
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return BotWear.dress(p, rng).to_wire()

func _unique_name(want: String) -> String:
	var name := want
	var k := 2
	while _name_taken(name):
		name = "%s %d" % [want, k]
		k += 1
	return name

func _name_taken(name: String) -> bool:
	for m in meta:
		if m["kind"] != "empty" and m["name"] == name:
			return true
	return false

# ------------------------------------------------------------------ tick

func tick(delta: float) -> void:
	clock += delta
	if transport != null and (state != State.CLOSED or _close_at >= 0.0):
		transport.poll(delta)
	if _close_at >= 0.0 and (clock >= _close_at or not _remote_peers()):
		_finish_close()
	while not _local_inbox.is_empty():
		_on_message(LOCAL_PEER, Protocol.decode(_local_inbox.pop_front(), Protocol.MAX_FROM_CLIENT))
	_housekeeping()
	if state != State.PLAYING:
		return
	if _wait > 0.0:
		_wait -= delta * speed
		if _wait > 0.0:
			return
	_step()

func _housekeeping() -> void:
	for p in _pending.keys():
		if clock - _pending[p] > HELLO_TIMEOUT:
			_pending.erase(p)
			_drop(p)
	for p in _kick.keys():
		if clock >= _kick[p]:
			_kick.erase(p)
			_drop(p)
	if state == State.PLAYING:
		for i in meta.size():
			var m: Dictionary = meta[i]
			if m["kind"] == "human" and not m["conn"] and not m["leaving"] and clock - m["dc_at"] > reconnect_time:
				m["leaving"] = true
				_info(tr("%s did not come back and leaves the table after this hand.") % m["name"])
				if hand == null or (hand.is_over() and _runout.is_empty()):
					_remove_leavers()

func _drop(p: int) -> void:
	if transport != null and p != LOCAL_PEER:
		transport.disconnect_peer(p)

# ------------------------------------------------------------------ verbindingen

func _on_peer_connected(p: int) -> void:
	_pending[p] = clock

func _on_peer_disconnected(p: int) -> void:
	_pending.erase(p)
	_rate.erase(p)
	_invalid.erase(p)
	_kick.erase(p)
	if not _peer_seat.has(p):
		return
	var seat: int = _peer_seat[p]
	_peer_seat.erase(p)
	var m: Dictionary = meta[seat]
	if m["peer"] != p:
		return
	if state == State.LOBBY:
		_info(tr("%s left the waiting room.") % m["name"])
		meta[seat] = _empty_meta()
	else:
		m["conn"] = false
		m["dc_at"] = clock
		m["peer"] = 0
		if not m["leaving"] and state != State.CLOSED:
			_info(tr("%s lost connection (%d s to return).") % [m["name"], int(reconnect_time)])
	_broadcast_lobby()

func _on_message(p: int, raw: Dictionary) -> void:
	if state == State.CLOSED:
		return
	if not _rate_ok(p):
		return
	var msg := Protocol.validate(raw, false)
	if msg.is_empty():
		_invalid[p] = _invalid.get(p, 0) + 1
		if _invalid[p] > INVALID_MAX:
			_log("peer %d stuurt rommel; verbinding verbroken" % p)
			_drop(p)
		return
	match msg["t"]:
		"hello": _on_hello(p, msg)
		"action": _on_action(p, msg)
		"chat": _on_chat(p, msg)
		"mood": _on_social(p, msg)
		"emote": _on_social(p, msg)
		"peek": _on_peek(p)
		"bye": _on_bye(p)

func _rate_ok(p: int) -> bool:
	if p == LOCAL_PEER:
		return true
	var r: Array = _rate.get(p, [clock, 0])
	if clock - r[0] > RATE_WINDOW:
		r = [clock, 0]
	r[1] += 1
	_rate[p] = r
	if r[1] > RATE_MAX:
		if r[1] == RATE_MAX + 1:
			_log("peer %d stuurt te veel berichten; verbinding verbroken" % p)
			_drop(p)
		return false
	return true

func _reject(p: int, code: String, reason: String) -> void:
	_send(p, {"t": "reject", "code": code, "reason": reason})
	_pending.erase(p)
	_kick[p] = clock + 0.5

func _on_hello(p: int, msg: Dictionary) -> void:
	if _peer_seat.has(p):
		return
	if msg["game"] != Protocol.GAME_ID:
		_reject(p, "game", tr("This is not a Velvet Table table."))
		return
	if msg["proto"] != Protocol.PROTO:
		_reject(p, "proto", tr("Different version: the host uses protocol %d, you use %d. Please update Velvet Table.") % [Protocol.PROTO, msg["proto"]])
		return
	if state == State.FINISHED or state == State.CLOSED:
		_reject(p, "closed", tr("This table has ended."))
		return
	var token: String = msg.get("token", "")
	var seat := -1
	var back := false
	if token != "":
		for i in meta.size():
			if meta[i]["kind"] == "human" and meta[i]["token"] == token:
				seat = i
				back = true
	if seat >= 0 and meta[seat]["conn"] and meta[seat]["peer"] != p:
		# oude verbinding van dezelfde speler: die vervalt
		var old: int = meta[seat]["peer"]
		_peer_seat.erase(old)
		_drop(old)
	if seat < 0:
		for i in meta.size():
			if meta[i]["kind"] == "empty":
				seat = i
				break
		if seat < 0:
			_reject(p, "full", tr("The table is full."))
			return
		var m := _empty_meta()
		m["kind"] = "human"
		m["name"] = _unique_name(Protocol.clean_name(msg["name"]))
		m["buy"] = msg.get("buy", -1)
		m["token"] = Crypto.new().generate_random_bytes(16).hex_encode()
		meta[seat] = m
		if state == State.PLAYING:
			# meedoen tussen handen: de stoel krijgt een startstack en speelt vanaf de volgende hand mee
			table.seats[seat].name = m["name"]
			table.seats[seat].stack = stack_for(seat)
			expected_total += stack_for(seat)
	var mm: Dictionary = meta[seat]
	mm["pace"] = int(msg.get("pace", 0))
	if msg.has("app"):
		mm["app"] = msg["app"]
		mm["given"] = false
		_make_room(seat)
	elif mm["app"].is_empty():
		_give_look(seat)
	_pending.erase(p)
	_peer_seat[p] = seat
	mm["peer"] = p
	mm["conn"] = true
	mm["leaving"] = false
	_timeouts.erase(seat)
	if table != null and seat < table.seats.size():
		table.seats[seat].sit_out = false      # terug aan tafel na verbinden/SAT OUT
	mm["last_seq"] = 0 if not back else mm["last_seq"]
	_send(p, {"t": "welcome", "proto": Protocol.PROTO, "seat": seat, "token": mm["token"], "table": table_name, "max": max_players})
	if state == State.PLAYING:
		_send(p, _state_for(seat))
		if not _runout.is_empty() and not _runout_show.is_empty():
			_send(p, _runout_show)      # terug midden in een runout: de handen liggen al open
		if hand != null and not hand.is_over() and hand.current == seat:
			_turn_key = ""      # beurt opnieuw aanbieden aan de teruggekeerde speler
	_info((tr("%s is back at the table.") if back else tr("%s joins the table.")) % mm["name"])
	_broadcast_lobby()

func _on_bye(p: int) -> void:
	if not _peer_seat.has(p):
		return
	var seat: int = _peer_seat[p]
	if state == State.PLAYING:
		meta[seat]["leaving"] = true
		meta[seat]["told"] = true
		_info(tr("%s left the table.") % meta[seat]["name"])      # nu, niet pas als de hand klaar is
	_on_peer_disconnected(p)
	_drop(p)

func _on_chat(p: int, msg: Dictionary) -> void:
	if not _peer_seat.has(p):
		return
	var text := Protocol.clean_text(msg["text"], Protocol.MAX_CHAT)
	if text == "":
		return
	var seat: int = _peer_seat[p]
	_to_all({"t": "chat", "s": seat, "name": meta[seat]["name"], "text": text})

## Bewust opnieuw kijken (review VT-044): openbaar kijkgebaar, net als stemming en emote per speler gelimiteerd.
## Alleen als de tafelregel publiek spieken zegt (VT-133); de host ziet nooit kaarten van deze handeling.
func _on_peek(p: int) -> void:
	if not _peer_seat.has(p) or state != State.PLAYING or not peek_public:
		return
	var seat: int = _peer_seat[p]
	var m: Dictionary = meta[seat]
	if clock - m["last_peek"] < PEEK_MIN:
		return
	m["last_peek"] = clock
	_to_all({"t": "peek", "s": seat})

## Stemming of emote van een speler: gevalideerd, per speler gelimiteerd (te snel = stilzwijgend genegeerd) en doorgestuurd.
func _on_social(p: int, msg: Dictionary) -> void:
	if not _peer_seat.has(p) or state != State.PLAYING:
		return
	var seat: int = _peer_seat[p]
	var m: Dictionary = meta[seat]
	if msg["t"] == "mood":
		if not AvatarSocial.mood_ok(msg["m"]) or clock - m["last_mood"] < MOOD_MIN:
			return
		m["last_mood"] = clock
		_to_all({"t": "mood", "s": seat, "m": msg["m"]})
	else:
		if not AvatarSocial.emote_ok(msg["e"]) or clock - m["last_emote"] < EMOTE_MIN:
			return
		m["last_emote"] = clock
		var out := {"t": "emote", "s": seat, "e": msg["e"]}
		if msg.has("lv"):
			out["lv"] = AvatarSocial.clean_level(msg["lv"])
		_to_all(out)

func _on_action(p: int, msg: Dictionary) -> void:
	if not _peer_seat.has(p):
		return
	var seat: int = _peer_seat[p]
	var m: Dictionary = meta[seat]
	if msg["seq"] <= m["last_seq"]:
		return          # dubbel of oud
	m["last_seq"] = msg["seq"]
	if state != State.PLAYING or hand == null or hand.is_over() or hand.current != seat or _turn_key != _key(seat):
		_send(p, {"t": "nack", "seq": msg["seq"], "reason": tr("It is not your turn.")})
		return
	var choice := {"action": msg["a"], "amount": msg.get("n", 0)}
	if not Protocol.ACTIONS.has(msg["a"]) or not _legal(seat, choice):
		_send(p, {"t": "nack", "seq": msg["seq"], "reason": tr("That action is not available right now.")})
		return
	_timeouts.erase(seat)        # een echte actie breekt de time-outreeks
	_apply(seat, choice)

# ------------------------------------------------------------------ spelverloop

func _key(seat: int) -> String:
	return "%d:%d:%d" % [hands_played, seat, hand.action_log.size()]

func _step() -> void:
	if not _runout.is_empty():
		_runout_step()
		return
	if hand == null or hand.is_over():
		_start_hand()
		return
	var i: int = hand.current
	var m: Dictionary = meta[i]
	var key := _key(i)
	if _turn_key != key:
		_turn_key = key
		# PKR CLD-005: basisbeurt + tijdbank (30 s start, +5 per 10 handen, max 60). Zonder protocolwijziging:
		# de bestaande ms-tijd in het turn-bericht bevat het totaal, zodat de client-HUD dezelfde klok toont.
		_turn_bank = TurnClock.bank_cap(hands_played) if m["kind"] == "human" else 0.0
		_turn_deadline = clock + turn_time + _turn_bank
		_send_turn(i)
		if m["kind"] == "bot":
			# eerst beslissen, dan zo lang nadenken als bij die beslissing past (alleen hier, op de host)
			_bot_choice = bots[i].decide(hand, i)
			_bot_key = key
			# nadenken terwijl de clients de vorige handeling nog uitspreken (zoals lokaal in TableController)
			_wait = maxf(Pacing.think_time(_bot_choice, hand.legal_actions(i), hand.pot_total(), hand.seats[i].stack, big_blind,
				bots[i].style, _ui_rng, tempo, Pacing.checks_this_street(hand.action_log)), _settle_left)
			_settle_left = 0.0
		return
	if m["kind"] == "bot":
		var choice: Dictionary = _bot_choice if _bot_key == key and not _bot_choice.is_empty() else bots[i].decide(hand, i)
		_bot_choice = {}
		_apply(i, choice)
	elif not m["conn"] or m["kind"] != "human":
		_auto(i, false)
	elif clock >= _turn_deadline:
		_auto(i, true)

func _auto(i: int, timeout: bool) -> void:
	var can_check: bool = hand.legal_actions(i)["can_check"]
	var fold: bool = meta[i]["leaving"] or not can_check
	if timeout:
		_info((tr("Time is up for %s: automatic fold.") if fold else tr("Time is up for %s: automatic check.")) % meta[i]["name"])
		var streak: int = int(_timeouts.get(i, 0)) + 1
		_timeouts[i] = streak
		# PKR CLD-005: twee time-outs op rij -> speler zit uit (geen kaarten, blinds of beurt meer; volgende handen
		# slaan hem over via het bestaande `in_hand`-veld in het hand-bericht). Opnieuw verbinden zet hem terug aan.
		if streak >= TurnClock.TIMEOUTS_TO_AWAY and meta[i]["kind"] == "human" and table != null and i < table.seats.size():
			if not table.seats[i].sit_out:
				table.seats[i].sit_out = true
				_info(tr("%s is sitting out after repeated time-outs.") % meta[i]["name"])
	_apply(i, {"action": "fold" if fold else "check"})

func _legal(i: int, choice: Dictionary) -> bool:
	var lg: Dictionary = hand.legal_actions(i)
	var amount: int = choice.get("amount", 0)
	match choice.get("action", ""):
		"fold": return true
		"check": return lg["can_check"]
		"call": return lg["can_call"]
		"allin": return lg["can_raise"] or lg["can_call"]
		"bet", "raise":
			return lg["can_raise"] and choice["action"] == lg["kind"] \
				and amount >= lg["min_raise_to"] and amount <= lg["max_raise_to"]
	return false

func _apply(i: int, choice: Dictionary) -> void:
	if not _legal(i, choice):
		choice = {"action": "check" if hand.legal_actions(i)["can_check"] else "fold"}
	if not hand.act(i, choice.get("action", "fold"), choice.get("amount", 0)):
		if not hand.act(i, "check"):
			hand.act(i, "fold")
	_turn_key = ""
	_flush_events()

func _send_turn(i: int) -> void:
	var ms := int((turn_time + _turn_bank) * 1000.0) if meta[i]["kind"] == "human" else 0
	for p in _peer_seat:
		var msg := {"t": "turn", "s": i, "ms": ms}
		if _peer_seat[p] == i:
			msg["legal"] = hand.legal_actions(i)
			msg["cur_bet"] = hand.current_bet
			msg["last_raise"] = hand.last_raise
		_send(p, msg)

func _start_hand() -> void:
	_remove_leavers()
	if max_hands > 0 and hands_played >= max_hands:
		_end("klaar")
		return
	if table.players_with_chips() < 2:
		_end("winnaar")
		return
	if blind_every > 0 and hands_played > 0 and hands_played % blind_every == 0:
		_raise_blinds()
	hand = table.begin_hand()
	if hand == null:
		_end("winnaar")
		return
	hands_played += 1
	_log_idx = 0
	_turn_key = ""
	_settle_left = 0.0
	var in_hand: Array = []
	var names: Array = []
	for s in table.seats:
		in_hand.append(1 if s.in_hand else 0)
		names.append(s.name)
	if record:
		var holes := {}
		for i in table.seats.size():
			holes[i] = table.seats[i].hole.duplicate()
		history[hands_played] = holes
	for p in _peer_seat:
		_send(p, _hand_msg(_peer_seat[p], in_hand, names))
	_log("hand %d: knop=%d stacks=%s" % [hands_played, hand.button, str(hand.start_stacks)])
	_wait = Protocol.PACE_HAND_START
	_flush_events()

## Oplopende blinds: verdubbel de blinds (toernooistijl). De clients krijgen de nieuwe blinds mee in het hand-bericht.
func _raise_blinds() -> void:
	small_blind *= 2
	big_blind *= 2
	if table != null:
		table.small_blind = small_blind
		table.big_blind = big_blind
	_info(tr("Blinds up: %d/%d.") % [small_blind, big_blind])
	_broadcast_lobby()

## Het start-bericht van een hand voor één stoel: alleen de eigen gatkaarten.
func _hand_msg(seat: int, in_hand: Array, names: Array) -> Dictionary:
	var hole: Array = []
	if seat >= 0 and seat < table.seats.size() and table.seats[seat].in_hand:
		hole = table.seats[seat].hole.duplicate()
	return {"t": "hand", "no": hands_played, "button": hand.button, "stacks": hand.start_stacks.duplicate(),
		"in_hand": in_hand, "names": names, "hole": hole, "sb": small_blind, "bb": big_blind}

func _flush_events() -> void:
	var w0 := _wait
	var lead := 0.0       # als daarna een mens aan de beurt is: alleen deze korte pauzes (zie Pacing.human_next_pause)
	while _log_idx < hand.action_log.size():
		var e: Dictionary = hand.action_log[_log_idx]
		_log_idx += 1
		var t: String = e["t"]
		if Protocol.ENTRY_KINDS.has(t):
			var msg := {"t": "act", "s": e["seat"], "a": t, "n": int(e.get("amount", 0))}
			if e.has("to"):
				msg["to"] = e["to"]
			_to_all(msg)
			# de clients tonen het label, het gebaar en de stem: zoveel tijd krijgen ze voordat de volgende aan de beurt is
			_wait += maxf(Protocol.PACE_ACTION, Pacing.action_pause(t, tempo))
			_settle_left = Pacing.action_settle_estimate(t, tempo) * 0.6
			lead += Pacing.human_next_pause(t)
			if t in ["allin", "call"] and hand.seats[e["seat"]].all_in:
				var soft := Runout.soften(_stakes())
				_wait += Runout.ALLIN_HOLD * soft      # even stilte na een all-in
				lead += Runout.ALLIN_HUMAN_HOLD * soft
		elif t == "street" and Runout.pending(hand.action_log, _log_idx - 1):
			_start_runout(_log_idx - 1)
			return
		elif t == "street":
			_to_all({"t": "board", "ph": e["phase"], "c": e["cards"].duplicate()})
			_wait += Protocol.PACE_SWEEP + _settle_left + maxf(Protocol.PACE_FLOP if e["cards"].size() == 3 else Protocol.PACE_STREET, Pacing.board_pause(e["cards"].size(), tempo))
			_settle_left = maxf(0.0, Pacing.board_settle_estimate(e["cards"].size(), tempo) - Pacing.board_pause(e["cards"].size(), tempo))
			lead += Protocol.PACE_SWEEP + Pacing.human_board_pause(e["cards"].size())
	if hand.is_over():
		_finish_hand()
	elif _human_next():
		# nooit de mens blokkeren: zijn beurt gaat meteen uit, de clients spelen stem en gebaar gewoon verder af
		_wait = minf(_wait, w0 + lead)
		_settle_left = 0.0

## Is een verbonden mens als volgende aan de beurt (dan wacht de host niet op stemmen en gebaren bij de clients)?
func _human_next() -> bool:
	if hand == null or hand.is_over():
		return false
	var m: Dictionary = meta[hand.current]
	return m["kind"] == "human" and m["conn"] and not m.get("leaving", false)

# ------------------------------------------------------------------ all-in-runout

## Niemand kan meer inzetten: het model heeft de hand al uitgespeeld, maar de clients krijgen elke kaart pas op het
## moment dat hij open gaat. Eerst "show" (alle handen), dan elke straat na een adempauze, dan de uitslag.
var _runout: Array = []          # nog te versturen straten (action_log-regels); de laatste stap (leeg) is de uitslag
var _runout_show := {}           # het verstuurde "show"-bericht ({} = de handen zijn nog dicht)
var _runout_board: Array = []    # bordkaarten die de clients al hebben

## Belang van de lopende hand (core/stakes.gd), zoals de clients het zelf ook uitrekenen. Speelt er iemand mee met een versie
## die geen korte runout kent, dan 1: het oude tempo.
func _stakes() -> float:
	if not _brisk():
		return 1.0
	var humans: Array = range(meta.size()).filter(func(i): return meta[i]["kind"] == "human")
	return Stakes.of(table.seats, table.big_blind, humans, hand.result["payouts"] if hand.is_over() else [])

func _brisk() -> bool:
	return meta.all(func(m): return m["kind"] != "human" or not m["conn"] or int(m.get("pace", 0)) >= 1)

## Pauze na de uitslag. Pasten alle mensen, dan korter: hun uitbetaling loopt versneld.
func _gap(res: Dictionary) -> float:
	if not _brisk():
		return hand_pause
	var sat_out := true
	for i in meta.size():
		if meta[i]["kind"] == "human" and meta[i]["conn"] and table.seats[i].in_hand and not table.seats[i].folded:
			sat_out = false
	return Pacing.hand_gap(hand_pause, res.get("showdown", false), _stakes(), sat_out) + (hand_pause / 3.0 if sat_out else 0.0)

func _start_runout(idx: int) -> void:
	_runout.clear()
	for k in range(idx, hand.action_log.size()):
		if hand.action_log[k]["t"] == "street":
			_runout.append(hand.action_log[k])
	_runout.append({})
	_log_idx = hand.action_log.size()
	_runout_show = {}
	_runout_board = hand.board.slice(0, hand.board.size())
	for e in _runout:
		_runout_board.resize(_runout_board.size() - e.get("cards", []).size())
	_wait += _settle_left
	_settle_left = 0.0

func _runout_step() -> void:
	var fast := _fast_runout()
	if _runout_show.is_empty():
		_runout_show = _show_msg(_runout_board)
		_to_all(_runout_show)
		var s := _stakes()
		_wait = Protocol.PACE_SWEEP + (Showdown.duration(_runout_show["hands"].size()) + 0.3) * Showdown.rate(s) + Runout.OPEN_PAUSE * Runout.soften(s) + Runout.breath(_runout[0].get("phase", 2), s)
		if fast:
			_wait = Protocol.net_runout(_wait)
		return
	var e: Dictionary = _runout.pop_front()
	if e.is_empty():
		# nog eens "show", nu met de handnamen bij het hele bord: clients tot en met v0.3.5 nemen de naam daaruit over
		_to_all(_show_msg(hand.board))
		_wait = 0.0
		_runout_show = {}
		_send_result()
		return
	_runout_board.append_array(e["cards"])
	_to_all({"t": "board", "ph": e["phase"], "c": e["cards"].duplicate()})
	var st := _stakes()
	if Runout.waits_for_dealer(st):
		_wait = Protocol.PACE_SWEEP + maxf(Pacing.board_settle_estimate(e["cards"].size(), tempo), Protocol.PACE_STREET)
	else:
		_wait = (Runout.street_secs(e["cards"].size()) + Runout.NET_LAND) * Pacing.pause_factor(tempo)
	_wait += Runout.RIVER_HOLD * Runout.soften(st) if _runout[0].is_empty() else Runout.breath(_runout[0]["phase"], st)
	if fast:
		_wait = Protocol.net_runout(_wait)

## Speelt iedereen aan tafel het snelle LAN-runouttempo (protocol 4, pace >= PACE)?
func _fast_runout() -> bool:
	return _brisk() and meta.all(func(m): return m["kind"] != "human" or not m["conn"] or int(m.get("pace", 0)) >= Protocol.PACE)

## Alle handen die de showdown halen, in showvolgorde (laatste agressor eerst, met de klok mee), met de handnaam bij
## `board` (het bord dat dan open ligt).
func _show_msg(board: Array) -> Dictionary:
	var active: Array = []
	var holes := {}
	for i in table.seats.size():
		if table.seats[i].active():
			active.append(i)
			holes[i] = table.seats[i].hole
	var names: Dictionary = Runout.names(holes, board)
	var shown: Array = []
	for i in Showdown.order(active, table.seats.size(), hand.button, hand.last_aggressor):
		var d: String = names.get(i, "")
		shown.append({"s": i, "c": table.seats[i].hole.duplicate(), "d": (d if d != "" else tr("All-in")).left(40)})
	return {"t": "show", "hands": shown}

func _finish_hand() -> void:
	var res: Dictionary = hand.result
	_wait += Protocol.PACE_SWEEP + _settle_left
	_settle_left = 0.0
	if res.get("showdown", false):
		var msg := _show_msg(hand.board)
		_to_all(msg)
		_wait += Showdown.duration(msg["hands"].size()) + 0.3
	_send_result()

func _send_result() -> void:
	var res: Dictionary = hand.result
	var desc: Array = []
	for i in table.seats.size():
		desc.append(str(res["descriptions"].get(i, "")).left(40))
	_to_all({"t": "result", "payouts": res["payouts"].duplicate(), "stacks": _stacks(), "board": hand.board.duplicate(),
		"showdown": res.get("showdown", false), "desc": desc, "refund": res.get("refunds", [])})
	if table.total_chips() != expected_total:
		chip_violations += 1
		push_error("NetHost: fiches kloppen niet: %d, verwacht %d" % [table.total_chips(), expected_total])
	_wait += _gap(res) + _moment_pause(res)
	_log("hand %d klaar: payouts=%s stacks=%s" % [hands_played, str(res["payouts"]), str(_stacks())])

## Een client speelt de uitslag pas af als zijn tafel zover is (river laten landen, kaarten omdraaien): zoveel later (s).
const MOMENT_SLACK := 1.5

## Extra pauze na een grote pot of een uitschakeling, zodat het moment aan de tafels van de spelers past.
func _moment_pause(res: Dictionary) -> float:
	if hand_pause < 2.0:
		return 0.0              # snelle tests
	var put: Array = []
	for s in table.seats:
		put.append(s.total)
	var m := BigMoment.read(res, put, _stacks(), table.big_blind)
	var own: bool = m["winner"] >= 0 and meta[m["winner"]]["kind"] == "human"
	return maxf(0.0, BigMoment.estimate(m, own, _stakes()) + MOMENT_SLACK - _gap(res)) if BigMoment.is_moment(m) else 0.0

func _remove_leavers() -> void:
	var changed := false
	for i in meta.size():
		var m: Dictionary = meta[i]
		if m["kind"] == "human" and not m["conn"] and (m["leaving"] or clock - m["dc_at"] > reconnect_time):
			if table != null:
				expected_total -= table.seats[i].stack      # de fiches gaan met de speler mee
				table.seats[i].stack = 0
				table.seats[i].name = ""
			if not m.get("told", false):
				_info(tr("%s left the table.") % m["name"])
			meta[i] = _empty_meta()
			changed = true
	if changed:
		_broadcast_lobby()

func _end(reason: String) -> void:
	state = State.FINISHED
	var stacks := _stacks()
	var total: int = table.total_chips()
	summary = {"hands": hands_played, "total": total, "expected": expected_total, "violations": chip_violations,
		"reason": reason, "stacks": stacks, "ok": total == expected_total and chip_violations == 0}
	_to_all({"t": "end", "reason": reason, "hands": hands_played, "stacks": stacks})
	_broadcast_lobby()
	_log("SESSIE KLAAR (host): %s" % JSON.stringify(summary))
	session_finished.emit(summary)

## Alle fiches aan tafel: stacks plus wat er in een lopende hand in de pot zit.
func chips_on_table() -> int:
	var t: int = table.total_chips()
	if hand != null and not hand.is_over():
		t += hand.pot_total()
	return t

func _stacks() -> Array:
	var out: Array = []
	for s in table.seats:
		out.append(s.stack)
	return out

## Stack zoals iedereen hem mag zien: tijdens een runout nog zonder de uitbetaling (die zou de uitslag verklappen).
func _public_stack(i: int) -> int:
	var st: int = table.seats[i].stack
	return st - int(hand.result["payouts"][i]) if not _runout.is_empty() else st

## Volledige toestand voor één stoel (bij start, meedoen en terugkomen). Alleen de eigen gatkaarten.
func _state_for(seat: int) -> Dictionary:
	var active: bool = hand != null and (not hand.is_over() or not _runout.is_empty())
	var ps: Array = []
	for i in table.seats.size():
		var s = table.seats[i]
		ps.append({"name": s.name, "kind": meta[i]["kind"], "conn": meta[i]["conn"], "stack": _public_stack(i),
			"bet": s.bet if active else 0, "total": s.total if active else 0, "in_hand": active and s.in_hand,
			"folded": active and s.folded, "all_in": active and s.all_in}.merged(_app_field(i)))
	var hole: Array = []
	if active and seat >= 0 and table.seats[seat].in_hand:
		hole = table.seats[seat].hole.duplicate()
	return {"t": "state", "you": seat, "hand_no": hands_played, "active": active,
		"button": maxi(table.button, 0), "sb": small_blind, "bb": big_blind,
		"board": (hand.board if _runout.is_empty() else _runout_board).duplicate() if active else [], "hole": hole,
		"current": hand.current if active else -1, "cur_bet": hand.current_bet if active else 0,
		"last_raise": hand.last_raise if active else big_blind, "seats": ps}

# ------------------------------------------------------------------ versturen

func _send(p: int, msg: Dictionary) -> void:
	if p == LOCAL_PEER and _local_client != null:
		_local_client.receive_bytes(Protocol.encode(msg))
	elif transport != null and p != LOCAL_PEER:
		transport.send_message(p, msg)

func _to_all(msg: Dictionary) -> void:
	for p in _peer_seat:
		_send(p, msg)

func _info(text: String) -> void:
	_log(text)
	_to_all({"t": "info", "text": text.left(200)})

func _log(text: String) -> void:
	log_line.emit(text)

func _lobby_info() -> Dictionary:
	var players := 0
	for m in meta:
		if m["kind"] != "empty":
			players += 1
	return {"name": table_name, "game": Protocol.GAME_ID, "proto": Protocol.PROTO, "max_players": max_players,
		"players": players, "sb": small_blind, "bb": big_blind, "ver": version, "started": state != State.LOBBY}

func _app_field(i: int) -> Dictionary:
	var a: Dictionary = meta[i]["app"]
	return {"app": a} if not a.is_empty() else {}

func lobby_msg() -> Dictionary:
	var players: Array = []
	for i in meta.size():
		var m: Dictionary = meta[i]
		if m["kind"] == "empty":
			continue
		var st: int = _public_stack(i) if table != null else stack_for(i)
		players.append({"seat": i, "name": m["name"], "kind": m["kind"], "conn": m["conn"], "stack": st}.merged(_app_field(i)))
	return {"t": "lobby", "name": table_name, "max": max_players, "sb": small_blind, "bb": big_blind,
		"stack": start_stack, "bots": num_bots, "started": state != State.LOBBY, "players": players,
		"level": bot_level, "blind_every": blind_every, "peek": peek_public}

func _broadcast_lobby() -> void:
	_to_all(lobby_msg())
	if transport != null and state != State.CLOSED:
		transport.update_lobby_info(_lobby_info())
	lobby_changed.emit()
