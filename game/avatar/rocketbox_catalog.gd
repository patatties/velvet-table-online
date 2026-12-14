extends RefCounted
## Catalogus van de realistische personages: geriggde mensen uit de Microsoft Rocketbox Avatar Library
## (https://github.com/microsoft/Microsoft-Rocketbox, MIT-licentie, zie assets/avatars/LICENSE-Rocketbox.txt).
## De assets in assets/avatars/rocketbox/<id>/ worden gemaakt met tools/import_rocketbox.gd uit de originele FBX/TGA-bestanden.
##
## De index in MODELS is het wire-nummer (AvatarAppearance.model, netwerkveld "md"): alleen achteraan toevoegen,
## nooit herschikken of verwijderen (anders ziet een andere versie een ander personage).

const BASE_DIR := "res://assets/avatars/rocketbox/"

## id: korte map-/bestandsnaam; src: mapnaam in de Rocketbox-repo (Assets/Avatars/<cat>/<src>);
## frame: "m"/"f"; desc: korte omschrijving voor de creator; glasses: draagt al een bril (in het model zelf).
const MODELS := [
	{"id": "bf01", "src": "Business_Female_01", "cat": "Professions", "frame": "f", "desc": "Marineblauw mantelpak, wit overhemd", "glasses": false},
	{"id": "bf02", "src": "Business_Female_02", "cat": "Professions", "frame": "f", "desc": "Bordeaux tweed colbert, bril", "glasses": true},
	{"id": "bf04", "src": "Business_Female_04", "cat": "Professions", "frame": "f", "desc": "Antraciet krijtstreep", "glasses": false},
	{"id": "fa09", "src": "Female_Adult_09", "cat": "Adults", "frame": "f", "desc": "Beige vest, witte blouse, ketting", "glasses": false},
	{"id": "fp02", "src": "Female_Party_02", "cat": "Adults", "frame": "f", "desc": "Bedrukte avondjurk, oorringen", "glasses": false},
	{"id": "fa05", "src": "Female_Adult_05", "cat": "Adults", "frame": "f", "desc": "Roze blazer, lichtblauwe blouse", "glasses": false},
	{"id": "bm01", "src": "Business_Male_01", "cat": "Professions", "frame": "m", "desc": "Zwart pak, rode das", "glasses": false},
	{"id": "bm02", "src": "Business_Male_02", "cat": "Professions", "frame": "m", "desc": "Marineblauw pak, stropdas", "glasses": false},
	{"id": "bm03", "src": "Business_Male_03", "cat": "Professions", "frame": "m", "desc": "Zwart pak, gestreepte das", "glasses": false},
	{"id": "bm04", "src": "Business_Male_04", "cat": "Professions", "frame": "m", "desc": "Gilet over grijs overhemd", "glasses": false},
	{"id": "bm05", "src": "Business_Male_05", "cat": "Professions", "frame": "m", "desc": "Geruit pak, paars overhemd", "glasses": false},
	{"id": "ma03", "src": "Male_Adult_03", "cat": "Adults", "frame": "m", "desc": "Tweed colbert, bordeaux overhemd", "glasses": false},
]

static func count() -> int:
	return MODELS.size()

static func valid(i) -> bool:
	return typeof(i) == TYPE_INT and i >= 0 and i < MODELS.size()

static func entry(i: int) -> Dictionary:
	return MODELS[i] if valid(i) else {}

static func dir_of(i: int) -> String:
	return BASE_DIR + MODELS[i]["id"] + "/"

static func scene_path(i: int) -> String:
	return dir_of(i) + MODELS[i]["id"] + ".scn"

## Zijn de assets van dit personage aanwezig (anders valt de builder terug op de procedurele versie)?
static func available(i: int) -> bool:
	return valid(i) and ResourceLoader.exists(scene_path(i))

static func index_of(id: String) -> int:
	for i in MODELS.size():
		if MODELS[i]["id"] == id:
			return i
	return -1
