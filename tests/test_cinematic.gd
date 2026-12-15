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
