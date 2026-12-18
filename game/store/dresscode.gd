extends RefCounted
## Kleedt de vaste tegenstanders naar de locatie (review VT-139): niet overal hetzelfde donkere pak met stropdas.
##   yacht       - ontspannen aan dek: linnen, open boord, casual chic, lichte aardetinten;
##   penthouse   - stads avond: casual chic en donkere blazers, etwas netter maar niet formeel;
##   montecarlo  - klassieke casino-avond: smoking en donkere tinten, één opvallende kleur.
## Per terugkerend gezicht blijft één herkenningspunt staan: de vaste accessoires uit BotWear.STYLE (bril, hoed,
## horloge, ketting) en hetzelfde kledingstuk-type per locatie. De keuze is deterministisch per naam + stage,
## zodat dezelfde gast op elke pc en na een locatiewissel dezelfde outfit houdt.
## De eigen outfit van de speler wordt nooit aangeraakt: BotWear wordt alleen voor bots gebruikt.

const STAGE := {
	"yacht": {
		"m": ["linnen", "casual", "linnen", "casual"], "f": ["linnen", "casual", "cocktail", "casual"],
		"cm": [8, 7, 5, 3], "cf": [5, 7, 8, 3], "formality": 0,
	},
	"penthouse": {
		"m": ["casual", "smoking", "linnen", "smoking"], "f": ["cocktail", "casual", "smoking", "cocktail"],
		"cm": [2, 3, 8, 1], "cf": [3, 7, 8, 5], "formality": 1,
	},
	"montecarlo": {
		"m": ["smoking", "smoking", "smoking", "casual"], "f": ["cocktail", "cocktail", "smoking", "smoking"],
		"cm": [0, 1, 8, 3], "cf": [3, 5, 8, 4], "formality": 2,
	},
}
const NAMES := ["yacht", "penthouse", "montecarlo"]
## Alleen de vaste tegenstanders krijgen een locatie-dresscode; het eigen personage van de speler houdt zijn outfit.
const BOT_NAMES := ["Marlène", "Victor", "Isa", "Bruno", "Dolores", "Casper", "Yara", "Kenji", "Charlotte", "Malik", "Elena", "Henri"]

static func clean(stage_id: String) -> String:
	return stage_id if STAGE.has(stage_id) else "yacht"

static func palette(stage_id: String) -> Dictionary:
	return STAGE[clean(stage_id)]

## Past de outfit en kleur van een bot aan op de locatie. `app` is een AvatarAppearance-preset; de accessoires
## blijven zoals BotWear die kiest (het persoonlijke herkenningspunt). Geeft `app` terug.
static func apply(app, rng: RandomNumberGenerator, stage_id := "") -> Variant:
	if not BOT_NAMES.has(String(app.name)):
		return app
	var sid := clean(stage_id)
	var p: Dictionary = STAGE[sid]
	var r := RandomNumberGenerator.new()
	r.seed = hash("%s|%s|%s" % [String(app.name), sid, "dress"]) & 0x7FFFFFFF
	var fr: String = "f" if String(app.frame) == "f" else "m"
	var list: Array = p["f"] if fr == "f" else p["m"]
	var cols: Array = p["cf"] if fr == "f" else p["cm"]
	var k := r.randi() % list.size()
	app.outfit = String(list[k])
	app.outfit_color = int(cols[k % cols.size()])
	return app
