extends RefCounted
## Stemmingen en emotes van personages: vaste lijsten (gedeeld door HUD, actor, protocol en tests).

static func mood_names() -> Array:
	return [TranslationServer.translate("Relaxed"), TranslationServer.translate("Focused"), TranslationServer.translate("Confident"), TranslationServer.translate("Irritated"), TranslationServer.translate("Disappointed")]
static func emote_names() -> Array:
	return [TranslationServer.translate("Nod"), TranslationServer.translate("Thumbs up"), TranslationServer.translate("Applause"), TranslationServer.translate("Head shake"), TranslationServer.translate("Chip trick")]
const MOOD_COUNT := 5
const EMOTE_COUNT := 5
const RELAXED := 0
const FOCUSED := 1
const CONFIDENT := 2
const IRRITATED := 3
const DISAPPOINTED := 4
const NOD := 0
const THUMB := 1
const APPLAUD := 2
const SHAKE := 3
const CHIP_TRICK := 4
const EMOTE_KEYS := ["nod", "thumb", "applaud", "shake", "chip"]

static func mood_ok(m) -> bool:
	return typeof(m) == TYPE_INT and m >= 0 and m < MOOD_COUNT

static func emote_ok(e) -> bool:
	return typeof(e) == TYPE_INT and e >= 0 and e < EMOTE_COUNT

## Naam of sleutel -> index (voor de opdrachtregel), -1 als onbekend.
static func emote_index(s: String) -> int:
	return EMOTE_KEYS.find(s.to_lower())
