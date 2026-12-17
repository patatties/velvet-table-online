extends "case_base.gd"
## Scènewissels: nooit op een zwart of bevroren scherm blijven hangen (Leave table tijdens je eigen beurt, v0.5.1).

func test_elke_wissel_komt_licht_aan_en_laat_niets_los_achter() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/drivers/leave_flow.gd"], out, true)
	var text := "\n".join(out)
	assert_eq(code, 0, "exitcode: " + text.right(2500))
	assert_true(text.contains("WISSEL OK"), text.right(2500))

## Een timer van het spel met een callback overleeft de tafel (zie game/later.gd): uitstellen gaat altijd via Later.run.
func test_uitstellen_gaat_via_later() -> void:
	var re := RegEx.create_from_string("create_timer\\(.*\\.connect\\(")
	for dir in ["res://game", "res://game/avatar", "res://game/env", "res://scenes"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd") or f in ["later.gd", "session.gd", "update_manager.gd"]:      # horen bij het spel, niet bij een scène
				continue
			assert_true(re.search(FileAccess.get_file_as_string(dir.path_join(f))) == null, f + ": gebruik Later.run in plaats van een losse timer")

## Een statische coroutine hoort bij geen object: na elke await moet hij nagaan of zijn node er nog is.
func test_statische_coroutines_controleren_hun_node() -> void:
	for dir in ["res://game", "res://game/avatar", "res://game/env", "res://scenes", "res://net"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd"):
				continue
			var is_static := false
			var lines := FileAccess.get_file_as_string(dir.path_join(f)).split("\n")
			for i in lines.size():
				if lines[i].begins_with("func ") or lines[i].begins_with("static func "):
					is_static = lines[i].begins_with("static")
				if is_static and lines[i].strip_edges().begins_with("await "):
					assert_true("\n".join(lines.slice(i + 1, i + 4)).contains("is_instance_valid"), "%s:%d" % [f, i + 1])

## Godots eigen wissel laat de oude scène een beeld los doorlopen: alleen SceneSwitch mag wisselen.
func test_alleen_scene_switch_wisselt_van_scene() -> void:
	for dir in ["res://game", "res://game/avatar", "res://game/env", "res://scenes", "res://net"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd") or f == "scene_switch.gd":
				continue
			var src := FileAccess.get_file_as_string(dir.path_join(f))
			for call_name in ["change_scene_to_", "reload_current_scene"]:
				assert_true(not src.contains(call_name), "%s gebruikt %s: ga via SceneSwitch.go" % [f, call_name])
