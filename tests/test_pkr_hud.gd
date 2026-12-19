extends "case_base.gd"
## PKR-HUD (WP2): eigen skin, herbruikbare widgets, emotelijst, geen kaartweergave-keuze meer, en de volledige
## tafeldriver `drivers/pkr_hud_flow.gd` op 1280x720 / 1920x1080 / 2560x1440 / 3440x1440.

const Hud = preload("res://game/hud.gd")
const NamePlates = preload("res://game/name_plates.gd")
const PkrSkin = preload("res://game/ui/pkr_skin.gd")
const PkrWidgets = preload("res://game/ui/pkr_widgets.gd")
const PkrEmoteList = preload("res://game/ui/pkr_emote_list.gd")
const Social = preload("res://game/avatar/avatar_social.gd")

func _contrast(a: Color, b: Color) -> float:
	var la := a.srgb_to_linear().get_luminance()
	var lb := b.srgb_to_linear().get_luminance()
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

## Stijl: zwarte glaspanelen, zilveren randen, witte letters, teal accenten en een teal boardvlak met zilveren rand.
func test_skin_panelen_en_contrast() -> void:
	var g := PkrSkin.glass(0.84)
	assert_true(g.bg_color.r < 0.05 and g.bg_color.g < 0.05 and g.bg_color.b < 0.05, "glas is zwart")
	assert_true(g.bg_color.a >= 0.8, "glas is donker/dekkend")
	assert_eq(g.border_width_left, 1, "dunne zilveren rand")
	assert_gt(_contrast(PkrSkin.WHITE, PkrSkin.GLASS), 10.0, "witte tekst op zwart glas leesbaar")
	assert_gt(_contrast(PkrSkin.SILVER, PkrSkin.GLASS), 6.0, "zilveren labels leesbaar")
	assert_gt(_contrast(PkrSkin.TEAL_BRIGHT, PkrSkin.TEAL_DARK), 6.0, "teal accent op donker teal leesbaar")
	var b := PkrSkin.board_box()
	assert_true(b.bg_color.g > b.bg_color.r and b.bg_color.b > b.bg_color.r, "boardvlak is teal")
	assert_eq(b.border_width_left, 2, "zilveren boardrand 2 px")
	assert_true(b.border_color.g > 0.85 and b.border_color.r > 0.85, "boardrand zilver")
	assert_eq(b.corner_radius_top_left, 8, "vaste boardradius")
	assert_true(PkrSkin.caps_font(600, 1.0) != null, "kleine-caps lettertype")
	var l := PkrSkin.label("TEST", 11, PkrSkin.WHITE, 600, true, 0.8)
	assert_eq(l.text, "TEST", "caps-label in hoofdletters")
	assert_eq(l.get_theme_font_size("font_size"), 11)

## Herbruikbare widgets: dropdown (icoon+tekst+▲), optie-rij met ✓/✕, ronde icoonknop, spelerrij, kaartgleuf.
func test_widgets() -> void:
	var root := Control.new()
	Engine.get_main_loop().root.add_child(root)
	var picked: Array = []
	var d := PkrWidgets.dropdown("camera", "Dynamic", [["overview", "Overview"], ["orbit", "Orbit"]],
		func(id): picked.append(id), 180.0)
	root.add_child(d)
	var m: PopupMenu = d.get_meta("menu")
	assert_true(m != null and m.item_count == 2, "dropdown heeft twee keuzes")
	m.id_pressed.emit(1)
	assert_eq(picked, ["orbit"], "dropdown geeft id door")
	PkrWidgets.set_dropdown_text(d, "Orbit")
	assert_eq((d.get_meta("value_label") as Label).text, "ORBIT", "dropdowntekst in caps")
	var toggled: Array = []
	var row := PkrWidgets.option_row("Auto post blinds", true, func(): toggled.append(1))
	root.add_child(row)
	assert_eq((row.get_meta("option_mark") as Label).text, "✓", "aan: vinkje")
	PkrWidgets.set_option(row, false)
	assert_eq((row.get_meta("option_mark") as Label).text, "✕", "uit: kruisje")
	row.pressed.emit()
	assert_eq(toggled.size(), 1, "optie-rij klikbaar")
	var rb := PkrWidgets.round_button("heart", "Moods", 40.0, true)
	root.add_child(rb)
	assert_eq(rb.custom_minimum_size, Vector2(40, 40), "ronde emote-knop 40x40")
	assert_true(rb.get_theme_stylebox("normal") is StyleBoxFlat, "ronde knopstijl")
	var pr := PkrWidgets.player_row()
	root.add_child(pr["row"])
	assert_eq((pr["row"] as Control).custom_minimum_size.y, 42.0, "spelerrij ~42 px hoog")
	assert_true(pr["bar"] is ColorRect, "groene statusbalk aanwezig")
	var slot := PkrWidgets.card_slot(Vector2(76, 104))
	root.add_child(slot)
	assert_true(slot.get_theme_stylebox("panel") is StyleBoxFlat, "kaartgleuf heeft omtrek")
	root.queue_free()

## Emotelijst: één verticale lijst uit de bestaande Social-emotes/trucs en stemmingen; vijf groepen.
func test_emotelijst_groepen_en_keuzes() -> void:
	var list = PkrEmoteList.new()
	var root := Control.new()
	Engine.get_main_loop().root.add_child(root)
	root.add_child(list)
	assert_eq(PkrEmoteList.GROUPS.size(), 5, "vijf groepen (emotes/tricks/social/celebrations/moods)")
	var seen := {}
	for g in PkrEmoteList.GROUPS:
		seen[g["id"]] = true
	assert_true(seen.has("emotes") and seen.has("tricks") and seen.has("social") and seen.has("celebrations") and seen.has("moods"))
	var got: Array = []
	list.emote_chosen.connect(func(e): got.append(e))
	list.open_group("social")
	assert_true(list.visible and list.group == "social", "social-groep opent")
	var n: int = list.list_box.get_child_count()
	assert_true(n >= 5, "social-groep heeft meerdere keuzes (%d)" % n)
	var first: Button = null
	for c in list.list_box.get_children():
		if c is Button:
			first = c
			break
	first.pressed.emit()
	assert_eq(got.size(), 1, "keuze stuurt één emote")
	assert_true(got[0] >= 200 and got[0] <= 299, "social-emote wire-nummer (%d)" % int(got[0]))
	assert_true(not list.visible, "lijst sluit na keuze")
	# stemmingen
	var moods: Array = []
	list.mood_chosen.connect(func(m): moods.append(m))
	list.open_group("moods")
	assert_eq(list.list_box.get_child_count(), Social.MOOD_COUNT, "vijf stemmingen in de lijst")
	(list.list_box.get_child(1) as Button).pressed.emit()
	assert_eq(moods, [1], "stemming gekozen")
	# toetsen: E/G toggle, 6-0 basisemotes
	list.close()
	assert_true(list.key(KEY_E) and list.visible, "E opent de lijst")
	assert_true(list.key(KEY_E) and not list.visible, "E sluit de lijst")
	root.queue_free()
	list.free()

## Kaartweergave-keuze is uit de HUD: geen kaartmodus-knop, geen preselectie-balk, geen eigen-kaartpaneel,
## geen oude logpanelen; wel Peek-PiP en het YOU FOLDED-paneel.
func test_geen_kaartmodus_en_oude_panelen_in_bron() -> void:
	var src := FileAccess.get_file_as_string("res://game/hud.gd")
	assert_true(not src.contains("card_mode_btn ="), "geen kaartmodus-knop")
	assert_true(not src.contains("_cycle_card_mode"), "geen kaartmodus-wissel")
	assert_true(not src.contains("Settings.card_mode()"), "Settings.card_mode niet meer in de HUD")
	assert_true(not src.contains("func _build_pre_actions"), "geen preselectie-balk")
	assert_true(not src.contains("func _build_presence"), "geen oude presence-popover")
	assert_true(not src.contains("func _build_quick_bar"), "geen oude snelbalk")
	assert_true(not src.contains("SubViewport"), "geen SubViewport in de HUD")
	assert_true(src.contains("PeekPip") and src.contains("_start_peek"), "Peek-PiP aanwezig")
	assert_true(src.contains("YouFold"), "YOU FOLDED-paneel aanwezig")
	assert_true(src.contains("You win") and src.contains("Click to continue"), "YOU WIN-overlay aanwezig")
	assert_true(src.contains("Hand history"), "verticale HAND HISTORY-tab aanwezig")
	assert_true(src.contains("_cyc_camera") == false and src.contains("_cycle_camera"), "camera-standwissel aanwezig")
	assert_true(src.contains("view.set_camera_mode") or src.contains("has_method(\"set_camera_mode\")"), "camera-API gekoppeld met guard")
	assert_true(src.contains("has_method(\"start_peek_cam\")") and src.contains("has_method(\"stop_peek_cam\")"), "peek-camera gekoppeld met guard")
	assert_true(src.contains("get_peek_texture"), "peek-textuur via contract")

## Naamplaatjes: donkere pillen met zilveren rand (PKR-stijl), compact en leesbaar.
func test_naamplaatje_pkr_stijl() -> void:
	var np = NamePlates.new()
	var root := Control.new()
	Engine.get_main_loop().root.add_child(root)
	var p: Dictionary = np._make_plate(root)
	np.plates.append(p)
	np.refresh(0, "Kenji", "945", "", "normal", true, "", "", "", 945)
	var sb: StyleBoxFlat = p["sb"]
	assert_true(sb.bg_color.r < 0.05 and sb.bg_color.g < 0.05 and sb.bg_color.b < 0.05, "donkere glaspil")
	assert_true(sb.border_color.r > 0.5 and sb.border_color.g > 0.5, "zilveren rand")
	assert_true(p["stack"].get_theme_color("font_color").r > 0.8 and p["stack"].get_theme_color("font_color").b > 0.8, "stack in zilverwit")
	assert_true(p["name"].get_theme_font_size("font_size") <= 15, "compacte naam")
	root.queue_free()
	np.free()

## Emotelijst (C-06/CLD-008): >= 40 items, twee kolommen, alfabetisch, geluid + log per item, doelkeuze en toetsen 1-5.
func test_emotelijst_veertig_twee_kolommen_alfabetisch() -> void:
	var all: Array = PkrEmoteList.catalog()
	assert_true(all.size() >= 40, "minstens 40 emote/truc-items (%d)" % all.size())
	var names: Array = []
	for it in all:
		assert_true(str(it.get("sound", "")) != "", "geluid per item (%s)" % str(it.get("id", "")))
		assert_true(str(it.get("log", "")).contains("%s"), "logregel per item (%s)" % str(it.get("id", "")))
		assert_true(str(it.get("log_to", "")).contains("%s"), "gerichte logregel per item (%s)" % str(it.get("id", "")))
		assert_true(int(it.get("e", -1)) >= 0, "bestaand wire-nummer (%s)" % str(it.get("id", "")))
		names.append(String(TranslationServer.translate(str(it.get("name", "")))))
	var sorted := names.duplicate()
	sorted.sort_custom(func(a, b): return String(a).naturalnocasecmp_to(String(b)) < 0)
	assert_eq(names, sorted, "de volledige lijst is alfabetisch")
	var soc: Array = PkrEmoteList.entries_for("social")
	assert_true(soc.size() >= 10, "social-groep heeft keuzes (%d)" % soc.size())
	for it in soc:
		assert_true(int(it["e"]) >= 200 and int(it["e"]) <= 299, "social-item in 200-299 (%d)" % int(it["e"]))
	var list = PkrEmoteList.new()
	var root := Control.new()
	Engine.get_main_loop().root.add_child(root)
	root.add_child(list)
	list.targets = func() -> Array: return [{"seat": 1, "name": "Bruno"}, {"seat": 2, "name": "Cara"}]
	list.open_group("emotes")
	assert_true(list.visible and list.list_box.columns == 2, "twee kolommen")
	assert_true(list.list_box.get_child_count() >= 40, "lange lijst (%d)" % list.list_box.get_child_count())
	assert_eq(list.row_count(), list.list_box.get_child_count(), "row_count telt alle items")
	var cols: Array = list.column_rows()
	assert_true(cols[0].size() >= 20 and cols[1].size() >= 19, "beide kolommen gevuld (%d/%d)" % [cols[0].size(), cols[1].size()])
	# doelkeuze: Anyone -> speler -> speler -> Anyone
	assert_eq(list.target_seat, -1, "standaard geen doel")
	list._cycle_target()
	assert_eq(list.target_seat, 1, "doelkeuze cyclet naar speler 1")
	list._cycle_target()
	assert_eq(list.target_seat, 2, "doelkeuze cyclet naar speler 2")
	list._cycle_target()
	assert_eq(list.target_seat, -1, "doelkeuze terug naar Anyone")
	assert_true(list.target_btn.text.to_upper().contains("ANYONE"), "knop toont ANYONE (%s)" % list.target_btn.text)
	# keuze: choice_made (met doel) vóór emote_chosen, lijst sluit
	var seq: Array = []
	list.choice_made.connect(func(entry, t): seq.append(["choice", int(entry["e"]), t, str(entry["id"])]))
	list.emote_chosen.connect(func(e): seq.append(["emote", e]))
	var good_job: Button = null
	for c in list.list_box.get_children():
		if c is Button and (c as Button).text == "GOOD JOB":
			good_job = c
	assert_true(good_job != null, "GOOD JOB in de lijst")
	list.set_target(1)
	if good_job != null:
		good_job.pressed.emit()
	assert_eq(seq.size(), 2, "twee signalen per keuze")
	assert_eq(seq[0][0], "choice", "eerst choice_made")
	assert_eq(seq[0][2], 1, "doel meegegeven")
	assert_eq(seq[0][3], "good_job")
	assert_eq(seq[1][0], "emote", "daarna emote_chosen")
	assert_true(not list.visible, "lijst sluit na keuze")
	# toetsen: E/G toggle, 1-5 openen groepen, 6-0 basisemotes
	assert_true(list.key(KEY_E) and list.visible, "E opent de lijst")
	assert_true(list.key(KEY_2) and list.group == "tricks", "toets 2 opent tricks")
	assert_true(list.key(KEY_5) and list.group == "moods", "toets 5 opent moods")
	assert_true(list.key(KEY_ESCAPE) and not list.visible, "Esc sluit de lijst")
	root.queue_free()
	list.free()

## Naamplaatje (CLD-015): actie 2 s met groene gloed, beurt goudgeel, tijdsbalk laatste 5 s rood, TOONT/NIET TONEN.
class ClockCtrl:
	var turn_time := 30.0
class ClockView:
	var ctrl = ClockCtrl.new()

func test_naamplaatje_actie_tijd_en_show() -> void:
	var np = NamePlates.new()
	np.view = ClockView.new()
	var root := Control.new()
	Engine.get_main_loop().root.add_child(root)
	var p: Dictionary = np._make_plate(root)
	np.plates.append(p)
	assert_eq(NamePlates.ACT_HOLD_SECS, 2.0, "actie houdt 2 s")
	np.refresh(0, "Kenji", "945", "", "normal", true, "", "", "", 945)
	np._on_action(0, {"t": "raise", "amount": 0, "to": 80})
	assert_eq(p["act"].text, "RAISE TO 80", "actie in het naamplaatje")
	assert_true(p["pill"].visible, "actiepil zichtbaar")
	assert_true(p["psb"].border_color.g > p["psb"].border_color.r + 0.2, "groene actiepil")
	np._on_action(0, {"t": "check"})
	assert_eq(p["act"].text, "CHECK", "CHECK in het naamplaatje")
	np._on_action(0, {"t": "fold"})
	assert_eq(p["act"].text, "FOLD", "FOLD in het naamplaatje")
	np.refresh(0, "Kenji", "945", "Fold", "folded", true, "fold", "", "", 945)
	assert_true(p["pill"].visible, "FOLD ook zichtbaar bij gevouwen speler tijdens de 2 s")
	np._clock_tick(1.0)
	assert_true(p["pill"].visible, "na 1 s staat de actie er nog")
	np._clock_tick(1.2)
	assert_true(not p["pill"].visible, "na 2 s verdwijnt de actie")
	np.refresh(0, "Kenji", "945", "", "normal", true, "", "", "", 945)
	np.show_choice(0, true)
	assert_eq(p["act"].text, NamePlates.SHOW_LABEL.to_upper(), "TOONT")
	np._clock_tick(2.1)
	np.show_choice(0, false)
	assert_eq(p["act"].text, NamePlates.MUCK_LABEL.to_upper(), "NIET TONEN")
	np._clock_tick(2.1)
	np.refresh(0, "Kenji", "945", "", "normal", true, "", "", "", 945)
	var red := NamePlates.clock_color(4.0)
	var gold := NamePlates.clock_color(6.0)
	assert_true(red.r > red.g + 0.3, "laatste 5 s rood")
	assert_true(gold.r > 0.9 and gold.g > 0.75 and gold.b < 0.5, "daarvoor goudgeel")
	np._on_turn_started(0, false, 20.0)
	np.refresh(0, "Kenji", "945", "", "turn", true, "", "", "", 945)
	np._clock_tick(0.0)
	assert_true(bool(p["clock_on"]) and p["bar"].visible, "tijdsbalk in het naamplaatje")
	assert_true(p["clock_total"] == 20.0, "beurtklok 20 s")
	assert_true(np.seat_time_left(0) > 15.0, "klok loopt")
	p["clock_end_ms"] = Time.get_ticks_msec() + 4000
	np._clock_tick(0.0)
	assert_true(p["bar_fill"].color.r > p["bar_fill"].color.g + 0.3, "balk kleurt rood in de laatste 5 s")
	np._on_turn_ended(0)
	assert_true(not bool(p["clock_on"]) and not p["bar"].visible, "balk uit na de beurt")
	root.queue_free()
	np.free()

## Chatkleuren (CLD-017) en de toetsenmatrix (C-05/CLD-007).
func test_chatkleuren_en_toetsenmatrix() -> void:
	assert_true(Hud.log_bbcode("Table notice", "info").contains("#f2f4f6"), "systeemregel wit")
	assert_true(Hud.log_bbcode("Ana wins 40", "win").contains("#f4f6f8"), "handresultaat wit")
	assert_true(Hud.log_bbcode("Ana shows Ah Kd", "show").contains("#f4f6f8"), "showdown wit")
	assert_true(Hud.log_bbcode("Hester: hi", "chat").contains("#c9d6e8"), "getypte chat lichtblauw")
	assert_true(Hud.log_bbcode("Hester: hi").contains("#c9d6e8"), "getypte chat herkend")
	assert_true(Hud.log_bbcode("Ana supports Bo", "emote").contains("#5ee06a"), "emote/truc groen")
	var S: Dictionary = Hud.SHORTCUTS
	assert_eq(S.get("F"), "fold", "F fold")
	assert_eq(S.get("C"), "check_call", "C check/call")
	assert_eq(S.get("R"), "raise", "R raise")
	assert_eq(S.get("Space"), "peek", "Space peek")
	assert_eq(S.get("P"), "peek_alias", "P peek-alias")
	assert_eq(S.get("K"), "check_call_alias", "K check-alias")
	assert_eq(S.get("1-5"), "quick_emote_groups", "1-5 snelknoppen")
	assert_eq(S.get("Tab"), "next_camera", "Tab camera")
	assert_eq(S.get("Enter"), "chat_focus", "Enter chatfocus")
	var src := FileAccess.get_file_as_string("res://game/hud.gd")
	assert_true(not src.contains("KEY_TAB, KEY_C"), "geen dubbele toewijzing C (geen C-camera-cyclus)")
	assert_true(src.contains("KEY_TAB: _cycle_camera()"), "Tab cyclet camera")
	assert_true(src.contains("KEY_C: if _human_turn and not btn_call.disabled"), "C is check/call")
	assert_true(src.contains("KEY_P, KEY_SPACE: _request_peek()"), "Space/P peek")
	assert_true(src.contains("KEY_ENTER: _focus_chat()"), "Enter chatfocus")
	assert_true(src.contains("KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:"), "1-5 snelknoppen")
	assert_true(src.contains("func open_history()") and src.contains("recap_close"), "HAND HISTORY-paneel met sluitknop")

## Volledige tafeldriver op vier resoluties.
func test_pkr_hud_flow() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy", "--path",
		ProjectSettings.globalize_path("res://"), "--script", "res://tests/drivers/pkr_hud_flow.gd"], out, true)
	var text := "\n".join(out)
	for line in text.split("\n"):
		assert_true(not line.contains("SCRIPT ERROR") and not line.contains("Parse Error"), "geen scriptfout: " + line)
	assert_eq(code, 0, "exitcode van pkr_hud_flow: " + text.right(3500))
	assert_true(text.contains("PKR HUD OK"), "PKR-HUD aan de tafel: " + text.right(3500))
