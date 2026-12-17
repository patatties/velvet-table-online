extends "case_base.gd"
## All-in-runout op de LAN-host: handen pas open als niemand meer kan inzetten, daarna elke straat op zijn eigen moment,
## en wie er halverwege bij komt ziet niet meer dan de rest van de tafel.

const Protocol = preload("res://net/protocol.gd")
const NetHost = preload("res://net/net_host.gd")
const NetClient = preload("res://net/net_client.gd")
const Runout = preload("res://core/runout.gd")

class Plan_bot:
	extends RefCounted
	var style := 2
	var shove := false
	func decide(hand, i: int) -> Dictionary:
		if shove:
			return {"action": "allin"}
		return {"action": "check" if hand.legal_actions(i)["can_check"] else "call"}

var _log: Array = []       # [host-klok, bericht]

## Host met alleen een lokale speler (autoplay uit: hij callt of checkt) en bots volgens plan. stacks overschrijft de fiches.
func _play(bots: int, shovers: Array, stacks: Dictionary, me_shoves: bool, probe := Callable()) -> Object:
	_log = []
	var host := NetHost.new()
	host.max_players = bots + 1
	host.num_bots = bots
	host.rng_seed = 9
	host.max_hands = 1
	host.hand_pause = 0.3
	assert_eq(host.open(null), "")
	var me := NetClient.new()
	me.record = true
	me.connect_local(host)
	host.tick(0.01)
	assert_true(host.start_game())
	for i in stacks:
		host.expected_total += stacks[i] - host.table.seats[i].stack
		host.table.seats[i].stack = stacks[i]
	for i in host.bots:
		var b := Plan_bot.new()
		b.shove = shovers.has(i)
		host.bots[i] = b
	var seen := 0
	var guard := 0
	while host.state != NetHost.State.FINISHED and guard < 40000:
		guard += 1
		host.tick(0.02)
		me.tick(0.02)
		while seen < me.received.size():
			var msg: Dictionary = me.received[seen]
			seen += 1
			_log.append([host.clock, msg])
			if msg["t"] == "turn" and msg.has("legal"):
				var can_check: bool = msg["legal"]["can_check"]
				me.send_action({"action": "allin"} if me_shoves else {"action": "check" if can_check else "call"})
			if probe.is_valid():
				probe.call(host, msg)
	assert_eq(me.invalid_count, 0, "alle berichten voldoen aan het schema")
	assert_eq(me.model.desyncs, 0, "spiegel klopt met de host")
	assert_eq(host.chip_violations, 0, "chipbehoud")
	assert_true(host.state == NetHost.State.FINISHED, "hand uitgespeeld")
	return host

func _kinds() -> Array:
	var out: Array = []
	for e in _log:
		if e[1]["t"] in ["board", "show", "result"]:
			out.append(e[1]["t"])
	return out

func test_handen_eerst_dan_straat_voor_straat() -> void:
	for bots in [1, 2, 5]:
		var all: Array = range(1, bots + 1)
		_play(bots, all, {}, true)
		assert_eq(_kinds(), ["show", "board", "board", "board", "show", "result"], "%d bots: volgorde" % bots)
		var prev := -1.0
		for e in _log:
			if e[1]["t"] == "board":
				var ph: int = e[1]["ph"]
				if prev >= 0.0:
					assert_gt(e[0] - prev, Runout.breath(ph) + 0.5, "adempauze voor straat %d" % ph)
				prev = e[0]
			elif e[1]["t"] == "show" and prev < 0.0:
				for h in e[1]["hands"]:
					assert_true(h["d"] != "" and not h["d"].contains("air"), "eerste show verklapt de eindhand niet: " + h["d"])

func test_zijpot_stuurt_geen_handen() -> void:
	# stoel 1 is kort en all-in; de anderen checken door en kunnen blijven inzetten
	_play(3, [1], {1: 120}, false)
	assert_eq(_kinds(), ["board", "board", "board", "show", "result"], "handen dicht tot na de river")

func test_wie_terugkomt_ziet_alleen_het_open_deel() -> void:
	var checked := [0]
	var probe := func(host, msg: Dictionary):
		if not msg["t"] in ["show", "board"] or host._runout.is_empty():
			return
		checked[0] += 1
		var st: Dictionary = host._state_for(0)
		assert_true(not Protocol.validate(st, true).is_empty(), "state voldoet aan het schema")
		assert_true(st["active"], "hand loopt nog")
		assert_eq(st["board"].size(), host._runout_board.size(), "alleen het verstuurde bord")
		var sum := 0
		for s in st["seats"]:
			sum += s["stack"] + s["total"]
		assert_eq(sum, host.expected_total, "stacks nog zonder uitbetaling")
		var flat := JSON.stringify(st["seats"])
		assert_true(not flat.contains("hole"), "geen kaarten van anderen in de state")
	_play(2, [1, 2], {}, true, probe)
	assert_gt(checked[0], 2, "state tijdens de runout bekeken")

## Host-tijd van de open handen tot de uitslag.
func _runout_secs() -> float:
	var from := -1.0
	for e in _log:
		if e[1]["t"] == "show" and from < 0.0:
			from = e[0]
		elif e[1]["t"] == "result":
			return e[0] - from
	return -1.0

func test_kleine_runout_is_kort_en_een_oudere_client_houdt_het_oude_tempo() -> void:
	_play(1, [1], {1: 30}, false)
	assert_eq(_kinds(), ["show", "board", "board", "board", "show", "result"], "zelfde berichten in dezelfde volgorde")
	var small := _runout_secs()
	_play(1, [1], {}, true)
	var big := _runout_secs()
	assert_true(small > 3.0 and small < 6.5, "om 30 fiches: %.1f s" % small)
	assert_true(big > 8.0 and big < 12.5, "om alles: %.1f s" % big)
	_play(1, [], {0: 30}, true)
	var mine := _runout_secs()
	assert_true(mine > small and mine < big, "om 30 fiches, maar een mens kan eruit: %.1f s (bot eruit %.1f, groot %.1f)" % [mine, small, big])
	print("  runout-tempo LAN: klein %.1f s, mens kan eruit %.1f s, groot %.1f s" % [small, mine, big])
	# een client met pace < 2 (proto 4, bv. een oude bouw in een test): die krijgt het oude tempo
	var old := func(host, _msg): host.meta[0]["pace"] = 1
	_play(1, [1], {1: 30}, false, old)
	var old_small := _runout_secs()
	assert_gt(old_small, small * 1.35, "met een oudere client aan tafel: %.1f s (nieuw %.1f s)" % [old_small, small])

func test_hello_met_en_zonder_tempo() -> void:
	var hello := {"t": "hello", "proto": Protocol.PROTO, "game": Protocol.GAME_ID, "name": "Joris"}
	assert_true(not Protocol.validate(hello, false).is_empty(), "een oudere client zonder pace blijft welkom")
	hello["pace"] = Protocol.PACE
	assert_eq(Protocol.validate(hello, false).get("pace"), Protocol.PACE)
	assert_eq(Protocol.PROTO, 4, "protocol 4: tafelniveau en oplopende blinds")
