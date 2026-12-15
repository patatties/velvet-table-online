extends SceneTree
## Rekentijd van de handcontrole (HandGuard) voor een volle tafel: zeven personages door elkaar in rust en in gebaren,
## vaste seeds en tijdstap. Drukt per beeld gemiddelde en p99 af, voor HandGuard alleen en voor AvatarActor._update.
##   godot_console --headless --path . --script tests/drivers/hands_cost.gd [-- seconden]
const T = preload("res://tests/test_hands.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var secs := float(args[0]) if args.size() > 0 else 60.0
	await process_frame
	var t = T.new()
	var all: Array = []
	for m in 7:
		all.append(t._actor(m, 100 + m))
	var Guard = all[0].guard.get_script() if "guard" in all[0] else null
	if Guard != null:
		Guard.timed = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var g_us: Array = []
	var u_us: Array = []
	for f in int(secs * 60.0):
		# ongeveer elke 2,5 s doet iemand iets, zoals aan een echte tafel
		if rng.randf() < 1.0 / 150.0:
			t.start(all[rng.randi() % 7], T.GESTURES[rng.randi() % T.GESTURES.size()])
		if Guard != null:
			Guard.cost = 0
		var sum := 0
		for a in all:
			for tw in [a._w_tween, a._g_tween]:
				if tw != null and tw.is_valid():
					tw.custom_step(T.DT)
			var t0 := Time.get_ticks_usec()
			a._update(T.DT)
			sum += Time.get_ticks_usec() - t0
			a.rig.sync(T.DT)
		if f > 120:
			u_us.append(sum)
			g_us.append(Guard.cost if Guard != null else 0)
	print("KOSTEN hele tafel (7 personages), %d beelden" % u_us.size())
	print("  HandGuard  ", line(g_us))
	print("  _update    ", line(u_us))
	quit()

static func line(v: Array) -> String:
	v.sort()
	var s := 0.0
	for x in v:
		s += x
	return "gem=%.3f ms mediaan=%.3f p95=%.3f p99=%.3f" % [s / v.size() / 1000.0, v[v.size() / 2] / 1000.0, v[int(v.size() * 0.95)] / 1000.0, v[int(v.size() * 0.99)] / 1000.0]
