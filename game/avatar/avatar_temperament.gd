extends RefCounted
## Temperament: hoe iemand van nature beweegt, los van de stemming van het moment (avatar_social.gd).
## Drie typen, zodat niet iedereen aan tafel hetzelfde beweegt:
##   zelfverzekerd - rechtop, rustig tempo, weinig friemelen, houdt een blik lang vast (staart tegenstanders aan),
##                   tikt hooguit met een wijsvinger, kin iets omhoog;
##   nerveus       - iets voorover, sneller en onrustiger, vaak knipperen en wegkijken, met de vingers trommelen,
##                   kaarten vaak opnieuw bekijken, ademt sneller en hoger;
##   ontspannen    - leunt achterover, traag en diep ademen, hoofd iets scheef, drinkt vaker, weinig spanning.
## Alles is lokaal (wat de actor ermee doet); er gaat niets over het netwerk.

enum { CONFIDENT, NERVOUS, RELAXED }

## Per temperament:
##   tempo      - tempo van mocap-idles en gebaren (vermenigvuldiger)
##   back       - extra neiging om achterover te zitten (0..1, opgeteld bij de stemming)
##   lean       - extra voorover (radialen)
##   chin       - kin omhoog (+) of omlaag (-) (radialen)
##   tilt       - vaste kanteling van het hoofd (radialen, teken per persoon)
##   breath     - ademtempo (vermenigvuldiger) en ademdiepte (amp)
##   blink      - tijd tussen knipperen (vermenigvuldiger)
##   sacc       - tijd tussen oogsprongen (vermenigvuldiger) en hoeveel het hoofd meegaat (sacc_head)
##   sway       - grootte van kleine romp- en hoofdbewegingen
##   shift      - [min, max] seconden tussen gewichtsverschuivingen, en hoe ver (shift_amp, radialen)
##   tap        - [min, max] seconden tussen vingertikken (0 = nooit) en de stijl (0 trommelen, 1 wijsvinger)
##   fidget     - tijd tussen mocap-friemelclips (vermenigvuldiger)
##   glance     - tijd tussen blikwisselingen (vermenigvuldiger, zie AvatarDirector)
##   recheck    - kans om na nieuwe boardkaarten de eigen kaarten opnieuw te bekijken
##   drink      - [min, max] seconden tussen slokjes
##   rest       - gewichten voor de rusthoudingen rail, fold, cards, mocap
const PROFILES := [
	{"tempo": 0.94, "back": 0.0, "lean": -0.01, "chin": 0.035, "tilt": 0.0, "breath": 0.95, "amp": 1.0,
		"blink": 1.25, "sacc": 1.35, "sacc_head": 0.15, "sway": 0.7, "shift": [14.0, 26.0], "shift_amp": 0.035,
		"tap": [26.0, 60.0], "tap_style": 1, "fidget": 1.5, "glance": 1.3, "recheck": 0.12, "drink": [70.0, 150.0],
		"rest": [3.0, 3.0, 1.5, 0.8]},
	{"tempo": 1.16, "back": -0.08, "lean": 0.035, "chin": -0.03, "tilt": 0.0, "breath": 1.3, "amp": 0.8,
		"blink": 0.6, "sacc": 0.6, "sacc_head": 0.4, "sway": 1.45, "shift": [5.0, 11.0], "shift_amp": 0.045,
		"tap": [6.0, 16.0], "tap_style": 0, "fidget": 0.6, "glance": 0.65, "recheck": 0.45, "drink": [40.0, 90.0],
		"rest": [2.0, 1.0, 4.0, 1.5]},
	{"tempo": 0.84, "back": 0.1, "lean": -0.015, "chin": 0.01, "tilt": 0.045, "breath": 0.82, "amp": 1.35,
		"blink": 1.1, "sacc": 1.2, "sacc_head": 0.25, "sway": 1.1, "shift": [10.0, 20.0], "shift_amp": 0.06,
		"tap": [45.0, 110.0], "tap_style": 0, "fidget": 1.15, "glance": 1.25, "recheck": 0.1, "drink": [30.0, 70.0],
		"rest": [2.0, 3.0, 1.0, 2.5]},
]

const NAMES := ["zelfverzekerd", "nerveus", "ontspannen"]

## Eigen bewegingsprofiel per vast personage (VT-055): naast kleding en kapsel een herkenbare manier van
## spelen. tempo = vermenigvuldiger op het gebaartempo; bet_align = eerst de eigen stapel uitlijnen voor
## inzetten; fold = "quick"/"slow"/"still"; win = win-moment na het harken; idle = voorkeur voor kleine
## chiptrucs/gebaren (zie avatar_idle.gd).
const STYLE := {
	"Victor": {"tempo": 0.92, "bet_align": false, "fold": "still", "win": "nod", "idle": ["stack", "riffle", "fingers"]},
	"Malik": {"tempo": 1.06, "bet_align": false, "fold": "quick", "win": "smile", "idle": ["riffle", "fingers", "roll"]},
	"Dolores": {"tempo": 1.0, "bet_align": false, "fold": "still", "win": "smile", "idle": ["stack", "count", "fingers"]},
	"Kenji": {"tempo": 0.96, "bet_align": false, "fold": "still", "win": "nod", "idle": ["fingers", "drink", "riffle"]},
	"Casper": {"tempo": 1.1, "bet_align": false, "fold": "quick", "win": "look", "idle": ["fingers", "riffle", "drink"]},
	"Isa": {"tempo": 1.16, "bet_align": false, "fold": "quick", "win": "smile", "idle": ["fingers", "count", "riffle"]},
	"Elena": {"tempo": 1.04, "bet_align": false, "fold": "quick", "win": "look", "idle": ["count", "riffle", "fingers"]},
	"Charlotte": {"tempo": 1.0, "bet_align": false, "fold": "still", "win": "smile", "idle": ["drink", "fingers", "riffle"]},
	"Bruno": {"tempo": 0.88, "bet_align": true, "fold": "slow", "win": "nod", "idle": ["stack", "count", "drink"]},
	"Henri": {"tempo": 0.94, "bet_align": true, "fold": "slow", "win": "smile", "idle": ["stack", "riffle", "fingers"]},
	"Yara": {"tempo": 0.86, "bet_align": false, "fold": "slow", "win": "smile", "idle": ["drink", "view", "roll"]},
	"Marlène": {"tempo": 0.9, "bet_align": false, "fold": "slow", "win": "nod", "idle": ["drink", "fingers", "count"]},
}

static func style_for(person: String) -> Dictionary:
	if STYLE.has(person):
		return STYLE[person]
	return {"tempo": 1.0, "bet_align": false, "fold": "still", "win": "nod", "idle": []}

## Vaste temperamenten voor de vaste personages (bots heten zoals hun preset), zodat Bruno altijd Bruno is.
const BY_PERSON := {
	"Victor": CONFIDENT, "Malik": CONFIDENT, "Dolores": CONFIDENT, "Kenji": CONFIDENT,
	"Casper": NERVOUS, "Isa": NERVOUS, "Elena": NERVOUS, "Charlotte": NERVOUS,
	"Bruno": RELAXED, "Henri": RELAXED, "Yara": RELAXED, "Marlène": RELAXED,
}

static func for_person(person: String, rng: RandomNumberGenerator) -> int:
	if BY_PERSON.has(person):
		return BY_PERSON[person]
	return rng.randi() % PROFILES.size()

static func profile(t: int) -> Dictionary:
	return PROFILES[clampi(t, 0, PROFILES.size() - 1)]
