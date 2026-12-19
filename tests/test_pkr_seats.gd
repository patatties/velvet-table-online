extends "case_base.gd"
## Altijd 8 fysieke stoelen rond de PKR-tafel (pkr-seats8): bij 2, 4 en 6 spelers staan er 8 stoelen
## (bezette posities exact op Dims.slot_indices, onbezette posities leeg met dezelfde stoelmesh).

const TableView = preload("res://game/table_view.gd")
const Dims = preload("res://game/table_dims.gd")

func _run(bots: int) -> Dictionary:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/drivers/pkr_seats_flow.gd", "--", "--bots", str(bots)], out, true)
	return {"code": code, "text": "\n".join(out)}

func test_altijd_8_fysieke_stoelen_2_4_6_spelers() -> void:
	for bots in [1, 3, 5]:
		var r := _run(bots)
		var tail: String = String(r["text"]).right(2200)
		assert_eq(r["code"], 0, "%d spelers: exitcode van pkr_seats_flow: %s" % [bots + 1, tail])
		assert_true(String(r["text"]).contains("PKRSEATS OK"), "%d spelers: 8 stoelen (bezet + leeg) kloppen: %s" % [bots + 1, tail])
		assert_true(String(r["text"]).contains("bots=%d spelers=%d" % [bots, bots + 1]), "%d spelers: juiste telling" % [bots + 1])
		assert_true(String(r["text"]).contains("stoelen=8"), "%d spelers: 8 fysieke stoelen" % [bots + 1])
		for line in String(r["text"]).split("\n"):
			if line.contains("SCRIPT ERROR") or line.contains("Parse Error"):
				assert_true(false, "fout in uitvoer: " + line)

func test_stoelaanmaak_en_lege_stoel_in_bron() -> void:
	var src := FileAccess.get_file_as_string("res://game/table_view.gd")
	assert_true(src.contains("var empty_chairs"), "lege stoelen bijgehouden naast de bezette seats")
	assert_true(src.contains("EmptySeat%d"), "lege stoel krijgt eigen naam (geen avatar/fiches)")
	assert_true(src.contains("for k in Dims.SEAT_SLOTS:"), "alle 8 fysieke stoelposities worden gebouwd")
	assert_true(src.contains("if used_slots.has(k):"), "bezette posities worden overgeslagen bij de lege stoelen")
	assert_eq(TableView.SLOT_COUNT, 8, "SLOT_COUNT = 8 fysieke stoelposities")
	assert_eq(Dims.SEAT_SLOTS, 8, "Dims.SEAT_SLOTS = 8")
