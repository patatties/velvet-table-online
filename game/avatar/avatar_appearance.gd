extends RefCounted
## AvatarAppearance: pure data (geen nodes, geen meshes) die beschrijft hoe een speler eruitziet.
## Serialiseerbaar naar een Dictionary (opslag) en naar een compacte "wire"-vorm (netwerk), altijd gevalideerd:
## onbekende sleutels vallen weg, onbekende of ongeldige waarden worden vervangen door de standaardwaarde.
## Een AvatarBuilder (procedureel nu, later glTF-personages) bouwt hieruit een Node3D.

const MAX_NAME := 20

const FRAMES := ["m", "f"]
const FRAME_NAMES := ["Mannelijk model", "Vrouwelijk model"]
const BUILDS := ["slank", "atletisch", "stevig"]
const BUILD_NAMES := ["Slank", "Atletisch", "Stevig"]
const FACE_SHAPES := ["ovaal", "hartvorm", "vierkant", "lang"]
const FACE_SHAPE_NAMES := ["Ovaal", "Hartvormig", "Vierkant", "Lang"]
const HAIR_STYLES := ["kaal", "kortgeknipt", "zijscheiding", "achterover", "krullen", "golvend", "paardenstaart", "knot", "bob", "pixie"]
const HAIR_STYLE_NAMES := ["Kaal", "Kortgeknipt", "Zijscheiding", "Achterover gekamd", "Krullen", "Lang golvend", "Paardenstaart", "Knot", "Bob", "Pixie"]
const FACIAL_HAIR := ["geen", "stoppels", "snor", "baard", "sik"]
const FACIAL_HAIR_NAMES := ["Geen", "Stoppels", "Snor", "Volle baard", "Sik"]
const OUTFITS := ["smoking", "linnen", "cocktail", "casual"]
const OUTFIT_NAMES := ["Smoking", "Linnen zomerpak", "Cocktailjurk", "Casual chic"]
const ACCESSORIES := ["bril", "horloge", "hoed", "ketting"]
const ACCESSORY_NAMES := ["Bril", "Horloge", "Hoed", "Ketting"]

const SKIN_NAMES := ["Porselein", "Licht", "Olijf", "Goudbruin", "Karamel", "Bruin", "Donkerbruin", "Ebbenhout"]
const SKIN_COLORS := [
	Color(0.93, 0.78, 0.69), Color(0.87, 0.69, 0.57), Color(0.78, 0.60, 0.46), Color(0.67, 0.47, 0.33),
	Color(0.56, 0.38, 0.26), Color(0.44, 0.29, 0.20), Color(0.33, 0.21, 0.15), Color(0.24, 0.15, 0.11)]
const HAIR_COLOR_NAMES := ["Zwart", "Donkerbruin", "Bruin", "Kastanje", "Koper", "Donkerblond", "Blond", "Platina", "Grijs", "Zilver"]
const HAIR_COLORS := [
	Color(0.035, 0.03, 0.03), Color(0.09, 0.06, 0.045), Color(0.19, 0.12, 0.075), Color(0.30, 0.13, 0.07), Color(0.50, 0.22, 0.10),
	Color(0.42, 0.31, 0.17), Color(0.68, 0.52, 0.30), Color(0.82, 0.78, 0.68), Color(0.46, 0.46, 0.47), Color(0.74, 0.75, 0.78)]
const OUTFIT_COLOR_NAMES := ["Middernacht", "Zwart", "Marine", "Bordeaux", "Flessengroen", "Ivoor", "Zand", "Taupe", "Antraciet", "Champagne"]
const OUTFIT_COLORS := [
	Color(0.035, 0.045, 0.10), Color(0.03, 0.03, 0.035), Color(0.06, 0.09, 0.19), Color(0.25, 0.035, 0.075), Color(0.04, 0.16, 0.11),
	Color(0.86, 0.82, 0.72), Color(0.62, 0.52, 0.38), Color(0.34, 0.29, 0.26), Color(0.13, 0.14, 0.16), Color(0.72, 0.60, 0.42)]
const EYE_COLOR_NAMES := ["Bruin", "Hazel", "Groen", "Blauw", "Grijs"]
const EYE_COLORS := [Color(0.20, 0.10, 0.05), Color(0.38, 0.25, 0.09), Color(0.16, 0.34, 0.20), Color(0.18, 0.32, 0.52), Color(0.40, 0.44, 0.48)]

## Wire-sleutels (netwerk): korte namen, alleen ints (behalve n).
const WIRE_INT_KEYS := ["fr", "bd", "sk", "hs", "hc", "fh", "of", "oc", "ac", "ey", "fs"]

var name := "Speler"
var frame := "m"
var build := "atletisch"
var skin := 2
var face_shape := "ovaal"
var eye_color := 0
var hair_style := "zijscheiding"
var hair_color := 1
var facial_hair := "geen"
var outfit := "smoking"
var outfit_color := 0
var accessories: Array = []

func _init(d: Dictionary = {}) -> void:
	if not d.is_empty():
		apply_dict(d)

# ------------------------------------------------------------------ validatie

static func clean_name(s) -> String:
	if typeof(s) != TYPE_STRING:
		return "Speler"
	var out := ""
	for ch in String(s):
		var c := ch.unicode_at(0)
		if c < 32 or c == 127 or (c >= 0x200B and c <= 0x200F) or (c >= 0x202A and c <= 0x202E):
			continue
		out += ch
	out = out.strip_edges().left(MAX_NAME)
	return out if out != "" else "Speler"

static func _pick(v, options: Array, fallback: String) -> String:
	if typeof(v) == TYPE_STRING and options.has(v):
		return v
	return fallback

static func _idx(v, count: int, fallback: int) -> int:
	if typeof(v) == TYPE_INT and v >= 0 and v < count:
		return v
	if typeof(v) == TYPE_FLOAT and v == floorf(v) and v >= 0 and v < count:
		return int(v)
	return fallback

## Vult de velden uit een Dictionary. Alleen bekende sleutels en geldige waarden tellen; de rest blijft zoals het was.
func apply_dict(d: Dictionary) -> void:
	if d.has("name"):
		name = clean_name(d["name"])
	frame = _pick(d.get("frame"), FRAMES, frame)
	build = _pick(d.get("build"), BUILDS, build)
	skin = _idx(d.get("skin"), SKIN_COLORS.size(), skin)
	face_shape = _pick(d.get("face_shape"), FACE_SHAPES, face_shape)
	eye_color = _idx(d.get("eye_color"), EYE_COLORS.size(), eye_color)
	hair_style = _pick(d.get("hair_style"), HAIR_STYLES, hair_style)
	hair_color = _idx(d.get("hair_color"), HAIR_COLORS.size(), hair_color)
	facial_hair = _pick(d.get("facial_hair"), FACIAL_HAIR, facial_hair)
	outfit = _pick(d.get("outfit"), OUTFITS, outfit)
	outfit_color = _idx(d.get("outfit_color"), OUTFIT_COLORS.size(), outfit_color)
	if d.has("accessories") and typeof(d["accessories"]) == TYPE_ARRAY:
		var acc: Array = []
		for a in ACCESSORIES:
			if d["accessories"].has(a):
				acc.append(a)
		accessories = acc

static func from_dict(d) -> RefCounted:
	var a = load("res://game/avatar/avatar_appearance.gd").new()
	if typeof(d) == TYPE_DICTIONARY:
		a.apply_dict(d)
	return a

func to_dict() -> Dictionary:
	return {"name": name, "frame": frame, "build": build, "skin": skin, "face_shape": face_shape, "eye_color": eye_color,
		"hair_style": hair_style, "hair_color": hair_color, "facial_hair": facial_hair, "outfit": outfit,
		"outfit_color": outfit_color, "accessories": accessories.duplicate()}

func duplicate_app() -> RefCounted:
	return from_dict(to_dict())

func equals(o) -> bool:
	return o != null and to_dict() == o.to_dict()

# ------------------------------------------------------------------ netwerkvorm

func to_wire() -> Dictionary:
	var ac := 0
	for i in ACCESSORIES.size():
		if accessories.has(ACCESSORIES[i]):
			ac |= 1 << i
	return {"n": name, "fr": FRAMES.find(frame), "bd": BUILDS.find(build), "sk": skin, "hs": HAIR_STYLES.find(hair_style),
		"hc": hair_color, "fh": FACIAL_HAIR.find(facial_hair), "of": OUTFITS.find(outfit), "oc": outfit_color,
		"ac": ac, "ey": eye_color, "fs": FACE_SHAPES.find(face_shape)}

## Schone wire-vorm uit willekeurige invoer (nooit objecten, alleen bekende sleutels, bereiken gecontroleerd).
## Ongeldige velden vallen terug op de standaardwaarde. Geeft {} als de invoer geen Dictionary is.
static func sanitize_wire(w) -> Dictionary:
	if typeof(w) != TYPE_DICTIONARY:
		return {}
	return from_wire(w).to_wire()

static func from_wire(w) -> RefCounted:
	var a = load("res://game/avatar/avatar_appearance.gd").new()
	if typeof(w) != TYPE_DICTIONARY:
		return a
	a.name = clean_name(w.get("n", "Speler"))
	a.frame = FRAMES[_idx(w.get("fr"), FRAMES.size(), FRAMES.find(a.frame))]
	a.build = BUILDS[_idx(w.get("bd"), BUILDS.size(), BUILDS.find(a.build))]
	a.skin = _idx(w.get("sk"), SKIN_COLORS.size(), a.skin)
	a.hair_style = HAIR_STYLES[_idx(w.get("hs"), HAIR_STYLES.size(), HAIR_STYLES.find(a.hair_style))]
	a.hair_color = _idx(w.get("hc"), HAIR_COLORS.size(), a.hair_color)
	a.facial_hair = FACIAL_HAIR[_idx(w.get("fh"), FACIAL_HAIR.size(), 0)]
	a.outfit = OUTFITS[_idx(w.get("of"), OUTFITS.size(), OUTFITS.find(a.outfit))]
	a.outfit_color = _idx(w.get("oc"), OUTFIT_COLORS.size(), a.outfit_color)
	a.eye_color = _idx(w.get("ey"), EYE_COLORS.size(), a.eye_color)
	a.face_shape = FACE_SHAPES[_idx(w.get("fs"), FACE_SHAPES.size(), FACE_SHAPES.find(a.face_shape))]
	var ac = w.get("ac")
	if typeof(ac) == TYPE_INT and ac >= 0 and ac < (1 << ACCESSORIES.size()):
		a.accessories = []
		for i in ACCESSORIES.size():
			if ac & (1 << i):
				a.accessories.append(ACCESSORIES[i])
	return a

# ------------------------------------------------------------------ afgeleide kleuren

func skin_color() -> Color:
	return SKIN_COLORS[skin]

func hair_col() -> Color:
	return HAIR_COLORS[hair_color]

func cloth_color() -> Color:
	return OUTFIT_COLORS[outfit_color]

func eye_col() -> Color:
	return EYE_COLORS[eye_color]

func has_accessory(a: String) -> bool:
	return accessories.has(a)

func is_feminine() -> bool:
	return frame == "f"

## Stabiele sleutel voor caches en vergelijkingen.
func key() -> String:
	return JSON.stringify(to_wire())

# ------------------------------------------------------------------ willekeur

## Willekeurig personage (de opgegeven rng maakt het reproduceerbaar). Houdt rekening met wat bij elkaar past.
static func random_look(rng: RandomNumberGenerator, keep_name := "") -> RefCounted:
	var a = load("res://game/avatar/avatar_appearance.gd").new()
	a.name = keep_name if keep_name != "" else "Speler"
	a.frame = FRAMES[rng.randi() % 2]
	a.build = BUILDS[rng.randi() % 3]
	a.skin = rng.randi() % SKIN_COLORS.size()
	a.face_shape = FACE_SHAPES[rng.randi() % FACE_SHAPES.size()]
	a.eye_color = rng.randi() % EYE_COLORS.size()
	var fem: bool = a.frame == "f"
	var styles: Array = ["krullen", "golvend", "paardenstaart", "knot", "bob", "pixie", "achterover", "zijscheiding"] if fem \
		else ["kaal", "kortgeknipt", "zijscheiding", "achterover", "krullen", "knot"]
	a.hair_style = styles[rng.randi() % styles.size()]
	# donkere huid past vaker bij donker haar
	a.hair_color = rng.randi() % (HAIR_COLORS.size() if a.skin < 3 else 5)
	a.facial_hair = "geen" if fem else FACIAL_HAIR[rng.randi() % FACIAL_HAIR.size()]
	if a.hair_style == "kaal" and a.facial_hair == "geen" and not fem:
		a.facial_hair = "stoppels"
	a.outfit = OUTFITS[rng.randi() % OUTFITS.size()]
	a.outfit_color = rng.randi() % OUTFIT_COLORS.size()
	a.accessories = []
	for acc in ACCESSORIES:
		if rng.randf() < 0.3:
			a.accessories.append(acc)
	return a

# ------------------------------------------------------------------ presets

## Acht kant-en-klare personages. De namen zijn ook de namen van de bots aan tafel.
static func presets() -> Array:
	var P := [
		{"name": "Marlène", "frame": "f", "build": "slank", "skin": 1, "face_shape": "hartvorm", "eye_color": 3,
			"hair_style": "golvend", "hair_color": 3, "facial_hair": "geen", "outfit": "cocktail", "outfit_color": 3, "accessories": ["ketting"]},
		{"name": "Victor", "frame": "m", "build": "atletisch", "skin": 2, "face_shape": "vierkant", "eye_color": 1,
			"hair_style": "achterover", "hair_color": 9, "facial_hair": "stoppels", "outfit": "smoking", "outfit_color": 1, "accessories": ["horloge"]},
		{"name": "Isa", "frame": "f", "build": "atletisch", "skin": 3, "face_shape": "ovaal", "eye_color": 0,
			"hair_style": "bob", "hair_color": 0, "facial_hair": "geen", "outfit": "casual", "outfit_color": 7, "accessories": ["bril"]},
		{"name": "Bruno", "frame": "m", "build": "stevig", "skin": 5, "face_shape": "vierkant", "eye_color": 0,
			"hair_style": "kaal", "hair_color": 0, "facial_hair": "baard", "outfit": "linnen", "outfit_color": 6, "accessories": ["horloge", "hoed"]},
		{"name": "Dolores", "frame": "f", "build": "slank", "skin": 6, "face_shape": "lang", "eye_color": 0,
			"hair_style": "krullen", "hair_color": 0, "facial_hair": "geen", "outfit": "cocktail", "outfit_color": 4, "accessories": ["ketting"]},
		{"name": "Casper", "frame": "m", "build": "slank", "skin": 0, "face_shape": "lang", "eye_color": 4,
			"hair_style": "zijscheiding", "hair_color": 5, "facial_hair": "geen", "outfit": "casual", "outfit_color": 2, "accessories": ["bril"]},
		{"name": "Yara", "frame": "f", "build": "stevig", "skin": 4, "face_shape": "ovaal", "eye_color": 1,
			"hair_style": "paardenstaart", "hair_color": 1, "facial_hair": "geen", "outfit": "linnen", "outfit_color": 5, "accessories": ["horloge"]},
		{"name": "Kenji", "frame": "m", "build": "atletisch", "skin": 1, "face_shape": "hartvorm", "eye_color": 0,
			"hair_style": "knot", "hair_color": 0, "facial_hair": "sik", "outfit": "smoking", "outfit_color": 0, "accessories": []},
	]
	var out: Array = []
	for d in P:
		out.append(from_dict(d))
	return out

static func preset_names() -> Array:
	var out: Array = []
	for p in presets():
		out.append(p.name)
	return out

## Preset op naam (voor bots), of null.
static func preset_by_name(n: String):
	for p in presets():
		if p.name == n:
			return p
	return null
