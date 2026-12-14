extends "transport.gd"
## In-proces loopback-transport (stub): alle instanties in dit proces delen een lobbylijst.
## Handig voor tests en voor een lokaal spel; geen netwerk.

static var _lobbies := {}   # lobby_id -> {"info": Dictionary, "members": Array of LocalTransport}
static var _next_peer := 1
static var _next_lobby := 1

var _peer_id := 0
var _lobby_id := ""
var _hosting := false

static func reset_all() -> void:
	_lobbies.clear()
	_next_peer = 1
	_next_lobby = 1

func get_peer_id() -> int:
	return _peer_id

func is_host() -> bool:
	return _hosting and is_connected_to_lobby()

func is_connected_to_lobby() -> bool:
	return _lobby_id != ""

func host_lobby(info: Dictionary) -> String:
	if is_connected_to_lobby():
		return ""
	var id := "local-%d" % _next_lobby
	_next_lobby += 1
	_lobbies[id] = {"info": info.duplicate(), "members": []}
	_hosting = true
	_enter(id)
	return id

func join_lobby(lobby_id: String) -> Error:
	if is_connected_to_lobby():
		return ERR_ALREADY_IN_USE
	if not _lobbies.has(lobby_id):
		return ERR_DOES_NOT_EXIST
	var lob: Dictionary = _lobbies[lobby_id]
	if lob["members"].size() >= int(lob["info"].get("max_players", 6)):
		return ERR_BUSY
	_enter(lobby_id)
	return OK

func _enter(lobby_id: String) -> void:
	_peer_id = _next_peer
	_next_peer += 1
	_lobby_id = lobby_id
	var members: Array = _lobbies[lobby_id]["members"]
	for m in members:
		m.peer_connected.emit(_peer_id)
		peer_connected.emit(m._peer_id)
	members.append(self)

func leave_lobby() -> void:
	if not is_connected_to_lobby():
		return
	var members: Array = _lobbies[_lobby_id]["members"]
	members.erase(self)
	for m in members:
		m.peer_disconnected.emit(_peer_id)
	if members.is_empty():
		_lobbies.erase(_lobby_id)
	_lobby_id = ""
	_peer_id = 0
	_hosting = false

func update_lobby_info(info: Dictionary) -> void:
	if is_host():
		_lobbies[_lobby_id]["info"] = info.duplicate()

func list_lobbies() -> Array:
	var out: Array = []
	for id in _lobbies:
		var info: Dictionary = _lobbies[id]["info"].duplicate()
		info["id"] = id
		info["players"] = _lobbies[id]["members"].size()
		out.append(info)
	lobbies_updated.emit(out)
	return out

func send_message(peer_id: int, message: Dictionary) -> Error:
	if not is_connected_to_lobby():
		return ERR_UNCONFIGURED
	for m in _lobbies[_lobby_id]["members"]:
		if m._peer_id == peer_id:
			m.message_received.emit(_peer_id, message.duplicate(true))
			return OK
	return ERR_DOES_NOT_EXIST

func broadcast(message: Dictionary) -> Error:
	if not is_connected_to_lobby():
		return ERR_UNCONFIGURED
	for m in _lobbies[_lobby_id]["members"].duplicate():
		if m != self:
			m.message_received.emit(_peer_id, message.duplicate(true))
	return OK
