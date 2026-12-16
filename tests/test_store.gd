extends "case_base.gd"
## Store en profiel: de itemlijst klopt, Laurels en bezit worden goed bewaard (ook na een kapot bestand), accessoires en het
## niveau van een emote gaan veilig over LAN, en personages van versie 1 en 2 houden hun uiterlijk.

const Items = preload("res://game/store/item_catalog.gd")
const Profile = preload("res://game/store/profile.gd")
const Rewards = preload("res://game/store/rewards.gd")
const App = preload("res://game/avatar/avatar_appearance.gd")
const Store = preload("res://game/avatar/avatar_store.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const Props = preload("res://game/avatar/emotes/props.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Builder = preload("res://game/avatar/rocketbox_avatar_builder.gd")
const Protocol = preload("res://net/protocol.gd")
const Session = preload("res://game/session.gd")

const AVATAR := "user://test_store_avatar.cfg"
var _file := ProjectSettings.globalize_path("user://test_store_profile.cfg")
var _env := OS.get_environment("VT_PROFILE_FILE")

## Testitems: de echte lijst heeft in F0 nog niets te koop.
const EXTRA := [
	{"id": "t_hat", "n": 190, "kind": "hat", "name": "T", "desc": "T", "price": 150, "tier": "classic", "fit": "", "data": {}},
	{"id": "t_shades", "n": 191, "kind": "glasses", "name": "T", "desc": "T", "price": 400, "tier": "fine", "fit": "f", "data": {}},
	{"id": "t_win", "n": 690, "kind": "celebration", "name": "T", "desc": "T", "price": 150, "tier": "classic", "fit": "", "data": {"emote": "t_wave"}},
	{"id": "t_wave", "n": 691, "kind": "emote", "name": "T", "desc": "T", "price": 100, "tier": "classic", "fit": "", "data": {"emote": "t_wave"}},
]

func _begin() -> void:
	OS.set_environment("VT_PROFILE_FILE", _file)
	_wipe()
	Items.ITEMS = Items.ITEMS + EXTRA
	Items._index()

func _end() -> void:
	_wipe()
	OS.set_environment("VT_PROFILE_FILE", _env)
	Items.ITEMS = Items.ITEMS.filter(func(i): return not EXTRA.has(i))
	Items._ids.clear()
	Items._ns.clear()

func _wipe() -> void:
	for e in ["", ".bak", ".tmp", ".broken", ".bak.broken"]:
		if FileAccess.file_exists(_file + e):
			DirAccess.remove_absolute(_file + e)

func _write(p: String, text: String) -> void:
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(text)
	f.close()

# ------------------------------------------------------------------ itemlijst

func test_catalogus_is_geldig() -> void:
	assert_eq(Items.SLOTS.size(), 10)
	var ids := {}
	var ns := {}
	for part in Items.PARTS:
		for it in part[0].LIST:
			var id: String = it["id"]
			assert_true(not ids.has(id), "id dubbel: " + id)
			assert_true(not ns.has(it["n"]), "nummer dubbel: %d" % it["n"])
			ids[id] = true
			ns[it["n"]] = true
			assert_true(it["n"] >= part[1] and it["n"] <= part[2], id + " in de eigen nummerreeks")
			assert_true(Items.KINDS.has(it["kind"]), id + " soort")
			assert_true(Items.TIERS.has(it["tier"]), id + " klasse")
			assert_true(it["fit"] in ["", "m", "f"], id + " pasvorm")
			assert_eq(it["price"] == 0, it["tier"] == "house", id + ": alleen house is gratis")
			assert_true(it["price"] >= 0 and it["name"] != "" and it["desc"] != "" and it["data"] is Dictionary, id + " volledig")
			if Items.MOVES.has(it["kind"]):
				assert_true(Social.emote_index(it["data"]["emote"]) >= 0, id + " heeft een bestaande emote")
			if it["kind"] == "outfit":
				assert_true(Cat.OUTFITS[it["fit"]].any(func(o): return o["id"] == it["data"]["outfit"]), id + " bestaat als kleding")
			if it["kind"] == "pattern":
				assert_true(it["data"]["pattern"] > 0 and it["data"]["pattern"] < Cat.PATTERNS.size(), id + " bestaat als patroon")
	assert_eq(ids.size(), Items.ITEMS.size())
	assert_eq(Items.by_id("glasses_reading")["n"], App.GLASSES_READING)
	assert_eq(Items.by_n(100)["id"], "glasses_reading")
	assert_eq(Items.by_id("bestaat_niet"), {})
	assert_eq(Items.by_n(0), {})
	assert_eq(Items.slot_items("outfit", "m").size(), Cat.OUTFITS["m"].size())
	# wat er al in het spel zat is van iedereen
	for fr in Cat.OUTFITS:
		for o in Cat.OUTFITS[fr]:
			assert_true(not Items.find_data("outfit", "outfit", o["id"]).is_empty(), "item voor " + o["id"])
	for e in Social.EMOTES:
		assert_true(not Items.for_emote(e["key"]).is_empty(), "item voor emote " + e["key"])

func test_emoteregister() -> void:
	var keys := {}
	var es := {}
	for d in Social.EMOTES:
		assert_true(not keys.has(d["key"]) and not es.has(d["e"]), "dubbel: " + d["key"])
		keys[d["key"]] = true
		es[d["e"]] = true
		assert_true(d["arms"] in ["", "R", "L", "RL"] and d["secs"] > 0.0 and d["kind"] in Items.MOVES, d["key"])
		assert_eq(Social.emote_index(d["key"]), d["e"])
	for g in Social.GROUPS:
		for d in g[0].LIST:
			assert_true(d["e"] >= g[1] and d["e"] <= g[2], d["key"] + " in de eigen nummerreeks")
	assert_eq(Social.emote_names().size(), Social.EMOTE_COUNT)
	for bad in [-1, 5, 99, 4000, "1", null]:
		assert_eq(Social.emote_ok(bad), false, str(bad))

# ------------------------------------------------------------------ profiel

func test_kopen_en_bewaren() -> void:
	_begin()
	var p := Profile.new()
	var hits := [0]
	p.changed.connect(func(): hits[0] += 1)
	assert_eq(p.path, _file)
	assert_eq(p.balance(), 500)
	assert_true(p.owns("glasses_reading") and not p.owns("t_hat"))
	assert_eq(p.buy("t_hat"), OK)
	assert_eq(hits[0], 1)
	assert_eq(p.balance(), 350)
	assert_eq(p.buy("t_hat"), Profile.OWNED, "dubbel kopen")
	assert_eq(p.buy("glasses_reading"), Profile.OWNED, "huisitem")
	assert_eq(p.buy("t_shades"), Profile.TOO_EXPENSIVE)
	assert_eq(p.buy("bestaat_niet"), Profile.UNKNOWN)
	assert_eq(p.balance(), 350, "een mislukte koop kost niets")
	assert_eq(hits[0], 1)
	assert_eq(p.earn(50, "test"), 50)
	assert_eq(p.earn(-10, "test"), 0)
	assert_eq(p.buy("t_shades"), OK)
	p.set_stats({"hands": 7, "day": "2026-12-15", "raar": [1]})
	var q := Profile.new()
	assert_eq(q.balance(), 0)
	assert_true(q.owns("t_hat") and q.owns("t_shades"))
	assert_eq(q.stat("hands"), 7)
	assert_eq(q.stat("day", ""), "2026-12-15")
	assert_eq(q.stat("raar"), 0)
	assert_eq(FileAccess.file_exists(_file + ".tmp"), false)
	_end()

func test_oefening_en_emotewiel() -> void:
	_begin()
	var p := Profile.new()
	assert_eq(p.loadout(), Profile.DEFAULT_LOADOUT)
	assert_eq(p.mastery("trick_knuckles"), 1)
	for i in 10:
		p.add_use("trick_knuckles")
	assert_eq(p.mastery("trick_knuckles"), 2)
	assert_eq(p.emote_level(Social.CHIP_TRICK), 2)
	for i in 30:
		p.add_use("trick_knuckles", true)
	assert_eq(p.uses("trick_knuckles"), 20, "oefenen telt hooguit 10 keer per dag")
	for i in 20:
		p.count_emote(Social.CHIP_TRICK)
	assert_eq(p.mastery("trick_knuckles"), 3)
	assert_eq(p.add_use("t_wave"), false, "niet van de speler")
	assert_eq(p.emote_level(4000), 0)
	assert_eq(p.set_loadout(5, "t_wave"), false, "niet gekocht")
	assert_eq(p.set_loadout(8, ""), false)
	assert_eq(p.set_loadout(0, "glasses_reading"), false, "geen beweging")
	p.earn(1000, "test")
	assert_eq(p.buy("t_wave"), OK)
	assert_eq(p.buy("t_win"), OK)
	assert_eq(p.set_loadout(5, "t_wave"), true)
	assert_eq(p.set_loadout(1, ""), true)
	assert_eq(p.set_loadout(1, "t_win"), false, "winstmoment hoort niet op het wiel")
	assert_eq(p.set_celebration("t_wave"), false)
	assert_eq(p.set_celebration("t_win"), true)
	var q := Profile.new()
	assert_eq(q.loadout(), p.loadout())
	assert_eq(q.loadout()[5], "t_wave")
	assert_eq(q.uses("trick_knuckles"), 40)
	assert_eq(q.celebration(), "t_win")
	_end()

func test_kapot_bestand_wordt_hersteld() -> void:
	_begin()
	var p := Profile.new()
	p.earn(100, "a")
	p.earn(100, "b")          # bestand 700, reservekopie 600
	var good := FileAccess.get_file_as_string(_file)
	# half geschreven, rommel, leeg, negatief saldo
	for bad in [good.left(good.length() / 2), "", "\u0001\u0002 [[[", good.replace("balance=700", "balance=-5"), good.replace("balance=700", "balance=\"x\"")]:
		_write(_file, bad)
		_write(_file + ".bak", good.replace("balance=700", "balance=600"))
		var q := Profile.new()
		assert_eq(q.balance(), 600, "uit de reservekopie: " + bad.left(12).c_escape())
		assert_true(FileAccess.file_exists(_file + ".broken"), "kapot bestand bewaard")
		assert_eq(Profile.new().balance(), 600, "en meteen weer goed opgeslagen")
	# bestand weg (stroom uit tussen de twee stappen van het opslaan)
	_wipe()
	_write(_file + ".bak", good)
	assert_eq(Profile.new().balance(), 700)
	# allebei kapot: nieuw profiel, dat gewoon werkt
	_write(_file, "x")
	_write(_file + ".bak", "y")
	var n := Profile.new()
	assert_eq(n.balance(), 500)
	assert_eq(n.earn(5, "c"), 5)
	assert_eq(Profile.new().balance(), 505)
	_end()

func test_nieuwer_profiel_wordt_niet_overschreven() -> void:
	_begin()
	var p := Profile.new()
	p.earn(1, "a")
	var text := FileAccess.get_file_as_string(_file).replace("version=1", "version=9")
	_write(_file, text)
	var q := Profile.new()
	assert_eq(q.balance(), 501, "wel gelezen")
	q.earn(10, "b")
	assert_eq(FileAccess.get_file_as_string(_file), text, "bestand onaangeroerd")
	_end()

func test_onbekend_bezit_blijft_bewaard() -> void:
	_begin()
	var p := Profile.new()
	p._owned.append("item_van_later")
	p.save()
	var q := Profile.new()
	assert_eq(q.owns("item_van_later"), false)
	q.earn(1, "a")
	assert_true(Profile.new()._owned.has("item_van_later"))
	_end()

func test_testmodus_verdient_niets() -> void:
	_begin()
	var p := Profile.new(_file)
	OS.set_environment("VT_PROFILE_FILE", "")
	var was := [Session.test_mode, Session.autoplay]
	for c in [[true, 0], [false, 5]]:
		Session.test_mode = c[0]
		Session.autoplay = c[1]
		assert_eq(p.earn(10, "x"), 0)
		assert_eq(p.add_use("emote_nod"), false)
	Session.test_mode = false
	Session.autoplay = 0
	assert_eq(p.earn(10, "x"), 10, "gewoon spelen wel")
	Session.test_mode = was[0]
	Session.autoplay = was[1]
	_end()

func test_beloningen() -> void:
	assert_eq(Rewards.for_hand({}), [])
	assert_eq(Rewards.total(Rewards.for_hand({"played": true})), Rewards.PLAYED)
	assert_eq(Rewards.total(Rewards.for_hand({"played": true, "won": 80})), Rewards.PLAYED + Rewards.WON_POT, "gewonnen zonder showdown")
	assert_eq(Rewards.total(Rewards.for_hand({"played": true, "category": 8, "won": 10})), Rewards.PLAYED + Rewards.WON_POT, "geen bonus voor kaarten die niemand zag")
	assert_eq(Rewards.total(Rewards.for_hand({"played": true, "showdown": true, "won": 80, "category": 6, "knockouts": 2, "hand_of_day": 10})), Rewards.PLAYED + Rewards.SHOWDOWN + 25 + Rewards.WON_POT + 2 * Rewards.KNOCKOUT + 60)
	for r in Rewards.for_hand({"played": true, "showdown": true, "won": 1, "category": 4, "knockouts": 1, "hand_of_day": 10}):
		assert_true(r["amount"] > 0 and r["reason"] is String)

# ------------------------------------------------------------------ accessoires op het personage

func test_accessoires_opslaan_en_bril() -> void:
	_begin()
	var a = App.preset_for_model(6)
	assert_eq(a.extras.keys(), App.SLOTS)
	assert_eq(a.to_wire().has("ex"), false, "zonder accessoires blijft het bericht zoals het was")
	assert_eq(a.set_extra("glasses", App.GLASSES_READING), true)
	assert_eq(a.accessories, ["bril"], "huisbril = de oude accessoire")
	assert_eq(a.extra("glasses"), App.GLASSES_READING)
	assert_eq(a.to_wire().has("ex"), false, "en die zien oudere versies ook")
	assert_eq(a.set_extra("hat", 191), false, "bril op de hoedenplek")
	assert_eq(a.set_extra("hat", 4000), false)
	assert_eq(a.set_extra("neus", 190), false)
	a.set_extra("hat", 190)
	a.set_extra("glasses", 191)
	assert_eq(a.accessories, [], "andere bril vervangt de huisbril")
	assert_eq(Items.worn(a), ["t_shades", "t_hat"])
	assert_true(Store.save(a, AVATAR))
	var c := ConfigFile.new()
	c.load(AVATAR)
	assert_eq(c.get_value("extras", "hat"), "t_hat", "id in het bestand, geen nummer")
	assert_eq(Store.load_current(AVATAR).to_dict(), a.to_dict())
	assert_true(a.duplicate_app().equals(a))
	# onbekend id of verkeerde plek: die plek leeg, de rest blijft
	c.set_value("extras", "glasses", "van_later")
	c.set_value("extras", "ring", "t_hat")
	c.save(AVATAR)
	var b = Store.load_current(AVATAR)
	assert_eq([b.extra("glasses"), b.extra("ring"), b.extra("hat")], [0, 0, 190])
	# de oude schakelaar "bril" wint van een andere bril
	var d: Dictionary = a.to_dict()
	d["accessories"] = ["bril"]
	assert_eq(App.from_dict(d).extra("glasses"), App.GLASSES_READING)
	a.set_extra("glasses", 0)
	a.set_extra("hat", 0)
	Store.save(a, AVATAR)
	c = ConfigFile.new()
	c.load(AVATAR)
	assert_eq(c.has_section("extras"), false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(AVATAR))
	_end()

func _hello(app) -> Dictionary:
	return {"t": "hello", "proto": Protocol.PROTO, "game": "velvet-table", "name": "W".repeat(20), "token": "x".repeat(64), "app": app,
		"buy": 999999999999, "pace": Protocol.PACE}

func _full():
	var a = App.preset_for_model(6)
	a.name = "W".repeat(20)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	a.face = Cat.random_face(rng)
	a.set_extra("hat", 190)
	a.set_extra("glasses", 191)
	return a

func test_lan_accessoires() -> void:
	_begin()
	var w: Dictionary = _full().to_wire()
	for s in App.SLOTS:           # alle tien plekken vol: zo groot wordt het bericht hooguit
		w["ex"] = PackedInt32Array([191, 190, 0, 0, 0, 0, 0, 0, 0, 999])
	var bytes := Protocol.encode(_hello(w))
	assert_true(bytes.size() <= Protocol.MAX_FROM_CLIENT, "hello past: %d bytes" % bytes.size())
	var wide: Dictionary = _hello(w.duplicate())
	wide["name"] = char(0x6f22).repeat(20)                # drie bytes per teken
	wide["app"]["n"] = wide["name"]
	print("HELLO met alles, buy en pace: %d en %d bytes" % [bytes.size(), Protocol.encode(wide).size()])
	assert_true(Protocol.encode(wide).size() <= Protocol.MAX_FROM_CLIENT, "ook met zo'n naam: %d" % Protocol.encode(wide).size())
	var v := Protocol.validate(Protocol.decode(bytes, Protocol.MAX_FROM_CLIENT), false)
	var b = App.from_wire(v["app"])
	assert_eq([b.extra("glasses"), b.extra("hat"), b.extra("card_guard")], [191, 190, 0], "onbekend nummer wordt 0, de rest blijft")
	assert_eq(b.face, _full().face)
	var long: Array = []
	long.resize(17)
	long.fill(190)
	for bad in [long, "x", {"a": 1}, [190, "x"], [1.5], null, [[190]]]:
		w["ex"] = bad
		v = Protocol.validate(_hello(w), false)
		assert_eq(v["app"].has("ex"), false, "weggegooid: %s" % str(bad).left(30))
		assert_true(v["app"].has("mc"), "gezicht blijft")
	for odd in [[-1, 190], [190, 191], [1 << 39, 190]]:
		w["ex"] = odd
		b = App.from_wire(Protocol.validate(_hello(w), false)["app"])
		assert_eq(b.extra("glasses"), 0, "fout nummer op de brillenplek: %s" % [odd])
	_end()

func test_versie_zonder_ex_en_lv() -> void:
	_begin()
	# oude ontvanger: kent de velden niet, houdt de rest
	var w: Dictionary = _full().to_wire()
	var old: Dictionary = Protocol.SUB["app"].duplicate()
	old.erase("ex")
	old["mc"] = "?ints:24"
	var v := Protocol._check_loose(w, old)
	assert_eq(v.has("ex") or v.has("mc"), false)
	assert_eq(App.from_wire(v).model, 6)
	assert_eq(Protocol._check({"t": "emote", "s": 1, "e": 2, "lv": 3}, {"s": "int", "e": "int"}), {"s": 1, "e": 2})
	# oude afzender: geen ex en geen lv
	w.erase("ex")
	assert_eq(App.from_wire(Protocol.validate(_hello(w), false)["app"]).extras, App.no_extras())
	assert_eq(Protocol.validate({"t": "emote", "s": 1, "e": 2}, true), {"t": "emote", "s": 1, "e": 2})
	assert_eq(Protocol.validate({"t": "emote", "e": 2, "lv": 3}, false), {"t": "emote", "e": 2, "lv": 3})
	assert_eq(Protocol.validate({"t": "emote", "e": 2, "lv": "3"}, false), {})
	assert_eq([Social.clean_level(null), Social.clean_level(-5), Social.clean_level(99), Social.clean_level(2)], [1, 1, 3, 2])
	_end()

# ------------------------------------------------------------------ creator versie 3

func test_oude_personages_houden_hun_uiterlijk() -> void:
	var rng := RandomNumberGenerator.new()
	for s in 20:
		rng.seed = s
		var f := Cat.random_face(rng)
		for ver in [1, 2]:
			var old := f.slice(0, Cat.fields_in(ver) + 1)
			old[0] = ver
			var up := Cat.clean(old)
			assert_eq(up.size(), Cat.PARAMS.size() + 1)
			assert_eq(up.slice(1, old.size()), old.slice(1), "bestaande velden onveranderd")
			var u := Cat.unpack(up)
			for p in Cat.PARAMS.slice(Cat.V2_FIELDS):
				assert_eq(u[p[0]], Cat.neutral(p[0]), "%s neutraal" % p[0])
			# uit een bestand van die versie
			var c := ConfigFile.new()
			var d: Dictionary = App.preset_for_model(6).to_dict()
			for k in ["face", "extras"]:
				d.erase(k)
			for k in d:
				c.set_value("avatar", k, d[k])
			c.set_value("creator", "version", ver)
			for i in range(1, old.size()):
				c.set_value("creator", Cat.PARAMS[i - 1][0], old[i])
			c.save(AVATAR)
			var a = Store.load_current(AVATAR)
			assert_eq(a.face, up, "bestand van versie %d" % ver)
			assert_eq(a.extras, App.no_extras())
	assert_eq(Cat.clean([2, 1]), [], "te kort voor versie 2")
	assert_true(Cat.PARAMS.size() + 1 <= 64, "past in ints:64")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(AVATAR))

func test_bereiken_van_versie_3() -> void:
	var top := {}
	for p in Cat.PARAMS:
		assert_true(not top.has(p[0]), "veld dubbel: " + p[0])
		top[p[0]] = p[1]
	for e in [["mark", Cat.MARKS], ["mark_place", Cat.MARK_PLACES], ["eye_color2", Cat.EYE_COLORS], ["shadow_color", Cat.SHADOW_COLORS],
			["lip_color", Cat.LIP_COLORS], ["nails", Cat.NAIL_COLORS], ["highlight_color", Cat.HAIR_COLORS], ["pattern", Cat.PATTERNS], ["accent_color", Cat.OUTFIT_COLORS]]:
		assert_eq(top[e[0]], e[1].size() - 1, e[0])
	for k in ["brow_color", "beard_color"]:
		assert_eq(top[k], Cat.HAIR_COLORS.size(), k)
	for k in Cat.SHAPE_KEYS + Cat.BODY_KEYS:
		assert_eq(top[k], 100, k)

# ------------------------------------------------------------------ emotes op de actor

class Wave:
	static var got := []
	static func play(actor, key: String, level: int, tw: Tween) -> void:
		got.append([key, level])
		Props.add(actor, Node3D.new())
		tw.tween_interval(0.5)

func test_nieuwe_emote_loopt_en_ruimt_op() -> void:
	var was: Array = Social.EMOTES
	Social.EMOTES = was + [{"e": 299, "key": "t_wave", "name": "T", "kind": "emote", "secs": 1.0, "arms": "R", "group": Wave}]
	Wave.got = []
	var a = Actor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(a)
	a.setup(Builder.new().build(App.preset_for_model(6)), true, 3)
	a.set_process(false)
	var hand: Node3D = a.rig.bone("RightHand")
	var n := hand.get_child_count()
	a.play_emote(299, 7)
	assert_eq(Wave.got, [["t_wave", 3]], "niveau begrensd")
	assert_eq(hand.get_child_count(), n + 1)
	a._g_tween.custom_step(0.3)
	assert_true(a.has_meta(Social.META), "bezig")
	for i in 60:
		if a._g_tween.is_valid():
			a._g_tween.custom_step(0.1)
	assert_eq(a.has_meta(Social.META), false, "klaar")
	assert_eq(a.has_meta(Props.META), false, "spullen weg")
	# afgebroken door een inzet, en door de beurt
	for how in ["bet", "stop"]:
		a.play_emote(299)
		if how == "bet":
			a.gesture_check()
		else:
			Social.stop(a)
		assert_eq(a.has_meta(Social.META) or a.has_meta(Props.META), false, how)
	# gewoon gebaar loopt door als de beurt begint
	a.gesture_check()
	var tw: Tween = a._g_tween
	Social.stop(a)
	assert_true(a._g_tween == tw and tw.is_valid())
	a.play_emote(Social.THUMB, 2)
	assert_eq(a.has_meta(Social.META), false, "oude emotes via de actor zelf")
	a.get_parent().remove_child(a)
	a.free()
	Social.EMOTES = was
const NEEDS_TREE := true
