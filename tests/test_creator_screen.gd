extends "case_base.gd"
## Het avatarscherm met de secties van de character creator: Undo, dubbelklik, herstellen per sectie, en passen zonder te
## kunnen opslaan wat niet van de speler is.

const NEEDS_TREE := true     # zie run_tests.gd
const Screen = preload("res://scenes/avatar_screen.gd")
const Random = preload("res://game/avatar/creator_random.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
const Items = preload("res://game/store/item_catalog.gd")
const Profile = preload("res://game/store/profile.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const App = preload("res://game/avatar/avatar_appearance.gd")

const EXTRA := [
	{"id": "t_watch", "n": 195, "kind": "watch", "name": "T watch", "desc": "T", "price": 150, "tier": "classic", "fit": "", "data": {}},
	{"id": "t_brooch", "n": 196, "kind": "brooch", "name": "T brooch", "desc": "T", "price": 200, "tier": "classic", "fit": "f", "data": {}},
]
var _files := {"VT_PROFILE_FILE": "user://t_screen_profile.cfg", "VT_AVATAR_FILE": "user://t_screen_avatar.cfg"}
var _env := {}
var s

func _begin(face := []) -> void:
	for k in _files:
		_env[k] = OS.get_environment(k)
		OS.set_environment(k, ProjectSettings.globalize_path(_files[k]))
	_wipe()
	Items.ITEMS = Items.ITEMS + EXTRA
	Items._index()
	Profile.use(null)
	AvatarStore.override = null
	var a = App.preset_for_model(6)
	a.face = face
	AvatarStore.save(a)
	s = Screen.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(s)
	s.open(Screen.MODE_CREATOR)

func _end() -> void:
	s.free()
	_wipe()
	for k in _env:
		OS.set_environment(k, _env[k])
	Items.ITEMS = Items.ITEMS.filter(func(i): return not EXTRA.has(i))
	Items._ids.clear()
	Items._ns.clear()
	Profile.use(null)
	AvatarStore.override = null

func _wipe() -> void:
	for f in _files.values():
		for e in ["", ".bak", ".tmp", ".broken"]:
			if FileAccess.file_exists(f + e):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(f + e))

func test_passen_mag_opslaan_pas_als_het_van_jou_is() -> void:
	_begin()
	var before: String = AvatarStore.load_current().key()
	s._on_item("watch", Items.by_id("t_watch"))
	assert_eq(s.current.extra("watch"), 195, "gepast")
	assert_eq(s._missing(), ["t_watch"])
	assert_true(s._need.visible and s._need_text.text.contains("T watch") and s._need_text.text.contains("150"), "melding noemt het item en de prijs")
	s._save()
	assert_eq(AvatarStore.load_current().key(), before, "niet opgeslagen")
	assert_eq(Profile.current().buy("t_watch"), OK)
	assert_eq(s._need.visible, false, "na de koop is de melding weg")
	s._save()
	assert_eq(AvatarStore.load_current().extra("watch"), 195, "nu wel")
	s._on_item("brooch", Items.by_id("t_brooch"))
	s.take_off()
	assert_eq(s.current.extra("brooch"), 0, "afgedaan")
	assert_eq(s.current.extra("watch"), 195, "eigen horloge blijft om")
	s._undo_last()
	assert_eq(s.current.extra("brooch"), 196, "Undo na afdoen")
	_end()

func _double_click(slider: HSlider) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.double_click = true
	slider.gui_input.emit(ev)

func test_schuif_dubbelklik_en_undo() -> void:
	if not Builder.creator_available():
		assert_true(true, "geen MetaHuman-bestanden: overgeslagen")
		return
	_begin(Cat.default_face(0))
	var p = s._panel
	var start: Array = s.current.face.duplicate()
	for k in Cat.SHAPE_KEYS + Cat.BODY_KEYS + ["age", "freckles", "shadow", "liner", "lip_gloss", "blush", "highlight", "build"]:
		assert_true(p._sliders.has(k), "schuif " + k)
	for k in ["eye_color2", "mark", "mark_place", "shadow_color", "lip_color", "nails", "highlight_color", "brow_color", "beard_color"]:
		assert_true(p._groups.has(k), "keuze " + k)
	var sl: HSlider = p._sliders["nose_width"]
	sl.value = 90
	assert_eq(Cat.unpack(s.current.face)["nose_width"], 90)
	_double_click(sl)
	assert_eq(Cat.unpack(s.current.face)["nose_width"], 50, "neutraal")
	assert_eq(s._undo.size(), 1, "klik en dubbelklik zijn een stap")
	s._undo_last()
	assert_eq(s.current.face, start)
	p._sliders["build"].value = 99
	_double_click(p._sliders["build"])
	assert_eq(Cat.unpack(s.current.face)["build"], Cat.DEFAULT_BUILD["f"])
	_end()

func test_herstellen_en_willekeurig_per_sectie() -> void:
	if not Builder.creator_available():
		assert_true(true, "geen MetaHuman-bestanden: overgeslagen")
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var first := Cat.unpack(Cat.random_face(rng))
	first["outfit"] = 1                  # van het huis: die heeft iedereen
	_begin(Cat.pack(first))
	var p = s._panel
	var saved: Array = s.current.face.duplicate()
	for sec in ["face", "skin", "makeup", "hair", "body", "outfit"]:
		p.show_section(sec)
		p.random_section()
		assert_true(Cat.clean(s.current.face) == s.current.face, "geldig")
		assert_eq(s._missing(), [], "alleen wat van de speler is")
		p.reset_section()
		if s.current.face != saved:          # willekeurig gaf toevallig hetzelfde: dan ging herstellen naar de beginstand
			s._undo_last()
		assert_eq(s.current.face, saved, sec + " hersteld")
	p.show_section("face")
	p.reset_section()
	assert_eq(Cat.unpack(s.current.face)["jaw_width"], 50, "nogmaals: beginstand")
	s._reset()
	for k in 12:
		s._randomize()
		assert_eq(s._missing(), [], "Random draagt alleen eigen spullen")
	_end()

## Random en "Randomize this section" kiezen uit alles wat van de speler is, en uit niets anders.
func test_random_kiest_uit_eigen_kleding() -> void:
	if not Builder.creator_available():
		assert_true(true, "geen MetaHuman-bestanden: overgeslagen")
		return
	for own in [[], ["outfit_f_cocktail", "outfit_m_linen", "pattern_check"]]:
		_begin(Cat.default_face(0))
		var p = Profile.current()
		p.earn(99999, "test")
		for id in own:
			assert_eq(p.buy(id), OK, id)
		var seen := {}
		var rng := RandomNumberGenerator.new()
		rng.seed = 4
		for k in 160:
			var look = s.current.duplicate_app()
			look.face = Cat.random_face(rng)
			s.random_outfit(look, rng)
			for id in Items.worn(look):
				if Items.by_id(id)["kind"] in ["outfit", "pattern"]:
					seen[id] = true
					assert_true(p.owns(id), id + " is van de speler")
			assert_true(Cat.unpack(look.face)["outfit"] > 0, "altijd aangekleed")
		var want: Array = ["outfit_m_tux", "outfit_m_blazer", "outfit_f_gown", "outfit_f_blazer"] + own
		want.sort()
		var got: Array = seen.keys()
		got.sort()
		assert_eq(got, want, "alles wat van de speler is komt langs")
		s._panel.show_section("outfit")
		for k in 20:
			s._panel.random_section()
			assert_eq(s._missing(), [], "sectie: alleen eigen kleding")
		for k in 8:
			s._randomize()
			assert_eq(s._missing(), [], "Random: alleen eigen kleding")
		_end()
