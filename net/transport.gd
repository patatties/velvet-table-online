extends RefCounted
## Abstracte transport-interface voor multiplayer. Implementaties: LocalTransport (in-proces),
## EnetTransport (LAN, ENet + UDP-beacon), later Steam (AppID 480, Steam Networking Sockets, lobby-metadata
## game=velvet-table + proto) of Epic Online Services. Alleen interface, geen logica.
## De host heeft peer-id 1. Berichten zijn Dictionaries; elke implementatie gebruikt Protocol.encode/decode
## (of geeft kopieën door) en levert alleen Dictionaries af. Schema-controle doet de spellaag (NetHost/NetClient).

signal peer_connected(peer_id: int)
signal peer_disconnected(peer_id: int)
signal message_received(from_peer: int, message: Dictionary)
signal lobbies_updated(lobbies: Array)
## Verbinden (join) is mislukt of de verbinding is weggevallen voordat ze tot stand kwam.
signal connection_failed(reason: String)

const HOST_PEER := 1

## Mijn peer-id (0 = niet verbonden).
func get_peer_id() -> int:
	return 0

func is_host() -> bool:
	return false

func is_connected_to_lobby() -> bool:
	return false

## Maak een lobby aan. info bevat o.a. {"name": ..., "game": "velvet-table", "proto": 1, "max_players": 6}.
## Geeft de lobby-id terug ("" bij mislukken).
func host_lobby(_info: Dictionary) -> String:
	return ""

## Werk de lobby-metadata bij (spelers, blinds, gestart); zichtbaar voor list_lobbies van anderen.
func update_lobby_info(_info: Dictionary) -> void:
	pass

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

## Alleen host: verbreek de verbinding met een peer (na het versturen van wat al in de wachtrij staat).
func disconnect_peer(_peer_id: int) -> void:
	pass

## Regelmatig aanroepen (elk frame of elke tick): verwerkt netwerkverkeer en zendt signalen.
func poll(_delta: float = 0.0) -> void:
	pass
