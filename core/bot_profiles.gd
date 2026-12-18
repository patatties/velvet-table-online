extends RefCounted
## Speelstijlen van de bots. Zes typen met een eigen gezicht, en per vast personage een paar afwijkingen, zodat je na
## een uur spelen weet wie er bluft, wie alles betaalt en wie alleen met iets goeds meedoet.

enum Style { CAUTIOUS, AGGRESSIVE, UNPREDICTABLE, CALLER, BLUFFER, SOLID }

const NAMES := ["voorzichtig", "agressief", "wisselvallig", "kijkerig", "bluffer", "degelijk"]

## vpip / pfr    deel van de handen waarmee hij (aan een volle tafel) meedoet / zelf verhoogt
## three         deel waarmee hij een verhoging nog eens verhoogt; three_bluff: kans om dat met een matige hand te doen
## cbet          kans om na zijn eigen verhoging op de flop door te zetten zonder goede hand
## stab          kans om zonder hand in te zetten als iedereen checkt
## barrel        kans om een bluf op de turn door te zetten; river_bluff: idem op de river
## value         wat hij bovenop de gewone drempel wil hebben om voor waarde in te zetten (negatief = dunner)
## size / spread gemiddelde inzet als deel van de pot en hoe ver dat uiteenloopt; overbet: kans op meer dan de pot
## margin        wat hij bovenop de potodds wil hebben om te callen (negatief = te nieuwsgierig)
## risk          extra voorzichtigheid als de call een groot deel van zijn stack kost
## raise         kans om met een sterke hand te verhogen in plaats van te callen; semi: idem met een draw of als bluf
## slow          kans om een heel sterke hand rustig te spelen
## hero          kans om een bluf te willen vangen met alleen een aas
## learn         hoe sterk hij let op wat een tegenstander eerder deed
const PROFILES := [
	{"vpip": 0.16, "pfr": 0.11, "three": 0.032, "three_bluff": 0.01, "cbet": 0.42, "stab": 0.12, "barrel": 0.18,
		"river_bluff": 0.06, "value": 0.05, "size": 0.5, "spread": 0.12, "overbet": 0.0, "margin": 0.035, "risk": 0.07,
		"raise": 0.5, "semi": 0.04, "slow": 0.1, "hero": 0.02, "learn": 0.6},
	{"vpip": 0.33, "pfr": 0.26, "three": 0.1, "three_bluff": 0.1, "cbet": 0.78, "stab": 0.45, "barrel": 0.52,
		"river_bluff": 0.3, "value": -0.03, "size": 0.75, "spread": 0.2, "overbet": 0.08, "margin": 0.0, "risk": 0.02,
		"raise": 0.75, "semi": 0.2, "slow": 0.08, "hero": 0.1, "learn": 0.8},
	{"vpip": 0.31, "pfr": 0.17, "three": 0.06, "three_bluff": 0.07, "cbet": 0.55, "stab": 0.32, "barrel": 0.35,
		"river_bluff": 0.22, "value": 0.0, "size": 0.65, "spread": 0.35, "overbet": 0.07, "margin": -0.015, "risk": 0.03,
		"raise": 0.55, "semi": 0.13, "slow": 0.3, "hero": 0.12, "learn": 0.5},
	{"vpip": 0.43, "pfr": 0.08, "three": 0.025, "three_bluff": 0.0, "cbet": 0.3, "stab": 0.1, "barrel": 0.12,
		"river_bluff": 0.04, "value": 0.05, "size": 0.45, "spread": 0.15, "overbet": 0.0, "margin": -0.12, "risk": 0.04,
		"raise": 0.3, "semi": 0.03, "slow": 0.3, "hero": 0.2, "learn": 0.4},
	{"vpip": 0.29, "pfr": 0.22, "three": 0.08, "three_bluff": 0.14, "cbet": 0.8, "stab": 0.55, "barrel": 0.65,
		"river_bluff": 0.5, "value": 0.0, "size": 0.75, "spread": 0.22, "overbet": 0.12, "margin": 0.015, "risk": 0.05,
		"raise": 0.6, "semi": 0.25, "slow": 0.12, "hero": 0.05, "learn": 0.6},
	{"vpip": 0.23, "pfr": 0.18, "three": 0.06, "three_bluff": 0.04, "cbet": 0.6, "stab": 0.28, "barrel": 0.36,
		"river_bluff": 0.2, "value": 0.0, "size": 0.62, "spread": 0.15, "overbet": 0.03, "margin": 0.01, "risk": 0.03,
		"raise": 0.65, "semi": 0.12, "slow": 0.12, "hero": 0.05, "learn": 1.0},
]

## De vaste personages: type plus eigenaardigheden (passend bij avatar_temperament.gd).
const BY_PERSON := {
	"Casper": {"style": Style.CAUTIOUS, "vpip": 0.14, "pfr": 0.09},                          # wacht op iets goeds
	"Charlotte": {"style": Style.CAUTIOUS, "vpip": 0.19, "cbet": 0.5, "slow": 0.25},         # zet met iets moois graag een val
	"Malik": {"style": Style.AGGRESSIVE, "vpip": 0.36, "pfr": 0.3, "size": 0.85},            # duwt met grote inzetten
	"Marlène": {"style": Style.AGGRESSIVE, "size": 0.6, "three": 0.12, "river_bluff": 0.22}, # kleinere inzetten, veel herverhogen
	"Yara": {"style": Style.UNPREDICTABLE},                                                  # de ene hand wild, de andere stil
	"Elena": {"style": Style.UNPREDICTABLE, "vpip": 0.27, "slow": 0.4, "spread": 0.25},      # stil met iets sterks
	"Bruno": {"style": Style.CALLER, "vpip": 0.48},                                          # doet met bijna alles mee
	"Henri": {"style": Style.CALLER, "vpip": 0.37, "margin": -0.1, "hero": 0.28},           # gelooft je nooit
	"Isa": {"style": Style.BLUFFER, "size": 0.65},                                           # blijft vuren
	"Dolores": {"style": Style.BLUFFER, "pfr": 0.24, "overbet": 0.2, "river_bluff": 0.42},   # bluft groot
	"Kenji": {"style": Style.SOLID, "vpip": 0.21},                                           # strak en netjes
	"Victor": {"style": Style.SOLID, "vpip": 0.25, "pfr": 0.2, "size": 0.7, "barrel": 0.42}, # degelijk, iets meer druk
}

## Eén korte, eerlijke karakterobservatie per vast personage (R2-103): wat je aan tafel ziet aan openbaar gedrag,
## passend bij het gedragsprofiel hierboven. Geen handsterkte en geen verborgen beslisregels.
const OBSERVATIONS := {
	"Casper": {"desc": "Quiet and patient; sees only a few hands."},
	"Charlotte": {"desc": "Sits still, then suddenly wakes up with a big bet."},
	"Malik": {"desc": "Says little and pushes big chips forward."},
	"Marlène": {"desc": "Raises often, in small steps. Likes to keep the pressure on."},
	"Yara": {"desc": "One hand full of fireworks, the next completely quiet."},
	"Elena": {"desc": "Watches a lot, then puts a sudden big bet on the table."},
	"Bruno": {"desc": "Stays in nearly every hand and rarely walks away."},
	"Henri": {"desc": "Never believes you; happily pays to see your cards."},
	"Isa": {"desc": "Keeps firing chips at the pot, hand after hand."},
	"Dolores": {"desc": "Bets big and clearly enjoys the show."},
	"Kenji": {"desc": "Neat and polite; speaks up rarely."},
	"Victor": {"desc": "Calm and steady, with firm bets when he joins in."},
}

## Observatie voor dit personage (Engels, via tr()), of "" als de naam onbekend is.
static func observation(person: String) -> String:
	return TranslationServer.translate(OBSERVATIONS[person]["desc"]) if OBSERVATIONS.has(person) else ""

## Stijl van een personage, of `fallback` als de naam niet bij de vaste personages hoort.
static func style_of(person: String, fallback: int) -> int:
	return BY_PERSON[person]["style"] if BY_PERSON.has(person) else fallback

static func profile(style: int, person := "") -> Dictionary:
	var p: Dictionary = PROFILES[clampi(style, 0, PROFILES.size() - 1)].duplicate()
	if BY_PERSON.has(person) and BY_PERSON[person]["style"] == style:
		p.merge(BY_PERSON[person], true)
	return p

## Tafelniveau (0 gezellig, 1 normaal, 2 scherp): schaalt de basisprofielen. Gezellig speelt strak en voorspelbaar
## (minder bluffen, minder letten op jou); scherp speelt ruimer en drukt meer (dunnere value, meer bluf, meer leren).
static func level_profile(p: Dictionary, level: int) -> Dictionary:
	if level <= 0:
		var q := p.duplicate()
		q["vpip"] = minf(float(q["vpip"]), 0.30)
		q["pfr"] = maxf(0.03, float(q["pfr"]) * 0.65)
		for k in ["three_bluff", "cbet", "stab", "barrel", "river_bluff", "overbet", "semi"]:
			q[k] = float(q[k]) * 0.55
		q["value"] = float(q["value"]) + 0.05
		q["margin"] = float(q["margin"]) + 0.045
		q["learn"] = float(q["learn"]) * 0.5
		q["hero"] = float(q["hero"]) * 0.6
		q["size"] = float(q["size"]) * 0.85
		return q
	if level == 1:
		return p.duplicate()
	var h := p.duplicate()
	h["vpip"] = minf(0.46, float(h["vpip"]) * 1.06)
	h["pfr"] = minf(0.36, float(h["pfr"]) * 1.12)
	for k in ["three_bluff", "cbet", "stab", "barrel", "river_bluff"]:
		h[k] = minf(0.9, float(h[k]) * 1.22)
	h["value"] = float(h["value"]) - 0.035
	h["margin"] = float(h["margin"]) - 0.022
	h["learn"] = minf(1.0, float(h["learn"]) * 1.3)
	h["hero"] = minf(0.5, float(h["hero"]) * 1.15)
	h["size"] = float(h["size"]) * 1.05
	return h

## Zelfde namen, zo geordend dat de eerste zes verschillend spelen: nooit een tafel met alleen maar voorzichtigen.
static func varied(names: Array) -> Array:
	var rest := names.duplicate()
	var out: Array = []
	while not rest.is_empty():
		var seen := {}
		var later: Array = []
		for n in rest:
			var st := style_of(n, -1)
			if seen.has(st):
				later.append(n)
			else:
				seen[st] = true
				out.append(n)
		rest = later
	return out

## Namen in willekeurige volgorde (met `rng`, dus met een vaste seed altijd dezelfde tafel) en met verschillende stijlen vooraan.
static func cast(names: Array, rng: RandomNumberGenerator) -> Array:
	var out := names.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = out[i]
		out[i] = out[j]
		out[j] = t
	return varied(out)
