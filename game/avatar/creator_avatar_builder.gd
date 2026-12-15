extends "metahuman_avatar_builder.gd"
## CreatorAvatarBuilder: bouwt het personage van een AvatarAppearance. Met een gemaakt gezicht (`face`) en met de
## MetaHuman-bestanden: het gemengde hoofd (CreatorHead) op het Rocketbox-lichaam `model`, met dezelfde rig als elk ander
## Rocketbox-personage. In alle andere gevallen (geen gezicht, publieke build, beschadigde data): RocketboxAvatarBuilder.

const CreatorHead = preload("creator_head.gd")
const CreatorCat = preload("creator_catalog.gd")
const EYE_SHADER := "res://game/shaders/creator_eye.gdshader"
## Bewaarde hoofden (samen met hun lichaam); een tafel heeft er hooguit zes.
const KEEP := 8

static var _heads := {}           # sleutel van het gezicht -> PackedScene (volgorde = oudste eerst)
static var _skin_avg := {}        # Rocketbox-index -> gemiddelde huidkleur van het lichaam (lineair)

static func creator_available() -> bool:
	return CreatorHead.available()

func build(app) -> Node3D:
	if app != null and app.has_face() and creator_available():
		var n := build_face(app)
		if n != null:
			return n
		push_warning("gemaakt gezicht kon niet gebouwd worden, Rocketbox-personage gebruikt")
	return _rocketbox(app)

func _rocketbox(app) -> Node3D:
	var b = RbBuilder.new()
	b.quality = quality
	return b.build(app)

## Sleutel van de vorm: alleen wat de meshes verandert (kleuren niet).
static func _shape_key(f: Dictionary) -> String:
	var k := []
	for n in ["a", "b", "eyes", "nose", "mouth", "jaw", "head", "brows", "hair", "beard", "moustache"]:
		k.append(f[n])
	k.append(1 if int(f["stubble"]) > 0 else 0)
	return "cr" + str(k)

func build_face(app) -> Node3D:
	var f := CreatorCat.unpack(app.face)
	var key := _shape_key(f)
	if not _heads.has(key):
		var ps := CreatorHead.build_scene(f)
		if ps == null:
			return null
		while _heads.size() >= KEEP:
			var old: String = _heads.keys()[0]
			_heads.erase(old)
			for g in _grafts.keys():
				if String(g).begins_with(old + "|"):
					_grafts.erase(g)
		_heads[key] = ps
	var q := quality if quality >= 0 else Graphics.current
	var root := _hybrid(app, key, _heads[key], _face_mats(f, q <= 0), RbCatalog.entry(app.model)["id"])
	if root == null:
		return null
	var body_mat: ShaderMaterial = root.get_meta("body_mat")
	var to := _tone(f)
	var from := _body_skin(app.model)
	body_mat.set_shader_parameter("skin_gain", Vector3(to.r / from.r, to.g / from.g, to.b / from.b))
	if app.has_accessory("bril"):
		RbBuilder.add_glasses(root.get_meta("rig"))
	root.set_meta("person", app.name)
	return root

# ------------------------------------------------------------------ kleuren en materialen

static func _face_avg(f: Dictionary) -> Color:
	var a: Color = CreatorHead.data("face_" + CreatorCat.FACES[f["a"]]["id"])["avg"]
	var b: Color = CreatorHead.data("face_" + CreatorCat.FACES[f["b"]]["id"])["avg"]
	return a.lerp(b, f["skin"] / 100.0)

## Gewenste gemiddelde huidkleur (lineair).
static func _tone(f: Dictionary) -> Color:
	return _face_avg(f) if int(f["tone"]) == 0 else (CreatorCat.SKIN_TONES[f["tone"]]["c"] as Color).srgb_to_linear()

## Gemiddelde huidkleur van de handen en hals op de lichaamstextuur, met hetzelfde masker als rocketbox_common.gdshaderinc.
static func _body_skin(idx: int) -> Color:
	if _skin_avg.has(idx):
		return _skin_avg[idx]
	var im := _image(RbBuilder._tex(RbCatalog.dir_of(idx), "body_color"))
	var s := Vector3.ZERO
	var n := 0.0
	if im != null:
		im = im.duplicate()
		im.resize(128, 128, Image.INTERPOLATE_BILINEAR)
		for y in 128:
			for x in 128:
				var c := im.get_pixel(x, y).srgb_to_linear()
				var w := _skin_mask(c)
				if w > 0.6:
					s += Vector3(c.r, c.g, c.b) * w
					n += w
	var o := Color(s.x / n, s.y / n, s.z / n) if n > 20.0 else Color(0.42, 0.25, 0.17)
	_skin_avg[idx] = o
	return o

static func _skin_mask(c: Color) -> float:
	var mx := maxf(c.r, maxf(c.g, c.b))
	var sat := (mx - minf(c.r, minf(c.g, c.b))) / maxf(mx, 0.0001)
	var rg := c.r - c.g
	var gb := c.g - c.b
	return smoothstep(-0.01, 0.03, rg - gb * 0.8) * smoothstep(0.0, 0.03, rg) * smoothstep(-0.03, 0.01, gb) * smoothstep(0.1, 0.2, sat) \
		* (1.0 - smoothstep(0.68, 0.8, sat)) * smoothstep(0.12, 0.2, mx)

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
	var db := _dir(f["b"])
	var sk: float = f["skin"] / 100.0
	var hair: Color = CreatorCat.HAIR_COLORS[f["hair_color"]]["c"]
	var avg := _face_avg(f)
	var to := _tone(f)
	var gain := Vector3(to.r / avg.r, to.g / avg.g, to.b / avg.b)
	if lite:
		var m := _skin(da if sk < 0.5 else db, "head", true)
		m.albedo_color = Color(gain.x, gain.y, gain.z).linear_to_srgb()
		d["head"] = m
	else:
		var m := _face_skin(da, hair)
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
		if CreatorCat.src_of("hair", f["hair"]) == "" and CreatorCat.hairline_src(f["hair"]) != "":
			m.set_shader_parameter("hairline", 0.8)
		d["head"] = m
	var eye := ShaderMaterial.new()
	eye.shader = load(EYE_SHADER)
	eye.set_shader_parameter("albedo_tex", _tex(da, "eye_color"))
	if int(f["eye_color"]) > 0:
		eye.set_shader_parameter("iris", CreatorCat.EYE_COLORS[f["eye_color"]]["c"])
		eye.set_shader_parameter("recolor", 1.0)
	d["eye"] = eye
	d["hair"] = _tinted(_hair_tex("hair", f, "_tex"), lite, hair)
	var hm := _alpha_card(_hair_tex("hair", f, "_helm"), _dye(hair), 0.0)
	hm.roughness = 0.85
	hm.metallic_specular = 0.2
	hm.render_priority = -1
	d["helmet"] = hm
	# wenkbrauwen iets donkerder dan het hoofdhaar; grijs en blond niet te licht
	d["brows"] = _soft_card(_hair_tex("brows", f, "_tex"), Color(_dye(hair.darkened(0.25)), 0.85))
	d["beard"] = _tinted(_hair_tex("beard", f, "_tex"), lite, hair)
	d["moustache"] = _tinted(_hair_tex("moustache", f, "_tex"), lite, hair)
	return d

## De haartexturen zijn grijs (midden 0,5 sRGB = de gekozen kleur).
static func _dye(c: Color) -> Color:
	var l := c.srgb_to_linear() * 4.6
	return Color(l.r, l.g, l.b).linear_to_srgb()

static func _tinted(tex: Texture2D, lite: bool, c: Color) -> ShaderMaterial:
	var m := _hair_cards(tex, lite)
	var x: ShaderMaterial = m
	while x != null:
		x.set_shader_parameter("dye", _dye(c))
		x = x.next_pass as ShaderMaterial
	return m
