extends "case_base.gd"
## Character creator met gemengde MetaHuman-hoofden: controle van de keuzes, opslag (ook oude profielen), LAN-validatie en
## de terugval op Rocketbox als de MetaHuman-bestanden ontbreken (publieke build, CI, medespeler zonder bestanden).

const Cat = preload("res://game/avatar/creator_catalog.gd")
const Head = preload("res://game/avatar/creator_head.gd")
const Body = preload("res://game/avatar/creator_body.gd")
const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
const App = preload("res://game/avatar/avatar_appearance.gd")
const Store = preload("res://game/avatar/avatar_store.gd")
const Protocol = preload("res://net/protocol.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")

const CFG := "user://test_creator_avatar.cfg"

func _look(face: Array):
	var a = App.preset_for_model(6)
	a.name = "Piet"
	a.face = face
	return a

func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r

func test_catalogus_klopt_met_bereiken() -> void:
	var top := {}
	for p in Cat.PARAMS:
		top[p[0]] = p[1]
	assert_eq(top["a"], Cat.FACES.size() - 1)
	assert_eq(top["b"], Cat.FACES.size() - 1)
	for s in ["hair", "brows", "beard", "moustache"]:
		assert_eq(top[s], Cat.list_of(s).size() - 1, s)
	for fr in Cat.OUTFITS:
		assert_eq(top["outfit"], Cat.OUTFITS[fr].size(), "outfits " + fr)
	assert_eq(top["outfit_color"], Cat.OUTFIT_COLORS.size() - 1)
	assert_eq(top["hair_color"], Cat.HAIR_COLORS.size() - 1)
	assert_eq(top["tone"], Cat.SKIN_TONES.size() - 1)
	assert_eq(top["eye_color"], Cat.EYE_COLORS.size() - 1)
	assert_true(Cat.FACES.any(func(f): return f["frame"] == "f") and Cat.FACES.any(func(f): return f["frame"] == "m"), "man en vrouw")
	for i in Cat.FACES.size():
		assert_eq(Cat.clean(Cat.default_face(i)), Cat.default_face(i), "standaardgezicht %d geldig" % i)

func test_willekeurig_is_altijd_geldig() -> void:
	var seen := {}
	for s in 300:
		var f := Cat.random_face(_rng(s))
		if Cat.clean(f) != f:
			assert_true(false, "ongeldig bij seed %d: %s" % [s, f])
			return
		seen[str(f)] = true
	assert_gt(seen.size(), 290, "afwisseling")

func test_clean_weigert_rommel() -> void:
	var good := Cat.random_face(_rng(1))
	assert_eq(Cat.clean(good), good)
	assert_eq(Cat.clean(PackedInt32Array(good)), good, "ook als packed array")
	for i in good.size():
		for bad in [-1, 101, 1 << 40, "1", 0.5, null, NAN, INF]:
			var b := good.duplicate()
			b[i] = bad
			assert_eq(Cat.clean(b), [], "veld %d = %s" % [i, bad])
	assert_eq(Cat.clean(good.slice(0, 5)), [], "te kort")
	assert_eq(Cat.clean(good + [0]), [], "te lang")
	for junk in [null, 3, "x", {}, []]:
		assert_eq(Cat.clean(junk), [])

func test_opslag_heen_en_terug() -> void:
	var a = _look(Cat.random_face(_rng(5)))
	assert_true(Store.save(a, CFG))
	var b = Store.load_current(CFG)
	assert_eq(b.face, a.face)
	assert_eq(b.to_dict(), a.to_dict())
	# gezicht weer weg: sectie verdwijnt uit het bestand
	a.face = []
	assert_true(Store.save(a, CFG))
	var c := ConfigFile.new()
	assert_eq(c.load(CFG), OK)
	assert_eq(c.has_section("creator"), false)
	assert_eq(Store.load_current(CFG).to_dict(), a.to_dict())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG))

func test_oud_profiel_blijft_werken() -> void:
	# precies wat v0.3.x schrijft: alleen [avatar]
	var c := ConfigFile.new()
	var d: Dictionary = App.preset_for_model(8).to_dict()
	d.erase("face")
	d["name"] = "Oud"
	for k in d:
		c.set_value("avatar", k, d[k])
	c.save(CFG)
	var a = Store.load_current(CFG)
	assert_eq(a.name, "Oud")
	assert_eq(a.model, 8)
	assert_eq(a.has_face(), false)
	assert_eq(a.to_wire().has("mc"), false, "oude vorm op het netwerk onveranderd")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG))

func test_beschadigd_of_nieuwer_profiel() -> void:
	for change in [["version", 99], ["hair", 4000], ["nose", "x"], ["jaw", null]]:
		Store.save(_look(Cat.random_face(_rng(3))), CFG)
		var c := ConfigFile.new()
		c.load(CFG)
		c.set_value("creator", change[0], change[1])
		c.save(CFG)
		var a = Store.load_current(CFG)
		assert_eq(a.face, [], "%s: gezicht vervalt" % [change])
		assert_eq(a.name, "Piet", "de rest blijft")
		assert_eq(a.model, 6)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG))

func _hello(app) -> Dictionary:
	return {"t": "hello", "proto": Protocol.PROTO, "game": "velvet-table", "name": "Piet", "token": "x".repeat(64), "app": app}

func test_lan_stuurt_alleen_parameters() -> void:
	var a = _look(Cat.random_face(_rng(9)))
	a.name = "W".repeat(20)
	var w: Dictionary = a.to_wire()
	var bytes := Protocol.encode(_hello(w))
	assert_true(bytes.size() <= Protocol.MAX_FROM_CLIENT, "hello past: %d bytes" % bytes.size())
	for x in w["mc"]:
		if typeof(x) != TYPE_INT:
			assert_true(false, "alleen getallen")
	var v := Protocol.validate(Protocol.decode(bytes, Protocol.MAX_FROM_CLIENT), false)
	assert_eq(v["app"], w, "heen en terug gelijk")
	assert_eq(App.from_wire(v["app"]).face, a.face)

func test_lan_ongeldig_gezicht_wordt_rocketbox() -> void:
	var good: Dictionary = _look(Cat.random_face(_rng(9))).to_wire()
	var long: Array = []
	long.resize(500)
	long.fill(1)
	var over: Array = good["mc"].duplicate()
	over[12] = 999
	var neg: Array = good["mc"].duplicate()
	neg[1] = -1
	var ver: Array = good["mc"].duplicate()
	ver[0] = 99
	for bad in [long, over, neg, ver, "res://x", {"a": 1}, [], [1, "x"]]:
		var w := good.duplicate(true)
		w["mc"] = bad
		var v := Protocol.validate(_hello(w), false)
		assert_true(v.has("app"), "bericht blijft geldig")
		assert_eq(v["app"].has("mc"), false, "gezicht weggegooid: %s" % str(bad).left(40))
		assert_eq(v["app"]["md"], 6, "Rocketbox-personage blijft over")
	# procedureel lichaam kan geen gezicht dragen
	var p := good.duplicate(true)
	p["md"] = -1
	assert_eq(Protocol.validate(_hello(p), false)["app"].has("mc"), false)

func test_oudere_versie_ziet_rocketbox() -> void:
	# een versie zonder "mc" in het schema houdt alle velden over die hij kent
	var w: Dictionary = _look(Cat.random_face(_rng(2))).to_wire()
	var old: Dictionary = Protocol.SUB["app"].duplicate()
	old.erase("mc")
	var v := Protocol._check_loose(w, old)
	assert_eq(v.has("mc"), false)
	assert_eq(App.from_wire(v).model, 6)

func test_zonder_bestanden_rocketbox() -> void:
	var was: bool = Head.hide
	Head.hide = true
	assert_eq(Builder.creator_available(), false)
	var n: Node3D = Builder.new().build(_look(Cat.random_face(_rng(4))))
	assert_true(n != null and n.has_meta("rig"), "er komt gewoon een personage")
	assert_eq(n.get_meta("metahuman", false), false, "en dat is Rocketbox")
	n.free()
	Head.hide = was

func test_gemengd_hoofd_als_bestanden_er_zijn() -> void:
	if not Builder.creator_available():
		assert_true(true, "geen MetaHuman-bestanden: overgeslagen")
		return
	# 0 en 100 procent zijn exact gezicht A en B; daartussen ligt alles ertussen
	var f := Cat.unpack(Cat.default_face(0))
	f["b"] = 3
	var m0 = Head.blend(f, false)
	var ea: Array = Head.data("face_" + Cat.FACES[0]["id"])["eyes"]
	var eb: Array = Head.data("face_" + Cat.FACES[3]["id"])["eyes"]
	assert_true(m0["eyes"][0].is_equal_approx(ea[0]), "0% = ogen van A")
	for k in Cat.BLEND_KEYS:
		f[k] = 100
	var m1 = Head.blend(f, false)
	assert_true(m1["eyes"][1].is_equal_approx(eb[1]), "100% = ogen van B")
	# gebieden tellen overal op tot 1 (anders krimpt of groeit het hoofd)
	var reg: Array = Head.data("topo")["regions"]
	var worst := 0.0
	for i in reg[0].size():
		worst = maxf(worst, absf(reg[0][i] + reg[1][i] + reg[2][i] + reg[3][i] + reg[4][i] - 1.0))
	assert_true(worst < 0.001, "gebieden tellen op tot 1 (%f)" % worst)
	# oogbol blijft even groot als hij verschuift: geen vervorming
	f["eyes"] = 50
	var mh = Head.blend(f, false)
	for s in Head.data("topo")["surf"]:
		if s["name"] == "eyeLeft":
			var r0 := []
			for i in s["n"]:
				r0.append((mh["pos"][s["base"] + i] as Vector3).distance_to(mh["eyes"][0]))
			assert_true(r0.max() < 0.02 and r0.min() > 0.005, "oogbol rond het oogbot: %.4f-%.4f" % [r0.min(), r0.max()])
	# en het personage leeft: knipperen, praten, rig van Rocketbox
	var look = _look(Cat.random_face(_rng(11)))
	var n: Node3D = Builder.new().build(look)
	assert_eq(n.get_meta("metahuman", false), true)
	var rig = n.get_meta("rig")
	for sh in Cat.SHAPES:
		assert_true(rig.face.find_blend_shape_by_name(sh) >= 0, "uitdrukking " + sh)
	rig.set_lids(0.0)
	assert_gt(rig.face.get_blend_shape_value(rig.face.find_blend_shape_by_name("EyeBlinkLeft")), 0.9, "knippert")
	rig.set_jaw(1.0)
	assert_gt(rig.face.get_blend_shape_value(rig.face.find_blend_shape_by_name("JawOpen")), 0.9, "mond open")
	n.free()

func test_huidtint_alleen_op_huid() -> void:
	# hand, borst van bf04, en de roze blazer van fa05 (die op kleur ook huid leek)
	var z := Builder._skin_zone(PackedVector2Array([Vector2(0.1, 0.1), Vector2(0.5, 0.48), Vector2(0.5, 0.2)]), "bf04")
	assert_eq(z[0], Vector2(1, 0), "hand")
	assert_eq(z[1], Vector2(1, 1), "open hals")
	assert_eq(z[2], Vector2.ZERO, "jasje")
	assert_eq(Builder._skin_zone(PackedVector2Array([Vector2(0.5, 0.48)]), "fa05")[0], Vector2.ZERO, "blazer van een ander lichaam")

func test_elk_lichaam_met_elk_geslacht() -> void:
	# elk lichaam moet een gemaakt hoofd kunnen dragen: lichaam niet leeg, zones aanwezig
	if not Builder.creator_available():
		assert_true(true, "geen MetaHuman-bestanden: overgeslagen")
		return
	var Rb = load("res://game/avatar/rocketbox_catalog.gd")
	for i in Rb.count():
		var a = App.preset_for_model(i)
		var f := Cat.unpack(Cat.default_face(0 if a.frame == "f" else 3))
		f["outfit"] = 0                  # klassiek: de kleding van het Rocketbox-lichaam
		a.face = Cat.pack(f)
		var n: Node3D = Builder.new().build(a)
		var mesh: ArrayMesh = n.find_child("Body", true, false).mesh
		assert_eq(mesh.get_surface_count(), 1, "lichaam van model %d" % i)
		assert_true(mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] != null, "huidzones model %d" % i)
		n.free()

func test_bril_staat_voor_het_gezicht() -> void:
	# bij dit gemengde gezicht (diepe ogen) zakten de glazen in de wangen
	if not Builder.creator_available():
		assert_true(true, "geen MetaHuman-bestanden: overgeslagen")
		return
	var f := Cat.unpack(Cat.default_face(1))
	f["b"] = 2
	f["eyes"] = 23
	f["nose"] = 60
	f["head"] = 73
	var a = _look(Cat.pack(f))
	a.accessories = ["bril"]
	var n: Node3D = Builder.new().build(a)
	assert_true(Builder._glasses_gap(n) > 0.0, "bril schuift naar voren")
	assert_true(n.find_child("Glasses", true, false).position.z < 0.0, "toegepast")
	n.free()

func test_haarlijn_is_zacht() -> void:
	# elk kapsel heeft haarwortels op de huid met een verloop (geen harde rand) en nergens een kale plek
	if not Builder.creator_available():
		assert_true(true, "geen MetaHuman-bestanden: overgeslagen")
		return
	var n: int = Head.data("topo")["surf"][0]["n"]
	var core: PackedByteArray = Head.data("hair_Hair_S_Clean")["core"]
	assert_eq(core.size(), n, "kern van de hoofdhuid")
	for i in Cat.HAIRS.size():
		var src: String = Cat.hairline_src(i)
		if src == "":
			continue
		var d: Dictionary = Head.data("hair_" + src)
		var r: PackedByteArray = d.get("roots" if Cat.src_of("hair", i) != "" else "scalp", PackedByteArray())
		assert_eq(r.size(), n, "wortels bij " + Cat.HAIRS[i]["desc"])
		var full := 0
		var soft := 0
		for v in r:
			full += int(v > 240)
			soft += int(v > 15 and v < 240)
		assert_gt(full, 500, "behaarde huid bij " + Cat.HAIRS[i]["desc"])
		var bare := 0                          # blote plek op kruin of achterhoofd: scheen door lang haar heen
		for k in n:
			bare += int(core[k] > 128 and r[k] < 128)
		assert_eq(bare, 0, "kale plek onder " + Cat.HAIRS[i]["desc"])
		assert_gt(soft, 100, "zachte rand bij " + Cat.HAIRS[i]["desc"])

func test_wortels_ook_op_laag() -> void:
	if not Builder.creator_available():
		assert_true(true, "geen MetaHuman-bestanden: overgeslagen")
		return
	for lite in [false, true]:
		for h in Cat.HAIRS.size():
			var f := Cat.unpack(Cat.default_face(3))
			f["hair"] = h
			var m: ShaderMaterial = Builder._face_mats(f, lite)["head"]
			var want := 0.0 if h == 0 else (0.42 if h == 1 else 1.0)
			var got = m.get_shader_parameter("roots")
			assert_true(absf((float(got) if got != null else 0.0) - want) < 0.001, "%s laag=%s" % [Cat.HAIRS[h]["desc"], lite])

## Zoals de vorige versie (v1) een gezicht opsloeg en verstuurde: zonder kleding en lichaamsbouw.
func _v1(face: Array) -> Array:
	var o := face.slice(0, 1 + Cat.V1_FIELDS)
	o[0] = 1
	return o

func test_vorige_versie_houdt_zijn_rocketbox_kleding() -> void:
	var f := Cat.random_face(_rng(21))
	var up := Cat.clean(_v1(f))
	assert_eq(up.size(), f.size(), "aangevuld")
	assert_eq(up.slice(1, 1 + Cat.V1_FIELDS), f.slice(1, 1 + Cat.V1_FIELDS), "gezicht onveranderd")
	assert_eq(Cat.unpack(up)["outfit"], 0, "kleding van het Rocketbox-personage")
	assert_eq(Cat.clean(up), up)
	# over het netwerk (medespeler met de vorige versie)
	var w: Dictionary = _look(f).to_wire()
	w["mc"] = _v1(f)
	assert_eq(App.from_wire(Protocol.validate(_hello(w), false)["app"]).face, up)
	# uit een opgeslagen bestand van de vorige versie
	assert_true(Store.save(_look(f), CFG))
	var c := ConfigFile.new()
	c.load(CFG)
	c.set_value("creator", "version", 1)
	for k in ["outfit", "build", "outfit_color"]:
		c.erase_section_key("creator", k)
	c.save(CFG)
	assert_eq(Store.load_current(CFG).face, up, "bestand van de vorige versie")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG))

func test_elk_outfit_op_elk_lichaam() -> void:
	if not Body.available("m", 1):
		assert_true(true, "geen MetaHuman-lichamen: overgeslagen")
		return
	for i in [0, 3]:
		var fr: String = Cat.FACES[i]["frame"]
		for k in Cat.OUTFITS[fr].size():
			var wide := []
			for b in [0, 50, 100]:
				var f := Cat.unpack(Cat.default_face(i))
				f["outfit"] = k + 1
				f["build"] = b
				f["outfit_color"] = 4
				var n: Node3D = Builder.new().build(_look(Cat.pack(f)))
				var what: String = "%s bouw %d" % [Cat.OUTFITS[fr][k]["id"], b]
				assert_eq(n.get_meta("creator_body", false), true, what)
				var sk: Skeleton3D = n.find_child("Skeleton3D", true, false)
				for part in ["Body", "Outfit"]:
					var mi := sk.get_node_or_null(part) as MeshInstance3D
					assert_true(mi != null and mi.mesh.get_surface_count() > 0, what + " " + part)
				for bn in ["hand_l", "hand_r", "index_03_l", "thumb_03_r", "pinky_03_r"]:
					assert_true(sk.find_bone(bn) >= 0, what + " heeft " + bn)
				wide.append(sk.get_node("Body").mesh.get_aabb().size.z)
				n.free()
			assert_true(wide[0] < wide[1] and wide[1] < wide[2], "bouw maakt verschil: %s" % [wide])

func test_zonder_lichamen_rocketbox_kleding() -> void:
	if not Builder.creator_available():
		assert_true(true, "geen MetaHuman-bestanden: overgeslagen")
		return
	Body.hide = true
	var n: Node3D = Builder.new().build(_look(Cat.default_face(3)))
	Body.hide = false
	assert_eq(n.get_meta("metahuman", false), true, "eigen gezicht blijft")
	assert_eq(n.get_meta("creator_body", false), false, "op het Rocketbox-lichaam")
	n.free()

func test_handen_blijven_uit_de_tafel() -> void:
	if not Body.available("m", 1):
		assert_true(true, "geen MetaHuman-lichamen: overgeslagen")
		return
	for i in [0, 3]:
		var a = Actor.new()
		a.setup(Builder.new().build(_look(Cat.default_face(i))), true, 7)
		assert_true(a.guard.fine, "handen rondom gemeten")
		var rim := PackedFloat32Array()
		rim.resize(13)
		rim.fill(preload("res://game/table_dims.gd").SEAT_RIM)
		a.set_rim(rim)
		a.set_cards(Vector3(0.0, 0.76, -0.43))
		var lab = preload("hands_lab.gd").new()
		lab.setup(a)
		var deep := 0.0
		var high := 0.0
		var who := ""
		for kind in ["rail", "fold", "cards", "mocap"]:
			a._switch_rest(kind)
			a._rest_next = 1e9
			for s in 150:
				a._update(1.0 / 30.0)
				a.rig.sync(1.0 / 30.0)
				if s < 90 or s % 5 != 0:
					continue
				var d: Dictionary = lab.contacts()
				for sd in d:
					if d[sd] > deep:
						deep = d[sd]
						who = "%s %s" % [kind, sd]
		high = lab.res["hoog_som"] / maxf(lab.res["hoog_n"], 1.0)
		assert_true(deep < 0.010, "gezicht %d: hand %.1f mm in de tafel (%s)" % [i, deep * 1000.0, who])
		assert_true(high < 0.016, "gezicht %d: rustende hand zweeft %.1f mm" % [i, high * 1000.0])
		a.mocap._exit_tree()          # niet in de boom geweest: clips zelf teruggeven, anders houden andere tests ze bezet
		a.free()
