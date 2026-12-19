extends Node
## Houdt een LAN-sessie levend over scènewissels heen (menu/wachtkamer -> tafel -> menu).
## Hangt als los kind onder de root en tickt elk frame de NetHost (als wij hosten) en de eigen NetClient.
## Gebruik: NetSession.host_table(...) of NetSession.join_table(...); NetSession.current geeft de lopende sessie.

const Protocol = preload("protocol.gd")
const NetHost = preload("net_host.gd")
const NetClient = preload("net_client.gd")
const Enet = preload("enet_transport.gd")
const GameLog = preload("res://game/game_log.gd")
const BuildInfo = preload("res://game/build_info.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const Settings = preload("res://game/settings.gd")
const Bankroll = preload("res://game/store/bankroll.gd")

signal changed

static var current = null

var host = null
var client = null
var port := Protocol.DEFAULT_PORT
var bind_address := "*"
var autostart_min := 0      # host in testmodus: start zodra zoveel mensen aan tafel zitten
var _closing := -1.0

static func _make(tree: SceneTree) -> Node:
	if current != null:
		current.shutdown()
	var s = load("res://net/net_session.gd").new()
	s.name = "NetSession"
	s.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(s)
	current = s
	return s

func _transport_factory() -> Callable:
	var p := port
	var b := bind_address
	return func():
		var t := Enet.new()
		t.port = p
		t.bind_address = b
		return t

## Host een tafel. cfg: name, max_players, stack, bots, level (0..2), blind_every (0 = uit), player_name
## (+ optioneel turn_time, seed, max_hands). Geeft "" bij succes, anders een foutmelding.
static func host_table(tree: SceneTree, cfg: Dictionary) -> String:
	var s = _make(tree)
	s.port = int(cfg.get("port", Protocol.DEFAULT_PORT))
	s.bind_address = str(cfg.get("bind", "*"))
	var h := NetHost.new()
	h.table_name = Protocol.clean_text(str(cfg.get("name", "Velvet Table")), 40)
	if h.table_name == "":
		h.table_name = "Velvet Table"
	h.max_players = clampi(int(cfg.get("max_players", 6)), 2, Protocol.MAX_SEATS)
	h.version = BuildInfo.version_string()
	h.turn_time = float(cfg.get("turn_time", 20.0))
	h.rng_seed = int(cfg.get("seed", -1))
	h.max_hands = int(cfg.get("max_hands", 0))
	h.speed = float(cfg.get("speed", 1.0))
	h.tempo = clampi(int(cfg.get("tempo", Settings.tempo_index)), 0, 2)   # "Game speed" van de host
	h.hand_pause = float(cfg.get("hand_pause", 3.0))
	h.bot_level = clampi(int(cfg.get("level", Settings.last_level)), 0, 2)
	h.blind_every = clampi(int(cfg.get("blind_every", 0)), 0, 100)
	h.peek_public = bool(cfg.get("peek_public", true))
	h.log_line.connect(func(t): GameLog.info("[host] " + t))
	h.lobby_changed.connect(func(): s.changed.emit())
	var err: String = h.open(s._transport_factory().call())
	if err != "":
		GameLog.warn("hosten mislukt: " + err)
		s.shutdown()
		return err
	h.set_settings(int(cfg.get("stack", 1000)), int(cfg.get("bots", 0)), h.bot_level, h.blind_every)
	s.host = h
	var c := NetClient.new()
	c.player_name = str(cfg.get("player_name", "Host"))
	c.appearance = cfg.get("appearance", own_look())
	c.autoplay = bool(cfg.get("autoplay", false))
	s._wire_client(c)
	c.connect_local(h)
	return ""

## Het gekozen personage in wire-vorm; {} als de speler er nooit een koos: dan geeft de host hem er een die nog niemand
## heeft, in plaats van iedereen dezelfde standaard.
static func own_look(path := "") -> Dictionary:
	if path == "" and AvatarStore.override == null and not load("res://game/store/roster.gd").current().chosen():
		return {}
	return AvatarStore.load_current(path).to_wire()

## Verbind met een tafel ("ip:poort"). Geeft "" als het verbinden gestart is, anders een foutmelding.
static func join_table(tree: SceneTree, address: String, player_name: String, autoplay := false, appearance := {}) -> String:
	var s = _make(tree)
	var addr := Protocol.parse_address(address)
	if addr.is_empty():
		s.shutdown()
		return TranslationServer.translate("Invalid address. Use an IP or IP:port, e.g. 192.168.1.20:%d") % Protocol.DEFAULT_PORT
	var c := NetClient.new()
	c.player_name = player_name
	c.autoplay = autoplay
	c.appearance = appearance if not appearance.is_empty() else own_look()
	s._wire_client(c)
	var err: Error = c.connect_remote("%s:%d" % [addr[0], addr[1]], s._transport_factory())
	if err != OK:
		var why: String = c.closed_reason
		s.shutdown()
		return why if why != "" else TranslationServer.translate("Connection failed")
	return ""

func _wire_client(c) -> void:
	client = c
	c.buy = Bankroll.offer()
	Bankroll.watch(c)
	c.status_changed.connect(func(st):
		GameLog.info("net: status " + st)
		changed.emit())
	c.lobby_updated.connect(func(_l): changed.emit())
	c.welcomed.connect(func(seat): GameLog.info("net: welkom, stoel %d" % seat))
	c.closed.connect(func(reason):
		GameLog.info("net: gestopt: " + reason)
		changed.emit())

func is_host() -> bool:
	return host != null

## Netjes stoppen: als host krijgt iedereen "tafel gesloten", als client vertrekken we met "bye".
func shutdown(reason := "") -> void:
	if current == self:
		current = null
	if host != null:
		host.close(reason if reason != "" else TranslationServer.translate("The host left the table."))
		_closing = 1.2        # doorticken tot het bericht is aangekomen, zie _farewell()
	elif client != null:
		client.leave()
		_closing = 1.2
	else:
		_closing = 0.0

## Het spel sluit (kruisje, Alt+F4) zonder langs het menu te gaan: toch afscheid nemen, anders wacht de host een minuut op
## deze speler, of zoeken de spelers tevergeefs naar hun host.
func _exit_tree() -> void:
	if _closing >= 0.0 or (host == null and client == null):
		return
	shutdown()
	for k in 120:
		_tick(0.01)
		if not _farewell():
			break
		OS.delay_msec(10)

func _farewell() -> bool:
	return host.is_closing() if host != null else (client != null and client.is_leaving())

func _process(delta: float) -> void:
	_tick(delta)
	if _closing >= 0.0:
		_closing -= delta
		if _closing < 0.0 or not _farewell():
			queue_free()

func _tick(delta: float) -> void:
	if host != null:
		host.tick(delta)
		if autostart_min > 0 and host.state == NetHost.State.LOBBY and host.human_count() >= autostart_min:
			autostart_min = 0
			host.start_game()
	if client != null:
		client.tick(delta)
