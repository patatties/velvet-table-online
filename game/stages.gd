extends RefCounted
## Overzicht van de beschikbare stages (locaties) voor de tafel. Elke stage heeft dezelfde publieke interface
## als het jacht (zie yacht.gd): build(), ship, world, env, sun, lanterns, elev_deg, sway_on, tod_rate, set_time(t),
## set_active_seat(node) en _seat_k. Spelerskaarten, tafel, stoelen en camera's blijven van table_view.

const Yacht = preload("yacht.gd")
const Penthouse = preload("res://game/env/penthouse.gd")
const MonteCarlo = preload("res://game/env/monte_carlo.gd")
const Terrace = preload("res://game/env/terrace.gd")

## Standaardstage voor nieuwe sessies (WP4: PKR-terras in helder daglicht). Staat eerst; onbekende/lege ids
## vallen hierop terug. Bestaande opgeslagen keuzes (Settings.last_stage) blijven werken.
const DEFAULT_ID := "terrace"
const IDS := ["terrace", "yacht", "penthouse", "montecarlo"]
const TITLES := ["Seaside Terrace", "Yacht at Sunset", "Penthouse Lounge", "Monte Carlo Salon"]

static func ids() -> Array:
	return IDS.duplicate()

## Engelse weergavenamen, in dezelfde volgorde als ids(). De UI vertaalt ze met tr().
static func titles() -> Array:
	return TITLES.duplicate()

static func is_valid(id: String) -> bool:
	return IDS.has(id)

## Onbekende of lege id valt terug op de standaardstage (terrace).
static func resolve(id: String) -> String:
	return id if IDS.has(id) else DEFAULT_ID

static func title(id: String) -> String:
	var i := IDS.find(resolve(id))
	return TITLES[i]

## Maakt de stage-node (zonder te bouwen; de aanroeper zet hem in de boom en roept build()).
static func make(id: String) -> Node3D:
	match resolve(id):
		"terrace":
			return Terrace.new()
		"penthouse":
			return Penthouse.new()
		"montecarlo":
			return MonteCarlo.new()
		_:
			return Yacht.new()
