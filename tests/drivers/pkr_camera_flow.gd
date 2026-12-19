extends SceneTree
## Driver (headless) voor test_pkr_camera: PKR-tafel (8 stoelposities, 2-6 bezet), cameramodi en overgangen,
## orbit-clamps, eigen kaarten dicht op het vilt, klik/peek-camera, director-beats en kaartflip.
## Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const Settings = preload("res://game/settings.gd")
const Dims = preload("res://game/table_dims.gd")
const SeatCam = preload("res://game/seat_cam.gd")
const CardNode = preload("res://game/card_node.gd")
const Card = preload("res://core/card.gd")

const DT := 1.0 / 60.0
var _errors: Array = []
var _checks := 0
var _view
var _scn

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.start_stack = 1000
	Session.num_bots = 5
	Session.rng_seed = 41
	create_timer(130.0).timeout.connect(func():
		print("PKRCAM TIMEOUT")
		quit(3))
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	_scn = scn
	await create_timer(1.6).timeout
	_view = scn.view
	Settings.turn_camera = 1
	root.size = Vector2i(1920, 1080)
	await process_frame
	_test_table()
	_test_modes()
	_test_transition()
	await _test_peek()
	await _test_director()
	await _test_cards()
	_test_cycle_hook()
	var ok := _errors.is_empty() and _checks > 0
	print("PKRCAM %s controles=%d fouten=%d %s" % ["OK" if ok else "FOUT", _checks, _errors.size(), "\n  ".join(_errors.slice(0, 16))])
	quit(0 if ok else 2)

func _expect(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_errors.append(msg)

func _shots_max_head(pos: Vector3) -> float:
	var best := 99.0
	for i in range(1, _view.seats.size()):      # stoel 0 = eigen oogpunt (daar zit de camera zelf in de stoelstand)
		var a = _view.seats[i].get("actor")
		if a != null and is_instance_valid(a) and a.rig != null and a.rig.head_holder != null:
			best = minf(best, pos.distance_to(_view.ship.to_local(a.rig.head_holder.global_position)))
		else:
			best = minf(best, pos.distance_to((_view.seats[i]["root"] as Node3D).position + Vector3(0, 1.2, 0)))
	return best

func _world_cam() -> Transform3D:
	return _view.ship.to_global(_view.rig.transform * _view.camera.transform)

# ------------------------------------------------------------------ tafel & stoelen

func _test_table() -> void:
	var v = _view
	var w: float = 2.0 * (Dims.A + Dims.RAIL_R)
	var d: float = 2.0 * (Dims.B + Dims.RAIL_R)
	_expect(absf(w - 1.65) < 0.03 and absf(d - 1.30) < 0.03, "PKR-ovale tafel 1,65 x 1,30 m (%.2f x %.2f)" % [w, d])
	_expect(absf(Dims.TOP_Y - 0.74) < 0.02, "tafelhoogte 0,74 m (%.3f)" % Dims.TOP_Y)
	_expect(absf(Dims.RAIL_R * 2.0 - 0.13) < 0.015, "dikke rand 0,13 m (%.3f)" % (Dims.RAIL_R * 2.0))
	_expect(v.seats.size() == 6, "6 spelers aan tafel")
	var all: Array = v.seat_slot_thetas()
	_expect(all.size() == 8, "8 fysieke stoelposities")
	var slots: Array = Dims.slot_indices(6)
	for i in v.seats.size():
		var theta: float = v.seats[i]["theta"]
		_expect(absf(angle_difference(theta, float(all[int(slots[i])]))) < 0.001, "stoel %d op positie %d" % [i, int(slots[i])])
		var root_pos: Vector3 = (v.seats[i]["root"] as Node3D).position
		var ax: float = Dims.A + Dims.SEAT_RIM
		var bz: float = Dims.B + Dims.SEAT_RIM
		var e: float = pow(root_pos.x / ax, 2.0) + pow(root_pos.z / bz, 2.0)
		_expect(absf(e - 1.0) < 0.04, "stoel %d staat op de stoelellips (%.3f)" % [i, e])
	_expect(absf((v.seats[0]["root"] as Node3D).position.x) < 0.02 and (v.seats[0]["root"] as Node3D).position.z > 0.6, "eigen stoel zuid")
	_expect(v.show_dealer == false and v.dealer != null and v.dealer.root != null and not v.dealer.root.visible, "geen dealer-personage in beeld")
	_expect(String((v.ship.get_node("Deck") as Node3D).name) == "Deck", "schoen/deck in het midden")
	_expect(absf(v.DECK_POS.x) < 0.45 and absf(v.DECK_POS.z) < 0.45, "deck in het midden van de tafel")
	_expect(v.pot_label != null, "pot-label op tafel")
	# PKR-look materialen: groene kussens (mat, niet blauw weglazend door hemelreflectie), warm houten frame,
	# teeal vilt (#2F8080-achtig) en donker houten rail i.p.v. leer
	var cm: Array = v._chair_mats()
	var cmat: Material = cm[0]
	_expect(cmat is StandardMaterial3D, "stoelkussen is een mat StandardMaterial (geen glanzende leather-shader)")
	if cmat is StandardMaterial3D:
		var cc: Color = (cmat as StandardMaterial3D).albedo_color
		_expect(cc.g > cc.r + 0.15 and cc.g > cc.b + 0.08, "kussen is groen (%.2f, %.2f, %.2f)" % [cc.r, cc.g, cc.b])
		_expect((cmat as StandardMaterial3D).roughness >= 0.6, "kussen is mat (%.2f)" % (cmat as StandardMaterial3D).roughness)
	var frame: Material = cm[1]
	_expect(frame is ShaderMaterial and (frame as ShaderMaterial).shader.resource_path.ends_with("wood.gdshader"), "stoelframe is hout")
	if frame is ShaderMaterial:
		var fcol: Color = (frame as ShaderMaterial).get_shader_parameter("wood_light")
		var fcc: float = float((frame as ShaderMaterial).get_shader_parameter("clearcoat_amount"))
		_expect(fcol.r > fcol.b and (fcol.r - fcol.b) > 0.1, "stoelframe is warm hout (%s)" % str(fcol))
		_expect(fcc <= 0.05, "stoelframe heeft geen hemelspiegelende clearcoat (%.2f)" % fcc)
	var felt_mat: ShaderMaterial = null
	for c2 in v.ship.find_children("*", "MeshInstance3D", true, false):
		var mm: Material = (c2 as MeshInstance3D).material_override
		if mm is ShaderMaterial and (mm as ShaderMaterial).shader != null and (mm as ShaderMaterial).shader.resource_path.ends_with("felt.gdshader"):
			felt_mat = mm as ShaderMaterial
			break
	_expect(felt_mat != null, "viltmateriaal gevonden")
	if felt_mat != null:
		var fc: Color = felt_mat.get_shader_parameter("felt_color")
		_expect(absf(fc.g - fc.b) < 0.02 and fc.g > 0.30 and fc.g < 0.38, "vilt is teeal/gedempt (#2F8080-achtig: %.2f, %.2f, %.2f)" % [fc.r, fc.g, fc.b])

# ------------------------------------------------------------------ cameramodi

func _test_modes() -> void:
	var v = _view
	_expect(v.camera_mode == "dynamic", "standaardstand is dynamic (%s)" % v.camera_mode)
	for m in ["dynamic", "first_person", "overview", "orbit", "south", "west", "north", "east"]:
		_expect(v.CAMERA_MODES.has(m), "camerastand %s bestaat" % m)
	var seen_modes: Array = []
	v.camera_mode_changed.connect(func(m): seen_modes.append(m))
	# overview
	v.set_camera_mode("overview", true)
	v._process(DT)
	var cpos: Vector3 = (v.rig.transform * v.camera.transform).origin
	var fwd: Vector3 = -(v.rig.transform * v.camera.transform).basis.z
	_expect(absf(cpos.y - SeatCam.OVERVIEW_HEIGHT) < 0.03, "overview hoog 2,9 m (%.2f)" % cpos.y)
	var pitch: float = rad_to_deg(asin(clampf(-fwd.y, -1.0, 1.0)))
	_expect(absf(pitch - SeatCam.OVERVIEW_PITCH) < 0.6, "overview 35 gr omlaag (%.1f)" % pitch)
	_expect(cpos.distance_to(SeatCam.OVERVIEW_CENTER) > 3.7 and cpos.distance_to(SeatCam.OVERVIEW_CENTER) < 4.0, "overview afstand 3,7-4,0 m (%.2f)" % cpos.distance_to(SeatCam.OVERVIEW_CENTER))
	_expect(cpos.z > 2.8 and cpos.z < 3.5, "overview staat achter de eigen stoel, boven de terrasvloer (z %.2f)" % cpos.z)
	_expect(_shots_max_head(cpos) > 0.55, "overview blijft ruim boven de hoofden (%.2f m)" % _shots_max_head(cpos))
	_expect(v.overview, "overview-stand zet de HUD-vlag overview")
	# first_person
	v.set_camera_mode("first_person", true)
	v._process(DT)
	var fp: Transform3D = v.rig.transform * v.camera.transform
	_expect(fp.origin.distance_to(v.SEAT_CAM_POS) < 0.02, "first_person op de eigen stoel (ooghoogte)")
	_expect(absf(fp.origin.y - 1.25) < 0.03, "first_person ooghoogte ~1,25 m (%.2f)" % fp.origin.y)
	var fpf: Vector3 = -fp.basis.z
	var fp_pitch: float = rad_to_deg(asin(clampf(-fpf.y, -1.0, 1.0)))
	_expect(absf(fp_pitch - 18.0) < 1.0, "first_person 18 gr omlaag (%.1f)" % fp_pitch)
	_expect(absf(v.camera.fov - v.fov_for_aspect(54.0)) < 0.2, "first_person fov 54 (%.1f)" % v.camera.fov)
	_expect(not v.overview, "first_person is geen overview")
	# orbit + clamps
	v.set_camera_mode("orbit", true)
	v._process(DT)
	_expect(v.orbit_input_allowed() == false, "orbit luistert niet naar muis in testmodus")
	v.orbit_pitch = 1000.0
	v.orbit_pitch = SeatCam.clamp_orbit_pitch(v.orbit_pitch)
	_expect(absf(v.orbit_pitch - 65.0) < 0.001, "orbit-hoogte max 65 gr")
	_expect(absf(SeatCam.clamp_orbit_pitch(-50.0) - 8.0) < 0.001, "orbit-hoogte min 8 gr")
	_expect(absf(SeatCam.clamp_orbit_dist(99.0) - 6.5) < 0.001, "orbit-afstand max 6,5 m")
	_expect(absf(SeatCam.clamp_orbit_dist(0.1) - 2.0) < 0.001, "orbit-afstand min 2,0 m")
	v.orbit_rest()
	v.orbit_zoom_input(100.0)
	_expect(absf(v.orbit_dist - 2.0) < 0.001, "wiel-zoom in clamp min (%.2f)" % v.orbit_dist)
	v.orbit_zoom_input(-100.0)
	_expect(absf(v.orbit_dist - 6.5) < 0.001, "wiel-zoom uit clamp max (%.2f)" % v.orbit_dist)
	v.orbit_drag_input(Vector2(0, 1.0e5))
	_expect(absf(v.orbit_pitch - 65.0) < 0.001, "sleep clamp hoogte max")
	v.orbit_drag_input(Vector2(0, -1.0e5))
	_expect(absf(v.orbit_pitch - 8.0) < 0.001, "sleep clamp hoogte min")
	v.orbit_rest()
	v._process(DT)
	var op: Vector3 = v.rig.transform.origin
	_expect(absf(op.distance_to(Vector3(0, Dims.TOP_Y, 0)) - 4.2) < 0.05, "orbit op rustafstand 4,2 m (%.2f)" % op.distance_to(Vector3(0, Dims.TOP_Y, 0)))
	# compass
	var dirs := {}
	for cm in ["west", "south", "north", "east"]:
		v.set_camera_mode(cm, true)
		v._process(DT)
		dirs[cm] = v.rig.transform.origin
		var p: Vector3 = v.rig.transform.origin
		_expect(absf(p.y - SeatCam.COMPASS_EYE_Y) < 0.02, "%s op ooghoogte (%.2f)" % [cm, p.y])
		var d2: float = Vector2(p.x, p.z).length()
		_expect(d2 > Dims.B + Dims.RAIL_R + 0.5, "%s buiten de tafelrand (%.2f)" % [cm, d2])
		var cpf: Vector3 = -(v.rig.transform * v.camera.transform).basis.z
		var cp: float = rad_to_deg(asin(clampf(-cpf.y, -1.0, 1.0)))
		_expect(absf(cp - SeatCam.COMPASS_PITCH) < 1.5, "%s ~18 gr omlaag (%.1f)" % [cm, cp])
	_expect((dirs["west"] as Vector3).x < -0.5 and (dirs["east"] as Vector3).x > 0.5 and (dirs["north"] as Vector3).z < -0.5 and (dirs["south"] as Vector3).z > 0.5, "compass-standpunten rond de tafel")
	_expect(seen_modes.size() >= 7, "camera_mode_changed-signaal per wissel (%d)" % seen_modes.size())
	v.set_camera_mode("dynamic", true)
	v._process(DT)

func _reach_frames(v, target: Vector3, max_frames := 240) -> Array:
	var prev: Vector3 = v.rig.transform.origin
	var max_step := 0.0
	var frames := 0
	var reached := -1
	for k in max_frames:
		v._process(DT)
		var p: Vector3 = v.rig.transform.origin
		max_step = maxf(max_step, p.distance_to(prev))
		prev = p
		frames += 1
		if p.distance_to(target) < 0.01:
			reached = frames
			break
	return [reached, max_step]

func _test_transition() -> void:
	var v = _view
	v.set_process(false)
	# C-01/CLD-001: handmatige vaste stand (orbit -> first_person) wisselt direct: korte cross-fade ≤0,15 s
	v.set_camera_mode("orbit", true)
	v._process(DT)
	var start: Vector3 = v.rig.transform.origin
	v.set_camera_mode("first_person", false)
	var target: Vector3 = v._mode_pose("first_person")[0].origin
	var total: float = start.distance_to(target)
	_expect(total > 1.0, "harde overgang meetbaar (%.2f m)" % total)
	var r_hard: Array = _reach_frames(v, target)
	_expect(int(r_hard[0]) >= 0, "harde overgang komt aan")
	_expect(int(r_hard[0]) <= int(0.15 / DT) + 1, "C-01: vaste stand wisselt direct (≤0,15 s, %d frames)" % int(r_hard[0]))
	_expect(float(r_hard[1]) < total * 0.5, "harde wissel: korte cross-fade zonder sprong (grootste stap %.3f van %.2f)" % [float(r_hard[1]), total])
	# ORBIT blijft vloeiend: first_person -> orbit duurt 0,45-0,9 s zonder sprong
	v.set_camera_mode("first_person", true)
	v._process(DT)
	var start2: Vector3 = v.rig.transform.origin
	v.set_camera_mode("orbit", false)
	var target2: Vector3 = v._mode_pose("orbit")[0].origin
	var total2: float = start2.distance_to(target2)
	_expect(total2 > 0.5, "orbit-overgang meetbaar (%.2f m)" % total2)
	var r_orb: Array = _reach_frames(v, target2)
	_expect(int(r_orb[0]) >= int(0.45 / DT) - 2 and int(r_orb[0]) <= int(0.90 / DT) + 3, "ORBIT vloeiend: 0,45-0,9 s (%d frames)" % int(r_orb[0]))
	_expect(float(r_orb[1]) < total2 * 0.35, "ORBIT geen sprong (grootste stap %.3f van %.2f)" % [float(r_orb[1]), total2])
	# DYNAMIC: vanuit een vaste stand korte push 0,3-0,9 s
	v.set_camera_mode("overview", true)
	v._process(DT)
	v.set_camera_mode("dynamic", false)
	var t2: Vector3 = v.base_transform().origin
	var r_dyn: Array = _reach_frames(v, t2)
	_expect(int(r_dyn[0]) >= int(0.30 / DT) - 1 and int(r_dyn[0]) <= int(0.90 / DT) + 2, "DYNAMIC korte push 0,3-0,9 s (%d frames)" % int(r_dyn[0]))
	v.set_camera_mode("dynamic", true)
	v._process(DT)
	v.set_process(true)

func _test_cycle_hook() -> void:
	var v = _view
	v.set_camera_mode("dynamic", true)
	_expect(v.cycle_camera_mode(true) == "first_person", "C-cyclus dynamic -> first_person")
	_expect(v.cycle_camera_mode(true) == "overview", "C-cyclus -> overview")
	_expect(v.cycle_camera_mode(true) == "orbit", "C-cyclus -> orbit")
	v.set_camera_mode("dynamic", true)
	v._process(DT)

# ------------------------------------------------------------------ eigen kaarten + peek

func _test_peek() -> void:
	var v = _view
	# wachten tot de eigen kaarten gedeeld zijn
	var t0 := Time.get_ticks_msec()
	while v.own_dealt < 2 or v.seats[0]["cards"].size() < 2:
		await process_frame
		if Time.get_ticks_msec() - t0 > 20000:
			break
	_expect(v.seats[0]["cards"].size() == 2, "eigen holecards gedeeld")
	for c in v.seats[0]["cards"]:
		_expect(absf(c.rotation.z - PI) < 0.02, "eigen kaart ligt dicht (gesloten) op het vilt (rot %.2f)" % c.rotation.z)
		_expect(absf(c.position.y - (Dims.TOP_Y + 0.002)) < 0.02, "eigen kaart plat op het vilt (y %.3f)" % c.position.y)
		_expect(not c.has_meta("lifted"), "eigen kaart is niet opgetild")
	# klikken op eigen kaarten via de echte camera-projectie
	await process_frame
	var c0: Node3D = v.seats[0]["cards"][0]
	var wpos: Vector3 = v.ship.to_global(c0.position)
	var screen: Vector2 = v.camera.unproject_position(wpos)
	_expect(not v.camera.is_position_behind(wpos), "eigen kaart voor de camera")
	_expect(v.own_card_at(screen), "ray/plane-hit raakt de eigen kaart (%s)" % str(screen))
	_expect(not v.own_card_at(Vector2(5, 5)), "klik in de hoek raakt de kaarten niet")
	var got_peek := [0]
	var got_ctrl := [0]
	var got_start := [0]
	var got_finish := [0]
	v.peek_requested.connect(func(seat): got_peek[0] = seat + 1)
	v.peek_started.connect(func(seat): got_start[0] = seat + 1)
	v.peek_finished.connect(func(seat): got_finish[0] = seat + 1)
	v.ctrl.peek_requested.connect(func(seat): got_ctrl[0] = seat + 1)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = screen
	v._unhandled_input(ev)
	await process_frame
	_expect(got_peek[0] == 1, "klik emit peek_requested(0)")
	_expect(got_ctrl[0] == 1, "TableView.peek_requested -> ctrl.human_peek")
	_expect(got_start[0] == 1, "start_peek_cam emit peek_started(0)")
	_expect(v.peek_active(), "peek-camera actief")
	var tex: Texture2D = v.get_peek_texture()
	_expect(tex != null and tex.get_width() == 512, "get_peek_texture() geeft de SubViewport-tekstuur")
	_expect(v.peek_cam._viewport.size == Vector2i(512, 256), "peek-viewport 2:1 (PiP linksonder)")
	v.stop_peek_cam()
	_expect(not v.peek_active() and got_finish[0] == 1, "stop_peek_cam sluit en meldt peek_finished")
	# automatisch sluiten na 3,0 s
	v.start_peek_cam(0)
	_expect(v.peek_active(), "peek opnieuw actief")
	await create_timer(v.PEEK_SECS + 0.35).timeout
	_expect(not v.peek_active(), "peek sluit vanzelf na 3,0 s")

# ------------------------------------------------------------------ director-beats

func _step_dir(v, secs: float) -> Dictionary:
	var lo := 9.0
	var far := 0.0
	var moved := false
	var head_min := 99.0
	var base: Vector3 = v.base_transform().origin
	var n := int(secs / DT)
	for k in n:
		v._process(DT)
		var p: Vector3 = v.rig.transform.origin
		lo = minf(lo, p.y)
		far = maxf(far, p.distance_to(base))
		if p.distance_to(base) > 0.25:
			moved = true
		head_min = minf(head_min, _shots_max_head(p))
	return {"lo": lo, "far": far, "moved": moved, "head": head_min, "active": v.camera_director.active or v.camera_director._returning}

func _test_director() -> void:
	var v = _view
	v.set_camera_mode("dynamic", true)
	v.camera_director.force = true
	v.set_process(false)
	for k in ["deal", "turn_other", "check", "bet", "call", "fold", "flop", "turn", "river", "win"]:
		v.look_at_event(k, 2 if k in ["turn_other", "bet", "call", "fold", "check"] else 0)
		_expect(v.camera_director.active, "beat %s actief" % k)
		var dur: float = v.camera_director._dur + 0.5
		var r: Dictionary = _step_dir(v, dur)
		_expect(r["moved"], "beat %s beweegt de camera (%.2f m)" % [k, r["far"]])
		_expect(r["lo"] > 0.32, "beat %s blijft boven de vloer/tafel (y %.2f)" % [k, r["lo"]])
		_expect(r["head"] > 0.22, "beat %s nooit in een hoofd (%.2f m)" % [k, r["head"]])
		_expect(not v.camera_director.active and not v.camera_director._returning, "beat %s eindigt" % k)
		_expect(v.rig.transform.origin.distance_to(v.base_transform().origin) < 0.05, "beat %s keert terug naar de basis" % k)
	# check: medium close-up van de tik op het vilt, 0,25-0,4 s, 0,75-1,1 m, 25-35 gr omlaag, nooit in een hoofd
	_expect(v.camera_director != null, "director bestaat")
	v.look_at_event("check", 2)
	_expect(v.camera_director._dur >= 0.25 and v.camera_director._dur <= 0.40, "check-beat 0,25-0,4 s (%.2f)" % v.camera_director._dur)
	for cs in [0, 2]:
		var cp: Array = v.camera_director._beat_pose("check", cs, 0.5)
		var cpos: Vector3 = cp[0]
		var ctgt: Vector3 = cp[1]
		var cdist: float = cpos.distance_to(ctgt)
		var ch: float = Vector2(cpos.x - ctgt.x, cpos.z - ctgt.z).length()
		var cpitch: float = rad_to_deg(atan2(cpos.y - ctgt.y, maxf(ch, 0.001)))
		var spot: Vector3 = v.camera_director._check_spot(cs)
		_expect(cdist >= 0.75 and cdist <= 1.10, "check-beat stoel %d: medium close-up 0,75-1,10 m (%.2f)" % [cs, cdist])
		_expect(cpitch >= 25.0 and cpitch <= 35.0, "check-beat stoel %d: 25-35 gr omlaag (%.1f)" % [cs, cpitch])
		_expect(Vector2(ctgt.x - spot.x, ctgt.z - spot.z).length() < 0.06, "check-beat stoel %d: mikt op de tikplek op het vilt" % cs)
		_expect(cpos.y > 0.95, "check-beat stoel %d: camera boven tafel/fiches (y %.2f)" % [cs, cpos.y])
		_expect(v.ship.to_global(cpos).distance_to(v.ship.to_global(spot)) > 0.70, "check-beat stoel %d: niet op de hand/fiches" % cs)
		_expect(_shots_max_head(cpos) > 0.22, "check-beat stoel %d: niet in een hoofd (%.2f m)" % [cs, _shots_max_head(cpos)])
	_step_dir(v, 0.5 + 0.5)
	# reveal_board: 3-5 bordkaarten leesbaar met context, camera niet in een hoofd, niet onder de rand
	var rb: Array = v.camera_director._beat_pose("reveal_board", 0, 0.5)
	var rbpos: Vector3 = rb[0]
	var rbtgt: Vector3 = rb[1]
	var rbdist: float = rbpos.distance_to(rbtgt)
	_expect(rbdist >= 0.80 and rbdist <= 1.05, "reveal_board: afstand met context 0,80-1,05 m (%.2f)" % rbdist)
	_expect(_shots_max_head(rbpos) > 0.30, "reveal_board: camera niet in/te dicht bij een hoofd (%.2f m)" % _shots_max_head(rbpos))
	var board_w: float = 4.0 * v.BOARD_STEP + Dims.CARD_SIZE.x * v.BOARD_SCALE
	var frame_w: float = 2.0 * rbdist * tan(deg_to_rad(float(rb[2])) * 0.5 * 16.0 / 9.0)
	_expect(board_w / frame_w >= 0.30 and board_w / frame_w <= 0.62, "reveal_board: 3-5 bordkaarten met context (%.0f%% beeldbreedte)" % [100.0 * board_w / frame_w])
	# deal: laag tafelbeeld dan close-up eigen kaarten
	v.look_at_event("deal", 0)
	v._process(DT * 8)
	_expect(v.rig.transform.origin.y < 0.68 or v.rig.transform.origin.z > 0.9, "deal begint laag bij de tafel (y %.2f, z %.2f)" % [v.rig.transform.origin.y, v.rig.transform.origin.z])
	_step_dir(v, 2.2)
	# showdown/reveal-volgorde: speler, speler, bordgroep, winnaar
	v._last_reveal_order = [1, 2]
	v.look_at_event("showdown", 0)
	_expect(v.camera_director.active and v.camera_director.kind == "showdown", "showdown-beat actief")
	_expect(v.camera_director._seq.size() >= 3 and v.camera_director._seq[0][0] == "reveal_seat" and v.camera_director._seq[2][0] == "reveal_board", "reveal-volgorde: spelers, bordgroep (en winnaar) (%d)" % v.camera_director._seq.size())
	var near_board := false
	var near_seat1 := false
	var total_t: float = v.camera_director._dur
	var t := 0.0
	while t < total_t + 0.1:
		v._process(DT)
		t += DT
		var p: Vector3 = v.rig.transform.origin
		if p.distance_to(Vector3(0, Dims.TOP_Y, v.BOARD_Z)) < 0.95:
			near_board = true
		if p.distance_to((v.seats[1]["root"] as Node3D).position + Vector3(0, 0.98, 0)) < 1.6:
			near_seat1 = true
	_expect(near_seat1, "reveal toont speler 1 van dichtbij")
	_expect(near_board, "reveal toont daarna de bordgroep")
	_step_dir(v, 1.2)
	# CLD-002: niet knippen binnen 0,8 s; lagere prioriteit wacht, eigen beurt neemt direct over
	v.look_at_event("check", 2)
	_expect(v.camera_director.kind == "check", "CLD-002: check-beat actief")
	v._process(DT * 6)
	v.look_at_event("fold", 2)
	_expect(v.camera_director.kind == "check", "CLD-002: lagere-prioriteit fold knipt niet binnen 0,8 s (%s)" % v.camera_director.kind)
	_step_dir(v, 0.5)
	_expect(v.camera_director.kind == "fold", "CLD-002: wachtende beat start daarna (%s)" % v.camera_director.kind)
	_step_dir(v, 1.6)
	v.look_at_event("bet", 2)
	v._process(DT * 6)
	v.look_at_event("turn_own", 0)
	_expect(v.camera_director.kind == "turn_own", "CLD-002: eigen beurt prevaleert boven lopende beat (%s)" % v.camera_director.kind)
	_step_dir(v, 1.6)
	v.camera_director.force = false
	v.set_process(true)
	# handmatige stand: alleen zachte push, geen gedwongen cut
	v.set_camera_mode("orbit", true)
	v._process(DT)
	var before: Vector3 = v.rig.transform.origin
	v.look_at_event("check", 2)
	_expect(not v.camera_director.active, "handmatige stand: geen gedwongen beat")
	v._process(DT * 6)
	_expect(v.rig.transform.origin.distance_to(before) < 0.05, "handmatige stand: camera blijft staan")
	v.set_camera_mode("dynamic", true)
	v._process(DT)

# ------------------------------------------------------------------ kaartflip

func _test_cards() -> void:
	var c := CardNode.new()
	root.add_child(c)
	c.set_card(Card.from_str("As"))
	c.position = Vector3(0, 0.742, 0)
	c.set_open(false)
	_expect(absf(c.rotation.z - PI) < 0.01, "kaart begint dicht")
	var tw: Tween = c.flip_anim(true, 0.25, 0.02)
	_expect(tw != null, "flip_anim geeft een tween")
	await create_timer(0.4).timeout
	_expect(c.is_open() and absf(c.rotation.z) < 0.01, "kaart is na flip open (lange rand)")
	_expect(absf(c.position.y - 0.742) < 0.0005, "kaart landt plat op het vilt")
	c.queue_free()
	# bordkaarten: vliegen eindigen open en plat op het bord (bestaande board_flight)
	var f: Array = _view.board_flight(Vector3(0.3, Dims.TOP_Y + 0.1, -0.2), Vector3(0.0, Dims.TOP_Y + 0.002, _view.BOARD_Z), 1.0, 0.2, 0.0)
	_expect(absf((f[1] as Vector3).z) < 0.01 and absf((f[0] as Vector3).y - (Dims.TOP_Y + 0.002)) < 0.001, "bordkaart landt open en plat op het vilt")
	var src: String = FileAccess.get_file_as_string("res://game/table_view.gd")
	_expect(src.contains("board_flight") and src.contains("rotation"), "bord-sweep gebruikt de 3D-flip om de lange rand")
