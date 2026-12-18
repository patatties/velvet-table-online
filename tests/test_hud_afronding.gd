extends "case_base.gd"
## Review-afronding (VT-106, VT-125/126, VT-134, VT-140): bediening houding/stemming/gebaar in de HUD,
## zelf-spieken-stand, concept-inzet, terugblik en de noties bij VT-132/VT-039.

const Hud = preload("res://game/hud.gd")
const Settings = preload("res://game/settings.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const Posture = preload("res://game/avatar/posture.gd")

func _run(script: String) -> Dictionary:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", script], out, true)
	return {"code": code, "text": "\n".join(out)}

func test_hud_afronding_flow() -> void:
	var r := _run("res://tests/drivers/hud_afronding_flow.gd")
	for line in r["text"].split("\n"):
		assert_true(not line.contains("SCRIPT ERROR") and not line.contains("Parse Error"), "geen scriptfout: " + line)
	assert_eq(r["code"], 0, "exitcode van hud_afronding_flow: " + r["text"].right(3000))
	assert_true(r["text"].contains("HUD AFRONDING OK"), "HUD-afronding aan de tafel: " + r["text"].right(3000))

## VT-106: vier kaartstanden die samen de bestaande velden gebruiken; stand 3 is alleen zelf kijken (P).
func test_kaartweergave_vier_standen() -> void:
	var old := {"preview": Settings.card_preview, "camera": Settings.card_camera, "posture": Settings.posture, "mood": Settings.mood}
	for m in 4:
		Settings.set_card_mode(m)
		assert_eq(Settings.card_mode(), m, "stand %d roundtrip" % m)
		assert_true(Settings.card_mode_desc(m).length() > 20, "uitleg bij stand %d" % m)
		assert_true(Settings.card_mode_short_names()[m] != "", "korte naam bij stand %d" % m)
	Settings.set_card_mode(3)
	assert_true(not Settings.card_preview and not Settings.card_camera, "stand 3: geen HUD-paneel en niet open op het vilt")
	assert_eq(Settings.card_mode_names().size(), 4)
	Settings.card_preview = old["preview"]
	Settings.card_camera = old["camera"]
	Settings.posture = old["posture"]
	Settings.mood = old["mood"]

## VT-125: houding, stemming en gebaar zijn drie aparte blijvende/eenmalige kanalen.
func test_houding_en_stemming_blijven_apart() -> void:
	assert_eq(Posture.IDS.size(), 3, "drie zithoudingen")
	assert_true(Posture.valid("recline") and Posture.valid("social") and Posture.valid("attentive"))
	assert_eq(Posture.index("attentive"), 2, "volgorde voor de V-toets")
	var old_p: String = Settings.posture
	var old_m: int = Settings.mood
	Settings.posture = "recline"
	Settings.mood = 2
	assert_eq(Settings.posture, "recline", "houding staat in Settings")
	assert_eq(Settings.mood, 2, "stemming staat apart in Settings")
	Settings.posture = old_p
	Settings.mood = old_m

## VT-140: presentatie van de terugblik: stoel, soort, ontvanger, tijd; nooit kaarten.
func test_terugblik_regels() -> void:
	var recap := {"hand": 4, "winner": 1, "won": 120, "events": [
		{"t": 0.0, "seat": -1, "kind": "hand_start", "target": -1},
		{"t": 3.2, "seat": 1, "kind": "raise", "target": -1},
		{"t": 5.0, "seat": 2, "kind": "fold", "target": -1},
		{"t": 6.1, "seat": 0, "kind": "emote_0", "target": 1},
		{"t": 8.4, "seat": -1, "kind": "board_3", "target": -1},
		{"t": 9.0, "seat": -1, "kind": "hand_end", "target": -1},
	]}
	var names := ["You", "Bruno", "Elena"]
	var rows: Array = Hud.recap_rows(recap, names)
	assert_eq(rows.size(), 6, "elke gebeurtenis een regel")
	assert_eq(rows[0]["t"], "0.0s")
	assert_eq(rows[0]["text"], "Table: Hand dealt")
	assert_true(rows[1]["text"].contains("Bruno") and rows[1]["text"].contains("Raises"), "wie en soort: " + rows[1]["text"])
	assert_true(rows[3]["text"].contains("Emote") and rows[3]["text"].contains("Nod") and rows[3]["text"].contains("→") and rows[3]["text"].contains("Bruno"), "ontvanger bij een gerichte emote: " + rows[3]["text"])
	assert_true(rows[4]["text"].contains("Board: 3 cards"), "bordkaarten als aantal, geen waarden: " + rows[4]["text"])
	assert_eq(Hud.recap_winner_text(recap, names), "Winner: Bruno · 120 chips")
	assert_eq(Hud.recap_winner_text({"winner": -1}, names), "No winner")
	var txt := ""
	for r in rows:
		txt += str(r["text"]) + "\n"
	assert_true(not txt.to_lower().contains("ace") and not txt.to_lower().contains("hole"), "geen kaartwaarden: " + txt)

## VT-134: conceptfiches komen uit de bestaande stapelverdeling en zijn hooguit een paar fiches.
func test_conceptfiches() -> void:
	var c = Hud.ConceptChips.new()
	assert_eq(Hud.ConceptChips.chip_values(0), [], "geen bedrag: geen fiches")
	var old_unit: int = ChipStack.unit
	ChipStack.unit = 10
	for v in [15, 35, 60, 120, 350, 1000]:
		var vals = Hud.ConceptChips.chip_values(v)
		assert_true(vals.size() >= 1 and vals.size() <= Hud.ConceptChips.MAX_SHOWN, "%d: een paar fiches (%s)" % [v, str(vals)])
		for d in vals:
			assert_true(ChipStack.DENOMS.has(int(d)), "%d: bestaande coupure %s" % [v, str(d)])
	ChipStack.unit = old_unit
	c.set_value(0)
	assert_eq(c.amount, 0, "leeg concept tekent niets")
	c.free()

## VT-132: de bewuste tells staan los van het expressieve gezicht/de rust, en de bestaande lek-test dekking bestaat.
func test_tells_notie_en_bestaande_lek_test() -> void:
	var src := FileAccess.get_file_as_string("res://game/avatar/avatar_tells.gd")
	assert_true(src.contains("honesty"), "tells hebben eerlijkheidskans (60-80%)")
	assert_true(src.contains("Puur rekenwerk") or src.contains("geen nodes"), "tells zijn puur rekenwerk, gedocumenteerd")
	var bot := FileAccess.get_file_as_string("res://tests/test_bot_life.gd")
	assert_true(bot.contains("test_geen_onbedoeld_kaartlek_in_gezicht_en_rust"), "bestaande lek-test in test_bot_life")
	assert_true(bot.contains("test_terugblik_openbaar"), "bestaande terugblik-test in test_bot_life")
