extends "case_base.gd"

const Local = preload("res://net/local_transport.gd")

func test_local_transport_lobby_and_messages() -> void:
	Local.reset_all()
	var host := Local.new()
	var guest := Local.new()
	var received: Array = []
	guest.message_received.connect(func(from, msg): received.append([from, msg]))
	var id := host.host_lobby({"name": "Test", "game": "velvet-table", "proto": 1, "max_players": 2})
	assert_true(id != "")
	assert_eq(guest.list_lobbies().size(), 1)
	assert_eq(guest.join_lobby("bestaat-niet"), ERR_DOES_NOT_EXIST)
	assert_eq(guest.join_lobby(id), OK)
	assert_eq(Local.new().join_lobby(id), ERR_BUSY, "lobby vol")
	assert_eq(host.send_message(guest.get_peer_id(), {"t": "hallo"}), OK)
	assert_eq(received.size(), 1)
	assert_eq(received[0][1]["t"], "hallo")
	assert_eq(received[0][0], host.get_peer_id())
	guest.leave_lobby()
	host.leave_lobby()
	assert_eq(host.list_lobbies().size(), 0)
