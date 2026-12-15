extends RefCounted
## CreatorCatalog: wat de speler in de character creator kan kiezen, en de controle op die keuzes. Pure data: geen
## meshes, geen afhankelijkheid van de MetaHuman-bestanden (die staan in assets_private/metahuman/creator/, niet in git).
##
## Een gemaakt gezicht is een rij gehele getallen (`AvatarAppearance.face`): [versie, veld 1, veld 2, ...] volgens PARAMS.
## Zo gaat het naar avatar.cfg en over het netwerk. Nieuwe keuzes: alleen ACHTERAAN in een lijst, want de
## nummers staan in opgeslagen profielen. Nieuwe velden: achteraan in PARAMS, VERSION ophogen en oude rijen in clean() aanvullen.

const VERSION := 2
const V1_FIELDS := 16            # versie 1 (zonder kleding en bouwvorm): wordt aangevuld met nullen
const DIR := "res://assets_private/metahuman/creator/"

## Basishoofden (MetaHuman-presets van Epic, zelf opgebouwd in /Game/MH/Creator). frame: standaardlichaam en stem.
const FACES := [
	{"id": "vivian", "name": "Vivian", "frame": "f"},
	{"id": "aera", "name": "Aera", "frame": "f"},
	{"id": "zuri", "name": "Zuri", "frame": "f"},
	{"id": "victor", "name": "Victor", "frame": "m"},
	{"id": "omari", "name": "Omari", "frame": "m"},
	{"id": "walter", "name": "Walter", "frame": "m"},
]

## Gebieden van het gezicht die de speler apart mengt tussen gezicht A en B (volgorde = maskers in topo.res).
const REGIONS := ["eyes", "nose", "mouth", "jaw", "head"]
const REGION_NAMES := [{"desc": "Eyes & brows"}, {"desc": "Nose"}, {"desc": "Mouth"}, {"desc": "Jaw & cheeks"}, {"desc": "Head shape"}]

## Oppervlakken van het hoofd, in de volgorde van de gegevens.
const SURFACES := ["head", "teeth", "eyelashes", "eyeEdge", "eyeLeft", "eyeRight"]
const EYE_SURFACES := ["eyeLeft", "eyeRight"]

## De ARKit-uitdrukkingen die RocketboxRig gebruikt; de andere 29 nemen we niet mee.
const SHAPES := ["EyeBlinkLeft", "EyeBlinkRight", "EyeWideLeft", "EyeWideRight", "EyeSquintLeft", "EyeSquintRight",
	"BrowDownLeft", "BrowDownRight", "BrowInnerUp", "BrowOuterUpLeft", "BrowOuterUpRight", "NoseSneerLeft", "NoseSneerRight",
	"JawOpen", "MouthShrugLower", "MouthSmileLeft", "MouthSmileRight", "CheekSquintLeft", "CheekSquintRight",
	"MouthDimpleLeft", "MouthDimpleRight", "MouthFrownLeft", "MouthFrownRight", "MouthPressLeft", "MouthPressRight"]

## Kapsels (src = map in de export; "" = geen kaarten). near: haarlijn van een ander kapsel (geschoren hoofd).
const HAIRS := [
	{"desc": "Bald", "src": ""},
	{"desc": "Shaved", "src": "", "near": "Hair_S_Clean"},
	{"desc": "Clean cut", "src": "Hair_S_Clean"},
	{"desc": "Casual", "src": "Hair_S_Casual"},
	{"desc": "Slicked back", "src": "Hair_S_SlickBack"},
	{"desc": "Messy", "src": "Hair_S_Messy"},
	{"desc": "Coils", "src": "Hair_S_Coil"},
	{"desc": "Curly fade", "src": "Hair_S_CurlyFade"},
	{"desc": "Pixie", "src": "Hair_S_Pixie"},
	{"desc": "Low ponytail", "src": "Hair_S_LowPonytail"},
	{"desc": "Layered bob", "src": "Hair_S_BobLayered"},
	{"desc": "Side fringe", "src": "Hair_S_SideSweptFringe"},
	{"desc": "Straight bob", "src": "Hair_M_BobStraight"},
	{"desc": "Updo", "src": "Hair_S_Updo"},
	{"desc": "Long layers", "src": "Hair_M_Layered"},
]
const BROWS := [
	{"desc": "None", "src": ""},
	{"desc": "Dense", "src": "Eyebrows_M_Dense"},
	{"desc": "Slight arch", "src": "Eyebrows_M_SlightArch"},
	{"desc": "Thin", "src": "Eyebrows_M_Thin"},
	{"desc": "Thick", "src": "Eyebrows_M_Thick"},
]
const BEARDS := [
	{"desc": "None", "src": ""},
	{"desc": "Full beard", "src": "Beard_S_Full"},
	{"desc": "Chin strap", "src": "Goatee_S_ChinStrap"},
]
const MOUSTACHES := [
	{"desc": "None", "src": ""},
	{"desc": "Moustache", "src": "Mustache_S_Full"},
]
## Haarkleuren (sRGB), donker naar licht.
const HAIR_COLORS := [{"desc": "Black", "c": Color(0.105, 0.09, 0.085)}, {"desc": "Dark brown", "c": Color(0.2, 0.142, 0.105)}, {"desc": "Brown", "c": Color(0.31, 0.21, 0.14)},
	{"desc": "Chestnut", "c": Color(0.36, 0.19, 0.12)}, {"desc": "Auburn", "c": Color(0.45, 0.2, 0.11)}, {"desc": "Copper", "c": Color(0.6, 0.31, 0.15)},
	{"desc": "Dark blonde", "c": Color(0.5, 0.39, 0.26)}, {"desc": "Blonde", "c": Color(0.69, 0.56, 0.37)}, {"desc": "Platinum", "c": Color(0.83, 0.78, 0.67)},
	{"desc": "Grey", "c": Color(0.48, 0.47, 0.46)}, {"desc": "Silver", "c": Color(0.75, 0.75, 0.75)}]
## Huidtinten (sRGB, gemiddelde kleur van het gezicht). 0 = de eigen huid van de gekozen gezichten.
const SKIN_TONES := [{"desc": "Natural", "c": Color(0, 0, 0)}, {"desc": "Porcelain", "c": Color(0.86, 0.71, 0.64)}, {"desc": "Fair", "c": Color(0.81, 0.64, 0.55)}, {"desc": "Light", "c": Color(0.75, 0.57, 0.47)},
	{"desc": "Olive", "c": Color(0.69, 0.52, 0.4)}, {"desc": "Tan", "c": Color(0.62, 0.45, 0.34)}, {"desc": "Caramel", "c": Color(0.54, 0.37, 0.27)},
	{"desc": "Brown", "c": Color(0.45, 0.3, 0.215)}, {"desc": "Dark brown", "c": Color(0.36, 0.235, 0.17)}, {"desc": "Ebony", "c": Color(0.28, 0.18, 0.135)}]
## Iriskleuren. 0 = de eigen ogen van gezicht A.
const EYE_COLORS := [{"desc": "Natural", "c": Color(0, 0, 0)}, {"desc": "Dark brown", "c": Color(0.22, 0.12, 0.06)}, {"desc": "Brown", "c": Color(0.4, 0.23, 0.11)}, {"desc": "Amber", "c": Color(0.6, 0.38, 0.14)},
	{"desc": "Hazel", "c": Color(0.46, 0.38, 0.18)}, {"desc": "Green", "c": Color(0.32, 0.46, 0.27)}, {"desc": "Blue", "c": Color(0.28, 0.46, 0.66)}, {"desc": "Light blue", "c": Color(0.5, 0.66, 0.78)}, {"desc": "Grey", "c": Color(0.5, 0.54, 0.57)}]

## Eigen kleding op het MetaHuman-lichaam, per geslacht van gezicht A. Veld "outfit": 0 = de Rocketbox-kleding van het
## gekozen model (zoals in versie 1), 1.. = deze lijst. mats: oppervlak -> [stof, eigen kleur]; main: krijgt de kleurkeuze.
const OUTFITS := {
	"m": [
		{"id": "m_tux", "desc": "Black tie", "main": ["cloth", "trousers"], "mats": {"cloth": ["wool", Color(0.075, 0.075, 0.085)], "trim": ["satin", Color(0.05, 0.05, 0.055)],
			"shirt": ["cotton", Color(0.9, 0.89, 0.86)], "button": ["pearl", Color(0.05, 0.05, 0.05)], "trousers": ["wool", Color(0.075, 0.075, 0.085)], "shoes": ["leather", Color(0.04, 0.035, 0.035)]}},
		{"id": "m_blazer", "desc": "Velvet blazer", "main": ["cloth"], "mats": {"cloth": ["velvet", Color(0.12, 0.15, 0.27)], "trim": ["satin", Color(0.05, 0.05, 0.055)],
			"knit": ["knit", Color(0.16, 0.16, 0.168)], "button": ["pearl", Color(0.08, 0.07, 0.06)], "trousers": ["wool", Color(0.09, 0.09, 0.095)], "shoes": ["leather", Color(0.05, 0.035, 0.03)]}},
	],
	"f": [
		{"id": "f_gown", "desc": "Evening gown", "main": ["gown"], "mats": {"gown": ["crepe", Color(0.4, 0.04, 0.075)], "trim": ["satin", Color(0.3, 0.03, 0.06)],
			"shoes": ["leather", Color(0.06, 0.05, 0.05)]}},
		{"id": "f_blazer", "desc": "Dinner blazer", "main": ["cloth", "trousers"], "mats": {"cloth": ["wool", Color(0.085, 0.085, 0.095)], "trim": ["satin", Color(0.05, 0.05, 0.055)],
			"silk": ["silk", Color(0.78, 0.72, 0.62)], "button": ["pearl", Color(0.05, 0.05, 0.05)], "trousers": ["wool", Color(0.085, 0.085, 0.095)], "shoes": ["leather", Color(0.04, 0.035, 0.035)]}},
	],
}
## Kleuren voor de hoofdstof (sRGB). 0 = de eigen kleur van het kledingstuk.
const OUTFIT_COLORS := [{"desc": "Original", "c": Color(0, 0, 0)}, {"desc": "Black", "c": Color(0.07, 0.07, 0.08)}, {"desc": "Charcoal", "c": Color(0.2, 0.2, 0.215)}, {"desc": "Midnight blue", "c": Color(0.09, 0.12, 0.24)},
	{"desc": "Burgundy", "c": Color(0.36, 0.05, 0.09)}, {"desc": "Emerald", "c": Color(0.03, 0.23, 0.17)}, {"desc": "Plum", "c": Color(0.24, 0.09, 0.25)}, {"desc": "Chocolate", "c": Color(0.23, 0.14, 0.1)},
	{"desc": "Champagne", "c": Color(0.72, 0.6, 0.45)}, {"desc": "Ivory", "c": Color(0.86, 0.82, 0.74)}]
const DEFAULT_BUILD := {"m": 45, "f": 28}

## Velden na het versienummer: [naam, hoogste waarde]. Laagste waarde is altijd 0.
const PARAMS := [["a", 5], ["b", 5], ["eyes", 100], ["nose", 100], ["mouth", 100], ["jaw", 100], ["head", 100], ["skin", 100],
	["tone", 9], ["eye_color", 8], ["brows", 4], ["hair", 14], ["hair_color", 10], ["beard", 2], ["moustache", 1], ["stubble", 100],
	["outfit", 2], ["build", 100], ["outfit_color", 9]]
## Schuiven die bij "Blend" samen bewegen.
const BLEND_KEYS := ["eyes", "nose", "mouth", "jaw", "head", "skin"]

static func list_of(slot: String) -> Array:
	match slot:
		"hair": return HAIRS
		"brows": return BROWS
		"beard": return BEARDS
		"moustache": return MOUSTACHES
	return []

## Op welk hoofd van de plugin een kapsel gemaakt is (uit de GroomBinding-assets: SKM_Groom_Head_Legacy01 of 02).
const LEGACY1 := ["Hair_S_Pixie", "Hair_S_LowPonytail", "Hair_S_BobLayered", "Hair_S_Updo", "Hair_M_BobStraight",
	"Eyebrows_M_SlightArch", "Eyebrows_M_Thin", "Eyebrows_M_Thick"]
static func fit_of(src: String) -> String:
	if src == "Hair_S_Coil":                # als enige op MH_Groom_Head gemaakt
		return "mh"
	return "legacy1" if LEGACY1.has(src) else "legacy2"

static func src_of(slot: String, i: int) -> String:
	return list_of(slot)[i]["src"]

## Kapsel waarvan de haarlijn op de huid getekend wordt.
static func hairline_src(i: int) -> String:
	return HAIRS[i].get("near", HAIRS[i]["src"])

# ------------------------------------------------------------------ inpakken en controleren

static func pack(f: Dictionary) -> Array:
	var o: Array = [VERSION]
	for p in PARAMS:
		o.append(int(f.get(p[0], 0)))
	return o

## Rij getallen -> {veld: waarde}. Alleen voor rijen die door clean() zijn gegaan.
static func unpack(a: Array) -> Dictionary:
	var f := {}
	for i in PARAMS.size():
		f[PARAMS[i][0]] = a[i + 1]
	return f

## Controleert een rij uit een bestand of van het netwerk. Geeft een nette kopie, of [] (= geen gemaakt gezicht, dus
## gewoon Rocketbox) als de vorm niet klopt, de versie nieuwer is of één waarde buiten zijn bereik valt.
static func clean(v) -> Array:
	if not (v is Array or v is PackedInt32Array or v is PackedInt64Array):
		return []
	if v.size() == V1_FIELDS + 1 and typeof(v[0]) in [TYPE_INT, TYPE_FLOAT] and v[0] == 1:      # gemaakt voor er eigen kleding was
		v = [VERSION] + Array(v).slice(1) + [0, 0, 0]
		v[V1_FIELDS + 2] = 50
	if v.size() != PARAMS.size() + 1:
		return []
	var o: Array = []
	for i in v.size():
		var x = v[i]
		if typeof(x) == TYPE_FLOAT and x == floorf(x) and absf(x) < 1000.0:
			x = int(x)
		if typeof(x) != TYPE_INT:
			return []
		if (i == 0 and x != VERSION) or (i > 0 and (x < 0 or x > PARAMS[i - 1][1])):
			return []
		o.append(x)
	return o

static func frame_of(a: Array) -> String:
	return FACES[a[1]]["frame"] if not a.is_empty() else "m"

## Passend begin voor basishoofd i.
const DEFAULTS := {
	"vivian": {"brows": 2, "hair": 10, "hair_color": 1}, "aera": {"brows": 3, "hair": 12, "hair_color": 0},
	"zuri": {"brows": 2, "hair": 6, "hair_color": 0}, "victor": {"brows": 1, "hair": 2, "hair_color": 2, "stubble": 30},
	"omari": {"brows": 4, "hair": 7, "hair_color": 0, "stubble": 25}, "walter": {"brows": 4, "hair": 4, "hair_color": 9},
}
static func default_face(i: int) -> Array:
	var f: Dictionary = DEFAULTS[FACES[i]["id"]].duplicate()
	f["a"] = i
	f["b"] = i
	f["outfit"] = 1
	f["build"] = DEFAULT_BUILD[FACES[i]["frame"]]
	return pack(f)

const FEM_HAIR := [4, 5, 6, 8, 9, 10, 11, 12, 13, 14]
const MASC_HAIR := [0, 1, 2, 3, 4, 5, 6, 7]

## Willekeurig gezicht: twee gezichten, per gebied gemengd, met haar dat erbij past.
static func random_face(rng: RandomNumberGenerator) -> Array:
	var f := {"a": rng.randi() % FACES.size(), "b": rng.randi() % FACES.size()}
	var fem: bool = FACES[f["a"]]["frame"] == "f"
	# een heel ander gezicht van het andere geslacht mengt, maar niet verder dan de helft
	var top := 100 if FACES[f["a"]]["frame"] == FACES[f["b"]]["frame"] else 45
	var mid := rng.randf_range(0.2, 0.8) * top
	for k in BLEND_KEYS:
		f[k] = clampi(int(mid + rng.randf_range(-35, 35)), 0, top)
	f["tone"] = 0 if rng.randf() < 0.5 else 1 + rng.randi() % (SKIN_TONES.size() - 1)
	f["eye_color"] = 0 if rng.randf() < 0.3 else 1 + rng.randi() % (EYE_COLORS.size() - 1)
	f["brows"] = 1 + rng.randi() % (BROWS.size() - 1)
	var hs: Array = FEM_HAIR if fem else MASC_HAIR
	f["hair"] = hs[rng.randi() % hs.size()]
	f["hair_color"] = rng.randi() % (HAIR_COLORS.size() if rng.randf() < 0.3 else 7)      # meestal een gewone kleur
	if not fem:
		f["beard"] = rng.randi() % BEARDS.size() if rng.randf() < 0.4 else 0
		f["moustache"] = 1 if f["beard"] == 1 or rng.randf() < 0.15 else 0
		f["stubble"] = rng.randi() % 70
	f["outfit"] = 1 + rng.randi() % OUTFITS[FACES[f["a"]]["frame"]].size()
	f["build"] = clampi(int(rng.randfn(DEFAULT_BUILD[FACES[f["a"]]["frame"]], 22.0)), 0, 100)
	f["outfit_color"] = rng.randi() % OUTFIT_COLORS.size() if rng.randf() < 0.6 else 0
	return pack(f)
