extends "case_base.gd"
## Nieuwe sessie: de getoonde tegenstanders zitten er ook echt, en de aankomst is kort, overslaanbaar en pas klaar als het
## beeld licht is.

const Lineup = preload("res://game/lineup.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")

func test_gekozen_tegenstanders_gaan_voor() -> void:
	var allowed := ["A", "B", "C", "D", "E", "F"]
	assert_eq(Lineup.seat_names(["D", "B", "F"], allowed, 2), ["D", "B"])
	assert_eq(Lineup.seat_names(["D", "X"], allowed, 3), ["D", "A", "B"], "wie niet (meer) mag, wordt aangevuld")
	assert_eq(Lineup.seat_names([], allowed, 6), allowed)

func test_keuze_is_geldig_en_elke_keer_anders() -> void:
	var ok := AvatarAppearance.bot_names([AvatarStore.load_current().model])
	var a := Lineup.pick()
	assert_eq(a.size(), Lineup.MAX)
	for n in a:
		assert_true(ok.has(n), n)
	var b := Lineup.pick(a.slice(0, 2))
	assert_true(not a.slice(0, 2).has(b[0]) and not a.slice(0, 2).has(b[1]), "andere gezichten na de knop")

func test_elk_personage_heeft_een_portret() -> void:
	for n in AvatarAppearance.bot_names():
		assert_true(Lineup.portrait(n) != null, "portret van " + n)

func test_aankomst_aan_tafel() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/drivers/arrival_flow.gd"], out, true)
	var text := "\n".join(out)
	assert_eq(code, 0, "exitcode: " + text.right(1500))
	assert_true(text.contains("ARRIVAL OK"), text.right(1500))
	for line in text.split("\n"):
		assert_true(not line.contains("SCRIPT ERROR") and not line.contains("Parse Error"), line)

func test_aankomst_blijft_kort() -> void:
	var A = load("res://game/arrival.gd")
	assert_true(A.DURATION <= 4.5, "hooguit 4,5 s")
	assert_true(A.MOVE.y <= A.DURATION and A.GREET[-1] < A.DURATION - 1.0, "beweging en groet passen erin")
