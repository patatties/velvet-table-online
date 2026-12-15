extends "case_base.gd"
## All-in als moment en de runout met open handen (drivers/allin_flow.gd), en de vaste plek van de eigen inzet.

const NEEDS_TREE := true

func _run(script: String, args: Array = []) -> Dictionary:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", script, "--"] + args, out, true)
	return {"code": code, "text": "\n".join(out)}

func _check(r: Dictionary, ok: String) -> void:
	assert_eq(r["code"], 0, "exitcode: " + r["text"].right(1500))
	assert_true(r["text"].contains(ok), ok + ": " + r["text"].right(1500))
	assert_true(not r["text"].contains("SCRIPT ERROR"), "scriptfout: " + r["text"].right(1500))

func test_eigen_allin_duel() -> void:
	_check(_run("res://tests/drivers/allin_flow.gd", ["--case", "duel"]), "ALLIN OK")

func test_allin_drie_spelers() -> void:
	_check(_run("res://tests/drivers/allin_flow.gd", ["--case", "drie"]), "ALLIN OK")

func test_allin_drie_spelers_versneld() -> void:
	_check(_run("res://tests/drivers/allin_flow.gd", ["--case", "drie", "--ff"]), "ALLIN OK")

func test_zijpot_houdt_handen_dicht() -> void:
	_check(_run("res://tests/drivers/allin_flow.gd", ["--case", "zijpot"]), "ALLIN OK")

func test_sluitende_allin_eerst_het_gezicht() -> void:
	_check(_run("res://tests/drivers/allin_flow.gd", ["--case", "slot"]), "ALLIN OK")

func test_sluitende_allin_versneld() -> void:
	_check(_run("res://tests/drivers/allin_flow.gd", ["--case", "slot", "--ff"]), "ALLIN OK")

func test_allin_zonder_camerashots() -> void:
	_check(_run("res://tests/drivers/allin_flow.gd", ["--case", "slot", "--geen-shots"]), "ALLIN OK")

## De runout-camera: bord en alle open handen binnen het vrije stuk beeld, en zo dicht mogelijk erop.
func test_runout_camera_houdt_alle_handen_in_beeld() -> void:
	var SeatCam = load("res://game/seat_cam.gd")
	var dir := Vector3(0.0, -sin(deg_to_rad(60.0)), -cos(deg_to_rad(60.0)))
	var safe := Rect2(-0.8, -0.42, 1.6, 1.02)
	var pts: Array = [Vector3(-0.75, 0.8, 0.3), Vector3(0.75, 0.8, -0.1), Vector3(0.1, 0.8, 0.5), Vector3(-0.4, 0.8, -0.45), Vector3(0.45, 0.8, 0.05)]
	for aspect in [16.0 / 10.0, 16.0 / 9.0, 3440.0 / 1440.0, 32.0 / 9.0]:
		var tan_v := tan(deg_to_rad(27.0))
		var at: Vector3 = SeatCam.fit_points(pts, dir, tan_v, aspect, safe, 0.5)
		var b := Basis.looking_at(dir, Vector3.UP)
		var vol := 0.0
		for p in pts:
			var q: Vector3 = b.inverse() * (p - at)
			var n := Vector2(q.x / (-q.z * tan_v * aspect), q.y / (-q.z * tan_v))
			assert_true(safe.grow(0.01).has_point(n), "beeld %.2f: %s valt buiten beeld" % [aspect, str(n)])
			vol = maxf(vol, maxf(absf(n.x - safe.get_center().x) / safe.size.x, absf(n.y - safe.get_center().y) / safe.size.y))
		assert_true(vol > 0.49, "niet verder weg dan nodig (%.2f)" % vol)

func test_eigen_inzet_naast_het_bord() -> void:
	_check(_run("res://tests/drivers/own_bet_spot.gd"), "PLEK OK")
