extends RefCounted
## CreatorRandom: de secties van de character creator (welke velden horen waar), en per sectie een willekeurige keuze die bij de
## rest past. Alles rond een gewoon gezicht: meestal kleine afwijkingen, één of twee trekken die opvallen, haar- en oogkleur
## die bij de huid horen, grijs bij de leeftijd. Pure data, geen meshes.

const Cat = preload("creator_catalog.gd")

## De volgorde is die van de tabs in het scherm.
const SECTIONS := [
	{"id": "face", "desc": "Face", "fields": ["a", "b", "eyes", "nose", "mouth", "jaw", "head", "eye_size", "eye_space", "eye_tilt", "brow_height", "nose_width",
		"nose_length", "nose_bridge", "mouth_width", "lip_full", "jaw_width", "chin_length", "cheek", "face_width", "ear_size"]},
	{"id": "skin", "desc": "Skin", "fields": ["tone", "skin", "eye_color", "eye_color2", "age", "freckles", "mark", "mark_place"]},
	{"id": "makeup", "desc": "Make-up", "fields": ["shadow_color", "shadow", "liner", "lip_color", "lip_gloss", "blush", "nails"]},
	{"id": "hair", "desc": "Hair", "fields": ["hair", "hair_color", "highlight_color", "highlight", "brows", "brow_color", "beard", "moustache", "beard_color", "stubble"]},
	{"id": "body", "desc": "Body", "fields": ["build", "height", "shoulders"]},
	{"id": "outfit", "desc": "Outfit", "fields": ["outfit", "outfit_color", "pattern", "accent_color"]},
	{"id": "accessories", "desc": "Accessories", "fields": []},
]

## Huidtint (plek in SKIN_TONES) die het dichtst bij de eigen huid van elk basishoofd ligt.
const NATURAL_TONE := [3, 2, 8, 3, 8, 3]
const FEM_HAIR := [4, 5, 8, 9, 10, 10, 11, 12, 12, 13, 14, 14]
const MASC_HAIR := [1, 2, 2, 2, 3, 3, 3, 4, 4, 5]
## Gewichten over HAIR_COLORS voor een lichte, middelste en donkere huid.
const HAIR_FOR := [[10, 20, 22, 10, 6, 5, 13, 11, 3, 0, 0], [40, 33, 15, 7, 3, 0, 2, 0, 0, 0, 0], [62, 28, 7, 0, 3, 0, 0, 0, 0, 0, 0]]
## Lichtere kleur voor highlights, per haarkleur.
const LIGHTER := [2, 3, 6, 5, 5, 7, 7, 8, 8, 10, 8]

static func fields(id: String) -> Array:
	for s in SECTIONS:
		if s["id"] == id:
			return s["fields"]
	return []

## Een heel gezicht met lichaam en kleding.
static func face(rng: RandomNumberGenerator) -> Array:
	var f := {}
	for p in Cat.PARAMS:
		f[p[0]] = Cat.neutral(p[0])
	f["a"] = rng.randi() % Cat.FACES.size()
	_face(rng, f)
	_skin(rng, f)
	_hair(rng, f)
	_makeup(rng, f)
	_body(rng, f)
	_outfit(rng, f)
	return Cat.pack(f)

## Alleen sectie `id` van gezicht `face` opnieuw; de rest blijft. Het basishoofd blijft van hetzelfde geslacht.
static func section(rng: RandomNumberGenerator, id: String, from: Array) -> Array:
	var f := Cat.unpack(from)
	match id:
		"face":
			var fr: String = Cat.FACES[f["a"]]["frame"]
			var l := range(Cat.FACES.size()).filter(func(i): return Cat.FACES[i]["frame"] == fr)
			f["a"] = l[rng.randi() % l.size()]
			_face(rng, f)
		"skin": _skin(rng, f)
		"makeup": _makeup(rng, f, true)
		"hair": _hair(rng, f)
		"body": _body(rng, f)
		"outfit": _outfit(rng, f)
	return Cat.pack(f)

static func _fem(f: Dictionary) -> bool:
	return Cat.FACES[f["a"]]["frame"] == "f"

static func _near(rng: RandomNumberGenerator, mid: float, sd: float, lo: int, hi: int) -> int:
	return clampi(roundi(rng.randfn(mid, sd)), lo, hi)

static func _weighted(rng: RandomNumberGenerator, w: Array) -> int:
	var sum := 0
	for x in w:
		sum += x
	var r := rng.randi() % sum
	for i in w.size():
		r -= w[i]
		if r < 0:
			return i
	return 0

## Hoe donker de huid is, als plek in SKIN_TONES.
static func depth(f: Dictionary) -> float:
	if int(f["tone"]) > 0:
		return f["tone"]
	return lerpf(NATURAL_TONE[f["a"]], NATURAL_TONE[f["b"]], f["skin"] / 100.0)

static func _face(rng: RandomNumberGenerator, f: Dictionary) -> void:
	f["b"] = rng.randi() % Cat.FACES.size()
	# een heel ander gezicht van het andere geslacht mengt, maar niet verder dan ruim een derde
	var top := 100 if Cat.FACES[f["a"]]["frame"] == Cat.FACES[f["b"]]["frame"] else 38
	var mid := rng.randf_range(0.2, 0.8) * top
	for k in Cat.REGIONS:
		f[k] = clampi(int(mid + rng.randf_range(-28, 28)), 0, top)
	for k in Cat.SHAPE_KEYS:
		f[k] = _near(rng, 50, 10, 25, 75)
	for i in rng.randi_range(1, 2):              # wat dit gezicht eigen maakt
		var k: String = Cat.SHAPE_KEYS[rng.randi() % Cat.SHAPE_KEYS.size()]
		f[k] = _near(rng, 50, 24, 12, 88)
	# kaak en gezicht zijn meestal samen breed of smal
	f["jaw_width"] = clampi(roundi(f["jaw_width"] * 0.6 + f["face_width"] * 0.4), 12, 88)

static func _skin(rng: RandomNumberGenerator, f: Dictionary) -> void:
	f["skin"] = clampi(int(f["head"]) + rng.randi_range(-25, 25), 0, 100 if Cat.FACES[f["a"]]["frame"] == Cat.FACES[f["b"]]["frame"] else 38)
	var own := lerpf(NATURAL_TONE[f["a"]], NATURAL_TONE[f["b"]], f["skin"] / 100.0)
	f["tone"] = 0 if rng.randf() < 0.6 else _near(rng, own, 1.1, 1, Cat.SKIN_TONES.size() - 1)
	var d := depth(f)
	if rng.randf() < 0.35:
		f["eye_color"] = 0
	elif d >= 6.0:
		f["eye_color"] = [1, 1, 1, 2, 2, 3][rng.randi() % 6]
	elif d >= 4.0:
		f["eye_color"] = [1, 2, 2, 3, 4, 5][rng.randi() % 6]
	else:
		f["eye_color"] = [1, 2, 4, 5, 6, 6, 7, 8][rng.randi() % 8]
	f["eye_color2"] = 0 if rng.randf() > 0.015 else [2, 4, 5, 6][rng.randi() % 4]
	var old: bool = Cat.FACES[f["a"]]["id"] == "walter"        # is al oud
	var r := rng.randf()
	f["age"] = rng.randi_range(0, 12) if r < 0.6 or old else (rng.randi_range(12, 45) if r < 0.87 else rng.randi_range(45, 85))
	var red: bool = int(f["hair_color"]) in [4, 5]
	var chance := 0.6 if red and d < 5.0 else (0.22 if d < 4.5 else 0.05)
	f["freckles"] = rng.randi_range(15, 75 if red else 50) if rng.randf() < chance else 0
	f["mark"] = 0 if rng.randf() > 0.13 else [1, 1, 1, 2, 2, 4, 4, 6][rng.randi() % 8]
	f["mark_place"] = rng.randi() % Cat.MARK_PLACES.size() if int(f["mark"]) > 0 else 0

static func _hair(rng: RandomNumberGenerator, f: Dictionary) -> void:
	var fem := _fem(f)
	var d := depth(f)
	var grey: bool = rng.randf() < (0.7 if Cat.FACES[f["a"]]["id"] == "walter" else clampf((int(f["age"]) - 35) / 60.0, 0.0, 0.7))
	f["hair_color"] = 9 + rng.randi() % 2 if grey else _weighted(rng, HAIR_FOR[0 if d < 4.0 else (1 if d < 6.5 else 2)])
	var l: Array = (FEM_HAIR if fem else MASC_HAIR).duplicate()
	if d >= 6.0:                                # kroeshaar vooral bij een donkere huid
		l = [6, 6, 6, 4, 8, 9, 12, 13, 14] if fem else [0, 1, 6, 6, 6, 7, 7, 7, 7, 2, 2, 3]
	elif not fem:
		l += [7] if d >= 4.0 else [0]
	f["hair"] = l[rng.randi() % l.size()]
	f["highlight"] = 0
	f["highlight_color"] = 0
	if not grey and int(f["hair"]) > 1 and rng.randf() < (0.22 if fem else 0.05):
		f["highlight"] = rng.randi_range(20, 60)
		f["highlight_color"] = LIGHTER[f["hair_color"]]
	f["brows"] = [2, 2, 3, 1][rng.randi() % 4] if fem else [1, 1, 4, 2][rng.randi() % 4]
	f["brow_color"] = 7 if int(f["hair_color"]) in [7, 8] and rng.randf() < 0.6 else 0      # blond haar, donkerblonde wenkbrauwen
	f["beard"] = 0
	f["moustache"] = 0
	f["beard_color"] = 0
	f["stubble"] = 0
	if not fem:
		f["beard"] = [1, 1, 2][rng.randi() % 3] if rng.randf() < 0.3 else 0
		f["moustache"] = 1 if f["beard"] == 1 or rng.randf() < 0.07 else 0
		f["stubble"] = rng.randi() % 60

## Vrouwen meestal licht opgemaakt; mannen alleen als de speler er zelf om vraagt (`asked`).
static func _makeup(rng: RandomNumberGenerator, f: Dictionary, asked := false) -> void:
	for k in fields("makeup"):
		f[k] = 0
	if not asked and (not _fem(f) or rng.randf() < 0.3):
		return
	if rng.randf() < 0.65:
		f["shadow_color"] = [1, 1, 2, 2, 3, 4, 8, 5, 7, 6][rng.randi() % 10]
		f["shadow"] = rng.randi_range(25, 70)
	f["liner"] = rng.randi_range(20, 75) if rng.randf() < 0.65 else 0
	if rng.randf() < 0.75:
		f["lip_color"] = [1, 1, 2, 2, 3, 4, 4, 5, 6, 7][rng.randi() % 10]
	f["lip_gloss"] = rng.randi_range(10, 60) if rng.randf() < 0.5 else 0
	f["blush"] = rng.randi_range(10, 45) if rng.randf() < 0.6 else 0
	f["nails"] = 1 + rng.randi() % (Cat.NAIL_COLORS.size() - 1) if rng.randf() < 0.55 else 0

static func _body(rng: RandomNumberGenerator, f: Dictionary) -> void:
	f["build"] = _near(rng, Cat.DEFAULT_BUILD[Cat.FACES[f["a"]]["frame"]], 20.0, 0, 100)
	f["height"] = _near(rng, 50, 20, 5, 95)
	f["shoulders"] = _near(rng, 50, 16, 10, 90)

static func _outfit(rng: RandomNumberGenerator, f: Dictionary) -> void:
	f["outfit"] = 1 + rng.randi() % Cat.OUTFITS[Cat.FACES[f["a"]]["frame"]].size()
	f["outfit_color"] = rng.randi() % Cat.OUTFIT_COLORS.size() if rng.randf() < 0.6 else 0
	f["pattern"] = 0
	f["accent_color"] = 0
