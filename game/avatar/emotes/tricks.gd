extends RefCounted
## Fichetrucs (pakket P6). Wordt aangeroepen door AvatarSocial.play(); die start het gebaar, ruimt de spullen op en laat de
## handen daarna terug naar rust gaan. Hier dus alleen de beweging zelf, op de tween `tw`.
## Laad avatar_social.gd hier niet (kring): gebruik de key.

## Vorm: {"e": wire-nummer 100-199 (nooit hergebruiken), "key", "name", "kind": "trick", "secs", "arms": "" | "R" | "L" | "RL"}
const LIST := []
## Bestaande emotes uit avatar_actor.gd die deze groep overneemt, bv. ["chip"] zodra play() de fichetruc zelf doet.
const TAKES := []

## level: 1 beginner, 2 geoefend, 3 meester. Losse spullen (fiches) aan een hand hangen: zie props.gd.
static func play(_actor, _key: String, _level: int, _tw: Tween) -> void:
	pass
