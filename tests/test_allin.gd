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

func test_eigen_inzet_naast_het_bord() -> void:
	_check(_run("res://tests/drivers/own_bet_spot.gd"), "PLEK OK")
