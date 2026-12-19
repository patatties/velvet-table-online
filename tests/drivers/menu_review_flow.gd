extends SceneTree
## Driver (test_menu_review, headless): bouwt het echte hoofdmenu en controleert de reviewpunten over menu,
## New Session en Settings (VT-095 t/m VT-108): knoppen, profielvak, voorvertoningen, stack/blinds, tempo,
## vaste camera, kaartkeuze, schakelaars met On/Off en focus, percentages en uitleg. Exitcode 0 = goed.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const Stages = preload("res://game/stages.gd")

var _bad: Array = []

func _check(ok: bool, msg: String) -> void:
	if not ok:
		_bad.append(msg)

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.view_mode = "settings"
	root.size = Vector2i(1280, 720)
	create_timer(40.0).timeout.connect(func():
		print("MENU REVIEW TIMEOUT")
		quit(3))
	await process_frame
	await process_frame
	var menu = load("res://scenes/main.tscn").instantiate()
	root.add_child(menu)
	await create_timer(0.5).timeout
	# ---- hoofdmenu (VT-095, VT-096) ----
	_check(menu._play_btn.text == "Play vs Bots", "Play-knop heet Play vs Bots (was: %s)" % menu._play_btn.text)
	_check(menu._profile_name != null and menu._profile_name.text != "", "profielkaart toont de naam van het actieve personage")
	var main_src := FileAccess.get_file_as_string("res://scenes/main.gd")
	var who_src := FileAccess.get_file_as_string("res://scenes/menu_character.gd")
	_check(not main_src.contains("tr(\"Choose Character\")") and not main_src.contains("_profile_box"), "de losse profielkaart links is weg (één kaart)")
	_check(who_src.contains("tr(\"Switch\")") and who_src.contains("tr(\"Edit\")") and who_src.contains("tr(\"New\")"), "personagekaart heeft Wissel, Bewerk en Nieuw")
	_check(who_src.contains("tr(\"Manage\")") and who_src.contains("tr(\"Rename\")") and who_src.contains("tr(\"Delete\")"), "hernoemen en verwijderen staan onder Beheer (R2-097)")
	_check(menu._who._portrait != null and menu._who._chips != null and menu._who._card.is_ancestor_of(menu._who._portrait), "portret en saldo zitten in dezelfde kaart als het beheer (R2-097)")
	_check(menu._who._card.is_ancestor_of(menu._who._switch) and menu._who._card.is_ancestor_of(menu._who._edit_btn) and menu._who._card.is_ancestor_of(menu._who._rename_btn), "alle beheerknoppen staan in één kaart (R2-097)")
	_check(menu.last_table_text().contains("Last table:"), "onderregel bij Play noemt de laatst gekozen tafel")
	var mms: Vector2 = menu._menu_box.get_combined_minimum_size()
	_check(mms.x <= 1280 and mms.y <= 720, "hoofdmenu past op 1280x720 (%.0fx%.0f)" % [mms.x, mms.y])
	# LAN-menu past ook op 720p
	menu._show(menu._lan)
	await process_frame
	menu._lan._fit_visible()
	_check(menu._lan._home.scale.x >= 0.8, "LAN-startscherm is leesbaar op 720p (schaal %.2f)" % menu._lan._home.scale.x)
	# ---- New Session (VT-097 t/m VT-102, VT-105) ----
	menu._show(menu._setup_box)
	await process_frame
	_check(menu._setup_profile_name.text.begins_with("Playing as "), "New Session toont met wie je speelt")
	_check(menu._stack_info.text == "Blinds 5/10 · 100 BB", "1.000 stack bij 5/10 geeft exact 100 BB (was: %s)" % menu._stack_info.text)
	menu._stack_option.select(0)
	menu._stack_option.item_selected.emit(0)
	_check(menu._stack_info.text == "Blinds 5/10 · 50 BB", "500 stack herberekent naar 50 BB (was: %s)" % menu._stack_info.text)
	menu._stack_option.select(1)
	menu._stack_option.item_selected.emit(1)
	menu._skill_option.select(2)
	menu._skill_option.item_selected.emit(2)
	_check(menu._skill_desc.text.to_lower().contains("bluff"), "botbeschrijving noemt concreet gedrag")
	menu._skill_option.select(1)
	menu._skill_option.item_selected.emit(1)
	check_stage_picker(menu)
	check_map(menu)
	menu._map.set_state(menu._opponents.names, 3)
	# tempo: sessieafwijking los van het opgeslagen tempo
	menu._tempo_opt.select(3)       # Fast
	menu._tempo_opt.item_selected.emit(3)
	_check(Settings.session_tempo == 0 and Settings.tempo_pref != 0, "sessiekeuze verandert de bewaarde voorkeur niet")
	_check(menu._tempo_eff.text.contains("During your hand") and menu._tempo_eff.text.contains("After your fold"), "tempo staat gegroepeerd in tijdens je hand / na je fold (was: %s)" % menu._tempo_eff.text)
	_check(menu._tempo_eff.text.contains("Fast") and menu._tempo_eff.text.contains("fast-forward"), "effectieve uitkomst staat erbij (was: %s)" % menu._tempo_eff.text)
	# R2-102: bij rustig spelen de keuze om na de fold te blijven kijken
	menu._tempo_opt.select(1)
	menu._tempo_opt.item_selected.emit(1)
	_check(menu._watch_btn.visible and menu._tempo_eff.text.contains("keep watching"), "rustig tempo biedt Watch na fold en zegt het vooruit (was: %s)" % menu._tempo_eff.text)
	menu._watch_btn.button_pressed = false
	_check(Session.after_fold == 1 and menu._tempo_eff.text.contains("fast-forward"), "Watch uit versnelt na fold (effectief: %s)" % menu._tempo_eff.text)
	menu._watch_btn.button_pressed = true
	menu._watch_btn.button_pressed = false
	Session.after_fold = -1
	menu._tempo_opt.select(0)
	menu._tempo_opt.item_selected.emit(0)
	_check(Settings.session_tempo == -1, "terug naar de opgeslagen voorkeur")
	# R2-099: direct bij de limiet wat jij en de bots meenemen in fiches en big blinds
	_check(menu._stack_players.text.contains("You 1,000 · 100 BB") and menu._stack_players.text.contains("Bots 1,000 · 100 BB"), "stackrij toont You en Bots in fiches en BB (was: %s)" % menu._stack_players.text)
	# lege stoel biedt Add bot aan en werkt de schuif bij (VT-098)
	var row = menu._opponents
	row.set_count(3)
	var empty_btn: Button = row._cards[3]["add"]
	_check(empty_btn.visible and empty_btn.text == "Add bot", "lege stoel toont Add bot (was: %s)" % empty_btn.text)
	row._on_empty_clicked(3)
	await process_frame
	_check(int(menu._bots_slider.value) == 4 and menu._bots_label.text == "4", "Add bot werkt de schuif en telling bij")
	# vastzetten en herrollen (VT-099, R2-101)
	var got = row.names.duplicate()
	row.set_locked(0, true)
	_check(row._top_reroll.text == "Replace 3 free bots", "knop zegt wat hij vervangt en hoeveel vrije plekken (was: %s)" % row._top_reroll.text)
	row.set_hover_reroll(true)
	_check(row._hover_reroll and not row.would_change(0) and row.would_change(1) and row.would_change(2), "aanwijzen markeert precies de niet-vaste stoelen")
	row.set_hover_reroll(false)
	row.reshuffle()
	_check(row.names[0] == got[0], "vastgezette tegenstander behoudt zijn plek")
	_check(row.can_restore(), "vorige opstelling kan terug")
	row.restore()
	_check(row.names == got, "Restore lineup zet de vorige opstelling terug")
	row.set_locked(0, false)
	_check(row._top_reroll.text == "Replace 4 free bots", "na ontgrendelen telt de knop weer vier vrije plekken (was: %s)" % row._top_reroll.text)
	# R2-103: karakterobservatie per tegenstander zichtbaar bij de keuze
	_check(row._obs_line.text.contains(":") and row._obs_line.text.length() > 15, "observatie van de tegenstander staat eronder (was: %s)" % row._obs_line.text)
	row._on_card_hover(1)
	_check(row._obs_line.text.begins_with(str(row.names[1]) + ":"), "aanwijzen van een portret wisselt de observatie")
	row._on_card_unhover(1)
	# ---- Settings (VT-103 t/m VT-108) ----
	menu._show(menu._settings_box)
	await process_frame
	await process_frame
	menu._fit_settings()
	var ms: Vector2 = menu._settings_box.get_combined_minimum_size()
	var sc: float = menu._settings_box.scale.x
	_check(sc >= 0.72, "instellingen passen op 1280x720 zonder onleesbaar klein te worden (schaal %.2f, %.0fx%.0f)" % [sc, ms.x, ms.y])
	for big in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(3440, 1440)]:
		menu.size = Vector2(big)
		menu._fit_settings()
		if big.x > 1280:
			_check(menu._settings_box.scale.x >= 0.99, "instellingen passen vol op %dx%d (schaal %.2f, %.0fx%.0f)" % [big.x, big.y, menu._settings_box.scale.x, ms.x, ms.y])
	menu.size = Vector2(1280, 720)
	menu._fit_settings()
	await process_frame
	await process_frame
	# New Session past ook op 720p zonder te schalen (geen _fit nodig)
	menu._show(menu._setup_box)
	await process_frame
	await process_frame
	var sms: Vector2 = menu._setup_box.get_combined_minimum_size()
	_check(sms.x <= 1280 and sms.y <= 720, "New Session past op 1280x720 (%.0fx%.0f)" % [sms.x, sms.y])
	menu._show(menu._settings_box)
	await process_frame
	await process_frame
	_check(menu._picture_info.text.contains("Output") and menu._picture_info.text.contains("3D render"), "uitvoer- en interne renderresolutie staan erbij")
	_check(menu._cards_desc.text.length() > 20, "kaartkeuze heeft uitleg over wat tafelgenoten zien")
	settings_controls_ok(menu._settings_box)
	# resolutie alleen actief in venstermodus (duidelijke geblokkeerde stand, VT-107)
	var win: OptionButton = menu._settings_refs["window"]
	var res: OptionButton = menu._settings_refs["resolution"]
	win.select(2)
	menu._update_settings_deps()
	_check(res.disabled, "resolutie is uitgeschakeld buiten de venstermodus")
	_check(res.tooltip_text.contains("Windowed"), "uitgeschakelde resolutie legt uit waarom")
	win.select(0)
	menu._update_settings_deps()
	_check(not res.disabled, "resolutie is weer actief in venstermodus")
	# vaste camera: eigen vorm + uitleg, en oude combinatie keert terug (VT-104)
	var before_sway: bool = Settings.ship_sway
	var before_turn: int = Settings.turn_camera
	Settings.set_camera_fixed(true)
	menu._sync_camera_controls()
	await process_frame
	var sway: Button = menu._settings_refs["sway"]
	var turn: OptionButton = menu._settings_refs["turn"]
	_check(sway.disabled and sway.tooltip_text.contains("Fixed camera"), "losse cameraknop is geblokkeerd met uitleg bij Fixed camera")
	_check(turn.disabled and Settings.turn_camera == 2, "draaicamera staat op Off bij Fixed camera")
	Settings.set_camera_fixed(false)
	menu._sync_camera_controls()
	_check(not sway.disabled and Settings.ship_sway == before_sway and Settings.turn_camera == before_turn, "oude cameracombinatie komt terug")
	# volume: percentage, Test, Undo (VT-108)
	if menu._volume_controls.size() == 5:
		var vc: Dictionary = menu._volume_controls[0]
		var sl: HSlider = vc["slider"]
		var oldv: float = Settings.volume
		sl.value = 35
		_check(vc["percent"].text == "35%", "percentage volgt de schuif (was: %s)" % vc["percent"].text)
		_check(is_equal_approx(Settings.volume, 0.35), "schuif past het volume aan")
		vc["reset_snapshot"].call()
		sl.value = 60
		# Undo-knop is het zusje van de schuif in de rij
		var undo_btn: Button = null
		var test_btn: Button = null
		for n in sl.get_parent().get_children():
			if n is Button and n.text == "Undo":
				undo_btn = n
			if n is Button and n.text == "Test":
				test_btn = n
		_check(undo_btn != null and test_btn != null, "elke volumeschuif heeft Test en Undo")
		if undo_btn != null:
			_check(not undo_btn.disabled, "Undo is actief na een wijziging")
			undo_btn.emit_signal("pressed")
			_check(is_equal_approx(sl.value, 35.0), "Undo zet de schuif terug naar de vorige waarde (was: %.0f)" % sl.value)
		sl.value = roundi(oldv * 100.0)
	else:
		_bad.append("vijf volumeschuiven gevonden (was: %d)" % menu._volume_controls.size())
	# in-game instellingenpaneel: zelfde schakelaars en vaste camera
	var Panel = load("res://game/game_settings_panel.gd")
	var gp = Panel.new()
	root.add_child(gp)
	await process_frame
	_check(gp._cam_refs.size() >= 4 and gp._cam_refs.has("fixed"), "in-game paneel heeft Fixed camera")
	Settings.set_camera_fixed(true)
	gp._sync_cam()
	_check(gp._cam_refs["cinematic"].disabled and gp._cam_refs["turn"].disabled, "in-game cameraopties zijn geblokkeerd bij Fixed camera")
	Settings.set_camera_fixed(false)
	gp._sync_cam()
	_check(not gp._cam_refs["cinematic"].disabled, "in-game cameraopties weer actief")
	gp.queue_free()
	menu.queue_free()
	await process_frame
	print("MENU REVIEW %s fouten=%d\n  %s" % ["OK" if _bad.is_empty() else "FOUT", _bad.size(), "\n  ".join(_bad)])
	quit(0 if _bad.is_empty() else 2)

func check_stage_picker(menu) -> void:
	var picker = menu._stage_picker
	_check(picker != null and picker._buttons.size() == Stages.ids().size(), "drie locatiekaarten met voorvertoning")
	if picker == null:
		return
	for id in picker._buttons:
		var b: Button = picker._buttons[id]
		var has_tex := false
		for c in b.get_children():
			for cc in c.get_children():
				if cc is TextureRect and cc.texture != null:
					has_tex = true
		_check(has_tex, "voorvertoning geladen voor " + str(id))
	_check(picker.current() == Stages.ids()[menu._stage_option.selected], "locatiekaart volgt de keuze (%s)" % picker.current())
	# wisselen via kaart werkt de OptionButton bij
	picker._pick("montecarlo", true)
	_check(menu._stage_option.selected == Stages.ids().find("montecarlo"), "kaartklik werkt de locatiekeuze bij")
	menu._stage_option.select(0)
	menu._stage_option.item_selected.emit(0)
	_check(picker.current() == Stages.ids()[0], "keuze in de lijst werkt de kaart bij")

func check_map(menu) -> void:
	var mp = menu._map
	_check(mp != null, "tafelplattegrond aanwezig in New Session")
	if mp == null:
		return
	var pts: Array = mp.seat_points(4)
	_check(pts.size() == 4, "vier stoelen op de kaart (jij + 3 bots)")
	_check(pts[0].y > 0.5, "jouw stoel staat onderaan, bij de camera")
	# vergelijk met de echte tafelindeling in TableView
	var TV = load("res://game/table_view.gd")
	var tv = TV.new()
	var Dims = load("res://game/table_dims.gd")
	for n in [2, 3, 4, 6]:
		var tsz: Vector2 = Dims.table_size(n)
		tv.A = tsz.x
		tv.B = tsz.y
		var th: Array = tv.seat_thetas(n)
		var got: Array = mp.seat_points(n)
		_check(got.size() == th.size(), "aantal stoelen klopt voor %d spelers" % n)
		for i in mini(got.size(), th.size()):
			var want := Vector2(sin(float(th[i])), cos(float(th[i])))
			_check((got[i] as Vector2).distance_to(want) < 1e-4, "stoel %d klopt met TableView bij %d spelers" % [i, n])
	tv.free()

func settings_controls_ok(box: Control) -> void:
	var toggles := 0
	var sliders := 0
	var options := 0
	var stack: Array = [box]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is BaseButton and n.has_theme_font_override("font"):
			var scr: Script = n.get_script()
			if scr != null and scr.resource_path.ends_with("access_toggle.gd"):
				toggles += 1
				_check(n.text == "On" or n.text == "Off", "schakelaar toont On of Off (was: %s)" % n.text)
				_check(n.focus_mode == Control.FOCUS_ALL, "schakelaar is met het toetsenbord te bereiken")
		if n is HSlider:
			sliders += 1
			_check(n.focus_mode == Control.FOCUS_ALL, "volumeschuif is met het toetsenbord te bedienen")
		if n is OptionButton:
			options += 1
			_check(n.focus_mode == Control.FOCUS_ALL, "keuzelijst is met het toetsenbord te bedienen")
	_check(toggles >= 8, "genoeg schakelaars met zichtbare stand (was: %d)" % toggles)
	_check(sliders == 5, "vijf volumeschuiven (was: %d)" % sliders)
	_check(options >= 14, "keuzelijsten aanwezig (was: %d)" % options)
