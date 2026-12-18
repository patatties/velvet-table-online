extends RefCounted
## Client van een netwerktafel. Stuurt alleen intenties (actie + bedrag + volgnummer) naar de host,
## controleert elk binnenkomend bericht strikt (Protocol.validate) en houdt een modelspiegel bij (TableMirror).
## Spelberichten komen ook in `queue`, zodat de presentatie (NetTableController) ze in eigen tempo afspeelt.
## Verbonden via een transport (EnetTransport, later Steam/EOS) of lokaal met de host op dezelfde pc.
## Verbinding weg: automatisch opnieuw verbinden met hetzelfde token (reconnect_window seconden).

const Protocol = preload("protocol.gd")
const TableMirror = preload("table_mirror.gd")
const Bot = preload("res://core/bot.gd")
const AvatarSocial = preload("res://game/avatar/avatar_social.gd")

signal status_changed(status: String)        # connecting, waiting, playing, reconnecting, closed
signal welcomed(seat: int)
signal lobby_updated(lobby: Dictionary)
signal game_message(msg: Dictionary)
signal closed(reason: String)
signal social(msg: Dictionary)          # stemming of emote van een stoel (direct, niet in de wachtrij)

const GAME_TYPES := ["state", "hand", "act", "board", "turn", "show", "result", "nack", "chat", "info", "end"]

var transport = null
var host_link = null
var player_name := "Player"
var appearance: Dictionary = {}      # eigen personage in wire-vorm (AvatarAppearance.to_wire()); leeg = host kiest
var buy := 0                         # fichebalans van het personage; 0 = niet melden (host geeft de startstack)
var token := ""
var seat := -1
var address := ""
var lobby := {}
var queue: Array = []
var model
var status := "idle"
var closed_reason := ""
var reject_code := ""
var started := false
var ended := false
var clock := 0.0
var seq := 0
var autoplay := false
var reconnect_window := 15.0
var record := false
var received: Array = []
var invalid_count := 0
var reconnects := 0

var _bot
var _nack_retry := false
var _dc_at := -1.0
var _retry_t := 0.0
## Na "bye" hangt de host op; hooguit zo lang (s) wachten we daarop (tick() pollt door). Zelf meteen ophangen wist het
## bericht uit ENets wachtrij: dan is dit voor de host iemand die wegviel, met een minuut wachten op terugkomst.
const LEAVE_LINGER := 1.0
var _leave_at := -1.0
var _transport_factory: Callable
var _last_mood_at := -99.0
var _last_emote_at := -99.0
var _last_peek_at := -99.0
const PEEK_MIN := 0.9       # seconden tussen twee bewuste kijkgebaar-berichten van dezelfde client

func _init() -> void:
	model = TableMirror.new()

## Verbinden via een transport. factory: Callable() -> nieuw transport (nodig om opnieuw te verbinden).
func connect_remote(p_address: String, factory: Callable) -> Error:
	address = p_address
	_transport_factory = factory
	_set_status("connecting")
	return _open_transport()

func _open_transport() -> Error:
	transport = _transport_factory.call()
	transport.peer_connected.connect(_on_peer_connected)
	transport.peer_disconnected.connect(_on_peer_disconnected)
	transport.message_received.connect(_on_message)
	transport.connection_failed.connect(_on_connection_failed)
	var err: Error = transport.join_lobby(address)
	if err != OK and status == "connecting":
		var why: String = transport.get("last_error") if transport.get("last_error") != null else ""
		_close(why if why != "" else tr("Connection failed (error %d).") % err)
	return err

## Lokaal verbinden met een NetHost in hetzelfde proces (de speler op de host-pc).
func connect_local(host) -> void:
	host_link = host
	host.attach_local(self)
	_set_status("connecting")
	_hello()

func receive_bytes(data: PackedByteArray) -> void:
	_on_message(1, Protocol.decode(data, Protocol.MAX_FROM_HOST))

func tick(delta: float) -> void:
	clock += delta
	if transport != null:
		transport.poll(delta)
	if _leave_at >= 0.0 and clock >= _leave_at:
		_leave_at = -1.0
		if transport != null:
			transport.leave_lobby()
	if status == "reconnecting":
		if clock - _dc_at > reconnect_window:
			_close(tr("The connection to the host was lost. The table has stopped."))
			return
		_retry_t -= delta
		if _retry_t <= 0.0 and (transport == null or not transport.is_connected_to_lobby()):
			_retry_t = 2.0
			reconnects += 1
			_open_transport()

func _set_status(s: String) -> void:
	if status != s:
		status = s
		status_changed.emit(s)

func _hello() -> void:
	var msg := {"t": "hello", "proto": Protocol.PROTO, "game": Protocol.GAME_ID, "name": Protocol.clean_name(player_name), "pace": Protocol.PACE}
	if token != "":
		msg["token"] = token
	if buy > 0:
		msg["buy"] = buy
	if not appearance.is_empty():
		msg["app"] = appearance
	_send(msg)

func _send(msg: Dictionary) -> void:
	if host_link != null:
		host_link.local_send(Protocol.encode(msg))
	elif transport != null and transport.is_connected_to_lobby():
		transport.send_message(1, msg)

# ------------------------------------------------------------------ intenties

func send_action(choice: Dictionary) -> int:
	seq += 1
	var msg := {"t": "action", "seq": seq, "a": str(choice.get("action", "fold"))}
	if choice.has("amount"):
		msg["n"] = int(choice["amount"])
	_send(msg)
	return seq

## Stemming/emote doorgeven (client-kant beperkt tot dezelfde snelheid als de host toestaat).
func send_mood(m: int) -> void:
	if not AvatarSocial.mood_ok(m) or clock - _last_mood_at < 1.5:
		return
	_last_mood_at = clock
	_send({"t": "mood", "m": m})

## Geeft true als de emote echt verstuurd is. lv (beheersing 1-3) gaat alleen mee als hij hoger is dan 1.
func send_emote(e: int, lv := 1) -> bool:
	if not AvatarSocial.emote_ok(e) or clock - _last_emote_at < 1.0:
		return false
	_last_emote_at = clock
	_send({"t": "emote", "e": e} if lv <= 1 else {"t": "emote", "e": e, "lv": AvatarSocial.clean_level(lv)})
	return true

func send_chat(text: String) -> void:
	text = Protocol.clean_text(text, Protocol.MAX_CHAT)
	if text != "":
		_send({"t": "chat", "text": text})

## Bewust opnieuw kijken (review VT-044): één openbaar kijkgebaar. Alleen de expliciete kijkactie stuurt dit; de
## kaartweergave (groot/klein, live kaartcamera) heeft er niets mee te maken (VT-133).
func send_peek() -> bool:
	if clock - _last_peek_at < PEEK_MIN:
		return false
	_last_peek_at = clock
	_send({"t": "peek"})
	return true

## Netjes vertrekken.
## Nog bezig met afscheid nemen?
func is_leaving() -> bool:
	return _leave_at >= 0.0 and transport != null and transport.is_connected_to_lobby()

func leave() -> void:
	if status == "closed":
		return
	_send({"t": "bye"})
	_leave_at = clock + LEAVE_LINGER
	_close(tr("You left the table."), false)

func _close(reason: String, emit := true) -> void:
	if status == "closed":
		return
	closed_reason = reason
	if transport != null and _leave_at < 0.0:
		transport.leave_lobby()
	_set_status("closed")
	if emit:
		closed.emit(reason)

# ------------------------------------------------------------------ transport-signalen

func _on_peer_connected(id: int) -> void:
	if id == 1:
		_hello()

func _on_peer_disconnected(id: int) -> void:
	if id != 1 or status == "closed":
		return
	if status in ["waiting", "playing"] and not ended:
		_dc_at = clock
		_retry_t = 1.0
		_set_status("reconnecting")
	else:
		_close(tr("The host is gone. The table has stopped."))

func _on_connection_failed(reason: String) -> void:
	if status == "connecting":
		_close(reason)
	# bij reconnecting: tick() probeert het opnieuw tot het venster verloopt

## Simuleert een weggevallen verbinding (tests): verbreekt zonder "bye" en verbindt daarna zelf opnieuw.
func simulate_drop() -> void:
	if transport != null:
		transport.leave_lobby()
	_on_peer_disconnected(1)

# ------------------------------------------------------------------ berichten

func _on_message(_from: int, raw: Dictionary) -> void:
	if status == "closed":
		return
	var msg := Protocol.validate(raw, true)
	if msg.is_empty():
		invalid_count += 1
		return
	if record:
		received.append(msg)
	match msg["t"]:
		"welcome":
			if msg["proto"] != Protocol.PROTO:
				_close(tr("The host uses a different protocol version."))
				return
			seat = msg["seat"]
			token = msg["token"]
			model.apply(msg)
			_set_status("playing" if started else "waiting")
			welcomed.emit(seat)
		"reject":
			reject_code = msg["code"]
			_close(msg["reason"])
		"closed":
			_close(msg["reason"])
		"lobby":
			lobby = msg
			lobby_updated.emit(msg)
		"mood", "emote", "peek":
			if started:
				social.emit(msg)
		_:
			if not GAME_TYPES.has(msg["t"]):
				return
			if msg["t"] == "state":
				started = true
				queue.clear()       # de snapshot vervangt alles wat nog niet getoond is
				_set_status("playing")
			if msg["t"] == "end":
				ended = true
			model.apply(msg)
			if msg["t"] == "turn":
				msg["at"] = Time.get_ticks_msec()      # de beurtklok loopt bij de host vanaf nu, ook als de tafel hier nog iets afspeelt
			queue.append(msg)
			game_message.emit(msg)
			if autoplay:
				_autoplay(msg)

func _autoplay(msg: Dictionary) -> void:
	if _bot == null:
		var r := RandomNumberGenerator.new()
		r.seed = hash(player_name) + seat
		_bot = Bot.new(posmod(seat, 3), r)
	if msg["t"] == "turn" and msg["s"] == seat and msg.has("legal"):
		_nack_retry = true
		var i: int = model.d(seat)
		send_action(_bot.decide(model, i))
	elif msg["t"] == "nack" and _nack_retry and model.current == model.d(seat):
		_nack_retry = false
		send_action({"action": "check" if model.legal_actions(model.d(seat)).get("can_check", false) else "fold"})
