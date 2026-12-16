extends SceneTree
## Mini-testrunner. Draaien (headless, geen venster):
##   godot --headless --path . --script tests/run_tests.gd [-- --filter deel_van_bestandsnaam]
## Zoekt tests/test_*.gd; elke methode test_* wordt uitgevoerd. Exitcode 1 bij falen.

const Paths = preload("res://game/paths.gd")

func _initialize() -> void:
	# tests schrijven nooit in de echte spelersmap (logs, instellingen, personage)
	Paths.override_dir = Paths.test_dir() + "-unit"
	var passed := 0
	var failed := 0
	var assertions := 0
	var failed_names: Array = []
	var files: Array = []
	var filter := ""
	var args := OS.get_cmdline_user_args()
	var fi := args.find("--filter")
	if fi >= 0 and fi + 1 < args.size():
		filter = args[fi + 1]
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd") and (filter == "" or f.contains(filter)):
			files.append(f)
	files.sort()
	# bestanden met NEEDS_TREE (echte tweens) draaien als laatste, na een beeld: dan pas zit de wortel in de boom
	var late := files.filter(func(f): return load("res://tests/" + f).get_script_constant_map().has("NEEDS_TREE"))
	files = files.filter(func(f): return not late.has(f)) + late
	# een scriptfout breekt een test stil af: de asserties erna draaien dan nooit, en hij leek toch geslaagd
	var watch := ScriptErrors.new()
	OS.add_logger(watch)
	var t0 := Time.get_ticks_msec()
	for f in files:
		if late.has(f) and not root.is_inside_tree():
			await process_frame
		var script: GDScript = load("res://tests/" + f)
		var methods: Array = []
		for m in script.get_script_method_list():
			if m["name"].begins_with("test_"):
				methods.append(m["name"])
		for m in methods:
			var inst = script.new()
			watch.take()
			inst.call(m)
			for e in watch.take():
				inst.failures.append("scriptfout: " + e)
			assertions += inst.assertions
			if inst.assertions == 0:
				inst.failures.append("test deed geen enkele assertie (script-fout?)")
			if inst.failures.is_empty():
				passed += 1
			else:
				failed += 1
				failed_names.append("%s::%s" % [f, m])
				for msg in inst.failures:
					print("  FAIL %s::%s: %s" % [f, m, msg])
	for n in failed_names:
		print("FAILED: ", n)
	print("TESTS: %d geslaagd, %d mislukt, %d asserties, %d bestanden, %.1fs" % [passed, failed, assertions, files.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if failed > 0 else 0)

class ScriptErrors extends Logger:
	var _found: Array = []
	var _lock := Mutex.new()

	func take() -> Array:
		_lock.lock()
		var out := _found
		_found = []
		_lock.unlock()
		return out

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _trace: Array) -> void:
		if type != ERROR_TYPE_SCRIPT:
			return
		_lock.lock()
		_found.append("%s (%s, %s:%d)" % [rationale if rationale != "" else code, function, file, line])
		_lock.unlock()
