extends "case_base.gd"
## Nooit de mens blokkeren: eigen beurt meteen, en na een eigen fold versneld afspelen of doorspoelen.
## Draait de driver tests/drivers/noblock_flow.gd als apart proces (headless, testmodus).

func _run(args: Array) -> Dictionary:
	var out: Array = []
	var full := ["--headless", "--path", ProjectSettings.globalize_path("res://")] + args
	var code := OS.execute(OS.get_executable_path(), full, out, true)
	return {"code": code, "text": "\n".join(out)}

func test_eigen_beurt_meteen_en_versneld_na_fold() -> void:
	var r := _run(["--script", "res://tests/drivers/noblock_flow.gd"])
	assert_eq(r["code"], 0, "exitcode van noblock_flow: " + r["text"].right(900))
	assert_true(r["text"].contains("NOBLOCK OK"), "eigen beurt meteen, fast-forward en skip: " + r["text"].right(900))
	for line in r["text"].split("\n"):
		if line.contains("SCRIPT ERROR") or line.contains("Parse Error"):
			assert_true(false, "fout in uitvoer: " + line)
