extends "case_base.gd"
## Reviewpunten menu, New Session, Settings en LAN (VT-095 t/m VT-108): bediening, uitleg, tempo/stack,
## vaste camera, kaartkeuze en toegankelijkheid. Plus een driver die het echte hoofdmenu bouwt.

const NEEDS_TREE := true
const Settings = preload("res://game/settings.gd")
const SettingsControls = preload("res://game/ui/settings_controls.gd")
const Toggle = preload("res://game/ui/access_toggle.gd")
const TableMap = preload("res://game/ui/table_map.gd")
const StagePicker = preload("res://game/ui/stage_picker.gd")
const OpponentsRow = preload("res://scenes/opponents_row.gd")
const Main = preload("res://scenes/main.gd")
const Stages = preload("res://game/stages.gd")
const Lineup = preload("res://game/lineup.gd")

func _snap() -> Dictionary:
	return {"tempo_index": Settings.tempo_index, "tempo_pref": Settings.tempo_pref, "session_tempo": Settings.session_tempo,
		"camera_fixed": Settings.camera_fixed, "cam_saved": Settings.cam_saved.duplicate(true),
		"ship_sway": Settings.ship_sway, "cinematic": Settings.cinematic, "breathing": Settings.breathing,
		"camera_shake": Settings.camera_shake, "turn_camera": Settings.turn_camera,
		"card_preview": Settings.card_preview, "card_camera": Settings.card_camera,
		"volume": Settings.volume, "resolution_index": Settings.resolution_index}

func _restore(s: Dictionary) -> void:
	Settings.tempo_index = s["tempo_index"]
	Settings.tempo_pref = s["tempo_pref"]
	Settings.session_tempo = s["session_tempo"]
	Settings.camera_fixed = s["camera_fixed"]
	Settings.cam_saved = s["cam_saved"]
	Settings.ship_sway = s["ship_sway"]
	Settings.cinematic = s["cinematic"]
	Settings.breathing = s["breathing"]
	Settings.camera_shake = s["camera_shake"]
	Settings.turn_camera = s["turn_camera"]
	Settings.card_preview = s["card_preview"]
	Settings.card_camera = s["card_camera"]
	Settings.volume = s["volume"]
	Settings.resolution_index = s["resolution_index"]

func test_driver_echt_hoofdmenu() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/drivers/menu_review_flow.gd"], out, true)
	var text := "\n".join(out)
	assert_eq(code, 0, "exitcode van menu_review_flow: " + text.right(2000))
	assert_true(text.contains("MENU REVIEW OK"), text.right(2000))
	assert_true(not text.contains("SCRIPT ERROR") and not text.contains("Parse Error"), text.right(2000))

func test_play_knop_en_laatste_tafel() -> void:
	var s := _snap()
	Settings.last_bots = 4
	Settings.last_stack = 2000
	Settings.last_level = 2
	Settings.last_stage = "penthouse"
	var t := Main.last_table_text()
	assert_true(t.contains("4 bots") and t.contains("2,000") and t.contains("Sharp") and t.contains("Penthouse"), t)
	assert_true(t.begins_with("Last table:"), t)
	_restore(s)

func test_beginstack_en_blinds_een_regel() -> void:
	assert_eq(Main.stack_blinds_text(1000), "Blinds 5/10 · 100 BB", "1.000 bij 5/10 is exact 100 BB")
	assert_eq(Main.stack_blinds_text(500), "Blinds 5/10 · 50 BB")
	assert_eq(Main.stack_blinds_text(2000), "Blinds 10/20 · 100 BB", "2.000 geeft 10/20 en opnieuw 100 BB")
	assert_eq(Main.stack_blinds_text(5000), "Blinds 25/50 · 100 BB")
	assert_eq(Main.stack_blinds_text(10000), "Blinds 50/100 · 100 BB")
	assert_eq(Main.ChipStack.format_amount(1000), "1,000", "zelfde getalnotatie als aan tafel")

func test_botniveau_beschrijvingen() -> void:
	var a := Settings.skill_desc(0)
	var b := Settings.skill_desc(1)
	var c := Settings.skill_desc(2)
	assert_true(a != b and b != c and a != c, "elk niveau heeft een eigen uitleg")
	assert_true(a.to_lower().contains("bluff") and a.to_lower().contains("fold"), a)
	assert_true(c.to_lower().contains("bluff") and c.to_lower().contains("remembers"), c)

func test_vaste_camera_bewaart_en_herstelt_combinatie() -> void:
	var s := _snap()
	Settings.ship_sway = true
	Settings.cinematic = true
	Settings.breathing = true
	Settings.camera_shake = true
	Settings.turn_camera = 1
	Settings.camera_fixed = false
	Settings.set_camera_fixed(true)
	assert_true(Settings.camera_fixed, "vaste camera aan")
	assert_true(not Settings.ship_sway and not Settings.cinematic and not Settings.breathing and not Settings.camera_shake, "alle camerabeweging uit")
	assert_eq(Settings.turn_camera, 2, "draaicamera uit")
	Settings.set_camera_fixed(false)
	assert_true(Settings.ship_sway and Settings.cinematic and Settings.breathing and Settings.camera_shake, "eigen combinatie terug")
	assert_eq(Settings.turn_camera, 1, "draaicamera terug op Follow")
	_restore(s)

func test_vaste_camera_overleeft_opslaan_en_laden() -> void:
	var s := _snap()
	Settings.ship_sway = true
	Settings.cinematic = false
	Settings.breathing = true
	Settings.camera_shake = false
	Settings.turn_camera = 0
	Settings.camera_fixed = false
	Settings.set_camera_fixed(true)
	Settings.save_settings()
	# velden vervuilen en opnieuw laden
	Settings.camera_fixed = false
	Settings.ship_sway = true
	Settings.cinematic = true
	Settings.turn_camera = 1
	Settings.load_settings()
	assert_true(Settings.camera_fixed, "vaste camera blijft na herladen")
	assert_true(not Settings.ship_sway and not Settings.cinematic and not Settings.breathing and not Settings.camera_shake, "beweging blijft uit na herladen")
	assert_eq(Settings.turn_camera, 2)
	Settings.set_camera_fixed(false)
	assert_true(Settings.ship_sway and not Settings.cinematic and Settings.breathing and not Settings.camera_shake, "bewaarde combinatie komt terug")
	assert_eq(Settings.turn_camera, 0)
	_restore(s)
	Settings.save_settings()

func test_tempo_basis_sessie_en_effectief() -> void:
	var s := _snap()
	Settings.set_tempo_pref(1)
	assert_eq(Settings.effective_tempo(), 1)
	Settings.session_tempo = 2
	assert_eq(Settings.effective_tempo(), 2, "tijdelijke sessieafwijking geldt")
	assert_eq(Settings.tempo_pref, 1, "basisvoorkeur verandert niet mee")
	Settings.apply_session_tempo()
	assert_eq(Settings.tempo_index, 2, "tafel krijgt het effectieve tempo")
	assert_eq(Settings.tempo_pref, 1)
	Settings.save_settings()
	Settings.session_tempo = -1
	Settings.tempo_index = 0
	Settings.load_settings()
	assert_eq(Settings.tempo_pref, 1, "sessieafwijking wordt niet bewaard")
	assert_eq(Settings.tempo_index, 1)
	assert_eq(Settings.session_tempo, -1)
	_restore(s)
	Settings.save_settings()

func test_kaartweergave_een_keuze() -> void:
	var s := _snap()
	Settings.set_card_mode(0)
	assert_true(Settings.card_preview and not Settings.card_camera)
	assert_eq(Settings.card_mode(), 0)
	Settings.set_card_mode(1)
	assert_true(Settings.card_preview and Settings.card_camera)
	assert_eq(Settings.card_mode(), 1)
	Settings.set_card_mode(2)
	assert_true(not Settings.card_preview)
	assert_eq(Settings.card_mode(), 2)
	Settings.set_card_mode(3)
	assert_true(not Settings.card_preview and not Settings.card_camera, "alleen zelf kijken: geen HUD-paneel en kaarten dicht")
	assert_eq(Settings.card_mode(), 3)
	assert_eq(Settings.card_mode_names().size(), 4, "HUD-paneel, open op het vilt, op het vilt, alleen zelf kijken")
	assert_eq(Settings.card_mode_short_names().size(), 4)
	for i in 4:
		assert_true(Settings.card_mode_desc(i).length() > 20, "uitleg per kaartweergave")
	_restore(s)

func test_schakelaar_zichtbare_stand_en_toetsenbord() -> void:
	var t := Toggle.new()
	var seen := []
	t.setup(false, func(on): seen.append(on))
	assert_eq(t.focus_mode, Control.FOCUS_ALL, "focus met het toetsenbord")
	assert_eq(t.text, "Off")
	t.set_value(true)
	assert_eq(t.text, "On")
	t.toggled.emit(false)
	assert_eq(t.text, "Off", "wisselen werkt de tekst bij")
	t.set_unavailable("Turn off Fixed camera to change this")
	assert_true(t.disabled, "tijdelijk niet beschikbaar is uitgeschakeld")
	assert_true(t.tooltip_text.contains("Fixed camera"), "uitleg waarom het niet kan")
	assert_true(t.text.begins_with("Off") and t.text.contains("n/a"), "niet beschikbaar is ook zonder kleur te onderscheiden (was: %s)" % t.text)
	t.free()

func test_volumeschuif_percentage_en_undo() -> void:
	var s := _snap()
	var box := Control.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(box)
	var got := [0.0]
	var vc: Dictionary = SettingsControls.volume(box, "Voices", 0.9, func(x): got[0] = x, 196, 276, "voice")
	var sl: HSlider = vc["slider"]
	assert_eq(sl.focus_mode, Control.FOCUS_ALL, "pijltjestoetsen werken op de schuif")
	assert_eq(vc["percent"].text, "90%", "bestaande waarde als percentage")
	sl.value = 40
	assert_eq(vc["percent"].text, "40%")
	assert_true(absf(got[0] - 0.4) < 1e-6, "wijziging gaat door")
	var undo_btn: Button = null
	for n in sl.get_parent().get_children():
		if n is Button and n.text == "Undo":
			undo_btn = n
	assert_true(undo_btn != null and not undo_btn.disabled)
	undo_btn.emit_signal("pressed")
	assert_true(is_equal_approx(sl.value, 90.0), "Undo naar de beginwaarde")
	assert_eq(vc["percent"].text, "90%")
	box.free()
	_restore(s)

func test_tafelplattegrond_gelijke_hoeken_als_tafel() -> void:
	var TV = load("res://game/table_view.gd")
	var Dims = load("res://game/table_dims.gd")
	var tv = TV.new()
	for n in [2, 3, 4, 6]:
		var tsz: Vector2 = Dims.table_size(n)
		tv.A = tsz.x
		tv.B = tsz.y
		var th: Array = tv.seat_thetas(n)
		var pts: Array = TableMap.seat_points(n)
		assert_eq(pts.size(), th.size(), "stoelaantal %d" % n)
		for i in th.size():
			var want := Vector2(sin(float(th[i])), cos(float(th[i])))
			assert_true((pts[i] as Vector2).distance_to(want) < 1e-4, "stoel %d bij %d spelers" % [i, n])
		assert_true((pts[0] as Vector2).y > 0.5, "eigen stoel onderaan")
	tv.free()

func test_lege_stoel_en_vaste_tegenstander() -> void:
	var cur := ["Kenji", "Victor", "Casper", "Isa", "Bruno"]
	var lock := [true, false, false, false, false]
	var out := OpponentsRow.reshuffle_names(cur, 3, lock)
	assert_eq(out[0], "Kenji", "vastgezette stoel blijft")
	assert_true(out.size() == Lineup.MAX)
	assert_true(out[1] != "Victor" and out[2] != "Casper", "losse stoelen krijgen een nieuwe tegenstander")
	var seen := {}
	for i in 3:
		assert_true(not seen.has(out[i]), "geen dubbele naam op tafel")
		seen[out[i]] = true
	# lege stoel is een knop Add bot; aanraken vraagt één bot erbij
	var row := OpponentsRow.new(3)
	row.names = ["Kenji", "Victor", "Casper"]
	row._n = 3
	row.locked = [false, false, false, false, false]
	(Engine.get_main_loop() as SceneTree).root.add_child(row)
	row.set_count(3)
	var asked := [0]
	row.count_requested.connect(func(n): asked[0] = n)
	var add: Button = row._cards[3]["add"]
	assert_true(add.visible and add.text == "Add bot", "lege plek biedt Add bot aan")
	row._on_empty_clicked(3)
	assert_eq(asked[0], 4, "Add bot vraagt om één tegenstander erbij")
	assert_eq(row._cards[4]["add"].text, "Add bot")
	row.set_locked(0, true)
	assert_true(row._cards[0]["swap"].disabled, "wisselen kan niet terwijl een stoel vaststaat")
	row.set_locked(0, false)
	var before: Array = row.names.duplicate()
	row.reshuffle()
	assert_eq(row.names[0] != before[0] or row.names[1] != before[1] or row.names[2] != before[2], true, "herrollen geeft nieuwe namen")
	assert_true(row.can_restore(), "vorige opstelling te herstellen")
	row.restore()
	assert_eq(row.names, before, "restore zet alles terug")
	row.free()

func test_locatiekaarten_met_voorvertoning() -> void:
	var picker := StagePicker.new()
	var got := [""]
	picker.selected.connect(func(id): got[0] = id)
	(Engine.get_main_loop() as SceneTree).root.add_child(picker)
	assert_eq(picker._buttons.size(), Stages.ids().size(), "drie locatiekaarten")
	for id in Stages.ids():
		var path := "res://assets/stages/preview_%s.webp" % id
		assert_true(FileAccess.file_exists(path), "voorvertoning bestaat: " + path)
	picker._pick("penthouse", true)
	assert_eq(got[0], "penthouse", "kaart stuurt de keuze door")
	assert_eq(picker.current(), "penthouse")
	assert_true(picker._caption.text.contains("Penthouse"), "sfeerregel volgt de keuze")
	picker.free()

func test_lan_menuteksten_en_toegankelijkheid() -> void:
	var src := FileAccess.get_file_as_string("res://scenes/lan_menu.gd")
	assert_true(src.contains("tr(\"Play on LAN\")"), "LAN heet Play on LAN")
	assert_true(src.contains("Host a table or join friends on your local network."), "korte uitleg waar vrienden deelnemen")
	assert_true(src.contains("Settings.skill_desc("), "zelfde botuitleg als in New Session")
	assert_true(src.contains("_fit_visible"), "past op 720p")
