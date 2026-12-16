extends "case_base.gd"
## Filmische camera: het win-shot mag nooit door het personage van de winnaar vliegen.

const Cinematic = preload("res://game/cinematic.gd")

func test_win_shot_blijft_aan_de_tafelkant() -> void:
	# stoelen rondom een ovale tafel: stack iets binnen de rand, stoel (personage) erachter
	for k in 12:
		var ang := TAU * k / 12.0
		var out := Vector3(sin(ang), 0.0, cos(ang))
		var sp := Vector3(out.x * 0.95, 0.78, out.z * 0.6)
		var root := Vector3(out.x * 1.45, 0.0, out.z * 1.1)
		var body := Vector3(root.x, 0.0, root.z)          # romp/hoofd van het personage, horizontaal
		var sp_h := Vector3(sp.x, 0.0, sp.z)
		for s in 11:
			var w := s / 10.0
			var pt: Array = Cinematic.win_path(sp, root, w)
			var cam: Vector3 = pt[0]
			var cam_h := Vector3(cam.x, 0.0, cam.z)
			assert_true(cam_h.distance_to(body) > sp_h.distance_to(body) + 0.2,
				"stoel %d, w=%.1f: camera blijft voor de stack, ver van het personage (%.2f m)" % [k, w, cam_h.distance_to(body)])
			assert_gt((cam_h - sp_h).dot(-sp_h.normalized()), 0.3, "stoel %d, w=%.1f: camera staat aan de tafelkant van de stack" % [k, w])
			var tgt: Vector3 = pt[1]
			assert_true(tgt.y > sp.y, "kijkpunt boven de stack (gezicht in beeld)")

func test_hands_low_zet_rusthouding_en_herstelt() -> void:
	var A = load("res://game/avatar/avatar_actor.gd").new()
	A.rest_kind = "cards"
	A.hands_low(true)
	assert_eq(A.rest_kind, "lap", "handen in de schoot")
	A.hands_low(false)
	assert_eq(A.rest_kind, "rail", "zonder kaarten terug naar de rand")
	A.free()

## All-in-shot: bij elk aantal spelers en elke stoel ligt er niemand tussen de camera en het gezicht, en de camera staat ervoor.
func test_allin_shot_heeft_vrij_zicht_op_het_gezicht() -> void:
	var AllinShot = load("res://game/allin_shot.gd")
	var TableView = load("res://game/table_view.gd")
	var Dims = load("res://game/table_dims.gd")
	for n in range(2, 7):
		var v = TableView.new()
		v.A = Dims.table_size(n).x
		v.B = Dims.table_size(n).y
		var places: Array = []
		for t in v.seat_thetas(n) + [v.DEALER_THETA]:
			places.append(v._seat_place(t))
		for i in range(1, n):
			var fwd := -Basis(Vector3.UP, places[i][1]).z
			var head: Vector3 = places[i][0] + Vector3(0, 1.22, 0) + fwd * 0.08
			var others: Array = []
			for j in places.size():
				if j != i:
					others.append(places[j][0] + Vector3(0, 1.2, 0))
			var pts: Array = AllinShot.path(head, fwd, others)
			for w in [0.0, 0.5, 1.0]:
				var cam: Vector3 = (pts[0] as Vector3).lerp(pts[1], w)
				assert_true(AllinShot.blocked(cam, head, others) < 0.05, "%d spelers, stoel %d, w=%.1f: vrij zicht (%.2f)" % [n, i, w, AllinShot.blocked(cam, head, others)])
				var to := cam - head
				assert_true(rad_to_deg(Vector3(to.x, 0, to.z).angle_to(fwd)) < 62.0, "%d spelers, stoel %d: camera voor het gezicht" % [n, i])
				assert_true(to.length() > 0.5 and to.length() < 1.5, "%d spelers, stoel %d: afstand %.2f m" % [n, i, to.length()])
		v.free()

func _driver(script: String, ok: String) -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--fixed-fps", "30", "--path", ProjectSettings.globalize_path("res://"), "--script", script], out, true)
	var t := "\n".join(out)
	assert_eq(code, 0, "exitcode: " + t.right(1800))
	assert_true(t.contains(ok), ok + ": " + t.right(1800))
	assert_true(not t.contains("SCRIPT ERROR"), "scriptfout: " + t.right(1800))

## In de echte scène, 2 t/m 6 spelers, elke stoel, 16:9 en 21:9: wie all-in gaat staat het grootst in beeld.
func test_allin_shot_gaat_over_de_speler_en_niet_over_zijn_buren() -> void:
	_driver("res://tests/drivers/allin_frame.gd", "KADER OK")

## Ondertitels, hints en eindscherm: nergens het standaardlettertype van Godot.
func test_alle_teksten_in_de_lettertypes_van_het_spel() -> void:
	_driver("res://tests/drivers/font_flow.gd", "LETTERS OK")

## Wie vlak na een bordkaart vertrekt, laat geen geplande blikken achter die nog naar de verwijderde tafel kijken.
func test_tafel_verlaten_direct_na_een_bordkaart() -> void:
	_driver("res://tests/drivers/leave_after_board.gd", "VERTREK OK")

## De overgang naar het win-shot (ook vanuit het bovenaanzicht, naar de andere kant van de tafel) houdt de horizon recht.
func test_blend_kantelt_de_horizon_nooit() -> void:
	var ov := Transform3D(Basis.looking_at(Vector3(0, 0.6, -0.08) - Vector3(0, 2.75, 1.8), Vector3.UP), Vector3(0, 2.75, 1.8))
	for k in 12:
		var ang := TAU * k / 12.0
		var sp := Vector3(sin(ang) * 0.95, 0.78, cos(ang) * 0.6)
		var root := Vector3(sin(ang) * 1.45, 0.0, cos(ang) * 1.1)
		var pt: Array = Cinematic.win_path(sp, root, 0.0)
		var first := Transform3D(Basis.looking_at(pt[1] - pt[0], Vector3.UP), pt[0])
		for s in 11:
			var w := s / 10.0
			var t := Cinematic.blend(ov, first, w)
			assert_true(absf(t.basis.x.y) < 0.001, "stoel %d, w=%.1f: geen roll (%.4f)" % [k, w, t.basis.x.y])
	var same := Cinematic.blend(ov, ov, 0.5)
	assert_true(same.origin.is_equal_approx(ov.origin) and same.basis.z.is_equal_approx(ov.basis.z), "gelijke standen blijven gelijk")

func test_klein_allin_krijgt_geen_close_up() -> void:
	var C = load("res://game/cinematic.gd")
	assert_true(not C.worth_allin(30, 45, 10), "30 fiches in een pot van 45: geen shot")
	assert_true(C.worth_allin(395, 1920, 10), "grote all-in: wel een shot")
	assert_true(C.worth_allin(30, 600, 10), "laatste fiches in een grote pot: wel een shot")
	assert_true(not C.worth_allin(300, 450, 100), "telt in big blinds, niet in fiches")
