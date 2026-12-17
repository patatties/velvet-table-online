extends RefCounted
## AvatarAppearance: pure data (geen nodes, geen meshes) die beschrijft hoe een speler eruitziet.
## Serialiseerbaar naar een Dictionary (opslag) en naar een compacte "wire"-vorm (netwerk), altijd gevalideerd:
## onbekende sleutels vallen weg, onbekende of ongeldige waarden worden vervangen door de standaardwaarde.
## Een AvatarBuilder bouwt hieruit een Node3D: standaard een realistisch Rocketbox-personage (veld `model`, zie
## rocketbox_catalog.gd); de overige uiterlijk-velden zijn er voor de procedurele fallback (model = -1).

const MAX_NAME := 20

const FRAMES := ["m", "f"]
const FRAME_NAMES := ["Male model", "Female model"]
const BUILDS := ["slank", "atletisch", "stevig"]
const BUILD_NAMES := ["Slim", "Athletic", "Sturdy"]
const FACE_SHAPES := ["ovaal", "hartvorm", "vierkant", "lang"]
const FACE_SHAPE_NAMES := ["Oval", "Heart-shaped", "Square", "Long"]
const HAIR_STYLES := ["kaal", "kortgeknipt", "zijscheiding", "achterover", "krullen", "golvend", "paardenstaart", "knot", "bob", "pixie"]
const HAIR_STYLE_NAMES := ["Bald", "Cropped", "Side part", "Slicked back", "Curls", "Long wavy", "Ponytail", "Bun", "Bob", "Pixie"]
const FACIAL_HAIR := ["geen", "stoppels", "snor", "baard", "sik"]
const FACIAL_HAIR_NAMES := ["None", "Stubble", "Moustache", "Full beard", "Goatee"]
const OUTFITS := ["smoking", "linnen", "cocktail", "casual"]
const OUTFIT_NAMES := ["Tuxedo", "Linen summer suit", "Cocktail dress", "Casual chic"]
const ACCESSORIES := ["bril", "horloge", "hoed", "ketting"]
static func accessory_names() -> Array:
	return [TranslationServer.translate("Glasses"), TranslationServer.translate("Watch"), TranslationServer.translate("Hat"), TranslationServer.translate("Necklace")]

const SKIN_NAMES := ["Porcelain", "Light", "Olive", "Golden tan", "Caramel", "Brown", "Dark brown", "Ebony"]
const SKIN_COLORS := [
	Color(0.93, 0.78, 0.69), Color(0.87, 0.69, 0.57), Color(0.78, 0.60, 0.46), Color(0.67, 0.47, 0.33),
	Color(0.56, 0.38, 0.26), Color(0.44, 0.29, 0.20), Color(0.33, 0.21, 0.15), Color(0.24, 0.15, 0.11)]
const HAIR_COLOR_NAMES := ["Black", "Dark brown", "Brown", "Chestnut", "Copper", "Dark blonde", "Blonde", "Platinum", "Grey", "Silver"]
const HAIR_COLORS := [
	Color(0.035, 0.03, 0.03), Color(0.09, 0.06, 0.045), Color(0.19, 0.12, 0.075), Color(0.30, 0.13, 0.07), Color(0.50, 0.22, 0.10),
	Color(0.42, 0.31, 0.17), Color(0.68, 0.52, 0.30), Color(0.82, 0.78, 0.68), Color(0.46, 0.46, 0.47), Color(0.74, 0.75, 0.78)]
const OUTFIT_COLOR_NAMES := ["Midnight", "Black", "Navy", "Burgundy", "Bottle green", "Ivory", "Sand", "Taupe", "Charcoal", "Champagne"]
const OUTFIT_COLORS := [
	Color(0.035, 0.045, 0.10), Color(0.03, 0.03, 0.035), Color(0.06, 0.09, 0.19), Color(0.25, 0.035, 0.075), Color(0.04, 0.16, 0.11),
	Color(0.86, 0.82, 0.72), Color(0.62, 0.52, 0.38), Color(0.34, 0.29, 0.26), Color(0.13, 0.14, 0.16), Color(0.72, 0.60, 0.42)]
const EYE_COLOR_NAMES := ["Brown", "Hazel", "Green", "Blue", "Grey"]
const EYE_COLORS := [Color(0.20, 0.10, 0.05), Color(0.38, 0.25, 0.09), Color(0.16, 0.34, 0.20), Color(0.18, 0.32, 0.52), Color(0.40, 0.44, 0.48)]

## Wire-sleutels (netwerk): korte namen, alleen ints (behalve n).
const WIRE_INT_KEYS := ["md", "fr", "bd", "sk", "hs", "hc", "fh", "of", "oc", "ac", "ey", "fs", "vc"]

const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")
const CreatorCatalog = preload("res://game/avatar/creator_catalog.gd")
const ItemCatalog = preload("res://game/store/item_catalog.gd")
const SLOTS := ItemCatalog.SLOTS         # accessoireplekken, vaste wire-volgorde
const GLASSES_READING := 100             # wire-nummer van de huisbril = de oude accessoire "bril"

## Accessoires die bij de realistische personages zichtbaar zijn (de rest hoort bij de procedurele fallback).
const REAL_ACCESSORIES := ["bril"]

var name := "Player"
var model := 0                    # index in RocketboxCatalog.MODELS; -1 = procedureel personage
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
## Accessoires uit de store: plek (SLOTS) -> wire-nummer uit ItemCatalog, 0 = niets. Lezen met extra(), zetten met set_extra():
## de huisbril staat niet hier maar als "bril" in `accessories`, zodat oudere versies hem ook zien.
var extras: Dictionary = no_extras()
## Gemaakt gezicht uit de character creator (CreatorCatalog, rij getallen); [] = het gezicht van het Rocketbox-model.
## `model` blijft altijd een geldig Rocketbox-personage: zijn lichaam en kleding dragen het gezicht, en wie de
## MetaHuman-bestanden niet heeft (publieke build, andere speler) ziet gewoon dat personage.
var face: Array = []
var voice := ""                   # stem: "" = automatisch, "m1".."m9"/"f1".."f9" (TTS) of "own" (zelf ingesproken)

func _init(d: Dictionary = {}) -> void:
	if not d.is_empty():
		apply_dict(d)

# ------------------------------------------------------------------ validatie

static func clean_name(s) -> String:
	if typeof(s) != TYPE_STRING:
		return "Player"
	var out := ""
	for ch in String(s):
		var c := ch.unicode_at(0)
		if c < 32 or c == 127 or (c >= 0x200B and c <= 0x200F) or (c >= 0x202A and c <= 0x202E):
			continue
		out += ch
	out = out.strip_edges().left(MAX_NAME)
	return out if out != "" else "Player"

static func _pick(v, options: Array, fallback: String) -> String:
	if typeof(v) == TYPE_STRING and options.has(v):
		return v
	return fallback

## Model-index: -1 (procedureel) of een geldige catalogus-index.
static func _model_idx(v, fallback: int) -> int:
	if (typeof(v) == TYPE_INT or (typeof(v) == TYPE_FLOAT and v == floorf(v))) and int(v) >= -1 and int(v) < Catalog.count():
		return int(v)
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
	if d.has("model"):
		model = _model_idx(d["model"], model)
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
	if d.has("face"):
		face = CreatorCatalog.clean(d["face"])
	if d.has("voice"):
		voice = clean_voice(d["voice"])
	if d.has("extras"):
		_clean_extras(d["extras"])
	elif accessories.has("bril"):
		extras["glasses"] = 0

# ------------------------------------------------------------------ accessoires uit de store

static func no_extras() -> Dictionary:
	var o := {}
	for s in SLOTS:
		o[s] = 0
	return o

## Wat er op deze plek zit (wire-nummer), 0 = niets. De huisbril telt mee.
func extra(slot: String) -> int:
	if slot == "glasses" and accessories.has("bril"):
		return GLASSES_READING
	return extras.get(slot, 0)

## Zet item `n` op een plek (0 = weg). Geeft false, en verandert niets, als dat nummer daar niet hoort.
func set_extra(slot: String, n: int) -> bool:
	if not SLOTS.has(slot) or (n != 0 and ItemCatalog.slot_n(slot, n) == 0):
		return false
	if slot == "glasses":
		accessories.erase("bril")
		if n == GLASSES_READING:
			accessories.push_front("bril")
			n = 0
	extras[slot] = n
	return true

## Neemt {plek: nummer} over; wat niet klopt wordt 0. Staat "bril" aan, dan wint die van een andere bril.
func _clean_extras(d) -> void:
	extras = no_extras()
	if typeof(d) != TYPE_DICTIONARY:
		return
	for s in SLOTS:
		if s != "glasses" or not accessories.has("bril"):
			set_extra(s, ItemCatalog.slot_n(s, d.get(s, 0)))

static func from_dict(d) -> RefCounted:
	var a = load("res://game/avatar/avatar_appearance.gd").new()
	if typeof(d) == TYPE_DICTIONARY:
		a.apply_dict(d)
	return a

func to_dict() -> Dictionary:
	return {"name": name, "model": model, "frame": frame, "build": build, "skin": skin, "face_shape": face_shape, "eye_color": eye_color,
		"hair_style": hair_style, "hair_color": hair_color, "facial_hair": facial_hair, "outfit": outfit,
		"outfit_color": outfit_color, "accessories": accessories.duplicate(), "voice": voice, "face": face.duplicate(), "extras": extras.duplicate()}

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
	var w := {"n": name, "md": model, "fr": FRAMES.find(frame), "bd": BUILDS.find(build), "sk": skin, "hs": HAIR_STYLES.find(hair_style),
		"hc": hair_color, "fh": FACIAL_HAIR.find(facial_hair), "of": OUTFITS.find(outfit), "oc": outfit_color,
		"ac": ac, "ey": eye_color, "fs": FACE_SHAPES.find(face_shape), "vc": voice_to_wire(voice)}
	if has_face():                  # alleen meesturen als er een is: oudere versies gooien het veld weg
		w["mc"] = PackedInt32Array(face)      # ingepakt: half zo groot, en ook oudere versies lezen het
	var ex := PackedInt32Array()
	for i in SLOTS.size():
		if extras[SLOTS[i]] != 0:
			ex.resize(i + 1)
			ex[i] = extras[SLOTS[i]]
	if not ex.is_empty():
		w["ex"] = ex
	return w

## Heeft dit personage een gezicht uit de character creator (en een lichaam om het op te zetten)?
func has_face() -> bool:
	return model >= 0 and not face.is_empty()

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
	a.name = clean_name(w.get("n", "Player"))
	a.model = _model_idx(w.get("md"), a.model)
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
	a.voice = voice_from_wire(w.get("vc"))
	if a.model >= 0:
		a.face = CreatorCatalog.clean(w.get("mc"))
	var ex = w.get("ex")
	if ex is Array or ex is PackedInt32Array or ex is PackedInt64Array:
		var d := {}
		for i in mini(ex.size(), SLOTS.size()):
			d[SLOTS[i]] = ex[i]
		a._clean_extras(d)
	return a

## Stem in wire-vorm: 0 automatisch, 1..99 mannenstem mN, 101..199 vrouwenstem fN, 900 zelf ingesproken.
static func voice_to_wire(v: String) -> int:
	if v == "own":
		return 900
	if v.length() >= 2 and (v[0] == "m" or v[0] == "f") and v.substr(1).is_valid_int():
		var n := int(v.substr(1))
		if n >= 1 and n <= 99:
			return n + (100 if v[0] == "f" else 0)
	return 0

## Alleen bekende waarden: een stem die niet in assets/voices/voices.json staat wordt "" (automatisch).
static func voice_from_wire(w) -> String:
	if typeof(w) != TYPE_INT:
		return ""
	if w == 900:
		return "own"
	var v := ""
	if w >= 1 and w <= 99:
		v = "m%d" % w
	elif w >= 101 and w <= 199:
		v = "f%d" % (w - 100)
	if v == "" or not _known_voices().has(v):
		return ""
	return v

static var _voice_ids: Dictionary = {}

static func _known_voices() -> Dictionary:
	if _voice_ids.is_empty():
		var txt := FileAccess.get_file_as_string("res://assets/voices/voices.json")
		var d = JSON.parse_string(txt) if txt != "" else null
		if d is Dictionary and d.get("voices") is Dictionary:
			for id in d["voices"]:
				if str(id) != "dealer":
					_voice_ids[str(id)] = true
	return _voice_ids

static func clean_voice(v) -> String:
	return voice_from_wire(voice_to_wire(str(v)))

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

## Willekeurig personage (de opgegeven rng maakt het reproduceerbaar): een van de realistische basispersonages,
## eventueel met bril. Met procedural = true een willekeurig procedureel personage (fallback, tests).
static func random_look(rng: RandomNumberGenerator, keep_name := "", procedural := false) -> RefCounted:
	if not procedural:
		var ps := presets()
		var b = ps[rng.randi() % ps.size()]
		b.name = keep_name if keep_name != "" else "Player"
		if not Catalog.entry(b.model).get("glasses", false) and rng.randf() < 0.25:
			if not b.accessories.has("bril"):
				b.accessories = ["bril"] + b.accessories
		return b
	var a = load("res://game/avatar/avatar_appearance.gd").new()
	a.model = -1
	a.name = keep_name if keep_name != "" else "Player"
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

## Realistisch personage (Rocketbox) of de procedurele fallback?
func is_realistic() -> bool:
	return model >= 0

# ------------------------------------------------------------------ presets

## Twaalf kant-en-klare personages: de realistische Rocketbox-mensen met een eigen naam. De namen zijn ook de namen
## van de bots aan tafel. De overige velden benaderen het uiterlijk voor de procedurele fallback.
static func presets() -> Array:
	var P := [
		{"name": "Marlène", "model": 1, "frame": "f", "build": "slank", "skin": 0, "face_shape": "ovaal", "eye_color": 3,
			"hair_style": "bob", "hair_color": 6, "facial_hair": "geen", "outfit": "casual", "outfit_color": 3, "accessories": ["bril"]},
		{"name": "Victor", "model": 8, "frame": "m", "build": "atletisch", "skin": 1, "face_shape": "lang", "eye_color": 2,
			"hair_style": "kortgeknipt", "hair_color": 0, "facial_hair": "geen", "outfit": "smoking", "outfit_color": 1, "accessories": []},
		{"name": "Isa", "model": 2, "frame": "f", "build": "slank", "skin": 1, "face_shape": "ovaal", "eye_color": 1,
			"hair_style": "paardenstaart", "hair_color": 1, "facial_hair": "geen", "outfit": "casual", "outfit_color": 8, "accessories": []},
		{"name": "Bruno", "model": 9, "frame": "m", "build": "stevig", "skin": 1, "face_shape": "vierkant", "eye_color": 4,
			"hair_style": "kaal", "hair_color": 8, "facial_hair": "stoppels", "outfit": "linnen", "outfit_color": 8, "accessories": []},
		{"name": "Dolores", "model": 0, "frame": "f", "build": "atletisch", "skin": 6, "face_shape": "ovaal", "eye_color": 0,
			"hair_style": "pixie", "hair_color": 0, "facial_hair": "geen", "outfit": "smoking", "outfit_color": 2, "accessories": []},
		{"name": "Casper", "model": 6, "frame": "m", "build": "slank", "skin": 1, "face_shape": "ovaal", "eye_color": 0,
			"hair_style": "zijscheiding", "hair_color": 1, "facial_hair": "geen", "outfit": "smoking", "outfit_color": 1, "accessories": []},
		{"name": "Yara", "model": 4, "frame": "f", "build": "slank", "skin": 3, "face_shape": "hartvorm", "eye_color": 0,
			"hair_style": "krullen", "hair_color": 1, "facial_hair": "geen", "outfit": "cocktail", "outfit_color": 3, "accessories": ["ketting"]},
		{"name": "Kenji", "model": 7, "frame": "m", "build": "atletisch", "skin": 1, "face_shape": "ovaal", "eye_color": 0,
			"hair_style": "kortgeknipt", "hair_color": 0, "facial_hair": "geen", "outfit": "smoking", "outfit_color": 2, "accessories": []},
		{"name": "Charlotte", "model": 3, "frame": "f", "build": "slank", "skin": 0, "face_shape": "ovaal", "eye_color": 3,
			"hair_style": "knot", "hair_color": 2, "facial_hair": "geen", "outfit": "casual", "outfit_color": 7, "accessories": ["ketting"]},
		{"name": "Malik", "model": 10, "frame": "m", "build": "atletisch", "skin": 4, "face_shape": "vierkant", "eye_color": 0,
			"hair_style": "kortgeknipt", "hair_color": 0, "facial_hair": "sik", "outfit": "smoking", "outfit_color": 8, "accessories": []},
		{"name": "Elena", "model": 5, "frame": "f", "build": "slank", "skin": 1, "face_shape": "hartvorm", "eye_color": 3,
			"hair_style": "bob", "hair_color": 0, "facial_hair": "geen", "outfit": "casual", "outfit_color": 9, "accessories": []},
		{"name": "Henri", "model": 11, "frame": "m", "build": "stevig", "skin": 0, "face_shape": "lang", "eye_color": 4,
			"hair_style": "achterover", "hair_color": 9, "facial_hair": "geen", "outfit": "linnen", "outfit_color": 7, "accessories": ["bril"]},
	]
	var out: Array = []
	for d in P:
		out.append(from_dict(d))
	return out

## Preset bij een model (basispersonage) of null.
static func preset_for_model(m: int):
	for p in presets():
		if p.model == m:
			return p
	return null

## Namen voor de bots aan een tafel met deze mensen (hun modellen): geen gereserveerde dealermodellen, niet de look van een
## mens en niet het model dat bij deze mensen de dealer is.
static func bot_names(human_models: Array = []) -> Array:
	var used := {}
	for m in human_models:
		used[int(m)] = true
	used[Catalog.dealer_for(used)] = true
	var out: Array = []
	for p in presets():
		if not used.has(p.model) and not Catalog.is_dealer_only(p.model):
			out.append(p.name)
	return out

## Preset op naam (voor bots), of null.
static func preset_by_name(n: String):
	for p in presets():
		if p.name == n:
			return p
	return null
