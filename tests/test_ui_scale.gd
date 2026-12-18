extends "case_base.gd"
## UI-schaal, leesbaarheid en layoutcontrole (rec-ui: B36-B60, D86-D88, D98).
## - UiScale-factoren: 720p/1080p = 1,0; 1440p = 1,2; nooit kleiner dan 1,0 en minstens 15 px tekst.
## - Kleurcontrast van de kleine labels op donkergroen (WCAG AA >= 4,5:1).
## - Teksten en getalnotatie consistent (Texas Hold'em-kop, tabelmaplabels, 1,050 met komma).
## - Driver die het echte menu op 1280x720, 1920x1080, 2560x1440 en 3440x1440 bouwt en op clipping,
##   lettergrootte, halve itemrijen en vaste footers controleert.

const UiScale = preload("res://game/ui/ui_scale.gd")
const UiTheme = preload("res://game/ui_theme.gd")
const Settings = preload("res://game/settings.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const Main = preload("res://scenes/main.gd")
const L = preload("res://scenes/store_logic.gd")

func test_schaalfactoren() -> void:
	assert_eq(UiScale.factor_for(720.0), 1.0, "720p blijft 1,0 (basis is 1080p, nooit verkleinen)")
	assert_eq(UiScale.factor_for(1080.0), 1.0, "1080p is de basis")
	assert_true(absf(UiScale.factor_for(1440.0) - 1.2) < 0.001, "1440p krijgt 1,2x (binnen 1,15-1,25x)")
	assert_true(UiScale.factor_for(1440.0) >= 1.15 and UiScale.factor_for(1440.0) <= 1.25, "1440p zit in de gevraagde band")
	assert_eq(UiScale.factor_for(2160.0), 1.2, "4K blijft op de maximumschaal")
	assert_eq(UiScale.MIN_FONT, 15, "minimale lettergrootte 15 px")

func test_schaal_wordt_op_de_menu_toegepast_en_teruggezet() -> void:
	var src := FileAccess.get_file_as_string("res://scenes/main.gd")
	assert_true(src.contains("UiScale.apply"), "hoofdmenu zet de UI-schaal")
	assert_true(src.contains("content_scale_factor = 1.0"), "bij verlaten van het menu gaat de schaal terug (tafel-HUD houdt zijn eigen schaal)")
	assert_true(src.contains("get_window().size_changed.connect"), "schaal volgt het venster als dat van grootte verandert")

func _contrast(a: Color, b: Color) -> float:
	var la := a.srgb_to_linear().get_luminance()
	var lb := b.srgb_to_linear().get_luminance()
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

func test_contrast_goud_op_donkergroen() -> void:
	for bg in [UiTheme.PANEL, UiTheme.PANEL_SOLID, UiTheme.INK]:
		for fg in [UiTheme.GOLD, UiTheme.GOLD_SOFT, UiTheme.GOLD_BRIGHT, UiTheme.TEXT_DIM, UiTheme.CREAM]:
			assert_gt(_contrast(fg, bg), 4.5, "klein label %s op %s haalt 4,5:1 (was %.2f)" % [str(fg), str(bg), _contrast(fg, bg)])
	# de kleine labels in de menu's gebruiken GOLD_SOFT/TEXT_DIM; GOLD_DIM is alleen nog rand/oud en haalt het niet
	assert_true(_contrast(UiTheme.GOLD_DIM, UiTheme.PANEL) < 4.5, "GOLD_DIM is inderdaad te donker voor kleine tekst")

func test_teksten_consistent() -> void:
	var tm := FileAccess.get_file_as_string("res://game/ui/table_map.gd")
	assert_true(tm.contains("tr(\"Dealer\")"), "tabelmaplabel Dealer met hoofdletter")
	assert_true(tm.contains("tr(\"Left of you\")") and tm.contains("tr(\"Right of you\")"), "tabelmaplabels Left of you / Right of you")
	assert_true(tm.contains("tr(\"You\")"), "tabelmaplabel You")
	assert_true(not tm.contains("left of you"), "geen oude kleine schrijfwijze meer")
	var ms := FileAccess.get_file_as_string("res://scenes/main.gd")
	assert_true(ms.contains("tr(\"Texas Hold'em · Play vs Bots\")"), "variantkop houdt de vaste schrijfwijze Texas Hold'em · Play vs Bots")
	assert_true(ms.contains("tr(\"High-stakes atmosphere. Nothing to lose.\")"), "tagline blijft ongewijzigd")
	var orow := FileAccess.get_file_as_string("res://scenes/opponents_row.gd")
	for t in ["tr(\"Lock\")", "tr(\"Locked\")", "tr(\"Swap\")", "const EMPTY_TEXT := \"Add bot\"", "const LAN_TEXT := \"LAN player slot\""]:
		assert_true(orow.contains(t), "tegenstanderrij gebruikt " + t)

func test_getalnotatie_uniform() -> void:
	assert_eq(ChipStack.format_amount(1050), "1,050", "duizendtallen met komma")
	assert_eq(L.num(1050), "1,050", "winkel gebruikt dezelfde notatie")
	# bedragen (blinds) blijven zonder komma
	assert_eq(Main.stack_blinds_text(1000), "Blinds 5/10 · 100 BB", "blinds zonder komma, diepte in BB")
	assert_true(FileAccess.get_file_as_string("res://scenes/lan_menu.gd").contains("ChipStack.format_amount(s)"), "LAN-stackkeuze met komma")
	assert_true(FileAccess.get_file_as_string("res://scenes/avatar_screen.gd").contains("ChipStack.format_amount"), "creator-melding met komma")
	assert_true(FileAccess.get_file_as_string("res://scenes/creator_items.gd").contains("ChipStack.format_amount"), "prijs op itembutton met komma")

func test_vaste_footers_en_rijen_in_bron() -> void:
	var ms := FileAccess.get_file_as_string("res://scenes/main.gd")
	assert_true(ms.contains("vaste footer binnen het paneel"), "New Session-footer zit in het paneel")
	assert_true(not ms.contains("_settings_box.scale = Vector2(s, s)"), "settings worden niet meer verkleind")
	var ss := FileAccess.get_file_as_string("res://scenes/store_screen.gd")
	assert_true(ss.contains("_scroll.custom_minimum_size.y = rows * row_h - 8.0"), "schap toont alleen hele rijen")
	assert_true(ss.contains("_scroll.clip_contents = true"), "schap knipt op de rijgrens")
	var av := FileAccess.get_file_as_string("res://scenes/avatar_screen.gd")
	assert_true(av.contains("_moves_box.columns = 2"), "emotewiel in creator in twee kolommen (past op 600 hoog)")
	var gp := FileAccess.get_file_as_string("res://game/game_settings_panel.gd")
	assert_true(gp.contains("_fit_scroll") and gp.contains("ScrollContainer"), "in-game instellingen scrollen binnen het scherm")

func test_layout_driver_vier_resoluties() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/drivers/ui_scale_flow.gd"], out, true)
	var text := "\n".join(out)
	assert_eq(code, 0, "exitcode van ui_scale_flow: " + text.right(4000))
	assert_true(text.contains("UI SCALE OK"), text.right(4000))
	assert_true(not text.contains("SCRIPT ERROR") and not text.contains("Parse Error"), text.right(4000))
