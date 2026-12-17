extends "case_base.gd"
## Review hoofdstuk 1 (spelverloop en bedragen): beurt, pot, stacks, blinds, eigen kaarten en bordkaarten horen bij
## dezelfde stand van de hand. Draait de echte tafel met de menselijke stoel als apart proces (headless, testmodus).

func _run(args: Array) -> Dictionary:
	var out: Array = []
	var full := ["--headless", "--path", ProjectSettings.globalize_path("res://")] + args
	var code := OS.execute(OS.get_executable_path(), full, out, true)
	return {"code": code, "text": "\n".join(out)}

func test_beurt_pot_stacks_en_kaarten_synchroon() -> void:
	var r := _run(["--script", "res://tests/drivers/sync_flow.gd"])
	assert_eq(r["code"], 0, "exitcode van sync_flow: " + r["text"].right(1200))
	assert_true(r["text"].contains("SYNC OK"), "geen sync-fouten: " + r["text"].right(1200))
	for line in r["text"].split("\n"):
		if line.contains("SCRIPT ERROR") or line.contains("Parse Error"):
			assert_true(false, "fout in uitvoer: " + line)
