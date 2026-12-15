extends RefCounted
## Stemmingen en emotes van personages: vaste lijsten (gedeeld door HUD, actor, protocol en tests).

static func mood_names() -> Array:
	return [TranslationServer.translate("Relaxed"), TranslationServer.translate("Focused"), TranslationServer.translate("Confident"), TranslationServer.translate("Irritated"), TranslationServer.translate("Disappointed")]
## Namen van de vijf emotes van het begin (gebarenpaneel).
static func emote_names() -> Array:
	return BASE.map(func(d): return String(TranslationServer.translate(d["name"])))
static func emote_name(e: int) -> String:
	return TranslationServer.translate(emote(e).get("name", ""))
const MOOD_COUNT := 5
const EMOTE_COUNT := 5           # de vijf van het begin (0-4), uitgevoerd in avatar_actor.gd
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

const Tricks = preload("emotes/tricks.gd")
const SocialEmotes = preload("emotes/social.gd")
const Celebrations = preload("emotes/celebrations.gd")
const Props = preload("emotes/props.gd")
const Poser = preload("emotes/poser.gd")

const BASE := [
	{"e": 0, "key": "nod", "name": "Nod", "kind": "emote", "secs": 1.4, "arms": ""},
	{"e": 1, "key": "thumb", "name": "Thumbs up", "kind": "emote", "secs": 2.4, "arms": "R"},
	{"e": 2, "key": "applaud", "name": "Applause", "kind": "emote", "secs": 2.5, "arms": "RL"},
	{"e": 3, "key": "shake", "name": "Head shake", "kind": "emote", "secs": 1.7, "arms": ""},
	{"e": 4, "key": "chip", "name": "Chip trick", "kind": "trick", "secs": 4.5, "arms": "R"},
]
## Groepen met nieuwe emotes: [script, laagste, hoogste wire-nummer].
const GROUPS := [[Tricks, 100, 199], [SocialEmotes, 200, 299], [Celebrations, 300, 399]]
const MAX_LEVEL := 3

## Alle emotes: {e, key, name, kind, secs, arms}. `e` is het vaste nummer op het netwerk, niet de plek in deze lijst.
static var EMOTES: Array = _all()

static func _all() -> Array:
	var out: Array = BASE.duplicate()
	for g in GROUPS:
		out.append_array(g[0].LIST)
	return out

static func mood_ok(m) -> bool:
	return typeof(m) == TYPE_INT and m >= 0 and m < MOOD_COUNT

static func emote_ok(e) -> bool:
	return typeof(e) == TYPE_INT and not emote(e).is_empty()

## Gegevens van emote `e` (wire-nummer), of {} als hij niet bestaat.
static func emote(e: int) -> Dictionary:
	for d in EMOTES:
		if d["e"] == e:
			return d
	return {}

## Sleutel -> wire-nummer (opdrachtregel, items), -1 als onbekend.
static func emote_index(s: String) -> int:
	for d in EMOTES:
		if d["key"] == s.to_lower():
			return d["e"]
	return -1

## Niveau uit een bestand of van het netwerk: altijd 1-3 (onbekend = 1).
static func clean_level(v) -> int:
	return clampi(v, 1, MAX_LEVEL) if typeof(v) == TYPE_INT else 1

# ------------------------------------------------------------------ uitvoeren (aangeroepen door AvatarActor)

const META := "emote"            # op de actor: key van de emote die nu loopt

## Voert emote `e` uit als een groep in game/avatar/emotes/ hem heeft. false = AvatarActor doet hem zelf (0-4).
static func play(actor, e: int, level: int) -> bool:
	var d := emote(e)
	var g = d.get("group")       # alleen in tests gezet
	for x in GROUPS:
		if (e >= x[1] and e <= x[2]) or x[0].TAKES.has(d["key"]):
			g = x[0] if g == null else g
	if g == null:
		return false
	if actor._rest_saved != "" and d["arms"] != "":
		return true                # handen laag vastgezet (win-shot): geen armgebaren
	var tw: Tween = actor._new_gesture(d["arms"])
	actor.set_meta(META, d["key"])
	g.play(actor, d["key"], clean_level(level), tw)
	tw.tween_callback(func(): ended(actor))
	actor._finish_to_rest(tw, 0.4)
	return true

## Een lopende emote meteen afbreken (beurt begint); gewone gebaren blijven ongemoeid.
static func stop(actor) -> void:
	if actor.has_meta(META):
		actor._finish_to_rest(actor._new_gesture(""), 0.25)

## Spullen weg en niet meer bezig. Ook bij elk nieuw gebaar (AvatarActor._new_gesture).
static func ended(actor) -> void:
	Props.clear(actor)
	SocialEmotes.drop_hat(actor)
	Poser.release(actor)
	if actor.has_meta(META):
		actor.remove_meta(META)
