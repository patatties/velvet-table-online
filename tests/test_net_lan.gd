extends "case_base.gd"
## Integratietests LAN: host (met eigen lokale speler) + 2 clients via ENet op 127.0.0.1, alles in dit proces.
## Clients spelen via bot-logica (autoplay). Controleert chipbehoud, gelijke publieke toestand, dat clients
## nooit andermans kaarten kregen vóór de showdown, disconnect/reconnect, weigering bij ander proto,
## rommelberichten en het wegvallen van de host. Alles op loopback (geen firewall-prompt).

const Protocol = preload("res://net/protocol.gd")
const NetHost = preload("res://net/net_host.gd")
const NetClient = preload("res://net/net_client.gd")
const Enet = preload("res://net/enet_transport.gd")
const NetSession = preload("res://net/net_session.gd")
const NetTable = preload("res://game/net_table_controller.gd")
const SessionStats = preload("res://game/session_stats.gd")
const Hud = preload("res://game/hud.gd")
const BotProfiles = preload("res://core/bot_profiles.gd")

## Poorten per test willekeurig en vrij (free_udp_port), zodat parallelle Godot-runs niet botsen.
var _port := 0
var _disc := 0

func _pick_ports() -> void:
	_port = free_udp_port()
	_disc = free_udp_port([_port])

func _factory() -> Callable:
	var port := _port
	return func():
		var t := Enet.new()
		t.bind_address = "127.0.0.1"
		t.port = port
		t.discovery_port = _disc
		return t

## Laat host en clients draaien (echte tijd) tot until() waar is of max_s verstreken is.
func _pump(host, clients: Array, max_s: float, until: Callable) -> bool:
	var t0 := Time.get_ticks_msec()
	var last := t0
	while Time.get_ticks_msec() - t0 < int(max_s * 1000.0):
		var now := Time.get_ticks_msec()
		var dt := (now - last) / 1000.0
		last = now
		if host != null:
			host.tick(dt)
		for c in clients:
			c.tick(dt)
		if until.call():
			return true
		OS.delay_msec(1)
	return false

func _make_host(bots: int, max_players := 4):
	var host := NetHost.new()
	host.table_name = "Testtafel"
	host.max_players = max_players
	host.num_bots = bots
	host.speed = 60.0
	host.hand_pause = 0.3
	host.turn_time = 5.0
	host.reconnect_time = 60.0
	host.rng_seed = 5
	host.record = true
	host.version = "test"
	var err: String = host.open(_factory().call())
	assert_eq(err, "", "host opent op loopback")
	return host

func _client(name: String):
	var c := NetClient.new()
	c.player_name = name
	c.autoplay = true
	c.record = true
	c.reconnect_window = 8.0
	return c

## Kan er echt niemand meer inzetten? Hooguit een speler met fiches over, en die heeft de hoogste inzet gecalld.
func _betting_closed(chips: Dictionary, bets: Dictionary, folded: Dictionary) -> bool:
	var top := 0
	for i in bets:
		top = maxi(top, bets[i])
	var able := 0
	for i in chips:
		if not folded.has(i) and chips[i] > 0:
			able += 1
			if bets[i] < top:
				return false
	return able <= 1

## Controleert dat een client nooit gatkaarten van anderen kreeg behalve in "show", en dat "show" alleen
## spelers bevat die niet gepast hebben en pas komt als het bord compleet is.
func _check_no_leaks(c, host) -> int:
	var leaks := 0
	var hand_no := 0
	var folded := {}
	var board_n := 0
	var my_hole: Array = []
	var chips := {}
	var bets := {}
	for msg in c.received:
		match msg["t"]:
			"hand":
				hand_no = msg["no"]
				folded = {}
				board_n = 0
				my_hole = host.history[hand_no][c.seat] if host.history.has(hand_no) else []
				chips = {}
				bets = {}
				for i in msg["stacks"].size():
					if msg["in_hand"][i] == 1:
						chips[i] = int(msg["stacks"][i])
						bets[i] = 0
				if msg["in_hand"][c.seat] == 1:
					if msg["hole"] != my_hole:
						leaks += 1
				elif not msg["hole"].is_empty():
					leaks += 1
			"state":
				# snapshot midden in een hand (start of terugkomen): daarna gaat de hand gewoon verder
				hand_no = msg["hand_no"]
				board_n = msg["board"].size()
				folded = {}
				chips = {}
				bets = {}
				for i in msg["seats"].size():
					if msg["seats"][i]["in_hand"]:
						chips[i] = int(msg["seats"][i]["stack"])
						bets[i] = int(msg["seats"][i]["bet"])
					if msg["seats"][i]["folded"]:
						folded[i] = true
				if msg["active"] and msg["hole"].size() > 0:
					if host.history.has(msg["hand_no"]) and msg["hole"] != host.history[msg["hand_no"]][msg["you"]]:
						leaks += 1
			"act":
				if msg["a"] == "fold":
					folded[msg["s"]] = true
				chips[msg["s"]] = chips.get(msg["s"], 0) - int(msg["n"])
				bets[msg["s"]] = bets.get(msg["s"], 0) + int(msg["n"])
			"board":
				for i in bets:
					bets[i] = 0
				board_n += msg["c"].size()
			"show":
				# voor het bord compleet is alleen als niemand meer kan inzetten (all-in-runout, core/runout.gd)
				if board_n != 5 and not _betting_closed(chips, bets, folded):
					leaks += 1
				for h in msg["hands"]:
					if folded.has(h["s"]):
						leaks += 1
					if host.history.has(hand_no) and h["c"] != host.history[hand_no][h["s"]]:
						leaks += 1
	return leaks

func test_lan_host_twee_clients_spelen_handen_met_reconnect() -> void:
	_pick_ports()
	var host = _make_host(1)
	var me = _client("Host")
	me.connect_local(host)
	# LAN-ontdekking: een luisteraar ziet de tafel via de beacon
	var finder = _factory().call()
	finder.list_lobbies()
	var found := _pump(host, [], 4.0, func():
		finder.poll(0.016)
		return finder.list_lobbies().size() > 0)
	assert_true(found, "tafel gevonden via LAN-beacon")
	if found:
		var lob: Dictionary = finder.list_lobbies()[0]
		assert_eq(lob["name"], "Testtafel")
		assert_eq(lob["game"], Protocol.GAME_ID)
		assert_true(lob["compatible"], "zelfde proto")
		assert_eq(lob["id"], "127.0.0.1:%d" % _port)
	finder.stop_discovery()

	var a = _client("Anna")
	var b = _client("Bram")
	assert_eq(a.connect_remote("127.0.0.1:%d" % _port, _factory()), OK)
	assert_eq(b.connect_remote("127.0.0.1:%d" % _port, _factory()), OK)
	var clients := [me, a, b]
	var joined := _pump(host, clients, 6.0, func(): return host.human_count() == 3 and a.status == "waiting" and b.status == "waiting")
	assert_true(joined, "beide clients in de wachtkamer (status a=%s b=%s)" % [a.status, b.status])
	_pump(host, clients, 0.3, func(): return false)
	assert_eq(a.lobby.get("players", []).size(), 3, "wachtkamer toont 3 spelers")
	assert_true(a.seat != b.seat and a.seat >= 0 and b.seat >= 0, "eigen stoelen")

	host.max_hands = 12
	assert_true(host.start_game(), "host start")
	var mid := _pump(host, clients, 30.0, func(): return host.hands_played >= 4)
	assert_true(mid, "4 handen gespeeld")

	# disconnect: B valt weg en verbindt vanzelf opnieuw met hetzelfde token
	var b_seat: int = b.seat
	b.simulate_drop()
	_pump(host, clients, 3.0, func(): return not host.meta[b_seat]["conn"])
	assert_true(not host.meta[b_seat]["conn"], "host ziet B als weggevallen")
	var back := _pump(host, clients, 10.0, func(): return host.meta[b_seat]["conn"] and b.status == "playing")
	assert_true(back, "B is teruggekomen (reconnects=%d, status=%s)" % [b.reconnects, b.status])
	assert_eq(b.seat, b_seat, "zelfde stoel na reconnect")

	var done := _pump(host, clients, 60.0, func(): return host.state == NetHost.State.FINISHED)
	assert_true(done, "sessie afgerond (handen=%d)" % host.hands_played)
	_pump(host, clients, 0.5, func(): return a.ended and b.ended and me.ended)

	assert_eq(host.summary.get("hands", 0), 12, "12 handen")
	assert_true(host.summary.get("ok", false), "fiches kloppen bij de host: " + JSON.stringify(host.summary))
	for c in clients:
		assert_eq(c.invalid_count, 0, "%s: geen ongeldige berichten" % c.player_name)
		assert_eq(c.model.desyncs, 0, "%s: publieke toestand gelijk aan de host na elke hand" % c.player_name)
		assert_eq(c.model.public_state()["stacks"], host._stacks(), "%s: eindstacks gelijk aan de host" % c.player_name)
		assert_eq(_check_no_leaks(c, host), 0, "%s: nooit andermans kaarten vóór de showdown" % c.player_name)
		assert_true(c.ended, "%s kreeg het einde" % c.player_name)
	var shows := 0
	for msg in a.received:
		if msg["t"] == "show":
			shows += 1
	assert_gt(shows, 0, "er was minstens één showdown om te controleren")
	# een teruggegeven inzet komt bij alle clients gelijk binnen (veld "refund" in "result", nooit meer dan de uitbetaling)
	var results := 0
	for c in [a, b]:
		for msg in c.received:
			if msg["t"] != "result":
				continue
			results += 1
			assert_true(msg.has("refund"), "result bevat refund")
			for i in msg.get("refund", []).size():
				assert_true(msg["refund"][i] >= 0 and msg["refund"][i] <= msg["payouts"][i], "refund hoogstens de uitbetaling")
	assert_gt(results, 0, "result-berichten gezien")
	print("    lan: %d handen, %d showdowns gezien door Anna, reconnects B=%d, stacks=%s" % [host.hands_played, shows, b.reconnects, str(host._stacks())])
	host.close()
	for c in clients:
		c.leave()

func test_lan_reconnect_verloopt_en_stoel_komt_vrij() -> void:
	_pick_ports()
	var host = _make_host(3, 5)
	host.reconnect_time = 1.5
	var me = _client("Host")
	me.connect_local(host)
	var a = _client("Anna")
	a.connect_remote("127.0.0.1:%d" % _port, _factory())
	var clients := [me, a]
	assert_true(_pump(host, clients, 6.0, func(): return a.status == "waiting"), "Anna verbonden")
	host.max_hands = 30
	assert_true(host.start_game())
	assert_true(_pump(host, clients, 20.0, func(): return host.hands_played >= 2), "2 handen")
	var seat: int = a.seat
	# Anna verdwijnt definitief (geen reconnect)
	a.reconnect_window = 0.0
	a.simulate_drop()
	var freed := _pump(host, [me, a], 20.0, func(): return host.meta[seat]["kind"] == "empty")
	assert_true(freed, "stoel komt vrij na de reconnect-time-out")
	assert_eq(host.table.seats[seat].stack, 0, "fiches van de vertrokken speler zijn van tafel")
	assert_eq(host.chips_on_table(), host.expected_total, "chipbehoud na vertrek")
	assert_eq(a.status, "closed", "Anna's client is gestopt")
	# meedoen tussen handen: een nieuwe speler neemt de vrije stoel
	var c = _client("Cas")
	c.connect_remote("127.0.0.1:%d" % _port, _factory())
	assert_true(_pump(host, [me, c], 6.0, func(): return c.status == "playing"), "Cas doet mee tijdens het spel")
	assert_eq(c.seat, seat, "Cas krijgt de vrijgekomen stoel")
	var h0: int = host.hands_played
	assert_true(_pump(host, [me, c], 20.0, func(): return host.hands_played >= h0 + 2 or host.state == NetHost.State.FINISHED), "verder gespeeld")
	var played := false
	for msg in c.received:
		if msg["t"] == "hand" and msg["in_hand"][c.seat] == 1:
			played = true
	assert_true(played or host.state == NetHost.State.FINISHED, "Cas speelt mee vanaf een volgende hand")
	assert_eq(host.chips_on_table(), host.expected_total, "chipbehoud na meedoen")
	assert_eq(c.model.desyncs, 0, "Cas ziet dezelfde publieke toestand")
	host.close()
	_pump(host, [me, c], 1.0, func(): return c.status == "closed")
	assert_eq(c.status, "closed", "Cas krijgt 'tafel gesloten'")
	assert_true(c.closed_reason.contains("closed"), "duidelijke melding: " + c.closed_reason)

func test_lan_ander_proto_en_rommel_worden_geweigerd() -> void:
	_pick_ports()
	var host = _make_host(2)
	var raw = _factory().call()
	var got: Array = []
	raw.message_received.connect(func(_f, m): got.append(m))
	var connected := [false]
	raw.peer_connected.connect(func(_id): connected[0] = true)
	assert_eq(raw.join_lobby("127.0.0.1:%d" % _port), OK)
	assert_true(_pump(host, [], 5.0, func():
		raw.poll(0.01)
		return connected[0]), "ruwe verbinding")
	raw.send_message(1, {"t": "hello", "proto": Protocol.PROTO + 99, "game": Protocol.GAME_ID, "name": "Oud"})
	_pump(host, [], 2.0, func():
		raw.poll(0.01)
		return not got.is_empty())
	var rej := Protocol.validate(got[0] if not got.is_empty() else {}, true)
	assert_eq(rej.get("t", ""), "reject", "ander proto -> reject")
	assert_eq(rej.get("code", ""), "proto")
	assert_true(str(rej.get("reason", "")).contains("protocol"), "duidelijke melding")
	assert_true(str(rej.get("reason", "")).contains("update"), "vraagt om bij te werken")
	assert_eq(host.human_count(), 0, "geen stoel voor een ander proto")
	# de host hing op: dat signaal komt uit ENets eigen poll(), en mag het transport niet onder zich weghalen
	assert_true(_pump(host, [], 5.0, func():
		raw.poll(0.01)
		return raw.peer == null), "verbinding opgeruimd")
	assert_true(raw.get_script() == Enet and is_instance_valid(host.transport), "transport nog heel na ophangen door de host")
	raw.leave_lobby()

	# rommel: onbekende types, verkeerde types, te lange tekst, acties zonder stoel -> genegeerd, daarna verbroken
	var junk = _factory().call()
	var dropped := [false]
	junk.peer_disconnected.connect(func(_id): dropped[0] = true)
	var jc := [false]
	junk.peer_connected.connect(func(_id): jc[0] = true)
	junk.join_lobby("127.0.0.1:%d" % _port)
	_pump(host, [], 5.0, func():
		junk.poll(0.01)
		return jc[0])
	var bad := [{"t": "bestaat-niet"}, {"t": "action", "seq": "x", "a": "fold"}, {"t": "hello", "proto": 1},
		{"t": "chat", "text": "x".repeat(5000)}, {"t": "action", "seq": 1, "a": "allin", "n": 1 << 50}, {"geen": "type"}]
	for k in 8:
		for m in bad:
			junk.send_message(1, m)
	_pump(host, [], 3.0, func():
		junk.poll(0.01)
		return dropped[0])
	assert_true(dropped[0], "host verbreekt de verbinding na veel rommel")
	assert_true(junk.get_script() == Enet, "transport nog heel nadat de host verbrak")
	assert_eq(host.human_count(), 0, "rommel kreeg geen stoel")
	assert_eq(host.state, NetHost.State.LOBBY, "host draait gewoon door")
	junk.leave_lobby()
	host.close()

func test_lan_host_valt_weg_client_stopt_met_melding() -> void:
	_pick_ports()
	var host = _make_host(1)
	var me = _client("Host")
	me.connect_local(host)
	var a = _client("Anna")
	a.reconnect_window = 1.5
	a.connect_remote("127.0.0.1:%d" % _port, _factory())
	assert_true(_pump(host, [me, a], 6.0, func(): return a.status == "waiting"), "verbonden")
	host.start_game()
	assert_true(_pump(host, [me, a], 10.0, func(): return host.hands_played >= 1), "speelt")
	# host verdwijnt zonder afscheid (crash / kabel eruit)
	host.transport.leave_lobby()
	var stopped := _pump(null, [a], 10.0, func(): return a.status == "closed")
	assert_true(stopped, "client stopt als de host weg blijft")
	assert_true(a.closed_reason.contains("lost"), "duidelijke melding: " + a.closed_reason)
	assert_gt(a.reconnects, 0, "client probeerde opnieuw te verbinden")

## Een speler die hard wegvalt (geen afmelding, geen antwoord meer; hier: de client wordt niet meer bediend) wordt door de
## host binnen 10 s opgemerkt (ENet-time-out, EnetTransport.PEER_TIMEOUT_*) in plaats van na ~30 s, en komt binnen de
## terugkeertijd met zijn token terug op dezelfde stoel. Een korte hapering gooit niemand eruit.
func test_lan_hard_weggevallen_speler_wordt_snel_opgemerkt_en_komt_terug() -> void:
	_pick_ports()
	var host = _make_host(2, 4)
	host.reconnect_time = 60.0
	var me = _client("Host")
	me.connect_local(host)
	var a = _client("Anna")
	a.reconnect_window = 30.0
	a.connect_remote("127.0.0.1:%d" % _port, _factory())
	assert_true(_pump(host, [me, a], 6.0, func(): return a.status == "waiting"), "Anna verbonden")
	host.max_hands = 0
	assert_true(host.start_game())
	assert_true(_pump(host, [me, a], 30.0, func(): return host.hands_played >= 2), "2 handen")
	var seat: int = a.seat
	var recon0: int = a.reconnects

	# 1. korte hapering (2,5 s): niemand valt weg
	_pump(host, [me], 2.5, func(): return not host.meta[seat]["conn"])
	assert_true(host.meta[seat]["conn"], "na 2,5 s stilte is Anna nog gewoon verbonden")
	_pump(host, [me, a], 1.5, func(): return false)
	assert_eq(a.reconnects, recon0, "Anna hoefde niet opnieuw te verbinden")
	assert_true(host.meta[seat]["conn"])

	# 2. hard weggevallen: de host merkt het binnen 10 s en de tafel speelt door
	var h0: int = host.hands_played
	var t0 := Time.get_ticks_msec()
	var noticed := _pump(host, [me], 14.0, func(): return not host.meta[seat]["conn"])
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	assert_true(noticed, "host merkt dat Anna weg is")
	assert_true(secs <= 10.0, "binnen 10 s opgemerkt, duurde %.1f s" % secs)
	print("    lan: hard weggevallen speler opgemerkt na %.1f s" % secs)
	assert_true(_pump(host, [me], 30.0, func(): return host.hands_played >= h0 + 2), "de tafel speelt door zonder Anna")
	assert_true(host.meta[seat]["kind"] == "human" and not host.meta[seat]["leaving"], "Anna zit nog op haar stoel (60 s terugkeertijd)")

	# 3. terugkeren binnen de terugkeertijd: zelfde stoel, zelfde stack-boekhouding
	var back := _pump(host, [me, a], 30.0, func(): return host.meta[seat]["conn"] and a.status == "playing")
	assert_true(back, "Anna is teruggekomen (status=%s)" % a.status)
	assert_eq(a.seat, seat, "zelfde stoel na terugkeer")
	_pump(host, [me, a], 8.0, func(): return host.hands_played >= h0 + 4)
	assert_eq(host.chips_on_table(), host.expected_total, "chipbehoud na terugkeer")
	assert_eq(a.model.desyncs, 0, "Anna ziet na terugkeer dezelfde publieke toestand")
	host.close()
	a.leave()

## Tafelniveau van de bots (protocol 4): de host kiest Relaxed/Normal/Sharp, het gaat mee in het lobby-bericht en de
## host-bots spelen ook echt op dat niveau.
func test_lan_tafelniveau_gaat_mee_in_lobby_en_start() -> void:
	_pick_ports()
	var host = _make_host(2, 4)
	host.set_settings(1000, 2, 2, 0)
	var me = _client("Host")
	me.connect_local(host)
	var a = _client("Anna")
	a.connect_remote("127.0.0.1:%d" % _port, _factory())
	var clients := [me, a]
	assert_true(_pump(host, clients, 6.0, func(): return a.status == "waiting"), "Anna verbonden")
	_pump(host, clients, 0.2, func(): return false)
	assert_eq(a.lobby.get("level"), 2, "lobby-bericht draagt het tafelniveau")
	assert_eq(int(a.lobby.get("blind_every", -1)), 0, "geen oplopende blinds")
	assert_true(host.start_game(), "host start")
	var bots_ok := 0
	for i in host.meta.size():
		if host.meta[i]["kind"] == "bot":
			var b = host.bots[i]
			var want: Dictionary = BotProfiles.level_profile(BotProfiles.profile(b.style, b.person), 2)
			assert_eq(b.prof, want, "bot speelt op niveau Sharp")
			bots_ok += 1
	assert_eq(bots_ok, 2, "twee bots met het gekozen niveau")
	host.close()
	a.leave()

## Oplopende blinds (protocol 4): de host kiest 'elke N handen'; de blinds verdubbelen en de clients zien ze in
## hand-bericht en lobby.
func test_lan_oplopende_blinds_per_handen() -> void:
	_pick_ports()
	var host = _make_host(1, 4)
	host.set_settings(1000, 1, 1, 2)       # elke 2 handen x2
	host.max_hands = 5
	host.hand_pause = 0.2
	var me = _client("Host")
	me.connect_local(host)
	var a = _client("Anna")
	a.connect_remote("127.0.0.1:%d" % _port, _factory())
	var clients := [me, a]
	assert_true(_pump(host, clients, 6.0, func(): return a.status == "waiting"), "Anna verbonden")
	_pump(host, clients, 0.2, func(): return false)
	assert_eq(int(a.lobby.get("blind_every", -1)), 2, "lobby toont de blind-interval")
	assert_true(host.start_game(), "host start")
	assert_true(_pump(host, clients, 40.0, func(): return host.state == NetHost.State.FINISHED), "5 handen gespeeld")
	assert_eq(host.summary.get("hands", 0), 5, "vijf handen")
	assert_true(host.summary.get("ok", false), "chipbehoud: " + JSON.stringify(host.summary))
	var hands: Array = a.received.filter(func(m): return m["t"] == "hand")
	assert_eq(hands.size(), 5, "vijf hand-berichten")
	if hands.size() == 5:
		assert_eq([hands[0]["sb"], hands[0]["bb"]], [5, 10], "hand 1: 5/10")
		assert_eq([hands[1]["sb"], hands[1]["bb"]], [5, 10], "hand 2: 5/10")
		assert_eq([hands[2]["sb"], hands[2]["bb"]], [10, 20], "hand 3: 10/20")
		assert_eq([hands[3]["sb"], hands[3]["bb"]], [10, 20], "hand 4: 10/20")
		assert_eq([hands[4]["sb"], hands[4]["bb"]], [20, 40], "hand 5: 20/40")
	assert_eq(host.small_blind, 20, "host-blind klein")
	assert_eq(host.big_blind, 40, "host-blind groot")
	assert_eq(a.model.small_blind, 20, "spiegel-blind klein")
	assert_eq(a.model.big_blind, 40, "spiegel-blind groot")
	assert_eq(int(a.lobby.get("sb", 0)), 20, "lobby bijgewerkt")
	assert_eq(int(a.lobby.get("bb", 0)), 40, "lobby bijgewerkt")
	var ups: Array = a.received.filter(func(m): return m["t"] == "info" and str(m["text"]).begins_with("Blinds up:"))
	assert_eq(ups.size(), 2, "twee keer aangekondigd: " + str(ups))
	assert_eq(a.model.desyncs, 0, "geen desync door nieuwe blinds")
	assert_eq(a.invalid_count, 0, "alle berichten geldig")
	host.close()
	a.leave()

## Wie langer wegblijft dan de terugkeertijd verliest zijn stoel (na de lopende hand); de fiches verdwijnen van tafel.
func test_lan_terugkeertijd_verloopt_na_hard_wegvallen() -> void:
	_pick_ports()
	var host = _make_host(2, 4)
	host.reconnect_time = 12.0
	var me = _client("Host")
	me.connect_local(host)
	var a = _client("Anna")
	a.reconnect_window = 1.0
	a.connect_remote("127.0.0.1:%d" % _port, _factory())
	assert_true(_pump(host, [me, a], 6.0, func(): return a.status == "waiting"))
	host.max_hands = 0
	assert_true(host.start_game())
	assert_true(_pump(host, [me, a], 30.0, func(): return host.hands_played >= 2))
	var seat: int = a.seat
	assert_true(_pump(host, [me], 14.0, func(): return not host.meta[seat]["conn"]), "weggevallen opgemerkt")
	var freed := _pump(host, [me], 40.0, func(): return host.meta[seat]["kind"] == "empty")
	assert_true(freed, "stoel komt vrij nadat de terugkeertijd (12 s) om is")
	assert_eq(host.chips_on_table(), host.expected_total, "chipbehoud na het vertrek")
	host.close()

## Host met eigen speler en een client, al aan het spelen. Geeft [host, host-client, client].
func _playing(bots: int) -> Array:
	_pick_ports()
	var host = _make_host(bots, 5)
	var me = _client("Host")
	me.connect_local(host)
	var a = _client("Anna")
	a.connect_remote("127.0.0.1:%d" % _port, _factory())
	assert_true(_pump(host, [me, a], 6.0, func(): return a.status == "waiting"), "Anna verbonden")
	host.max_hands = 30
	host.start_game()
	assert_true(_pump(host, [me, a], 10.0, func(): return host.hands_played >= 1 and a.status == "playing"), "speelt")
	return [host, me, a]

func _left_neatly(host, me, seat: int, tick: Callable) -> void:
	var info: Array = []
	me.game_message.connect(func(m):
		if m["t"] == "info":
			info.append(m["text"]))
	assert_true(_pump(host, [me], 3.0, func():
		tick.call()
		return not host.meta[seat]["conn"]), "de host merkt het vertrek")
	assert_true(_pump(host, [me], 15.0, func():
		tick.call()
		return host.meta[seat]["kind"] == "empty"), "stoel na deze hand vrij, zonder een minuut wachten")
	assert_eq(info.filter(func(x): return x == "Anna left the table.").size(), 1, "een keer gemeld: " + str(info))
	assert_true(not info.any(func(x): return x.contains("lost connection")), "geen melding van een verbroken verbinding")
	assert_eq(host.chips_on_table(), host.expected_total, "chipbehoud na vertrek")

## "Leave table": het afscheid moet aankomen. Eerder hing de client op voordat het bericht weg was.
func test_lan_wie_vertrekt_houdt_geen_stoel_bezet() -> void:
	var p := _playing(3)
	var a = p[2]
	a.leave()
	assert_eq(a.status, "closed", "voor de speler zelf meteen klaar")
	_left_neatly(p[0], p[1], a.seat, func(): a.tick(0.01))
	assert_true(a.transport == null or not a.transport.is_connected_to_lobby(), "verbinding daarna dicht")
	p[0].close()

## Het venster sluiten slaat het menu over: ook dan nemen client en host afscheid.
func test_lan_venster_sluiten_is_ook_afscheid() -> void:
	var p := _playing(3)
	var s := NetSession.new()
	s.client = p[2]
	var th := Thread.new()         # zoals in het echt: de ander draait door terwijl dit spel sluit
	th.start(s._exit_tree)
	_left_neatly(p[0], p[1], p[2].seat, func(): pass)
	th.wait_to_finish()
	s.client = null
	s.free()
	p[0].close()
	var q := _playing(3)
	var h := NetSession.new()
	h.host = q[0]
	h.client = q[1]
	var t0 := Time.get_ticks_msec()
	th = Thread.new()
	th.start(h._exit_tree)
	assert_true(_pump(null, [q[2]], 3.0, func(): return q[2].status == "closed"), "client hoort het meteen")
	_pump(null, [q[2]], 0.1, func(): return false)
	th.wait_to_finish()
	assert_true(Time.get_ticks_msec() - t0 < 900, "sluiten houdt niet op zodra iedereen het weet")
	assert_true(q[2].closed_reason.contains("host") and q[2].closed_reason.contains("left"), "duidelijke melding: " + q[2].closed_reason)
	assert_eq(q[2].reconnects, 0, "niet eerst zoeken naar een host die weg is")
	h.host = null
	h.client = null
	h.free()

func _state(stacks: Array) -> Dictionary:
	var ss: Array = []
	for i in stacks.size():
		ss.append({"name": "S%d" % i, "kind": "human", "conn": true, "stack": stacks[i], "bet": 0, "total": 0, "in_hand": true,
			"folded": false, "all_in": false})
	return {"t": "state", "you": 0, "hand_no": 1, "active": true, "button": 0, "sb": 5, "bb": 10, "board": [], "hole": [1, 2],
		"current": 1, "cur_bet": 0, "last_raise": 10, "seats": ss}

func _net_table(stacks: Array):
	var c := NetTable.new()
	c.client = _client("Anna")
	c.client.queue.append(_state(stacks))
	c.setup()
	c.human_controlled = true
	return c

## De host telt vanaf het versturen: wie de beurt later te zien krijgt (er liep nog een shot), ziet de echte resttijd.
func test_lan_beurtklok_toont_de_echte_resttijd() -> void:
	var c = _net_table([1000, 1000, 1000])
	var got: Array = []
	c.turn_started.connect(func(_i, _m, secs): got.append(secs))
	c._on_turn({"t": "turn", "s": 0, "ms": 30000, "at": Time.get_ticks_msec() - 8000, "seq": 1, "legal": {}})
	assert_true(got.size() == 1 and absf(got[0] - 22.0) < 0.3, "22 s over, getoond: " + str(got))
	c._on_turn({"t": "turn", "s": 0, "ms": 0, "seq": 2, "legal": {}})
	assert_eq(got[1], 0.0, "zonder tijdslimiet geen klok")
	c.free()

## Het moment na een grote pot maakt zich af voor de volgende hand begint, tenzij de eigen beurt al wacht.
func test_lan_volgende_hand_wacht_op_het_moment() -> void:
	var c = _net_table([1000, 1000, 1000])
	var busy := [true]
	c.reward_busy = func() -> bool: return busy[0]
	assert_true(not c._reward_holds(), "versneld (tests, autoplay): niet wachten")
	c.wait_for_presentation = true
	assert_true(c._reward_holds(), "moment loopt: wachten")
	c.client.queue.append({"t": "turn", "s": 1})
	assert_true(c._reward_holds(), "beurt van een ander: wachten")
	c.client.queue.append({"t": "turn", "s": 0})
	assert_true(not c._reward_holds(), "eigen beurt: niet wachten")
	c.client.queue.clear()
	busy[0] = false
	assert_true(not c._reward_holds(), "moment voorbij")
	c.free()

func test_lan_eindplaats_is_die_van_het_uitvallen() -> void:
	var c = _net_table([0, 500, 0, 2500, 0])
	c.table.seats[4].in_hand = false           # lege stoel
	c._out_seats = [0, 2]
	c._count_places()
	assert_eq(c._place, 3, "twee spelers over: derde")
	assert_eq(c._players, 4, "lege stoel telt niet mee")
	# later wint er een; de plaats blijft
	c.table.seats[1].stack = 0
	c.table.seats[0].in_hand = false
	c.table.seats[2].in_hand = false
	c._out_seats = [1]
	c._count_places()
	var s := SessionStats.new().lines({"reason": "uitgeschakeld", "hands": 9, "place": c._place, "players": c._players,
		"stacks": [{"stack": 0}, {"stack": 0}, {"stack": 0}, {"stack": 3000}, {"stack": 0}]})
	assert_true(s.contains("You finished 3rd of 4"), s)
	c.free()

func test_lan_host_weet_dat_zijn_tafel_sluit() -> void:
	var c = _net_table([1000, 1000])
	assert_eq(Hud.leave_text(c), "The other players keep playing.")
	c.client.host_link = RefCounted.new()
	assert_true(Hud.leave_text(c).contains("closes for everyone"), "host: " + Hud.leave_text(c))
	c.free()

## Wie later aanschuift of terugkomt is niet "(offline)"; wie wegvalt wel, meteen en niet pas na het zelf opnieuw verbinden.
func test_lan_offline_bij_de_naam_klopt() -> void:
	var c = _net_table([1000, 1000, 0])
	c.table.kinds[2] = "empty"
	c.table.conn[2] = false
	var pl := func(s: int, on: bool) -> Dictionary: return {"seat": s, "name": "S%d" % s, "kind": "human", "conn": on, "stack": 1000}
	c.table.apply_lobby_apps({"players": [pl.call(0, true), pl.call(1, true), pl.call(2, true)]}, true)
	assert_eq(c.seat_name(2), "S2", "net aangeschoven")
	assert_true(c.table.apply_lobby_apps({"players": [pl.call(0, true), pl.call(1, false), pl.call(2, true)]}, true), "verandering gemeld")
	assert_eq(c.seat_name(1), "S1 (offline)", "weggevallen")
	c.table.apply_lobby_apps({"players": [pl.call(0, true), pl.call(1, true), pl.call(2, true)]}, true)
	assert_eq(c.seat_name(1), "S1", "weer terug")
	c.free()
