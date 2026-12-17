extends "case_base.gd"
## Unit-tests: codering/decodering, strikte berichtvalidatie en de view-filtering van de host
## (geen gatkaarten van anderen in hand-/state-berichten).

const Protocol = preload("res://net/protocol.gd")
const NetHost = preload("res://net/net_host.gd")
const NetClient = preload("res://net/net_client.gd")
const TableMirror = preload("res://net/table_mirror.gd")

func test_codering_heen_en_terug() -> void:
	var msg := {"t": "act", "s": 2, "a": "raise", "n": 40, "to": 60}
	var data := Protocol.encode(msg)
	assert_eq(data[0], Protocol.MAGIC)
	assert_eq(Protocol.decode(data, Protocol.MAX_FROM_HOST), msg)
	assert_eq(Protocol.validate(Protocol.decode(data, 4096), true), msg)

func test_decode_weigert_rommel() -> void:
	var good := Protocol.encode({"t": "bye"})
	assert_eq(Protocol.decode(PackedByteArray(), 1024), {}, "leeg")
	assert_eq(Protocol.decode(good, 4), {}, "groter dan de limiet")
	var bad_magic := good.duplicate()
	bad_magic[0] = 0x00
	assert_eq(Protocol.decode(bad_magic, 1024), {}, "verkeerde magic")
	var not_dict := PackedByteArray([Protocol.MAGIC, Protocol.WIRE])
	not_dict.append_array(var_to_bytes([1, 2, 3]))
	assert_eq(Protocol.decode(not_dict, 1024), {}, "geen Dictionary")
	var big := Protocol.encode({"t": "chat", "text": "x".repeat(2000)})
	assert_eq(Protocol.decode(big, Protocol.MAX_FROM_CLIENT), {}, "te groot voor client -> host")
	var truncated := good.slice(0, good.size() - 3)
	assert_eq(Protocol.decode(truncated, 1024), {}, "afgekapt")

func test_decode_deserialiseert_geen_objecten() -> void:
	var obj := RefCounted.new()
	var data := PackedByteArray([Protocol.MAGIC, Protocol.WIRE])
	data.append_array(var_to_bytes_with_objects({"t": "chat", "text": "hoi", "x": obj}))
	var out := Protocol.decode(data, 4096)
	var has_object := false
	for v in out.values():
		if typeof(v) == TYPE_OBJECT and v != null:
			has_object = true
	assert_true(not has_object, "geen object uit de bytes")

func test_validatie_client_berichten() -> void:
	assert_eq(Protocol.validate({"t": "action", "seq": 3, "a": "call"}, false), {"t": "action", "seq": 3, "a": "call"})
	assert_eq(Protocol.validate({"t": "action", "seq": 3, "a": "call", "extra": [1, 2]}, false).has("extra"), false, "onbekende velden vallen weg")
	assert_eq(Protocol.validate({"t": "action", "seq": "3", "a": "call"}, false), {}, "verkeerd type")
	assert_eq(Protocol.validate({"t": "action", "a": "call"}, false), {}, "veld ontbreekt")
	assert_eq(Protocol.validate({"t": "action", "seq": 1, "a": "call", "n": 1 << 50}, false), {}, "absurd getal")
	assert_eq(Protocol.validate({"t": "action", "seq": 1, "a": "raisemaxallin"}, false), {}, "te lange string")
	assert_eq(Protocol.validate({"t": "onbekend"}, false), {}, "onbekend type")
	assert_eq(Protocol.validate({"seq": 1}, false), {}, "geen type")
	assert_eq(Protocol.validate([1, 2], false), {}, "geen Dictionary")
	assert_eq(Protocol.validate({"t": "welcome", "proto": 1, "seat": 0, "token": "x", "table": "t", "max": 6}, false), {}, "host-type van een client")
	assert_eq(Protocol.validate({"t": "bye"}, false), {"t": "bye"})
	assert_eq(Protocol.validate({"t": "hello", "proto": 1, "game": "velvet-table", "name": "Piet"}, false)["name"], "Piet")

func test_validatie_host_berichten_genest() -> void:
	var lobby := {"t": "lobby", "name": "T", "max": 6, "sb": 5, "bb": 10, "stack": 1000, "bots": 1, "started": false,
		"players": [{"seat": 0, "name": "A", "kind": "human", "conn": true, "stack": 1000}]}
	assert_eq(Protocol.validate(lobby, true)["players"].size(), 1)
	var bad := lobby.duplicate(true)
	bad["players"][0]["stack"] = "veel"
	assert_eq(Protocol.validate(bad, true), {}, "fout in geneste lijst")
	var too_many := lobby.duplicate(true)
	for i in 7:
		too_many["players"].append(lobby["players"][0])
	assert_eq(Protocol.validate(too_many, true), {}, "te veel spelers")
	assert_eq(Protocol.validate({"t": "hand", "no": 1, "button": 0, "stacks": [1, 2], "in_hand": [1, 1], "names": ["a", "b"], "hole": [1, 2, 3]}, true), {}, "3 gatkaarten")
	assert_eq(Protocol.validate({"t": "board", "ph": 2, "c": [1, "x", 3]}, true), {}, "geen int in kaartenlijst")
	assert_eq(Protocol.validate({"t": "action", "seq": 1, "a": "fold"}, true), {}, "client-type van de host")

func test_namen_en_adressen() -> void:
	assert_eq(Protocol.clean_name("  Piet\n\t "), "Piet")
	assert_eq(Protocol.clean_name(""), "Player")
	assert_eq(Protocol.clean_name("x".repeat(50)).length(), Protocol.MAX_NAME)
	assert_eq(Protocol.clean_text("a" + String.chr(0x202E) + "b", 10), "ab", "geen richtingstekens")
	assert_eq(Protocol.parse_address("192.168.1.5:47610"), ["192.168.1.5", 47610])
	assert_eq(Protocol.parse_address("192.168.1.5"), ["192.168.1.5", Protocol.DEFAULT_PORT])
	assert_eq(Protocol.parse_address("host:99999"), [])
	assert_eq(Protocol.parse_address("host:abc"), [])
	assert_eq(Protocol.parse_address(""), [])

## Protocol 4: lobby draagt tafelniveau en blind-interval, hand draagt de (eventueel verhoogde) blinds.
func test_protocol_4_lobby_en_hand_velden() -> void:
	assert_eq(Protocol.PROTO, 4)
	var lobby := {"t": "lobby", "name": "T", "max": 6, "sb": 5, "bb": 10, "stack": 1000, "bots": 1, "started": false,
		"players": [], "level": 2, "blind_every": 8}
	var v := Protocol.validate(lobby, true)
	assert_eq(v.get("level"), 2, "tafelniveau")
	assert_eq(v.get("blind_every"), 8, "blind-interval")
	var old := lobby.duplicate()
	old.erase("level")
	old.erase("blind_every")
	assert_true(not Protocol.validate(old, true).is_empty(), "zonder de nieuwe velden blijft het schema geldig (compatibel binnen proto 4)")
	var bad := lobby.duplicate()
	bad["level"] = "scherp"
	assert_eq(Protocol.validate(bad, true), {}, "verkeerd type niveau -> ongeldig")
	var hand := {"t": "hand", "no": 1, "button": 0, "stacks": [1000, 1000], "in_hand": [1, 1], "names": ["a", "b"],
		"hole": [1, 2], "sb": 10, "bb": 20}
	var hv := Protocol.validate(hand, true)
	assert_eq(hv.get("sb"), 10)
	assert_eq(hv.get("bb"), 20)
	var badh := hand.duplicate()
	badh["bb"] = "20"
	assert_eq(Protocol.validate(badh, true), {}, "verkeerd type blind -> ongeldig")

## Host zonder netwerk: lokale speler + 3 bots. Elke stoel krijgt in hand/state alleen de eigen kaarten.
func test_view_filtering_geen_lek_van_kaarten() -> void:
	var host := NetHost.new()
	host.max_players = 4
	host.num_bots = 3
	host.speed = 100.0
	host.rng_seed = 11
	host.record = true
	assert_eq(host.open(null), "")
	var me := NetClient.new()
	me.record = true
	me.autoplay = true
	me.connect_local(host)
	host.tick(0.01)
	assert_eq(me.seat, 0, "lokale speler op stoel 0")
	assert_true(host.start_game())
	var guard := 0
	while host.hands_played < 3 and guard < 20000:
		host.tick(0.05)
		guard += 1
	assert_true(host.hands_played >= 3, "handen gespeeld zonder netwerk")
	# direct de filters van de host bevragen midden in een hand
	while (host.hand == null or host.hand.is_over()) and guard < 40000:
		host.tick(0.05)
		guard += 1
	var in_hand: Array = []
	var names: Array = []
	for s in host.table.seats:
		in_hand.append(1 if s.in_hand else 0)
		names.append(s.name)
	for seat in host.table.seats.size():
		var others: Array = []
		for j in host.table.seats.size():
			if j != seat:
				others.append_array(host.table.seats[j].hole)
		var hm: Dictionary = host._hand_msg(seat, in_hand, names)
		var st: Dictionary = host._state_for(seat)
		assert_eq(hm["hole"], host.table.seats[seat].hole if host.table.seats[seat].in_hand else [], "hand: eigen kaarten stoel %d" % seat)
		assert_eq(st["hole"], host.table.seats[seat].hole if host.table.seats[seat].in_hand else [], "state: eigen kaarten stoel %d" % seat)
		var leaked := false
		for c in hm["hole"] + st["hole"]:
			if others.has(c):
				leaked = true
		assert_true(not leaked, "geen kaarten van anderen voor stoel %d" % seat)
		# het hele bericht mag nergens anders kaarten bevatten dan in hole en board
		var flat := JSON.stringify(st.get("seats"))
		assert_true(not flat.contains("hole"), "seats-lijst bevat geen kaartvelden")
	assert_eq(Protocol.validate(host._state_for(0), true).is_empty(), false, "state voldoet aan het schema")
	# de lokale client ontving nooit kaarten van bots buiten een showdown
	var shown_ok := true
	for msg in me.received:
		if msg["t"] == "hand" and msg["hole"] != host.history[msg["no"]][0]:
			shown_ok = false
	assert_true(shown_ok, "lokale speler kreeg alleen eigen gatkaarten")
	assert_eq(me.invalid_count, 0)

func test_spiegel_draait_eigen_stoel_naar_index_0() -> void:
	var m := TableMirror.new()
	m.follow_me = true
	var seats: Array = []
	for i in 4:
		seats.append({"name": "S%d" % i, "kind": "human", "conn": true, "stack": 100 * (i + 1), "bet": 0, "total": 0,
			"in_hand": false, "folded": false, "all_in": false})
	m.apply({"t": "state", "you": 2, "hand_no": 0, "active": false, "button": 3, "sb": 5, "bb": 10, "board": [],
		"hole": [], "current": -1, "cur_bet": 0, "last_raise": 10, "seats": seats})
	assert_eq(m.seats[0].name, "S2", "eigen stoel op index 0")
	assert_eq(m.seats[1].name, "S3")
	assert_eq(m.button, 1, "knop gedraaid")
	assert_eq(m.r(0), 2)
	m.apply({"t": "hand", "no": 1, "button": 3, "stacks": [100, 200, 300, 400], "in_hand": [1, 1, 1, 1], "names": ["S0", "S1", "S2", "S3"], "hole": [5, 6]})
	assert_eq(m.seats[0].hole, [5, 6], "eigen kaarten")
	assert_eq(m.seats[1].hole, [-1, -1], "kaarten van anderen onbekend")
	m.apply({"t": "act", "s": 3, "a": "post_sb", "n": 5})
	m.apply({"t": "act", "s": 0, "a": "post_bb", "n": 10})
	assert_eq(m.seats[1].stack, 395)
	assert_eq(m.pot_total(), 15)
	assert_eq(m.public_state()["stacks"], [90, 200, 300, 395], "publieke toestand in echte volgorde")
