extends RefCounted
## Fichetrucs (pakket P6). Wordt aangeroepen door AvatarSocial.play(); die start het gebaar, ruimt de spullen op en laat de
## handen daarna terug naar rust gaan. Hier alleen welke truc bij welke key hoort; de beweging zelf staat per truc in
## trick_<naam>.gd en wordt afgespeeld door trick_player.gd.
## Laad avatar_social.gd hier niet (kring): gebruik de key.

const Player = preload("trick_player.gd")

## Vorm: {"e": wire-nummer 100-199 (nooit hergebruiken), "key", "name", "kind": "trick", "secs", "arms": "" | "R" | "L" | "RL"}
const LIST := [
	{"e": 100, "key": "chip_shuffle", "name": "Chip shuffle", "kind": "trick", "secs": 5.0, "arms": "L"},
	{"e": 101, "key": "chip_flip", "name": "Thumb flip", "kind": "trick", "secs": 3.5, "arms": "R"},
	{"e": 102, "key": "chip_spin", "name": "Chip spin", "kind": "trick", "secs": 5.0, "arms": "L"},
	{"e": 103, "key": "chip_cut", "name": "Stack cut", "kind": "trick", "secs": 5.5, "arms": "L"},
	{"e": 104, "key": "chip_pass", "name": "Hand to hand", "kind": "trick", "secs": 4.0, "arms": "RL"},
	{"e": 105, "key": "chip_toss", "name": "Toss and catch", "kind": "trick", "secs": 3.5, "arms": "R"},
	{"e": 106, "key": "chip_vanish", "name": "Vanishing chip", "kind": "trick", "secs": 7.0, "arms": "RL"},
]
## Bestaande emotes uit avatar_actor.gd die deze groep overneemt: de knokkelrol.
const TAKES := ["chip"]
## key -> script (hands, pose, secs, COLORS) en de armen die het gebaar overneemt.
const SCRIPTS := {
	"chip": [preload("trick_knuckles.gd"), "R"],
	"chip_shuffle": [preload("trick_shuffle.gd"), "L"],
	"chip_flip": [preload("trick_flip.gd"), "R"],
	"chip_spin": [preload("trick_spin.gd"), "L"],
	"chip_cut": [preload("trick_cut.gd"), "L"],
	"chip_pass": [preload("trick_pass.gd"), "RL"],
	"chip_toss": [preload("trick_toss.gd"), "R"],
	"chip_vanish": [preload("trick_vanish.gd"), "RL"],
}

## Trucs die op het vilt gebeuren: alleen zittend aan een tafel te laten zien.
const ON_FELT := ["chip_spin", "chip_cut", "chip_shuffle"]

## level: 1 beginner, 2 geoefend, 3 meester.
static func play(actor, key: String, level: int, tw: Tween) -> void:
	if not SCRIPTS.has(key):
		return
	var s: Array = SCRIPTS[key]
	Player.of(actor).start(s[0], key, level, s[1], tw)
