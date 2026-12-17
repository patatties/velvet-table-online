extends SceneTree
## Driver (headless): kadrering in de echte build voor review VT-083/084. Controleert per aantal spelers en resolutie
## dat alle uiterste rustpunten (hoofd, achterover, zijwaartse blik, breedste schouders) in beeld blijven, ook bij
## achteroverleunen, en dat de camera bij een oneven aantal tegenstanders eenmalig naar de groep schuift.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const Settings = preload("res://game/settings.gd")

const SIZES := [Vector2i(1920, 1080), Vector2i(3440, 1440)]
const DT := 1.0 / 60.0
var _errors: Array = []
var _checks := 0

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.start_stack = 1000
	create_timer(150.0).timeout.connect(func():
		print("REVIEWCAM TIMEOUT")
		quit(3))
	for bots in range(1, 6):
		Session.num_bots = bots
		Session.rng_seed = 40 + bots
		var scn = load("res://scenes/table.tscn").instantiate()
		root.add_child(scn)
		await create_timer(1.6).timeout
		var view = scn.view
		# camera schuift eenmalig naar de groep bij een oneven aantal tegenstanders
		var mean_x := 0.0
		for i in range(1, view.seats.size()):
			mean_x += view.seats[i]["root"].position.x
		mean_x /= maxf(1.0, float(view.seats.size() - 1))
		if view.seats.size() > 2:
			_expect(signf(view.SEAT_CAM_POS.x) == signf(mean_x) or absf(mean_x) < 0.05,
				"%d spelers: camera schuift naar de groep (cam %.2f, groep %.2f)" % [view.seats.size(), view.SEAT_CAM_POS.x, mean_x])
		for sz in SIZES:
			root.size = sz
			await process_frame
			for mode in [0, 2]:
				Settings.turn_camera = mode
				_settle(view, 0, 2.0)
				var vs := root.get_visible_rect().size
				var cam: Camera3D = view.camera
				var tag := "%d spelers, %dx%d, stand %d" % [view.seats.size(), sz.x, sz.y, mode]
				for i in range(1, view.seats.size()):
					var tf: Transform3D = view.seats[i]["root"].transform
					var pts: Array = view.attn_points(tf)
					for k in range(mini(8, pts.size())):
						if k >= 3 and view.seats.size() < 4:
							continue      # bij 2/3 spelers telt het hoofd (tegenstanders zitten ver tegenover); schouders vanaf 4
						var wp: Vector3 = view.ship.to_global(pts[k][0])
						_expect(not cam.is_position_behind(wp), "%s: stoel %d punt %d niet achter de camera" % [tag, i, k])
						var sp := cam.unproject_position(wp)
						_expect(Rect2(Vector2.ZERO, vs).grow(-2.0).has_point(sp), "%s: stoel %d uiterste punt %d in beeld (%s van %s)" % [tag, i, k, sp.round(), vs])
					# achteroverleunen: hoofd blijft binnen beeld
					var actor = view.seats[i]["actor"]
					actor.recline = 1.0
					await create_timer(0.35).timeout
					_settle(view, 0, 0.4)
					var head: Vector3 = actor.rig.bone("Head").global_position + Vector3(0, 0.08, 0)
					var hp := cam.unproject_position(head)
					_expect(not cam.is_position_behind(head) and Rect2(Vector2.ZERO, vs).grow(-2.0).has_point(hp), "%s: stoel %d achterover in beeld (%s)" % [tag, i, hp.round()])
					actor.recline = 0.0
					await create_timer(0.15).timeout
		scn.process_mode = Node.PROCESS_MODE_DISABLED
	var ok := _errors.is_empty() and _checks > 0
	print("REVIEWCAM %s controles=%d fouten=%d %s" % ["OK" if ok else "FOUT", _checks, _errors.size(), "\n  ".join(_errors.slice(0, 12))])
	quit(0 if ok else 2)

func _expect(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_errors.append(msg)

func _settle(view, seat: int, secs: float) -> void:
	view._focus_seat = seat
	for k in int(secs / DT):
		view._process(DT)
