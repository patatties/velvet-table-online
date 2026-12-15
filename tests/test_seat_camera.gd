extends "case_base.gd"
## Stoelcamera: wie aan de beurt is, is met hoofd en handen in beeld; bij de eigen beurt recht vooruit.

const TableView = preload("res://game/table_view.gd")
const SeatCam = preload("res://game/seat_cam.gd")

func _run(script: String) -> Dictionary:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", script], out, true)
	return {"code": code, "text": "\n".join(out)}

func _no_script_errors(text: String) -> void:
	for line in text.split("\n"):
		if line.contains("SCRIPT ERROR") or line.contains("Parse Error"):
			assert_true(false, "fout in uitvoer: " + line)

func test_speler_aan_de_beurt_in_beeld() -> void:
	var r := _run("res://tests/drivers/seatcam_flow.gd")
	assert_eq(r["code"], 0, "exitcode van seatcam_flow: " + r["text"].right(1500))
	assert_true(r["text"].contains("SEATCAM OK"), "hoofd en handen per stoel en resolutie: " + r["text"].right(1500))
	_no_script_errors(r["text"])

func test_log_en_pot_lopen_niet_voor() -> void:
	var r := _run("res://tests/drivers/reveal_flow.gd")
	assert_eq(r["code"], 0, "exitcode van reveal_flow: " + r["text"].right(1500))
	assert_true(r["text"].contains("REVEAL OK"), "log, hint en pot volgen de tafel: " + r["text"].right(1500))
	_no_script_errors(r["text"])

func test_draai_niet_verder_dan_nodig() -> void:
	var eye := Vector3(0, 1.3, 1.0)
	var front := [[Vector3(0, 1.2, -1.0), 0.8]]
	assert_true(absf(TableView.frame_yaw(front, eye, 0.9, 0.0)) < 0.001, "recht tegenover: niet draaien")
	var left := [[Vector3(-2.0, 1.2, 0.2), 0.8]]
	var right := [[Vector3(2.0, 1.2, 0.2), 0.8]]
	var yl := TableView.frame_yaw(left, eye, 0.9, 0.0)
	assert_true(yl > 0.2 and yl < atan2(2.0, 0.8), "links: naar links, niet helemaal tot het midden (%.2f)" % yl)
	assert_true(absf(yl + TableView.frame_yaw(right, eye, 0.9, 0.0)) < 0.001, "rechts: gespiegeld")

func test_veer_zonder_doorschot() -> void:
	var x := 0.0
	var v := 0.0
	var top := 0.0
	for k in 120:
		var s := TableView._ease_to(x, v, 0.5, TableView.ATTN_SPEED, 1.0 / 60.0)
		x = s.x
		v = s.y
		top = maxf(top, v)
		assert_true(x <= 0.505, "schiet niet door (%.3f)" % x)
	assert_true(absf(x - 0.5) < 0.01, "komt aan (%.3f)" % x)
	assert_true(top <= TableView.ATTN_SPEED + 0.001, "nooit sneller dan de grens")

func test_turn_camera_instelling_blijft_bewaard() -> void:
	var Settings = load("res://game/settings.gd")
	assert_eq(Settings.turn_camera_names().size(), 3, "Calm, Follow, Off")
	assert_eq(Settings.turn_camera_names()[SeatCam.CALM], "Calm", "stand 0")
	assert_eq(SeatCam.CALM, 0, "Calm is de standaard")
	var src := FileAccess.get_file_as_string("res://game/settings.gd")
	assert_true(src.contains("static var turn_camera := 0"), "standaard Calm")
	assert_true(src.contains("set_value(\"graphics\", \"turn_camera\"") and src.contains("get_value(\"graphics\", \"turn_camera\""), "wordt opgeslagen en geladen")

func test_calm_geeft_hooguit_een_duwtje() -> void:
	for a in [-2.0, -0.5, 0.0, 0.5, 2.0]:
		assert_true(absf(SeatCam.nudge(a)) <= deg_to_rad(1.6), "duwtje bij %.1f" % a)
	assert_true(SeatCam.nudge(0.5) > 0.0 and SeatCam.nudge(-0.5) < 0.0, "naar de speler toe")

func test_terugschuif_houdt_hoofden_binnen_beeld() -> void:
	var back := Vector3(0, 0.3, 0.95).normalized()
	var eye := Vector3(0, 1.3, 1.0)
	assert_eq(SeatCam.fit_back([Vector3(0.2, 1.2, -1.0)], eye, back, 1.0), 0.0, "past al: niet schuiven")
	var heads := [Vector3(-1.5, 1.2, -0.2), Vector3(1.4, 1.2, -0.3)]
	var b := SeatCam.fit_back(heads, eye, back, 1.0)
	assert_true(b > 0.0 and b <= SeatCam.FIT_MAX, "schuift terug (%.2f)" % b)
	for h in heads:
		var d: Vector3 = eye + back * b - h
		assert_true(absf(d.x) <= d.dot(back) + 0.001, "hoofd binnen beeld")
