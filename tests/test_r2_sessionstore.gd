extends "case_base.gd"
## Tweede review, hoofdmenu / opstelling / winkel en passtand (R2-095 t/m R2-108):
## - hoofdmenu: portretcamera op ooghoogte met veilige kruinmarge (096), één personagekaart met beheer (097),
##   live portret uit dezelfde gegevens inclusief accessoires in de sleutel (098);
## - New Session: You/Bots in fiches en BB bij de limiet (099), stoelkaart met You-pil, spelleider en button-D (100),
##   "Replace N free bots" met hover-markering (101), tempo gegroepeerd + blijven kijken na fold (102), observaties (103);
## - winkel: tekort bij product, Affordable-filter en uitleg verdienen (104), uitgeschreven Enter-actie en bevestiging (105),
##   gekozen tegel volledig in beeld (106), miniaturen op hand/oor/hoofd (107), zittende passtand (108).
## Plus een driver die het echte menu en de winkel op 720p en 1440p bouwt en controleert.

const NEEDS_TREE := true

const Main = preload("res://scenes/main.gd")
const MenuFigure = preload("res://game/menu_figure.gd")
const TableMap = preload("res://game/ui/table_map.gd")
const OpponentsRow = preload("res://scenes/opponents_row.gd")
const BotProfiles = preload("res://core/bot_profiles.gd")
const PaceRules = preload("res://game/pace_rules.gd")
const Items = preload("res://game/store/item_catalog.gd")
const Profile = preload("res://game/store/profile.gd")
const App = preload("res://game/avatar/avatar_appearance.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const L = preload("res://scenes/store_logic.gd")
const Screen = preload("res://scenes/store_screen.gd")
const Stage = preload("res://scenes/store_stage.gd")
const Thumbs = preload("res://scenes/store_thumbs.gd")

const ENV := ["VT_PROFILE_FILE", "VT_AVATAR_FILE"]
var _files := [ProjectSettings.globalize_path("user://test_r2_profile.cfg"), ProjectSettings.globalize_path("user://test_r2_avatar.cfg")]
var _was_env := []
var _was_items: Array = Items.ITEMS
var _was_override = AvatarStore.override
var s

func _faced(i: int):
	var a = App.new()
	a.face = Cat.default_face(i)
	a.frame = Cat.frame_of(a.face)
	return a

func _begin(look = null) -> void:
	_wipe()
	for i in 2:
		_was_env.append(OS.get_environment(ENV[i]))
		OS.set_environment(ENV[i], _files[i])
	AvatarStore.override = null
	Profile.use(null)
	if look != null:
		AvatarStore.save(look)

func _end() -> void:
	if s != null:
		s.free()
		s = null
	_set_items(_was_items)
	for i in _was_env.size():
		OS.set_environment(ENV[i], _was_env[i])
	_was_env = []
	AvatarStore.override = _was_override
	Profile.use(null)
	_wipe()

func _wipe() -> void:
	for f in _files:
		for e in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(f + e):
				DirAccess.remove_absolute(f + e)

func _set_items(list: Array) -> void:
	Items.ITEMS = list
	Items._ids.clear()
	Items._ns.clear()
	Items._index()

func _priced(prices: Dictionary) -> void:
	_set_items(_was_items.map(func(it):
		if not prices.has(it["id"]):
			return it
		var c: Dictionary = it.duplicate(true)
		c["price"] = prices[it["id"]]
		c["tier"] = "classic"
		return c))

func _open() -> void:
	s = Screen.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(s)
	s.open()

func _run(secs: float) -> void:
	var t := 0.0
	while t < secs:
		s.stage._process(0.05)
		s._process(0.05)
		t += 0.05

# ------------------------------------------------------------------ R2-096 / 097 / 098 hoofdmenu

func test_portret_sleutel_en_menu_kaart() -> void:
	var a: RefCounted = App.presets()[0].duplicate_app()
	var bare: String = a.key()
	a.set_extra("glasses", Items.by_id("glasses_round")["n"])
	var with_glasses: String = a.key()
	assert_true(with_glasses != bare, "accessoire (bril) verandert de cachesleutel (R2-098)")
	a.set_extra("hat", Items.by_id("hat_fedora")["n"])
	assert_true(a.key() != with_glasses, "hoed verandert de cachesleutel (R2-098)")
	var pm := preload("res://scenes/portrait_maker.gd")
	assert_true(not pm.possible() or DisplayServer.get_name() != "headless", "portretten alleen met een venster")
	var main_src := FileAccess.get_file_as_string("res://scenes/main.gd")
	var who_src := FileAccess.get_file_as_string("res://scenes/menu_character.gd")
	assert_true(main_src.contains("PortraitMaker") and who_src.contains("PortraitMaker"), "portretten komen uit PortraitMaker")
	assert_true(not main_src.contains("_profile_box"), "de losse profielkaart links is weg (R2-097)")
	assert_true(who_src.contains("tr(\"Manage\")") and who_src.contains("tr(\"Rename\")") and who_src.contains("tr(\"Delete\")"), "hernoemen/verwijderen onder Beheer")
	assert_true(who_src.contains("_portrait") and who_src.contains("_chips") and who_src.contains("_card"), "portret, naam, saldo en beheer in één kaart")
	var pm_src := FileAccess.get_file_as_string("res://scenes/portrait_maker.gd")
	for w in ["app.key()", "winkelaccessoires", "AvatarStudio", "Studio.new", "make", "save_"]:
		assert_true(pm_src.contains(w) if w != "save_" else not pm_src.contains(w), "portret: " + w)

func test_camera_ooghoogte_en_kruinmarge() -> void:
	var half := tan(deg_to_rad(44.0 * 0.5))
	for crown in [1.72, 1.80, 1.95]:
		for aspect in [16.0 / 9.0, 21.0 / 9.0, 4.0 / 3.0, 1.2]:
			for t in [0.0, 17.0, 45.0]:
				var eye := 1.58
				var cam: Array = MenuFigure.frame_camera(eye, crown, aspect, 44.0, t)
				var pos: Vector3 = cam[0]
				var target: Vector3 = cam[1]
				assert_true(absf(pos.y - (MenuFigure.SPOT.y + eye)) < 0.02, "camera staat op ooghoogte (crown %.2f, y %.2f)" % [crown, pos.y])
				var fwd := (target - pos).normalized()
				var right := fwd.cross(Vector3.UP).normalized()
				var up := right.cross(fwd)
				var v: Vector3 = (MenuFigure.SPOT + Vector3(0, crown, 0)) - pos
				var ndc := (v.dot(up) / maxf(v.dot(fwd), 0.001)) / half
				assert_true(ndc <= 1.0 - 2.0 * MenuFigure.CROWN_MARGIN + 0.05, "kruin houdt veilige marge (crown %.2f aspect %.2f t %.0f: ndc %.2f)" % [crown, aspect, t, ndc])
				assert_true(ndc > 0.35, "hoofd staat niet verdwaald laag (crown %.2f: ndc %.2f)" % [crown, ndc])

# ------------------------------------------------------------------ R2-099 .. 103 New Session

func test_stackregel_en_tempo_groepen() -> void:
	assert_eq(Main.stack_players_line(1000, 970), "You 970 · 97 BB  ·  Bots 1,000 · 100 BB", "R2-099: 970 bij 5/10 is 97 BB naast de bots")
	assert_true(Main.stack_players_line(2000, 2000).contains("You 2,000 · 100 BB"), "gelijke stacks in fiches en BB")
	var src := FileAccess.get_file_as_string("res://scenes/main.gd")
	for t in ["During your hand: %s · Fast animations %s", "After your fold: %s", "Watch", "keep watching"]:
		assert_true(src.contains(t), "tempo-samenvatting: " + t)
	assert_eq(PaceRules.after_fold_effective(-1, 1, 2, false), 0, "rustig tempo: standaard blijven kijken na fold")
	assert_eq(PaceRules.after_fold_effective(1, 1, 2, false), 1, "sessiekeuze Fast-forward wint")
	assert_eq(PaceRules.after_fold_effective(-1, 1, 1, false), 1, "normaal tempo: versnellen na fold")

func test_stoelkaart_eigen_plek_dealer_en_button() -> void:
	var tm := FileAccess.get_file_as_string("res://game/ui/table_map.gd")
	assert_true(not tm.contains("\"Y\", font_b"), "eigen stoel is geen gedeelde letter Y meer (R2-100)")
	assert_true(tm.contains("_dealer_icon") and tm.contains("tr(\"Dealer\")"), "vaste dealer als spelleider met woord Dealer")
	assert_true(tm.contains("_button_puck"), "ronde D-fiche alleen voor de button")
	assert_true(tm.contains("tr(\"You\")"), "eigen plek heet You")
	var m := TableMap.new()
	assert_eq(m.button_seat, 0, "eerste button op stoel 0")
	m.free()

func test_tegenstanders_knop_hover_en_observatie() -> void:
	var row := OpponentsRow.new(2)
	row.names = ["Casper", "Yara", "Kenji", "Malik", "Bruno"]
	row.locked = [false, false, false, false, false]
	(Engine.get_main_loop() as SceneTree).root.add_child(row)
	row.set_count(2)
	assert_eq(row._top_reroll.text, "Replace 2 free bots", "werkwoord + aantal vrije plekken (R2-101)")
	assert_eq(row.free_seats(), 2)
	row.set_locked(0, true)
	assert_eq(row._top_reroll.text, "Replace 1 free bot", "enkelvoud bij één vrije plek")
	row.set_hover_reroll(true)
	assert_true(row._hover_reroll and not row.would_change(0) and row.would_change(1), "hover markeert precies de vrije stoelen")
	var before: Array = row.names.duplicate()
	row.reshuffle()
	assert_eq(str(row.names[0]), str(before[0]), "vastgezette tegenstander en stoel blijven gelijk")
	assert_true(str(row.names[1]) != str(before[1]), "vrije stoel wisselt")
	row.set_locked(1, true)
	assert_true(row._top_reroll.disabled and row._top_reroll.text == "All bots locked", "niets vrij: knop uit met uitleg")
	row.set_hover_reroll(false)
	assert_true(row._obs_line.text.begins_with("Casper:"), "observatie staat bij de keuze (R2-103)")
	row._on_card_hover(1)
	assert_true(row._obs_line.text.begins_with(str(row.names[1]) + ":"), "hover wisselt de observatie")
	# elke vaste tegenstander heeft één korte, unieke observatie over openbaar gedrag
	var seen := {}
	for n in BotProfiles.BY_PERSON:
		var o := BotProfiles.observation(n)
		assert_true(o.length() >= 15 and o.length() <= 80, "observatie van %s is kort en leesbaar" % n)
		assert_true(not seen.has(o), "observatie van %s is uniek" % n)
		seen[o] = true
		assert_true(not o.to_lower().contains("bluff") and not o.to_lower().contains("good cards"), "geen verborgen beslissen/sterkte: " + o)
	row.free()

# ------------------------------------------------------------------ R2-104 .. 106 winkel

func test_winkel_tekort_filter_en_actie() -> void:
	_begin()
	_priced({"outfit_f_blazer": 50, "glasses_round": 50, "brooch_spade": 150, "ring_signet": 400, "ring_solitaire": 2500})
	var p = Profile.current()
	assert_eq(p.buy("ring_signet"), OK, "dure artikel gekocht om saldo 100 te krijgen")
	assert_eq(p.balance(), 100)
	var app = _faced(0)
	var all_up := L.pick(Items.ITEMS, {"dept": "all"}, p, app)
	var afford := L.pick(Items.ITEMS, {"dept": "all", "afford": true}, p, app)
	assert_true(afford.size() > 0 and afford.size() < all_up.size(), "Affordable is een echt filter (R2-104)")
	for it in afford:
		assert_true(p.owns(it["id"]) or L.price(it) <= 100, "alles in Affordable is betaalbaar: " + str(it["id"]))
	assert_true(not afford.any(func(it): return it["id"] == "brooch_spade"), "150 valt buiten saldo 100")
	assert_true(all_up.any(func(it): return it["id"] == "brooch_spade"), "zonder filter staat hij er wel")
	# alleen te dure artikelen: uitleg hoe je de eerste Laurels verdient, geen aankoopvenster
	_set_items(_was_items.filter(func(it): return it["id"] == "ring_solitaire" or Items.is_house(it["id"])))
	_open()
	s.set_option("afford", true)
	var affordable_after: int = s.cards.size()
	assert_true(affordable_after > 0, "eigen huisartikelen blijven zichtbaar")
	# detail: tekort bij geselecteerd product + uitgeschreven Enter-actie
	s.select("ring_solitaire")
	assert_true(s.detail._action.contains("Try on (free)") and s.detail._action.contains("short"), "Enter-actie bij te duur product: " + s.detail._action)
	assert_true(s.detail._action.contains(L.num(2500 - 100)), "tekort staat in de actie")
	var has_short := false
	for c in s.detail._v.get_children():
		if c is Label and c.text.contains("short"):
			has_short = true
	assert_true(has_short, "tekort staat ook bij de prijs")
	var bal_before: int = s.profile.balance()
	s.key(KEY_ENTER)
	assert_true(not s.dialog.visible and s.profile.balance() == bal_before, "Enter op te duur product koopt niets en opent geen venster")
	# geen enkel betaalbaar artikel in de filter: uitleg hoe je Laurels verdient, zonder aankoopvenster
	_set_items([Items.by_id("ring_solitaire")])
	s.set_option("afford", true)
	assert_true(s.cards.is_empty() and s._empty.visible, "Affordable zonder resultaten toont uitleg")
	assert_true(s._empty.text.contains("earn Laurels by playing hands"), "uitleg noemt spelen: " + s._empty.text.left(80))
	assert_true(not s.dialog.visible, "geen verplicht aankoopvenster")
	_end()

func test_enter_doet_de_uitgeschreven_actie() -> void:
	_begin(_faced(0))
	_priced({"outfit_f_blazer": 50, "glasses_round": 50, "ring_solitaire": 2500})
	_open()
	# betaalbaar nieuw artikel: kopen met bedrag en resterend saldo vóór bevestiging
	s.select("outfit_f_blazer")
	assert_true(s.detail._action.contains("Buy 50") and s.detail._action.contains("450 left"), "actie noemt bedrag en rest: " + s.detail._action)
	s.key(KEY_ENTER)
	assert_eq(s.dialog.mode, "confirm", "Enter opent de bevestiging")
	assert_eq(s.profile.balance(), 500, "nog niets afgeschreven")
	var texts := []
	for c in s.dialog._v.find_children("*", "Label", true, false):
		texts.append((c as Label).text)
	assert_true(texts.any(func(t): return t.contains("You keep")) and texts.any(func(t): return t.contains("450")), "bevestiging noemt bedrag en resterend saldo")
	s.key(KEY_ENTER)
	assert_eq(s.profile.balance(), 450, "bewuste koop schrijft 50 af")
	assert_eq(s.dialog.mode, "bought")
	s.key(KEY_ENTER)                     # Wear now: meteen dragen
	assert_true(L.wears(AvatarStore.load_current(), Items.by_id("outfit_f_blazer")), "gekocht en gedragen")
	# eigen artikel: Aantrekken, dan Aftrekken
	s.select("glasses_round")
	s.key(KEY_ENTER)
	s.key(KEY_ENTER)
	s.key(KEY_ENTER)                     # koopt en trekt aan? (bought -> Wear now)
	assert_true(s.profile.owns("glasses_round"), "bril gekocht")
	s.select("glasses_round")
	if not L.wears(AvatarStore.load_current(), Items.by_id("glasses_round")):
		assert_eq(s.detail._action, "Wear", "eigen artikel niet aan: Enter = Wear")
		s.key(KEY_ENTER)
		assert_true(L.wears(AvatarStore.load_current(), Items.by_id("glasses_round")), "Enter trekt het eigen artikel aan")
	assert_eq(s.detail._action, "Take off", "aan: Enter = Take off")
	s.key(KEY_ENTER)
	assert_true(not L.wears(AvatarStore.load_current(), Items.by_id("glasses_round")), "Enter trekt het uit")
	# geleend voorbeeld / te duur: passen is vrij, Enter schrijft niets af en opent geen koopvenster
	s.select("ring_solitaire")
	assert_true(s.detail._action.contains("Try on (free)"), "actie bij te duur: " + s.detail._action)
	var bal: int = s.profile.balance()
	s.key(KEY_ENTER)
	assert_true(not s.dialog.visible and s.profile.balance() == bal, "passen/Enter kost niets")
	assert_true(not L.wears(AvatarStore.load_current(), Items.by_id("ring_solitaire")), "passen bewaart niets op het personage")
	_end()

# ------------------------------------------------------------------ R2-107 miniaturen

func test_miniaturen_hebben_context() -> void:
	assert_true(FileAccess.get_file_as_string("res://scenes/store_thumbs.gd").contains("_show_doll"), "accessoires worden op de pop getoond")
	for kind in ["glasses", "hat", "earrings", "necklace", "watch", "ring", "bracelet", "brooch", "gloves", "card_guard"]:
		assert_true(Thumbs.CONTEXT.has(kind) and float(Thumbs.CONTEXT[kind]) >= 0.25, "contextmaat voor " + kind)
		assert_true(Thumbs.LOOK.has(kind), "vaste kijkhoek voor " + kind)
	_begin()
	var t = Thumbs.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(t)
	t.open(_faced(0))
	t._build_vitrine()
	var gloves: Dictionary = Items.by_id("gloves_white")
	t._show_doll(gloves)
	var any_visible := false
	for k in t._dolls:
		if t._dolls[k].visible:
			any_visible = true
	assert_true(any_visible, "handschoen wordt op de pop (hand) getoond")
	t._show_doll(Items.by_id("emote_nod"))
	for k in t._dolls:
		assert_true(not t._dolls[k].visible, "bewegingen tonen de losse pop niet")
	t.close()
	t.free()
	_end()

# ------------------------------------------------------------------ R2-108 zittende passtand

func test_zittende_passtand() -> void:
	_begin(_faced(0))
	_open()
	assert_true(s._seat_toggle != null and not s._fit_seated, "passtand staat standaard uit")
	s.set_fit_seated(true)
	assert_true(s._fit_seated and s.stage.fit_seated, "passtand aan")
	s.select("outfit_f_gown")
	assert_true(s.stage.view == "fit" and s.stage.seated, "kleding past zittend aan tafel (view fit)")
	assert_true(s.stage.actor != null and s.stage.actor.posture == "social", "standaard zitstand social")
	s.set_fit_posture("recline")
	assert_eq(s.stage.actor.posture, "recline", "zitstand wisselt naar recline")
	s.set_fit_posture("attentive")
	assert_eq(s.stage.actor.posture, "attentive", "zitstand wisselt naar attentive")
	assert_true(s.stage.peek_cards() and s.stage.last_action == "peek", "kaartkijken speelt")
	assert_true(s.stage.bet_once() and s.stage.last_action == "bet", "korte inzet speelt")
	assert_true(s.stage._fit_stack != null and s.stage._fit_stack.amount == 970, "fiches staan op de passtand")
	assert_true(s.stage._fit_bet != null, "inzetstapel bestaat")
	assert_true(s._fit_panel.visible, "passtandknoppen zichtbaar")
	assert_eq(s._fit_btns["attentive"][0].button_pressed, true, "actieve zitstand is gemarkeerd")
	s.set_fit_seated(false)
	assert_true(not s.stage.fit_seated, "passtand weer uit")
	assert_true(not s._fit_panel.visible, "knoppen weer weg")
	_end()

# ------------------------------------------------------------------ driver (echte menu's)

func test_layout_driver_r2() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/drivers/r2_sessionstore_flow.gd"], out, true)
	var text := "\n".join(out)
	assert_eq(code, 0, "exitcode van r2_sessionstore_flow: " + text.right(3000))
	assert_true(text.contains("R2 SESSIONSTORE OK"), text.right(3000))
	assert_true(not text.contains("SCRIPT ERROR") and not text.contains("Parse Error"), text.right(3000))
