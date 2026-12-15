extends "case_base.gd"
## Stoelcamera: wie aan de beurt is, is met hoofd en handen in beeld; bij de eigen beurt recht vooruit.

const TableView = preload("res://game/table_view.gd")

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
