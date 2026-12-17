extends "metahuman_avatar_builder.gd"
## CreatorAvatarBuilder: bouwt het personage van een AvatarAppearance. Met een gemaakt gezicht (`face`) en met de
## MetaHuman-bestanden: het gemengde hoofd (CreatorHead) op het Rocketbox-lichaam `model`, met dezelfde rig als elk ander
## Rocketbox-personage. In alle andere gevallen (geen gezicht, publieke build, beschadigde data): RocketboxAvatarBuilder.

const CreatorHead = preload("creator_head.gd")
const CreatorCat = preload("creator_catalog.gd")
const CreatorBody = preload("creator_body.gd")
const Wear = preload("wear/wear.gd")
const Makeup = preload("creator_makeup.gd")
const EYE_SHADER := "res://game/shaders/creator_eye.gdshader"
const SKIN_LITE_SHADER := "res://game/shaders/metahuman_skin_lite.gdshader"
## Bewaarde hoofden (samen met hun lichaam); een tafel heeft er hooguit zes.
const KEEP := 8

static var _heads := {}           # sleutel van het gezicht -> PackedScene (volgorde = oudste eerst)
static var _skin_avg := {}        # Rocketbox-index -> gemiddelde huidkleur van het lichaam (lineair)

static func creator_available() -> bool:
	return CreatorHead.available()

## Accessoires niet opnieuw aanmeten maar deze passing gebruiken (tijdens het slepen aan een schuif), zie Wear.dress.
var wear_made := {}

func build(app) -> Node3D:
	if app != null and app.has_face() and creator_available():
		var f := CreatorCat.unpack(app.face)
		var n: Node3D = null
		if CreatorBody.available(CreatorCat.frame_of(app.face), int(f["outfit"])):
			n = build_body(app, f)
		if n == null:                     # kleding van het model gekozen, of geen gegevens van dit kledingstuk
			n = build_face(app)
		if n != null:
			return Wear.dress(n, app, wear_made)
		push_warning("gemaakt gezicht kon niet gebouwd worden, Rocketbox-personage gebruikt")
	return _rocketbox(app)

func _rocketbox(app) -> Node3D:
	var b = RbBuilder.new()
	b.quality = quality
	return Wear.dress(b.build(app), app)

## Sleutel van de vorm: alleen wat de meshes verandert (kleuren niet).
static func _shape_key(f: Dictionary) -> String:
	var k := []
	for n in ["a", "b", "eyes", "nose", "mouth", "jaw", "head", "brows", "hair", "beard", "moustache"] + CreatorCat.SHAPE_KEYS:
		k.append(f[n])
	k.append(1 if int(f["stubble"]) > 0 else 0)
	return "cr" + str(k)

const CLOSED_NECK := ["bf02", "bm04", "bm05", "ma03"]      # coltrui of gekleurd overhemd: geen huid onder de hals

static func _remember(key: String, ps: PackedScene) -> void:
	while _heads.size() >= KEEP:
		var old: String = _heads.keys()[0]
		_heads.erase(old)
		for g in _grafts.keys():
			if String(g).begins_with(old + "|"):
				_grafts.erase(g)
	_heads[key] = ps

## Het hele personage als MetaHuman: eigen lichaam, handen en kleding, met het gemengde hoofd erop.
func build_body(app, f: Dictionary) -> Node3D:
	var fr := CreatorCat.frame_of(app.face)
	var key := _shape_key(f) + "o%d,%d,%d,%d" % [f["outfit"], f["build"], f["height"], f["shoulders"]]
	if not _heads.has(key):
		var ps := CreatorBody.build_scene(f, fr)
		if ps == null:
			return null
		_remember(key, ps)
	var q := quality if quality >= 0 else Graphics.current
	var lite := q <= 0
	var mats := _face_mats(f, lite)
	mats["body"] = _body_skin_mat(f, mats["head"], lite)
	var cloth := CreatorBody.outfit_mats(f, fr)
	var root := Node3D.new()
	root.name = "Avatar_" + str(app.name)
	var inst: Node3D = _heads[key].instantiate()
	root.add_child(inst)
	var skel: Skeleton3D = inst.get_node("Skeleton3D")
	var skin := skel.create_skin_from_rest_transforms()
	for mi: MeshInstance3D in skel.find_children("*", "MeshInstance3D", true, false):
		mi.lod_bias = 0.6 if lite else 1.0
		if mi.get_parent() == skel:
			mi.skin = skin
			mi.skeleton = NodePath("..")
		if mi.name == "Outfit":
			for s in mi.mesh.get_surface_count():
				mi.set_surface_override_material(s, cloth[mi.mesh.surface_get_name(s)])
			continue
		_apply(mi, mats)
		_shadow_mode(mi)
		if mi.name == "Hair":                  # ook op Laag van dichtbij alle kaarten (zie build_face)
			mi.lod_bias = 1.0
		else:                                  # hals en handen krijgen hetzelfde licht als het gezicht: anders een naad
			_on_face_layer(mi)
	_second_eye(inst, mats)
	if not lite:
		_face_lights(root)
		# een lichte huid heeft genoeg aan zon en lamp; een donkere verdwijnt 's avonds zonder gezichtslicht
		var lum := _tone(f).get_luminance()
		root.get_node("FaceKey").light_energy = KEY_ENERGY * lerpf(2.2, 0.75, smoothstep(0.03, 0.25, lum))
	var rig = MhRig.create_mh(root, skel, skel.get_node("Head"))
	rig.set_eye_tuck(0.0015)
	for s in cloth:
		rig.cloth_mats.append(cloth[s])
	root.set_meta("rig", rig)
	root.set_meta("person", app.name)
	root.set_meta("model_id", "creator")
	root.set_meta("frame", fr)
	root.set_meta("metahuman", true)
	root.set_meta("creator_body", true)
	root.set_meta("outfit", CreatorCat.OUTFITS[fr][int(f["outfit"]) - 1]["id"])
	var sync = RbRig.Sync.new()
	sync.rig = rig
	root.add_child(sync)
	rig.set_stance(true)
	rig.set_lids(0.82)
	rig.set_brows(0.0, 0.0)
	rig.set_mouth(0.15, 0.0, 0.0)
	rig.sync()
	if app.has_accessory("bril"):
		var gl := RbBuilder.add_glasses(rig)
		if gl != null:
			gl.position.z -= _glasses_gap(root)
	return root

## Huid van hals, armen en handen: zelfde twee huiden, mengstand en tint als het gezicht, dus de naad in de hals valt weg.
static func _body_skin_mat(f: Dictionary, head: ShaderMaterial, lite: bool) -> ShaderMaterial:
	var m: ShaderMaterial = head.duplicate()
	var da := _dir(f["a"])
	var db := _dir(f["b"])
	if lite and f["skin"] >= 50:
		da = db
	for t in ["color", "normal", "srmf"]:
		m.set_shader_parameter(["albedo_tex", "normal_tex", "srmf_tex"][["color", "normal", "srmf"].find(t)], _tex(da, "body_" + t))
	m.set_shader_parameter("roots", 0.0)
	Makeup.body(m, f)
	if not lite:
		m.set_shader_parameter("albedo_b", _tex(db, "body_color"))
		m.set_shader_parameter("normal_b", _tex(db, "body_normal"))
		m.set_shader_parameter("scatter_tex", null)
		m.set_shader_parameter("stubble", 0.0)
		m.set_shader_parameter("micro_tiling", 150.0)
	return m

func build_face(app) -> Node3D:
	var f := CreatorCat.unpack(app.face)
	var rb_id: String = RbCatalog.entry(app.model)["id"]
	var closed := rb_id in CLOSED_NECK
	var key := _shape_key(f) + ("c" if closed else "")
	if not _heads.has(key):
		var ps: PackedScene = CreatorHead.build_scene(f, true, closed)
		if ps == null:
			return null
		_remember(key, ps)
	var q := quality if quality >= 0 else Graphics.current
	var mats := _face_mats(f, q <= 0)
	var root := _hybrid(app, key, _heads[key], mats, rb_id)
	if root == null:
		return null
	_second_eye(root, mats)
	var hm: MeshInstance3D = root.find_child("Hair", true, false)
	if hm != null:                         # ook op Laag van dichtbij alle kaarten: anders gaten bij de scheiding
		hm.lod_bias = 1.0
	var body_mat: ShaderMaterial = root.get_meta("body_mat")
	body_mat.set_shader_parameter("face_skin", Vector3.ZERO)      # SkinMatch hoort bij het Rocketbox-hoofd; hier regelt skin_gain het
	var to := _tone(f)
	var from := _body_skin(app.model)
	for k in 2:
		body_mat.set_shader_parameter(["skin_gain", "skin_gain_more"][k], Vector3(to.r / from[k].r, to.g / from[k].g, to.b / from[k].b))
	if app.has_accessory("bril"):
		var gl := RbBuilder.add_glasses(root.get_meta("rig"))
		if gl != null:
			gl.position.z -= _glasses_gap(root)
	root.set_meta("person", app.name)
	return root

## Twee oogkleuren: het rechteroog krijgt zijn eigen materiaal.
static func _second_eye(root: Node, mats: Dictionary) -> void:
	if not mats.has("eye2"):
		return
	var mi: MeshInstance3D = root.find_child("Eyes", true, false)
	for s in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_name(s) == "eyeRight":
			mi.set_surface_override_material(s, mats["eye2"])

## Hoeveel verder naar voren de bril moet dan bij Rocketbox (glas 2,7 cm voor het oogmidden): bij diepliggende ogen
## komen wenkbrauwboog en wang verder uit dan het glas.
static func _glasses_gap(root: Node3D) -> float:
	var head: MeshInstance3D = root.find_child("Head", true, false)
	var skel: Skeleton3D = root.find_child("Skeleton3D", true, false)
	if head == null or skel == null:
		return 0.0
	var e := []
	for n in ["Bip01 LEye", "Bip01 REye"]:
		e.append(skel.get_bone_global_rest(root.get_meta("rig")._bi(n)).origin)
	var need := 0.0
	for v: Vector3 in head.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		for p: Vector3 in e:
			var dx := absf(v.x - p.x)
			if dx < 0.029 and absf(v.y - p.y) < 0.02 and absf(v.x - (e[0].x + e[1].x) * 0.5) > 0.013:
				need = maxf(need, v.z - p.z + dx * 0.12)
	return clampf(need + 0.0025 - 0.027, 0.0, 0.02)

# ------------------------------------------------------------------ kleuren en materialen

static func _face_avg(f: Dictionary) -> Color:
	var a: Color = CreatorHead.data("face_" + CreatorCat.FACES[f["a"]]["id"])["avg"]
	var b: Color = CreatorHead.data("face_" + CreatorCat.FACES[f["b"]]["id"])["avg"]
	return a.lerp(b, f["skin"] / 100.0)

## Gewenste gemiddelde huidkleur (lineair).
static func _tone(f: Dictionary) -> Color:
	return _face_avg(f) if int(f["tone"]) == 0 else _real((CreatorCat.SKIN_TONES[f["tone"]]["c"] as Color).srgb_to_linear())

## Van het kleurstaal in het menu naar een echte huid: ook een heel lichte huid kaatst hooguit ~40% van het licht terug. Meer
## wordt in de middagzon een wit vlak zonder vorm. Lichte tinten houden hun volgorde en krijgen iets meer kleur.
static func _real(c: Color) -> Color:
	const KNEE := 0.17
	const TOP := 0.4
	var l := c.get_luminance()
	if l <= KNEE:
		return c
	var to := KNEE + (TOP - KNEE) * (1.0 - exp(-(l - KNEE) / (TOP - KNEE)))
	var more := 1.0 + 0.35 * (l - to) / l * 2.0
	return Color(maxf(to + (c.r / l * to - to) * more, 0.0), maxf(to + (c.g / l * to - to) * more, 0.0), maxf(to + (c.b / l * to - to) * more, 0.0))

## Gemiddelde huidkleur op de lichaamstextuur (lineair): [handen, andere huid]. Zelfde voorwaarde als in de shader.
static func _body_skin(idx: int) -> Array:
	if _skin_avg.has(idx):
		return _skin_avg[idx]
	var im := _image(RbBuilder._tex(RbCatalog.dir_of(idx), "body_color"))
	var out := []
	for zones in [SKIN_HANDS, SKIN_MORE.get(RbCatalog.entry(idx)["id"], [])]:
		var s := Vector3.ZERO
		var n := 0.0
		for r: Rect2 in (zones if im != null else []):
			for i in 1600:
				var u := r.position + r.size * Vector2((i % 40 + 0.5) / 40.0, (i / 40 + 0.5) / 40.0)
				var c := im.get_pixel(int(u.x * im.get_width()), int(u.y * im.get_height())).srgb_to_linear()
				var w := smoothstep(0.0, 0.03, c.r - c.g) * smoothstep(-0.005, 0.02, c.g - c.b) * smoothstep(0.08, 0.16, c.r)
				if w > 0.6:
					s += Vector3(c.r, c.g, c.b) * w
					n += w
		out.append(Color(s.x / n, s.y / n, s.z / n) if n > 50.0 else Color(0.42, 0.25, 0.17))
	_skin_avg[idx] = out
	return out

static func _dir(i: int) -> String:
	return Catalog.DIR + "cr_" + CreatorCat.FACES[i]["id"] + "/"

static func _hair_tex(slot: String, f: Dictionary, suf: String) -> Texture2D:
	var src := CreatorCat.src_of(slot, f[slot])
	var p := CreatorCat.DIR + "hair_" + src + suf + ".res"
	return load(p) if src != "" and ResourceLoader.exists(p) else null

## Materialen voor dit gezicht (niet gedeeld: de kleuren zijn per personage). Texturen blijven gedeeld via de ResourceLoader.
static func _face_mats(f: Dictionary, lite: bool) -> Dictionary:
	var d := _materials("creator", lite).duplicate()       # tanden, schaduw in de ooghoek, natte laag
	var da := _dir(f["a"])
	var mouth: StandardMaterial3D = d["teeth"].duplicate()      # geen glans van de gezichtslampen op tong en tanden
	mouth.metallic_specular = 0.05
	mouth.roughness = 0.8
	mouth.rim_enabled = false
	d["teeth"] = mouth
	var db := _dir(f["b"])
	var sk: float = f["skin"] / 100.0
	var hair: Color = CreatorCat.HAIR_COLORS[f["hair_color"]]["c"]
	var avg := _face_avg(f)
	var to := _tone(f)
	var gain := Vector3(to.r / avg.r, to.g / avg.g, to.b / avg.b)
	if lite:
		var dn := da if sk < 0.5 else db
		var m := ShaderMaterial.new()
		m.shader = load(SKIN_LITE_SHADER)
		for t in ["albedo_tex:head_color", "normal_tex:head_normal", "srmf_tex:head_srmf"]:
			m.set_shader_parameter(t.get_slice(":", 0), _tex(dn, t.get_slice(":", 1)))
		m.set_shader_parameter("gain", gain)
		d["head"] = m
	else:
		var m := _face_skin(da, _own_color(f, "beard_color", hair))      # kleur van de stoppels
		m.set_shader_parameter("micro_tex", _tex(Catalog.dir_of("creator"), "skin_micro_normal"))
		m.set_shader_parameter("gain", gain)
		if sk > 0.0 and f["a"] != f["b"]:
			m.set_shader_parameter("blend", sk)
			m.set_shader_parameter("albedo_b", _tex(db, "head_color"))
			m.set_shader_parameter("normal_b", _tex(db, "head_normal"))
		var st: float = f["stubble"] / 100.0 * 0.75
		if int(f["beard"]) > 0 or int(f["moustache"]) > 0:
			st = maxf(st, 0.35)
		m.set_shader_parameter("stubble", st)
		m.set_shader_parameter("hairline", 0.0)
		# een lichte huid krijgt zijn vorm van schaduw en blos, een donkere van glans (anders is hij 's avonds een zwart vlak)
		var deep := 1.0 - smoothstep(0.03, 0.2, to.get_luminance())
		m.set_shader_parameter("tone", Vector3(to.r, to.g, to.b))
		# een donkere huid die veel lichter wordt gemaakt: zijn vlekjes zijn verhoudingsgewijs groter, dus juist dempen
		var lift := smoothstep(1.5, 6.0, to.get_luminance() / maxf(avg.get_luminance(), 0.001))
		m.set_shader_parameter("contrast", lerpf(lerpf(1.3, 1.1, deep), 0.7, lift))
		m.set_shader_parameter("rough_min", lerpf(0.56, 0.5, deep))       # niet lager: felle glans op neus en voorhoofd in het studiolicht
		m.set_shader_parameter("spec", lerpf(0.3, 0.38, deep))
		m.set_shader_parameter("ao_light", 0.5)
		m.set_shader_parameter("normal_depth", 1.3)
		m.set_shader_parameter("sss", 0.3)
		d["head"] = m
	if CreatorCat.hairline_src(f["hair"]) != "":         # geschoren: alleen een waas van stoppels
		d["head"].set_shader_parameter("roots", 1.0 if CreatorCat.src_of("hair", f["hair"]) != "" else 0.42)
		d["head"].set_shader_parameter("root_color", hair.darkened(0.2))
	Makeup.face(d["head"], f, func(t): return _tex(Catalog.DIR + "cr_" + Makeup.OLD + "/", t))
	d["eye"] = _eye_mat(da, int(f["eye_color"]), to)
	if int(f["eye_color2"]) > 0 and f["eye_color2"] != f["eye_color"]:
		d["eye2"] = _eye_mat(da, int(f["eye_color2"]), to)
	d["hair"] = _tinted(_hair_tex("hair", f, "_tex"), lite, hair)
	if lite:                                  # zonder de zachte tweede pas: dunnere strengen meetellen, anders vallen er gaten
		d["hair"].set_shader_parameter("alpha_cut", 0.05 if f["hair"] in [4, 5, 7] else 0.16)      # korte zijkanten zijn bijna doorzichtig
	# wenkbrauwen iets donkerder dan het hoofdhaar; grijs en blond niet te licht
	d["brows"] = _soft_card(_hair_tex("brows", f, "_tex"), Color(_dye(_own_color(f, "brow_color", hair).darkened(0.25)), 0.85))
	var beard := _own_color(f, "beard_color", hair)
	d["beard"] = _tinted(_hair_tex("beard", f, "_tex"), lite, beard)
	d["moustache"] = _tinted(_hair_tex("moustache", f, "_tex"), lite, beard)
	if int(f["highlight"]) > 0 and int(f["hair"]) > 1:
		_streaks(d["hair"], CreatorCat.HAIR_COLORS[f["highlight_color"]]["c"], f["highlight"] / 100.0)
	return d

static func _eye_mat(dir: String, color: int, skin: Color) -> ShaderMaterial:
	var eye := ShaderMaterial.new()
	eye.shader = load(EYE_SHADER)
	var dark := 1.0 - smoothstep(0.06, 0.3, skin.get_luminance())
	eye.set_shader_parameter("albedo_tex", _tex(dir, "eye_color"))
	if color > 0:
		var ic: Color = CreatorCat.EYE_COLORS[color]["c"]
		ic.s *= lerpf(1.0, 0.6, dark)          # felle kleuren lijken op een donkere huid licht te geven
		ic.v *= lerpf(1.0, 0.72, dark)
		eye.set_shader_parameter("iris", ic)
		eye.set_shader_parameter("recolor", 1.0)
	eye.set_shader_parameter("gain", lerpf(1.0, 0.62, dark))
	return eye

## Kleur van wenkbrauwen of baard: 0 = als het hoofdhaar.
static func _own_color(f: Dictionary, field: String, hair: Color) -> Color:
	return hair if int(f[field]) == 0 else CreatorCat.HAIR_COLORS[f[field] - 1]["c"]

## De haartexturen zijn grijs (midden 0,5 sRGB = de gekozen kleur).
static func _dye(c: Color) -> Color:
	var l := c.srgb_to_linear()
	l = l.lerp(Color(l.get_luminance(), l.get_luminance(), l.get_luminance()), 0.22) * 4.0      # in warm licht kleurt haar anders te rood
	return Color(l.r, l.g, l.b).linear_to_srgb()

static func _tinted(tex: Texture2D, lite: bool, c: Color) -> ShaderMaterial:
	var m := _hair_cards(tex, lite)
	var x: ShaderMaterial = m
	while x != null:
		x.set_shader_parameter("dye", _dye(c))
		x = x.next_pass as ShaderMaterial
	return m

## Highlights: een deel van de lokken in een tweede kleur.
static func _streaks(m: ShaderMaterial, c: Color, amount: float) -> void:
	while m != null:
		m.set_shader_parameter("streak_dye", _dye(c))
		m.set_shader_parameter("streak", amount)
		m = m.next_pass as ShaderMaterial
