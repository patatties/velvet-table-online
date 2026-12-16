extends "case_base.gd"
## Scènewissels: nooit op een zwart of bevroren scherm blijven hangen (Leave table tijdens je eigen beurt, v0.5.1).

func test_elke_wissel_komt_licht_aan_en_laat_niets_los_achter() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/drivers/leave_flow.gd"], out, true)
	var text := "\n".join(out)
	assert_eq(code, 0, "exitcode: " + text.right(2500))
	assert_true(text.contains("WISSEL OK"), text.right(2500))

## Godots eigen wissel laat de oude scène een beeld los doorlopen: alleen SceneSwitch mag wisselen.
func test_alleen_scene_switch_wisselt_van_scene() -> void:
	for dir in ["res://game", "res://game/avatar", "res://game/env", "res://scenes", "res://net"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd") or f == "scene_switch.gd":
				continue
			var src := FileAccess.get_file_as_string(dir.path_join(f))
			for call_name in ["change_scene_to_", "reload_current_scene"]:
				assert_true(not src.contains(call_name), "%s gebruikt %s: ga via SceneSwitch.go" % [f, call_name])
