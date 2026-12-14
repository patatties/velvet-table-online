extends RefCounted
## Abstracte transport-interface voor multiplayer. Implementaties: LocalTransport (in-proces),
## later LAN en Steam (AppID 480, lobby-metadata game=velvet-table + proto). Alleen interface, geen logica.

signal peer_connected(peer_id: int)
signal peer_disconnected(peer_id: int)
signal message_received(from_peer: int, message: Dictionary)
signal lobbies_updated(lobbies: Array)

## Mijn peer-id (0 = niet verbonden).
func get_peer_id() -> int:
	return 0

func is_connected_to_lobby() -> bool:
	return false

## Maak een lobby aan. info bevat o.a. {"name": ..., "game": "velvet-table", "proto": 1, "max_players": 6}.
## Geeft de lobby-id terug ("" bij mislukken).
func host_lobby(_info: Dictionary) -> String:
	return ""

func join_lobby(_lobby_id: String) -> Error:
	return ERR_UNAVAILABLE

func leave_lobby() -> void:
	pass

## Vraag lijst met lobbies op; resultaat komt ook via lobbies_updated.
func list_lobbies() -> Array:
	return []

func send_message(_peer_id: int, _message: Dictionary) -> Error:
	return ERR_UNAVAILABLE

func broadcast(_message: Dictionary) -> Error:
	return ERR_UNAVAILABLE
