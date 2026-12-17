extends RefCounted
## Alles wat je in de store kunt krijgen. Pure data, geen nodes. Elk pakket vult zijn eigen deelbestand.
## Een item: {id (String, stabiel, staat in opgeslagen bestanden), n (int >= 1, wire-nummer, nooit hergebruiken), kind,
##   name en desc (Engels, tonen via tr()), price, tier, fit ("" | "m" | "f"), data (per soort, zie de deelbestanden)}.
## Items met tier "house" zijn gratis en van iedereen.

const Wear = preload("items_wear.gd")
const Cloth = preload("items_cloth.gd")
const Tricks = preload("items_tricks.gd")
const Emotes = preload("items_emotes.gd")
const CreatorCatalog = preload("res://game/avatar/creator_catalog.gd")

## Accessoireplekken op het personage, in wire-volgorde (AvatarAppearance.extras). Een plek heet zoals het soort item.
const SLOTS := ["glasses", "hat", "earrings", "necklace", "watch", "ring", "bracelet", "brooch", "gloves", "card_guard"]
const KINDS := ["outfit", "pattern", "glasses", "hat", "earrings", "necklace", "watch", "ring", "bracelet", "brooch", "gloves",
	"card_guard", "trick", "emote", "celebration"]
## Soorten die een beweging zijn (data.emote = key in AvatarSocial.EMOTES).
const MOVES := ["trick", "emote", "celebration"]
## Richtprijs per klasse; het veld `price` van het item beslist.
const TIERS := {"house": 0, "classic": 150, "fine": 400, "luxury": 1000, "signature": 2500}
## Toegestane nummers per deelbestand: [script, laagste, hoogste].
const PARTS := [[Wear, 100, 299], [Cloth, 300, 499], [Tricks, 500, 599], [Emotes, 600, 699]]

static var ITEMS: Array = Wear.LIST + Cloth.LIST + Tricks.LIST + Emotes.LIST
static var _ids := {}
static var _ns := {}

static func _index() -> void:
	for it in ITEMS:
		_ids[it["id"]] = it
		_ns[it["n"]] = it

## Item met dit id, of {} als het niet bestaat.
static func by_id(id: String) -> Dictionary:
	if _ids.is_empty():
		_index()
	return _ids.get(id, {})

## Item met dit wire-nummer, of {} als het niet bestaat (0 = niets).
static func by_n(n: int) -> Dictionary:
	if _ns.is_empty():
		_index()
	return _ns.get(n, {})

static func of_kind(kind: String) -> Array:
	return ITEMS.filter(func(it): return it["kind"] == kind)

## Items voor een plek of soort die dit lichaam ("m" | "f") kan dragen; "" = alles.
static func slot_items(slot: String, fit := "") -> Array:
	return ITEMS.filter(func(it): return it["kind"] == slot and (fit == "" or it["fit"] == "" or it["fit"] == fit))

static func is_house(id: String) -> bool:
	return by_id(id).get("tier", "") == "house"

## Nummer `n` als het op deze plek hoort, anders 0.
static func slot_n(slot: String, n) -> int:
	return n if typeof(n) == TYPE_INT and SLOTS.has(slot) and by_n(n).get("kind", "") == slot else 0

## Eerste item van dit soort met data[key] == value, of {}.
static func find_data(kind: String, key: String, value) -> Dictionary:
	for it in ITEMS:
		if it["kind"] == kind and it["data"].has(key) and it["data"][key] == value:
			return it
	return {}

## Item dat bij een emote hoort (key uit AvatarSocial.EMOTES), of {}.
static func for_emote(key: String) -> Dictionary:
	for k in MOVES:
		var it := find_data(k, "emote", key)
		if not it.is_empty():
			return it
	return {}

## Alle items die dit personage (AvatarAppearance) draagt, als id's. Zo weet een scherm wat er nog gekocht moet worden:
## ItemCatalog.worn(app).filter(func(id): return not Profile.current().owns(id)).
static func worn(app) -> Array:
	var out: Array = []
	for slot in SLOTS:
		var it := by_n(app.extra(slot))
		if not it.is_empty():
			out.append(it["id"])
	if app.has_face():
		var f: Dictionary = CreatorCatalog.unpack(app.face)
		var list: Array = CreatorCatalog.OUTFITS[CreatorCatalog.frame_of(app.face)]
		if f["outfit"] > 0 and f["outfit"] <= list.size():
			out.append(find_data("outfit", "outfit", list[f["outfit"] - 1]["id"]).get("id", ""))
		if f["pattern"] > 0:
			out.append(find_data("pattern", "pattern", f["pattern"]).get("id", ""))
	return out.filter(func(id): return id != "")
