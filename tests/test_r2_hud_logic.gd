extends "case_base.gd"
## Tweede review, HUD-logicastroom (R2-001 t/m R2-042). Pure regels + de tafeldriver `drivers/r2_hud_flow.gd`.

const HudLayout = preload("res://game/hud_layout.gd")
const Hud = preload("res://game/hud.gd")
const NamePlates = preload("res://game/name_plates.gd")
const EmoteWheel = preload("res://game/emote_wheel.gd")
const Card = preload("res://core/card.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const Settings = preload("res://game/settings.gd")

func _run(script: String) -> Dictionary:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", script], out, true)
	return {"code": code, "text": "\n".join(out)}

func _fmt() -> Callable:
	return Callable(ChipStack, "format_amount")

# ---------------------------------------------------------------- R2-002/003/004/009: plaatsing

func test_paneel_wijkt_voor_obstakel() -> void:
	var bounds := Rect2(18, 0, 1884, 1080)
	var sz := Vector2(240, 40)
	# geen obstakel: gewoon waar hij wil
	assert_eq(HudLayout.clear_x(sz, 800.0, 18.0, [], bounds), 800.0)
	# dealerhoofd precies onder de balk: schuift naar een vrije plek ernaast
	var head := Rect2(900, 10, 120, 130)
	var x := HudLayout.clear_x(sz, 800.0, 18.0, [head], bounds)
	assert_true(not Rect2(x, 18, sz.x, sz.y).intersects(head), "potbalk niet over het hoofd (x=%s)" % str(x))
	assert_true(x >= 18.0 and x + sz.x <= 18.0 + 1884.0, "blijft binnen het veilige vlak")
	# obstakel dat verticaal niet raakt: geen verschuiving
	var low := Rect2(900, 600, 120, 130)
	assert_eq(HudLayout.clear_x(sz, 800.0, 18.0, [low], bounds), 800.0)

func test_log_gebruikt_echte_vensterbreedte() -> void:
	var wide := Vector2(3440, 1440)
	var norm := Vector2(1920, 1080)
	# in safe-lokale coördinaten ligt de vensterrand op ultrawide 330 px links van het veilige vlak
	assert_true(absf(HudLayout.window_side_x(wide) - (HudLayout.SAFE_MARGIN - 330.0)) < 1.0, "ultrawide: log aan de echte rand")
	assert_eq(HudLayout.window_side_x(norm), HudLayout.SAFE_MARGIN, "16:9: gewoon de veilige marge")
	assert_true(HudLayout.window_side_x(wide) < HudLayout.window_side_x(norm), "ultrawide gebruikt de extra breedte")

# ---------------------------------------------------------------- R2-017/018: uitleg bij Call

func test_call_uitleg_met_potbalkwaarden() -> void:
	var s := HudLayout.call_explain(10, 35, _fmt())
	assert_eq(s, "Call 10 · Pot 35 → 45")
	assert_true(not s.contains("into a pot"), "geen misleidende formulering meer")
	assert_eq(HudLayout.call_explain(0, 70, _fmt(), true), "Check")
	assert_eq(HudLayout.call_explain(25, 70, _fmt()), "Call 25 · Pot 70 → 95")

# ---------------------------------------------------------------- R2-021/022: voor-acties

func test_vooractie_labels_per_situatie() -> void:
	# gratis checken
	assert_eq(HudLayout.pre_label(HudLayout.PRE_CHECK_FOLD, 0, 1000, _fmt()), "", "Check/Fold is gratis gelijk aan Check")
	assert_eq(HudLayout.pre_label(HudLayout.PRE_CHECK, 0, 1000, _fmt()), "Check")
	assert_eq(HudLayout.pre_label(HudLayout.PRE_CALL_ANY, 0, 1000, _fmt()), "", "Call any is gratis gelijk aan Check")
	assert_eq(HudLayout.pre_label(HudLayout.PRE_FOLD_ANY, 0, 1000, _fmt()), "Check, otherwise fold")
	# er ligt een inzet
	assert_eq(HudLayout.pre_label(HudLayout.PRE_CHECK, 10, 1000, _fmt()), "", "Check kan niet bij een inzet")
	assert_eq(HudLayout.pre_label(HudLayout.PRE_CHECK_FOLD, 10, 1000, _fmt()), "Check, otherwise fold")
	assert_eq(HudLayout.pre_label(HudLayout.PRE_CALL_ANY, 25, 1000, _fmt(), 25), "Call up to 25")
	assert_true(not HudLayout.pre_label(HudLayout.PRE_CALL_ANY, 25, 1000, _fmt(), 25).contains("Call any"), "begrensde belofte, geen 'Call any'")
	assert_eq(HudLayout.pre_label(HudLayout.PRE_CALL_ANY, 1000, 1000, _fmt(), 1000), "Call up to 1,000 (all-in)")
	assert_eq(HudLayout.pre_label(HudLayout.PRE_FOLD_ANY, 10, 1000, _fmt()), "Fold to any bet (rest of hand)")

func test_redeneerplicht_allin_blijft_bijPreAction() -> void:
	# de HUD begrenst Call any op de gekozen to_call; de onderliggende PreAction-regels blijven getest in test_pre_action
	assert_eq(HudLayout.PRE_CHECK_FOLD, 1)
	assert_eq(HudLayout.PRE_FOLD_ANY, 4)

# ---------------------------------------------------------------- R2-024/026/032/040/041: teksten

func test_bedrag_samenvatting_en_turn_dim() -> void:
	assert_eq(HudLayout.bet_summary(25, 10, _fmt()), "To 25 · 15 more")
	assert_eq(HudLayout.bet_summary(10, 10, _fmt()), "To 10 · 0 more")
	assert_eq(HudLayout.turn_dim(true), 1.0, "knoppen worden niet gedimd")
	assert_eq(HudLayout.turn_dim(false), 1.0)

func test_straatnaam_bij_deeleerstekaart() -> void:
	assert_eq(HudLayout.street_text(1, 1, false), "Dealing flop")
	assert_eq(HudLayout.street_text(1, 3, true), "Flop")
	assert_eq(HudLayout.street_text(2, 4, true), "Turn")
	assert_eq(HudLayout.street_text(3, 5, true), "River")
	assert_eq(HudLayout.street_text(0, 0, true), "")

func test_handnaam_gegroepeerd() -> void:
	assert_eq(HudLayout.hand_groups("Two Pair, Jacks and Sevens, Ace kicker"), "Jacks ×2 · Sevens ×2 · Ace kicker")
	assert_eq(HudLayout.hand_groups("Three of a Kind, Sevens, Ace kicker"), "Sevens ×3 · Ace kicker")
	assert_eq(HudLayout.hand_groups("Flush, King high"), "King high")
	assert_eq(HudLayout.hand_groups(""), "")

func test_eigen_verandering_in_de_uitslag() -> void:
	assert_eq(HudLayout.own_result_line(-45, 945, _fmt()), "You −45 · 945 left")
	assert_eq(HudLayout.own_result_line(50, 1050, _fmt()), "You +50 · 1,050 left")
	# winnaar Kenji: eigenaar bij de netto winst en de eigen verandering op een vaste plek
	var res := {"payouts": [0, 95, 0], "net": [-45, 45, -50]}
	var out: String = Hud.win_extra_own("Net +45", "Kenji", res, 0, [945, 1050, 950], _fmt())
	assert_true(out.begins_with("Kenji · Net +45"), out)
	assert_true(out.contains("You −45 · 945 left"), out)
	# zelf winnaar: geen dubbele eigen regel, wel de eigenaar bij Net
	var res2 := {"payouts": [30, 0, 0], "net": [15, -5, -10]}
	var out2: String = Hud.win_extra_own("Net +15  ·  15 returned (uncalled bet)", "You", res2, 0, [990, 995, 990], _fmt())
	assert_true(out2.begins_with("You · Net +15"), out2)
	assert_true(not out2.contains("left"), "eigen winst staat er al als Net; geen tweede eigen regel: " + out2)

# ---------------------------------------------------------------- R2-013/035/036/039: log, kaarten, uitslag

func test_compacte_log_geen_dubbele_laatste_regel() -> void:
	var lines := ["You call 10", "Kenji folds", "Henri checks"]
	assert_eq(Hud.compact_tail(lines, "Henri checks", 2), ["You call 10", "Kenji folds"])
	assert_eq(Hud.compact_tail(lines, "anders", 2), ["Kenji folds", "Henri checks"])
	assert_eq(Hud.compact_tail(lines, "", 2), ["Kenji folds", "Henri checks"])

func test_eigen_kaarten_in_leesvolgorde() -> void:
	var c := Card.parse("4s Kd")
	var ord: Array = Hud.preview_order(c)
	var high: int = int(ord[0])
	var low: int = int(ord[1])
	assert_eq(Card.rank(high), 13, "hoogste kaart links (King)")
	assert_eq(Card.rank(low), 4, "laagste kaart rechts (Four)")
	var same := Hud.preview_order(Card.parse("Kd 4s"))
	assert_eq(same, ord, "volgorde maakt niet uit: zelfde leesvolgorde")

func test_winnaarskaarten_voor_de_uitslag() -> void:
	var res := {"payouts": [0, 95, 0]}
	var hands := Card.parse("7s Jh")
	var shown := {1: hands, 2: Card.parse("8c 6h")}
	var wh: Array = Hud.winner_hands(res, shown)
	assert_eq(wh.size(), 1)
	assert_eq(wh[0][0], 1, "alleen de winnaar")
	assert_eq(Card.rank(wh[0][1][0]), 11, "J♥ links, 7♠ rechts")

# ---------------------------------------------------------------- R2-030/042/029: naamplaatjes

class FakeCtrl:
	var human_controlled := true
	var human_seat := 0

class FakeView:
	var ctrl = FakeCtrl.new()
	var seats: Array = [{"wait": {}}, {"wait": {}}, {"wait": {}}]

func _plate_fixture(p_view = null):
	var np = NamePlates.new()
	np.view = p_view
	var root := Control.new()
	Engine.get_main_loop().root.add_child(root)
	for i in 3:
		np.plates.append(np._make_plate(root))
	return [np, root]

func test_naamplaatje_wacht_met_actielabel_op_de_fiches() -> void:
	var fv := FakeView.new()
	var fx: Array = _plate_fixture(fv)
	var np = fx[0]
	var root: Control = fx[1]
	fv.seats[1] = {"wait": {"id": 3, "bet": 25, "stack": 25}, "folded": false}
	np.refresh(1, "Kenji", "980", "Bet 25", "normal", true, "bet", "", "", 1005)
	assert_true(not np.plates[1]["pill"].visible, "R2-030: geen 'Bet 25' zolang de fiches nog niet van de stapel zijn")
	fv.seats[1] = {"wait": {}, "folded": false}
	np.refresh(1, "Kenji", "955", "Bet 25", "normal", true, "bet", "", "", 955)
	assert_true(np.plates[1]["pill"].visible and np.plates[1]["act"].text == "Bet 25", "label verschijnt met de nieuwe bedragen")
	root.queue_free()
	np.free()

func test_eigen_plaatje_toont_eindSaldo_zonder_tussentelling() -> void:
	var fx: Array = _plate_fixture(null)
	var np = fx[0]
	var root: Control = fx[1]
	var fv := FakeView.new()
	np.view = fv
	# eigen stoel: eindsaldo direct, geen teller
	np.refresh(0, "You", "945", "", "normal", true, "", "", "", 990)
	assert_eq(np.plates[0]["stack"].text, "990", "R2-029: eigen plaatje = eigen kaartpaneel")
	# andere stoel: geen onverklaarde tussenstand (994); hoofdwaarde blijft oud tot de afrekening
	np.refresh(1, "Kenji", "955", "", "normal", true, "", "", "", 955)
	np.count_stack(1, 1050, 1.0, 955)
	assert_true(np.plates[1]["counting"], "telt nog")
	assert_eq(np.plates[1]["stack"].text, "955", "R2-042: geen tussenstand als 994 in de hoofdwaarde")
	assert_true(np.plates[1].has("delta_l") and np.plates[1]["delta_l"].text == "+95", "losse +95 animeert naar de stack")
	# R2-086: leiderlijntjes zijn begrensd (max 140 px) en tijdens een snelle camerawissel blijft het anker bij de
	# laatst rustige projectie staan (zie NamePlates._process, `_calm > CAM_CALM`)
	assert_true(NamePlates.leader_ok(80.0), "lijntje van 80 px mag")
	assert_true(not NamePlates.leader_ok(141.0), "lijntje langer dan 140 px niet")
	assert_eq(NamePlates.LEAD_MAX, 140.0)
	root.queue_free()
	np.free()

func test_gevouwen_inzet_krijgt_geen_actief_label() -> void:
	var fv := FakeView.new()
	var fx: Array = _plate_fixture(fv)
	var np = fx[0]
	var root: Control = fx[1]
	np.refresh(1, "Casper", "995", "Fold", "folded", true, "fold", "", "", 995)
	assert_eq(np.plates[1]["act"].text, "Fold")
	assert_true(not np.plates[1]["pill"].visible, "A8/R2-038: gevouwen speler toont geen actief inzetlabel")
	root.queue_free()
	np.free()

# ---------------------------------------------------------------- R2-005/010/011/027: emotewiel

func test_emotewiel_vult_lege_plekken_en_markeert_stemming() -> void:
	var old_mood: int = Settings.mood
	Settings.mood = 2
	var w = EmoteWheel.new()
	w.refresh()
	var filled := 0
	for s in w.dial.slots:
		if str(s) != "":
			filled += 1
	assert_true(filled >= 5, "R2-011: beschikbare reacties vullen het wiel (%d)" % filled)
	var marked := 0
	for c in w._mood_box.get_children():
		if c is Button and c.has_meta("mood"):
			if (c as Button).text.begins_with("✓"):
				marked += 1
			if int(c.get_meta("mood")) == 2:
				assert_true((c as Button).text.begins_with("✓"), "R2-027: gekozen stemming heeft een vinkje")
	assert_eq(marked, 1, "R2-027: precies één stemming is gemarkeerd")
	# hover is alleen een omtrek: geen gevulde hover-stijl
	var btn: Button = null
	for c in w._mood_box.get_children():
		if c is Button and c.has_meta("mood") and int(c.get_meta("mood")) != 2:
			btn = c
			break
	if btn != null:
		var hov: StyleBoxFlat = btn.get_theme_stylebox("hover")
		assert_true(hov.bg_color.a < 0.5, "R2-027: hover vult niet als een tweede keuze")
		assert_eq(hov.border_color, HudLayout.UiTheme.GOLD_BRIGHT, "hover is een omtrek")
	assert_eq(w.header.text, "Reactions", "R2-005: korte kop boven de opties")
	Settings.mood = old_mood
	w.free()

# ---------------------------------------------------------------- tafeldriver

func test_r2_hud_flow() -> void:
	var r := _run("res://tests/drivers/r2_hud_flow.gd")
	for line in r["text"].split("\n"):
		assert_true(not line.contains("SCRIPT ERROR") and not line.contains("Parse Error"), "geen scriptfout: " + line)
	assert_eq(r["code"], 0, "exitcode van r2_hud_flow: " + r["text"].right(3000))
	assert_true(r["text"].contains("R2 HUD OK"), "R2-driver aan de tafel: " + r["text"].right(3000))
