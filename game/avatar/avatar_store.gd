extends RefCounted
## Het uiterlijk van het actieve personage. load_current() en save() zonder pad werken op het actieve personage in de
## verzameling (game/store/roster.gd, saves\characters.cfg); met een pad op een los personagebestand, zoals het vroegere
## config\avatar.cfg. In beide staat een personage als:
##   [avatar]   het Rocketbox-personage (ook het lichaam en de kleding onder een gemaakt gezicht)
##   [creator]  alleen bij een gemaakt gezicht: version + de velden van CreatorCatalog.PARAMS. Ontbreekt deze sectie (oude
##              profielen) of klopt hij niet, dan is het een gewoon Rocketbox-personage. Oudere versies slaan hem over.
##   [extras]   accessoires uit de store: plek = item-id (ItemCatalog). Alleen gevulde plekken; onbekend id = niets. De huisbril
##              staat zoals altijd als "bril" in [avatar] accessories.

const GameLog = preload("res://game/game_log.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const CreatorCatalog = preload("res://game/avatar/creator_catalog.gd")
const ItemCatalog = preload("res://game/store/item_catalog.gd")
const SECTIONS := ["avatar", "creator", "extras"]

## Tijdens een sessie (en in tests) te overschrijven; null = het actieve personage.
static var override = null

static func _roster():
	return load("res://game/store/roster.gd").current()      # pas hier laden: roster.gd gebruikt dit bestand ook

static func load_current(path := "") -> RefCounted:
	if override != null:
		return override
	if path == "":
		return _roster().look()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return AvatarAppearance.presets()[0]
	return from_sections(read_sections(cfg))

static func save(app, path := "") -> bool:
	if path == "":
		return _roster().set_look(app)
	var cfg := ConfigFile.new()
	write_sections(cfg, to_sections(app))
	var err := cfg.save(path)
	if err != OK:
		GameLog.warn("personage opslaan mislukt (%d)" % err)
	return err == OK

# ------------------------------------------------------------------ vorm in een ConfigFile

## {sectie: {sleutel: waarde}}, letterlijk zoals het er staat: wat deze versie niet kent, blijft zo bewaard.
static func read_sections(cfg: ConfigFile, prefix := "") -> Dictionary:
	var out := {}
	for s in SECTIONS:
		if cfg.has_section(prefix + s):
			out[s] = {}
			for k in cfg.get_section_keys(prefix + s):
				out[s][k] = cfg.get_value(prefix + s, k)
	return out

static func write_sections(cfg: ConfigFile, d: Dictionary, prefix := "") -> void:
	for s in d:
		for k in d[s]:
			cfg.set_value(prefix + s, k, d[s][k])

static func from_sections(secs: Dictionary) -> RefCounted:
	var av: Dictionary = secs.get("avatar", {})
	var d := {}
	for k in ["name", "model", "frame", "build", "skin", "face_shape", "eye_color", "hair_style", "hair_color", "facial_hair", "outfit", "outfit_color", "accessories", "voice"]:
		if av.has(k):
			d[k] = av[k]
	if typeof(d.get("accessories")) == TYPE_PACKED_STRING_ARRAY:
		d["accessories"] = Array(d["accessories"])
	if secs.has("creator"):
		var cr: Dictionary = secs["creator"]
		var f: Array = [cr.get("version", 0)]
		for q in CreatorCatalog.PARAMS.slice(0, CreatorCatalog.fields_in(f[0])):      # oudere versies: clean() vult aan
			f.append(cr.get(q[0], -1))
		d["face"] = CreatorCatalog.clean(f)
		if d["face"].is_empty():
			GameLog.warn("gemaakt gezicht is ongeldig of van een nieuwere versie: Rocketbox-personage gebruikt")
	if secs.has("extras"):
		var ex := {}
		for s in ItemCatalog.SLOTS:
			var id = secs["extras"].get(s, "")
			ex[s] = ItemCatalog.by_id(id).get("n", 0) if typeof(id) == TYPE_STRING else 0
		d["extras"] = ex
	return AvatarAppearance.from_dict(d)

static func to_sections(app) -> Dictionary:
	var out := {"avatar": {}}
	var d: Dictionary = app.to_dict()
	for k in d:
		if k != "face" and k != "extras":
			out["avatar"][k] = d[k]
	if app.has_face():
		out["creator"] = {"version": app.face[0]}
		for i in CreatorCatalog.PARAMS.size():
			out["creator"][CreatorCatalog.PARAMS[i][0]] = app.face[i + 1]
	var ex := {}
	for s in ItemCatalog.SLOTS:
		if app.extras[s] != 0:
			ex[s] = ItemCatalog.by_n(app.extras[s])["id"]
	if not ex.is_empty():
		out["extras"] = ex
	return out
