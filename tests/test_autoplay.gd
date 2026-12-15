extends "case_base.gd"
## Start de volledige game als apart proces (headless, testmodus) en controleert exitcode, log en fiches.

func _run(args: Array) -> Dictionary:
	var out: Array = []
	var full := ["--headless", "--path", ProjectSettings.globalize_path("res://")] + args
	var code := OS.execute(OS.get_executable_path(), full, out, true)
	return {"code": code, "text": "\n".join(out)}

## Engine-ruis bij het afsluiten van een --script-proces (lekmeldingen) telt niet mee; echte fouten wel.
const SHUTDOWN_NOISE := ["leaked at exit", "Unreferenced static string", "PagedAllocator", "~Thread", "wait_to_finish", "ObjectDB instances were leaked", "Leaked instance dependency"]

func _no_errors(text: String) -> bool:
	for line in text.split("\n"):
		var noise := false
		for n in SHUTDOWN_NOISE:
			if line.contains(n):
				noise = true
		if noise:
			continue
		if line.contains("ERROR") or line.contains("Parse Error") or line.contains("WARNING"):
			return false
	return true

func test_autoplay_headless_slaagt_en_fiches_kloppen() -> void:
	var r := _run(["--", "--test", "--windowed", "--mute", "--no-input-capture", "--autoplay", "6",
		"--fast", "--seed", "42", "--bots", "4", "--maxtime", "90"])
	assert_eq(r["code"], 0, "exitcode van autoplay")
	assert_true(r["text"].contains("AUTOPLAY SAMENVATTING"), "samenvatting in log")
	assert_true(r["text"].contains("\"ok\":true"), "fiches kloppen")
	assert_true(r["text"].contains("\"violations\":0"), "geen chip-schendingen")
	assert_true(r["text"].contains("\"hands\":6"), "6 handen gespeeld")
	assert_true(_no_errors(r["text"]), "geen fouten in de uitvoer: " + r["text"].right(600))

func test_menselijke_stoel_via_hud_knoppen() -> void:
	var r := _run(["--script", "res://tests/drivers/human_flow.gd"])
	assert_eq(r["code"], 0, "exitcode van human_flow: " + r["text"].right(600))
	assert_true(r["text"].contains("HUMANFLOW OK"), "human-flow gelukt: " + r["text"].right(600))
	assert_true(_no_errors(r["text"]), "geen fouten in de uitvoer: " + r["text"].right(600))

func test_fold_door_tijd_en_inzetlabels() -> void:
	var r := _run(["--script", "res://tests/drivers/timeout_flow.gd"])
	assert_eq(r["code"], 0, "exitcode van timeout_flow: " + r["text"].right(600))
	assert_true(r["text"].contains("TIMEOUTFLOW OK"), "fold door tijd = gewone fold, geen inzetlabels bij de showdown: " + r["text"].right(600))

func test_maxtime_stopt_ook_buiten_autoplay() -> void:
	# hoofdmenu (geen autoplay, geen hud-demo): --maxtime moet het proces toch stoppen
	var t0 := Time.get_ticks_msec()
	var r := _run(["--", "--test", "--windowed", "--mute", "--no-input-capture", "--no-update", "--maxtime", "2"])
	assert_eq(r["code"], 3, "exitcode 3 na --maxtime in het hoofdmenu: " + r["text"].right(400))
	assert_true(r["text"].contains("maximale testtijd"), "melding in het log")
	assert_true(Time.get_ticks_msec() - t0 < 30000, "binnen redelijke tijd gestopt")

func test_showdown_bovenaanzicht_ook_met_cinematic_uit() -> void:
	var r := _run(["--script", "res://tests/drivers/showdown_overview.gd"])
	assert_eq(r["code"], 0, "exitcode van showdown_overview: " + r["text"].right(600))
	assert_true(r["text"].contains("SHOWDOWNOVERVIEW OK"), "bovenaanzicht bij elke showdown, ook met cinematic uit: " + r["text"].right(600))
	assert_true(_no_errors(r["text"]), "geen fouten in de uitvoer: " + r["text"].right(600))

## Showdown en all-in-runout schakelen het bovenaanzicht in (TableView.auto_overview); met korte stacks komen beide vaak voor.
func test_autoplay_korte_stacks_showdown_en_runout_zonder_fouten() -> void:
	var r := _run(["--", "--test", "--windowed", "--mute", "--no-input-capture", "--autoplay", "10",
		"--fast", "--seed", "5", "--bots", "3", "--stack", "100", "--maxtime", "90"])
	assert_eq(r["code"], 0, "exitcode van autoplay")
	assert_true(r["text"].contains("\"ok\":true"), "fiches kloppen")
	assert_true(_no_errors(r["text"]), "geen fouten in de uitvoer: " + r["text"].right(600))
