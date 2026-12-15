extends "case_base.gd"
## Samenhang tussen de storepakketten: dagdoelen en wielbewerker in het storescherm, en een beweging telt precies een keer,
## in de store en aan tafel (lokaal en LAN).

const NEEDS_TREE := true

const Profile = preload("res://game/store/profile.gd")
const Items = preload("res://game/store/item_catalog.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const Roster = preload("res://game/store/roster.gd")
const Screen = preload("res://scenes/store_screen.gd")
const Pages = preload("res://scenes/store_pages.gd")
const TableController = preload("res://game/table_controller.gd")
const NetTableController = preload("res://game/net_table_controller.gd")

class CountingClient extends Node:
	var sent: Array = []
	var ok := true
	func send_emote(e: int, lv := 1) -> bool:
		if ok:
			sent.append([e, lv])
		return ok

const ENV := ["VT_PROFILE_FILE", "VT_AVATAR_FILE"]
var _files := [ProjectSettings.globalize_path("user://test_samen_profile.cfg"), ProjectSettings.globalize_path("user://test_samen_avatar.cfg")]
var _was_env := []
var _was_override = AvatarStore.override
var s

func _begin() -> void:
	_wipe()
	for i in 2:
		_was_env.append(OS.get_environment(ENV[i]))
		OS.set_environment(ENV[i], _files[i])
	AvatarStore.override = null
	Profile.use(null)

func _end() -> void:
	if s != null:
		s.free()
		s = null
	for i in 2:
		OS.set_environment(ENV[i], _was_env[i])
	AvatarStore.override = _was_override
	Profile.use(null)
	_wipe()

func _wipe() -> void:
	for f in _files:
		for e in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(f + e):
				DirAccess.remove_absolute(f + e)

func _open() -> void:
	s = Screen.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(s)
	Pages.attach(s)
	s.open()

func _run(secs: float) -> void:
	for i in int(secs / 0.05):
		s.stage._process(0.05)
		s._process(0.05)

func test_tabs_met_dagdoelen_en_wiel() -> void:
	_begin()
	_open()
	assert_true(s._tabs["goals"].visible and s._tabs["wheel"].visible)
	s.show_page("goals")
	var page = s.goals_slot().get_child(0)
	assert_true(page.panel.is_visible_in_tree() and not s._shop.visible)
	assert_true(s.stage.free_area.position.x > page.panel_w, "het personage staat naast het paneel")
	s.show_page("wheel")
	assert_eq(s.stage.view, "emote")
	s.key(KEY_ESCAPE)
	assert_eq(s.page, "shop")
	assert_eq(s.stage.view, "figure")
	_end()

func test_gekochte_emote_naar_het_wiel() -> void:
	_begin()
	_open()
	var p = Profile.current()
	p.earn(5000, "test")
	assert_eq(s.buy("emote_wave"), OK)
	s.show_page("wheel")
	var ed = s.wheel_slot().get_child(0).panel.get_child(0)
	assert_true(ed.owned(["emote"]).has("emote_wave"))
	ed.pick(6)
	ed.assign("emote_wave")
	assert_eq(p.loadout()[6], "emote_wave")
	assert_true(s.stage.playing(), "de beweging is op het personage te zien")
	_run(6.0)
	assert_eq(p.uses("emote_wave"), 0, "kijken in de bewerker is geen oefening")
	_end()

func test_oefenen_telt_een_keer() -> void:
	_begin()
	_open()
	var p = Profile.current()
	s.select("trick_knuckles")
	_run(8.0)
	assert_eq(p.uses("trick_knuckles"), 0, "alleen bekeken")
	s.practise()
	_run(8.0)
	assert_eq(p.uses("trick_knuckles"), 1)
	assert_eq(p.practised_today("trick_knuckles"), 1)
	s.practise()
	_run(1.0)
	s.show_page("wheel")                   # halverwege weg: telt niet
	_run(8.0)
	assert_eq(p.uses("trick_knuckles"), 1)
	p._practice_day = "2000-01-01"
	assert_eq(p.practised_today("trick_knuckles"), 0, "nieuwe dag")
	_end()

func test_aan_tafel_telt_een_keer() -> void:
	_begin()
	var p = Profile.current()
	var shown: Array = []
	var c := TableController.new()
	c.emote_played.connect(func(seat, e, lv): shown.append([seat, e, lv]))
	c.human_emote(Social.CHIP_TRICK)
	c.human_emote(Social.CHIP_TRICK)       # meteen erachteraan: genegeerd
	assert_eq(shown.size(), 1)
	assert_eq(p.uses("trick_knuckles"), 1)
	c.human_emote(Social.emote_index("wave"))
	assert_eq(p.uses("emote_wave"), 0, "niet van de speler")
	c.free()
	_end()

func test_lan_telt_een_keer() -> void:
	_begin()
	var p = Profile.current()
	var shown: Array = []
	var cl := CountingClient.new()
	var c := NetTableController.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(cl)
	c.client = cl
	c.emote_played.connect(func(seat, e, lv): shown.append([seat, e, lv]))
	cl.add_child(c)
	c.human_emote(Social.CHIP_TRICK)
	assert_eq(cl.sent, [[Social.CHIP_TRICK, 1]])
	assert_eq(p.uses("trick_knuckles"), 1)
	cl.ok = false                          # te snel achter elkaar: niet verstuurd, dus ook niet geteld
	c.human_emote(Social.CHIP_TRICK)
	assert_eq(p.uses("trick_knuckles"), 1)
	cl.free()
	_end()

func test_dragen_geldt_voor_het_actieve_personage() -> void:
	_begin()
	var was := OS.get_environment("VT_ROSTER_FILE")
	var file := ProjectSettings.globalize_path("user://test_samen_roster.cfg")
	OS.set_environment("VT_ROSTER_FILE", file)
	Roster.use(null)
	var r = Roster.current()
	var first: String = r.active_id()
	var app = AvatarStore.load_current()
	app.set_extra("glasses", 0)
	AvatarStore.save(app)
	var second: String = r.create()
	_open()
	assert_eq(s.saved.key(), r.look(second).key(), "de store toont het actieve personage")
	var laurels: int = Profile.current().balance()
	assert_true(s.wear("glasses_reading"))
	assert_true(r.look(second).extra("glasses") > 0, "bewaard bij het actieve personage")
	assert_eq(r.look(first).extra("glasses"), 0, "het andere personage verandert niet")
	assert_eq([r.chips(first), r.chips(second), Profile.current().balance()], [1000, 1000, laurels], "fiches en Laurels staan los van elkaar")
	Profile.current().buy("emote_wave")
	assert_eq(r.chips(second), 1000, "kopen kost geen fiches")
	s.close()
	r.select(first)
	s.open()
	assert_eq(s.saved.key(), r.look(first).key(), "na wisselen het andere personage")
	s.free()
	s = null
	Roster.use(null)
	OS.set_environment("VT_ROSTER_FILE", was)
	for e in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(file + e):
			DirAccess.remove_absolute(file + e)
	_end()

func test_avatarscherm_volgt_het_wiel() -> void:
	_begin()
	var scr = load("res://scenes/avatar_screen.gd").new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scr)
	scr.open(scr.MODE_CREATOR)
	var names := func(): return scr._moves_box.get_children().map(func(b): return b.text)
	assert_eq(names.call().size(), 5, "het standaardwiel")
	var p = Profile.current()
	p.earn(5000, "test")
	p.buy("emote_wave")
	p.set_loadout(6, "emote_wave")
	assert_true(names.call().has("Wave"))
	p.buy("trick_spin")
	p.set_loadout(7, "trick_spin")
	assert_eq(names.call().size(), 6, "een truc op het vilt staat er niet bij")
	scr._moves_box.get_child(5).pressed.emit()
	assert_eq(p.uses("emote_wave"), 0, "uitproberen telt niet")
	scr.free()
	_end()

# ------------------------------------------------------------------ accessoires in creator, store en emotes

const App = preload("res://game/avatar/avatar_appearance.gd")
const Wear = preload("res://game/avatar/wear/wear.gd")
const Logic = preload("res://scenes/store_logic.gd")

## De hoed uit de store gaat bij "Tip of the hat" echt mee in de hand, en zit daarna weer recht.
func test_groeten_met_de_hoed_uit_de_store() -> void:
	var SocialEmotes = load("res://game/avatar/emotes/social.gd")
	var a = App.new()
	a.set_extra("hat", Items.by_id("hat_fedora")["n"])
	var act = load("res://game/avatar/avatar_actor.gd").new()
	(Engine.get_main_loop() as SceneTree).root.add_child(act)
	act.setup(load("res://game/avatar/creator_avatar_builder.gd").new().build(a), true, 7)
	var hat: Node3D = SocialEmotes.hat_of(act)
	assert_true(hat != null, "de hoed is te vinden")
	if hat != null:
		var head: Vector3 = act.rig.head_holder.global_position
		var mid: Vector3 = hat.global_transform * (hat as MeshInstance3D).get_aabb().get_center()
		assert_true(mid.y > head.y and mid.distance_to(head) < 0.25, "en zit op het hoofd (%.2f m)" % mid.distance_to(head))
	act.free()

func test_hand_in_beeld_hoort_bij_de_plek() -> void:
	_begin()
	var scr = load("res://scenes/avatar_screen.gd").new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scr)
	scr.open(scr.MODE_CREATOR)
	for q in [["watch_steel", "L"], ["ring_band", "R"], ["bracelet_bangle", "R"], ["watch_gold", "L"]]:
		var it := Items.by_id(q[0])
		scr._on_item(it["kind"], it)
		assert_eq(scr._hand_side, q[1], q[0])
		assert_eq(scr._hand_up, true)
		assert_eq(signf(scr._hand_at().x), -1.0 if q[1] == "L" else 1.0, "camera aan de goede kant")
	var frame: int = scr._frame
	scr._on_item("card_guard", Items.by_id("guard_coin"))
	assert_eq(scr._frame, frame, "een kaartbeschermer is hier niet te zien: camera blijft")
	scr.free()
	_end()

## Slepen aan een schuif: de accessoires houden hun vorige passing, en worden aangemeten als de schuif stilstaat of los is.
func test_schuif_meet_accessoires_pas_aan_het_eind() -> void:
	var Cat = load("res://game/avatar/creator_catalog.gd")
	if not load("res://game/avatar/creator_avatar_builder.gd").creator_available():
		assert_true(true, "geen MetaHuman-bestanden: overgeslagen")
		return
	_begin()
	var scr = load("res://scenes/avatar_screen.gd").new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scr)
	scr.open(scr.MODE_CREATOR)
	scr.current.face = Cat.default_face(3)
	for id in ["hat_fedora", "shades_pilot", "watch_gold"]:
		scr.current.set_extra(Items.by_id(id)["kind"], Items.by_id(id)["n"])
	scr._rebuild_actor()
	var made: Dictionary = scr._actor.avatar.get_meta("wear_made")
	for v in [60, 75, 90]:
		var f: Dictionary = Cat.unpack(scr.current.face)
		f["face_width"] = v
		scr.current.face = Cat.pack(f)
		scr._on_face_edited(true)
		scr._next_build = 0
		scr._rebuild_actor(scr._live)
		assert_true(scr._actor.avatar.get_meta("wear_made") == made and scr._old_fit, "tijdens het slepen de vorige passing")
		assert_true(scr._actor.avatar.find_child("WearHat", true, false) != null and scr._actor.avatar.find_child("Wear", true, false) != null, "alles blijft op")
	scr._still_at = 0
	scr._process(0.02)
	assert_true(scr._actor.avatar.get_meta("wear_made")["mesh"] != made["mesh"] and not scr._old_fit, "stil: opnieuw aangemeten")
	scr.free()
	_end()

func test_melding_als_het_niet_te_zien_is() -> void:
	var b = load("res://game/avatar/creator_avatar_builder.gd").new()
	for m in 10:
		var root: Node3D = b.build(App.preset_for_model(m))
		for slot in ["earrings", "necklace"]:
			var look := "pearl_stud" if slot == "earrings" else "pearls"
			var mi = Wear.put(root, {slot: look})
			assert_eq(Wear.fits(root, slot), mi != null, "model %d %s: melding klopt met wat er hangt" % [m, slot])
			if mi != null:
				mi.free()
		root.free()
	for slot in ["earrings", "necklace"]:
		assert_true(Logic.unseen_text(slot) != "", slot)

## Open linnen kraag laat een ketting zien, het driedelige pak met das niet.
func test_ketting_alleen_bij_open_kraag() -> void:
	var Cat = load("res://game/avatar/creator_catalog.gd")
	var B = load("res://game/avatar/creator_avatar_builder.gd")
	if not B.creator_available():
		assert_true(true, "geen MetaHuman-bestanden: overgeslagen")
		return
	for q in [["m_linen", true], ["m_three", false]]:
		var a = App.new()
		var f: Dictionary = Cat.unpack(Cat.default_face(3))
		for i in Cat.OUTFITS["m"].size():
			if Cat.OUTFITS["m"][i]["id"] == q[0]:
				f["outfit"] = i + 1
		a.face = Cat.pack(f)
		var root: Node3D = B.new().build(a)
		assert_eq(root.get_meta("outfit", ""), q[0])
		assert_eq(Wear.fits(root, "necklace"), q[1], q[0])
		root.free()

# ------------------------------------------------------------------ opslaan na een hand, buiten de hoofddraad

const DiskWork = preload("res://game/store/disk_work.gd")

func test_laurels_van_een_hand_in_een_keer_op_schijf() -> void:
	_begin()
	var p = Profile.new(_files[0])
	p.save()
	var seen := []
	p.changed.connect(func(): seen.append(FileAccess.get_file_as_string(_files[0]).contains("balance=%d" % p.balance())))
	for k in 30:
		p.together(func():
			p.earn(3, "hand")
			p.set_stats({"lt_hands": k + 1})
			p.earn(4, "goal"))
	assert_eq(p.balance(), Profile.START_BALANCE + 210)
	var q = Profile.new(_files[0])          # leest pas als het schrijven klaar is
	assert_eq(q.balance(), p.balance(), "alles staat op schijf")
	assert_eq(q.stat("lt_hands", 0), 30)
	p.together(func(): p.earn(1, "hand"))
	p.buy("emote_wave")                      # meteen erna gewoon opslaan: de oudere opdracht komt er niet overheen
	DiskWork.settle()
	q = Profile.new(_files[0])
	assert_eq(q.balance(), p.balance())
	assert_true(q.owns("emote_wave"))
	_end()

func test_stand_na_een_hand_en_meteen_weg() -> void:
	_begin()
	var f := ProjectSettings.globalize_path("user://test_samen_roster.cfg")
	var r = Roster.new(f)
	var id: String = r.active_id()
	for k in 12:
		assert_eq(r.table_open(id, "t%d" % k, 100), 100)
		r.table_later(id, "t%d" % k, 60)
		r.table_later(id, "t%d" % k, 150)
		assert_eq(r.at_table(id), 150, "in het geheugen meteen goed")
		if k % 2 == 0:
			r.table_close(id, "t%d" % k)           # laatste stand: die van de hand die nog werd geschreven
		else:
			r.table_close(id, "t%d" % k, 50)
	assert_eq(r.chips(id), Roster.START_CHIPS + 6 * 50 - 6 * 50)
	assert_eq(Roster.new(f).chips(id), r.chips(id), "zelfde op schijf")
	assert_eq(Roster.new(f)._find(id)["hands"], 24, "elke hand geteld")
	for e in ["", ".bak"]:
		DirAccess.remove_absolute(f + e)
	_end()

# ------------------------------------------------------------------ acht botten per punt

## Kleding met acht botten: lengte en schouders verschuiven elk punt naar zijn weging, en sieraden op die stof wegen samen 1.
func test_acht_botten_met_schuiven_en_accessoires() -> void:
	var Cat = load("res://game/avatar/creator_catalog.gd")
	var B = load("res://game/avatar/creator_avatar_builder.gd")
	var Body = load("res://game/avatar/creator_body.gd")
	var Head = load("res://game/avatar/creator_head.gd")
	if not B.creator_available():
		assert_true(true, "geen MetaHuman-bestanden: overgeslagen")
		return
	var d: Dictionary = Head.data("body_m")
	var seen := false
	for id in ["m_tux", "m_blazer"]:
		for u in Head.data("outfit_" + id)["surf"]:
			var n: int = u["pos"][1].size()
			var per: int = u["bones"].size() / n
			seen = seen or per == 8
			var f: Dictionary = Cat.unpack(Cat.default_face(3))
			f["shoulders"] = 100
			var st: Dictionary = Body._stature(f, d, Body.build_mix(int(f["build"])))
			var p: PackedVector3Array = u["pos"][1]
			var q: PackedVector3Array = Body._restate(p, u["bones"], u["weights"], st)
			assert_eq(u["weights"].size(), n * per)
			var most := 0.0
			for i in range(0, n, 7):
				var sum := 0.0
				var arm := 0.0
				for j in per:
					sum += u["weights"][i * per + j]
					arm += u["weights"][i * per + j] * absf(st["arm"][u["bones"][i * per + j]])
				assert_true(absf(sum - 1.0) < 0.02, "%s punt %d weegt %.3f" % [id, i, sum])
				var dx := absf(q[i].x - p[i].x)
				most = maxf(most, dx)
				if arm > 0.99:
					assert_true(absf(dx - Body.SHOULDER) < 0.0006, "%s: mouw schuift helemaal mee (%.4f)" % [id, dx])
				assert_true(dx <= Body.SHOULDER + 0.0006, "nooit verder dan de schouder")
			assert_true(u["bones"].size() == n * per and most >= 0.0)
	assert_true(seen, "kleding met acht botten gevonden")
	for id in [["necklace", "necklace_riviere"], ["brooch", "brooch_star"], ["bracelet", "bracelet_tennis"], ["watch", "watch_gold"]]:
		var a = App.new()
		var f: Dictionary = Cat.unpack(Cat.default_face(0))
		f["shoulders"] = 100
		f["height"] = 0
		a.face = Cat.pack(f)
		a.set_extra(id[0], Items.by_id(id[1])["n"])
		var root: Node3D = B.new().build(a)
		var mi: MeshInstance3D = root.get_meta("rig").skel.get_node_or_null("Wear")
		assert_true(mi != null, id[1])
		if mi != null:
			var we: PackedFloat32Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS]
			var off := 0.0
			for i in range(0, we.size(), 4):
				off = maxf(off, absf(we[i] + we[i + 1] + we[i + 2] + we[i + 3] - 1.0))
			assert_true(off < 0.01, "%s: gewichten samen 1 (afwijking %.3f)" % [id[1], off])
		root.free()
