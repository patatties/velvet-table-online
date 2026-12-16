extends "transport.gd"
## LAN-transport: ENetMultiplayerPeer (betrouwbaar, geordend kanaal 0) plus LAN-ontdekking via een UDP-beacon.
## De host stuurt elke seconde een beacon (broadcast 255.255.255.255 en 127.0.0.1) op DISCOVERY_PORT met de
## lobby-metadata; list_lobbies() luistert op die poort en geeft gevonden tafels (verlopen na 4 s).
## Lobby-id = "ip:poort". Geen eigen servers: een speler is de host.
## bind_address = "127.0.0.1" houdt alles op loopback (tests, geen firewall-prompt).

const Protocol = preload("protocol.gd")

const BEACON_INTERVAL := 1.0
const LOBBY_TTL := 4.0
const CONNECT_TIMEOUT := 6.0
## Hoe snel een hard weggevallen speler (proces gedood, netwerk weg) opgemerkt wordt. ENet wacht standaard tot 30 s
## zonder antwoord, en zolang houdt dat de hand van de hele tafel op. Nu: opgeven na 3 tot 8 s zonder antwoord.
## Een korte hapering (een paar seconden) overleeft dat; wie toch wegvalt komt binnen de terugkeertijd van de host
## (NetHost.reconnect_time) met zijn token weer op zijn eigen stoel.
const PEER_TIMEOUT_LIMIT := 32
const PEER_TIMEOUT_MIN_MS := 3000
const PEER_TIMEOUT_MAX_MS := 8000

var port := Protocol.DEFAULT_PORT
var discovery_port := Protocol.DISCOVERY_PORT
var bind_address := "*"
var max_incoming := Protocol.MAX_FROM_HOST

var peer: ENetMultiplayerPeer
var _is_host := false
var _joined := false
var _connecting := false
var _connect_t := 0.0
var _info := {}
var _beacon: PacketPeerUDP
var _beacon_t := 0.0
var _listener: PacketPeerUDP
var _found := {}        # lobby-id -> {"info": Dictionary, "seen": float}
var _clock := 0.0
var last_error := ""

func get_peer_id() -> int:
	if peer == null or not is_connected_to_lobby():
		return 0
	return peer.get_unique_id()

func is_host() -> bool:
	return _is_host

func is_connected_to_lobby() -> bool:
	return _is_host or _joined

# ------------------------------------------------------------------ host

func host_lobby(info: Dictionary) -> String:
	if peer != null:
		return ""
	peer = ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_address)
	var max_clients := clampi(int(info.get("max_players", Protocol.MAX_SEATS)) + 2, 2, 16)
	var err := peer.create_server(port, max_clients)
	if err != OK:
		last_error = tr("Cannot host on port %d (error %d): is the port already in use?") % [port, err]
		peer = null
		return ""
	_is_host = true
	max_incoming = Protocol.MAX_FROM_CLIENT
	peer.peer_connected.connect(func(id):
		_tune_peer(id)
		peer_connected.emit(id))
	peer.peer_disconnected.connect(func(id):
		_drain(id)
		peer_disconnected.emit(id))
	_info = info.duplicate()
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(bind_address != "127.0.0.1")
	_beacon_t = BEACON_INTERVAL   # meteen een eerste beacon
	return "%s:%d" % [local_address(), port]

func update_lobby_info(info: Dictionary) -> void:
	_info = info.duplicate()
	_beacon_t = BEACON_INTERVAL

func _send_beacon() -> void:
	if _beacon == null:
		return
	var b := {
		"game": Protocol.GAME_ID, "proto": Protocol.PROTO, "name": str(_info.get("name", "")).left(40),
		"players": int(_info.get("players", 1)), "max": int(_info.get("max_players", Protocol.MAX_SEATS)),
		"sb": int(_info.get("sb", 0)), "bb": int(_info.get("bb", 0)), "ver": str(_info.get("ver", "")).left(40),
		"port": port, "started": bool(_info.get("started", false)),
	}
	var data := Protocol.encode(b)
	var targets := ["127.0.0.1"]
	if bind_address != "127.0.0.1":
		targets.append("255.255.255.255")
	for ip in targets:
		_beacon.set_dest_address(ip, discovery_port)
		_beacon.put_packet(data)

## Een bruikbaar LAN-adres van deze pc (voor "Verbinden met IP" bij anderen).
static func local_address() -> String:
	var best := "127.0.0.1"
	for a in IP.get_local_addresses():
		if a.contains(":"):
			continue
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and int(a.split(".")[1]) >= 16 and int(a.split(".")[1]) <= 31):
			return a
		if not a.begins_with("127.") and not a.begins_with("169.254."):
			best = a
	return best

# ------------------------------------------------------------------ client

func join_lobby(lobby_id: String) -> Error:
	if peer != null:
		return ERR_ALREADY_IN_USE
	var addr := Protocol.parse_address(lobby_id)
	if addr.is_empty():
		last_error = tr("Invalid address: %s") % lobby_id
		return ERR_INVALID_PARAMETER
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(addr[0], addr[1])
	if err != OK:
		last_error = tr("Connection failed (error %d)") % err
		peer = null
		return err
	_connecting = true
	_connect_t = 0.0
	peer.peer_connected.connect(_on_client_peer_connected)
	peer.peer_disconnected.connect(_on_client_peer_disconnected)
	return OK

## Kortere time-out voor deze verbinding (zie PEER_TIMEOUT_*).
func _tune_peer(id: int) -> void:
	if peer == null:
		return
	var pp = peer.get_peer(id)
	if pp != null:
		pp.set_timeout(PEER_TIMEOUT_LIMIT, PEER_TIMEOUT_MIN_MS, PEER_TIMEOUT_MAX_MS)

func _on_client_peer_connected(id: int) -> void:
	if id != HOST_PEER:
		return
	_connecting = false
	_joined = true
	_tune_peer(id)
	peer_connected.emit(id)

func _on_client_peer_disconnected(id: int) -> void:
	if id != HOST_PEER:
		return
	var was_joined := _joined
	_drain(id)
	_close_peer()
	if was_joined:
		peer_disconnected.emit(id)
	else:
		connection_failed.emit(tr("Could not connect to the host"))

# ------------------------------------------------------------------ gemeenschappelijk

func leave_lobby() -> void:
	if peer != null:
		if _is_host:
			# eerst de wachtrij leegmaken (bv. een "closed"-bericht), dan netjes afsluiten
			peer.poll()
			if peer.host != null:
				peer.host.flush()
		_close_peer()
	_beacon = null

func _close_peer() -> void:
	if peer != null:
		peer.close()
	peer = null
	_is_host = false
	_joined = false
	_connecting = false

func disconnect_peer(peer_id: int) -> void:
	if _is_host and peer != null and peer_id != HOST_PEER and peer_id != _gone:
		peer.disconnect_peer(peer_id)

func send_message(peer_id: int, message: Dictionary) -> Error:
	if peer == null or not is_connected_to_lobby() or peer_id == _gone:
		return ERR_UNCONFIGURED
	if not _is_host and peer_id != HOST_PEER:
		return ERR_INVALID_PARAMETER
	peer.transfer_channel = 0
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	peer.set_target_peer(peer_id)
	return peer.put_packet(Protocol.encode(message))

func broadcast(message: Dictionary) -> Error:
	if peer == null or not is_connected_to_lobby():
		return ERR_UNCONFIGURED
	peer.transfer_channel = 0
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	peer.set_target_peer(MultiplayerPeer.TARGET_PEER_BROADCAST)
	return peer.put_packet(Protocol.encode(message))

var _gone := -1          # deze speler is net weg: hem niets meer sturen

## Ontvangen berichten doorgeven. Valt iemand weg, dan eerst wat hij nog stuurde: een afscheid ("bye", "closed") komt vaak
## in dezelfde poll() binnen als het ophangen zelf, en zou anders te laat of nooit gelezen worden.
func _drain(gone := -1) -> void:
	_gone = gone
	while peer != null and peer.get_available_packet_count() > 0:
		var from := peer.get_packet_peer()
		var data := peer.get_packet()
		if not _is_host and from != HOST_PEER:
			continue
		# rommel (te groot, verkeerde kop, geen Dictionary) komt door als {}: de spellaag telt en beperkt dat
		message_received.emit(from, Protocol.decode(data, max_incoming))
	_gone = -1

func poll(delta: float = 0.0) -> void:
	_clock += delta
	var p := peer          # vasthouden: valt de verbinding weg, dan laat een signaal uit poll() `peer` los, en verdwijnt ENet onder zijn eigen poll()
	if p != null:
		p.poll()
		_drain()
		if peer != null and _connecting:
			_connect_t += delta
			if _connect_t > CONNECT_TIMEOUT or peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
				_close_peer()
				connection_failed.emit(tr("The host did not respond (timed out)"))
	if _is_host and _beacon != null:
		_beacon_t += delta
		if _beacon_t >= BEACON_INTERVAL:
			_beacon_t = 0.0
			_send_beacon()
	if _listener != null:
		_poll_listener()

# ------------------------------------------------------------------ LAN-ontdekking

## Start (of ververs) het luisteren naar beacons. Geeft de nu bekende tafels terug.
## Elke tafel: {id, name, players, max, sb, bb, ver, started, proto, compatible}.
func list_lobbies() -> Array:
	if _listener == null:
		start_discovery()
	return _lobby_list()

func start_discovery() -> bool:
	if _listener != null:
		return true
	_listener = PacketPeerUDP.new()
	var ip := "127.0.0.1" if bind_address == "127.0.0.1" else "*"
	var err := _listener.bind(discovery_port, ip)
	if err != OK:
		last_error = tr("Cannot listen for LAN tables on port %d (error %d)") % [discovery_port, err]
		_listener = null
		return false
	return true

func stop_discovery() -> void:
	if _listener != null:
		_listener.close()
	_listener = null
	_found.clear()

func _poll_listener() -> void:
	var changed := false
	while _listener.get_available_packet_count() > 0:
		var data := _listener.get_packet()
		var ip := _listener.get_packet_ip()
		var b := Protocol.validate_beacon(Protocol.decode(data, Protocol.MAX_BEACON))
		if b.is_empty() or b["game"] != Protocol.GAME_ID:
			continue      # andere game of rommel
		if ip == "" or b["port"] < 1 or b["port"] > 65535:
			continue
		var id := "%s:%d" % [ip, b["port"]]
		# dezelfde host via loopback en via LAN: houd één regel aan (loopback wint niet van LAN)
		if not _found.has(id):
			changed = true
		_found[id] = {"info": b, "seen": _clock}
	for id in _found.keys():
		if _clock - _found[id]["seen"] > LOBBY_TTL:
			_found.erase(id)
			changed = true
	if changed:
		lobbies_updated.emit(_lobby_list())

func _lobby_list() -> Array:
	var out: Array = []
	for id in _found:
		var b: Dictionary = _found[id]["info"].duplicate()
		b["id"] = id
		b["compatible"] = b["proto"] == Protocol.PROTO
		out.append(b)
	out.sort_custom(func(a, b): return a["id"] < b["id"])
	return out
