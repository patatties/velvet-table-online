extends SceneTree
## Driver (test_arrival, headless): aankomst aan tafel. Meet van eerste beeld tot de eerste hand en controleert dat er niet
## gedeeld wordt zolang het beeld donker is, dat overslaan werkt, en de korte vorm. Exitcode 0 = goed.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const Fade = preload("res://game/fade.gd")
const Arrival = preload("res://game/arrival.gd")

var _bad: Array = []

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.rng_seed = 42
	Session.start_stack = 1000
	create_timer(80.0).timeout.connect(func():
		print("ARRIVAL TIMEOUT")
		quit(3))
	await process_frame
	Settings.cinematic = true
	for bots in [1, 5]:
		var secs: float = await _case("volledig %d" % bots, bots, true, false)
		_expect(secs > 3.0 and secs < 8.0, "volledig %d bots: %.2f s" % [bots, secs])
	var skipped: float = await _case("overgeslagen", 3, true, true)
	_expect(skipped < 2.0, "overgeslagen: %.2f s" % skipped)
	Settings.cinematic = false
	var short: float = await _case("zonder camera", 3, true, false)
	_expect(short < 2.0, "zonder filmische shots kort: %.2f s" % short)
	Settings.cinematic = true
	var none: float = await _case("test", 3, false, false)
	_expect(none < 0.5, "zonder aankomst meteen: %.2f s" % none)
	print("ARRIVAL %s %s" % ["OK" if _bad.is_empty() else "FOUT", "\n  ".join(_bad)])
	quit(0 if _bad.is_empty() else 2)

func _expect(ok: bool, msg: String) -> void:
	print("  ", "goed " if ok else "FOUT ", msg)
	if not ok:
		_bad.append(msg)

func _case(label: String, bots: int, arrive: bool, skip: bool) -> float:
	Session.num_bots = bots
	Session.arrive = arrive
	Session.opponents = ["Kenji", "Elena", "Bruno", "Isa", "Victor"]
	var before := Session.opponents.slice(0, bots)
	Fade.fade_in(self, 1.1, true)
	var scn = load("res://scenes/table.tscn").instantiate()
	var got := {"dark": -1.0, "hand": false}
	root.add_child(scn)
	var t0 := Time.get_ticks_msec()
	scn.ctrl.hand_started.connect(func(_h):
		got["hand"] = true
		got["dark"] = Fade.darkness())
	var cam_at := func() -> Transform3D:      # waar de camera echt staat, los van het schommelen van het schip
		return scn.view.ship.global_transform.affine_inverse() * scn.view.camera.global_transform
	if arrive:
		Fade.fade_in(self, 1.1, true)
	if skip:
		await create_timer(0.6).timeout
		for c in scn.get_children():
			if c is Arrival:
				c.skip()
	while not got["hand"]:
		await process_frame
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	# geen sprong van de laatste stap naar het rustige basisbeeld (plek, richting en beeldhoek)
	var end: Transform3D = cam_at.call()
	var fov: float = scn.view.camera.fov
	for k in 20:
		await process_frame
	var now: Transform3D = cam_at.call()
	_expect(end.origin.distance_to(now.origin) < 0.03 and end.basis.z.angle_to(now.basis.z) < 0.03 and absf(fov - scn.view.camera.fov) < 0.5,
		"%s: geen sprong na de aankomst (%.3f m, %.3f rad, %.2f graden)" % [label, end.origin.distance_to(now.origin), end.basis.z.angle_to(now.basis.z), absf(fov - scn.view.camera.fov)])
	if arrive:
		_expect(got["dark"] <= 0.1, "%s: licht bij het delen (%.2f)" % [label, got["dark"]])
	_expect(scn.view.rig.transform.is_equal_approx(scn.view.base_transform()), "%s: camera op de stoel" % label)
	_expect(scn.hud.root.visible, "%s: HUD terug" % label)
	var sat: Array = []
	for i in range(1, scn.ctrl.table.seats.size()):
		sat.append(scn.ctrl.seat_name(i))
	_expect(sat.size() == bots and before.filter(func(n): return not sat.has(n)).size() <= 1, "%s: de getoonde mensen zitten er %s" % [label, sat])
	scn.process_mode = Node.PROCESS_MODE_DISABLED
	return secs
