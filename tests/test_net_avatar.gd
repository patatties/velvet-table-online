extends "case_base.gd"
## Netwerk en personages (protocol 4, realistische personages): appearance in hello/lobby/state, strikte validatie, stemming/emote
## doorgeven met rate limiting, en de spiegel.

const Protocol = preload("res://net/protocol.gd")
const NetHost = preload("res://net/net_host.gd")
const NetClient = preload("res://net/net_client.gd")
const TableMirror = preload("res://net/table_mirror.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const NetSession = preload("res://net/net_session.gd")
const Paths = preload("res://game/paths.gd")
const LanMenu = preload("res://scenes/lan_menu.gd")

func test_protocol_versie_4() -> void:
	assert_eq(Protocol.PROTO, 4)
	assert_eq(Protocol.PACE, 2, "snelle LAN-runout")

func test_hello_met_personage_wordt_gevalideerd() -> void:
	var look: Dictionary = AvatarAppearance.presets()[3].to_wire()
	var hello := {"t": "hello", "proto": Protocol.PROTO, "game": "velvet-table", "name": "Piet", "app": look}
	var v := Protocol.validate(hello, false)
	assert_eq(v["app"], look, "geldig personage blijft intact")
	# onbekende sleutels vallen weg, ongeldige waarden worden genegeerd (standaardwaarde)
	var dirty := look.duplicate()
	dirty["hax"] = "x"
	dirty["sk"] = 4000
	dirty["of"] = "jas"
	dirty["n"] = "x".repeat(60)
	var v2 := Protocol.validate({"t": "hello", "proto": Protocol.PROTO, "game": "velvet-table", "name": "Piet", "app": dirty}, false)
	assert_true(v2.has("app"), "bericht blijft geldig")
	assert_true(not v2["app"].has("hax"), "onbekende sleutel weggegooid")
	var def = AvatarAppearance.new()
	assert_eq(v2["app"]["sk"], def.skin, "sk buiten bereik -> standaard")
	assert_eq(v2["app"]["of"], AvatarAppearance.OUTFITS.find(def.outfit), "verkeerd type -> standaard")
	assert_eq(v2["app"]["n"], "Player", "te lange naam genegeerd")
	# model: -1 (procedureel) en geldige catalogusnummers zijn goed, de rest valt terug op de standaard
	for md in [-1, 0, 11]:
		var wm := look.duplicate()
		wm["md"] = md
		assert_eq(Protocol.validate({"t": "hello", "proto": Protocol.PROTO, "game": "velvet-table", "name": "Piet", "app": wm}, false)["app"]["md"], md, "md=%d" % md)
	for bad in [-2, 12, 999, "bf01", 1.5]:
		var wb := look.duplicate()
		wb["md"] = bad
		var vb := Protocol.validate({"t": "hello", "proto": Protocol.PROTO, "game": "velvet-table", "name": "Piet", "app": wb}, false)
		assert_eq(vb["app"]["md"], def.model, "ongeldig md=%s -> standaard" % str(bad))
	# geen Dictionary / rommel: veld weg, hello blijft
	for junk in ["tekst", 12, [1, 2, 3], null]:
		var v3 := Protocol.validate({"t": "hello", "proto": Protocol.PROTO, "game": "velvet-table", "name": "Piet", "app": junk}, false)
		assert_true(not v3.is_empty() and not v3.has("app"), "app=%s genegeerd" % str(junk))
	assert_eq(Protocol.validate({"t": "hello", "proto": Protocol.PROTO, "game": "velvet-table", "name": "Piet"}, false).has("app"), false, "app is optioneel")

func test_lobby_en_state_dragen_personages() -> void:
	var a: Dictionary = AvatarAppearance.presets()[1].to_wire()
	var lobby := {"t": "lobby", "name": "T", "max": 6, "sb": 5, "bb": 10, "stack": 1000, "bots": 1, "started": false,
		"players": [{"seat": 0, "name": "A", "kind": "human", "conn": true, "stack": 1000, "app": a}]}
	assert_eq(Protocol.validate(lobby, true)["players"][0]["app"], a)
	var seats: Array = []
	for i in 6:
		seats.append({"name": "S%d" % i, "kind": "bot", "conn": true, "stack": 100, "bet": 0, "total": 0, "in_hand": false,
			"folded": false, "all_in": false, "app": AvatarAppearance.presets()[i].to_wire()})
	var st := {"t": "state", "you": 0, "hand_no": 0, "active": false, "button": 0, "sb": 5, "bb": 10, "board": [], "hole": [],
		"current": -1, "cur_bet": 0, "last_raise": 10, "seats": seats}
	var vs := Protocol.validate(st, true)
	assert_true(not vs.is_empty())
	assert_eq(vs["seats"][4]["app"], AvatarAppearance.presets()[4].to_wire())
	var bytes := Protocol.encode(st)
	assert_true(bytes.size() < 4096, "state met 6 personages blijft klein: %d bytes" % bytes.size())
	assert_eq(Protocol.validate(Protocol.decode(bytes, Protocol.MAX_FROM_HOST), true)["seats"][0]["app"], AvatarAppearance.presets()[0].to_wire(), "rondreis via bytes")
	# ontbrekend personage in een stoel is prima
	seats[2].erase("app")
	assert_true(not Protocol.validate(st, true)["seats"][2].has("app"))

func test_mood_en_emote_berichten() -> void:
	assert_eq(Protocol.validate({"t": "mood", "m": 3}, false), {"t": "mood", "m": 3})
	assert_eq(Protocol.validate({"t": "emote", "e": 2, "extra": 1}, false), {"t": "emote", "e": 2})
	assert_eq(Protocol.validate({"t": "mood", "m": "3"}, false), {}, "verkeerd type")
	assert_eq(Protocol.validate({"t": "emote"}, false), {}, "veld ontbreekt")
	assert_eq(Protocol.validate({"t": "mood", "s": 1, "m": 2}, true), {"t": "mood", "s": 1, "m": 2}, "host -> client heeft stoelnummer")
	assert_eq(Protocol.validate({"t": "emote", "s": 1, "e": 2}, false), {"t": "emote", "e": 2}.merged({}), "client mag geen stoel opgeven (veld valt weg)")

func _host_with_clients(n_clients: int) -> Array:
	var host := NetHost.new()
	host.max_players = 4
	host.num_bots = 1
	host.rng_seed = 3
	host.speed = 50.0
	assert_eq(host.open(null), "")
	var me := NetClient.new()
	me.player_name = "Ik"
	me.appearance = AvatarAppearance.presets()[6].to_wire()
	me.connect_local(host)
	host.tick(0.01)
	return [host, me]

func test_host_slaat_personage_op_en_stuurt_het_door() -> void:
	var hc := _host_with_clients(1)
	var host = hc[0]
	var me = hc[1]
	assert_eq(host.meta[0]["app"], AvatarAppearance.presets()[6].to_wire(), "host onthoudt het personage van de speler")
	assert_true(host.start_game())
	var bot_i := -1
	for i in host.meta.size():
		if host.meta[i]["kind"] == "bot":
			bot_i = i
	assert_true(bot_i >= 0)
	var bot_app: Dictionary = host.meta[bot_i]["app"]
	assert_eq(AvatarAppearance.from_wire(bot_app).name, host.meta[bot_i]["name"], "bot heeft de preset met zijn naam")
	var st: Dictionary = Protocol.validate(host._state_for(0), true)
	assert_eq(st["seats"][0]["app"], host.meta[0]["app"])
	assert_eq(st["seats"][bot_i]["app"], bot_app)
	var lob := Protocol.validate(host.lobby_msg(), true)
	assert_eq(lob["players"][0]["app"], host.meta[0]["app"])
	# spiegel: personages per weergave-index
	var m := TableMirror.new()
	m.follow_me = true
	m.apply(st)
	assert_eq(m.apps[0], host.meta[0]["app"], "eigen stoel op index 0")
	assert_eq(m.apps[m.d(bot_i)], bot_app)
	assert_true(me.seat == 0)

func test_host_zonder_personage_kiest_een_preset() -> void:
	var host := NetHost.new()
	host.max_players = 3
	host.open(null)
	var c := NetClient.new()
	c.player_name = "Zonder"
	c.connect_local(host)
	host.tick(0.01)
	assert_true(not host.meta[0]["app"].is_empty(), "host wijst een standaardpersonage toe")
	assert_eq(Protocol.validate(host.lobby_msg(), true)["players"][0]["app"], host.meta[0]["app"])

func test_stemming_en_emote_rate_limit_en_validatie() -> void:
	var hc := _host_with_clients(1)
	var host = hc[0]
	var me = hc[1]
	me.record = true
	assert_true(host.start_game())
	host.tick(0.01)
	var social: Array = []
	me.social.connect(func(msg): social.append(msg))
	host.clock = 100.0
	# eerste emote gaat door; direct daarna (binnen de limiet) niet
	host._on_message(1, {"t": "emote", "e": 2})
	host._on_message(1, {"t": "emote", "e": 3})
	host.clock += 0.3
	host._on_message(1, {"t": "emote", "e": 1})
	assert_eq(social.size(), 1, "emotes binnen de limiet genegeerd")
	assert_eq(social[0], {"t": "emote", "s": 0, "e": 2})
	host.clock += 1.5
	host._on_message(1, {"t": "emote", "e": 4})
	assert_eq(social.size(), 2, "na de wachttijd weer toegestaan")
	# niveau (beheersing) gaat mee, begrensd op 1-3
	host.clock += 1.5
	host._on_message(1, {"t": "emote", "e": 4, "lv": 9})
	assert_eq(social.pop_back(), {"t": "emote", "s": 0, "e": 4, "lv": 3})
	# ongeldige waarden worden nooit doorgestuurd
	host.clock += 5.0
	host._on_message(1, {"t": "mood", "m": 9})
	host._on_message(1, {"t": "mood", "m": -1})
	host._on_message(1, {"t": "emote", "e": 77})
	assert_eq(social.size(), 2, "ongeldige stemming/emote genegeerd")
	host._on_message(1, {"t": "mood", "m": 2})
	assert_eq(social.size(), 3)
	assert_eq(social[2], {"t": "mood", "s": 0, "m": 2})
	host._on_message(1, {"t": "mood", "m": 3})
	assert_eq(social.size(), 3, "stemming te snel na elkaar genegeerd")
	assert_eq(me.invalid_count, 0)

func test_client_beperkt_zelf_het_verzenden() -> void:
	var hc := _host_with_clients(1)
	var host = hc[0]
	var me = hc[1]
	me.record = true
	assert_true(host.start_game())
	me.clock = 50.0
	me.send_emote(1)
	me.send_emote(2)
	me.send_emote(99)
	me.send_mood(7)
	me.send_mood(1)
	me.send_mood(2)
	host.tick(0.01)
	var emotes := 0
	var moods := 0
	for msg in me.received:
		if msg["t"] == "emote":
			emotes += 1
		elif msg["t"] == "mood":
			moods += 1
	assert_eq(emotes, 1, "client stuurt max. 1 emote per seconde")
	assert_eq(moods, 1, "client stuurt max. 1 stemming per 1,5 s en alleen geldige")

func _join(host, app: Dictionary, name := "Speler"):
	var c := NetClient.new()
	c.player_name = name
	c.appearance = app
	if host.transport == null and host._local_client == null:
		c.connect_local(host)
		host.tick(0.01)
		return c
	# een tweede speler zonder netwerk: direct het bericht dat de client zou sturen
	var msg := {"t": "hello", "proto": Protocol.PROTO, "game": Protocol.GAME_ID, "name": name}
	if not app.is_empty():
		msg["app"] = app
	host._on_peer_connected(1000 + host._peer_seat.size())
	host._on_message(1000 + host._peer_seat.size(), msg)
	return c

func _models(host) -> Array:
	return host.meta.filter(func(m): return m["kind"] != "empty").map(func(m): return m["app"].get("md", -1))

func test_wie_niets_koos_krijgt_een_eigen_personage() -> void:
	for seed in 8:
		var host := NetHost.new()
		host.max_players = 6
		host.rng_seed = seed
		host.open(null)
		for k in 4:
			_join(host, {}, "S%d" % k)
		host.num_bots = 2
		assert_true(host.start_game())
		var md := _models(host)
		assert_eq(md.size(), 6)
		var uniek := {}
		for m in md:
			uniek[m] = true
		assert_eq(uniek.size(), 6, "allemaal anders, ook dan de bots: " + str(md))

func test_eigen_keuze_blijft_staan() -> void:
	var host := NetHost.new()
	host.max_players = 6
	host.open(null)
	_join(host, {}, "Anna")
	var same: Dictionary = host.meta[0]["app"].duplicate()
	_join(host, same, "Bram")
	assert_eq(host.meta[1]["app"], same, "gekozen look blijft")
	assert_true(host.meta[0]["app"]["md"] != same["md"], "wie hem toevallig kreeg, krijgt een andere")
	_join(host, same, "Cas")
	assert_eq(host.meta[2]["app"], same, "twee spelers mogen hetzelfde kiezen")
	assert_eq(host.meta[1]["app"], same)
	_join(host, {}, "Dirk")
	assert_true(not [same["md"], host.meta[0]["app"]["md"]].has(host.meta[3]["app"]["md"]), "nieuw personage voor Dirk")
	# aan tafel wisselt niemand meer van lichaam
	host.start_game()
	var gave: Dictionary = host.meta[0]["app"].duplicate()
	_join(host, gave, "Eva")
	assert_eq(host.meta[0]["app"], gave)
	assert_eq(host.meta[4]["app"], gave)

func test_client_meldt_alleen_een_echte_keuze() -> void:
	var was = AvatarStore.override
	# Isoleer personage én roster: een eerdere test/run mag hier geen gekozen personage achterlaten.
	var env := {}
	var tmp := OS.get_cache_dir().path_join("vt_leeg_%d" % OS.get_process_id())
	for k in ["VT_AVATAR_FILE", "VT_ROSTER_FILE"]:
		env[k] = OS.get_environment(k)
		OS.set_environment(k, tmp + "_" + k.to_lower() + ".cfg")
	AvatarStore.override = null
	assert_eq(NetSession.own_look(), {}, "nooit gekozen: de host kiest")
	AvatarStore.override = AvatarAppearance.presets()[2]
	assert_eq(NetSession.own_look(), AvatarAppearance.presets()[2].to_wire())
	AvatarStore.override = null
	var f := OS.get_cache_dir().path_join("vt_look_%d.cfg" % OS.get_process_id())
	AvatarStore.save(AvatarAppearance.presets()[0], f)
	assert_eq(NetSession.own_look(f), AvatarAppearance.presets()[0].to_wire(), "bewust de standaard gekozen telt ook")
	DirAccess.remove_absolute(f)
	for k in env:
		OS.set_environment(k, env[k])
	AvatarStore.override = was

func test_wachtkamer_toont_bots_bij_de_clients() -> void:
	var host := NetHost.new()
	host.max_players = 4
	host.open(null)
	_join(host, {}, "Anna")
	_join(host, {}, "Bram")
	host.num_bots = 1
	var lob := func() -> Dictionary: return Protocol.validate(host.lobby_msg(), true)
	assert_eq(LanMenu.bots_to_come(lob.call()), 1, "uit het bericht dat iedereen krijgt")
	host.num_bots = 3
	assert_eq(LanMenu.bots_to_come(lob.call()), 2, "niet meer dan er stoelen vrij zijn")
	host.start_game()
	assert_eq(LanMenu.bots_to_come(lob.call()), 0, "na de start staan ze in de lijst")
	assert_eq(LanMenu.bots_to_come({}), 0)
