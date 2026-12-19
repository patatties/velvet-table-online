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
