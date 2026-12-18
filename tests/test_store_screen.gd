extends "case_base.gd"
## Storescherm: filter, sortering en passen kloppen; kopen, dragen, het wiel en oefenen werken met het toetsenbord; wat je
## alleen past komt nooit in avatar.cfg; lege en onbekende items doen niets.
## Er staan hier geen eigen items in: _priced() geeft bestaande huis-items alleen tijdens de test een prijs.

const NEEDS_TREE := true

const Items = preload("res://game/store/item_catalog.gd")
const Profile = preload("res://game/store/profile.gd")
const App = preload("res://game/avatar/avatar_appearance.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const L = preload("res://scenes/store_logic.gd")
const Screen = preload("res://scenes/store_screen.gd")
const Stage = preload("res://scenes/store_stage.gd")

const ENV := ["VT_PROFILE_FILE", "VT_AVATAR_FILE"]
var _files := [ProjectSettings.globalize_path("user://test_storescreen_profile.cfg"), ProjectSettings.globalize_path("user://test_storescreen_avatar.cfg")]
var _was_env := []
var _was_items: Array = Items.ITEMS
var _was_override = AvatarStore.override
var s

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

## Deze huis-items tijdelijk te koop: {id: prijs}.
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

func _avatar_file() -> String:
	return FileAccess.get_file_as_string(_files[1])

## Personage met een eigen gezicht (geslacht van basisgezicht i).
func _faced(i: int):
	var a = App.new()
	a.face = Cat.default_face(i)
	a.frame = Cat.frame_of(a.face)
	return a

func _run(secs: float) -> void:
	var t := 0.0
	while t < secs:
		s.stage._process(0.05)
		s._process(0.05)
		t += 0.05

# ------------------------------------------------------------------ regels

func test_elke_soort_heeft_een_afdeling_icoon_en_camera() -> void:
	for k in Items.KINDS:
		assert_true(L.DEPARTMENTS.any(func(d): return d["kinds"].has(k)), "afdeling voor " + k)
		assert_true(L.KIND_NAMES.has(k), "naam voor " + k)
		assert_true(Stage.VIEWS.has(L.VIEW_OF.get(k, "")), "camera voor " + k)
	for m in Items.MOVES:
		assert_true(Stage.VIEWS[L.VIEW_OF[m]].get("seat", false), m + " wordt aan tafel getoond")
	for t in Items.TIERS:
		assert_true(L.TIER_NAMES.has(t), "naam voor klasse " + t)

func test_rommel_in_de_lijst_valt_weg() -> void:
	_begin()
	var p = Profile.current()
	var bare := {"id": "kaal", "n": 1, "kind": "theepot"}
	_set_items(_was_items + [bare])
	var list: Array = [{}, {"id": ""}, {"id": "bestaat_niet", "kind": "hat"}, {"kind": "hat"}, 7, null] + Items.ITEMS
	var out := L.pick(list, {"dept": "all"}, p, App.new())
	assert_eq(out.size(), Items.ITEMS.size())
	assert_eq(L.pick(list, {"dept": "more"}, p, App.new()), [bare], "onbekende soort komt in More")
	assert_true(L.departments(list).any(func(d): return d["id"] == "more"))
	assert_true(not L.departments(_was_items).any(func(d): return d["id"] == "more"), "lege afdeling blijft weg")
	assert_eq(L.name_of(bare), "Kaal")
	assert_eq(L.emote_of(bare), -1)
	assert_eq(L.price({"price": "gratis"}), 0)
	assert_eq(L.data({"data": 3}), {})
	assert_true(L.misfit(App.new(), bare) != "")
	assert_true(not L.apply(App.new(), {}))
	_end()

func test_filter_en_volgorde() -> void:
	_begin()
	_priced({"glasses_reading": 99999, "emote_nod": 150})      # duurder dan elk echt item
	var p = Profile.current()
	var app = _faced(0)
	var up := L.pick(Items.ITEMS, {"dept": "all"}, p, app)
	var group := func(it): return 2 if p.owns(it["id"]) else (0 if L.misfit(app, it) == "" else 1)
	for i in range(1, up.size()):
		var ga: int = group.call(up[i - 1])
		var gb: int = group.call(up[i])
		assert_true(ga < gb or (ga == gb and L.price(up[i - 1]) <= L.price(up[i])), "eerst te koop, dan niet passend, dan al van jou; per groep op prijs")
	assert_eq(L.pick(Items.ITEMS, {"dept": "all", "down": true}, p, app)[0]["id"], "glasses_reading")
	var mine := L.pick(Items.ITEMS, {"dept": "all", "mine": true}, p, app)
	assert_true(mine.all(func(it): return p.owns(it["id"])))
	assert_eq(mine.size(), up.filter(func(it): return p.owns(it["id"])).size())
	for it in L.pick(Items.ITEMS, {"dept": "clothing", "fits": true}, p, app):
		assert_true(it["fit"] != "m", "herenkleding past niet: " + it["id"])
	assert_true(L.pick(Items.ITEMS, {"dept": "practice"}, p, app).all(func(it): return it["kind"] == "trick" and p.owns(it["id"])))
	_end()

func test_passen_per_personage() -> void:
	var gown := Items.by_id("outfit_f_gown")
	var tux := Items.by_id("outfit_m_tux")
	var glasses := Items.by_id("glasses_reading")
	var f = _faced(0)
	assert_eq(L.misfit(f, gown), "")
	assert_eq(L.misfit(f, tux), "cut")
	assert_true(not L.apply(f, tux), "past niet, dus niets veranderd")
	var blazer := Items.by_id("outfit_f_blazer")
	assert_true(L.apply(f, blazer) and L.wears(f, blazer) and not L.wears(f, gown))
	assert_true(not L.can_remove(blazer))
	var rb = App.presets()[1]
	assert_eq(L.misfit(rb, tux), "face", "Rocketbox-personage heeft zijn eigen kleding")
	assert_eq(L.misfit(rb, glasses), "")
	assert_true(L.apply(rb, glasses) and L.wears(rb, glasses))
	assert_true(L.remove(rb, glasses) and not L.wears(rb, glasses))
	var pat := {"id": "x", "kind": "pattern", "data": {"pattern": 1}}
	assert_eq(L.misfit(f, pat), "")
	assert_true(L.apply(f, pat))
	assert_eq(Cat.unpack(f.face)["pattern"], 1)
	assert_true(not L.apply(f, {"id": "x", "kind": "pattern", "data": {"pattern": 999}}), "buiten bereik")
	assert_eq(Cat.unpack(f.face)["pattern"], 1)

func test_getallen() -> void:
	assert_eq(L.num(0), "0")
	assert_eq(L.num(999), "999")
	assert_eq(L.num(1000), "1,000")
	assert_eq(L.num(1234567), "1,234,567")

func test_wiel_ruilt_plekken() -> void:
	_begin()
	var p = Profile.current()
	assert_true(L.put_on_wheel(p, 2, "emote_nod"))
	assert_eq(p.loadout()[2], "emote_nod")
	assert_eq(p.loadout()[0], "emote_applaud", "de twee wisselen van plek")
	assert_eq(p.loadout().count("emote_nod"), 1)
	assert_true(not L.put_on_wheel(p, 99, "emote_nod"))
	assert_true(not L.put_on_wheel(p, 0, "bestaat_niet"))
	assert_eq(p.loadout()[0], "emote_applaud")
	_end()

# ------------------------------------------------------------------ scherm

func test_passen_wordt_nooit_bewaard() -> void:
	_begin(_faced(0))
	_priced({"glasses_reading": 400, "outfit_f_blazer": 400})
	var before := _avatar_file()
	assert_true(before != "")
	_open()
	s.select("glasses_reading")
	assert_true(L.wears(s.trying, Items.by_id("glasses_reading")), "meteen gepast")
	assert_eq(s.stage.view, "face")
	s.select("outfit_f_blazer")
	assert_eq(s.stage.view, "figure")
	assert_true(L.wears(s.trying, Items.by_id("glasses_reading")), "bril blijft op bij de volgende")
	assert_true(not s.wear("outfit_f_blazer"), "niet van mij, dus niet te dragen")
	assert_true(s._fit_strip.visible)
	s.select("emote_nod")
	assert_true(s.stage.seated, "gebaar aan tafel")
	s.close()
	assert_eq(_avatar_file(), before, "bestand precies zoals het was")
	s.open()
	assert_eq(s.trying.key(), s.saved.key())
	s.select("glasses_reading")
	s.undo_fitting()
	assert_eq(s.trying.key(), s.saved.key(), "terug naar het eigen uiterlijk")
	_end()

func test_zonder_personage_bestand_komt_er_geen() -> void:
	_begin()
	_open()
	s.select("glasses_reading")
	s.close()
	assert_true(not FileAccess.file_exists(_files[1]))
	_end()

func test_kopen_en_dragen_met_toetsen() -> void:
	_begin(_faced(0))
	_priced({"glasses_reading": 400, "outfit_f_blazer": 50})
	_open()
	s.select("outfit_f_blazer")
	s.select("glasses_reading")
	s.key(KEY_ENTER)
	assert_eq(s.dialog.mode, "confirm")
	assert_eq(s.profile.balance(), 500, "nog niets betaald")
	s.key(KEY_LEFT)
	assert_eq(s.selected, "glasses_reading", "pijlen doen niets achter het venster")
	s.key(KEY_ESCAPE)
	assert_true(not s.dialog.visible and not s.profile.owns("glasses_reading"), "Esc koopt niet")
	s.key(KEY_ENTER)
	s.key(KEY_ENTER, true)
	assert_true(not s.profile.owns("glasses_reading"), "vastgehouden Enter koopt niet")
	s.key(KEY_ENTER)
	assert_eq(s.dialog.mode, "bought")
	assert_eq(s.profile.balance(), 100)
	assert_eq(s._balance.text, "100")
	s.key(KEY_ENTER)
	var now = AvatarStore.load_current()
	assert_true(L.wears(now, Items.by_id("glasses_reading")), "gekocht en meteen gedragen")
	assert_true(L.wears(now, Items.by_id("outfit_f_gown")), "de gepaste outfit is niet meebewaard")
	assert_true(L.wears(s.trying, Items.by_id("outfit_f_blazer")), "maar zit nog wel aan op het scherm")
	assert_true(s.wear("glasses_reading", false))
	assert_true(not L.wears(AvatarStore.load_current(), Items.by_id("glasses_reading")))
	assert_true(not s.wear("outfit_f_gown", false), "een outfit kan niet uit")
	_end()

func test_te_duur() -> void:
	_begin()
	_priced({"glasses_reading": 1250})
	_open()
	s.select("glasses_reading")
	s.key(KEY_ENTER)
	assert_true(not s.dialog.visible)
	assert_eq(s.need_text("glasses_reading"), "You need 750 more Laurels.")
	assert_eq(s.buy("glasses_reading"), Profile.TOO_EXPENSIVE)
	assert_eq(s.buy("bestaat_niet"), Profile.UNKNOWN)
	assert_eq(s.profile.balance(), 500)
	_end()

func test_truc_op_het_wiel() -> void:
	_begin()
	_priced({"trick_knuckles": 150})
	_open()
	s.profile.set_loadout(4, "")
	s.select("trick_knuckles")
	s.key(KEY_ENTER)
	s.key(KEY_ENTER)
	s.key(KEY_ENTER)
	assert_eq(s.dialog.mode, "wheel")
	assert_eq(s.dialog.place, 4, "eerste lege plek staat klaar")
	s.key(KEY_8)
	assert_eq(s.profile.loadout()[7], "trick_knuckles")
	assert_true(not s.dialog.visible)
	_end()

func test_oefenen_telt_pas_na_afloop_en_tot_de_daglimiet() -> void:
	_begin()
	_open()
	s.select("trick_knuckles")
	_run(7.0)
	assert_eq(s.profile.uses("trick_knuckles"), 0, "kijken telt niet")
	s.practise()
	_run(2.0)
	s.select("emote_nod")
	_run(4.0)
	assert_eq(s.profile.uses("trick_knuckles"), 0, "afgebroken telt niet")
	s.select("trick_knuckles")
	for i in 12:
		s.practise()
		assert_eq(s.practising, "trick_knuckles")
		_run(7.0)
		assert_eq(s.practising, "")
	assert_eq(s.profile.uses("trick_knuckles"), 10, "niet meer dan tien per dag")
	var p := L.practice(s.profile, "trick_knuckles")
	assert_eq([p["level"], p["from"], p["next"], p["today"], p["per_day"]], [2, 10, 40, 10, 10])
	_end()

func test_toetsen_lopen_door_het_schap() -> void:
	_begin()
	_open()
	s.key(KEY_RIGHT)
	assert_eq(s.selected, s.cards[0].item["id"])
	var cols: int = s._grid.columns
	s.key(KEY_DOWN)
	assert_eq(s.selected, s.cards[cols].item["id"], "pijl omlaag: één rij verder in het schap")
	s.key(KEY_LEFT)
	s.key(KEY_UP)
	assert_eq(s.selected, s.cards[cols - 1].item["id"], "boven de eerste rij is niets")
	s.key(KEY_END)
	s.key(KEY_RIGHT)
	assert_eq(s.selected, s.cards.back().item["id"])
	s.key(KEY_PAGEDOWN)
	assert_eq(s.opts["dept"], "clothing")
	s.key(KEY_PAGEUP)
	s.key(KEY_PAGEUP)
	assert_eq(s.opts["dept"], "practice")
	var gone := [false]
	s.back.connect(func(): gone[0] = true)
	s.key(KEY_ESCAPE)
	assert_true(gone[0])
	_end()

func test_onbekend_item_en_onbekend_gebaar() -> void:
	_begin()
	var ghost: Dictionary = Items.by_id("emote_nod").duplicate(true)
	ghost["data"] = {"emote": "bestaat_niet"}
	_set_items(_was_items.filter(func(it): return it["id"] != "emote_nod") + [ghost, {"id": "kaal", "n": 9, "kind": "theepot"}])
	_open()
	s.select("")
	s.select("bestaat_niet")
	assert_eq(s.selected, "")
	for id in ["emote_nod", "kaal"]:
		s.select(id)
		assert_eq(s.selected, id)
		s.key(KEY_SPACE)
		s.practise()
		_run(1.0)
		assert_eq(s.practising, "")
	s.demo(99)
	s.stage.show_look(s.trying, "geen_camera")
	assert_eq(s.stage.view, "figure")
	s.dialog.confirm("bestaat_niet")
	s.dialog.wheel("bestaat_niet")
	assert_true(not s.dialog.visible)
	_end()

func test_plekken_voor_andere_panelen() -> void:
	_begin()
	_open()
	assert_eq(s.goals_slot().name, &"GoalsSlot")
	assert_eq(s.wheel_slot().name, &"WheelSlot")
	assert_true(not s._tabs["goals"].visible, "lege plek: geen tab")
	s.show_page("goals")
	assert_eq(s.page, "shop")
	var p := Label.new()
	s.goals_slot().add_child(p)
	assert_true(s._tabs["goals"].visible and not s._tabs["wheel"].visible)
	s.show_page("goals")
	assert_true(p.is_visible_in_tree() and not s._shop.visible)
	s.key(KEY_ESCAPE)
	assert_eq(s.page, "shop")
	_end()

func test_sluiten_ruimt_op() -> void:
	_begin()
	_open()
	assert_true(s.get_viewport().disable_3d)
	s.visible = false
	assert_true(s.profile == null and s.stage.actor == null)
	assert_true(not s.get_viewport().disable_3d, "menu-achtergrond weer aan")
	s.visible = true
	s.open()
	assert_true(s.stage.actor != null)
	_end()

func test_slepen_en_zoomen() -> void:
	_begin()
	_open()
	_run(1.0)
	var yaw: float = s.stage.yaw
	var b := InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_LEFT
	b.pressed = true
	s.stage._gui_input(b)
	var m := InputEventMouseMotion.new()
	m.relative = Vector2(60, 0)
	s.stage._gui_input(m)
	assert_true(not is_equal_approx(s.stage.yaw, yaw), "slepen draait")
	b.pressed = false
	s.stage._gui_input(b)
	yaw = s.stage.yaw
	s.stage._gui_input(m)
	assert_eq(s.stage.yaw, yaw, "losgelaten draait niet meer")
	b.button_index = MOUSE_BUTTON_WHEEL_UP
	b.pressed = true
	for i in 60:
		s.stage._gui_input(b)
	assert_true(s.stage.zoom < 0.5 and s.stage.zoom > 0.2, "inzoomen heeft een grens")
	_end()

## Elk stuk dat je draagt of neerlegt heeft een plaatje op zijn kaart, en elke beweging bestaat. Niets daarvan gaat naar schijf.
func test_elk_item_heeft_een_plaatje() -> void:
	_begin()
	var T = load("res://scenes/store_thumbs.gd")
	var t = T.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(t)
	t.open(_faced(0))
	t._build_vitrine()
	for it in Items.ITEMS:
		if L.is_move(it):
			assert_true(L.emote_of(it) >= 0 and T.Stage.VIEWS.has(T._view(it)), it["id"])
			continue
		if it["kind"] in ["outfit", "pattern"] and not T.Head.available():
			continue
		var n: Node3D = t._make(it)
		assert_true(n != null and not n.find_children("*", "MeshInstance3D", true, false).is_empty(), it["id"])
		if n != null:
			n.free()
	t.close()
	t.free()
	var src := FileAccess.get_file_as_string("res://scenes/store_thumbs.gd")
	for w in ["save_", "FileAccess", "ResourceSaver", "store_buffer"]:
		assert_true(not src.contains(w), "plaatjes blijven in het geheugen: " + w)
	_end()
