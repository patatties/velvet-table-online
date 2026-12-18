extends RefCounted
## Regels van het storescherm, los van knoppen en 3D: afdelingen, filter, sortering, passen en de stand van een truc.
## Alles komt uit ItemCatalog en Profile. Een item dat leeg, onvolledig of onbekend is valt weg in plaats van te crashen.

const Items = preload("res://game/store/item_catalog.gd")
const CreatorCatalog = preload("res://game/avatar/creator_catalog.gd")
const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")
const Social = preload("res://game/avatar/avatar_social.gd")

const Tricks = preload("res://game/avatar/emotes/tricks.gd")

const PRACTICE := "practice"
## Afdelingen in volgorde; `desc` is de naam op het scherm. Een afdeling zonder items blijft weg. Soorten die hier niet
## staan komen vanzelf in "More".
const DEPARTMENTS := [
	{"id": "all", "desc": "Everything", "kinds": []},
	{"id": "clothing", "desc": "Clothing", "kinds": ["outfit", "pattern", "gloves"]},
	{"id": "eyewear", "desc": "Eyewear & hats", "kinds": ["glasses", "hat"]},
	{"id": "jewellery", "desc": "Jewellery", "kinds": ["earrings", "necklace", "ring", "bracelet", "brooch"]},
	{"id": "watches", "desc": "Watches", "kinds": ["watch"]},
	{"id": "table", "desc": "At the table", "kinds": ["card_guard"]},
	{"id": "tricks", "desc": "Chip tricks", "kinds": ["trick"]},
	{"id": "emotes", "desc": "Emotes", "kinds": ["emote"]},
	{"id": "wins", "desc": "Winning moments", "kinds": ["celebration"]},
	{"id": "more", "desc": "More", "kinds": []},
	{"id": PRACTICE, "desc": "Practice corner", "kinds": ["trick"]},
]
## Enkelvoud per soort, voor op de kaart.
const KIND_NAMES := {
	"outfit": {"desc": "Outfit"}, "pattern": {"desc": "Fabric pattern"}, "glasses": {"desc": "Glasses"}, "hat": {"desc": "Hat"},
	"earrings": {"desc": "Earrings"}, "necklace": {"desc": "Necklace"}, "watch": {"desc": "Watch"}, "ring": {"desc": "Ring"},
	"bracelet": {"desc": "Bracelet"}, "brooch": {"desc": "Brooch"}, "gloves": {"desc": "Gloves"}, "card_guard": {"desc": "Card guard"},
	"trick": {"desc": "Chip trick"}, "emote": {"desc": "Emote"}, "celebration": {"desc": "Winning moment"},
}
const TIER_NAMES := {"house": {"desc": "House"}, "classic": {"desc": "Classic"}, "fine": {"desc": "Fine"}, "luxury": {"desc": "Luxury"},
	"signature": {"desc": "Signature"}}
const LEVEL_NAMES := [{"desc": "Beginner"}, {"desc": "Practised"}, {"desc": "Master"}]
## Cameraplek per soort (zie StoreStage.VIEWS).
const VIEW_OF := {"outfit": "figure", "pattern": "figure", "glasses": "face", "hat": "head", "earrings": "ear", "necklace": "neck", "brooch": "chest",
	"watch": "wrist_l", "bracelet": "wrist_r", "ring": "finger", "gloves": "hands", "card_guard": "guard", "trick": "trick", "emote": "emote",
	"celebration": "win"}

static func _tr(s: String) -> String:
	return TranslationServer.translate(s) if s != "" else ""

# ------------------------------------------------------------------ lezen van een item

static func text(it: Dictionary, field: String) -> String:
	return _tr(str(it.get(field, "")))

static func name_of(it: Dictionary) -> String:
	var n := text(it, "name")
	return n if n != "" else str(it.get("id", "?")).capitalize()

static func kind_name(it: Dictionary) -> String:
	var k := str(it.get("kind", ""))
	return _tr(KIND_NAMES[k]["desc"]) if KIND_NAMES.has(k) else k.capitalize()

static func tier_name(it: Dictionary) -> String:
	var t := str(it.get("tier", ""))
	return _tr(TIER_NAMES[t]["desc"]) if TIER_NAMES.has(t) else t.capitalize()

static func level_name(level: int) -> String:
	return _tr(LEVEL_NAMES[clampi(level, 1, LEVEL_NAMES.size()) - 1]["desc"])

static func price(it: Dictionary) -> int:
	var p = it.get("price", 0)
	return p if typeof(p) == TYPE_INT else 0

static func data(it: Dictionary) -> Dictionary:
	var d = it.get("data", {})
	return d if typeof(d) == TYPE_DICTIONARY else {}

static func is_move(it: Dictionary) -> bool:
	return Items.MOVES.has(it.get("kind", ""))

## Wire-nummer van de beweging bij dit item, of -1 als die (nog) niet bestaat.
static func emote_of(it: Dictionary) -> int:
	var k = data(it).get("emote", "")
	return Social.emote_index(k) if is_move(it) and typeof(k) == TYPE_STRING and k != "" else -1

static func view_of(it: Dictionary) -> String:
	if Tricks.ON_FELT.has(data(it).get("emote", "")):      # op het vilt, met de linkerhand
		return "felt"
	return VIEW_OF.get(it.get("kind", ""), "figure")

## 12450 -> "12,450"
static func num(n: int) -> String:
	var s := str(absi(n))
	var i := s.length() - 3
	while i > 0:
		s = s.insert(i, ",")
		i -= 3
	return ("-" if n < 0 else "") + s

# ------------------------------------------------------------------ afdelingen, filter en volgorde

static func valid(it) -> bool:
	return typeof(it) == TYPE_DICTIONARY and typeof(it.get("id")) == TYPE_STRING and it["id"] != "" and typeof(it.get("kind")) == TYPE_STRING \
		and not Items.by_id(it["id"]).is_empty()

static func _in_department(it: Dictionary, dept: String) -> bool:
	if dept == "all":
		return true
	var known := false
	for d in DEPARTMENTS:
		if d["kinds"].has(it["kind"]):
			known = true
			if d["id"] == dept:
				return true
	return dept == "more" and not known

## Afdelingen waar iets in ligt.
static func departments(list: Array) -> Array:
	return DEPARTMENTS.filter(func(d): return list.any(func(it): return valid(it) and _in_department(it, d["id"])))

## opts: {dept, mine: bool, fits: bool, afford: bool, down: bool (duurste eerst)}. In de oefenhoek liggen alleen eigen trucs.
## `afford` (R2-104): alleen wat je met je huidige Laurels nu kunt betalen (eigen spullen tellen altijd mee).
## De volgorde is eerst wat te koop is en past, dan wat dit personage niet kan dragen, en wat de speler al heeft achteraan;
## binnen elke groep op prijs.
static func pick(list: Array, opts: Dictionary, profile, app) -> Array:
	var dept: String = opts.get("dept", "all")
	var mine: bool = opts.get("mine", false) or dept == PRACTICE
	var balance: int = profile.balance()
	var out := list.filter(func(it): return valid(it) and _in_department(it, dept) and (not mine or profile.owns(it["id"])) \
		and (not opts.get("fits", false) or misfit(app, it) == "") \
		and (not opts.get("afford", false) or profile.owns(it["id"]) or price(it) <= balance))
	var group := {}
	for it in out:
		group[it["id"]] = 2 if profile.owns(it["id"]) else (0 if misfit(app, it) == "" else 1)
	var sg := -1 if opts.get("down", false) else 1
	out.sort_custom(func(a, b):
		if group[a["id"]] != group[b["id"]]:
			return group[a["id"]] < group[b["id"]]
		if price(a) != price(b):
			return price(a) * sg < price(b) * sg
		return int(a.get("n", 0)) < int(b.get("n", 0)))      # gelijke prijs: vaste volgorde
	return out

# ------------------------------------------------------------------ passen

static func frame_of(app) -> String:
	return CreatorCatalog.frame_of(app.face) if app.has_face() else app.frame

## Waarom dit personage het item niet kan dragen, of "" als het past: "cut" (andere pasvorm), "face" (alleen bij een eigen
## gezicht uit de creator), "classic" (een patroon heeft een eigen outfit nodig), "glasses" (heeft al een vaste bril),
## "unknown" (er hoort niets bij).
static func misfit(app, it: Dictionary) -> String:
	if is_move(it):
		return ""
	var kind := str(it.get("kind", ""))
	var fit := str(it.get("fit", ""))
	if fit != "" and fit != frame_of(app):
		return "cut"
	if kind in ["outfit", "pattern"]:
		if not app.has_face():
			return "face"
		if kind == "pattern" and CreatorCatalog.unpack(app.face)["outfit"] == 0:
			return "classic"
	elif kind == "glasses" and not app.has_face() and Catalog.entry(app.model).get("glasses", false):
		return "glasses"
	return "" if apply(app.duplicate_app(), it) else "unknown"

static func misfit_text(code: String) -> String:
	match code:
		"": return ""
		"cut": return _tr("This is cut for another figure.")
		"face": return _tr("This needs a character with your own face, made in the Character Creator.")
		"classic": return _tr("Patterns go on an outfit from this store. Choose an outfit first.")
		"glasses": return _tr("This character already wears glasses.")
	return _tr("This can't be worn right now.")

## Past wel, maar is bij dit personage niet te zien (zie StoreStage.visible_on). Kopen mag: het item geldt voor alle personages.
static func unseen_text(kind: String) -> String:
	match kind:
		"earrings": return _tr("You won't see these on this character: the hair covers the ears. Characters with bare ears do show them.")
		"necklace": return _tr("You won't see this on this character: the collar is closed. It shows with an open neckline.")
	return ""

## Doet het item aan op `app`. false, en niets veranderd, als dat niet kan.
static func apply(app, it: Dictionary) -> bool:
	var kind := str(it.get("kind", ""))
	if Items.SLOTS.has(kind):
		var n = it.get("n", 0)
		return typeof(n) == TYPE_INT and n > 0 and app.set_extra(kind, n)
	if not app.has_face():
		return false
	match kind:
		"outfit":
			var list: Array = CreatorCatalog.OUTFITS[frame_of(app)]
			for i in list.size():
				if list[i]["id"] == data(it).get("outfit"):
					return _set_face(app, "outfit", i + 1)
		"pattern":
			var p = data(it).get("pattern")
			return typeof(p) == TYPE_INT and p > 0 and _set_face(app, "pattern", p)
	return false

## Een outfit kan niet uit (er moet iets aan); kies dan een andere.
static func can_remove(it: Dictionary) -> bool:
	return Items.SLOTS.has(it.get("kind", "")) or it.get("kind", "") == "pattern"

static func remove(app, it: Dictionary) -> bool:
	if Items.SLOTS.has(it.get("kind", "")):
		return app.set_extra(it["kind"], 0)
	return it.get("kind", "") == "pattern" and app.has_face() and _set_face(app, "pattern", 0)

static func _set_face(app, field: String, v: int) -> bool:
	var f: Dictionary = CreatorCatalog.unpack(app.face)
	f[field] = v
	var row := CreatorCatalog.clean(CreatorCatalog.pack(f))      # buiten het bereik: niet aandoen
	if row.is_empty():
		return false
	app.face = row
	return true

static func wears(app, it: Dictionary) -> bool:
	return not is_move(it) and Items.worn(app).has(it.get("id", ""))

# ------------------------------------------------------------------ trucs: oefenen

## Stand van een truc: {level, uses, next (aantal voor het volgende niveau, 0 = meester), from (begin van dit niveau),
## today, per_day}.
static func practice(profile, id: String) -> Dictionary:
	var level: int = profile.mastery(id)
	var steps: Array = profile.MASTERY
	return {"level": level, "uses": profile.uses(id), "from": steps[level - 1], "next": steps[level] if level < steps.size() else 0,
		"today": profile.practised_today(id), "per_day": profile.PRACTICE_PER_DAY}

## Item op een plek van het wiel zetten. Ligt het al op het wiel, dan ruilen de twee plekken.
static func put_on_wheel(profile, i: int, id: String) -> bool:
	var lo: Array = profile.loadout()
	if i < 0 or i >= lo.size():
		return false
	var was := lo.find(id)
	if not profile.set_loadout(i, id):
		return false
	if was >= 0 and was != i:
		profile.set_loadout(was, lo[i])
	return true
