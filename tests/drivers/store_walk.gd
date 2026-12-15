extends SceneTree
## Loopt als een speler door het spel, met echte klikken en toetsen in het eigen venster (nooit naar het bureaublad): hoofdmenu,
## een paar handen, de melding met Laurels, de store, een emote kopen, in het wiel zetten en aan tafel gebruiken.
## Eigen bestanden verplicht: VT_PROFILE_FILE, VT_ROSTER_FILE en VT_DATA_DIR. Beelden naar map VW_OUT.
##   VW_DO=menu | store | creator | walk (komma's mogen)   VW_HANDS=3   VW_FACE=0..5 (eigen gezicht)   VW_LAURELS=n (extra)
##   godot --path . --script tests/drivers/store_walk.gd -- --test --windowed --mute --no-input-capture --no-update --res 1920x1080

const Session = preload("res://game/session.gd")
const Profile = preload("res://game/store/profile.gd")
const Roster = preload("res://game/store/roster.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const Social = preload("res://game/avatar/avatar_social.gd")

var out := OS.get_environment("VW_OUT")
var n := 0

func _initialize() -> void:
	for k in ["VT_PROFILE_FILE", "VT_ROSTER_FILE", "VT_DATA_DIR", "VW_OUT"]:
		if OS.get_environment(k) == "":
			print("FOUT: %s niet gezet" % k)
			quit(2)
			return
	create_timer(540.0).timeout.connect(func():
		print("FOUT: te lang")
		quit(3))
	_run.call_deferred()

func env(k: String, d: String) -> String:
	var v := OS.get_environment(k)
	return v if v != "" else d

func wait(s: float) -> void:
	await create_timer(s).timeout

func shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	n += 1
	var p := "%s/%02d_%s.jpg" % [out, n, what]
	root.get_texture().get_image().save_jpg(p, 0.9)
	print("BEELD ", p)

## Alle zichtbare knoppen met deze tekst.
func buttons(text: String, from: Node = root) -> Array:
	var l: Array = []
	for b in from.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree():
			l.append(b)
	return l

func click_at(p: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p
		ev.global_position = p
		root.push_input(ev, true)
		await process_frame

func click(text: String) -> bool:
	var l := buttons(text)
	if l.is_empty():
		print("FOUT: geen knop '%s'" % text)
		return false
	var r: Rect2 = l[0].get_global_rect()
	if not root.get_visible_rect().encloses(r):
		print("FOUT: knop '%s' valt buiten beeld: %s in %s" % [text, r, root.get_visible_rect()])
	await click_at(r.get_center())
	return true

func press(code: int) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		root.push_input(ev, true)
		await process_frame

func main() -> Node:
	return current_scene

func outside(box: Node) -> void:
	for c in box.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and (c is Button or c is Label) and not root.get_visible_rect().grow(1).encloses(c.get_global_rect()):
			print("BUITEN BEELD: %s '%s' %s" % [c.get_class(), c.text, c.get_global_rect()])

func stand(when: String) -> void:
	var r = Roster.current()
	print("STAND %s: %s fiches %d (tafel %d), Laurels %d" % [when, r.name_of(), r.chips(), r.at_table(), Profile.current().balance()])

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	change_scene_to_file("res://scenes/main.tscn")
	await wait(1.0)
	if OS.get_environment("VW_FACE") != "":
		var a = AvatarStore.load_current()
		a.face = Cat.default_face(int(OS.get_environment("VW_FACE")))
		a.frame = Cat.frame_of(a.face)
		if OS.get_environment("VW_OUTFIT") != "":
			var f: Dictionary = Cat.unpack(a.face)
			f["outfit"] = int(OS.get_environment("VW_OUTFIT"))
			a.face = Cat.pack(f)
		if OS.get_environment("VW_WEAR") != "":            # meteen aan, zonder te kopen
			for id in OS.get_environment("VW_WEAR").split(","):
				var it: Dictionary = load("res://game/store/item_catalog.gd").by_id(id)
				a.set_extra(it["kind"], it["n"])
		AvatarStore.save(a)
	Profile.current().earn(int(env("VW_LAURELS", "0")), "test")
	await wait(3.0)
	for what in env("VW_DO", "walk").split(","):
		await call("do_" + what)
	stand("einde")
	quit(0)

func do_menu() -> void:
	await shot("menu")
	outside(main())
	await click("New Character")
	await wait(2.0)
	await shot("nieuw_personage")
	await click("Back")
	await wait(2.5)
	await shot("menu_twee")
	outside(main())
	stand("tweede personage")
	await click("Settings")
	await wait(0.5)
	await shot("instellingen")
	outside(main())
	await click("Save and Back")
	await wait(0.3)
	await click("Play vs Bots")
	await wait(0.4)
	await shot("nieuwe_sessie")
	outside(main())
	await click("Back")
	await wait(0.3)

func do_store() -> void:
	await click("Store")
	await wait(2.5)
	await shot("store")
	outside(main()._store)
	for t in ["Daily goals", "Emote wheel"]:
		await click(t)
		await wait(1.5)
		await shot("store_" + t.to_snake_case().replace(" ", "_"))
		outside(main()._store)
	await click("Browse")
	for id in env("VW_ITEMS", "trick_spin,trick_cut,trick_shuffle").split(","):
		main()._store.go_to(id)
		for k in int(env("VW_SHOTS", "3")):
			await wait(1.2 if k == 0 else 1.5)
			await shot("store_%s_%d" % [id, k])
	await click("Back")
	await wait(0.5)

func do_creator() -> void:
	await click("Character Creator")
	await wait(3.0)
	await shot("creator")
	var scr = main()._avatar
	scr._panel.show_section("outfit")
	await wait(1.0)
	await shot("creator_kleding")
	outside(scr)
	if OS.get_environment("VW_ITEMS") != "":
		scr._panel.show_section("accessories")
		for id in env("VW_ITEMS", "").split(","):
			var it: Dictionary = load("res://game/store/item_catalog.gd").by_id(id)
			scr._on_item(it["kind"], it)
			await wait(1.5)
			await shot("creator_" + id)
	await click("Back")
	await wait(0.5)

## Twee personages na elkaar aan tafel: ieder met zijn eigen uiterlijk en fiches.
func do_switch() -> void:
	stand("eerste")
	await table(1, false)
	stand("eerste na tafel")
	await click("New Character")
	await wait(2.0)
	await click("Back")
	await wait(2.0)
	await table(1, false)
	stand("tweede na tafel")
	await shot("menu_na_wissel")

## Uit de creator naar de store (op het gepaste item) en terug.
func do_creator_store() -> void:
	await click("Character Creator")
	await wait(3.0)
	var scr = main()._avatar
	scr._panel.show_section("outfit")
	await wait(0.5)
	scr._panel._pick("outfit", int(env("VW_OUTFIT", "3")))       # een kledingstuk dat nog gekocht moet worden
	await wait(1.5)
	await click("Save")
	await wait(1.0)
	await shot("niet_van_jou")
	await click("To the store")
	await wait(2.5)
	await shot("store_uit_creator")
	await click("Back")
	await wait(1.5)
	await shot("terug_in_creator")
	await click("Back")
	await wait(1.0)

## Van een leeg profiel tot een gekochte emote aan tafel.
func do_walk() -> void:
	stand("begin")
	await table(int(env("VW_HANDS", "3")), false)
	stand("na de eerste tafel")
	await click("Store")
	await wait(2.0)
	await shot("store_na_spelen")
	await click("Emotes")
	await wait(0.5)
	main()._store.go_to("emote_wave")
	await wait(2.0)
	await shot("emote_gekozen")
	await click("Buy")
	await wait(0.5)
	await shot("bevestigen")
	await press(KEY_ENTER)
	await wait(0.6)
	await shot("gekocht")
	await press(KEY_ENTER)
	await wait(0.6)
	await shot("plek_kiezen")
	await press(KEY_7)
	await wait(1.0)
	await click("Emote wheel")
	await wait(1.2)
	await shot("wiel_in_store")
	print("WIEL ", Profile.current().loadout())
	stand("na kopen")
	await click("Back")
	await wait(1.0)
	await shot("menu_na_store")
	await table(1, true)

func table(hands: int, use: bool, moves := [], all_in := false) -> void:
	await click("Play vs Bots")
	await wait(0.5)
	if not buttons("Get 1,000 free chips").is_empty():
		await shot("blut")
		await click("Get 1,000 free chips")
		await wait(0.3)
	await click("Start")
	await wait(4.0)
	var g = current_scene
	var c = g.ctrl
	print("TAFEL stoel 0: %d fiches, uiterlijk van %s" % [c.table.seats[0].stack, c.seat_appearance(0).name])
	stand("aan tafel")
	var done := [0]
	c.emote_played.connect(func(seat, e, lv): print("EMOTE stoel %d %s niveau %d" % [seat, Social.emote(e)["key"], lv]))
	c.hand_finished.connect(func(_r):
		done[0] += 1
		await wait(1.9)
		await shot("na_hand_%d" % done[0])
		stand("na hand"))
	if use:
		g.view.set_camera(true, true)        # van boven: zo is de eigen speler te zien
		await wait(1.0)
		await press(KEY_G)
		await wait(0.4)
		await shot("wiel_aan_tafel")
		await press(KEY_EQUAL)              # plek 7
		for k in 3:
			await wait(0.5)
			await shot("emote_aan_tafel_%d" % k)
		print("GEBRUIKT emote_wave: %d keer" % Profile.current().uses("emote_wave"))
	for m in moves:
		g.view.set_camera(true, true)
		await press(KEY_G)
		await wait(0.3)
		await press(m[0])
		for k in 3:
			await wait(0.6)
			await shot("%s_aan_tafel_%d" % [m[1], k])
		await wait(3.0)
		print("GEBRUIKT %s: %d keer" % [m[1], Profile.current().uses(m[1])])
	var t0 := Time.get_ticks_msec()
	while done[0] < hands and Time.get_ticks_msec() - t0 < 200000 and is_instance_valid(g) and not g.hud.end_panel.visible:
		if g.hud._human_turn:
			await wait(0.3)
			if g.hud._human_turn and all_in:
				await press(KEY_A if not g.hud.btn_allin.disabled else KEY_K)
			elif g.hud._human_turn:
				# check of een kleine call, anders weg: zo blijven er fiches over voor meer handen
				var lg: Dictionary = c.hand.legal_actions(c.human_seat)
				await press(KEY_K if lg["can_check"] or int(lg.get("call_amount", 0)) <= 40 else KEY_F)
		await wait(0.1)
	await wait(3.0)
	if all_in and g.hud.end_panel.visible:
		await shot("eindscherm")
	g._to_menu()
	await wait(4.0)

# ------------------------------------------------------------------ een hele avond, in twee keer opstarten

## Eerste keer: nieuw personage aanpassen, spelen aan een volle tafel, kopen, dragen, emote en truc aan tafel.
func do_evening() -> void:
	main()._bots_slider.value = 5
	await click("New Character")
	await wait(3.0)
	var scr = main()._avatar
	if not scr.current.face.is_empty() or Cat.default_face(0).is_empty():
		print("FOUT: verwachtte een nieuw personage zonder eigen gezicht")
	await click("Character Creator")
	await wait(1.5)
	scr._name_edit.text = "Nora Vale"
	scr._name_edit.text_changed.emit("Nora Vale")
	scr.current.face = Cat.default_face(int(env("VW_FACE2", "1")))
	scr.current.frame = Cat.frame_of(scr.current.face)
	scr._on_face_edited(false)
	await wait(1.5)
	scr._panel.show_section("hair")
	await wait(0.6)
	scr._panel.random_section()
	await wait(1.5)
	await shot("nieuw_personage_aangepast")
	await click("Save")
	await wait(1.0)
	if scr.is_visible_in_tree():
		await click("Back")
	await wait(2.0)
	stand("nieuw personage")
	await table(int(env("VW_HANDS", "3")), false)
	stand("na de eerste avond")
	await click("Store")
	await wait(2.0)
	for id in env("VW_BUY", "shades_classic,emote_wave,trick_toss").split(","):
		main()._store.go_to(id)
		await wait(1.5)
		if buttons("Buy").is_empty():
			print("TE DUUR ", id, " bij ", Profile.current().balance(), " Laurels")
			await shot("te_duur_" + id)
			continue
		await click("Buy")
		await wait(0.5)
		await press(KEY_ENTER)
		await wait(0.6)
		await shot("gekocht_" + id)
		await press(KEY_ENTER)                  # dragen, of op het wiel
		await wait(0.6)
		if id.begins_with("emote_"):
			await press(KEY_7)
		elif id.begins_with("trick_"):
			await press(KEY_8)
		await wait(1.0)
	print("WIEL ", Profile.current().loadout())
	await click("Back")
	await wait(2.0)
	await shot("menu_gekleed")
	stand("gekleed")
	print("DRAAGT ", AvatarStore.load_current().extras)
	await table(1, false, [[KEY_EQUAL, "emote_wave"], [KEY_BACKSPACE, "trick_toss"]])
	stand("einde eerste keer")

## Tweede keer opstarten (KEEP=1): alles staat er nog; dan alles inzetten tot de chips op zijn en opnieuw beginnen.
func do_after_restart() -> void:
	stand("na herstart")
	print("DRAAGT ", AvatarStore.load_current().extras, " WIEL ", Profile.current().loadout(), " BEZIT ", ["shades_classic", "emote_wave", "trick_toss"].map(func(i): return Profile.current().owns(i)))
	await shot("menu_na_herstart")
	for k in 6:
		if Roster.current().chips() <= 0:
			break
		await table(30, false, [], true)
		stand("na all-in ronde %d" % k)
	await shot("menu_blut")
	if Roster.current().chips() > 0:
		print("FOUT: niet blut geraakt")
	await table(1, false)
	stand("na nieuwe chips")
