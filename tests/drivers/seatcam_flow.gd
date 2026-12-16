extends SceneTree
## Driver (wordt door test_seat_camera gestart, headless): wie aan de beurt is, is met hoofd en handen in beeld.
## Zet per aantal spelers en per resolutie de aandacht op elke stoel, laat de camera uitbewegen en projecteert het
## echte hoofd en de echte handen van het personage. Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const Settings = preload("res://game/settings.gd")

const SIZES := [Vector2i(1920, 1080), Vector2i(3440, 1440)]
const HEAD_R := 0.11       # straal van een hoofd: dat moet helemaal binnen beeld
const DT := 1.0 / 60.0
var _errors: Array = []
var _checks := 0

func _initialize() -> void:
	GameLog._opened = true          # geen logbestand in de map van de speler
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.start_stack = 1000
	create_timer(150.0).timeout.connect(func():
		print("SEATCAM TIMEOUT")
		quit(3))
	for bots in range(1, 6):
		Session.num_bots = bots
		Session.rng_seed = 40 + bots
		var scn = load("res://scenes/table.tscn").instantiate()
		root.add_child(scn)
		await create_timer(1.6).timeout
		for sz in SIZES:
			root.size = sz
			await process_frame
			Settings.turn_camera = 1      # Follow
			_check_table(scn.view, sz)
			_check_calm(scn.view, sz)
		if bots == 5:
			await _check_after_allin(scn)
		# niet vrijgeven: lopende timers van de tafel zouden dan op niets meer uitkomen
		scn.process_mode = Node.PROCESS_MODE_DISABLED
	var ok := _errors.is_empty() and _checks > 0
	print("SEATCAM %s controles=%d fouten=%d %s" % ["OK" if ok else "FOUT", _checks, _errors.size(), "\n  ".join(_errors.slice(0, 12))])
	quit(0 if ok else 2)

func _expect(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_errors.append(msg)

## Na een all-in-shot is de camera op tijd bij de volgende speler: het shot rondt af zodra die aan de beurt is en de
## camera draait op de terugweg al mee.
func _check_after_allin(scn) -> void:
	var view = scn.view
	for c in scn.ctrl.turn_started.get_connections() + scn.ctrl.action_taken.get_connections():
		(c["signal"] as Signal).disconnect(c["callable"])      # het spel zelf stuurt de camera nu niet
	_settle(view, 0, 1.0)
	var pose: Transform3D = view.cinema._look_at(Vector3(0.3, 1.6, -0.2), view.seats[4]["root"].position + Vector3(0, 1.1, 0))
	view.cinema._play("allin", func(_w: float) -> Transform3D: return pose, func(_w: float) -> Vector3: return Vector3.ZERO, 3.6, 4)
	await create_timer(1.3).timeout
	_expect(view.cinema.active and not view.cinema.returning, "all-in-shot loopt")
	view._focus_seat = 1
	view.cinema.next_player(1)
	await create_timer(0.3).timeout
	_expect(not view.cinema.returning, "all-in blijft eerst nog even in beeld")
	await create_timer(0.9).timeout
	_expect(not view.cinema.returning, "het gezicht is minstens 2 s vrij in beeld (na 0,7 s aanloop)")
	await create_timer(1.6).timeout
	_expect(not view.cinema.active, "shot klaar binnen 4,1 s na de all-in")
	var cam: Camera3D = view.camera
	var head: Vector3 = view.seats[1]["actor"].rig.bone("Head").global_position
	_expect(not cam.is_position_behind(head) and root.get_visible_rect().has_point(cam.unproject_position(head)), "camera is bij de volgende speler (%s)" % cam.unproject_position(head))

## Camera `secs` laten bewegen met de aandacht op `seat`; -> hoogste draaisnelheid (rad/s).
func _settle(view, seat: int, secs: float) -> float:
	var top := 0.0
	view._focus_seat = seat
	for k in int(secs / DT):
		var before: Basis = view.camera.transform.basis
		view._process(DT)
		top = maxf(top, before.z.angle_to(view.camera.transform.basis.z) / DT)
	return top

## Turn camera = Calm en Off: het basisbeeld toont iedereen, en een beurt beweegt de camera hooguit een duwtje.
func _check_calm(view, sz: Vector2i) -> void:
	var vs := root.get_visible_rect().size
	var cam: Camera3D = view.camera
	for m in [0, 2]:
		Settings.turn_camera = m
		_settle(view, 0, 2.0)
		var base: Vector3 = cam.transform.basis.z
		for focus in view.seats.size():
			var top := _settle(view, focus, 1.2)
			var tag := "stand %d, %d spelers, %dx%d, beurt %d" % [m, view.seats.size(), sz.x, sz.y, focus]
			_expect(top < 0.12, "%s: rustig (%.3f rad/s)" % [tag, top])
			_expect(base.angle_to(cam.transform.basis.z) < (0.035 if m == 0 else 0.004), "%s: hooguit een duwtje (%.3f rad)" % [tag, base.angle_to(cam.transform.basis.z)])
			_expect(absf(view._attn.y) + absf(view._attn.z) < 0.001, "%s: schuift niet" % tag)
			for i in range(1, view.seats.size()):
				var h: Vector3 = view.seats[i]["actor"].rig.bone("Head").global_position + Vector3(0, 0.08, 0)
				var d := -(cam.global_transform.affine_inverse() * h).z
				var px := HEAD_R / maxf(d, 0.2) / tan(deg_to_rad(cam.fov) * 0.5) * vs.y * 0.5
				var hp := cam.unproject_position(h)
				_expect(d > 1.0 and Rect2(Vector2.ZERO, vs).grow(-px).has_point(hp), "%s: gezicht van stoel %d in beeld (%s van %s, %.2f m)" % [tag, i, hp.round(), vs, d])
				for o in range(1, view.seats.size()):
					if o != i:
						var oh: Vector3 = view.seats[o]["actor"].rig.bone("Head").global_position + Vector3(0, 0.08, 0)
						_expect(cam.unproject_position(oh).distance_to(hp) > px * 1.3, "%s: gezichten %d en %d los van elkaar" % [tag, i, o])
	Settings.turn_camera = 1

func _check_table(view, sz: Vector2i) -> void:
	var vs := root.get_visible_rect().size
	var tag := "%d spelers, %dx%d" % [view.seats.size(), sz.x, sz.y]
	_expect(absf(vs.x / vs.y - float(sz.x) / sz.y) < 0.02, "%s: beeldverhouding van de test klopt (%s)" % [tag, vs])
	var cam: Camera3D = view.camera
	for seat in range(1, view.seats.size()):
		_settle(view, 0, 2.0)
		var top := _settle(view, seat, 1.2)
		_expect(top < 1.2, "%s, stoel %d: rustige beweging (%.2f rad/s)" % [tag, seat, top])
		var a = view.seats[seat]["actor"]
		var head: Vector3 = a.rig.bone("Head").global_position + Vector3(0, 0.08, 0)
		var d := -(cam.global_transform.affine_inverse() * head).z
		var px := HEAD_R / maxf(d, 0.2) / tan(deg_to_rad(cam.fov) * 0.5) * vs.y * 0.5
		var hp := cam.unproject_position(head)
		_expect(d > 0.2 and Rect2(Vector2.ZERO, vs).grow(-px).has_point(hp), "%s, stoel %d: hoofd in beeld (%s van %s)" % [tag, seat, hp.round(), vs])
		# ook achterover geleund (gemeten: hoofd tot 12 cm achter het stoelpunt)
		var lean: Vector3 = view.seats[seat]["root"].to_global(Vector3(0, 1.25, 0.12))
		_expect(Rect2(Vector2.ZERO, vs).grow(-px).has_point(cam.unproject_position(lean)), "%s, stoel %d: hoofd achterover in beeld (%s)" % [tag, seat, cam.unproject_position(lean).round()])
		for s in ["L", "R"]:
			var h: Vector3 = a.grip_point(s)
			_expect(not cam.is_position_behind(h) and Rect2(Vector2.ZERO, vs).has_point(cam.unproject_position(h)), "%s, stoel %d: hand %s in beeld" % [tag, seat, s])
		# niemand zit er met zijn hoofd voor
		for o in range(1, view.seats.size()):
			var oh: Vector3 = view.seats[o]["actor"].rig.bone("Head").global_position + Vector3(0, 0.08, 0)
			if o != seat and cam.global_position.distance_to(oh) < cam.global_position.distance_to(head):
				_expect(absf(cam.unproject_position(oh).x - hp.x) > px, "%s: stoel %d gaat niet schuil achter stoel %d" % [tag, seat, o])
		# het bord blijft in beeld
		for x in [-2.5, 2.5]:
			var b: Vector3 = view.ship.to_global(Vector3(x * view.BOARD_STEP, view.TOP_Y, view.BOARD_Z))
			_expect(Rect2(Vector2.ZERO, vs).has_point(cam.unproject_position(b)), "%s, stoel %d: bord in beeld" % [tag, seat])
	_settle(view, 0, 1.5)
	var fwd: Vector3 = view.ship.global_transform.basis.inverse() * -cam.global_transform.basis.z
	_expect(absf(atan2(fwd.x, -fwd.z)) < 0.01 and absf(view._attn.y) + absf(view._attn.z) < 0.01, "%s: eigen beurt recht vooruit (%.3f rad)" % [tag, atan2(fwd.x, -fwd.z)])
