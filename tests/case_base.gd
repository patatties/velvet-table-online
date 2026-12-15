extends RefCounted
## Basisklasse voor tests: eenvoudige asserties.

var failures: Array = []
var assertions := 0

func assert_true(cond: bool, msg := "") -> void:
	assertions += 1
	if not cond:
		failures.append("verwacht true. " + msg)

func assert_eq(actual, expected, msg := "") -> void:
	assertions += 1
	if actual != expected:
		failures.append("verwacht %s, kreeg %s. %s" % [str(expected), str(actual), msg])

func assert_gt(a, b, msg := "") -> void:
	assertions += 1
	if not (a > b):
		failures.append("verwacht %s > %s. %s" % [str(a), str(b), msg])

## Vrije UDP-poort op loopback voor netwerktests (ENet en LAN-ontdekking zijn UDP). Willekeurig gekozen buiten de
## vaste poorten van het spel (47610/47611) en gecontroleerd door er kort aan te binden, zodat parallelle
## Godot-runs (andere tests, een draaiend spel) niet op dezelfde poort botsen. `avoid`: poorten die al gekozen zijn.
static func free_udp_port(avoid: Array = []) -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for attempt in 200:
		var p := rng.randi_range(20000, 60999)
		if p in avoid or (p >= 47600 and p <= 47699):
			continue
		var u := PacketPeerUDP.new()
		var err := u.bind(p, "127.0.0.1")
		u.close()
		if err == OK:
			return p
	return rng.randi_range(20000, 60999)      # niets gevonden (komt niet voor): dan maar een willekeurige
