extends "case_base.gd"
## Spelmenu (Esc), instellingen tijdens het potje, "Leave table?" en het sluiten van het venster: elke route.

const MenuFlow = preload("res://game/menu_flow.gd")
const S = MenuFlow.State
const O = MenuFlow.Out

func test_esc_opent_het_menu_en_vertrekt_niet() -> void:
	var f := MenuFlow.new()
	assert_eq(f.escape(false), O.SHOW_MENU, "Esc in het spel opent het menu, niet de vraag om te vertrekken")
	assert_eq(f.state, S.MENU)
	assert_eq(f.escape(false), O.HIDE_MENU, "nogmaals Esc: terug naar het spel")
	assert_eq(f.state, S.CLOSED)

## Esc tijdens de aankomst, het all-in-shot en het bovenaanzicht: overslaan of het spelmenu, nooit van tafel.
func test_esc_op_elk_cameramoment_verlaat_de_tafel_nooit() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/drivers/esc_flow.gd"], out, true)
	var text := "\n".join(out)
	assert_eq(code, 0, "exitcode: " + text.right(1500))
	assert_true(text.contains("ESC OK") and not text.contains("SCRIPT ERROR"), text.right(1500))

func test_menu_icoon_opent_en_sluit() -> void:
	var f := MenuFlow.new()
	assert_eq(f.menu_icon(false), O.SHOW_MENU)
	assert_eq(f.menu_icon(false), O.HIDE_MENU, "het icoon sluit het menu weer")

func test_resume_is_de_standaard() -> void:
	assert_eq(MenuFlow.default_button(S.MENU), "resume")
	var f := MenuFlow.new()
	f.escape(false)
	assert_eq(f.accept_default(), O.HIDE_MENU, "Enter of spatie in het menu hervat het spel")
	assert_eq(f.state, S.CLOSED)

func test_instellingen_openen_en_je_blijft_aan_tafel() -> void:
	var f := MenuFlow.new()
	f.escape(false)
	assert_eq(f.choose_settings(), O.SHOW_SETTINGS)
	assert_eq(f.state, S.SETTINGS)
	assert_eq(f.escape(false), O.SHOW_MENU, "Esc in de instellingen: een stap terug naar het menu")
	f.choose_settings()
	assert_eq(f.settings_back(), O.SHOW_MENU, "knop Back: ook terug naar het menu")
	assert_eq(f.escape(false), O.HIDE_MENU)
	assert_eq(f.state, S.CLOSED, "twee keer Esc vanuit de instellingen: weer aan tafel")

func test_leave_table_vraagt_bevestiging_met_keep_playing_als_standaard() -> void:
	var f := MenuFlow.new()
	f.escape(false)
	assert_eq(f.choose_leave(), O.SHOW_CONFIRM, "Leave table in het menu vertrekt nog niet")
	assert_eq(f.state, S.CONFIRM)
	assert_eq(MenuFlow.default_button(S.CONFIRM), "keep")
	assert_eq(f.accept_default(), O.HIDE_MENU, "Enter of spatie in de bevestiging = Keep playing")
	assert_eq(f.state, S.CLOSED)
	f.escape(false)
	f.choose_leave()
	assert_eq(f.confirm(true), O.LEAVE, "alleen de bevestiging laat echt vertrekken")

func test_esc_in_de_bevestiging_gaat_terug_naar_het_menu() -> void:
	var f := MenuFlow.new()
	f.escape(false)
	f.choose_leave()
	assert_eq(f.escape(false), O.SHOW_MENU, "Esc: een stap terug, nooit vertrekken")
	assert_eq(f.state, S.MENU)
	assert_eq(f.escape(false), O.HIDE_MENU)

func test_esc_en_toetsenbord_laten_nooit_vertrekken() -> void:
	# willekeurige reeksen Esc, menu-icoon en Enter/spatie (accept_default) tijdens een potje: nooit LEAVE
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for run in 200:
		var f := MenuFlow.new()
		for k in 40:
			var out := -1
			match rng.randi() % 5:
				0, 1: out = f.escape(false)
				2: out = f.menu_icon(false)
				3: out = f.accept_default()
				4:
					# in het menu ook door de knoppen heen klikken, behalve de bevestiging zelf
					out = [f.choose_settings, f.choose_resume, f.choose_leave, f.settings_back][rng.randi() % 4].call()
			assert_true(out != O.LEAVE and out != O.QUIT, "reeks %d stap %d vertrok per ongeluk" % [run, k])

func test_na_session_over_gaat_het_menu_meteen_naar_het_hoofdmenu() -> void:
	var f := MenuFlow.new()
	assert_eq(f.escape(true), O.LEAVE)
	assert_eq(f.menu_icon(true), O.LEAVE)

func test_venster_sluiten_vraagt_eerst_en_de_tweede_keer_sluit() -> void:
	var f := MenuFlow.new()
	assert_eq(f.close_request(false), O.SHOW_CONFIRM, "kruisje tijdens een potje: eerst bevestigen")
	assert_eq(f.close_request(false), O.QUIT, "tweede keer sluiten = dicht, het spel is altijd te sluiten")

func test_venster_sluiten_en_dan_toch_blijven() -> void:
	var f := MenuFlow.new()
	f.close_request(false)
	assert_eq(f.escape(false), O.HIDE_MENU, "Esc na het kruisje: terug naar het spel, niet sluiten")
	assert_eq(f.state, S.CLOSED)
	f.close_request(false)
	assert_eq(f.confirm(false), O.HIDE_MENU, "Keep playing")

func test_venster_sluiten_met_menu_open_en_na_session_over() -> void:
	var f := MenuFlow.new()
	f.escape(false)
	assert_eq(f.close_request(false), O.SHOW_CONFIRM, "ook met het menu open eerst bevestigen")
	assert_eq(f.close_request(false), O.QUIT)
	assert_eq(MenuFlow.new().close_request(true), O.QUIT, "na Session over sluit het meteen")
