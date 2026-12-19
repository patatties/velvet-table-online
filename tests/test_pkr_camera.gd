extends "case_base.gd"
## PKR-camera (WP1/WP5-deel): tafelgeometrie (PKR-ovaal, 8 stoelposities, 2-6 bezet), cameramodi en overgangen,
## orbit-clamps, eigen kaarten dicht op het vilt + klik/peek-bron, director-beats en kaartflip (3D, lange rand).

const TableView = preload("res://game/table_view.gd")
const SeatCam = preload("res://game/seat_cam.gd")
const CameraDirector = preload("res://game/camera_director.gd")
const Dims = preload("res://game/table_dims.gd")
const CardNode = preload("res://game/card_node.gd")

func _run(script: String) -> Dictionary:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", script], out, true)
	return {"code": code, "text": "\n".join(out)}

func test_camera_driver_flow() -> void:
	var r := _run("res://tests/drivers/pkr_camera_flow.gd")
	assert_eq(r["code"], 0, "exitcode van pkr_camera_flow: " + r["text"].right(1800))
	assert_true(r["text"].contains("PKRCAM OK"), "cameramodi, peek en director: " + r["text"].right(1800))
	for line in r["text"].split("\n"):
		if line.contains("SCRIPT ERROR") or line.contains("Parse Error"):
			assert_true(false, "fout in uitvoer: " + line)

func test_camera_modi_lijst_en_standaard() -> void:
	for m in ["dynamic", "first_person", "overview", "orbit", "south", "west", "north", "east"]:
		assert_true(TableView.CAMERA_MODES.has(m), "camerastand %s" % m)
	assert_eq(TableView.CAMERA_MODES.size(), 8, "acht camerastanden")
	var v = TableView.new()
	assert_eq(v.camera_mode, "dynamic", "standaard automatic regie (dynamic)")
	assert_eq(v.CAMERA_CYCLE.size(), 8, "C-cyclus loopt alle standen langs")
	v.free()
	var src := FileAccess.get_file_as_string("res://game/table_view.gd")
	assert_true(src.contains("const CAM_TRANSITION_SECS := 0.60"), "vloeiende overgang (orbit) 0,6 s (binnen 0,45-0,9 s)")
	assert_true(src.contains("const CAM_HARD_SECS := 0.12") and src.contains("const CAM_HARD_MODES :="), "C-01: harde wissel voor vaste standen (korte cross-fade ≤0,15 s)")
	assert_true(src.contains("const CAM_DYNAMIC_SECS := 0.45"), "C-01: dynamic korte push (0,3-0,9 s)")
	assert_true(TableView.CAM_HARD_SECS <= 0.15, "harde wissel ≤0,15 s")
	for m in ["overview", "first_person", "west", "east", "north", "south"]:
		assert_true(TableView.CAM_HARD_MODES.has(m), "%s is een harde wissel" % m)
	assert_true(not TableView.CAM_HARD_MODES.has("orbit"), "orbit blijft vloeiend")
	assert_true(CameraDirector.MIN_CUT_SECS >= 0.8, "CLD-002: niet knippen binnen 0,8 s (director)")
	var cd = CameraDirector.new()
	assert_true(cd._prio("turn_own") > cd._prio("check"), "CLD-002: eigen beurt heeft voorrang")
	cd.free()
	assert_true(src.contains("func set_camera_mode(mode: String, instant := false)"), "API set_camera_mode(mode, instant)")
	assert_true(src.contains("signal camera_mode_changed(mode: String)"), "signaal camera_mode_changed")
	assert_true(src.contains("func look_at_event(kind: String, seat: int)"), "API look_at_event(kind, seat)")
	assert_true(src.contains("signal peek_requested(seat: int)"), "signaal peek_requested(seat)")
	assert_true(src.contains("func start_peek_cam(seat: int)") and src.contains("func stop_peek_cam()"), "peek-camera API")
	assert_true(src.contains("func get_peek_texture() -> Texture2D"), "get_peek_texture()")

func test_orbit_clamps_en_compass_rekenwerk() -> void:
	assert_eq(SeatCam.ORBIT_PITCH_MIN, 8.0, "orbit min 8 gr")
	assert_eq(SeatCam.ORBIT_PITCH_MAX, 65.0, "orbit max 65 gr")
	assert_eq(SeatCam.ORBIT_DIST_MIN, 2.0, "orbit min 2,0 m")
	assert_eq(SeatCam.ORBIT_DIST_MAX, 6.5, "orbit max 6,5 m")
	assert_eq(SeatCam.clamp_orbit_pitch(80.0), 65.0, "pitch clamp hoog")
	assert_eq(SeatCam.clamp_orbit_pitch(-5.0), 8.0, "pitch clamp laag")
	assert_eq(SeatCam.clamp_orbit_dist(9.0), 6.5, "afstand clamp ver")
	assert_eq(SeatCam.clamp_orbit_dist(1.0), 2.0, "afstand clamp dichtbij")
	var ol: Array = SeatCam.orbit_look(Vector3(0, 0.74, 0), 0.0, 34.0, 4.2)
	assert_true(absf((ol[0] as Vector3).distance_to(ol[1]) - 4.2) < 0.001, "orbit-afstand klopt")
	for dir in [Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1), Vector2(1, 0)]:
		var cl: Array = SeatCam.compass_look(dir, Dims.A, Dims.B, Dims.RAIL_R)
		assert_true(absf((cl[0] as Vector3).y - SeatCam.COMPASS_EYE_Y) < 0.001, "compass op ooghoogte")
		var d: Vector3 = (cl[1] as Vector3) - (cl[0] as Vector3)
		var pitch := rad_to_deg(atan2(-d.y, Vector2(d.x, d.z).length()))
		assert_true(absf(pitch - SeatCam.COMPASS_PITCH) < 0.5, "compass 18 gr omlaag (%.1f)" % pitch)
	var ov: Array = SeatCam.overview_look(Dims.A, Dims.B, 6)
	assert_true(absf((ov[0] as Vector3).y - 3.2) < 0.01, "overview hoog 3,2 m")
	var od: Vector3 = (ov[1] as Vector3) - (ov[0] as Vector3)
	var op := rad_to_deg(atan2(-od.y, Vector2(od.x, od.z).length()))
	assert_true(absf(op - 50.0) < 0.5, "overview 50 gr omlaag (%.1f)" % op)

func test_acht_stoelposities_en_kiezing() -> void:
	var v = TableView.new()
	v.A = Dims.A
	v.B = Dims.B
	var all: Array = v.seat_slot_thetas()
	assert_eq(all.size(), 8, "8 fysieke stoelposities")
	assert_true(absf(float(all[0])) < 0.001, "positie 0 = zuid")
	# klokvolgorde: positie k+1 ligt met de klok mee (grotere schermhoek) na positie k
	var prev := -1.0
	for k in 8:
		var th: float = all[k]
		var p := Vector3((v.A + Dims.SEAT_RIM) * sin(th), 0, (v.B + Dims.SEAT_RIM) * cos(th))
		var ang := fposmod(Vector2(p.x, p.z).angle() - Vector2(0, 1).angle(), TAU)
		if k == 0:
			assert_true(ang < 0.001, "positie 0 zuid")
		else:
			assert_true(ang > prev, "positie %d komt met de klok mee (%.2f rad)" % [k, ang])
		prev = ang
	# gelijke boogafstand
	var dmin := 99.0
	var dmax := 0.0
	for k in 8:
		var p1 := Vector3((v.A + Dims.SEAT_RIM) * sin(float(all[k])), 0, (v.B + Dims.SEAT_RIM) * cos(float(all[k])))
		var p2 := Vector3((v.A + Dims.SEAT_RIM) * sin(float(all[(k + 1) % 8])), 0, (v.B + Dims.SEAT_RIM) * cos(float(all[(k + 1) % 8])))
		var dd := p1.distance_to(p2)
		dmin = minf(dmin, dd)
		dmax = maxf(dmax, dd)
	assert_true(dmax - dmin < 0.05, "8 posities gelijkmatig rond de ovale tafel (%.2f-%.2f m)" % [dmin, dmax])
	for n in range(2, 7):
		var slots: Array = Dims.slot_indices(n)
		assert_eq(slots.size(), n, "%d spelers bezetten %d posities" % [n, n])
		assert_eq(slots[0], 0, "%d spelers: eigen stoel zuid" % n)
		assert_eq(v.seat_thetas(n).size(), n, "%d stoelthetas" % n)
		for s in slots:
			assert_true(int(s) >= 0 and int(s) < 8, "positie in 0..7")
	v.free()

func test_kaartflip_api() -> void:
	var c := CardNode.new()
	c.set_card(51)
	c.set_open(false)
	assert_true(not c.is_open(), "kaart dicht (rug boven)")
	c.set_open(true)
	assert_true(c.is_open(), "kaart open")
	c.set_open(false)
	# flip_anim buiten de boom zet de stand meteen (deterministisch)
	c.flip_anim(true)
	assert_true(c.is_open(), "flip_anim zonder boom zet open")
	c.free()
	var src := FileAccess.get_file_as_string("res://game/card_node.gd")
	assert_true(src.contains("func flip_anim(") and src.contains("\"rotation:z\""), "flip om de lange rand (rotation.z)")
	var tv := FileAccess.get_file_as_string("res://game/table_view.gd")
	assert_true(tv.contains("static func board_flight"), "bord-sweep met echte flip (board_flight)")
	assert_true(tv.contains("not pkr_own_closed and open_own_3d"), "eigen kaarten standaard dicht op het vilt")
	assert_true(tv.contains("func own_card_at("), "klik/ray-hit op eigen holecards")
